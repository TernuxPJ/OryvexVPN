/* === OryvexVPN Manage Console (manage.oryvex.top) — Strict CSP, No-Cache Controller === */
(() => {
  'use strict';

  const ROUTES = ['Auto', 'WireGuard', 'MASQUE', 'MASQUE2', 'Gool', 'Bypass', 'Fox', 'Towix', 'Xray'];
  const state = {
    authed: false,
    meta: {},
    tab: 'overview',
    settings: {},
    notices: [],
    changelogs: [],
    bypass: [],
    faqs: [],
    logs: [],
    system: {},
    release: null,
    traffic: { ips: [], blocked: [], summary: { uniqueIps: 0, totalHits: 0, blockedCount: 0 } },
    trafficSort: 'hits',
    trafficFilter: '',
    bypassRoute: 'Auto',
    loginError: '',
    loginShake: false,
    lockoutUntil: 0,
  };

  const esc = (s) => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

  function toast(msg, tone = 'info') {
    const host = document.getElementById('m-toasts');
    if (!host) return;
    const el = document.createElement('div');
    el.className = 'm-toast';
    el.setAttribute('data-tone', tone);
    const sp = document.createElement('span');
    sp.textContent = String(msg || '');
    const cb = document.createElement('button');
    cb.type = 'button';
    cb.className = 'm-btn m-btn-sm';
    cb.textContent = '×';
    cb.addEventListener('click', () => el.remove());
    el.append(sp, cb);
    host.prepend(el);
    setTimeout(() => el.remove(), 3600);
  }

  function confirmBox(title, text, danger = false) {
    return new Promise((resolve) => {
      const d = document.getElementById('m-dialog');
      if (!d) return resolve(true);
      d.innerHTML = '';
      const body = document.createElement('div');
      body.className = 'm-dlg-body';
      const h = document.createElement('h3'); h.textContent = title;
      const p = document.createElement('p'); p.textContent = text;
      const row = document.createElement('div'); row.className = 'm-row';
      const cBtn = document.createElement('button'); cBtn.type = 'button'; cBtn.className = 'm-btn'; cBtn.textContent = 'Cancel';
      const oBtn = document.createElement('button'); oBtn.type = 'button'; oBtn.className = danger ? 'm-btn m-btn-d' : 'm-btn m-btn-p'; oBtn.textContent = 'Confirm';
      const done = (v) => { try { d.close(); } catch {} resolve(v); };
      cBtn.addEventListener('click', () => done(false));
      oBtn.addEventListener('click', () => done(true));
      d.oncancel = (e) => { e.preventDefault(); done(false); };
      row.append(cBtn, oBtn);
      body.append(h, p, row);
      d.appendChild(body);
      d.showModal();
      (danger ? cBtn : oBtn).focus();
    });
  }

  async function api(path, opts = {}) {
    const method = (opts.method || 'GET').toUpperCase();
    const url = method === 'GET' ? `${path}${path.includes('?') ? '&' : '?'}_t=${Date.now()}` : path;
    const res = await fetch(url, {
      credentials: 'same-origin',
      cache: 'no-store',
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-cache',
        ...(opts.headers || {}),
      },
      ...opts,
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      const e = new Error(data.error || `HTTP ${res.status}`);
      e.status = res.status;
      e.retryAfter = Number(data.retryAfter || res.headers.get('Retry-After') || 0);
      throw e;
    }
    return data;
  }

  function fmtAgo(sec) {
    if (!sec) return '—';
    const d = Math.max(0, Math.floor(Date.now() / 1000 - Number(sec)));
    if (d < 60) return `${d}s ago`;
    if (d < 3600) return `${Math.floor(d / 60)}m ago`;
    if (d < 86400) return `${Math.floor(d / 3600)}h ago`;
    return `${Math.floor(d / 86400)}d ago`;
  }

  function renderTopbar() {
    const isLight = document.documentElement.classList.contains('light');
    const maintOn = state.authed && state.settings.maintenance_enabled === '1';
    return `
      <header class="m-topbar">
        <div class="m-brand">
          <img src="/assets/icons/icon-192.png" alt="OryvexVPN">
          <span>OryvexVPN</span>
          <span class="m-tag">Manage</span>
          ${maintOn ? '<span class="m-pill m-pill-warn">Maintenance ON</span>' : ''}
        </div>
        <div class="m-top-acts">
          <button type="button" class="m-btn m-btn-sm" id="m-theme-btn">${isLight ? 'Dark' : 'Light'}</button>
          <a class="m-btn m-btn-sm" href="https://oryvex.top/" target="_blank" rel="noreferrer">Open Site</a>
          ${state.authed ? '<button type="button" class="m-btn m-btn-sm" id="m-logout-btn">Sign Out</button>' : ''}
        </div>
      </header>`;
  }

  function renderFooter() {
    const creator = esc(state.settings?.creator_name || state.meta?.creatorName || 'OryvexVPN');
    return `
      <footer class="m-footer">
        <span class="mono">OryvexVPN Manage · ${creator}</span>
        <div class="m-footer-links">
          <a href="https://oryvex.top/" target="_blank" rel="noreferrer">Public Site</a>
          <a href="https://oryvex.top/downloads/" target="_blank" rel="noreferrer">Downloads</a>
          <a href="https://oryvex.top/changelog/" target="_blank" rel="noreferrer">Changelog</a>
          <a href="https://myip.oryvex.top/" target="_blank" rel="noreferrer">MyIP</a>
        </div>
      </footer>`;
  }

  function bindGlobal() {
    document.getElementById('m-theme-btn')?.addEventListener('click', () => {
      const light = document.documentElement.classList.toggle('light');
      document.documentElement.setAttribute('data-theme', light ? 'light' : 'dark');
      try { localStorage.setItem('oryvex-site-theme', light ? 'light' : 'dark'); } catch {}
      render();
    });
    document.getElementById('m-logout-btn')?.addEventListener('click', async () => {
      if (!(await confirmBox('Sign out?', 'You will need your password to access Manage again.'))) return;
      try { await api('/api/admin/logout', { method: 'POST' }); } catch {}
      state.authed = false;
      toast('Signed out', 'info');
      render();
    });
  }

  // === LOGIN VIEW ===
  function renderLogin() {
    const root = document.getElementById('manage-root');
    const expired = new URLSearchParams(location.search).get('reason') === 'expired';
    const rem = Math.max(0, Math.ceil(((state.lockoutUntil || 0) - Date.now()) / 1000));
    root.innerHTML = `
      ${renderTopbar()}
      <main class="m-login-page">
        <div class="m-login-box${state.loginShake ? ' m-shake' : ''}">
          <div>
            <span class="m-pill m-pill-info mono">manage.oryvex.top</span>
            <h1>Welcome back</h1>
            <p class="m-sub">Sign in to manage OryvexVPN texts, notices, maintenance, changelogs, FAQs, and live traffic.</p>
          </div>
          ${expired ? '<div class="m-pill m-pill-info">Session expired. Please sign in again.</div>' : ''}
          ${state.meta.passwordConfigured === false ? '<div class="m-pill m-pill-err">ADMIN_PASSWORD is not configured on this Worker.</div>' : ''}
          ${state.loginError ? `<div class="m-pill m-pill-err" role="alert">${esc(state.loginError)}</div>` : ''}
          <form id="m-login-form" class="m-form" novalidate>
            <div class="m-field">
              <label for="m-pass">Admin Password</label>
              <div class="m-pass-wrap">
                <input id="m-pass" class="m-input" type="password" autocomplete="current-password" placeholder="Enter password" required>
                <button type="button" id="m-eye" class="m-btn m-btn-sm m-pass-eye" aria-pressed="false">Show</button>
              </div>
              <span id="m-caps" class="m-pill m-pill-warn" hidden>Caps Lock is on</span>
            </div>
            <button id="m-login-btn" class="m-btn m-btn-p" type="submit"${rem > 0 ? ' disabled' : ''}>${rem > 0 ? `Wait ${rem}s` : 'Sign In'}</button>
          </form>
          <a href="https://oryvex.top/" class="m-sub">← Back to oryvex.top</a>
        </div>
      </main>
      ${renderFooter()}`;
    state.loginShake = false;
    bindGlobal();

    const inp = document.getElementById('m-pass');
    const eye = document.getElementById('m-eye');
    const caps = document.getElementById('m-caps');
    const btn = document.getElementById('m-login-btn');
    if (inp && window.innerWidth >= 768) inp.focus();
    inp?.addEventListener('keyup', (e) => { if (caps && e.getModifierState) caps.hidden = !e.getModifierState('CapsLock'); });
    eye?.addEventListener('click', () => {
      const show = inp.type === 'password';
      inp.type = show ? 'text' : 'password';
      eye.textContent = show ? 'Hide' : 'Show';
      eye.setAttribute('aria-pressed', String(show));
    });
    if (rem > 0 && btn) {
      clearInterval(state._lt);
      state._lt = setInterval(() => {
        const left = Math.max(0, Math.ceil(((state.lockoutUntil || 0) - Date.now()) / 1000));
        if (left <= 0) { clearInterval(state._lt); btn.disabled = false; btn.textContent = 'Sign In'; }
        else btn.textContent = `Wait ${left}s`;
      }, 1000);
    }
    document.getElementById('m-login-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      if (!inp?.value) { state.loginError = 'Enter your password.'; state.loginShake = true; renderLogin(); return; }
      btn.disabled = true; btn.textContent = 'Signing in…';
      try {
        await api('/api/admin/login', { method: 'POST', body: JSON.stringify({ password: inp.value }) });
        state.loginError = '';
        toast('Signed in', 'ok');
        await loadAll();
      } catch (err) {
        if (err.status === 429 && err.retryAfter > 0) state.lockoutUntil = Date.now() + err.retryAfter * 1000;
        state.loginError = err.message || 'Incorrect password.';
        state.loginShake = true;
        renderLogin();
      }
    });
  }

  // === SECTION RENDERERS ===
  function viewOverview() {
    const activeNotices = state.notices.filter((n) => n.enabled !== 0).length;
    const maintOn = state.settings.maintenance_enabled === '1';
    return `
      <div class="m-head">
        <div><h1>Overview</h1><p>Real-time control center backed by Cloudflare D1.</p></div>
        <div class="m-row">
          <button type="button" class="m-btn m-btn-p" data-go="notices">Notices &amp; Maint.</button>
          <button type="button" class="m-btn" id="m-purge-btn">Purge Edge Cache</button>
        </div>
      </div>
      <div class="m-grid-4">
        <div class="m-kpi"><div class="m-kpi-v mono">${esc(state.release?.tag || '—')}</div><div class="m-kpi-l">Active Release</div></div>
        <div class="m-kpi"><div class="m-kpi-v">${(state.release?.assets || []).length}</div><div class="m-kpi-l">Public Builds</div></div>
        <div class="m-kpi"><div class="m-kpi-v">${activeNotices}</div><div class="m-kpi-l">Active Notices</div></div>
        <div class="m-kpi"><div class="m-kpi-v">${state.faqs.length}</div><div class="m-kpi-l">Published FAQs</div></div>
      </div>
      <div class="m-grid-2">
        <section class="m-card">
          <h2>System Health</h2>
          <div class="m-item"><span>Cloudflare D1 Database</span><span class="m-pill ${state.meta.dbConfigured ? 'm-pill-ok' : 'm-pill-err'}">${state.meta.dbConfigured ? 'Connected' : 'Missing'}</span></div>
          <div class="m-item"><span>GitHub Release Token</span><span class="m-pill ${state.meta.tokenConfigured ? 'm-pill-ok' : 'm-pill-warn'}">${state.meta.tokenConfigured ? 'Active' : 'Unset'}</span></div>
          <div class="m-item">
            <span>Maintenance Mode</span>
            <div class="m-row">
              <span class="m-pill ${maintOn ? 'm-pill-warn' : 'm-pill-ok'}">${maintOn ? 'Active' : 'Off'}</span>
              <button type="button" id="m-quick-maint" class="m-btn m-btn-sm">${maintOn ? 'Turn Off' : 'Turn On'}</button>
            </div>
          </div>
        </section>
        <section class="m-card">
          <h2>Recent Activity</h2>
          <div class="m-list">
            ${state.logs.slice(0, 6).map((l) => `<div class="m-item"><div><strong>${esc(l.action)}</strong><div class="m-sub">${esc(l.detail || '')}</div></div><span class="m-sub mono">${fmtAgo(l.created_at)}</span></div>`).join('') || '<p class="m-sub">No activity yet.</p>'}
          </div>
        </section>
      </div>`;
  }

  function viewTraffic() {
    const f = state.trafficFilter.toLowerCase();
    const rows = (state.traffic.ips || []).filter((r) => !f || `${r.ip} ${r.country} ${r.asn_org} ${r.last_path} ${r.user_agent}`.toLowerCase().includes(f));
    const sum = state.traffic.summary || {};
    return `
      <div class="m-head">
        <div><h1>Traffic &amp; IP Blocker</h1><p>Live incoming IPs hitting oryvex.top APIs.</p></div>
        <div class="m-row">
          <button type="button" class="m-btn m-btn-sm" id="m-tr-sort">Sort: ${state.trafficSort === 'hits' ? 'Top Hits' : 'Recent'}</button>
          <button type="button" class="m-btn m-btn-sm" id="m-tr-refresh">Refresh</button>
          <button type="button" class="m-btn m-btn-sm m-btn-d" id="m-tr-clear">Clear Stats</button>
        </div>
      </div>
      <div class="m-grid-3">
        <div class="m-kpi"><div class="m-kpi-v">${sum.uniqueIps || 0}</div><div class="m-kpi-l">Unique IPs</div></div>
        <div class="m-kpi"><div class="m-kpi-v">${sum.totalHits || 0}</div><div class="m-kpi-l">Tracked Hits</div></div>
        <div class="m-kpi"><div class="m-kpi-v">${(state.traffic.blocked || []).length}</div><div class="m-kpi-l">Blocked IPs</div></div>
      </div>
      <section class="m-card">
        <form id="m-block-form" class="m-row">
          <input id="m-block-ip" class="m-input" placeholder="IP to block (e.g. 1.2.3.4)" required>
          <input id="m-block-reason" class="m-input" placeholder="Reason (optional)">
          <button type="submit" class="m-btn m-btn-d">Block IP</button>
        </form>
        <input id="m-tr-filter" class="m-input" value="${esc(state.trafficFilter)}" placeholder="Filter by IP, country, path, or User-Agent…">
        <div class="m-table-wrap">
          <table class="m-table">
            <thead><tr><th>IP</th><th>Hits</th><th>Country / ASN</th><th>Last Path</th><th>User-Agent</th><th>Seen</th><th>Action</th></tr></thead>
            <tbody>
              ${rows.slice(0, 60).map((r) => `<tr><td class="mono">${esc(r.ip)}</td><td><strong>${r.hits}</strong></td><td class="m-clip">${esc(r.country || '—')} · ${esc(r.asn_org || '')}</td><td class="mono m-clip">${esc(r.last_path || '')}</td><td class="m-clip">${esc(r.user_agent || '')}</td><td>${fmtAgo(r.last_seen)}</td><td><button type="button" class="m-btn m-btn-sm m-btn-d" data-block-ip="${esc(r.ip)}">Block</button></td></tr>`).join('') || '<tr><td colspan="7">No traffic rows.</td></tr>'}
            </tbody>
          </table>
        </div>
      </section>
      ${(state.traffic.blocked || []).length ? `<section class="m-card"><h2>Blocked IPs (${state.traffic.blocked.length})</h2><div class="m-list">${state.traffic.blocked.map((b) => `<div class="m-item"><div><strong class="mono">${esc(b.ip)}</strong><div class="m-sub">${esc(b.reason || 'Blocked')}</div></div><button type="button" class="m-btn m-btn-sm" data-unblock-ip="${esc(b.ip)}">Unblock</button></div>`).join('')}</div></section>` : ''}`;
  }

  function viewTexts() {
    const s = state.settings;
    const f = (k, lbl, area = false) => `<div class="m-field"><label for="s_${k}">${lbl}</label>${area ? `<textarea id="s_${k}" name="${k}" class="m-textarea" dir="auto">${esc(s[k] || '')}</textarea>` : `<input id="s_${k}" name="${k}" class="m-input" dir="auto" value="${esc(s[k] || '')}">`}</div>`;
    return `
      <div class="m-head"><div><h1>Site Texts</h1><p>Edits save to D1 and hydrate live on oryvex.top with zero rebuild needed.</p></div></div>
      <form id="m-texts-form" class="m-card m-form">
        <div class="m-grid-2">
          ${f('hero_title', 'Hero Title')}
          ${f('hero_accent', 'Hero Accent Word')}
        </div>
        ${f('hero_subtitle', 'Hero Subtitle', true)}
        <div class="m-grid-2">
          ${f('trust_1', 'Trust Point 1')}
          ${f('trust_2', 'Trust Point 2')}
          ${f('trust_3', 'Trust Point 3')}
          ${f('about_title', 'Architecture Section Title')}
        </div>
        <div class="m-grid-2">
          ${f('cta_title', 'Final CTA Title')}
          ${f('cta_subtitle', 'Final CTA Subtitle')}
        </div>
        ${f('footer_tagline', 'Footer Tagline')}
        <div class="m-row"><button type="submit" class="m-btn m-btn-p">Save Site Texts</button></div>
      </form>`;
  }

  function viewCreator() {
    const s = state.settings;
    const chk = (k, lbl) => `<label class="m-toggle"><span>${lbl}</span><input type="checkbox" name="${k}"${s[k] !== '0' ? ' checked' : ''}></label>`;
    return `
      <div class="m-head"><div><h1>Creator &amp; Sections</h1><p>Edit creator credit and toggle landing page sections.</p></div></div>
      <form id="m-creator-form" class="m-card m-form">
        <div class="m-field"><label for="c_name">Creator Name</label><input id="c_name" name="creator_name" class="m-input" dir="auto" value="${esc(s.creator_name || '')}"></div>
        <div class="m-field"><label for="c_bio">Creator Bio</label><textarea id="c_bio" name="creator_bio" class="m-textarea" dir="auto">${esc(s.creator_bio || '')}</textarea></div>
        <h2>Visible Sections on Home</h2>
        ${chk('show_steps', 'Show "How it works" 3-step section')}
        ${chk('show_about', 'Show Architecture / Feature cards')}
        ${chk('show_marquee', 'Show Bypass Services Marquee')}
        ${chk('show_creator', 'Show Creator Block')}
        ${chk('show_faq', 'Show FAQ Preview')}
        <div class="m-row"><button type="submit" class="m-btn m-btn-p">Save Creator &amp; Sections</button></div>
      </form>`;
  }

  function viewNotices() {
    const s = state.settings;
    const maintOn = s.maintenance_enabled === '1';
    return `
      <div class="m-head"><div><h1>Notices &amp; Maintenance</h1><p>Publish live banners and control maintenance mode across the site and app instantly.</p></div></div>
      <div class="m-maint-banner" data-active="${maintOn}">
        <div>
          <span class="m-pill ${maintOn ? 'm-pill-warn' : 'm-pill-ok'}">${maintOn ? 'Maintenance Mode Active' : 'Site Operational'}</span>
          <p class="m-sub" dir="auto">${esc(s.maintenance_title || 'Scheduled Maintenance')}: ${esc(s.maintenance_message || 'No custom message set.')}</p>
        </div>
        <button type="button" id="m-instant-maint" class="m-btn ${maintOn ? 'm-btn-p' : 'm-btn-d'}">${maintOn ? 'Disable Maintenance Now' : 'Enable Maintenance Now'}</button>
      </div>
      <div class="m-grid-2">
        <form id="m-maint-form" class="m-card m-form">
          <h2>Maintenance Settings</h2>
          <label class="m-toggle"><span>Enable Maintenance Banner</span><input type="checkbox" name="maintenance_enabled"${maintOn ? ' checked' : ''}></label>
          <div class="m-field"><label for="m_title">Maintenance Title</label><input id="m_title" name="maintenance_title" class="m-input" dir="auto" value="${esc(s.maintenance_title || 'Scheduled Maintenance')}"></div>
          <div class="m-field"><label for="m_msg">Maintenance Message</label><textarea id="m_msg" name="maintenance_message" class="m-textarea" dir="auto">${esc(s.maintenance_message || '')}</textarea></div>
          <button type="submit" class="m-btn m-btn-p">Save Maintenance</button>
        </form>
        <form id="m-notice-form" class="m-card m-form">
          <h2>Publish Live Notice</h2>
          <div class="m-field">
            <label for="n_type">Type</label>
            <select id="n_type" name="type" class="m-select"><option value="info">Info</option><option value="success">Success</option><option value="warn">Warning</option><option value="error">Error</option></select>
          </div>
          <div class="m-field"><label for="n_title">Title</label><input id="n_title" name="title" class="m-input" dir="auto" placeholder="Short headline" required></div>
          <div class="m-field"><label for="n_body">Message</label><textarea id="n_body" name="body" class="m-textarea" dir="auto" placeholder="Notice body…" required></textarea></div>
          <button type="submit" class="m-btn m-btn-p">Publish Notice</button>
        </form>
      </div>
      <section class="m-card">
        <h2>Active Notices (${state.notices.length})</h2>
        <div class="m-list">
          ${state.notices.map((n) => `<div class="m-item"><div dir="auto"><span class="m-pill m-pill-info">${esc(n.type || 'info')}</span> <strong>${esc(n.title)}</strong><div class="m-sub">${esc(n.body)}</div></div><button type="button" class="m-btn m-btn-sm m-btn-d" data-del-notice="${n.id || n.dbId}">Delete</button></div>`).join('') || '<p class="m-sub">No active notices.</p>'}
        </div>
      </section>`;
  }

  function viewChangelogs() {
    return `
      <div class="m-head"><div><h1>Changelogs</h1><p>Publish release notes synced to /changelogs/changelog.txt, /api/changelog.xml, and the website.</p></div></div>
      <form id="m-cl-form" class="m-card m-form">
        <h2>Add Release Entry</h2>
        <div class="m-grid-2">
          <div class="m-field"><label for="cl_ver">Version</label><input id="cl_ver" name="version" class="m-input mono" placeholder="v3.0.44" required></div>
          <div class="m-field"><label for="cl_date">Release Date</label><input id="cl_date" name="release_date" class="m-input mono" value="${new Date().toISOString().slice(0, 10)}" required></div>
        </div>
        <div class="m-field"><label for="cl_title">Title</label><input id="cl_title" name="title" class="m-input" dir="auto" placeholder="Release headline" required></div>
        <div class="m-field"><label for="cl_items">Items (one per line, prefix with + add, * improve, - fix)</label><textarea id="cl_items" name="items_text" class="m-textarea" dir="auto" placeholder="+ Added new feature\n- Fixed bug" required></textarea></div>
        <div class="m-row"><button type="submit" class="m-btn m-btn-p">Add Changelog</button></div>
      </form>
      <section class="m-card">
        <h2>Published Changelogs (${state.changelogs.length})</h2>
        <div class="m-list">
          ${state.changelogs.map((c) => `<div class="m-item"><div dir="auto"><strong class="mono">${esc(c.version)}</strong> — ${esc(c.title)} <span class="m-sub mono">(${esc(c.release_date || c.date || '')})</span></div><button type="button" class="m-btn m-btn-sm m-btn-d" data-del-cl="${c.id}">Delete</button></div>`).join('') || '<p class="m-sub">No changelog entries in D1 yet.</p>'}
        </div>
      </section>`;
  }

  function viewBypass() {
    const items = state.bypass.filter((b) => (b.route || 'Auto') === state.bypassRoute);
    return `
      <div class="m-head"><div><h1>Bypass List</h1><p>Manage per-route split-tunnel services (${state.bypass.length} total).</p></div></div>
      <div class="m-row">${ROUTES.map((r) => `<button type="button" class="m-btn m-btn-sm${r === state.bypassRoute ? ' m-btn-p' : ''}" data-bp-route="${r}">${r}</button>`).join('')}</div>
      <form id="m-bp-form" class="m-card m-row">
        <input name="name" class="m-input" dir="auto" placeholder="Service name (e.g. YouTube)" required>
        <input name="description" class="m-input" dir="auto" placeholder="Short description">
        <button type="submit" class="m-btn m-btn-p">Add to ${esc(state.bypassRoute)}</button>
      </form>
      <section class="m-card">
        <h2>${esc(state.bypassRoute)} Services (${items.length})</h2>
        <div class="m-list">
          ${items.map((b) => `<div class="m-item"><div dir="auto"><strong>${esc(b.name)}</strong><div class="m-sub">${esc(b.description || '')}</div></div><button type="button" class="m-btn m-btn-sm m-btn-d" data-del-bp="${b.id}">Delete</button></div>`).join('') || '<p class="m-sub">No services on this route.</p>'}
        </div>
      </section>`;
  }

  function viewFaqs() {
    return `
      <div class="m-head"><div><h1>FAQ Manager</h1><p>Create and manage published FAQ items.</p></div></div>
      <form id="m-faq-form" class="m-card m-form">
        <h2>Add FAQ</h2>
        <div class="m-field"><label for="fq_q">Question</label><input id="fq_q" name="question" class="m-input" dir="auto" required></div>
        <div class="m-field"><label for="fq_a">Answer</label><textarea id="fq_a" name="answer" class="m-textarea" dir="auto" required></textarea></div>
        <div class="m-row"><button type="submit" class="m-btn m-btn-p">Add FAQ</button></div>
      </form>
      <section class="m-card">
        <h2>Published FAQs (${state.faqs.length})</h2>
        <div class="m-list">
          ${state.faqs.map((f) => `<div class="m-item"><div dir="auto"><strong>${esc(f.question)}</strong><div class="m-sub">${esc(f.answer)}</div></div><button type="button" class="m-btn m-btn-sm m-btn-d" data-del-faq="${f.id}">Delete</button></div>`).join('') || '<p class="m-sub">No FAQs yet.</p>'}
        </div>
      </section>`;
  }

  function viewSystem() {
    const assets = state.release?.assets || [];
    return `
      <div class="m-head"><div><h1>Downloads &amp; System</h1><p>Release builds, GitHub token configuration, and Edge cache controls.</p></div></div>
      <section class="m-card">
        <div class="m-between"><h2>Latest Release: <span class="mono">${esc(state.release?.tag || 'Syncing…')}</span></h2><button type="button" class="m-btn m-btn-sm" id="m-purge-btn2">Purge Edge Cache</button></div>
        <div class="m-table-wrap">
          <table class="m-table">
            <thead><tr><th>File</th><th>Size</th><th>Link</th></tr></thead>
            <tbody>${assets.map((a) => `<tr><td class="mono">${esc(a.name)}</td><td class="mono">${(Number(a.size || 0) / 1048576).toFixed(1)} MB</td><td><a href="${esc(a.downloadUrl || a.download_url || '#')}" target="_blank" rel="noreferrer">Download</a></td></tr>`).join('') || '<tr><td colspan="3">No assets loaded yet.</td></tr>'}</tbody>
          </table>
        </div>
      </section>
      <form id="m-sys-form" class="m-card m-form">
        <h2>GitHub Release Repository &amp; Token</h2>
        <div class="m-grid-2">
          <div class="m-field"><label for="sys_repo">Repository</label><input id="sys_repo" name="github_repo" class="m-input mono" value="${esc(state.system.repo || state.meta.repo || 'TernuxPJ/OryvexVPN')}"></div>
          <div class="m-field"><label for="sys_br">Branch</label><input id="sys_br" name="github_branch" class="m-input mono" value="${esc(state.system.branch || 'main')}"></div>
        </div>
        <div class="m-field"><label for="sys_tok">GitHub Token (leave blank to keep current)</label><input id="sys_tok" name="github_token" type="password" class="m-input mono" placeholder="ghp_…"></div>
        <div class="m-row">
          <button type="submit" class="m-btn m-btn-p">Save System Config</button>
          <button type="button" id="m-gh-test" class="m-btn">Test GitHub Token</button>
        </div>
      </form>`;
  }

  function render() {
    if (!state.authed) { renderLogin(); return; }
    const root = document.getElementById('manage-root');
    const navGroups = [
      {
        label: 'Monitor',
        items: [
          ['overview', 'Overview', ''],
          ['traffic', 'Traffic & IPs', String(state.traffic.summary?.uniqueIps || '')],
        ],
      },
      {
        label: 'Content',
        items: [
          ['texts', 'Site Texts', ''],
          ['creator', 'Creator & Sections', ''],
          ['notices', 'Notices & Maint.', String(state.notices.length)],
          ['changelogs', 'Changelogs', String(state.changelogs.length)],
          ['bypass', 'Bypass List', String(state.bypass.length)],
          ['faqs', 'FAQ Manager', String(state.faqs.length)],
        ],
      },
      {
        label: 'Infrastructure',
        items: [
          ['system', 'Downloads & System', String((state.release?.assets || []).length)],
        ],
      },
    ];
    const views = {
      overview: viewOverview, traffic: viewTraffic, texts: viewTexts, creator: viewCreator,
      notices: viewNotices, changelogs: viewChangelogs, bypass: viewBypass, faqs: viewFaqs, system: viewSystem,
    };
    root.innerHTML = `
      ${renderTopbar()}
      <div class="m-shell">
        <nav class="m-sidebar" aria-label="Admin sections">
          ${navGroups
            .map(
              (g) =>
                `<span class="m-nav-lbl">${g.label}</span>` +
                g.items
                  .map(
                    ([id, lbl, cnt]) =>
                      `<button type="button" class="m-nav-btn" data-tab="${id}"${state.tab === id ? ' aria-current="page"' : ''}><span>${lbl}</span>${cnt ? `<span class="m-cnt">${cnt}</span>` : ''}</button>`
                  )
                  .join('')
            )
            .join('')}
        </nav>
        <main class="m-main">${(views[state.tab] || viewOverview)()}</main>
      </div>
      ${renderFooter()}`;
    bindGlobal();
    bindViewHandlers();
  }

  async function toggleMaintenanceInstant() {
    const next = state.settings.maintenance_enabled === '1' ? '0' : '1';
    const settings = {
      maintenance_enabled: next,
      maintenance_title: state.settings.maintenance_title || 'Scheduled Maintenance',
      maintenance_message: state.settings.maintenance_message || '',
    };
    try {
      await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings }) });
      Object.assign(state.settings, settings);
      toast(next === '1' ? 'Maintenance mode enabled' : 'Maintenance mode disabled', next === '1' ? 'warn' : 'ok');
      render();
    } catch (err) {
      toast(err.message, 'err');
    }
  }

  function bindViewHandlers() {
    document.querySelectorAll('[data-tab]').forEach((b) => b.addEventListener('click', () => {
      state.tab = b.getAttribute('data-tab');
      location.hash = '#' + state.tab;
      render();
      if (state.tab === 'traffic') loadTraffic();
    }));
    document.querySelectorAll('[data-go]').forEach((b) => b.addEventListener('click', () => {
      state.tab = b.getAttribute('data-go');
      location.hash = '#' + state.tab;
      render();
    }));

    const doPurge = async () => {
      try { await api('/api/admin/cache/purge', { method: 'POST' }); toast('Edge cache purged', 'ok'); }
      catch (e) { toast(e.message, 'err'); }
    };
    document.getElementById('m-purge-btn')?.addEventListener('click', doPurge);
    document.getElementById('m-purge-btn2')?.addEventListener('click', doPurge);
    document.getElementById('m-quick-maint')?.addEventListener('click', toggleMaintenanceInstant);
    document.getElementById('m-instant-maint')?.addEventListener('click', toggleMaintenanceInstant);

    // Texts form
    document.getElementById('m-texts-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      const settings = Object.fromEntries(fd.entries());
      try { await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings }) }); Object.assign(state.settings, settings); toast('Site texts saved', 'ok'); }
      catch (err) { toast(err.message, 'err'); }
    });

    // Creator & sections form
    document.getElementById('m-creator-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const form = e.target;
      const settings = {
        creator_name: form.creator_name.value.trim(),
        creator_bio: form.creator_bio.value.trim(),
        show_steps: form.show_steps.checked ? '1' : '0',
        show_about: form.show_about.checked ? '1' : '0',
        show_marquee: form.show_marquee.checked ? '1' : '0',
        show_creator: form.show_creator.checked ? '1' : '0',
        show_faq: form.show_faq.checked ? '1' : '0',
      };
      try { await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings }) }); Object.assign(state.settings, settings); toast('Creator & sections saved', 'ok'); render(); }
      catch (err) { toast(err.message, 'err'); }
    });

    // Maintenance form
    document.getElementById('m-maint-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const form = e.target;
      const settings = {
        maintenance_enabled: form.maintenance_enabled.checked ? '1' : '0',
        maintenance_title: form.maintenance_title.value.trim(),
        maintenance_message: form.maintenance_message.value.trim(),
      };
      try { await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings }) }); Object.assign(state.settings, settings); toast('Maintenance settings saved', 'ok'); render(); }
      catch (err) { toast(err.message, 'err'); }
    });

    // Publish Notice
    document.getElementById('m-notice-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      try { await api('/api/admin/notices', { method: 'POST', body: JSON.stringify(Object.fromEntries(fd.entries())) }); toast('Notice published', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.querySelectorAll('[data-del-notice]').forEach((b) => b.addEventListener('click', async () => {
      if (!(await confirmBox('Delete notice?', 'This removes the notice immediately.', true))) return;
      try { await api(`/api/admin/notices/${b.getAttribute('data-del-notice')}`, { method: 'DELETE' }); toast('Notice deleted', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    }));

    // Changelogs
    document.getElementById('m-cl-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      try { await api('/api/admin/changelogs', { method: 'POST', body: JSON.stringify(Object.fromEntries(fd.entries())) }); toast('Changelog added', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.querySelectorAll('[data-del-cl]').forEach((b) => b.addEventListener('click', async () => {
      if (!(await confirmBox('Delete changelog?', 'This cannot be undone.', true))) return;
      try { await api(`/api/admin/changelogs/${b.getAttribute('data-del-cl')}`, { method: 'DELETE' }); toast('Changelog deleted', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    }));

    // Bypass
    document.querySelectorAll('[data-bp-route]').forEach((b) => b.addEventListener('click', () => { state.bypassRoute = b.getAttribute('data-bp-route'); render(); }));
    document.getElementById('m-bp-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      try { await api('/api/admin/bypass', { method: 'POST', body: JSON.stringify({ route: state.bypassRoute, name: fd.get('name'), description: fd.get('description') }) }); toast('Service added', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.querySelectorAll('[data-del-bp]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`/api/admin/bypass/${b.getAttribute('data-del-bp')}`, { method: 'DELETE' }); toast('Service removed', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    }));

    // FAQs
    document.getElementById('m-faq-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      try { await api('/api/admin/faqs', { method: 'POST', body: JSON.stringify(Object.fromEntries(fd.entries())) }); toast('FAQ added', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.querySelectorAll('[data-del-faq]').forEach((b) => b.addEventListener('click', async () => {
      try { await api(`/api/admin/faqs/${b.getAttribute('data-del-faq')}`, { method: 'DELETE' }); toast('FAQ deleted', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    }));

    // System
    document.getElementById('m-sys-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      const body = Object.fromEntries(fd.entries());
      if (!body.github_token) delete body.github_token;
      try { await api('/api/admin/system', { method: 'PUT', body: JSON.stringify(body) }); toast('System config saved', 'ok'); await loadAll(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.getElementById('m-gh-test')?.addEventListener('click', async () => {
      try { const r = await api('/api/admin/github/test', { method: 'POST' }); toast(`GitHub OK (${r.repo || 'connected'})`, 'ok'); }
      catch (err) { toast(err.message, 'err'); }
    });

    // Traffic controls
    document.getElementById('m-tr-sort')?.addEventListener('click', () => { state.trafficSort = state.trafficSort === 'hits' ? 'recent' : 'hits'; loadTraffic(); });
    document.getElementById('m-tr-refresh')?.addEventListener('click', loadTraffic);
    document.getElementById('m-tr-filter')?.addEventListener('input', (e) => { state.trafficFilter = e.target.value; render(); document.getElementById('m-tr-filter')?.focus(); });
    document.getElementById('m-tr-clear')?.addEventListener('click', async () => {
      if (!(await confirmBox('Clear traffic stats?', 'All tracked IP hit counters will be reset.', true))) return;
      try { await api('/api/admin/traffic/clear', { method: 'POST' }); toast('Traffic cleared', 'ok'); loadTraffic(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.getElementById('m-block-form')?.addEventListener('submit', async (e) => {
      e.preventDefault();
      const ip = document.getElementById('m-block-ip').value.trim();
      const reason = document.getElementById('m-block-reason').value.trim();
      try { await api('/api/admin/traffic/block', { method: 'POST', body: JSON.stringify({ ip, reason }) }); toast(`Blocked ${ip}`, 'ok'); loadTraffic(); }
      catch (err) { toast(err.message, 'err'); }
    });
    document.querySelectorAll('[data-block-ip]').forEach((b) => b.addEventListener('click', async () => {
      const ip = b.getAttribute('data-block-ip');
      if (!(await confirmBox(`Block ${ip}?`, 'Requests from this IP will receive HTTP 403.', true))) return;
      try { await api('/api/admin/traffic/block', { method: 'POST', body: JSON.stringify({ ip, reason: 'Blocked from Manage' }) }); toast(`Blocked ${ip}`, 'ok'); loadTraffic(); }
      catch (err) { toast(err.message, 'err'); }
    }));
    document.querySelectorAll('[data-unblock-ip]').forEach((b) => b.addEventListener('click', async () => {
      const ip = b.getAttribute('data-unblock-ip');
      try { await api(`/api/admin/traffic/block?ip=${encodeURIComponent(ip)}`, { method: 'DELETE' }); toast(`Unblocked ${ip}`, 'ok'); loadTraffic(); }
      catch (err) { toast(err.message, 'err'); }
    }));
  }

  async function loadTraffic() {
    try {
      const d = await api(`/api/admin/traffic?sort=${encodeURIComponent(state.trafficSort)}`);
      state.traffic = { ips: d.ips || [], blocked: d.blocked || [], summary: d.summary || {} };
      if (state.tab === 'traffic') render();
    } catch (err) { console.error('[traffic]', err); }
  }

  async function loadAll() {
    try {
      const me = await api('/api/admin/me');
      state.meta = me || {};
      state.authed = Boolean(me?.authenticated);
    } catch {
      state.authed = false;
    }
    if (!state.authed) { renderLogin(); return; }
    try {
      const st = await api('/api/admin/state');
      state.settings = st.settings || {};
      state.notices = st.notices || [];
      state.changelogs = st.changelogs || [];
      state.bypass = st.bypassServices || [];
      state.faqs = st.faqs || [];
      state.logs = st.logs || [];
      state.system = st.system || {};
    } catch (err) { toast(err.message, 'err'); }
    const hashTab = (location.hash || '').replace(/^#\/?/, '').toLowerCase();
    if (hashTab && ['overview','traffic','texts','creator','notices','changelogs','bypass','faqs','system'].includes(hashTab)) state.tab = hashTab;
    render();
    fetch(`/api/release?_t=${Date.now()}`, { cache: 'no-store', headers: { 'Cache-Control': 'no-cache' } })
      .then((r) => (r.ok ? r.json() : null))
      .then((rel) => { if (rel?.tag) { state.release = rel; render(); } })
      .catch(() => {});
    loadTraffic();
  }

  window.addEventListener('hashchange', () => {
    const h = (location.hash || '').replace(/^#\/?/, '').toLowerCase();
    if (h && state.authed) { state.tab = h; render(); if (h === 'traffic') loadTraffic(); }
  });

  document.addEventListener('DOMContentLoaded', loadAll);
})();
