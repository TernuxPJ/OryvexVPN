// Zero-dependency Cloudflare Workers deployer for OryvexVPN 6-hour Cron Worker (oryvex-scheduler).
// Reads CLOUDFLARE_API_TOKEN, optional CLOUDFLARE_ACCOUNT_ID, GITHUB_TOKEN, and CRON_SECRET from env.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const CF_TOKEN = (process.env.CLOUDFLARE_API_TOKEN || "").trim();
const SCRIPT_NAME = (process.env.WORKER_NAME || "oryvex-scheduler").trim();
const GH_TOKEN = (process.env.GITHUB_TOKEN || "").trim();
const CRON_SECRET = (process.env.CRON_SECRET || "").trim();
const CRON_EXPR = (process.env.CRON_EXPR || "0 */6 * * *").trim();

if (!CF_TOKEN) {
  console.error("Missing CLOUDFLARE_API_TOKEN environment variable.");
  process.exit(1);
}

async function cf(endpoint, opts = {}) {
  const resp = await fetch(`https://api.cloudflare.com/client/v4${endpoint}`, {
    ...opts,
    headers: {
      Authorization: `Bearer ${CF_TOKEN}`,
      ...(opts.headers || {}),
    },
  });
  const data = await resp.json().catch(() => ({}));
  if (!resp.ok || data.success === false) {
    throw new Error(`Cloudflare API ${endpoint} failed (${resp.status}): ${JSON.stringify(data.errors || data)}`);
  }
  return data.result;
}

async function resolveAccountId() {
  if (process.env.CLOUDFLARE_ACCOUNT_ID) return process.env.CLOUDFLARE_ACCOUNT_ID.trim();
  const accounts = await cf("/accounts?per_page=10");
  if (!Array.isArray(accounts) || accounts.length === 0) {
    throw new Error("No Cloudflare accounts accessible with this API token.");
  }
  return accounts[0].id;
}

async function main() {
  const accountId = await resolveAccountId();
  console.log(`[scheduler] Using Cloudflare account: ${accountId}`);

  // 1. Upload ES Module Worker script + vars
  const workerSource = fs.readFileSync(path.join(__dirname, "worker.js"), "utf-8");
  const metadata = {
    main_module: "worker.js",
    compatibility_date: "2026-01-01",
    bindings: [
      { type: "plain_text", name: "GITHUB_OWNER", text: "TernuxPJ" },
      { type: "plain_text", name: "GITHUB_REPO", text: "OryvexVPN" },
      { type: "plain_text", name: "GITHUB_BRANCH", text: "main" },
    ],
  };

  const form = new FormData();
  form.append("metadata", new Blob([JSON.stringify(metadata)], { type: "application/json" }));
  form.append("worker.js", new Blob([workerSource], { type: "application/javascript+module" }), "worker.js");

  await cf(`/accounts/${accountId}/workers/scripts/${SCRIPT_NAME}`, {
    method: "PUT",
    body: form,
  });
  console.log(`[scheduler] Uploaded worker script '${SCRIPT_NAME}'.`);

  // 2. Attach 6-hour Cron Trigger
  await cf(`/accounts/${accountId}/workers/scripts/${SCRIPT_NAME}/schedules`, {
    method: "PUT",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify([{ cron: CRON_EXPR }]),
  });
  console.log(`[scheduler] Cron trigger active: ${CRON_EXPR}`);

  // 3. Store Worker Secrets (GITHUB_TOKEN & optional CRON_SECRET)
  if (GH_TOKEN) {
    await cf(`/accounts/${accountId}/workers/scripts/${SCRIPT_NAME}/secrets`, {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name: "GITHUB_TOKEN", text: GH_TOKEN, type: "secret_text" }),
    });
    console.log("[scheduler] Updated Worker secret: GITHUB_TOKEN");
  }
  if (CRON_SECRET) {
    await cf(`/accounts/${accountId}/workers/scripts/${SCRIPT_NAME}/secrets`, {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name: "CRON_SECRET", text: CRON_SECRET, type: "secret_text" }),
    });
    console.log("[scheduler] Updated Worker secret: CRON_SECRET");
  }

  // 4. Enable workers.dev subdomain
  try {
    await cf(`/accounts/${accountId}/workers/scripts/${SCRIPT_NAME}/subdomain`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ enabled: true }),
    });
    const sub = await cf(`/accounts/${accountId}/workers/subdomain`);
    if (sub && sub.subdomain) {
      console.log(`[scheduler] Live URL: https://${SCRIPT_NAME}.${sub.subdomain}.workers.dev/health`);
    }
  } catch (e) {
    console.log(`[scheduler] Subdomain step note: ${e.message}`);
  }
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
