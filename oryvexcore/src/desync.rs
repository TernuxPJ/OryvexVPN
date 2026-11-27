//! The Desync route: a pure-Rust, zero-root, zapret2-inspired Anti-DPI engine for Windows and
//! Android. No external VPN server, no WinDivert driver, and no root access required.
//!
//! Techniques implemented (inspired by bol-van/zapret2 nfqws2/winws2):
//! - **TLS ClientHello SNI-aware `multisplit` (`1,midsld`)**: locates the exact SNI extension
//!   (`0x0000`) in the TLS ClientHello and splits across TCP segments with `TCP_NODELAY`.
//! - **TLS Record-Layer Fragmentation (`tlsrec`)**: reframes a single TLS ClientHello handshake
//!   into multiple valid TLS plaintext records (`0x16 0x03 0x01 ...`) splitting inside the SNI
//!   hostname so even stateful TCP-reassembling DPI cannot match the SNI in the first record.
//! - **Fake TTL Decoy (`fake-split`)**: sends a low-TTL fake TLS ClientHello (benign SNI such as
//!   `www.google.com`) that expires before the destination server while poisoning ISP DPI state,
//!   restores normal TTL, and sends the split real ClientHello.
//! - **Aggressive Multi-Cut (`aggressive`)**: combines low-TTL fake decoy + 4-way TLS record
//!   split + micro-pacing.
//! - **HTTP Host Desync**: splits plain HTTP `Host:` headers mid-domain.
//! - **Encrypted DNS (DoH)**: resolves hostnames over HTTPS (`1.1.1.1` / `8.8.8.8`) to defeat
//!   ISP DNS poisoning, with an in-memory TTL cache.
//! - **Per-Domain Auto Strategy Cache (`auto`)**: learns and caches the working desync strategy
//!   per hostname.

use std::collections::HashMap;
use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::sync::Arc;
use std::time::{Duration, Instant};

use parking_lot::RwLock;
use socket2::SockRef;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpSocket, TcpStream};

use crate::error::Result;
use crate::stats;

const DNS_CACHE_TTL_SECS: u64 = 300;
const CONNECT_TIMEOUT_SECS: u64 = 10;
const FIRST_READ_TIMEOUT_SECS: u64 = 5;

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

/// True when this run is the Desync route: `--desync`, or `--protocol desync`.
pub fn enabled() -> bool {
    if env_value("ORYVEXCORE_DESYNC")
        .map(|v| is_on(&v))
        .unwrap_or(false)
    {
        return true;
    }
    env_value("ORYVEXCORE_PROTOCOL")
        .map(|v| v.eq_ignore_ascii_case("desync"))
        .unwrap_or(false)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Strategy {
    /// Tries tlsrec -> fake-split -> multisplit -> aggressive and caches the winner per host.
    Auto,
    /// Multi-record TLS fragmentation splitting directly inside the SNI hostname.
    TlsRec,
    /// Low-TTL fake TLS ClientHello decoy + TLS record/TCP split.
    FakeSplit,
    /// Pure TCP segmentation at pos=1 and midsld (SNI midpoint).
    MultiSplit,
    /// Low-TTL fake decoy + 4-way TLS record split + micro-pacing.
    Aggressive,
}

impl Strategy {
    pub fn parse(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "tlsrec" | "tls-rec" | "record" => Self::TlsRec,
            "fake" | "fake-split" | "fakedsplit" => Self::FakeSplit,
            "multisplit" | "split" => Self::MultiSplit,
            "aggressive" | "max" | "strict" => Self::Aggressive,
            _ => Self::Auto,
        }
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Auto => "auto",
            Self::TlsRec => "tlsrec",
            Self::FakeSplit => "fake-split",
            Self::MultiSplit => "multisplit",
            Self::Aggressive => "aggressive",
        }
    }
}

#[derive(Debug, Clone)]
pub struct Options {
    pub strategy: Strategy,
    pub fake_ttl: u32,
    pub doh: bool,
    pub drop_quic: bool,
    pub ip: String,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            strategy: Strategy::Auto,
            fake_ttl: 4,
            doh: true,
            drop_quic: true,
            ip: "v4".to_string(),
        }
    }
}

impl Options {
    pub fn from_env() -> Self {
        let mut o = Self::default();
        if let Some(s) = env_value("ORYVEXCORE_DESYNC_STRATEGY") {
            o.strategy = Strategy::parse(&s);
        }
        if let Some(ttl) = env_value("ORYVEXCORE_DESYNC_TTL")
            .and_then(|v| v.parse::<u32>().ok())
            .filter(|v| (1..=32).contains(v))
        {
            o.fake_ttl = ttl;
        }
        if let Some(v) = env_value("ORYVEXCORE_DESYNC_DOH") {
            o.doh = !is_off(&v);
        }
        if let Some(v) = env_value("ORYVEXCORE_DESYNC_DROP_QUIC") {
            o.drop_quic = !is_off(&v);
        }
        let v4 = env_value("ORYVEXCORE_IPV4").map(|v| is_on(&v)).unwrap_or(false);
        let v6 = env_value("ORYVEXCORE_IPV6").map(|v| is_on(&v)).unwrap_or(false);
        o.ip = match (v4, v6) {
            (true, true) => "both",
            (false, true) => "v6",
            _ => "v4",
        }
        .to_string();
        o
    }
}

fn http_listen() -> Option<SocketAddr> {
    env_value("ORYVEXCORE_HTTP_PROXY").or_else(|| env_value("ORYVEXCORE_HTTP")).and_then(|v| v.parse().ok())
}

struct SharedState {
    opts: Options,
    http_client: reqwest::Client,
    dns_cache: RwLock<HashMap<String, (Vec<IpAddr>, Instant)>>,
    host_strategy: RwLock<HashMap<String, Strategy>>,
}

impl SharedState {
    fn new(opts: Options) -> Self {
        let http_client = reqwest::Client::builder()
            .timeout(Duration::from_secs(5))
            .no_proxy()
            .build()
            .unwrap_or_else(|_| reqwest::Client::new());
        Self {
            opts,
            http_client,
            dns_cache: RwLock::new(HashMap::new()),
            host_strategy: RwLock::new(HashMap::new()),
        }
    }

    async fn resolve_host(&self, host: &str, port: u16) -> std::io::Result<Vec<SocketAddr>> {
        if let Ok(ip) = host.parse::<IpAddr>() {
            return Ok(vec![SocketAddr::new(ip, port)]);
        }
        let key = host.to_ascii_lowercase();
        {
            let cache = self.dns_cache.read();
            if let Some((ips, at)) = cache.get(&key) {
                if at.elapsed() < Duration::from_secs(DNS_CACHE_TTL_SECS) && !ips.is_empty() {
                    return Ok(ips.iter().map(|ip| SocketAddr::new(*ip, port)).collect());
                }
            }
        }

        let mut resolved = Vec::new();
        if self.opts.doh {
            if let Some(ips) = self.doh_lookup(&key).await {
                resolved = ips;
            }
        }

        if resolved.is_empty() {
            if let Ok(addrs) = tokio::net::lookup_host((host, port)).await {
                for addr in addrs {
                    if self.ip_allowed(addr.ip()) {
                        resolved.push(addr.ip());
                    }
                }
            }
        }

        if resolved.is_empty() {
            return Err(std::io::Error::new(
                std::io::ErrorKind::NotFound,
                format!("could not resolve {host}"),
            ));
        }

        {
            let mut cache = self.dns_cache.write();
            if cache.len() > 2048 {
                cache.clear();
            }
            cache.insert(key, (resolved.clone(), Instant::now()));
        }

        Ok(resolved.into_iter().map(|ip| SocketAddr::new(ip, port)).collect())
    }

    fn ip_allowed(&self, ip: IpAddr) -> bool {
        match self.opts.ip.as_str() {
            "v6" => ip.is_ipv6(),
            "both" => true,
            _ => ip.is_ipv4(),
        }
    }

    async fn doh_lookup(&self, host: &str) -> Option<Vec<IpAddr>> {
        let qtype = if self.opts.ip == "v6" { "AAAA" } else { "A" };
        let endpoints = [
            format!("https://1.1.1.1/dns-query?name={host}&type={qtype}"),
            format!("https://8.8.8.8/resolve?name={host}&type={qtype}"),
        ];
        for url in endpoints {
            let resp = match self
                .http_client
                .get(&url)
                .header("Accept", "application/dns-json")
                .send()
                .await
            {
                Ok(r) if r.status().is_success() => r,
                _ => continue,
            };
            let json: serde_json::Value = match resp.json().await {
                Ok(v) => v,
                Err(_) => continue,
            };
            let mut ips = Vec::new();
            if let Some(answers) = json.get("Answer").and_then(|v| v.as_array()) {
                for ans in answers {
                    if let Some(data) = ans.get("data").and_then(|v| v.as_str()) {
                        if let Ok(ip) = data.parse::<IpAddr>() {
                            if self.ip_allowed(ip) {
                                ips.push(ip);
                            }
                        }
                    }
                }
            }
            if !ips.is_empty() {
                return Some(ips);
            }
        }
        None
    }

    fn pick_strategy(&self, host: &str) -> Strategy {
        if self.opts.strategy != Strategy::Auto {
            return self.opts.strategy;
        }
        let key = host.to_ascii_lowercase();
        if let Some(s) = self.host_strategy.read().get(&key).copied() {
            return s;
        }
        Strategy::TlsRec
    }

    fn record_strategy(&self, host: &str, strategy: Strategy) {
        if self.opts.strategy != Strategy::Auto {
            return;
        }
        let key = host.to_ascii_lowercase();
        let mut map = self.host_strategy.write();
        if map.len() > 2048 {
            map.clear();
        }
        map.insert(key, strategy);
    }
}

/// Entry point: starts the pure-Rust Desync SOCKS5 (+ optional HTTP) proxy on `listen`.
pub async fn run(listen: SocketAddr) -> Result<()> {
    let opts = Options::from_env();
    log::info!(
        "[+] starting the desync anti-dpi engine (strategy={}, ttl={}, doh={}, drop_quic={})",
        opts.strategy.as_str(),
        opts.fake_ttl,
        opts.doh,
        opts.drop_quic
    );

    let listener = crate::socks::bind_listener("socks5 server", listen, "--bind").await?;
    let served = listener.local_addr().unwrap_or(listen);
    let state = Arc::new(SharedState::new(opts));

    log::info!("[+] socks5 server listening on {served}");

    if let Some(http_addr) = http_listen() {
        let http_listener =
            crate::socks::bind_listener("http proxy", http_addr, "--http-proxy").await?;
        let http_served = http_listener.local_addr().unwrap_or(http_addr);
        log::info!("[+] http proxy listening on {http_served}");
        let st = Arc::clone(&state);
        tokio::spawn(async move {
            accept_loop(http_listener, st).await;
        });
    }

    log::info!(
        "[+] desync is ready; {served} reaches the internet directly with zapret2-style DPI desync"
    );

    let accept_state = Arc::clone(&state);
    tokio::select! {
        _ = accept_loop(listener, accept_state) => Ok(()),
        _ = tokio::signal::ctrl_c() => Ok(()),
    }
}

async fn accept_loop(listener: TcpListener, state: Arc<SharedState>) {
    loop {
        let (stream, _) = match listener.accept().await {
            Ok(pair) => pair,
            Err(e) => {
                log::warn!("[desync] accept error: {e}");
                tokio::time::sleep(Duration::from_millis(100)).await;
                continue;
            }
        };
        let _ = stream.set_nodelay(true);
        let st = Arc::clone(&state);
        tokio::spawn(async move {
            if let Err(e) = handle_client(stream, st).await {
                log::debug!("[desync] client session ended: {e}");
            }
        });
    }
}

async fn handle_client(mut client: TcpStream, state: Arc<SharedState>) -> std::io::Result<()> {
    let mut first = [0u8; 1];
    client.read_exact(&mut first).await?;
    if first[0] == 0x05 {
        handle_socks5(client, state).await
    } else {
        handle_http_proxy(client, first[0], state).await
    }
}

async fn handle_socks5(mut client: TcpStream, state: Arc<SharedState>) -> std::io::Result<()> {
    let mut nmethods_buf = [0u8; 1];
    client.read_exact(&mut nmethods_buf).await?;
    let mut methods = vec![0u8; nmethods_buf[0] as usize];
    client.read_exact(&mut methods).await?;
    // No authentication required
    client.write_all(&[0x05, 0x00]).await?;

    let mut hdr = [0u8; 4];
    client.read_exact(&mut hdr).await?;
    if hdr[0] != 0x05 {
        return Ok(());
    }
    let cmd = hdr[1];
    let atyp = hdr[3];

    let host = match atyp {
        0x01 => {
            let mut b = [0u8; 4];
            client.read_exact(&mut b).await?;
            Ipv4Addr::from(b).to_string()
        }
        0x03 => {
            let mut len = [0u8; 1];
            client.read_exact(&mut len).await?;
            let mut name = vec![0u8; len[0] as usize];
            client.read_exact(&mut name).await?;
            String::from_utf8_lossy(&name).into_owned()
        }
        0x04 => {
            let mut b = [0u8; 16];
            client.read_exact(&mut b).await?;
            std::net::Ipv6Addr::from(b).to_string()
        }
        _ => {
            let _ = client
                .write_all(&[0x05, 0x08, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
                .await;
            return Ok(());
        }
    };

    let mut port_buf = [0u8; 2];
    client.read_exact(&mut port_buf).await?;
    let port = u16::from_be_bytes(port_buf);

    // Command 0x03 = UDP ASSOCIATE (drop when drop_quic is enabled so browsers fall back to TCP)
    if cmd == 0x03 && state.opts.drop_quic {
        let _ = client
            .write_all(&[0x05, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
            .await;
        return Ok(());
    }
    if cmd != 0x01 {
        let _ = client
            .write_all(&[0x05, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
            .await;
        return Ok(());
    }

    let addrs = match state.resolve_host(&host, port).await {
        Ok(a) => a,
        Err(_) => {
            let _ = client
                .write_all(&[0x05, 0x04, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
                .await;
            return Ok(());
        }
    };

    let remote = match connect_first(&addrs).await {
        Ok(s) => s,
        Err(_) => {
            let _ = client
                .write_all(&[0x05, 0x05, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
                .await;
            return Ok(());
        }
    };

    client
        .write_all(&[0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
        .await?;

    relay_with_desync(client, remote, &host, &addrs, state, None).await
}

async fn handle_http_proxy(
    mut client: TcpStream,
    first_byte: u8,
    state: Arc<SharedState>,
) -> std::io::Result<()> {
    let mut buf = vec![first_byte];
    let mut tmp = [0u8; 4096];
    let header_end;
    loop {
        let n = client.read(&mut tmp).await?;
        if n == 0 {
            return Ok(());
        }
        buf.extend_from_slice(&tmp[..n]);
        if let Some(pos) = find_subslice(&buf, b"\r\n\r\n") {
            header_end = pos + 4;
            break;
        }
        if buf.len() > 32768 {
            return Ok(());
        }
    }

    let head = String::from_utf8_lossy(&buf[..header_end]);
    let first_line = head.lines().next().unwrap_or("");
    let mut parts = first_line.split_whitespace();
    let method = parts.next().unwrap_or("");
    let target = parts.next().unwrap_or("");

    if method.eq_ignore_ascii_case("CONNECT") {
        let (host, port) = split_host_port(target, 443);
        let addrs = match state.resolve_host(&host, port).await {
            Ok(a) => a,
            Err(_) => {
                let _ = client.write_all(b"HTTP/1.1 502 Bad Gateway\r\n\r\n").await;
                return Ok(());
            }
        };
        let remote = match connect_first(&addrs).await {
            Ok(s) => s,
            Err(_) => {
                let _ = client.write_all(b"HTTP/1.1 502 Bad Gateway\r\n\r\n").await;
                return Ok(());
            }
        };
        client
            .write_all(b"HTTP/1.1 200 Connection Established\r\n\r\n")
            .await?;
        let leftover = if buf.len() > header_end {
            Some(buf[header_end..].to_vec())
        } else {
            None
        };
        relay_with_desync(client, remote, &host, &addrs, state, leftover).await
    } else {
        // Plain HTTP proxy request: extract Host header or URL host
        let host_hdr = head
            .lines()
            .skip(1)
            .find(|l| l.to_ascii_lowercase().starts_with("host:"))
            .map(|l| l[5..].trim())
            .unwrap_or("");
        let (host, port) = if !host_hdr.is_empty() {
            split_host_port(host_hdr, 80)
        } else {
            let stripped = target
                .strip_prefix("http://")
                .unwrap_or(target)
                .split('/')
                .next()
                .unwrap_or("");
            split_host_port(stripped, 80)
        };
        if host.is_empty() {
            return Ok(());
        }
        let addrs = state.resolve_host(&host, port).await?;
        let remote = connect_first(&addrs).await?;
        relay_with_desync(client, remote, &host, &addrs, state, Some(buf)).await
    }
}

async fn connect_first(addrs: &[SocketAddr]) -> std::io::Result<TcpStream> {
    let mut last_err = std::io::Error::new(std::io::ErrorKind::Other, "no addresses");
    for &addr in addrs.iter().take(4) {
        let sock = if addr.is_ipv4() {
            TcpSocket::new_v4()?
        } else {
            TcpSocket::new_v6()?
        };
        let _ = crate::egress::apply(SockRef::from(&sock));
        match tokio::time::timeout(Duration::from_secs(CONNECT_TIMEOUT_SECS), sock.connect(addr))
            .await
        {
            Ok(Ok(stream)) => {
                let _ = stream.set_nodelay(true);
                return Ok(stream);
            }
            Ok(Err(e)) => last_err = e,
            Err(_) => {
                last_err = std::io::Error::new(std::io::ErrorKind::TimedOut, "connect timeout");
            }
        }
    }
    Err(last_err)
}

/// Reads the initial client payload (TLS ClientHello or HTTP request), applies the selected
/// zapret2-style desync strategy, and if `auto` is enabled and the first attempt resets/times
/// out, transparently reconnects with the next strategy before falling into bidirectional relay.
async fn relay_with_desync(
    mut client: TcpStream,
    mut remote: TcpStream,
    host: &str,
    addrs: &[SocketAddr],
    state: Arc<SharedState>,
    prefetched: Option<Vec<u8>>,
) -> std::io::Result<()> {
    let initial = match prefetched {
        Some(b) if !b.is_empty() => b,
        _ => {
            let mut buf = vec![0u8; 16384];
            match tokio::time::timeout(
                Duration::from_secs(FIRST_READ_TIMEOUT_SECS),
                client.read(&mut buf),
            )
            .await
            {
                Ok(Ok(0)) => return Ok(()),
                Ok(Ok(n)) => {
                    buf.truncate(n);
                    buf
                }
                Ok(Err(e)) => return Err(e),
                Err(_) => Vec::new(),
            }
        }
    };

    if !initial.is_empty() {
        stats::add_up(initial.len());
        let primary = state.pick_strategy(host);
        let candidates: Vec<Strategy> = if state.opts.strategy == Strategy::Auto {
            let mut order = vec![primary];
            for s in [
                Strategy::TlsRec,
                Strategy::FakeSplit,
                Strategy::MultiSplit,
                Strategy::Aggressive,
            ] {
                if !order.contains(&s) {
                    order.push(s);
                }
            }
            order
        } else {
            vec![primary]
        };

        let mut first_reply = Vec::new();
        let mut succeeded = false;

        for (idx, strat) in candidates.iter().copied().enumerate() {
            if idx > 0 {
                remote = match connect_first(addrs).await {
                    Ok(s) => s,
                    Err(_) => break,
                };
            }
            if send_desynced(&mut remote, &initial, strat, state.opts.fake_ttl)
                .await
                .is_err()
            {
                continue;
            }
            if state.opts.strategy != Strategy::Auto || idx + 1 == candidates.len() {
                succeeded = true;
                break;
            }
            // Wait briefly for server's first response (e.g. TLS ServerHello) to confirm DPI didn't RST
            let mut reply_buf = vec![0u8; 8192];
            match tokio::time::timeout(Duration::from_millis(2500), remote.read(&mut reply_buf))
                .await
            {
                Ok(Ok(n)) if n > 0 => {
                    reply_buf.truncate(n);
                    first_reply = reply_buf;
                    state.record_strategy(host, strat);
                    succeeded = true;
                    break;
                }
                _ => {
                    // DPI likely dropped/reset this strategy; try the next strategy
                    continue;
                }
            }
        }

        if !succeeded {
            return Ok(());
        }

        if !first_reply.is_empty() {
            stats::add_down(first_reply.len());
            client.write_all(&first_reply).await?;
        }
    }

    // Bidirectional relay with live byte counting
    let (mut cr, mut cw) = client.into_split();
    let (mut rr, mut rw) = remote.into_split();

    let up = async move {
        let mut buf = vec![0u8; 16384];
        loop {
            let n = cr.read(&mut buf).await?;
            if n == 0 {
                let _ = rw.shutdown().await;
                break;
            }
            rw.write_all(&buf[..n]).await?;
            stats::add_up(n);
        }
        Ok::<(), std::io::Error>(())
    };

    let down = async move {
        let mut buf = vec![0u8; 16384];
        loop {
            let n = rr.read(&mut buf).await?;
            if n == 0 {
                let _ = cw.shutdown().await;
                break;
            }
            cw.write_all(&buf[..n]).await?;
            stats::add_down(n);
        }
        Ok::<(), std::io::Error>(())
    };

    let _ = tokio::join!(up, down);
    Ok(())
}

/// Applies zapret2-style DPI desync to the first packet (TLS ClientHello or HTTP request).
async fn send_desynced(
    remote: &mut TcpStream,
    payload: &[u8],
    strategy: Strategy,
    fake_ttl: u32,
) -> std::io::Result<()> {
    if is_tls_client_hello(payload) {
        let sni_span = find_tls_sni_span(payload);
        let (sni_start, sni_end) = sni_span.unwrap_or((payload.len().min(6), payload.len()));
        let midsld = (sni_start + sni_end) / 2;

        // Low-TTL fake TLS ClientHello decoy before the real split handshake
        if matches!(strategy, Strategy::FakeSplit | Strategy::Aggressive) {
            let _ = send_low_ttl_fake_tls(remote, fake_ttl).await;
        }

        match strategy {
            Strategy::MultiSplit => {
                // Split TCP segments at pos=1 and midsld (classic zapret2 multisplit=1,midsld)
                let cuts = unique_sorted_cuts(payload.len(), &[1, midsld]);
                write_tcp_chunks(remote, payload, &cuts, 4).await?;
            }
            Strategy::TlsRec | Strategy::FakeSplit => {
                // Reframe single TLS ClientHello into multiple valid TLS records splitting inside SNI
                let body = &payload[5..];
                let rel_mid = midsld.saturating_sub(5).clamp(1, body.len().saturating_sub(1));
                let rel_sni = sni_start
                    .saturating_sub(5)
                    .clamp(1, rel_mid.max(1));
                let cuts = unique_sorted_cuts(body.len(), &[1, rel_sni, rel_mid]);
                write_tls_records(remote, payload[1], payload[2], body, &cuts, 4).await?;
            }
            Strategy::Aggressive => {
                let body = &payload[5..];
                let rel_sni = sni_start.saturating_sub(5).clamp(1, body.len().saturating_sub(1));
                let rel_mid = midsld.saturating_sub(5).clamp(1, body.len().saturating_sub(1));
                let rel_end = sni_end.saturating_sub(6).clamp(1, body.len().saturating_sub(1));
                let cuts = unique_sorted_cuts(body.len(), &[1, rel_sni, rel_mid, rel_end]);
                write_tls_records(remote, payload[1], payload[2], body, &cuts, 8).await?;
            }
            Strategy::Auto => unreachable!(),
        }
        return Ok(());
    }

    if is_http_request(payload) {
        // Split HTTP Host header mid-domain across separate TCP segments
        let mut cuts = vec![2usize];
        if let Some(pos) = find_case_insensitive(payload, b"\r\nhost:") {
            let host_val = pos + 7;
            if host_val + 4 < payload.len() {
                cuts.push(host_val + 2);
                cuts.push(host_val + 5);
            }
        }
        let clean = unique_sorted_cuts(payload.len(), &cuts);
        write_tcp_chunks(remote, payload, &clean, 4).await?;
        return Ok(());
    }

    remote.write_all(payload).await?;
    remote.flush().await
}

/// Sends a harmless fake TLS ClientHello (SNI = `www.google.com`) with a low IPv4 TTL so it
/// reaches the ISP DPI box and expires before reaching the real destination server, then restores
/// normal TTL (64). Silently skipped if the OS forbids TTL changes on the socket.
async fn send_low_ttl_fake_tls(remote: &mut TcpStream, fake_ttl: u32) -> std::io::Result<()> {
    let orig_ttl = {
        let sock_ref = SockRef::from(&*remote);
        let orig = sock_ref.ttl_v4().unwrap_or(64);
        if sock_ref.set_ttl_v4(fake_ttl.clamp(1, 16)).is_err() {
            return Ok(());
        }
        orig
    };
    let fake = build_fake_tls_client_hello("www.google.com");
    let _ = remote.write_all(&fake).await;
    let _ = remote.flush().await;
    tokio::time::sleep(Duration::from_millis(6)).await;
    let _ = SockRef::from(&*remote).set_ttl_v4(orig_ttl.max(64));
    Ok(())
}

async fn write_tcp_chunks(
    remote: &mut TcpStream,
    data: &[u8],
    cuts: &[usize],
    delay_ms: u64,
) -> std::io::Result<()> {
    let mut prev = 0usize;
    for &cut in cuts {
        if cut > prev && cut <= data.len() {
            remote.write_all(&data[prev..cut]).await?;
            remote.flush().await?;
            if delay_ms > 0 {
                tokio::time::sleep(Duration::from_millis(delay_ms)).await;
            }
            prev = cut;
        }
    }
    if prev < data.len() {
        remote.write_all(&data[prev..]).await?;
        remote.flush().await?;
    }
    Ok(())
}

async fn write_tls_records(
    remote: &mut TcpStream,
    ver_major: u8,
    ver_minor: u8,
    body: &[u8],
    cuts: &[usize],
    delay_ms: u64,
) -> std::io::Result<()> {
    let mut prev = 0usize;
    let mut points: Vec<usize> = cuts.to_vec();
    points.push(body.len());
    for cut in points {
        if cut <= prev || cut > body.len() {
            continue;
        }
        let slice = &body[prev..cut];
        let mut rec = Vec::with_capacity(5 + slice.len());
        rec.push(0x16); // Handshake
        rec.push(ver_major);
        rec.push(ver_minor);
        rec.extend_from_slice(&(slice.len() as u16).to_be_bytes());
        rec.extend_from_slice(slice);
        remote.write_all(&rec).await?;
        remote.flush().await?;
        if delay_ms > 0 && cut < body.len() {
            tokio::time::sleep(Duration::from_millis(delay_ms)).await;
        }
        prev = cut;
    }
    Ok(())
}

fn unique_sorted_cuts(len: usize, raw: &[usize]) -> Vec<usize> {
    let mut v: Vec<usize> = raw.iter().copied().filter(|&p| p > 0 && p < len).collect();
    v.sort_unstable();
    v.dedup();
    v
}

fn is_tls_client_hello(data: &[u8]) -> bool {
    data.len() > 43 && data[0] == 0x16 && data[1] == 0x03 && data[5] == 0x01
}

fn is_http_request(data: &[u8]) -> bool {
    data.starts_with(b"GET ")
        || data.starts_with(b"POST ")
        || data.starts_with(b"HEAD ")
        || data.starts_with(b"PUT ")
        || data.starts_with(b"DELETE ")
        || data.starts_with(b"OPTIONS ")
}

/// Locates the byte span `(start, end)` of the SNI hostname inside a TLS ClientHello record.
fn find_tls_sni_span(data: &[u8]) -> Option<(usize, usize)> {
    if !is_tls_client_hello(data) {
        return None;
    }
    let mut pos = 5 + 4 + 2 + 32; // record(5) + hs(4) + version(2) + random(32)
    if pos >= data.len() {
        return None;
    }
    let sid_len = data[pos] as usize;
    pos += 1 + sid_len;
    if pos + 2 > data.len() {
        return None;
    }
    let cs_len = u16::from_be_bytes([data[pos], data[pos + 1]]) as usize;
    pos += 2 + cs_len;
    if pos >= data.len() {
        return None;
    }
    let comp_len = data[pos] as usize;
    pos += 1 + comp_len;
    if pos + 2 > data.len() {
        return None;
    }
    let ext_total = u16::from_be_bytes([data[pos], data[pos + 1]]) as usize;
    pos += 2;
    let ext_end = (pos + ext_total).min(data.len());

    while pos + 4 <= ext_end {
        let ext_type = u16::from_be_bytes([data[pos], data[pos + 1]]);
        let ext_len = u16::from_be_bytes([data[pos + 2], data[pos + 3]]) as usize;
        pos += 4;
        if pos + ext_len > ext_end {
            break;
        }
        if ext_type == 0x0000 && ext_len >= 5 {
            // server_name_list_len(2) + name_type(1) + host_name_len(2) + host_name
            let name_len = u16::from_be_bytes([data[pos + 3], data[pos + 4]]) as usize;
            let name_start = pos + 5;
            let name_end = (name_start + name_len).min(pos + ext_len);
            if name_end > name_start {
                return Some((name_start, name_end));
            }
        }
        pos += ext_len;
    }
    None
}

fn build_fake_tls_client_hello(sni: &str) -> Vec<u8> {
    let sni_bytes = sni.as_bytes();
    let sni_ext_len = 2 + 1 + 2 + sni_bytes.len();
    let mut exts = Vec::with_capacity(4 + sni_ext_len);
    exts.extend_from_slice(&0x0000u16.to_be_bytes());
    exts.extend_from_slice(&(sni_ext_len as u16).to_be_bytes());
    exts.extend_from_slice(&((1 + 2 + sni_bytes.len()) as u16).to_be_bytes());
    exts.push(0x00);
    exts.extend_from_slice(&(sni_bytes.len() as u16).to_be_bytes());
    exts.extend_from_slice(sni_bytes);

    let mut body = Vec::new();
    body.extend_from_slice(&[0x03, 0x03]); // TLS 1.2
    body.extend_from_slice(&[0x42u8; 32]); // Random
    body.push(0x00); // Session ID len
    body.extend_from_slice(&[0x00, 0x04, 0x13, 0x01, 0xc0, 0x2f]); // Cipher suites
    body.extend_from_slice(&[0x01, 0x00]); // Compression
    body.extend_from_slice(&(exts.len() as u16).to_be_bytes());
    body.extend_from_slice(&exts);

    let mut hs = Vec::with_capacity(4 + body.len());
    hs.push(0x01); // ClientHello
    let blen = body.len() as u32;
    hs.push(((blen >> 16) & 0xff) as u8);
    hs.push(((blen >> 8) & 0xff) as u8);
    hs.push((blen & 0xff) as u8);
    hs.extend_from_slice(&body);

    let mut rec = Vec::with_capacity(5 + hs.len());
    rec.extend_from_slice(&[0x16, 0x03, 0x01]);
    rec.extend_from_slice(&(hs.len() as u16).to_be_bytes());
    rec.extend_from_slice(&hs);
    rec
}

fn split_host_port(raw: &str, default_port: u16) -> (String, u16) {
    let s = raw.trim();
    if let Some(rest) = s.strip_prefix('[') {
        if let Some((host, tail)) = rest.split_once(']') {
            let port = tail
                .strip_prefix(':')
                .and_then(|p| p.parse().ok())
                .unwrap_or(default_port);
            return (host.to_string(), port);
        }
    }
    if let Some((host, p)) = s.rsplit_once(':') {
        if let Ok(port) = p.parse::<u16>() {
            return (host.to_string(), port);
        }
    }
    (s.to_string(), default_port)
}

fn find_subslice(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    haystack.windows(needle.len()).position(|w| w == needle)
}

fn find_case_insensitive(haystack: &[u8], needle_lower: &[u8]) -> Option<usize> {
    haystack.windows(needle_lower.len()).position(|w| {
        w.iter()
            .zip(needle_lower.iter())
            .all(|(a, b)| a.to_ascii_lowercase() == *b)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_sni_in_generated_client_hello() {
        let hello = build_fake_tls_client_hello("youtube.com");
        let (start, end) = find_tls_sni_span(&hello).expect("sni span");
        assert_eq!(&hello[start..end], b"youtube.com");
    }

    #[test]
    fn strategy_parsing() {
        assert_eq!(Strategy::parse("auto"), Strategy::Auto);
        assert_eq!(Strategy::parse("tlsrec"), Strategy::TlsRec);
        assert_eq!(Strategy::parse("fake-split"), Strategy::FakeSplit);
        assert_eq!(Strategy::parse("multisplit"), Strategy::MultiSplit);
        assert_eq!(Strategy::parse("aggressive"), Strategy::Aggressive);
    }
}
