# OryvexVPN MyIP Edge Worker (`myip.oryvex.top`)

Minimal Cloudflare Worker serving **only** `myip.oryvex.top` (`/` dashboard + `/api`, `/api/ip`, `/api/geo`, `/json` live GeoIP endpoints).

- **Zero D1 database**
- **Zero Admin Console**
- **Zero Cron jobs**
- All website pages, notices (`/notice/*.txt`), maintenance (`/maintenance/maintenance.txt`), changelogs (`/changelogs/changelog.txt`), unified `/api/app-sync`, relay scripts, and Towix exit snapshots are served 100% statically from GitHub Pages (`TernuxPJ/OryvexVirtualVP`).
