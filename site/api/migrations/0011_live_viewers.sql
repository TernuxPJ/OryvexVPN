-- Live anonymous online viewer presence table (no IP stored; pruned every 5 minutes)
CREATE TABLE IF NOT EXISTS live_viewers (
  visitor_id TEXT PRIMARY KEY,
  last_seen INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_live_viewers_seen ON live_viewers(last_seen);
