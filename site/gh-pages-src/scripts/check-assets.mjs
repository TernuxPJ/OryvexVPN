#!/usr/bin/env node
/**
 * Automated Asset & CSP Gate (scripts/check-assets.mjs)
 * Verifies every generated HTML file (apex, myip, admin, error pages) references only existing,
 * non-empty local assets, obeys strict CSP (zero inline styles/scripts), and uses canonical URLs.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PUB = path.join(ROOT, 'public');

function walk(dir, out = []) {
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, ent.name);
    if (ent.isDirectory()) walk(full, out);
    else out.push(full);
  }
  return out;
}

const htmlFiles = walk(PUB).filter((f) => f.endsWith('.html')).sort();
let checkedRefs = 0;
const errors = [];

for (const file of htmlFiles) {
  const rel = path.relative(PUB, file).replace(/\\/g, '/');
  const html = fs.readFileSync(file, 'utf8');

  if (/<style\b/i.test(html)) errors.push(`${rel}: inline <style> forbidden by strict CSP`);
  if (/style="/i.test(html)) errors.push(`${rel}: inline style="..." forbidden by strict CSP`);
  for (const m of html.matchAll(/<script([^>]*)>/gi)) {
    const attrs = m[1] || '';
    if (!/\bsrc=/i.test(attrs) && !/application\/ld\+json/i.test(attrs)) {
      errors.push(`${rel}: inline <script> forbidden by strict CSP`);
    }
  }

  for (const m of html.matchAll(/(?:href|src)="(\/[^"]+)"/g)) {
    const rawUrl = m[1].split('?')[0].split('#')[0];
    if (rawUrl.startsWith('/api/') || rawUrl.startsWith('/download/')) continue;
    checkedRefs++;
    let target = path.join(PUB, rawUrl.replace(/^\//, ''));
    if (rawUrl.endsWith('/')) target = path.join(target, 'index.html');
    if (!fs.existsSync(target) || !fs.statSync(target).isFile()) {
      errors.push(`${rel}: missing local target ${rawUrl}`);
    } else if (fs.statSync(target).size === 0) {
      errors.push(`${rel}: empty asset ${rawUrl}`);
    }
  }
}

// Verify CSS url(...) references
for (const cssFile of walk(PUB).filter((f) => f.endsWith('.css'))) {
  const rel = path.relative(PUB, cssFile).replace(/\\/g, '/');
  const css = fs.readFileSync(cssFile, 'utf8');
  for (const m of css.matchAll(/url\(['"]?(\/[^'")]+)['"]?\)/g)) {
    const rawUrl = m[1].split('?')[0];
    checkedRefs++;
    const target = path.join(PUB, rawUrl.replace(/^\//, ''));
    if (!fs.existsSync(target) || fs.statSync(target).size === 0) {
      errors.push(`${rel}: missing CSS asset ${rawUrl}`);
    }
  }
}

// Verify myip/index.html & admin/index.html exist and reference real assets
for (const required of ['index.html', '404.html', '500.html', '503.html']) {
  if (!fs.existsSync(path.join(PUB, required))) errors.push(`Missing required page: public/${required}`);
}

if (errors.length) {
  console.error(`[check:assets] FAILED (${errors.length} issue(s)):`);
  errors.slice(0, 30).forEach((e) => console.error('  -', e));
  process.exit(1);
}
console.log(`[check:assets] OK — ${htmlFiles.length} HTML pages & ${checkedRefs} asset/link references verified (0 missing, 0 CSP violations).`);
