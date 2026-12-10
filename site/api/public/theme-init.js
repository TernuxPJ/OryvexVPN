(function(){
  try {
    var t = localStorage.getItem('oryvex-site-theme-v2');
    if (t === 'light') {
      document.documentElement.classList.add('light');
      document.documentElement.setAttribute('data-theme', 'light');
    } else {
      document.documentElement.classList.add('dark');
      document.documentElement.setAttribute('data-theme', 'dark');
    }
  } catch (e) {}

  // Self-heal 1: unregister any legacy Service Workers & wipe stale Cache Storage once
  try {
    if ('serviceWorker' in navigator && navigator.serviceWorker.getRegistrations) {
      navigator.serviceWorker.getRegistrations().then(function(regs) {
        if (!regs || !regs.length) return;
        Promise.all(regs.map(function(r) { return r.unregister(); })).then(function() {
          if (window.caches && caches.keys) {
            return caches.keys().then(function(keys) {
              return Promise.all(keys.map(function(k) { return caches.delete(k); }));
            });
          }
        }).finally(function() {
          try {
            if (!sessionStorage.getItem('ox-sw-healed')) {
              sessionStorage.setItem('ox-sw-healed', '1');
              location.reload();
            }
          } catch (e) {}
        });
      }).catch(function() {});
    }
  } catch (e) {}

  // Self-heal 2: if browser served a stale 404/cached CSS, inject fresh /assets/css/site.css automatically
  function healCss() {
    try {
      var bg = getComputedStyle(document.documentElement).getPropertyValue('--bg').trim();
      if (bg) return;
      if (document.getElementById('ox-css-heal')) return;
      var l = document.createElement('link');
      l.id = 'ox-css-heal';
      l.rel = 'stylesheet';
      l.href = '/assets/css/site.css?_heal=' + Date.now();
      document.head.appendChild(l);
    } catch (e) {}
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', healCss, { once: true });
  } else {
    healCss();
  }
  window.addEventListener('load', healCss, { once: true });
})();
