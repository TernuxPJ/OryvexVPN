use std::net::{SocketAddr, ToSocketAddrs};

use serde::{Deserialize, Deserializer, Serialize};

fn deserialize_connect_addr<'de, D>(deserializer: D) -> Result<SocketAddr, D::Error>
where
    D: Deserializer<'de>,
{
    let raw = String::deserialize(deserializer)?;
    let trimmed = raw.trim();
    if let Ok(addr) = trimmed.parse::<SocketAddr>() {
        return Ok(addr);
    }
    let mut resolved = trimmed
        .to_socket_addrs()
        .map_err(|e| serde::de::Error::custom(format!("invalid connect address '{trimmed}': {e}")))?;
    let mut first_v6: Option<SocketAddr> = None;
    for addr in resolved.by_ref() {
        if addr.is_ipv4() {
            return Ok(addr);
        }
        if first_v6.is_none() {
            first_v6 = Some(addr);
        }
    }
    first_v6.ok_or_else(|| serde::de::Error::custom(format!("could not resolve connect address '{trimmed}'")))
}

fn default_conn_timeout_sec() -> u64 {
    5
}

fn default_handshake_timeout_sec() -> u64 {
    2
}

fn default_keepalive_time_sec() -> u64 {
    11
}

fn default_keepalive_interval_sec() -> u64 {
    2
}

fn default_buffer_size() -> usize {
    8
}

fn default_graceful_shutdown_sec() -> u64 {
    0
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Config {
    pub idle_timeout: Option<u64>,
    #[serde(default = "default_buffer_size")]
    pub buffer_size: usize,
    pub listeners: Vec<ListenerConfig>,
    #[serde(default = "default_graceful_shutdown_sec")]
    pub graceful_shutdown_sec: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ListenerConfig {
    pub listen: SocketAddr,
    #[serde(deserialize_with = "deserialize_connect_addr")]
    pub connect: SocketAddr,
    pub fake_sni: String,
    #[serde(default = "default_conn_timeout_sec")]
    pub conn_timeout_sec: u64,
    #[serde(default = "default_handshake_timeout_sec")]
    pub handshake_timeout_sec: u64,
    #[serde(default = "default_keepalive_time_sec")]
    pub keepalive_time_sec: u64,
    #[serde(default = "default_keepalive_interval_sec")]
    pub keepalive_interval_sec: u64,
}

pub fn load(path: &str) -> Result<Config, crate::error::ConfigError> {
    let data = std::fs::read_to_string(path)
        .map_err(|e| crate::error::ConfigError::Io(path.to_string(), e))?;
    load_from_str(path, &data)
}

pub fn load_from_str(path: &str, data: &str) -> Result<Config, crate::error::ConfigError> {
    let cfg: Config = serde_json::from_str(data)
        .map_err(|e| crate::error::ConfigError::Parse(path.to_string(), e))?;
    validate(&cfg)?;
    Ok(cfg)
}

pub fn validate(cfg: &Config) -> Result<(), crate::error::ConfigError> {
    if cfg.listeners.is_empty() {
        return Err(crate::error::ConfigError::Empty);
    }
    for lc in &cfg.listeners {
        if lc.fake_sni.len() > 219 {
            return Err(crate::error::ConfigError::SniTooLong(lc.fake_sni.clone()));
        }
        if connects_to_listener(lc.listen, lc.connect) {
            return Err(crate::error::ConfigError::SelfLoop(format!(
                "{} -> {}",
                lc.listen, lc.connect
            )));
        }
    }
    Ok(())
}

fn connects_to_listener(listen: SocketAddr, connect: SocketAddr) -> bool {
    if listen == connect {
        return true;
    }

    connect.port() == listen.port()
        && connect.ip().is_loopback()
        && (listen.ip().is_loopback() || listen.ip().is_unspecified())
}

pub fn to_pretty_json(cfg: &Config) -> Result<String, crate::error::ConfigError> {
    serde_json::to_string_pretty(cfg).map_err(crate::error::ConfigError::Serialize)
}

impl Default for Config {
    fn default() -> Self {
        Self {
            idle_timeout: None,
            buffer_size: default_buffer_size(),
            listeners: vec![ListenerConfig::default()],
            graceful_shutdown_sec: default_graceful_shutdown_sec(),
        }
    }
}

impl Default for ListenerConfig {
    fn default() -> Self {
        Self {
            listen: "127.0.0.1:40443".parse().unwrap(),
            connect: "172.67.139.236:443".parse().unwrap(),
            fake_sni: "security.vercel.com".into(),
            conn_timeout_sec: default_conn_timeout_sec(),
            handshake_timeout_sec: default_handshake_timeout_sec(),
            keepalive_time_sec: default_keepalive_time_sec(),
            keepalive_interval_sec: default_keepalive_interval_sec(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_config_is_valid_and_roundtrips() {
        let cfg = Config::default();
        assert!(validate(&cfg).is_ok());
        assert_eq!(cfg.buffer_size, 8);
        assert_eq!(cfg.listeners.len(), 1);
        assert_eq!(cfg.listeners[0].fake_sni, "security.vercel.com");
        let json = to_pretty_json(&cfg).expect("serialize default config");
        let parsed = load_from_str("default.json", &json).expect("parse roundtrip config");
        assert_eq!(parsed.listeners[0].listen, cfg.listeners[0].listen);
        assert_eq!(parsed.listeners[0].connect, cfg.listeners[0].connect);
        assert_eq!(parsed.listeners[0].fake_sni, cfg.listeners[0].fake_sni);
    }

    #[test]
    fn shipped_config_json_loads_cleanly() {
        let cfg = load("config.json").expect("shipped snispoof/core/config.json should be valid");
        assert!(!cfg.listeners.is_empty());
        assert!(validate(&cfg).is_ok());
    }

    #[test]
    fn rejects_empty_listeners() {
        let cfg = Config {
            listeners: vec![],
            ..Config::default()
        };
        assert!(matches!(validate(&cfg), Err(crate::error::ConfigError::Empty)));
    }

    #[test]
    fn rejects_sni_over_219_bytes() {
        let mut cfg = Config::default();
        cfg.listeners[0].fake_sni = "a".repeat(220);
        assert!(matches!(validate(&cfg), Err(crate::error::ConfigError::SniTooLong(_))));
    }

    #[test]
    fn rejects_self_loop_listeners() {
        let mut cfg = Config::default();
        cfg.listeners[0].listen = "127.0.0.1:40443".parse().unwrap();
        cfg.listeners[0].connect = "127.0.0.1:40443".parse().unwrap();
        assert!(matches!(validate(&cfg), Err(crate::error::ConfigError::SelfLoop(_))));

        cfg.listeners[0].listen = "0.0.0.0:40443".parse().unwrap();
        cfg.listeners[0].connect = "127.0.0.1:40443".parse().unwrap();
        assert!(matches!(validate(&cfg), Err(crate::error::ConfigError::SelfLoop(_))));
    }
}
