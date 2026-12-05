#!/usr/bin/env python3
"""
Deep-scans live Tor Exit relays from Onionoo, enforces strict /24 subnet diversity
per country (up to 50 diverse /24 nodes per country), resolves real Region, City,
and ISP via ip-api.com/batch (+ ipwho.is fallback), and outputs a TorExitDirectory
JSON with full `regions`, `cities`, and `region_cities` hierarchies.
"""

import argparse
import json
import time
import urllib.request
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

ONIONOO_URL = "https://onionoo.torproject.org/details?type=relay&running=true&flag=Exit"
IP_API_BATCH = "http://ip-api.com/batch?fields=status,query,country,countryCode,regionName,city,isp,org,as"
USER_AGENT = "OryvexVPN-TowixDirectory/2.1"

MAX_EXITS_PER_COUNTRY = 50
BATCH_SIZE = 95


def http_json(url: str, data=None, timeout: int = 45, retries: int = 3):
    headers = {"User-Agent": USER_AGENT, "Accept": "application/json"}
    body = None
    if data is not None:
        body = json.dumps(data).encode("utf-8")
        headers["Content-Type"] = "application/json"
    last_err = None
    for attempt in range(1, retries + 1):
        try:
            req = urllib.request.Request(url, data=body, headers=headers)
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as exc:
            last_err = exc
            if attempt < retries:
                time.sleep(2.0 * attempt)
    raise RuntimeError(f"HTTP request failed for {url}: {last_err}")


def extract_ipv4(relay: dict) -> str:
    for key in ("exit_addresses", "or_addresses"):
        vals = relay.get(key) or []
        for item in vals:
            s = str(item).strip()
            if s.startswith("["):
                continue
            ip = s.split(":")[0].strip()
            parts = ip.split(".")
            if len(parts) == 4 and all(p.isdigit() and 0 <= int(p) <= 255 for p in parts):
                return ip
    return ""


def subnet24(ip: str) -> str:
    parts = ip.split(".")
    return ".".join(parts[:3]) if len(parts) == 4 else ip


def load_existing_geo(path: Path) -> dict:
    geo = {}
    if not path or not path.exists():
        return geo
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        for c in data.get("countries", []):
            for r in c.get("top", []):
                ip = (r.get("ip") or "").strip()
                city = (r.get("city") or "").strip()
                region = (r.get("region") or "").strip()
                if ip and (city or region):
                    geo[ip] = {
                        "city": city,
                        "region": region,
                        "isp": (r.get("isp") or "").strip(),
                    }
    except Exception:
        pass
    return geo


def resolve_geo_batch(ips: list, cached_geo: dict) -> dict:
    result = dict(cached_geo)
    missing = [ip for ip in ips if ip and ip not in result]
    print(f"[geo] total unique IPs={len(ips)}, cached={len(ips) - len(missing)}, to_fetch={len(missing)}", flush=True)

    # Pass 1: ip-api.com batch (up to 100/req, 15 req/min free limit)
    for i in range(0, len(missing), BATCH_SIZE):
        chunk = missing[i : i + BATCH_SIZE]
        try:
            rows = http_json(IP_API_BATCH, data=chunk, timeout=30, retries=3)
            if isinstance(rows, list):
                for row in rows:
                    if not isinstance(row, dict) or row.get("status") != "success":
                        continue
                    q = (row.get("query") or "").strip()
                    city = (row.get("city") or "").strip()
                    region = (row.get("regionName") or "").strip()
                    isp = (row.get("org") or row.get("isp") or "").strip()
                    if q and (city or region):
                        result[q] = {"city": city, "region": region, "isp": isp}
        except Exception as exc:
            print(f"[geo] ip-api batch chunk {i} warning: {exc}", flush=True)
        if i + BATCH_SIZE < len(missing):
            time.sleep(4.2)

    # Pass 2: ipwho.is fallback for any remaining unresolved IPs (capped at 50)
    still_missing = [ip for ip in missing if ip not in result][:50]
    if still_missing:
        print(f"[geo] fallback ipwho.is for {len(still_missing)} IPs...", flush=True)
        for ip in still_missing:
            try:
                row = http_json(f"https://ipwho.is/{ip}", timeout=12, retries=1)
                if isinstance(row, dict) and row.get("success"):
                    city = (row.get("city") or "").strip()
                    region = (row.get("region") or "").strip()
                    conn = row.get("connection") or {}
                    isp = (conn.get("org") or conn.get("isp") or "").strip()
                    if city or region:
                        result[ip] = {"city": city, "region": region, "isp": isp}
            except Exception:
                pass
            time.sleep(0.25)

    return result


def select_diverse_relays(relays: list, limit: int = MAX_EXITS_PER_COUNTRY) -> list:
    ordered = sorted(relays, key=lambda r: r["bw"], reverse=True)
    picked = []
    seen_subnets = set()
    seen_fps = set()

    # Pass 1: Strict /24 subnet diversity (1 relay per /24 subnet)
    for r in ordered:
        sub = subnet24(r["ip"]) if r["ip"] else r["fp"]
        if sub in seen_subnets or r["fp"] in seen_fps:
            continue
        seen_subnets.add(sub)
        seen_fps.add(r["fp"])
        picked.append(r)
        if len(picked) >= limit:
            return picked

    # Pass 2: Fill remaining slots only if country has fewer than `limit` distinct /24 subnets
    for r in ordered:
        if r["fp"] in seen_fps:
            continue
        seen_fps.add(r["fp"])
        picked.append(r)
        if len(picked) >= limit:
            break
    return picked


def build_directory(existing_path: Path = None) -> dict:
    print("[onionoo] fetching live running exit relays...", flush=True)
    payload = http_json(ONIONOO_URL, timeout=60, retries=3)
    relays = payload.get("relays") or []
    print(f"[onionoo] fetched {len(relays)} running exit relays", flush=True)

    by_country = defaultdict(list)
    country_names = {}
    country_stats = defaultdict(lambda: {"relays": 0, "bandwidth": 0, "probability": 0.0})

    for raw in relays:
        cc = (raw.get("country") or "").strip().lower()
        if len(cc) != 2 or not cc.isalpha():
            continue
        bw = int(raw.get("observed_bandwidth") or raw.get("advertised_bandwidth") or 0)
        prob = float(raw.get("exit_probability") or 0.0)
        nick = (raw.get("nickname") or "ExitRelay").strip()
        fp = (raw.get("fingerprint") or "").strip().upper()
        ip = extract_ipv4(raw)
        cname = (raw.get("country_name") or "").strip()
        if cname and cc not in country_names:
            country_names[cc] = cname

        st = country_stats[cc]
        st["relays"] += 1
        st["bandwidth"] += bw
        st["probability"] += prob

        if ip and fp:
            by_country[cc].append({
                "nick": nick,
                "fp": fp,
                "bw": bw,
                "ip": ip,
                "as_name": (raw.get("as_name") or "").strip(),
            })

    selected_by_cc = {}
    all_ips = []
    seen_ip_set = set()
    for cc, items in by_country.items():
        if country_stats[cc]["relays"] <= 1:
            continue
        diverse = select_diverse_relays(items, MAX_EXITS_PER_COUNTRY)
        selected_by_cc[cc] = diverse
        for r in diverse:
            if r["ip"] and r["ip"] not in seen_ip_set:
                seen_ip_set.add(r["ip"])
                all_ips.append(r["ip"])

    cached_geo = load_existing_geo(existing_path) if existing_path else {}
    geo_map = resolve_geo_batch(all_ips, cached_geo)

    countries_out = []
    all_cities_global = set()
    all_regions_global = set()
    total_relays = 0

    for cc, diverse in selected_by_cc.items():
        st = country_stats[cc]
        total_relays += st["relays"]
        top_out = []
        city_counts = defaultdict(int)
        region_counts = defaultdict(int)
        region_city_map = defaultdict(set)

        for r in diverse:
            g = geo_map.get(r["ip"], {})
            city = g.get("city", "")
            region = g.get("region", "")
            isp = g.get("isp", "") or r.get("as_name", "")
            if city:
                city_counts[city] += 1
                all_cities_global.add(f"{cc}:{city}")
            if region:
                region_counts[region] += 1
                all_regions_global.add(f"{cc}:{region}")
                if city:
                    region_city_map[region].add(city)
            top_out.append({
                "nick": r["nick"],
                "fp": r["fp"],
                "bw": r["bw"],
                "ip": r["ip"],
                "city": city,
                "region": region,
                "isp": isp,
            })

        cities_sorted = [
            city for city, _ in sorted(city_counts.items(), key=lambda kv: (-kv[1], kv[0]))
        ]
        regions_sorted = [
            reg for reg, _ in sorted(region_counts.items(), key=lambda kv: (-kv[1], kv[0]))
        ]
        region_cities_out = {
            reg: sorted(region_city_map[reg]) for reg in regions_sorted if region_city_map[reg]
        }

        countries_out.append({
            "cc": cc,
            "name": country_names.get(cc, cc.upper()),
            "relays": st["relays"],
            "bandwidth": st["bandwidth"],
            "probability": round(st["probability"], 6),
            "regions": regions_sorted,
            "cities": cities_sorted,
            "region_cities": region_cities_out,
            "top": top_out,
        })

    countries_out.sort(key=lambda c: (-c["bandwidth"], -c["relays"], c["cc"]))
    now = datetime.now(timezone.utc)
    return {
        "updated": int(now.timestamp()),
        "updated_iso": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source": "oryvex-directory",
        "total_relays": total_relays,
        "total_countries": len(countries_out),
        "total_regions": len(all_regions_global),
        "total_cities": len(all_cities_global),
        "countries": countries_out,
    }


def verify_directory(data: dict):
    countries = data.get("countries") or []
    assert len(countries) >= 20, f"Too few countries: {len(countries)}"

    by_cc = {c["cc"]: c for c in countries}
    for cc, min_cities, min_regions in (("us", 8, 5), ("de", 5, 3), ("nl", 3, 2)):
        c = by_cc.get(cc)
        assert c is not None, f"Missing major country: {cc}"
        cities = [x for x in c.get("cities", []) if x]
        regions = [x for x in c.get("regions", []) if x]
        top = c.get("top", [])
        subnets = {subnet24(r["ip"]) for r in top if r.get("ip")}
        print(
            f"[verify] {cc.upper()} ({c['name']}): relays={c['relays']}, top={len(top)}, "
            f"distinct_/24={len(subnets)}, regions={len(regions)} ({', '.join(regions[:8])}), "
            f"cities={len(cities)} ({', '.join(cities[:10])})",
            flush=True,
        )
        assert len(cities) >= min_cities, f"{cc.upper()} has only {len(cities)} cities, expected >= {min_cities}"
        assert len(regions) >= min_regions, f"{cc.upper()} has only {len(regions)} regions, expected >= {min_regions}"

    print(
        f"[verify] PASSED! countries={data['total_countries']}, relays={data['total_relays']}, "
        f"regions={data['total_regions']}, cities={data['total_cities']}",
        flush=True,
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, help="Output JSON path")
    parser.add_argument("--existing", default="", help="Optional existing JSON for GeoIP cache")
    parser.add_argument("--verify", action="store_true", help="Run strict verification checks")
    args = parser.parse_args()

    out_path = Path(args.out)
    existing_path = Path(args.existing) if args.existing else None
    directory = build_directory(existing_path=existing_path)

    if args.verify:
        verify_directory(directory)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(directory, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[done] wrote {out_path} ({out_path.stat().st_size:,} bytes)", flush=True)


if __name__ == "__main__":
    main()
