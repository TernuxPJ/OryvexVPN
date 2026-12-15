// OryvexVPN 6-Hour Cloudflare Cron Scheduler Worker (oryvex-scheduler)
// Dispatches all OryvexVPN auto-update workflows every 6 hours (0 */6 * * *)
// and exposes an authenticated HTTP endpoint for manual runs & status checks.

const WORKFLOWS = [
  "update-astral-servers.yml",
  "update-towix-exits.yml",
  "sync-network-config.yml",
  "update-shard-pool.yml",
  "nightly.yml",
];

async function dispatchAll(env, triggerSource) {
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

  const results = [];
  for (const wf of WORKFLOWS) {
    const url = `https://api.github.com/repos/${owner}/${repo}/actions/workflows/${wf}/dispatches`;
    try {
      const resp = await fetch(url, {
        method: "POST",
        headers: {
          "Accept": "application/vnd.github+json",
          "Authorization": `Bearer ${token}`,
          "User-Agent": "OryvexVPN-Scheduler-Worker/1.0",
          "X-GitHub-Api-Version": "2022-11-28",
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ ref }),
      });
      results.push({
        workflow: wf,
        ok: resp.status === 204 || resp.ok,
        status: resp.status,
      });
    } catch (err) {
      results.push({
        workflow: wf,
        ok: false,
        status: 0,
        error: String(err),
      });
    }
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
      const report = await dispatchAll(env, `http:${request.method}`);
      return new Response(JSON.stringify(report, null, 2), {
        status: report.ok ? 200 : 502,
        headers: { "Content-Type": "application/json; charset=utf-8" },
      });
    }

    return new Response("Not Found", { status: 404 });
  },
};
