(function (global) {
  'use strict';
  const esc = (s) => String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const ICONS = {
    success: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
    warn: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    danger: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><line x1="15" y1="9" x2="9" y2="15"/><line x1="9" y1="9" x2="15" y2="15"/></svg>',
    info: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
    close: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
  };
  function fire(opts) {
    return new Promise((resolve) => {
      document.querySelectorAll('.ox-swal-backdrop').forEach((el) => el.remove());
      const type = (opts && opts.type) || 'info';
      const backdrop = document.createElement('div');
      backdrop.className = 'ox-swal-backdrop';
      backdrop.innerHTML =
        '<div class="ox-swal-box" role="alertdialog" aria-modal="true">' +
          '<div class="ox-swal-bar ' + esc(type) + '"></div>' +
          '<div class="ox-swal-body">' +
            '<div class="ox-swal-ring ' + esc(type) + '">' + (ICONS[type] || ICONS.info) + '</div>' +
            '<div class="ox-swal-content">' +
              '<h3 class="ox-swal-title">' + esc(opts.title || '') + '</h3>' +
              (opts.text ? '<p class="ox-swal-text">' + esc(opts.text) + '</p>' : '') +
            '</div>' +
            '<button type="button" class="ox-swal-x" data-swal="cancel" aria-label="Close">' + ICONS.close + '</button>' +
          '</div>' +
          '<div class="ox-swal-actions">' +
            (opts.showCancel ? '<button type="button" class="inline-flex items-center justify-center h-10 px-4 rounded-xl border border-line bg-surface text-sm font-semibold text-main hover:border-accent transition" data-swal="cancel">' + esc(opts.cancelText || 'Cancel') + '</button>' : '') +
            '<button type="button" class="inline-flex items-center justify-center h-10 px-5 rounded-xl text-sm font-semibold text-white transition ' + (type === 'danger' ? 'bg-red' : 'bg-accent hover:bg-accent-hover') + '" data-swal="confirm">' + esc(opts.confirmText || 'OK') + '</button>' +
          '</div>' +
        '</div>';
      let closed = false;
      const close = (ok) => {
        if (closed) return;
        closed = true;
        window.removeEventListener('keydown', onKey);
        backdrop.classList.add('leaving');
        setTimeout(() => { backdrop.remove(); resolve(ok); }, 165);
      };
      const onKey = (e) => { if (e.key === 'Escape') close(false); else if (e.key === 'Enter') close(true); };
      backdrop.addEventListener('click', (e) => {
        if (e.target === backdrop) { close(false); return; }
        const btn = e.target && e.target.closest ? e.target.closest('[data-swal]') : null;
        if (btn) close(btn.getAttribute('data-swal') === 'confirm');
      });
      window.addEventListener('keydown', onKey);
      document.body.appendChild(backdrop);
      const confirmBtn = backdrop.querySelector('[data-swal="confirm"]');
      if (confirmBtn) confirmBtn.focus();
    });
  }
  let toastTimer = null;
  function toast(title, type) {
    const t = type || 'success';
    let stack = document.getElementById('ox-toast-stack');
    if (!stack) {
      stack = document.createElement('div');
      stack.id = 'ox-toast-stack';
      stack.className = 'ox-toast-stack';
      document.body.appendChild(stack);
    }
    stack.innerHTML = '';
    if (toastTimer) { clearTimeout(toastTimer); toastTimer = null; }
    const item = document.createElement('div');
    item.className = 'ox-toast-item ' + t;
    item.innerHTML =
      '<span class="ox-toast-ic">' + (ICONS[t] || ICONS.success).replace(/20/g, '15') + '</span>' +
      '<span class="flex-1">' + esc(title) + '</span>' +
      '<button type="button" class="ox-swal-x" aria-label="Dismiss">' + ICONS.close + '</button>' +
      '<span class="ox-toast-prog"></span>';
    const dismiss = () => {
      if (toastTimer) { clearTimeout(toastTimer); toastTimer = null; }
      item.classList.add('leaving');
      setTimeout(() => item.remove(), 185);
    };
    const xBtn = item.querySelector('.ox-swal-x');
    if (xBtn) xBtn.addEventListener('click', dismiss);
    stack.appendChild(item);
    toastTimer = setTimeout(dismiss, 2400);
  }
  global.OxAlert = { fire, confirm: (o) => fire(Object.assign({ showCancel: true }, o)), toast };
})(window);
