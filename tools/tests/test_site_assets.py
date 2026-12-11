"""Checks the self-contained OryvexVPN site and its local shared assets."""
import hashlib
import json
import re
import struct
import unittest
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
SITE = ROOT / 'site' / 'gh-pages-src' / 'public'
ACTIVE_PROTOCOLS = {
    'auto.svg', 'wg.svg', 'masque.svg', 'mim.svg',
    'gool.svg', 'bypass.svg', 'fox.svg', 'towix.svg', 'xray.svg',
}
SPA_ROUTES = {
    'downloads', 'protocols', 'locations', 'bypass',
    'changelog', 'status', 'privacy',
}


def resolve_site_path(raw_path: str) -> Path | None:
    clean = raw_path.lstrip('/').rstrip('/')
    if not clean or clean in ('.', './') or clean in SPA_ROUTES:
        return SITE / 'index.html'
    if clean.startswith('api/') or clean.startswith('admin/') or clean == 'admin':
        return None
    direct = SITE / clean
    if direct.is_file():
        return direct
    if (SITE / f'{clean}.html').is_file():
        return SITE / f'{clean}.html'
    if (SITE / clean / 'index.html').is_file():
        return SITE / clean / 'index.html'
    return direct


class References(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = []
        self.references = []

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if values.get('id'):
            self.ids.append(values['id'])
        for name in ('href', 'src'):
            if values.get(name):
                self.references.append(values[name])


class SiteAssets(unittest.TestCase):
    def test_references_and_unique_ids(self):
        for page in ('index.html', '404.html', '500.html', '503.html'):
            parser = References()
            parser.feed((SITE / page).read_text(encoding='utf-8'))
            self.assertEqual(len(parser.ids), len(set(parser.ids)), page)
            for ref in parser.references:
                parts = urlsplit(ref)
                if parts.scheme or parts.netloc:
                    continue
                if not parts.path and parts.fragment:
                    self.assertIn(parts.fragment, parser.ids, f'{page}:{ref}')
                    continue
                target = resolve_site_path(parts.path)
                if target is None:
                    continue
                self.assertTrue(target.is_file(), f'{page}:{ref}')
        css_files = sorted((SITE / 'assets' / 'css').glob('site.*.css'))
        self.assertTrue(css_files, 'No hashed site.*.css found')
        css = css_files[0].read_text(encoding='utf-8')
        for path in re.findall(r"url\(['\"]?([^)'\"]+)", css):
            if path.startswith('data:') or path.startswith('http'):
                continue
            target = resolve_site_path(urlsplit(path).path)
            if target is not None:
                self.assertTrue(target.is_file(), path)

    def test_fonts_flags_and_protocol_icons_match_app(self):
        # All 258 country flags from the app are bundled for MyIP & GitHub Pages mirror parity.
        app_flags = sorted((ROOT / 'apps/shared/assets/flags').glob('*.png'))
        self.assertGreaterEqual(len(app_flags), 250)
        self.assertTrue((SITE / 'assets/flags').is_dir(), 'site/gh-pages-src/public/assets/flags must exist')
        for flag in app_flags:
            self.assertTrue((SITE / 'assets/flags' / flag.name).is_file(), f'Missing site flag: {flag.name}')
        for name in sorted(ACTIVE_PROTOCOLS):
            src = ROOT / 'apps/shared/assets/protocols' / name
            target = SITE / 'assets/protocols' / name
            self.assertTrue(target.is_file(), str(target))
            self.assertEqual(
                hashlib.sha256(src.read_bytes()).digest(),
                hashlib.sha256(target.read_bytes()).digest(),
                name,
            )
        fonts = list((SITE / 'assets/fonts').glob('*.woff2')) + list((SITE / 'assets/fonts').glob('*.ttf'))
        self.assertGreaterEqual(len(fonts), 4)

    def test_manifest_icons_and_sizes(self):
        manifest = json.loads((SITE / 'site.webmanifest').read_text(encoding='utf-8'))
        for icon in manifest['icons']:
            data = (SITE / icon['src'].lstrip('/')).read_bytes()
            self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
            width, height = struct.unpack('>II', data[16:24])
            self.assertEqual(icon['sizes'], f'{width}x{height}')

    def test_readme_logo(self):
        self.assertIn('branding/oryvexcore-256.png', (ROOT / 'README.md').read_text(encoding='utf-8'))
        self.assertTrue((ROOT / 'branding/oryvexcore-256.png').is_file())

    def test_screenrecord_removed(self):
        readme = (ROOT / 'README.md').read_text(encoding='utf-8')
        home = (SITE / 'index.html').read_text(encoding='utf-8')
        self.assertFalse((SITE / 'video').exists())
        self.assertFalse((SITE / 'video-player.js').exists())
        self.assertNotIn('<video', readme)
        self.assertNotIn('oryvexvpn-preview.mp4', readme)
        self.assertNotIn('video-player.js', home)
        self.assertNotIn('<video', home)
        self.assertNotIn('oryvexvpn-preview.mp4', home)


if __name__ == '__main__':
    unittest.main()
