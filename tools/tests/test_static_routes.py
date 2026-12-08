from __future__ import annotations

import unittest
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
SITE = ROOT / "site" / "gh-pages-src" / "public"


def resolve_local(raw_path: str) -> Path | None:
    clean = raw_path.lstrip("/").rstrip("/")
    if not clean or clean in (".", "./"):
        return SITE / "index.html"
    if clean.startswith("api/") or clean.startswith("admin/") or clean == "admin" or clean.startswith("download/"):
        return None
    direct = SITE / clean
    if direct.is_file():
        return direct
    if (SITE / f"{clean}.html").is_file():
        return SITE / f"{clean}.html"
    if (SITE / clean / "index.html").is_file():
        return SITE / clean / "index.html"
    return direct


class PageLinks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []
        self.ids = set()

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if values.get("id"):
            self.ids.add(values["id"])
        if tag == "a":
            self.links.append(values.get("href", ""))
        elif tag in {"img", "script", "link"}:
            self.links.append(values.get("src") or values.get("href") or "")


class SiteTests(unittest.TestCase):
    def test_homepage_links_and_assets(self):
        page = SITE / "index.html"
        parser = PageLinks()
        parser.feed(page.read_text(encoding="utf-8"))
        for link in parser.links:
            if not link:
                continue
            if link.startswith("#"):
                self.assertIn(link[1:], parser.ids, link)
                continue
            parts = urlsplit(link)
            if parts.scheme or parts.netloc:
                continue
            target = resolve_local(parts.path)
            if target is None:
                continue
            self.assertTrue(target.is_file(), link)

    def test_homepage_has_fox_and_supported_downloads(self):
        text = (SITE / "index.html").read_text(encoding="utf-8")
        for phrase in ("OryvexVPN", "/assets/css/site.", "/assets/js/site.", "Fox", "Windows", "Android", "WireGuard", "MASQUE", "Towix"):
            self.assertIn(phrase, text)
        self.assertNotIn("assets/shots", text)

    def test_all_pages_have_valid_local_links(self):
        pages = [
            SITE / "index.html",
            SITE / "downloads" / "index.html",
            SITE / "protocols" / "index.html",
            SITE / "locations" / "index.html",
            SITE / "bypass" / "index.html",
            SITE / "faq" / "index.html",
            SITE / "changelog" / "index.html",
            SITE / "status" / "index.html",
            SITE / "privacy" / "index.html",
            SITE / "about" / "index.html",
            SITE / "404.html",
            SITE / "500.html",
            SITE / "503.html",
        ]
        for page in pages:
            self.assertTrue(page.is_file(), str(page))
            parser = PageLinks()
            parser.feed(page.read_text(encoding="utf-8"))
            for link in parser.links:
                parts = urlsplit(link)
                if not link or parts.scheme or parts.netloc or link.startswith("#"):
                    continue
                target = resolve_local(parts.path) if parts.path else page
                if target is None:
                    continue
                self.assertTrue(target.is_file(), (str(page), link))


if __name__ == "__main__":
    unittest.main()
