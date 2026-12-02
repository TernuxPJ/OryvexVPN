# Towix Core Data (`oryvexcore/tor`)

Bundled exit-node and bridge configuration files that ship with **Towix Core** inside `oryvexcore`.

| File | Description |
| :--- | :--- |
| `exit-nodes.txt` | Snapshot of verified Towix Core exit addresses (one IP per line). |

## Architecture

Towix Core is compiled directly into `oryvexcore` as a native Rust multi-hop client alongside bundled HTTPS-disguised transport binaries on Windows and Android:

- `../src/tor.rs` — Towix Core multi-hop client, exit-node ping probing, and adaptive failover
- `../src/tor_exits.rs` — Exit-country selection (`auto` / `fastest` / 76+ countries) and local caching
- `../src/bridges.rs` — Parallel bridge reachability probing, fast-resume cache, and transport batch rotation
