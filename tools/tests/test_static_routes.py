from __future__ import annotations

import unittest
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
SITE = ROOT / "oryvex-site-worker" / "public"
SPA_ROUTES = {
    "downloads", "protocols", "locations", "bypass",
    "changelog", "status", "privacy",
}


def resolve_local(raw_path: str) -> Path | None:
    clean = raw_path.lstrip("/").rstrip("/")
    if not clean or clean in (".", "./") or clean in SPA_ROUTES:
        return SITE / "index.html"
    if clean.startswith("api/") or clean.startswith("admin/") or clean == "admin":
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
        app_js = (SITE / "app.js").read_text(encoding="utf-8")
        for phrase in ("OryvexVPN", "app.js", "style.css"):
            self.assertIn(phrase, text)
        for phrase in ("Fox", "Windows", "Android", "WireGuard", "MASQUE", "Towix"):
            self.assertIn(phrase, app_js)
        self.assertNotIn("assets/shots", text)

    def test_all_pages_have_valid_local_links(self):
        pages = list(SITE.glob("*.html"))
        self.assertGreaterEqual(len(pages), 4)
        for page in pages:
            parser = PageLinks()
            parser.feed(page.read_text(encoding="utf-8"))
            for link in parser.links:
                parts = urlsplit(link)
                if not link or parts.scheme or parts.netloc:
                    continue
                target = resolve_local(parts.path) if parts.path else page
                if target is None:
                    continue
                self.assertTrue(target.is_file(), (page.name, link))


if __name__ == "__main__":
    unittest.main()
