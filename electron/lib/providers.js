// LLM providers: local (LM Studio, Ollama, Docker Model Runner) and cloud/OpenAI-compatible.
// All calls run in the Electron main process (no CORS, keys never reach the page).
"use strict";

const PROVIDERS = {
  lmstudio:   { name: "LM Studio",                  kind: "openai",    base: "http://localhost:1234/v1",            key: "none",     local: true },
  ollama:     { name: "Ollama",                     kind: "ollama",    base: "http://localhost:11434",              key: "none",     local: true },
  docker:     { name: "Docker Model Runner",        kind: "openai",    base: "http://localhost:12434/engines/v1",   key: "none",     local: true },
  openai:     { name: "OpenAI",                     kind: "openai",    base: "https://api.openai.com/v1",           key: "required" },
  anthropic:  { name: "Anthropic (Claude)",         kind: "anthropic", base: "https://api.anthropic.com/v1",        key: "required" },
  gemini:     { name: "Google Gemini",              kind: "openai",    base: "https://generativelanguage.googleapis.com/v1beta/openai", key: "required" },
  openrouter: { name: "OpenRouter",                 kind: "openai",    base: "https://openrouter.ai/api/v1",        key: "required" },
  custom:     { name: "Custom (OpenAI-compatible)", kind: "openai",    base: "http://localhost:8000/v1",            key: "optional", local: true },
};

function cfgFor(settings, id) {
  const custom = (settings.customProviders || []).find((c) => c.id === id);
  const p = PROVIDERS[id] || (custom && { name: custom.name, kind: custom.kind === "anthropic" ? "anthropic" : "openai", base: custom.base, key: "optional", custom: true });
  if (!p) throw new Error("Unknown provider: " + id);
  const saved = (settings.providers && settings.providers[id]) || {};
  return { id, ...p, base: (saved.base || p.base).replace(/\/+$/, ""), apiKey: saved.apiKey || "" };
}

const { log } = require("./logger");

async function http(url, opts, timeoutMs) {
  const t0 = Date.now();
  const method = (opts && opts.method) || "GET";
  const host = (() => { try { const u = new URL(url); return u.host + u.pathname; } catch { return "?"; } })();
  log.debug("llm", "http.request", method + " " + host, { cid: opts && opts.cid, bytes: opts && opts.body ? opts.body.length : 0 });
  const ac = new AbortController();
  const t = setTimeout(() => ac.abort(), timeoutMs || 60000);
  if (opts && opts.signal) opts.signal.addEventListener("abort", () => ac.abort());
  try {
    const res = await fetch(url, { ...opts, signal: ac.signal });
    const text = await res.text();
    log[res.ok ? "debug" : "warn"]("llm", "http.response", method + " " + host + " " + res.status, { cid: opts && opts.cid, status: res.status, ms: Date.now() - t0, bytes: text.length, body: res.ok ? undefined : text.slice(0, 1500) });
    if (!res.ok) {
      const e = new Error(`HTTP ${res.status} from ${new URL(url).host}: ${text.slice(0, 300)}`);
      e.status = res.status;
      throw e;
    }
    try { return JSON.parse(text); } catch { return text; }
  } catch (e) {
    log.warn("llm", "http.error", method + " " + host + ": " + e.message, { cid: opts && opts.cid, ms: Date.now() - t0, err: e });
    if (e.name === "AbortError") throw new Error(`Request to ${new URL(url).host} timed out or was cancelled`);
    if (e.cause && e.cause.code === "ECONNREFUSED") throw new Error(`Cannot reach ${new URL(url).host}. Is the server running?`);
    throw e;
  } finally { clearTimeout(t); }
}

function headers(c) {
  const h = { "Content-Type": "application/json" };
  if (c.kind === "anthropic") {
    h["x-api-key"] = c.apiKey; h["anthropic-version"] = "2023-06-01";
    // web build: the visitor's own key is sent straight from their browser (BYOK)
    if (typeof window !== "undefined") h["anthropic-dangerous-direct-browser-access"] = "true";
  }
  else if (c.apiKey) h["Authorization"] = "Bearer " + c.apiKey;
  if (c.id === "openrouter") { h["X-Title"] = "Baeng Ngan"; }
  return h;
}

async function listModels(settings, id) {
  const c = cfgFor(settings, id);
  if (c.key === "required" && !c.apiKey) throw new Error(`${c.name} needs an API key (Settings → AI Provider).`);
  if (c.kind === "ollama") {
    const r = await http(c.base + "/api/tags", { headers: headers(c) }, 15000);
    return (r.models || []).map((m) => ({ id: m.name, label: m.name + (m.details && m.details.parameter_size ? ` · ${m.details.parameter_size}` : "") }));
  }
  const r = await http(c.base + "/models", { headers: headers(c) }, 20000);
  const arr = Array.isArray(r) ? r : (r.data || r.models || []);
  return arr.map((m) => {
    const mid = String(m.id || m.name || "").replace(/^models\//, "");
    return { id: mid, label: m.display_name ? `${m.display_name} (${mid})` : mid };
  }).filter((m) => m.id).sort((a, b) => a.id.localeCompare(b.id));
}

// Features a provider/model rejected once (HTTP 4xx) are remembered so we don't send them again.
const unsupported = new Set();
const isLocal = (c) => !!c.local || /localhost|127\.0\.0\.1|\[::1\]/.test(c.base);

// messages: [{role: "system"|"user"|"assistant", content: string, images?: [{mime, b64}]}]
// opts.reasoning: "low" | "medium" | "high" | "" — asks reasoning models to think less (faster, fewer hidden tokens).
// Returns { text, finish, truncated, usage }. truncated = the model hit max_tokens (often while still "thinking").
// Big max_tokens budgets keep reasoning models from being cut off; a model with a smaller output limit
// answers HTTP 400 — then the call is repeated with a smaller budget (remembered per model).
const tokenCap = new Map();
async function chatEx(settings, id, model, messages, opts = {}) {
  const k = id + "|" + model;
  let max = Math.min(opts.maxTokens || 4096, tokenCap.get(k) || Infinity);
  for (;;) {
    try { return await chatOnce(settings, id, model, messages, { ...opts, maxTokens: max }); }
    catch (e) {
      if (e.status === 400 && /max_tokens|max_completion_tokens|max_output|output tokens|maximum.*tokens|num_predict/i.test(String(e.message)) && max > 4096) {
        max = max > 8192 ? 8192 : 4096;
        tokenCap.set(k, max);
        log.info("llm", "feature.unsupported", "max_tokens lowered to " + max + " for " + model, { cid: opts.cid });
        continue;
      }
      throw e;
    }
  }
}

async function chatOnce(settings, id, model, messages, opts = {}) {
  const { json = true, temperature = 0.7, signal, maxTokens = 4096, reasoning = "", cid, viaKind } = opts;
  const c = cfgFor(settings, id);
  if (viaKind) c.kind = viaKind;
  if (!model) throw new Error("No model selected.");
  // A custom provider saved as "Anthropic" (e.g. an AI gateway) serving a non-Claude model: gateways also speak the
  // OpenAI API, where reasoning effort is honoured better (grok-4-7: ~1.5 min instead of ~4 min for 15 questions).
  // If the gateway has no /chat/completions, fall back to /messages for good.
  const oaiKey = c.id + "|" + model + "|openai-route";
  if (c.kind === "anthropic" && c.custom && !viaKind && !/claude/i.test(model) && !unsupported.has(oaiKey)) {
    try { return await chatOnce(settings, id, model, messages, { ...opts, viaKind: "openai" }); }
    catch (e) {
      if (!(e.status >= 400 && e.status < 500) || e.status === 429) throw e;
      unsupported.add(oaiKey);
      log.info("llm", "feature.unsupported", "OpenAI-style route not available for " + model + ", using /messages", { cid, status: e.status });
    }
  }
  const timeout = (settings.general && settings.general.timeoutSec ? settings.general.timeoutSec : 300) * 1000;
  if (c.kind === "ollama") {
    const body = { model, stream: false, options: { temperature, num_ctx: 16384, num_predict: maxTokens }, messages: messages.map((m) => ({ role: m.role, content: m.content, ...(m.images && m.images.length ? { images: m.images.map((i) => i.b64) } : {}) })) };
    if (json) body.format = "json";
    if (reasoning) body.think = false;
    let r;
    try { r = await http(c.base + "/api/chat", { method: "POST", headers: headers(c), body: JSON.stringify(body), signal, cid }, timeout); }
    catch (e) { if (body.think === false && e.status >= 400 && e.status < 500) { delete body.think; r = await http(c.base + "/api/chat", { method: "POST", headers: headers(c), body: JSON.stringify(body), signal, cid }, timeout); } else throw e; }
    const text = (r.message && r.message.content) || "";
    return { text, finish: r.done_reason || "", truncated: r.done_reason === "length", usage: { out: r.eval_count } };
  }
  if (c.kind === "anthropic") {
    const system = messages.filter((m) => m.role === "system").map((m) => m.content).join("\n\n");
    const msgs = messages.filter((m) => m.role !== "system").map((m) => ({
      role: m.role,
      content: m.images && m.images.length
        ? [...m.images.map((i) => ({ type: "image", source: { type: "base64", media_type: i.mime, data: i.b64 } })), { type: "text", text: m.content }]
        : m.content,
    }));
    const body = { model, system, messages: msgs, max_tokens: maxTokens, temperature };
    const effKey = c.id + "|" + model + "|effort";
    // output_config.effort = how much the model may think; gateways map it for non-Claude reasoning models too
    const useEffort = reasoning && !unsupported.has(effKey);
    let r;
    try { r = await http(c.base + "/messages", { method: "POST", headers: headers(c), body: JSON.stringify(useEffort ? { ...body, output_config: { effort: reasoning } } : body), signal, cid }, timeout); }
    catch (e) {
      if (!useEffort || !(e.status >= 400 && e.status < 500) || e.status === 401 || e.status === 429) throw e;
      unsupported.add(effKey);
      log.info("llm", "feature.unsupported", "output_config.effort not accepted by " + model, { cid, status: e.status });
      r = await http(c.base + "/messages", { method: "POST", headers: headers(c), body: JSON.stringify(body), signal, cid }, timeout);
    }
    const text = (r.content || []).filter((b) => b.type === "text").map((b) => b.text).join("");
    return { text, finish: r.stop_reason || "", truncated: r.stop_reason === "max_tokens", usage: { out: r.usage && r.usage.output_tokens } };
  }
  // OpenAI-compatible
  const msgs = messages.map((m) => ({
    role: m.role,
    content: m.images && m.images.length
      ? [{ type: "text", text: m.content }, ...m.images.map((i) => ({ type: "image_url", image_url: { url: `data:${i.mime};base64,${i.b64}` } }))]
      : m.content,
  }));
  const key = (f) => c.id + "|" + model + "|" + f;
  const feats = [];
  if (reasoning && !isLocal(c)) feats.push(["reasoning_effort", reasoning]);
  if (json) feats.push(["response_format", { type: "json_object" }]);
  const send = (b) => http(c.base + "/chat/completions", { method: "POST", headers: headers(c), body: JSON.stringify(b), signal, cid }, timeout);
  let active = feats.filter(([f]) => !unsupported.has(key(f)));
  let r;
  for (;;) {
    const body = { model, messages: msgs, temperature, max_tokens: maxTokens, ...Object.fromEntries(active) };
    try { r = await send(body); break; }
    catch (e) {
      if (!(e.status >= 400 && e.status < 500) || !active.length || e.status === 401 || e.status === 429) throw e;
      if (/max_tokens|max_completion_tokens|maximum.*tokens/i.test(String(e.message))) throw e;
      const [drop] = active.shift(); // reasoning_effort first, then response_format
      unsupported.add(key(drop));
      log.info("llm", "feature.unsupported", drop + " not accepted by " + model, { cid, status: e.status });
    }
  }
  const ch = r.choices && r.choices[0];
  const msg = (ch && ch.message) || {};
  let content = msg.content;
  if (Array.isArray(content)) content = content.map((x) => (typeof x === "string" ? x : x.text || "")).join("");
  if (!content || !String(content).includes("{")) content = [content, msg.reasoning_content, msg.reasoning].filter(Boolean).join("\n");
  const u = r.usage || {};
  return { text: content || "", finish: (ch && ch.finish_reason) || "", truncated: !!ch && ch.finish_reason === "length", usage: { out: u.completion_tokens, reasoning: u.completion_tokens_details && u.completion_tokens_details.reasoning_tokens } };
}

async function chat(settings, id, model, messages, opts) {
  return (await chatEx(settings, id, model, messages, opts)).text;
}

// Pull a JSON object out of a model reply (handles ```json fences, <think> blocks, bad quotes and truncated output).
function parseJson(text) {
  let t = String(text || "").replace(/<think>[\s\S]*?<\/think>/gi, "").trim();
  const fence = t.match(/```(?:json)?\s*([\s\S]*?)(```|$)/i);
  if (fence && fence[1].includes("{")) t = fence[1];
  const a = t.indexOf("{");
  if (a < 0) throw new Error("Model reply contained no JSON object");
  const b = t.lastIndexOf("}");
  const body = b > a ? t.slice(a, b + 1) : t.slice(a);
  try { return JSON.parse(body); } catch {}
  const { jsonrepair } = require("jsonrepair");
  try { return JSON.parse(jsonrepair(body)); } catch {}
  return JSON.parse(jsonrepair(t.slice(a))); // truncated reply: repair closes the open brackets
}

module.exports = { PROVIDERS, listModels, chat, chatEx, parseJson, cfgFor, isLocal };
