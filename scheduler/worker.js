// OryvexVPN 6-Hour Cloudflare Cron Scheduler Worker (oryvex-scheduler)
// Dispatches all OryvexVPN auto-update workflows every 6 hours (0 */6 * * *):
//   - update-astral-servers.yml
//   - update-towix-exits.yml
//   - sync-network-config.yml (mirror + built-in network-config.json)
//   - update-shard-pool.yml   (22 sources + 50 CF edges + mirror + built-in shard-nodes.txt & shard-policy.json)
//   - update-mitm-config.yml  (MITM Domain Fronting mirror, clean Google IPs & DoH servers)
//   - nightly.yml             (live endpoint & mirror health checks)
// Exposes /health and authenticated /run (or /run?workflow=<name>) endpoints.

const WORKFLOWS = [
  "update-astral-servers.yml",
  "update-towix-exits.yml",
  "sync-network-config.yml",
  "update-shard-pool.yml",
  "update-mitm-config.yml",
  "nightly.yml",
];

async function dispatchOne(owner, repo, ref, token, wf) {
  const url = `https://api.github.com/repos/${owner}/${repo}/actions/workflows/${wf}/dispatches`;
  let lastStatus = 0;
  let lastError = "";
  for (let attempt = 1; attempt <= 2; attempt++) {
    try {
      const resp = await fetch(url, {
        method: "POST",
        headers: {
          "Accept": "application/vnd.github+json",
          "Authorization": `Bearer ${token}`,
          "User-Agent": "OryvexVPN-Scheduler-Worker/2.0",
          "X-GitHub-Api-Version": "2022-11-28",
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ ref }),
      });
      lastStatus = resp.status;
      if (resp.status === 204 || resp.ok) {
        return { workflow: wf, ok: true, status: resp.status, attempt };
      }
      if (resp.status < 500) {
        return { workflow: wf, ok: false, status: resp.status, attempt };
      }
    } catch (err) {
      lastError = String(err);
    }
  }
  return {
    workflow: wf,
    ok: false,
    status: lastStatus,
    ...(lastError ? { error: lastError } : {}),
  };
}

async function dispatchAll(env, triggerSource, onlyWorkflow = "") {
  const owner = (env.GITHUB_OWNER || "TernuxPJ").trim();
  const repo = (env.GITHUB_REPO || "OryvexVPN").trim();
  const ref = (env.GITHUB_BRANCH || "main").trim();
  const token = (env.GITHUB_TOKEN || "").trim();

  if (!token) {
    return {
      ok: false,
      error: "GITHUB_TOKEN secret is not configured on this Cloudflare Worker.",
      trigger: triggerSource,
      timestamp: new Date().toISOString(),
    };
  }

  const targets = onlyWorkflow && WORKFLOWS.includes(onlyWorkflow)
    ? [onlyWorkflow]
    : WORKFLOWS;

  const results = [];
  for (const wf of targets) {
    results.push(await dispatchOne(owner, repo, ref, token, wf));
  }

  const allOk = results.every((r) => r.ok);
  return {
    ok: allOk,
    trigger: triggerSource,
    repo: `${owner}/${repo}@${ref}`,
    schedule: "0 */6 * * *",
    timestamp: new Date().toISOString(),
    results,
  };
}

export default {
  async scheduled(event, env, ctx) {
    ctx.waitUntil(
      dispatchAll(env, `cron:${event.cron || "0 */6 * * *"}`).then((report) => {
        console.log(JSON.stringify(report));
      }),
    );
  },

  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/" || url.pathname === "/health") {
      return new Response(
        JSON.stringify({
          service: "oryvex-scheduler",
          version: "2.0",
          schedule: "0 */6 * * * (every 6 hours)",
          workflows: WORKFLOWS,
          configured: Boolean((env.GITHUB_TOKEN || "").trim()),
          time: new Date().toISOString(),
        }),
        { status: 200, headers: { "Content-Type": "application/json; charset=utf-8" } },
      );
    }

    if (url.pathname === "/run") {
      const expected = (env.CRON_SECRET || "").trim();
      const provided =
        url.searchParams.get("secret") ||
        (request.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "").trim();
      if (expected && provided !== expected) {
        return new Response(JSON.stringify({ ok: false, error: "Unauthorized" }), {
          status: 401,
          headers: { "Content-Type": "application/json; charset=utf-8" },
        });
      }
      const onlyWf = (url.searchParams.get("workflow") || "").trim();
      const report = await dispatchAll(env, `http:${request.method}`, onlyWf);
      return new Response(JSON.stringify(report, null, 2), {
        status: report.ok ? 200 : 502,
        headers: { "Content-Type": "application/json; charset=utf-8" },
      });
    }

    return new Response("Not Found", { status: 404 });
  },
};
