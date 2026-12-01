(function () {
  'use strict';
  var d = document;
  var root = d.documentElement;
  root.classList.add('js');

  var REPO = 'oryvexofficial/OryvexVPN';
  var RTL_RE = /[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/;
  var TYPE_LABELS_EN = {
    error: 'Alert',
    warn: 'Warning',
    success: 'Update',
    info: 'Notice'
  };
  var TYPE_LABELS_FA = {
    error: 'خطا',
    warn: 'هشدار',
    success: 'موفقیت',
    info: 'اطلاعیه'
  };

  function isRtl(text) {
    return RTL_RE.test(text || '');
  }

  /* Persisted dark/light theme toggle (defaults to dark) */
  try {
    var savedTheme = localStorage.getItem('oryvex-site-theme');
    if (savedTheme === 'light') {
      root.classList.add('light');
    }
  } catch (_) {}

  var themeBtn = d.getElementById('theme-toggle');
  if (themeBtn) {
    themeBtn.addEventListener('click', function () {
      var isLight = root.classList.toggle('light');
      try {
        localStorage.setItem('oryvex-site-theme', isLight ? 'light' : 'dark');
      } catch (_) {}
    });
  }

  /* Route finder */
  var picks = {
    open: [
      'Auto',
      'Let OryvexVPN test WireGuard first, then MASQUE, MASQUE² and Gool automatically. Switch to Bypass if you only need direct packet reshaping.'
    ],
    dpi: [
      'MASQUE, then Tor',
      'MASQUE wraps traffic in HTTP/2 or HTTP/3 TLS sessions. If connections still drop, switch to Tor with bridges.'
    ],
    blocked: [
      'Tor with bridges or Bypass',
      'Bridges hide Tor handshakes on heavily filtered networks, while Bypass reshapes initial packets for supported services.'
    ],
    mozilla: [
      'Fox with your own Cloudflare relay',
      'Deploy the bundled Cloudflare Worker relay from Fox settings so Fox account authentication and location updates can reach Mozilla.'
    ]
  };

  var ans = d.querySelector('.answer');
  var t = d.getElementById('ans-title');
  var b = d.getElementById('ans-body');

  [].forEach.call(d.querySelectorAll('[data-pick]'), function (btn) {
    btn.addEventListener('click', function () {
      [].forEach.call(d.querySelectorAll('[data-pick]'), function (o) {
        var on = o === btn;
        o.classList.toggle('on', on);
        o.setAttribute('aria-checked', on ? 'true' : 'false');
      });
      var p = picks[btn.getAttribute('data-pick')];
      if (p && t && b) {
        t.textContent = p[0];
        b.textContent = p[1];
      }
      if (ans) {
        ans.classList.remove('swap');
        void ans.offsetWidth;
        ans.classList.add('swap');
      }
    });
  });

  /* Resolve live commit SHA so raw fetches bypass Fastly's 5-min CDN cache */
  function fetchLiveRawBase() {
    if (typeof fetch !== 'function') {
      return Promise.resolve('https://raw.githubusercontent.com/' + REPO + '/main/');
    }
    return fetch('https://api.github.com/repos/' + REPO + '/commits/main?cb=' + Date.now(), {
      cache: 'no-store',
      headers: { Accept: 'application/vnd.github+json' }
    })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        var sha = data && data.sha ? data.sha : 'main';
        return 'https://raw.githubusercontent.com/' + REPO + '/' + sha + '/';
      })
      .catch(function () {
        return 'https://raw.githubusercontent.com/' + REPO + '/main/';
      });
  }

  var initialRawBasePromise = fetchLiveRawBase();

  /* Live latest release pill */
  var releasePill = d.getElementById('latest-release-pill');
  if (releasePill && typeof fetch === 'function') {
    fetch('https://api.github.com/repos/' + REPO + '/releases/latest', {
      cache: 'no-store',
      headers: { Accept: 'application/vnd.github+json' }
    })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (data) {
        if (data && data.tag_name) {
          releasePill.textContent = 'Latest ' + data.tag_name + ' · Windows & Android';
          if (data.html_url) releasePill.href = data.html_url;
        }
      })
      .catch(function () {});
  }

  /* Live /notice/<type>.txt loader with auto-polling + smooth GPU IN/OUT animations */
  var noticesHost = d.getElementById('live-notices');
  // Clear any legacy localStorage dismissal key so active notices always reappear on revisit.
  try { localStorage.removeItem('oryvex-dismissed-notices'); } catch (_) {}
  function loadDismissed() { return {}; }
  function saveDismissed() {}

  function parseNoticeTxt(type, text) {
    var entries = [];
    var curNum = null;
    var curTitle = null;
    var desc = [];
    function flush() {
      if (curTitle) {
        entries.push({
          type: type,
          number: curNum || (entries.length + 1),
          title: curTitle,
          description: desc.join(' ').trim()
        });
      }
      curNum = null;
      curTitle = null;
      desc = [];
    }
    function ingest(line) {
      if (!curTitle) {
        var idx = line.indexOf(':');
        if (idx > 0) {
          curTitle = line.slice(0, idx).trim();
          var rest = line.slice(idx + 1).trim();
          if (rest) desc.push(rest);
        } else {
          curTitle = line;
        }
      } else {
        desc.push(line);
      }
    }
    text.replace(/\r\n/g, '\n').split('\n').forEach(function (raw) {
      var line = raw.trim();
      if (!line) { flush(); return; }
      if (line.charAt(0) === '#') return;
      var mOnly = /^(\d+)\.$/.exec(line);
      if (mOnly) { flush(); curNum = parseInt(mOnly[1], 10); return; }
      var mInline = /^(\d+)\.\s+(.+)$/.exec(line);
      if (mInline) { flush(); curNum = parseInt(mInline[1], 10); ingest(mInline[2].trim()); return; }
      ingest(line);
    });
    flush();
    return entries;
  }

  function animateOutAndRemove(card) {
    if (card.classList.contains('out')) return;
    card.style.maxHeight = card.offsetHeight + 'px';
    void card.offsetHeight;
    card.classList.add('out');
    setTimeout(function () { card.remove(); }, 260);
  }

  function buildNoticeCard(item, noticeId, rawBase, dismissed) {
    var rtl = isRtl(item.title + ' ' + item.description);
    var card = d.createElement('div');
    card.className = 'notice-banner notice-' + item.type + (rtl ? ' notice-rtl' : '');
    card.setAttribute('dir', rtl ? 'rtl' : 'ltr');
    card.setAttribute('data-notice-id', noticeId);

    var img = d.createElement('img');
    img.src = rawBase + 'notice/' + item.type + '.svg';
    img.alt = '';
    img.width = 30;
    img.height = 30;
    img.className = 'notice-icon';
    img.onerror = function () { img.style.display = 'none'; };

    var body = d.createElement('div');
    body.className = 'notice-body';

    var head = d.createElement('div');
    head.className = 'notice-head';
    var strong = d.createElement('b');
    strong.setAttribute('dir', 'auto');
    strong.textContent = item.title;
    var pill = d.createElement('span');
    pill.className = 'notice-pill';
    var labels = rtl ? TYPE_LABELS_FA : TYPE_LABELS_EN;
    pill.textContent = labels[item.type] || (rtl ? 'اطلاعیه' : 'Notice');
    head.appendChild(strong);
    head.appendChild(pill);
    body.appendChild(head);

    if (item.description) {
      var span = d.createElement('span');
      span.className = 'notice-desc';
      span.setAttribute('dir', 'auto');
      span.textContent = item.description;
      body.appendChild(span);
    }

    var close = d.createElement('button');
    close.type = 'button';
    close.className = 'notice-close';
    close.setAttribute('aria-label', 'Dismiss notice');
    close.textContent = '×';
    close.addEventListener('click', function () {
      dismissed[noticeId] = 1;
      saveDismissed(dismissed);
      animateOutAndRemove(card);
    });

    card.appendChild(img);
    card.appendChild(body);
    card.appendChild(close);
    return card;
  }

  if (noticesHost && typeof fetch === 'function') {
    var types = ['error', 'warn', 'info', 'success'];
    var dismissed = loadDismissed();

    function syncNotices(useInitialBase) {
      var bust = Date.now();
      var basePromise = useInitialBase ? initialRawBasePromise : fetchLiveRawBase();
      basePromise.then(function (rawBase) {
        return Promise.all(types.map(function (type) {
          return fetch(rawBase + 'notice/' + type + '.txt?cb=' + bust, { cache: 'no-store' })
            .then(function (r) {
              if (r.ok) return r.text();
              if (r.status === 404) return '';
              return fetch('https://cdn.jsdelivr.net/gh/' + REPO + '@main/notice/' + type + '.txt', { cache: 'no-store' })
                .then(function (c) { return c.ok ? c.text() : ''; });
            })
            .then(function (txt) { return parseNoticeTxt(type, txt); })
            .catch(function () { return []; });
        })).then(function (groups) {
          var all = [];
          groups.forEach(function (g) { all = all.concat(g); });

          var activeIds = {};
          all.forEach(function (item) {
            var id = item.type + ':' + item.number + ':' + item.title + ':' + item.description;
            if (!dismissed[id]) activeIds[id] = item;
          });

          // Animate out notices removed from the repository
          [].forEach.call(noticesHost.querySelectorAll('[data-notice-id]'), function (el) {
            var id = el.getAttribute('data-notice-id');
            if (!activeIds[id]) animateOutAndRemove(el);
          });

          // Animate in newly added notices
          var delay = 0;
          Object.keys(activeIds).forEach(function (id) {
            var existing = null;
            [].forEach.call(noticesHost.querySelectorAll('[data-notice-id]'), function (el) {
              if (el.getAttribute('data-notice-id') === id && !el.classList.contains('out')) {
                existing = el;
              }
            });
            if (existing) return;
            var card = buildNoticeCard(activeIds[id], id, rawBase, dismissed);
            card.style.animationDelay = delay + 'ms';
            delay += 45;
            noticesHost.appendChild(card);
          });
        });
      });
    }

    syncNotices(true);
    setInterval(function () {
      if (!d.hidden) syncNotices(false);
    }, 60000);
  }

  /* Live /bypasslist/<Route>/bypass.txt explorer */
  var bypassGrid = d.getElementById('bypass-grid');
  var bypassCache = {};

  function parseBypassTxt(text) {
    var entries = [];
    var cur = null;
    var desc = [];
    function flush() {
      if (cur) {
        entries.push({ name: cur, description: desc.join(' ').trim() });
      }
      cur = null;
      desc = [];
    }
    text.replace(/\r\n/g, '\n').split('\n').forEach(function (raw) {
      var line = raw.trim();
      if (!line) { flush(); return; }
      if (line.charAt(0) === '#') return;
      if (line.charAt(line.length - 1) === ':') {
        flush();
        cur = line.slice(0, -1).trim();
      } else if (!cur) {
        var idx = line.indexOf(':');
        if (idx > 0) {
          entries.push({ name: line.slice(0, idx).trim(), description: line.slice(idx + 1).trim() });
        }
      } else {
        desc.push(line);
      }
    });
    flush();
    return entries;
  }

  function renderBypassEntries(route, entries, rawBase) {
    if (!bypassGrid) return;
    bypassGrid.innerHTML = '';
    if (!entries.length) {
      var empty = d.createElement('p');
      empty.className = 'bypass-state';
      empty.textContent = 'No services listed for ' + route + '.';
      bypassGrid.appendChild(empty);
      return;
    }
    entries.forEach(function (item) {
      var rtl = isRtl(item.name + ' ' + item.description);
      var tile = d.createElement('div');
      tile.className = 'bypass-item' + (rtl ? ' bypass-rtl' : '');
      tile.setAttribute('dir', rtl ? 'rtl' : 'ltr');

      var img = d.createElement('img');
      img.src = rawBase + 'bypasslist/' + encodeURIComponent(route) + '/' + encodeURIComponent(item.name) + '.svg';
      img.alt = '';
      img.width = 32;
      img.height = 32;
      img.loading = 'lazy';
      img.onerror = function () {
        if (!img.dataset.pngTried) {
          img.dataset.pngTried = '1';
          img.src = rawBase + 'bypasslist/' + encodeURIComponent(route) + '/' + encodeURIComponent(item.name) + '.png';
        } else {
          img.style.display = 'none';
        }
      };

      var copy = d.createElement('div');
      var h = d.createElement('b');
      h.setAttribute('dir', 'auto');
      h.textContent = item.name;
      copy.appendChild(h);
      if (item.description) {
        var p = d.createElement('span');
        p.setAttribute('dir', 'auto');
        p.textContent = item.description;
        copy.appendChild(p);
      }

      tile.appendChild(img);
      tile.appendChild(copy);
      bypassGrid.appendChild(tile);
    });
  }

  function loadBypassRoute(route) {
    if (!bypassGrid) return;
    [].forEach.call(d.querySelectorAll('[data-bypass-tab]'), function (tab) {
      var active = tab.getAttribute('data-bypass-tab') === route;
      tab.classList.toggle('on', active);
      tab.setAttribute('aria-selected', active ? 'true' : 'false');
    });
    if (bypassCache[route]) {
      renderBypassEntries(route, bypassCache[route].entries, bypassCache[route].rawBase);
      return;
    }
    bypassGrid.innerHTML = '<p class="bypass-state">Loading live Bypass List for ' + route + '...</p>';
    if (typeof fetch !== 'function') return;
    initialRawBasePromise.then(function (rawBase) {
      return fetch(rawBase + 'bypasslist/' + encodeURIComponent(route) + '/bypass.txt?cb=' + Date.now(), { cache: 'no-store' })
        .then(function (r) { return r.ok ? r.text() : ''; })
        .then(function (txt) {
          var parsed = parseBypassTxt(txt);
          bypassCache[route] = { entries: parsed, rawBase: rawBase };
          renderBypassEntries(route, parsed, rawBase);
        });
    }).catch(function () {
      bypassGrid.innerHTML = '<p class="bypass-state">Could not reach GitHub right now. Open the repository or connect with OryvexVPN to refresh.</p>';
    });
  }

  [].forEach.call(d.querySelectorAll('[data-bypass-tab]'), function (tab) {
    tab.addEventListener('click', function () {
      loadBypassRoute(tab.getAttribute('data-bypass-tab'));
    });
  });

  [].forEach.call(d.querySelectorAll('[data-bypass-route]'), function (btn) {
    btn.addEventListener('click', function () {
      var route = btn.getAttribute('data-bypass-route');
      loadBypassRoute(route);
      var sec = d.getElementById('bypass-explorer');
      if (sec) sec.scrollIntoView({ behavior: 'smooth', block: 'start' });
    });
  });

  if (bypassGrid) {
    loadBypassRoute('Auto');
  }

  /* Close mobile menu after navigation or Escape */
  [].forEach.call(d.querySelectorAll('.mobile-nav a'), function (a) {
    a.addEventListener('click', function () {
      var m = d.querySelector('.mobile-nav');
      if (m) m.removeAttribute('open');
    });
  });

  d.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') {
      var m = d.querySelector('.mobile-nav[open]');
      if (m) {
        m.removeAttribute('open');
        var s = m.querySelector('summary');
        if (s) s.focus();
      }
    }
  });
})();
