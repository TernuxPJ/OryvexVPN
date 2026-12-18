import ipaddress
import json
import pathlib
import re
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]


class TestRemoteShareAndToolsIntegrity(unittest.TestCase):
    def test_cloudflare_ip_ranges_mirror_builtin_site_parity(self):
        mirror_p = REPO_ROOT / "mirror" / "cloudflare-ip-ranges.json"
        builtin_p = REPO_ROOT / "apps" / "shared" / "assets" / "builtin" / "cloudflare-ip-ranges.json"
        site_p = REPO_ROOT / "site" / "gh-pages-src" / "public" / "mirror" / "cloudflare-ip-ranges.json"

        self.assertTrue(mirror_p.is_file(), "Missing mirror/cloudflare-ip-ranges.json")
        self.assertTrue(builtin_p.is_file(), "Missing builtin cloudflare-ip-ranges.json")
        self.assertTrue(site_p.is_file(), "Missing site mirror cloudflare-ip-ranges.json")

        mirror_cfg = json.loads(mirror_p.read_text("utf-8"))
        builtin_cfg = json.loads(builtin_p.read_text("utf-8"))
        site_cfg = json.loads(site_p.read_text("utf-8"))
        self.assertEqual(mirror_cfg, builtin_cfg)
        self.assertEqual(mirror_cfg, site_cfg)

        self.assertGreaterEqual(len(mirror_cfg["ipv4_cidrs"]), 15)
        self.assertGreaterEqual(len(mirror_cfg["ipv6_cidrs"]), 7)
        for cidr in mirror_cfg["ipv4_cidrs"]:
            ipaddress.IPv4Network(cidr, strict=False)
        for cidr in mirror_cfg["ipv6_cidrs"]:
            ipaddress.IPv6Network(cidr, strict=False)
        for port in mirror_cfg["tls_ports"] + mirror_cfg["http_ports"]:
            self.assertTrue(1 <= int(port) <= 65535)

    def test_remote_share_and_tools_modules_exist_and_ui_clean(self):
        required_files = [
            "apps/shared/lib/src/core/remote_share_crypto.dart",
            "apps/shared/lib/src/core/remote_share_settings.dart",
            "apps/shared/lib/src/core/remote_share_xray_config.dart",
            "apps/shared/lib/src/core/remote_share_proxy.dart",
            "apps/shared/lib/src/core/remote_share_controller.dart",
            "apps/shared/lib/src/core/cloudflare_ip_ranges.dart",
            "apps/shared/lib/src/core/cloudflare_scanner.dart",
            "apps/shared/lib/src/core/tools_registry.dart",
            "apps/shared/lib/src/ui/remote_share_page.dart",
            "apps/shared/lib/src/ui/remote_share_settings_modal.dart",
            "apps/shared/lib/src/ui/tools_page.dart",
            "apps/shared/lib/src/ui/cloudflare_scanner_view.dart",
            "apps/shared/test/remote_share_crypto_test.dart",
            "apps/shared/test/remote_share_xray_config_test.dart",
            "apps/shared/test/remote_share_proxy_test.dart",
            "apps/shared/test/cloudflare_scanner_test.dart",
        ]
        for rel in required_files:
            self.assertTrue((REPO_ROOT / rel).is_file(), f"Missing module: {rel}")

        for dart in sorted((REPO_ROOT / "apps/shared/lib/src/ui").rglob("*.dart")):
            txt = dart.read_text("utf-8")
            self.assertNotIn("BoxShadow(", txt, f"BoxShadow found in {dart}")
            self.assertNotIn("0xFF6D4AFF", txt.upper(), f"Forbidden purple found in {dart}")
            self.assertIsNone(re.search(r"\bshowDialog<", txt), f"Raw showDialog found in {dart}")

    def test_mirror_test_modal_includes_cloudflare_ranges(self):
        mt = (REPO_ROOT / "apps/shared/lib/src/ui/widgets/mirror_test_modal.dart").read_text("utf-8")
        self.assertIn("cloudflare-ip-ranges.json", mt)

    def test_workflows_bundle_xray_and_cloudflared(self):
        apps_yml = (REPO_ROOT / ".github/workflows/apps.yml").read_text("utf-8")
        self.assertIn("cloudflared.exe", apps_yml)
        self.assertIn("libcloudflared.so", apps_yml)
        self.assertIn("xray.exe", apps_yml)
        self.assertIn("libxray.so", apps_yml)
        self.assertIn("cloudflare-ip-ranges.json", apps_yml)

        rel_yml = (REPO_ROOT / ".github/workflows/release.yml").read_text("utf-8")
        self.assertIn("cloudflared.exe", rel_yml)
        self.assertIn("xray.exe", rel_yml)
        self.assertIn("libcloudflared.so", rel_yml)
        self.assertIn("libxray.so", rel_yml)

        iss = (REPO_ROOT / "installer/windows/OryvexVPN.iss").read_text("utf-8")
        self.assertIn("cloudflared.exe", iss)


if __name__ == "__main__":
    unittest.main()
