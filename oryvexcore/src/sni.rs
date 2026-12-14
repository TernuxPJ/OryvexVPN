use std::sync::{Mutex, OnceLock, PoisonError};

use crate::consts;
use crate::error::{OryvexCoreError, Result};

pub const POOL: &[&str] = &[
    consts::DEFAULT_MASQUE_SNI,
    "cdnjs.cloudflare.com",
    "imagedelivery.net",
    "static.cloudflareinsights.com",
    "developers.cloudflare.com",
    "blog.cloudflare.com",
    "speed.cloudflare.com",
    "dash.cloudflare.com",
];

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Setting {
    Auto,
    Names(Vec<String>),
}

pub fn parse(value: &str) -> Result<Setting> {
    let value = value.trim();
    if value.is_empty() || value.eq_ignore_ascii_case("auto") {
        return Ok(Setting::Auto);
    }
    let mut names: Vec<String> = Vec::new();
    for piece in value.split(',') {
        let piece = piece.trim();
        if piece.is_empty() {
            return Err(OryvexCoreError::Tls(format!(
                "--masque-sni: {value} lists an empty name"
            )));
        }
        if piece.eq_ignore_ascii_case("auto") {
            return Err(OryvexCoreError::Tls(format!(
                "--masque-sni: {value} lists auto among names; auto stands alone"
            )));
        }
        let name = crate::quic::masque_sni_of(piece)?;
        if !names.contains(&name) {
            names.push(name);
        }
    }
    Ok(Setting::Names(names))
}

pub fn setting() -> Result<Setting> {
    parse(&std::env::var("ORYVEXCORE_MASQUE_SNI").unwrap_or_default())
}

fn active_pool() -> Vec<&'static str> {
    let lead = crate::quic::default_sni();
    let mut pool: Vec<&'static str> = Vec::new();
    pool.push(lead);
    if let Some(remote) = crate::network_config::masque_sni_list() {
        for name in remote {
            if !pool.contains(&name) && crate::quic::masque_sni_of(name).is_ok() {
                pool.push(name);
            }
        }
    }
    for &name in POOL {
        if !pool.contains(&name) {
            pool.push(name);
        }
    }
    pool
}

pub fn order(setting: &Setting, adopted: Option<&str>, offset: usize) -> Vec<String> {
    let mut names: Vec<String> = match setting {
        Setting::Auto => {
            let pool = active_pool();
            let mut others: Vec<&str> = pool[1..].to_vec();
            if !others.is_empty() {
                let turn = offset % others.len();
                others.rotate_left(turn);
            }
            std::iter::once(pool[0])
                .chain(others)
                .map(str::to_string)
                .collect()
        }
        Setting::Names(names) => names.clone(),
    };
    if let Some(at) = adopted.and_then(|name| names.iter().position(|known| known == name)) {
        let name = names.remove(at);
        names.insert(0, name);
    }
    names
}

static ADOPTED: Mutex<Option<String>> = Mutex::new(None);

fn offset() -> usize {
    static OFFSET: OnceLock<usize> = OnceLock::new();
    *OFFSET.get_or_init(|| rand::random::<u32>() as usize)
}

pub fn candidates() -> Result<Vec<String>> {
    let setting = setting()?;
    let adopted = ADOPTED
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .clone();
    Ok(order(&setting, adopted.as_deref(), offset()))
}

pub fn current() -> Result<String> {
    let mut names = candidates()?;
    Ok(names.swap_remove(0))
}

pub fn adopt(name: &str) {
    if name.is_empty() {
        return;
    }
    *ADOPTED.lock().unwrap_or_else(PoisonError::into_inner) = Some(name.to_string());
}

pub(crate) fn forget() {
    *ADOPTED.lock().unwrap_or_else(PoisonError::into_inner) = None;
}
