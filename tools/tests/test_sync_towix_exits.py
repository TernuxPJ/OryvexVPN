import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import sync_towix_exits as sync  # noqa: E402


class SyncTowixExitsTests(unittest.TestCase):
    def test_filter_country_relays_drops_country_mismatch_and_excluded_cities(self):
        relays = [
            {"ip": "147.90.235.20", "nick": "ny1", "fp": "A" * 40, "bw": 500},
            {"ip": "147.90.234.34", "nick": "dal1", "fp": "B" * 40, "bw": 900},
            {"ip": "185.220.101.4", "nick": "de_labeled_us", "fp": "C" * 40, "bw": 800},
            {"ip": "198.98.62.158", "nick": "sea1", "fp": "D" * 40, "bw": 400},
        ]
        geo_map = {
            "147.90.235.20": {"city": "New York", "region": "New York", "cc": "us"},
            "147.90.234.34": {"city": "Dallas", "region": "Texas", "cc": "us"},
            "185.220.101.4": {"city": "Frankfurt", "region": "Hesse", "cc": "de"},
            "198.98.62.158": {"city": "Seattle", "region": "Washington", "cc": "us"},
        }
        kept = sync.filter_country_relays("us", relays, geo_map)
        ips = [r["ip"] for r in kept]
        self.assertEqual(ips, ["147.90.235.20", "198.98.62.158"])

    def test_load_existing_geo_preserves_country_code_and_skips_excluded(self):
        sample = {
            "countries": [
                {
                    "cc": "us",
                    "top": [
                        {"ip": "147.90.235.20", "city": "New York", "region": "New York", "isp": "Fourplex"},
                        {"ip": "147.90.234.34", "city": "Dallas", "region": "Texas", "isp": "Fourplex"},
                    ],
                }
            ]
        }
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "exits.json"
            p.write_text(json.dumps(sample), encoding="utf-8")
            by_ip, _ = sync.load_existing_geo(p)
            self.assertIn("147.90.235.20", by_ip)
            self.assertEqual(by_ip["147.90.235.20"]["cc"], "us")
            self.assertNotIn("147.90.234.34", by_ip)


if __name__ == "__main__":
    unittest.main()
