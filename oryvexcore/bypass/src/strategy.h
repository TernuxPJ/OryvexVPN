#ifndef ORYVEX_STRATEGY_H
#define ORYVEX_STRATEGY_H

#include <stddef.h>
#include <stdint.h>

/* A desync strategy is a small ordered list of operations applied to the first
 * client payload (the TLS ClientHello or HTTP request). Everything is done with
 * ordinary socket sends — no raw sockets, no driver — so it runs on any OS. */

typedef enum {
  OP_NONE = 0,
  OP_SPLIT,        /* split into two sends at a computed position */
  OP_DISORDER,     /* like split but send the 2nd part first      */
  OP_FAKE,         /* send a decoy packet (low TTL / bad data) before the real one */
  OP_HTTP_CASE,    /* rewrite Host -> hOsT for plain HTTP          */
  OP_TLSREC,       /* re-frame the ClientHello as two TLS records   */
  OP_OOB,          /* one byte as TCP urgent data                  */
  OP_CHOP,         /* the whole first payload in random-size segments,
                    * with an optional random pause between them (Xray's
                    * "fragment"); see desync.c */
  OP_HTTP,         /* plain HTTP request rewrites the RFC allows (tpws's
                    * hostcase, domcase, hosttab, hostnospace, methodeol);
                    * see desync.c */
  OP_TLS_PAD       /* inject or extend RFC 7685 TLS Padding Extension (0x0015)
                    * inside the ClientHello to push SNI past stateless DPI
                    * inspection windows and disrupt ClientHello size fingerprints */
} op_kind;

/* OP_HTTP's rewrites, as bits of strat_op.offset. */
#define HTTP_HOSTCASE   0x01  /* "Host:" written "hOsT:" (mixed: a filter that
                               * matches "Host:" often matches "host:" too) */
#define HTTP_DOMCASE    0x02  /* the host name in mixed case: ExAmPlE.CoM */
#define HTTP_HOSTTAB    0x04  /* a tab, not a space, after "Host:" (some servers
                               * answer 400: never in a preset) */
#define HTTP_NOSPACE    0x08  /* no space after "Host:" */
#define HTTP_METHODEOL  0x10  /* an empty line (CRLF) before the request line
                               * (some servers answer 400: never in a preset) */

/* Where to split, relative to the detected marker. */
typedef enum {
  POS_ABS = 0,   /* absolute byte offset from start of payload */
  POS_SNI,       /* at the SNI / Host value start              */
  POS_SNI_MID,   /* in the middle of the SNI / Host value      */
  POS_SNI_END,   /* just after the SNI / Host value            */
  POS_HOST,      /* at the HTTP Host header name               */
  /* The name's own label, the one before its public suffix ("googlevideo"
   * in rr3---sn-x.googlevideo.com, "example" in www.example.co.uk): where
   * it starts, its middle, just after it (sld, midsld, endsld). A cut in the
   * middle of the name (sni_mid) of a long CDN name falls in the subdomain
   * and leaves the domain a filter looks for whole. */
  POS_SLD,
  POS_MIDSLD,
  POS_ENDSLD
} pos_ref;

typedef struct {
  op_kind kind;
  pos_ref ref;
  int     offset;  /* signed offset added to the reference position */
} strat_op;

#define MAX_OPS 8

typedef enum { FAKE_TTL = 0, FAKE_BADSUM = 1, FAKE_TTL_BADSEQ = 2, FAKE_MD5 = 3 } fake_mode;

typedef enum {
  PROFILE_BALANCED   = 0,  /* default universal auto-probe order */
  PROFILE_AGGRESSIVE = 1,  /* prioritizes tlspad, tlsrec(midsld), chop, disorder(sni) */
  PROFILE_GAMING     = 2   /* prioritizes 0ms split(midsld) and low-latency TCP cuts */
} bypass_profile;

typedef struct {
  char      name[32];
  strat_op  ops[MAX_OPS];
  int       n_ops;
  int       fake_ttl;        /* fixed TTL used for OP_FAKE decoy packets */
  int       fake_auto_ttl;   /* 1 when ttl=auto or ttl=auto-N is specified */
  int       fake_auto_delta; /* hop margin subtracted from estimated server distance */
  fake_mode fmode;
  int       split_pos;       /* default absolute split for payloads with no marker */
  int       tls_pad_len;     /* OP_TLS_PAD: padding bytes to inject/extend (RFC 7685) */
  /* OP_CHOP: segment sizes and the pause between segments, each a range
   * picked from at random per segment (bytes; milliseconds, 0 for none). */
  int       chop_min, chop_max, chop_wait_min, chop_wait_max;
} strategy;

/* Parse a strategy string, e.g. "fake(ttl=auto-2),tlspad(256),split(sni)".
 * Returns 0 on success. */
int strategy_parse(const char *spec, strategy *out);

/* Selectable auto-probe profile (balanced, aggressive, gaming). */
void            strategy_set_profile(bypass_profile p);
bypass_profile  strategy_get_profile(void);
const char     *strategy_profile_name(bypass_profile p);
int             strategy_parse_profile(const char *s, bypass_profile *out);

/* Built-in presets, indexed 0..strategy_preset_count()-1, ordered according to
 * the active bypass_profile. Used by auto-probe. There are never more than
 * STRATEGY_MAX_PRESETS of them, which is what lets the engine size its attempt
 * ladder to hold every one. */
#define STRATEGY_MAX_PRESETS 32
int             strategy_preset_count(void);
const strategy *strategy_preset(int i);

/* Techniques for a stream whose first payload is neither a TLS ClientHello
 * nor an HTTP request (MTProto, other obfuscated or custom protocols, games):
 * there is no name to cut around, so they cut at fixed places early in the
 * payload, where a filter that recognises a protocol by its first bytes
 * looks. Every one of them leaves the bytes the server receives exactly as
 * they were — only how they are cut into segments changes — so using one on
 * a connection that did not need it costs nothing. Their names start with
 * "raw-", which no technique of the list above does. */
#define STRATEGY_MAX_RAW 8
int             strategy_raw_count(void);
const strategy *strategy_raw(int i);

#endif
