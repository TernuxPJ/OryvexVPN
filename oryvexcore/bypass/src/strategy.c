/* strtok_r is POSIX; expose it under strict -std=c11. */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif
#include "strategy.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <ctype.h>

#ifdef _WIN32
#define strtok_r strtok_s
#endif

static pos_ref parse_ref(const char *s, int *off) {
  *off = 0;
  const char *plus = strpbrk(s, "+-");
  if (plus) *off = atoi(plus);
  if (strncmp(s, "midsld", 6) == 0)  return POS_MIDSLD;
  if (strncmp(s, "endsld", 6) == 0)  return POS_ENDSLD;
  if (strncmp(s, "sld", 3) == 0)     return POS_SLD;
  if (strncmp(s, "sni_mid", 7) == 0) return POS_SNI_MID;
  if (strncmp(s, "sni_end", 7) == 0) return POS_SNI_END;
  if (strncmp(s, "sni", 3) == 0)     return POS_SNI;
  if (strncmp(s, "host", 4) == 0)    return POS_HOST;
  return POS_ABS;
}

int strategy_parse(const char *spec, strategy *out) {
  memset(out, 0, sizeof(*out));
  out->fake_ttl = 4;
  out->fake_auto_ttl = 0;
  out->fake_auto_delta = 2;
  out->fmode = FAKE_TTL;
  out->split_pos = 2;
  out->tls_pad_len = 0;
  strncpy(out->name, "custom", sizeof(out->name) - 1);
  if (!spec || !*spec) return -1;
  /* "none": every connection relayed as it is, encrypted DNS only (the
   * Settings choice "Off"; issue #37). With --auto the engine still starts
   * every connection untouched and tries techniques only on a refusal. */
  if (strcmp(spec, "none") == 0) {
    strncpy(out->name, "none", sizeof(out->name) - 1);
    return 0;
  }

  char tmp[512];
  strncpy(tmp, spec, sizeof(tmp) - 1);
  tmp[sizeof(tmp) - 1] = 0;

  char *cursor = tmp;
  while (cursor && *cursor && out->n_ops < MAX_OPS) {
    char *tok = cursor;
    int depth = 0;
    while (*cursor) {
      if (*cursor == '(') depth++;
      else if (*cursor == ')' && depth > 0) depth--;
      else if (*cursor == ',' && depth == 0) { *cursor++ = '\0'; break; }
      cursor++;
    }
    while (isspace((unsigned char)*tok)) tok++;
    char args[128] = {0};
    char *lp = strchr(tok, '(');
    if (lp) {
      *lp = 0;
      char *rp = strchr(lp + 1, ')');
      if (rp) *rp = 0;
      strncpy(args, lp + 1, sizeof(args) - 1);
    }
    strat_op op;
    memset(&op, 0, sizeof(op));

    if (strcmp(tok, "split") == 0)        op.kind = OP_SPLIT;
    else if (strcmp(tok, "disorder") == 0) op.kind = OP_DISORDER;
    else if (strcmp(tok, "fake") == 0)     op.kind = OP_FAKE;
    else if (strcmp(tok, "httpcase") == 0) op.kind = OP_HTTP_CASE;
    else if (strcmp(tok, "tlsrec") == 0)   op.kind = OP_TLSREC;
    else if (strcmp(tok, "oob") == 0)      op.kind = OP_OOB;
    else if (strcmp(tok, "chop") == 0)     op.kind = OP_CHOP;
    else if (strcmp(tok, "http") == 0)     op.kind = OP_HTTP;
    else if (strcmp(tok, "tlspad") == 0)   op.kind = OP_TLS_PAD;
    else continue;

    if (op.kind == OP_FAKE) {
      char *t = strstr(args, "ttl=");
      if (t) {
        const char *tv = t + 4;
        if (strncmp(tv, "auto", 4) == 0) {
          out->fake_auto_ttl = 1;
          out->fake_auto_delta = 2;
          out->fake_ttl = 3; /* safe fallback base */
          if (tv[4] == '-') {
            int d = atoi(tv + 5);
            if (d < 1) d = 1;
            if (d > 16) d = 16;
            out->fake_auto_delta = d;
          }
        } else {
          out->fake_auto_ttl = 0;
          out->fake_ttl = atoi(tv);
        }
      }
      if (strstr(args, "badsum")) out->fmode = FAKE_BADSUM;
      if (strstr(args, "md5"))    out->fmode = FAKE_MD5;
      /* Everything but the last byte, so the filter reads a whole decoy
       * request. A negative absolute position counts back from the end. */
      op.ref = POS_ABS;
      op.offset = -1;
      { char *at = strstr(args, "pos=");
        if (at) op.offset = atoi(at + 4); }
    } else if (op.kind == OP_TLS_PAD) {
      int pad = args[0] ? atoi(args) : 256;
      if (pad < 16) pad = 16;
      if (pad > 2048) pad = 2048;
      out->tls_pad_len = pad;
      op.offset = pad;
    } else if (op.kind == OP_CHOP) {
      /* chop(MIN-MAX) or chop(MIN-MAX:WMIN-WMAX): segments of MIN..MAX
       * bytes, each followed by a pause of WMIN..WMAX ms (Xray's fragment
       * "length" and "interval"). A single number is a fixed size or pause.
       * Kept sane: at least one byte, at most 1400, a pause of at most 100
       * ms, so a ClientHello never takes long to leave. */
      int a = 0, b = 0, wa = 0, wb = 0;
      /* ':' rather than '/': what remote settings allow in a technique. */
      char *colon = strchr(args, ':');
      if (colon) { *colon = 0; if (sscanf(colon + 1, "%d-%d", &wa, &wb) < 2) wb = wa; }
      if (sscanf(args, "%d-%d", &a, &b) < 2) b = a;
      if (a < 1) a = 1;
      if (b < a) b = a;
      if (b > 1400) b = 1400;
      if (a > b) a = b;
      if (wa < 0) wa = 0;
      if (wb < wa) wb = wa;
      if (wb > 100) wb = 100;
      if (wa > wb) wa = wb;
      out->chop_min = a; out->chop_max = b; out->chop_wait_min = wa; out->chop_wait_max = wb;
    } else if (op.kind == OP_HTTP) {
      /* http(hostcase+domcase+hosttab+nospace+methodeol): which rewrites,
       * joined with '+' (a comma ends the operation). */
      int m = 0;
      if (strstr(args, "hostcase"))  m |= HTTP_HOSTCASE;
      if (strstr(args, "domcase"))   m |= HTTP_DOMCASE;
      if (strstr(args, "hosttab"))   m |= HTTP_HOSTTAB;
      if (strstr(args, "nospace"))   m |= HTTP_NOSPACE;
      if (strstr(args, "methodeol")) m |= HTTP_METHODEOL;
      if (!m) continue;
      op.offset = m;
    } else if (op.kind == OP_TLSREC || op.kind == OP_OOB) {
      op.ref = parse_ref(args, &op.offset);
      if (op.ref == POS_ABS && args[0]) op.offset = atoi(args);
    } else if (op.kind == OP_SPLIT || op.kind == OP_DISORDER) {
      op.ref = parse_ref(args, &op.offset);
      if (op.ref == POS_ABS && args[0]) op.offset = atoi(args);
    }
    out->ops[out->n_ops++] = op;
  }
  return out->n_ops > 0 ? 0 : -1;
}

/* Presets ordered most-universal first. These mirror the techniques that work
 * against real-world DPI (split at SNI, disorder, fakes at low TTL, TLS padding). */
static strategy PRESETS[STRATEGY_MAX_PRESETS];
static int N_PRESETS = 0;
static bypass_profile g_profile = PROFILE_BALANCED;
static int PROFILE_ORDER[3][STRATEGY_MAX_PRESETS];
static int PROFILE_COUNT[3];
static int PROFILE_READY = 0;

static void add(const char *name, const char *spec) {
  if (N_PRESETS >= (int)(sizeof(PRESETS) / sizeof(PRESETS[0]))) return;
  strategy_parse(spec, &PRESETS[N_PRESETS]);
  strncpy(PRESETS[N_PRESETS].name, name, sizeof(PRESETS[N_PRESETS].name) - 1);
  N_PRESETS++;
}

static int find_preset_idx(const char *name) {
  for (int i = 0; i < N_PRESETS; i++) {
    if (strcmp(PRESETS[i].name, name) == 0) return i;
  }
  return -1;
}

static void build_profile_order(int prof, const char *const *priority_names, int include_chop) {
  int used[STRATEGY_MAX_PRESETS];
  memset(used, 0, sizeof(used));
  int k = 0;
  if (priority_names) {
    for (int i = 0; priority_names[i]; i++) {
      int idx = find_preset_idx(priority_names[i]);
      if (idx >= 0 && !used[idx] && k < N_PRESETS) {
        PROFILE_ORDER[prof][k++] = idx;
        used[idx] = 1;
      }
    }
  }
  for (int i = 0; i < N_PRESETS && k < N_PRESETS; i++) {
    if (used[i]) continue;
    if (!include_chop) {
      int has_chop = 0;
      for (int op = 0; op < PRESETS[i].n_ops; op++) {
        if (PRESETS[i].ops[op].kind == OP_CHOP) { has_chop = 1; break; }
      }
      if (has_chop) continue;
    }
    PROFILE_ORDER[prof][k++] = i;
  }
  PROFILE_COUNT[prof] = k;
}

static void ensure_presets(void) {
  if (N_PRESETS) return;
  add("tlsrec-sni-mid",       "tlsrec(sni_mid)");
  add("tlsrec-sni",           "tlsrec(sni+1)");
  add("split-tlsrec",         "split(1),tlsrec(sni+1)");
  add("split-disorder-tlsrec","split(1),disorder(sni+3),tlsrec(sni+1)");
  add("disorder-tlsrec",      "disorder(sni+1),tlsrec(sni+1)");
  add("tlsrec-sni-end",       "tlsrec(sni_end-1)");
  add("split-sni",            "split(sni)");
  add("disorder-sni",         "disorder(sni)");
  add("oob-tlsrec",           "oob(sni+1),tlsrec(sni+1)");
  add("oob-sni",              "oob(sni+1)");
  add("split-sni-mid",        "split(sni_mid)");
  add("disorder-sni-mid",     "disorder(sni_mid)");
  add("split-disorder",       "split(1),disorder(sni)");
  add("split2",               "split(2)");
  add("disorder2",            "disorder(2)");
  add("split-sni-end",        "split(sni_end)");
  add("multisplit",           "split(1),split(sni_mid),split(sni_end)");
  add("multidisorder",        "disorder(1),disorder(sni_mid),disorder(sni_end)");
  add("multisplit-tlsrec",    "split(1),split(sni_mid),tlsrec(sni+1)");
  add("fake-decoy",           "fake(md5,ttl=auto-2)");
  add("oob-tlsrec-end",       "oob(1),tlsrec(sni_end-5)");
  add("split-tlsrec-end",     "split(1),tlsrec(sni_end-5)");
  add("tlsrec-midsld",        "tlsrec(midsld)");
  add("http-tricks",          "http(hostcase+domcase+nospace),split(sni_mid)");
  /* New high-evasion presets for Aggressive & Gaming profiles. */
  add("tlspad-tlsrec-midsld", "tlspad(256),tlsrec(midsld),split(midsld)");
  add("chop-micro",           "tlspad(128),chop(16-48:1-4)");
  add("split-midsld",         "split(midsld)");

  static const char *const AGGRESSIVE_TOP[] = {
    "tlsrec-midsld",
    "tlspad-tlsrec-midsld",
    "chop-micro",
    "disorder-sni",
    "split-disorder-tlsrec",
    "multisplit-tlsrec",
    "fake-decoy",
    NULL
  };
  static const char *const GAMING_TOP[] = {
    "split-midsld",
    "split-sni-mid",
    "tlsrec-midsld",
    "tlsrec-sni-mid",
    "split-sni",
    NULL
  };

  build_profile_order(PROFILE_BALANCED, NULL, 0);
  build_profile_order(PROFILE_AGGRESSIVE, AGGRESSIVE_TOP, 1);
  build_profile_order(PROFILE_GAMING, GAMING_TOP, 0);
  PROFILE_READY = 1;
}

void strategy_set_profile(bypass_profile p) {
  if (p != PROFILE_BALANCED && p != PROFILE_AGGRESSIVE && p != PROFILE_GAMING) {
    p = PROFILE_BALANCED;
  }
  g_profile = p;
}

bypass_profile strategy_get_profile(void) {
  return g_profile;
}

const char *strategy_profile_name(bypass_profile p) {
  switch (p) {
    case PROFILE_AGGRESSIVE: return "aggressive";
    case PROFILE_GAMING:     return "gaming";
    case PROFILE_BALANCED:
    default:                 return "balanced";
  }
}

int strategy_parse_profile(const char *s, bypass_profile *out) {
  if (!s || !out) return -1;
  if (strcmp(s, "balanced") == 0)   { *out = PROFILE_BALANCED;   return 0; }
  if (strcmp(s, "aggressive") == 0) { *out = PROFILE_AGGRESSIVE; return 0; }
  if (strcmp(s, "gaming") == 0)     { *out = PROFILE_GAMING;     return 0; }
  return -1;
}

int strategy_preset_count(void) { ensure_presets(); return PROFILE_READY ? PROFILE_COUNT[(int)g_profile] : N_PRESETS; }

static strategy RAW[STRATEGY_MAX_RAW];
static int N_RAW = 0;

static void add_raw(const char *name, const char *spec) {
  if (N_RAW >= STRATEGY_MAX_RAW) return;
  strategy_parse(spec, &RAW[N_RAW]);
  strncpy(RAW[N_RAW].name, name, sizeof(RAW[N_RAW].name) - 1);
  N_RAW++;
}

static void ensure_raw(void) {
  if (N_RAW) return;
  add_raw("raw-split1",      "split(1)");
  add_raw("raw-disorder1",   "disorder(1)");
  add_raw("raw-multisplit",  "split(1),split(8),split(32),split(56)");
  add_raw("raw-disorder32",  "disorder(32)");
  add_raw("raw-fake",        "fake(md5,ttl=auto-2)");
}

int strategy_raw_count(void) { ensure_raw(); return N_RAW; }
const strategy *strategy_raw(int i) {
  ensure_raw();
  if (i < 0 || i >= N_RAW) return &RAW[0];
  return &RAW[i];
}
const strategy *strategy_preset(int i) {
  ensure_presets();
  int cnt = PROFILE_READY ? PROFILE_COUNT[(int)g_profile] : N_PRESETS;
  if (i < 0 || i >= cnt) return &PRESETS[0];
  if (PROFILE_READY) {
    int idx = PROFILE_ORDER[(int)g_profile][i];
    if (idx >= 0 && idx < N_PRESETS) return &PRESETS[idx];
  }
  return &PRESETS[i];
}
