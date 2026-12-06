import { handleMyIpRequest } from './myip';
import type {
  BypassService,
  ChangelogEntry,
  ChangelogItem,
  Env,
  FaqItem,
  NoticeItem,
  NoticeType,
  ReleaseAsset,
} from './types';

const USER_AGENT = 'OryvexVPN-Site-Worker/2.0.0';
const ROUTE_MAP: Record<string, string> = {
  cbypass: 'CBypass',
  vpngate: 'VPNGate',
  auto: 'Auto',
  wireguard: 'WireGuard',
  wg: 'WireGuard',
  masque: 'MASQUE',
  masque2: 'MASQUE2',
  mim: 'MASQUE2',
  gool: 'Gool',
  bypass: 'Bypass',
  fox: 'Fox',
  towix: 'Towix',
  astral: 'Astral',
};
function sanitizeLegacyText(val: string): string {
  return (val || '')
    .replace(/seven resilient protocols—including WireGuard, HTTP\/3 MASQUE, MASQUE², Gool, Fox, and zero-hop DPI Bypass\.?/gi, 'eight resilient protocols—including WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, Towix Core, and zero-hop DPI Bypass.')
    .replace(/eight resilient protocols—including WireGuard, HTTP\/3 MASQUE, Tor bridges, and zero-hop DPI Bypass\.?/gi, 'eight resilient protocols—including WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, Towix Core, and zero-hop DPI Bypass.')
    .replace(/7 built-in protocols/gi, '10 built-in protocols')
    .replace(/7 built-in connection engines/gi, '8 built-in connection engines')
    .replace(/From WireGuard and HTTP\/3 MASQUE to double-hop MASQUE², Gool, Fox, and DPI Bypass/gi, 'From WireGuard and HTTP/3 MASQUE to double-hop MASQUE², Gool, Fox, Towix Core, and DPI Bypass');
}

function normalizeRoute(raw: string): string | null {
  return ROUTE_MAP[(raw || '').trim().toLowerCase()] || null;
}
const ICON_CANONICAL: Record<string, string> = {
  'amazon.svg': 'Amazon.svg',
  'anthropic.svg': 'Claude.svg',
  'apple.svg': 'Apple.svg',
  'binance.svg': 'Binance.svg',
  'chatgpt.svg': 'ChatGPT.svg',
  'claude.svg': 'Claude.svg',
  'cloudflare.svg': 'Cloudflare.svg',
  'discord.svg': 'Discord.svg',
  'dropbox.svg': 'Dropbox.svg',
  'epic games.svg': 'EpicGames.svg',
  'epicgames.svg': 'EpicGames.svg',
  'facebook.svg': 'Facebook.svg',
  'figma.svg': 'Figma.svg',
  'gemini.svg': 'Gemini.svg',
  'github.svg': 'GitHub.svg',
  'gitlab.svg': 'GitLab.svg',
  'gmail.svg': 'Gmail.svg',
  'google play.svg': 'GooglePlay.svg',
  'google.svg': 'Google.svg',
  'googleplay.svg': 'GooglePlay.svg',
  'icloud.svg': 'Apple.svg',
  'instagram.svg': 'Instagram.svg',
  'linkedin.svg': 'LinkedIn.svg',
  'medium.svg': 'Medium.svg',
  'messenger.svg': 'Facebook.svg',
  'microsoft.svg': 'Microsoft.svg',
  'netflix.svg': 'Netflix.svg',
  'notion.svg': 'Notion.svg',
  'openai.svg': 'ChatGPT.svg',
  'patreon.svg': 'Patreon.svg',
  'paypal.svg': 'PayPal.svg',
  'pinterest.svg': 'Pinterest.svg',
  'playstation.svg': 'PlayStation.svg',
  'playstore.svg': 'GooglePlay.svg',
  'reddit.svg': 'Reddit.svg',
  'riot games.svg': 'RiotGames.svg',
  'riotgames.svg': 'RiotGames.svg',
  'roblox.svg': 'Roblox.svg',
  'signal.svg': 'Signal.svg',
  'slack.svg': 'Slack.svg',
  'snapchat.svg': 'Snapchat.svg',
  'soundcloud.svg': 'SoundCloud.svg',
  'spotify.svg': 'Spotify.svg',
  'stack overflow.svg': 'StackOverflow.svg',
  'stackoverflow.svg': 'StackOverflow.svg',
  'steam.svg': 'Steam.svg',
  'telegram.svg': 'Telegram.svg',
  'tiktok.svg': 'TikTok.svg',
  'twitch.svg': 'Twitch.svg',
  'twitter.svg': 'X.svg',
  'vimeo.svg': 'Vimeo.svg',
  'whatsapp.svg': 'WhatsApp.svg',
  'wikipedia.svg': 'Wikipedia.svg',
  'x (twitter).svg': 'X.svg',
  'x.svg': 'X.svg',
  'xbox.svg': 'Xbox.svg',
  'youtube.svg': 'YouTube.svg',
  'zoom.svg': 'Zoom.svg',
};
const SESSION_COOKIE = 'oryvex_admin_session';
const SESSION_TTL_SEC = 60 * 60 * 24;

interface SystemConfig {
  token: string;
  tokenSource: 'db' | 'secret' | 'none';
  tokenMask: string;
  repo: string;
  branch: string;
  cacheTtl: number;
  hideSourceZip: boolean;
  hideSha256: boolean;
}

function maskToken(tok: string): string {
  const t = (tok || '').trim();
  if (!t) return '';
  if (t.length <= 10) return '••••' + t.slice(-3);
  return `${t.slice(0, 8)}••••••${t.slice(-4)}`;
}

// --- In-Isolate 5-Min D1 Cache (cuts D1 daily row reads by ~99.8% to stay well under 5M/day free cap) ---
const _d1MemCache = new Map<string, { ts: number; val: any }>();
const D1_CACHE_TTL_MS = 5 * 60 * 1000;

function d1CacheGet<T>(key: string): T | null {
  const hit = _d1MemCache.get(key);
  if (hit && (Date.now() - hit.ts) < D1_CACHE_TTL_MS) return hit.val as T;
  return null;
}

function d1CacheSet(key: string, val: any): void {
  _d1MemCache.set(key, { ts: Date.now(), val });
}

function d1CacheClear(): void {
  _d1MemCache.clear();
}

const DEFAULT_BYPASS_FALLBACK: BypassService[] = [
  { id: 1, route: 'Auto', name: 'YouTube', description: 'Site and App, Video server included', sort_order: 1, enabled: 1 },
  { id: 2, route: 'Auto', name: 'Google', description: 'Search, Gmail, Drive, Play Store and APIs', sort_order: 2, enabled: 1 },
  { id: 3, route: 'Auto', name: 'Telegram', description: 'Full access: messages, media, voice and video calls', sort_order: 3, enabled: 1 },
  { id: 4, route: 'Auto', name: 'Instagram', description: 'Full access: Site, App, Reels and Direct messages', sort_order: 4, enabled: 1 },
  { id: 5, route: 'Auto', name: 'WhatsApp', description: 'Full access: messages, media, voice and video calls', sort_order: 5, enabled: 1 },
  { id: 6, route: 'Auto', name: 'X', description: 'Site, App, Spaces and media', sort_order: 6, enabled: 1 },
  { id: 7, route: 'Auto', name: 'Facebook', description: 'Site, Messenger, video and media', sort_order: 7, enabled: 1 },
  { id: 8, route: 'Auto', name: 'Discord', description: 'Full access: chat, media, voice and screen share', sort_order: 8, enabled: 1 },
  { id: 9, route: 'Auto', name: 'Reddit', description: 'Site, App and media', sort_order: 9, enabled: 1 },
  { id: 10, route: 'Auto', name: 'Twitch', description: 'Site, App and HD live streams', sort_order: 10, enabled: 1 },
  { id: 11, route: 'Auto', name: 'Spotify', description: 'App, web player and streaming', sort_order: 11, enabled: 1 },
  { id: 12, route: 'Auto', name: 'TikTok', description: 'Site, App and video feeds', sort_order: 12, enabled: 1 },
  { id: 13, route: 'Auto', name: 'GitHub', description: 'Site, Git operations, Releases and API', sort_order: 13, enabled: 1 },
  { id: 14, route: 'Auto', name: 'ChatGPT', description: 'Web, App and API access', sort_order: 14, enabled: 1 },
  { id: 15, route: 'Auto', name: 'Signal', description: 'Encrypted messaging, voice and video calls', sort_order: 15, enabled: 1 },
  { id: 16, route: 'Auto', name: 'SoundCloud', description: 'Site, App and audio streaming', sort_order: 16, enabled: 1 },
  { id: 17, route: 'Auto', name: 'Wikipedia', description: 'Full encyclopedia and Wikimedia media', sort_order: 17, enabled: 1 },
];

async function readSystemConfig(env: Env): Promise<SystemConfig> {
  const cachedSys = d1CacheGet<SystemConfig>('sys');
  if (cachedSys) return cachedSys;
  const dbMap: Record<string, string> = {};
  if (env.DB) {
    try {
      const res = await env.DB.prepare(
        "SELECT key, value FROM site_settings WHERE key IN ('github_token','github_repo','github_branch','release_cache_ttl','hide_source_zip','hide_sha256')"
      ).all<{ key: string; value: string }>();
      for (const r of (res.results || [])) dbMap[r.key] = String(r.value ?? '');
    } catch (_) {}
  }
  const dbTok = (dbMap.github_token || '').trim();
  const envTok = (env.GITHUB_TOKEN || '').trim();
  const token = dbTok || envTok;
  const tokenSource: 'db' | 'secret' | 'none' = dbTok ? 'db' : (envTok ? 'secret' : 'none');
  const repo = (dbMap.github_repo || PUBLIC_MIRROR_REPO).trim();
  const branch = (dbMap.github_branch || env.GITHUB_BRANCH || 'main').trim();
  const ttlRaw = Number(dbMap.release_cache_ttl);
  const cacheTtl = Number.isFinite(ttlRaw) && ttlRaw >= 0 && ttlRaw <= 3600 ? Math.floor(ttlRaw) : 60;
  const hideSourceZip = dbMap.hide_source_zip !== '0';
  const hideSha256 = dbMap.hide_sha256 !== '0';
  const out = { token, tokenSource, tokenMask: maskToken(token), repo, branch, cacheTtl, hideSourceZip, hideSha256 };
  d1CacheSet('sys', out);
  return out;
}

function ghHeadersWithToken(token: string, accept = 'application/vnd.github+json'): Record<string, string> {
  const headers: Record<string, string> = {
    'User-Agent': USER_AGENT,
    'Accept': accept,
    'X-GitHub-Api-Version': '2022-11-28',
  };
  const tok = (token || '').trim();
  if (tok) headers['Authorization'] = `Bearer ${tok}`;
  return headers;
}


async function serveRelayWorkerScript(
  env: Env,
  repoFilePath: string,
): Promise<Response> {
  const sys = await readSystemConfig(env);
  if (!sys.token || !sys.repo) {
    return textResponse('GitHub API token not configured on site worker', 503, 0);
  }
  try {
    const ghUrl = `https://api.github.com/repos/${sys.repo}/contents/${repoFilePath}?ref=${encodeURIComponent(sys.branch || 'main')}`;
    const ghRes = await fetch(ghUrl, {
      headers: ghHeadersWithToken(sys.token, 'application/vnd.github.raw+json'),
      cf: { cacheTtl: 60, cacheEverything: true } as any,
    });
    if (!ghRes.ok) {
      return textResponse(`GitHub relay fetch failed (HTTP ${ghRes.status})`, 502, 0);
    }
    const body = await ghRes.text();
    if (!body.includes('export default') || !body.includes('ALLOWED_HOSTS')) {
      return textResponse('Invalid relay worker source from repository', 502, 0);
    }
    const bytes = UTF8_ENC.encode(body);
    return new Response(bytes, {
      status: 200,
      headers: {
        'Content-Type': 'application/javascript; charset=utf-8',
        'Content-Length': String(bytes.byteLength),
        'Cache-Control': 'public, max-age=60, no-transform',
        'Access-Control-Allow-Origin': '*',
        'X-Content-Type-Options': 'nosniff',
        'X-Relay-Source': 'github-api',
      },
    });
  } catch (_) {
    return textResponse('Could not load relay worker script from GitHub', 502, 0);
  }
}


async function serveTowixExitsDirectory(env: Env, url: URL): Promise<Response> {
  const sys = await readSystemConfig(env);
  const ccFilter = (url.searchParams.get('cc') || '').trim().toLowerCase();
  const sources: Array<{ name: string; fetchFn: () => Promise<Response> }> = [];

  if (sys.token && sys.repo) {
    const ghUrl = `https://api.github.com/repos/${sys.repo}/contents/mirror/tor-exits-cities.json?ref=${encodeURIComponent(sys.branch || 'main')}`;
    sources.push({
      name: 'main-repo',
      fetchFn: () => fetch(ghUrl, {
        headers: ghHeadersWithToken(sys.token, 'application/vnd.github.raw+json'),
        cf: { cacheTtl: 300, cacheEverything: true } as any,
      }),
    });
  }

  // OryvexVirtualVP public mirror fallbacks
  sources.push({
    name: 'mirror-github',
    fetchFn: () => fetch('https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/tor-exits-cities.json', {
      headers: { 'User-Agent': USER_AGENT, 'Accept': 'application/json' },
      cf: { cacheTtl: 300, cacheEverything: true } as any,
    }),
  });
  sources.push({
    name: 'mirror-jsdelivr',
    fetchFn: () => fetch('https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json', {
      headers: { 'User-Agent': USER_AGENT, 'Accept': 'application/json' },
      cf: { cacheTtl: 300, cacheEverything: true } as any,
    }),
  });

  for (const src of sources) {
    try {
      const res = await src.fetchFn();
      if (!res.ok) continue;
      const text = await res.text();
      const parsed = JSON.parse(text);
      if (!parsed || !Array.isArray(parsed.countries) || parsed.countries.length === 0) continue;

      if (ccFilter) {
        const match = parsed.countries.find((c: any) => String(c.cc || '').toLowerCase() === ccFilter);
        if (!match) {
          return jsonResponse({ ok: false, error: `Country '${ccFilter}' not found` }, 404, 60, {
            'X-Exits-Source': src.name,
          });
        }
        return jsonResponse(
          {
            ok: true,
            updated: parsed.updated || 0,
            updated_iso: parsed.updated_iso || '',
            source: parsed.source || 'oryvex-directory',
            country: match,
          },
          200,
          300,
          { 'X-Exits-Source': src.name },
        );
      }

      const bytes = UTF8_ENC.encode(text);
      return new Response(bytes, {
        status: 200,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Content-Length': String(bytes.byteLength),
          'Cache-Control': 'public, max-age=300, no-transform',
          'Access-Control-Allow-Origin': '*',
          'X-Content-Type-Options': 'nosniff',
          'X-Exits-Source': src.name,
        },
      });
    } catch (_) {
      continue;
    }
  }

  return jsonResponse({ ok: false, error: 'Towix exits directory temporarily unavailable' }, 503, 0);
}

function siteOrigin(env: Env): string { return `https://${(env.SITE_DOMAIN || 'oryvex.top').trim()}`; }

const UTF8_ENC = new TextEncoder();

function jsonResponse(data: unknown, status = 200, maxAge = 60, extraHeaders: Record<string, string> = {}): Response {
  const bytes = UTF8_ENC.encode(JSON.stringify(data));
  return new Response(bytes, {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Length': String(bytes.byteLength),
      'Cache-Control': maxAge > 0 ? `public, max-age=${maxAge}, no-transform` : 'no-store, no-transform',
      'Access-Control-Allow-Origin': '*',
      'X-Content-Type-Options': 'nosniff',
      ...extraHeaders,
    },
  });
}

function textResponse(body: string, status = 200, maxAge = 20): Response {
  const bytes = UTF8_ENC.encode(body);
  return new Response(bytes, {
    status,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Content-Length': String(bytes.byteLength),
      'Cache-Control': maxAge > 0 ? `public, max-age=${maxAge}, no-transform` : 'no-store, no-transform',
      'Access-Control-Allow-Origin': '*',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}

export function isPublicDownloadAsset(name: string, sys?: Partial<SystemConfig>): boolean {
  const lower = (name || '').toLowerCase();
  if (!lower) return false;
  if ((sys?.hideSourceZip ?? true) && lower.includes('source')) return false;
  if ((sys?.hideSha256 ?? true) && (lower.endsWith('.sha256') || lower.includes('sha256sums'))) return false;
  return lower.endsWith('.exe') || lower.endsWith('.apk') || lower.endsWith('.zip') || lower.endsWith('.msi') || lower.endsWith('.sha256');
}

// --- Web Crypto HMAC-SHA256 Admin Auth ---
async function hmacSign(secret: string, payload: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', key, enc.encode(payload));
  return Array.from(new Uint8Array(sig)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

function timingSafeEqual(a: string, b: string): boolean {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

function parseCookies(req: Request): Record<string, string> {
  const out: Record<string, string> = {};
  const raw = req.headers.get('Cookie') || '';
  for (const part of raw.split(';')) {
    const idx = part.indexOf('=');
    if (idx > 0) out[part.slice(0, idx).trim()] = decodeURIComponent(part.slice(idx + 1).trim());
  }
  return out;
}

async function createSessionToken(env: Env): Promise<string> {
  const secret = env.SESSION_SECRET || env.ADMIN_PASSWORD || '';
  const exp = Math.floor(Date.now() / 1000) + SESSION_TTL_SEC;
  const payload = `admin.${exp}`;
  const sig = await hmacSign(secret, payload);
  return `${payload}.${sig}`;
}

async function isAuthenticated(req: Request, env: Env): Promise<boolean> {
  if (!env.ADMIN_PASSWORD) return false;
  const secret = env.SESSION_SECRET || env.ADMIN_PASSWORD;
  const cookies = parseCookies(req);
  const token = cookies[SESSION_COOKIE] || '';
  const parts = token.split('.');
  if (parts.length !== 3 || parts[0] !== 'admin') return false;
  const exp = Number(parts[1]);
  if (!Number.isFinite(exp) || exp < Math.floor(Date.now() / 1000)) return false;
  const expected = await hmacSign(secret, `${parts[0]}.${parts[1]}`);
  return timingSafeEqual(parts[2], expected);
}

// --- D1 Readers (Single Source of Truth for Site + App!) ---
function parseChangelogLines(raw: string): ChangelogItem[] {
  const items: ChangelogItem[] = [];
  for (const lineRaw of (raw || '').split(/\r?\n/)) {
    const line = lineRaw.trim();
    if (!line || line.startsWith('#')) continue;
    const m = line.match(/^([+*\-])\s+(.*)$/);
    if (m) items.push({ prefix: m[1] as '+' | '*' | '-', text: m[2].trim() });
    else items.push({ prefix: '*', text: line.replace(/^•\s*/, '') });
  }
  return items;
}

async function readSiteConfig(env: Env) {
  const cachedCfg = d1CacheGet<any>('site_cfg');
  if (cachedCfg) return cachedCfg;
  const settings: Record<string, string> = {};
  let notices: NoticeItem[] = [];
  let faqs: FaqItem[] = [];
  let dbReady = false;
  if (env.DB) {
    try {
      const sRes = await env.DB.prepare('SELECT key, value FROM site_settings').all<{ key: string; value: string }>();
      for (const row of (sRes.results || [])) {
        if (row.key === 'github_token' || row.key.startsWith('secret_')) continue;
        settings[row.key] = sanitizeLegacyText(row.value);
      }
      const nRes = await env.DB.prepare('SELECT id, type, title, body, enabled, created_at FROM custom_notices WHERE enabled = 1 ORDER BY id DESC').all<any>();
      notices = (nRes.results || []).map((n) => ({ id: `db:${n.id}`, dbId: n.id, type: n.type as NoticeType, title: n.title, body: n.body }));
      const fRes = await env.DB.prepare('SELECT id, question, answer, sort_order FROM faqs WHERE enabled = 1 ORDER BY sort_order ASC, id ASC').all<FaqItem>();
      faqs = (fRes.results || []).map((f: any) => ({ ...f, answer: sanitizeLegacyText(String(f.answer || '')) }));
      dbReady = true;
    } catch (_) {}
  }
  return { ok: true, dbReady, settings, notices, faqs };
}

async function readChangelogs(env: Env): Promise<ChangelogEntry[]> {
  const cached = d1CacheGet<ChangelogEntry[]>('changelogs');
  if (cached) return cached;
  if (!env.DB) return [];
  try {
    const res = await env.DB.prepare('SELECT id, version, release_date, title, items_text FROM changelogs WHERE enabled = 1 ORDER BY sort_order ASC, id DESC').all<any>();
    return (res.results || []).map((r) => ({
      version: String(r.version || '').replace(/^v/i, ''),
      date: String(r.release_date || ''),
      title: String(r.title || `Release ${r.version}`),
      items: parseChangelogLines(String(r.items_text || '')),
    }));
  } catch (_) {
    return [];
  }
}

async function readBypassServices(env: Env, route: string): Promise<BypassService[]> {
  const key = 'bypass:' + route;
  const cached = d1CacheGet<BypassService[]>(key);
  if (cached) return cached;
  if (env.DB) {
    try {
      const res = await env.DB.prepare(
        'SELECT id, route, name, description, sort_order, enabled FROM bypass_services WHERE route = ? AND enabled = 1 ORDER BY sort_order ASC, id ASC'
      ).bind(route).all<BypassService>();
      const rows = (res.results || []) as BypassService[];
      if (rows.length > 0) {
        d1CacheSet(key, rows);
        return rows;
      }
    } catch (_) {}
  }
  return DEFAULT_BYPASS_FALLBACK.map((s) => ({ ...s, route }));
}

async function logAudit(env: Env, action: string, detail: string): Promise<void> {
  d1CacheClear();
  if (!env.DB) return;
  try {
    await env.DB.prepare('INSERT INTO audit_logs (action, detail) VALUES (?, ?)').bind(action, detail || '').run();
  } catch (_) {}
}

// --- Private GitHub Releases Proxy (ONLY for release binaries & tag metadata) ---
async function fetchLatestRelease(env: Env, sysOpt?: SystemConfig, bypassCache = false): Promise<any | null> {
  const sys = sysOpt || await readSystemConfig(env);
  const cfOpts = bypassCache
    ? { cacheTtl: 0, cacheEverything: false }
    : { cacheTtlByStatus: { '200-299': sys.cacheTtl, '400-599': 0 }, cacheEverything: true };
  const headers = ghHeadersWithToken(sys.token);
  const latestUrl = `https://api.github.com/repos/${sys.repo}/releases/latest`;
  const res = await fetch(latestUrl, { headers, cf: cfOpts as any });
  if (res.ok) {
    const latestData = (await res.json()) as any;
    if (latestData && Array.isArray(latestData.assets) && latestData.assets.some((a: any) => isPublicDownloadAsset(a.name, sys))) {
      return latestData;
    }
  }

  const listUrl = `https://api.github.com/repos/${sys.repo}/releases?per_page=15`;
  const listRes = await fetch(listUrl, { headers, cf: cfOpts as any });
  if (!listRes.ok) return null;
  const list = (await listRes.json()) as any[];
  if (!Array.isArray(list) || !list.length) return null;
  return list.find((r) => !r.draft && Array.isArray(r.assets) && r.assets.some((a: any) => isPublicDownloadAsset(a.name, sys))) || list.find((r) => !r.draft && Array.isArray(r.assets) && r.assets.length > 0) || list.find((r) => !r.draft) || list[0];
}

async function fetchOlderReleases(
  env: Env,
  latestTag: string,
  sysOpt?: SystemConfig,
  bypassCache = false
): Promise<any[]> {
  const sys = sysOpt || await readSystemConfig(env);
  const cfOpts = bypassCache
    ? { cacheTtl: 0, cacheEverything: false }
    : { cacheTtlByStatus: { '200-299': sys.cacheTtl, '400-599': 0 }, cacheEverything: true };
  const headers = ghHeadersWithToken(sys.token);
  const listUrl = `https://api.github.com/repos/${sys.repo}/releases?per_page=15`;
  const listRes = await fetch(listUrl, { headers, cf: cfOpts as any });
  if (!listRes.ok) return [];
  const list = (await listRes.json()) as any[];
  if (!Array.isArray(list)) return [];
  const latestNorm = String(latestTag || '').trim();
  const prev = list
    .filter((r) => r && !r.draft && String(r.tag_name || '').trim() !== latestNorm)
    .filter((r) => Array.isArray(r.assets) && r.assets.some((a: any) => isPublicDownloadAsset(a.name, sys)))
    .slice(0, 5);
  return prev.map((r) => buildReleasePayload(env, r, sys)).filter((r) => r.ok && r.assets.length > 0);
}


// --- Oryvex Anti-Abuse & Download Security Shield (v1) ---
const _rlBuckets = new Map<string, number[]>();
const _dlSignedUrlCache = new Map<string, { url: string; contentType: string; contentLength: string; ts: number }>();
const DL_SIGNED_URL_TTL_MS = 50_000;
const DL_TOKEN_TTL_SEC = 45 * 60;

const _BOT_UA_RE = /(?:bot|crawl|spider|slurp|scrapy|curl\/|wget\/|python-requests|python-urllib|httpx|aiohttp|go-http-client|okhttp|axios|node-fetch|undici|postman|insomnia|headlesschrome|phantomjs|selenium|playwright|puppeteer|telegrambot|whatsapp|discordbot|facebookexternalhit|twitterbot|slackbot|linkedinbot|bytespider|ahrefs|semrush|mj12bot|dotbot|petalbot|gptbot|claudebot|ccbot|bingpreview|applebot|yandex|baiduspider|duckduckbot|sogou|exabot|ia_archiver|archive\.org|linkchecker|uptimerobot|pingdom|statuscake|betterstack|check_http|libwww-perl|lwp-trivial)/i;

function getClientIp(request: Request): string {
  return (
    request.headers.get('CF-Connecting-IP') ||
    (request.headers.get('X-Forwarded-For') || '').split(',')[0].trim() ||
    'unknown'
  );
}

function checkRateLimit(bucketKey: string, maxHits: number, windowMs: number): { ok: boolean; retryAfter: number } {
  const now = Date.now();
  if (_rlBuckets.size > 4000) {
    // Prune stale buckets to bound isolate memory
    for (const [k, arr] of _rlBuckets) {
      if (!arr.length || now - arr[arr.length - 1] > 900_000) _rlBuckets.delete(k);
    }
  }
  const cutoff = now - windowMs;
  const prev = _rlBuckets.get(bucketKey) || [];
  const recent = prev.filter((t) => t > cutoff);
  if (recent.length >= maxHits) {
    const oldest = recent[0] || now;
    const retryAfter = Math.max(1, Math.ceil((oldest + windowMs - now) / 1000));
    _rlBuckets.set(bucketKey, recent);
    return { ok: false, retryAfter };
  }
  recent.push(now);
  _rlBuckets.set(bucketKey, recent);
  return { ok: true, retryAfter: 0 };
}

function isBlockedDownloadBot(request: Request): boolean {
  const ua = (request.headers.get('User-Agent') || '').trim();
  if (!ua || ua.length < 8) return true;
  if (ua.startsWith('OryvexVPN')) return false;
  return _BOT_UA_RE.test(ua);
}

async function computeDownloadHmac(secret: string, payload: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );
  const sig = await crypto.subtle.sign('HMAC', key, enc.encode(payload));
  return Array.from(new Uint8Array(sig))
    .slice(0, 10)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function getDownloadSigningSecret(env: Env): string {
  return (env.ADMIN_PASSWORD || env.GITHUB_TOKEN || 'oryvex-dl-guard-v1').trim();
}

async function signDownloadToken(env: Env, assetKey: string): Promise<string> {
  const exp = Math.floor(Date.now() / 1000) + DL_TOKEN_TTL_SEC;
  const sig = await computeDownloadHmac(getDownloadSigningSecret(env), `${assetKey}:${exp}`);
  return `${exp}.${sig}`;
}

async function verifyDownloadToken(env: Env, assetKey: string, token: string | null): Promise<boolean> {
  if (!token) return false;
  const dot = token.indexOf('.');
  if (dot <= 0) return false;
  const exp = Number(token.slice(0, dot));
  const sig = token.slice(dot + 1);
  if (!Number.isFinite(exp) || exp < Math.floor(Date.now() / 1000)) return false;
  const expected = await computeDownloadHmac(getDownloadSigningSecret(env), `${assetKey}:${exp}`);
  return sig.length === expected.length && sig === expected;
}

function isSameOriginDownloadRequest(request: Request, env: Env): boolean {
  const originHost = new URL(siteOrigin(env)).hostname.toLowerCase();
  const ref = request.headers.get('Referer') || '';
  if (ref) {
    try {
      const refHost = new URL(ref).hostname.toLowerCase();
      if (refHost === originHost || refHost === `www.${originHost}` || refHost.endsWith(`.${originHost}`)) {
        return true;
      }
      return false; // External hotlink Referer -> reject!
    } catch (_) {
      return false;
    }
  }
  const fetchSite = (request.headers.get('Sec-Fetch-Site') || '').toLowerCase();
  return fetchSite === 'same-origin' || fetchSite === 'same-site';
}

async function signReleaseAssets(env: Env, payload: any): Promise<any> {
  if (!payload || !Array.isArray(payload.assets)) return payload;
  const origin = siteOrigin(env);
  const signedAssets = await Promise.all(
    payload.assets.map(async (a: any) => {
      const dt = await signDownloadToken(env, String(a.id));
      const directUrl = directMirrorDownloadUrl(payload.tag || payload.tag_name || '', a.name, a.browser_download_url);
      return { ...a, downloadUrl: directUrl, browser_download_url: directUrl };
    })
  );
  return { ...payload, assets: signedAssets };
}

async function guardDownloadRequest(request: Request, env: Env, assetKey: string): Promise<Response | null> {
  const url = new URL(request.url);
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return jsonResponse({ error: 'Method not allowed.' }, 405, 0);
  }
  if (isBlockedDownloadBot(request)) {
    return new Response(JSON.stringify({ error: 'Automated download clients and crawlers are blocked.' }), {
      status: 403,
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Robots-Tag': 'noindex, nofollow, noarchive',
      },
    });
  }

  // Verify signed token OR genuine same-origin browser navigation
  const dt = url.searchParams.get('dt');
  const tokenValid = await verifyDownloadToken(env, assetKey, dt);
  const sameOrigin = isSameOriginDownloadRequest(request, env);
  const ua = request.headers.get('User-Agent') || '';
  const isOfficialApp = ua.startsWith('OryvexVPN');

  if (!tokenValid && !sameOrigin && !isOfficialApp) {
    const accept = request.headers.get('Accept') || '';
    const mode = (request.headers.get('Sec-Fetch-Mode') || '').toLowerCase();
    if (mode === 'navigate' || accept.includes('text/html')) {
      return Response.redirect(`${siteOrigin(env)}/downloads`, 302);
    }
    return new Response(JSON.stringify({ error: 'Direct hotlinking is disabled. Download from https://oryvex.top/downloads' }), {
      status: 403,
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
        'X-Robots-Tag': 'noindex, nofollow, noarchive',
      },
    });
  }

  // Per-IP sliding-window rate limiting (separate buckets for fresh downloads vs Range chunks)
  const ip = getClientIp(request);
  const hasRange = Boolean(request.headers.get('Range'));
  const rl = hasRange
    ? checkRateLimit(`dl_range:${ip}`, 40, 5 * 60_000)
    : checkRateLimit(`dl_fresh:${ip}`, 3, 10 * 60_000);
  if (!rl.ok) {
    return new Response(
      JSON.stringify({
        error: 'Download rate limit exceeded. Please wait a few minutes before downloading again.',
        retryAfterSeconds: rl.retryAfter,
      }),
      {
        status: 429,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Retry-After': String(rl.retryAfter),
          'Cache-Control': 'no-store',
          'X-Robots-Tag': 'noindex, nofollow, noarchive',
        },
      }
    );
  }
  return null;
}



const PUBLIC_MIRROR_REPO = 'TernuxPJ/OryvexVirtualVP';
function directMirrorDownloadUrl(tag: string, filename: string, rawUrl?: string): string {
  if (rawUrl && rawUrl.includes('github.com/TernuxPJ/OryvexVirtualVP/releases/download/')) return rawUrl;
  const cleanTag = String(tag || '').trim();
  if (cleanTag) {
    return `https://github.com/${PUBLIC_MIRROR_REPO}/releases/download/${encodeURIComponent(cleanTag)}/${encodeURIComponent(filename)}`;
  }
  return `https://github.com/${PUBLIC_MIRROR_REPO}/releases/latest/download/${encodeURIComponent(filename)}`;
}

function buildReleasePayload(env: Env, data: any | null, sys?: SystemConfig) {
  const origin = siteOrigin(env);
  if (!data) {
    return { ok: false, tag: '', tag_name: '', name: '', publishedAt: '', published_at: '', html_url: `${origin}/downloads`, assets: [] };
  }
  const assets: (ReleaseAsset & { browser_download_url: string })[] = (Array.isArray(data.assets) ? data.assets : [])
    .filter((a: any) => isPublicDownloadAsset(a.name, sys))
    .map((a: any) => {
      const directUrl = directMirrorDownloadUrl(data.tag_name, a.name, a.browser_download_url);
      return {
        id: a.id,
        name: a.name,
        size: a.size,
        contentType: a.content_type,
        downloadUrl: directUrl,
        browser_download_url: directUrl,
      };
    });
  return {
    ok: true,
    tag: data.tag_name,
    tag_name: data.tag_name,
    name: data.name || data.tag_name,
    body: '',
    publishedAt: (data.published_at || '').slice(0, 10),
    published_at: data.published_at || '',
    html_url: `${origin}/downloads`,
    assets,
  };
}

async function streamPrivateAsset(env: Env, assetId: string, filename: string, request?: Request): Promise<Response> {
  const sys = await readSystemConfig(env);
  if (!isPublicDownloadAsset(filename, sys)) return jsonResponse({ error: 'Forbidden' }, 403, 0);

  const safeName = (filename || `oryvex-asset-${assetId}`).replace(/[^a-zA-Z0-9._-]/g, '_');
  const rangeHeader = request?.headers.get('Range') || '';
  const isHead = request?.method === 'HEAD';

  // Anti-IDM / Anti-Range-Amplification: cache GitHub's signed redirect URL for 50s
  // so multi-threaded downloaders only increment GitHub's download counter ONCE.
  const cacheKey = `${sys.repo}:${assetId}`;
  const cached = _dlSignedUrlCache.get(cacheKey);
  let signedUrl = cached && (Date.now() - cached.ts) < DL_SIGNED_URL_TTL_MS ? cached.url : '';
  let upstream: Response | null = null;

  if (!signedUrl) {
    const apiUrl = `https://api.github.com/repos/${sys.repo}/releases/assets/${encodeURIComponent(assetId)}`;
    const first = await fetch(apiUrl, { headers: ghHeadersWithToken(sys.token, 'application/octet-stream'), redirect: 'manual' });
    if ([301, 302, 303, 307, 308].includes(first.status)) {
      const loc = first.headers.get('Location');
      if (!loc) return jsonResponse({ error: 'Missing signed asset URL.' }, 502, 0);
      signedUrl = loc;
      _dlSignedUrlCache.set(cacheKey, {
        url: signedUrl,
        contentType: first.headers.get('Content-Type') || '',
        contentLength: first.headers.get('Content-Length') || '',
        ts: Date.now(),
      });
    } else if (!first.ok) {
      return jsonResponse({ error: `Failed to fetch asset (HTTP ${first.status}).` }, first.status, 0);
    } else {
      upstream = first;
    }
  }

  if (!upstream) {
    const fetchHeaders: Record<string, string> = { 'User-Agent': USER_AGENT };
    if (rangeHeader) fetchHeaders['Range'] = rangeHeader;
    upstream = await fetch(signedUrl, { method: isHead ? 'HEAD' : 'GET', headers: fetchHeaders });
    if (!upstream.ok && upstream.status !== 206) {
      // Signed URL expired early — clear cache and retry once
      _dlSignedUrlCache.delete(cacheKey);
      const apiUrl = `https://api.github.com/repos/${sys.repo}/releases/assets/${encodeURIComponent(assetId)}`;
      const retryFirst = await fetch(apiUrl, { headers: ghHeadersWithToken(sys.token, 'application/octet-stream'), redirect: 'manual' });
      const loc = retryFirst.headers.get('Location');
      if ([301, 302, 303, 307, 308].includes(retryFirst.status) && loc) {
        _dlSignedUrlCache.set(cacheKey, { url: loc, contentType: '', contentLength: '', ts: Date.now() });
        upstream = await fetch(loc, { method: isHead ? 'HEAD' : 'GET', headers: fetchHeaders });
      } else {
        upstream = retryFirst;
      }
    }
  }

  if (!upstream.ok && upstream.status !== 206) {
    return jsonResponse({ error: `Failed to fetch asset (HTTP ${upstream.status}).` }, upstream.status, 0);
  }

  const lower = safeName.toLowerCase();
  const contentType = lower.endsWith('.apk')
    ? 'application/vnd.android.package-archive'
    : (upstream.headers.get('Content-Type') || 'application/octet-stream');

  const outHeaders = new Headers();
  outHeaders.set('Content-Type', contentType);
  if (upstream.headers.get('Content-Length')) outHeaders.set('Content-Length', upstream.headers.get('Content-Length')!);
  if (upstream.headers.get('Content-Range')) outHeaders.set('Content-Range', upstream.headers.get('Content-Range')!);
  outHeaders.set('Accept-Ranges', 'bytes');
  outHeaders.set('Content-Disposition', `attachment; filename="${safeName}"`);
  outHeaders.set('Cache-Control', 'private, max-age=120');
  outHeaders.set('X-Content-Type-Options', 'nosniff');
  outHeaders.set('X-Robots-Tag', 'noindex, nofollow, noarchive');
  return new Response(isHead ? null : upstream.body, { status: upstream.status === 206 ? 206 : 200, headers: outHeaders });
}

function matchShortcutAsset(assets: any[], target: string): any | null {
  const list = (Array.isArray(assets) ? assets : []).filter((a: any) => isPublicDownloadAsset(a.name));
  const find = (fn: (n: string) => boolean) => list.find((a: any) => fn((a.name || '').toLowerCase()));
  switch (target) {
    case 'windows-installer': return find((n) => !n.includes('lite') && (n.endsWith('.exe') || n.includes('setup')));
    case 'windows-lite-installer': return find((n) => n.includes('lite') && n.includes('x64') && (n.endsWith('.exe') || n.includes('setup')));
    case 'windows-lite-x86-installer': return find((n) => n.includes('lite') && n.includes('x86') && (n.endsWith('.exe') || n.includes('setup')));
    case 'windows-lite': return find((n) => n.includes('lite') && n.includes('x64') && n.endsWith('.zip'));
    case 'windows-lite-x86': return find((n) => n.includes('lite') && n.includes('x86') && n.endsWith('.zip'));
    case 'windows-portable': return find((n) => !n.includes('lite') && n.includes('win') && n.endsWith('.zip'));
    case 'android-lite': return find((n) => n.includes('lite') && n.includes('arm64') && n.endsWith('.apk')) || find((n) => n.includes('lite') && n.endsWith('.apk'));
    case 'android-lite-armv7': return find((n) => n.includes('lite') && (n.includes('armeabi') || n.includes('armv7')) && n.endsWith('.apk'));
    case 'android-arm64': return find((n) => !n.includes('lite') && n.includes('arm64') && n.endsWith('.apk'));
    case 'android-armv7': return find((n) => !n.includes('lite') && (n.includes('armeabi') || n.includes('armv7')) && n.endsWith('.apk'));
    case 'android-universal': return find((n) => !n.includes('lite') && (n.includes('universal') || (!n.includes('arm64') && !n.includes('armeabi') && !n.includes('armv7'))) && n.endsWith('.apk'));
    default: return null;
  }
}


// --- Live Request IP Traffic Monitor & IP Blocker (Batched Isolate Aggregator -> 99.5% Fewer D1 Writes) ---
let _blockedCache: Set<string> | null = null;
let _blockedCacheExp = 0;

interface PendingTrafficHit {
  hits: number;
  country: string;
  asn: string;
  org: string;
  colo: string;
  last_path: string;
  last_ua: string;
  first_seen: number;
  last_seen: number;
}
const _pendingTraffic = new Map<string, PendingTrafficHit>();
let _lastTrafficFlush = 0;
let _trafficFlushing = false;
const TRAFFIC_FLUSH_INTERVAL_MS = 120_000;
const TRAFFIC_MAX_BATCH = 40;

async function ensureTrafficTables(_env: Env): Promise<void> {
  // Tables & indexes are provisioned via D1 migration (zero cold-start DDL overhead)
}

async function isIpBlocked(env: Env, ip: string): Promise<boolean> {
  if (!ip || !env.DB) return false;
  const norm = ip.trim().toLowerCase();
  const now = Date.now();
  if (_blockedCache && now < _blockedCacheExp) {
    return _blockedCache.has(norm);
  }
  try {
    const res = await env.DB.prepare('SELECT ip FROM blocked_ips').all<{ ip: string }>();
    _blockedCache = new Set((res.results || []).map((r) => String(r.ip || '').trim().toLowerCase()));
    _blockedCacheExp = now + 30_000;
    return _blockedCache.has(norm);
  } catch (e) {
    console.error('[d1:blocked_ips]', e);
    return false;
  }
}

function shouldTrackTrafficPath(path: string, isAdminHost: boolean): boolean {
  if (isAdminHost) return false;
  if (path.startsWith('/admin') || path.startsWith('/api/admin/')) return false;
  if (path.startsWith('/assets/') || path.startsWith('/fonts/')) return false;
  if (/\.(?:css|js|svg|png|jpg|jpeg|webp|ico|woff2?|ttf|map)$/i.test(path)) return false;
  return true;
}

async function flushTrafficBatch(env: Env): Promise<void> {
  if (!env.DB || _trafficFlushing || _pendingTraffic.size === 0) return;
  _trafficFlushing = true;
  _lastTrafficFlush = Date.now();
  try {
    const entries = Array.from(_pendingTraffic.entries()).slice(0, TRAFFIC_MAX_BATCH);
    for (const [ip] of entries) _pendingTraffic.delete(ip);
    const stmts = entries.map(([ip, v]) =>
      env.DB!.prepare(
        `INSERT INTO traffic_ip_stats (ip, hits, country, asn, org, colo, last_path, last_ua, first_seen, last_seen)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(ip) DO UPDATE SET
           hits = hits + excluded.hits,
           country = COALESCE(NULLIF(excluded.country, ''), traffic_ip_stats.country),
           asn = COALESCE(NULLIF(excluded.asn, ''), traffic_ip_stats.asn),
           org = COALESCE(NULLIF(excluded.org, ''), traffic_ip_stats.org),
           colo = COALESCE(NULLIF(excluded.colo, ''), traffic_ip_stats.colo),
           last_path = excluded.last_path,
           last_ua = excluded.last_ua,
           last_seen = excluded.last_seen`
      ).bind(ip, v.hits, v.country, v.asn, v.org, v.colo, v.last_path, v.last_ua, v.first_seen, v.last_seen)
    );
    // Auto-prune rows older than 7 days to keep traffic_ip_stats bounded
    stmts.push(env.DB.prepare('DELETE FROM traffic_ip_stats WHERE last_seen < unixepoch() - 604800'));
    await env.DB.batch(stmts);
  } catch (e) {
    console.error('[d1:traffic_flush]', e);
  } finally {
    _trafficFlushing = false;
  }
}

async function recordTrafficHit(request: Request, env: Env, path: string): Promise<void> {
  if (!env.DB) return;
  const ip = (request.headers.get('CF-Connecting-IP') || '').trim().toLowerCase();
  if (!ip) return;
  const cf: any = (request as any).cf || {};
  const country = String(cf.country || '').slice(0, 8);
  const asn = cf.asn ? `AS${cf.asn}` : '';
  const org = String(cf.asOrganization || '').slice(0, 80);
  const colo = String(cf.colo || '').slice(0, 12);
  const ua = String(request.headers.get('User-Agent') || '').slice(0, 140);
  const cleanPath = String(path || '/').slice(0, 140);
  const nowSec = Math.floor(Date.now() / 1000);

  const cur = _pendingTraffic.get(ip);
  if (cur) {
    cur.hits += 1;
    if (country) cur.country = country;
    if (asn) cur.asn = asn;
    if (org) cur.org = org;
    if (colo) cur.colo = colo;
    cur.last_path = cleanPath;
    cur.last_ua = ua;
    cur.last_seen = nowSec;
  } else if (_pendingTraffic.size < 250) {
    _pendingTraffic.set(ip, { hits: 1, country, asn, org, colo, last_path: cleanPath, last_ua: ua, first_seen: nowSec, last_seen: nowSec });
  }

  const nowMs = Date.now();
  if (nowMs - _lastTrafficFlush >= TRAFFIC_FLUSH_INTERVAL_MS || _pendingTraffic.size >= TRAFFIC_MAX_BATCH) {
    await flushTrafficBatch(env);
  }
}


async function publishStaticSnapshots(env: Env): Promise<{ published: number; r2Bound: boolean }> {
  if (!env.SNAPSHOTS) return { published: 0, r2Bound: false };
  let published = 0;
  try {
    const cfg = await readSiteConfig(env);
    const putTxt = async (key: string, body: string) => {
      await env.SNAPSHOTS!.put(key, body, { httpMetadata: { contentType: 'text/plain; charset=utf-8', cacheControl: 'public, max-age=300' } });
      published++;
    };
    for (const nType of ['info', 'success', 'warn', 'error']) {
      const matching = (cfg.notices || []).filter((n: any) => n.type === nType);
      const body = matching.length ? matching.map((n: any, i: number) => `${i + 1}.\n${String(n.title || '').replace(/:/g, ' -')} : ${n.body || ''}`.trim()).join('\n\n') + '\n' : '';
      await putTxt(`notice/${nType}.txt`, body);
    }
    const active = cfg.settings.maintenance_enabled === '1';
    const mTitle = cfg.settings.maintenance_title || 'Scheduled Maintenance';
    const mMsg = cfg.settings.maintenance_message || 'We are upgrading our infrastructure and will be back shortly.';
    await putTxt('maintenance/maintenance.txt', `status: ${active ? 'on' : 'off'}\n\n${mTitle.replace(/:+$/, '')}:\n${mMsg}\n`);
    const entries = await readChangelogs(env);
    const chgBody = entries.length ? entries.map((e: any) => `[v${e.version}]${e.date ? ' ' + e.date : ''}\n${(e.items || []).map((it: any) => `${it.prefix} ${it.text}`).join('\n')}`).join('\n\n') + '\n' : '';
    await putTxt('changelogs/changelog.txt', chgBody);
  } catch (e) {
    console.error('[r2:snapshots]', e);
  }
  return { published, r2Bound: true };
}

// --- Admin API Router (/api/admin/*) ---
async function handleAdminApi(request: Request, env: Env, path: string): Promise<Response> {
  if (path === '/api/admin/me') {
    const [authed, sys] = await Promise.all([isAuthenticated(request, env), readSystemConfig(env)]);
    return jsonResponse({
      authenticated: authed,
      passwordConfigured: Boolean(env.ADMIN_PASSWORD),
      dbConfigured: Boolean(env.DB),
      tokenConfigured: Boolean(sys.token),
      tokenSource: sys.tokenSource,
      repo: sys.repo,
    }, 200, 0);
  }

  if (path === '/api/admin/login' && request.method === 'POST') {
    const loginRl = checkRateLimit(`admin_login:${getClientIp(request)}`, 6, 15 * 60_000);
    if (!loginRl.ok) return jsonResponse({ ok: false, error: 'Too many login attempts. Please wait 15 minutes.' }, 429, 0, { 'Retry-After': String(loginRl.retryAfter) });
    if (!env.ADMIN_PASSWORD) return jsonResponse({ ok: false, error: 'ADMIN_PASSWORD secret is not set on this Worker.' }, 503, 0);
    let body: Record<string, any> = {};
    try { body = (await request.json()) as Record<string, any>; } catch (_) {}
    const pwd = typeof body.password === 'string' ? body.password : '';
    if (!timingSafeEqual(pwd, env.ADMIN_PASSWORD)) return jsonResponse({ ok: false, error: 'Invalid admin password.' }, 401, 0);
    const token = await createSessionToken(env);
    const secure = new URL(request.url).protocol === 'https:' ? '; Secure' : '';
    await logAudit(env, 'login', 'Admin session started');
    return jsonResponse({ ok: true }, 200, 0, {
      'Set-Cookie': `${SESSION_COOKIE}=${encodeURIComponent(token)}; Path=/; Max-Age=${SESSION_TTL_SEC}; HttpOnly; SameSite=Strict${secure}`,
    });
  }

  if (path === '/api/admin/logout' && request.method === 'POST') {
    return jsonResponse({ ok: true }, 200, 0, {
      'Set-Cookie': `${SESSION_COOKIE}=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict`,
    });
  }

    if (request.method !== 'GET' && request.method !== 'HEAD' && path !== '/api/admin/login') {
    const origin = (request.headers.get('Origin') || '').toLowerCase();
    const sfs = (request.headers.get('Sec-Fetch-Site') || '').toLowerCase();
    const adminOrigin = 'https://' + (env.ADMIN_DOMAIN || 'admin.oryvex.top').toLowerCase();
    if (origin && origin !== adminOrigin && sfs !== 'same-origin') {
      return jsonResponse({ ok: false, error: 'Forbidden origin' }, 403, 0);
    }
  }
  if (!(await isAuthenticated(request, env))) return jsonResponse({ ok: false, error: 'Unauthorized' }, 401, 0);
  if (!env.DB) return jsonResponse({ ok: false, error: 'D1 database binding (DB) is not configured.' }, 503, 0);

  if (path === '/api/admin/state' && request.method === 'GET') {
    const safeAll = async <T = any>(sql: string): Promise<{ results: T[] }> => {
      try {
        const r = await env.DB!.prepare(sql).all<T>();
        return { results: r.results || [] };
      } catch (_) {
        return { results: [] };
      }
    };
    const [sRes, nRes, cRes, bRes, fRes, aRes] = await Promise.all([
      safeAll<{ key: string; value: string }>('SELECT key, value FROM site_settings'),
      safeAll('SELECT id, type, title, body, enabled, created_at FROM custom_notices ORDER BY id DESC'),
      safeAll('SELECT id, version, release_date, title, items_text, sort_order, enabled FROM changelogs ORDER BY sort_order ASC, id DESC'),
      safeAll("SELECT id, route, name, description, sort_order, enabled FROM bypass_services WHERE LOWER(route) != 'tor' ORDER BY route ASC, sort_order ASC, id ASC"),
      safeAll('SELECT id, question, answer, sort_order, enabled FROM faqs ORDER BY sort_order ASC, id ASC'),
      safeAll('SELECT id, action, detail, created_at FROM audit_logs ORDER BY id DESC LIMIT 20'),
    ]);
    const settings: Record<string, string> = {};
    for (const r of (sRes.results || [])) {
      if (r.key === 'github_token' || r.key.startsWith('secret_')) continue;
      settings[r.key] = sanitizeLegacyText(r.value);
    }
    const sys = await readSystemConfig(env);
    return jsonResponse({
      ok: true,
      settings,
      system: {
        tokenConfigured: Boolean(sys.token),
        tokenSource: sys.tokenSource,
        tokenMask: sys.tokenMask,
        branch: sys.branch,
        cacheTtl: sys.cacheTtl,
        hideSourceZip: sys.hideSourceZip,
        hideSha256: sys.hideSha256,
      },
      notices: nRes.results || [],
      changelogs: cRes.results || [],
      bypassServices: bRes.results || [],
      faqs: fRes.results || [],
      logs: aRes.results || [],
    }, 200, 0);
  }

  if (path === '/api/admin/settings' && request.method === 'PUT') {
    const body = (await request.json()) as Record<string, any>;
    const entries = Object.entries(body.settings || {});
    const stmts = entries.map(([k, v]) =>
      env.DB!.prepare('INSERT INTO site_settings (key, value, updated_at) VALUES (?, ?, unixepoch()) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = unixepoch()')
        .bind(String(k).slice(0, 80), String(v ?? ''))
    );
    if (stmts.length) await env.DB.batch(stmts);
    await logAudit(env, 'update_settings', `Updated ${stmts.length} fields`);
    return jsonResponse({ ok: true, updated: stmts.length }, 200, 0);
  }

  // Notices CRUD
  if (path === '/api/admin/notices' && request.method === 'POST') {
    const body = (await request.json()) as Record<string, any>;
    const type = ['info', 'success', 'warn', 'error'].includes(body.type) ? body.type : 'info';
    const title = String(body.title || '').trim();
    const msg = String(body.body || '').trim();
    if (!title) return jsonResponse({ ok: false, error: 'Title is required.' }, 400, 0);
    await env.DB.prepare('INSERT INTO custom_notices (type, title, body, enabled) VALUES (?, ?, ?, 1)').bind(type, title, msg).run();
    await logAudit(env, 'create_notice', `[${type}] ${title}`);
    return jsonResponse({ ok: true }, 201, 0);
  }
  const noticeIdMatch = path.match(/^\/api\/admin\/notices\/(\d+)$/);
  if (noticeIdMatch && request.method === 'DELETE') {
    const id = Number(noticeIdMatch[1]);
    await env.DB.prepare('DELETE FROM custom_notices WHERE id = ?').bind(id).run();
    await logAudit(env, 'delete_notice', `Notice #${id}`);
    return jsonResponse({ ok: true }, 200, 0);
  }

  // Changelogs CRUD
  if (path === '/api/admin/changelogs' && request.method === 'POST') {
    const body = (await request.json()) as Record<string, any>;
    const version = String(body.version || '').trim().replace(/^v/i, '');
    const releaseDate = String(body.release_date || '').trim();
    const title = String(body.title || `Release ${version}`).trim();
    const itemsText = String(body.items_text || '').trim();
    if (!version || !itemsText) return jsonResponse({ ok: false, error: 'Version and changelog items are required.' }, 400, 0);
    await env.DB.prepare(
      'INSERT INTO changelogs (version, release_date, title, items_text, sort_order, enabled) VALUES (?, ?, ?, ?, 0, 1) ' +
      'ON CONFLICT(version) DO UPDATE SET release_date = excluded.release_date, title = excluded.title, items_text = excluded.items_text, enabled = 1'
    ).bind(version, releaseDate, title, itemsText).run();
    await logAudit(env, 'save_changelog', `v${version}`);
    return jsonResponse({ ok: true }, 201, 0);
  }
  const chgIdMatch = path.match(/^\/api\/admin\/changelogs\/(\d+)$/);
  if (chgIdMatch && request.method === 'DELETE') {
    const id = Number(chgIdMatch[1]);
    await env.DB.prepare('DELETE FROM changelogs WHERE id = ?').bind(id).run();
    await logAudit(env, 'delete_changelog', `Changelog #${id}`);
    return jsonResponse({ ok: true }, 200, 0);
  }

  // Bypass Services CRUD
  if (path === '/api/admin/bypass' && request.method === 'POST') {
    const body = (await request.json()) as Record<string, any>;
    const route = normalizeRoute(body.route) || 'Auto';
    const name = String(body.name || '').trim();
    const description = String(body.description || '').trim();
    if (!name) return jsonResponse({ ok: false, error: 'Service name is required.' }, 400, 0);
    await env.DB.prepare('INSERT INTO bypass_services (route, name, description, sort_order, enabled) VALUES (?, ?, ?, 50, 1)').bind(route, name, description).run();
    await logAudit(env, 'create_bypass', `${route}: ${name}`);
    return jsonResponse({ ok: true }, 201, 0);
  }
  const bypIdMatch = path.match(/^\/api\/admin\/bypass\/(\d+)$/);
  if (bypIdMatch && request.method === 'DELETE') {
    const id = Number(bypIdMatch[1]);
    await env.DB.prepare('DELETE FROM bypass_services WHERE id = ?').bind(id).run();
    await logAudit(env, 'delete_bypass', `Bypass #${id}`);
    return jsonResponse({ ok: true }, 200, 0);
  }

  // FAQs CRUD
  if (path === '/api/admin/faqs' && request.method === 'POST') {
    const body = (await request.json()) as Record<string, any>;
    const q = String(body.question || '').trim();
    const a = String(body.answer || '').trim();
    if (!q || !a) return jsonResponse({ ok: false, error: 'Question and answer are required.' }, 400, 0);
    await env.DB.prepare('INSERT INTO faqs (question, answer, sort_order, enabled) VALUES (?, ?, 10, 1)').bind(q, a).run();
    await logAudit(env, 'create_faq', q.slice(0, 60));
    return jsonResponse({ ok: true }, 201, 0);
  }
  const faqIdMatch = path.match(/^\/api\/admin\/faqs\/(\d+)$/);
  if (faqIdMatch && request.method === 'DELETE') {
    const id = Number(faqIdMatch[1]);
    await env.DB.prepare('DELETE FROM faqs WHERE id = ?').bind(id).run();
    await logAudit(env, 'delete_faq', `FAQ #${id}`);
    return jsonResponse({ ok: true }, 200, 0);
  }

  // System & GitHub Token Management
  if (path === '/api/admin/system' && request.method === 'PUT') {
    const body = (await request.json()) as Record<string, any>;
    const updates: [string, string][] = [];
    if (typeof body.repo === 'string' && body.repo.trim()) updates.push(['github_repo', body.repo.trim()]);
    if (typeof body.branch === 'string' && body.branch.trim()) updates.push(['github_branch', body.branch.trim()]);
    if (body.cacheTtl !== undefined) {
      const ttl = Math.max(0, Math.min(3600, Math.floor(Number(body.cacheTtl) || 60)));
      updates.push(['release_cache_ttl', String(ttl)]);
    }
    if (typeof body.hideSourceZip === 'boolean') updates.push(['hide_source_zip', body.hideSourceZip ? '1' : '0']);
    if (typeof body.hideSha256 === 'boolean') updates.push(['hide_sha256', body.hideSha256 ? '1' : '0']);
    if (typeof body.github_token === 'string' && body.github_token.trim()) {
      updates.push(['github_token', body.github_token.trim()]);
    }
    const stmts = updates.map(([k, v]) =>
      env.DB!.prepare('INSERT INTO site_settings (key, value, updated_at) VALUES (?, ?, unixepoch()) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = unixepoch()').bind(k, v)
    );
    if (body.clear_github_token === true) {
      stmts.push(env.DB!.prepare("DELETE FROM site_settings WHERE key = 'github_token'"));
    }
    if (stmts.length) await env.DB.batch(stmts);
    await logAudit(env, 'update_system', body.clear_github_token ? 'Cleared DB GitHub token' : (body.github_token ? 'Updated GitHub token & system options' : 'Updated system options'));
    const sys = await readSystemConfig(env);
    return jsonResponse({
      ok: true,
      system: {
        tokenConfigured: Boolean(sys.token),
        tokenSource: sys.tokenSource,
        tokenMask: sys.tokenMask,
        repo: sys.repo,
        branch: sys.branch,
        cacheTtl: sys.cacheTtl,
        hideSourceZip: sys.hideSourceZip,
        hideSha256: sys.hideSha256,
      },
    }, 200, 0);
  }

  if (path === '/api/admin/github/test' && request.method === 'POST') {
    const sys = await readSystemConfig(env);
    try {
      const latestRes = await fetch(`https://api.github.com/repos/${sys.repo}/releases/latest`, {
        headers: ghHeadersWithToken(sys.token),
        cf: { cacheTtl: 0, cacheEverything: false } as any,
      });
      if (latestRes.ok) {
        const j = (await latestRes.json()) as any;
        const assets = (Array.isArray(j.assets) ? j.assets : []).filter((a: any) => isPublicDownloadAsset(a.name, sys));
        return jsonResponse({ ok: true, status: 200, repo: sys.repo, tokenSource: sys.tokenSource, tag: j.tag_name || '', assetCount: assets.length }, 200, 0);
      }
      const listRes = await fetch(`https://api.github.com/repos/${sys.repo}/releases?per_page=3`, {
        headers: ghHeadersWithToken(sys.token),
        cf: { cacheTtl: 0, cacheEverything: false } as any,
      });
      if (listRes.ok) {
        const list = (await listRes.json()) as any[];
        const picked = Array.isArray(list) ? (list.find((r) => !r.draft) || list[0]) : null;
        if (picked) {
          const assets = (Array.isArray(picked.assets) ? picked.assets : []).filter((a: any) => isPublicDownloadAsset(a.name, sys));
          return jsonResponse({ ok: true, status: 200, repo: sys.repo, tokenSource: sys.tokenSource, tag: picked.tag_name || '', assetCount: assets.length }, 200, 0);
        }
        return jsonResponse({ ok: true, status: 200, repo: sys.repo, tokenSource: sys.tokenSource, tag: '', assetCount: 0, note: 'Repository connected (no releases published yet).' }, 200, 0);
      }
      const repoRes = await fetch(`https://api.github.com/repos/${sys.repo}`, {
        headers: ghHeadersWithToken(sys.token),
        cf: { cacheTtl: 0, cacheEverything: false } as any,
      });
      const errStatus = listRes.status || latestRes.status;
      const hint = repoRes.ok
        ? `Releases endpoint returned HTTP ${errStatus}`
        : `GitHub API returned HTTP ${repoRes.status}`;
      return jsonResponse({ ok: false, status: errStatus, repo: sys.repo, tokenSource: sys.tokenSource, error: hint }, 200, 0);
    } catch (e: any) {
      return jsonResponse({ ok: false, status: 0, repo: sys.repo, tokenSource: sys.tokenSource, error: e?.message || 'Network error' }, 200, 0);
    }
  }


  // Live Request IP Traffic Monitor & IP Blocker
  if (path === '/api/admin/traffic' && request.method === 'GET') {
    await flushTrafficBatch(env);
    const sortParam = new URL(request.url).searchParams.get('sort') || 'hits';
    const orderSql = sortParam === 'recent' ? 'last_seen DESC, hits DESC' : 'hits DESC, last_seen DESC';
    const [ipsRes, blkRes, sumRes] = await Promise.all([
      env.DB.prepare(`SELECT ip, hits, country, asn, org, colo, last_path, last_ua, first_seen, last_seen FROM traffic_ip_stats ORDER BY ${orderSql} LIMIT 120`).all(),
      env.DB.prepare('SELECT ip, reason, created_at FROM blocked_ips ORDER BY created_at DESC LIMIT 200').all(),
      env.DB.prepare('SELECT COUNT(*) AS unique_ips, COALESCE(SUM(hits), 0) AS total_hits FROM traffic_ip_stats').all<{ unique_ips: number; total_hits: number }>(),
    ]);
    return jsonResponse({
      ok: true,
      ips: ipsRes.results || [],
      blocked: blkRes.results || [],
      summary: {
        uniqueIps: Number(sumRes?.results?.[0]?.unique_ips || 0),
        totalHits: Number(sumRes?.results?.[0]?.total_hits || 0),
        blockedCount: (blkRes.results || []).length,
      },
    }, 200, 0);
  }

  if (path === '/api/admin/traffic/block' && request.method === 'POST') {
    await ensureTrafficTables(env);
    const body = (await request.json().catch(() => ({}))) as Record<string, any>;
    const ip = String(body.ip || '').trim().toLowerCase().slice(0, 64);
    const isV4 = /^(?:\d{1,3}\.){3}\d{1,3}$/.test(ip);
    const isV6 = ip.includes(':') && /^[0-9a-f:.]+$/.test(ip);
    if (!isV4 && !isV6) return jsonResponse({ ok: false, error: 'Invalid IPv4 or IPv6 address.' }, 400, 0);
    const reason = String(body.reason || 'Blocked from Admin Console').trim().slice(0, 120);
    if (!ip || ip.length < 3) return jsonResponse({ ok: false, error: 'Valid IP address is required.' }, 400, 0);
    await env.DB.prepare(
      'INSERT INTO blocked_ips (ip, reason, created_at) VALUES (?, ?, unixepoch()) ON CONFLICT(ip) DO UPDATE SET reason = excluded.reason, created_at = unixepoch()'
    ).bind(ip, reason).run();
    _blockedCache = null;
    await logAudit(env, 'block_ip', `Blocked ${ip} (${reason})`);
    return jsonResponse({ ok: true, ip }, 200, 0);
  }

  if (path === '/api/admin/traffic/block' && request.method === 'DELETE') {
    await ensureTrafficTables(env);
    const u = new URL(request.url);
    let ip = (u.searchParams.get('ip') || '').trim();
    if (!ip) {
      const body = (await request.json().catch(() => ({}))) as Record<string, any>;
      ip = String(body.ip || '').trim();
    }
    if (!ip) return jsonResponse({ ok: false, error: 'IP address is required.' }, 400, 0);
    await env.DB.prepare('DELETE FROM blocked_ips WHERE ip = ?').bind(ip).run();
    _blockedCache = null;
    await logAudit(env, 'unblock_ip', `Unblocked ${ip}`);
    return jsonResponse({ ok: true, ip }, 200, 0);
  }

  if (path === '/api/admin/traffic/clear' && request.method === 'POST') {
    await ensureTrafficTables(env);
    await env.DB.prepare('DELETE FROM traffic_ip_stats').run();
    await logAudit(env, 'clear_traffic', 'Cleared traffic IP stats');
    return jsonResponse({ ok: true }, 200, 0);
  }

  if (path === '/api/admin/snapshots/sync' && request.method === 'POST') {
    const res = await publishStaticSnapshots(env);
    return jsonResponse({ ok: true, ...res }, 200, 0);
  }

  return jsonResponse({ ok: false, error: 'Unknown admin endpoint.' }, 404, 0);
}

export default {
  async fetch(request: Request, env: Env, ctx?: { waitUntil(p: Promise<unknown>): void }): Promise<Response> {
    try {
      return await handleRequest(request, env, ctx);
    } catch (err: any) {
      console.error('[worker:unhandled]', err);
      return jsonResponse({ ok: false, error: 'Internal Server Error' }, 500, 0);
    }
  },
};

async function handleRequest(request: Request, env: Env, ctx?: { waitUntil(p: Promise<unknown>): void }): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname;
    const host = url.hostname.toLowerCase();
    const isAdminHost = host === (env.ADMIN_DOMAIN || 'admin.oryvex.top').toLowerCase() || host.startsWith('admin.');

    if (host === 'myip.oryvex.top' || host.startsWith('myip.')) {
      return await handleMyIpRequest(request, env);
    }

    if (host === 'www.oryvex.top') {
      url.hostname = 'oryvex.top';
      return Response.redirect(url.toString(), 301);
    }

    if (request.method === 'OPTIONS') {
      return new Response(null, {
        status: 204,
        headers: {
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, HEAD, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type',
        },
      });
    }

    // 0. Live Request IP Monitor & IP Blocker
    const _clientIp = (request.headers.get('CF-Connecting-IP') || '').trim();
    if (!isAdminHost && !path.startsWith('/api/admin/') && _clientIp && (await isIpBlocked(env, _clientIp))) {
      return textResponse('Access denied', 403, 0);
    }
    if (shouldTrackTrafficPath(path, isAdminHost)) {
      if (ctx && typeof ctx.waitUntil === 'function') {
        ctx.waitUntil(recordTrafficHit(request, env, path));
      } else {
        recordTrafficHit(request, env, path).catch(() => {});
      }
    }

    // 1. Admin API
    if (path.startsWith('/api/admin/')) {
      if (!isAdminHost) return jsonResponse({ ok: false, error: 'Not found' }, 404, 0);
      return await handleAdminApi(request, env, path);
    }

    if (path.startsWith('/api/')) {
      const apiRl = checkRateLimit(`api:${getClientIp(request)}`, 90, 60_000);
      if (!apiRl.ok) {
        return jsonResponse({ error: 'Rate limit exceeded. Slow down.' }, 429, 0, { 'Retry-After': String(apiRl.retryAfter), 'X-Robots-Tag': 'noindex, nofollow' });
      }
    }

    // 2. App-Compatible Plain-Text Endpoints (100% served from D1 on oryvex.top!)
    const noticeFileMatch = path.match(/^\/notice\/(info|success|warn|error)\.txt$/);
    if (noticeFileMatch) {
      const nType = noticeFileMatch[1];
      const cfg = await readSiteConfig(env);
      const matching = cfg.notices.filter((n: any) => n.type === nType);
      if (!matching.length) return textResponse('', 200, 300);
      const blocks = matching.map((n: any, idx: number) => `${idx + 1}.\n${n.title.replace(/:/g, ' -')} : ${n.body}`.trim());
      return textResponse(blocks.join('\n\n') + '\n', 200, 300);
    }

    if (path === '/changelogs/changelog.txt') {
      const entries = await readChangelogs(env);
      if (!entries.length) return textResponse('', 200, 300);
      const txt = entries.map((e) => {
        const hdr = `[v${e.version}]${e.date ? ' ' + e.date : ''}`;
        const lines = e.items.map((it) => `${it.prefix} ${it.text}`);
        return `${hdr}\n${lines.join('\n')}`;
      }).join('\n\n');
      return textResponse(txt + '\n', 200, 300);
    }

    if (path === '/maintenance/maintenance.txt') {
      const cfg = await readSiteConfig(env);
      const active = cfg.settings.maintenance_enabled === '1';
      const title = cfg.settings.maintenance_title || 'Scheduled Maintenance';
      const msg = cfg.settings.maintenance_message || 'We are upgrading our infrastructure and will be back shortly.';
      return textResponse(`status: ${active ? 'on' : 'off'}\n\n${title.replace(/:+$/, '')}:\n${msg}\n`, 200, 120);
    }

    if (/^\/(?:notice|maintenance)\/[^/]+\.(?:svg|png)$/i.test(path)) {
      return textResponse('', 404, 15);
    }

    const bypassTxtMatch = path.match(/^\/bypasslist\/([^/]+)\/bypass\.txt$/i);
    if (bypassTxtMatch) {
      const route = normalizeRoute(decodeURIComponent(bypassTxtMatch[1]));
      if (!route) return textResponse('', 404, 30);
      const svcs = await readBypassServices(env, route);
      if (!svcs.length) return textResponse('', 404, 30);
      const txt = svcs.map((s) => `${s.name}:\n${s.description}`).join('\n\n');
      return textResponse(txt + '\n', 200, 300);
    }

    const bypassIconMatch = path.match(/^\/bypasslist\/[^/]+\/([^/]+\.(?:svg|png))$/i);
    if (bypassIconMatch && env.ASSETS) {
      const rawFile = decodeURIComponent(bypassIconMatch[1]);
      const canonical = ICON_CANONICAL[rawFile.toLowerCase()] || rawFile;
      const iconUrl = new URL(url.toString());
      iconUrl.pathname = `/assets/services/${canonical}`;
      const assetRes = await env.ASSETS.fetch(new Request(iconUrl.toString(), { method: 'GET' }));
      if (!assetRes.ok) return textResponse('', 404, 60);
      const buf = await assetRes.arrayBuffer();
      const ct = canonical.toLowerCase().endsWith('.svg') ? 'image/svg+xml; charset=utf-8' : 'image/png';
      return new Response(buf, {
        status: 200,
        headers: {
          'Content-Type': ct,
          'Content-Length': String(buf.byteLength),
          'Cache-Control': 'public, max-age=86400, no-transform',
          'Access-Control-Allow-Origin': '*',
          'X-Content-Type-Options': 'nosniff',
        },
      });
    }

    // 2b. Live Private-Repo Relay Worker Templates (fetched server-side via GITHUB_TOKEN)
    if (
      (path === '/api/relay/fox-worker.js' || path === '/fox-relay-worker.js') &&
      request.method === 'GET'
    ) {
      return serveRelayWorkerScript(env, 'fox-relay/worker.js');
    }
    if (
      (path === '/api/relay/towix-worker.js' || path === '/towix-relay-worker.js') &&
      request.method === 'GET'
    ) {
      return serveRelayWorkerScript(env, 'towix-relay/worker.js');
    }

    // 2c. Verified Towix Exit Countries, Cities & Nodes API (Main Repo + Public Mirror fallback)
    if (
      (path === '/api/towix/exits' || path === '/api/tor/exits') &&
      request.method === 'GET'
    ) {
      return serveTowixExitsDirectory(env, url);
    }
    if (path === '/api/vpngate/nodes' && request.method === 'GET') {
      return serveVpnGateNodes(env, url);
    }
    if (path === '/api/vpngate/ovpn' && request.method === 'GET') {
      return serveVpnGateOvpn(env, url);
    }
    if (path === '/api/relay/vpngate-worker.js' && request.method === 'GET') {
      return serveVpnGateRelayScript(env);
    }
    if (path === '/api/vpngate/live' && request.method === 'GET') {
      return serveVpnGateLive();
    }

    // 3. Single-Request Edge-Cached Bootstrap API for Website Pages (100% D1 + private release)
    if ((path === '/api/bootstrap' || path === '/api/boot') && request.method === 'GET') {
      const page = url.searchParams.get('page') || 'home';
      const sys = await readSystemConfig(env);
      const [cfg, rel] = await Promise.all([readSiteConfig(env), fetchLatestRelease(env, sys)]);
      const release = await signReleaseAssets(env, buildReleasePayload(env, rel, sys));
      const maintenance = {
        active: cfg.settings.maintenance_enabled === '1',
        status: cfg.settings.maintenance_enabled === '1' ? 'on' : 'off',
        title: cfg.settings.maintenance_title || 'Scheduled Maintenance',
        message: cfg.settings.maintenance_message || '',
      };
      let bypassServices: BypassService[] | undefined;
      let changelogs: ChangelogEntry[] | undefined;
      let olderReleases: any[] | undefined;
      if (page === 'bypass') bypassServices = await readBypassServices(env, 'Auto');
      else if (page === 'changelog') changelogs = await readChangelogs(env);
      else if (page === 'downloads') olderReleases = await fetchOlderReleases(env, release.tag || '', sys);

      return jsonResponse(
        { ok: true, settings: cfg.settings, faqs: cfg.faqs, release, olderReleases, notices: cfg.notices, maintenance, bypassServices, changelogs },
        200,
        20
      );
    }

    if (path === '/api/geo') {
      const cf = (request as any).cf || {};
      const ip =
        request.headers.get('CF-Connecting-IP') ||
        request.headers.get('X-Forwarded-For')?.split(',')[0]?.trim() ||
        '';
      const latRaw = cf.latitude != null ? Number(cf.latitude) : null;
      const lonRaw = cf.longitude != null ? Number(cf.longitude) : null;
      const lat = latRaw !== null && Number.isFinite(latRaw) ? latRaw : null;
      const lon = lonRaw !== null && Number.isFinite(lonRaw) ? lonRaw : null;
      const cc = typeof cf.country === 'string' ? cf.country.toUpperCase() : '';
      return new Response(
        JSON.stringify({
          ok: true,
          success: true,
          ip,
          country_code: cc,
          country: cc,
          city: typeof cf.city === 'string' ? cf.city : '',
          region: typeof cf.region === 'string' ? cf.region : '',
          postal: typeof cf.postalCode === 'string' ? cf.postalCode : '',
          timezone: typeof cf.timezone === 'string' ? cf.timezone : '',
          isp: typeof cf.asOrganization === 'string' ? cf.asOrganization : '',
          asn: cf.asn ?? null,
          colo: typeof cf.colo === 'string' ? cf.colo : '',
          latitude: lat,
          longitude: lon,
        }),
        {
          status: 200,
          headers: {
            'content-type': 'application/json; charset=utf-8',
            'cache-control': 'no-store, no-cache, must-revalidate',
            'access-control-allow-origin': '*',
          },
        }
      );
    }

    if (path === '/api/health' || path === '/api/status') {
      const t0 = Date.now();
      const sys = await readSystemConfig(env);

      let dbOk = false;
      let dbLatency = 0;
      let bypassCount = 0;
      const cachedProbe = typeof d1CacheGet === 'function' ? d1CacheGet<{ ok: boolean; n: number; ms: number }>('status_d1') : null;
      if (cachedProbe) {
        dbOk = cachedProbe.ok;
        bypassCount = cachedProbe.n;
        dbLatency = cachedProbe.ms;
      } else if (env.DB) {
        const d0 = Date.now();
        try {
          const row = await env.DB.prepare('SELECT COUNT(*) AS n FROM bypass_services WHERE enabled = 1').first<{ n: number }>();
          dbLatency = Date.now() - d0;
          bypassCount = Number(row?.n || 0);
          dbOk = true;
          if (typeof d1CacheSet === 'function') d1CacheSet('status_d1', { ok: true, n: bypassCount, ms: dbLatency });
        } catch (_) {
          dbLatency = Date.now() - d0;
          bypassCount = typeof DEFAULT_BYPASS_FALLBACK !== 'undefined' ? DEFAULT_BYPASS_FALLBACK.length : 17;
        }
      }

      let ghStatus = 'degraded';
      let ghLabel = 'Degraded';
      let releaseStatus = 0;
      let releaseTag = '';
      let ghLatency = 0;
      const g0 = Date.now();
      try {
        const probe = await fetch(`https://api.github.com/repos/${sys.repo}/releases?per_page=1`, {
          headers: ghHeadersWithToken(sys.token),
          cf: { cacheTtlByStatus: { '200-299': 30, '400-599': 0 } } as any,
        });
        ghLatency = Date.now() - g0;
        releaseStatus = probe.status;
        if (probe.ok) {
          const arr = (await probe.json()) as any[];
          releaseTag = Array.isArray(arr) && arr[0] ? String(arr[0].tag_name || '') : '';
          ghStatus = 'operational';
          ghLabel = 'Operational';
        } else if (probe.status >= 500) {
          ghStatus = 'outage';
          ghLabel = `HTTP ${probe.status}`;
        } else {
          ghStatus = 'degraded';
          ghLabel = `HTTP ${probe.status}`;
        }
      } catch (_) {
        ghLatency = Date.now() - g0;
        ghStatus = 'outage';
        ghLabel = 'Unreachable';
      }

      const adminOk = Boolean(env.ADMIN_PASSWORD);
      const assetsOk = Boolean(env.ASSETS);
      const components = [
        {
          id: 'edge-worker',
          name: 'Edge Worker & Public API',
          description: 'Cloudflare Edge routing, SSR metadata, and public JSON endpoints',
          status: 'operational',
          statusLabel: 'Operational',
          latencyMs: Math.max(1, Date.now() - t0),
          detail: 'Global Anycast',
        },
        {
          id: 'd1-database',
          name: 'D1 Database (oryvex_site_db)',
          description: 'Site configuration, notices, changelogs, FAQs, and system settings',
          status: dbOk ? 'operational' : 'degraded',
          statusLabel: dbOk ? 'Operational' : 'Edge Cache',
          latencyMs: dbLatency,
          detail: dbOk ? 'Read/Write Ready' : 'Edge Cache Fallback Active',
        },
        {
          id: 'github-releases',
          name: 'GitHub Releases & Binary Proxy',
          description: 'Release metadata and direct edge downloads',
          status: ghStatus,
          statusLabel: ghLabel,
          latencyMs: ghLatency,
          detail: releaseTag ? `Latest ${releaseTag}` : (ghStatus === 'operational' ? 'Connected (No releases yet)' : 'Syncing release feed'),
        },
        {
          id: 'bypass-engine',
          name: 'Bypass List & Routing Sync',
          description: 'Per-route split-tunnel service directory for Windows & Android clients',
          status: bypassCount > 0 ? 'operational' : 'degraded',
          statusLabel: bypassCount > 0 ? 'Operational' : 'Degraded',
          latencyMs: dbLatency,
          detail: dbOk ? `${bypassCount} active services` : `Edge Fallback · ${bypassCount} active services`,
        },
        {
          id: 'admin-console',
          name: 'Admin Console & Auth',
          description: 'HMAC-SHA256 admin session authentication and D1 editor',
          status: 'operational',
          statusLabel: 'Operational',
          detail: 'Edge Protected',
        },
        {
          id: 'static-assets',
          name: 'Static Assets & Bundled Fonts',
          description: 'Local Inter, InterDisplay, JetBrainsMono, NotoSansArabic fonts & SVG icons',
          status: assetsOk ? 'operational' : 'degraded',
          statusLabel: assetsOk ? 'Operational' : 'Degraded',
          detail: 'Immutable Edge Cache',
        },
      ];

      const hasOutage = components.some((c) => c.status === 'outage');
      const hasDegraded = components.some((c) => c.status === 'degraded');
      const overallStatus = hasOutage ? 'outage' : (hasDegraded ? 'degraded' : 'operational');
      const headline = overallStatus === 'operational'
        ? 'All Systems Operational'
        : (overallStatus === 'degraded' ? 'Partial System Degradation' : 'Service Disruption');

      return jsonResponse({
        ok: overallStatus === 'operational',
        status: overallStatus,
        headline,
        checkedAt: new Date().toISOString(),
        repo: sys.repo,
        tokenConfigured: Boolean(sys.token),
        tokenSource: sys.tokenSource,
        dbConfigured: Boolean(env.DB),
        adminConfigured: adminOk,
        releaseStatus,
        releaseTag,
        components,
      }, 200, 0);
    }

    if (path === '/api/site-config') return jsonResponse(await readSiteConfig(env), 200, 0);
    if (path === '/api/release') {
      const sys = await readSystemConfig(env);
      const rel = await signReleaseAssets(env, buildReleasePayload(env, await fetchLatestRelease(env, sys), sys));
      const olderReleases = await fetchOlderReleases(env, rel.tag || '', sys);
      return jsonResponse({ ...rel, olderReleases }, 200, (rel.ok && rel.assets.length > 0) ? 60 : 0);
    }
    if (path === '/api/notices') {
      const cfg = await readSiteConfig(env);
      return jsonResponse({ ok: true, notices: cfg.notices }, 200, 15);
    }
    if (path === '/api/bypasslist') {
      const requested = url.searchParams.get('route') || 'Auto';
      const route = normalizeRoute(requested) || 'Auto';
      const services = await readBypassServices(env, route);
      return jsonResponse({ ok: true, route, services }, 200, 30);
    }
    if (path === '/api/changelogs') {
      const entries = await readChangelogs(env);
      return jsonResponse({ ok: true, entries }, 200, 30);
    }
    if (path === '/api/maintenance') {
      const cfg = await readSiteConfig(env);
      const active = cfg.settings.maintenance_enabled === '1';
      return jsonResponse({
        ok: true,
        active,
        status: active ? 'on' : 'off',
        title: cfg.settings.maintenance_title || 'Scheduled Maintenance',
        message: cfg.settings.maintenance_message || '',
      }, 200, 15);
    }

    // 4. Private Release Binary Downloads
    const shortcutMatch = path.match(/^\/download\/latest\/([a-z0-9-]+)$/);
    if (shortcutMatch) {
      const blocked = await guardDownloadRequest(request, env, `latest:${shortcutMatch[1]}`);
      if (blocked) return blocked;
      const data = await fetchLatestRelease(env);
      if (!data) return jsonResponse({ error: 'Could not resolve latest release.' }, 502, 0);
      const asset = matchShortcutAsset(data.assets, shortcutMatch[1]);
      if (!asset) return jsonResponse({ error: `No build matched "${shortcutMatch[1]}".` }, 404, 0);
      return Response.redirect(directMirrorDownloadUrl(data.tag_name || '' || '', asset.name, asset.browser_download_url), 302);
    }

    const assetMatch = path.match(/^\/download\/(\d+)(?:\/(.+))?$/);
    if (assetMatch) {
      const assetId = assetMatch[1];
      const blocked = await guardDownloadRequest(request, env, assetId);
      if (blocked) return blocked;
      const filename = assetMatch[2] ? decodeURIComponent(assetMatch[2]) : `oryvex-${assetId}`;
      return Response.redirect(directMirrorDownloadUrl('', filename), 302);
    }

    // 5. Static Assets & Multi-Page HTML Routing (Public + 9 Admin Pages)
    if (env.ASSETS) {
      const fetchAssetNoLoop = async (targetPath: string): Promise<Response> => {
        const targetUrl = new URL(url.toString());
        targetUrl.pathname = targetPath;
        let res = await env.ASSETS!.fetch(new Request(targetUrl.toString(), { method: request.method, headers: request.headers }));
        if ([301, 302, 307, 308].includes(res.status)) {
          const loc = res.headers.get('Location');
          if (loc) {
            const nextUrl = new URL(loc, targetUrl);
            res = await env.ASSETS!.fetch(new Request(nextUrl.toString(), { method: request.method, headers: request.headers }));
          }
        }
        return res;
      };

      const isAssetFile = path.startsWith('/assets/') || path.endsWith('.css') || path.endsWith('.js');
      if (isAssetFile) {
        const assetRes = await env.ASSETS.fetch(request);
        const h = new Headers(assetRes.headers);
        h.set('Cache-Control', path.startsWith('/assets/') ? 'public, max-age=31536000, immutable' : 'public, max-age=0, must-revalidate');
        if (path.startsWith('/assets/fonts/')) {
          h.set('Access-Control-Allow-Origin', '*');
          if (path.endsWith('.ttf')) h.set('Content-Type', 'font/ttf');
          else if (path.endsWith('.woff2')) h.set('Content-Type', 'font/woff2');
        }
        return new Response(assetRes.body, { status: assetRes.status, headers: h });
      }

      const adminMap: Record<string, string> = {
        '/': '/admin/',
        '/index.html': '/admin/',
        '/overview': '/admin/',
        '/texts': '/admin/texts',
        '/creator': '/admin/creator',
        '/notices': '/admin/notices',
        '/changelogs': '/admin/changelogs',
        '/bypass': '/admin/bypass',
        '/faqs': '/admin/faqs',
        '/downloads': '/admin/downloads',
        '/settings': '/admin/settings',
        '/login': '/admin/login',
      };
      const cleanPath = path.length > 1 && path.endsWith('/') ? path.slice(0, -1) : path;
      if (isAdminHost && adminMap[cleanPath]) return await fetchAssetNoLoop(adminMap[cleanPath]);
      if (!isAdminHost && (cleanPath === '/admin' || cleanPath.startsWith('/admin/'))) return textResponse('Not Found', 404, 0);
      if (cleanPath === '/admin') return await fetchAssetNoLoop('/admin/');
      if (cleanPath.startsWith('/admin/')) {
        const sub = cleanPath.slice(6);
        if (adminMap[sub]) return await fetchAssetNoLoop(adminMap[sub]);
      }
      if (cleanPath === '/404') {
        const r404 = await fetchAssetNoLoop('/404.html');
        return new Response(r404.body, { status: 404, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } });
      }
      if (cleanPath === '/500') {
        const r500 = await fetchAssetNoLoop('/500.html');
        return new Response(r500.body, { status: 500, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } });
      }
      if (cleanPath === '/503') {
        const r503 = await fetchAssetNoLoop('/503.html');
        return new Response(r503.body, { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'Retry-After': '300' } });
      }
      if (cleanPath === '/robots.txt' || cleanPath === '/sitemap.xml' || cleanPath === '/site.webmanifest') {
        const seoRes = await fetchAssetNoLoop(cleanPath);
        const h = new Headers(seoRes.headers);
        h.set('Cache-Control', 'public, max-age=3600');
        return new Response(seoRes.body, { status: seoRes.status, headers: h });
      }

      // Serve 503 maintenance page on public HTML routes when maintenance mode is active
      if (!isAdminHost && !cleanPath.startsWith('/admin')) {
        try {
          const cfg = await readSiteConfig(env);
          if (cfg.settings.maintenance_enabled === '1') {
            const r503 = await fetchAssetNoLoop('/503.html');
            return new Response(r503.body, {
              status: 503,
              headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'Retry-After': '300' },
            });
          }
        } catch (_) {}
      }

      const res = await env.ASSETS.fetch(request);
      if (res.status === 404) {
        const r404 = await fetchAssetNoLoop('/404.html');
        return new Response(r404.body, {
          status: 404,
          headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' },
        });
      }
      return res;
    }

    return new Response('Not Found', { status: 404 });
}

// ── VPNGate Relay (Main Repo -> Mirror GitHub Raw -> Mirror jsDelivr + Live Feed) ──
async function fetchJsonWithFailover(urls: string[], ghToken?: string): Promise<string | null> {
  for (const u of urls) {
    try {
      const headers: Record<string, string> = {
        'User-Agent': 'OryvexVPN-Worker/2.0',
        Accept: 'application/json',
      };
      if (ghToken && u.includes('api.github.com')) {
        headers['Authorization'] = `Bearer ${ghToken}`;
        headers['Accept'] = 'application/vnd.github.raw+json';
      }
      const res = await fetch(u, { headers, cf: { cacheTtl: 300, cacheEverything: true } } as RequestInit);
      if (res.ok) {
        const txt = await res.text();
        if (txt.trim().startsWith('{')) return txt;
      }
    } catch {
      continue;
    }
  }
  return null;
}

async function serveVpnGateNodes(env: Env, url: URL): Promise<Response> {
  const ghToken = (env as unknown as Record<string, string | undefined>).GITHUB_TOKEN;
  const raw = await fetchJsonWithFailover([
    'https://api.github.com/repos/TernuxPJ/OryvexVPN/contents/mirror/vpngate-nodes.json?ref=main',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVPN/main/mirror/vpngate-nodes.json',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-nodes.json',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-nodes.json',
  ], ghToken);
  if (!raw) {
    return new Response(JSON.stringify({ error: 'vpngate_directory_unavailable' }), {
      status: 502,
      headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
    });
  }
  const cc = (url.searchParams.get('cc') || '').trim().toLowerCase();
  if (cc.length === 2) {
    try {
      const parsed = JSON.parse(raw);
      const filtered = (parsed.countries || []).filter((c: { code?: string }) => (c.code || '').toLowerCase() === cc);
      return new Response(JSON.stringify({ ...parsed, countries: filtered }), {
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'public, max-age=300',
          'Access-Control-Allow-Origin': '*',
        },
      });
    } catch {}
  }
  return new Response(raw, {
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'public, max-age=300',
      'Access-Control-Allow-Origin': '*',
    },
  });
}

async function serveVpnGateOvpn(env: Env, url: URL): Promise<Response> {
  const ip = (url.searchParams.get('ip') || '').trim();
  if (!ip) {
    return new Response(JSON.stringify({ error: 'missing_ip_parameter' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
    });
  }
  const ghToken = (env as unknown as Record<string, string | undefined>).GITHUB_TOKEN;
  const raw = await fetchJsonWithFailover([
    'https://api.github.com/repos/TernuxPJ/OryvexVPN/contents/mirror/vpngate-ovpn.json?ref=main',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVPN/main/mirror/vpngate-ovpn.json',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-ovpn.json',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-ovpn.json',
  ], ghToken);
  if (!raw) {
    return new Response(JSON.stringify({ error: 'vpngate_ovpn_unavailable' }), {
      status: 502,
      headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
    });
  }
  try {
    const parsed = JSON.parse(raw);
    const entry = parsed.nodes?.[ip];
    if (!entry || !entry.ovpn_b64) {
      return new Response(JSON.stringify({ error: 'node_not_found', ip }), {
        status: 404,
        headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
      });
    }
    const decoded = atob(entry.ovpn_b64);
    if (url.searchParams.get('format') === 'json') {
      return new Response(JSON.stringify({ ip, ...entry, ovpn: decoded }), {
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'public, max-age=300',
          'Access-Control-Allow-Origin': '*',
        },
      });
    }
    return new Response(decoded, {
      headers: {
        'Content-Type': 'application/x-openvpn-profile; charset=utf-8',
        'Content-Disposition': `attachment; filename="oryvex-vpngate-${ip.replace(/[^0-9.]/g, '')}.ovpn"`,
        'Cache-Control': 'public, max-age=300',
        'Access-Control-Allow-Origin': '*',
      },
    });
  } catch {
    return new Response(JSON.stringify({ error: 'vpngate_decode_failed' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*' },
    });
  }
}

async function serveVpnGateLive(): Promise<Response> {
  try {
    const res = await fetch('https://www.vpngate.net/api/iphone/', {
      headers: { 'User-Agent': 'OryvexVPN-Worker/2.0' },
      cf: { cacheTtl: 300, cacheEverything: true },
    } as RequestInit);
    const body = await res.text();
    return new Response(body, {
      status: res.status,
      headers: {
        'Content-Type': 'text/plain; charset=utf-8',
        'Cache-Control': 'public, max-age=300',
        'Access-Control-Allow-Origin': '*',
      },
    });
  } catch {
    return new Response('vpngate_live_unavailable', {
      status: 502,
      headers: { 'Access-Control-Allow-Origin': '*' },
    });
  }
}

async function serveVpnGateRelayScript(env: Env): Promise<Response> {
  const ghToken = (env as unknown as Record<string, string | undefined>).GITHUB_TOKEN;
  const urls = [
    'https://api.github.com/repos/TernuxPJ/OryvexVPN/contents/mirror/vpngate-relay-worker.js?ref=main',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-relay-worker.js',
  ];
  for (const u of urls) {
    try {
      const headers: Record<string, string> = { 'User-Agent': 'OryvexVPN-Worker/3.0' };
      if (ghToken && u.includes('api.github.com')) {
        headers['Authorization'] = `Bearer ${ghToken}`;
        headers['Accept'] = 'application/vnd.github.raw+json';
      }
      const res = await fetch(u, { headers, cf: { cacheTtl: 300, cacheEverything: true } } as RequestInit);
      if (res.ok) {
        return new Response(await res.text(), {
          headers: {
            'Content-Type': 'application/javascript; charset=utf-8',
            'Cache-Control': 'public, max-age=300',
            'Access-Control-Allow-Origin': '*',
          },
        });
      }
    } catch {}
  }
  return new Response('// vpngate relay template unavailable', { status: 502 });
}

