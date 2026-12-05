#!/usr/bin/env python3
"""
OryvexVPN — Unlimited VPNGate Volunteer Relay Scanner & GeoIP City/Region Enricher
==================================================================================
Fetches the live VPNGate OpenVPN relay feed (https://www.vpngate.net/api/iphone/ with
mirror failover), decodes each server's OpenVPN config to extract protocol & port,
enriches every unique /24 IPv4 subnet with real city/region/ISP via ip-api.com/batch
(+ ipwho.is fallback), and writes:
  1. --out (mirror/vpngate-nodes.json): compact country/region/city/node directory for UI
  2. --ovpn-out (mirror/vpngate-ovpn.json): IP -> OpenVPN base64 config map for Worker relay
"""

import argparse
import base64
import csv
import io
import json
import re
import time
import urllib.request
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

FEED_URLS = [
    "https://www.vpngate.net/api/iphone/",
    "http://www.vpngate.net/api/iphone/",
]
MIRROR_LIST_URL = "https://raw.githubusercontent.com/kusrabyzarc/vpngate-daily-mirrors/main/mirrors.json"


def http_get_text(url: str, timeout: int = 25) -> str:
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "OryvexVPN-VPNGateSync/2.0", "Accept": "*/*"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", errors="replace")


def fetch_vpngate_csv() -> str:
    last_err = None
    urls = list(FEED_URLS)
    try:
        mtxt = http_get_text(MIRROR_LIST_URL, timeout=10)
        mdata = json.loads(mtxt)
        if isinstance(mdata, list):
            for item in mdata[:5]:
                u = item.get("url") if isinstance(item, dict) else (item if isinstance(item, str) else "")
                if u and u.startswith("http"):
                    urls.append(u.rstrip("/") + "/api/iphone/")
    except Exception:
        pass

    for u in urls:
        try:
            text = http_get_text(u, timeout=25)
            if "OpenVPN_ConfigData_Base64" in text:
                print(f"[vpngate] fetched feed from {u} ({len(text):,} bytes)", flush=True)
                return text
        except Exception as e:
            last_err = e
            print(f"[vpngate] feed {u} failed: {e}", flush=True)
    raise RuntimeError(f"All VPNGate feed sources failed: {last_err}")


def parse_ovpn_proto_port(b64_data: str) -> tuple[str, int]:
    try:
        raw = base64.b64decode(b64_data).decode("utf-8", errors="ignore")
    except Exception:
        return ("tcp", 443)
    proto = "tcp"
    port = 443
    m_proto = re.search(r"^\s*proto\s+(\S+)", raw, re.MULTILINE)
    if m_proto:
        p = m_proto.group(1).lower()
        proto = "udp" if "udp" in p else "tcp"
    m_rem = re.search(r"^\s*remote\s+\S+\s+(\d+)", raw, re.MULTILINE)
    if m_rem:
        port = int(m_rem.group(1))
    return (proto, port)


def subnet24(ip: str) -> str:
    parts = ip.split(".")
    return ".".join(parts[:3]) if len(parts) == 4 else ip


def enrich_geo_batch(ips: list[str], cache: dict[str, dict]) -> dict[str, dict]:
    todo_by_sub: dict[str, str] = {}
    for ip in ips:
        sub = subnet24(ip)
        if sub not in cache and sub not in todo_by_sub:
            todo_by_sub[sub] = ip

    unique_ips = list(todo_by_sub.values())
    print(f"[geo] enriching {len(unique_ips)} unique /24 subnets (cached: {len(cache)})", flush=True)

    # 1) ip-api.com batch (100 per call, free)
    for i in range(0, len(unique_ips), 100):
        chunk = unique_ips[i : i + 100]
        payload = json.dumps(
            [{"query": ip, "fields": "status,query,country,countryCode,regionName,city,lat,lon,isp"} for ip in chunk]
        ).encode("utf-8")
        try:
            req = urllib.request.Request(
                "http://ip-api.com/batch",
                data=payload,
                headers={"Content-Type": "application/json", "User-Agent": "OryvexVPN/2.0"},
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                rows = json.loads(resp.read().decode("utf-8"))
            for row in rows:
                if row.get("status") == "success":
                    q = row.get("query", "")
                    cache[subnet24(q)] = {
                        "city": (row.get("city") or "").strip(),
                        "region": (row.get("regionName") or "").strip(),
                        "lat": row.get("lat"),
                        "lon": row.get("lon"),
                        "isp": (row.get("isp") or "").strip(),
                    }
        except Exception as e:
            print(f"[geo] ip-api batch failed: {e}", flush=True)
        time.sleep(0.9)

    # 2) ipwho.is fallback for any remaining missing subnets (up to 40)
    missing = [ip for sub, ip in todo_by_sub.items() if sub not in cache][:40]
    for ip in missing:
        try:
            txt = http_get_text(f"https://ipwho.is/{ip}", timeout=8)
            d = json.loads(txt)
            if d.get("success"):
                cache[subnet24(ip)] = {
                    "city": (d.get("city") or "").strip(),
                    "region": (d.get("region") or "").strip(),
                    "lat": d.get("latitude"),
                    "lon": d.get("longitude"),
                    "isp": ((d.get("connection") or {}).get("isp") or "").strip(),
                }
        except Exception:
            pass
    return cache


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True, help="Output path for vpngate-nodes.json")
    ap.add_argument("--ovpn-out", required=True, help="Output path for vpngate-ovpn.json")
    ap.add_argument("--existing", default="", help="Optional existing nodes json to reuse geo cache")
    args = ap.parse_args()

    geo_cache: dict[str, dict] = {}
    if args.existing and Path(args.existing).exists():
        try:
            old = json.loads(Path(args.existing).read_text(encoding="utf-8"))
            for c in old.get("countries", []):
                for n in c.get("nodes", []):
                    ip = n.get("ip", "")
                    if ip and (n.get("city") or n.get("region")):
                        geo_cache[subnet24(ip)] = {
                            "city": n.get("city", ""),
                            "region": n.get("region", ""),
                            "lat": n.get("lat"),
                            "lon": n.get("lon"),
                            "isp": n.get("isp", ""),
                        }
        except Exception:
            pass

    csv_text = fetch_vpngate_csv()
    lines = [ln for ln in csv_text.splitlines() if ln.strip() and not ln.startswith("*")]
    if not lines:
        raise RuntimeError("Empty VPNGate CSV feed")
    if lines[0].startswith("#"):
        lines[0] = lines[0][1:]

    reader = csv.DictReader(io.StringIO("\n".join(lines)))
    raw_nodes = []
    seen_ips = set()
    for row in reader:
        ip = (row.get("IP") or "").strip()
        cc = (row.get("CountryShort") or "").strip().lower()
        b64 = (row.get("OpenVPN_ConfigData_Base64") or "").strip()
        if not ip or len(cc) != 2 or not b64 or ip in seen_ips:
            continue
        seen_ips.add(ip)
        proto, port = parse_ovpn_proto_port(b64)
        def to_int(v, d=0):
            try:
                return int(float(str(v).strip()))
            except Exception:
                return d
        raw_nodes.append({
            "hostname": (row.get("HostName") or "").strip(),
            "ip": ip,
            "cc": cc,
            "country": (row.get("CountryLong") or cc.upper()).strip(),
            "score": to_int(row.get("Score")),
            "ping": to_int(row.get("Ping"), 999),
            "speed_bps": to_int(row.get("Speed")),
            "sessions": to_int(row.get("NumVpnSessions")),
            "uptime": to_int(row.get("Uptime")),
            "operator": (row.get("Operator") or "").strip()[:80],
            "proto": proto,
            "port": port,
            "ovpn_b64": b64,
        })

    if not raw_nodes:
        raise RuntimeError("No valid VPNGate nodes parsed")

    enrich_geo_batch([n["ip"] for n in raw_nodes], geo_cache)

    by_cc: dict[str, list[dict]] = defaultdict(list)
    ovpn_map: dict[str, dict] = {}
    for n in raw_nodes:
        g = geo_cache.get(subnet24(n["ip"]), {})
        city = g.get("city", "")
        region = g.get("region", "")
        node_pub = {
            "hostname": n["hostname"],
            "ip": n["ip"],
            "proto": n["proto"],
            "port": n["port"],
            "ping": n["ping"],
            "speed_mbps": round(n["speed_bps"] / 1_000_000.0, 1),
            "sessions": n["sessions"],
            "score": n["score"],
            "city": city,
            "region": region,
            "isp": g.get("isp", ""),
            "operator": n["operator"],
        }
        if g.get("lat") is not None and g.get("lon") is not None:
            node_pub["lat"] = g["lat"]
            node_pub["lon"] = g["lon"]
        by_cc[n["cc"]].append(node_pub)
        ovpn_map[n["ip"]] = {
            "hostname": n["hostname"],
            "cc": n["cc"],
            "country": n["country"],
            "city": city,
            "region": region,
            "proto": n["proto"],
            "port": n["port"],
            "ovpn_b64": n["ovpn_b64"],
        }

    countries = []
    all_cities = set()
    all_regions = set()
    for cc, nodes in by_cc.items():
        nodes.sort(key=lambda x: (-x["score"], x["ping"]))
        cname = next((r["country"] for r in raw_nodes if r["cc"] == cc), cc.upper())
        cities = sorted({n["city"] for n in nodes if n["city"]})
        regions = sorted({n["region"] for n in nodes if n["region"]})
        all_cities.update(cities)
        all_regions.update(regions)
        countries.append({
            "code": cc,
            "name": cname,
            "count": len(nodes),
            "best_ping": min((n["ping"] for n in nodes if n["ping"] > 0), default=0),
            "max_mbps": max((n["speed_mbps"] for n in nodes), default=0.0),
            "cities": cities,
            "regions": regions,
            "nodes": nodes,
        })
    countries.sort(key=lambda c: (-c["count"], c["name"]))

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    summary = {
        "schema": "oryvex.vpngate.v1",
        "updated_at": now_iso,
        "total_nodes": len(raw_nodes),
        "total_countries": len(countries),
        "total_regions": len(all_regions),
        "total_cities": len(all_cities),
        "countries": countries,
    }
    ovpn_doc = {
        "schema": "oryvex.vpngate.ovpn.v1",
        "updated_at": now_iso,
        "total_nodes": len(ovpn_map),
        "nodes": ovpn_map,
    }

    out_p = Path(args.out)
    out_p.parent.mkdir(parents=True, exist_ok=True)
    out_p.write_text(json.dumps(summary, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    ovpn_p = Path(args.ovpn_out)
    ovpn_p.parent.mkdir(parents=True, exist_ok=True)
    ovpn_p.write_text(json.dumps(ovpn_doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    print(
        f"[vpngate] DONE: {len(raw_nodes)} nodes across {len(countries)} countries, "
        f"{len(all_regions)} regions, {len(all_cities)} cities -> {out_p} & {ovpn_p}",
        flush=True,
    )


if __name__ == "__main__":
    main()
