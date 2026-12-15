# OryvexVPN CI/CD Architecture

OryvexVPN ships with a complete, SHA-pinned GitHub Actions CI/CD suite covering verification, security scanning, cross-platform builds (Windows x64 & Android), automated releases, mirror publishing, Cloudflare Worker + D1 deployment, and nightly health monitoring.

## Workflows Overview

| Workflow | File | Triggers | Purpose |
| --- | --- | --- | --- |
| **CI** | `.github/workflows/ci.yml` | Push (`main`/`master`), PR, `workflow_dispatch`, `workflow_call` | Full verification across Repo hygiene, Rust `oryvexcore`, C bypass, Go `fox/core`, Flutter `shared`/`android`/`desktop`, Windows Inno Setup, Xray-core downloads, Towix pre-bootstrap, Site/Worker build & typecheck. Ends with single branch-protection check `ci-summary`. |
| **Apps Build** | `.github/workflows/apps.yml` | PR, `workflow_dispatch`, `workflow_call` | Builds Android APKs (`universal`, `arm64-v8a`, `armeabi-v7a`) and Windows x64 Setup (`.exe`) + Portable (`.zip`) with code signing and verification. |
| **Auto Release** | `.github/workflows/auto-release.yml` | Push (`main`), `workflow_dispatch` | Runs `ci.yml` quality gate, bumps patch/build version in `pubspec.yaml` & `version.dart`, tags `vX.Y.Z`, and triggers `release.yml`. Supports `[skip release]` in commit messages. |
| **Release** | `.github/workflows/release.yml` | Tag `v*`, `workflow_dispatch` | Runs `apps.yml`, generates `SHA256SUMS.txt` & `release-manifest.json`, publishes GitHub Release (closed-source by default; no source archive unless explicitly enabled), and mirrors binaries to `TernuxPJ/OryvexVirtualVP`. |
| **Deploy Site** | `.github/workflows/deploy-site.yml` | Push (`main` on `site/**`, `fox-relay/**`, `towix-relay/**`), `workflow_dispatch` | Builds `site/gh-pages-src`, syncs assets into `site/api/public`, runs Worker/JS/TS/Python tests, optionally applies D1 `schema.sql`, deploys Cloudflare Worker, smoke-tests live endpoints, and mirrors static site to `OryvexVirtualVP` (`gh-pages`). |
| **Security** | `.github/workflows/security.yml` | Push, PR, Weekly Monday 04:00 UTC, `workflow_dispatch` | Scans for leaked keys/secrets, runs `cargo audit`, `govulncheck`, and `npm audit`. |
| **Nightly** | `.github/workflows/nightly.yml` | Daily 03:30 UTC, `workflow_dispatch` | Probes live endpoints (`oryvex.top`, `oryvex.top/myip`, `manage.oryvex.top`), verifies Xray-core upstream URLs, and tests live Towix Tor consensus pre-bootstrap. |
| **Towix Test** | `.github/workflows/test-towix-prebootstrap.yml` | `workflow_dispatch` | Manual deep diagnostic for Linux/Windows Tor consensus cache pre-bootstrap. |

## Required GitHub Secrets

Configure these under **Settings → Secrets and variables → Actions**:

- `CLOUDFLARE_API_TOKEN` — Cloudflare API token with Workers & D1 edit permissions (for `deploy-site.yml`).
- `CLOUDFLARE_ACCOUNT_ID` — Cloudflare Account ID (recommended for Wrangler deployments and D1 commands).
- `MIRROR_GITHUB_TOKEN` — GitHub PAT with `contents: write` on `TernuxPJ/OryvexVirtualVP` (mirrors releases & static `gh-pages` site).
- `WINDOWS_PFX_BASE64` & `WINDOWS_PFX_PASSWORD` — Optional Windows Authenticode code-signing certificate for executables & installer.
- `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` — **Required** private Android release keystore for `apps.yml` release APK builds (builds refuse to fall back to debug or any committed default keystore so in-place upgrades never drift).
- `ANDROID_EXPECTED_CERT_SHA256` — Recommended uppercase/lowercase SHA-256 fingerprint of the Android release signing certificate; locks CI verification in `apps.yml` to prevent accidental signing key rotation (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).

## Recommended Branch Protection (`main`)

Enable branch protection on `main` and require only the single aggregator status check:
- **`CI Summary (Required Check)`** (`ci-summary`)

## Dependabot

`.github/dependabot.yml` automatically opens weekly PRs for GitHub Actions, Rust (`oryvexcore`), Go (`fox/core`), npm (`site/api`, `site/gh-pages-src`), and Flutter Pub (`apps/shared`).
