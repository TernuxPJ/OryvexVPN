#!/usr/bin/env node
/**
 * OryvexVPN Multi-Page Static Site Generator (Zero Dependencies)
 * Reads site-src/{data,css,js} and writes deterministic multi-page HTML + hashed CSS/JS
 * + CNAME + .nojekyll + sitemap + robots.txt into public/.
 *
 * Usage:
 *   node scripts/build-site.mjs          # build all files
 *   node scripts/build-site.mjs --check  # verify committed public/ matches generated output
 */
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SRC = path.join(ROOT, 'site-src');
const PUB = path.join(ROOT, 'public');
const CHECK_MODE = process.argv.includes('--check');
const ORIGIN = 'https://oryvex.top';

const routes = JSON.parse(fs.readFileSync(path.join(SRC, 'data', 'routes.json'), 'utf8'));
const protocols = JSON.parse(fs.readFileSync(path.join(SRC, 'data', 'protocols.json'), 'utf8'));
const snapshot = JSON.parse(fs.readFileSync(path.join(SRC, 'data', 'snapshot.json'), 'utf8'));

const BYPASS_ROUTES = [
  { slug: 'auto', label: 'Auto' },
  { slug: 'wireguard', label: 'WireGuard' },
  { slug: 'masque', label: 'MASQUE' },
  { slug: 'masque2', label: 'MASQUE2' },
  { slug: 'gool', label: 'Gool' },
  { slug: 'bypass', label: 'Bypass' },
  { slug: 'fox', label: 'Fox' },
  { slug: 'towix', label: 'Towix' },
  { slug: 'xray', label: 'Xray' },
];

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function minifyCss(css) {
  return css
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/\s+/g, ' ')
    .replace(/\s*([{}:;,>~])\s*/g, '$1')
    .replace(/;}/g, '}')
    .trim();
}

function shortHash(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex').slice(0, 10);
}

const rawCss =
  fs.readFileSync(path.join(SRC, 'css', 'tokens.css'), 'utf8') +
  '\n' +
  fs.readFileSync(path.join(SRC, 'css', 'site.css'), 'utf8') +
  '\n' +
  fs.readFileSync(path.join(SRC, 'css', 'alert.css'), 'utf8');
const minCss = minifyCss(rawCss) + '\n';
const cssHash = shortHash(minCss);
const cssHref = `/assets/css/site.${cssHash}.css`;

const rawJs =
  fs.readFileSync(path.join(SRC, 'js', 'alert.js'), 'utf8') +
  '\n' +
  fs.readFileSync(path.join(SRC, 'js', 'site.js'), 'utf8');
const jsHash = shortHash(rawJs);
const jsHref = `/assets/js/site.${jsHash}.js`;

const myipRawJs = fs.readFileSync(path.join(SRC, 'js', 'myip-page.js'), 'utf8');
const myipJsHash = shortHash(myipRawJs);
const myipJsHref = `/assets/js/myip.${myipJsHash}.js`;

const BUILD_DATE = new Date().toISOString().slice(0, 10);
const LIVE_VER = '…';

const outputs = new Map();
outputs.set(`assets/css/site.${cssHash}.css`, minCss);
outputs.set(`assets/js/site.${jsHash}.js`, rawJs);
outputs.set(`assets/js/myip.${myipJsHash}.js`, myipRawJs);
outputs.set('CNAME', 'oryvex.top\n');
outputs.set('.nojekyll', '');

function svgMoon() {
  return '<svg class="ic-moon" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>';
}
function svgSun() {
  return '<svg class="ic-sun" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>';
}
function svgMenu() {
  return '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M4 7h16M4 12h16M4 17h16"/></svg>';
}
function svgChevron() {
  return '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>';
}

function renderHeader(currentPath) {
  const cur = (p) => (currentPath === p ? ' aria-current="page"' : '');
  const curPrefix = (p) => (currentPath === p || currentPath.startsWith(p) ? ' aria-current="page"' : '');
  return `
  <a class="skip-link" href="#main-content">Skip to main content</a>
  <div id="ox-bar-slot" class="bar-slot"></div>
  <div id="ox-top-sentinel" aria-hidden="true"></div>
  <header class="site-header">
    <div class="wrap header-inner">
      <div class="header-brand">
        <a class="brand-link" href="/">
          <img class="brand-mark" src="/assets/icons/icon-192.png" alt="OryvexVPN" width="28" height="28">
          <span>Oryvex<span class="brand-vpn">VPN</span></span>
        </a>
        <span class="ver-badge" data-live-version>${esc(LIVE_VER)}</span>
      </div>
      <nav class="desktop-nav" aria-label="Primary">
        <div class="nav-drop" data-open="false">
          <button type="button" class="nav-trigger" aria-expanded="false" aria-haspopup="true">Product ${svgChevron()}</button>
          <div class="nav-menu">
            <a href="/protocols/"${curPrefix('/protocols/')}><strong>Protocols</strong><small>${protocols.length} adaptive routing engines</small></a>
            <a href="/locations/"${curPrefix('/locations/')}><strong>Locations</strong><small>Towix exit countries &amp; cities</small></a>
            <a href="/bypass/"${curPrefix('/bypass/')}><strong>Bypass List</strong><small>Per-engine service compatibility</small></a>
          </div>
        </div>
        <a class="nav-link" href="/downloads/"${cur('/downloads/')}>Downloads</a>
        <a class="nav-link" href="/changelog/"${cur('/changelog/')}>Changelog</a>
        <a class="nav-link" href="/status/"${cur('/status/')}>Status</a>
        <div class="nav-drop" data-open="false">
          <button type="button" class="nav-trigger" aria-expanded="false" aria-haspopup="true">More ${svgChevron()}</button>
          <div class="nav-menu">
            <a href="/about/"${cur('/about/')}><strong>About</strong><small>Architecture &amp; principles</small></a>
            <a href="/faq/"${cur('/faq/')}><strong>FAQ</strong><small>Common questions</small></a>
            <a href="/privacy/"${cur('/privacy/')}><strong>Privacy</strong><small>Data &amp; retention policy</small></a>
            <a href="https://myip.oryvex.top" rel="noopener noreferrer"><strong>MyIP Diagnostic</strong><small>Check exit IP &amp; ASN</small></a>
          </div>
        </div>
      </nav>
      <div class="header-actions">
        <button type="button" class="icon-btn" id="ox-theme-btn" aria-label="Toggle color theme">${svgSun()}${svgMoon()}</button>
        <a class="btn btn-primary btn-sm header-dl" href="/downloads/">Get Oryvex VPN</a>
        <button type="button" class="icon-btn menu-btn" id="ox-menu-btn" aria-label="Open menu" aria-expanded="false" aria-controls="ox-drawer">${svgMenu()}</button>
      </div>
    </div>
  </header>
  <div id="ox-drawer-backdrop" class="drawer-backdrop" data-open="false"></div>
  <nav id="ox-drawer" class="mobile-drawer" data-open="false" aria-label="Mobile navigation">
    <div class="drawer-head">
      <span class="brand-link"><img class="brand-mark" src="/assets/icons/icon-192.png" alt="" width="24" height="24"><span>OryvexVPN</span></span>
      <button type="button" class="icon-btn" id="ox-drawer-close" aria-label="Close menu">×</button>
    </div>
    <div class="drawer-group">
      <span class="drawer-group-title">Product</span>
      <a class="drawer-link" href="/"${cur('/')}>Home</a>
      <a class="drawer-link" href="/downloads/"${cur('/downloads/')}>Downloads</a>
      <a class="drawer-link" href="/protocols/"${curPrefix('/protocols/')}>Protocols (${protocols.length})</a>
      <a class="drawer-link" href="/locations/"${curPrefix('/locations/')}>Locations</a>
      <a class="drawer-link" href="/bypass/"${curPrefix('/bypass/')}>Bypass List</a>
    </div>
    <div class="drawer-group">
      <span class="drawer-group-title">Transparency &amp; Info</span>
      <a class="drawer-link" href="/changelog/"${cur('/changelog/')}>Changelog</a>
      <a class="drawer-link" href="/status/"${cur('/status/')}>System Status</a>
      <a class="drawer-link" href="/faq/"${cur('/faq/')}>FAQ</a>
      <a class="drawer-link" href="/about/"${cur('/about/')}>About</a>
      <a class="drawer-link" href="/privacy/"${cur('/privacy/')}>Privacy Policy</a>
      <a class="drawer-link" href="https://myip.oryvex.top" rel="noopener noreferrer">MyIP Diagnostic</a>
    </div>
  </nav>`;
}

function renderBreadcrumbs(crumbs) {
  if (!crumbs || crumbs.length < 2) return '';
  const items = crumbs
    .map((c, idx) =>
      idx === crumbs.length - 1
        ? `<li aria-current="page">${esc(c.label)}</li>`
        : `<li><a href="${esc(c.href)}">${esc(c.label)}</a></li>`
    )
    .join('');
  return `<nav class="wrap breadcrumbs" aria-label="Breadcrumb"><ol>${items}</ol></nav>`;
}

function renderFooter() {
  return `
  <footer class="site-footer">
    <div class="wrap">
      <div class="footer-grid">
        <div class="footer-col">
          <a class="brand-link" href="/">
            <img class="brand-mark" src="/assets/icons/icon-192.png" alt="OryvexVPN" width="28" height="28">
            <span>OryvexVPN</span>
          </a>
          <p class="t-small" data-setting="footer_tagline" dir="auto">Open-source adaptive multi-route client for Windows and Android.</p>
          <p class="t-cap">Release <span data-live-version>${esc(LIVE_VER)}</span><span data-live-release-date></span></p>
        </div>
        <div class="footer-col">
          <h3>Product</h3>
          <ul>
            <li><a href="/downloads/">Downloads</a></li>
            <li><a href="/protocols/">Protocols</a></li>
            <li><a href="/locations/">Locations</a></li>
            <li><a href="/bypass/">Bypass List</a></li>
          </ul>
        </div>
        <div class="footer-col">
          <h3>Transparency</h3>
          <ul>
            <li><a href="/status/">System Status</a></li>
            <li><a href="/changelog/">Changelog</a></li>
            <li><a href="/privacy/">Privacy Policy</a></li>
            <li><a href="/about/">About</a></li>
          </ul>
        </div>
        <div class="footer-col">
          <h3>Resources</h3>
          <ul>
            <li><a href="/faq/">FAQ</a></li>
            <li><a href="/api/changelog.xml">Atom Feed</a></li>
            <li><a href="https://myip.oryvex.top" rel="noopener noreferrer">MyIP Diagnostic</a></li>
            <li><a href="https://github.com/TernuxPJ/OryvexVPN" rel="noopener noreferrer">GitHub Repository</a></li>
          </ul>
        </div>
      </div>
      <div class="footer-bottom">
        <span>© ${BUILD_DATE.slice(0, 4)} OryvexVPN</span>
        <div class="hero-cta">
          <button type="button" id="ox-motion-btn" class="btn btn-ghost btn-sm" aria-pressed="false">Motion: Smooth</button>
        </div>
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
    ? `<div class="mobile-sticky-dl"><span class="t-small">OryvexVPN <strong data-live-version>${esc(LIVE_VER)}</strong></span><a class="btn btn-primary btn-sm" href="/downloads/">Download</a></div>`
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
  <script src="/theme-init.js"></script>
  <link rel="stylesheet" href="${cssHref}">
  ${ldScript}
</head>
<body${stickyDl ? ' class="has-sticky-dl"' : ''}>
  ${renderHeader(urlPath)}
  <main id="main-content">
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
  const w = 720;
  const h = 108;
  const boxW = 148;
  const gap = (w - steps.length * boxW) / Math.max(1, steps.length - 1);
  const parts = steps.map((label, i) => {
    const x = Math.round(i * (boxW + gap));
    const arrow =
      i < steps.length - 1
        ? `<line x1="${x + boxW + 6}" y1="54" x2="${Math.round((i + 1) * (boxW + gap) - 8)}" y2="54" class="flow-packet" stroke="var(--brand-ink)" stroke-width="2"/><polygon points="${Math.round((i + 1) * (boxW + gap) - 8)},49 ${Math.round((i + 1) * (boxW + gap) - 1)},54 ${Math.round((i + 1) * (boxW + gap) - 8)},59" fill="var(--brand-ink)"/>`
        : '';
    return `<rect x="${x}" y="25" width="${boxW}" height="58" rx="12" fill="var(--surface-1)" stroke="var(--ring-strong)" stroke-width="1.2"/><text x="${x + boxW / 2}" y="58" text-anchor="middle" fill="var(--ink)" font-size="13" font-weight="600" font-family="Inter, system-ui, sans-serif">${esc(label)}</text>${arrow}`;
  });
  return `<div class="flow-diagram"><svg class="flow-svg" viewBox="0 0 ${w} ${h}" role="img" aria-label="Traffic flow: ${esc(steps.join(' to '))}">${parts.join('')}</svg></div>`;
}

function renderWorldMapShell() {
  return `
    <div class="map-shell" data-reveal>
      <div class="map-toolbar">
        <div class="map-regions" role="group" aria-label="Zoom map region">
          <button type="button" class="map-reg-btn" data-map-region="all" aria-pressed="true">All (<span id="ox-map-all-count">…</span>)</button>
          <button type="button" class="map-reg-btn" data-map-region="americas" aria-pressed="false">Americas</button>
          <button type="button" class="map-reg-btn" data-map-region="europe" aria-pressed="false">Europe</button>
          <button type="button" class="map-reg-btn" data-map-region="asia" aria-pressed="false">Asia-Pacific</button>
          <button type="button" class="map-reg-btn" data-map-region="africa" aria-pressed="false">Africa</button>
        </div>
        <span class="t-cap">Marker size scales with live relay count</span>
      </div>
      <div class="map-canvas">
        <svg class="map-svg" viewBox="0 0 1000 500" role="img" aria-label="Interactive Towix exit country map">
          <g id="ox-map-group" class="map-group">
            <path class="map-land" d="M62 88 L128 62 L212 58 L272 78 L314 114 L292 152 L254 176 L236 206 L216 218 L194 202 L162 178 L126 142 L84 122 Z"/>
            <path class="map-land" d="M332 34 L394 28 L412 66 L372 94 L338 78 Z"/>
            <path class="map-land" d="M254 242 L310 248 L358 292 L352 348 L318 408 L292 444 L274 428 L266 364 L248 302 Z"/>
            <path class="map-land" d="M462 132 L476 116 L496 112 L528 96 L568 106 L584 134 L562 156 L532 162 L506 168 L482 158 L466 154 Z"/>
            <path class="map-land" d="M506 54 L548 48 L566 84 L544 102 L512 96 Z"/>
            <path class="map-land" d="M466 102 L482 98 L486 118 L468 122 Z"/>
            <path class="map-land" d="M462 184 L526 176 L576 196 L604 236 L588 292 L568 354 L536 394 L508 382 L494 316 L464 268 L452 222 Z"/>
            <path class="map-land" d="M576 62 L696 52 L826 68 L902 96 L878 148 L842 188 L792 224 L748 258 L718 228 L692 242 L668 202 L626 216 L592 186 L576 156 L562 118 Z"/>
            <path class="map-land" d="M866 138 L886 128 L894 156 L874 168 Z"/>
            <path class="map-land" d="M788 308 L866 302 L904 336 L894 388 L832 396 L786 366 Z"/>
            <path class="map-land" d="M926 392 L944 384 L950 412 L932 420 Z"/>
            <g id="ox-map-dots"></g>
          </g>
        </svg>
      </div>
      <div class="map-tooltip">
        <div>
          <strong id="ox-map-name">Loading live Towix exits…</strong>
          <span id="ox-map-meta" class="t-small"></span>
        </div>
        <a id="ox-map-link" class="btn btn-secondary btn-sm" href="/locations/">Browse directory →</a>
      </div>
    </div>`;
}

// === 1. HOME PAGE (/) ===
function buildHome() {
  const appTiles = protocols
    .map(
      (p) =>
        `<a class="app-proto-tile" href="/protocols/${p.id}/"><img src="/assets/protocols/${p.icon}" alt="" width="18" height="18"><span>${esc(p.name)}</span></a>`
    )
    .join('');

  const bodyHtml = `
    <section class="pv-hero">
      <div class="wrap">
        <div class="pv-hero-inner">
          <h1 class="pv-display" dir="auto"><span data-setting="hero_title">The free VPN to take control of</span> <span data-setting="hero_accent">your online world</span></h1>
          <p class="pv-sub" data-setting="hero_subtitle" dir="auto">Join users worldwide protecting their privacy and accessing an open internet with ${protocols.length} adaptive engines — 100% free and open-source.</p>
          <div class="pv-hero-actions">
            <a id="ox-hero-dl" class="btn btn-primary btn-lg" href="/downloads/">Get Oryvex VPN</a>
            <a class="pv-text-cta" href="/protocols/">Explore Protocols</a>
          </div>
          <p id="ox-hero-os-note" class="pv-guarantee">100% Free · Open-Source · No Account Required · Release <span data-live-version>${esc(LIVE_VER)}</span></p>

          <div class="pv-trust-row">
            <div class="pv-trust-item">
              <div class="pv-trust-seal" aria-hidden="true">SHA<br>256</div>
              <div class="pv-trust-copy">
                <span>Auditable &amp; verifiable</span>
                <strong data-setting="trust_1">Open-Source Core</strong>
              </div>
            </div>
            <div class="pv-trust-item">
              <div class="pv-trust-pills" aria-hidden="true">
                <span>WG</span>
                <span>MASQUE</span>
                <span class="pv-pill-accent">DPI v2</span>
              </div>
              <div class="pv-trust-copy">
                <strong data-setting="trust_2">${protocols.length} Adaptive Engines</strong>
                <span>Built for hostile networks</span>
              </div>
            </div>
            <div class="pv-trust-item">
              <div class="pv-trust-seal" aria-hidden="true">0<br>LOGS</div>
              <div class="pv-trust-copy">
                <strong data-setting="trust_3">Zero Third-Party Trackers</strong>
                <span>Windows &amp; Android clients</span>
              </div>
            </div>
          </div>
        </div>

        <div class="pv-hero-stage" aria-label="OryvexVPN protected connection preview">
          <img class="pv-hero-img" src="/assets/images/hero-showcase.webp" alt="OryvexVPN smartphone protected shield over global network map" width="1600" height="900">
          <div class="pv-float-shield">
            <div class="pv-float-shield-top">
              <span>Oryvex Shield · Auto Engine</span>
              <span class="pv-on">On ›</span>
            </div>
            <div class="pv-float-stats">
              <div><strong>${protocols.length}</strong><span>Engines ready</span></div>
              <div><strong id="ox-stat-countries">50+</strong><span>Exit countries</span></div>
              <div><strong>0</strong><span>Trackers</span></div>
            </div>
          </div>
          <div class="pv-float-ip">
            <div class="pv-float-ip-badge" aria-hidden="true">VPN</div>
            <div class="pv-float-ip-meta">
              <strong>Protected Route</strong>
              <span id="ox-home-exits-inline">MASQUE · HTTP/3</span>
            </div>
          </div>
        </div>
      </div>
    </section>

    <section class="pv-platforms-sec" data-reveal>
      <div class="wrap">
        <p class="pv-sec-eyebrow">Secure every connection</p>
        <div class="pv-plat-row" role="group" aria-label="Supported platforms and routing engines">
          <button type="button" class="pv-plat-btn" data-platform-btn aria-pressed="true" data-platform-desc="Native Windows 10/11 (x64) installer with WinTUN, Rust core, and C11 DPI Bypass v2.">
            <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M3 5.5 10.5 4.4v7.1H3V5.5zm8.6-1.3L21 3v8.5h-9.4V4.2zM3 12.6h7.5v7.1L3 18.6v-6zm8.6 0H21V21l-9.4-1.3v-7.1z"/></svg>
            <span>Windows</span>
          </button>
          <button type="button" class="pv-plat-btn" data-platform-btn aria-pressed="false" data-platform-desc="Full-device Android 7.0+ VPN app with per-app split tunneling and live Towix city exits.">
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
        <p id="ox-platform-note" class="pv-plat-note">Native Windows 10/11 (x64) installer with WinTUN, Rust core, and C11 DPI Bypass v2.</p>
      </div>
    </section>

    <section class="section" data-reveal>
      <div class="wrap">
        <div class="pv-center-head">
          <h2 class="pv-h2-serif">Expose nothing. Access everything.</h2>
          <p class="t-lead">Shield personal information, dodge deep packet inspection, and explore the internet on your terms.</p>
        </div>
        <div class="pv-bento-grid">
          <article class="pv-bento-card pv-bento-dark">
            <img class="pv-bento-bg" src="/assets/images/feature-browse.webp" alt="Private smartphone browsing in low light" width="960" height="1280" loading="lazy">
            <div class="pv-bento-copy">
              <h3>Browse without being watched</h3>
              <p>Stop trackers, ISPs, and intrusive network filters from following your every move and profiling your traffic.</p>
            </div>
          </article>
          <article class="pv-bento-card pv-bento-light">
            <img class="pv-bento-bg" src="/assets/images/feature-security.webp" alt="Translucent violet cryptographic shield" width="960" height="1280" loading="lazy">
            <div class="pv-bento-copy">
              <h3>Stay safe from censorship</h3>
              <p>Switch seamlessly across ${protocols.length} adaptive engines — including MASQUE HTTP/3, WireGuard, and local C11 DPI Bypass v2.</p>
            </div>
          </article>
          <article class="pv-bento-card pv-bento-dark">
            <img class="pv-bento-bg" src="/assets/images/feature-access.webp" alt="Traveler connecting securely on a laptop in an evening lounge" width="960" height="1280" loading="lazy">
            <div class="pv-bento-copy">
              <h3>Access the open web anywhere</h3>
              <p>Connect through multi-city Towix exits and mirror-backed updates that keep working even when domains are throttled.</p>
            </div>
          </article>
        </div>
      </div>
    </section>

    <section class="section" data-reveal>
      <div class="wrap">
        <div class="pv-center-head">
          <h2 class="pv-h2-serif">Why choose Oryvex VPN</h2>
          <p class="t-lead">Engineered for privacy, resilience, and freedom online — without accounts, paywalls, or trackers.</p>
        </div>
        <div class="pv-why-grid">
          <div class="pv-acc-list">
            <div class="pv-acc-item" data-pv-acc data-open="true">
              <button type="button" class="pv-acc-btn" aria-expanded="true">
                <span>Private by default</span>
                <span class="pv-acc-icon" aria-hidden="true"></span>
              </button>
              <div class="pv-acc-panel">
                OryvexVPN requires zero email address, zero account registration, and embeds zero third-party analytics SDKs. Every release is open-source and verifiable via SHA-256 checksums.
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
                Instead of relying on a single easily blocked protocol, OryvexVPN races ${protocols.length} specialized routing engines — from local C11 DPI desync to HTTP/3 MASQUE, WireGuard, Fox Relay, and Towix multi-city exits.
              </div>
            </div>
          </div>
          <div class="pv-why-media">
            <img class="pv-why-img" src="/assets/images/why-privacy.webp" alt="Person working privately on a laptop in a sunlit room" width="1200" height="900" loading="lazy">
            <div class="pv-glass-stack" aria-hidden="true">
              <div class="pv-glass-pill">
                <div class="pv-glass-ic">
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
                </div>
                <div>
                  <strong>${protocols.length} Engines</strong>
                  <span>Adaptive DPI Bypass</span>
                </div>
              </div>
              <div class="pv-glass-pill">
                <div class="pv-glass-ic">
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><path d="m5 5 14 14"/></svg>
                </div>
                <div>
                  <strong>0 Trackers</strong>
                  <span>No accounts or logs</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <section class="section" data-reveal>
      <div class="wrap">
        <div class="stat-strip">
          <div class="stat-tile"><div class="stat-num" data-count-to="${protocols.length}">${protocols.length}</div><div class="t-small">Adaptive Routing Engines</div></div>
          <div class="stat-tile"><div class="stat-num" data-live-countries-count>50+</div><div class="t-small">Towix Exit Countries</div></div>
          <div class="stat-tile"><div id="ox-stat-cities" class="stat-num"><span class="skel skel-num" aria-label="Loading"></span></div><div class="t-small">Verified Exit Cities</div></div>
          <div class="stat-tile"><div id="ox-stat-relays" class="stat-num"><span class="skel skel-num" aria-label="Loading"></span></div><div class="t-small">Active Exit Relays</div></div>
        </div>
      </div>
    </section>

    <section class="section" data-reveal>
      <div class="wrap">
        <div class="section-row">
          <div class="section-head"><span class="t-cap">Interactive Protocol Showcase</span><h2 class="t-h2">All ${protocols.length} engines, built for real networks</h2></div>
          <a class="btn btn-ghost btn-sm" href="/protocols/">Full protocol index</a>
        </div>
        <div class="showcase-grid">
          <div class="showcase-nav" role="tablist" aria-label="Protocol showcase">
            ${protocols
              .map(
                (p, idx) =>
                  `<button type="button" class="showcase-btn" role="tab" aria-selected="${idx === 0 ? 'true' : 'false'}" data-showcase-tab="${p.id}"><span class="showcase-btn-main"><img src="/assets/protocols/${p.icon}" alt="" width="22" height="22"><span>${esc(p.name)}</span></span><span class="showcase-btn-hop">${esc(p.category)}</span></button>`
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
                    <div><h3 class="t-h2">${esc(p.name)}</h3><span class="t-cap">${esc(p.category)} · ${esc(p.hop)}</span></div>
                  </div>
                  <a class="btn btn-primary btn-sm" href="/protocols/${p.id}/">Deep dive →</a>
                </div>
                <p class="t-lead">${esc(p.description)}</p>
                ${renderFlowSvg(p.topology || ['Device', p.name, 'Internet'])}
                <div class="rating-row">
                  <span class="pill">Speed: ${esc(p.speedRating)}</span>
                  <span class="pill pill-brand">Detection resistance: ${esc(p.stealthRating)}</span>
                  <a class="pill" href="/bypass/${p.id}/">Bypass compatibility →</a>
                </div>
              </article>`
              )
              .join('')}
          </div>
        </div>
      </div>
    </section>

    <section class="section" data-reveal>
      <div class="wrap">
        <div class="section-row">
          <div class="section-head">
            <span class="t-cap">Towix Global Reach</span>
            <h2 class="t-h2">Explore <span data-live-countries-count>live</span> Towix exit countries</h2>
            <p class="t-small">Real-time exit directory hydrated directly from the OryvexVPN API.</p>
          </div>
          <a class="btn btn-ghost btn-sm" href="/locations/">All countries</a>
        </div>
        ${renderWorldMapShell()}
      </div>
    </section>

    <section class="section" data-reveal>
      <div class="wrap">
        <div class="section-head">
          <span class="t-cap">Honest Comparison</span>
          <h2 class="t-h2">How OryvexVPN compares on verifiable architecture</h2>
        </div>
        <div class="card">
          <table class="data-table">
            <thead><tr><th>Capability</th><th class="cmp-col-hi">OryvexVPN</th><th>Typical Single-Protocol VPN</th></tr></thead>
            <tbody>
              <tr><td data-label="Capability">Adaptive Multi-Engine Switching</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ ${protocols.length} built-in engines</td><td data-label="Typical VPN" class="cmp-no">1–2 protocols</td></tr>
              <tr><td data-label="Capability">Local C11 DPI Bypass (No Remote Hop)</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Built-in DPI Bypass v2</td><td data-label="Typical VPN" class="cmp-no">Not included</td></tr>
              <tr><td data-label="Capability">Account / Email Required</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Zero account required</td><td data-label="Typical VPN" class="cmp-no">Email &amp; subscription required</td></tr>
              <tr><td data-label="Capability">Mirror-Backed Updates</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Automatic GitHub mirror failover</td><td data-label="Typical VPN" class="cmp-no">Single domain only</td></tr>
              <tr><td data-label="Capability">Verifiable SHA-256 Releases</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ Open-source + checksums</td><td data-label="Typical VPN" class="cmp-no">Closed-source binaries</td></tr>
            </tbody>
          </table>
        </div>
      </div>
    </section>

    <section class="section" data-show="show_steps" data-reveal>
      <div class="wrap">
        <div class="section-head"><span class="t-cap">How it works</span><h2 class="t-h2">Connect in three clear steps</h2></div>
        <div class="grid-3">
          <article class="card"><span class="step-num">1</span><h3 class="t-h3">Install verified build</h3><p class="t-small">Download the Windows x64 installer or Android APK and verify its SHA-256 checksum.</p></article>
          <article class="card"><span class="step-num">2</span><h3 class="t-h3">Pick Auto or a specialized engine</h3><p class="t-small">Use Auto for parallel route racing, DPI Bypass v2 for local desync, or Towix Core for country &amp; city exits.</p></article>
          <article class="card"><span class="step-num">3</span><h3 class="t-h3">Stay connected across blocks</h3><p class="t-small">Switch engines in one click when network conditions change, with live diagnostic logs built in.</p></article>
        </div>
      </div>
    </section>

    <section class="section" data-show="show_about" data-reveal>
      <div class="wrap">
        <div class="section-head"><span class="t-cap">Architecture</span><h2 class="t-h2" data-setting="about_title" dir="auto">Engineered for hostile networks</h2></div>
        <div class="grid-3">
          <article class="card card-tilt" data-tilt><h3 class="t-h3" data-setting="about_card1_title" dir="auto">Multi-Engine Resilience</h3><p class="t-small" data-setting="about_card1_body" dir="auto">Instead of betting on one transport, OryvexVPN ships ${protocols.length} engines ranging from local C11 DPI desync to HTTP/3 MASQUE and onion routing.</p></article>
          <article class="card card-tilt" data-tilt><h3 class="t-h3" data-setting="about_card2_title" dir="auto">Mirror-Backed Delivery</h3><p class="t-small" data-setting="about_card2_body" dir="auto">Updates, notices, and exit directories fail over automatically to public mirrors if the primary domain is blocked or throttled.</p></article>
          <article class="card card-tilt" data-tilt><h3 class="t-h3" data-setting="about_card3_title" dir="auto">Verifiable &amp; Open</h3><p class="t-small" data-setting="about_card3_body" dir="auto">Every release publishes SHA-256 checksums, transparent changelogs, and zero third-party analytics SDKs.</p></article>
        </div>
      </div>
    </section>

    <section class="section" data-show="show_marquee" aria-label="Supported services">
      <div class="wrap">
        <div class="section-row">
          <div class="section-head"><span class="t-cap">Compatibility</span><h2 class="t-h2">Tested across everyday services</h2></div>
          <a class="btn btn-ghost btn-sm" href="/bypass/">View full bypass list</a>
        </div>
      </div>
      <div class="marquee-wrap">
        <div id="ox-home-marquee-track" class="marquee-track" data-live-marquee>
          <span class="svc-chip"><span class="skel skel-pill" aria-label="Loading"></span></span>
        </div>
      </div>
    </section>

    <section class="section" data-show="show_creator" data-reveal>
      <div class="wrap">
        <div class="card">
          <span class="t-cap">Creator</span>
          <h2 class="t-h2" data-setting="creator_name" dir="auto">Built by Muvixo</h2>
          <p class="t-lead" data-setting="creator_bio" dir="auto">Independent privacy engineering focused on reliable, inspectable tools for users behind restrictive firewalls.</p>
          <div><a class="btn btn-secondary btn-sm" href="/about/">Read the story</a></div>
        </div>
      </div>
    </section>

    <section class="section" data-show="show_faq" data-reveal>
      <div class="wrap">
        <div class="section-row">
          <div class="section-head"><span class="t-cap">FAQ</span><h2 class="t-h2">Common questions</h2></div>
          <a class="btn btn-ghost btn-sm" href="/faq/">All FAQs</a>
        </div>
        <div id="ox-home-faq-list" class="faq-list" data-live-faqs-preview>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
        </div>
      </div>
    </section>

    <section class="section">
      <div class="wrap">
        <div class="cta-band">
          <div class="cta-band-copy">
            <h2 class="t-h2" data-setting="cta_title" dir="auto">Ready to connect without friction?</h2>
            <p class="t-lead" data-setting="cta_subtitle" dir="auto">Download the latest verified release for Windows 10/11 x64 or Android 7.0+.</p>
          </div>
          <div class="hero-cta">
            <a class="btn btn-primary btn-lg" href="/downloads/">Download Now</a>
            <a class="btn btn-ghost btn-lg" href="/status/">Check Status</a>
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
    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span class="pill pill-brand"><span class="dot" aria-hidden="true"></span>Latest Release <span data-live-version>${esc(LIVE_VER)}</span></span>
          <h1 class="t-h1">Download OryvexVPN</h1>
          <p class="t-lead">Official builds are published for Windows 10/11 (x64) and Android 7.0+ (ARM64 / universal APK). Checksums are provided separately so you can verify every binary.</p>
        </div>

        <div class="grid-2">
          <article class="card">
            <span class="t-cap">Desktop</span>
            <h2 class="t-h2">Windows 10 / 11 (x64)</h2>
            <p class="t-small">Native Windows installer with WinTUN / proxy integration, Rust core, and C11 DPI Bypass v2 engine.</p>
            <p id="ox-dl-win-meta" class="t-small mono"><span class="skel skel-line-sm" aria-label="Loading"></span></p>
            <div class="hero-cta">
              <a id="ox-dl-win" class="btn btn-primary" href="/download/latest/windows">Download Windows Installer</a>
            </div>
          </article>
          <article class="card">
            <span class="t-cap">Mobile</span>
            <h2 class="t-h2">Android 7.0+ (APK)</h2>
            <p class="t-small">Full device VPN service with per-app split tunneling, live Towix city logs, and automatic mirror update checks.</p>
            <p id="ox-dl-android-meta" class="t-small mono"><span class="skel skel-line-sm" aria-label="Loading"></span></p>
            <div class="hero-cta">
              <a id="ox-dl-android" class="btn btn-primary" href="/download/latest/android">Download Android APK</a>
            </div>
          </article>
        </div>
      </div>
    </section>

    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span class="t-cap">Integrity</span>
          <h2 class="t-h2">Verify your download (SHA-256)</h2>
          <p class="t-small">Checksum manifests are listed separately from installer buttons. Download the SHA-256 file below and compare it against your local binary.</p>
        </div>
        <div id="ox-checksum-list" class="hero-cta">
          <a class="btn btn-ghost btn-sm" href="https://github.com/TernuxPJ/OryvexVPN/releases/latest" rel="noopener noreferrer">View SHA-256 checksums on GitHub Releases</a>
        </div>
        <div class="grid-2 mt-16">
          <div class="card">
            <div class="code-head"><strong>Windows PowerShell</strong><button type="button" class="btn btn-ghost btn-sm" data-copy="Get-FileHash .\\OryvexVPN-Setup-x64.exe -Algorithm SHA256">Copy</button></div>
            <pre class="code-block"><code>Get-FileHash .\\OryvexVPN-Setup-x64.exe -Algorithm SHA256</code></pre>
          </div>
          <div class="card">
            <div class="code-head"><strong>Android / Termux / Linux</strong><button type="button" class="btn btn-ghost btn-sm" data-copy="sha256sum OryvexVPN-arm64-v8a.apk">Copy</button></div>
            <pre class="code-block"><code>sha256sum OryvexVPN-arm64-v8a.apk</code></pre>
          </div>
        </div>
      </div>
    </section>

    <section class="section">
      <div class="wrap">
        <div class="card">
          <h2 class="t-h2">System requirements &amp; older releases</h2>
          <table class="data-table">
            <thead><tr><th>Platform</th><th>Minimum OS</th><th>Architecture</th><th>Archive</th></tr></thead>
            <tbody>
              <tr><td data-label="Platform">Windows</td><td data-label="Minimum OS">Windows 10 (1903+) / 11</td><td data-label="Architecture">x86_64</td><td data-label="Archive"><a href="/changelog/">Changelog &amp; history</a></td></tr>
              <tr><td data-label="Platform">Android</td><td data-label="Minimum OS">Android 7.0 (API 24+)</td><td data-label="Architecture">arm64-v8a / armeabi-v7a</td><td data-label="Archive"><a href="https://github.com/TernuxPJ/OryvexVPN/releases" rel="noopener noreferrer">All GitHub Releases</a></td></tr>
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

// === 3. PROTOCOLS INDEX + 9 DETAIL PAGES ===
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
            <span class="t-cap">${esc(p.category)} · ${esc(p.hop)}</span>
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
    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span class="t-cap">Routing Engines</span>
          <h1 class="t-h1">All ${protocols.length} OryvexVPN Protocols</h1>
          <p class="t-lead">Ratings are qualitative indicators of typical behavior — not synthetic benchmarks. Open any protocol for its traffic flow diagram, strengths, limits, and recommended settings.</p>
        </div>
        <div class="field-wrap">
          <label class="field-label" for="proto-filter">Filter protocols</label>
          <input id="proto-filter" class="field-input" type="search" placeholder="Search by name, transport, or use case..." data-filter-input="[data-proto-card]" data-filter-empty="proto-empty">
        </div>
        <div class="grid-3">${cards}</div>
        <p id="proto-empty" class="t-small" hidden>No protocols match your filter.</p>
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
      <section class="section">
        <div class="wrap">
          <div class="section-head">
            <div class="proto-head">
              <img class="proto-icon" src="/assets/protocols/${p.icon}" alt="" width="44" height="44">
              <div>
                <span class="t-cap">${esc(p.category)} · ${esc(p.hop)}</span>
                <h1 class="t-h1">${esc(p.name)}</h1>
              </div>
            </div>
            <p class="t-lead">${esc(p.tagline)}</p>
            <div class="rating-row">
              <span class="pill">Speed: ${esc(p.speedRating)}</span>
              <span class="pill pill-brand">Detection resistance: ${esc(p.stealthRating)}</span>
              <a class="btn btn-primary btn-sm" href="/downloads/">Use in OryvexVPN</a>
              <a class="btn btn-ghost btn-sm" href="/bypass/${p.id}/">View Bypass Compatibility</a>
            </div>
          </div>

          <div class="grid-2">
            <article class="card">
              <h2 class="t-h3">What it is</h2>
              <p>${esc(p.description)}</p>
            </article>
            <article class="card">
              <h2 class="t-h3">Settings in the app</h2>
              <ul class="prose-list">${(p.appSettings || []).map((s) => `<li>${esc(s)}</li>`).join('')}</ul>
            </article>
          </div>
        </div>
      </section>

      <section class="section">
        <div class="wrap">
          <div class="section-head"><span class="t-cap">Packet Path</span><h2 class="t-h2">How ${esc(p.name)} routes traffic</h2></div>
          ${renderFlowSvg(p.topology || ['Device', p.name, 'Internet'])}
        </div>
      </section>

      <section class="section">
        <div class="wrap grid-2">
          <article class="card">
            <h2 class="t-h3">Best for</h2>
            <ul class="prose-list">${(p.bestFor || []).map((x) => `<li>${esc(x)}</li>`).join('')}</ul>
          </article>
          <article class="card">
            <h2 class="t-h3">Not ideal for</h2>
            <ul class="prose-list">${(p.notIdealFor || []).map((x) => `<li>${esc(x)}</li>`).join('')}</ul>
          </article>
        </div>
      </section>

      ${
        (p.faqs || []).length
          ? `<section class="section"><div class="wrap"><div class="section-head"><h2 class="t-h2">${esc(p.name)} FAQ</h2></div><div class="faq-list">${p.faqs
              .map((f) => `<details class="faq-item"><summary>${esc(f.q)}</summary><div class="faq-body"><p>${esc(f.a)}</p></div></details>`)
              .join('')}</div></div></section>`
          : ''
      }

      <section class="section">
        <div class="wrap">
          <div class="section-head"><h2 class="t-h2">Related protocols</h2></div>
          <div class="grid-3">${relatedCards}</div>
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
    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span id="ox-loc-summary" class="pill pill-brand"><span class="dot" aria-hidden="true"></span>Syncing live Towix exits…</span>
          <h1 class="t-h1">Towix Exit Directory</h1>
          <p class="t-lead">Live exit countries, cities, and relay counts fetched directly from the OryvexVPN API. Updated <span id="ox-loc-updated" class="mono">—</span>.</p>
        </div>
        <div class="field-wrap">
          <label class="field-label" for="loc-filter">Search countries or cities</label>
          <input id="loc-filter" class="field-input" type="search" placeholder="e.g. Germany, Amsterdam, Tokyo..." data-filter-input="[data-loc-card]" data-filter-empty="loc-empty">
        </div>
        <div id="ox-loc-grid" class="grid-3" data-live-locations>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
        </div>
        <p id="loc-empty" class="t-small" hidden>No countries or cities match your search.</p>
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
      <section class="section" data-live-country="${esc(slug)}">
        <div class="wrap">
          <div class="section-head">
            <span id="ox-country-pill" class="pill pill-brand mono">${esc(c.cc)} · Syncing live relays…</span>
            <h1 class="t-h1">${esc(c.name)} Towix Exits</h1>
            <p class="t-lead">Live verified cities for ${esc(c.name)} (<span id="ox-country-city-count">—</span> cities). Updated <span id="ox-country-updated" class="mono">—</span>.</p>
          </div>
          <div class="card">
            <h2 class="t-h3">How Towix city targeting works</h2>
            <p class="t-small">Towix Core probes live exit circuits and verifies their GeoIP city in bounded waves. If no reachable relay in a specific city responds within the search budget, strict city mode reports the failure clearly, while country mode connects to the fastest exit in ${esc(c.name)}.</p>
          </div>
        </div>
      </section>
      <section class="section">
        <div class="wrap">
          <div class="card">
            <h2 class="t-h2">All Cities in ${esc(c.name)}</h2>
            <table class="data-table"><thead><tr><th>City</th><th>Status / Exits</th></tr></thead><tbody id="ox-country-cities-body"><tr><td colspan="2"><span class="skel skel-line-sm" aria-label="Loading"></span></td></tr></tbody></table>
          </div>
        </div>
      </section>`;

    outputs.set(
      `locations/${slug}/index.html`,
      renderLayout({
        title: `${c.name} (${c.cc}) Towix Exits — OryvexVPN`,
        description: `Live Towix Core exit cities and relays in ${c.name}.`,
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

// === 5. BYPASS INDEX + 9 ROUTE PAGES ===
function buildBypass() {
  const r = routes.find((x) => x.id === 'bypass');

  function renderBypassPage(activeSlug, activeLabel, urlPath, title, desc, crumbs) {
    const tabs = BYPASS_ROUTES.map(
      (br) => `<a class="tab-link" href="/bypass/${br.slug}/"${br.slug === activeSlug ? ' aria-current="page"' : ''}>${esc(br.label)}</a>`
    ).join('');

    const bodyHtml = `
      <section class="section">
        <div class="wrap">
          <div class="section-head">
            <span class="t-cap">Service Compatibility</span>
            <h1 class="t-h1">Bypass List — ${esc(activeLabel)}</h1>
            <p class="t-lead">Live per-route compatibility directory fetched directly from the OryvexVPN API.</p>
          </div>
          <nav class="tab-bar" aria-label="Bypass routes">${tabs}</nav>
          <div class="field-wrap">
            <label class="field-label" for="bypass-filter">Filter services</label>
            <input id="bypass-filter" class="field-input" type="search" placeholder="Search YouTube, Discord, Steam..." data-filter-input="[data-bypass-card]" data-filter-empty="bypass-empty">
          </div>
          <div id="ox-bypass-grid" class="grid-3" data-bypass-route="${esc(activeLabel)}">
            <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
            <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
            <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          </div>
          <p id="bypass-empty" class="t-small" hidden>No services match your filter.</p>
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
    <section class="section">
      <div class="wrap">
        <div class="section-head">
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
        <p id="faq-empty" class="t-small" hidden>No FAQ entries match your search.</p>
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
    <section class="section">
      <div class="wrap">
        <div class="section-row">
          <div class="section-head">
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
    <section class="section">
      <div class="wrap">
        <div class="section-row">
          <div class="section-head">
            <span id="ox-status-summary" class="pill"><span class="dot" aria-hidden="true"></span>Checking service status…</span>
            <h1 class="t-h1">System Status</h1>
            <p class="t-lead">Live operational health of OryvexVPN edge services. Auto-refreshes every 60 seconds.</p>
          </div>
          <div class="status-actions">
            <button type="button" id="ox-status-recheck" class="btn btn-secondary">Recheck now</button>
            <p id="ox-status-updated" class="t-cap">Auto-refreshes every 60s</p>
          </div>
        </div>
        <div id="ox-status-grid" class="grid-2">
          <article class="card status-card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></article>
          <article class="card status-card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></article>
        </div>
        <details class="faq-item mt-24">
          <summary>How we check service health</summary>
          <div class="faq-body"><p class="t-small">Each component is probed live against the Cloudflare edge worker, D1 database, release mirror feed, and bypass directory. Raw JSON is available at <a href="/api/health">/api/health</a>.</p></div>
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
    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span class="t-cap">Last updated ${esc(BUILD_DATE)}</span>
          <h1 class="t-h1">Privacy Policy</h1>
          <p class="t-lead">Plain-language summary: the OryvexVPN desktop and Android apps collect zero telemetry, zero browsing history, and zero third-party analytics. This website's Cloudflare Worker stores minimal operational security records in D1 with strict retention limits described below.</p>
        </div>
        <div class="doc-layout">
          <aside class="doc-toc" aria-label="Table of contents">
            <strong>Contents</strong>
            <ul>
              <li><a href="#client-app">1. OryvexVPN Client App</a></li>
              <li><a href="#website-d1">2. Website &amp; Worker D1 Storage</a></li>
              <li><a href="#retention">3. Automated Retention &amp; Cleanup</a></li>
              <li><a href="#third-parties">4. Third-Party Services</a></li>
            </ul>
          </aside>
          <div class="doc-prose">
            <section id="client-app" class="card">
              <h2 class="t-h2">1. OryvexVPN Client App</h2>
              <p>OryvexVPN runs locally on Windows and Android. It does not require an account, does not embed analytics or advertising SDKs, and does not transmit your browsing history or DNS queries to Oryvex servers.</p>
              <p>Periodic update, notice, and exit-directory checks make standard read-only HTTPS requests to <code>oryvex.top</code> (or the public GitHub mirror if unreachable).</p>
            </section>
            <section id="website-d1" class="card">
              <h2 class="t-h2">2. Website &amp; Worker D1 Storage</h2>
              <p>To protect the website and download proxy from abuse, the Cloudflare Worker maintains minimal operational tables in Cloudflare D1 (verifiable in <code>schema.sql</code>):</p>
              <ul class="prose-list">
                <li><strong><code>traffic_ip_stats</code></strong>: Aggregated request counters, country/city edge metadata, and last-seen path per client IP for DDoS monitoring.</li>
                <li><strong><code>blocked_ips</code></strong>: Manually blocked abusive IP addresses until removed by an administrator.</li>
                <li><strong><code>rate_limits</code></strong>: Short-lived 15-minute buckets used to rate-limit failed admin login attempts across Worker isolates.</li>
                <li><strong><code>audit_logs</code></strong>: Administrative action logs (login, settings updates, cache purges) for the Admin Console.</li>
                <li><strong><code>live_viewers</code></strong>: Anonymous random session token (stored only in browser <code>sessionStorage</code>, zero IP address) to display the live online viewer count; automatically pruned after 5 minutes.</li>
              </ul>
            </section>
            <section id="retention" class="card">
              <h2 class="t-h2">3. Automated Retention &amp; Cleanup</h2>
              <p>A scheduled Cloudflare Worker cron trigger runs daily at <code>03:00 UTC</code> to enforce automatic data retention:</p>
              <ul class="prose-list">
                <li><code>rate_limits</code> rows are purged as soon as their 15-minute window expires.</li>
                <li><code>traffic_ip_stats</code> rows older than <strong>30 days</strong> are permanently deleted.</li>
                <li><code>audit_logs</code> rows older than <strong>90 days</strong> are permanently deleted.</li>
              </ul>
            </section>
            <section id="third-parties" class="card">
              <h2 class="t-h2">4. Third-Party Services</h2>
              <p>This website loads zero third-party scripts, zero remote fonts, and zero tracking pixels. Binary releases are mirrored via GitHub Releases.</p>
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
    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span class="t-cap">About OryvexVPN</span>
          <h1 class="t-h1">Resilient access, built in the open</h1>
          <p class="t-lead">OryvexVPN combines ${protocols.length} adaptive routing engines into a single Windows and Android client with mirror-backed delivery and verifiable builds.</p>
        </div>
        <div class="grid-3">
          <article class="card"><h2 class="t-h3">No single point of failure</h2><p class="t-small">When one transport is throttled, users switch cleanly between WireGuard, MASQUE, MASQUE², Gool, DPI Bypass v2, Fox, Towix Core, and Xray.</p></article>
          <article class="card"><h2 class="t-h3">Honest engineering</h2><p class="t-small">We publish real component health, real checksums, and candid descriptions of protocol trade-offs instead of synthetic benchmarks.</p></article>
          <article class="card"><h2 class="t-h3">Offline-first design</h2><p class="t-small">Both the client and this website bundle their own fonts and icons with zero third-party CDNs or tracking SDKs.</p></article>
        </div>
      </div>
    </section>
    <section class="section">
      <div class="wrap">
        <div class="card">
          <span class="t-cap">Creator</span>
          <h2 class="t-h2" data-setting="creator_name" dir="auto">Built by Muvixo</h2>
          <p class="t-lead" data-setting="creator_bio" dir="auto">Independent privacy engineering focused on reliable, inspectable tools for users behind restrictive firewalls.</p>
          <div class="hero-cta">
            <a class="btn btn-primary" href="https://github.com/TernuxPJ/OryvexVPN" rel="noopener noreferrer">View Source on GitHub</a>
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

// === 11. MYIP DIAGNOSTIC (myip.oryvex.top -> public/myip/index.html) ===
function buildMyIp() {
  const bodyHtml = `
    <section class="section">
      <div class="wrap">
        <div class="section-head">
          <span id="myip-status" class="pill pill-brand"><span class="dot" aria-hidden="true"></span>Checking connection…</span>
          <h1 class="t-h1">MyIP Edge Diagnostic</h1>
          <p class="t-lead">Instant edge diagnostic for your public IP address, country, city, ISP/ASN, Cloudflare edge colo, and timezone.</p>
        </div>
        <div class="myip-hero-card">
          <span class="t-cap">Public IP Address</span>
          <div id="myip-value" class="myip-hero-ip">Checking…</div>
          <div class="hero-cta">
            <button type="button" id="myip-copy" class="btn btn-primary" data-copy="">Copy IP</button>
            <button type="button" id="myip-retry" class="btn btn-secondary">Recheck</button>
            <a class="btn btn-ghost" href="${ORIGIN}/downloads/">Download OryvexVPN</a>
          </div>
        </div>
      </div>
    </section>
    <section class="section">
      <div class="wrap grid-2">
        <article class="card">
          <span class="t-cap">Location</span>
          <h2 class="t-h3">Country, City &amp; Region</h2>
          <p id="myip-loc" class="myip-val">Loading…</p>
          <p id="myip-tz" class="t-small mono">Timezone: —</p>
        </article>
        <article class="card">
          <span class="t-cap">Network</span>
          <h2 class="t-h3">ISP / ASN &amp; Edge Colo</h2>
          <p id="myip-net" class="myip-val">Loading…</p>
          <p id="myip-colo" class="t-small mono">Cloudflare Colo: —</p>
        </article>
        <article class="card">
          <span class="t-cap">Transport</span>
          <h2 class="t-h3">Protocol &amp; IP Version</h2>
          <p id="myip-conn" class="myip-val">Loading…</p>
        </article>
        <article class="card">
          <span class="t-cap">Client</span>
          <h2 class="t-h3">Browser &amp; Language</h2>
          <p id="myip-browser" class="t-small">Loading…</p>
        </article>
      </div>
    </section>
    <section class="section">
      <div class="wrap">
        <div class="card">
          <h2 class="t-h3">Privacy notice</h2>
          <p class="t-small">Location estimates are derived from Cloudflare edge IP geolocation and are approximate. Diagnostic responses are served with <code>Cache-Control: no-store</code>. See our <a href="${ORIGIN}/privacy/">Privacy Policy</a> for Worker operational retention details.</p>
        </div>
      </div>
    </section>`;

  let html = renderLayout({
    title: 'MyIP Diagnostic — What is my IP · OryvexVPN',
    description: 'Check your public IPv4/IPv6 address, country, city, ISP/ASN, Cloudflare colo, and timezone with OryvexVPN MyIP.',
    urlPath: '/',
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

  outputs.set('myip/index.html', html);
}

// === 12. ERROR PAGES (404, 500, 503) ===
function buildErrorPages() {
  for (const [code, heading, desc] of [
    ['404', 'Page not found', 'The URL you requested does not exist on OryvexVPN or may have moved.'],
    ['500', 'Internal server error', 'The OryvexVPN edge worker encountered an unexpected error. Please retry shortly.'],
    ['503', 'Service temporarily unavailable', 'OryvexVPN is undergoing brief maintenance or experiencing elevated load. Please try again in a few minutes.'],
  ]) {
    const bodyHtml = `
      <section class="section">
        <div class="wrap">
          <div class="card">
            <span class="pill pill-warn mono">HTTP ${code}</span>
            <h1 class="t-h1">${esc(heading)}</h1>
            <p class="t-lead">${esc(desc)}</p>
            <div class="hero-cta">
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
  `[build] Generated ${outputs.size} files in public/ (CSS: site.${cssHash}.css [${(minCss.length / 1024).toFixed(1)} KB], JS: site.${jsHash}.js [${(rawJs.length / 1024).toFixed(1)} KB], MyIP: myip.${myipJsHash}.js)`
);
