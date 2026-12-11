#!/usr/bin/env node
/**
 * OryvexVPN Multi-Page Static Site Generator (Tailwind CSS Architecture)
 * Compiles Tailwind CSS from site-src/css/tailwind.css (preserving OryvexVPN
 * Ink Obsidian Dark + Paper Light + Royal Blue tokens), bundles JS, and writes
 * deterministic multi-page HTML + hashed CSS/JS + CNAME + .nojekyll + sitemap
 * + robots.txt into public/.
 *
 * Usage:
 *   node scripts/build-site.mjs          # build all files
 *   node scripts/build-site.mjs --check  # verify committed public/ matches generated output
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SRC = path.join(ROOT, 'site-src');
const PUB = path.join(ROOT, 'public');
const CHECK_MODE = process.argv.includes('--check');
const ORIGIN = 'https://oryvex.top';

const routes = JSON.parse(fs.readFileSync(path.join(SRC, 'data', 'routes.json'), 'utf8'));
const protocols = JSON.parse(fs.readFileSync(path.join(SRC, 'data', 'protocols.json'), 'utf8'));
const snapshot = JSON.parse(fs.readFileSync(path.join(SRC, 'data', 'snapshot.json'), 'utf8'));
const WORLD_MAP_PATHS = fs.readFileSync(path.join(SRC, 'data', 'world-map-paths.svg'), 'utf8').trim();

const BYPASS_ROUTES = [
  { slug: 'auto', label: 'Auto' },
  { slug: 'wireguard', label: 'WireGuard' },
  { slug: 'masque', label: 'MASQUE' },
  { slug: 'masque2', label: 'MASQUE2' },
  { slug: 'gool', label: 'Gool' },
  { slug: 'bypass', label: 'Bypass' },
  { slug: 'veylo', label: 'Veylo' },
  { slug: 'fox', label: 'Fox' },
  { slug: 'towix', label: 'Towix' },
  { slug: 'xray', label: 'Xray' },
  { slug: 'astral', label: 'Astral' },
];

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function shortHash(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex').slice(0, 10);
}

function compileTailwindCss() {
  const inputCss = path.join(SRC, 'css', 'tailwind.css');
  const configJs = path.join(ROOT, 'tailwind.config.js');
  const tmpOut = path.join(os.tmpdir(), `oryvex-tw-${process.pid}-${Date.now()}.css`);
  const localBin = path.join(
    ROOT,
    'node_modules',
    '.bin',
    process.platform === 'win32' ? 'tailwindcss.cmd' : 'tailwindcss'
  );
  const bin = fs.existsSync(localBin) ? localBin : 'npx';
  const args =
    bin === 'npx'
      ? ['tailwindcss', '-c', configJs, '-i', inputCss, '-o', tmpOut, '--minify']
      : ['-c', configJs, '-i', inputCss, '-o', tmpOut, '--minify'];

  try {
    execFileSync(bin, args, { cwd: ROOT, stdio: 'pipe' });
    const compiled = fs.readFileSync(tmpOut, 'utf8').trim() + '\n';
    return compiled;
  } catch (err) {
    const cssDir = path.join(PUB, 'assets', 'css');
    const existing = fs.existsSync(cssDir)
      ? fs.readdirSync(cssDir).find((f) => /^site\.[a-f0-9]+\.css$/.test(f))
      : null;
    if (existing) {
      return fs.readFileSync(path.join(cssDir, existing), 'utf8').trim() + '\n';
    }
    throw err;
  } finally {
    if (fs.existsSync(tmpOut)) fs.unlinkSync(tmpOut);
  }
}

const minCss = compileTailwindCss();
const cssHash = shortHash(minCss);
const cssHref = `/assets/css/site.css?v=${cssHash}`;

const rawJs =
  fs.readFileSync(path.join(SRC, 'js', 'alert.js'), 'utf8') +
  '\n' +
  fs.readFileSync(path.join(SRC, 'js', 'site.js'), 'utf8');
const jsHash = shortHash(rawJs);
const jsHref = `/assets/js/site.js?v=${jsHash}`;

const myipRawJs = fs.readFileSync(path.join(SRC, 'js', 'myip-page.js'), 'utf8');
const myipJsHash = shortHash(myipRawJs);
const myipJsHref = `/assets/js/myip.js?v=${myipJsHash}`;
const themeInitHash = shortHash(fs.readFileSync(path.join(PUB, 'theme-init.js'), 'utf8'));

const BUILD_DATE = new Date().toISOString().slice(0, 10);
const LIVE_VER = (snapshot?.release?.tag && String(snapshot.release.tag).trim()) || '…';
const SNAP_ASSETS = Array.isArray(snapshot?.release?.assets) ? snapshot.release.assets : [];
const _pickSnapAsset = (re) => {
  const a = SNAP_ASSETS.find((x) => x && x.name && re.test(x.name));
  return a ? (a.browser_download_url || a.downloadUrl || a.download_url || '') : '';
};
const LIVE_WIN_URL = _pickSnapAsset(/\.(exe|msi)$/i) || 'https://github.com/TernuxPJ/OryvexVirtualVP/releases/latest';
const LIVE_ANDROID_URL = _pickSnapAsset(/arm64.*\.apk$/i) || _pickSnapAsset(/\.apk$/i) || 'https://github.com/TernuxPJ/OryvexVirtualVP/releases/latest';

const outputs = new Map();
outputs.set('assets/css/site.css', minCss);
outputs.set(`assets/css/site.${cssHash}.css`, minCss);
outputs.set('assets/js/site.js', rawJs);
outputs.set(`assets/js/site.${jsHash}.js`, rawJs);
outputs.set('assets/js/myip.js', myipRawJs);
outputs.set(`assets/js/myip.${myipJsHash}.js`, myipRawJs);
outputs.set('CNAME', 'oryvex.top\n');
outputs.set('.nojekyll', '');

function svgMoon() {
  return '<svg class="ic-moon h-[18px] w-[18px]" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>';
}
function svgSun() {
  return '<svg class="ic-sun h-[18px] w-[18px]" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>';
}
function svgMenu() {
  return '<svg class="h-5 w-5" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/></svg>';
}
function svgChevron() {
  return '<svg class="h-3.5 w-3.5 transition-transform duration-200 ease-out-expo motion-reduce:transition-none" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>';
}

function renderHeader(currentPath) {
  const cur = (p) => (currentPath === p ? ' aria-current="page"' : '');
  const curPrefix = (p) => (currentPath === p || currentPath.startsWith(p) ? ' aria-current="page"' : '');
  return `
  <a class="skip-link" href="#main-content">Skip to main content</a>
  <div id="ox-bar-slot" class="w-full"></div>
  <div id="ox-top-sentinel" class="h-px w-full" aria-hidden="true"></div>
  <header class="site-header">
    <div class="wrap flex h-full items-center justify-between gap-4">
      <div class="flex items-center gap-2.5">
        <a class="inline-flex items-center gap-2.5 font-display text-lg font-bold tracking-tight text-ink no-underline transition-opacity hover:opacity-90" href="/">
          <img class="h-7 w-7 rounded-lg shadow-sm" src="/assets/icons/icon-192.png" alt="OryvexVPN" width="28" height="28">
          <span>Oryvex<span class="text-brand-ink">VPN</span></span>
        </a>
        <span class="hidden sm:inline-flex items-center rounded-pill border border-brand-border bg-brand-wash px-2.5 py-0.5 font-mono text-[0.72rem] font-semibold text-brand-ink" data-live-version>${esc(LIVE_VER)}</span>
      </div>

      <nav class="hidden lg:flex items-center gap-1" aria-label="Primary">
        <div class="nav-drop relative" data-open="false">
          <button type="button" class="nav-trigger inline-flex min-h-[40px] items-center gap-1.5 rounded-ctrl px-3.5 py-2 text-sm font-medium text-ink-2 transition-colors duration-200 hover:bg-surface-2 hover:text-ink cursor-pointer" aria-expanded="false" aria-haspopup="true">Product ${svgChevron()}</button>
          <div class="nav-menu pointer-events-none absolute left-0 top-[calc(100%+10px)] z-50 w-72 rounded-card border border-line bg-surface-1 p-2 opacity-0 shadow-elev-1 transition-opacity duration-150 motion-reduce:transition-none">
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/protocols/"${curPrefix('/protocols/')}><strong class="text-sm font-semibold text-ink">Protocols</strong><small class="text-xs text-muted">${protocols.length} adaptive routing engines</small></a>
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/locations/"${curPrefix('/locations/')}><strong class="text-sm font-semibold text-ink">Locations</strong><small class="text-xs text-muted">53+ Towix exit countries &amp; Auto routing</small></a>
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/bypass/"${curPrefix('/bypass/')}><strong class="text-sm font-semibold text-ink">Bypass List</strong><small class="text-xs text-muted">Per-engine service compatibility</small></a>
          </div>
        </div>
        <a class="nav-link inline-flex min-h-[40px] items-center rounded-ctrl px-3.5 py-2 text-sm font-medium text-ink-2 no-underline transition-colors duration-200 hover:bg-surface-2 hover:text-ink" href="/downloads/"${cur('/downloads/')}>Downloads</a>
        <a class="nav-link inline-flex min-h-[40px] items-center rounded-ctrl px-3.5 py-2 text-sm font-medium text-ink-2 no-underline transition-colors duration-200 hover:bg-surface-2 hover:text-ink" href="/changelog/"${cur('/changelog/')}>Changelog</a>
        <a class="nav-link inline-flex min-h-[40px] items-center rounded-ctrl px-3.5 py-2 text-sm font-medium text-ink-2 no-underline transition-colors duration-200 hover:bg-surface-2 hover:text-ink" href="/status/"${cur('/status/')}>Status</a>
        <div class="nav-drop relative" data-open="false">
          <button type="button" class="nav-trigger inline-flex min-h-[40px] items-center gap-1.5 rounded-ctrl px-3.5 py-2 text-sm font-medium text-ink-2 transition-colors duration-200 hover:bg-surface-2 hover:text-ink cursor-pointer" aria-expanded="false" aria-haspopup="true">More ${svgChevron()}</button>
          <div class="nav-menu pointer-events-none absolute right-0 top-[calc(100%+10px)] z-50 w-72 rounded-card border border-line bg-surface-1 p-2 opacity-0 shadow-elev-1 transition-opacity duration-150 motion-reduce:transition-none">
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/about/"${cur('/about/')}><strong class="text-sm font-semibold text-ink">About</strong><small class="text-xs text-muted">Architecture &amp; principles</small></a>
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/faq/"${cur('/faq/')}><strong class="text-sm font-semibold text-ink">FAQ</strong><small class="text-xs text-muted">Common questions</small></a>
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/privacy/"${cur('/privacy/')}><strong class="text-sm font-semibold text-ink">Privacy</strong><small class="text-xs text-muted">Data &amp; retention policy</small></a>
            <a class="flex flex-col gap-0.5 rounded-ctrl px-3.5 py-2.5 text-ink no-underline transition-colors hover:bg-surface-2" href="/myip/"><strong class="text-sm font-semibold text-ink">MyIP Diagnostic</strong><small class="text-xs text-muted">Check exit IP &amp; ASN</small></a>
          </div>
        </div>
      </nav>

      <div class="flex items-center gap-2">
        <button type="button" class="icon-btn" id="ox-theme-btn" aria-label="Toggle color theme">${svgSun()}${svgMoon()}</button>
        <a class="btn btn-primary btn-sm hidden sm:inline-flex" href="/downloads/">Get Oryvex VPN</a>
        <button type="button" class="icon-btn lg:hidden" id="ox-menu-btn" aria-label="Open menu" aria-expanded="false" aria-controls="ox-drawer">${svgMenu()}</button>
      </div>
    </div>
  </header>

  <div id="ox-drawer-backdrop" class="drawer-backdrop pointer-events-none fixed inset-0 z-50 bg-black/60 opacity-0 backdrop-blur-sm transition-opacity duration-300 motion-reduce:transition-none" data-open="false"></div>
  <nav id="ox-drawer" class="mobile-drawer fixed inset-y-0 right-0 z-50 flex w-[min(86vw,340px)] translate-x-full flex-col gap-6 overflow-y-auto border-l border-line bg-surface-1 p-6 transition-transform duration-200 ease-out motion-reduce:transition-none" data-open="false" aria-label="Mobile navigation">
    <div class="flex items-center justify-between border-b border-ring-subtle pb-4">
      <span class="inline-flex items-center gap-2.5 font-display text-base font-bold text-ink"><img class="h-6 w-6 rounded-md" src="/assets/icons/icon-192.png" alt="" width="24" height="24"><span>Oryvex<span class="text-brand-ink">VPN</span></span></span>
      <button type="button" class="icon-btn text-xl leading-none" id="ox-drawer-close" aria-label="Close menu">×</button>
    </div>
    <div class="flex flex-col gap-1">
      <span class="px-3 pb-1.5 text-[0.7rem] font-semibold uppercase tracking-widest text-muted">Product</span>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/"${cur('/')}>Home</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/downloads/"${cur('/downloads/')}>Downloads</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/protocols/"${curPrefix('/protocols/')}>Protocols (${protocols.length})</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/locations/"${curPrefix('/locations/')}>Locations</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/bypass/"${curPrefix('/bypass/')}>Bypass List</a>
    </div>
    <div class="flex flex-col gap-1">
      <span class="px-3 pb-1.5 text-[0.7rem] font-semibold uppercase tracking-widest text-muted">Transparency &amp; Info</span>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/changelog/"${cur('/changelog/')}>Changelog</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/status/"${cur('/status/')}>System Status</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/faq/"${cur('/faq/')}>FAQ</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/about/"${cur('/about/')}>About</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/privacy/"${cur('/privacy/')}>Privacy Policy</a>
      <a class="drawer-link flex min-h-[44px] items-center rounded-ctrl px-3.5 text-sm font-medium text-ink-2 no-underline transition-colors hover:bg-surface-2 hover:text-ink" href="/myip/">MyIP Diagnostic</a>
    </div>
    <div class="mt-auto pt-2">
      <a class="btn btn-primary w-full" href="/downloads/">Get Oryvex VPN</a>
    </div>
  </nav>`;
}

function renderBreadcrumbs(crumbs) {
  if (!crumbs || crumbs.length < 2) return '';
  const items = crumbs
    .map((c, idx) =>
      idx === crumbs.length - 1
        ? `<li class="font-medium text-ink" aria-current="page">${esc(c.label)}</li>`
        : `<li class="inline-flex items-center gap-2"><a class="text-muted no-underline transition-colors hover:text-brand-ink" href="${esc(c.href)}">${esc(c.label)}</a><span class="text-muted" aria-hidden="true">/</span></li>`
    )
    .join('');
  return `<nav class="wrap pt-6 pb-2" aria-label="Breadcrumb"><ol class="flex flex-wrap items-center gap-2 text-xs sm:text-sm list-none p-0 m-0">${items}</ol></nav>`;
}

function renderFooter() {
  return `
  <footer class="mt-16 border-t border-line bg-surface-1">
    <div class="wrap py-12 sm:py-16">
      <div class="grid grid-cols-1 gap-10 sm:grid-cols-2 lg:grid-cols-4">
        <div class="flex flex-col gap-3">
          <a class="inline-flex items-center gap-2.5 font-display text-lg font-bold tracking-tight text-ink no-underline" href="/">
            <img class="h-7 w-7 rounded-lg" src="/assets/icons/icon-192.png" alt="OryvexVPN" width="28" height="28">
            <span>Oryvex<span class="text-brand-ink">VPN</span></span>
          </a>
          <p class="t-small max-w-xs" data-setting="footer_tagline" dir="auto">Private adaptive multi-route VPN client for Windows and Android.</p>
          <p class="t-cap">Release <span class="font-mono text-brand-ink" data-live-version>${esc(LIVE_VER)}</span><span data-live-release-date></span></p>
        </div>
        <div class="flex flex-col gap-3">
          <h3 class="text-xs font-semibold uppercase tracking-widest text-ink">Product</h3>
          <ul class="flex flex-col gap-2.5 list-none p-0 m-0 text-sm">
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/downloads/">Downloads</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/protocols/">Protocols</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/locations/">Locations</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/bypass/">Bypass List</a></li>
          </ul>
        </div>
        <div class="flex flex-col gap-3">
          <h3 class="text-xs font-semibold uppercase tracking-widest text-ink">Transparency</h3>
          <ul class="flex flex-col gap-2.5 list-none p-0 m-0 text-sm">
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/status/">System Status</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/changelog/">Changelog</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/privacy/">Privacy Policy</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/about/">About</a></li>
          </ul>
        </div>
        <div class="flex flex-col gap-3">
          <h3 class="text-xs font-semibold uppercase tracking-widest text-ink">Resources</h3>
          <ul class="flex flex-col gap-2.5 list-none p-0 m-0 text-sm">
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/faq/">FAQ</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/api/changelog.xml">Atom Feed</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="/myip/">MyIP Diagnostic</a></li>
            <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="https://github.com/TernuxPJ/OryvexVirtualVP/releases" rel="noopener noreferrer">GitHub Releases</a></li>
          </ul>
        </div>
      </div>
      <div class="mt-12 flex flex-wrap items-center justify-between gap-4 border-t border-ring-subtle pt-6 text-xs text-muted">
        <span>© ${BUILD_DATE.slice(0, 4)} OryvexVPN</span>
        <span>Ink Obsidian &amp; Royal Blue · Zero Trackers</span>
      </div>
    </div>
  </footer>`;
}

function renderLayout({ title, description, urlPath, bodyHtml, breadcrumbs = null, extraJsonLd = [], noindex = false, stickyDl = false }) {
  const canonical = `${ORIGIN}${urlPath}`;
  const ogImg = `${ORIGIN}/assets/icons/og-default.png`;
  const jsonLdBlocks = [
    {
      '@context': 'https://schema.org',
      '@type': 'Organization',
      name: 'OryvexVPN',
      url: ORIGIN,
      logo: `${ORIGIN}/assets/icons/icon-512.png`,
      sameAs: ['https://github.com/TernuxPJ/OryvexVPN'],
    },
    {
      '@context': 'https://schema.org',
      '@type': 'WebSite',
      name: 'OryvexVPN',
      url: ORIGIN,
    },
    ...extraJsonLd,
  ];
  if (breadcrumbs && breadcrumbs.length >= 2) {
    jsonLdBlocks.push({
      '@context': 'https://schema.org',
      '@type': 'BreadcrumbList',
      itemListElement: breadcrumbs.map((c, idx) => ({
        '@type': 'ListItem',
        position: idx + 1,
        name: c.label,
        item: `${ORIGIN}${c.href}`,
      })),
    });
  }
  const ldScript = jsonLdBlocks
    .map((obj) => `<script type="application/ld+json">${JSON.stringify(obj).replace(/</g, '\\u003c')}</script>`)
    .join('\n  ');

  const stickyBar = stickyDl
    ? `<div class="fixed inset-x-0 bottom-0 z-40 flex items-center justify-between gap-3 border-t border-line bg-surface-1 px-4 py-3 backdrop-blur-xl md:hidden"><span class="text-sm text-ink-2">OryvexVPN <strong class="font-mono text-ink" data-live-version>${esc(LIVE_VER)}</strong></span><a class="btn btn-primary btn-sm" href="/downloads/">Download</a></div>`
    : '';

  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
  <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
  <meta http-equiv="Pragma" content="no-cache">
  <meta http-equiv="Expires" content="0">
  <title>${esc(title)}</title>
  <meta name="description" content="${esc(description)}">
  ${noindex ? '<meta name="robots" content="noindex, nofollow">' : `<link rel="canonical" href="${esc(canonical)}">`}
  <meta name="theme-color" content="#08080a" media="(prefers-color-scheme: dark)">
  <meta name="theme-color" content="#f4f5f9" media="(prefers-color-scheme: light)">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="OryvexVPN">
  <meta property="og:title" content="${esc(title)}">
  <meta property="og:description" content="${esc(description)}">
  <meta property="og:url" content="${esc(canonical)}">
  <meta property="og:image" content="${esc(ogImg)}">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="${esc(title)}">
  <meta name="twitter:description" content="${esc(description)}">
  <meta name="twitter:image" content="${esc(ogImg)}">
  <link rel="manifest" href="/site.webmanifest">
  <link rel="icon" type="image/png" sizes="192x192" href="/assets/icons/icon-192.png">
  <link rel="apple-touch-icon" sizes="180x180" href="/assets/icons/icon-180.png">
  <link rel="alternate" type="application/atom+xml" title="OryvexVPN Changelog" href="/api/changelog.xml">
  <link rel="preload" as="font" type="font/woff2" href="/assets/fonts/Inter-Regular.woff2" crossorigin>
  <link rel="preload" as="font" type="font/woff2" href="/assets/fonts/InterDisplay-Bold.woff2" crossorigin>
  <script src="/theme-init.js?v=${themeInitHash}"></script>
  <link rel="stylesheet" href="${cssHref}">
  ${ldScript}
</head>
<body${stickyDl ? ' class="has-sticky-dl"' : ''}>
  ${renderHeader(urlPath)}
  <main id="main-content" class="min-h-[60vh]">
    ${renderBreadcrumbs(breadcrumbs)}
    ${bodyHtml}
  </main>
  ${stickyBar}
  ${renderFooter()}
  <div id="ox-live" class="sr-only" aria-live="polite"></div>
  <div id="ox-toast" class="ox-toast" role="status" aria-live="polite"></div>
  <script defer src="${jsHref}"></script>
</body>
</html>
`;
}

function renderFlowSvg(steps) {
  const items = (Array.isArray(steps) ? steps : []).map((label, i, arr) => {
    const node = `<div class="flow-node"><span class="flow-node-label">${esc(label)}</span></div>`;
    if (i >= arr.length - 1) return node;
    const arrow = `<span class="flow-arrow" aria-hidden="true"><svg class="h-4 w-4 rotate-90 md:rotate-0" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14"/><path d="m13 6 6 6-6 6"/></svg></span>`;
    return node + arrow;
  });
  return `<div class="flow-diagram" role="img" aria-label="Traffic flow: ${esc((steps || []).join(' to '))}"><div class="flow-track">${items.join('')}</div></div>`;
}

function renderWorldMapShell() {
  return `
    <div class="rounded-card border border-line bg-surface-1 p-4 sm:p-6" data-reveal>
      <div class="mb-4 flex flex-wrap items-center justify-between gap-3">
        <div class="flex flex-wrap items-center gap-2" role="group" aria-label="Zoom map region">
          <button type="button" class="map-reg-btn" data-map-region="all" aria-pressed="true">All (<span id="ox-map-all-count">…</span>)</button>
          <button type="button" class="map-reg-btn" data-map-region="americas" aria-pressed="false">Americas</button>
          <button type="button" class="map-reg-btn" data-map-region="europe" aria-pressed="false">Europe</button>
          <button type="button" class="map-reg-btn" data-map-region="asia" aria-pressed="false">Asia-Pacific</button>
          <button type="button" class="map-reg-btn" data-map-region="africa" aria-pressed="false">Africa</button>
        </div>
        <span class="t-cap">Marker size scales with live relay count</span>
      </div>
      <div class="relative w-full overflow-hidden rounded-ctrl border border-ring-subtle bg-surface-2">
        <svg class="block w-full h-auto" viewBox="0 0 1000 500" role="img" aria-label="Interactive Towix exit country map">
          <g id="ox-map-group" class="map-group">
            ${WORLD_MAP_PATHS}
            <g id="ox-map-dots"></g>
          </g>
        </svg>
      </div>
      <div class="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-ctrl border border-ring-subtle bg-surface-1 px-4 py-3">
        <div class="flex flex-wrap items-baseline gap-1.5">
          <strong id="ox-map-name" class="text-sm font-semibold text-ink">Loading live Towix exits…</strong>
          <span id="ox-map-meta" class="t-small"></span>
        </div>
        <a id="ox-map-link" class="btn btn-secondary btn-sm" href="/locations/">Browse directory →</a>
      </div>
    </div>`;
}

// === 1. HOME PAGE (/) ===
function buildHome() {
  const bodyHtml = `
    <section class="relative overflow-hidden pt-12 pb-16 sm:pt-16 sm:pb-24 lg:pt-20">
      <div class="wrap relative">
        <div class="mx-auto flex max-w-3xl flex-col items-center text-center">
          <h1 class="font-display text-4xl sm:text-5xl lg:text-[3.75rem] font-bold tracking-tight leading-[1.06] text-ink text-balance" dir="auto">
            <span data-setting="hero_title">The free VPN to take control of</span>
            <span class="text-brand-ink" data-setting="hero_accent">your online world</span>
          </h1>
          <p class="mt-5 max-w-2xl text-base sm:text-lg lg:text-xl leading-relaxed text-ink-2" data-setting="hero_subtitle" dir="auto">Join users worldwide protecting their privacy and accessing an open internet with ${protocols.length} adaptive engines — fast, private, and 100% free.</p>

          <div class="mt-8 flex flex-wrap items-center justify-center gap-4">
            <a id="ox-hero-dl" class="btn btn-primary btn-lg" href="/downloads/">Get Oryvex VPN</a>
            <a class="inline-flex min-h-[44px] items-center gap-1.5 rounded-pill px-4 py-2 text-sm sm:text-base font-semibold text-brand-ink no-underline transition-all duration-200 hover:bg-brand-wash" href="/protocols/">Explore Protocols <span aria-hidden="true">→</span></a>
          </div>
          <p id="ox-hero-os-note" class="mt-4 text-xs sm:text-sm font-medium text-muted">100% Free · Zero Logs · No Account Required · Release <span class="font-mono text-brand-ink" data-live-version>${esc(LIVE_VER)}</span></p>

          <div class="mt-10 grid w-full max-w-3xl grid-cols-1 gap-3 sm:grid-cols-3 text-left">
            <div class="flex items-center gap-3.5 rounded-card border border-line bg-surface-1 px-4 py-3.5 transition-all duration-300 hover:border-brand-border">
              <div class="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-brand-border bg-brand-wash text-center font-mono text-[0.65rem] font-bold leading-tight text-brand-ink" aria-hidden="true">SHA<br>256</div>
              <div class="flex flex-col text-xs leading-snug">
                <span class="text-muted">Signed &amp; verifiable</span>
                <strong class="text-sm font-semibold text-ink" data-setting="trust_1">Verified Builds</strong>
              </div>
            </div>
            <div class="flex items-center gap-3.5 rounded-card border border-line bg-surface-1 px-4 py-3.5 transition-all duration-300 hover:border-brand-border">
              <div class="flex flex-wrap gap-1 shrink-0 max-w-[82px]" aria-hidden="true">
                <span class="rounded-md bg-surface-2 px-1.5 py-0.5 font-mono text-[0.62rem] font-semibold text-ink-2">WG</span>
                <span class="rounded-md bg-surface-2 px-1.5 py-0.5 font-mono text-[0.62rem] font-semibold text-ink-2">MASQUE</span>
                <span class="rounded-md bg-brand-wash px-1.5 py-0.5 font-mono text-[0.62rem] font-semibold text-brand-ink border border-brand-border">DPI v2</span>
              </div>
              <div class="flex flex-col text-xs leading-snug">
                <strong class="text-sm font-semibold text-ink" data-setting="trust_2">${protocols.length} Adaptive Engines</strong>
                <span class="text-muted">Built for hostile networks</span>
              </div>
            </div>
            <div class="flex items-center gap-3.5 rounded-card border border-line bg-surface-1 px-4 py-3.5 transition-all duration-300 hover:border-brand-border">
              <div class="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-ok-border bg-ok-wash text-center font-mono text-[0.65rem] font-bold leading-tight text-ok-ink" aria-hidden="true">0<br>LOGS</div>
              <div class="flex flex-col text-xs leading-snug">
                <strong class="text-sm font-semibold text-ink" data-setting="trust_3">Zero Third-Party Trackers</strong>
                <span class="text-muted">Windows &amp; Android clients</span>
              </div>
            </div>
          </div>
        </div>

        <div class="relative mx-auto mt-12 sm:mt-16 max-w-5xl rounded-hero border border-line bg-surface-1 p-2 sm:p-3 shadow-elev-2" aria-label="OryvexVPN protected connection preview">
          <div class="relative overflow-hidden rounded-[20px]">
            <img class="block w-full h-auto object-cover" src="/assets/images/hero-showcase.webp" alt="OryvexVPN smartphone protected shield over global network map" width="1600" height="900">
          </div>

          <div class="mt-3 grid grid-cols-1 gap-3 sm:mt-0 sm:block">
            <div class="sm:absolute sm:top-6 sm:left-6 z-10 w-full sm:w-72 rounded-card border border-line bg-surface-1 p-4 shadow-elev-1">
              <div class="flex items-center justify-between gap-2 text-xs font-semibold text-ink-2">
                <span>Oryvex Shield · Auto Engine</span>
                <span class="inline-flex items-center gap-1 rounded-pill border border-ok-border bg-ok-wash px-2 py-0.5 text-[0.7rem] font-bold text-ok-ink">On ›</span>
              </div>
              <div class="mt-3 grid grid-cols-3 gap-2 border-t border-ring-subtle pt-3 text-center">
                <div><strong class="block font-display text-lg font-bold text-ink">${protocols.length}</strong><span class="text-[0.68rem] text-muted">Engines ready</span></div>
                <div><strong id="ox-stat-countries" class="block font-display text-lg font-bold text-brand-ink">50+</strong><span class="text-[0.68rem] text-muted">Exit countries</span></div>
                <div><strong class="block font-display text-lg font-bold text-ok-ink">0</strong><span class="text-[0.68rem] text-muted">Trackers</span></div>
              </div>
            </div>

            <div class="sm:absolute sm:bottom-6 sm:right-6 z-10 flex items-center gap-3 rounded-card border border-brand-border bg-surface-1 px-4 py-3 shadow-elev-1">
              <div class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-brand font-mono text-xs font-bold text-white shadow-sm" aria-hidden="true">VPN</div>
              <div class="flex flex-col leading-tight">
                <strong class="text-sm font-semibold text-ink">Protected Route</strong>
                <span id="ox-home-exits-inline" class="font-mono text-xs text-brand-ink">MASQUE · HTTP/3</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <section class="py-10 sm:py-14 border-y border-ring-subtle bg-surface-1" data-reveal>
      <div class="wrap text-center">
        <p class="t-cap mb-5">Secure every connection</p>
        <div class="flex items-center justify-start sm:justify-center gap-2.5 overflow-x-auto pb-2 sm:flex-wrap sm:overflow-visible" role="group" aria-label="Supported platforms and routing engines">
          <button type="button" class="pv-plat-btn" data-platform-btn aria-pressed="true" data-platform-desc="Native Windows 10/11 (x64) installer with WinTUN, Rust core, and C11 DPI Bypass v2.">
            <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M3 5.5 10.5 4.4v7.1H3V5.5zm8.6-1.3L21 3v8.5h-9.4V4.2zM3 12.6h7.5v7.1L3 18.6v-6zm8.6 0H21V21l-9.4-1.3v-7.1z"/></svg>
            <span>Windows</span>
          </button>
          <button type="button" class="pv-plat-btn" data-platform-btn aria-pressed="false" data-platform-desc="Full-device Android 7.0+ VPN app with per-app split tunneling, global .ir whitelisting, and Auto or country-level Towix exits.">
            <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M17.6 9.5 19.3 6.6a.5.5 0 0 0-.9-.5l-1.7 3a9.8 9.8 0 0 0-9.4 0l-1.7-3a.5.5 0 0 0-.9.5l1.7 2.9A8.5 8.5 0 0 0 3 16h18a8.5 8.5 0 0 0-3.4-6.5zM9 13.5a1 1 0 1 1 0-2 1 1 0 0 1 0 2zm6 0a1 1 0 1 1 0-2 1 1 0 0 1 0 2z"/></svg>
            <span>Android</span>
          </button>
          ${protocols
            .slice(0, 8)
            .map(
              (p) =>
                `<button type="button" class="pv-plat-btn" data-platform-btn aria-pressed="false" data-platform-desc="${esc(p.description)}"><img src="/assets/protocols/${p.icon}" alt="" width="26" height="26"><span>${esc(p.name)}</span></button>`
            )
            .join('')}
        </div>
        <p id="ox-platform-note" class="mx-auto mt-4 max-w-2xl text-sm text-ink-2">Native Windows 10/11 (x64) installer with WinTUN, Rust core, and C11 DPI Bypass v2.</p>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-reveal>
      <div class="wrap">
        <div class="mx-auto mb-12 max-w-2xl text-center">
          <h2 class="t-h2 sm:text-4xl">Expose nothing. Access everything.</h2>
          <p class="t-lead mx-auto mt-3">Shield personal information, dodge deep packet inspection, and explore the internet on your terms.</p>
        </div>
        <div class="grid grid-cols-1 gap-6 md:grid-cols-3">
          <article class="group relative flex min-h-[380px] sm:min-h-[420px] flex-col justify-end overflow-hidden rounded-card border border-line bg-surface-1 p-6 shadow-elev-1 transition-colors duration-150 hover:border-line-strong">
            <img class="absolute inset-0 h-full w-full object-cover" src="/assets/images/feature-browse.webp" alt="Private smartphone browsing in low light" width="960" height="1280" loading="lazy">
            <div class="pointer-events-none absolute inset-0 bg-[#08080a]/65" aria-hidden="true"></div>
            <div class="relative z-10 flex flex-col gap-2">
              <h3 class="font-display text-xl font-bold text-white">Browse without being watched</h3>
              <p class="text-sm leading-relaxed text-slate-200">Stop trackers, ISPs, and intrusive network filters from following your every move and profiling your traffic.</p>
            </div>
          </article>
          <article class="group relative flex min-h-[380px] sm:min-h-[420px] flex-col justify-end overflow-hidden rounded-card border border-line bg-surface-1 p-6 shadow-elev-1 transition-colors duration-150 hover:border-line-strong">
            <img class="absolute inset-0 h-full w-full object-cover" src="/assets/images/feature-security.webp" alt="Translucent royal blue sapphire cryptographic shield" width="960" height="1280" loading="lazy">
            <div class="pointer-events-none absolute inset-0 bg-[#08080a]/65" aria-hidden="true"></div>
            <div class="relative z-10 flex flex-col gap-2">
              <h3 class="font-display text-xl font-bold text-white">Stay safe from censorship</h3>
              <p class="text-sm leading-relaxed text-slate-200">Switch seamlessly across ${protocols.length} adaptive engines — including MASQUE HTTP/3, WireGuard, and local C11 DPI Bypass v2.</p>
            </div>
          </article>
          <article class="group relative flex min-h-[380px] sm:min-h-[420px] flex-col justify-end overflow-hidden rounded-card border border-line bg-surface-1 p-6 shadow-elev-1 transition-colors duration-150 hover:border-line-strong">
            <img class="absolute inset-0 h-full w-full object-cover" src="/assets/images/feature-access.webp" alt="Traveler connecting securely on a laptop in an evening lounge" width="960" height="1280" loading="lazy">
            <div class="pointer-events-none absolute inset-0 bg-[#08080a]/65" aria-hidden="true"></div>
            <div class="relative z-10 flex flex-col gap-2">
              <h3 class="font-display text-xl font-bold text-white">Access the open web anywhere</h3>
              <p class="text-sm leading-relaxed text-slate-200">Connect through 53+ Towix exit countries with Auto fastest-exit selection, global .ir whitelisting, and mirror-backed updates that keep working even when domains are throttled.</p>
            </div>
          </article>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-reveal>
      <div class="wrap">
        <div class="mx-auto mb-12 max-w-2xl text-center">
          <h2 class="t-h2 sm:text-4xl">Why choose Oryvex VPN</h2>
          <p class="t-lead mx-auto mt-3">Engineered for privacy, resilience, and freedom online — without accounts, paywalls, or trackers.</p>
        </div>
        <div class="grid grid-cols-1 items-center gap-8 lg:grid-cols-2">
          <div class="flex flex-col gap-3.5">
            <div class="pv-acc-item" data-pv-acc data-open="true">
              <button type="button" class="pv-acc-btn" aria-expanded="true">
                <span>Private by default</span>
                <span class="pv-acc-icon" aria-hidden="true"></span>
              </button>
              <div class="pv-acc-panel">
                OryvexVPN requires zero email address, zero account registration, and embeds zero third-party analytics SDKs. Every release is signed and verifiable via SHA-256 checksums.
              </div>
            </div>
            <div class="pv-acc-item" data-pv-acc data-open="false">
              <button type="button" class="pv-acc-btn" aria-expanded="false">
                <span>Free and community-first</span>
                <span class="pv-acc-icon" aria-hidden="true"></span>
              </button>
              <div class="pv-acc-panel">
                Built independently to keep internet access open for everyone on Windows and Android. No subscriptions, no artificial speed caps, and transparent public changelogs.
              </div>
            </div>
            <div class="pv-acc-item" data-pv-acc data-open="false">
              <button type="button" class="pv-acc-btn" aria-expanded="false">
                <span>Proven under pressure</span>
                <span class="pv-acc-icon" aria-hidden="true"></span>
              </button>
              <div class="pv-acc-panel">
                Instead of relying on a single easily blocked protocol, OryvexVPN races ${protocols.length} specialized routing engines — from local C11 DPI desync to HTTP/3 MASQUE, WireGuard, Fox Relay, Xray, and Towix Auto &amp; country exits, all with unified .ir &amp; custom domain whitelisting.
              </div>
            </div>
          </div>

          <div class="relative overflow-hidden rounded-hero border border-line bg-surface-1 p-2 shadow-elev-2">
            <img class="block w-full h-auto rounded-[20px] object-cover" src="/assets/images/why-privacy.webp" alt="Nine adaptive glass routing conduits converging into a royal blue optical core" width="1200" height="900" loading="lazy">
            <div class="absolute bottom-5 left-5 right-5 flex flex-wrap gap-3" aria-hidden="true">
              <div class="flex items-center gap-3 rounded-card border border-line bg-surface-1 px-4 py-2.5 shadow-elev-1">
                <div class="flex h-9 w-9 items-center justify-center rounded-xl bg-brand-wash text-brand-ink border border-brand-border">
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
                </div>
                <div class="leading-tight">
                  <strong class="block text-sm font-bold text-ink">${protocols.length} Engines</strong>
                  <span class="text-xs text-muted">Adaptive DPI Bypass</span>
                </div>
              </div>
              <div class="flex items-center gap-3 rounded-card border border-line bg-surface-1 px-4 py-2.5 shadow-elev-1">
                <div class="flex h-9 w-9 items-center justify-center rounded-xl bg-ok-wash text-ok-ink border border-ok-border">
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><path d="m5 5 14 14"/></svg>
                </div>
                <div class="leading-tight">
                  <strong class="block text-sm font-bold text-ink">0 Trackers</strong>
                  <span class="text-xs text-muted">No accounts or logs</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <section class="py-10 sm:py-14" data-reveal>
      <div class="wrap">
        <div class="grid grid-cols-2 gap-4 lg:grid-cols-4">
          <div class="card items-center text-center py-7"><div class="font-display text-3xl sm:text-4xl font-bold text-brand-ink" data-count-to="${protocols.length}">${protocols.length}</div><div class="t-small">Adaptive Routing Engines</div></div>
          <div class="card items-center text-center py-7"><div class="font-display text-3xl sm:text-4xl font-bold text-ink" data-live-countries-count>50+</div><div class="t-small">Towix Exit Countries</div></div>
          <div class="card items-center text-center py-7"><div class="font-display text-3xl sm:text-4xl font-bold text-ok-ink">0</div><div class="t-small">Logs &amp; Trackers</div></div>
          <div class="card items-center text-center py-7"><div id="ox-stat-relays" class="font-display text-3xl sm:text-4xl font-bold text-brand-ink"><span class="skel skel-num" aria-label="Loading"></span></div><div class="t-small">Active Exit Relays</div></div>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-reveal>
      <div class="wrap">
        <div class="mb-8 flex flex-wrap items-end justify-between gap-4">
          <div class="flex flex-col gap-2">
            <span class="t-cap">Interactive Protocol Showcase</span>
            <h2 class="t-h2">All ${protocols.length} engines, built for real networks</h2>
          </div>
          <a class="btn btn-ghost btn-sm" href="/protocols/">Full protocol index</a>
        </div>
        <div class="grid grid-cols-1 gap-6 lg:grid-cols-[290px_minmax(0,1fr)] items-start">
          <div class="flex flex-row lg:flex-col gap-1.5 overflow-x-auto lg:overflow-visible rounded-card border border-line bg-surface-1 p-2" role="tablist" aria-label="Protocol showcase">
            ${protocols
              .map(
                (p, idx) =>
                  `<button type="button" class="showcase-btn shrink-0 lg:shrink" role="tab" aria-selected="${idx === 0 ? 'true' : 'false'}" data-showcase-tab="${p.id}"><span class="inline-flex items-center gap-2.5"><img class="h-5 w-5 shrink-0" src="/assets/protocols/${p.icon}" alt="" width="22" height="22"><span>${esc(p.name)}</span></span><span class="hidden lg:inline text-[0.7rem] font-medium text-muted">${esc(p.category)}</span></button>`
              )
              .join('')}
          </div>
          <div>
            ${protocols
              .map(
                (p, idx) => `
              <article class="showcase-panel" role="tabpanel" data-showcase-panel="${p.id}"${idx === 0 ? '' : ' hidden'}>
                <div class="card-top">
                  <div class="proto-head">
                    <img class="proto-icon" src="/assets/protocols/${p.icon}" alt="" width="40" height="40">
                    <div><h3 class="t-h2">${esc(p.name)}</h3><span class="t-cap">${esc(String(p.category || '').toLowerCase() === String(p.hop || '').toLowerCase() ? p.category : `${p.category} · ${p.hop}`)}</span></div>
                  </div>
                  <a class="btn btn-primary btn-sm" href="/protocols/${p.id}/">Deep dive →</a>
                </div>
                <p class="t-lead">${esc(p.description)}</p>
                ${renderFlowSvg(p.topology || ['Device', p.name, 'Internet'])}
                <div class="rating-row">
                  <span class="pill">Speed: ${esc(p.speedRating)}</span>
                  <span class="pill pill-brand">Detection resistance: ${esc(p.stealthRating)}</span>
                  <a class="pill no-underline hover:border-brand-border hover:text-ink" href="/bypass/${p.id}/">Bypass compatibility →</a>
                </div>
              </article>`
              )
              .join('')}
          </div>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-reveal>
      <div class="wrap">
        <div class="mb-8 flex flex-wrap items-end justify-between gap-4">
          <div class="flex flex-col gap-2">
            <span class="t-cap">Towix Global Reach</span>
            <h2 class="t-h2">Explore <span class="text-brand-ink" data-live-countries-count>live</span> Towix exit countries</h2>
            <p class="t-small">Real-time exit directory hydrated directly from the OryvexVPN API.</p>
          </div>
          <a class="btn btn-ghost btn-sm" href="/locations/">All countries</a>
        </div>
        ${renderWorldMapShell()}
      </div>
    </section>

    <section class="py-16 sm:py-24" data-reveal>
      <div class="wrap">
        <div class="mb-8 flex flex-col gap-2">
          <span class="t-cap">Honest Comparison</span>
          <h2 class="t-h2">How OryvexVPN compares on verifiable architecture</h2>
        </div>
        <div class="card overflow-hidden p-0 sm:p-2">
          <table class="data-table">
            <thead><tr><th>Capability</th><th class="cmp-col-hi">OryvexVPN</th><th>Typical Single-Protocol VPN</th></tr></thead>
            <tbody>
              <tr><td data-label="Capability" class="font-medium text-ink">Adaptive Multi-Engine Switching</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ ${protocols.length} built-in engines</td><td data-label="Typical VPN" class="cmp-no">1–2 protocols</td></tr>
              <tr><td data-label="Capability" class="font-medium text-ink">Local C11 DPI Bypass (No Remote Hop)</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Built-in DPI Bypass v2</td><td data-label="Typical VPN" class="cmp-no">Not included</td></tr>
              <tr><td data-label="Capability" class="font-medium text-ink">Account / Email Required</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Zero account required</td><td data-label="Typical VPN" class="cmp-no">Email &amp; subscription required</td></tr>
              <tr><td data-label="Capability" class="font-medium text-ink">Mirror-Backed Updates</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Automatic GitHub mirror failover</td><td data-label="Typical VPN" class="cmp-no">Single domain only</td></tr>
              <tr><td data-label="Capability" class="font-medium text-ink">Verifiable SHA-256 Releases</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ SHA-256 verified builds</td><td data-label="Typical VPN" class="cmp-no">Unverified installers</td></tr>
            </tbody>
          </table>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-show="show_steps" data-reveal>
      <div class="wrap">
        <div class="mb-8 flex flex-col gap-2"><span class="t-cap">How it works</span><h2 class="t-h2">Connect in three clear steps</h2></div>
        <div class="grid grid-cols-1 gap-6 md:grid-cols-3">
          <article class="card"><span class="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-brand-border bg-brand-wash font-display text-base font-bold text-brand-ink">1</span><h3 class="t-h3">Install verified build</h3><p class="t-small">Download the Windows x64 installer or Android APK and verify its SHA-256 checksum.</p></article>
          <article class="card"><span class="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-brand-border bg-brand-wash font-display text-base font-bold text-brand-ink">2</span><h3 class="t-h3">Pick Auto or a specialized engine</h3><p class="t-small">Use Auto for parallel route racing, DPI Bypass v2 for local desync, Towix Core for Auto or country exits, and global Whitelist for direct .ir traffic.</p></article>
          <article class="card"><span class="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-brand-border bg-brand-wash font-display text-base font-bold text-brand-ink">3</span><h3 class="t-h3">Stay connected across blocks</h3><p class="t-small">Switch engines in one click when network conditions change, with live diagnostic logs built in.</p></article>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-show="show_about" data-reveal>
      <div class="wrap">
        <div class="mb-8 flex flex-col gap-2"><span class="t-cap">Architecture</span><h2 class="t-h2" data-setting="about_title" dir="auto">Engineered for hostile networks</h2></div>
        <div class="grid grid-cols-1 gap-6 md:grid-cols-3">
          <article class="card hover:border-line-strong" data-tilt><h3 class="t-h3" data-setting="about_card1_title" dir="auto">Multi-Engine Resilience</h3><p class="t-small" data-setting="about_card1_body" dir="auto">Instead of betting on one transport, OryvexVPN ships ${protocols.length} engines ranging from local C11 DPI desync to HTTP/3 MASQUE and onion routing.</p></article>
          <article class="card hover:border-line-strong" data-tilt><h3 class="t-h3" data-setting="about_card2_title" dir="auto">Mirror-Backed Delivery</h3><p class="t-small" data-setting="about_card2_body" dir="auto">Updates, notices, and exit directories fail over automatically to public mirrors if the primary domain is blocked or throttled.</p></article>
          <article class="card hover:border-line-strong" data-tilt><h3 class="t-h3" data-setting="about_card3_title" dir="auto">Verifiable &amp; Transparent</h3><p class="t-small" data-setting="about_card3_body" dir="auto">Every release publishes SHA-256 checksums, transparent changelogs, and zero third-party analytics SDKs.</p></article>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-show="show_marquee" aria-label="Supported services">
      <div class="wrap">
        <div class="mb-8 flex flex-wrap items-end justify-between gap-4">
          <div class="flex flex-col gap-2"><span class="t-cap">Compatibility</span><h2 class="t-h2">Tested across everyday services</h2></div>
          <a class="btn btn-ghost btn-sm" href="/bypass/">View full bypass list</a>
        </div>
      </div>
      <div class="marquee-wrap">
        <div id="ox-home-marquee-track" class="marquee-track" data-live-marquee>
          <span class="svc-chip"><span class="skel skel-pill" aria-label="Loading"></span></span>
        </div>
      </div>
    </section>

    <section class="py-12 sm:py-16" data-show="show_creator" data-reveal>
      <div class="wrap">
        <div class="card p-7 sm:p-10">
          <span class="t-cap">Creator</span>
          <h2 class="t-h2" data-setting="creator_name" dir="auto">Built by Muvixo</h2>
          <p class="t-lead" data-setting="creator_bio" dir="auto">Independent privacy engineering focused on reliable, privacy-first tools for users behind restrictive firewalls.</p>
          <div class="pt-2"><a class="btn btn-secondary btn-sm" href="/about/">Read the story</a></div>
        </div>
      </div>
    </section>

    <section class="py-16 sm:py-24" data-show="show_faq" data-reveal>
      <div class="wrap">
        <div class="mb-8 flex flex-wrap items-end justify-between gap-4">
          <div class="flex flex-col gap-2"><span class="t-cap">FAQ</span><h2 class="t-h2">Common questions</h2></div>
          <a class="btn btn-ghost btn-sm" href="/faq/">All FAQs</a>
        </div>
        <div id="ox-home-faq-list" class="faq-list" data-live-faqs-preview>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
        </div>
      </div>
    </section>

    <section class="py-12 sm:py-20">
      <div class="wrap">
        <div class="relative overflow-hidden rounded-hero border border-line bg-surface-1 p-8 sm:p-12">
          <div class="relative z-10 flex flex-col items-start justify-between gap-8 lg:flex-row lg:items-center">
            <div class="flex flex-col gap-2.5">
              <h2 class="t-h2 sm:text-4xl" data-setting="cta_title" dir="auto">Ready to connect without friction?</h2>
              <p class="t-lead" data-setting="cta_subtitle" dir="auto">Download the latest verified release for Windows 10/11 x64 or Android 7.0+.</p>
            </div>
            <div class="flex flex-wrap items-center gap-3">
              <a class="btn btn-primary btn-lg" href="/downloads/">Download Now</a>
              <a class="btn btn-ghost btn-lg" href="/status/">Check Status</a>
            </div>
          </div>
        </div>
      </div>
    </section>`;

  const r = routes.find((x) => x.id === 'home');
  outputs.set(
    'index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/',
      bodyHtml,
      stickyDl: true,
      extraJsonLd: [
        {
          '@context': 'https://schema.org',
          '@type': 'SoftwareApplication',
          name: 'OryvexVPN',
          operatingSystem: 'Windows 10, Windows 11, Android 7.0+',
          applicationCategory: 'SecurityApplication',
          offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
        },
      ],
    })
  );
}

// === 2. DOWNLOADS PAGE (/downloads/) ===
function buildDownloads() {
  const r = routes.find((x) => x.id === 'downloads');
  const bodyHtml = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-10 flex flex-col items-start gap-3">
          <span class="pill pill-brand"><span class="dot" aria-hidden="true"></span>Latest Release <span class="font-mono" data-live-version>${esc(LIVE_VER)}</span></span>
          <h1 class="t-h1">Download OryvexVPN</h1>
          <p class="t-lead">Official builds are published for Windows 10/11 (x64) and Android 7.0+ (ARM64 / universal APK). Checksums are provided separately so you can verify every binary.</p>
        </div>

        <div class="grid grid-cols-1 gap-6 md:grid-cols-2">
          <article class="card justify-between hover:border-brand-border">
            <div class="flex flex-col gap-3">
              <span class="t-cap">Desktop</span>
              <h2 class="t-h2">Windows 10 / 11 (x64)</h2>
              <p class="t-small">Native Windows installer with WinTUN / proxy integration, Rust core, and C11 DPI Bypass v2 engine.</p>
              <p id="ox-dl-win-meta" class="t-small mono"><span class="skel skel-line-sm" aria-label="Loading"></span></p>
            </div>
            <div class="pt-4">
              <a id="ox-dl-win" class="btn btn-primary w-full sm:w-auto" href="${esc(LIVE_WIN_URL)}" rel="noopener noreferrer">Download Windows Installer</a>
            </div>
          </article>
          <article class="card justify-between hover:border-brand-border">
            <div class="flex flex-col gap-3">
              <span class="t-cap">Mobile</span>
              <h2 class="t-h2">Android 7.0+ (APK)</h2>
              <p class="t-small">Full device VPN service with per-app split tunneling, global .ir direct routing, Towix Auto &amp; country exits, and automatic mirror update checks.</p>
              <p id="ox-dl-android-meta" class="t-small mono"><span class="skel skel-line-sm" aria-label="Loading"></span></p>
            </div>
            <div class="pt-4">
              <a id="ox-dl-android" class="btn btn-primary w-full sm:w-auto" href="${esc(LIVE_ANDROID_URL)}" rel="noopener noreferrer">Download Android APK</a>
            </div>
          </article>
        </div>
      </div>
    </section>

    <section class="py-10 sm:py-14">
      <div class="wrap">
        <div class="mb-6 flex flex-col gap-2">
          <span class="t-cap">Integrity</span>
          <h2 class="t-h2">Verify your download (SHA-256)</h2>
          <p class="t-small max-w-2xl">Checksum manifests are listed separately from installer buttons. Download the SHA-256 file below and compare it against your local binary.</p>
        </div>
        <div id="ox-checksum-list" class="flex flex-wrap gap-3">
          <a class="btn btn-ghost btn-sm" href="https://github.com/TernuxPJ/OryvexVirtualVP/releases/latest" rel="noopener noreferrer">View SHA-256 checksums on GitHub Releases</a>
        </div>
        <div class="mt-6 grid grid-cols-1 gap-6 md:grid-cols-2">
          <div class="card">
            <div class="code-head"><strong class="text-sm font-semibold text-ink">Windows PowerShell</strong><button type="button" class="btn btn-ghost btn-sm" data-copy="Get-FileHash .\\OryvexVPN-Setup-x64.exe -Algorithm SHA256">Copy</button></div>
            <pre class="code-block"><code>Get-FileHash .\\OryvexVPN-Setup-x64.exe -Algorithm SHA256</code></pre>
          </div>
          <div class="card">
            <div class="code-head"><strong class="text-sm font-semibold text-ink">Android / Termux / Linux</strong><button type="button" class="btn btn-ghost btn-sm" data-copy="sha256sum OryvexVPN-arm64-v8a.apk">Copy</button></div>
            <pre class="code-block"><code>sha256sum OryvexVPN-arm64-v8a.apk</code></pre>
          </div>
        </div>
      </div>
    </section>


    <section class="py-10 sm:py-14">
      <div class="wrap">
        <div class="mb-6 flex flex-col gap-2">
          <span class="t-cap">Oryvex Ecosystem</span>
          <h2 class="t-h2">All Oryvex Open-Source Repositories</h2>
          <p class="t-small max-w-2xl">Explore every standalone tool in the Oryvex privacy suite—each with automated multi-platform releases and zero telemetry.</p>
        </div>
        <div class="grid grid-cols-1 gap-5 md:grid-cols-3">
          <article class="card justify-between hover:border-brand-border">
            <div class="flex flex-col gap-2">
              <span class="t-cap">Flagship VPN</span>
              <h3 class="t-h3">OryvexVPN</h3>
              <p class="t-small">11 adaptive engines (Auto, WireGuard, MASQUE, MASQUE², Gool, Bypass, Veylo, Fox, Towix, Xray, Astral) for Windows &amp; Android.</p>
            </div>
            <div class="pt-4">
              <a class="btn btn-secondary btn-sm w-full" href="https://github.com/TernuxPJ/OryvexVirtualVP/releases" rel="noopener noreferrer">OryvexVPN Releases</a>
            </div>
          </article>
          <article class="card justify-between hover:border-brand-border">
            <div class="flex flex-col gap-2">
              <span class="t-cap">Desktop Core</span>
              <h3 class="t-h3">OryvexPulse</h3>
              <p class="t-small">Lightweight Rust desktop client combining MASQUE/WG/Gool/MIM with Astral Core country routing and instant Windows System Proxy.</p>
            </div>
            <div class="pt-4">
              <a class="btn btn-secondary btn-sm w-full" href="https://github.com/TernuxPJ/OryvexPulse/releases" rel="noopener noreferrer">OryvexPulse Releases</a>
            </div>
          </article>
          <article class="card justify-between hover:border-brand-border">
            <div class="flex flex-col gap-2">
              <span class="t-cap">SNI &amp; DPI Tool</span>
              <h3 class="t-h3">OryvexSNI</h3>
              <p class="t-small">Cross-platform Rust SNI spoofing &amp; DPI bypass toolkit with native Windows, Linux (x64 &amp; ARM64), and macOS builds.</p>
            </div>
            <div class="pt-4">
              <a class="btn btn-secondary btn-sm w-full" href="https://github.com/TernuxPJ/OryvexSNI/releases" rel="noopener noreferrer">OryvexSNI Releases</a>
            </div>
          </article>
        </div>
      </div>
    </section>

    <section class="py-10 sm:py-14">
      <div class="wrap">
        <div class="card">
          <h2 class="t-h2">System requirements &amp; older releases</h2>
          <table class="data-table">
            <thead><tr><th>Platform</th><th>Minimum OS</th><th>Architecture</th><th>Archive</th></tr></thead>
            <tbody>
              <tr><td data-label="Platform" class="font-medium text-ink">Windows</td><td data-label="Minimum OS">Windows 10 (1903+) / 11</td><td data-label="Architecture" class="mono">x86_64</td><td data-label="Archive"><a class="text-brand-ink hover:underline" href="/changelog/">Changelog &amp; history</a></td></tr>
              <tr><td data-label="Platform" class="font-medium text-ink">Android</td><td data-label="Minimum OS">Android 7.0 (API 24+)</td><td data-label="Architecture" class="mono">arm64-v8a / armeabi-v7a</td><td data-label="Archive"><a class="text-brand-ink hover:underline" href="https://github.com/TernuxPJ/OryvexVirtualVP/releases" rel="noopener noreferrer">All GitHub Releases</a></td></tr>
            </tbody>
          </table>
        </div>
      </div>
    </section>`;

  outputs.set(
    'downloads/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/downloads/',
      bodyHtml,
      stickyDl: true,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'Downloads', href: '/downloads/' }],
    })
  );
}

// === 3. PROTOCOLS INDEX + 11 DETAIL PAGES ===
function buildProtocols() {
  const r = routes.find((x) => x.id === 'protocols');
  const cards = protocols
    .map(
      (p) => `
      <a class="card card-link" href="/protocols/${p.id}/" data-proto-card data-search="${esc(`${p.name} ${p.category} ${p.hop} ${p.tagline} ${p.description}`)}">
        <div class="proto-head">
          <img class="proto-icon" src="/assets/protocols/${p.icon}" alt="" width="38" height="38" loading="lazy">
          <div>
            <h2 class="t-h3">${esc(p.name)}</h2>
            <span class="t-cap">${esc(String(p.category || '').toLowerCase() === String(p.hop || '').toLowerCase() ? p.category : `${p.category} · ${p.hop}`)}</span>
          </div>
        </div>
        <p class="t-small">${esc(p.description)}</p>
        <div class="rating-row">
          <span class="pill">Speed: ${esc(p.speedRating)}</span>
          <span class="pill pill-brand">Stealth: ${esc(p.stealthRating)}</span>
        </div>
      </a>`
    )
    .join('');

  const indexBody = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-8 flex flex-col gap-3">
          <span class="t-cap">Routing Engines</span>
          <h1 class="t-h1">All ${protocols.length} OryvexVPN Protocols</h1>
          <p class="t-lead">Ratings are qualitative indicators of typical behavior — not synthetic benchmarks. Open any protocol for its traffic flow diagram, strengths, limits, and recommended settings.</p>
        </div>
        <div class="field-wrap">
          <label class="field-label" for="proto-filter">Filter protocols</label>
          <input id="proto-filter" class="field-input" type="search" placeholder="Search by name, transport, or use case..." data-filter-input="[data-proto-card]" data-filter-empty="proto-empty">
        </div>
        <div class="grid grid-cols-1 gap-6 sm:grid-cols-2 lg:grid-cols-3">${cards}</div>
        <p id="proto-empty" class="t-small mt-6" hidden>No protocols match your filter.</p>
      </div>
    </section>`;

  outputs.set(
    'protocols/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/protocols/',
      bodyHtml: indexBody,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'Protocols', href: '/protocols/' }],
    })
  );

  for (const p of protocols) {
    const relatedCards = (p.related || [])
      .map((rid) => protocols.find((x) => x.id === rid))
      .filter(Boolean)
      .map(
        (rel) =>
          `<a class="card card-link" href="/protocols/${rel.id}/"><div class="proto-head"><img class="proto-icon" src="/assets/protocols/${rel.icon}" alt="" width="34" height="34" loading="lazy"><div><h3 class="t-h3">${esc(rel.name)}</h3><span class="t-cap">${esc(rel.hop)}</span></div></div><p class="t-small">${esc(rel.tagline)}</p></a>`
      )
      .join('');

    const detailBody = `
      <section class="py-10 sm:py-14">
        <div class="wrap">
          <div class="mb-10 flex flex-col gap-4">
            <div class="proto-head">
              <img class="proto-icon" src="/assets/protocols/${p.icon}" alt="" width="44" height="44">
              <div>
                <span class="t-cap">${esc(String(p.category || '').toLowerCase() === String(p.hop || '').toLowerCase() ? p.category : `${p.category} · ${p.hop}`)}</span>
                <h1 class="t-h1">${esc(p.name)}</h1>
              </div>
            </div>
            <p class="t-lead">${esc(p.tagline)}</p>
            <div class="flex flex-wrap items-center gap-2.5 pt-1">
              <span class="pill">Speed: ${esc(p.speedRating)}</span>
              <span class="pill pill-brand">Detection resistance: ${esc(p.stealthRating)}</span>
              <a class="btn btn-primary btn-sm" href="/downloads/">Use in OryvexVPN</a>
              <a class="btn btn-ghost btn-sm" href="/bypass/${p.id}/">View Bypass Compatibility</a>
            </div>
          </div>

          <div class="grid grid-cols-1 gap-6 md:grid-cols-2">
            <article class="card">
              <h2 class="t-h3">What it is</h2>
              <p class="text-sm sm:text-base leading-relaxed text-ink-2">${esc(p.description)}</p>
            </article>
            <article class="card">
              <h2 class="t-h3">Settings in the app</h2>
              <ul class="prose-list">${(p.appSettings || []).map((s) => `<li>${esc(s)}</li>`).join('')}</ul>
            </article>
          </div>
        </div>
      </section>

      <section class="py-10">
        <div class="wrap">
          <div class="mb-5 flex flex-col gap-1.5"><span class="t-cap">Packet Path</span><h2 class="t-h2">How ${esc(p.name)} routes traffic</h2></div>
          ${renderFlowSvg(p.topology || ['Device', p.name, 'Internet'])}
        </div>
      </section>

      <section class="py-10">
        <div class="wrap grid grid-cols-1 gap-6 md:grid-cols-2">
          <article class="card">
            <h2 class="t-h3 text-ok-ink">Best for</h2>
            <ul class="prose-list">${(p.bestFor || []).map((x) => `<li>${esc(x)}</li>`).join('')}</ul>
          </article>
          <article class="card">
            <h2 class="t-h3 text-warn-ink">Not ideal for</h2>
            <ul class="prose-list">${(p.notIdealFor || []).map((x) => `<li>${esc(x)}</li>`).join('')}</ul>
          </article>
        </div>
      </section>

      ${
        (p.faqs || []).length
          ? `<section class="py-10"><div class="wrap"><div class="mb-6"><h2 class="t-h2">${esc(p.name)} FAQ</h2></div><div class="faq-list">${p.faqs
              .map((f) => `<details class="faq-item"><summary>${esc(f.q)}</summary><div class="faq-body"><p>${esc(f.a)}</p></div></details>`)
              .join('')}</div></div></section>`
          : ''
      }

      <section class="py-10 sm:py-14">
        <div class="wrap">
          <div class="mb-6"><h2 class="t-h2">Related protocols</h2></div>
          <div class="grid grid-cols-1 gap-6 sm:grid-cols-2 lg:grid-cols-3">${relatedCards}</div>
        </div>
      </section>`;

    outputs.set(
      `protocols/${p.id}/index.html`,
      renderLayout({
        title: `${p.name} Protocol — OryvexVPN`,
        description: `${p.tagline}. ${p.description}`.slice(0, 158),
        urlPath: `/protocols/${p.id}/`,
        bodyHtml: detailBody,
        breadcrumbs: [
          { label: 'Home', href: '/' },
          { label: 'Protocols', href: '/protocols/' },
          { label: p.name, href: `/protocols/${p.id}/` },
        ],
      })
    );
  }
}

// === 4. LOCATIONS INDEX + PER-COUNTRY LIVE SHELLS ===
function buildLocations() {
  const r = routes.find((x) => x.id === 'locations');
  const exits = snapshot.exits || { countries: [] };

  const indexBody = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-8 flex flex-col items-start gap-3">
          <span id="ox-loc-summary" class="pill pill-brand"><span class="dot" aria-hidden="true"></span>Syncing live Towix exits…</span>
          <h1 class="t-h1">Towix Exit Directory</h1>
          <p class="t-lead">Live Towix exit countries and active relay counts fetched from the OryvexVPN API with automatic mirror fallback. Updated <span id="ox-loc-updated" class="mono">—</span>.</p>
        </div>
        <div class="field-wrap">
          <label class="field-label" for="loc-filter">Search exit countries</label>
          <input id="loc-filter" class="field-input" type="search" placeholder="e.g. Germany, Amsterdam, Tokyo..." data-filter-input="[data-loc-card]" data-filter-empty="loc-empty">
        </div>
        <div id="ox-loc-grid" class="grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3" data-live-locations>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
        </div>
        <p id="loc-empty" class="t-small mt-6" hidden>No exit countries match your search.</p>
      </div>
    </section>`;

  outputs.set(
    'locations/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/locations/',
      bodyHtml: indexBody,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'Locations', href: '/locations/' }],
    })
  );

  for (const c of exits.countries || []) {
    const slug = String(c.cc || '').toLowerCase();
    if (!slug) continue;
    const bodyHtml = `
      <section class="py-12 sm:py-16" data-live-country="${esc(slug)}">
        <div class="wrap">
          <div class="mb-8 flex flex-col items-start gap-3">
            <span id="ox-country-pill" class="pill pill-brand mono">${esc(c.cc)} · Syncing live relays…</span>
            <h1 class="t-h1">${esc(c.name)} Towix Exits</h1>
            <p class="t-lead">Live Towix Core exit availability for ${esc(c.name)} (<span id="ox-country-relay-count">—</span> active exit relays). Updated <span id="ox-country-updated" class="mono">—</span>.</p>
          </div>
          <div class="card">
            <h2 class="t-h3">How Towix Location &amp; Auto routing works</h2>
            <p class="t-small">Towix Core probes live exit relays in ${esc(c.name)} in parallel and automatically locks onto the lowest-latency circuit. Choose Auto to let Towix pick the best global exit, or enable Strict country mode in Settings → Towix to stay strictly inside ${esc(c.name)}.</p>
          </div>
        </div>
      </section>
      <section class="py-6 sm:py-10">
        <div class="wrap">
          <div class="card">
            <h2 class="t-h2">Exit Summary for ${esc(c.name)}</h2>
            <table class="data-table"><thead><tr><th>Location</th><th>Active Exit Relays</th></tr></thead><tbody id="ox-country-cities-body"><tr><td colspan="2"><span class="skel skel-line-sm" aria-label="Loading"></span></td></tr></tbody></table>
          </div>
        </div>
      </section>`;

    outputs.set(
      `locations/${slug}/index.html`,
      renderLayout({
        title: `${c.name} (${c.cc}) Towix Exits — OryvexVPN`,
        description: `Live Towix Core exit relays and Auto routing availability in ${c.name}.`,
        urlPath: `/locations/${slug}/`,
        bodyHtml,
        breadcrumbs: [
          { label: 'Home', href: '/' },
          { label: 'Locations', href: '/locations/' },
          { label: c.name, href: `/locations/${slug}/` },
        ],
      })
    );
  }
}

// === 5. BYPASS INDEX + 11 ROUTE PAGES ===
function buildBypass() {
  const r = routes.find((x) => x.id === 'bypass');

  function renderBypassPage(activeSlug, activeLabel, urlPath, title, desc, crumbs) {
    const tabs = BYPASS_ROUTES.map(
      (br) => `<a class="tab-link" href="/bypass/${br.slug}/"${br.slug === activeSlug ? ' aria-current="page"' : ''}>${esc(br.label)}</a>`
    ).join('');

    const bodyHtml = `
      <section class="py-12 sm:py-16">
        <div class="wrap">
          <div class="mb-8 flex flex-col gap-3">
            <span class="t-cap">Service Compatibility</span>
            <h1 class="t-h1">Bypass List — ${esc(activeLabel)}</h1>
            <p class="t-lead">Live per-route compatibility directory fetched directly from the OryvexVPN API.</p>
          </div>
          <nav class="tab-bar" aria-label="Bypass routes">${tabs}</nav>
          <div class="field-wrap">
            <label class="field-label" for="bypass-filter">Filter services</label>
            <input id="bypass-filter" class="field-input" type="search" placeholder="Search YouTube, Discord, Steam..." data-filter-input="[data-bypass-card]" data-filter-empty="bypass-empty">
          </div>
          <div id="ox-bypass-grid" class="grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3" data-bypass-route="${esc(activeLabel)}">
            <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
            <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
            <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          </div>
          <p id="bypass-empty" class="t-small mt-6" hidden>No services match your filter.</p>
        </div>
      </section>`;

    return renderLayout({ title, description: desc, urlPath, bodyHtml, breadcrumbs: crumbs });
  }

  outputs.set(
    'bypass/index.html',
    renderBypassPage('auto', 'Auto', '/bypass/', r.title, r.description, [
      { label: 'Home', href: '/' },
      { label: 'Bypass List', href: '/bypass/' },
    ])
  );

  for (const br of BYPASS_ROUTES) {
    outputs.set(
      `bypass/${br.slug}/index.html`,
      renderBypassPage(
        br.slug,
        br.label,
        `/bypass/${br.slug}/`,
        `${br.label} Bypass List — OryvexVPN`,
        `Verified service compatibility for the ${br.label} routing engine in OryvexVPN.`,
        [
          { label: 'Home', href: '/' },
          { label: 'Bypass List', href: '/bypass/' },
          { label: br.label, href: `/bypass/${br.slug}/` },
        ]
      )
    );
  }
}

// === 6. FAQ PAGE (/faq/) ===
function buildFaq() {
  const r = routes.find((x) => x.id === 'faq');
  const bodyHtml = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-8 flex flex-col gap-3">
          <span class="t-cap">Knowledge Base</span>
          <h1 class="t-h1">Frequently Asked Questions</h1>
          <p class="t-lead">Live answers synced from the OryvexVPN API.</p>
        </div>
        <div class="field-wrap">
          <label class="field-label" for="faq-filter">Search questions</label>
          <input id="faq-filter" class="field-input" type="search" placeholder="Search FAQ..." data-filter-input="[data-faq-card]" data-filter-empty="faq-empty">
        </div>
        <div id="ox-faq-list" class="faq-list" data-live-faqs>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
        </div>
        <p id="faq-empty" class="t-small mt-6" hidden>No FAQ entries match your search.</p>
      </div>
    </section>`;

  outputs.set(
    'faq/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/faq/',
      bodyHtml,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'FAQ', href: '/faq/' }],
    })
  );
}

// === 7. CHANGELOG (/changelog/) — 100% Live API ===
function buildChangelog() {
  const r = routes.find((x) => x.id === 'changelog');
  const bodyHtml = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-8 flex flex-wrap items-end justify-between gap-4">
          <div class="flex flex-col gap-2">
            <span class="t-cap">Release History</span>
            <h1 class="t-h1">Changelog</h1>
            <p class="t-lead">Live release timeline fetched directly from the OryvexVPN API.</p>
          </div>
          <a class="btn btn-secondary btn-sm" href="/api/changelog.xml">Atom Feed (XML)</a>
        </div>
        <div id="ox-changelog-list" class="timeline" data-live-changelogs>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line"></span></div>
        </div>
      </div>
    </section>`;

  outputs.set(
    'changelog/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/changelog/',
      bodyHtml,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'Changelog', href: '/changelog/' }],
    })
  );
}

// === 8. STATUS PAGE (/status/) ===
function buildStatus() {
  const r = routes.find((x) => x.id === 'status');
  const bodyHtml = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-8 flex flex-wrap items-end justify-between gap-4">
          <div class="flex flex-col items-start gap-2.5">
            <span id="ox-status-summary" class="pill"><span class="dot" aria-hidden="true"></span>Checking service status…</span>
            <h1 class="t-h1">System Status</h1>
            <p class="t-lead">Live operational health of OryvexVPN edge services. Auto-refreshes every 60 seconds.</p>
          </div>
          <div class="flex flex-col items-start sm:items-end gap-2">
            <button type="button" id="ox-status-recheck" class="btn btn-secondary">Recheck now</button>
            <p id="ox-status-updated" class="t-cap">Auto-refreshes every 60s</p>
          </div>
        </div>
        <div id="ox-status-grid" class="grid grid-cols-1 gap-6 md:grid-cols-2">
          <article class="card status-card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></article>
          <article class="card status-card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></article>
        </div>
        <details class="faq-item mt-8">
          <summary>How we check service health</summary>
          <div class="faq-body"><p class="t-small">Each component is probed live against the static edge API, Astral Core &amp; Towix jsDelivr mirrors, and GitHub Releases feed. Raw JSON is available at <a href="/api/health">/api/health</a>.</p></div>
        </details>
      </div>
    </section>`;

  outputs.set(
    'status/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/status/',
      bodyHtml,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'Status', href: '/status/' }],
    })
  );
}

// === 9. PRIVACY PAGE (/privacy/) ===
function buildPrivacy() {
  const r = routes.find((x) => x.id === 'privacy');
  const bodyHtml = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-10 flex flex-col gap-3">
          <span class="t-cap">Last updated ${esc(BUILD_DATE)}</span>
          <h1 class="t-h1">Privacy Policy</h1>
          <p class="t-lead">Plain-language summary: the OryvexVPN desktop and Android apps collect zero telemetry, zero browsing history, and zero third-party analytics. This website's Cloudflare Worker stores minimal operational security records in D1 with strict retention limits described below.</p>
        </div>
        <div class="grid grid-cols-1 gap-8 lg:grid-cols-[240px_minmax(0,1fr)] items-start">
          <aside class="card lg:sticky lg:top-24 p-5" aria-label="Table of contents">
            <strong class="text-xs font-semibold uppercase tracking-widest text-ink">Contents</strong>
            <ul class="mt-2 flex flex-col gap-2 list-none p-0 m-0 text-sm">
              <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="#client-app">1. OryvexVPN Client App</a></li>
              <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="#website-d1">2. Website &amp; Worker D1 Storage</a></li>
              <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="#retention">3. Automated Retention &amp; Cleanup</a></li>
              <li><a class="text-ink-2 no-underline transition-colors hover:text-brand-ink" href="#third-parties">4. Third-Party Services</a></li>
            </ul>
          </aside>
          <div class="flex flex-col gap-6">
            <section id="client-app" class="card scroll-mt-24">
              <h2 class="t-h2">1. OryvexVPN Client App</h2>
              <p class="text-sm sm:text-base leading-relaxed text-ink-2">OryvexVPN runs locally on Windows and Android. It does not require an account, does not embed analytics or advertising SDKs, and does not transmit your browsing history or DNS queries to Oryvex servers.</p>
              <p class="text-sm sm:text-base leading-relaxed text-ink-2">Periodic update, notice, and exit-directory checks make standard read-only HTTPS requests to <code>oryvex.top</code> (or the public GitHub mirror if unreachable).</p>
            </section>
            <section id="website-d1" class="card scroll-mt-24">
              <h2 class="t-h2">2. Website &amp; Worker D1 Storage</h2>
              <p class="text-sm sm:text-base leading-relaxed text-ink-2">To protect the website and download proxy from abuse, the Cloudflare Worker maintains minimal operational tables in Cloudflare D1 (verifiable in <code>schema.sql</code>):</p>
              <ul class="prose-list">
                <li><strong><code>traffic_ip_stats</code></strong>: Aggregated request counters, country/city edge metadata, and last-seen path per client IP for DDoS monitoring.</li>
                <li><strong><code>blocked_ips</code></strong>: Manually blocked abusive IP addresses until removed by an administrator.</li>
                <li><strong><code>rate_limits</code></strong>: Short-lived 15-minute buckets used to rate-limit failed admin login attempts across Worker isolates.</li>
                <li><strong><code>audit_logs</code></strong>: Administrative action logs (login, settings updates, cache purges) for the Admin Console.</li>
                <li><strong><code>live_viewers</code></strong>: Anonymous random session token (stored only in browser <code>sessionStorage</code>, zero IP address) to display the live online viewer count; automatically pruned after 5 minutes.</li>
              </ul>
            </section>
            <section id="retention" class="card scroll-mt-24">
              <h2 class="t-h2">3. Automated Retention &amp; Cleanup</h2>
              <p class="text-sm sm:text-base leading-relaxed text-ink-2">A scheduled Cloudflare Worker cron trigger runs daily at <code>03:00 UTC</code> to enforce automatic data retention:</p>
              <ul class="prose-list">
                <li><code>rate_limits</code> rows are purged as soon as their 15-minute window expires.</li>
                <li><code>traffic_ip_stats</code> rows older than <strong>30 days</strong> are permanently deleted.</li>
                <li><code>audit_logs</code> rows older than <strong>90 days</strong> are permanently deleted.</li>
              </ul>
            </section>
            <section id="third-parties" class="card scroll-mt-24">
              <h2 class="t-h2">4. Third-Party Services</h2>
              <p class="text-sm sm:text-base leading-relaxed text-ink-2">This website loads zero third-party scripts, zero remote fonts, and zero tracking pixels. Binary releases are mirrored via GitHub Releases.</p>
            </section>
          </div>
        </div>
      </div>
    </section>`;

  outputs.set(
    'privacy/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/privacy/',
      bodyHtml,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'Privacy Policy', href: '/privacy/' }],
    })
  );
}

// === 10. ABOUT PAGE (/about/) ===
function buildAbout() {
  const r = routes.find((x) => x.id === 'about');
  const bodyHtml = `
    <section class="py-12 sm:py-16">
      <div class="wrap">
        <div class="mb-10 flex flex-col gap-3">
          <span class="t-cap">About OryvexVPN</span>
          <h1 class="t-h1">Resilient access, engineered for reliability</h1>
          <p class="t-lead">OryvexVPN combines ${protocols.length} adaptive routing engines into a single Windows and Android client with mirror-backed delivery and verifiable builds.</p>
        </div>
        <div class="grid grid-cols-1 gap-6 md:grid-cols-3">
          <article class="card hover:border-line-strong"><h2 class="t-h3">No single point of failure</h2><p class="t-small">When one transport is throttled, users switch cleanly between WireGuard, MASQUE, MASQUE², Gool, DPI Bypass v2, Fox, Towix Core, and Xray.</p></article>
          <article class="card hover:border-line-strong"><h2 class="t-h3">Honest engineering</h2><p class="t-small">We publish real component health, real checksums, and candid descriptions of protocol trade-offs instead of synthetic benchmarks.</p></article>
          <article class="card hover:border-line-strong"><h2 class="t-h3">Offline-first design</h2><p class="t-small">Both the client and this website bundle their own fonts and icons with zero third-party CDNs or tracking SDKs.</p></article>
        </div>
      </div>
    </section>
    <section class="py-8 sm:py-14">
      <div class="wrap">
        <div class="card p-7 sm:p-10">
          <span class="t-cap">Creator</span>
          <h2 class="t-h2" data-setting="creator_name" dir="auto">Built by Muvixo</h2>
          <p class="t-lead" data-setting="creator_bio" dir="auto">Independent privacy engineering focused on reliable, privacy-first tools for users behind restrictive firewalls.</p>
          <div class="mt-2 flex flex-wrap gap-3">
            <a class="btn btn-primary" href="https://github.com/TernuxPJ/OryvexVirtualVP/releases" rel="noopener noreferrer">GitHub Releases</a>
            <a class="btn btn-ghost" href="/downloads/">Download Client</a>
          </div>
        </div>
      </div>
    </section>`;

  outputs.set(
    'about/index.html',
    renderLayout({
      title: r.title,
      description: r.description,
      urlPath: '/about/',
      bodyHtml,
      breadcrumbs: [{ label: 'Home', href: '/' }, { label: 'About', href: '/about/' }],
    })
  );
}

// === 11. WHATISMYIPADDRESS FULL DIAGNOSTIC SUITE (oryvex.top/myip/ & myip.oryvex.top — GitHub Pages, Zero Worker) ===
function buildMyIp() {
  const providersCatalog = {
    ok: true,
    service: 'WhatIsMyIPAddress',
    domain: 'https://oryvex.top',
    myip_domain: 'https://myip.oryvex.top',
    hosting: 'GitHub Pages (Zero Worker, Zero Server Logging)',
    creator: { name: 'Muvixo', account: '@TernuxPJ', license: 'MIT' },
    routes: [
      { route: '/myip/', type: 'Dashboard', description: 'Full interactive My IP, RDAP, DoH, JSON API, WebRTC & Latency suite' },
      { route: '/myip/api/', type: 'Interactive JSON', description: 'Live normalized JSON viewer for visitor IP (dual-stack, GeoIP, ASN, RDAP, Risk)' },
      { route: '/myip/api/?format=raw', type: 'Raw Browser JSON', description: 'Full-screen raw JSON output with zero UI chrome' },
      { route: '/myip/api/?ip=1.1.1.1', type: 'Parameterized', description: 'Normalized JSON report for any arbitrary IPv4 or IPv6 address' },
      { route: '/myip/api/providers.json', type: 'Static JSON (cURL-ready)', description: 'Machine-readable JSON catalog of all zero-key HTTPS CORS providers' }
    ],
    providers: [
      { id: 'seeip', name: 'SeeIP GeoIP', url: 'https://api.seeip.org/geoip', lookup_template: 'https://api.seeip.org/geoip/{ip}', cors: true, auth: 'none', features: ['ipv4', 'ipv6', 'geoip', 'asn'] },
      { id: 'ipquery', name: 'IPQuery (Geo & Risk)', url: 'https://api.ipquery.io/?format=json', lookup_template: 'https://api.ipquery.io/{ip}?format=json', cors: true, auth: 'none', features: ['geoip', 'asn', 'risk', 'vpn_detect'] },
      { id: 'ipwho', name: 'ipwho.is', url: 'https://ipwho.is/', lookup_template: 'https://ipwho.is/{ip}', cors: true, auth: 'none', features: ['geoip', 'asn', 'timezone'] },
      { id: 'freeipapi', name: 'FreeIPAPI', url: 'https://freeipapi.com/api/json', lookup_template: 'https://freeipapi.com/api/json/{ip}', cors: true, auth: 'none', features: ['geoip', 'proxy_detect'] },
      { id: 'geojs', name: 'GeoJS', url: 'https://get.geojs.io/v1/ip/geo.json', lookup_template: 'https://get.geojs.io/v1/ip/geo/{ip}.json', cors: true, auth: 'none', features: ['geoip', 'asn'] },
      { id: 'ipsb', name: 'IP.SB', url: 'https://api.ip.sb/geoip', cors: true, auth: 'none', features: ['geoip', 'asn'] },
      { id: 'countryis', name: 'Country.is', url: 'https://api.country.is/', cors: true, auth: 'none', features: ['country'] },
      { id: 'ipify_v4', name: 'ipify IPv4', url: 'https://api4.ipify.org?format=json', cors: true, auth: 'none', features: ['ipv4'] },
      { id: 'ipify_v6', name: 'ipify IPv6', url: 'https://api6.ipify.org?format=json', cors: true, auth: 'none', features: ['ipv6'] },
      { id: 'rdap', name: 'RDAP Bootstrap', url: 'https://rdap.org/ip/{ip}', cors: true, auth: 'none', features: ['rdap', 'cidr', 'registry'] },
      { id: 'cf_doh', name: 'Cloudflare DoH', url: 'https://cloudflare-dns.com/dns-query', cors: true, auth: 'none', features: ['doh', 'ptr', 'dns'] },
      { id: 'google_doh', name: 'Google DoH', url: 'https://dns.google/resolve', cors: true, auth: 'none', features: ['doh', 'dns'] }
    ]
  };

  const providersJson = JSON.stringify(providersCatalog, null, 2) + '\n';
  outputs.set('myip/api/providers.json', providersJson);
  outputs.set('api/providers.json', providersJson);

  const bodyHtml = `
    <section class="py-10 sm:py-14">
      <div class="wrap">
        <div class="mb-6 flex flex-col items-start gap-3">
          <span id="myip-status" class="pill pill-brand"><span class="dot" aria-hidden="true"></span>Checking connection…</span>
          <h1 class="t-h1">WhatIsMyIPAddress</h1>
          <p class="t-lead">Open-source, zero-tracker IPv4/IPv6, GeoIP, ASN, RDAP, DNS-over-HTTPS, WebRTC, and Live JSON API diagnostic suite hosted purely on GitHub Pages (zero Worker, zero logging).</p>
        </div>

        <div class="mb-8 flex flex-wrap gap-2" role="tablist" aria-label="Diagnostic tools">
          <button type="button" role="tab" data-myip-tab="myip" class="btn btn-primary text-xs sm:text-sm">My IP</button>
          <button type="button" role="tab" data-myip-tab="rdap" class="btn btn-secondary text-xs sm:text-sm">IP &amp; RDAP</button>
          <button type="button" role="tab" data-myip-tab="doh" class="btn btn-secondary text-xs sm:text-sm">DNS (DoH)</button>
          <button type="button" role="tab" data-myip-tab="api" class="btn btn-secondary text-xs sm:text-sm">API (JSON)</button>
          <button type="button" role="tab" data-myip-tab="latency" class="btn btn-secondary text-xs sm:text-sm">Latency</button>
          <button type="button" role="tab" data-myip-tab="creator" class="btn btn-secondary text-xs sm:text-sm">Creator</button>
        </div>

        <!-- TAB 1: MY IP DASHBOARD -->
        <div data-myip-panel="myip" class="flex flex-col gap-6">
          <div class="card items-start gap-5 border-line bg-surface-1 p-7 sm:p-10">
            <span class="t-cap">Public IP Address</span>
            <div id="myip-value" class="font-mono text-2xl sm:text-4xl lg:text-5xl font-bold tracking-tight text-ink break-all">Checking…</div>
            <div class="flex flex-wrap items-center gap-3 pt-1">
              <button type="button" id="myip-copy" class="btn btn-primary" data-copy="">Copy IP</button>
              <button type="button" id="myip-retry" class="btn btn-secondary">Recheck</button>
              <a id="api-raw-link" class="btn btn-ghost" href="/myip/api/?format=raw" target="_blank" rel="noopener noreferrer">Open Raw JSON ↗</a>
              <a class="btn btn-ghost" href="${ORIGIN}/downloads/">Download OryvexVPN</a>
            </div>
          </div>

          <div class="grid grid-cols-1 gap-6 md:grid-cols-2">
            <article class="card">
              <span class="t-cap">Location</span>
              <h2 class="t-h3">Country, City &amp; Coordinates</h2>
              <p id="myip-loc" class="font-display text-lg font-semibold text-ink">Loading…</p>
              <p id="myip-tz" class="t-small mono">Timezone: —</p>
            </article>
            <article class="card">
              <span class="t-cap">Network</span>
              <h2 class="t-h3">ISP / ASN &amp; Reverse PTR</h2>
              <p id="myip-net" class="font-display text-lg font-semibold text-ink">Loading…</p>
              <p id="myip-colo" class="t-small mono">PTR: —</p>
            </article>
            <article class="card">
              <span class="t-cap">Dual-Stack</span>
              <h2 class="t-h3">IPv4 &amp; IPv6 Detection</h2>
              <p id="myip-conn" class="font-display text-base font-semibold text-ink break-all">Loading…</p>
            </article>
            <article class="card">
              <span class="t-cap">Privacy &amp; WebRTC</span>
              <h2 class="t-h3">WebRTC Leak &amp; Client</h2>
              <p id="myip-webrtc" class="font-mono text-sm font-semibold text-brand-ink">Checking WebRTC…</p>
              <p id="myip-browser" class="t-small break-words">Loading…</p>
            </article>
          </div>
        </div>

        <!-- TAB 2: IP & RDAP LOOKUP -->
        <div data-myip-panel="rdap" hidden class="flex flex-col gap-5">
          <div class="card gap-4">
            <h2 class="t-h3">IP &amp; RDAP Registry Lookup</h2>
            <p class="t-small">Query any arbitrary IPv4 or IPv6 address for GeoIP, ASN, PTR, and official RDAP CIDR allocation.</p>
            <div class="flex flex-wrap gap-3">
              <input id="rdap-ip-input" type="text" placeholder="e.g. 1.1.1.1 or 2606:4700:4700::1111" class="flex-1 min-w-[220px] rounded-ctrl border border-line bg-surface-2 px-3.5 py-2.5 font-mono text-sm text-ink">
              <button type="button" id="rdap-run-btn" class="btn btn-primary">Lookup IP &amp; RDAP</button>
            </div>
            <p id="rdap-status" class="font-mono text-xs text-brand-ink">Ready.</p>
            <pre id="rdap-out" class="max-h-[420px] overflow-auto rounded-ctrl border border-line bg-surface-0 p-4 font-mono text-xs text-ink-2"></pre>
          </div>
        </div>

        <!-- TAB 3: DNS-OVER-HTTPS INSPECTOR -->
        <div data-myip-panel="doh" hidden class="flex flex-col gap-5">
          <div class="card gap-4">
            <h2 class="t-h3">DNS-over-HTTPS (DoH) Inspector</h2>
            <p class="t-small">Query live DNS records directly from Cloudflare DoH with automatic Google DoH fallback.</p>
            <div class="flex flex-wrap gap-3">
              <input id="doh-host-input" type="text" value="oryvex.top" placeholder="Domain name (e.g. oryvex.top)" class="flex-1 min-w-[200px] rounded-ctrl border border-line bg-surface-2 px-3.5 py-2.5 font-mono text-sm text-ink">
              <select id="doh-type-select" class="rounded-ctrl border border-line bg-surface-2 px-3 py-2.5 font-mono text-sm text-ink">
                <option value="A">A</option>
                <option value="AAAA">AAAA</option>
                <option value="CNAME">CNAME</option>
                <option value="MX">MX</option>
                <option value="TXT">TXT</option>
                <option value="NS">NS</option>
                <option value="SOA">SOA</option>
                <option value="CAA">CAA</option>
              </select>
              <button type="button" id="doh-run-btn" class="btn btn-primary">Resolve DoH</button>
            </div>
            <p id="doh-status" class="font-mono text-xs text-brand-ink">Ready.</p>
            <pre id="doh-out" class="max-h-[420px] overflow-auto rounded-ctrl border border-line bg-surface-0 p-4 font-mono text-xs text-ink-2"></pre>
          </div>
        </div>

        <!-- TAB 4: LIVE JSON API & STATIC ENDPOINTS -->
        <div data-myip-panel="api" hidden class="flex flex-col gap-6">
          <div class="card gap-4">
            <h2 class="t-h3">Live JSON API &amp; Static Endpoints</h2>
            <p class="t-small">Inspect your live normalized IP, GeoIP, ASN, RDAP, and risk payload as JSON, query any address via <code>?ip=</code>, open pure JSON via <code>?format=raw</code>, or fetch static provider metadata directly from GitHub Pages.</p>
            <div class="flex flex-wrap items-center gap-2.5">
              <input id="api-ip-input" type="text" placeholder="Optional IP (e.g. 1.1.1.1)" class="min-w-[190px] flex-1 rounded-ctrl border border-line bg-surface-2 px-3 py-2 font-mono text-xs text-ink">
              <button type="button" id="api-fetch-btn" class="btn btn-primary text-xs">Fetch JSON</button>
              <button type="button" id="api-myip-btn" class="btn btn-secondary text-xs">My IP</button>
              <button type="button" id="api-copy-btn" class="btn btn-secondary text-xs">Copy JSON</button>
              <button type="button" id="api-download-btn" class="btn btn-secondary text-xs">Download .json</button>
              <a id="api-providers-link" class="btn btn-ghost text-xs" href="/myip/api/providers.json" target="_blank" rel="noopener noreferrer">providers.json ↗</a>
            </div>
            <p id="myip-json-status" class="font-mono text-xs text-brand-ink">Loading JSON…</p>
            <pre id="myip-json-out" class="max-h-[460px] overflow-auto rounded-ctrl border border-line bg-surface-0 p-4 font-mono text-xs text-ink-2">{}</pre>
          </div>

          <div class="card gap-4">
            <h3 class="t-h3">Available GitHub Pages JSON Routes</h3>
            <div class="overflow-x-auto">
              <table class="w-full text-left text-xs sm:text-sm">
                <thead>
                  <tr class="border-b border-line text-muted">
                    <th class="py-2 pr-4 font-mono">Route</th>
                    <th class="py-2 pr-4">Type</th>
                    <th class="py-2">Description</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-line text-ink-2">
                  <tr><td class="py-2.5 pr-4 font-mono text-brand-ink">/myip/api/</td><td class="py-2.5 pr-4">Interactive JSON</td><td class="py-2.5">Live normalized JSON viewer for visitor IP (dual-stack, GeoIP, ASN, RDAP, Risk)</td></tr>
                  <tr><td class="py-2.5 pr-4 font-mono text-brand-ink">/myip/api/?format=raw</td><td class="py-2.5 pr-4">Raw Browser JSON</td><td class="py-2.5">Full-screen raw JSON output with zero UI chrome</td></tr>
                  <tr><td class="py-2.5 pr-4 font-mono text-brand-ink">/myip/api/?ip=1.1.1.1</td><td class="py-2.5 pr-4">Parameterized</td><td class="py-2.5">Normalized JSON report for any arbitrary IPv4 or IPv6 address</td></tr>
                  <tr><td class="py-2.5 pr-4 font-mono text-brand-ink">/myip/api/providers.json</td><td class="py-2.5 pr-4">Static JSON (cURL-ready)</td><td class="py-2.5">Direct machine-readable JSON catalog of all zero-key HTTPS CORS providers</td></tr>
                </tbody>
              </table>
            </div>
            <div class="grid grid-cols-1 gap-4 md:grid-cols-2 pt-2">
              <div class="rounded-ctrl border border-line bg-surface-2 p-3.5">
                <div class="mb-1.5 flex items-center justify-between gap-2">
                  <span class="text-xs font-semibold text-ink">cURL Static Providers Catalog</span>
                  <button type="button" data-copy-target="curl-providers-cmd" class="btn btn-ghost px-2 py-1 text-xs">Copy</button>
                </div>
                <code id="curl-providers-cmd" class="block break-all font-mono text-xs text-brand-ink">curl.exe -s "https://oryvex.top/myip/api/providers.json"</code>
              </div>
              <div class="rounded-ctrl border border-line bg-surface-2 p-3.5">
                <div class="mb-1.5 flex items-center justify-between gap-2">
                  <span class="text-xs font-semibold text-ink">cURL Direct Zero-Key Live IP JSON</span>
                  <button type="button" data-copy-target="curl-live-cmd" class="btn btn-ghost px-2 py-1 text-xs">Copy</button>
                </div>
                <code id="curl-live-cmd" class="block break-all font-mono text-xs text-brand-ink">curl.exe -s "https://api.seeip.org/geoip"</code>
              </div>
            </div>
          </div>
        </div>

        <!-- TAB 5: EDGE LATENCY -->
        <div data-myip-panel="latency" hidden class="flex flex-col gap-5">
          <div class="card gap-4">
            <div class="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h2 class="t-h3">Edge Latency &amp; Free Public APIs</h2>
                <p class="t-small">Live browser round-trip test across all zero-key HTTPS CORS providers.</p>
              </div>
              <button type="button" id="latency-run-btn" class="btn btn-primary text-xs sm:text-sm">Run Latency Test</button>
            </div>
            <div id="latency-list" class="grid grid-cols-1 gap-3 sm:grid-cols-2"></div>
          </div>
        </div>

        <!-- TAB 6: CREATOR & ABOUT -->
        <div data-myip-panel="creator" hidden class="flex flex-col gap-5">
          <div class="card gap-4">
            <h2 class="t-h3">About WhatIsMyIPAddress</h2>
            <p class="t-small">Open-source, zero-tracker IPv4/IPv6, GeoIP, ASN, RDAP, DNS-over-HTTPS, and WebRTC diagnostic suite hosted purely on GitHub Pages — zero Cloudflare Workers, zero server logging, self-hosted fonts and flags.</p>
            <div class="grid grid-cols-1 gap-4 sm:grid-cols-3 pt-2">
              <div class="rounded-ctrl border border-line bg-surface-2 p-4">
                <span class="t-cap">Creator</span>
                <p class="font-display text-base font-bold text-ink">Muvixo</p>
              </div>
              <div class="rounded-ctrl border border-line bg-surface-2 p-4">
                <span class="t-cap">GitHub Account</span>
                <p class="font-mono text-sm font-semibold text-brand-ink">@TernuxPJ</p>
              </div>
              <div class="rounded-ctrl border border-line bg-surface-2 p-4">
                <span class="t-cap">License</span>
                <p class="font-display text-base font-bold text-ink">MIT License</p>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>`;

  function renderMyIpPage(title, urlPath) {
    let html = renderLayout({
      title,
      description: 'Open-source, zero-tracker IPv4/IPv6, GeoIP, ASN, RDAP, DNS-over-HTTPS, WebRTC, and Live JSON API diagnostic suite on GitHub Pages.',
      urlPath,
      bodyHtml,
    });
    html = html
      .replaceAll('href="/downloads/"', `href="${ORIGIN}/downloads/"`)
      .replaceAll('href="/protocols/"', `href="${ORIGIN}/protocols/"`)
      .replaceAll('href="/locations/"', `href="${ORIGIN}/locations/"`)
      .replaceAll('href="/bypass/"', `href="${ORIGIN}/bypass/"`)
      .replaceAll('href="/changelog/"', `href="${ORIGIN}/changelog/"`)
      .replaceAll('href="/api/changelog.xml"', `href="${ORIGIN}/api/changelog.xml"`)
      .replaceAll('href="/status/"', `href="${ORIGIN}/status/"`)
      .replaceAll('href="/faq/"', `href="${ORIGIN}/faq/"`)
      .replaceAll('href="/about/"', `href="${ORIGIN}/about/"`)
      .replaceAll('href="/privacy/"', `href="${ORIGIN}/privacy/"`)
      .replaceAll('href="/"', `href="${ORIGIN}/"`)
      .replace('</body>', `  <script defer src="${myipJsHref}"></script>\n</body>`);
    return html;
  }

  outputs.set('myip/index.html', renderMyIpPage('WhatIsMyIPAddress — My IP, RDAP, DoH & JSON API · OryvexVPN', '/myip/'));
  outputs.set('myip/api/index.html', renderMyIpPage('Live JSON API — WhatIsMyIPAddress · OryvexVPN', '/myip/api/'));
}

// === 12. ERROR PAGES (404, 500, 503) ===
function buildErrorPages() {
  for (const [code, heading, desc] of [
    ['404', 'Page not found', 'The URL you requested does not exist on OryvexVPN or may have moved.'],
    ['500', 'Internal server error', 'The OryvexVPN edge worker encountered an unexpected error. Please retry shortly.'],
    ['503', 'Service temporarily unavailable', 'OryvexVPN is undergoing brief maintenance or experiencing elevated load. Please try again in a few minutes.'],
  ]) {
    const bodyHtml = `
      <section class="py-20 sm:py-28">
        <div class="wrap max-w-2xl">
          <div class="card items-start gap-4 p-8 sm:p-10">
            <span class="pill pill-warn mono">HTTP ${code}</span>
            <h1 class="t-h1">${esc(heading)}</h1>
            <p class="t-lead">${esc(desc)}</p>
            <div class="mt-2 flex flex-wrap gap-3">
              <a class="btn btn-primary" href="/">Back to Home</a>
              <a class="btn btn-secondary" href="/downloads/">Downloads</a>
              <a class="btn btn-ghost" href="/status/">System Status</a>
            </div>
          </div>
        </div>
      </section>`;
    outputs.set(
      `${code}.html`,
      renderLayout({
        title: `${code} — ${heading} · OryvexVPN`,
        description: desc,
        urlPath: `/${code}.html`,
        bodyHtml,
        noindex: true,
      })
    );
  }
}


// === 12B. STATIC GITHUB-REPO API & MIRROR FILES (ZERO WORKER COST) ===
function parseNoticeTxt(raw, type) {
  const text = String(raw || '').replace(/\r\n/g, '\n').trim();
  if (!text) return [];
  const entries = [];
  const blocks = text.split(/\n\s*\n+/);
  let idx = 1;
  for (const block of blocks) {
    const lines = block.split('\n').map((l) => l.trim()).filter(Boolean);
    if (!lines.length) continue;
    let first = lines[0];
    if (/^\d+\.$/.test(first) && lines.length > 1) {
      first = lines.slice(1).join(' ');
    } else {
      first = first.replace(/^\d+\.\s*/, '');
      if (lines.length > 1) first += ' ' + lines.slice(1).join(' ');
    }
    const colon = first.indexOf(':');
    const title = colon >= 0 ? first.slice(0, colon).trim() : type.toUpperCase();
    const body = colon >= 0 ? first.slice(colon + 1).trim() : first.trim();
    if (!body && !title) continue;
    entries.push({ id: `${type}-${idx++}`, type, title, body, enabled: 1 });
  }
  return entries;
}

function parseMaintenanceTxt(raw) {
  const text = String(raw || '').replace(/\r\n/g, '\n').trim();
  const statusMatch = text.match(/^\s*status\s*:\s*(on|off|true|false|1|0)\b/im);
  const st = statusMatch ? statusMatch[1].toLowerCase() : 'off';
  const active = st === 'on' || st === 'true' || st === '1';
  const rest = text.replace(/^\s*status\s*:[^\n]*\n*/im, '').trim();
  const lines = rest.split('\n').map((l) => l.trim()).filter(Boolean);
  let title = 'Scheduled Maintenance';
  let message = 'We are upgrading our infrastructure and will be back shortly.';
  if (lines.length >= 2 && lines[0].endsWith(':')) {
    title = lines[0].replace(/:+$/, '').trim() || title;
    message = lines.slice(1).join('\n').trim();
  } else if (lines.length >= 1) {
    message = lines.join('\n').trim();
  }
  return { ok: true, active, status: active ? 'on' : 'off', title, message };
}

function parseChangelogTxt(raw) {
  const text = String(raw || '').replace(/\r\n/g, '\n').trim();
  if (!text) return [];
  const entries = [];
  let cur = null;
  for (const rawLine of text.split('\n')) {
    const line = rawLine.trim();
    if (!line) continue;
    const hdr = line.match(/^\[v?([^\]]+)\]\s*(.*)$/);
    if (hdr) {
      if (cur) entries.push(cur);
      cur = { version: hdr[1].trim(), date: hdr[2].trim(), items: [] };
      continue;
    }
    if (cur) {
      const m = line.match(/^([+\-*!])\s+(.*)$/);
      cur.items.push(m ? { prefix: m[1], text: m[2].trim() } : { prefix: '+', text: line });
    }
  }
  if (cur) entries.push(cur);
  return entries;
}

function xmlEscape(s) {
  return String(s || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function buildStaticApiAndRepoMirror() {
  const repoRoot = path.resolve(ROOT, '..', '..');
  const readRepoFile = (rel, fallback = '') => {
    const p = path.join(repoRoot, rel);
    return fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : fallback;
  };

  // 1. Notices (/notice/{info,success,warn,error}.txt + /api/notices)
  const allNotices = [];
  for (const t of ['error', 'warn', 'info', 'success']) {
    const raw = readRepoFile(`notice/${t}.txt`, '');
    outputs.set(`notice/${t}.txt`, raw);
    allNotices.push(...parseNoticeTxt(raw, t));
  }
  outputs.set('api/notices', JSON.stringify({ ok: true, source: 'github-pages', notices: allNotices }, null, 2) + '\n');

  // 2. Maintenance (/maintenance/maintenance.txt + /api/maintenance)
  const rawMaint = readRepoFile(
    'maintenance/maintenance.txt',
    'status: off\n\nScheduled Maintenance:\nWe are upgrading our infrastructure and will be back shortly.\n'
  );
  const maintenance = parseMaintenanceTxt(rawMaint);
  outputs.set('maintenance/maintenance.txt', rawMaint);
  outputs.set('api/maintenance', JSON.stringify(maintenance, null, 2) + '\n');

  // 3. Changelogs (/changelogs/changelog.txt + /api/changelogs + /api/changelog.xml)
  const rawCl = readRepoFile('changelogs/changelog.txt', '');
  const parsedCl = parseChangelogTxt(rawCl);
  const changelogs = parsedCl.length ? parsedCl : (Array.isArray(snapshot.changelogs) ? snapshot.changelogs : []);
  outputs.set('changelogs/changelog.txt', rawCl);
  outputs.set('api/changelogs', JSON.stringify({ ok: true, source: 'github-pages', entries: changelogs }, null, 2) + '\n');

  const rssItems = changelogs
    .map((e) => {
      const desc = (e.items || []).map((i) => `${i.prefix || '+'} ${i.text || ''}`).join('\n');
      return `    <item>\n      <title>OryvexVPN v${xmlEscape(e.version)}</title>\n      <link>${ORIGIN}/changelog/</link>\n      <guid isPermaLink="false">oryvex-v${xmlEscape(e.version)}</guid>\n      <description>${xmlEscape(desc)}</description>\n    </item>`;
    })
    .join('\n');
  outputs.set(
    'api/changelog.xml',
    `<?xml version="1.0" encoding="UTF-8"?>\n<rss version="2.0">\n  <channel>\n    <title>OryvexVPN Changelog</title>\n    <link>${ORIGIN}/changelog/</link>\n    <description>Release history for OryvexVPN</description>\n${rssItems}\n  </channel>\n</rss>\n`
  );

  // 4. Release info (/api/release) — links straight to public Mirror GitHub Releases
  const snapRel = snapshot.release || {};
  const tag = String(snapRel.tag || '').trim();
  const mirrorRepo = 'TernuxPJ/OryvexVirtualVP';
  const releaseAssets = Array.isArray(snapRel.assets)
    ? snapRel.assets.map((a) => {
        const dlUrl =
          a.browser_download_url ||
          a.downloadUrl ||
          a.download_url ||
          (tag && a.name ? `https://github.com/${mirrorRepo}/releases/download/${tag}/${a.name}` : '');
        return {
          id: a.id || 0,
          name: a.name || '',
          size: a.size || 0,
          downloadUrl: dlUrl,
          download_url: dlUrl,
          browser_download_url: dlUrl,
        };
      })
    : [];
  const releaseObj = {
    ok: true,
    source: 'github-pages',
    tag,
    tag_name: tag,
    name: snapRel.name || (tag ? `OryvexVPN ${tag}` : 'OryvexVPN'),
    published_at: snapRel.publishedAt || snapshot.generated_at || '',
    html_url: tag ? `https://github.com/${mirrorRepo}/releases/tag/${tag}` : `${ORIGIN}/downloads/`,
    page_url: `${ORIGIN}/downloads/`,
    assets: releaseAssets,
  };
  outputs.set('api/release', JSON.stringify(releaseObj, null, 2) + '\n');

  // 5. Unified App Sync (/api/app-sync)
  const appSync = {
    ok: true,
    source: 'github-pages',
    updated_at: snapshot.generated_at || '',
    maintenance,
    notices: allNotices,
    release: releaseObj,
  };
  outputs.set('api/app-sync', JSON.stringify(appSync, null, 2) + '\n');

  // 6. Site Config & Bootstrap (/api/site-config, /api/boot, /api/bootstrap)
  const settings = {
    ...(snapshot.settings || {}),
    maintenance_enabled: maintenance.active ? '1' : '0',
    maintenance_title: maintenance.title,
    maintenance_message: maintenance.message,
  };
  const bootPayload = {
    ok: true,
    source: 'github-pages',
    settings,
    notices: allNotices,
    faqs: Array.isArray(snapshot.faqs) ? snapshot.faqs : [],
    changelogs,
    release: releaseObj,
    maintenance,
  };
  const bootJson = JSON.stringify(bootPayload, null, 2) + '\n';
  outputs.set('api/boot', bootJson);
  outputs.set('api/bootstrap', bootJson);
  outputs.set(
    'api/site-config',
    JSON.stringify({ ok: true, source: 'github-pages', settings, notices: allNotices, faqs: bootPayload.faqs }, null, 2) + '\n'
  );

  // 7. Static Health / Status (/api/health, /api/status)
  const healthJson =
    JSON.stringify(
      {
        ok: true,
        status: maintenance.active ? 'maintenance' : 'operational',
        mode: 'github-pages-static',
        myip: 'https://myip.oryvex.top',
        updated_at: snapshot.generated_at || '',
      },
      null,
      2
    ) + '\n';
  outputs.set('api/health', healthJson);
  outputs.set('api/status', healthJson);

  // 8. Personal Relay Worker Scripts (/fox-relay-worker.js, /towix-relay-worker.js, /api/relay/*)
  const foxWorker = readRepoFile('fox-relay/worker.js', '');
  if (foxWorker) {
    outputs.set('fox-relay-worker.js', foxWorker);
    outputs.set('api/relay/fox-worker.js', foxWorker);
  }
  const towixWorker = readRepoFile('towix-relay/worker.js', '');
  if (towixWorker) {
    outputs.set('towix-relay-worker.js', towixWorker);
    outputs.set('api/relay/towix-worker.js', towixWorker);
  }

  // 9. Towix Exits Mirror (/api/towix/exits, /api/tor/exits, /mirror/tor-exits-cities.json)
  const rawExits = readRepoFile('mirror/tor-exits-cities.json', '');
  if (rawExits) {
    outputs.set('api/towix/exits', rawExits);
    outputs.set('api/tor/exits', rawExits);
    outputs.set('mirror/tor-exits-cities.json', rawExits);
  }
}

// === 13. SITEMAP.XML & ROBOTS.TXT ===
function buildSeoFiles() {
  const urls = [...outputs.keys()]
    .filter((k) => k.endsWith('index.html') && k !== 'myip/index.html')
    .map((k) => (k === 'index.html' ? '/' : `/${k.replace(/index\.html$/, '')}`))
    .sort();

  const xml = `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls
    .map((u) => `  <url><loc>${ORIGIN}${u}</loc><lastmod>${BUILD_DATE}</lastmod></url>`)
    .join('\n')}\n</urlset>\n`;
  outputs.set('sitemap.xml', xml);

  const robots = `User-agent: *\nAllow: /\nDisallow: /admin\nDisallow: /admin/\nDisallow: /api/\nDisallow: /download/\n\nSitemap: ${ORIGIN}/sitemap.xml\n`;
  outputs.set('robots.txt', robots);
}

// Execute all builders
buildHome();
buildDownloads();
buildProtocols();
buildLocations();
buildBypass();
buildFaq();
buildChangelog();
buildStatus();
buildPrivacy();
buildAbout();
buildMyIp();
buildErrorPages();
buildStaticApiAndRepoMirror();
buildSeoFiles();

if (CHECK_MODE) {
  let diffs = 0;
  for (const [rel, content] of outputs.entries()) {
    const abs = path.join(PUB, rel);
    if (!fs.existsSync(abs) || fs.readFileSync(abs, 'utf8') !== content) {
      console.error(`[build:check] OUT OF DATE: public/${rel}`);
      diffs++;
    }
  }
  if (diffs > 0) {
    console.error(`[build:check] FAILED (${diffs} file(s) differ). Run: npm run build`);
    process.exit(1);
  }
  console.log(`[build:check] OK — all ${outputs.size} generated files match disk identically.`);
  process.exit(0);
}

// Clean old hashed CSS/JS before writing
for (const sub of ['assets/css', 'assets/js']) {
  const dir = path.join(PUB, sub);
  if (fs.existsSync(dir)) {
    for (const f of fs.readdirSync(dir)) {
      if (/^(?:site|myip)\.[a-f0-9]+\.(css|js)$/.test(f)) fs.unlinkSync(path.join(dir, f));
    }
  }
}

for (const obsolete of ['app.js', 'style.css']) {
  const p = path.join(PUB, obsolete);
  if (fs.existsSync(p)) fs.unlinkSync(p);
}

for (const [rel, content] of outputs.entries()) {
  const abs = path.join(PUB, rel);
  fs.mkdirSync(path.dirname(abs), { recursive: true });
  fs.writeFileSync(abs, content, 'utf8');
}

console.log(
  `[build] Generated ${outputs.size} files in public/ (Tailwind CSS: site.${cssHash}.css [${(minCss.length / 1024).toFixed(1)} KB], JS: site.${jsHash}.js [${(rawJs.length / 1024).toFixed(1)} KB], MyIP: myip.${myipJsHash}.js)`
);
