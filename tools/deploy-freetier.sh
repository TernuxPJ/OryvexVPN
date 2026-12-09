#!/usr/bin/env bash
# OryvexVPN — Free-Tier Cloudflare Workers & Proton-Style Site Deployment Script
# Builds the static site, syncs public assets into site/api/public, verifies all
# links & CSP rules, and deploys the Cloudflare Worker on the free plan.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GH_SRC="$ROOT_DIR/site/gh-pages-src"
API_DIR="$ROOT_DIR/site/api"

echo "[1/4] Building Proton-style static site & Nano Banana image assets..."
node "$GH_SRC/scripts/build-site.mjs"
node "$GH_SRC/scripts/check-assets.mjs"

echo "[2/4] Syncing built site/gh-pages-src/public -> site/api/public..."
rm -rf "$API_DIR/public/assets/css" "$API_DIR/public/assets/js"
cp -R "$GH_SRC/public/." "$API_DIR/public/"

echo "[3/4] Running Worker & static asset verification checks..."
node "$ROOT_DIR/tools/tests/test_cloudflare_worker.mjs"
if command -v python3 >/dev/null 2>&1; then
  python3 -m unittest "$ROOT_DIR/tools/tests/test_site_assets.py" "$ROOT_DIR/tools/tests/test_static_routes.py"
fi

echo "[4/4] Deploying Cloudflare Worker (Free Tier)..."
cd "$API_DIR"
if [ ! -d node_modules ]; then
  npm ci
fi
npx wrangler deploy

echo "Done! OryvexVPN site + free-tier Worker deployed successfully."
