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
const themeInitHash = shortHash(fs.readFileSync(path.join(PUB, 'theme-init.js'), 'utf8'));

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
            <a href="/locations/"${curPrefix('/locations/')}><strong>Locations</strong><small>53+ Towix exit countries &amp; Auto routing</small></a>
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
          <p class="t-small" data-setting="footer_tagline" dir="auto">Private adaptive multi-route VPN client for Windows and Android.</p>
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
  <script src="/theme-init.js?v=${themeInitHash}"></script>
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
            <path class="map-land" d="M996.1 296.2 L1000.0 296.0 L996.5 297.3 Z M993.5 298.3 L996.0 300.4 L992.7 300.5 Z"/>
            <path class="map-land" d="M594.2 252.6 L608.9 263.0 L608.9 273.6 L612.0 278.7 L609.8 280.3 L596.0 282.0 L593.7 276.2 L585.4 273.2 L582.3 268.1 L581.5 262.5 L585.4 259.3 L584.5 253.2 Z"/>
            <path class="map-land" d="M475.9 173.2 L475.9 178.1 L466.8 178.0 L466.8 185.1 L464.2 185.3 L464.1 190.8 L452.6 191.7 L459.0 190.3 L468.4 175.3 Z"/>
            <path class="map-land" d="M158.8 113.9 L151.0 110.0 L146.0 108.8 L144.9 104.6 L137.5 99.2 L138.9 94.7 L123.7 83.9 L118.2 86.4 L108.3 82.5 L108.4 56.4 L120.8 58.6 L144.1 54.2 L150.7 57.0 L154.4 55.1 L154.8 57.2 L162.6 56.1 L179.9 58.6 L183.6 60.0 L179.7 61.4 L184.7 62.0 L197.6 62.8 L200.6 61.4 L197.7 60.2 L199.5 59.3 L205.1 58.9 L218.2 62.1 L226.5 61.7 L228.7 59.5 L233.0 60.4 L233.0 63.1 L238.2 58.1 L232.0 55.3 L232.2 52.2 L235.5 50.2 L242.0 51.9 L245.8 55.0 L243.3 56.4 L248.5 57.0 L248.5 59.8 L252.2 57.6 L255.5 59.4 L254.7 61.5 L257.4 63.3 L262.3 58.9 L262.4 55.9 L270.5 56.5 L274.2 57.9 L272.3 60.7 L273.9 63.6 L261.8 65.1 L257.4 70.1 L248.0 73.3 L238.2 80.8 L237.0 86.3 L241.1 86.7 L243.6 91.4 L271.5 96.8 L271.9 102.0 L278.0 107.8 L281.7 104.0 L278.3 98.1 L287.4 93.0 L281.9 86.7 L285.2 83.7 L283.0 76.9 L294.9 76.5 L306.7 80.4 L307.5 86.2 L312.1 88.3 L320.6 82.4 L329.5 91.8 L328.3 93.5 L340.7 98.3 L345.1 102.0 L345.3 105.1 L333.2 110.4 L315.6 110.5 L302.5 119.9 L319.3 113.2 L321.7 114.6 L319.1 116.5 L320.9 121.6 L324.5 122.9 L329.1 122.5 L331.9 119.4 L333.9 122.4 L318.4 129.0 L316.2 126.5 L321.0 124.2 L313.5 124.6 L311.7 119.3 L307.7 118.2 L301.4 125.0 L292.0 125.0 L271.0 134.2 L269.1 133.4 L271.8 129.0 L270.7 124.0 L254.5 115.8 L245.4 116.3 L236.6 112.8 Z M266.7 76.5 L268.7 75.2 L272.6 75.3 L269.3 77.3 Z M282.2 47.6 L275.5 45.3 L288.2 47.7 Z M240.0 41.7 L238.5 42.8 L231.1 41.9 L236.5 39.9 Z M239.3 34.7 L232.9 34.6 L232.1 33.8 L237.7 33.8 Z M226.0 30.9 L234.6 32.2 L229.7 33.7 Z M278.2 41.9 L243.3 42.1 L239.2 38.0 L230.2 36.8 L245.5 36.7 L252.3 40.0 L274.6 39.7 Z M186.9 33.2 L194.8 33.3 L184.6 34.1 Z M190.3 31.0 L195.4 31.7 L187.4 32.2 Z M345.6 107.5 L342.2 111.6 L351.5 113.2 L350.6 115.2 L352.5 114.8 L353.8 118.0 L352.6 120.4 L349.5 120.0 L349.3 117.4 L346.1 119.8 L343.7 117.7 L335.4 117.8 L340.7 109.1 Z M261.4 67.4 L273.5 72.3 L277.5 73.0 L257.7 73.5 Z M275.7 49.8 L283.8 47.9 L308.9 54.1 L314.0 57.8 L308.9 59.1 L328.2 64.3 L322.4 69.4 L311.1 65.9 L320.4 73.9 L319.4 75.9 L308.9 72.9 L316.2 78.0 L308.7 76.9 L292.1 70.3 L281.8 70.6 L283.6 68.6 L294.6 68.2 L298.2 63.1 L296.4 60.9 L280.7 55.1 L253.7 54.4 L251.4 53.4 L254.3 52.2 L250.3 52.2 L249.4 49.3 L254.4 45.7 L261.6 45.0 L259.5 46.8 L261.7 48.5 L271.3 45.1 L276.1 48.0 Z M233.3 46.0 L243.3 44.2 L248.6 44.8 L235.0 49.8 Z M158.7 38.6 L169.2 34.7 L177.2 34.3 L174.7 37.4 Z M130.4 101.6 L134.0 99.7 L133.2 102.8 L135.6 105.1 Z M207.0 29.7 L219.9 31.1 L223.1 33.6 L207.8 32.3 L210.5 31.5 Z M156.9 115.2 L151.0 114.4 L143.4 109.0 L150.7 110.3 Z M153.0 43.6 L173.5 43.9 L179.1 45.9 L168.8 48.6 L165.4 51.7 L158.1 53.1 L150.2 50.4 L155.7 45.3 Z M195.6 36.7 L206.4 40.3 L188.3 43.3 L183.7 42.4 L189.5 41.2 L173.0 41.0 L179.4 37.6 L197.0 40.4 L193.1 37.7 Z M204.1 47.0 L209.8 52.8 L219.2 56.7 L214.6 56.9 L215.5 59.0 L205.7 57.8 L185.2 59.6 L174.1 55.7 L187.7 54.5 L172.5 54.1 L171.0 53.0 L177.5 51.9 L168.3 51.2 L180.0 46.3 L182.9 46.9 L181.5 48.2 L194.7 47.3 L199.5 51.0 L200.9 49.8 L198.9 47.0 Z M221.0 48.0 L217.9 46.2 L229.5 45.1 L227.6 47.2 L231.8 48.4 L231.3 50.9 L226.8 52.0 L215.3 48.6 Z M203.9 45.6 L207.6 45.4 L209.7 46.1 L207.3 47.9 Z M215.1 38.0 L228.5 38.2 L227.3 41.7 L215.3 40.1 Z M231.4 27.3 L243.3 24.3 L261.6 29.6 L252.7 32.5 L242.0 32.4 L239.0 31.2 L241.3 29.5 Z M245.6 22.5 L279.7 19.1 L328.2 20.5 L312.1 23.6 L318.1 23.6 L302.3 28.3 L286.4 29.7 L290.6 31.9 L278.4 35.5 L283.6 36.7 L276.2 38.4 L251.4 37.6 L256.2 35.6 L254.8 33.6 L264.0 34.6 L255.7 32.3 L263.6 29.6 L258.5 27.1 L272.6 26.5 L256.7 26.3 Z M291.1 62.7 L286.1 63.6 L285.5 62.3 L289.2 60.3 Z M227.2 55.2 L234.3 58.0 L232.6 59.0 L222.8 57.2 Z M320.8 111.5 L325.4 111.9 L328.3 113.6 L323.4 112.8 Z M322.2 119.3 L323.2 120.7 L327.7 121.0 L325.3 122.3 L321.8 121.1 Z"/>
            <path class="map-land" d="M158.8 113.9 L236.6 112.8 L245.4 116.3 L254.5 115.8 L270.7 124.0 L270.3 134.2 L292.0 125.0 L301.4 125.0 L307.7 118.2 L311.7 119.3 L314.0 125.5 L305.2 128.7 L303.3 132.4 L305.7 134.3 L295.2 136.3 L300.2 136.3 L294.6 136.8 L291.9 141.8 L290.2 140.3 L291.5 143.3 L289.1 146.6 L287.9 141.3 L288.0 144.2 L286.1 143.8 L289.6 151.2 L274.1 162.7 L277.6 175.3 L276.7 180.0 L273.0 178.1 L267.5 166.8 L260.0 165.6 L251.1 166.2 L251.6 169.0 L237.0 168.1 L230.2 172.7 L229.1 178.2 L224.9 176.7 L219.6 168.4 L211.3 168.7 L204.1 161.8 L191.6 163.0 L181.3 159.1 L174.6 159.6 L170.8 155.5 L164.9 153.9 L154.4 138.0 L155.8 123.5 L153.6 116.2 L158.0 116.6 L159.5 119.2 Z M66.5 195.3 L70.0 195.8 L67.5 197.5 Z M34.8 82.7 L39.8 82.5 L40.1 83.6 Z M70.4 90.4 L77.4 90.0 L70.8 91.7 Z M108.4 56.4 L108.3 82.5 L118.2 86.4 L123.7 83.9 L138.9 94.7 L137.4 97.8 L127.6 88.5 L120.5 88.3 L111.5 84.6 L91.3 80.9 L78.6 85.7 L81.6 79.8 L72.2 85.1 L74.2 86.5 L71.6 88.5 L59.9 94.5 L41.8 98.4 L59.2 91.6 L63.8 86.3 L50.1 87.0 L48.6 83.4 L40.7 81.9 L39.6 77.6 L42.9 74.6 L53.4 72.9 L51.3 71.1 L53.4 70.0 L41.8 71.0 L33.0 67.6 L43.1 65.1 L50.9 66.3 L36.8 60.1 L38.3 58.7 L65.1 51.8 Z M23.0 72.8 L26.4 73.1 L31.4 74.2 L29.1 75.1 Z"/>
            <path class="map-land" d="M742.7 113.3 L738.2 115.4 L736.6 119.4 L731.1 118.5 L729.1 123.5 L722.1 125.2 L724.6 130.1 L722.9 132.4 L706.1 129.7 L704.1 131.9 L697.7 131.4 L690.6 137.0 L685.3 135.6 L683.6 130.6 L680.3 128.5 L672.3 129.2 L662.5 123.4 L655.4 125.0 L655.5 135.3 L650.2 132.4 L645.8 133.9 L645.8 131.1 L639.7 126.1 L647.3 124.3 L647.3 119.9 L636.4 121.1 L629.1 115.6 L632.1 109.8 L634.9 111.5 L641.0 106.4 L654.8 109.4 L670.4 108.9 L666.6 105.7 L671.4 102.8 L670.7 100.0 L691.9 96.2 L704.0 101.4 L713.6 98.6 L722.3 108.7 L731.6 108.1 Z"/>
            <path class="map-land" d="M655.5 135.3 L655.4 125.0 L662.5 123.4 L672.3 129.2 L680.3 128.5 L683.6 130.6 L685.3 135.6 L689.6 137.0 L697.1 132.6 L695.6 134.7 L702.9 136.5 L699.4 138.5 L692.6 136.9 L688.1 140.1 L690.0 144.0 L688.4 146.8 L662.9 131.2 Z"/>
            <path class="map-land" d="M891.7 257.2 L910.1 266.9 L908.9 270.5 L918.6 279.4 L910.9 278.1 L902.1 271.2 L896.2 275.9 L891.8 275.3 Z M924.0 260.2 L924.5 263.2 L918.5 257.6 L919.3 256.9 Z M920.3 266.2 L915.9 267.5 L912.0 266.0 L918.9 265.2 L922.6 261.5 Z M929.9 264.8 L933.4 268.2 L933.0 268.9 L931.0 268.2 Z"/>
            <path class="map-land" d="M891.7 257.2 L891.8 275.3 L889.3 273.0 L882.3 273.4 L885.2 270.3 L883.1 265.0 L871.3 259.8 L869.4 261.4 L866.6 257.8 L871.4 256.2 L862.6 252.6 L872.2 252.2 L873.4 257.7 L876.3 259.4 L881.8 254.7 Z M847.1 274.7 L845.7 278.2 L842.9 278.4 L844.4 275.8 Z M872.8 269.2 L872.5 267.1 L873.6 265.1 L874.2 267.3 Z M827.5 238.5 L825.9 241.0 L830.5 247.5 L827.3 247.8 L822.6 261.1 L806.2 258.2 L802.6 248.8 L804.6 244.4 L807.0 247.9 L816.1 246.6 L818.4 246.0 L821.8 238.0 Z M855.3 259.4 L862.4 258.6 L863.4 260.7 Z M855.4 244.0 L857.5 246.9 L855.8 252.5 L853.9 247.2 Z M835.8 246.4 L847.9 246.1 L843.6 249.3 L833.8 249.3 L833.4 251.4 L835.9 253.9 L842.6 251.7 L837.5 255.3 L842.1 264.8 L839.5 264.7 L840.9 262.4 L837.5 262.7 L836.0 257.3 L832.8 265.8 L829.9 257.8 L832.8 249.6 Z M835.5 277.7 L830.5 276.5 L833.1 276.0 Z M833.1 274.5 L838.9 273.5 L841.4 272.5 L841.0 274.0 Z M827.5 272.5 L830.9 274.2 L824.3 275.1 Z M794.6 266.4 L812.8 269.3 L821.4 273.3 L792.7 269.0 Z M784.7 246.1 L794.7 258.5 L793.9 266.3 L785.0 261.7 L764.7 234.8 L770.8 235.4 L779.6 244.2 Z"/>
            <path class="map-land" d="M309.3 396.2 L311.8 399.6 L319.3 401.9 L309.4 402.4 Z M339.9 333.9 L337.5 345.6 L341.0 348.0 L342.3 352.5 L335.5 357.6 L326.8 357.9 L325.7 364.0 L319.1 364.1 L319.5 366.8 L323.7 368.2 L318.9 370.8 L317.9 375.1 L313.1 376.5 L312.3 378.6 L317.7 381.2 L307.9 390.9 L310.7 395.4 L300.2 394.5 L296.1 387.0 L302.2 374.4 L299.6 367.4 L303.3 357.1 L302.4 351.8 L306.1 345.0 L304.1 337.1 L310.3 324.7 L310.0 318.1 L315.9 310.6 L321.2 313.3 L325.4 311.2 L339.5 319.9 L337.2 325.3 L345.3 326.1 L349.6 321.0 L351.0 324.8 Z"/>
            <path class="map-land" d="M309.3 396.2 L309.4 402.4 L314.0 402.5 L310.7 404.5 L302.8 402.9 L292.6 396.8 L302.5 400.2 L304.8 397.0 Z M306.7 298.8 L311.6 313.5 L313.9 313.9 L310.0 318.1 L310.3 324.7 L304.1 337.1 L306.1 345.0 L302.4 351.8 L303.3 357.1 L299.6 367.4 L302.2 374.4 L296.1 387.0 L300.2 394.5 L309.5 395.3 L303.2 396.9 L301.6 399.6 L291.8 395.2 L290.0 385.2 L294.1 380.4 L289.9 379.6 L293.5 372.5 L296.6 373.5 L298.0 367.7 L293.5 370.1 L296.6 359.1 L295.6 353.2 L301.6 340.1 L304.5 301.0 Z"/>
            <path class="map-land" d="M581.5 262.5 L585.4 273.2 L579.8 273.7 L578.8 282.8 L582.3 283.8 L582.5 286.8 L575.5 282.2 L561.5 280.8 L560.4 270.3 L555.8 269.3 L548.5 272.4 L545.4 266.3 L533.8 266.1 L544.5 259.8 L554.1 236.0 L562.2 238.8 L571.3 235.4 L582.5 237.2 L586.6 243.9 L583.0 248.3 Z"/>
            <path class="map-land" d="M615.5 254.7 L613.8 242.3 L617.0 238.2 L624.9 236.1 L635.9 223.7 L636.0 218.3 L642.0 216.6 L635.0 235.2 Z"/>
            <path class="map-land" d="M608.9 263.0 L594.2 252.6 L597.3 244.7 L594.5 238.2 L598.1 234.7 L605.9 240.0 L616.3 239.1 L613.8 242.3 L615.5 254.7 Z"/>
            <path class="map-land" d="M568.2 227.1 L566.1 225.9 L565.2 225.1 L560.9 215.0 L564.0 206.4 L566.4 206.6 L566.3 194.4 L569.4 194.4 L569.4 188.9 L602.4 188.9 L604.1 198.3 L606.7 200.0 L602.4 202.9 L600.8 212.3 L595.2 220.5 L594.4 225.9 L591.0 216.0 L587.1 222.7 L583.3 221.4 L580.5 223.9 L574.3 223.7 L569.6 221.5 L566.4 226.1 Z"/>
            <path class="map-land" d="M566.2 195.6 L566.4 206.6 L564.0 206.4 L560.9 215.0 L563.5 219.0 L549.9 228.1 L542.4 229.4 L538.8 223.5 L543.0 222.3 L537.6 210.1 L542.4 203.8 L544.2 193.4 L541.3 186.5 L544.1 185.0 Z"/>
            <path class="map-land" d="M300.8 195.2 L300.8 199.9 L293.2 199.0 L299.1 198.1 L296.7 194.7 Z"/>
            <path class="map-land" d="M301.7 201.1 L301.1 194.8 L310.2 198.3 L303.7 198.8 Z"/>
            <path class="map-land" d="M996.5 52.5 L1000.0 51.3 L1000.0 53.2 Z M636.4 121.1 L629.7 126.1 L635.0 133.9 L632.8 135.7 L626.3 131.9 L611.0 129.3 L601.9 124.3 L608.7 119.3 L606.3 117.9 L610.4 116.9 L611.3 112.2 L598.2 109.5 L593.8 104.6 L588.3 105.3 L587.0 102.6 L590.8 101.8 L585.4 97.7 L585.8 95.7 L578.3 94.0 L575.8 90.3 L576.2 86.9 L580.9 83.3 L578.0 81.9 L587.5 75.4 L583.4 73.5 L584.6 71.7 L582.1 69.6 L583.9 67.2 L580.7 64.0 L583.3 61.9 L579.0 60.1 L579.4 58.2 L589.3 55.8 L614.1 62.6 L614.2 64.5 L606.6 66.7 L592.2 64.9 L596.7 66.9 L597.1 71.1 L602.8 72.6 L601.5 70.1 L603.3 69.0 L610.0 70.8 L612.3 70.1 L610.5 68.1 L616.9 65.3 L622.1 66.5 L623.7 64.6 L620.7 59.5 L628.5 60.4 L630.1 62.0 L626.6 63.9 L628.7 64.8 L649.2 58.7 L651.3 58.9 L648.6 60.6 L663.3 58.7 L666.5 60.3 L669.7 58.5 L666.8 56.9 L668.2 56.0 L690.3 60.9 L692.2 59.4 L685.9 57.1 L685.3 52.7 L694.3 47.1 L702.2 49.4 L699.6 51.6 L702.2 54.5 L701.6 58.3 L704.6 60.0 L698.0 65.8 L701.2 66.2 L708.5 61.8 L708.2 58.4 L704.4 56.6 L706.7 53.8 L703.1 51.5 L708.0 49.7 L707.4 47.7 L710.2 49.2 L709.1 51.8 L712.1 52.4 L710.8 50.3 L715.5 49.3 L726.4 50.7 L723.6 45.4 L741.2 44.6 L738.9 43.2 L742.1 41.3 L779.9 37.7 L789.9 34.2 L797.9 37.6 L808.5 36.9 L817.0 39.3 L803.9 43.9 L842.2 47.3 L842.4 45.2 L852.7 45.7 L864.7 53.4 L867.4 50.5 L888.5 51.4 L886.5 48.8 L890.2 47.6 L915.3 49.4 L924.9 53.2 L941.7 53.1 L947.1 57.1 L966.2 56.7 L971.0 59.2 L974.5 58.3 L972.2 56.5 L973.5 55.3 L1000.0 58.4 L1000.0 69.5 L992.8 70.5 L997.9 76.9 L982.4 78.7 L973.1 83.7 L969.2 81.7 L954.3 83.7 L950.0 88.2 L953.3 90.0 L950.3 97.6 L945.5 99.0 L944.5 102.2 L940.4 102.9 L935.5 108.3 L931.8 96.2 L933.1 92.3 L954.6 80.2 L956.9 76.2 L944.8 81.8 L942.5 78.4 L935.3 79.3 L928.4 84.0 L930.7 85.7 L920.2 86.7 L920.4 84.7 L916.1 84.3 L895.0 86.0 L875.4 98.0 L883.8 100.7 L888.6 99.5 L892.6 102.5 L889.1 115.4 L874.6 129.4 L867.4 129.8 L863.3 132.7 L864.0 125.1 L869.7 124.6 L875.1 115.3 L863.9 117.2 L859.4 112.7 L854.6 111.8 L849.9 103.4 L843.3 101.5 L833.8 103.5 L835.4 105.7 L827.4 112.5 L817.7 110.4 L801.3 113.1 L796.9 110.3 L788.0 110.9 L774.6 105.4 L770.2 111.9 L756.2 108.9 L742.7 113.3 L731.6 108.1 L722.3 108.7 L713.6 98.6 L704.0 101.4 L691.9 96.2 L670.7 100.0 L671.4 102.8 L666.6 105.7 L670.4 108.9 L654.8 109.4 L641.0 106.4 L634.9 111.5 L632.1 109.8 L629.1 115.6 Z M753.3 26.8 L766.5 24.3 L778.3 28.4 L777.6 30.9 L771.5 31.2 Z M781.3 29.9 L792.7 31.4 L776.2 33.6 Z M880.5 40.9 L893.0 38.6 L903.0 40.1 L900.8 42.2 L886.0 42.7 Z M911.7 40.7 L918.7 41.4 L905.9 41.2 Z M888.5 46.2 L894.6 44.8 L898.9 46.6 L894.7 46.7 Z M624.6 26.1 L639.0 25.2 L643.1 25.8 L632.2 27.7 Z M563.1 99.1 L558.0 99.1 L554.6 98.8 L559.1 96.7 Z M648.6 45.1 L654.5 41.4 L669.9 38.2 L691.3 37.4 L662.4 43.6 L653.9 49.0 L659.8 53.6 L643.3 51.5 L651.2 45.5 Z M897.0 100.8 L901.8 114.0 L897.7 113.0 L896.0 117.1 L898.6 121.8 L896.5 120.2 L894.7 122.3 L893.6 101.9 L896.1 100.7 L895.0 99.4 Z M0.0 58.4 L15.7 65.7 L15.1 63.7 L22.6 64.1 L28.1 66.7 L20.7 68.2 L19.6 71.5 L4.6 68.4 L3.6 66.4 L0.3 67.0 L0.0 69.5 Z M6.7 52.0 L0.0 53.2 L0.0 51.3 Z M590.2 124.1 L593.6 121.6 L601.5 123.7 L594.1 126.8 Z"/>
            <path class="map-land" d="M282.2 181.7 L283.6 180.1 L284.6 184.0 Z"/>
            <path class="map-land" d="M330.0 394.0 L337.4 391.9 L339.6 393.2 L335.0 395.0 Z"/>
            <path class="map-land" d="M529.0 28.7 L547.2 27.6 L559.8 30.7 L544.2 36.7 Z M586.4 56.8 L579.4 58.2 L580.6 56.2 L577.0 55.1 L568.7 59.3 L559.0 57.3 L555.2 60.0 L550.0 59.5 L537.7 72.1 L534.9 72.0 L533.1 74.6 L534.2 83.0 L530.6 86.5 L528.8 84.8 L523.3 88.0 L515.7 87.3 L513.9 77.9 L553.3 56.1 L578.2 52.3 L586.9 54.3 L583.3 55.0 Z M576.1 27.6 L564.0 29.4 L548.2 26.9 L563.7 26.0 Z M568.7 33.7 L562.5 34.9 L557.6 34.2 L563.6 32.1 Z"/>
            <path class="map-land" d="M370.1 20.5 L392.7 17.9 L424.7 18.0 L442.1 20.2 L411.4 21.7 L438.7 23.0 L435.6 24.6 L456.2 22.5 L466.1 24.2 L444.3 27.3 L450.7 27.4 L445.3 31.2 L445.4 34.3 L448.7 36.2 L439.8 37.1 L444.9 38.6 L445.6 41.0 L442.6 41.2 L446.2 43.6 L434.5 46.4 L438.1 49.5 L431.1 49.1 L439.6 53.7 L429.0 51.6 L430.0 53.5 L426.8 54.9 L437.9 55.2 L389.4 68.2 L381.1 75.9 L382.2 78.1 L379.5 83.1 L365.9 80.9 L356.6 73.3 L350.1 63.4 L358.7 55.8 L348.1 56.6 L349.0 53.3 L357.2 54.0 L344.9 51.0 L348.0 48.4 L337.3 40.2 L309.7 38.7 L301.7 36.1 L314.5 35.1 L296.4 33.2 L317.5 29.5 L311.0 27.5 L327.1 24.1 L326.0 22.9 L360.0 21.0 L376.3 23.2 Z"/>
            <path class="map-land" d="M691.5 385.1 L695.9 386.3 L696.0 386.8 L691.0 388.3 Z"/>
            <path class="map-land" d="M847.5 276.1 L849.9 273.4 L853.7 273.3 Z"/>
            <path class="map-land" d="M545.4 329.4 L555.3 329.1 L555.3 318.8 L558.0 324.5 L560.0 324.2 L564.8 320.2 L571.3 320.8 L581.8 311.4 L586.6 311.8 L588.7 317.7 L588.4 321.8 L586.2 321.5 L585.2 324.3 L591.2 324.3 L589.5 329.9 L578.4 341.0 L571.6 344.3 L562.7 344.1 L555.8 346.7 L551.0 344.8 L550.6 337.9 Z"/>
            <path class="map-land" d="M580.5 330.4 L578.1 334.8 L575.0 333.0 L578.0 330.1 Z"/>
            <path class="map-land" d="M174.6 159.6 L181.3 159.1 L191.6 163.0 L204.1 161.8 L211.3 168.7 L217.6 167.3 L224.9 176.7 L230.2 178.1 L228.1 187.7 L233.6 197.7 L237.7 199.6 L246.1 197.6 L249.2 191.7 L258.2 190.2 L256.0 199.3 L247.2 200.5 L246.0 202.1 L248.7 205.4 L245.1 205.4 L243.8 209.6 L239.2 205.7 L231.8 206.5 L212.5 199.2 L207.0 194.6 L205.5 186.7 L188.3 169.6 L185.7 163.4 L180.7 162.8 L196.1 185.1 L194.8 186.6 L188.4 181.3 L188.1 177.7 L180.4 173.0 L182.9 170.6 Z"/>
            <path class="map-land" d="M339.9 333.9 L350.6 339.0 L352.2 340.9 L350.5 345.5 L343.8 346.8 L337.7 344.2 Z"/>
            <path class="map-land" d="M351.7 343.8 L350.6 339.0 L339.9 333.9 L351.0 322.6 L348.3 321.5 L349.2 316.7 L346.1 316.5 L345.0 312.1 L339.1 311.4 L340.3 300.5 L338.2 295.3 L332.9 295.2 L331.9 288.3 L318.3 282.1 L318.5 277.1 L304.0 280.6 L304.2 276.4 L299.5 277.9 L294.5 270.9 L297.5 264.7 L305.9 261.9 L307.2 253.1 L305.5 248.5 L307.7 247.3 L306.1 245.2 L312.4 244.3 L317.9 247.8 L324.0 243.9 L320.0 238.7 L324.7 239.5 L331.3 235.6 L333.4 236.1 L333.4 242.3 L336.0 246.3 L344.5 245.0 L344.5 243.0 L352.9 244.1 L357.5 238.3 L361.2 245.2 L360.0 250.2 L364.9 250.7 L365.0 253.4 L367.2 251.6 L375.3 254.3 L376.2 257.5 L388.9 258.0 L401.1 264.3 L403.5 270.4 L402.4 275.0 L392.6 286.3 L390.9 299.6 L386.3 310.9 L367.6 319.1 L364.2 329.7 Z"/>
            <path class="map-land" d="M306.9 280.4 L318.5 277.1 L318.3 282.1 L331.9 288.3 L332.9 295.2 L338.2 295.3 L339.3 305.5 L328.4 304.5 L325.9 311.8 L322.3 311.1 L321.2 313.3 L315.9 310.6 L311.6 313.5 L306.7 298.8 L309.3 284.9 Z"/>
            <path class="map-land" d="M305.9 261.9 L297.5 264.7 L294.5 270.9 L299.5 277.9 L304.2 276.4 L304.0 280.6 L306.9 280.4 L309.3 284.9 L308.4 295.8 L304.5 301.0 L288.9 290.7 L273.9 263.2 L276.9 259.5 L276.5 262.3 L281.6 262.6 L283.8 258.3 L290.2 254.3 L291.4 250.2 L297.0 256.4 L305.4 257.6 L303.6 260.4 Z"/>
            <path class="map-land" d="M314.2 246.5 L312.4 244.3 L306.1 245.2 L307.7 247.3 L305.5 248.5 L307.2 253.1 L305.9 261.9 L303.6 260.4 L305.4 257.6 L297.0 256.4 L291.4 250.2 L284.9 248.9 L280.6 245.3 L285.8 239.3 L284.8 226.3 L289.8 223.8 L291.9 219.2 L301.7 215.6 L296.4 224.6 L300.1 230.6 L312.9 233.1 L311.6 242.2 Z"/>
            <path class="map-land" d="M285.1 225.9 L283.7 229.9 L280.2 225.0 L275.3 229.9 L269.9 227.6 L269.6 223.7 L273.8 225.6 L280.5 223.5 Z"/>
            <path class="map-land" d="M270.7 223.4 L269.5 227.2 L261.3 219.7 L267.6 219.6 Z"/>
            <path class="map-land" d="M267.6 219.6 L261.9 219.2 L256.5 214.1 L264.1 208.9 L269.0 208.3 Z"/>
            <path class="map-land" d="M269.0 208.3 L264.1 208.9 L257.5 213.9 L251.8 209.9 L255.8 205.9 L263.9 205.6 Z"/>
            <path class="map-land" d="M251.8 209.9 L256.3 211.7 L255.8 213.5 L249.7 211.8 Z"/>
            <path class="map-land" d="M243.8 209.6 L245.1 205.4 L248.7 205.4 L246.0 202.1 L247.2 200.5 L252.4 200.5 L252.1 205.9 L254.9 206.3 L251.8 209.9 L249.7 211.8 Z"/>
            <path class="map-land" d="M252.4 200.5 L255.3 199.0 L253.0 205.9 L252.1 205.9 Z"/>
            <path class="map-land" d="M331.3 235.6 L324.7 239.5 L320.0 238.7 L324.0 243.9 L315.8 248.0 L311.6 242.2 L312.9 233.1 L300.1 230.6 L296.4 224.6 L297.5 221.0 L300.1 217.8 L301.9 217.3 L299.8 222.6 L302.0 224.6 L301.7 219.5 L305.7 216.2 L310.6 220.7 L319.7 222.0 L328.1 220.2 L325.7 221.1 L334.0 226.8 L329.4 233.4 Z"/>
            <path class="map-land" d="M342.9 244.7 L337.4 246.5 L334.3 245.0 L333.4 236.1 L329.4 233.4 L334.0 226.8 L341.3 233.4 L338.8 238.7 Z"/>
            <path class="map-land" d="M348.5 243.6 L342.9 244.7 L340.0 240.7 L338.8 238.7 L341.3 233.4 L350.1 234.0 Z"/>
            <path class="map-land" d="M356.5 238.5 L352.9 244.1 L348.5 243.6 L350.1 234.0 Z M507.0 107.9 L522.5 113.8 L516.8 120.2 L520.7 128.6 L505.1 132.4 L494.7 129.4 L496.7 122.2 L487.2 114.8 L495.5 114.9 L494.6 111.7 L497.3 112.9 Z M524.4 134.5 L526.1 130.5 L525.6 135.1 Z"/>
            <path class="map-land" d="M290.6 250.4 L290.2 254.3 L283.8 258.3 L281.6 262.6 L276.5 262.3 L278.4 257.4 L275.1 256.2 L275.2 252.9 L277.5 247.9 L281.0 246.2 Z"/>
            <path class="map-land" d="M313.6 198.6 L317.8 199.4 L313.4 200.1 Z"/>
            <path class="map-land" d="M282.4 199.4 L286.4 198.9 L288.3 200.3 Z"/>
            <path class="map-land" d="M271.5 185.6 L282.4 187.5 L293.9 193.7 L284.0 194.8 L285.9 193.3 L281.3 190.0 L272.8 187.1 L264.0 189.2 Z"/>
            <path class="map-land" d="M586.6 311.8 L577.8 309.7 L570.2 299.3 L575.1 299.8 L584.1 293.1 L591.2 296.4 L590.7 306.4 Z"/>
            <path class="map-land" d="M581.8 311.4 L571.3 320.8 L564.8 320.2 L560.0 324.2 L558.0 324.5 L555.3 318.8 L558.1 300.7 L570.2 299.3 L577.8 309.7 Z"/>
            <path class="map-land" d="M558.1 300.7 L555.3 329.1 L545.4 329.4 L532.6 298.1 L569.7 298.8 Z"/>
            <path class="map-land" d="M453.6 212.2 L451.0 209.1 L455.2 204.3 L459.5 203.9 L466.2 209.4 L468.0 215.4 L453.7 215.6 L453.2 213.5 L461.5 212.5 Z"/>
            <path class="map-land" d="M468.0 215.4 L467.6 207.3 L484.6 206.9 L482.1 180.7 L486.3 180.6 L508.8 197.1 L511.9 196.8 L510.1 206.8 L497.0 208.4 L488.9 212.6 L485.0 221.2 L477.7 221.6 L474.6 215.8 Z"/>
            <path class="map-land" d="M452.6 191.7 L464.1 190.8 L464.2 185.3 L466.8 185.1 L466.8 178.0 L475.9 178.1 L475.9 173.9 L486.3 180.6 L482.1 180.7 L484.6 206.9 L467.6 207.3 L466.2 209.4 L459.5 203.9 L454.3 205.2 L454.8 194.2 Z"/>
            <path class="map-land" d="M507.5 232.6 L505.2 232.9 L502.1 220.9 L507.9 216.0 L510.5 220.2 Z"/>
            <path class="map-land" d="M541.3 186.5 L544.2 193.4 L542.4 203.8 L537.6 210.1 L540.5 213.0 L539.4 215.3 L536.3 212.2 L525.0 214.4 L515.1 211.5 L511.4 212.4 L510.0 217.6 L502.8 214.3 L501.0 208.5 L510.1 206.8 L511.9 196.8 L533.3 184.8 Z"/>
            <path class="map-land" d="M507.5 232.6 L512.1 211.8 L525.0 214.4 L536.3 212.2 L540.5 216.4 L532.6 230.6 L525.6 232.1 L523.6 236.7 L516.4 238.2 L512.0 232.6 Z"/>
            <path class="map-land" d="M540.3 214.3 L543.0 222.3 L538.8 223.5 L542.9 228.6 L540.2 236.9 L544.3 245.2 L526.8 243.7 L524.3 234.8 L528.1 230.4 L532.6 230.6 Z"/>
            <path class="map-land" d="M502.5 219.5 L505.2 232.9 L502.9 233.5 L499.9 220.3 Z"/>
            <path class="map-land" d="M500.1 219.4 L502.9 233.5 L492.1 236.1 L491.8 219.5 Z"/>
            <path class="map-land" d="M477.7 221.6 L492.1 223.2 L492.1 236.1 L478.6 237.9 L479.0 234.1 L476.1 232.0 Z"/>
            <path class="map-land" d="M461.9 215.0 L474.6 215.8 L477.7 221.6 L477.0 228.6 L474.4 229.7 L472.9 226.3 L470.8 226.8 L469.1 222.1 L463.2 225.3 L458.0 219.3 Z"/>
            <path class="map-land" d="M453.7 215.6 L461.9 215.0 L461.8 217.2 L458.0 219.3 Z"/>
            <path class="map-land" d="M476.6 228.6 L476.1 232.0 L479.0 234.1 L478.6 237.9 L468.2 231.2 L471.6 226.6 L474.4 229.7 Z"/>
            <path class="map-land" d="M463.2 225.3 L469.1 222.1 L471.6 226.6 L468.2 231.2 Z"/>
            <path class="map-land" d="M485.0 221.2 L488.1 213.3 L497.0 208.4 L501.0 208.5 L502.8 214.3 L506.0 214.9 L502.5 219.5 L491.8 219.5 L492.1 223.2 Z"/>
            <path class="map-land" d="M576.0 235.5 L567.8 235.8 L562.2 238.8 L554.1 236.0 L551.3 240.3 L547.6 239.6 L544.5 243.7 L540.2 234.9 L542.4 229.4 L549.9 228.1 L563.5 219.0 L565.2 225.1 Z"/>
            <path class="map-land" d="M551.3 240.3 L544.5 259.8 L540.5 263.8 L535.1 262.3 L533.1 264.0 L530.8 261.1 L532.9 259.5 L531.9 257.7 L534.9 255.4 L538.9 256.9 L540.1 253.7 L539.7 246.7 L536.9 246.3 L536.3 243.7 L544.3 245.2 L547.6 239.6 Z"/>
            <path class="map-land" d="M531.3 243.7 L536.0 243.6 L536.9 246.3 L539.7 246.7 L540.1 253.7 L538.9 256.9 L534.9 255.4 L531.9 257.7 L532.9 259.5 L530.8 261.1 L524.4 253.1 L526.4 247.2 L531.3 247.1 Z"/>
            <path class="map-land" d="M526.8 243.7 L531.3 243.7 L531.3 247.1 L526.4 247.2 Z"/>
            <path class="map-land" d="M585.4 273.2 L592.3 276.9 L592.3 288.8 L583.8 291.1 L584.1 293.1 L575.1 299.8 L564.5 298.7 L560.8 294.7 L560.9 285.8 L566.7 285.9 L566.4 280.4 L575.5 282.2 L582.5 286.8 L582.3 283.8 L578.8 282.8 L579.0 275.5 Z"/>
            <path class="map-land" d="M591.0 275.6 L595.2 278.2 L596.0 287.7 L599.1 290.6 L597.3 296.7 L595.7 290.6 L590.8 288.1 L593.0 279.2 Z"/>
            <path class="map-land" d="M596.0 282.0 L604.1 282.1 L612.0 278.7 L613.3 290.8 L609.6 296.4 L596.6 305.0 L598.5 317.0 L589.1 324.3 L586.6 311.8 L590.7 306.4 L591.2 296.4 L584.3 294.1 L583.8 291.1 L592.3 288.8 L595.7 290.6 L597.3 296.7 L599.1 290.6 L596.0 287.7 Z"/>
            <path class="map-land" d="M589.1 324.3 L585.2 324.3 L586.2 321.5 L588.4 321.8 Z"/>
            <path class="map-land" d="M533.1 264.0 L535.1 263.9 L533.8 266.1 Z M534.2 266.9 L545.4 266.3 L548.5 272.4 L555.8 269.3 L560.4 270.3 L561.5 280.8 L566.7 281.2 L566.7 285.9 L560.9 285.8 L560.8 294.7 L564.5 298.7 L532.6 298.1 L538.2 281.4 Z"/>
            <path class="map-land" d="M584.6 256.7 L585.4 259.3 L581.5 262.5 L580.6 257.9 Z"/>
            <path class="map-land" d="M599.2 159.1 L597.2 161.5 L597.0 168.1 L595.2 163.3 L597.5 158.1 Z"/>
            <path class="map-land" d="M601.7 155.0 L597.6 158.1 L601.2 153.9 Z"/>
            <path class="map-land" d="M636.7 283.4 L639.9 293.6 L638.0 293.6 L630.8 319.3 L626.1 321.1 L622.3 319.4 L620.4 313.3 L623.5 304.0 L622.1 298.4 L623.5 295.0 L628.6 293.8 Z"/>
            <path class="map-land" d="M453.2 213.5 L458.1 211.5 L461.5 212.5 Z"/>
            <path class="map-land" d="M526.3 165.8 L520.9 155.3 L523.4 147.4 L526.4 146.3 L530.6 147.0 L528.2 154.6 L531.9 158.0 Z"/>
            <path class="map-land" d="M475.9 173.9 L475.9 169.9 L496.4 160.4 L494.0 152.3 L496.6 150.8 L523.4 147.4 L520.9 155.3 L527.2 168.3 L525.9 177.5 L533.3 184.8 L515.8 195.6 L508.8 197.1 Z"/>
            <path class="map-land" d="M598.7 160.0 L607.8 157.3 L608.9 160.7 L602.8 162.5 L605.6 165.3 L600.2 168.9 L597.0 168.1 Z"/>
            <path class="map-land" d="M643.3 182.7 L650.0 183.0 L656.3 178.6 L652.8 187.5 L644.4 186.1 Z"/>
            <path class="map-land" d="M641.1 181.2 L641.0 179.2 L642.5 177.5 L643.4 180.0 Z"/>
            <path class="map-land" d="M631.4 166.5 L634.5 170.7 L629.4 169.2 Z"/>
            <path class="map-land" d="M608.9 160.7 L607.8 157.3 L613.9 154.4 L614.7 149.0 L618.8 146.2 L624.4 146.7 L628.0 150.9 L626.2 155.6 L631.5 159.8 L634.9 166.9 L624.2 168.9 Z"/>
            <path class="map-land" d="M652.8 194.4 L656.7 180.8 L666.1 188.0 L660.6 193.8 L660.3 197.4 L647.5 203.7 L644.4 197.2 Z"/>
            <path class="map-land" d="M785.0 216.1 L786.1 210.5 L794.6 211.4 L795.8 209.5 L798.9 212.4 L798.6 215.7 L793.9 217.9 L795.1 219.6 L787.5 220.5 Z"/>
            <path class="map-land" d="M792.3 210.4 L786.1 210.5 L785.0 216.1 L778.0 212.8 L775.6 224.3 L783.7 232.7 L781.0 234.2 L772.6 226.8 L776.6 217.0 L772.8 208.0 L774.7 205.1 L770.5 198.8 L778.1 193.3 L781.3 195.9 L780.7 201.4 L786.7 199.1 L790.9 201.6 L793.3 206.7 Z"/>
            <path class="map-land" d="M798.3 210.5 L792.3 210.4 L793.3 206.7 L788.8 199.3 L780.7 201.4 L781.3 195.9 L778.1 193.3 L782.8 191.2 L782.4 188.0 L786.7 192.3 L790.1 192.3 L791.2 194.8 L788.6 196.5 L798.1 205.8 Z"/>
            <path class="map-land" d="M781.0 189.3 L770.5 198.8 L774.7 205.1 L772.8 208.0 L776.6 217.0 L773.8 222.4 L773.6 213.5 L769.9 203.0 L764.9 206.3 L761.6 205.5 L762.0 199.4 L756.4 190.3 L764.2 176.2 L769.8 174.8 L770.4 171.5 L774.1 173.6 L771.1 183.6 L774.1 183.2 L775.7 188.6 Z"/>
            <path class="map-land" d="M789.8 220.9 L795.1 219.6 L793.9 217.9 L798.6 215.7 L798.8 207.8 L788.6 196.5 L791.2 194.8 L790.1 192.3 L786.7 192.3 L783.8 187.6 L792.6 185.1 L800.1 190.1 L793.5 197.1 L802.4 207.6 L803.3 217.6 L792.1 226.1 Z"/>
            <path class="map-land" d="M862.9 132.2 L854.3 139.6 L856.1 143.4 L846.4 144.1 L848.3 140.6 L845.2 139.1 L847.4 137.3 L852.4 133.8 L856.1 134.8 L861.1 130.6 Z"/>
            <path class="map-land" d="M850.5 145.1 L856.5 142.7 L859.6 147.8 L858.6 152.5 L851.3 154.5 L850.3 148.0 L852.4 147.5 Z"/>
            <path class="map-land" d="M743.8 113.1 L756.2 108.9 L770.2 111.9 L774.6 105.4 L788.0 110.9 L796.9 110.3 L801.3 113.1 L824.1 111.4 L821.5 117.4 L828.0 116.5 L832.7 119.3 L815.2 125.5 L810.8 124.7 L810.6 128.5 L806.7 130.9 L791.6 134.5 L767.6 131.3 L764.7 127.1 L752.6 124.2 L752.7 119.8 Z"/>
            <path class="map-land" d="M770.4 171.5 L769.8 174.8 L764.2 176.2 L757.4 188.8 L756.0 184.4 L754.7 186.2 L753.2 184.7 L756.6 180.6 L749.8 179.8 L746.0 176.5 L747.0 179.9 L744.7 181.9 L746.9 189.7 L741.6 190.3 L740.3 194.0 L723.1 205.8 L721.8 221.2 L715.4 227.9 L704.3 205.6 L701.8 190.7 L695.8 192.0 L689.4 184.2 L697.3 182.3 L693.1 175.2 L699.4 172.5 L709.1 160.4 L704.9 154.7 L716.2 151.4 L719.2 154.7 L718.7 162.5 L725.3 166.2 L722.5 170.0 L731.4 174.0 L744.6 176.6 L746.5 172.0 L749.3 175.8 L755.6 175.4 L754.7 172.9 L767.0 168.2 L767.4 171.1 Z"/>
            <path class="map-land" d="M756.0 184.4 L756.6 192.6 L753.9 186.8 L751.4 186.7 L750.8 189.3 L747.3 188.7 L744.7 181.9 L747.0 179.9 L746.0 176.5 L749.8 179.8 L756.6 180.6 L753.2 184.7 L754.7 186.2 Z"/>
            <path class="map-land" d="M754.7 172.9 L755.6 175.4 L746.8 174.7 L750.0 171.4 Z"/>
            <path class="map-land" d="M744.8 172.6 L744.6 176.6 L742.3 176.7 L722.5 170.0 L726.5 165.5 Z"/>
            <path class="map-land" d="M716.2 151.4 L704.9 154.7 L709.1 160.4 L699.4 172.5 L693.1 175.2 L697.3 182.3 L689.4 184.2 L684.4 179.4 L670.8 180.3 L671.9 177.1 L675.9 175.7 L669.1 167.1 L684.3 167.0 L685.9 163.0 L692.5 161.4 L699.6 148.6 L708.8 146.9 Z"/>
            <path class="map-land" d="M679.9 146.9 L692.2 146.8 L696.7 143.1 L699.6 147.9 L703.5 145.8 L708.8 146.9 L698.0 149.8 L698.9 152.4 L696.9 155.6 L694.3 155.5 L695.3 157.3 L692.5 161.4 L685.9 163.0 L684.3 167.0 L669.1 167.1 L671.6 164.6 L668.2 158.4 L670.0 151.0 L675.0 151.7 Z"/>
            <path class="map-land" d="M688.4 146.8 L690.0 144.0 L688.1 140.1 L696.3 136.2 L697.3 138.2 L693.0 140.2 L704.7 140.5 L708.3 146.1 L699.6 147.9 L696.7 143.1 L692.2 146.8 Z"/>
            <path class="map-land" d="M695.6 134.7 L706.1 129.7 L722.9 132.4 L704.7 140.5 L693.0 140.2 L702.9 136.5 Z"/>
            <path class="map-land" d="M645.8 133.9 L650.2 132.4 L654.0 135.4 L658.6 135.2 L662.9 131.2 L684.8 146.2 L682.6 145.4 L672.9 152.0 L659.3 144.4 L649.8 146.7 L649.7 141.8 L646.4 138.8 L647.0 136.5 L652.0 136.2 L649.2 133.0 L646.7 135.7 Z"/>
            <path class="map-land" d="M634.9 166.9 L631.5 159.8 L626.2 155.6 L628.0 150.9 L622.8 144.5 L622.5 140.5 L628.2 142.4 L633.5 140.0 L636.7 145.6 L641.2 147.6 L657.3 144.1 L669.8 148.6 L668.2 158.4 L671.6 164.6 L669.1 167.1 L675.9 175.7 L671.9 177.1 L670.8 180.3 L659.4 178.5 L658.3 175.1 L648.6 175.5 L643.1 172.6 L639.2 166.3 Z"/>
            <path class="map-land" d="M599.2 159.1 L602.1 147.7 L617.6 146.6 L614.7 149.0 L613.9 154.4 L602.3 160.2 Z"/>
            <path class="map-land" d="M629.2 142.3 L621.3 138.2 L621.1 135.9 L626.6 136.6 Z"/>
            <path class="map-land" d="M530.6 86.5 L535.1 79.7 L533.1 74.6 L546.6 61.1 L557.3 58.0 L565.4 61.3 L566.4 66.6 L561.6 67.4 L559.4 71.1 L549.6 75.7 L547.6 79.6 L552.2 83.1 L546.7 86.9 L544.1 94.2 L536.0 96.2 Z"/>
            <path class="map-land" d="M578.3 94.0 L585.8 95.7 L585.4 97.7 L590.8 101.8 L587.0 102.6 L588.3 105.3 L584.9 107.4 L565.4 106.7 L565.2 100.2 L570.9 99.2 Z"/>
            <path class="map-land" d="M584.9 107.4 L593.8 104.6 L598.2 109.5 L611.3 112.2 L610.4 116.9 L597.3 123.0 L588.0 120.3 L579.7 124.2 L580.2 121.0 L583.4 121.0 L579.6 116.3 L569.1 117.4 L561.3 115.5 L566.5 109.9 L565.4 106.7 Z"/>
            <path class="map-land" d="M565.2 100.2 L566.7 109.2 L563.3 113.8 L544.9 109.9 L539.1 102.8 L539.2 100.7 L549.0 97.6 Z"/>
            <path class="map-land" d="M547.2 116.3 L544.5 120.3 L540.6 121.0 L526.3 119.2 L535.9 118.1 L537.8 114.2 Z"/>
            <path class="map-land" d="M547.2 116.3 L563.1 117.0 L558.4 121.3 L551.3 122.9 L545.0 119.9 Z"/>
            <path class="map-land" d="M573.9 116.1 L579.6 116.3 L583.4 121.0 L580.2 121.0 L578.4 123.6 L578.1 120.0 Z"/>
            <path class="map-land" d="M578.4 123.6 L582.2 124.2 L579.3 128.6 L563.7 128.3 L556.2 121.9 L564.3 116.4 L573.9 116.1 L578.1 120.0 Z"/>
            <path class="map-land" d="M573.6 95.5 L570.9 99.2 L565.2 100.2 L558.5 94.4 L569.1 93.4 Z"/>
            <path class="map-land" d="M575.8 90.3 L578.3 94.0 L573.6 95.5 L569.1 93.4 L558.5 94.4 L562.6 89.6 L564.8 91.6 L569.9 89.0 Z"/>
            <path class="map-land" d="M577.7 84.8 L575.8 90.3 L567.5 89.5 L564.8 85.6 Z"/>
            <path class="map-land" d="M539.2 100.7 L541.7 108.0 L534.0 110.4 L537.8 114.2 L535.9 118.1 L520.7 117.7 L522.5 113.8 L516.8 110.8 L519.7 100.9 L522.6 101.3 L523.7 97.3 L527.6 97.3 L530.4 100.0 L534.8 98.7 Z"/>
            <path class="map-land" d="M563.8 135.2 L563.7 128.3 L579.3 128.6 L577.8 133.3 Z"/>
            <path class="map-land" d="M573.0 151.9 L568.7 153.0 L565.3 152.0 L565.8 150.8 Z M558.4 136.5 L573.9 134.5 L565.9 137.0 L567.8 138.5 L562.9 138.2 L566.8 145.4 L564.2 144.7 L564.3 148.8 L562.5 148.9 L556.0 139.9 Z"/>
            <path class="map-land" d="M624.4 146.7 L602.1 147.7 L600.4 150.5 L600.4 148.2 L596.4 147.8 L582.5 149.6 L576.8 148.2 L572.7 140.4 L581.2 135.5 L593.1 133.3 L606.5 136.3 L618.4 134.5 L624.4 139.7 L622.5 140.5 Z M572.5 133.8 L577.8 133.3 L580.5 135.3 L573.2 138.5 Z"/>
            <path class="map-land" d="M558.4 136.5 L556.0 139.9 L553.9 138.2 L554.8 131.4 Z"/>
            <path class="map-land" d="M546.0 120.8 L553.9 124.3 L543.8 125.5 L551.3 132.0 L544.5 129.1 L541.4 124.8 L537.9 124.6 Z"/>
            <path class="map-land" d="M526.7 118.0 L528.8 120.9 L520.2 122.8 L516.7 121.5 L518.7 117.9 Z"/>
            <path class="map-land" d="M517.1 108.9 L515.8 112.4 L507.0 107.9 L513.8 107.0 Z"/>
            <path class="map-land" d="M519.2 101.4 L517.1 108.9 L509.2 107.4 L513.1 102.5 Z"/>
            <path class="map-land" d="M474.9 133.7 L482.3 135.1 L478.2 147.7 L475.3 147.6 L473.5 142.4 Z"/>
            <path class="map-land" d="M479.3 147.0 L479.2 139.9 L482.3 135.1 L474.9 133.7 L473.9 130.5 L477.8 128.5 L508.3 132.0 L502.3 136.1 L500.3 142.4 L494.0 148.1 L485.1 150.1 Z"/>
            <path class="map-land" d="M482.8 100.4 L481.1 104.8 L472.3 106.1 L474.5 103.2 L473.1 100.3 L479.0 96.9 L479.0 99.8 Z"/>
            <path class="map-land" d="M956.8 305.9 L964.2 311.6 L955.6 305.8 Z"/>
            <path class="map-land" d="M946.8 277.4 L944.0 277.2 L943.6 275.7 L945.5 276.1 Z"/>
            <path class="map-land" d="M995.9 354.7 L988.9 364.7 L985.1 364.7 L986.7 362.4 L982.8 359.7 L985.3 353.8 L979.5 345.9 L984.2 348.0 L988.8 354.3 Z M964.0 375.3 L980.0 362.5 L984.0 364.9 L980.8 371.8 L976.3 372.9 L973.9 377.5 L970.4 379.6 L963.0 378.4 Z"/>
            <path class="map-land" d="M902.1 363.1 L911.9 363.5 L910.9 370.0 L905.7 371.0 Z M850.4 339.5 L843.5 344.1 L833.0 344.4 L827.8 347.4 L819.5 345.0 L821.7 339.5 L814.8 322.5 L817.3 323.1 L815.0 317.7 L815.9 312.4 L824.2 307.5 L835.7 304.7 L841.7 295.6 L844.1 297.4 L843.1 296.1 L849.1 289.5 L853.0 288.4 L860.1 291.6 L862.8 284.8 L868.3 283.7 L866.2 281.3 L867.7 280.9 L875.8 284.0 L879.1 282.9 L880.4 284.3 L876.4 291.7 L889.5 299.2 L892.4 295.5 L895.9 279.6 L899.8 290.4 L903.8 291.6 L906.6 302.7 L913.5 306.6 L915.8 312.1 L918.7 312.2 L924.6 320.2 L926.6 328.1 L924.7 337.9 L916.7 354.0 L906.4 358.4 L902.9 355.3 L898.9 357.8 L890.7 355.6 L887.7 350.4 L883.7 348.9 L883.9 345.5 L880.1 347.9 L882.8 341.4 L877.7 346.9 L873.0 340.6 L864.8 337.5 Z"/>
            <path class="map-land" d="M727.2 229.1 L726.8 232.0 L723.2 233.4 L722.6 222.7 Z"/>
            <path class="map-land" d="M804.1 199.5 L801.7 196.2 L807.7 194.2 L806.5 198.1 Z M704.7 140.5 L724.6 130.1 L722.1 125.2 L729.1 123.5 L731.1 118.5 L736.6 119.4 L738.2 115.4 L743.8 113.1 L752.7 119.8 L752.6 124.2 L764.7 127.1 L767.6 131.3 L791.6 134.5 L803.5 131.9 L810.6 128.5 L810.8 124.7 L815.2 125.5 L826.2 120.4 L832.4 120.3 L828.0 116.5 L820.8 116.3 L824.1 111.4 L831.4 110.7 L835.4 105.7 L833.8 103.5 L839.6 101.6 L849.9 103.4 L854.6 111.8 L859.4 112.7 L863.9 117.2 L875.1 115.3 L869.7 124.6 L864.0 125.1 L862.9 132.2 L861.1 130.6 L856.1 134.8 L852.4 133.8 L836.3 142.0 L839.4 137.7 L837.9 136.3 L826.5 142.4 L832.5 146.8 L835.6 144.8 L839.9 146.0 L831.0 153.0 L838.6 162.0 L836.8 164.8 L839.1 167.1 L838.0 171.6 L829.6 181.8 L821.9 186.7 L807.7 190.6 L806.8 193.5 L805.2 190.6 L797.3 189.4 L792.6 185.1 L782.4 188.0 L782.8 191.2 L775.7 188.6 L774.1 183.2 L771.1 183.6 L774.1 173.6 L767.4 171.1 L767.0 168.2 L757.0 172.5 L750.0 171.4 L746.7 174.2 L746.5 172.0 L738.4 171.7 L718.7 162.5 L719.2 154.7 L711.6 150.3 Z"/>
            <path class="map-land" d="M837.5 179.7 L836.6 186.7 L835.4 189.0 L833.6 184.6 Z"/>
            <path class="map-land" d="M529.0 119.7 L538.4 120.8 L538.7 123.4 L534.2 123.9 L535.0 127.5 L551.0 137.9 L550.8 139.4 L546.9 137.7 L547.4 141.9 L543.6 144.7 L544.7 141.8 L542.8 138.8 L531.1 132.3 L528.3 128.0 L524.7 126.8 L520.7 128.6 L519.0 122.2 Z M534.5 145.5 L543.1 143.8 L541.9 148.3 Z M522.7 136.2 L527.2 137.5 L526.9 141.2 L524.5 141.9 Z"/>
            <path class="map-land" d="M527.6 97.3 L523.7 97.3 L522.5 92.9 L529.4 89.6 L530.3 93.2 Z M534.4 94.1 L533.6 97.8 L530.7 96.2 L530.3 95.1 Z"/>
            <path class="map-land" d="M484.3 98.5 L479.0 99.8 L479.0 96.9 Z M491.4 101.7 L486.0 95.0 L484.5 96.4 L482.9 92.3 L486.1 87.1 L491.7 87.1 L488.7 90.1 L494.6 89.8 L491.3 94.5 L504.7 103.5 L504.0 107.5 L484.0 110.7 L490.5 107.1 L485.4 105.6 L488.3 104.7 L487.3 101.4 Z"/>
            <path class="map-land" d="M459.7 65.4 L459.1 67.2 L462.2 69.1 L448.2 73.6 L436.8 72.3 L439.5 71.1 L433.5 69.7 L438.3 68.4 L432.4 67.7 L438.5 65.5 L442.8 67.4 Z"/>
            <path class="map-land" d="M628.9 133.7 L632.8 135.7 L635.0 133.9 L640.0 138.2 L637.7 138.4 L635.8 143.6 L633.5 140.0 L629.2 142.3 L626.7 139.2 L624.9 135.4 L629.2 135.9 Z M628.2 142.4 L626.3 142.0 L624.4 139.7 L627.1 140.4 Z"/>
            <path class="map-land" d="M611.0 129.3 L626.3 131.9 L629.5 135.6 L615.4 134.6 L615.1 131.5 Z"/>
            <path class="map-land" d="M836.8 216.1 L834.2 212.6 L837.6 213.7 Z M841.7 224.9 L841.5 219.8 L842.6 221.5 L844.7 218.8 Z M848.4 222.9 L851.5 230.0 L850.5 232.6 L849.5 229.7 L848.2 231.1 L848.3 234.5 L845.1 232.9 L843.4 228.2 L838.7 230.0 L843.0 225.9 L848.5 225.0 Z M832.5 220.7 L825.5 226.8 L832.0 218.4 Z M839.8 199.4 L838.1 210.2 L844.3 211.7 L844.7 215.2 L835.1 211.5 L836.1 209.7 L833.1 207.2 L835.3 198.6 Z M838.9 221.0 L838.6 217.0 L842.0 217.8 Z M848.6 216.2 L849.4 219.3 L847.3 218.6 L846.7 221.8 L845.2 215.1 Z"/>
            <path class="map-land" d="M778.0 232.0 L786.0 234.7 L789.5 246.4 L781.6 242.3 Z M827.5 238.5 L821.8 238.0 L818.4 246.0 L807.0 247.9 L805.1 246.3 L804.6 244.4 L808.8 244.9 L817.2 237.4 L820.4 238.0 L824.2 230.8 L831.1 235.0 Z"/>
            <path class="map-land" d="M820.7 234.9 L820.4 238.0 L818.5 238.9 L817.2 237.4 Z"/>
            <path class="map-land" d="M538.4 120.8 L545.0 119.9 L546.0 120.8 L542.6 123.7 L538.1 123.6 Z"/>
            <path class="map-land" d="M580.6 56.2 L579.0 60.1 L583.3 61.9 L580.7 64.0 L583.9 67.2 L582.1 69.6 L584.6 71.7 L583.4 73.5 L587.5 75.4 L586.5 76.8 L578.0 81.9 L563.5 83.8 L559.2 81.3 L559.8 74.5 L570.6 69.1 L565.5 65.6 L565.4 61.3 L557.3 58.0 L568.7 59.3 L577.0 55.1 Z"/>
            <path class="map-land" d="M562.7 113.7 L560.8 115.8 L549.6 117.3 L546.9 115.4 L551.5 112.5 Z"/>
            <path class="map-land" d="M541.7 108.0 L548.8 110.1 L552.4 112.5 L539.8 115.1 L534.8 112.4 L534.0 110.4 Z"/>
            <path class="map-land" d="M601.2 209.9 L602.4 202.9 L606.7 200.0 L609.1 205.8 L619.7 214.7 L611.2 209.7 Z"/>
            <path class="map-land" d="M894.1 141.2 L889.6 152.4 L881.2 153.9 L877.2 157.0 L875.2 153.9 L863.9 155.9 L866.7 157.9 L864.8 162.6 L861.7 162.7 L862.4 160.2 L859.5 157.5 L868.4 151.6 L876.9 151.3 L879.8 146.4 L881.6 147.7 L887.3 143.8 L889.7 135.6 L892.7 135.1 Z M901.7 127.9 L903.7 126.7 L904.3 129.8 L897.7 133.3 L893.4 131.4 L891.9 134.5 L888.8 134.5 L888.4 131.8 L892.7 129.5 L894.4 123.5 Z M867.7 157.0 L872.0 154.5 L874.4 156.1 L869.5 159.2 Z"/>
            <path class="map-land" d="M335.8 303.8 L339.1 311.4 L345.0 312.1 L346.1 316.5 L349.2 316.7 L345.3 326.1 L337.2 325.3 L339.5 319.9 L325.9 311.8 L328.4 304.5 Z"/>
            <path class="map-land" d="M644.4 197.2 L647.5 203.7 L644.9 206.7 L620.8 214.9 L618.3 207.7 L620.5 201.2 L630.6 202.9 L636.4 198.3 Z"/>
            <path class="map-land" d="M597.1 168.5 L604.2 166.7 L605.6 165.3 L602.8 162.5 L608.9 160.7 L624.2 168.9 L631.8 169.4 L639.3 175.9 L644.4 186.1 L653.4 186.9 L652.8 194.4 L636.4 198.3 L630.6 202.9 L620.5 201.2 L618.8 204.6 L608.7 190.9 L606.9 184.2 L596.2 172.1 Z"/>
            <path class="map-land" d="M594.4 152.6 L591.5 151.7 L596.0 150.9 Z"/>
            <path class="map-land" d="M494.0 152.3 L496.4 160.4 L475.9 169.9 L475.6 174.7 L468.4 175.3 L459.0 190.3 L452.7 190.5 L459.9 177.1 L473.4 166.9 L472.7 163.4 L476.0 157.7 L483.5 150.7 Z"/>
            <path class="map-land" d="M602.4 188.9 L569.4 188.9 L569.9 162.3 L580.3 164.2 L595.2 163.3 L597.0 168.1 L594.9 172.7 L589.8 167.3 L598.7 185.8 Z"/>
            <path class="map-land" d="M569.2 161.4 L569.4 194.4 L566.2 195.6 L544.1 185.0 L539.3 187.5 L528.6 182.3 L525.9 177.5 L527.6 162.8 L531.9 158.0 L553.0 165.9 L557.9 159.1 Z"/>
            <path class="map-land" d="M632.7 227.8 L624.9 236.1 L609.9 240.5 L600.4 237.6 L591.5 228.4 L601.2 209.9 L604.4 210.5 L605.3 208.4 L615.6 212.6 L617.6 215.2 L616.0 219.3 L618.8 219.6 L621.3 224.5 Z"/>
            <path class="map-land" d="M617.6 215.2 L620.3 215.6 L618.8 219.6 L616.0 219.3 Z"/>
            <path class="map-land" d="M636.0 218.3 L635.9 223.7 L632.7 227.8 L621.3 224.5 L618.2 220.6 L619.8 218.2 L622.5 221.0 Z"/>
            <path class="map-land" d="M594.2 252.6 L582.2 253.7 L586.8 239.5 L594.5 238.2 L595.8 240.1 L597.3 244.7 Z"/>
            <path class="map-land" d="M584.5 253.2 L585.4 256.4 L580.6 257.9 L581.4 254.5 Z"/>
            <path class="map-land" d="M551.6 131.5 L545.7 127.7 L544.3 124.4 L553.8 125.4 Z"/>
            <path class="map-land" d="M562.2 132.4 L563.8 135.2 L557.2 135.9 L557.7 133.2 Z"/>
            <path class="map-land" d="M552.3 122.5 L556.2 121.9 L563.1 126.2 L562.6 132.1 L553.4 129.1 Z"/>
            <path class="map-land" d="M555.8 131.7 L553.8 133.7 L551.3 132.0 L553.4 129.1 Z"/>
            <path class="map-land" d="M557.2 133.7 L557.3 130.0 L560.5 131.4 L559.9 132.7 Z"/>
            <path class="map-land" d="M327.9 222.0 L330.8 219.8 L330.7 221.9 Z"/>
            <path class="map-land" d="M585.6 240.3 L582.5 237.2 L577.7 237.8 L566.4 226.1 L571.6 221.1 L574.3 223.7 L580.5 223.9 L583.3 221.4 L587.1 222.7 L590.0 219.2 L589.1 216.7 L592.2 216.2 L594.4 225.9 L591.5 228.4 L598.1 234.7 L592.8 239.5 Z"/>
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
          <p class="pv-sub" data-setting="hero_subtitle" dir="auto">Join users worldwide protecting their privacy and accessing an open internet with ${protocols.length} adaptive engines — fast, private, and 100% free.</p>
          <div class="pv-hero-actions">
            <a id="ox-hero-dl" class="btn btn-primary btn-lg" href="/downloads/">Get Oryvex VPN</a>
            <a class="pv-text-cta" href="/protocols/">Explore Protocols</a>
          </div>
          <p id="ox-hero-os-note" class="pv-guarantee">100% Free · Zero Logs · No Account Required · Release <span data-live-version>${esc(LIVE_VER)}</span></p>

          <div class="pv-trust-row">
            <div class="pv-trust-item">
              <div class="pv-trust-seal" aria-hidden="true">SHA<br>256</div>
              <div class="pv-trust-copy">
                <span>Auditable &amp; verifiable</span>
                <strong data-setting="trust_1">Verified Builds</strong>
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
            <img class="pv-bento-bg" src="/assets/images/feature-security.webp" alt="Translucent royal blue sapphire cryptographic shield" width="960" height="1280" loading="lazy">
            <div class="pv-bento-copy">
              <h3>Stay safe from censorship</h3>
              <p>Switch seamlessly across ${protocols.length} adaptive engines — including MASQUE HTTP/3, WireGuard, and local C11 DPI Bypass v2.</p>
            </div>
          </article>
          <article class="pv-bento-card pv-bento-dark">
            <img class="pv-bento-bg" src="/assets/images/feature-access.webp" alt="Traveler connecting securely on a laptop in an evening lounge" width="960" height="1280" loading="lazy">
            <div class="pv-bento-copy">
              <h3>Access the open web anywhere</h3>
              <p>Connect through 53+ Towix exit countries with Auto fastest-exit selection, global .ir whitelisting, and mirror-backed updates that keep working even when domains are throttled.</p>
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
          <div class="pv-why-media">
            <img class="pv-why-img" src="/assets/images/why-privacy.webp" alt="Nine adaptive glass routing conduits converging into a royal blue optical core" width="1200" height="900" loading="lazy">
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
          <div class="stat-tile"><div class="stat-num">0</div><div class="t-small">Logs &amp; Trackers</div></div>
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
              <tr><td data-label="Capability">Verifiable SHA-256 Releases</td><td data-label="OryvexVPN" class="cmp-yes cmp-col-hi">✓ SHA-256 verified builds</td><td data-label="Typical VPN" class="cmp-no">Unverified installers</td></tr>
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
          <article class="card"><span class="step-num">2</span><h3 class="t-h3">Pick Auto or a specialized engine</h3><p class="t-small">Use Auto for parallel route racing, DPI Bypass v2 for local desync, Towix Core for Auto or country exits, and global Whitelist for direct .ir traffic.</p></article>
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
            <p class="t-small">Full device VPN service with per-app split tunneling, global .ir direct routing, Towix Auto &amp; country exits, and automatic mirror update checks.</p>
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
          <p class="t-lead">Live Towix exit countries and active relay counts fetched from the OryvexVPN API with automatic mirror fallback. Updated <span id="ox-loc-updated" class="mono">—</span>.</p>
        </div>
        <div class="field-wrap">
          <label class="field-label" for="loc-filter">Search exit countries</label>
          <input id="loc-filter" class="field-input" type="search" placeholder="e.g. Germany, Amsterdam, Tokyo..." data-filter-input="[data-loc-card]" data-filter-empty="loc-empty">
        </div>
        <div id="ox-loc-grid" class="grid-3" data-live-locations>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
          <div class="card"><span class="skel skel-title"></span><span class="skel skel-line-sm"></span></div>
        </div>
        <p id="loc-empty" class="t-small" hidden>No exit countries match your search.</p>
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
            <p class="t-lead">Live Towix Core exit availability for ${esc(c.name)} (<span id="ox-country-relay-count">—</span> active exit relays). Updated <span id="ox-country-updated" class="mono">—</span>.</p>
          </div>
          <div class="card">
            <h2 class="t-h3">How Towix Location &amp; Auto routing works</h2>
            <p class="t-small">Towix Core probes live exit relays in ${esc(c.name)} in parallel and automatically locks onto the lowest-latency circuit. Choose Auto to let Towix pick the best global exit, or enable Strict country mode in Settings → Towix to stay strictly inside ${esc(c.name)}.</p>
          </div>
        </div>
      </section>
      <section class="section">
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
