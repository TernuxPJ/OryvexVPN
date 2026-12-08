#ifndef ORYVEX_CACHE_H
#define ORYVEX_CACHE_H

#include <stddef.h>
#include <stdint.h>

/*
 * Per-network learned strategy cache.
 *
 * Persists winning per-domain DPI bypass strategies keyed by a lightweight
 * network fingerprint (default gateway / local interface hash) so switching
 * between Wi-Fi and mobile data loads the right ISP profile without re-probing.
 * Entries are automatically invalidated after CACHE_MAX_FAILS consecutive
 * failures so the engine re-enters the auto-probe ladder.
 */

#define CACHE_MAX_ENTRIES   512
#define CACHE_NET_KEY_LEN   32
#define CACHE_DOMAIN_LEN    256
#define CACHE_STRAT_LEN     64
#define CACHE_PARAMS_LEN    64
#define CACHE_MAX_FAILS     2

typedef struct {
  char     net_key[CACHE_NET_KEY_LEN];
  char     domain[CACHE_DOMAIN_LEN];
  char     strategy[CACHE_STRAT_LEN];
  char     params[CACHE_PARAMS_LEN];
  uint64_t last_ok_ts;
  int      fail_count;
  int      used;
} strategy_cache_entry;

/* Compute a lightweight, deterministic fingerprint for the current network
 * (default gateway / interface hash). Always writes a non-empty key to out. */
void cache_compute_net_key(char *out, size_t cap);

/* Initialize the strategy cache. path may be NULL/empty for in-memory only;
 * net_key_override may be NULL/empty to auto-compute the network fingerprint.
 * Loads any existing cache entries from path if the file exists. */
int  cache_init(const char *path, const char *net_key_override);

/* Switch the active network key (e.g., on network change or in unit tests).
 * Passing NULL/empty recomputes the current OS network fingerprint. */
void cache_set_net_key(const char *net_key);

/* Current active network key. */
const char *cache_get_net_key(void);

/* Persist all cache entries to the configured cache file (if any).
 * Returns 0 on success (or if no path configured), -1 on I/O error. */
int  cache_save(void);

/* Look up a cached strategy for domain under the current network key.
 * Returns 1 if an active entry (fail_count < CACHE_MAX_FAILS) was found and
 * populates strategy_out / params_out (if non-NULL); returns 0 otherwise. */
int  cache_lookup(const char *domain,
                  char *strategy_out, size_t strat_cap,
                  char *params_out, size_t params_cap);

/* Record a winning strategy for domain under the current network key.
 * Resets fail_count to 0, updates last_ok_ts, and persists if path is set. */
int  cache_record_ok(const char *domain, const char *strategy_name, const char *params);

/* Record a consecutive failure for domain under the current network key.
 * Increments fail_count; once fail_count >= CACHE_MAX_FAILS, invalidates
 * (removes) the entry and returns 1. Returns 0 if still valid or not found. */
int  cache_record_fail(const char *domain);

/* Iterate over all valid entries for the current network key.
 * Callback returns 0 to continue, non-zero to stop early. */
typedef int (*cache_iter_fn)(const strategy_cache_entry *entry, void *ctx);
void cache_for_each_active(cache_iter_fn fn, void *ctx);

/* Number of valid cached strategies for the current network key. */
int      cache_count_for_net(void);

/* Total cache hits served since process start (or cache_clear). */
uint64_t cache_hits_total(void);

/* Clear all cached entries in memory and remove/truncate the cache file. */
void     cache_clear(void);

#endif
