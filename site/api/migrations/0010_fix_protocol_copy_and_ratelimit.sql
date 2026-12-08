-- Migration 0010: Distributed rate-limiting table + consistent 9-protocol copy
CREATE TABLE IF NOT EXISTS rate_limits (
  bucket TEXT PRIMARY KEY,
  hits INTEGER NOT NULL DEFAULT 0,
  reset_at INTEGER NOT NULL DEFAULT 0
);

UPDATE site_settings
SET value = 'Protect your connection and bypass network restrictions on Windows and Android with nine built-in connection engines—WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, Towix Core, Xray, Auto, and zero-hop DPI Bypass.'
WHERE key = 'hero_subtitle' AND (value LIKE '%eight resilient%' OR value LIKE '%seven resilient%');

UPDATE site_settings
SET value = '9 built-in engines'
WHERE key = 'trust_2' AND (value LIKE '%10 built-in%' OR value LIKE '%8 built-in%' OR value LIKE '%7 built-in%');
