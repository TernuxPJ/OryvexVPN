/**
 * Cloudflare Edge Cache (caches.default) + ETag / 304 Not Modified layer.
 *
 * Cuts Worker CPU and D1 row reads by 95%+ by serving public GET responses
 * directly from the local Cloudflare PoP cache and honoring conditional GETs.
 */

export interface EdgeCacheOptions {
  /** Browser max-age in seconds (default 300). */
  maxAge?: number;
  /** Cloudflare Edge s-maxage in seconds (default 600). */
  sMaxAge?: number;
  /** stale-while-revalidate window in seconds (default 3600). */
  swr?: number;
  /** Allowed query parameters that affect the response (all others are stripped from the cache key). */
  varyQuery?: string[];
}

const PUBLIC_PURGE_PATHS: readonly string[] = [
  '/',
  '/api/boot',
  '/api/bootstrap',
  '/api/app-sync',
  '/api/release',
  '/api/health',
  '/api/status',
  '/api/towix/exits',
  '/api/tor/exits',
  '/api/bypasslist',
  '/api/maintenance',
  '/api/notices',
  '/api/changelogs',
  '/api/changelog.xml',
  '/api/site-config',
  '/notice/info.txt',
  '/notice/success.txt',
  '/notice/warn.txt',
  '/notice/error.txt',
  '/maintenance/maintenance.txt',
  '/changelogs/changelog.txt',
  '/bypasslist/Auto/bypass.txt',
  '/bypasslist/WireGuard/bypass.txt',
  '/bypasslist/MASQUE/bypass.txt',
  '/bypasslist/MASQUE2/bypass.txt',
  '/bypasslist/Gool/bypass.txt',
  '/bypasslist/Bypass/bypass.txt',
  '/bypasslist/Fox/bypass.txt',
  '/bypasslist/Towix/bypass.txt',
  '/bypasslist/Xray/bypass.txt',
  '/api/relay/fox-worker.js',
  '/api/relay/towix-worker.js',
  '/fox-relay-worker.js',
  '/towix-relay-worker.js',
];

const BOOT_PAGES: readonly string[] = [
  'home',
  'downloads',
  'protocols',
  'locations',
  'bypass',
  'changelog',
  'status',
  'privacy',
];

function fnv1aHex(bytes: Uint8Array): string {
  let h = 2166136261;
  for (let i = 0; i < bytes.length; i++) {
    h ^= bytes[i];
    h = Math.imul(h, 16777619);
  }
  return (h >>> 0).toString(16).padStart(8, '0');
}

function makeWeakEtag(bytes: Uint8Array): string {
  return `W/"${fnv1aHex(bytes)}-${bytes.byteLength}"`;
}

function buildCacheKey(request: Request, varyQuery?: string[]): Request {
  const u = new URL(request.url);
  const clean = new URL(u.origin + u.pathname);
  if (varyQuery && varyQuery.length > 0) {
    for (const key of varyQuery) {
      const val = u.searchParams.get(key);
      if (val !== null && val !== '') {
        clean.searchParams.set(key, val);
      }
    }
  }
  return new Request(clean.toString(), { method: 'GET' });
}

function getDefaultCache(): Cache | null {
  try {
    const c = (caches as unknown as { default?: Cache }).default;
    return c || null;
  } catch {
    return null;
  }
}

function etagMatches(ifNoneMatch: string | null, etag: string | null): boolean {
  if (!ifNoneMatch || !etag) return false;
  const normTarget = etag.replace(/^W\//, '').trim();
  return ifNoneMatch
    .split(',')
    .map((part) => part.trim())
    .some((part) => part === '*' || part === etag || part.replace(/^W\//, '') === normTarget);
}

/**
 * Serve a public GET/HEAD response through Cloudflare's PoP Edge Cache (`caches.default`)
 * with automatic weak ETag generation and `304 Not Modified` support.
 */
export async function withEdgeCache(
  request: Request,
  ctx: { waitUntil(p: Promise<unknown>): void } | undefined,
  opts: EdgeCacheOptions,
  producer: () => Promise<Response>,
): Promise<Response> {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return producer();
  }
  const reqUrl = new URL(request.url);
  // Only explicit query-param cache-busting bypasses Edge Cache; browser reload
  // headers (Cache-Control: no-cache) still benefit from Edge Cache to protect D1 & GitHub quotas.
  if (
    reqUrl.searchParams.has('_t') ||
    reqUrl.searchParams.has('nocache')
  ) {
    const fresh = await producer();
    const h = new Headers(fresh.headers);
    h.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    h.set('Pragma', 'no-cache');
    h.set('Expires', '0');
    h.set('X-Edge-Cache', 'BYPASS');
    return new Response(fresh.body, { status: fresh.status, headers: h });
  }

  const maxAge = opts.maxAge ?? 300;
  const sMaxAge = opts.sMaxAge ?? 600;
  const swr = opts.swr ?? 3600;
  const cache = getDefaultCache();
  const cacheKey = buildCacheKey(request, opts.varyQuery);
  const inm = request.headers.get('If-None-Match');

  if (cache) {
    try {
      const cached = await cache.match(cacheKey);
      if (cached) {
        const cachedEtag = cached.headers.get('ETag');
        if (etagMatches(inm, cachedEtag)) {
          return new Response(null, {
            status: 304,
            headers: {
              ETag: cachedEtag || '',
              'Cache-Control': cached.headers.get('Cache-Control') || `public, max-age=${maxAge}, s-maxage=${sMaxAge}, stale-while-revalidate=${swr}`,
              'Access-Control-Allow-Origin': cached.headers.get('Access-Control-Allow-Origin') || '*',
              'X-Edge-Cache': 'HIT-304',
            },
          });
        }
        const h = new Headers(cached.headers);
        h.set('X-Edge-Cache', 'HIT');
        return new Response(request.method === 'HEAD' ? null : cached.body, {
          status: cached.status,
          headers: h,
        });
      }
    } catch {
      // Cache API unavailable in local dev; fall through to producer.
    }
  }

  const fresh = await producer();
  if (fresh.status !== 200) {
    return fresh;
  }

  const buf = new Uint8Array(await fresh.arrayBuffer());
  const etag = fresh.headers.get('ETag') || makeWeakEtag(buf);
  const cc = `public, max-age=${maxAge}, s-maxage=${sMaxAge}, stale-while-revalidate=${swr}`;

  const headers = new Headers(fresh.headers);
  headers.set('Cache-Control', cc);
  headers.set('ETag', etag);
  headers.set('Content-Length', String(buf.byteLength));
  headers.set('X-Edge-Cache', 'MISS');

  const toCache = new Response(buf, { status: 200, headers });

  if (cache) {
    const putPromise = cache.put(cacheKey, toCache.clone()).catch(() => {});
    if (ctx && typeof ctx.waitUntil === 'function') {
      ctx.waitUntil(putPromise);
    } else {
      await putPromise;
    }
  }

  if (etagMatches(inm, etag)) {
    return new Response(null, {
      status: 304,
      headers: {
        ETag: etag,
        'Cache-Control': cc,
        'Access-Control-Allow-Origin': headers.get('Access-Control-Allow-Origin') || '*',
        'X-Edge-Cache': 'MISS-304',
      },
    });
  }

  return new Response(request.method === 'HEAD' ? null : buf, {
    status: 200,
    headers,
  });
}

/**
 * Purge all public Edge cache entries in this PoP immediately after an Admin write.
 */
export async function purgePublicEdgeCache(origin: string): Promise<number> {
  const cache = getDefaultCache();
  if (!cache) return 0;
  const urls: string[] = [];
  const base = origin.replace(/\/+$/, '');
  for (const p of PUBLIC_PURGE_PATHS) {
    urls.push(`${base}${p}`);
  }
  for (const page of BOOT_PAGES) {
    urls.push(`${base}/api/boot?page=${page}`);
    urls.push(`${base}/api/bootstrap?page=${page}`);
  }
  const results = await Promise.allSettled(
    urls.map((u) => cache.delete(new Request(u, { method: 'GET' }))),
  );
  let purged = 0;
  for (const r of results) {
    if (r.status === 'fulfilled' && r.value) purged++;
  }
  return purged;
}
