// ============================================================================
// ORYVEX MYIP WORKER — Minimal Edge IP & GeoIP Service (oryvex.top/myip ONLY)
// Zero D1, zero Admin Console, zero Cron. All site/app data is served statically
// from GitHub Pages & the TernuxPJ/OryvexVirtualVP mirror.
// ============================================================================

import type { Env } from './types';
import { handleMyIpRequest } from './myip';

function applySecurityHeaders(res: Response): Response {
  const h = new Headers(res.headers);
  if (!h.has('X-Content-Type-Options')) h.set('X-Content-Type-Options', 'nosniff');
  if (!h.has('Referrer-Policy')) h.set('Referrer-Policy', 'strict-origin-when-cross-origin');
  if (!h.has('Strict-Transport-Security')) {
    h.set('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
  }
  return new Response(res.body, {
    status: res.status,
    statusText: res.statusText,
    headers: h,
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      const url = new URL(request.url);
      const path = url.pathname;

      if (request.method === 'OPTIONS') {
        return new Response(null, {
          status: 204,
          headers: {
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
            'Access-Control-Allow-Headers': 'Content-Type',
            'Access-Control-Max-Age': '86400',
          },
        });
      }

      if (
        env.ASSETS &&
        (request.method === 'GET' || request.method === 'HEAD') &&
        (path.startsWith('/assets/') ||
          path === '/favicon.ico' ||
          path === '/site.webmanifest' ||
          path === '/robots.txt' ||
          path === '/theme-init.js' ||
          path === '/style.css')
      ) {
        const assetRes = await env.ASSETS.fetch(request);
        if (assetRes.status !== 404) {
          const h = new Headers(assetRes.headers);
          if (path.startsWith('/assets/fonts/')) h.set('Access-Control-Allow-Origin', '*');
          return applySecurityHeaders(
            new Response(assetRes.body, {
              status: assetRes.status,
              statusText: assetRes.statusText,
              headers: h,
            }),
          );
        }
      }

      return applySecurityHeaders(await handleMyIpRequest(request, env));
    } catch (err) {
      console.error('[myip-worker:unhandled]', err);
      return new Response(JSON.stringify({ ok: false, error: 'Internal Server Error' }), {
        status: 500,
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Access-Control-Allow-Origin': '*',
        },
      });
    }
  },
};
