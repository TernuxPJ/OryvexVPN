//! The Bypass route: no tunnel, no change of exit address. The engine (`oryvex-bypass`, C, in
//! `oryvexcore/bypass/`) is a SOCKS5 proxy that reshapes the first bytes of each connection (it
//! splits and reorders the TLS ClientHello or HTTP request, and sends decoys) so a filter that
//! matches the site name in the stream no longer sees it, and that answers names with its own
//! anti-poisoning resolver. oryvexcore runs it as a child process, waits for its ready line, then
//! reports it the way every other route does ("socks5 server listening on ..."), so the apps need
//! nothing special to drive it.
//!
//! What it beats: filters that inspect packets one by one (stateless DPI) and DNS poisoning.
//! What it does not: filters that reassemble the whole stream, or block by address. Use a tunnel
//! route for those.

use std::collections::HashMap;
use std::net::{Ipv4Addr, SocketAddr};
use std::path::PathBuf;
use std::process::Stdio;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use futures::stream::{FuturesUnordered, StreamExt};
use std::sync::Arc;
use std::time::{Duration, Instant};

use parking_lot::Mutex;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::UdpSocket;
use tokio::process::Command;

use crate::error::{OryvexCoreError, Result};
use crate::stats;

const BINARY_NAMES: &[&str] = &["oryvex-bypass", "liboryvex_bypass.so"];
const READY_TIMEOUT_SECS: u64 = 20;
const STATS_POLL_SECS: u64 = 2;

fn env_value(name: &str) -> Option<String> {
    std::env::var(name)
        .ok()
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty())
}

fn is_on(raw: &str) -> bool {
    matches!(
        raw.trim().to_ascii_lowercase().as_str(),
        "1" | "true" | "yes" | "on"
    )
}

fn is_off(raw: &str) -> bool {
    matches!(
        raw.trim().to_ascii_lowercase().as_str(),
        "0" | "false" | "no" | "off"
    )
}

/// True when this run is the Bypass route: `--bypass`, or `--protocol bypass`.
pub fn enabled() -> bool {
    if env_value("ORYVEXCORE_BYPASS").map(|v| is_on(&v)).unwrap_or(false) {
        return true;
    }
    env_value("ORYVEXCORE_PROTOCOL")
        .map(|v| v.eq_ignore_ascii_case("bypass"))
        .unwrap_or(false)
}

/// What the user chose for the engine.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Options {
    /// A fixed strategy such as `fake(ttl=4),split(sni)`. None: the engine tries techniques per
    /// site and keeps the one that works.
    pub strategy: Option<String>,
    /// Resolve names with the engine's anti-poisoning resolver.
    pub doh: bool,
    /// Drop QUIC datagrams so browsers fall back to TCP, which the techniques cover.
    pub drop_quic: bool,
    /// QUIC handling mode: "drop" | "desync" | "keep".
    pub quic_mode: String,
    /// Auto-probe profile: "balanced" | "aggressive" | "gaming".
    pub profile: String,
    /// Optional path for the per-network learned strategy cache file.
    pub strategy_cache: Option<String>,
    /// Optional custom DoH upstream URLs for multi-DoH fastest-race resolution.
    pub doh_urls: Vec<String>,
    /// Strict encrypted DNS: only the DoH forwarder answers (no plaintext/system fallback).
    pub dns_strict: bool,
    /// Allowed decoy hostnames passed via repeatable `--decoy-name` (up to 8).
    pub decoy_names: Vec<String>,
    /// ISP block-page IPs to refuse via repeatable `--block-ip`.
    pub block_ips: Vec<String>,
    /// Stand-in CIDR ranges to fail fast via `--fake-net`.
    pub fake_nets: Vec<String>,
    /// Domains to watch for voice/call starts via repeatable `--watch`.
    pub watch_domains: Vec<String>,
    /// Allow HTTP CONNECT / plain HTTP proxy requests on non-loopback binds (`--http-open`).
    pub http_open: bool,
    /// Optional upstream SOCKS5/HTTP proxy URI written to a private `--upstream-file`.
    pub upstream_proxy: Option<String>,
    /// Optional fallback SOCKS5/HTTP proxy URI written to a private `--fallback-file`.
    pub fallback_proxy: Option<String>,
    /// Optional ad/tracker blocklist path passed via `--adblock`.
    pub adblock_path: Option<String>,
    /// Allowlist domains exempt from adblock passed via repeatable `--allow`.
    pub allow_domains: Vec<String>,
    /// v4 | v6 | both
    pub ip: String,
    /// Anything else, passed to the engine as it is.
    pub extra: Vec<String>,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            strategy: None,
            doh: true,
            drop_quic: true,
            quic_mode: "drop".to_string(),
            profile: "balanced".to_string(),
            strategy_cache: None,
            doh_urls: Vec::new(),
            dns_strict: false,
            decoy_names: Vec::new(),
            block_ips: Vec::new(),
            fake_nets: Vec::new(),
            watch_domains: Vec::new(),
            http_open: false,
            upstream_proxy: None,
            fallback_proxy: None,
            adblock_path: None,
            allow_domains: Vec::new(),
            ip: "v4".to_string(),
            extra: Vec::new(),
        }
    }
}

impl Options {
    pub fn from_env() -> Self {
        let mut o = Self::default();
        o.strategy = env_value("ORYVEXCORE_BYPASS_STRATEGY").filter(|v| !v.eq_ignore_ascii_case("auto"));
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_DOH") {
            o.doh = !is_off(&v);
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_DROP_QUIC") {
            o.drop_quic = !is_off(&v);
            o.quic_mode = if o.drop_quic { "drop".to_string() } else { "keep".to_string() };
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_QUIC_MODE") {
            let m = v.to_ascii_lowercase();
            if matches!(m.as_str(), "drop" | "desync" | "keep") {
                o.quic_mode = m.clone();
                o.drop_quic = m == "drop";
            }
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_PROFILE") {
            let p = v.to_ascii_lowercase();
            if matches!(p.as_str(), "balanced" | "aggressive" | "gaming") {
                o.profile = p;
            }
        }
        o.strategy_cache = env_value("ORYVEXCORE_BYPASS_STRATEGY_CACHE");
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_DOH_URLS") {
            o.doh_urls = v
                .split(',')
                .map(|u| u.trim().to_string())
                .filter(|u| u.starts_with("https://"))
                .collect();
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_DNS_STRICT") {
            o.dns_strict = is_on(&v);
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_DECOY_NAMES") {
            o.decoy_names = v.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).take(8).collect();
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_BLOCK_IPS") {
            o.block_ips = v.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect();
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_FAKE_NETS") {
            o.fake_nets = v.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect();
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_WATCH") {
            o.watch_domains = v.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect();
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_HTTP_OPEN") {
            o.http_open = is_on(&v);
        }
        o.upstream_proxy = env_value("ORYVEXCORE_BYPASS_UPSTREAM");
        o.fallback_proxy = env_value("ORYVEXCORE_BYPASS_FALLBACK");
        o.adblock_path = env_value("ORYVEXCORE_BYPASS_ADBLOCK");
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_ALLOW") {
            o.allow_domains = v.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect();
        }
        if let Some(v) = env_value("ORYVEXCORE_IP") {
            o.ip = v.to_ascii_lowercase();
        }
        if let Some(v) = env_value("ORYVEXCORE_BYPASS_ARGS") {
            o.extra = v.split_whitespace().map(|s| s.to_string()).collect();
        }
        o
    }

    /// The engine's command line for a proxy on `listen`.
    pub fn engine_args(&self, listen: SocketAddr) -> Vec<String> {
        let mut args = vec![
            "--listen".to_string(),
            listen.ip().to_string(),
            "--port".to_string(),
            listen.port().to_string(),
        ];
        match &self.strategy {
            Some(spec) => {
                args.push("--strategy".to_string());
                args.push(spec.clone());
            }
            None => args.push("--auto".to_string()),
        }
        if self.doh {
            args.push("--doh".to_string());
        }
        if self.quic_mode == "desync" {
            args.push("--desync-quic".to_string());
        } else if self.drop_quic || self.quic_mode == "drop" {
            args.push("--drop-quic".to_string());
        }
        if self.profile != "balanced" {
            args.push("--bypass-profile".to_string());
            args.push(self.profile.clone());
        }
        if let Some(ref cache_path) = self.strategy_cache {
            if !cache_path.trim().is_empty() {
                args.push("--strategy-cache".to_string());
                args.push(cache_path.clone());
            }
        }
        if !self.doh_urls.is_empty() {
            args.push("--doh-urls".to_string());
            args.push(self.doh_urls.join(","));
        }
        if self.dns_strict {
            args.push("--dns-strict".to_string());
        }
        for name in self.decoy_names.iter().take(8) {
            args.push("--decoy-name".to_string());
            args.push(name.clone());
        }
        for ip in &self.block_ips {
            args.push("--block-ip".to_string());
            args.push(ip.clone());
        }
        for cidr in &self.fake_nets {
            args.push("--fake-net".to_string());
            args.push(cidr.clone());
        }
        for dom in &self.watch_domains {
            args.push("--watch".to_string());
            args.push(dom.clone());
        }
        if self.http_open {
            args.push("--http-open".to_string());
        }
        if let Some(ref ab) = self.adblock_path {
            if !ab.trim().is_empty() {
                args.push("--adblock".to_string());
                args.push(ab.clone());
            }
        }
        for dom in &self.allow_domains {
            args.push("--allow".to_string());
            args.push(dom.clone());
        }
        match self.ip.as_str() {
            "v6" => args.push("--ipv6".to_string()),
            "both" => {}
            _ => args.push("--ipv4-only".to_string()),
        }
        args.extend(self.extra.iter().cloned());
        args
    }
}

fn search_dirs() -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    if let Ok(exe) = std::env::current_exe() {
        if let Some(here) = exe.parent() {
            dirs.push(here.to_path_buf());
            dirs.push(here.join("bypass"));
        }
    }
    dirs.push(PathBuf::from("."));
    dirs.push(PathBuf::from("bypass"));
    if let Ok(path) = std::env::var("PATH") {
        dirs.extend(std::env::split_paths(&path));
    }
    dirs
}

/// Where the engine is: `--bypass-bin`, else next to oryvexcore (the Android app ships it as
/// `liboryvex_bypass.so` in the same folder), else on the PATH.
pub fn binary() -> Option<PathBuf> {
    if let Some(given) = env_value("ORYVEXCORE_BYPASS_BIN")
        .map(PathBuf::from)
        .filter(|p| p.is_file())
    {
        return Some(given);
    }
    let suffix = if cfg!(windows) { ".exe" } else { "" };
    for dir in search_dirs() {
        for name in BINARY_NAMES {
            let plain = dir.join(name);
            if plain.is_file() {
                return Some(plain);
            }
            if !suffix.is_empty() {
                let with_suffix = dir.join(format!("{name}{suffix}"));
                if with_suffix.is_file() {
                    return Some(with_suffix);
                }
            }
        }
    }
    None
}

fn install_hint() -> String {
    "the bypass engine (oryvex-bypass) was not found next to oryvexcore. Build it with \
     `make -C oryvexcore/bypass` and put it beside the core, or name it with --bypass-bin"
        .to_string()
}

fn http_listen() -> Option<SocketAddr> {
    env_value("ORYVEXCORE_HTTP_PROXY").and_then(|v| v.parse().ok())
}


/// IP-direct RFC 8484 DoH endpoints (zero SNI, zero plaintext DNS bootstrap).
const DOH_UPSTREAMS: &[&str] = &[
    "https://1.1.1.1/dns-query",
    "https://1.0.0.1/dns-query",
    "https://8.8.8.8/dns-query",
    "https://8.8.4.4/dns-query",
    "https://9.9.9.9/dns-query",
    "https://94.140.14.14/dns-query",
];
const DOH_CACHE_TTL: Duration = Duration::from_secs(60);
const DOH_CACHE_MAX: usize = 1024;
const DOH_TIMEOUT: Duration = Duration::from_millis(3500);
/// Matches DOH_NOROUTE_OPT in oryvexcore/bypass/src/doh.h (RFC 6891 local option 65001).
const DOH_NOROUTE_OPT: u16 = 65001;

type DohCache = Arc<Mutex<HashMap<Vec<u8>, (Instant, Vec<u8>)>>>;

struct DohForwarder {
    port: u16,
    cache: DohCache,
    last_ms: Arc<AtomicU64>,
    task: tokio::task::JoinHandle<()>,
}

impl DohForwarder {
    async fn start(custom_urls: Vec<String>) -> Option<Self> {
        let sock = UdpSocket::bind(SocketAddr::from((Ipv4Addr::LOCALHOST, 0)))
            .await
            .ok()?;
        let port = sock.local_addr().ok()?.port();
        let client = reqwest::Client::builder()
            .timeout(DOH_TIMEOUT)
            .pool_idle_timeout(Duration::from_secs(60))
            .no_proxy()
            .build()
            .ok()?;
        let upstreams: Arc<Vec<String>> = Arc::new(if custom_urls.is_empty() {
            DOH_UPSTREAMS.iter().map(|u| (*u).to_string()).collect()
        } else {
            custom_urls
        });
        let sock = Arc::new(sock);
        let cache: DohCache = Arc::new(Mutex::new(HashMap::new()));
        let preferred = Arc::new(AtomicUsize::new(0));
        let last_ms = Arc::new(AtomicU64::new(0));
        let cache_bg = Arc::clone(&cache);
        let last_ms_bg = Arc::clone(&last_ms);

        let task = tokio::spawn(async move {
            let mut buf = [0u8; 4096];
            loop {
                let (n, peer) = match sock.recv_from(&mut buf).await {
                    Ok(pair) => pair,
                    Err(_) => break,
                };
                if n < 12 {
                    continue;
                }
                let query = buf[..n].to_vec();
                let sock_c = Arc::clone(&sock);
                let client_c = client.clone();
                let cache_c = Arc::clone(&cache_bg);
                let pref_c = Arc::clone(&preferred);
                let ups_c = Arc::clone(&upstreams);
                let ms_c = Arc::clone(&last_ms_bg);
                tokio::spawn(async move {
                    let reply = resolve_doh(&client_c, &cache_c, &pref_c, &ups_c, &ms_c, &query).await;
                    let _ = sock_c.send_to(&reply, peer).await;
                });
            }
        });

        Some(Self { port, cache, last_ms, task })
    }

    fn last_latency_ms(&self) -> u64 {
        self.last_ms.load(Ordering::Relaxed)
    }

    fn clear_cache(&self) {
        self.cache.lock().clear();
    }
}

impl Drop for DohForwarder {
    fn drop(&mut self) {
        self.task.abort();
    }
}

/// Builds a DNS REFUSED response carrying EDNS0 option DOH_NOROUTE_OPT (65001)
/// so doh.c immediately falls back without waiting 4s when all DoH routes fail.
fn build_noroute_reply(query: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(28);
    let tx0 = *query.first().unwrap_or(&0);
    let tx1 = *query.get(1).unwrap_or(&0);
    let rd = *query.get(2).unwrap_or(&0) & 0x01;
    out.extend_from_slice(&[
        tx0,
        tx1,
        0x80 | rd, // QR=1, RD copied
        0x85,      // RA=1, RCODE=5 (REFUSED)
        0x00,
        0x00, // QDCOUNT=0
        0x00,
        0x00, // ANCOUNT=0
        0x00,
        0x00, // NSCOUNT=0
        0x00,
        0x01, // ARCOUNT=1 (OPT)
        0x00, // root name
        0x00,
        0x29, // TYPE=OPT (41)
        0x04,
        0xd0, // UDP payload size 1232
        0x00,
        0x00,
        0x00,
        0x00, // extended RCODE + flags
        0x00,
        0x04, // RDLENGTH=4
        (DOH_NOROUTE_OPT >> 8) as u8,
        (DOH_NOROUTE_OPT & 0xff) as u8,
        0x00,
        0x00, // option length 0
    ]);
    out
}

async fn query_doh_upstream(client: &reqwest::Client, url: &str, wire: &[u8]) -> Option<Vec<u8>> {
    let resp = client
        .post(url)
        .header("content-type", "application/dns-message")
        .header("accept", "application/dns-message")
        .body(wire.to_vec())
        .send()
        .await
        .ok()?;
    if !resp.status().is_success() {
        return None;
    }
    let body = resp.bytes().await.ok()?;
    if body.len() < 12 {
        return None;
    }
    Some(body.to_vec())
}

async fn resolve_doh(
    client: &reqwest::Client,
    cache: &DohCache,
    preferred: &AtomicUsize,
    upstreams: &[String],
    last_ms: &AtomicU64,
    query: &[u8],
) -> Vec<u8> {
    let key = if query.len() > 2 { &query[2..] } else { query };
    {
        let map = cache.lock();
        if let Some((ts, cached)) = map.get(key) {
            if ts.elapsed() < DOH_CACHE_TTL && cached.len() >= 12 {
                let mut reply = cached.clone();
                reply[0] = query[0];
                reply[1] = query[1];
                return reply;
            }
        }
    }

    if upstreams.is_empty() {
        return build_noroute_reply(query);
    }

    // Race up to 3 DoH upstreams concurrently (starting from the fastest preferred
    // upstream) and take the first valid DNS answer; fall back to remaining upstreams.
    let total = upstreams.len();
    let start = preferred.load(Ordering::Relaxed) % total;
    let race_n = total.min(3);
    let t0 = Instant::now();

    let mut futs = FuturesUnordered::new();
    for offset in 0..race_n {
        let idx = (start + offset) % total;
        let c = client.clone();
        let url = upstreams[idx].clone();
        let q = query.to_vec();
        futs.push(async move {
            let res = query_doh_upstream(&c, &url, &q).await;
            (idx, res)
        });
    }

    let mut winner: Option<(usize, Vec<u8>)> = None;
    while let Some((idx, res)) = futs.next().await {
        if let Some(reply) = res {
            winner = Some((idx, reply));
            break;
        }
    }

    if winner.is_none() && total > race_n {
        for offset in race_n..total {
            let idx = (start + offset) % total;
            if let Some(reply) = query_doh_upstream(client, &upstreams[idx], query).await {
                winner = Some((idx, reply));
                break;
            }
        }
    }

    if let Some((idx, mut reply)) = winner {
        let elapsed_ms = t0.elapsed().as_millis().min(u64::MAX as u128) as u64;
        last_ms.store(elapsed_ms, Ordering::Relaxed);
        preferred.store(idx, Ordering::Relaxed);
        reply[0] = query[0];
        reply[1] = query[1];
        let mut map = cache.lock();
        if map.len() >= DOH_CACHE_MAX {
            map.retain(|_, (ts, _)| ts.elapsed() < DOH_CACHE_TTL);
            if map.len() >= DOH_CACHE_MAX {
                map.clear();
            }
        }
        map.insert(key.to_vec(), (Instant::now(), reply.clone()));
        return reply;
    }

    build_noroute_reply(query)
}

/// Serves the Bypass route on `listen` until the engine ends or the core is stopped.
pub async fn run(listen: SocketAddr) -> Result<()> {
    let exe = binary().ok_or_else(|| OryvexCoreError::Other(install_hint()))?;
    let options = Options::from_env();
    log::info!("[*] bypass route: no tunnel, the first packets of each connection are reshaped");
    log::info!("[*] starting the bypass engine from {}", exe.display());

    let has_custom_doh_port = options.extra.iter().any(|a| a == "--doh-port");
    let doh_fwd = if options.doh && !has_custom_doh_port {
        match DohForwarder::start(options.doh_urls.clone()).await {
            Some(fwd) => {
                log::info!(
                    "[*] bypass: encrypted RFC 8484 DoH forwarder listening on 127.0.0.1:{}",
                    fwd.port
                );
                Some(fwd)
            }
            None => {
                log::warn!("[-] bypass: could not start local DoH forwarder; using engine fallback");
                None
            }
        }
    } else {
        None
    };

    struct TempSecretFile(PathBuf);
    impl Drop for TempSecretFile {
        fn drop(&mut self) {
            let _ = std::fs::remove_file(&self.0);
        }
    }
    let write_secret_file = |tag: &str, value: &str| -> std::io::Result<TempSecretFile> {
        let fname = format!("oryvex_bypass_{tag}_{}.tmp", std::process::id());
        let path = std::env::temp_dir().join(fname);
        std::fs::write(&path, format!("{}\n", value.trim()))?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600));
        }
        Ok(TempSecretFile(path))
    };

    let mut _secret_files: Vec<TempSecretFile> = Vec::new();
    let mut engine_args = options.engine_args(listen);
    if let Some(ref up_uri) = options.upstream_proxy {
        if !up_uri.trim().is_empty() {
            if let Ok(tf) = write_secret_file("upstream", up_uri) {
                engine_args.push("--upstream-file".to_string());
                engine_args.push(tf.0.to_string_lossy().to_string());
                _secret_files.push(tf);
            }
        }
    }
    if let Some(ref fb_uri) = options.fallback_proxy {
        if !fb_uri.trim().is_empty() {
            if let Ok(tf) = write_secret_file("fallback", fb_uri) {
                engine_args.push("--fallback-file".to_string());
                engine_args.push(tf.0.to_string_lossy().to_string());
                _secret_files.push(tf);
            }
        }
    }
    if let Some(ref fwd) = doh_fwd {
        engine_args.push("--doh-ip".to_string());
        engine_args.push("127.0.0.1".to_string());
        engine_args.push("--doh-port".to_string());
        engine_args.push(fwd.port.to_string());
    }

    let mut command = Command::new(&exe);
    command
        .args(engine_args)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true);
    #[cfg(windows)]
    {
        command.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }

    let mut child = command
        .spawn()
        .map_err(|e| OryvexCoreError::Other(format!("the bypass engine would not start: {e}")))?;

    // The engine ends by itself when its stdin closes, so it never outlives the core.
    let mut stdin = child
        .stdin
        .take()
        .ok_or_else(|| OryvexCoreError::Other("the bypass engine gave no command stream".into()))?;
    let stdout = child
        .stdout
        .take()
        .ok_or_else(|| OryvexCoreError::Other("the bypass engine gave no event stream".into()))?;
    let stderr_tail: Arc<Mutex<Vec<String>>> = Arc::new(Mutex::new(Vec::new()));
    if let Some(err) = child.stderr.take() {
        let tail_bg = Arc::clone(&stderr_tail);
        tokio::spawn(async move {
            let mut lines = BufReader::new(err).lines();
            while let Ok(Some(line)) = lines.next_line().await {
                log::debug!("[bypass] {line}");
                let trimmed = line.trim();
                if !trimmed.is_empty() {
                    let mut guard = tail_bg.lock();
                    if guard.len() >= 8 {
                        guard.remove(0);
                    }
                    guard.push(trimmed.to_string());
                }
            }
        });
    }

    let mut lines = BufReader::new(stdout).lines();
    let deadline = tokio::time::Instant::now() + Duration::from_secs(READY_TIMEOUT_SECS);
    let port = loop {
        match tokio::time::timeout_at(deadline, lines.next_line()).await {
            Err(_) => {
                return Err(OryvexCoreError::Other(
                    "the bypass engine did not start in time".into(),
                ))
            }
            Ok(Err(e)) => return Err(OryvexCoreError::Other(format!("bypass engine: {e}"))),
            Ok(Ok(None)) => {
                let status_str = match tokio::time::timeout(Duration::from_secs(1), child.wait()).await {
                    Ok(Ok(st)) => match st.code() {
                        Some(code) => format!("exit code {code}"),
                        None => "terminated by signal".to_string(),
                    },
                    _ => "unknown exit status".to_string(),
                };
                let err_detail = {
                    let guard = stderr_tail.lock();
                    if guard.is_empty() {
                        String::new()
                    } else {
                        format!(": {}", guard.join(" | "))
                    }
                };
                return Err(OryvexCoreError::Other(format!(
                    "the bypass engine exited before ready ({status_str}){err_detail}"
                )))
            }
            Ok(Ok(Some(line))) => {
                let value: serde_json::Value = match serde_json::from_str(&line) {
                    Ok(v) => v,
                    Err(_) => {
                        log::debug!("[bypass] {line}");
                        continue;
                    }
                };
                match value["type"].as_str() {
                    Some("ready") => {
                        break value["port"]
                            .as_u64()
                            .and_then(|p| u16::try_from(p).ok())
                            .unwrap_or(listen.port());
                    }
                    Some("error") => {
                        return Err(OryvexCoreError::Other(format!(
                            "the bypass engine could not start: {}",
                            value["msg"].as_str().unwrap_or("unknown reason")
                        )))
                    }
                    _ => log::debug!("[bypass] {line}"),
                }
            }
        }
    };

    let served = SocketAddr::new(listen.ip(), port);
    log::info!("[+] socks5 server listening on {served}");

    // The engine also takes HTTP proxy requests on its own port, so an http proxy address (the
    // Windows system proxy) is a plain forwarder to it.
    if let Some(http) = http_listen() {
        let listener = crate::socks::bind_listener("http proxy", http, "--http-proxy").await?;
        let target = if served.ip().is_unspecified() {
            SocketAddr::new(Ipv4Addr::LOCALHOST.into(), port)
        } else {
            served
        };
        log::info!("[+] http proxy listening on {http}");
        tokio::spawn(async move {
            loop {
                let (mut inbound, _) = match listener.accept().await {
                    Ok(pair) => pair,
                    Err(e) => {
                        log::warn!("[bypass] http proxy accept: {e}");
                        tokio::time::sleep(Duration::from_millis(200)).await;
                        continue;
                    }
                };
                tokio::spawn(async move {
                    if let Ok(mut outbound) = tokio::net::TcpStream::connect(target).await {
                        let _ = tokio::io::copy_bidirectional(&mut inbound, &mut outbound).await;
                    }
                });
            }
        });
    }
    log::info!("[+] bypass is ready; {served} reaches the internet directly, with its first packets reshaped");

    let mut tick = tokio::time::interval(Duration::from_secs(STATS_POLL_SECS));
    tick.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
    let mut seen_up = 0u64;
    let mut seen_down = 0u64;
    let mut parent_stdin = BufReader::new(tokio::io::stdin()).lines();
    let mut parent_stdin_open = true;

    loop {
        tokio::select! {
            _ = tokio::signal::ctrl_c() => {
                let _ = stdin.write_all(b"STOP\n").await;
                let _ = stdin.flush().await;
                return Ok(());
            }
            cmd = parent_stdin.next_line(), if parent_stdin_open => {
                match cmd {
                    Ok(Some(line)) => {
                        let trimmed = line.trim();
                        if trimmed.eq_ignore_ascii_case("NET-CHANGED") {
                            log::info!("[*] bypass: network changed; resetting DPI strategy & DoH cache");
                            if let Some(ref fwd) = doh_fwd {
                                fwd.clear_cache();
                            }
                            let _ = stdin.write_all(b"NET-CHANGED\n").await;
                            let _ = stdin.flush().await;
                        } else if trimmed.eq_ignore_ascii_case("CACHE-CLEAR") {
                            log::info!("[*] bypass: clearing learned strategy & DoH cache");
                            if let Some(ref fwd) = doh_fwd {
                                fwd.clear_cache();
                            }
                            let _ = stdin.write_all(b"CACHE-CLEAR\n").await;
                            let _ = stdin.flush().await;
                        }
                    }
                    Ok(None) | Err(_) => {
                        parent_stdin_open = false;
                    }
                }
            }
            status = child.wait() => {
                let how = match status {
                    Ok(s) => s.to_string(),
                    Err(e) => e.to_string(),
                };
                return Err(OryvexCoreError::Other(format!("the bypass engine ended ({how})")));
            }
            _ = tick.tick() => {
                if stats::enabled() {
                    let _ = stdin.write_all(b"STATS\n").await;
                    let _ = stdin.flush().await;
                }
            }
            line = lines.next_line() => {
                match line {
                    Ok(Some(text)) => count_traffic(&text, &mut seen_up, &mut seen_down, doh_fwd.as_ref().map(|f| f.last_latency_ms()).unwrap_or(0)),
                    Ok(None) | Err(_) => {
                        return Err(OryvexCoreError::Other("the bypass engine closed its stream".into()));
                    }
                }
            }
        }
    }
}

/// One line from the engine. Its stats lines feed the core's traffic counters, which the
/// `[=] up ... down ...` line is made from; everything else is for the debug log.
fn count_traffic(line: &str, seen_up: &mut u64, seen_down: &mut u64, fwd_doh_ms: u64) {
    let Ok(value) = serde_json::from_str::<serde_json::Value>(line) else {
        log::debug!("[bypass] {line}");
        return;
    };
    match value["type"].as_str() {
        Some("stats") => {
            let up = value["bytes_up"].as_u64().unwrap_or(*seen_up);
            let down = value["bytes_down"].as_u64().unwrap_or(*seen_down);
            stats::add_up(up.saturating_sub(*seen_up).min(usize::MAX as u64) as usize);
            stats::add_down(down.saturating_sub(*seen_down).min(usize::MAX as u64) as usize);
            *seen_up = up;
            *seen_down = down;
            let poisoned = value["poisoned_blocked"].as_u64().unwrap_or(0);
            let cache_hits = value["cache_hits"].as_u64().unwrap_or(0);
            let cached_strategies = value["cached_strategies"].as_u64().unwrap_or(0);
            let profile = value["active_profile"].as_str().unwrap_or("balanced");
            let engine_doh_ms = value["doh_ms"].as_u64().unwrap_or(0);
            let doh_ms = if fwd_doh_ms > 0 { fwd_doh_ms } else { engine_doh_ms };
            log::info!(
                "[=] bypass-stats {{\"poisoned_blocked\":{poisoned},\"cache_hits\":{cache_hits},\"cached_strategies\":{cached_strategies},\"active_profile\":\"{profile}\",\"doh_ms\":{doh_ms}}}"
            );
        }
        Some("error") => log::warn!(
            "[bypass] {}",
            value["msg"].as_str().unwrap_or("the engine reported an error")
        ),
        _ => log::debug!("[bypass] {line}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn listen() -> SocketAddr {
        "127.0.0.1:1819".parse().unwrap()
    }

    #[test]
    fn the_default_is_auto_with_the_resolver_and_no_quic_on_ipv4() {
        let args = Options::default().engine_args(listen());
        assert_eq!(
            args,
            vec!["--listen", "127.0.0.1", "--port", "1819", "--auto", "--doh", "--drop-quic", "--ipv4-only"]
        );
    }

    #[test]
    fn a_fixed_strategy_replaces_auto() {
        let o = Options {
            strategy: Some("fake(ttl=4),split(sni)".into()),
            doh: false,
            drop_quic: false,
            quic_mode: "keep".into(),
            profile: "balanced".into(),
            strategy_cache: None,
            doh_urls: Vec::new(),
            ip: "both".into(),
            extra: vec!["--decoy-name".into(), "example.org".into()],
            ..Options::default()
        };
        let args = o.engine_args(listen());
        assert!(args.contains(&"--strategy".to_string()));
        assert!(!args.contains(&"--auto".to_string()));
        assert!(!args.contains(&"--doh".to_string()));
        assert!(!args.contains(&"--ipv4-only".to_string()));
        assert_eq!(args.last().map(String::as_str), Some("example.org"));
    }

    #[test]
    fn ipv6_prefers_ipv6() {
        let o = Options { ip: "v6".into(), ..Options::default() };
        assert!(o.engine_args(listen()).contains(&"--ipv6".to_string()));
    }

    #[test]
    fn traffic_is_counted_as_the_difference_between_stats_lines() {
        let (mut up, mut down) = (0u64, 0u64);
        count_traffic(r#"{"type":"stats","bytes_up":10,"bytes_down":20}"#, &mut up, &mut down, 0);
        assert_eq!((up, down), (10, 20));
        count_traffic(r#"{"type":"stats","bytes_up":15,"bytes_down":20}"#, &mut up, &mut down, 12);
        assert_eq!((up, down), (15, 20));
        count_traffic("not json", &mut up, &mut down, 0);
        assert_eq!((up, down), (15, 20));
    }

    #[test]
    fn noroute_reply_carries_refused_and_option_65001() {
        let q = [0xab, 0xcd, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0];
        let r = build_noroute_reply(&q);
        assert_eq!(r[0], 0xab);
        assert_eq!(r[1], 0xcd);
        assert_eq!(r[3] & 0x0f, 5); // REFUSED
        assert_eq!(((r[23] as u16) << 8) | (r[24] as u16), DOH_NOROUTE_OPT);
    }

    #[test]
    fn aggressive_profile_desync_quic_cache_and_doh_urls_forward_to_engine() {
        let o = Options {
            profile: "aggressive".into(),
            quic_mode: "desync".into(),
            drop_quic: false,
            strategy_cache: Some("/tmp/bypass_cache.tsv".into()),
            doh_urls: vec![
                "https://1.1.1.1/dns-query".into(),
                "https://8.8.8.8/dns-query".into(),
            ],
            ..Options::default()
        };
        let args = o.engine_args(listen());
        assert!(args.contains(&"--desync-quic".to_string()));
        assert!(!args.contains(&"--drop-quic".to_string()));
        assert!(args.contains(&"--bypass-profile".to_string()));
        assert!(args.contains(&"aggressive".to_string()));
        assert!(args.contains(&"--strategy-cache".to_string()));
        assert!(args.contains(&"/tmp/bypass_cache.tsv".to_string()));
        assert!(args.contains(&"--doh-urls".to_string()));
    }

    #[test]
    fn shroudly_core_options_emit_expected_engine_flags() {
        let o = Options {
            dns_strict: true,
            decoy_names: vec!["www.google.com".into(), "www.cloudflare.com".into()],
            block_ips: vec!["10.10.34.34".into()],
            fake_nets: vec!["198.18.0.0/15".into()],
            watch_domains: vec!["discord.media".into()],
            http_open: true,
            allow_domains: vec!["example.com".into()],
            ..Options::default()
        };
        let args = o.engine_args(listen());
        assert!(args.contains(&"--dns-strict".to_string()));
        assert!(args.contains(&"--decoy-name".to_string()));
        assert!(args.contains(&"www.google.com".to_string()));
        assert!(args.contains(&"--block-ip".to_string()));
        assert!(args.contains(&"10.10.34.34".to_string()));
        assert!(args.contains(&"--fake-net".to_string()));
        assert!(args.contains(&"198.18.0.0/15".to_string()));
        assert!(args.contains(&"--watch".to_string()));
        assert!(args.contains(&"discord.media".to_string()));
        assert!(args.contains(&"--http-open".to_string()));
        assert!(args.contains(&"--allow".to_string()));
        assert!(args.contains(&"example.com".to_string()));
    }
}