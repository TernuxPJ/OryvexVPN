const { useEffect, useMemo, useRef, useState } = React;

const REPO = 'oryvexofficial/OryvexVPN';
const RAW_BASE = `https://raw.githubusercontent.com/${REPO}/main`;
const RELEASES_URL = `https://github.com/${REPO}/releases/latest`;
const GITHUB_URL = `https://github.com/${REPO}`;
const RTL_RE = /[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/;

const isRtlText = (text) => RTL_RE.test(text || '');

const ROUTES = [
  {
    id: 'auto',
    name: 'Auto',
    icon: 'assets/protocols/auto.svg',
    tag: 'Recommended',
    transport: 'Adaptive Multi-Route',
    latency: '38 ms',
    gateway: 'Frankfurt, DE',
    summary: 'Automatically probes WireGuard first, then cascades through MASQUE, MASQUE² and Gool until a clean tunnel locks in.',
    bestFor: ['open', 'dpi'],
    speedScore: 96,
    stealthScore: 88,
  },
  {
    id: 'wg',
    name: 'WireGuard',
    icon: 'assets/protocols/wg.svg',
    tag: 'Fastest',
    transport: 'UDP / Noise_IK',
    latency: '29 ms',
    gateway: 'Amsterdam, NL',
    summary: 'Minimal-overhead kernel-grade UDP tunnel with modern cryptography for low-latency browsing, calls, and streaming.',
    bestFor: ['open'],
    speedScore: 100,
    stealthScore: 62,
  },
  {
    id: 'masque',
    name: 'MASQUE',
    icon: 'assets/protocols/masque.svg',
    tag: 'HTTP/3 TLS',
    transport: 'QUIC / HTTP/3',
    latency: '46 ms',
    gateway: 'Stockholm, SE',
    summary: 'Encapsulates tunnel packets inside standard HTTP/3 TLS streams so connections blend into normal web traffic.',
    bestFor: ['open', 'dpi'],
    speedScore: 91,
    stealthScore: 92,
  },
  {
    id: 'mim',
    name: 'MASQUE²',
    icon: 'assets/protocols/mim.svg',
    tag: 'Double Hop',
    transport: 'Nested MASQUE',
    latency: '64 ms',
    gateway: 'Zurich, CH',
    summary: 'Chains two MASQUE relays so neither the entry nor the exit sees both your source IP and final destination.',
    bestFor: ['dpi'],
    speedScore: 82,
    stealthScore: 95,
  },
  {
    id: 'gool',
    name: 'Gool',
    icon: 'assets/protocols/gool.svg',
    tag: 'Noise-Tuned',
    transport: 'Fragmented UDP',
    latency: '52 ms',
    gateway: 'Vienna, AT',
    summary: 'Adds handshake noise and multi-hop Warp routing to slip past stateless UDP throttling and port filters.',
    bestFor: ['dpi'],
    speedScore: 86,
    stealthScore: 90,
  },
  {
    id: 'tor',
    name: 'Tor',
    icon: 'assets/protocols/tor.svg',
    tag: 'Onion + Bridges',
    transport: '3-Hop Onion / obfs4',
    latency: '148 ms',
    gateway: 'Multi-Hop Exit',
    summary: 'Routes through the Tor network with pluggable bridges (obfs4 / Snowflake) for heavily censored networks.',
    bestFor: ['blocked', 'dpi'],
    speedScore: 54,
    stealthScore: 100,
  },
  {
    id: 'bypass',
    name: 'Bypass',
    icon: 'assets/protocols/bypass.svg',
    tag: 'Zero-Hop DPI',
    transport: 'ClientHello Split',
    latency: '14 ms',
    gateway: 'Direct Local Proxy',
    summary: 'Reshapes initial TLS ClientHello packets locally for domains on the live Bypass List with near-zero added latency.',
    bestFor: ['blocked', 'open'],
    speedScore: 99,
    stealthScore: 84,
  },
  {
    id: 'desync',
    name: 'Desync',
    icon: 'assets/protocols/desync.svg',
    tag: 'Zapret2 Anti-DPI',
    transport: 'TLS Record + Fake TTL',
    latency: '11 ms',
    gateway: 'Built-in Rust Engine',
    summary: 'Pure-Rust zapret2-inspired Anti-DPI engine with SNI midsld multisplit, TLS record fragmentation, low-TTL decoys, and encrypted DoH DNS — zero server and no root on Windows & Android.',
    bestFor: ['blocked', 'dpi', 'open'],
    speedScore: 100,
    stealthScore: 91,
  },
  {
    id: 'fox',
    name: 'Fox',
    icon: 'assets/protocols/fox.svg',
    tag: 'Mozilla + Relay',
    transport: 'WireGuard + CF Worker',
    latency: '41 ms',
    gateway: 'Helsinki, FI',
    summary: 'Connects using your Mozilla VPN account with an optional personal Cloudflare Worker relay for account & location APIs.',
    bestFor: ['mozilla'],
    speedScore: 94,
    stealthScore: 89,
  },
];

const SCENARIOS = [
  {
    id: 'open',
    label: 'Everyday & Fast',
    pick: 'Auto or WireGuard',
    detail: 'Let Auto test WireGuard first and fall back to MASQUE seamlessly. Switch to Bypass if you only want direct packet reshaping.',
  },
  {
    id: 'dpi',
    label: 'ISP Throttling / DPI',
    pick: 'MASQUE, MASQUE² or Gool',
    detail: 'MASQUE wraps traffic in standard HTTP/3 TLS sessions. If connections still reset, step up to MASQUE² or Tor with bridges.',
  },
  {
    id: 'blocked',
    label: 'Heavy Censorship',
    pick: 'Tor with Bridges or Bypass',
    detail: 'Pluggable bridges disguise Tor handshakes on strict networks, while Bypass handles supported domains directly with zero VPN hop.',
  },
  {
    id: 'mozilla',
    label: 'Mozilla VPN Account',
    pick: 'Fox + Personal Cloudflare Relay',
    detail: 'Deploy the bundled Cloudflare Worker right from Fox settings so authentication and server lists stay reachable.',
  },
];

const FALLBACK_BYPASS_DOMAINS = [
  'github.com', 'raw.githubusercontent.com', 'api.github.com', 'youtube.com',
  'googlevideo.com', 'discord.com', 'discord.gg', 'telegram.org', 't.me',
  'instagram.com', 'x.com', 'wikipedia.org', 'cloudflare.com', 'mozilla.org',
];

const FALLBACK_CHANGELOGS = [
  {
    version: '1.1.51',
    date: '2026-11-20',
    title: 'Maintenance Kill-Switch, Live Changelogs & Matte UI Overhaul',
    items: [
      'Added live /maintenance/ kill-switch screen that safely disconnects active tunnels when enabled.',
      'Added dedicated Changelog tab (Ctrl+4) with live GitHub synchronization and auto Persian RTL / English LTR layout.',
      'Upgraded Connect button with electric-blue shimmer wave and smooth connecting animation.',
      'Bundled offline Noto Sans Arabic fonts across Windows and Android with localized Persian notice badges.',
      'Fixed local Fox relay storage reliability on Windows with automatic fallback persistence.',
    ],
  },
  {
    version: '1.1.49',
    date: '2026-11-18',
    title: 'Windows & Android Focus, Live Notices & Bypass List',
    items: [
      'Streamlined builds exclusively for Windows (x64) and Android (ARM64, ARMv7, Universal APK).',
      'Added live /notice/ banner system with automatic 30-second polling and session-only dismissal.',
      'Added live /bypasslist/ sync directly from the repository with offline cache fallback.',
      'Hardened GitHub Actions release pipeline and Android Gradle mirror handling.',
    ],
  },
];

const CAPABILITIES = [
  { title: '8 Native Transport Routes', desc: 'Switch between Auto, WireGuard, MASQUE, MASQUE², Gool, Tor, Bypass, and Fox in a single click without extra plugins.' },
  { title: 'Open Source & Verifiable', desc: 'Every Rust core binary, Flutter UI screen, Kotlin Android VpnService, and Cloudflare Worker script is public on GitHub.' },
  { title: 'Live Notices & Bypass Sync', desc: 'Pulls live network advisories, changelogs, and DPI bypass domain lists straight from the repository with CDN fallback.' },
  { title: 'One-Click Cloudflare Relay', desc: 'Deploy a private Cloudflare Worker for Fox right inside the app—your API token stays in memory and is never saved.' },
  { title: 'Windows x64 & Android 7.0+', desc: 'System proxy & tray controls on Windows alongside full-device Android VpnService and per-app split tunneling.' },
  { title: 'Bilingual EN / FA Offline UI', desc: 'Bundled Inter and Noto Sans Arabic fonts render Persian RTL and English LTR notices and changelogs cleanly offline.' },
];

function parseNoticeText(text, type) {
  const lines = (text || '').split(/\r?\n/);
  let title = '';
  const bodyLines = [];
  for (const raw of lines) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    if (!title && /^title\s*:/i.test(line)) {
      title = line.replace(/^title\s*:/i, '').trim();
      continue;
    }
    if (!title) title = line;
    else bodyLines.push(line);
  }
  if (!title && bodyLines.length === 0) return null;
  return { id: `${type}:${title}`, type, title: title || type.toUpperCase(), body: bodyLines.join(' ') };
}

function parseChangelogText(text) {
  const entries = [];
  let current = null;
  for (const raw of (text || '').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const m = line.match(/^\[([^\]]+)\]\s*(?:[-–—]\s*(.*))?$/);
    if (m) {
      if (current) entries.push(current);
      const parts = m[1].trim().split('|').map((s) => s.trim());
      current = { version: parts[0].replace(/^v/i, ''), date: parts[1] || '', title: (m[2] || '').trim(), items: [] };
    } else if (current) {
      current.items.push(line.replace(/^[-*•]\s*/, ''));
    }
  }
  if (current) entries.push(current);
  return entries;
}

function NoticeBadge({ type, rtl }) {
  const labels = rtl
    ? { error: 'خطا', warn: 'هشدار', success: 'موفقیت', info: 'اطلاعیه' }
    : { error: 'Alert', warn: 'Warning', success: 'Update', info: 'Notice' };
  const styles = {
    error: 'bg-red-500/15 text-red-400 border-red-500/30',
    warn: 'bg-amber-500/15 text-amber-300 border-amber-500/30',
    success: 'bg-emerald-500/15 text-emerald-400 border-emerald-500/30',
    info: 'bg-blue-500/15 text-blue-400 border-blue-500/30',
  };
  return (
    <span className={`inline-flex items-center px-2 py-0.5 text-[11px] font-semibold tracking-wide rounded-full border ${styles[type] || styles.info}`}>
      {labels[type] || labels.info}
    </span>
  );
}

function App() {
  const [dark, setDark] = useState(true);
  const [mobileMenu, setMobileMenu] = useState(false);
  const [selectedRouteId, setSelectedRouteId] = useState('auto');
  const [scenarioId, setScenarioId] = useState('open');
  const [platformTab, setPlatformTab] = useState('windows');

  const [vpnState, setVpnState] = useState('disconnected');
  const [sessionSec, setSessionSec] = useState(0);
  const [downMbps, setDownMbps] = useState(0);
  const [upMbps, setUpMbps] = useState(0);

  const [notices, setNotices] = useState([]);
  const [dismissedNotices, setDismissedNotices] = useState({});
  const [release, setRelease] = useState({ tag: 'v1.1.51', publishedAt: '2026-11-20', url: RELEASES_URL, assets: [], live: false });
  const [bypassDomains, setBypassDomains] = useState(FALLBACK_BYPASS_DOMAINS);
  const [bypassLive, setBypassLive] = useState(false);
  const [bypassQuery, setBypassQuery] = useState('');
  const [changelogs, setChangelogs] = useState(FALLBACK_CHANGELOGS);
  const [changelogLive, setChangelogLive] = useState(false);
  const [expandedVersion, setExpandedVersion] = useState('1.1.51');
  const [toast, setToast] = useState(null);

  const connectTimerRef = useRef(null);
  const tickTimerRef = useRef(null);

  const selectedRoute = useMemo(() => ROUTES.find((r) => r.id === selectedRouteId) || ROUTES[0], [selectedRouteId]);
  const activeScenario = useMemo(() => SCENARIOS.find((s) => s.id === scenarioId) || SCENARIOS[0], [scenarioId]);

  useEffect(() => {
    try {
      if (/Android/i.test(navigator.userAgent || '')) setPlatformTab('android');
      if (localStorage.getItem('oryvex-site-theme') === 'light') setDark(false);
    } catch (_) {}
  }, []);

  const toggleTheme = () => {
    setDark((prev) => {
      const next = !prev;
      try { localStorage.setItem('oryvex-site-theme', next ? 'dark' : 'light'); } catch (_) {}
      return next;
    });
  };

  const showToast = (msg) => {
    setToast(msg);
    setTimeout(() => setToast((cur) => (cur === msg ? null : cur)), 2400);
  };

  const copyText = async (text, label) => {
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        await navigator.clipboard.writeText(text);
      } else {
        const el = document.createElement('textarea');
        el.value = text;
        document.body.appendChild(el);
        el.select();
        document.execCommand('copy');
        document.body.removeChild(el);
      }
      showToast(label || 'Copied to clipboard');
    } catch (_) {
      showToast('Copy unavailable');
    }
  };

  useEffect(() => {
    let cancelled = false;
    async function loadLive() {
      const types = ['error', 'warn', 'success', 'info'];
      const results = await Promise.all(
        types.map(async (t) => {
          try {
            const res = await fetch(`${RAW_BASE}/notice/${t}.txt`, { cache: 'no-store' });
            if (!res.ok) return null;
            return parseNoticeText(await res.text(), t);
          } catch (_) { return null; }
        })
      );
      if (!cancelled) setNotices(results.filter(Boolean));

      try {
        const res = await fetch(`https://api.github.com/repos/${REPO}/releases/latest`);
        if (res.ok) {
          const data = await res.json();
          if (!cancelled && data && data.tag_name) {
            setRelease({
              tag: data.tag_name,
              publishedAt: (data.published_at || '').slice(0, 10),
              url: data.html_url || RELEASES_URL,
              assets: Array.isArray(data.assets) ? data.assets : [],
              live: true,
            });
          }
        }
      } catch (_) {}

      try {
        const res = await fetch(`${RAW_BASE}/bypasslist/list.txt`, { cache: 'no-store' });
        if (res.ok) {
          const list = (await res.text()).split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('#'));
          if (!cancelled && list.length > 0) {
            setBypassDomains(list);
            setBypassLive(true);
          }
        }
      } catch (_) {}

      try {
        const res = await fetch(`${RAW_BASE}/changelogs/changelog.txt`, { cache: 'no-store' });
        if (res.ok) {
          const parsed = parseChangelogText(await res.text());
          if (!cancelled && parsed.length > 0) {
            setChangelogs(parsed);
            setExpandedVersion(parsed[0].version);
            setChangelogLive(true);
          }
        }
      } catch (_) {}
    }
    loadLive();
    return () => { cancelled = true; };
  }, []);

  const handleConnectToggle = () => {
    if (connectTimerRef.current) clearTimeout(connectTimerRef.current);
    if (tickTimerRef.current) clearInterval(tickTimerRef.current);
    if (vpnState === 'connected' || vpnState === 'connecting') {
      setVpnState('disconnected');
      setSessionSec(0);
      setDownMbps(0);
      setUpMbps(0);
      return;
    }
    setVpnState('connecting');
    connectTimerRef.current = setTimeout(() => {
      setVpnState('connected');
      setSessionSec(1);
      setDownMbps(Math.round(selectedRoute.speedScore * 1.42));
      setUpMbps(Math.round(selectedRoute.speedScore * 0.58));
      tickTimerRef.current = setInterval(() => {
        setSessionSec((s) => s + 1);
        setDownMbps(Math.max(12, Math.round(selectedRoute.speedScore * 1.4 + (Math.random() - 0.5) * 18)));
        setUpMbps(Math.max(4, Math.round(selectedRoute.speedScore * 0.55 + (Math.random() - 0.5) * 8)));
      }, 1000);
    }, 1150);
  };

  useEffect(() => () => {
    if (connectTimerRef.current) clearTimeout(connectTimerRef.current);
    if (tickTimerRef.current) clearInterval(tickTimerRef.current);
  }, []);

  const formatDuration = (sec) => `00:${String(Math.floor(sec / 60)).padStart(2, '0')}:${String(sec % 60).padStart(2, '0')}`;
  const filteredBypass = useMemo(() => {
    const q = bypassQuery.trim().toLowerCase();
    return q ? bypassDomains.filter((d) => d.toLowerCase().includes(q)) : bypassDomains;
  }, [bypassDomains, bypassQuery]);
  const visibleNotices = useMemo(() => notices.filter((n) => !dismissedNotices[n.id]), [notices, dismissedNotices]);

  const findAssetUrl = (pred) => {
    const match = release.assets.find((a) => pred((a.name || '').toLowerCase()));
    return match ? match.browser_download_url : release.url;
  };
  const windowsInstallerUrl = findAssetUrl((n) => n.endsWith('.exe') || n.includes('setup'));
  const windowsPortableUrl = findAssetUrl((n) => n.includes('win') && n.endsWith('.zip'));
  const androidArm64Url = findAssetUrl((n) => n.includes('arm64') && n.endsWith('.apk'));
  const androidUniversalUrl = findAssetUrl((n) => (n.includes('universal') || !n.includes('arm')) && n.endsWith('.apk'));

  const scrollTo = (id) => {
    setMobileMenu(false);
    const el = document.getElementById(id);
    if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' });
  };

  const bgPage = dark ? 'bg-[#06080C] text-[#F1F5F9]' : 'bg-[#F8FAFC] text-[#0F172A]';
  const bgCard = dark ? 'bg-[#0F131A] border-[#1E2634]' : 'bg-white border-slate-200 shadow-sm';
  const bgSubtle = dark ? 'bg-[#141A24] border-[#222C3C]' : 'bg-slate-100/80 border-slate-200';
  const textMuted = dark ? 'text-[#94A3B8]' : 'text-slate-600';
  const textSoft = dark ? 'text-[#64748B]' : 'text-slate-500';
  const borderLine = dark ? 'border-[#1C2330]' : 'border-slate-200';

  return (
    <div className={`min-h-screen font-sans antialiased transition-colors duration-200 ${bgPage}`}>
      <style>{`
        @keyframes oxShimmer { 0% { transform: translateX(-120%); } 100% { transform: translateX(220%); } }
        @keyframes oxPulseRing { 0%, 100% { box-shadow: 0 0 0 0 rgba(10,108,255,0.45); } 50% { box-shadow: 0 0 0 10px rgba(10,108,255,0); } }
        .ox-shimmer::after { content: ''; position: absolute; inset: 0; width: 45%; background: linear-gradient(90deg, transparent, rgba(255,255,255,0.28), transparent); animation: oxShimmer 1.3s ease-in-out infinite; }
        .ox-pulse-ring { animation: oxPulseRing 1.5s ease-in-out infinite; }
      `}</style>

      {visibleNotices.length > 0 && (
        <div className={`relative z-30 border-b ${borderLine} ${dark ? 'bg-[#0A0E15]/95' : 'bg-white/95'} backdrop-blur`}>
          <div className="mx-auto max-w-6xl px-4 sm:px-6 py-2.5 space-y-2">
            {visibleNotices.map((notice) => {
              const rtl = isRtlText(`${notice.title} ${notice.body}`);
              return (
                <div key={notice.id} dir={rtl ? 'rtl' : 'ltr'} className={`flex items-start justify-between gap-3 rounded-xl border px-3.5 py-2.5 ${bgCard}`}>
                  <div className="min-w-0">
                    <div className="flex flex-wrap items-center gap-2">
                      <NoticeBadge type={notice.type} rtl={rtl} />
                      <span className="text-xs sm:text-sm font-semibold">{notice.title}</span>
                    </div>
                    {notice.body && <p className={`text-xs mt-0.5 leading-relaxed ${textMuted}`}>{notice.body}</p>}
                  </div>
                  <button
                    type="button"
                    aria-label="Dismiss notice"
                    onClick={() => setDismissedNotices((prev) => ({ ...prev, [notice.id]: true }))}
                    className={`px-2 py-1 rounded-lg text-xs font-semibold ${dark ? 'hover:bg-white/10 text-slate-400' : 'hover:bg-slate-100 text-slate-500'}`}
                  >
                    ✕
                  </button>
                </div>
              );
            })}
          </div>
        </div>
      )}

      <header className={`sticky top-0 z-20 border-b backdrop-blur-xl ${borderLine} ${dark ? 'bg-[#06080C]/85' : 'bg-[#F8FAFC]/85'}`}>
        <div className="mx-auto max-w-6xl px-4 sm:px-6 h-16 flex items-center justify-between gap-4">
          <button type="button" onClick={() => scrollTo('top')} className="flex items-center gap-2.5 text-left">
            <img src="assets/icons/icon-256.png" alt="OryvexVPN" className="w-8 h-8 rounded-lg" />
            <div className="leading-tight">
              <span className="block text-[15px] font-bold tracking-tight">OryvexVPN</span>
              <span className={`block text-[11px] font-medium ${textSoft}`}>Windows &amp; Android</span>
            </div>
          </button>

          <nav className="hidden md:flex items-center gap-1">
            {[['routes', 'Routes'], ['features', 'Features'], ['downloads', 'Downloads'], ['bypass', 'Bypass List'], ['changelog', 'Changelog']].map(([id, label]) => (
              <button key={id} type="button" onClick={() => scrollTo(id)} className={`px-3 py-1.5 rounded-lg text-sm font-medium transition-colors ${dark ? 'text-slate-300 hover:text-white hover:bg-white/5' : 'text-slate-600 hover:text-slate-950 hover:bg-slate-200/60'}`}>
                {label}
              </button>
            ))}
            <a href="preview/index.html" className={`px-3 py-1.5 rounded-lg text-sm font-medium ${dark ? 'text-slate-300 hover:text-white hover:bg-white/5' : 'text-slate-600 hover:text-slate-950'}`}>
              App Preview
            </a>
          </nav>

          <div className="flex items-center gap-2">
            <button type="button" onClick={toggleTheme} className={`px-2.5 py-1.5 rounded-xl border text-xs font-semibold ${bgCard} hover:border-[#0A6CFF]/60`}>
              {dark ? 'Light' : 'Dark'}
            </button>
            <a href={GITHUB_URL} target="_blank" rel="noreferrer" className={`hidden sm:inline-flex items-center gap-1 px-3 py-2 rounded-xl border text-xs font-semibold ${bgCard} hover:border-[#0A6CFF]/60`}>
              GitHub ↗
            </a>
            <button type="button" onClick={() => scrollTo('downloads')} className="hidden sm:inline-flex items-center px-3.5 py-2 rounded-xl bg-[#0A6CFF] hover:bg-[#1A7BFF] text-white text-xs font-semibold shadow-lg shadow-[#0A6CFF]/20">
              Download {release.tag}
            </button>
            <button type="button" onClick={() => setMobileMenu((v) => !v)} className={`md:hidden px-2.5 py-1.5 rounded-xl border text-xs font-semibold ${bgCard}`}>
              {mobileMenu ? 'Close' : 'Menu'}
            </button>
          </div>
        </div>
        {mobileMenu && (
          <div className={`md:hidden border-t px-4 py-3 space-y-1 ${borderLine} ${dark ? 'bg-[#0B0F17]' : 'bg-white'}`}>
            {[['routes', 'Routes'], ['features', 'Features'], ['downloads', 'Downloads'], ['bypass', 'Bypass List'], ['changelog', 'Changelog']].map(([id, label]) => (
              <button key={id} type="button" onClick={() => scrollTo(id)} className="block w-full text-left px-3 py-2 rounded-lg text-sm font-medium hover:bg-[#0A6CFF]/10">
                {label}
              </button>
            ))}
          </div>
        )}
      </header>

      <main id="top" className="relative z-10">
        <section className="mx-auto max-w-6xl px-4 sm:px-6 pt-12 pb-16 lg:pt-20 lg:pb-24">
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-10 lg:gap-12 items-center">
            <div className="lg:col-span-7 space-y-6">
              <div className="inline-flex flex-wrap items-center gap-2">
                <span className="inline-flex items-center px-3 py-1 rounded-full text-xs font-semibold bg-[#0A6CFF]/12 text-[#5AA5FF] border border-[#0A6CFF]/30">
                  {release.tag} · Open Source
                </span>
                <span className={`inline-flex items-center px-3 py-1 rounded-full text-xs font-medium border ${bgCard} ${textMuted}`}>
                  Windows x64 · Android 7.0+
                </span>
              </div>

              <h1 className="text-4xl sm:text-5xl lg:text-[56px] font-extrabold tracking-tight leading-[1.06]">
                One clean VPN.
                <br />
                <span className="bg-gradient-to-r from-[#5AA5FF] via-[#0A6CFF] to-[#38BDF8] bg-clip-text text-transparent">
                  Eight resilient routes.
                </span>
              </h1>

              <p className={`text-base sm:text-lg leading-relaxed max-w-xl ${textMuted}`}>
                OryvexVPN pairs WireGuard, MASQUE, MASQUE², Gool, Tor bridges, local DPI Bypass, and Fox Cloudflare Relays inside a fast, zero-bloat native client for Windows and Android.
              </p>

              <div className="flex flex-wrap items-center gap-3 pt-1">
                <a href={windowsInstallerUrl} target="_blank" rel="noreferrer" className="inline-flex items-center gap-2 px-5 py-3 rounded-xl bg-[#0A6CFF] hover:bg-[#1D7BFF] text-white text-sm font-semibold shadow-xl shadow-[#0A6CFF]/25">
                  Download for Windows →
                </a>
                <a href={androidArm64Url} target="_blank" rel="noreferrer" className={`inline-flex items-center gap-2 px-5 py-3 rounded-xl border text-sm font-semibold ${bgCard} hover:border-[#0A6CFF]/60`}>
                  Android APK
                </a>
                <a href="preview/index.html" className={`inline-flex items-center gap-1.5 px-4 py-3 rounded-xl text-sm font-medium ${textMuted} hover:text-[#5AA5FF]`}>
                  Full App Preview →
                </a>
              </div>
            </div>

            <div className="lg:col-span-5">
              <div className={`rounded-2xl border p-5 sm:p-6 ${bgCard}`}>
                <div className={`flex items-center justify-between pb-4 mb-4 border-b ${borderLine}`}>
                  <div className="flex items-center gap-2.5">
                    <img src="assets/icons/icon-256.png" alt="" className="w-7 h-7 rounded-lg" />
                    <div>
                      <div className="text-xs font-bold">OryvexVPN {release.tag}</div>
                      <div className={`text-[11px] flex items-center gap-1.5 ${textSoft}`}>
                        <span className={`inline-block w-2 h-2 rounded-full ${vpnState === 'connected' ? 'bg-emerald-400' : vpnState === 'connecting' ? 'bg-amber-400 animate-pulse' : 'bg-slate-500'}`} />
                        {vpnState === 'connected' ? `Protected · ${selectedRoute.gateway}` : vpnState === 'connecting' ? `Handshaking via ${selectedRoute.name}…` : 'Ready to connect'}
                      </div>
                    </div>
                  </div>
                  <span className={`px-2.5 py-1 rounded-lg text-[11px] font-mono border ${bgSubtle} ${textMuted}`}>{selectedRoute.name}</span>
                </div>

                <div className="grid grid-cols-4 gap-1.5 mb-4">
                  {ROUTES.map((r) => (
                    <button
                      key={r.id}
                      type="button"
                      onClick={() => setSelectedRouteId(r.id)}
                      className={`px-2 py-1.5 rounded-lg text-xs font-semibold border transition-all truncate ${
                        r.id === selectedRouteId ? 'bg-[#0A6CFF]/15 border-[#0A6CFF] text-[#5AA5FF]' : `${bgSubtle} ${textMuted} hover:border-[#0A6CFF]/40`
                      }`}
                    >
                      {r.name}
                    </button>
                  ))}
                </div>

                <button
                  type="button"
                  onClick={handleConnectToggle}
                  className={`relative w-full overflow-hidden rounded-xl py-3.5 px-5 font-semibold text-sm transition-all ${
                    vpnState === 'connected'
                      ? 'bg-emerald-500/15 text-emerald-400 border border-emerald-500/40 hover:bg-red-500/15 hover:text-red-400'
                      : vpnState === 'connecting'
                      ? 'bg-gradient-to-r from-[#0A6CFF] via-[#2580FF] to-[#0A6CFF] text-white ox-shimmer ox-pulse-ring'
                      : 'bg-gradient-to-r from-[#0A6CFF] to-[#257CFF] hover:from-[#1B7BFF] hover:to-[#3A8EFF] text-white shadow-lg shadow-[#0A6CFF]/30'
                  }`}
                >
                  {vpnState === 'connected' ? 'Connected — Click to Disconnect' : vpnState === 'connecting' ? `Connecting ${selectedRoute.name}…` : `Connect with ${selectedRoute.name}`}
                </button>

                <div className="grid grid-cols-3 gap-2.5 mt-4">
                  <div className={`rounded-xl border p-3 ${bgSubtle}`}>
                    <div className={`text-[10px] uppercase tracking-wider ${textSoft}`}>Download</div>
                    <div className="text-sm font-bold font-mono mt-1">{vpnState === 'connected' ? `${downMbps} Mbps` : '—'}</div>
                  </div>
                  <div className={`rounded-xl border p-3 ${bgSubtle}`}>
                    <div className={`text-[10px] uppercase tracking-wider ${textSoft}`}>Upload</div>
                    <div className="text-sm font-bold font-mono mt-1">{vpnState === 'connected' ? `${upMbps} Mbps` : '—'}</div>
                  </div>
                  <div className={`rounded-xl border p-3 ${bgSubtle}`}>
                    <div className={`text-[10px] uppercase tracking-wider ${textSoft}`}>Session</div>
                    <div className="text-sm font-bold font-mono mt-1">{vpnState === 'connected' ? formatDuration(sessionSec) : '00:00:00'}</div>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        <section id="routes" className={`border-t ${borderLine} py-16 lg:py-20`}>
          <div className="mx-auto max-w-6xl px-4 sm:px-6">
            <div className="flex flex-col lg:flex-row lg:items-end justify-between gap-6 mb-8">
              <div>
                <div className="text-xs font-semibold uppercase tracking-widest text-[#5AA5FF] mb-2">Multi-Route Architecture</div>
                <h2 className="text-2xl sm:text-3xl font-bold tracking-tight">Pick the right transport for your network</h2>
              </div>
              <div className="flex flex-wrap gap-2">
                {SCENARIOS.map((sc) => (
                  <button
                    key={sc.id}
                    type="button"
                    onClick={() => setScenarioId(sc.id)}
                    className={`px-3.5 py-2 rounded-xl text-xs font-semibold border transition-all ${
                      sc.id === scenarioId ? 'bg-[#0A6CFF] border-[#0A6CFF] text-white' : `${bgCard} ${textMuted} hover:border-[#0A6CFF]/50`
                    }`}
                  >
                    {sc.label}
                  </button>
                ))}
              </div>
            </div>

            <div className={`rounded-2xl border p-5 mb-8 ${bgCard}`}>
              <div className="text-xs font-semibold uppercase tracking-wider text-[#5AA5FF]">Recommended for {activeScenario.label}</div>
              <div className="text-base font-bold mt-0.5">{activeScenario.pick}</div>
              <p className={`text-sm mt-1 ${textMuted}`}>{activeScenario.detail}</p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              {ROUTES.map((route) => {
                const isRecommended = route.bestFor.includes(scenarioId);
                const isSelected = route.id === selectedRouteId;
                return (
                  <button
                    key={route.id}
                    type="button"
                    onClick={() => { setSelectedRouteId(route.id); showToast(`Selected ${route.name}`); }}
                    className={`text-left rounded-2xl border p-5 transition-all flex flex-col justify-between ${bgCard} ${
                      isSelected ? 'ring-2 ring-[#0A6CFF] border-[#0A6CFF]' : isRecommended ? 'border-[#0A6CFF]/50' : 'hover:border-[#0A6CFF]/40'
                    }`}
                  >
                    <div>
                      <div className="flex items-center justify-between gap-2 mb-3">
                        <div className="flex items-center gap-2">
                          <img src={route.icon} alt="" className="w-5 h-5" />
                          <span className="text-base font-bold">{route.name}</span>
                        </div>
                        <span className={`px-2 py-0.5 rounded-md text-[10px] font-semibold uppercase ${isRecommended ? 'bg-[#0A6CFF]/15 text-[#5AA5FF]' : `${bgSubtle} ${textSoft}`}`}>
                          {route.tag}
                        </span>
                      </div>
                      <p className={`text-xs leading-relaxed ${textMuted}`}>{route.summary}</p>
                    </div>
                    <div className={`mt-4 pt-3 border-t ${borderLine} space-y-2`}>
                      <div className="flex items-center justify-between text-[11px]">
                        <span className={textSoft}>Speed</span>
                        <div className="w-24 h-1.5 rounded-full bg-slate-700/40 overflow-hidden">
                          <div className="h-full bg-[#0A6CFF] rounded-full" style={{ width: `${route.speedScore}%` }} />
                        </div>
                      </div>
                      <div className="flex items-center justify-between text-[11px]">
                        <span className={textSoft}>Stealth</span>
                        <div className="w-24 h-1.5 rounded-full bg-slate-700/40 overflow-hidden">
                          <div className="h-full bg-emerald-400 rounded-full" style={{ width: `${route.stealthScore}%` }} />
                        </div>
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>
        </section>

        <section id="features" className={`border-t ${borderLine} py-16 lg:py-20`}>
          <div className="mx-auto max-w-6xl px-4 sm:px-6">
            <div className="text-xs font-semibold uppercase tracking-widest text-[#5AA5FF] mb-2">Built for Reliability</div>
            <h2 className="text-2xl sm:text-3xl font-bold tracking-tight mb-8">Engineered without bloat or lock-in</h2>
            <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
              {CAPABILITIES.map((cap) => (
                <div key={cap.title} className={`rounded-2xl border p-6 ${bgCard}`}>
                  <h3 className="text-base font-bold mb-1.5">{cap.title}</h3>
                  <p className={`text-sm leading-relaxed ${textMuted}`}>{cap.desc}</p>
                </div>
              ))}
            </div>
          </div>
        </section>

        <section id="downloads" className={`border-t ${borderLine} py-16 lg:py-20`}>
          <div className="mx-auto max-w-6xl px-4 sm:px-6">
            <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-4 mb-8">
              <div>
                <div className="text-xs font-semibold uppercase tracking-widest text-[#5AA5FF] mb-2">Latest Release · {release.tag}</div>
                <h2 className="text-2xl sm:text-3xl font-bold tracking-tight">Download OryvexVPN</h2>
              </div>
              <div className={`inline-flex p-1 rounded-xl border ${bgCard} self-start`}>
                <button type="button" onClick={() => setPlatformTab('windows')} className={`px-4 py-2 rounded-lg text-xs font-semibold ${platformTab === 'windows' ? 'bg-[#0A6CFF] text-white' : textMuted}`}>
                  Windows (x64)
                </button>
                <button type="button" onClick={() => setPlatformTab('android')} className={`px-4 py-2 rounded-lg text-xs font-semibold ${platformTab === 'android' ? 'bg-[#0A6CFF] text-white' : textMuted}`}>
                  Android (APK)
                </button>
              </div>
            </div>

            {platformTab === 'windows' ? (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className={`rounded-2xl border p-6 flex flex-col justify-between ${bgCard}`}>
                  <div>
                    <h3 className="text-lg font-bold mb-2">Windows x64 Installer</h3>
                    <p className={`text-sm ${textMuted}`}>Standard Windows 10/11 (64-bit) installer with system tray integration and automatic system proxy handoff.</p>
                  </div>
                  <div className="mt-6">
                    <a href={windowsInstallerUrl} target="_blank" rel="noreferrer" className="inline-flex items-center px-4 py-2.5 rounded-xl bg-[#0A6CFF] hover:bg-[#1B7BFF] text-white text-sm font-semibold">
                      Download Installer (.exe)
                    </a>
                  </div>
                </div>
                <div className={`rounded-2xl border p-6 flex flex-col justify-between ${bgCard}`}>
                  <div>
                    <h3 className="text-lg font-bold mb-2">Windows Portable ZIP</h3>
                    <p className={`text-sm ${textMuted}`}>Extract anywhere and run directly without modifying Start Menu shortcuts.</p>
                  </div>
                  <div className="mt-6">
                    <a href={windowsPortableUrl} target="_blank" rel="noreferrer" className={`inline-flex items-center px-4 py-2.5 rounded-xl border text-sm font-semibold ${bgSubtle}`}>
                      Download Portable (.zip)
                    </a>
                  </div>
                </div>
              </div>
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className={`rounded-2xl border p-6 flex flex-col justify-between ${bgCard}`}>
                  <div>
                    <h3 className="text-lg font-bold mb-2">Android ARM64 APK</h3>
                    <p className={`text-sm ${textMuted}`}>Optimized APK for modern 64-bit Android 7.0+ devices with native VpnService and per-app split tunneling.</p>
                  </div>
                  <div className="mt-6">
                    <a href={androidArm64Url} target="_blank" rel="noreferrer" className="inline-flex items-center px-4 py-2.5 rounded-xl bg-[#0A6CFF] hover:bg-[#1B7BFF] text-white text-sm font-semibold">
                      Download ARM64 APK
                    </a>
                  </div>
                </div>
                <div className={`rounded-2xl border p-6 flex flex-col justify-between ${bgCard}`}>
                  <div>
                    <h3 className="text-lg font-bold mb-2">Android Universal APK</h3>
                    <p className={`text-sm ${textMuted}`}>Includes both ARM64 and ARMv7 native cores for maximum compatibility.</p>
                  </div>
                  <div className="mt-6">
                    <a href={androidUniversalUrl} target="_blank" rel="noreferrer" className={`inline-flex items-center px-4 py-2.5 rounded-xl border text-sm font-semibold ${bgSubtle}`}>
                      Download Universal APK
                    </a>
                  </div>
                </div>
              </div>
            )}
          </div>
        </section>

        <section id="bypass" className={`border-t ${borderLine} py-16 lg:py-20`}>
          <div className="mx-auto max-w-6xl px-4 sm:px-6 grid grid-cols-1 lg:grid-cols-12 gap-8">
            <div className="lg:col-span-6">
              <div className="flex items-center justify-between mb-4">
                <h2 className="text-2xl font-bold tracking-tight">Bypass List</h2>
                <span className={`px-2.5 py-1 rounded-full text-xs font-mono border ${bgCard} ${textMuted}`}>
                  {bypassDomains.length} domains {bypassLive ? '· Live' : ''}
                </span>
              </div>
              <div className={`rounded-2xl border p-4 sm:p-5 ${bgCard}`}>
                <div className="flex items-center gap-2 mb-4">
                  <input
                    type="text"
                    value={bypassQuery}
                    onChange={(e) => setBypassQuery(e.target.value)}
                    placeholder="Filter domains…"
                    className={`flex-1 px-3 py-2 rounded-xl border text-sm outline-none focus:border-[#0A6CFF] ${bgSubtle}`}
                  />
                  <button type="button" onClick={() => copyText(filteredBypass.join('\n'), `Copied ${filteredBypass.length} domains`)} className={`px-3 py-2 rounded-xl border text-xs font-semibold ${bgSubtle}`}>
                    Copy
                  </button>
                </div>
                <div className="max-h-72 overflow-y-auto flex flex-wrap gap-2">
                  {filteredBypass.map((domain) => (
                    <button key={domain} type="button" onClick={() => copyText(domain, `Copied ${domain}`)} className={`px-2.5 py-1 rounded-lg border text-xs font-mono hover:border-[#0A6CFF]/60 ${bgSubtle}`}>
                      {domain}
                    </button>
                  ))}
                </div>
              </div>
            </div>

            <div id="changelog" className="lg:col-span-6">
              <div className="flex items-center justify-between mb-4">
                <h2 className="text-2xl font-bold tracking-tight">Changelogs</h2>
                <span className={`px-2.5 py-1 rounded-full text-xs font-mono border ${bgCard} ${textMuted}`}>
                  {changelogLive ? 'Live from main' : 'Latest'}
                </span>
              </div>
              <div className="space-y-3">
                {changelogs.map((entry) => {
                  const open = expandedVersion === entry.version;
                  const rtl = isRtlText(`${entry.title} ${entry.items.join(' ')}`);
                  return (
                    <div key={entry.version} className={`rounded-2xl border overflow-hidden ${bgCard}`}>
                      <button type="button" onClick={() => setExpandedVersion(open ? '' : entry.version)} className="w-full px-5 py-4 flex items-center justify-between gap-3 text-left">
                        <div className="flex items-center gap-2.5 min-w-0">
                          <span className="px-2.5 py-0.5 rounded-lg text-xs font-bold font-mono bg-[#0A6CFF]/15 text-[#5AA5FF]">v{entry.version}</span>
                          <span className="text-sm font-semibold truncate">{entry.title || `Release ${entry.version}`}</span>
                        </div>
                        <span className={`text-xs font-mono ${textSoft}`}>{entry.date}</span>
                      </button>
                      {open && (
                        <div dir={rtl ? 'rtl' : 'ltr'} className={`px-5 pb-4 pt-2 border-t ${borderLine} space-y-2`}>
                          {entry.items.map((item, idx) => (
                            <div key={idx} className={`text-xs sm:text-sm leading-relaxed ${textMuted}`}>• {item}</div>
                          ))}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>
          </div>
        </section>
      </main>

      <footer className={`border-t ${borderLine} py-10`}>
        <div className="mx-auto max-w-6xl px-4 sm:px-6 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-6">
          <div className="flex items-center gap-3">
            <img src="assets/icons/icon-256.png" alt="" className="w-7 h-7 rounded-lg" />
            <div>
              <div className="text-sm font-bold">OryvexVPN</div>
              <div className={`text-xs ${textSoft}`}>Open-source multi-route VPN for Windows &amp; Android.</div>
            </div>
          </div>
          <div className="flex flex-wrap items-center gap-4 text-xs font-medium">
            <a href="downloads.html" className={`${textMuted} hover:text-[#5AA5FF]`}>All Downloads</a>
            <a href="guide.html" className={`${textMuted} hover:text-[#5AA5FF]`}>Guide</a>
            <a href="privacy.html" className={`${textMuted} hover:text-[#5AA5FF]`}>Privacy</a>
            <a href={GITHUB_URL} target="_blank" rel="noreferrer" className={`${textMuted} hover:text-[#5AA5FF]`}>GitHub</a>
          </div>
        </div>
      </footer>

      {toast && (
        <div className="fixed bottom-5 right-5 z-50 px-4 py-2.5 rounded-xl bg-[#0F131A] border border-[#0A6CFF]/50 text-white text-xs font-semibold shadow-2xl">
          {toast}
        </div>
      )}
    </div>
  );
}

ReactDOM.createRoot(document.getElementById('root')).render(<App />);
