//! Optional remote network configuration loaded from `ORYVEX_NETWORK_CONFIG`
//! (a cached copy of `mirror/network-config.json` managed by the OryvexVPN app).
//!
//! When unset, missing, or malformed, every accessor returns `None` and the
//! core seamlessly falls back to its compiled-in Cloudflare WARP/MASQUE ranges,
//! API hosts, SNIs, ports, and Towix/Tor bridges.

use std::sync::OnceLock;

use serde::Deserialize;

#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub struct WireGuardConfig {
    pub cidrs_v4: Vec<String>,
    pub seeds_v4: Vec<String>,
    pub cidrs_v6: Vec<String>,
    pub seeds_v6: Vec<String>,
    pub ports: Vec<u16>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub struct MasqueConfig {
    pub default_sni: Option<String>,
    pub sni_list: Vec<String>,
    pub opener: Option<String>,
    pub connect_sni: Option<String>,
    pub l4_connect_sni: Option<String>,
    pub connect_uri: Option<String>,
    pub ech_public_name: Option<String>,
    pub cdn_anycast_pool: Vec<String>,
    pub cidrs_v4: Vec<String>,
    pub seeds_v4: Vec<String>,
    pub gateways_v4: Vec<String>,
    pub cidrs_v6: Vec<String>,
    pub seeds_v6: Vec<String>,
    pub ports: Vec<u16>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub struct WarpApiConfig {
    pub host: Option<String>,
    pub fallback_host: Option<String>,
    pub front_addresses: Vec<String>,
    pub api_version: Option<String>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub struct TorConfig {
    pub extra_bridges: Vec<String>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub struct ScanTuningConfig {
    pub cached_verify_timeout_ms: Option<u64>,
    pub cached_verify_parallel: Option<bool>,
    pub concurrency_cap_low: Option<usize>,
    pub concurrency_cap_medium: Option<usize>,
    pub turbo_concurrency: Option<usize>,
    pub turbo_per_probe_ms: Option<u64>,
    pub turbo_deadline_secs: Option<u64>,
    pub balanced_concurrency: Option<usize>,
    pub balanced_per_probe_ms: Option<u64>,
    pub balanced_deadline_secs: Option<u64>,
    pub balanced_target_successes: Option<usize>,
    pub balanced_quiet_after_first_secs: Option<u64>,
    pub wg_quiet_cap_secs: Option<u64>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub struct RemoteNetworkConfig {
    pub wireguard: WireGuardConfig,
    pub masque: MasqueConfig,
    pub warp_api: WarpApiConfig,
    pub tor: TorConfig,
    pub scan_tuning: ScanTuningConfig,
}

static LOADED: OnceLock<Option<RemoteNetworkConfig>> = OnceLock::new();

pub fn get() -> Option<&'static RemoteNetworkConfig> {
    LOADED
        .get_or_init(|| {
            let path = std::env::var("ORYVEX_NETWORK_CONFIG").ok()?;
            let trimmed = path.trim();
            if trimmed.is_empty() {
                return None;
            }
            let raw = std::fs::read_to_string(trimmed).ok()?;
            match serde_json::from_str::<RemoteNetworkConfig>(&raw) {
                Ok(cfg) => {
                    log::info!("[+] loaded remote network-config from {trimmed}");
                    Some(cfg)
                }
                Err(e) => {
                    log::warn!("[-] ignoring invalid network-config at {trimmed}: {e}");
                    None
                }
            }
        })
        .as_ref()
}

fn non_empty_opt(s: &'static Option<String>) -> Option<&'static str> {
    s.as_deref().map(str::trim).filter(|v| !v.is_empty())
}

pub fn wg_cidrs_v4() -> Option<Vec<&'static str>> {
    let v = &get()?.wireguard.cidrs_v4;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn wg_seeds_v4() -> Option<Vec<&'static str>> {
    let v = &get()?.wireguard.seeds_v4;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn wg_cidrs_v6() -> Option<Vec<&'static str>> {
    let v = &get()?.wireguard.cidrs_v6;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn wg_seeds_v6() -> Option<Vec<&'static str>> {
    let v = &get()?.wireguard.seeds_v6;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn wg_ports() -> Option<&'static [u16]> {
    let v = &get()?.wireguard.ports;
    if v.is_empty() { None } else { Some(v.as_slice()) }
}

pub fn masque_default_sni() -> Option<&'static str> {
    non_empty_opt(&get()?.masque.default_sni)
}

pub fn masque_sni_list() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.sni_list;
    let out: Vec<&'static str> = v
        .iter()
        .map(String::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect();
    if out.is_empty() { None } else { Some(out) }
}

pub fn masque_opener() -> Option<&'static str> {
    non_empty_opt(&get()?.masque.opener)
}

pub fn masque_connect_sni() -> Option<&'static str> {
    non_empty_opt(&get()?.masque.connect_sni)
}

pub fn masque_l4_connect_sni() -> Option<&'static str> {
    non_empty_opt(&get()?.masque.l4_connect_sni)
}

pub fn masque_connect_uri() -> Option<&'static str> {
    non_empty_opt(&get()?.masque.connect_uri)
}

pub fn masque_ech_public_name() -> Option<&'static str> {
    non_empty_opt(&get()?.masque.ech_public_name)
}

pub fn masque_cdn_anycast_pool() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.cdn_anycast_pool;
    let out: Vec<&'static str> = v
        .iter()
        .map(String::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect();
    if out.is_empty() { None } else { Some(out) }
}

pub fn masque_cidrs_v4() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.cidrs_v4;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn masque_seeds_v4() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.seeds_v4;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn masque_gateways_v4() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.gateways_v4;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn masque_cidrs_v6() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.cidrs_v6;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn masque_seeds_v6() -> Option<Vec<&'static str>> {
    let v = &get()?.masque.seeds_v6;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn masque_ports() -> Option<&'static [u16]> {
    let v = &get()?.masque.ports;
    if v.is_empty() { None } else { Some(v.as_slice()) }
}

pub fn api_host() -> Option<&'static str> {
    non_empty_opt(&get()?.warp_api.host)
}

pub fn api_fallback_host() -> Option<&'static str> {
    non_empty_opt(&get()?.warp_api.fallback_host)
}

pub fn api_front_addresses() -> Option<Vec<&'static str>> {
    let v = &get()?.warp_api.front_addresses;
    if v.is_empty() { None } else { Some(v.iter().map(String::as_str).collect()) }
}

pub fn api_version() -> Option<&'static str> {
    non_empty_opt(&get()?.warp_api.api_version)
}

pub fn tor_extra_bridges() -> Vec<String> {
    match get() {
        Some(cfg) => cfg
            .tor
            .extra_bridges
            .iter()
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .collect(),
        None => Vec::new(),
    }
}

pub fn cached_verify_timeout_ms() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.cached_verify_timeout_ms)
        .map(|v| v.clamp(1000, 15_000))
        .unwrap_or(5000)
}

pub fn cached_verify_parallel() -> bool {
    get()
        .and_then(|c| c.scan_tuning.cached_verify_parallel)
        .unwrap_or(true)
}

pub fn concurrency_cap_low() -> usize {
    get()
        .and_then(|c| c.scan_tuning.concurrency_cap_low)
        .map(|v| v.clamp(4, 32))
        .unwrap_or(12)
}

pub fn concurrency_cap_medium() -> usize {
    get()
        .and_then(|c| c.scan_tuning.concurrency_cap_medium)
        .map(|v| v.clamp(8, 64))
        .unwrap_or(28)
}

pub fn turbo_concurrency() -> usize {
    get()
        .and_then(|c| c.scan_tuning.turbo_concurrency)
        .map(|v| v.clamp(8, 64))
        .unwrap_or(28)
}

pub fn turbo_per_probe_ms() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.turbo_per_probe_ms)
        .map(|v| v.clamp(1200, 15_000))
        .unwrap_or(5500)
}

pub fn turbo_deadline_secs() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.turbo_deadline_secs)
        .map(|v| v.clamp(10, 120))
        .unwrap_or(35)
}

pub fn balanced_concurrency() -> usize {
    get()
        .and_then(|c| c.scan_tuning.balanced_concurrency)
        .map(|v| v.clamp(8, 64))
        .unwrap_or(28)
}

pub fn balanced_per_probe_ms() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.balanced_per_probe_ms)
        .map(|v| v.clamp(1200, 15_000))
        .unwrap_or(6500)
}

pub fn balanced_deadline_secs() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.balanced_deadline_secs)
        .map(|v| v.clamp(15, 180))
        .unwrap_or(45)
}

pub fn balanced_target_successes() -> usize {
    get()
        .and_then(|c| c.scan_tuning.balanced_target_successes)
        .map(|v| v.clamp(1, 10))
        .unwrap_or(3)
}

pub fn balanced_quiet_after_first_secs() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.balanced_quiet_after_first_secs)
        .map(|v| v.clamp(0, 10))
        .unwrap_or(2)
}

pub fn wg_quiet_cap_secs() -> u64 {
    get()
        .and_then(|c| c.scan_tuning.wg_quiet_cap_secs)
        .map(|v| v.clamp(1, 15))
        .unwrap_or(3)
}
