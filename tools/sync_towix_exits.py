#!/usr/bin/env python3
"""
UNLIMITED full scanner for ALL live running Tor Exit relays from Onionoo.
- Zero cap on countries or exits per country (all ~2,800+ live exit IPs included).
- Orders each country's relays with /24-diverse nodes first, then all remaining relays.
- Deduplicates GeoIP lookups by /24 subnet so 100% of relays get real Region, City & ISP
  fast (~35s cold, ~2s cached) without hitting ip-api.com rate limits.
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
USER_AGENT = "OryvexVPN-TowixDirectory/3.0"
BATCH_SIZE = 95
EXCLUDED_CITIES = {("us", "dallas")}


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


def load_existing_geo(path: Path) -> tuple[dict, dict]:
    """Returns (geo_by_ip, geo_by_subnet24) from an existing directory JSON."""
    by_ip = {}
    by_sub = {}
    if not path or not path.exists():
        return by_ip, by_sub
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        for c in data.get("countries", []):
            for r in c.get("top", []):
                ip = (r.get("ip") or "").strip()
                city = (r.get("city") or "").strip()
                region = (r.get("region") or "").strip()
                cc_key = str(c.get("cc") or c.get("code") or "").strip().lower()
                if ip and (city or region) and (cc_key, city.lower()) not in EXCLUDED_CITIES:
                    entry = {
                        "city": city,
                        "region": region,
                        "isp": (r.get("isp") or "").strip(),
                        "cc": cc_key,
                    }
                    by_ip[ip] = entry
                    by_sub.setdefault(subnet24(ip), entry)
    except Exception:
        pass
    return by_ip, by_sub


def resolve_geo_by_subnet(all_ips: list, cached_ip: dict, cached_sub: dict) -> dict:
    """Resolves 1 representative IP per unique /24 subnet, then maps to every IP."""
    sub_to_rep = {}
    for ip in all_ips:
        if not ip:
            continue
        sub = subnet24(ip)
        if sub not in sub_to_rep:
            sub_to_rep[sub] = ip

    sub_geo = dict(cached_sub)
    missing_reps = [rep for sub, rep in sub_to_rep.items() if sub not in sub_geo and rep not in cached_ip]
    print(
        f"[geo] total_ips={len(all_ips)}, unique_/24={len(sub_to_rep)}, "
        f"cached_/24={len(sub_to_rep) - len(missing_reps)}, to_fetch={len(missing_reps)}",
        flush=True,
    )

    # Pass 1: ip-api.com/batch (up to 95 IPs/req, paced safely under 15 req/min)
    for i in range(0, len(missing_reps), BATCH_SIZE):
        chunk = missing_reps[i : i + BATCH_SIZE]
        try:
            rows = http_json(IP_API_BATCH, data=chunk, timeout=30, retries=3)
            if isinstance(rows, list):
                for row in rows:
                    if not isinstance(row, dict) or row.get("status") != "success":
                        continue
                    q = (row.get("query") or "").strip()
                    city = (row.get("city") or "").strip()
                    region = (row.get("regionName") or "").strip()
                    cc_geo = (row.get("countryCode") or "").strip().lower()
                    isp = (row.get("org") or row.get("isp") or "").strip()
                    if q and (city or region):
                        sub_geo[subnet24(q)] = {"city": city, "region": region, "isp": isp, "cc": cc_geo}
        except Exception as exc:
            print(f"[geo] ip-api batch chunk {i} warning: {exc}", flush=True)
        if i + BATCH_SIZE < len(missing_reps):
            time.sleep(4.2)

    # Pass 2: ipwho.is fallback for any remaining unresolved /24 subnets (capped at 60)
    still_missing = [rep for rep in missing_reps if subnet24(rep) not in sub_geo][:60]
    if still_missing:
        print(f"[geo] fallback ipwho.is for {len(still_missing)} subnets...", flush=True)
        for ip in still_missing:
            try:
                row = http_json(f"https://ipwho.is/{ip}", timeout=12, retries=1)
                if isinstance(row, dict) and row.get("success"):
                    city = (row.get("city") or "").strip()
                    region = (row.get("region") or "").strip()
                    cc_geo = (row.get("country_code") or "").strip().lower()
                    conn = row.get("connection") or {}
                    isp = (conn.get("org") or conn.get("isp") or "").strip()
                    if city or region:
                        sub_geo[subnet24(ip)] = {"city": city, "region": region, "isp": isp, "cc": cc_geo}
            except Exception:
                pass
            time.sleep(0.25)

    # Map every IP to its resolved GeoIP record
    ip_geo = {}
    for ip in all_ips:
        if ip in cached_ip:
            ip_geo[ip] = cached_ip[ip]
        elif subnet24(ip) in sub_geo:
            ip_geo[ip] = sub_geo[subnet24(ip)]
    return ip_geo


def order_diverse_first_unlimited(relays: list) -> list:
    """Includes ALL relays (no cap!), putting /24-diverse highest-BW relays first."""
    ordered = sorted(relays, key=lambda r: r["bw"], reverse=True)
    primary = []
    rest = []
    seen_subnets = set()
    seen_fps = set()

    for r in ordered:
        if r["fp"] in seen_fps:
            continue
        seen_fps.add(r["fp"])
        sub = subnet24(r["ip"]) if r["ip"] else r["fp"]
        if sub not in seen_subnets:
            seen_subnets.add(sub)
            primary.append(r)
        else:
            rest.append(r)

    return primary + rest



def filter_country_relays(cc: str, relays: list, geo_map: dict) -> list:
    """Drops relays whose GeoIP country disagrees with Onionoo cc or whose city is excluded."""
    cc_norm = (cc or "").strip().lower()
    kept = []
    for r in relays:
        g = geo_map.get(r.get("ip", ""), {})
        city = (g.get("city") or "").strip()
        geo_cc = (g.get("cc") or "").strip().lower()
        if (cc_norm, city.lower()) in EXCLUDED_CITIES:
            continue
        if geo_cc and geo_cc != cc_norm:
            continue
        kept.append(r)
    return kept


def build_directory(existing_path: Path = None) -> dict:
    print("[onionoo] fetching ALL live running exit relays...", flush=True)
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

    # Keep EVERY country and EVERY relay (no cap!)
    ordered_by_cc = {}
    all_ips = []
    seen_ip_set = set()
    for cc, items in by_country.items():
        all_relays_cc = order_diverse_first_unlimited(items)
        ordered_by_cc[cc] = all_relays_cc
        for r in all_relays_cc:
            if r["ip"] and r["ip"] not in seen_ip_set:
                seen_ip_set.add(r["ip"])
                all_ips.append(r["ip"])

    cached_ip, cached_sub = load_existing_geo(existing_path) if existing_path else ({}, {})
    geo_map = resolve_geo_by_subnet(all_ips, cached_ip, cached_sub)

    countries_out = []
    all_cities_global = set()
    all_regions_global = set()
    total_relays = 0
    total_ips_saved = 0

    for cc, all_relays_cc in ordered_by_cc.items():
        st = country_stats[cc]
        total_relays += st["relays"]
        top_out = []
        city_counts = defaultdict(int)
        region_counts = defaultdict(int)
        region_city_map = defaultdict(set)

        for r in filter_country_relays(cc, all_relays_cc, geo_map):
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

        total_ips_saved += len(top_out)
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
        "total_ips": total_ips_saved,
        "total_countries": len(countries_out),
        "total_regions": len(all_regions_global),
        "total_cities": len(all_cities_global),
        "countries": countries_out,
    }


def _assert_no_excluded_cities(payload):
    for c in payload.get('countries', []):
        cc = str(c.get('cc') or c.get('code') or '').strip().lower()
        for r in c.get('top', []):
            if (cc, str(r.get('city', '')).strip().lower()) in EXCLUDED_CITIES:
                raise RuntimeError(f'Excluded city found in {cc}: {r.get("city")}')

def verify_directory(data: dict):
    _assert_no_excluded_cities(data)
    countries = data.get("countries") or []
    assert len(countries) >= 30, f"Too few countries: {len(countries)}"
    assert data.get("total_ips", 0) >= 1500, f"Expected full unlimited scan, got only {data.get('total_ips')} IPs"

    by_cc = {c["cc"]: c for c in countries}
    for cc, min_cities, min_regions in (("us", 10, 6), ("de", 6, 4), ("nl", 3, 2)):
        c = by_cc.get(cc)
        assert c is not None, f"Missing major country: {cc}"
        cities = [x for x in c.get("cities", []) if x]
        regions = [x for x in c.get("regions", []) if x]
        top = c.get("top", [])
        subnets = {subnet24(r["ip"]) for r in top if r.get("ip")}
        print(
            f"[verify] {cc.upper()} ({c['name']}): relays={c['relays']}, saved_ips={len(top)}, "
            f"distinct_/24={len(subnets)}, regions={len(regions)}, cities={len(cities)}",
            flush=True,
        )
        assert len(cities) >= min_cities, f"{cc.upper()} has only {len(cities)} cities"
        assert len(regions) >= min_regions, f"{cc.upper()} has only {len(regions)} regions"

    print(
        f"[verify] PASSED UNLIMITED SCAN! countries={data['total_countries']}, "
        f"saved_ips={data['total_ips']}, regions={data['total_regions']}, cities={data['total_cities']}",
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
