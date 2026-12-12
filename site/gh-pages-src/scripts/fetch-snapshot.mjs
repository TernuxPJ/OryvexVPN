#!/usr/bin/env node
/**
 * Refreshes site-src/data/snapshot.json (and changelogs/changelog.txt when empty)
 * strictly from REAL public Mirror GitHub Releases (TernuxPJ/OryvexVirtualVP)
 * and local mirror/tor-exits-cities.json — zero fake versions, zero Worker dependency.
 */
import fs from 'node:fs';
import path from 'node:path';
import { execSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const REPO_ROOT = path.resolve(ROOT, '..', '..');
const SNAPSHOT_PATH = path.join(ROOT, 'site-src', 'data', 'snapshot.json');
const MIRROR_REPO = process.env.ORYVEX_MIRROR_REPO || 'TernuxPJ/OryvexVirtualVP';
const MAIN_REPO = process.env.ORYVEX_MAIN_REPO || 'TernuxPJ/OryvexVPN';

function semverKey(tag) {
  const m = String(tag || '').match(/(\d+)\.(\d+)\.(\d+)/);
  return m ? Number(m[1]) * 1e8 + Number(m[2]) * 1e4 + Number(m[3]) : 0;
}

function readGitLatestTag() {
  try {
    const out = execSync('git tag --list "v*" --sort=-v:refname', { cwd: REPO_ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
    const first = out.split(/\r?\n/).map((s) => s.trim()).find((t) => /^v?\d+\.\d+\.\d+$/.test(t));
    return first || '';
  } catch {
    return '';
  }
}

async function getJson(url) {
  const headers = { 'User-Agent': 'oryvex-site-snapshot/3.0', Accept: 'application/vnd.github+json' };
  const token = process.env.GITHUB_TOKEN || process.env.GH_TOKEN || '';
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(url, { headers });
  if (!res.ok) throw new Error(`${url} -> HTTP ${res.status}`);
  return res.json();
}

function releaseToChangelogEntry(rel) {
  const version = String(rel.tag_name || '').replace(/^v/i, '').trim();
  const date = String(rel.published_at || '').slice(0, 10);
  const bodyLines = String(rel.body || '')
    .split(/\r?\n/)
    .map((l) => l.trim().replace(/^[-*•]\s*/, ''))
    .filter((l) => l && !l.startsWith('#') && !l.startsWith('**Full Changelog'));
  const items = (bodyLines.length ? bodyLines.slice(0, 14) : ['Published on GitHub Releases.']).map((line) => {
    const lower = line.toLowerCase();
    const prefix = /^(add|new|feat)/.test(lower) ? '+' : /^(fix|bug|patch|resolv)/.test(lower) ? '-' : '*';
    return { prefix, text: line };
  });
  return { version, date, title: String(rel.name || rel.tag_name || version), items };
}

async function main() {
  const existing = fs.existsSync(SNAPSHOT_PATH)
    ? JSON.parse(fs.readFileSync(SNAPSHOT_PATH, 'utf8'))
    : {};

  let release = { tag: '', name: '', publishedAt: '', assets: [] };
  let changelogs = [];
  try {
    const isStableRelease = (r) => {
      if (!r || r.draft !== false || r.prerelease !== false) return false;
      const t = String(r.tag_name || r.tag || '').trim();
      return Boolean(t) && !/-(alpha|beta|rc|pre|dev|nightly|canary|snapshot)/i.test(t);
    };
    const repoLists = await Promise.allSettled([
      getJson(`https://api.github.com/repos/${MIRROR_REPO}/releases?per_page=30`),
      getJson(`https://api.github.com/repos/${MAIN_REPO}/releases?per_page=30`),
    ]);
    const combined = [];
    for (const res of repoLists) {
      if (res.status === 'fulfilled' && Array.isArray(res.value)) {
        combined.push(...res.value.filter(isStableRelease));
      }
    }
    combined.sort((a, b) => {
      const diff = semverKey(b.tag_name) - semverKey(a.tag_name);
      if (diff !== 0) return diff;
      const aHas = Array.isArray(a.assets) && a.assets.some((x) => /\.(exe|msi|apk)$/i.test(x?.name || '')) ? 1 : 0;
      const bHas = Array.isArray(b.assets) && b.assets.some((x) => /\.(exe|msi|apk)$/i.test(x?.name || '')) ? 1 : 0;
      return bHas - aHas;
    });
    const dedup = [];
    const seenTags = new Set();
    for (const r of combined) {
      const t = String(r.tag_name || '').trim();
      if (!t || seenTags.has(t)) continue;
      seenTags.add(t);
      dedup.push(r);
    }
    const latest = dedup.find((r) => Array.isArray(r.assets) && r.assets.some((a) => /\.(exe|msi|apk)$/i.test(a?.name || ''))) || dedup[0] || null;
    if (latest) {
      release = {
        tag: String(latest.tag_name),
        name: String(latest.name || latest.tag_name),
        publishedAt: String(latest.published_at || ''),
        assets: (Array.isArray(latest.assets) ? latest.assets : []).map((a) => ({
          id: a.id,
          name: String(a.name || ''),
          size: Number(a.size || 0),
          downloadUrl: String(a.browser_download_url || ''),
          download_url: String(a.browser_download_url || ''),
          browser_download_url: String(a.browser_download_url || ''),
        })),
      };
    }
    changelogs = dedup.map(releaseToChangelogEntry).filter((e) => e.version);
  } catch (err) {
    console.warn('[snapshot] GitHub releases fetch skipped:', err.message);
  }

  if (!release.tag) {
    const gitTag = readGitLatestTag();
    if (gitTag) {
      release = {
        ...release,
        tag: gitTag.startsWith('v') ? gitTag : `v${gitTag}`,
        name: `OryvexVPN ${gitTag.startsWith('v') ? gitTag : `v${gitTag}`}`,
      };
    }
  }

  // Sync real changelogs into changelogs/changelog.txt when we got real releases
  if (changelogs.length) {
    const clPath = path.join(REPO_ROOT, 'changelogs', 'changelog.txt');
    const blocks = changelogs.map((e) => {
      const hdr = `[v${e.version}]${e.date ? ' ' + e.date : ''}`;
      const lines = e.items.map((it) => `${it.prefix} ${it.text}`);
      return `${hdr}\n${lines.join('\n')}`;
    });
    fs.mkdirSync(path.dirname(clPath), { recursive: true });
    fs.writeFileSync(clPath, blocks.join('\n\n') + '\n', 'utf8');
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
    generated_at: release.publishedAt || new Date().toISOString(),
    changelogs,
    release,
    exits,
  };

  fs.writeFileSync(SNAPSHOT_PATH, JSON.stringify(next, null, 2) + '\n', 'utf8');
  console.log(`[snapshot] Updated ${SNAPSHOT_PATH} (release=${next.release.tag || 'none'}, assets=${next.release.assets.length}, changelogs=${next.changelogs.length})`);
}

main().catch((err) => {
  console.error('[snapshot] Failed:', err.message);
  process.exit(1);
});
