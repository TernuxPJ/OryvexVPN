# OryvexVPN Legacy Site API Reference (Inactive — Zero Worker)

`oryvex.top` and `oryvex.top/myip/` (WhatIsMyIPAddress) are hosted **100% statically on GitHub Pages** (`site/gh-pages-src`) with **zero Cloudflare Worker** and **no `myip.` subdomain**. `routes = []` is intentionally empty.

- **Zero D1 database**
- **Zero Admin Console**
- **Zero Cron jobs**
- All website pages, notices (`/notice/*.txt`), maintenance (`/maintenance/maintenance.txt`), changelogs (`/changelogs/changelog.txt`), unified `/api/app-sync`, relay scripts, and Towix exit snapshots are served 100% statically from GitHub Pages (`TernuxPJ/OryvexVirtualVP`).
