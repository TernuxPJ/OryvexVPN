use std::net::SocketAddr;
use std::path::PathBuf;

use crate::error::{OryvexCoreError, Result};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Mode {
    Off,
    Chain,
    Reverse,
    Only,
}

impl Mode {
    pub fn label(self) -> &'static str {
        match self {
            Mode::Off => "off",
            Mode::Chain => "tor through the tunnel",
            Mode::Reverse => "the tunnel through tor",
            Mode::Only => "tor alone",
        }
    }
}

pub fn mode() -> Mode {
    let raw = match std::env::var("ORYVEXCORE_TOR") {
        Ok(value) => value.trim().to_lowercase(),
        Err(_) => return Mode::Off,
    };

    match raw.as_str() {
        "" | "0" | "off" | "false" | "no" => Mode::Off,
        "reverse" | "rev" | "warp-over-tor" => Mode::Reverse,
        "only" | "alone" | "tor-only" | "direct" => Mode::Only,
        _ => Mode::Chain,
    }
}

pub fn listen_address() -> SocketAddr {
    std::env::var("ORYVEXCORE_TOR_BIND")
        .ok()
        .and_then(|value| value.trim().parse().ok())
        .unwrap_or_else(|| "127.0.0.1:1820".parse().expect("a literal address"))
}

pub fn http_listen_address() -> Option<SocketAddr> {
    std::env::var("ORYVEXCORE_TOR_HTTP")
        .ok()
        .or_else(|| std::env::var("ORYVEXCORE_HTTP_PROXY").ok())
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty() && value != "off")
        .and_then(|value| value.parse().ok())
}

pub fn state_dir(base_config: &str) -> PathBuf {
    if let Some(dir) = std::env::var("ORYVEXCORE_TOR_DIR")
        .ok()
        .filter(|d| !d.trim().is_empty())
    {
        return PathBuf::from(dir.trim());
    }

    let config = PathBuf::from(base_config);
    let stem = config
        .file_stem()
        .map(|name| name.to_string_lossy().to_string())
        .unwrap_or_else(|| "oryvexcore".to_string());

    match config.parent() {
        Some(parent) if !parent.as_os_str().is_empty() => parent.join(format!("{stem}-tor")),
        _ => PathBuf::from(format!("{stem}-tor")),
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Bridges {
    Disabled,
    Manual(Vec<String>),
    Auto { forced: bool },
}

pub fn bridges_from_file() -> Vec<String> {
    let path = match std::env::var("ORYVEXCORE_TOR_BRIDGE_FILE") {
        Ok(value) if !value.trim().is_empty() => value.trim().to_string(),
        _ => return Vec::new(),
    };

    let text = match std::fs::read_to_string(&path) {
        Ok(text) => text,
        Err(e) => {
            log::warn!("[-] cannot read the bridge file {path}: {e}");
            return Vec::new();
        }
    };

    let lines = read_bridge_lines(&text);
    if lines.is_empty() {
        log::warn!("[-] the bridge file {path} held no bridge line");
    } else {
        log::info!("[+] {} bridge(s) read from {path}", lines.len());
    }
    lines
}

pub fn read_bridge_lines(text: &str) -> Vec<String> {
    text.lines()
        .map(|line| line.trim())
        .filter(|line| !line.is_empty() && !line.starts_with('#'))
        .map(|line| {
            line.strip_prefix("Bridge ")
                .or_else(|| line.strip_prefix("bridge "))
                .unwrap_or(line)
                .trim()
                .to_string()
        })
        .filter(|line| !line.is_empty())
        .collect()
}

pub fn bridges() -> Bridges {
    let from_file = bridges_from_file();
    let raw = std::env::var("ORYVEXCORE_TOR_BRIDGES").unwrap_or_default();
    let trimmed = raw.trim();

    if !from_file.is_empty() {
        let mut lines = from_file;
        if !matches!(
            trimmed.to_lowercase().as_str(),
            "" | "off"
                | "no"
                | "0"
                | "false"
                | "none"
                | "auto"
                | "on"
                | "1"
                | "yes"
                | "true"
                | "force"
        ) {
            lines.extend(read_bridge_lines(&trimmed.replace(';', "\n")));
        }
        return Bridges::Manual(lines);
    }

    match trimmed.to_lowercase().as_str() {
        "" => Bridges::Auto { forced: false },
        "off" | "no" | "0" | "false" | "none" => Bridges::Disabled,
        "auto" | "on" | "1" | "yes" | "true" | "force" => Bridges::Auto { forced: true },
        _ => {
            let lines: Vec<String> = trimmed
                .split(['\n', ';'])
                .map(|line| line.trim().to_string())
                .filter(|line| !line.is_empty())
                .collect();

            if lines.is_empty() {
                Bridges::Auto { forced: false }
            } else {
                Bridges::Manual(lines)
            }
        }
    }
}

pub fn bridge_lines() -> Vec<String> {
    match bridges() {
        Bridges::Manual(lines) => lines,
        _ => Vec::new(),
    }
}

pub fn transports() -> Vec<(String, String)> {
    std::env::var("ORYVEXCORE_TOR_PT")
        .unwrap_or_default()
        .split(['\n', ';'])
        .filter_map(|entry| {
            let entry = entry.trim();
            if entry.is_empty() {
                return None;
            }
            match entry.split_once('=') {
                Some((protocol, path)) => {
                    Some((protocol.trim().to_string(), path.trim().to_string()))
                }
                None => Some(("obfs4".to_string(), entry.to_string())),
            }
        })
        .collect()
}

#[cfg(not(feature = "tor"))]
fn unsupported() -> OryvexCoreError {
    OryvexCoreError::Other(
        "this build has no tor support; rebuild with `cargo build --release --features tor`".into(),
    )
}

#[cfg(not(feature = "tor"))]
pub async fn run_chain(_through: SocketAddr, _state: PathBuf) -> Result<()> {
    Err(unsupported())
}

#[cfg(not(feature = "tor"))]
pub async fn run_only(
    _listener: tokio::net::TcpListener,
    _http_listener: Option<tokio::net::TcpListener>,
    _listen: SocketAddr,
    _state: PathBuf,
) -> Result<()> {
    Err(unsupported())
}

#[cfg(not(feature = "tor"))]
pub async fn start_reverse(_state: PathBuf) -> Result<(SocketAddr, tokio::task::AbortHandle)> {
    Err(unsupported())
}

#[cfg(not(feature = "tor"))]
pub async fn export_seed_cache(_out_dir: &std::path::Path) -> Result<()> {
    Err(unsupported())
}

#[cfg(feature = "tor")]
pub use with_tor::{export_seed_cache, run_chain, run_only, start_reverse};

/// Live GeoIP metadata returned by WhatIsMyIPAddress GeoIP providers (`oryvex.top/myip/`)
/// when probing a candidate Tor/Towix exit circuit.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
#[allow(dead_code)]
pub(crate) struct ProbeGeo {
    pub ip: String,
    pub country: String,
    pub city: String,
    pub region: String,
}

/// Returns the requested `--tor-exit-city` / `ORYVEXCORE_TOR_EXIT_CITY` filter, if any.
#[allow(dead_code)]
pub(crate) fn requested_exit_city() -> Option<String> {
    std::env::var("ORYVEXCORE_TOR_EXIT_CITY")
        .ok()
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty())
}

/// Canonicalizes a city or region name so aliases like "New York City" / "NYC" match "New York".
#[allow(dead_code)]
pub(crate) fn canonical_city_key(raw: &str) -> String {
    let normalized = raw
        .trim()
        .to_lowercase()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    match normalized.as_str() {
        "new york city" | "nyc" | "manhattan" | "brooklyn" | "queens" | "bronx"
        | "staten island" | "secaucus" | "jersey city" | "newark" | "north bergen" => {
            "new york".to_string()
        }
        "frankfurt am main" => "frankfurt".to_string(),
        "washington, d.c." | "washington dc" | "washington d.c." => "washington".to_string(),
        "los angeles county" => "los angeles".to_string(),
        "san francisco bay area" => "san francisco".to_string(),
        _ => normalized,
    }
}

/// Checks whether a live GeoIP probe matches the requested ISO-2 country code.
///
/// - Returns `Some(true)` when `geo.country` explicitly matches `requested_cc`.
/// - Returns `Some(false)` when `geo.country` is present and disagrees with `requested_cc`
///   (e.g. Arti's embedded GeoIP thought an exit was in `US`, while live GeoIP shows `DE`).
/// - Returns `None` when live GeoIP returned no country code.
#[allow(dead_code)]
pub(crate) fn country_matches_requested(geo: &ProbeGeo, requested_cc: &str) -> Option<bool> {
    let req_cc = requested_cc.trim().to_lowercase();
    if req_cc.is_empty() {
        return Some(true);
    }
    let geo_cc = geo.country.trim().to_lowercase();
    if geo_cc.is_empty() {
        return None;
    }
    Some(geo_cc == req_cc)
}

/// Checks whether a live GeoIP probe matches the requested country code and city/region.
///
/// - Returns `Some(false)` when `geo.country` mismatches `requested_cc`, or when live GeoIP
///   reports a different city (e.g. "Dallas" when "New York" was requested).
/// - Returns `Some(true)` on a verified city/region match.
/// - Returns `None` when live GeoIP returned no city/region text (allowing IP-list fallback
///   only when country did not mismatch).
#[allow(dead_code)]
pub(crate) fn city_matches_requested(
    geo: &ProbeGeo,
    requested_cc: &str,
    requested_city: &str,
) -> Option<bool> {
    let req_cc = requested_cc.trim().to_lowercase();
    let geo_cc = geo.country.trim().to_lowercase();
    if !req_cc.is_empty() && !geo_cc.is_empty() && geo_cc != req_cc {
        return Some(false);
    }

    let req_key = canonical_city_key(requested_city);
    if req_key.is_empty() {
        return Some(true);
    }

    let city_key = canonical_city_key(&geo.city);
    let region_key = canonical_city_key(&geo.region);

    if city_key.is_empty() && region_key.is_empty() {
        return None;
    }

    if !city_key.is_empty() {
        if city_key == req_key
            || city_key.contains(&req_key)
            || (city_key.len() >= 4 && req_key.contains(&city_key))
        {
            return Some(true);
        }
        if !region_key.is_empty() && region_key == req_key {
            return Some(true);
        }
        return Some(false);
    }

    if region_key == req_key || region_key.contains(&req_key) {
        Some(true)
    } else {
        Some(false)
    }
}

/// Parses a JSON payload from WhatIsMyIPAddress GeoIP providers (`oryvex.top/myip/`) into `ProbeGeo`.
#[allow(dead_code)]
pub(crate) fn parse_probe_geo_json(body: &str) -> Option<ProbeGeo> {
    let start = body.find('{')?;
    let end = body.rfind('}')?;
    if end < start {
        return None;
    }
    let slice = &body[start..=end];
    let val: serde_json::Value = serde_json::from_str(slice).ok()?;
    let obj = val.as_object()?;
    let loc_obj = obj.get("location").and_then(|v| v.as_object());
    let get_str = |keys: &[&str]| -> String {
        for k in keys {
            if let Some(s) = obj.get(*k).and_then(|v| v.as_str()) {
                let t = s.trim();
                if !t.is_empty() {
                    return t.to_string();
                }
            }
            if let Some(loc) = loc_obj {
                if let Some(s) = loc.get(*k).and_then(|v| v.as_str()) {
                    let t = s.trim();
                    if !t.is_empty() {
                        return t.to_string();
                    }
                }
            }
        }
        String::new()
    };
    let ip = get_str(&["ip", "ipAddress", "query", "address"]);
    if ip.is_empty() {
        return None;
    }
    let country = get_str(&["country_code", "countryCode", "country_iso", "country"]);
    let city = get_str(&["city", "cityName"]);
    let region = get_str(&["region", "regionName", "region_name", "state"]);
    Some(ProbeGeo {
        ip,
        country,
        city,
        region,
    })
}

#[cfg(feature = "tor")]
mod with_tor {
    use super::*;

    use std::collections::BTreeMap;
    use std::path::Path;
    use std::time::Duration;

    use arti_client::config::{BridgeConfigBuilder, CfgPath, TorClientConfigBuilder};
    use arti_client::{TorClient, TorClientConfig};
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;
    use tor_chanmgr::ProxyProtocol;
    use tor_rtcompat::PreferredRuntime;

    use crate::bridges::{Plan, Transport};
    use crate::tor_exits::{ExitChoice, BEST_PROBES, FASTEST_CANDIDATES};

    pub type Client = std::sync::Arc<TorClient<PreferredRuntime>>;

    /// How long one exit country gets to open a test stream before the next is tried.
    const EXIT_PROBE: Duration = Duration::from_secs(18);

    const BOOTSTRAP_RETRY: Duration = Duration::from_secs(5);
    const DIRECT_PROBE: Duration = Duration::from_secs(75);
    const BRIDGE_PROBE: Duration = Duration::from_secs(360);
    const STALL_LIMIT: Duration = Duration::from_secs(75);
    const STALL_CHECK: Duration = Duration::from_secs(2);
    const PROOF_LIMIT: Duration = Duration::from_secs(45);
    const WAVE_TRIES: usize = 2;
    const FOREVER: usize = usize::MAX;

    fn init_tracing() {
        use tracing_subscriber::filter::EnvFilter;

        let wanted = std::env::var("ORYVEXCORE_TOR_LOG")
            .ok()
            .filter(|value| !value.trim().is_empty())
            .unwrap_or_else(|| match std::env::var("ORYVEXCORE_LOG_LEVEL").as_deref() {
                Ok("debug") | Ok("trace") => "debug".to_string(),
                _ => "info".to_string(),
            });

        let filter = EnvFilter::try_new(&wanted).unwrap_or_else(|_| EnvFilter::new("info"));
        let _ = tracing_subscriber::fmt()
            .with_env_filter(filter)
            .with_writer(std::io::stderr)
            .with_target(true)
            .try_init();
    }
    const REVERSE_ATTEMPTS: usize = 3;

    fn direct_probe() -> Duration {
        std::env::var("ORYVEXCORE_TOR_DIRECT_SECS")
            .ok()
            .and_then(|value| value.trim().parse().ok())
            .map(Duration::from_secs)
            .unwrap_or(DIRECT_PROBE)
    }

    fn manual_transports() -> Vec<Transport> {
        let mut grouped: Vec<Transport> = Vec::new();

        for (protocol, path) in transports() {
            let path = PathBuf::from(path);
            match grouped.iter_mut().find(|held| held.path == path) {
                Some(held) if !held.protocols.contains(&protocol) => held.protocols.push(protocol),
                Some(_) => {}
                None => grouped.push(Transport {
                    protocols: vec![protocol],
                    path,
                }),
            }
        }

        grouped
    }

    fn announce(plan: &Plan) {
        let mut kinds: BTreeMap<String, usize> = BTreeMap::new();
        for line in &plan.lines {
            let kind = crate::bridges::transport_of(line).unwrap_or_else(|| "vanilla".to_string());
            *kinds.entry(kind).or_default() += 1;
        }

        if !plan.lines.is_empty() {
            let summary: Vec<String> = kinds
                .iter()
                .map(|(kind, count)| format!("{count} {kind}"))
                .collect();
            log::info!(
                "[+] tor has {} bridge(s) {}: {}",
                plan.lines.len(),
                plan.source,
                summary.join(", ")
            );
        }

        for transport in &plan.transports {
            log::info!(
                "[+] {} speaks {}",
                transport.path.display(),
                transport.protocols.join(", ")
            );
        }

        if !plan.missing.is_empty() {
            log::warn!(
                "[-] nothing here can speak {}; {}",
                plan.missing.join(", "),
                crate::bridges::install_hint()
            );
        }
    }

    async fn auto_plan(state: &Path, through: Option<SocketAddr>) -> Plan {
        let (lines, source) = crate::bridges::fetch(state, through).await;
        let lines = crate::bridges::keep_reachable(lines, through).await;
        let plan = crate::bridges::plan(lines, source, manual_transports());
        announce(&plan);
        plan
    }

    static ATTEMPT_SEQ: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);

    fn copy_dir_skip_locks(src: &Path, dst: &Path) {
        let Ok(entries) = std::fs::read_dir(src) else {
            return;
        };
        let _ = std::fs::create_dir_all(dst);
        for entry in entries.flatten() {
            let name = entry.file_name();
            let lossy = name.to_string_lossy();
            // Skip Arti advisory lock files only; preserve SQLite -wal/-shm companion files
            // alongside their .sqlite3 database so WAL-mode caches never corrupt on copy.
            if lossy == "lock" || lossy.ends_with(".lock") {
                continue;
            }
            let from = entry.path();
            let to = dst.join(&name);
            if from.is_dir() {
                copy_dir_skip_locks(&from, &to);
            } else if from.is_file() {
                let _ = std::fs::copy(&from, &to);
            }
        }
    }

    fn is_corrupt_cache_error(msg: &str) -> bool {
        let m = msg.to_ascii_lowercase();
        m.contains("corrupted data in cache")
            || m.contains("corrupt")
            || m.contains("database disk image is malformed")
            || m.contains("malformed")
            || m.contains("unable to bootstrap a working directory")
    }

    fn dir_cache_bytes(dir: &Path) -> u64 {
        let Ok(entries) = std::fs::read_dir(dir) else {
            return 0;
        };
        let mut total = 0u64;
        for entry in entries.flatten() {
            let path = entry.path();
            if path.is_file() {
                if let Ok(meta) = path.metadata() {
                    total = total.saturating_add(meta.len());
                }
            } else if path.is_dir() {
                total = total.saturating_add(dir_cache_bytes(&path));
            }
        }
        total
    }

    /// True only when the master cache holds a real populated Arti consensus (>256 KB,
    /// NOT an empty ~40 KB SQLite schema file from an interrupted first run) and was
    /// refreshed within the last 18 hours so consensus does not need a full cold download.
    fn has_warm_cache(state: &Path) -> bool {
        let cache = state.join("cache");
        if dir_cache_bytes(&cache) < 256 * 1024 {
            return false;
        }
        let Ok(entries) = std::fs::read_dir(&cache) else {
            return false;
        };
        let now = std::time::SystemTime::now();
        for entry in entries.flatten() {
            if let Ok(meta) = entry.metadata() {
                if meta.is_file() && meta.len() >= 128 * 1024 {
                    if let Ok(modified) = meta.modified() {
                        if let Ok(age) = now.duration_since(modified) {
                            if age < Duration::from_secs(18 * 60 * 60) {
                                return true;
                            }
                        }
                    }
                }
            }
        }
        false
    }

    fn dir_has_cache_data(dir: &Path) -> bool {
        dir_cache_bytes(dir) >= 256 * 1024
    }

    fn seed_master_cache_from_bundle(master_cache: &Path) {
        if dir_has_cache_data(master_cache) {
            return;
        }
        let mut candidates: Vec<PathBuf> = Vec::new();
        if let Ok(env_dir) = std::env::var("ORYVEX_TOWIX_SEED_CACHE") {
            let trimmed = env_dir.trim();
            if !trimmed.is_empty() {
                candidates.push(PathBuf::from(trimmed));
            }
        }
        if let Ok(exe) = std::env::current_exe() {
            if let Some(dir) = exe.parent() {
                candidates.push(dir.join("towix-cache"));
            }
        }
        for src in candidates {
            if dir_has_cache_data(&src) {
                // Wipe any tiny empty SQLite file (<256KB) from prior failed runs before seeding.
                let _ = std::fs::remove_dir_all(master_cache);
                let _ = prepare_dir(master_cache);
                copy_dir_skip_locks(&src, master_cache);
                log::info!(
                    "[+] towix: seeded pre-bootstrapped consensus cache ({} KB) from {}",
                    dir_cache_bytes(master_cache) / 1024,
                    src.display()
                );
                return;
            }
        }
    }

    /// Bootstraps a clean Arti directory consensus directly (used during CI release packaging)
    /// and exports the flushed SQLite cache into `out_dir` without lock files.
    pub async fn export_seed_cache(out_dir: &Path) -> Result<()> {
        init_tracing();
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0);
        let work = std::env::temp_dir().join(format!("oryvex-towix-seed-{stamp}"));
        let cache = work.join("cache");
        let data = work.join("state");
        prepare_dir(&cache)?;
        prepare_dir(&data)?;
        prepare_dir(out_dir)?;

        let mut builder = TorClientConfigBuilder::default();
        builder
            .storage()
            .cache_dir(CfgPath::new(cache.to_string_lossy().to_string()));
        builder
            .storage()
            .state_dir(CfgPath::new(data.to_string_lossy().to_string()));
        let cfg = builder
            .build()
            .map_err(|e| OryvexCoreError::Other(format!("seed config build failed: {e}")))?;

        log::info!("[*] towix-seed: fetching public Tor directory consensus...");
        let client = TorClient::builder()
            .config(cfg)
            .bootstrap_behavior(arti_client::BootstrapBehavior::Manual)
            .create_unbootstrapped()
            .map_err(|e| OryvexCoreError::Other(format!("seed client init failed: {e}")))?;
        let mut events = client.bootstrap_events();
        let watcher = tokio::spawn(async move {
            use futures::StreamExt;
            let mut last_pct = 255u8;
            while let Some(st) = events.next().await {
                let pct = (st.as_frac() * 100.0).round() as u8;
                if pct != last_pct {
                    last_pct = pct;
                    log::info!("[*] towix-seed: {pct}% ({st})");
                }
                if st.ready_for_traffic() {
                    break;
                }
            }
        });
        let boot_res = client.bootstrap().await;
        watcher.abort();
        // Drop the client cleanly so SQLite flushes WAL and releases advisory locks.
        drop(client);
        boot_res.map_err(|e| OryvexCoreError::Other(format!("seed bootstrap failed: {e}")))?;
        tokio::time::sleep(Duration::from_millis(400)).await;

        copy_dir_skip_locks(&cache, out_dir);
        let _ = std::fs::remove_dir_all(&work);
        if !dir_has_cache_data(out_dir) {
            return Err(OryvexCoreError::Other(
                "towix-seed produced an empty cache directory".to_string(),
            ));
        }
        log::info!("[+] towix-seed: exported consensus cache to {}", out_dir.display());
        Ok(())
    }

    fn build_config(
        state: &Path,
        through: Option<SocketAddr>,
        plan: Option<&Plan>,
        slot: Option<&str>,
    ) -> Result<(TorClientConfig, PathBuf)> {
        prepare_dir(state)?;
        let seq = ATTEMPT_SEQ.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        let home = match slot {
            Some(name) => state.join("attempts").join(format!("{name}-{seq}")),
            None => state.join("attempts").join(format!("run-{seq}")),
        };
        let master_cache = state.join("cache");
        let cache = home.join("cache");
        let data = home.join("state");
        prepare_dir(&home)?;
        prepare_dir(&master_cache)?;
        prepare_dir(&cache)?;
        prepare_dir(&data)?;
        // On a fresh install (cold master cache), seed from the bundled pre-bootstrapped
        // Towix consensus cache shipped beside the executable or via ORYVEX_TOWIX_SEED_CACHE.
        if !has_warm_cache(state) {
            seed_master_cache_from_bundle(&master_cache);
        }
        // Seed this attempt's isolated cache from the persistent master cache (skipping locks)
        // so Arti never hits "Another process is bootstrapping the directory" across waves,
        // while still getting instant warm-cache reconnects (15% -> 65% -> 95% -> 100%).
        copy_dir_skip_locks(&master_cache, &cache);

        let mut builder = TorClientConfigBuilder::default();
        builder
            .storage()
            .cache_dir(CfgPath::new(cache.to_string_lossy().to_string()));
        builder
            .storage()
            .state_dir(CfgPath::new(data.to_string_lossy().to_string()));

        // Without a tunnel to dial through, tor leaves through the upstream proxy, if there is one.
        if let Some(proxy) = through.or_else(upstream_socks) {
            let parsed: ProxyProtocol = format!("socks5://{proxy}")
                .parse()
                .map_err(|e| OryvexCoreError::Other(format!("tor cannot dial through {proxy}: {e}")))?;
            builder.channel().outbound_proxy(parsed);
        } else if let Some(proxy) = crate::upstream::configured() {
            // Connecting directly would leave outside the proxy oryvexcore was told to dial through.
            return Err(OryvexCoreError::Other(format!(
                "tor cannot dial through the upstream proxy at {}: it takes a socks5 address without a password",
                proxy.endpoint()
            )));
        }

        if let Some(plan) = plan {
            let mut taken = 0usize;
            for line in &plan.lines {
                match line.parse::<BridgeConfigBuilder>() {
                    Ok(bridge) => {
                        builder.bridges().bridges().push(bridge);
                        taken += 1;
                    }
                    Err(e) => log::warn!("[-] skipping a bridge tor cannot read: {e}"),
                }
            }

            if taken == 0 {
                return Err(OryvexCoreError::Other(
                    "none of the bridges could be read by tor".into(),
                ));
            }

            for transport in &plan.transports {
                let mut named = Vec::new();
                for protocol in &transport.protocols {
                    named.push(
                        protocol.parse().map_err(|e| {
                            OryvexCoreError::Other(format!("transport '{protocol}': {e}"))
                        })?,
                    );
                }

                let mut entry = arti_client::config::pt::TransportConfigBuilder::default();
                entry
                    .protocols(named)
                    .path(CfgPath::new(transport.path.to_string_lossy().to_string()))
                    .run_on_startup(true);
                builder.bridges().transports().push(entry);
            }
        }

        let cfg = builder
            .build()
            .map_err(|e| OryvexCoreError::Other(format!("tor configuration: {e}")))?;
        Ok((cfg, cache))
    }

    struct AbortOnDrop(tokio::task::AbortHandle);

    impl Drop for AbortOnDrop {
        fn drop(&mut self) {
            self.0.abort();
        }
    }

    struct Sleeper {
        client: Client,
        keep: bool,
    }

    impl Drop for Sleeper {
        fn drop(&mut self) {
            if !self.keep {
                self.client.set_dormant(arti_client::DormantMode::Soft);
            }
        }
    }

    fn watch_progress(
        client: Client,
        label: &'static str,
        seen: std::sync::Arc<std::sync::atomic::AtomicU64>,
        progress_permille: std::sync::Arc<std::sync::atomic::AtomicU64>,
        started: std::time::Instant,
    ) -> AbortOnDrop {
        let task = tokio::spawn(async move {
            use futures::StreamExt;
            use std::sync::atomic::Ordering;

            let mut events = client.bootstrap_events();
            let mut shown = String::new();
            let mut best = 0u64;

            while let Some(status) = events.next().await {
                let reached = (status.as_frac().max(0.0) * 1000.0).round() as u64;
                if reached > best {
                    best = reached;
                    progress_permille.store(best, Ordering::Relaxed);
                    seen.store(started.elapsed().as_secs(), Ordering::Relaxed);
                }

                let line = status.to_string();
                if line == shown {
                    continue;
                }
                shown = line.clone();

                if status.blocked().is_some() {
                    log::warn!("[-] tor {label}: {line}");
                } else {
                    log::info!("[*] tor {label}: {line}");
                }
            }
        });

        AbortOnDrop(task.abort_handle())
    }

    async fn boot(
        config: TorClientConfig,
        label: &'static str,
        stall: Option<Duration>,
        warm_cache: bool,
    ) -> Result<Client> {
        use std::sync::atomic::{AtomicU64, Ordering};

        let client = TorClient::builder()
            .config(config)
            .create_unbootstrapped()
            .map_err(|e| OryvexCoreError::Other(format!("tor client: {e}")))?;

        let started = std::time::Instant::now();
        let seen = std::sync::Arc::new(AtomicU64::new(0));
        let progress_permille = std::sync::Arc::new(AtomicU64::new(0));
        let _watcher = watch_progress(
            client.clone(),
            label,
            seen.clone(),
            progress_permille.clone(),
            started,
        );
        let mut sleeper = Sleeper {
            client: client.clone(),
            keep: false,
        };

        let booted: Result<()> = match stall {
            None => client
                .bootstrap()
                .await
                .map_err(|e| OryvexCoreError::Other(format!("{e}"))),
            Some(limit) => {
                let handle = client.clone();
                let running = async move { handle.bootstrap().await };
                tokio::pin!(running);

                loop {
                    tokio::select! {
                        outcome = &mut running => {
                            break outcome.map_err(|e| OryvexCoreError::Other(format!("{e}")));
                        }
                        _ = tokio::time::sleep(STALL_CHECK) => {
                            let quiet = started
                                .elapsed()
                                .as_secs()
                                .saturating_sub(seen.load(Ordering::Relaxed));
                            let reached = progress_permille.load(Ordering::Relaxed);
                            // Smart TorBootstrapWatch stall budget:
                            // - Stuck below 8% (guard/PT never connected): drop fast after 15s.
                            // - Reached 8%..44% (guard IS connected at 15%; Arti holds at 15% while
                            //   downloading the ~1.5-2.5 MB consensus over WebTunnel): allow 45s (warm)
                            //   or 75s (cold) so a working bridge is never killed mid-consensus download!
                            // - Reached 45%..74% (downloading microdescriptors): allow 45s (warm) / 75s (cold).
                            // - Reached >=75% (building circuits): allow 30s.
                            let effective_limit = if limit.as_secs() <= 20 {
                                // Fast-resume mode: honor the tight stall limit so a stalled
                                // cached bridge fails over in <= 14s instead of freezing at 60%.
                                if reached < 80 {
                                    limit.as_secs().min(10)
                                } else {
                                    limit.as_secs()
                                }
                            } else if reached < 80 {
                                15
                            } else if reached < 750 {
                                if warm_cache {
                                    limit.as_secs().min(30)
                                } else {
                                    limit.as_secs().min(45)
                                }
                            } else {
                                limit.as_secs().min(25)
                            };

                            if quiet >= effective_limit {
                                break Err(OryvexCoreError::Other(format!("no headway for {quiet}s")));
                            }
                        }
                    }
                }
            }
        };

        booted?;
        prove(&client, label).await?;

        sleeper.keep = true;
        Ok(client)
    }

    fn proof_target() -> (String, u16) {
        let raw = std::env::var("ORYVEXCORE_TOR_CHECK").unwrap_or_default();
        let raw = raw.trim();

        if raw.is_empty() {
            return ("check.torproject.org".to_string(), 443);
        }

        match raw.rsplit_once(':') {
            Some((host, port)) => (host.to_string(), port.parse().unwrap_or(443)),
            None => (raw.to_string(), 443),
        }
    }

    /// Opens a real stream through the Tor/Towix circuit, sends an HTTP/1.1 204 request, and
    /// verifies that real HTTP response bytes come back — preventing false "Connected" states
    /// with 0 B/s throughput on stalled circuits or degraded bridges.
    async fn verify_http_stream(
        client: &Client,
        prefs: Option<&Prefs>,
        timeout: Duration,
    ) -> Result<Duration> {
        const PROBE_TARGETS: &[(&str, u16, &str)] = &[
            ("connectivitycheck.gstatic.com", 80, "/generate_204"),
            ("cp.cloudflare.com", 80, "/generate_204"),
        ];
        let mut last_err = String::from("no response");
        for &(host, port, path) in PROBE_TARGETS {
            let started = std::time::Instant::now();
            let fut = async {
                let mut stream = dial(client, host, port, prefs).await.map_err(|e| OryvexCoreError::Other(format!("dial failed: {e}")))?;
                let req = format!(
                    "GET {path} HTTP/1.1\r\nHost: {host}\r\nUser-Agent: OryvexVPN/27\r\nConnection: close\r\n\r\n"
                );
                stream.write_all(req.as_bytes()).await.map_err(|e| {
                    OryvexCoreError::Other(format!("write failed: {e}"))
                })?;
                stream.flush().await.map_err(|e| {
                    OryvexCoreError::Other(format!("flush failed: {e}"))
                })?;
                let mut buf = [0u8; 32];
                let n = stream.read(&mut buf).await.map_err(|e| {
                    OryvexCoreError::Other(format!("read failed: {e}"))
                })?;
                if n >= 5 && buf.starts_with(b"HTTP/") {
                    Ok(started.elapsed())
                } else {
                    Err(OryvexCoreError::Other(format!(
                        "empty or invalid HTTP reply ({n} bytes) from {host}"
                    )))
                }
            };
            match tokio::time::timeout(timeout, fut).await {
                Ok(Ok(elapsed)) => return Ok(elapsed),
                Ok(Err(e)) => last_err = e.to_string(),
                Err(_) => last_err = format!("timed out after {}s", timeout.as_secs()),
            }
        }
        Err(OryvexCoreError::Other(last_err))
    }

    async fn prove(client: &Client, label: &'static str) -> Result<()> {
        log::info!("[*] tor {label}: verifying live HTTP throughput through circuit");
        match verify_http_stream(client, None, Duration::from_secs(12)).await {
            Ok(elapsed) => {
                log::info!(
                    "[+] tor {label}: live traffic verified in {} ms",
                    elapsed.as_millis()
                );
                Ok(())
            }
            Err(e) => Err(OryvexCoreError::Other(format!(
                "tor circuit stalled (0 B/s live check failed): {e}"
            ))),
        }
    }

    async fn stage(
        state: &Path,
        through: Option<SocketAddr>,
        plan: Option<&Plan>,
        label: &'static str,
        attempts: usize,
        deadline: Option<Duration>,
        stall: Option<Duration>,
        slot: Option<&str>,
    ) -> Result<Client> {
        let mut tried = 0usize;
        let mut cache_wiped = false;
        loop {
            tried += 1;
            let (config, attempt_cache) = build_config(state, through, plan, slot)?;
            let run = boot(config, label, stall, has_warm_cache(state));

            let outcome = match deadline {
                Some(limit) => match tokio::time::timeout(limit, run).await {
                    Ok(result) => result,
                    Err(_) => Err(OryvexCoreError::Other(format!(
                        "no answer in {}s",
                        limit.as_secs()
                    ))),
                },
                None => run.await,
            };

            match outcome {
                Ok(client) => {
                    // Replace master cache cleanly so stale files never mix with the fresh database.
                    let master_cache = state.join("cache");
                    let _ = std::fs::remove_dir_all(&master_cache);
                    copy_dir_skip_locks(&attempt_cache, &master_cache);
                    return Ok(client);
                }
                Err(e) => {
                    let msg = e.to_string();
                    if !cache_wiped && is_corrupt_cache_error(&msg) {
                        cache_wiped = true;
                        log::warn!(
                            "[*] towix: detected corrupted Tor cache ({msg}); wiping cache and retrying cleanly"
                        );
                        let _ = std::fs::remove_dir_all(state.join("cache"));
                        let _ = std::fs::remove_dir_all(&attempt_cache);
                        tried = tried.saturating_sub(1);
                        continue;
                    }
                    if tried >= attempts {
                        return Err(e);
                    }
                    log::warn!("[-] tor {label} failed: {e}; trying again in {BOOTSTRAP_RETRY:?}");
                    tokio::time::sleep(BOOTSTRAP_RETRY).await;
                }
            }
        }
    }

    async fn establish(state: &Path, through: Option<SocketAddr>, rounds: usize) -> Result<Client> {
        let _ = std::fs::remove_dir_all(state.join("attempts"));
        if !has_warm_cache(state) {
            let master_cache = state.join("cache");
            let _ = prepare_dir(&master_cache);
            seed_master_cache_from_bundle(&master_cache);
        }
        let policy = bridges();

        if let Bridges::Manual(lines) = &policy {
            let plan = crate::bridges::plan(lines.clone(), "given by hand", manual_transports());
            announce(&plan);
            if plan.is_empty() {
                return Err(OryvexCoreError::Other(format!(
                    "the bridges you gave need a pluggable transport that is not installed; {}",
                    crate::bridges::install_hint()
                )));
            }
            return stage(
                state,
                through,
                Some(&plan),
                "over your bridges",
                rounds,
                None,
                None,
                None,
            )
            .await;
        }

        let forced = matches!(policy, Bridges::Auto { forced: true });
        let may_fall_back = match (&policy, through) {
            (Bridges::Disabled, _) => false,
            (_, Some(_)) => forced,
            _ => true,
        };

        if !forced {
            let attempts = if may_fall_back { 1 } else { rounds };
            let deadline = may_fall_back.then(direct_probe);
            let tries = stage(
                state,
                through,
                None,
                "reaching the network",
                attempts,
                deadline,
                None,
                Some("direct"),
            );
            match tries.await {
                Ok(client) => return Ok(client),
                Err(e) if !may_fall_back => return Err(e),
                Err(e) => log::warn!("[-] tor could not get through on its own: {e}"),
            }
        }

        if through.is_some() {
            log::warn!(
                "[-] a pluggable transport dials for itself, outside the tunnel; plain bridges go \
                 through it, so they are the ones that work on a network which blocks tor outright"
            );
        }

        if crate::bridges::is_towix() && through.is_none() {
            let saved = crate::bridges::quick_saved_lines(state, through).await;
            if !saved.is_empty() {
                let fast_plan = crate::bridges::plan(
                    saved.clone(),
                    "towix fast-cache",
                    manual_transports(),
                );
                if !fast_plan.is_empty() {
                    log::info!(
                        "[+] towix: fast-resume with {} cached live bridge(s) (warm consensus cache)",
                        fast_plan.lines.len()
                    );
                    announce(&fast_plan);
                    let fast_outcome = stage(
                        state,
                        through,
                        Some(&fast_plan),
                        "over bridges",
                        1,
                        Some(Duration::from_secs(28)),
                        Some(Duration::from_secs(14)),
                        Some("towix-fast"),
                    )
                    .await;
                    match fast_outcome {
                        Ok(client) => {
                            crate::bridges::remember_lines(state, &fast_plan.lines);
                            log::info!("[+] towix: fast-resume connected");
                            return Ok(client);
                        }
                        Err(e) => {
                            log::warn!(
                                "[-] towix: fast-resume did not connect ({e}); falling back to full bridge probe"
                            );
                        }
                    }
                }
            }
        }

        let max_cycles = if crate::bridges::is_towix() { 3 } else { 1 };
        let mut last_plan = Plan::default();

        for cycle in 1..=max_cycles {
            if crate::bridges::is_towix() {
                log::info!(
                    "[*] towix: full-auto cycle {cycle} of {max_cycles} (verifying Towix nodes & rotating batches)"
                );
            }
            let plan = auto_plan(state, through).await;
            if plan.is_empty() {
                return Err(OryvexCoreError::Other(format!(
                    "tor is blocked on this network and no pluggable transport is installed, so no \
                     bridge can be used; {}",
                    crate::bridges::install_hint()
                )));
            }

            if let Some(client) = try_each_transport(state, through, &plan).await? {
                return Ok(client);
            }
            last_plan = plan;
            if cycle < max_cycles {
                log::warn!(
                    "[-] towix: cycle {cycle} did not connect; re-probing fresh bridges in 4s"
                );
                tokio::time::sleep(Duration::from_secs(4)).await;
            }
        }

        if crate::bridges::is_towix() {
            log::warn!("[*] towix method: combined multi-transport race (webtunnel + obfs4 + snowflake, 45s limit)");
            match stage(
                state,
                through,
                Some(&last_plan),
                "over bridges",
                1,
                Some(Duration::from_secs(45)),
                Some(Duration::from_secs(18)),
                Some("all"),
            )
            .await
            {
                Ok(client) => return Ok(client),
                Err(bridge_err) => {
                    log::warn!(
                        "[-] towix: combined bridges did not complete ({bridge_err}); trying direct Tor guard fallback (22s)"
                    );
                    return stage(
                        state,
                        through,
                        None,
                        "direct",
                        1,
                        Some(Duration::from_secs(22)),
                        Some(Duration::from_secs(14)),
                        Some("direct"),
                    )
                    .await
                    .map_err(|direct_err| {
                        OryvexCoreError::Other(format!(
                            "Towix Core could not build a circuit across WebTunnel, obfs4, Snowflake, and direct fallback ({bridge_err}; direct: {direct_err})."
                        ))
                    });
                }
            }
        }

        stage(
            state,
            through,
            Some(&last_plan),
            "over bridges",
            rounds,
            None,
            None,
            Some("all"),
        )
        .await
    }

    fn wave_deadline(state: &Path) -> Duration {
        if let Some(secs) = std::env::var("ORYVEXCORE_TOR_BRIDGE_SECS")
            .ok()
            .and_then(|value| value.trim().parse().ok())
        {
            return Duration::from_secs(secs);
        }
        if crate::bridges::is_towix() {
            if has_warm_cache(state) {
                Duration::from_secs(75)
            } else {
                Duration::from_secs(120)
            }
        } else {
            BRIDGE_PROBE
        }
    }

    fn stall_limit(state: &Path) -> Duration {
        std::env::var("ORYVEXCORE_TOR_STALL_SECS")
            .ok()
            .and_then(|value| value.trim().parse().ok())
            .map(Duration::from_secs)
            .unwrap_or_else(|| {
                if crate::bridges::is_towix() {
                    if has_warm_cache(state) {
                        Duration::from_secs(45)
                    } else {
                        Duration::from_secs(75)
                    }
                } else {
                    STALL_LIMIT
                }
            })
    }

    async fn try_each_transport(
        state: &Path,
        through: Option<SocketAddr>,
        plan: &Plan,
    ) -> Result<Option<Client>> {
        let worked = crate::bridges::recall(state);
        let mut waves = crate::bridges::waves(plan, worked.as_deref());
        if waves.is_empty() {
            return Ok(None);
        }
        // In Towix mode, try the top 2 strict-TLS WebTunnel batches first (6 fastest bridges in 2x3),
        // then interleave obfs4, WebTunnel batch 3, snowflake, and WebTunnel batch 4 so both WebTunnel
        // and fallback transports connect rapidly without waiting on dead guards.
        if crate::bridges::is_towix() && waves.len() >= 3 {
            let mut wt: Vec<(String, Plan)> = Vec::new();
            let mut other: Vec<(String, Plan)> = Vec::new();
            for item in waves.drain(..) {
                if item.0.starts_with("webtunnel") {
                    wt.push(item);
                } else {
                    other.push(item);
                }
            }
            let mut wt_it = wt.into_iter();
            let mut oth_it = other.into_iter();
            if let Some(w1) = wt_it.next() {
                waves.push(w1);
            }
            if let Some(w2) = wt_it.next() {
                waves.push(w2);
            }
            loop {
                let mut pushed = false;
                if let Some(o) = oth_it.next() {
                    waves.push(o);
                    pushed = true;
                }
                if let Some(w) = wt_it.next() {
                    waves.push(w);
                    pushed = true;
                }
                if !pushed {
                    break;
                }
            }
        }

        let deadline = wave_deadline(state);
        let names: Vec<&str> = waves.iter().map(|(name, _)| name.as_str()).collect();
        log::info!("[*] tor will try {} in turn", names.join(", then "));

        for (name, wave) in &waves {
            let wave_rounds = if crate::bridges::is_towix() { 1 } else { WAVE_TRIES };
            for round in 1..=wave_rounds {
                let mut only = wave.clone();
                // Keep RTT-sorted order on round 1 so the fastest probed bridges connect first.
                if round > 1 {
                    crate::bridges::shuffle(&mut only.lines);
                }

                let where_to: Vec<String> = only
                    .lines
                    .iter()
                    .filter_map(|line| crate::bridges::address_of(line))
                    .map(|address| address.to_string())
                    .collect();

                log::info!(
                    "[*] {name}: go {round} of {wave_rounds}, dropped after {}s without headway, \
                     over {}",
                    stall_limit(state).as_secs(),
                    if where_to.is_empty() {
                        format!("{} bridge(s)", only.lines.len())
                    } else {
                        where_to.join(", ")
                    }
                );

                let outcome = stage(
                    state,
                    through,
                    Some(&only),
                    "over bridges",
                    1,
                    Some(deadline),
                    Some(stall_limit(state)),
                    Some(name.as_str()),
                )
                .await;

                match outcome {
                    Ok(client) => {
                        crate::bridges::remember(state, name);
                        crate::bridges::remember_lines(state, &only.lines);
                        log::info!("[+] {name} got through");
                        return Ok(Some(client));
                    }
                    Err(e) => log::warn!("[-] {name} did not get through: {e}"),
                }
            }
        }

        log::warn!("[-] no transport got through on its own; trying every bridge together");
        Ok(None)
    }

    /// Binds Tor's http proxy when one is asked for, with --tor-http.
    async fn bind_http() -> Result<Option<TcpListener>> {
        match http_listen_address() {
            Some(address) => Ok(Some(
                crate::socks::bind_listener("tor http proxy", address, "--tor-http").await?,
            )),
            None => Ok(None),
        }
    }

    // --- the exit ----------------------------------------------------------------------------

    /// What a stream asks of its exit. With the tor-exit-country feature it is arti's own
    /// stream preferences, which carry the exit country; without it there is nothing to ask.
    #[cfg(feature = "tor-exit-country")]
    type Prefs = arti_client::StreamPrefs;

    #[cfg(not(feature = "tor-exit-country"))]
    #[derive(Debug, Clone, Default)]
    struct Prefs;

    /// Stream preferences that leave from `cc` (lowercase ISO code). Tor tells the country of
    /// each relay from its own bundled GeoIP table, so this asks no web service anything.
    #[cfg(feature = "tor-exit-country")]
    fn prefs_for(cc: &str) -> Option<Prefs> {
        let code: tor_geoip::CountryCode = match cc.to_uppercase().parse() {
            Ok(code) => code,
            Err(e) => {
                log::warn!("[-] tor exit: {} is no country tor knows: {e}", cc.to_uppercase());
                return None;
            }
        };
        let mut prefs = arti_client::StreamPrefs::new();
        prefs.exit_country(code);
        Some(prefs)
    }

    #[cfg(not(feature = "tor-exit-country"))]
    fn prefs_for(_cc: &str) -> Option<Prefs> {
        None
    }

    #[cfg(feature = "tor-exit-country")]
    async fn dial(
        client: &Client,
        host: &str,
        port: u16,
        prefs: Option<&Prefs>,
    ) -> std::result::Result<arti_client::DataStream, arti_client::Error> {
        match prefs {
            Some(prefs) => client.connect_with_prefs((host, port), prefs).await,
            None => client.connect((host, port)).await,
        }
    }

    #[cfg(not(feature = "tor-exit-country"))]
    async fn dial(
        client: &Client,
        host: &str,
        port: u16,
        _prefs: Option<&Prefs>,
    ) -> std::result::Result<arti_client::DataStream, arti_client::Error> {
        client.connect((host, port)).await
    }

    /// The same exit preferences in an isolation group of their own, so a stream dialled with
    /// them gets a circuit of its own: a separate exit relay to measure. The winner's group is
    /// kept, which keeps the proxy on the circuit that measured quickest.
    #[cfg(feature = "tor-exit-country")]
    fn isolated(prefs: &Prefs) -> Prefs {
        let mut fresh = prefs.clone();
        fresh.new_isolation_group();
        fresh
    }

    #[cfg(not(feature = "tor-exit-country"))]
    fn isolated(prefs: &Prefs) -> Prefs {
        prefs.clone()
    }

    #[derive(Debug, Clone)]
    struct ExitTargets {
        exact: Vec<String>,
        city_ips: Vec<String>,
        subnets: Vec<String>,
    }

    impl ExitTargets {
        fn is_empty(&self) -> bool {
            self.exact.is_empty() && self.city_ips.is_empty() && self.subnets.is_empty()
        }

        fn matches_exact(&self, ip: &str) -> bool {
            let ip = ip.trim();
            !ip.is_empty() && self.exact.iter().any(|t| t == ip)
        }

        fn matches_city(&self, ip: &str) -> bool {
            let ip = ip.trim();
            if ip.is_empty() {
                return false;
            }
            self.city_ips.iter().any(|t| t == ip)
                || self.subnets.iter().any(|p| ip.starts_with(p.as_str()))
        }
    }

    fn exit_target_ips() -> ExitTargets {
        let mut exact = Vec::new();
        let mut city_ips = Vec::new();
        let mut subnets = Vec::new();
        for raw in std::env::var("ORYVEXCORE_TOR_EXIT_IPS")
            .unwrap_or_default()
            .split([',', ';', ' '])
        {
            let t = raw.trim();
            if t.is_empty() {
                continue;
            }
            if let Some(ip) = t.strip_prefix("exact:") {
                let ip = ip.trim();
                if !ip.is_empty() {
                    exact.push(ip.to_string());
                }
            } else if let Some(sub) = t.strip_prefix("sub:") {
                let sub = sub.trim();
                if !sub.is_empty() {
                    subnets.push(sub.to_string());
                }
            } else if t.ends_with('.') {
                subnets.push(t.to_string());
            } else {
                city_ips.push(t.to_string());
            }
        }
        ExitTargets {
            exact,
            city_ips,
            subnets,
        }
    }

    fn parse_exclude_cidrs() -> Vec<(u32, u32)> {
        let mut out = Vec::new();
        for raw in std::env::var("ORYVEXCORE_TOR_EXCLUDE_IPS")
            .unwrap_or_default()
            .split([',', ';', ' '])
        {
            let t = raw.trim();
            if t.is_empty() {
                continue;
            }
            if let Some((ip_s, bits_s)) = t.split_once('/') {
                if let (Ok(ip), Ok(bits)) = (ip_s.trim().parse::<std::net::Ipv4Addr>(), bits_s.trim().parse::<u32>()) {
                    let mask = if bits == 0 { 0 } else if bits >= 32 { u32::MAX } else { u32::MAX << (32 - bits) };
                    out.push((u32::from(ip) & mask, mask));
                }
            } else if let Ok(ip) = t.parse::<std::net::Ipv4Addr>() {
                out.push((u32::from(ip), u32::MAX));
            }
        }
        out
    }

    fn is_excluded_ip(ip_str: &str, cidrs: &[(u32, u32)]) -> bool {
        if cidrs.is_empty() {
            return false;
        }
        if let Ok(ip) = ip_str.trim().parse::<std::net::Ipv4Addr>() {
            let v = u32::from(ip);
            return cidrs.iter().any(|&(net, mask)| (v & mask) == net);
        }
        false
    }

    #[cfg(feature = "tor-exit-country")]
    async fn fetch_ip_over_host(client: &Client, prefs: &Prefs, host: &str, path: &str) -> Option<String> {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};
        let mut stream =
            tokio::time::timeout(Duration::from_millis(6500), dial(client, host, 80, Some(prefs)))
                .await
                .ok()?
                .ok()?;
        let req = format!(
            "GET {path} HTTP/1.1\r\nHost: {host}\r\nUser-Agent: curl/8.7.1\r\nAccept: text/plain,*/*\r\nConnection: close\r\n\r\n"
        );
        tokio::time::timeout(Duration::from_secs(3), stream.write_all(req.as_bytes()))
            .await
            .ok()?
            .ok()?;
        let mut data = Vec::with_capacity(1024);
        let deadline = tokio::time::Instant::now() + Duration::from_secs(4);
        let mut tmp = [0u8; 1024];
        while data.len() < 4096 {
            let rem = deadline.saturating_duration_since(tokio::time::Instant::now());
            if rem.is_zero() {
                break;
            }
            match tokio::time::timeout(rem, stream.read(&mut tmp)).await {
                Ok(Ok(0)) => break,
                Ok(Ok(n)) => data.extend_from_slice(&tmp[..n]),
                _ => break,
            }
        }
        let text = std::str::from_utf8(&data).ok()?;
        let status_line = text.lines().next().unwrap_or("");
        if !status_line.contains(" 200 ") {
            return None;
        }
        let body = text.split("\r\n\r\n").nth(1)?.trim();
        for line in body.lines() {
            let candidate = line.trim();
            if candidate.parse::<std::net::Ipv4Addr>().is_ok() {
                return Some(candidate.to_string());
            }
        }
        None
    }

    #[cfg(feature = "tor-exit-country")]
    async fn probe_exit_ip(client: &Client, prefs: &Prefs) -> Option<String> {
        for (host, path) in [
            ("api.ipify.org", "/"),
            ("checkip.amazonaws.com", "/"),
            ("ipecho.net", "/plain"),
            ("ident.me", "/"),
        ] {
            if let Some(ip) = fetch_ip_over_host(client, prefs, host, path).await {
                return Some(ip);
            }
        }
        None
    }

    #[cfg(not(feature = "tor-exit-country"))]
    async fn probe_exit_ip(_client: &Client, _prefs: &Prefs) -> Option<String> {
        None
    }

    #[cfg(feature = "tor-exit-country")]
    static PREFERRED_GEO_IDX: std::sync::atomic::AtomicUsize =
        std::sync::atomic::AtomicUsize::new(0);

    #[cfg(feature = "tor-exit-country")]
    const GEO_PROVIDERS: &[(&str, &str)] = &[
        ("api.seeip.org", "/geoip"),
        ("api.ipquery.io", "/?format=json"),
        ("ipwho.is", "/"),
        ("freeipapi.com", "/api/json"),
        ("get.geojs.io", "/v1/ip/geo.json"),
        ("api.ip.sb", "/geoip"),
        ("ipinfo.io", "/json"),
        ("ifconfig.co", "/json"),
        ("ident.me", "/json"),
        ("reallyfreegeoip.org", "/json/"),
        ("ipapi.co", "/json/"),
    ];

    #[cfg(feature = "tor-exit-country")]
    async fn fetch_geo_over_tls(
        client: &Client,
        prefs: &Prefs,
        host: &str,
        path: &str,
    ) -> Option<ProbeGeo> {
        use tokio_util::compat::FuturesAsyncReadCompatExt;

        let stream = tokio::time::timeout(
            Duration::from_millis(9000),
            dial(client, host, 443, Some(prefs)),
        )
        .await
        .ok()?
        .ok()?;

        let mut builder = boring::ssl::SslConnector::builder(boring::ssl::SslMethod::tls()).ok()?;
        // BoringSSL statically linked on Windows/Android has no OS CA store loaded by default.
        // This stream is already end-to-end encrypted over Tor and only reads public GeoIP JSON.
        builder.set_verify(boring::ssl::SslVerifyMode::NONE);
        let connector = builder.build();
        let config = connector.configure().ok()?;
        let mut tls = tokio::time::timeout(
            Duration::from_millis(5000),
            tokio_boring::connect(config, host, stream.compat()),
        )
        .await
        .ok()?
        .ok()?;

        let req = format!(
            "GET {path} HTTP/1.0\r\nHost: {host}\r\nUser-Agent: OryvexVPN/3.0\r\nAccept: application/json\r\nAccept-Encoding: identity\r\nConnection: close\r\n\r\n"
        );
        tokio::time::timeout(Duration::from_millis(2500), tls.write_all(req.as_bytes()))
            .await
            .ok()?
            .ok()?;
        let _ = tokio::time::timeout(Duration::from_millis(1500), tls.flush()).await;

        let mut data = Vec::with_capacity(2048);
        let deadline = tokio::time::Instant::now() + Duration::from_millis(4000);
        let mut tmp = [0u8; 2048];
        while data.len() < 16384 {
            let rem = deadline.saturating_duration_since(tokio::time::Instant::now());
            if rem.is_zero() {
                break;
            }
            match tokio::time::timeout(rem, tls.read(&mut tmp)).await {
                Ok(Ok(0)) => break,
                Ok(Ok(n)) => data.extend_from_slice(&tmp[..n]),
                _ => break,
            }
        }
        let text = std::str::from_utf8(&data).ok()?;
        let status_line = text.lines().next().unwrap_or("");
        if !status_line.contains(" 200 ") {
            return None;
        }
        let body = text.split("\r\n\r\n").nth(1)?;
        parse_probe_geo_json(body)
    }

    #[cfg(feature = "tor-exit-country")]
    async fn fetch_geo_over_http(
        client: &Client,
        prefs: &Prefs,
        host: &str,
        path: &str,
    ) -> Option<ProbeGeo> {
        let mut stream = tokio::time::timeout(
            Duration::from_millis(6500),
            dial(client, host, 80, Some(prefs)),
        )
        .await
        .ok()?
        .ok()?;
        let req = format!(
            "GET {path} HTTP/1.0\r\nHost: {host}\r\nUser-Agent: OryvexVPN/3.0\r\nAccept: application/json\r\nConnection: close\r\n\r\n"
        );
        tokio::time::timeout(Duration::from_millis(2000), stream.write_all(req.as_bytes()))
            .await
            .ok()?
            .ok()?;
        let mut data = Vec::with_capacity(2048);
        let deadline = tokio::time::Instant::now() + Duration::from_millis(3500);
        let mut tmp = [0u8; 2048];
        while data.len() < 16384 {
            let rem = deadline.saturating_duration_since(tokio::time::Instant::now());
            if rem.is_zero() {
                break;
            }
            match tokio::time::timeout(rem, stream.read(&mut tmp)).await {
                Ok(Ok(0)) => break,
                Ok(Ok(n)) => data.extend_from_slice(&tmp[..n]),
                _ => break,
            }
        }
        let text = std::str::from_utf8(&data).ok()?;
        let status_line = text.lines().next().unwrap_or("");
        if !status_line.contains(" 200 ") {
            return None;
        }
        let body = text.split("\r\n\r\n").nth(1)?;
        parse_probe_geo_json(body)
    }

    #[cfg(feature = "tor-exit-country")]
    async fn probe_exit_geo(client: &Client, prefs: &Prefs) -> Option<(ProbeGeo, &'static str)> {
        use std::sync::atomic::Ordering;

        let inner = async {
            // 1. If the user configured a personal --towix-relay worker, probe its ?geo=1
            //    endpoint first (Cloudflare request.cf city/IP, zero load on oryvex.top).
            if let Some((relay_host, relay_secret)) = crate::bridges::towix_relay_parts() {
                let relay_path = format!("/?geo=1&secret={relay_secret}");
                if let Some(geo) = fetch_geo_over_tls(client, prefs, &relay_host, &relay_path).await {
                    return Some((geo, "towix-relay"));
                }
            }
            let total = GEO_PROVIDERS.len();
            let start = PREFERRED_GEO_IDX.load(Ordering::Relaxed) % total;
            for step in 0..3.min(total) {
                let idx = (start + step) % total;
                let (host, path) = GEO_PROVIDERS[idx];
                if let Some(geo) = fetch_geo_over_tls(client, prefs, host, path).await {
                    PREFERRED_GEO_IDX.store(idx, Ordering::Relaxed);
                    return Some((geo, host));
                }
            }
            // Rotate preferred provider forward so the next probe tries fresh external GeoIP mirrors
            PREFERRED_GEO_IDX.store((start + 2) % total, Ordering::Relaxed);
            if let Some(geo) = fetch_geo_over_http(
                client,
                prefs,
                "ip-api.com",
                "/json/?fields=status,countryCode,regionName,city,query",
            )
            .await
            {
                return Some((geo, "ip-api.com"));
            }
            probe_exit_ip(client, prefs).await.map(|ip| {
                (
                    ProbeGeo {
                        ip,
                        country: String::new(),
                        city: String::new(),
                        region: String::new(),
                    },
                    "plain-ip",
                )
            })
        };

        tokio::time::timeout(Duration::from_secs(16), inner)
            .await
            .ok()
            .flatten()
    }

    #[cfg(not(feature = "tor-exit-country"))]
    async fn probe_exit_geo(_client: &Client, _prefs: &Prefs) -> Option<(ProbeGeo, &'static str)> {
        None
    }

    async fn best_in_country(
        client: &Client,
        cc: &str,
        base: &Prefs,
        host: &str,
        port: u16,
    ) -> Option<(Prefs, Duration, Duration, usize)> {
        use futures::stream::{FuturesUnordered, StreamExt};

        let upper = cc.to_uppercase();
        let targets = exit_target_ips();
        let excluded = parse_exclude_cidrs();
        let target_city = requested_exit_city();
        let has_city_req = target_city.is_some();
        let has_targets = !targets.is_empty();
        // Always live-probe GeoIP when tor-exit-country is enabled so exits whose
        // Arti embedded GeoIP country disagrees with live GeoIP (e.g. EU IP in US)
        // are detected and rejected before pinning the circuit.
        let need_geo_probe = cfg!(feature = "tor-exit-country")
            || has_city_req
            || has_targets
            || !excluded.is_empty();
        let waves: usize = if has_city_req || has_targets {
            5
        } else if need_geo_probe {
            3
        } else {
            1
        };
        let per_wave: usize = if has_city_req || has_targets {
            6
        } else {
            BEST_PROBES
        };
        let search_started = std::time::Instant::now();
        let search_budget = Duration::from_secs(65);
        let wave_budget = Duration::from_secs(20);

        if let Some(ref req_city) = target_city {
            log::info!(
                "[*] tor exit: searching {upper} for city \"{req_city}\" (up to {waves} waves x {per_wave} circuits, strict={})",
                exit_strict()
            );
        }

        let mut answered = 0usize;
        let mut slowest = Duration::ZERO;
        let mut best_any: Option<(Prefs, Duration)> = None;
        let mut best_verified_country: Option<(Prefs, Duration, ProbeGeo)> = None;
        let mut verified_country_hits = 0usize;
        let mut best_city_ip: Option<(Prefs, Duration, String)> = None;
        let mut verified_matches: Vec<(Prefs, Duration, ProbeGeo)> = Vec::new();
        let mut seen_cities: Vec<String> = Vec::new();

        for wave in 0..waves {
            if has_city_req && search_started.elapsed() >= search_budget {
                log::warn!(
                    "[-] tor exit: city search budget ({}s) reached after {answered} circuits",
                    search_budget.as_secs()
                );
                break;
            }
            if let Some(ref req_city) = target_city {
                log::info!(
                    "[*] tor exit: wave {}/{waves} — probing {per_wave} circuits in {upper} for {req_city}...",
                    wave + 1
                );
            } else {
                log::info!(
                    "[*] tor exit: wave {}/{waves} — probing {per_wave} circuits in {upper}...",
                    wave + 1
                );
            }

            let mut pool = FuturesUnordered::new();
            for n in 0..per_wave {
                let client = client.clone();
                let host = host.to_string();
                let prefs = isolated(base);
                pool.push(async move {
                    let started = std::time::Instant::now();
                    if need_geo_probe {
                        let geo = probe_exit_geo(&client, &prefs).await;
                        let took = started.elapsed();
                        let ok = geo.is_some();
                        (n, prefs, took, ok, geo)
                    } else {
                        let outcome = tokio::time::timeout(
                            EXIT_PROBE,
                            dial(&client, &host, port, Some(&prefs)),
                        )
                        .await;
                        let took = started.elapsed();
                        let ok = matches!(outcome, Ok(Ok(_)));
                        (n, prefs, took, ok, None)
                    }
                });
            }

            let wave_deadline = tokio::time::Instant::now() + wave_budget;
            let mut wave_answered = 0usize;
            let mut wave_completed = 0usize;
            while let Ok(Some((n, prefs, took, ok, exit_geo))) =
                tokio::time::timeout_at(wave_deadline, pool.next()).await
            {
                wave_completed += 1;
                if !ok {
                    continue;
                }
                answered += 1;
                if took > slowest {
                    slowest = took;
                }
                let idx = wave * per_wave + n + 1;

                wave_answered += 1;
                if let Some((geo, provider)) = exit_geo {
                    let is_excl = is_excluded_ip(&geo.ip, &excluded);
                    let loc_desc = if !geo.city.is_empty() {
                        if !geo.region.is_empty() && !geo.region.eq_ignore_ascii_case(&geo.city) {
                            format!("{}, {}", geo.city, geo.region)
                        } else {
                            geo.city.clone()
                        }
                    } else if !geo.region.is_empty() {
                        geo.region.clone()
                    } else {
                        "unknown city".to_string()
                    };

                    if is_excl {
                        log::info!(
                            "[*] tor exit: {upper} circuit {idx} answered in {} ms ({} / {}, excluded)",
                            took.as_millis(),
                            loc_desc,
                            geo.ip
                        );
                        continue;
                    }

                    // Reject any circuit whose live GeoIP country disagrees with the requested
                    // country (Arti's embedded GeoIP DB can misclassify leased/reassigned IPs).
                    let country_check = country_matches_requested(&geo, cc);
                    if country_check == Some(false) {
                        log::info!(
                            "[*] tor exit: rejected circuit #{idx} ({loc_desc}, {} / {}) in {} ms via {provider} — wanted country {upper}",
                            geo.country,
                            geo.ip,
                            took.as_millis()
                        );
                        continue;
                    }

                    if let Some(ref req_city) = target_city {
                        match city_matches_requested(&geo, cc, req_city) {
                            Some(true) => {
                                let verified_label = if !geo.city.is_empty() {
                                    geo.city.clone()
                                } else if !geo.region.is_empty() {
                                    geo.region.clone()
                                } else {
                                    req_city.clone()
                                };
                                log::info!(
                                    "[+] tor exit: verified {verified_label}, {upper} ({}) in {} ms via {provider} (wave {}/{waves})",
                                    geo.ip,
                                    took.as_millis(),
                                    wave + 1
                                );
                                verified_matches.push((prefs, took, geo));
                                if verified_matches.len() >= 2
                                    || (wave >= 1 && !verified_matches.is_empty())
                                {
                                    let (best_p, best_d, best_g) = verified_matches
                                        .into_iter()
                                        .min_by_key(|(_, d, _)| *d)
                                        .unwrap();
                                    let city_name = if !best_g.city.is_empty() {
                                        best_g.city
                                    } else {
                                        req_city.clone()
                                    };
                                    log::info!(
                                        "[+] tor exit: verified {city_name}, {upper} ({}) in {} ms",
                                        best_g.ip,
                                        best_d.as_millis()
                                    );
                                    return Some((best_p, best_d, slowest, answered));
                                }
                                continue;
                            }
                            Some(false) => {
                                if !loc_desc.is_empty() && loc_desc != "unknown city" && seen_cities.len() < 8 && !seen_cities.contains(&loc_desc) {
                                    seen_cities.push(loc_desc.clone());
                                }
                                log::info!(
                                    "[*] tor exit: rejected circuit #{idx} ({loc_desc}, {} / {}) in {} ms via {provider} — wanted {req_city}",
                                    if geo.country.is_empty() { upper.as_str() } else { geo.country.as_str() },
                                    geo.ip,
                                    took.as_millis()
                                );
                                continue;
                            }
                            None => {
                                // Live GeoIP did not return a city string (and country did not mismatch).
                                // Allow IP-list fallback only when the IP is in the city's target list.
                                if has_targets
                                    && (targets.matches_exact(&geo.ip)
                                        || targets.matches_city(&geo.ip))
                                {
                                    log::info!(
                                        "[+] tor exit: verified {req_city}, {upper} ({}) in {} ms (IP fallback, wave {})",
                                        geo.ip,
                                        took.as_millis(),
                                        wave + 1
                                    );
                                    verified_matches.push((prefs, took, geo));
                                    if verified_matches.len() >= 2
                                        || (wave >= 1 && !verified_matches.is_empty())
                                    {
                                        let (best_p, best_d, best_g) = verified_matches
                                            .into_iter()
                                            .min_by_key(|(_, d, _)| *d)
                                            .unwrap();
                                        log::info!(
                                            "[+] tor exit: verified {req_city}, {upper} ({}) in {} ms",
                                            best_g.ip,
                                            best_d.as_millis()
                                        );
                                        return Some((best_p, best_d, slowest, answered));
                                    }
                                } else {
                                    log::info!(
                                        "[*] tor exit: skipped {upper} circuit {idx} (no live city for {}) — requested {req_city}",
                                        geo.ip
                                    );
                                }
                                continue;
                            }
                        }
                    }

                    log::info!(
                        "[*] tor exit: {upper} circuit {idx} answered in {} ms ({loc_desc}, exit IP {})",
                        took.as_millis(),
                        geo.ip
                    );
                    if has_targets && targets.matches_exact(&geo.ip) {
                        log::info!(
                            "[+] tor exit: matched exact requested exit node IP {} in {} ms (wave {})",
                            geo.ip,
                            took.as_millis(),
                            wave + 1
                        );
                        return Some((prefs, took, slowest, answered));
                    } else if has_targets && targets.matches_city(&geo.ip) {
                        if targets.exact.is_empty() || wave >= 1 {
                            log::info!(
                                "[+] tor exit: matched requested city exit IP {} in {} ms (wave {})",
                                geo.ip,
                                took.as_millis(),
                                wave + 1
                            );
                            return Some((prefs, took, slowest, answered));
                        }
                        let better = match &best_city_ip {
                            Some((_, held, _)) => took < *held,
                            None => true,
                        };
                        if better {
                            best_city_ip = Some((prefs.clone(), took, geo.ip.clone()));
                        }
                    } else if !has_targets && country_check == Some(true) {
                        verified_country_hits += 1;
                        let better_cc = match &best_verified_country {
                            Some((_, held, _)) => took < *held,
                            None => true,
                        };
                        if better_cc {
                            best_verified_country = Some((prefs.clone(), took, geo.clone()));
                        }
                        if verified_country_hits >= 2 || wave >= 1 {
                            if let Some((best_p, best_d, best_g)) = best_verified_country.take() {
                                log::info!(
                                    "[+] tor exit: verified country {upper} ({}) in {} ms via {provider} (wave {}/{waves})",
                                    best_g.ip,
                                    best_d.as_millis(),
                                    wave + 1
                                );
                                return Some((best_p, best_d, slowest, answered));
                            }
                        }
                    }
                } else {
                    log::info!(
                        "[*] tor exit: {upper} circuit {idx} of {per_wave} answered in {} ms",
                        took.as_millis()
                    );
                }

                let better_any = match &best_any {
                    Some((_, held)) => took < *held,
                    None => true,
                };
                if better_any {
                    best_any = Some((prefs, took));
                }
            }

            let wave_timed_out = per_wave.saturating_sub(wave_completed);
            if let Some(ref req_city) = target_city {
                log::info!(
                    "[*] tor exit: wave {}/{waves} complete — {wave_answered}/{per_wave} answered, {wave_timed_out} timed out, {} matched {req_city} ({}s elapsed)",
                    wave + 1,
                    verified_matches.len(),
                    search_started.elapsed().as_secs()
                );
            }
            if !verified_matches.is_empty() && (verified_matches.len() >= 2 || wave >= 1) {
                let (best_p, best_d, best_g) = verified_matches
                    .into_iter()
                    .min_by_key(|(_, d, _)| *d)
                    .unwrap();
                let city_name = if !best_g.city.is_empty() {
                    best_g.city
                } else {
                    target_city.clone().unwrap_or_default()
                };
                log::info!(
                    "[+] tor exit: verified {city_name}, {upper} ({}) in {} ms",
                    best_g.ip,
                    best_d.as_millis()
                );
                return Some((best_p, best_d, slowest, answered));
            }
            if !has_city_req && !has_targets && best_verified_country.is_some() {
                break;
            }
            if !need_geo_probe && !has_city_req && !has_targets && best_any.is_some() {
                break;
            }
        }

        if let Some((best_p, best_d, best_g)) =
            verified_matches.into_iter().min_by_key(|(_, d, _)| *d)
        {
            let city_name = if !best_g.city.is_empty() {
                best_g.city
            } else {
                target_city.clone().unwrap_or_default()
            };
            log::info!(
                "[+] tor exit: verified {city_name}, {upper} ({}) in {} ms",
                best_g.ip,
                best_d.as_millis()
            );
            return Some((best_p, best_d, slowest, answered));
        }

        if let Some(ref req_city) = target_city {
            if exit_strict() {
                let sample = if seen_cities.is_empty() {
                    "none".to_string()
                } else {
                    seen_cities.join(", ")
                };
                log::warn!(
                    "[-] tor exit: no live exit in {req_city}, {upper} after {answered} circuits ({}s); saw cities: {sample}",
                    search_started.elapsed().as_secs()
                );
                return None;
            }
            if let Some((prefs, took)) = best_any {
                log::warn!(
                    "[-] tor exit: no live exit in {req_city}, {upper} answered; falling back to fastest {upper} circuit"
                );
                return Some((prefs, took, slowest, answered));
            }
            return None;
        }

        if let Some((prefs, took, ip)) = best_city_ip {
            log::info!(
                "[+] tor exit: matched requested city exit IP {ip} in {} ms",
                took.as_millis()
            );
            return Some((prefs, took, slowest, answered));
        }
        if has_targets {
            if exit_strict() {
                log::warn!(
                    "[-] tor exit: requested city/node IPs did not appear in {} probes for {upper}; strict mode forbids wrong-city fallback",
                    waves * per_wave
                );
                return None;
            }
            if let Some((prefs, took)) = best_any {
                log::warn!(
                    "[-] tor exit: requested city/node IPs did not appear in {} probes for {upper}; using fastest non-excluded {upper} circuit",
                    waves * per_wave
                );
                return Some((prefs, took, slowest, answered));
            }
            return None;
        }
        if let Some((prefs, took, geo)) = best_verified_country {
            log::info!(
                "[+] tor exit: verified country {upper} ({}) in {} ms",
                geo.ip,
                took.as_millis()
            );
            return Some((prefs, took, slowest, answered));
        }
        if need_geo_probe && exit_strict() {
            log::warn!(
                "[-] tor exit: no live-verified {upper} exit answered in {} probes; strict mode forbids unverified fallback",
                waves * per_wave
            );
            return None;
        }
        best_any.map(|(prefs, took)| (prefs, took, slowest, answered))
    }

    fn exit_strict() -> bool {
        matches!(
            std::env::var("ORYVEXCORE_TOR_EXIT_STRICT")
                .unwrap_or_default()
                .trim()
                .to_lowercase()
                .as_str(),
            "1" | "true" | "yes" | "on"
        )
    }

    const AUTO_LINE: &str = "[+] tor exit: using auto (tor picks a fast exit, weighted by bandwidth)";

    /// Picks the exit the proxy leaves from, as `--tor-exit` asks, and says which in the log:
    /// every path ends in one "tor exit: using" line the apps wait for.
    async fn choose_exit(client: &Client, state: &Path) -> Result<Option<Prefs>> {
        let choice = crate::tor_exits::choice();
        let dir = crate::tor_exits::load(state);
        crate::tor_exits::announce(&dir);

        if choice == ExitChoice::Auto {
            if crate::bridges::is_towix() {
                log::info!("[*] towix: racing 3 parallel circuits for fastest verified throughput");
                let probes = (0..3).map(|i| async move {
                    let iso = isolated(&Prefs::default());
                    match verify_http_stream(client, Some(&iso), Duration::from_secs(12)).await {
                        Ok(took) => Some((i + 1, iso, took)),
                        Err(_) => None,
                    }
                });
                let results = futures::future::join_all(probes).await;
                if let Some((idx, chosen, took)) = results.into_iter().flatten().min_by_key(|(_, _, d)| *d) {
                    log::info!(
                        "[+] tor exit: using auto (verified circuit #{idx} in {} ms)",
                        took.as_millis()
                    );
                    return Ok(Some(chosen));
                }
            }
            log::info!("{AUTO_LINE}");
            return Ok(None);
        }
        if !cfg!(feature = "tor-exit-country") {
            log::warn!(
                "[-] tor exit: this build cannot pick an exit country (it was built without the \
                 tor-exit-country feature); --tor-exit {} is ignored",
                choice.label()
            );
            log::info!("{AUTO_LINE}");
            return Ok(None);
        }

        let (candidates, fastest) = match &choice {
            ExitChoice::Countries(list) => (list.clone(), false),
            _ => (dir.fastest_candidates(FASTEST_CANDIDATES), true),
        };
        let shown: Vec<String> = candidates.iter().map(|cc| cc.to_uppercase()).collect();
        if fastest {
            log::info!(
                "[*] tor exit: measuring {} countries for the fastest exit: {}",
                candidates.len(),
                shown.join(", ")
            );
        }

        let (host, port) = proof_target();
        let mut best: Option<(String, Duration, Prefs)> = None;
        let target_city = requested_exit_city();
        // Always probe & pin a live-GeoIP-verified circuit when an explicit country is requested
        // (even if --tor-exit-best was not passed), so Arti never silently serves a wrong-country IP.
        let _prefer_best = crate::tor_exits::best_node();
        let best_node = !fastest;

        for cc in &candidates {
            let Some(prefs) = prefs_for(cc) else {
                continue;
            };
            let upper = cc.to_uppercase();
            if best_node {
                log::info!(
                    "[*] tor exit: trying {upper} ({}), measuring {BEST_PROBES} exits for the best one",
                    dir.name_of(cc)
                );
                match best_in_country(client, cc, &prefs, &host, port).await {
                    Some((chosen, took, slowest, answered)) => {
                        log::info!(
                            "[=] tor-exit-best {{\"cc\":\"{cc}\",\"probes\":{BEST_PROBES},\"answered\":{answered},\"ms\":{},\"slowest_ms\":{}}}",
                            took.as_millis(),
                            slowest.as_millis()
                        );
                        log::info!(
                            "[+] tor exit: using {cc} ({}), the best of {answered} exits, answered in {} ms",
                            dir.name_of(cc),
                            took.as_millis()
                        );
                        return Ok(Some(chosen));
                    }
                    None => {
                        log::warn!("[-] tor exit: no exit in {upper} answered");
                        continue;
                    }
                }
            }
            log::info!("[*] tor exit: trying {upper} ({})", dir.name_of(cc));
            let started = std::time::Instant::now();
            match tokio::time::timeout(EXIT_PROBE, dial(client, &host, port, Some(&prefs))).await {
                Ok(Ok(_stream)) => {
                    let took = started.elapsed();
                    log::info!("[*] tor exit: {upper} answered in {} ms", took.as_millis());
                    if !fastest {
                        log::info!(
                            "[+] tor exit: using {cc} ({}), answered in {} ms",
                            dir.name_of(cc),
                            took.as_millis()
                        );
                        return Ok(Some(prefs));
                    }
                    let better = match &best {
                        Some((_, held, _)) => took < *held,
                        None => true,
                    };
                    if better {
                        best = Some((cc.clone(), took, prefs));
                    }
                }
                Ok(Err(e)) => log::warn!("[-] tor exit: {upper} did not answer: {e}"),
                Err(_) => log::warn!(
                    "[-] tor exit: {upper} stayed silent for {}s",
                    EXIT_PROBE.as_secs()
                ),
            }
        }

        if let Some((cc, took, prefs)) = best {
            log::info!(
                "[+] tor exit: using {cc} ({}), the fastest at {} ms",
                dir.name_of(&cc),
                took.as_millis()
            );
            return Ok(Some(prefs));
        }

        if exit_strict() {
            if let Some(ref city) = target_city {
                return Err(OryvexCoreError::Other(format!(
                    "no live tor exit in {city} ({}) answered, and --tor-exit-strict forbids connecting to another city",
                    shown.join(", ")
                )));
            }
            return Err(OryvexCoreError::Other(format!(
                "no tor exit in {} answered, and --tor-exit-strict forbids any other",
                shown.join(", ")
            )));
        }
        if let ExitChoice::Countries(list) = &choice {
            if let Some(first_cc) = list.first() {
                if let Some(enforced) = prefs_for(first_cc) {
                    log::warn!(
                        "[-] tor exit: probe for {} timed out; enforcing exit country {} ({}) for all streams",
                        shown.join(", "),
                        first_cc.to_uppercase(),
                        dir.name_of(first_cc)
                    );
                    log::info!(
                        "[+] tor exit: using {first_cc} ({}), enforced",
                        dir.name_of(first_cc)
                    );
                    return Ok(Some(enforced));
                }
            }
        }
        log::warn!(
            "[-] tor exit: no exit in {} answered; leaving wherever tor picks",
            shown.join(", ")
        );
        log::info!("{AUTO_LINE}");
        Ok(None)
    }

    async fn serve(
        listener: TcpListener,
        http: Option<TcpListener>,
        client: Client,
        prefs: Option<Prefs>,
        kind: &'static str,
    ) -> Result<()> {
        let shared_prefs = std::sync::Arc::new(tokio::sync::RwLock::new(prefs));

        // Lightweight keepalive & country/city-drift guard: every 5 minutes while a country
        // (and optional city) is pinned, verify the pinned isolation group still exits from
        // the requested location and re-select automatically if Arti rotated to a wrong country/city.
        let keepalive_prefs = shared_prefs.clone();
        let keepalive_client = client.clone();
        let keepalive_guard = async move {
            if let ExitChoice::Countries(list) = crate::tor_exits::choice() {
                if let Some(cc) = list.first().cloned() {
                    let req_city = requested_exit_city();
                    let label = match &req_city {
                        Some(city) => format!("{city}, {}", cc.to_uppercase()),
                        None => cc.to_uppercase(),
                    };
                    let mut tick = tokio::time::interval(Duration::from_secs(300));
                    tick.tick().await; // skip immediate first tick
                    loop {
                        tick.tick().await;
                        let current = keepalive_prefs.read().await.clone();
                        let Some(cur_prefs) = current else {
                            continue;
                        };
                        log::info!("[*] tor exit: keepalive verifying pinned {label} circuit...");
                        if let Some((geo, provider)) = probe_exit_geo(&keepalive_client, &cur_prefs).await {
                            let drifted = match &req_city {
                                Some(city) => city_matches_requested(&geo, &cc, city) == Some(false),
                                None => country_matches_requested(&geo, &cc) == Some(false),
                            };
                            if drifted {
                                log::warn!(
                                    "[-] tor exit: pinned circuit drifted to {}, {} ({}) via {provider} instead of {label}; re-selecting verified exit",
                                    geo.city,
                                    geo.country,
                                    geo.ip
                                );
                                if let Some(base) = prefs_for(&cc) {
                                    let (host, port) = proof_target();
                                    if let Some((fresh, took, _, _)) =
                                        best_in_country(&keepalive_client, &cc, &base, &host, port).await
                                    {
                                        *keepalive_prefs.write().await = Some(fresh);
                                        log::info!(
                                            "[+] tor exit: re-pinned verified {label} circuit in {} ms",
                                            took.as_millis()
                                        );
                                    }
                                }
                            }
                        }
                    }
                }
            }
            std::future::pending::<std::convert::Infallible>().await
        };

        let connector_prefs = shared_prefs.clone();
        let connector = move |host: String, port: u16| {
            let client = client.clone();
            let prefs_lock = connector_prefs.clone();
            async move {
                let prefs = prefs_lock.read().await.clone();
                dial(&client, host.as_str(), port, prefs.as_ref())
                    .await
                    .map(|stream| {
                        use tokio_util::compat::FuturesAsyncReadCompatExt;
                        stream.compat()
                    })
                    .map_err(std::io::Error::other)
            }
        };

        // Served inside this future, so that it ends with it, letting go of its port, also when
        // the future is dropped as the core ends. Its failing leaves the socks5 one serving.
        let http_connector = connector.clone();
        let http_proxy = async move {
            if let Some(http_listener) = http {
                if let Err(e) = crate::socks::serve_http_connector(
                    http_listener,
                    "tor http proxy",
                    http_connector,
                )
                .await
                {
                    log::error!("[-] the tor http proxy stopped: {e}");
                }
            }
            std::future::pending::<std::convert::Infallible>().await
        };

        tokio::select! {
            outcome = crate::socks::serve_connector(listener, kind, connector) => outcome,
            never = http_proxy => match never {},
            never = keepalive_guard => match never {},
        }
    }

    /// The upstream proxy tor dials through when no tunnel carries it, see
    /// [crate::upstream::Upstream::socks_address].
    fn upstream_socks() -> Option<SocketAddr> {
        crate::upstream::configured()?.socks_address()
    }

    /// Says how tor reaches the network when no tunnel carries it: through the upstream proxy, or
    /// directly when there is none; with one tor cannot dial through, tor does not start.
    fn announce_upstream() {
        let Some(proxy) = crate::upstream::configured() else {
            return;
        };
        match proxy.socks_address() {
            Some(address) => {
                log::info!("[*] tor dials out through the upstream proxy at {address}")
            }
            None => log::warn!(
                "[-] tor cannot dial through the upstream proxy at {}, which is no socks5 address \
                 without a password; it does not connect directly instead",
                proxy.endpoint()
            ),
        }
    }

    /// Waits for the core's socks5 server on `through`: the core holds its listener from its start
    /// and answers once a tunnel serves it.
    async fn wait_for_proxy(through: SocketAddr) {
        crate::socks::until_answered(through, Duration::from_secs(2), || {
            log::info!("[*] tor is waiting for the tunnel proxy at {through}")
        })
        .await
    }

    pub async fn run_chain(through: SocketAddr, state: PathBuf) -> Result<()> {
        init_tracing();
        let listen = listen_address();
        // Both held from the start, as the core holds its own: the user dials them while the
        // tunnel and Tor come up, and no other program may take them meanwhile.
        let listener = crate::socks::bind_listener("tor socks5", listen, "--tor-bind").await?;
        let listen = listener.local_addr().unwrap_or(listen);
        let http = bind_http().await?;

        wait_for_proxy(through).await;
        log::info!("[*] bootstrapping tor through the tunnel at {through}");

        let client = establish(&state, Some(through), FOREVER).await?;
        log::info!("[+] tor is ready; {listen} leaves through tor, carried by the tunnel");
        let prefs = choose_exit(&client, &state).await?;
        tokio::spawn(crate::tor_exits::refresh_in_background(
            state.clone(),
            crate::socks::dialable(listen),
        ));

        serve(listener, http, client, prefs, "tor socks5").await
    }

    /// Tor with no tunnel underneath it, serving `listener`, which the core holds on `listen` from
    /// its start; its http proxy is held from the start as well.
    pub async fn run_only(
        listener: TcpListener,
        http_listener: Option<TcpListener>,
        listen: SocketAddr,
        state: PathBuf,
    ) -> Result<()> {
        init_tracing();
        // The port the system gave, where --bind names port 0.
        let listen = listener.local_addr().unwrap_or(listen);
        let http = match http_listener {
            Some(h) => Some(h),
            None => bind_http().await?,
        };

        if crate::bridges::is_towix() {
            log::info!("[*] bootstrapping Towix Core with fast-resume & full auto-failover");
        } else {
            log::info!("[*] bootstrapping tor with no tunnel underneath it");
        }
        announce_upstream();

        const MAX_VERIFY_ROTATIONS: usize = 3;
        let mut verify_rotations: usize = 0;
        let (client, prefs) = loop {
            let client = establish(&state, None, FOREVER).await?;
            let mut prefs = choose_exit(&client, &state).await?;
            if crate::bridges::is_towix() {
                // Verify real end-to-end HTTP bytes flow before declaring ready (prevents 0 B/s false-connected).
                let mut verified = false;
                let constrained = prefs.is_some();
                let max_attempts = if constrained { 4 } else { 3 };
                for attempt in 1..=max_attempts {
                    // On attempt 3 for a country-pinned exit, re-probe and pick a fresh exit relay
                    // in the same country so a single stalled exit (e.g. CA) recovers automatically
                    // without switching to Auto or forcing the user to reconnect manually.
                    if constrained && attempt == 3 {
                        log::info!("[*] towix: re-selecting a fresh exit relay in the chosen country");
                        if let Ok(fresh_exit) = choose_exit(&client, &state).await {
                            prefs = fresh_exit;
                        }
                    }
                    let active_prefs = if attempt == 1 {
                        prefs.clone()
                    } else if requested_exit_city().is_some() {
                        log::info!("[*] towix: re-verifying city-pinned exit circuit");
                        if let Ok(fresh_exit) = choose_exit(&client, &state).await {
                            prefs = fresh_exit;
                        }
                        prefs.clone()
                    } else {
                        let base = prefs.clone().unwrap_or_default();
                        let fresh = isolated(&base);
                        prefs = Some(fresh.clone());
                        Some(fresh)
                    };
                    match verify_http_stream(&client, active_prefs.as_ref(), Duration::from_secs(9)).await {
                        Ok(rtt) => {
                            log::info!(
                                "[+] towix: live throughput verified ({} ms)",
                                rtt.as_millis()
                            );
                            verified = true;
                            break;
                        }
                        Err(e) => {
                            log::warn!(
                                "[-] towix: live traffic check {attempt}/{max_attempts} failed ({e}); rotating circuit"
                            );
                        }
                    }
                }
                if !verified {
                    verify_rotations += 1;
                    if verify_rotations >= MAX_VERIFY_ROTATIONS {
                        return Err(OryvexCoreError::Other(
                            "Towix connected to a bridge but could not pass live traffic after 3 bridge rotations. Check your network or firewall rules for lyrebird.exe.".into()
                        ));
                    }
                    log::warn!("[-] towix: bridge passed bootstrap but carried 0 bytes (rotation {verify_rotations}/{MAX_VERIFY_ROTATIONS}); switching to fresh bridges");
                    tokio::time::sleep(Duration::from_secs(2)).await;
                    continue;
                }
            }
            break (client, prefs);
        };
        if let Some(ref h) = http {
            if let Ok(addr) = h.local_addr() {
                log::info!("[+] http proxy listening on {addr}");
            }
        }
        if crate::bridges::is_towix() {
            log::info!("[+] towix is ready; {listen} leaves through Towix (Multi-Transport)");
        }
        log::info!("[+] tor is ready; {listen} leaves through tor");
        tokio::spawn(crate::tor_exits::refresh_in_background(
            state.clone(),
            crate::socks::dialable(listen),
        ));

        serve(listener, http, client, prefs, "tor socks5").await
    }

    /// Starts Tor for the tunnel to be dialled through: its socks5 address, and the handle that
    /// ends it with the core.
    pub async fn start_reverse(state: PathBuf) -> Result<(SocketAddr, tokio::task::AbortHandle)> {
        init_tracing();
        let listen = listen_address();
        let listener = crate::socks::bind_listener("tor socks5", listen, "--tor-bind").await?;
        // Where the tunnel dials Tor: where its listener is bound, a port 0 asked for being the port
        // the system picked.
        let dialled = crate::socks::dialable(listener.local_addr().unwrap_or(listen));

        log::info!("[*] bootstrapping tor; the tunnel will be dialled through it");
        // The upstream is still the proxy oryvexcore was given: the caller points it at tor once tor is up.
        announce_upstream();

        let client = establish(&state, None, REVERSE_ATTEMPTS).await?;
        log::info!("[+] tor is ready; the tunnel goes out through {dialled}");

        let serving = tokio::spawn(async move {
            let served = match bind_http().await {
                // The tunnel's own exit is warp's: the tor exit country does not apply here.
                Ok(http) => serve(listener, http, client, None, "tor socks5").await,
                Err(e) => Err(e),
            };
            if let Err(e) = served {
                log::error!("[-] the tor proxy stopped: {e}");
            }
        });

        Ok((dialled, serving.abort_handle()))
    }

    fn prepare_dir(path: &Path) -> Result<()> {
        std::fs::create_dir_all(path)?;

        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let mut perms = std::fs::metadata(path)?.permissions();
            perms.set_mode(0o700);
            std::fs::set_permissions(path, perms)?;
        }

        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The hold on the tor settings of a test: the variables are the whole process's, and the
    /// tests run side by side, so each test holds them first, or one clearing them would wipe a
    /// value another had just set. They start out clear, and are cleared again as the hold is
    /// let go, also by a test that failed half way.
    struct SettingsHeld(std::sync::MutexGuard<'static, ()>);

    impl Drop for SettingsHeld {
        fn drop(&mut self) {
            clear();
        }
    }

    /// Waits for the hold on the tor settings, see `SettingsHeld`. A test that failed while it
    /// held them poisoned the lock, but cleared them all the same, so the lock is taken anyway.
    fn hold_settings() -> SettingsHeld {
        static SETTINGS: std::sync::OnceLock<std::sync::Mutex<()>> = std::sync::OnceLock::new();
        let held = SETTINGS
            .get_or_init(|| std::sync::Mutex::new(()))
            .lock()
            .unwrap_or_else(std::sync::PoisonError::into_inner);
        clear();
        SettingsHeld(held)
    }

    fn clear() {
        std::env::remove_var("ORYVEXCORE_TOR");
        std::env::remove_var("ORYVEXCORE_TOR_DIR");
        std::env::remove_var("ORYVEXCORE_TOR_BIND");
        std::env::remove_var("ORYVEXCORE_TOR_BRIDGES");
        std::env::remove_var("ORYVEXCORE_TOR_PT");
        std::env::remove_var("ORYVEXCORE_TOR_EXIT");
        std::env::remove_var("ORYVEXCORE_TOR_EXIT_STRICT");
        std::env::remove_var("ORYVEXCORE_TOR_EXIT_BEST");
        std::env::remove_var("ORYVEXCORE_TOR_EXIT_CITY");
    }

    #[test]
    fn every_mode_has_a_spelling() {
        let _settings = hold_settings();
        assert_eq!(mode(), Mode::Off);
        for written in ["1", "on", "chain", "yes"] {
            std::env::set_var("ORYVEXCORE_TOR", written);
            assert_eq!(mode(), Mode::Chain, "{written}");
        }
        for written in ["reverse", "rev", "warp-over-tor"] {
            std::env::set_var("ORYVEXCORE_TOR", written);
            assert_eq!(mode(), Mode::Reverse, "{written}");
        }
        for written in ["only", "alone", "tor-only", "direct"] {
            std::env::set_var("ORYVEXCORE_TOR", written);
            assert_eq!(mode(), Mode::Only, "{written}");
        }
        for written in ["0", "off", "false", "no"] {
            std::env::set_var("ORYVEXCORE_TOR", written);
            assert_eq!(mode(), Mode::Off, "{written}");
        }
    }

    #[test]
    fn the_state_dir_sits_beside_the_identity_file() {
        let _settings = hold_settings();
        assert_eq!(state_dir("oryvexcore.toml"), PathBuf::from("oryvexcore-tor"));
        assert_eq!(
            state_dir("/etc/oryvexcore/oryvexcore.toml"),
            PathBuf::from("/etc/oryvexcore/oryvexcore-tor")
        );
        std::env::set_var("ORYVEXCORE_TOR_DIR", "/var/lib/oryvexcore-tor");
        assert_eq!(
            state_dir("oryvexcore.toml"),
            PathBuf::from("/var/lib/oryvexcore-tor")
        );
    }

    #[test]
    fn the_tor_listener_has_a_default_of_its_own() {
        let _settings = hold_settings();
        assert_eq!(listen_address(), "127.0.0.1:1820".parse().unwrap());
        std::env::set_var("ORYVEXCORE_TOR_BIND", "127.0.0.1:9150");
        assert_eq!(listen_address(), "127.0.0.1:9150".parse().unwrap());
    }

    #[test]
    fn bridges_are_read_one_per_entry() {
        let _settings = hold_settings();
        assert!(bridge_lines().is_empty());
        std::env::set_var(
            "ORYVEXCORE_TOR_BRIDGES",
            "obfs4 192.0.2.55:38114 316E64 cert=abc iat-mode=0 ; obfs4 198.51.100.25:443 7DD627 cert=def",
        );
        let lines = bridge_lines();
        assert_eq!(lines.len(), 2);
        assert!(lines[0].starts_with("obfs4 192.0.2.55"));
        assert!(lines[1].starts_with("obfs4 198.51.100.25"));
    }

    #[test]
    fn country_matches_requested_verifies_live_geo_and_rejects_wrong_country() {
        let us = ProbeGeo {
            ip: "198.98.62.158".into(),
            country: "US".into(),
            city: "New York".into(),
            region: "New York".into(),
        };
        assert_eq!(country_matches_requested(&us, "us"), Some(true));
        assert_eq!(country_matches_requested(&us, "US"), Some(true));
        assert_eq!(country_matches_requested(&us, "de"), Some(false));

        let de = ProbeGeo {
            ip: "185.220.101.4".into(),
            country: "DE".into(),
            city: "Frankfurt".into(),
            region: "Hesse".into(),
        };
        assert_eq!(country_matches_requested(&de, "us"), Some(false));

        let unknown = ProbeGeo {
            ip: "185.220.101.4".into(),
            country: String::new(),
            city: String::new(),
            region: String::new(),
        };
        assert_eq!(country_matches_requested(&unknown, "us"), None);
    }

    #[test]
    fn city_matches_requested_verifies_live_geo_and_rejects_wrong_city() {
        let nyc = ProbeGeo {
            ip: "147.90.235.20".into(),
            country: "US".into(),
            city: "New York".into(),
            region: "New York".into(),
        };
        assert_eq!(city_matches_requested(&nyc, "us", "New York"), Some(true));

        let nyc_alt = ProbeGeo {
            ip: "198.98.62.158".into(),
            country: "US".into(),
            city: "New York City".into(),
            region: "New York".into(),
        };
        assert_eq!(city_matches_requested(&nyc_alt, "us", "New York"), Some(true));

        // Must reject Dallas when New York is requested
        let dallas = ProbeGeo {
            ip: "147.90.234.34".into(),
            country: "US".into(),
            city: "Dallas".into(),
            region: "Texas".into(),
        };
        assert_eq!(city_matches_requested(&dallas, "us", "New York"), Some(false));

        // Must reject mismatched country even if city name collides
        let wrong_cc = ProbeGeo {
            ip: "1.2.3.4".into(),
            country: "CA".into(),
            city: "New York".into(),
            region: "Ontario".into(),
        };
        assert_eq!(city_matches_requested(&wrong_cc, "us", "New York"), Some(false));

        // Missing live city returns None (allowing IP fallback only if country didn't mismatch)
        let empty_city = ProbeGeo {
            ip: "147.90.235.20".into(),
            country: "US".into(),
            city: String::new(),
            region: String::new(),
        };
        assert_eq!(city_matches_requested(&empty_city, "us", "New York"), None);
    }

    #[test]
    fn parse_probe_geo_json_reads_oryvex_geo_payload() {
        let body = r#"{"ok":true,"ip":"198.98.62.158","country_code":"US","city":"New York","region":"New York"}"#;
        let geo = parse_probe_geo_json(body).expect("valid geo json");
        assert_eq!(geo.ip, "198.98.62.158");
        assert_eq!(geo.country, "US");
        assert_eq!(geo.city, "New York");
        assert_eq!(geo.region, "New York");

        // External free GeoIP schemas (ipwho.is / freeipapi.com / get.geojs.io / ipinfo.io)
        let ext = r#"{"ipAddress":"185.220.101.4","countryCode":"DE","cityName":"Frankfurt","regionName":"Hesse"}"#;
        let g2 = parse_probe_geo_json(ext).expect("external geo json");
        assert_eq!(g2.ip, "185.220.101.4");
        assert_eq!(g2.country, "DE");
        assert_eq!(g2.city, "Frankfurt");
        assert_eq!(g2.region, "Hesse");
    }

    #[test]
    fn a_transport_may_be_named_or_assumed_to_be_obfs4() {
        let _settings = hold_settings();
        assert!(transports().is_empty());
        std::env::set_var("ORYVEXCORE_TOR_PT", "/usr/bin/lyrebird");
        assert_eq!(
            transports(),
            vec![("obfs4".to_string(), "/usr/bin/lyrebird".to_string())]
        );
        std::env::set_var(
            "ORYVEXCORE_TOR_PT",
            "obfs4=/usr/bin/lyrebird;snowflake=/usr/bin/snowflake-client",
        );
        assert_eq!(
            transports(),
            vec![
                ("obfs4".to_string(), "/usr/bin/lyrebird".to_string()),
                (
                    "snowflake".to_string(),
                    "/usr/bin/snowflake-client".to_string()
                ),
            ]
        );
    }
}

#[cfg(test)]
mod bridge_file_tests {
    use super::*;

    #[test]
    fn a_torrc_shaped_file_reads_line_by_line() {
        let text = "\
# my bridges
Bridge obfs4 1.2.3.4:443 ABCD cert=xx iat-mode=0

bridge obfs4 5.6.7.8:80 EF01 cert=yy iat-mode=0
9.9.9.9:443 0123456789012345678901234567890123456789
";
        let lines = read_bridge_lines(text);
        assert_eq!(lines.len(), 3);
        assert!(lines[0].starts_with("obfs4 1.2.3.4:443"));
        assert!(lines[1].starts_with("obfs4 5.6.7.8:80"));
        assert!(lines[2].starts_with("9.9.9.9:443"));
    }

    #[test]
    fn comments_and_blank_lines_carry_nothing() {
        assert!(read_bridge_lines("\n  \n# only a comment\n").is_empty());
    }
}
