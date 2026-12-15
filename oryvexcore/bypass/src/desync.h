#ifndef SHROUDLY_DESYNC_H
#include <stdint.h>
#define SHROUDLY_DESYNC_H

#include "platform.h"
#include "strategy.h"
#include "proto.h"

/* Send the first client payload to the upstream socket applying the strategy.
 * `family` is the upstream address family (for TTL ops). `cap` is the capacity
 * of `payload`, which may be rewritten in place (TLS record fragmentation adds
 * five bytes per extra record). Returns 0 on success. */
int tls_pad_client_hello(uint8_t *buf, int len, int cap, int pad_bytes);
int desync_estimate_ttl_from_peer(int peer_ttl, int delta);
int desync_resolve_auto_ttl(sock_t up, int family, int delta, int attempt_idx);

int desync_send_first(sock_t up, int family,
                      uint8_t *payload, int len, int cap,
                      const proto_info *pi, const strategy *st,
                      _Atomic uint64_t *desync_counter);

#endif
