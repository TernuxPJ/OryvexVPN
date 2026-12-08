#!/usr/bin/env node
/**
 * Refreshes site-src/data/snapshot.json from the live OryvexVPN API.
 * Zero dependencies (Node >= 18 built-in fetch).
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SNAPSHOT_PATH = path.join(ROOT, 'site-src', 'data', 'snapshot.json');
const ORIGIN = (process.env.ORYVEX_API_ORIGIN || 'https://oryvex.top').replace(/\/+$/, '');
const ROUTES = ['Auto', 'WireGuard', 'MASQUE', 'MASQUE2', 'Gool', 'Bypass', 'Fox', 'Towix', 'Xray'];

async function getJson(url) {
  const res = await fetch(url, { headers: { 'User-Agent': 'oryvex-site-snapshot/1.0' } });
  if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
  return res.json();
}

function normalizeExits(raw) {
  const list = Array.isArray(raw?.countries) ? raw.countries : [];
  const countries = list
    .map((c) => {
      const cc = String(c.cc || c.code || '').toUpperCase();
      if (!cc) return null;
      const seen = new Set();
      const cities = (Array.isArray(c.cities) ? c.cities : [])
        .map((item) => {
          if (typeof item === 'string') return { name: item.trim(), nodes: 1 };
          if (item && typeof item === 'object') {
            return {
              name: String(item.name || item.city || '').trim(),
              nodes: Number(item.nodes || item.count || 1) || 1,
            };
          }
          return null;
        })
        .filter((x) => {
          if (!x || !x.name) return false;
          const k = x.name.toLowerCase();
          if (seen.has(k)) return false;
          seen.add(k);
          return true;
        });
      return {
        cc,
        name: String(c.name || cc),
        nodes: Number(c.nodes ?? c.relays ?? c.exits ?? 0) || 0,
        cities,
      };
    })
    .filter(Boolean)
    .sort((a, b) => b.nodes - a.nodes || a.name.localeCompare(b.name));

  return {
    updated_at: String(raw?.updated_at || raw?.updated_iso || new Date().toISOString()),
    total_relays: Number(raw?.total_relays || countries.reduce((s, c) => s + c.nodes, 0)),
    total_countries: countries.length,
    total_cities: countries.reduce((s, c) => s + c.cities.length, 0),
    countries,
  };
}

async function main() {
  const existing = fs.existsSync(SNAPSHOT_PATH)
    ? JSON.parse(fs.readFileSync(SNAPSHOT_PATH, 'utf8'))
    : {};

  const [boot, exitsRaw] = await Promise.all([
    getJson(`${ORIGIN}/api/boot`),
    getJson(`${ORIGIN}/api/towix/exits`).catch(() => null),
  ]);

  const bypassByRoute = { ...(existing.bypassByRoute || {}) };
  for (const r of ROUTES) {
    try {
      const data = await getJson(`${ORIGIN}/api/bypasslist?route=${encodeURIComponent(r)}`);
      if (Array.isArray(data?.services)) {
        bypassByRoute[r] = data.services.map((s) => ({
          name: String(s.name || 'Service'),
          description: String(s.description || ''),
        }));
      }
    } catch (err) {
      console.warn(`[snapshot] bypass route ${r} skipped:`, err.message);
    }
  }

  const next = {
    generated_at: new Date().toISOString(),
    settings: { ...(existing.settings || {}), ...(boot?.settings || {}) },
    faqs: Array.isArray(boot?.faqs) && boot.faqs.length ? boot.faqs : (existing.faqs || []),
    bypassByRoute,
    changelogs: Array.isArray(boot?.changelogs) && boot.changelogs.length ? boot.changelogs : (existing.changelogs || []),
    release: boot?.release?.tag ? boot.release : (existing.release || { tag: '', publishedAt: '', assets: [] }),
    exits: exitsRaw ? normalizeExits(exitsRaw) : (existing.exits || { updated_at: '', total_relays: 0, total_countries: 0, total_cities: 0, countries: [] }),
  };

  fs.writeFileSync(SNAPSHOT_PATH, JSON.stringify(next, null, 2) + '\n', 'utf8');
  console.log(`[snapshot] Updated ${SNAPSHOT_PATH} (${next.exits.total_countries} countries, ${next.faqs.length} FAQs, ${next.changelogs.length} changelogs)`);
}

main().catch((err) => {
  console.error('[snapshot] Failed:', err.message);
  process.exit(1);
});
