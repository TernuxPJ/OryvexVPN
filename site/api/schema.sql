-- OryvexVPN Full Site, App Backend & Admin Panel D1 Schema
-- Apply with: npx wrangler d1 execute oryvex_site_db --remote --file=schema.sql

CREATE TABLE IF NOT EXISTS site_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at INTEGER NOT NULL DEFAULT (unixepoch())
);

CREATE TABLE IF NOT EXISTS custom_notices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL DEFAULT 'info' CHECK (type IN ('info', 'success', 'warn', 'error')),
  title TEXT NOT NULL,
  body TEXT NOT NULL DEFAULT '',
  enabled INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

CREATE TABLE IF NOT EXISTS changelogs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  version TEXT NOT NULL UNIQUE,
  release_date TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL DEFAULT '',
  items_text TEXT NOT NULL DEFAULT '',
  sort_order INTEGER NOT NULL DEFAULT 0,
  enabled INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

CREATE TABLE IF NOT EXISTS bypass_services (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  route TEXT NOT NULL,
  name TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  sort_order INTEGER NOT NULL DEFAULT 0,
  enabled INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

CREATE TABLE IF NOT EXISTS faqs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  question TEXT NOT NULL,
  answer TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  enabled INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

CREATE TABLE IF NOT EXISTS rate_limits (
  bucket TEXT PRIMARY KEY,
  hits INTEGER NOT NULL DEFAULT 0,
  reset_at INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS audit_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  action TEXT NOT NULL,
  detail TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL DEFAULT (unixepoch())
);

-- Default Site Texts, About Section & Feature Toggles
INSERT OR IGNORE INTO site_settings (key, value) VALUES
  ('brand_name', 'OryvexVPN'),
  ('hero_title', 'High-speed VPN built for'),
  ('hero_accent', 'privacy and freedom.'),
  ('hero_subtitle', 'Protect your connection and bypass network restrictions on Windows and Android with nine built-in connection engines—including WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, Towix Core, and zero-hop DPI Bypass.'),
  ('trust_1', 'Strict no-logs policy'),
  ('trust_2', '9 built-in engines'),
  ('trust_3', 'Direct edge downloads'),
  ('about_eyebrow', 'About Our Platform'),
  ('about_title', 'Built for resilient, independent access'),
  ('about_subtitle', 'OryvexVPN combines a lightweight native client with a Cloudflare Edge backend so updates, notices, changelogs, and Bypass Lists stay fast and reachable everywhere.'),
  ('about_card1_title', 'Global Edge Delivery'),
  ('about_card1_desc', 'Downloads, live notices, and Bypass Lists are served directly from Cloudflare Edge with zero third-party mirrors or tracking scripts.'),
  ('about_card2_title', 'Privacy-First Architecture'),
  ('about_card2_desc', 'Zero user accounts required for core routes, zero analytics SDKs, and strictly local configuration across Windows and Android.'),
  ('about_card3_title', 'Continuous Protocol Evolution'),
  ('about_card3_desc', 'From WireGuard and HTTP/3 MASQUE to double-hop MASQUE², Gool, Fox, Towix Core, and DPI Bypass—designed to adapt as network filters change.'),
  ('creator_name', 'Muvixo'),
  ('creator_badge', 'Creator & Lead Developer'),
  ('creator_bio', 'Creator of OryvexVPN—crafting resilient multi-route networking, clean matte interfaces, and edge-accelerated privacy tools for Windows and Android.'),
  ('creator_chips', 'Multi-Route Core, Windows & Android, Cloudflare Edge, Zero-Log Design'),
  ('cta_title', 'Take back your privacy today'),
  ('cta_subtitle', 'Download OryvexVPN directly for your device and stay connected on any network.'),
  ('footer_tagline', 'Private multi-route VPN for Windows & Android'),
  ('maintenance_enabled', '0'),
  ('maintenance_title', 'Scheduled Maintenance'),
  ('maintenance_message', 'We are upgrading our infrastructure and will be back shortly.'),
  ('show_about', '1'),
  ('show_steps', '1'),
  ('show_creator', '1'),
  ('show_faq', '1'),
  ('show_marquee', '1');

-- Default Changelogs Seed
INSERT OR IGNORE INTO changelogs (version, release_date, title, items_text, sort_order, enabled) VALUES
  ('1.1.57', '2026-11-20', 'Release 1.1.57 — Cloudflare Edge Sync & Stability', '+ Migrated live notices, changelogs, maintenance status, Bypass Lists, and release update checks to dedicated Cloudflare Edge endpoints
+ Added real-time Admin Console sync so updates appear immediately in the app
* Improved live data reliability and loading speed across restricted networks on Windows and Android
- Fixed Windows Cloudflare Relay store crash when loading or saving local relay configurations', 0, 1);

INSERT OR IGNORE INTO changelogs (version, release_date, title, items_text, sort_order, enabled) VALUES
  ('1.1.53', '2026-11-20', 'Release 1.1.53',
   '+ Added live maintenance screen that disconnects active VPN sessions during scheduled maintenance
+ Added dedicated Changelog navigation tab (Ctrl 4) with automatic Persian RTL / English LTR support
+ Switched all live app updates, notices, changelogs, and Bypass Lists to Cloudflare Edge
* Upgraded the Connect button with electric-blue shimmer wave and smooth connecting animation
- Fixed local Fox relay storage reliability on Windows with automatic fallback persistence', 1, 1),
  ('1.1.49', '2026-11-19', 'Release 1.1.49',
   '+ Added live announcement notices with automatic polling and session-only dismissal
+ Added live per-route Bypass List sync with service icons
* Focused builds cleanly on Windows (x64) and Android (ARM64, ARMv7, Universal APK)', 2, 1);

-- Default Bypass List Seed across all 8 routes
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Google', 'Search, Gmail, Drive, Play Store and APIs', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Instagram', 'Full access: Site, App, Reels and Direct messages', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'X', 'Site, App, Spaces and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Facebook', 'Site, Messenger, video and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Discord', 'Full access: chat, media, voice and screen share', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Twitch', 'Site, App and HD live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'TikTok', 'Site, App and video feeds', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'GitHub', 'Site, Git operations, Releases and API', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'ChatGPT', 'Web, App and API access', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Signal', 'Encrypted messaging, voice and video calls', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'SoundCloud', 'Site, App and audio streaming', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Auto', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Auto' AND name = 'Wikipedia');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'X', 'Site, App and images', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Telegram', 'Messages and media (calls not covered)', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Instagram', 'Site and App (may be cut on IP-blocking networks)', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'WhatsApp', 'Messages only (calls not covered)', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Facebook', 'Site, Messenger and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Discord', 'Chat and media (voice not covered)', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Reddit', 'Site, App and media', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Twitch', 'Site and live streams', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'Spotify', 'App and web player', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Bypass', 'TikTok', 'Site and App', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Bypass' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Google', 'Full Google ecosystem and Play Store', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Instagram', 'Full access: Site, App, Reels and Direct', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'X', 'Site, App and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Facebook', 'Site, Messenger and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Discord', 'Full access: chat, voice and video', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Twitch', 'Site, App and live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'TikTok', 'Site and App', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Netflix', 'Site, App and HD streaming', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Netflix');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'GitHub', 'Site, Git, Releases and API', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'ChatGPT', 'Web, App and API access', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Signal', 'Encrypted messaging and calls', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'SoundCloud', 'Site, App and audio streaming', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Fox', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 18, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Fox' AND name = 'Wikipedia');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Google', 'Search, Gmail, Drive, Play Store and APIs', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Instagram', 'Full access: Site, App, Reels and Direct messages', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'X', 'Site, App, Spaces and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Facebook', 'Site, Messenger, video and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Discord', 'Full access: chat, media, voice and screen share', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Twitch', 'Site, App and HD live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'TikTok', 'Site, App and video feeds', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'GitHub', 'Site, Git operations, Releases and API', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'ChatGPT', 'Web, App and API access', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Signal', 'Encrypted messaging, voice and video calls', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'SoundCloud', 'Site, App and audio streaming', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Gool', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Gool' AND name = 'Wikipedia');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Google', 'Search, Gmail, Drive, Play Store and APIs', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Instagram', 'Full access: Site, App, Reels and Direct messages', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'X', 'Site, App, Spaces and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Facebook', 'Site, Messenger, video and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Discord', 'Full access: chat, media, voice and screen share', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Twitch', 'Site, App and HD live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'TikTok', 'Site, App and video feeds', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'GitHub', 'Site, Git operations, Releases and API', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'ChatGPT', 'Web, App and API access', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Signal', 'Encrypted messaging, voice and video calls', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'SoundCloud', 'Site, App and audio streaming', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE' AND name = 'Wikipedia');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Google', 'Search, Gmail, Drive, Play Store and APIs', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Instagram', 'Full access: Site, App, Reels and Direct messages', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'X', 'Site, App, Spaces and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Facebook', 'Site, Messenger, video and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Discord', 'Full access: chat, media, voice and screen share', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Twitch', 'Site, App and HD live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'TikTok', 'Site, App and video feeds', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'GitHub', 'Site, Git operations, Releases and API', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'ChatGPT', 'Web, App and API access', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Signal', 'Encrypted messaging, voice and video calls', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'SoundCloud', 'Site, App and audio streaming', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'MASQUE2', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'MASQUE2' AND name = 'Wikipedia');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Google', 'Search, Gmail, Drive, Play Store and APIs', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Instagram', 'Full access: Site, App, Reels and Direct messages', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'X', 'Site, App, Spaces and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Facebook', 'Site, Messenger, video and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Discord', 'Full access: chat, media, voice and screen share', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Twitch', 'Site, App and HD live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'TikTok', 'Site, App and video feeds', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'GitHub', 'Site, Git operations, Releases and API', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'ChatGPT', 'Web, App and API access', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Signal', 'Encrypted messaging, voice and video calls', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'SoundCloud', 'Site, App and audio streaming', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'WireGuard', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'WireGuard' AND name = 'Wikipedia');

INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'YouTube', 'Site and App, Video server included', 1, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'YouTube');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Google', 'Search, Gmail, Drive, Play Store and APIs', 2, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Google');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Telegram', 'Full access: messages, media, voice and video calls', 3, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Telegram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Instagram', 'Full access: Site, App, Reels and Direct messages', 4, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Instagram');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'WhatsApp', 'Full access: messages, media, voice and video calls', 5, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'WhatsApp');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'X', 'Site, App, Spaces and media', 6, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'X');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Facebook', 'Site, Messenger, video and media', 7, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Facebook');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Discord', 'Full access: chat, media, voice and screen share', 8, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Discord');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Reddit', 'Site, App and media', 9, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Reddit');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Twitch', 'Site, App and HD live streams', 10, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Twitch');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Spotify', 'App, web player and streaming', 11, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Spotify');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'TikTok', 'Site, App and video feeds', 12, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'TikTok');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'GitHub', 'Site, Git operations, Releases and API', 13, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'GitHub');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'ChatGPT', 'Web, App and API access', 14, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'ChatGPT');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Signal', 'Encrypted messaging, voice and video calls', 15, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Signal');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'SoundCloud', 'Site, App and audio streaming', 16, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'SoundCloud');
INSERT INTO bypass_services (route, name, description, sort_order, enabled) SELECT 'Towix', 'Wikipedia', 'Full encyclopedia and Wikimedia media', 17, 1 WHERE NOT EXISTS (SELECT 1 FROM bypass_services WHERE route = 'Towix' AND name = 'Wikipedia');

-- Default FAQs Seed
INSERT INTO faqs (question, answer, sort_order, enabled)
SELECT 'Which devices does OryvexVPN support?', 'OryvexVPN provides native builds for Windows 10/11 (x64) and Android 7.0+ (ARM64, ARMv7, and Universal APK).', 1, 1
WHERE NOT EXISTS (SELECT 1 FROM faqs);
INSERT INTO faqs (question, answer, sort_order, enabled)
SELECT 'Does OryvexVPN keep any logs or require an account?', 'No. Core routes work immediately with zero sign-up, zero browsing logs, and zero analytics or crash telemetry.', 2, 1
WHERE (SELECT COUNT(*) FROM faqs) < 2;
INSERT INTO faqs (question, answer, sort_order, enabled)
SELECT 'Which protocol should I pick if my network blocks VPNs?', 'Start with Auto. If your ISP throttles UDP or uses deep packet inspection, try MASQUE, MASQUE², Gool, Towix Core, Fox, or local Bypass.', 3, 1
WHERE (SELECT COUNT(*) FROM faqs) < 3;
INSERT INTO faqs (question, answer, sort_order, enabled)
SELECT 'How does the personal Cloudflare Relay work for Fox?', 'You can deploy a private Cloudflare Worker directly from Fox settings so Mozilla VPN authentication stays reachable. Your API token stays in memory and is never written to disk.', 4, 1
WHERE (SELECT COUNT(*) FROM faqs) < 4;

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

-- Live anonymous online viewer presence table (no IP stored; pruned every 5 minutes)
CREATE TABLE IF NOT EXISTS live_viewers (
  visitor_id TEXT PRIMARY KEY,
  last_seen INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_live_viewers_seen ON live_viewers(last_seen);
