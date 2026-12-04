// Baeng Ngan on Cloudflare Workers.
//  • Static game files (assets). index.wasm is 39 MB, over the 25 MiB asset limit, so it is stored gzipped
//    (index.wasm.gz) and served as /index.wasm with Content-Encoding: gzip.
//  • AI is BYOK: every visitor uses their own provider and key from their browser. The site holds no AI key.
//  • /api/relay/<host>/v1/...   → stateless relay for allow-listed providers that block web pages (CORS),
//    rate-limited per visitor IP (Durable Object Quota).
const SEC = {
  "Cross-Origin-Opener-Policy": "same-origin",
  "Cross-Origin-Embedder-Policy": "require-corp",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "strict-origin-when-cross-origin",
};

const json = (o, status = 200, extra = {}) => new Response(JSON.stringify(o), { status, headers: { ...SEC, "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", ...extra } });
const err = (status, message, extra) => json({ error: { message, type: "baengngan_limit" } }, status, extra);
const num = (v, d) => (Number.isFinite(+v) && +v > 0 ? +v : d);

export class Quota {
  constructor(state, env) { this.state = state; this.env = env; this.sql = state.storage.sql;
    this.sql.exec("CREATE TABLE IF NOT EXISTS hits (k TEXT PRIMARY KEY, n INTEGER NOT NULL, exp INTEGER NOT NULL)"); }

  // POST {ip} → {ok, reason?, retryAfter?, left}
  async fetch(request) {
    const { ip } = await request.json();
    const now = Date.now();
    const day = new Date(now).toISOString().slice(0, 10);
    const minute = Math.floor(now / 60000);
    const lim = { min: num(this.env.LIMIT_IP_PER_MINUTE, 20), ipDay: num(this.env.LIMIT_IP_PER_DAY, 150), day: num(this.env.LIMIT_SITE_PER_DAY, 1500) };
    const endOfDay = Date.parse(day + "T00:00:00Z") + 86400000;
    this.sql.exec("DELETE FROM hits WHERE exp < ?", now);
    const get = (k) => { const r = this.sql.exec("SELECT n FROM hits WHERE k = ?", k).toArray()[0]; return r ? r.n : 0; };
    const keys = [
      { k: `site:${day}`, max: lim.day, exp: endOfDay, reason: "The site's daily AI limit is reached. Try again tomorrow (UTC) or use the built-in question bank." },
      { k: `ip:${ip}:${day}`, max: lim.ipDay, exp: endOfDay, reason: "Your daily AI limit is reached. Try again tomorrow (UTC) or use the built-in question bank." },
      { k: `ipm:${ip}:${minute}`, max: lim.min, exp: (minute + 2) * 60000, reason: "Too many AI requests this minute. Please wait a moment.", retry: 60 - Math.floor((now / 1000) % 60) },
    ];
    for (const q of keys) if (get(q.k) >= q.max) return Response.json({ ok: false, reason: q.reason, retryAfter: q.retry || Math.ceil((q.exp - now) / 1000) });
    for (const q of keys) this.sql.exec("INSERT INTO hits (k, n, exp) VALUES (?, 1, ?) ON CONFLICT(k) DO UPDATE SET n = n + 1", q.k, q.exp);
    return Response.json({ ok: true, left: { site: lim.day - get(keys[0].k), ipDay: lim.ipDay - get(keys[1].k) } });
  }
}

// BYOK relay for AI providers that block requests from web pages (no CORS), e.g. api.llmgateway.io.
// The visitor's own key arrives in the request headers, is forwarded to the provider and is never stored or logged.
// Only hosts in RELAY_HOSTS, only calls from this site's page, and per-visitor rate limits (Quota) — so it is not an open proxy.
async function relay(request, env, url) {
  if (request.method === "OPTIONS") return new Response(null, { status: 204 });
  if (!["GET", "POST"].includes(request.method)) return err(405, "GET or POST only");
  const origin = request.headers.get("Origin");
  if (request.method === "POST" && origin !== url.origin) return err(403, "Requests must come from the game page.");
  const rest = url.pathname.slice("/api/relay/".length);
  const host = rest.split("/")[0];
  const allowed = String(env.RELAY_HOSTS || "api.llmgateway.io").split(",").map((s) => s.trim());
  if (!allowed.includes(host)) return err(403, "This provider is not relayed.");
  const path = rest.slice(host.length);
  if (!/^\/v1\/(models|chat\/completions)$/.test(path)) return err(404, "Only /v1/models and /v1/chat/completions are relayed.");
  const len = +(request.headers.get("Content-Length") || 0);
  if (len > 400000) return err(413, "Request too large.");

  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  const stub = env.QUOTA.get(env.QUOTA.idFromName("global"));
  const q = await (await stub.fetch("https://quota/check", { method: "POST", body: JSON.stringify({ ip }) })).json();
  if (!q.ok) return err(429, q.reason, { "Retry-After": String(q.retryAfter || 60) });

  const h = new Headers();
  for (const k of ["authorization", "x-api-key", "content-type", "accept"]) { const v = request.headers.get(k); if (v) h.set(k, v); }
  const r = await fetch("https://" + host + path + url.search, { method: request.method, headers: h, body: request.method === "POST" ? request.body : undefined });
  const out = new Headers({ ...SEC, "Content-Type": r.headers.get("Content-Type") || "application/json", "Cache-Control": "no-store" });
  return new Response(r.body, { status: r.status, headers: out });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/api/relay/")) return relay(request, env, url);
    if (url.pathname.startsWith("/api/")) return err(404, "Not found");
    if (url.pathname === "/index.wasm") {
      const r = await env.ASSETS.fetch(new Request(new URL("/index.wasm.gz", url), request));
      if (!r.ok) return r;
      return new Response(r.body, {
        status: 200,
        headers: { ...SEC, "Content-Type": "application/wasm", "Content-Encoding": "gzip", "Cache-Control": "public, max-age=3600" },
        encodeBody: "manual",
      });
    }
    const r = await env.ASSETS.fetch(request);
    const h = new Headers(r.headers);
    for (const [k, v] of Object.entries(SEC)) h.set(k, v);
    return new Response(r.body, { status: r.status, headers: h });
  },
};
