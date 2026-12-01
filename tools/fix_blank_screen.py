#!/usr/bin/env python3
"""Fix blank white screen:
1. #app -> #root across all 7 public HTML pages + style.css + app.js fallback
2. Fix missing braces in inline theme script so Dark mode is default (never forced white!)
3. Sync loader ID to ox-page-loader across HTML + app.js
4. Re-inline CSS, bump cache-buster to 20261123n, rebuild both ZIPs
"""
import os
import re
import shutil
import zipfile
from pathlib import Path

ROOT = Path("oryvex-site-worker")
PUB = ROOT / "public"
CACHE_VER = "20261123n"

# 1. Fix #app -> #root in style.css
css_p = PUB / "style.css"
css = css_p.read_text(encoding="utf-8")
css = css.replace("#app {", "#root, #app {")
css_p.write_text(css, encoding="utf-8")

# 2. Harden app.js mountShell & hidePageLoader
app_p = PUB / "app.js"
app = app_p.read_text(encoding="utf-8")
app = app.replace(
    "const root = document.getElementById('root');",
    "const root = document.getElementById('root') || document.getElementById('app');",
)
app = app.replace(
    "const el = document.getElementById('ox-page-loader');",
    "const el = document.getElementById('ox-page-loader') || document.getElementById('ox-loader');",
)
app_p.write_text(app, encoding="utf-8")
(ROOT / "src" / "client" / "app.ts").write_text(app, encoding="utf-8")

# 3. Fix all 7 public HTML pages: #root, #ox-page-loader, fixed if-braces, re-inlined CSS, cache-buster
min_css = re.sub(r'/\*[\s\S]*?\*/', '', css)
min_css = re.sub(r'\s+', ' ', min_css).strip()

GOOD_HEAD_SCRIPT = (
    "<script>"
    "try{if(localStorage.getItem('oryvex-site-theme')==='light'){"
    "document.documentElement.setAttribute('data-theme','light');"
    "document.documentElement.classList.add('light');"
    "}}catch(_){}"
    "window.hidePageLoader=function(){"
    "var el=document.getElementById('ox-page-loader')||document.getElementById('ox-loader');"
    "if(!el||el.classList.contains('done'))return;"
    "el.classList.add('done');"
    "setTimeout(function(){if(el&&el.parentNode)el.parentNode.removeChild(el);},300);"
    "};"
    "setTimeout(window.hidePageLoader,3000);"
    "</script>"
)

for fname in ["index.html", "downloads.html", "protocols.html", "locations.html", "bypass.html", "changelog.html", "privacy.html"]:
    hp = PUB / fname
    ht = hp.read_text(encoding="utf-8")
    ht = re.sub(r"<style>[\s\S]*?</style>", lambda _: f"<style>{min_css}</style>", ht, count=1)
    ht = re.sub(r"<script>try\{if\(localStorage[\s\S]*?</script>", lambda _: GOOD_HEAD_SCRIPT, ht, count=1)
    ht = ht.replace('id="ox-loader"', 'id="ox-page-loader"')
    ht = ht.replace('<div id="app"></div>', '<div id="root"></div>')
    ht = re.sub(r"/app\.js\?v=[0-9a-zA-Z]+", f"/app.js?v={CACHE_VER}", ht)
    assert '<div id="root"></div>' in ht, f"Missing #root in {fname}"
    assert 'id="ox-page-loader"' in ht, f"Missing #ox-page-loader in {fname}"
    assert "if(localStorage.getItem('oryvex-site-theme')==='light'){" in ht, f"Missing braces in {fname}"
    hp.write_text(ht, encoding="utf-8")

print("Fixed all 7 public HTML pages (#root, #ox-page-loader, dark-default theme script).")

# 4. Sync intermediate & rebuild both ZIPs
inter = Path("/working_dir/c_ec98a99f5b8d73eb/intermediate/oryvex-site-worker")
if inter.exists():
    shutil.rmtree(inter)
shutil.copytree("oryvex-site-worker", inter)

out_dir = Path("/working_dir/c_ec98a99f5b8d73eb/artifacts/file_generation/ttl=63d/output")
out_dir.mkdir(parents=True, exist_ok=True)

def build_zip(src_dir: Path, dst_zip: Path, skip_dirs=()):
    count = 0
    with zipfile.ZipFile(dst_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for root, dirs, files in os.walk(src_dir):
            dirs[:] = [d for d in dirs if d not in skip_dirs]
            for f in files:
                fp = Path(root) / f
                arc = fp.relative_to(src_dir)
                zf.write(fp, arc)
                count += 1
    return count, dst_zip.stat().st_size

c1, s1 = build_zip(Path("oryvex-site-worker"), out_dir / "oryvex-site-worker.zip", skip_dirs=("node_modules", ".wrangler", ".git"))
c2, s2 = build_zip(Path("."), out_dir / "OryvexVPN-full-complete.zip", skip_dirs=(".git", "node_modules", ".wrangler", "build", ".dart_tool", "__pycache__"))
print(f"oryvex-site-worker.zip: {c1} files ({s1/1024/1024:.2f} MB)")
print(f"OryvexVPN-full-complete.zip: {c2} files ({s2/1024/1024:.2f} MB)")
