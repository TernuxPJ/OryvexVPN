import type { OxAlertOptions } from '../types';

const esc = (s: string): string =>
  String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

const ICONS: Record<string, string> = {
  success: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline class="ox-swal-draw" points="20 6 9 17 4 12"/></svg>',
  warn: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
  danger: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><line class="ox-swal-draw" x1="15" y1="9" x2="9" y2="15"/><line class="ox-swal-draw" x1="9" y1="9" x2="15" y2="15"/></svg>',
  info: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
};

export function fireAlert(opts: OxAlertOptions): Promise<boolean> {
  return new Promise((resolve) => {
    const type = opts.type || 'info';
    const backdrop = document.createElement('div');
    backdrop.className = 'ox-swal-backdrop';
    backdrop.innerHTML = `
      <div class="ox-swal-box" role="alertdialog" aria-modal="true">
        <div class="ox-swal-ring ${esc(type)}">${ICONS[type] || ICONS.info}</div>
        <h3 class="ox-swal-title">${esc(opts.title)}</h3>
        ${opts.text ? `<p class="ox-swal-text">${esc(opts.text)}</p>` : ''}
        <div class="ox-swal-actions">
          ${opts.showCancel ? `<button type="button" class="btn btn-sm" data-swal="cancel">${esc(opts.cancelText || 'Cancel')}</button>` : ''}
          <button type="button" class="btn btn-sm ${type === 'danger' ? 'btn-danger' : 'btn-primary'}" data-swal="confirm">${esc(opts.confirmText || 'OK')}</button>
        </div>
      </div>`;

    const close = (result: boolean): void => {
      backdrop.classList.add('leaving');
      window.removeEventListener('keydown', onKey);
      setTimeout(() => {
        backdrop.remove();
        resolve(result);
      }, 190);
    };

    const onKey = (ev: KeyboardEvent): void => {
      if (ev.key === 'Escape') close(false);
    };

    backdrop.addEventListener('click', (e: MouseEvent) => {
      const target = e.target as HTMLElement | null;
      if (target === backdrop) { close(false); return; }
      const btn = target?.closest('[data-swal]');
      if (!btn) return;
      close(btn.getAttribute('data-swal') === 'confirm');
    });

    window.addEventListener('keydown', onKey);
    document.body.appendChild(backdrop);
  });
}

export function toast(title: string, type: 'success' | 'danger' | 'info' = 'success'): void {
  let stack = document.getElementById('ox-toast-stack');
  if (!stack) {
    stack = document.createElement('div');
    stack.id = 'ox-toast-stack';
    stack.className = 'ox-toast-stack';
    document.body.appendChild(stack);
  }
  const item = document.createElement('div');
  item.className = `ox-toast-item ${type}`;
  const color = type === 'danger' ? 'var(--red)' : type === 'info' ? 'var(--link)' : 'var(--green)';
  item.innerHTML = `<span style="color:${color};display:inline-flex">${ICONS[type].replace(/28/g, '16')}</span><span>${esc(title)}</span>`;
  stack.appendChild(item);
  setTimeout(() => {
    item.classList.add('leaving');
    setTimeout(() => item.remove(), 220);
  }, 2400);
}
