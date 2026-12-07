# OryvexCore Tor / Towix Engine

`oryvexcore` embeds [Arti](https://gitlab.torproject.org/tpo/core/arti) (`arti-client 0.46`) together with bundled pluggable transports (`lyrebird` for WebTunnel, obfs4, and Snowflake) and a pre-bootstrapped warm consensus cache (`towix-cache`).

## Key Features
- **Towix Mode (`--towix`):** Probes built-in & cached WebTunnel bridges with strict TLS + HTTP 101 verification, rotates 3-bridge batches automatically, and supports 30 top exit countries (`--tor-exit`).
- **Optional Cloudflare Relay (`--towix-relay https://<worker>.workers.dev/?secret=<secret>`):** Rewrites WebTunnel bridge URLs to `https://<worker>.workers.dev/wt/<secret>/<bridge-host>/<bridge-path>` so all WebTunnel traffic travels over Cloudflare Edge on HTTPS port 443. Off by default.
- **Windows 100 ns `FILETIME` Fix (`oryvexcore/vendor/saturating-time`):** Patched `saturating-time 0.4.0` applied via `[patch.crates-io]` in `oryvexcore/Cargo.toml` so `find_limit` terminates cleanly on Windows (`SystemTime` 100 ns ticks) instead of looping infinitely at 15% consensus parsing.
