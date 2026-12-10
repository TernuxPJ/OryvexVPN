#include "../src/cache.h"
#include "../src/platform.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fails = 0;
#define CHECK(cond, msg) do { \
  if (!(cond)) { fprintf(stderr, "FAIL: %s (line %d)\n", msg, __LINE__); fails++; } \
} while (0)

static void test_net_key_deterministic(void) {
  char k1[CACHE_NET_KEY_LEN] = {0};
  char k2[CACHE_NET_KEY_LEN] = {0};
  cache_compute_net_key(k1, sizeof(k1));
  cache_compute_net_key(k2, sizeof(k2));
  CHECK(strncmp(k1, "net_", 4) == 0, "net key starts with net_");
  CHECK(strcmp(k1, k2) == 0, "net key is deterministic");
}

static void test_save_load_and_network_isolation(void) {
  const char *path = "./build_test_strategy_cache.tsv";
  remove_utf8(path);

  /* Network A (e.g. Home Wi-Fi) */
  CHECK(cache_init(path, "net_wifi_home") == 0, "cache_init net A");
  CHECK(cache_record_ok("youtube.com", "tlsrec-midsld", "balanced") == 0, "record youtube on net A");
  CHECK(cache_record_ok("discord.com", "tlspad-tlsrec-midsld", "aggressive") == 0, "record discord on net A");
  CHECK(cache_count_for_net() == 2, "net A has 2 entries");

  /* Switch to Network B (e.g. Mobile LTE) */
  cache_set_net_key("net_mobile_lte");
  char strat[64] = {0}, params[64] = {0};
  CHECK(cache_lookup("youtube.com", strat, sizeof(strat), params, sizeof(params)) == 0,
        "net B must not see net A entries");
  CHECK(cache_record_ok("youtube.com", "split-midsld", "gaming") == 0, "record youtube on net B");
  CHECK(cache_count_for_net() == 1, "net B has 1 entry");

  /* Reload from disk in a fresh cache_init and verify both networks persisted cleanly */
  CHECK(cache_init(path, "net_wifi_home") == 0, "reload net A from disk");
  CHECK(cache_lookup("YouTube.COM", strat, sizeof(strat), params, sizeof(params)) == 1,
        "case-insensitive lookup on net A after reload");
  CHECK(strcmp(strat, "tlsrec-midsld") == 0, "net A youtube strategy preserved");
  CHECK(strcmp(params, "balanced") == 0, "net A youtube params preserved");
  CHECK(cache_hits_total() == 1, "cache_hits incremented");

  cache_set_net_key("net_mobile_lte");
  CHECK(cache_lookup("youtube.com", strat, sizeof(strat), params, sizeof(params)) == 1,
        "lookup on net B after reload");
  CHECK(strcmp(strat, "split-midsld") == 0, "net B youtube strategy preserved");
  CHECK(strcmp(params, "gaming") == 0, "net B youtube params preserved");

  remove_utf8(path);
}

static void test_invalidation_after_two_failures(void) {
  const char *path = "./build_test_strategy_cache_inv.tsv";
  remove_utf8(path);

  CHECK(cache_init(path, "net_isp_x") == 0, "cache_init for invalidation");
  CHECK(cache_record_ok("github.com", "tlsrec-sni-mid", "balanced") == 0, "record github.com");

  char strat[64] = {0};
  CHECK(cache_lookup("github.com", strat, sizeof(strat), NULL, 0) == 1, "initial lookup hits");

  /* 1st failure: still valid */
  CHECK(cache_record_fail("github.com") == 0, "1st fail does not invalidate yet");
  CHECK(cache_lookup("github.com", strat, sizeof(strat), NULL, 0) == 1, "still hits after 1 fail");

  /* 2nd consecutive failure: invalidated */
  CHECK(cache_record_fail("github.com") == 1, "2nd consecutive fail invalidates entry");
  CHECK(cache_lookup("github.com", strat, sizeof(strat), NULL, 0) == 0, "lookup misses after invalidation");
  CHECK(cache_count_for_net() == 0, "count drops to 0 after invalidation");

  /* Re-record and verify a success resets fail_count */
  CHECK(cache_record_ok("github.com", "disorder-sni", "aggressive") == 0, "re-record github.com");
  CHECK(cache_record_fail("github.com") == 0, "1st fail");
  CHECK(cache_record_ok("github.com", "disorder-sni", "aggressive") == 0, "success resets fail_count");
  CHECK(cache_record_fail("github.com") == 0, "fail after reset is 1st fail again");
  CHECK(cache_lookup("github.com", strat, sizeof(strat), NULL, 0) == 1, "still valid after reset+1 fail");

  cache_clear();
  CHECK(cache_count_for_net() == 0, "cache_clear empties entries");
  remove_utf8(path);
}

int main(void) {
  plat_init();
  test_net_key_deterministic();
  test_save_load_and_network_isolation();
  test_invalidation_after_two_failures();
  plat_cleanup();
  if (fails == 0) {
    printf("test_cache: ALL TESTS PASSED\n");
    return 0;
  }
  printf("test_cache: %d TEST(S) FAILED\n", fails);
  return 1;
}
