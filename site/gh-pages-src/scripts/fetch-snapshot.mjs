#!/usr/bin/env node
/**
 * Refreshes site-src/data/snapshot.json from the public Mirror GitHub Releases API
 * and local mirror/tor-exits-cities.json (zero Cloudflare Worker dependency).
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const REPO_ROOT = path.resolve(ROOT, '..', '..');
const SNAPSHOT_PATH = path.join(ROOT, 'site-src', 'data', 'snapshot.json');
const MIRROR_REPO = process.env.ORYVEX_MIRROR_REPO || 'TernuxPJ/OryvexVirtualVP';

async function getJson(url) {
  const res = await fetch(url, { headers: { 'User-Agent': 'oryvex-site-snapshot/2.0', Accept: 'application/vnd.github+json' } });
  if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
  return res.json();
}

async function main() {
  const existing = fs.existsSync(SNAPSHOT_PATH)
    ? JSON.parse(fs.readFileSync(SNAPSHOT_PATH, 'utf8'))
    : {};

  let release = existing.release || { tag: '', publishedAt: '', assets: [] };
  try {
    const rel = await getJson(`https://api.github.com/repos/${MIRROR_REPO}/releases/latest`);
    if (rel && rel.tag_name) {
      release = {
        tag: String(rel.tag_name),
        name: String(rel.name || rel.tag_name),
        publishedAt: String(rel.published_at || ''),
        assets: (Array.isArray(rel.assets) ? rel.assets : []).map((a) => ({
          id: a.id,
          name: String(a.name || ''),
          size: Number(a.size || 0),
          browser_download_url: String(a.browser_download_url || ''),
        })),
      };
    }
  } catch (err) {
    console.warn('[snapshot] GitHub release fetch skipped:', err.message);
  }

  let exits = existing.exits || { updated_at: '', total_relays: 0, total_countries: 0, total_cities: 0, countries: [] };
  const localExitsPath = path.join(REPO_ROOT, 'mirror', 'tor-exits-cities.json');
  if (fs.existsSync(localExitsPath)) {
    try {
      const raw = JSON.parse(fs.readFileSync(localExitsPath, 'utf8'));
      if (Array.isArray(raw?.countries)) {
        exits = {
          updated_at: String(raw.updated_at || raw.updated_iso || new Date().toISOString()),
          total_relays: Number(raw.total_relays || raw.countries.reduce((s, c) => s + Number(c.nodes || 0), 0)),
          total_countries: raw.countries.length,
          total_cities: raw.countries.reduce((s, c) => s + (Array.isArray(c.cities) ? c.cities.length : 0), 0),
          countries: raw.countries,
        };
      }
    } catch (err) {
      console.warn('[snapshot] Local mirror exits parse skipped:', err.message);
    }
  }

  const next = {
    ...existing,
    generated_at: new Date().toISOString(),
    release,
    exits,
  };

  fs.writeFileSync(SNAPSHOT_PATH, JSON.stringify(next, null, 2) + '\n', 'utf8');
  console.log(`[snapshot] Updated ${SNAPSHOT_PATH} (release=${next.release.tag || 'none'}, countries=${next.exits.total_countries})`);
}

main().catch((err) => {
  console.error('[snapshot] Failed:', err.message);
  process.exit(1);
});
