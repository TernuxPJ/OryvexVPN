#include "cache.h"
#include "platform.h"
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
  #include <iphlpapi.h>
#endif

static strategy_cache_entry g_entries[CACHE_MAX_ENTRIES];
static char     g_cache_path[512];
static char     g_net_key[CACHE_NET_KEY_LEN] = "net_default";
static mutex_t  g_cache_mx;
static int      g_cache_mx_init = 0;
static _Atomic uint64_t g_cache_hits = 0;

static void ensure_mx(void) {
  if (!g_cache_mx_init) {
    mutex_init(&g_cache_mx);
    g_cache_mx_init = 1;
  }
}

static uint64_t fnv1a_update(uint64_t h, const void *data, size_t n) {
  const uint8_t *p = (const uint8_t *)data;
  for (size_t i = 0; i < n; i++) {
    h ^= (uint64_t)p[i];
    h *= 1099511628211ULL;
  }
  return h;
}

static void lowercase_copy(const char *src, char *dst, size_t cap) {
  if (!dst || cap == 0) return;
  if (!src) { dst[0] = '\0'; return; }
  size_t i = 0;
  for (; src[i] && i + 1 < cap; i++) {
    unsigned char c = (unsigned char)src[i];
    dst[i] = (char)tolower(c);
  }
  dst[i] = '\0';
}

/* Sanitize a field so it never contains tabs or newlines in the TSV file. */
static void sanitize_field(const char *src, char *dst, size_t cap) {
  if (!dst || cap == 0) return;
  if (!src) { dst[0] = '\0'; return; }
  size_t i = 0, j = 0;
  for (; src[i] && j + 1 < cap; i++) {
    unsigned char c = (unsigned char)src[i];
    if (c == '\t' || c == '\r' || c == '\n') continue;
    dst[j++] = (char)c;
  }
  dst[j] = '\0';
}

void cache_compute_net_key(char *out, size_t cap) {
  if (!out || cap == 0) return;
  uint64_t h = 14695981039346656037ULL;
  int got_signal = 0;

#ifdef __linux__
  /* Read default gateway + interface from /proc/net/route (destination == 00000000). */
  FILE *f = fopen("/proc/net/route", "r");
  if (f) {
    char line[256];
    if (fgets(line, sizeof(line), f)) {
      while (fgets(line, sizeof(line), f)) {
        char iface[64];
        unsigned long dest = 0, gw = 0, flags = 0;
        if (sscanf(line, "%63s %lx %lx %lx", iface, &dest, &gw, &flags) == 4) {
          if (dest == 0 && (flags & 0x1)) {
            h = fnv1a_update(h, iface, strlen(iface));
            h = fnv1a_update(h, &gw, sizeof(gw));
            got_signal = 1;
          }
        }
      }
    }
    fclose(f);
  }
#elif defined(_WIN32)
  /* Best IPv4 route toward a public destination (1.1.1.1) gives interface + next-hop gateway. */
  MIB_IPFORWARDROW row;
  memset(&row, 0, sizeof(row));
  DWORD dst_ip = htonl(0x01010101u);
  if (GetBestRoute(dst_ip, 0, &row) == NO_ERROR) {
    h = fnv1a_update(h, &row.dwForwardIfIndex, sizeof(row.dwForwardIfIndex));
    h = fnv1a_update(h, &row.dwForwardNextHop, sizeof(row.dwForwardNextHop));
    got_signal = 1;
  }
#endif

  /* Portable fallback: UDP connect trick (no packet sent) to learn the local
   * egress IP chosen by the OS routing table for public internet traffic. */
  if (!got_signal) {
    sock_t s = socket(AF_INET, SOCK_DGRAM, 0);
    if (s != SOCK_INVALID) {
      struct sockaddr_in dst;
      memset(&dst, 0, sizeof(dst));
      dst.sin_family = AF_INET;
      dst.sin_port = htons(53);
      inet_pton(AF_INET, "1.1.1.1", &dst.sin_addr);
      if (connect(s, (struct sockaddr *)&dst, sizeof(dst)) == 0) {
        struct sockaddr_in local;
        socklen_t ll = (socklen_t)sizeof(local);
        if (getsockname(s, (struct sockaddr *)&local, &ll) == 0) {
          h = fnv1a_update(h, &local.sin_addr, sizeof(local.sin_addr));
          got_signal = 1;
        }
      }
      sock_close(s);
    }
  }

  if (!got_signal) {
    const char *fallback = "local-default";
    h = fnv1a_update(h, fallback, strlen(fallback));
  }

  snprintf(out, cap, "net_%016llx", (unsigned long long)h);
}

/* Caller holds g_cache_mx. */
static int find_slot_locked(const char *net_key, const char *domain) {
  for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
    if (g_entries[i].used &&
        strcmp(g_entries[i].net_key, net_key) == 0 &&
        strcmp(g_entries[i].domain, domain) == 0) {
      return i;
    }
  }
  return -1;
}

/* Caller holds g_cache_mx. */
static int save_locked(void) {
  if (g_cache_path[0] == '\0') return 0;

  char tmp_path[540];
  snprintf(tmp_path, sizeof(tmp_path), "%s.tmp", g_cache_path);
  FILE *f = fopen_utf8(tmp_path, "wb");
  int used_tmp = 1;
  if (!f) {
    f = fopen_utf8(g_cache_path, "wb");
    used_tmp = 0;
  }
  if (!f) return -1;

  fprintf(f, "# oryvex-bypass strategy cache v1\n");
  for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
    const strategy_cache_entry *e = &g_entries[i];
    if (!e->used || e->fail_count >= CACHE_MAX_FAILS) continue;
    fprintf(f, "%s\t%s\t%s\t%s\t%llu\t%d\n",
            e->net_key,
            e->domain,
            e->strategy,
            e->params[0] ? e->params : "-",
            (unsigned long long)e->last_ok_ts,
            e->fail_count);
  }
  int err = ferror(f);
  if (fclose(f) != 0 || err) {
    if (used_tmp) remove_utf8(tmp_path);
    return -1;
  }
  if (used_tmp) {
    /* On Windows rename fails if destination exists; remove first. */
#ifdef _WIN32
    remove_utf8(g_cache_path);
#endif
    if (rename(tmp_path, g_cache_path) != 0) {
      /* Fallback: write directly. */
      remove_utf8(tmp_path);
      FILE *f2 = fopen_utf8(g_cache_path, "wb");
      if (!f2) return -1;
      fprintf(f2, "# oryvex-bypass strategy cache v1\n");
      for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
        const strategy_cache_entry *e = &g_entries[i];
        if (!e->used || e->fail_count >= CACHE_MAX_FAILS) continue;
        fprintf(f2, "%s\t%s\t%s\t%s\t%llu\t%d\n",
                e->net_key, e->domain, e->strategy,
                e->params[0] ? e->params : "-",
                (unsigned long long)e->last_ok_ts, e->fail_count);
      }
      fclose(f2);
    }
  }
  return 0;
}

/* Caller holds g_cache_mx. */
static void load_locked(void) {
  if (g_cache_path[0] == '\0') return;
  FILE *f = fopen_utf8(g_cache_path, "rb");
  if (!f) return;

  char line[1024];
  while (fgets(line, sizeof(line), f)) {
    size_t len = strlen(line);
    while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) line[--len] = '\0';
    if (len == 0 || line[0] == '#') continue;

    /* Split 6 tab-separated fields: net_key, domain, strategy, params, ts, fails. */
    char *fields[6] = { NULL };
    int nf = 0;
    char *p = line;
    fields[nf++] = p;
    while (*p && nf < 6) {
      if (*p == '\t') {
        *p = '\0';
        fields[nf++] = p + 1;
      }
      p++;
    }
    if (nf < 6) continue;
    if (!fields[0][0] || !fields[1][0] || !fields[2][0]) continue;

    int fails = atoi(fields[5]);
    if (fails < 0) fails = 0;
    if (fails >= CACHE_MAX_FAILS) continue;

    uint64_t ts = (uint64_t)strtoull(fields[4], NULL, 10);
    char dom[CACHE_DOMAIN_LEN];
    lowercase_copy(fields[1], dom, sizeof(dom));

    int idx = find_slot_locked(fields[0], dom);
    if (idx < 0) {
      for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
        if (!g_entries[i].used) { idx = i; break; }
      }
    }
    if (idx < 0) break;

    strategy_cache_entry *e = &g_entries[idx];
    memset(e, 0, sizeof(*e));
    sanitize_field(fields[0], e->net_key, sizeof(e->net_key));
    sanitize_field(dom, e->domain, sizeof(e->domain));
    sanitize_field(fields[2], e->strategy, sizeof(e->strategy));
    if (strcmp(fields[3], "-") != 0) {
      sanitize_field(fields[3], e->params, sizeof(e->params));
    }
    e->last_ok_ts = ts;
    e->fail_count = fails;
    e->used = 1;
  }
  fclose(f);
}

int cache_init(const char *path, const char *net_key_override) {
  ensure_mx();
  mutex_lock(&g_cache_mx);
  memset(g_entries, 0, sizeof(g_entries));
  atomic_store(&g_cache_hits, 0);

  if (path && path[0]) {
    snprintf(g_cache_path, sizeof(g_cache_path), "%s", path);
  } else {
    g_cache_path[0] = '\0';
  }

  if (net_key_override && net_key_override[0]) {
    sanitize_field(net_key_override, g_net_key, sizeof(g_net_key));
  } else {
    cache_compute_net_key(g_net_key, sizeof(g_net_key));
  }

  load_locked();
  mutex_unlock(&g_cache_mx);
  return 0;
}

void cache_set_net_key(const char *net_key) {
  ensure_mx();
  mutex_lock(&g_cache_mx);
  if (net_key && net_key[0]) {
    sanitize_field(net_key, g_net_key, sizeof(g_net_key));
  } else {
    cache_compute_net_key(g_net_key, sizeof(g_net_key));
  }
  mutex_unlock(&g_cache_mx);
}

const char *cache_get_net_key(void) {
  return g_net_key;
}

int cache_save(void) {
  ensure_mx();
  mutex_lock(&g_cache_mx);
  int rc = save_locked();
  mutex_unlock(&g_cache_mx);
  return rc;
}

int cache_lookup(const char *domain,
                 char *strategy_out, size_t strat_cap,
                 char *params_out, size_t params_cap) {
  if (!domain || !domain[0]) return 0;
  ensure_mx();
  char dom[CACHE_DOMAIN_LEN];
  lowercase_copy(domain, dom, sizeof(dom));

  mutex_lock(&g_cache_mx);
  int idx = find_slot_locked(g_net_key, dom);
  if (idx < 0 || g_entries[idx].fail_count >= CACHE_MAX_FAILS) {
    mutex_unlock(&g_cache_mx);
    return 0;
  }
  if (strategy_out && strat_cap > 0) {
    snprintf(strategy_out, strat_cap, "%s", g_entries[idx].strategy);
  }
  if (params_out && params_cap > 0) {
    snprintf(params_out, params_cap, "%s", g_entries[idx].params);
  }
  mutex_unlock(&g_cache_mx);
  atomic_fetch_add(&g_cache_hits, 1);
  return 1;
}

int cache_record_ok(const char *domain, const char *strategy_name, const char *params) {
  if (!domain || !domain[0] || !strategy_name || !strategy_name[0]) return -1;
  ensure_mx();
  char dom[CACHE_DOMAIN_LEN];
  lowercase_copy(domain, dom, sizeof(dom));

  mutex_lock(&g_cache_mx);
  int idx = find_slot_locked(g_net_key, dom);
  if (idx < 0) {
    int victim = 0;
    uint64_t oldest = (uint64_t)-1;
    for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
      if (!g_entries[i].used) { idx = i; break; }
      if (g_entries[i].last_ok_ts < oldest) {
        oldest = g_entries[i].last_ok_ts;
        victim = i;
      }
    }
    if (idx < 0) idx = victim;
  }

  strategy_cache_entry *e = &g_entries[idx];
  memset(e, 0, sizeof(*e));
  snprintf(e->net_key, sizeof(e->net_key), "%s", g_net_key);
  sanitize_field(dom, e->domain, sizeof(e->domain));
  sanitize_field(strategy_name, e->strategy, sizeof(e->strategy));
  if (params && params[0]) sanitize_field(params, e->params, sizeof(e->params));
  e->last_ok_ts = now_ms();
  e->fail_count = 0;
  e->used = 1;

  int rc = save_locked();
  mutex_unlock(&g_cache_mx);
  return rc;
}

int cache_record_fail(const char *domain) {
  if (!domain || !domain[0]) return 0;
  ensure_mx();
  char dom[CACHE_DOMAIN_LEN];
  lowercase_copy(domain, dom, sizeof(dom));

  int invalidated = 0;
  mutex_lock(&g_cache_mx);
  int idx = find_slot_locked(g_net_key, dom);
  if (idx >= 0) {
    g_entries[idx].fail_count++;
    if (g_entries[idx].fail_count >= CACHE_MAX_FAILS) {
      memset(&g_entries[idx], 0, sizeof(g_entries[idx]));
      invalidated = 1;
    }
    save_locked();
  }
  mutex_unlock(&g_cache_mx);
  return invalidated;
}

void cache_for_each_active(cache_iter_fn fn, void *ctx) {
  if (!fn) return;
  ensure_mx();
  /* Snapshot active entries under the lock, then release g_cache_mx before invoking
   * the callback so callbacks cannot re-enter g_cache_mx and self-deadlock on Linux/Android. */
  strategy_cache_entry *snap = (strategy_cache_entry *)malloc(sizeof(strategy_cache_entry) * CACHE_MAX_ENTRIES);
  if (!snap) return;
  int count = 0;
  mutex_lock(&g_cache_mx);
  for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
    const strategy_cache_entry *e = &g_entries[i];
    if (!e->used || e->fail_count >= CACHE_MAX_FAILS) continue;
    if (strcmp(e->net_key, g_net_key) != 0) continue;
    snap[count++] = *e;
  }
  mutex_unlock(&g_cache_mx);
  for (int i = 0; i < count; i++) {
    if (fn(&snap[i], ctx) != 0) break;
  }
  free(snap);
}

int cache_count_for_net(void) {
  ensure_mx();
  int count = 0;
  mutex_lock(&g_cache_mx);
  for (int i = 0; i < CACHE_MAX_ENTRIES; i++) {
    if (g_entries[i].used &&
        g_entries[i].fail_count < CACHE_MAX_FAILS &&
        strcmp(g_entries[i].net_key, g_net_key) == 0) {
      count++;
    }
  }
  mutex_unlock(&g_cache_mx);
  return count;
}

uint64_t cache_hits_total(void) {
  return atomic_load(&g_cache_hits);
}

void cache_clear(void) {
  ensure_mx();
  mutex_lock(&g_cache_mx);
  memset(g_entries, 0, sizeof(g_entries));
  atomic_store(&g_cache_hits, 0);
  if (g_cache_path[0]) {
    remove_utf8(g_cache_path);
  }
  mutex_unlock(&g_cache_mx);
}
