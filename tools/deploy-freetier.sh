#!/usr/bin/env bash
# OryvexVPN Static Site Build & Verification Helper (100% GitHub Pages, Zero Worker)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SITE_DIR="$ROOT_DIR/site/gh-pages-src"

echo "[1/2] Building static site (site/gh-pages-src)..."
(cd "$SITE_DIR" && npm run build)

echo "[2/2] Verifying assets, JS syntax & CSP..."
(cd "$SITE_DIR" && npm run check:assets)
node --check "$SITE_DIR/site-src/js/site.js"
node --check "$SITE_DIR/site-src/js/myip-page.js"

echo "[OK] Static site verified cleanly! Push main to deploy oryvex.top via GitHub Pages."
