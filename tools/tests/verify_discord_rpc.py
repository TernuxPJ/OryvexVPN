#!/usr/bin/env python3
"""Live CI verification for OryvexVPN Discord Rich Presence.

Verifies against Discord's real public REST API that:
  1. Application ID 1583062078174789664 is live and named OryvexVPN.
  2. Required Rich Presence Art Assets ('oryvex_logo' & 'status_disconnected') exist on Discord.
  3. Local country flag PNGs referenced by Discord RPC exist in site/gh-pages-src/public/assets/flags/.
"""
import json
import pathlib
import sys
import urllib.error
import urllib.request

APP_ID = "1583062078174789664"
REQUIRED_ASSETS = {"oryvex_logo", "status_disconnected"}
HEADERS = {
    "User-Agent": "Mozilla/5.0 (compatible; Google-Agent; +https://developers.google.com/crawling/docs/crawlers-fetchers/google-agent)",
    "Accept": "application/json",
}

def fetch_json(url: str):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=20) as resp:
        assert resp.status == 200, f"HTTP {resp.status} for {url}"
        return json.loads(resp.read().decode("utf-8"))

def main() -> int:
    # 1. Verify live Discord Application metadata
    rpc_url = f"https://discord.com/api/v10/applications/{APP_ID}/rpc"
    try:
        rpc_info = fetch_json(rpc_url)
    except urllib.error.HTTPError as e:
        print(f"ERROR: Discord RPC metadata lookup failed for {APP_ID}: HTTP {e.code}")
        return 1
    name = rpc_info.get("name", "")
    assert rpc_info.get("id") == APP_ID, f"Unexpected Discord app id: {rpc_info}"
    assert "oryvex" in name.lower(), f"Unexpected Discord app name: {name!r}"
    print(f"[OK] Live Discord Application verified: id={APP_ID}, name={name!r}")

    # 2. Verify live Rich Presence Art Assets
    assets_url = f"https://discord.com/api/v10/oauth2/applications/{APP_ID}/assets"
    try:
        assets = fetch_json(assets_url)
    except urllib.error.HTTPError as e:
        print(f"ERROR: Discord Art Assets lookup failed for {APP_ID}: HTTP {e.code}")
        return 1
    found_names = {a.get("name") for a in assets if isinstance(a, dict)}
    missing = REQUIRED_ASSETS - found_names
    assert not missing, f"Missing Discord Art Assets on live portal: {sorted(missing)} (found: {sorted(found_names)})"
    print(f"[OK] Live Discord Art Assets verified: {sorted(REQUIRED_ASSETS)} (total={len(found_names)})")

    # 3. Verify flag PNGs exist for Discord small_image URLs
    repo_root = pathlib.Path(__file__).resolve().parents[2]
    flags_dir = repo_root / "site/gh-pages-src/public/assets/flags"
    flag_pngs = list(flags_dir.glob("*.png"))
    assert len(flag_pngs) >= 250, f"Expected >=250 flag PNGs, found {len(flag_pngs)}"
    for cc in ("us", "de", "nl", "gb", "fr"):
        p = flags_dir / f"{cc}.png"
        assert p.is_file() and p.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n", f"Invalid PNG flag: {p}"
    print(f"[OK] {len(flag_pngs)} PNG country flags verified for Discord small_image URLs")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
