/* OryvexVPN · WhatIsMyIPAddress (GitHub Pages · Fast Parallel GeoIP · Zero Tracker) */
(function () {
  'use strict';

  var ORIGIN = window.location.origin;

  var GEO_PROVIDERS = [
    {
      name: 'ipwho.is',
      url: function (ip) { return ip ? 'https://ipwho.is/' + encodeURIComponent(ip) : 'https://ipwho.is/'; },
      parse: function (d) {
        if (!d || d.success === false || !d.ip) return null;
        var conn = d.connection || {};
        var tz = d.timezone || {};
        return {
          source: 'ipwho.is',
          ip: d.ip,
          country: d.country || null,
          country_code: (d.country_code || '').toUpperCase() || null,
          continent: d.continent_code || null,
          region: d.region || null,
          city: d.city || null,
          postal: d.postal || null,
          latitude: d.latitude != null ? Number(d.latitude) : null,
          longitude: d.longitude != null ? Number(d.longitude) : null,
          timezone: tz.id || null,
          currency: d.currency && d.currency.name ? (d.currency.name + (d.currency.code ? ' (' + d.currency.code + ')' : '')) : null,
          calling_code: d.calling_code ? ('+' + String(d.calling_code).replace(/^\+/, '')) : null,
          isp: conn.isp || conn.org || null,
          organization: conn.org || conn.isp || null,
          asn: conn.asn ? ('AS' + String(conn.asn).replace(/^AS/i, '')) : null,
          security: null
        };
      }
    },
    {
      name: 'IPQuery',
      url: function (ip) { return ip ? 'https://api.ipquery.io/' + encodeURIComponent(ip) + '?format=json' : 'https://api.ipquery.io/?format=json'; },
      parse: function (d) {
        if (!d || !d.ip) return null;
        var loc = d.location || {};
        var isp = d.isp || {};
        var risk = d.risk || null;
        return {
          source: 'IPQuery',
          ip: d.ip,
          country: loc.country || null,
          country_code: (loc.country_code || '').toUpperCase() || null,
          continent: null,
          region: loc.state || null,
          city: loc.city || null,
          postal: loc.zipcode || null,
          latitude: loc.latitude != null ? Number(loc.latitude) : null,
          longitude: loc.longitude != null ? Number(loc.longitude) : null,
          timezone: loc.timezone || null,
          isp: isp.isp || isp.org || null,
          organization: isp.org || isp.isp || null,
          asn: isp.asn ? ('AS' + String(isp.asn).replace(/^AS/i, '')) : null,
          security: risk ? {
            is_vpn: !!risk.is_vpn,
            is_proxy: !!risk.is_proxy,
            is_tor: !!risk.is_tor,
            is_datacenter: !!risk.is_datacenter,
            risk_score: risk.risk_score != null ? Number(risk.risk_score) : null
          } : null
        };
      }
    },
    {
      name: 'SeeIP GeoIP',
      url: function (ip) { return ip ? 'https://api.seeip.org/geoip/' + encodeURIComponent(ip) : 'https://api.seeip.org/geoip'; },
      parse: function (d) {
        if (!d || !d.ip) return null;
        return {
          source: 'SeeIP GeoIP',
          ip: d.ip,
          country: d.country || null,
          country_code: (d.country_code || '').toUpperCase() || null,
          continent: d.continent_code || null,
          region: d.region || null,
          city: d.city || null,
          postal: d.postal_code || null,
          latitude: d.latitude != null ? Number(d.latitude) : null,
          longitude: d.longitude != null ? Number(d.longitude) : null,
          timezone: d.timezone || null,
          isp: d.organization || null,
          organization: d.organization || null,
          asn: d.asn ? ('AS' + String(d.asn).replace(/^AS/i, '')) : null,
          security: null
        };
      }
    },
    {
      name: 'GeoJS',
      url: function (ip) { return ip ? 'https://get.geojs.io/v1/ip/geo/' + encodeURIComponent(ip) + '.json' : 'https://get.geojs.io/v1/ip/geo.json'; },
      parse: function (d) {
        if (!d || !d.ip) return null;
        return {
          source: 'GeoJS',
          ip: d.ip,
          country: d.country || null,
          country_code: (d.country_code || '').toUpperCase() || null,
          continent: d.continent_code || null,
          region: d.region || null,
          city: d.city || null,
          postal: null,
          latitude: d.latitude != null ? Number(d.latitude) : null,
          longitude: d.longitude != null ? Number(d.longitude) : null,
          timezone: d.timezone || null,
          isp: d.organization_name || d.organization || null,
          organization: d.organization_name || d.organization || null,
          asn: d.asn ? ('AS' + String(d.asn).replace(/^AS/i, '')) : null,
          security: null
        };
      }
    },
    {
      name: 'FreeIPAPI',
      url: function (ip) { return ip ? 'https://freeipapi.com/api/json/' + encodeURIComponent(ip) : 'https://freeipapi.com/api/json'; },
      parse: function (d) {
        if (!d || !d.ipAddress) return null;
        return {
          source: 'FreeIPAPI',
          ip: d.ipAddress,
          country: d.countryName || null,
          country_code: (d.countryCode || '').toUpperCase() || null,
          continent: d.continentCode || null,
          region: d.regionName || null,
          city: d.cityName || null,
          postal: d.zipCode || null,
          latitude: d.latitude != null ? Number(d.latitude) : null,
          longitude: d.longitude != null ? Number(d.longitude) : null,
          timezone: Array.isArray(d.timeZones) && d.timeZones[0] ? d.timeZones[0] : (d.timeZone || null),
          currency: d.currency && d.currency.name ? (d.currency.name + (d.currency.code ? ' (' + d.currency.code + ')' : '')) : null,
          isp: null,
          organization: null,
          asn: null,
          security: d.isProxy != null ? { is_proxy: !!d.isProxy } : null
        };
      }
    },
    {
      name: 'IP.SB',
      url: function (ip) { return ip ? 'https://api.ip.sb/geoip/' + encodeURIComponent(ip) : 'https://api.ip.sb/geoip'; },
      parse: function (d) {
        if (!d || !d.ip) return null;
        return {
          source: 'IP.SB',
          ip: d.ip,
          country: d.country || null,
          country_code: (d.country_code || '').toUpperCase() || null,
          continent: d.continent_code || null,
          region: d.region || null,
          city: d.city || null,
          postal: d.postal_code || null,
          latitude: d.latitude != null ? Number(d.latitude) : null,
          longitude: d.longitude != null ? Number(d.longitude) : null,
          timezone: d.timezone || null,
          isp: d.isp || d.organization || null,
          organization: d.organization || d.isp || null,
          asn: d.asn ? ('AS' + String(d.asn).replace(/^AS/i, '')) : null,
          security: null
        };
      }
    }
  ];

  var COUNTRY_META = {
    US: { currency: 'US Dollar (USD)', calling: '+1' },
    GB: { currency: 'British Pound (GBP)', calling: '+44' },
    DE: { currency: 'Euro (EUR)', calling: '+49' },
    FR: { currency: 'Euro (EUR)', calling: '+33' },
    NL: { currency: 'Euro (EUR)', calling: '+31' },
    SE: { currency: 'Swedish Krona (SEK)', calling: '+46' },
    CH: { currency: 'Swiss Franc (CHF)', calling: '+41' },
    CA: { currency: 'Canadian Dollar (CAD)', calling: '+1' },
    AU: { currency: 'Australian Dollar (AUD)', calling: '+61' },
    JP: { currency: 'Japanese Yen (JPY)', calling: '+81' },
    SG: { currency: 'Singapore Dollar (SGD)', calling: '+65' },
    TR: { currency: 'Turkish Lira (TRY)', calling: '+90' },
    AE: { currency: 'UAE Dirham (AED)', calling: '+971' },
    IR: { currency: 'Iranian Rial (IRR)', calling: '+98' },
    FI: { currency: 'Euro (EUR)', calling: '+358' },
    NO: { currency: 'Norwegian Krone (NOK)', calling: '+47' },
    IT: { currency: 'Euro (EUR)', calling: '+39' },
    ES: { currency: 'Euro (EUR)', calling: '+34' },
    PL: { currency: 'Polish Zloty (PLN)', calling: '+48' },
    AT: { currency: 'Euro (EUR)', calling: '+43' },
    BE: { currency: 'Euro (EUR)', calling: '+32' },
    DK: { currency: 'Danish Krone (DKK)', calling: '+45' },
    IE: { currency: 'Euro (EUR)', calling: '+353' },
    KR: { currency: 'South Korean Won (KRW)', calling: '+82' },
    HK: { currency: 'Hong Kong Dollar (HKD)', calling: '+852' },
    IN: { currency: 'Indian Rupee (INR)', calling: '+91' },
    BR: { currency: 'Brazilian Real (BRL)', calling: '+55' },
    RU: { currency: 'Russian Ruble (RUB)', calling: '+7' }
  };

  function $(id) { return document.getElementById(id); }

  function setText(id, val) {
    var el = $(id);
    if (el) el.textContent = (val != null && val !== '') ? String(val) : '—';
  }

  function fetchJson(url, timeoutMs) {
    var ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    var timer = ctrl ? setTimeout(function () { ctrl.abort(); }, timeoutMs || 4500) : null;
    return fetch(url, {
      method: 'GET',
      cache: 'no-store',
      headers: { 'Accept': 'application/json' },
      signal: ctrl ? ctrl.signal : undefined
    }).then(function (r) {
      if (timer) clearTimeout(timer);
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.json();
    }).catch(function (err) {
      if (timer) clearTimeout(timer);
      throw err;
    });
  }

  function isIPv4(s) {
    return /^(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)$/.test(String(s || '').trim());
  }

  function isIPv6(s) {
    var v = String(s || '').trim();
    return v.indexOf(':') !== -1 && /^[0-9a-fA-F:]+$/.test(v) && v.length >= 3 && v.length <= 45;
  }

  function isValidIp(s) {
    return isIPv4(s) || isIPv6(s);
  }

  function ipVersion(ip) {
    if (!ip) return 'Unknown';
    return ip.indexOf(':') !== -1 ? 'IPv6' : 'IPv4';
  }

  function detectDualStack() {
    var p4 = fetchJson('https://api.ipify.org?format=json', 3800)
      .then(function (d) { return (d && isIPv4(d.ip)) ? d.ip : null; })
      .catch(function () { return null; });
    var p6 = fetchJson('https://api6.ipify.org?format=json', 3800)
      .then(function (d) { return (d && isIPv6(d.ip)) ? d.ip : null; })
      .catch(function () { return null; });
    return Promise.all([p4, p6]).then(function (res) {
      return { ipv4: res[0], ipv6: res[1] };
    });
  }

  function reversePtrName(ip) {
    if (!ip) return null;
    if (isIPv4(ip)) {
      return ip.split('.').reverse().join('.') + '.in-addr.arpa';
    }
    return null;
  }

  function queryPtr(ip) {
    var name = reversePtrName(ip);
    if (!name) return Promise.resolve(null);
    return fetch('https://cloudflare-dns.com/dns-query?name=' + encodeURIComponent(name) + '&type=PTR', {
      cache: 'no-store',
      headers: { 'Accept': 'application/dns-json' }
    }).then(function (r) { return r.ok ? r.json() : null; })
      .then(function (d) {
        if (d && Array.isArray(d.Answer) && d.Answer[0] && d.Answer[0].data) {
          return String(d.Answer[0].data).replace(/\.$/, '');
        }
        return null;
      }).catch(function () { return null; });
  }

  function raceProviders(list, targetIp, timeoutMs) {
    return new Promise(function (resolve, reject) {
      var settled = false;
      var remaining = list.length;
      if (!remaining) { reject(new Error('No providers')); return; }
      list.forEach(function (p) {
        fetchJson(p.url(targetIp), timeoutMs)
          .then(function (data) {
            var parsed = p.parse(data);
            if (parsed && parsed.ip && !settled) {
              settled = true;
              resolve(parsed);
              return;
            }
            remaining--;
            if (remaining <= 0 && !settled) reject(new Error('Wave failed'));
          })
          .catch(function () {
            remaining--;
            if (remaining <= 0 && !settled) reject(new Error('Wave failed'));
          });
      });
    });
  }

  function resolveGeo(targetIp) {
    var wave1 = GEO_PROVIDERS.slice(0, 3);
    var wave2 = GEO_PROVIDERS.slice(3);
    return raceProviders(wave1, targetIp, 4200)
      .catch(function () { return raceProviders(wave2, targetIp, 4500); })
      .catch(function () {
        if (targetIp) {
          return Promise.reject(new Error('All public GeoIP providers were unreachable'));
        }
        return fetchJson('https://api.ipify.org?format=json', 3800).then(function (d) {
          if (d && d.ip) {
            return {
              source: 'ipify',
              ip: d.ip,
              country: null,
              country_code: null,
              continent: null,
              region: null,
              city: null,
              postal: null,
              latitude: null,
              longitude: null,
              timezone: null,
              isp: null,
              organization: null,
              asn: null,
              security: null
            };
          }
          throw new Error('All public GeoIP providers were unreachable');
        });
      });
  }

  function countryNameFromCode(cc) {
    if (!cc || !/^[A-Z]{2}$/.test(cc)) return null;
    try {
      if (typeof Intl !== 'undefined' && Intl.DisplayNames) {
        return new Intl.DisplayNames(['en'], { type: 'region' }).of(cc) || null;
      }
    } catch (_) {}
    return null;
  }

  function buildNormalizedPayload(geo, dual, ptr) {
    var cc = geo.country_code ? geo.country_code.toUpperCase() : null;
    var meta = (cc && COUNTRY_META[cc]) ? COUNTRY_META[cc] : {};
    var flagUrl = cc ? (ORIGIN + '/assets/flags/' + cc.toLowerCase() + '.png') : null;
    var country = geo.country || countryNameFromCode(cc) || null;
    return {
      ok: true,
      service: 'WhatIsMyIPAddress',
      domain: ORIGIN,
      timestamp: new Date().toISOString(),
      source: geo.source || 'GeoIP',
      ip: geo.ip,
      version: ipVersion(geo.ip),
      dual_stack: dual || {
        ipv4: ipVersion(geo.ip) === 'IPv4' ? geo.ip : null,
        ipv6: ipVersion(geo.ip) === 'IPv6' ? geo.ip : null
      },
      location: {
        country: country,
        country_code: cc,
        flag_url: flagUrl,
        continent: geo.continent || null,
        region: geo.region || null,
        city: geo.city || null,
        postal: geo.postal || null,
        latitude: geo.latitude != null ? geo.latitude : null,
        longitude: geo.longitude != null ? geo.longitude : null,
        timezone: geo.timezone || null,
        currency: geo.currency || meta.currency || null,
        calling_code: geo.calling_code || meta.calling || null
      },
      network: {
        isp: geo.isp || null,
        organization: geo.organization || null,
        asn: geo.asn || null,
        ptr: ptr || null
      },
      security: geo.security || null
    };
  }

  function probeWebRtc() {
    return new Promise(function (resolve) {
      var RTCPeer = window.RTCPeerConnection || window.webkitRTCPeerConnection || window.mozRTCPeerConnection;
      if (!RTCPeer) { resolve('Not supported / Protected'); return; }
      var ips = {};
      var done = false;
      function finish() {
        if (done) return;
        done = true;
        var list = Object.keys(ips);
        resolve(list.length ? list.join(', ') : 'Protected (no local/public ICE IP exposed)');
      }
      try {
        var pc = new RTCPeer({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
        pc.createDataChannel('oryvex');
        pc.onicecandidate = function (ev) {
          if (!ev || !ev.candidate) { finish(); return; }
          var cand = String(ev.candidate.candidate || '');
          var parts = cand.trim().split(/\s+/);
          var addr = parts.length >= 5 ? parts[4] : '';
          if (addr && isValidIp(addr)) {
            ips[addr] = true;
          }
        };
        pc.createOffer().then(function (o) { return pc.setLocalDescription(o); }).catch(finish);
        setTimeout(function () {
          try { pc.close(); } catch (_) {}
          finish();
        }, 2500);
      } catch (_) {
        finish();
      }
    });
  }

  function copyText(text, btn) {
    if (!text) return;
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () {
        if (btn) {
          var prev = btn.textContent;
          btn.textContent = 'Copied!';
          setTimeout(function () { btn.textContent = prev; }, 1400);
        }
      }).catch(function () {});
    }
  }

  function updateFlagImg(cc, countryName) {
    var img = $('myip-flag');
    if (!img) return;
    if (cc && /^[a-zA-Z]{2}$/.test(cc)) {
      img.onerror = function () { img.classList.add('hidden'); };
      img.src = '/assets/flags/' + cc.toLowerCase() + '.png';
      img.alt = (countryName || cc.toUpperCase()) + ' flag';
      img.classList.remove('hidden');
    } else {
      img.classList.add('hidden');
    }
  }

  var lastPayload = null;

  function renderDashboard(payload) {
    lastPayload = payload;
    var loc = payload.location || {};
    var net = payload.network || {};
    var ds = payload.dual_stack || {};

    setText('myip-status-pill', '200 OK · Resolved via ' + (payload.source || 'GeoIP'));
    setText('myip-main-ip', payload.ip);

    var countryLabel = loc.country
      ? (loc.country + (loc.country_code ? ' (' + loc.country_code + ')' : ''))
      : (loc.country_code || 'Unknown');
    setText('myip-country', countryLabel);
    updateFlagImg(loc.country_code, loc.country);

    setText('myip-ipv4', ds.ipv4 || (payload.version === 'IPv4' ? payload.ip : 'Not detected'));
    setText('myip-ipv6', ds.ipv6 || (payload.version === 'IPv6' ? payload.ip : 'Not detected'));
    setText('myip-version', payload.version || '—');

    setText('myip-city', loc.city || '—');
    setText('myip-region', loc.region || '—');
    setText('myip-postal', loc.postal || '');
    setText('myip-timezone', loc.timezone || '—');
    setText('myip-coords', (loc.latitude != null && loc.longitude != null)
      ? (loc.latitude.toFixed(4) + ', ' + loc.longitude.toFixed(4))
      : '—');
    setText('myip-currency', loc.currency || '—');
    setText('myip-calling', loc.calling_code || '—');

    setText('myip-isp', net.isp || '—');
    setText('myip-org', net.organization || '—');
    setText('myip-asn', net.asn || '—');
    setText('myip-ptr', net.ptr || '—');
    setText('myip-source', payload.source || '—');

    var sec = payload.security;
    if (sec) {
      var flags = [];
      if (sec.is_vpn) flags.push('VPN');
      if (sec.is_proxy) flags.push('Proxy');
      if (sec.is_tor) flags.push('Tor');
      if (sec.is_datacenter) flags.push('Datacenter');
      setText('myip-security', flags.length ? flags.join(' · ') : 'Residential / Standard');
    } else {
      setText('myip-security', 'Standard');
    }

    setText('myip-ua', navigator.userAgent || '—');
  }

  function renderApiView(payload) {
    lastPayload = payload;
    var jsonStr = JSON.stringify(payload, null, 2);
    setText('myip-api-status', '200 OK · Resolved ' + payload.ip + ' via ' + (payload.source || 'GeoIP'));
    setText('myip-json-pre', jsonStr);
  }

  function runSelfCheck(mode, targetIp) {
    if (mode === 'dashboard') {
      setText('myip-status-pill', targetIp ? ('Looking up ' + targetIp + '…') : 'Detecting IP & GeoIP…');
    } else {
      setText('myip-api-status', 'Fetching live JSON…');
    }
    var dualPromise = targetIp ? Promise.resolve(null) : detectDualStack();
    return Promise.all([resolveGeo(targetIp || ''), dualPromise]).then(function (res) {
      var geo = res[0];
      var dual = res[1];
      return queryPtr(geo.ip).then(function (ptr) {
        var payload = buildNormalizedPayload(geo, dual, ptr);
        if (mode === 'raw') {
          document.open('text/plain', 'replace');
          document.write(JSON.stringify(payload, null, 2));
          document.close();
          return payload;
        }
        if (mode === 'api') {
          renderApiView(payload);
        } else {
          renderDashboard(payload);
        }
        return payload;
      });
    }).catch(function (err) {
      var msg = 'Error: ' + (err && err.message ? err.message : 'Unable to reach GeoIP providers');
      if (mode === 'raw') {
        document.open('text/plain', 'replace');
        document.write(JSON.stringify({ ok: false, error: msg }, null, 2));
        document.close();
      } else if (mode === 'api') {
        setText('myip-api-status', msg);
      } else {
        setText('myip-status-pill', msg);
      }
    });
  }

  function init() {
    var root = $('myip-root');
    if (!root) return;

    var params = new URLSearchParams(window.location.search || '');
    var format = (params.get('format') || '').toLowerCase();
    var queryIp = (params.get('ip') || '').trim();
    var mode = root.getAttribute('data-myip-mode') || 'dashboard';

    if (format === 'raw') {
      runSelfCheck('raw', queryIp);
      return;
    }

    if (mode === 'dashboard') {
      var refreshBtn = $('myip-refresh-btn');
      if (refreshBtn) refreshBtn.addEventListener('click', function () {
        var inp = $('myip-lookup-input');
        if (inp) inp.value = '';
        runSelfCheck('dashboard', '');
      });

      var copyBtn = $('myip-copy-ip-btn');
      if (copyBtn) copyBtn.addEventListener('click', function () {
        if (lastPayload && lastPayload.ip) copyText(lastPayload.ip, copyBtn);
      });

      var lookupForm = $('myip-lookup-form');
      var lookupInput = $('myip-lookup-input');
      if (lookupInput && queryIp) lookupInput.value = queryIp;
      if (lookupForm && lookupInput) {
        lookupForm.addEventListener('submit', function (e) {
          e.preventDefault();
          var val = lookupInput.value.trim();
          if (!val) {
            runSelfCheck('dashboard', '');
            return;
          }
          if (!isValidIp(val)) {
            setText('myip-status-pill', 'Invalid IPv4 / IPv6 address');
            return;
          }
          runSelfCheck('dashboard', val);
        });
      }

      probeWebRtc().then(function (webrtcText) { setText('myip-webrtc', webrtcText); });
      runSelfCheck('dashboard', isValidIp(queryIp) ? queryIp : '');
    } else {
      var apiRefreshBtn = $('myip-api-refresh-btn');
      if (apiRefreshBtn) apiRefreshBtn.addEventListener('click', function () { runSelfCheck('api', queryIp); });

      var apiCopyBtn = $('myip-api-copy-btn');
      if (apiCopyBtn) apiCopyBtn.addEventListener('click', function () {
        if (lastPayload) copyText(JSON.stringify(lastPayload, null, 2), apiCopyBtn);
      });

      var apiDlBtn = $('myip-api-download-btn');
      if (apiDlBtn) apiDlBtn.addEventListener('click', function () {
        if (!lastPayload) return;
        var blob = new Blob([JSON.stringify(lastPayload, null, 2)], { type: 'application/json' });
        var a = document.createElement('a');
        a.href = URL.createObjectURL(blob);
        a.download = 'myip-' + (lastPayload.ip || 'report').replace(/[^a-zA-Z0-9._-]/g, '_') + '.json';
        document.body.appendChild(a);
        a.click();
        a.remove();
      });

      runSelfCheck('api', queryIp);
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
