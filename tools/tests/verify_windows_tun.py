#!/usr/bin/env python3
"""CI/CD real Full Tunnel (sing-box + Wintun) verification gate for Windows x64 builds."""

import json
import pathlib
import struct
import subprocess
import sys
import tempfile


def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit("Usage: verify_windows_tun.py <core_dir>")

    core_dir = pathlib.Path(sys.argv[1]).resolve()
    singbox = core_dir / "sing-box.exe"
    wintun = core_dir / "wintun.dll"

    assert singbox.is_file() and singbox.stat().st_size > 1_000_000, f"Invalid sing-box.exe: {singbox}"
    assert wintun.is_file() and wintun.stat().st_size > 100_000, f"Invalid wintun.dll: {wintun}"

    # 1. Verify wintun.dll is a genuine 64-bit Windows PE DLL (AMD64 = 0x8664)
    dll_bytes = wintun.read_bytes()
    assert dll_bytes[:2] == b"MZ", "wintun.dll missing MZ header"
    pe_off = struct.unpack_from("<I", dll_bytes, 0x3C)[0]
    assert dll_bytes[pe_off : pe_off + 4] == b"PE\x00\x00", "wintun.dll missing PE signature"
    machine = struct.unpack_from("<H", dll_bytes, pe_off + 4)[0]
    assert machine == 0x8664, f"Expected AMD64 wintun.dll (0x8664), got {hex(machine)}"
    print(f"[+] Verified wintun.dll (AMD64 PE64, {len(dll_bytes):,} bytes)")

    # 2. Verify sing-box.exe runs and prints version
    ver = subprocess.run([str(singbox), "version"], capture_output=True, text=True)
    assert ver.returncode == 0, f"sing-box.exe version failed: {ver.stdout} {ver.stderr}"
    print(ver.stdout.strip())

    # 3. Verify sing-box.exe accepts OryvexVPN's exact v2rayN-grade Full Tunnel config
    cfg = {
        "log": {"level": "warn", "timestamp": True},
        "dns": {
            "servers": [
                {"tag": "dns-proxy", "type": "tcp", "server": "1.1.1.1", "detour": "proxy"},
                {"tag": "dns-direct", "type": "local"},
            ],
            "rules": [
                {"domain_suffix": [".ir"], "server": "dns-direct"},
            ],
            "final": "dns-proxy",
            "strategy": "ipv4_only",
        },
        "inbounds": [
            {
                "type": "tun",
                "tag": "tun-in",
                "interface_name": "OryvexTUN",
                "address": ["172.19.0.1/30"],
                "mtu": 1500,
                "auto_route": True,
                "strict_route": False,
                "route_exclude_address": [
                    "127.0.0.0/8",
                    "10.0.0.0/8",
                    "172.16.0.0/12",
                    "192.168.0.0/16",
                    "169.254.0.0/16",
                    "224.0.0.0/4",
                    "255.255.255.255/32",
                    "162.159.198.2/32",
                ],
                "stack": "mixed",
            }
        ],
        "outbounds": [
            {
                "type": "socks",
                "tag": "proxy",
                "server": "127.0.0.1",
                "server_port": 1819,
                "version": "5",
                "udp_over_tcp": False,
            },
            {"type": "direct", "tag": "direct"},
        ],
        "route": {
            "auto_detect_interface": True,
            "default_domain_resolver": "dns-direct",
            "final": "proxy",
            "rules": [
                {"action": "sniff"},
                {"protocol": "dns", "action": "hijack-dns"},
                {"ip_is_private": True, "action": "route", "outbound": "direct"},
                {
                    "process_name": [
                        "OryvexVPN.exe",
                        "oryvexvpn.exe",
                        "oryvexcore.exe",
                        "oryvex-core.exe",
                        "xray.exe",
                        "oryvex-bypass.exe",
                        "oryvex-astral.exe",
                        "oryvex-aether.exe",
                        "oryvex-snispoof.exe",
                        "astral_core.exe",
                        "psiphon-tunnel-core.exe",
                        "fox-core.exe",
                        "sing-box.exe",
                    ],
                    "action": "route",
                    "outbound": "direct",
                },
                {"ip_cidr": ["162.159.198.2/32"], "action": "route", "outbound": "direct"},
                {"domain_suffix": [".ir"], "action": "route", "outbound": "direct"},
            ],
        },
    }

    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as tf:
        json.dump(cfg, tf, indent=2)
        cfg_path = pathlib.Path(tf.name)

    try:
        chk = subprocess.run([str(singbox), "check", "-c", str(cfg_path)], capture_output=True, text=True)
        assert chk.returncode == 0, f"sing-box.exe check failed:\n{chk.stdout}\n{chk.stderr}"
    finally:
        cfg_path.unlink(missing_ok=True)

    print("[+] Real Full Tunnel CI check PASSED (sing-box.exe check + AMD64 wintun.dll verified)")


if __name__ == "__main__":
    main()
