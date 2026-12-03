-- Permanently remove Tor and update 8 -> 7 protocol copy in existing Cloudflare D1 database
DELETE FROM bypass_services WHERE LOWER(route) = 'tor';
UPDATE site_settings SET value = 'Protect your connection and bypass network restrictions on Windows and Android with seven resilient protocols—including WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, and zero-hop DPI Bypass.' WHERE key = 'hero_subtitle';
UPDATE site_settings SET value = '7 built-in protocols' WHERE key = 'trust_2';
UPDATE site_settings SET value = 'From WireGuard and HTTP/3 MASQUE to double-hop MASQUE², Gool, Fox, and DPI Bypass—designed to adapt as network filters change.' WHERE key = 'about_card3_desc';
UPDATE faqs SET answer = 'Start with Auto. If your ISP throttles UDP or uses deep packet inspection, try MASQUE, MASQUE², Gool, Fox, or local Bypass.' WHERE answer LIKE '%Tor%';
