#include "desync.h"
#include "fake.h"
#include <string.h>
#include <stdlib.h>

/* Second levels under which people register their own names under a
 * two-letter country domain (co.uk, com.tr): the name's own label is then
 * the one before them. The same list as GENERIC_SLD in engine.c; a name it
 * misses only has its cut land one label off, still inside the name. */
static const char *const SLD_GENERIC[] = {
  "co", "com", "net", "org", "gov", "edu", "ac", "gen", "biz", "info", "or", "ne", "go",
  "mil", "int", "nom", "ltd", "plc", "sch", "k12", "gob", "gouv", "govt", NULL
};

/* Where the name's own label (see POS_SLD) starts and ends, as offsets into
 * the name h[0..n): sld[0], sld[1]; both -1 when there is no name. A name of
 * one label is its own label. */
static void sld_span(const uint8_t *h, int n, int sld[2]) {
  sld[0] = sld[1] = -1;
  if (!h || n <= 0) return;
  if (h[n - 1] == '.') n--;                 /* "example.com." */
  if (n <= 0) return;
  int dot[3] = { -1, -1, -1 }, nd = 0;      /* the last three dots, last first */
  for (int i = n - 1; i >= 0 && nd < 3; i--) if (h[i] == '.') dot[nd++] = i;
  if (nd == 0) { sld[0] = 0; sld[1] = n; return; }
  int b = dot[1] + 1, e = dot[0];           /* the second-to-last label */
  if (n - dot[0] - 1 == 2 && nd >= 2) {     /* a two-letter country domain */
    for (int i = 0; SLD_GENERIC[i]; i++)
      if ((int)strlen(SLD_GENERIC[i]) == e - b && memcmp(h + b, SLD_GENERIC[i], (size_t)(e - b)) == 0) {
        b = dot[2] + 1; e = dot[1]; break;
      }
  }
  if (e <= b) return;                       /* "..com": no label */
  sld[0] = b; sld[1] = e;
}

/* Resolve a strategy position reference to an absolute offset in the payload.
 * sld: the name's own label (sld_span), relative to the name's start. */
static int resolve_pos(pos_ref ref, int offset, int len, const proto_info *pi, const int sld[2]) {
  int base;
  int has_sld = pi->host_off >= 0 && sld[0] >= 0;
  switch (ref) {
    case POS_SNI:     base = pi->host_off >= 0 ? pi->host_off : len / 2; break;
    case POS_SNI_MID: base = pi->host_off >= 0 ? pi->host_off + pi->host_len / 2 : len / 2; break;
    case POS_SNI_END: base = pi->host_off >= 0 ? pi->host_off + pi->host_len : len / 2; break;
    case POS_HOST:    base = pi->http_hdr_off >= 0 ? pi->http_hdr_off : len / 2; break;
    case POS_SLD:     base = has_sld ? pi->host_off + sld[0] : len / 2; break;
    case POS_MIDSLD:  base = has_sld ? pi->host_off + (sld[0] + sld[1]) / 2 : len / 2; break;
    case POS_ENDSLD:  base = has_sld ? pi->host_off + sld[1] : len / 2; break;
    case POS_ABS:
    default:          base = offset < 0 ? len + offset : offset; offset = 0; break;
  }
  int p = base + offset;
  if (p < 1) p = 1;
  if (p > len - 1) p = len - 1;
  return p;
}

/* ── Dynamic Auto-TTL estimation ────────────────────────────────────────── */
int desync_estimate_ttl_from_peer(int peer_ttl, int delta) {
  if (peer_ttl <= 0 || peer_ttl > 255) return -1;
  if (delta < 1) delta = 1;
  int init_ttl = (peer_ttl <= 64) ? 64 : (peer_ttl <= 128 ? 128 : 255);
  int hops = init_ttl - peer_ttl;
  if (hops <= 1) return 1;
  int target = hops - delta;
  if (target < 1) target = 1;
  if (target > 15) target = 15;
  return target;
}

int desync_resolve_auto_ttl(sock_t up, int family, int delta, int attempt_idx) {
  static const int FALLBACK_LADDER[3] = { 3, 5, 7 };
  int peer_ttl = -1;

#if defined(__linux__) && defined(TCP_INFO)
  /* On Linux, try to inspect socket TTL/hop metadata if available.
   * Standard unprivileged TCP sockets do not expose incoming SYN-ACK TTL via
   * getsockopt(TCP_INFO), so we only accept a peer TTL when explicitly
   * measurable; otherwise we fall back cleanly to the safe 3 -> 5 -> 7 ladder. */
  (void)up; (void)family;
#else
  (void)up; (void)family;
#endif

  int est = desync_estimate_ttl_from_peer(peer_ttl, delta);
  if (est > 0) return est;
  if (attempt_idx < 0) attempt_idx = 0;
  return FALLBACK_LADDER[attempt_idx % 3];
}

/* ── RFC 7685 TLS ClientHello Padding Extension (0x0015) ─────────────────
 * Safely injects or extends a 0x0015 Padding extension inside a complete TLS
 * ClientHello record, updating:
 *   1. Extensions total length (2 bytes)
 *   2. Handshake message length (3 bytes)
 *   3. TLS record length (2 bytes)
 * Returns the new total payload length, or -1 if invalid or insufficient cap. */
int tls_pad_client_hello(uint8_t *buf, int len, int cap, int pad_bytes) {
  if (!buf || len < 43 || pad_bytes <= 0) return -1;
  if (buf[0] != 0x16) return -1; /* TLS Handshake record */
  int rec_len = ((int)buf[3] << 8) | (int)buf[4];
  int rec_end = 5 + rec_len;
  if (rec_len < 38 || rec_end > len) return -1;
  if (buf[5] != 0x01) return -1; /* HandshakeType: ClientHello */
  int hs_len = ((int)buf[6] << 16) | ((int)buf[7] << 8) | (int)buf[8];
  int hs_end = 9 + hs_len;
  if (hs_len < 34 || hs_end > rec_end) return -1;

  /* Walk ClientHello fields: version(2) + random(32) = 34 bytes */
  int p = 9 + 34;
  if (p + 1 > hs_end) return -1;
  int sid_len = buf[p];
  p += 1 + sid_len;
  if (p + 2 > hs_end) return -1;
  int cs_len = ((int)buf[p] << 8) | (int)buf[p + 1];
  p += 2 + cs_len;
  if (p + 1 > hs_end) return -1;
  int cm_len = buf[p];
  p += 1 + cm_len;
  if (p > hs_end) return -1;

  int has_exts = (p < hs_end);
  int ext_off = p;
  int ext_len = 0;
  int ext_end = hs_end;

  if (has_exts) {
    if (p + 2 > hs_end) return -1;
    ext_len = ((int)buf[p] << 8) | (int)buf[p + 1];
    ext_end = p + 2 + ext_len;
    if (ext_end > hs_end) return -1;
  }

  /* Scan existing extensions for RFC 7685 Padding (0x0015). */
  int existing_pad_off = -1;
  int existing_pad_len = 0;
  if (has_exts) {
    int ep = ext_off + 2;
    while (ep + 4 <= ext_end) {
      int etype = ((int)buf[ep] << 8) | (int)buf[ep + 1];
      int elen  = ((int)buf[ep + 2] << 8) | (int)buf[ep + 3];
      if (ep + 4 + elen > ext_end) return -1; /* malformed extension */
      if (etype == 0x0015 && existing_pad_off < 0) {
        existing_pad_off = ep;
        existing_pad_len = elen;
      }
      ep += 4 + elen;
    }
    if (ep != ext_end) return -1;
  }

  int add_bytes = 0;
  if (existing_pad_off >= 0) {
    add_bytes = pad_bytes;
  } else if (has_exts) {
    add_bytes = 4 + pad_bytes;
  } else {
    add_bytes = 2 + 4 + pad_bytes;
  }

  /* Respect buffer capacity and RFC 5246/8446 max TLSPlaintext fragment (16384). */
  if (len + add_bytes > cap) return -1;
  if (rec_len + add_bytes > 16384) return -1;

  if (existing_pad_off >= 0) {
    int insert_at = existing_pad_off + 4 + existing_pad_len;
    memmove(buf + insert_at + pad_bytes, buf + insert_at, (size_t)(len - insert_at));
    memset(buf + insert_at, 0, (size_t)pad_bytes);
    int new_plen = existing_pad_len + pad_bytes;
    buf[existing_pad_off + 2] = (uint8_t)((new_plen >> 8) & 0xff);
    buf[existing_pad_off + 3] = (uint8_t)(new_plen & 0xff);
    int new_ext_len = ext_len + pad_bytes;
    buf[ext_off]     = (uint8_t)((new_ext_len >> 8) & 0xff);
    buf[ext_off + 1] = (uint8_t)(new_ext_len & 0xff);
  } else if (has_exts) {
    int insert_at = ext_end;
    memmove(buf + insert_at + add_bytes, buf + insert_at, (size_t)(len - insert_at));
    buf[insert_at]     = 0x00;
    buf[insert_at + 1] = 0x15;
    buf[insert_at + 2] = (uint8_t)((pad_bytes >> 8) & 0xff);
    buf[insert_at + 3] = (uint8_t)(pad_bytes & 0xff);
    memset(buf + insert_at + 4, 0, (size_t)pad_bytes);
    int new_ext_len = ext_len + add_bytes;
    buf[ext_off]     = (uint8_t)((new_ext_len >> 8) & 0xff);
    buf[ext_off + 1] = (uint8_t)(new_ext_len & 0xff);
  } else {
    int insert_at = ext_off;
    memmove(buf + insert_at + add_bytes, buf + insert_at, (size_t)(len - insert_at));
    int new_ext_len = 4 + pad_bytes;
    buf[insert_at]     = (uint8_t)((new_ext_len >> 8) & 0xff);
    buf[insert_at + 1] = (uint8_t)(new_ext_len & 0xff);
    buf[insert_at + 2] = 0x00;
    buf[insert_at + 3] = 0x15;
    buf[insert_at + 4] = (uint8_t)((pad_bytes >> 8) & 0xff);
    buf[insert_at + 5] = (uint8_t)(pad_bytes & 0xff);
    memset(buf + insert_at + 6, 0, (size_t)pad_bytes);
  }

  /* Update 3-byte Handshake length and 2-byte TLS record length. */
  int new_hs_len  = hs_len + add_bytes;
  int new_rec_len = rec_len + add_bytes;
  buf[6] = (uint8_t)((new_hs_len >> 16) & 0xff);
  buf[7] = (uint8_t)((new_hs_len >> 8) & 0xff);
  buf[8] = (uint8_t)(new_hs_len & 0xff);
  buf[3] = (uint8_t)((new_rec_len >> 8) & 0xff);
  buf[4] = (uint8_t)(new_rec_len & 0xff);

  return len + add_bytes;
}

/* ── real out-of-order delivery, without raw sockets ───────────────────── */
static int send_disordered(sock_t up, int family, const uint8_t *buf,
                           int a, int mid, int b, int ttl) {
  int saved = sock_get_ttl(up, family);
  if (saved <= 0) saved = 64;           /* Windows defaults to 128, so read it */
  if (ttl <= 0 || ttl > 15) ttl = 1;
  if (sock_set_ttl(up, family, ttl) != 0) {
    /* No per-socket TTL control here: plain fragmentation still helps. */
    if (sock_send_all(up, buf + a, (size_t)(mid - a), 0) != 0) return -1;
    sock_wait_sent(up, 10);
    return sock_send_all(up, buf + mid, (size_t)(b - mid), 0);
  }
  int rc = sock_send_all(up, buf + a, (size_t)(mid - a), 0);
#ifdef __linux__
  sock_wait_sent(up, 10);
#else
  sleep_ms(10);
#endif
  sock_set_ttl(up, family, saved);          /* restore before the real half */
  if (rc != 0) return -1;
  return sock_send_all(up, buf + mid, (size_t)(b - mid), 0);
}

/* ── TLS record fragmentation ──────────────────────────────────────────── */
static int tls_insert_record(uint8_t *buf, int len, int cap, int rec_total, int pos) {
  if (len < 7 || buf[0] != 0x16) return -1;
  if (len + 5 > cap) return -1;
  if (rec_total <= 0 || rec_total > len) return -1;
  int total = rec_total;
  int body  = total - 5;
  if (body < 2) return -1;
  int n1 = pos - 5;                     /* bytes of body in the first record */
  if (n1 < 1 || n1 >= body) n1 = body / 2;
  int n2 = body - n1;
  if (n1 < 1 || n2 < 1) return -1;

  memmove(buf + 5 + n1 + 5, buf + 5 + n1, (size_t)(len - (5 + n1)));
  buf[3] = (uint8_t)((n1 >> 8) & 0xff); buf[4] = (uint8_t)(n1 & 0xff);
  uint8_t *h = buf + 5 + n1;
  h[0] = buf[0]; h[1] = buf[1]; h[2] = buf[2];
  h[3] = (uint8_t)((n2 >> 8) & 0xff); h[4] = (uint8_t)(n2 & 0xff);
  return len + 5;
}

/* ── out-of-band byte ──────────────────────────────────────────────────── */
static int send_oob_at(sock_t up, uint8_t *buf, int len, int pos) {
  if (pos < 1 || pos >= len) return -2;
  if (pos > 0 && sock_send_all(up, buf, (size_t)pos, 0) != 0) return -1;
  uint8_t urgent = (uint8_t)'a';
  if (send(up, (const char *)&urgent, 1, MSG_OOB) != 1) return -1;
  sock_wait_sent(up, 10);
  return sock_send_all(up, buf + pos, (size_t)(len - pos), 0);
}

/* ── several TLS records ───────────────────────────────────────────────── */
static int tls_split_at(uint8_t *buf, int len, int cap, int p) {
  int o = 0;
  while (o + 5 <= len) {
    if (buf[o] != 0x16) return -1;
    int rl = (buf[o + 3] << 8) | buf[o + 4];
    int end = o + 5 + rl;
    if (end > len) return -1;
    if (p > o + 5 && p < end) {
      if (len + 5 > cap) return -1;
      int n1 = p - (o + 5), n2 = rl - n1;
      memmove(buf + p + 5, buf + p, (size_t)(len - p));
      buf[o + 3] = (uint8_t)(n1 >> 8); buf[o + 4] = (uint8_t)n1;
      buf[p] = buf[o]; buf[p + 1] = buf[o + 1]; buf[p + 2] = buf[o + 2];
      buf[p + 3] = (uint8_t)(n2 >> 8); buf[p + 4] = (uint8_t)n2;
      return len + 5;
    }
    o = end;
  }
  return -1;
}

/* ── plain HTTP rewrites the RFC allows (tpws) ─────────────────────────── */
static int http_rewrite(uint8_t *buf, int len, int cap, proto_info *pi, int m) {
  int h = pi->http_hdr_off, v = pi->host_off;
  if (pi->kind != PROTO_HTTP || h < 0 || v < 0 || h + 5 > len || v > len || v < h + 5) return len;
  if (m & HTTP_DOMCASE) {
    int up = 1;
    for (int i = v; i < v + pi->host_len && i < len; i++) {
      uint8_t c = buf[i];
      if (c >= 'a' && c <= 'z') { if (up) buf[i] = (uint8_t)(c - 32); up = !up; }
      else if (c >= 'A' && c <= 'Z') { if (!up) buf[i] = (uint8_t)(c + 32); up = !up; }
    }
  }
  if (m & HTTP_HOSTCASE) { buf[h] = 'h'; buf[h + 1] = 'O'; buf[h + 2] = 's'; buf[h + 3] = 'T'; }
  if (m & (HTTP_NOSPACE | HTTP_HOSTTAB)) {
    int want = (m & HTTP_NOSPACE) ? 0 : 1, have = v - (h + 5);
    if (len - have + want <= cap) {
      memmove(buf + h + 5 + want, buf + v, (size_t)(len - v));
      if (want) buf[h + 5] = '\t';
      len += want - have;
      pi->host_off += want - have;
    }
  }
  if ((m & HTTP_METHODEOL) && len + 2 <= cap) {
    memmove(buf + 2, buf, (size_t)len);
    buf[0] = '\r'; buf[1] = '\n';
    len += 2;
    pi->http_hdr_off += 2;
    pi->host_off += 2;
  }
  return len;
}

/* ── random-size segments (Xray's "fragment") ─────────────────────────── */
static uint32_t chop_rand(uint32_t *s) {
  uint32_t x = *s ? *s : 0x9e3779b9u;
  x ^= x << 13; x ^= x >> 17; x ^= x << 5;
  return *s = x;
}
static int send_chopped(sock_t up, const uint8_t *buf, int len, const strategy *st) {
  static _Atomic uint32_t calls = 0;
  uint32_t seed = (uint32_t)now_ms() ^ (uint32_t)(uintptr_t)buf ^ (++calls * 2654435761u);
  int lo = st->chop_min > 0 ? st->chop_min : 1, hi = st->chop_max >= lo ? st->chop_max : lo;
  int off = 0;
  while (off < len) {
    int n = lo + (int)(chop_rand(&seed) % (uint32_t)(hi - lo + 1));
    if (n > len - off) n = len - off;
    if (sock_send_all(up, buf + off, (size_t)n, 0) != 0) return -1;
    off += n;
    if (off < len) {
      sock_wait_sent(up, 10);
      int w = st->chop_wait_min;
      if (st->chop_wait_max > w) w += (int)(chop_rand(&seed) % (uint32_t)(st->chop_wait_max - w + 1));
      if (w > 0) sleep_ms(w);
    }
  }
  return 0;
}

int desync_send_first(sock_t up, int family,
                      uint8_t *payload, int len, int cap,
                      const proto_info *pi, const strategy *st,
                      _Atomic uint64_t *desync_counter) {
  if (len <= 0) return 0;

  static _Atomic int auto_ttl_seq = 0;

  /* Plain HTTP rewrites (http(...)): done first, with the positions moved
   * along, so every position below refers to the bytes that leave. */
  proto_info pi_mut;
  for (int i = 0; i < st->n_ops; i++) {
    if (st->ops[i].kind != OP_HTTP || pi->kind != PROTO_HTTP) continue;
    pi_mut = *pi;
    len = http_rewrite(payload, len, cap, &pi_mut, st->ops[i].offset);
    pi = &pi_mut;
    break;
  }

  /* Optional RFC 7685 TLS ClientHello Padding (OP_TLS_PAD): done before
   * computing split/tlsrec positions, and re-inspected so host_off and
   * tls_record_total remain exact. */
  for (int i = 0; i < st->n_ops; i++) {
    if (st->ops[i].kind != OP_TLS_PAD || pi->kind != PROTO_TLS) continue;
    int pad_n = st->ops[i].offset > 0 ? st->ops[i].offset
                                      : (st->tls_pad_len > 0 ? st->tls_pad_len : 256);
    int nl = tls_pad_client_hello(payload, len, cap, pad_n);
    if (nl > 0) {
      len = nl;
      proto_inspect(payload, (size_t)len, &pi_mut);
      pi = &pi_mut;
    }
    break;
  }

  /* The name's own label, found after HTTP/TLS_PAD rewrites. */
  int sld[2] = { -1, -1 };
  if (pi->host_off >= 0 && pi->host_len > 0 && pi->host_off + pi->host_len <= len)
    sld_span(payload + pi->host_off, pi->host_len, sld);

  /* Optional HTTP Host case-scramble. */
  for (int i = 0; i < st->n_ops; i++) {
    if (st->ops[i].kind == OP_HTTP_CASE && pi->kind == PROTO_HTTP && pi->http_hdr_off >= 0) {
      int o = pi->http_hdr_off;
      if (o + 4 <= len) { payload[o+1] = 'O'; payload[o+3] = 'T'; }
    }
  }

  /* Collect the TCP cut points first, from the untouched payload, so the
   * positions still refer to the names the strategy was written against. */
  int splits[MAX_OPS]; int nsplits = 0; int disorder = 0;
  for (int i = 0; i < st->n_ops; i++) {
    op_kind k = st->ops[i].kind;
    if (k != OP_SPLIT && k != OP_DISORDER) continue;
    int p = resolve_pos(st->ops[i].ref, st->ops[i].offset, len, pi, sld);
    int dup = 0;
    for (int j = 0; j < nsplits; j++) if (splits[j] == p) dup = 1;
    if (!dup && nsplits < MAX_OPS) splits[nsplits++] = p;
    if (k == OP_DISORDER) disorder = 1;
  }

  /* Re-frame the handshake, then move any cut that now sits after the inserted
   * record header. */
  int nrec = 0;
  for (int i = 0; i < st->n_ops; i++) if (st->ops[i].kind == OP_TLSREC) nrec++;
  if (nrec > 1 && pi->kind == PROTO_TLS) {
    int cuts[MAX_OPS]; int nc = 0;
    for (int i = 0; i < st->n_ops; i++) {
      if (st->ops[i].kind != OP_TLSREC) continue;
      int p = resolve_pos(st->ops[i].ref, st->ops[i].offset, len, pi, sld), dup = 0;
      for (int j = 0; j < nc; j++) if (cuts[j] == p) dup = 1;
      if (!dup) cuts[nc++] = p;
    }
    for (int i = 1; i < nc; i++) {        /* insertion sort, descending */
      int v = cuts[i], j = i - 1;
      while (j >= 0 && cuts[j] < v) { cuts[j + 1] = cuts[j]; j--; }
      cuts[j + 1] = v;
    }
    for (int i = 0; i < nc; i++) {
      int nl = tls_split_at(payload, len, cap, cuts[i]);
      if (nl < 0) continue;
      for (int j = 0; j < nsplits; j++) if (splits[j] > cuts[i]) splits[j] += 5;
      len = nl;
    }
  }
  for (int i = 0; i < st->n_ops && nrec == 1; i++) {
    if (st->ops[i].kind != OP_TLSREC || pi->kind != PROTO_TLS) continue;
    int pos = resolve_pos(st->ops[i].ref, st->ops[i].offset, len, pi, sld);
    int nl = tls_insert_record(payload, len, cap, pi->tls_record_total, pos);
    if (nl > 0) {
      for (int j = 0; j < nsplits; j++) if (splits[j] > pos) splits[j] += 5;
      len = nl;
    }
    break;
  }

  /* An out-of-band byte replaces one byte of the name. */
  for (int i = 0; i < st->n_ops; i++) {
    if (st->ops[i].kind != OP_OOB) continue;
    int pos = resolve_pos(st->ops[i].ref, st->ops[i].offset, len, pi, sld);
    int r = send_oob_at(up, payload, len, pos);
    if (desync_counter) (*desync_counter)++;
    if (r == 0) return 0;
    if (r == -1) return -1;
    break;
  }

  /* Resolve effective TTL (supports fake(ttl=auto) / fake(ttl=auto-N)). */
  int effective_ttl = st->fake_ttl;
  if (st->fake_auto_ttl) {
    int seq = atomic_fetch_add(&auto_ttl_seq, 1);
    effective_ttl = desync_resolve_auto_ttl(up, family, st->fake_auto_delta, seq);
  }

  /* A decoy first segment, where the platform can take one back. */
  for (int i = 0; i < st->n_ops; i++) {
    if (st->ops[i].kind != OP_FAKE || !fake_available()) continue;
    int pos = resolve_pos(st->ops[i].ref, st->ops[i].offset, len, pi, sld);
    int done = fake_send_first(up, family, payload, pos, pi,
                               effective_ttl, st->fmode == FAKE_MD5);
    if (done <= 0) break;                 /* could not: fall through to the rest */
    if (desync_counter) (*desync_counter)++;
    if (done < len)
      return sock_send_all(up, payload + done, (size_t)(len - done), 0);
    return 0;
  }

  /* Random-size segments (chop). */
  for (int i = 0; i < st->n_ops; i++) {
    if (st->ops[i].kind != OP_CHOP) continue;
    if (desync_counter) (*desync_counter)++;
    return send_chopped(up, payload, len, st);
  }

  for (int i = 1; i < nsplits; i++) {   /* insertion sort, ascending */
    int v = splits[i], j = i - 1;
    while (j >= 0 && splits[j] > v) { splits[j+1] = splits[j]; j--; }
    splits[j+1] = v;
  }

  /* A strategy of no operations ("none") changes nothing: not counted. */
  if (desync_counter && st->n_ops) (*desync_counter)++;

  int bounds[MAX_OPS + 2]; int nb = 0;
  bounds[nb++] = 0;
  for (int i = 0; i < nsplits; i++)
    if (splits[i] > 0 && splits[i] < len) bounds[nb++] = splits[i];
  bounds[nb++] = len;

  if (nb <= 2) return sock_send_all(up, payload, (size_t)len, 0);

  if (disorder) {
    if (send_disordered(up, family, payload, bounds[0], bounds[1], bounds[2],
                        effective_ttl) != 0) return -1;
    for (int i = 2; i + 1 < nb; i++) {
      if (bounds[i+1] > bounds[i]) {
        sock_wait_sent(up, 10);
        if (sock_send_all(up, payload + bounds[i],
                          (size_t)(bounds[i+1] - bounds[i]), 0) != 0) return -1;
      }
    }
    return 0;
  }

  for (int i = 0; i + 1 < nb; i++) {
    if (bounds[i+1] > bounds[i]) {
      if (sock_send_all(up, payload + bounds[i],
                        (size_t)(bounds[i+1] - bounds[i]), 0) != 0) return -1;
      if (i + 2 < nb) sock_wait_sent(up, 10);
    }
  }
  return 0;
}
