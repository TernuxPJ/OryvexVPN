#ifndef ORYVEX_DESYNC_H
#define ORYVEX_DESYNC_H

#include <stdint.h>
#include "platform.h"
#include "strategy.h"
#include "proto.h"

/* Inject or extend an RFC 7685 TLS Padding Extension (0x0015) inside a TLS
 * ClientHello in place, updating the TLS record length, handshake length, and
 * extensions length accurately. Returns the new length on success, or -1 if
 * buf is not a valid complete ClientHello or the padded record exceeds cap. */
int tls_pad_client_hello(uint8_t *buf, int len, int cap, int pad_bytes);

/* Estimate a safe decoy TTL from an observed peer TTL and hop margin delta.
 * Uses standard initial TTL buckets (64, 128, 255) to compute hop distance
 * and returns (hops - delta) clamped to [1, 15], or -1 if peer_ttl <= 0. */
int desync_estimate_ttl_from_peer(int peer_ttl, int delta);

/* Resolve dynamic auto-TTL for a connected socket: attempts peer hop
 * estimation where available, falling back cleanly to the safe TTL ladder
 * (3 -> 5 -> 7) when peer TTL cannot be inspected without elevated privileges. */
int desync_resolve_auto_ttl(sock_t up, int family, int delta, int attempt_idx);

/* Send the first client payload to the upstream socket applying the strategy.
 * `family` is the upstream address family (for TTL ops). `cap` is the capacity
 * of `payload`, which may be rewritten in place (TLS record fragmentation adds
 * five bytes per extra record; OP_TLS_PAD adds 4 + pad_bytes). Returns 0 on success. */
int desync_send_first(sock_t up, int family,
                      uint8_t *payload, int len, int cap,
                      const proto_info *pi, const strategy *st,
                      _Atomic uint64_t *desync_counter);

#endif
