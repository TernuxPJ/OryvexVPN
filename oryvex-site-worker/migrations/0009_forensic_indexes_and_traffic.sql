CREATE TABLE IF NOT EXISTS traffic_ip_stats (
  ip TEXT PRIMARY KEY,
  hits INTEGER NOT NULL DEFAULT 1,
  country TEXT DEFAULT '',
  asn TEXT DEFAULT '',
  org TEXT DEFAULT '',
  colo TEXT DEFAULT '',
  last_path TEXT DEFAULT '',
  last_ua TEXT DEFAULT '',
  first_seen INTEGER NOT NULL,
  last_seen INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS blocked_ips (
  ip TEXT PRIMARY KEY,
  reason TEXT DEFAULT '',
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_traffic_last ON traffic_ip_stats(last_seen);
CREATE INDEX IF NOT EXISTS idx_traffic_hits ON traffic_ip_stats(hits DESC);
CREATE INDEX IF NOT EXISTS idx_bypass_route ON bypass_services(route, enabled, sort_order);
CREATE INDEX IF NOT EXISTS idx_faqs_enabled ON faqs(enabled, sort_order);
CREATE INDEX IF NOT EXISTS idx_notices_enabled ON custom_notices(enabled, id DESC);
CREATE INDEX IF NOT EXISTS idx_changelogs_enabled ON changelogs(enabled, sort_order);
