// Web build of Baeng Ngan: provides window.baengngan (the same API the Electron preload gives the game),
// implemented in the browser:
//  • AI: the same question pipeline as the desktop app, with each visitor's OWN provider and API key (BYOK).
//    Keys stay in the visitor's browser; the site has no key of its own.
//  • settings + history: localStorage on this device
//  • context files: read in the browser (text, md, html, docx, pptx, xlsx, odt, pdf, images)
//  • PDF: the report opens in a new tab with the print dialog (Save as PDF); PNG: download
"use strict";
const pipeline = require("../../electron/lib/pipeline.js");
const { html: reportHtml } = require("../../electron/lib/report_html.js");

const VERSION = "__VERSION__";
const { PROVIDERS, listModels } = require("../../electron/lib/providers.js");

// BYOK: every visitor connects their own AI provider. Keys are kept in this browser only (localStorage) and are
// sent from the browser straight to the provider. Providers that block browser requests (CORS) go through this
// site's relay (/api/relay/<host>/…), which forwards the request and stores nothing.
const RELAY_HOSTS = ["api.llmgateway.io"];
const EXTRA = { llmgateway: { name: "LLM Gateway (llmgateway.io)", kind: "openai", base: "https://api.llmgateway.io/v1", key: "required" } };
const WEB_IDS = ["lmstudio", "ollama", "openai", "anthropic", "gemini", "openrouter", "llmgateway"];

const _fetch = window.fetch.bind(window);
window.fetch = (input, init) => {
  try {
    const u = new URL(typeof input === "string" ? input : input.url, location.href);
    if (RELAY_HOSTS.includes(u.host)) return _fetch(location.origin + "/api/relay/" + u.host + u.pathname + u.search, init);
  } catch {}
  return _fetch(input, init);
};

const DEFAULTS = {
  language: "th",
  ai: { provider: "", model: "" },
  general: { temperature: 0.7, timeoutSec: 300, contextChars: 24000, batchSize: 5, sendImages: true, defaultTeamSize: 10, defaultDays: 60,
    crt: true, matrixRain: true, typewriter: true, fullscreen: false, saveHistory: true, askSave: true, questionsPerPerson: 15, fastMode: true, parallel: 0, theme: "matrix" },
};

const deepMerge = (a, b) => {
  const out = { ...a };
  for (const [k, v] of Object.entries(b || {})) out[k] = v && typeof v === "object" && !Array.isArray(v) && a[k] && typeof a[k] === "object" ? deepMerge(a[k], v) : v;
  return out;
};
const lsGet = (k, d) => { try { const v = localStorage.getItem(k); return v ? JSON.parse(v) : d; } catch { return d; } };
const lsSet = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch (e) { throw new Error("Browser storage is full: delete some history entries. (" + e.message + ")"); } };

// full settings incl. keys (never returned to the game page as-is)
function rawSettings() {
  const s = deepMerge({ ...DEFAULTS, providers: {}, customProviders: [] }, lsGet("bg.settings", {}));
  s.providers = s.providers || {};
  s.customProviders = s.customProviders || [];
  return s;
}
// settings as the pipeline needs them: the llmgateway preset is passed as a custom provider
function engineSettings() {
  const s = rawSettings();
  const presets = Object.entries(EXTRA).map(([id, p]) => ({ id, name: p.name, kind: p.kind, base: (s.providers[id] && s.providers[id].base) || p.base }));
  return { ...s, customProviders: [...s.customProviders, ...presets] };
}
function publicSettings(s) {
  const c = JSON.parse(JSON.stringify(s));
  for (const p of Object.values(c.providers || {})) {
    p.hasKey = !!p.apiKey;
    p.keyMask = p.apiKey ? (p.apiKey.length > 12 ? p.apiKey.slice(0, 5) + "••••••" + p.apiKey.slice(-4) : "••••••") : "";
    delete p.apiKey;
  }
  return c;
}
function saveRaw(s) { lsSet("bg.settings", s); return s; }
function applyFromPage(incoming) {
  const cur = rawSettings();
  const next = deepMerge(cur, incoming || {});
  for (const [id, p] of Object.entries((incoming && incoming.providers) || {})) {
    const old = cur.providers[id] || {};
    next.providers[id] = { ...old, ...p };
    if (p.apiKey === undefined) next.providers[id].apiKey = old.apiKey;
    if (p.clearKey) next.providers[id].apiKey = "";
    delete next.providers[id].clearKey; delete next.providers[id].hasKey; delete next.providers[id].keyMask;
  }
  return saveRaw(next);
}
function providerList() {
  const s = rawSettings();
  return [...WEB_IDS.map((id) => ({ id, ...(PROVIDERS[id] || EXTRA[id]), custom: false })),
    ...s.customProviders.map((c) => ({ id: c.id, name: c.name, kind: c.kind, base: c.base, key: "optional", custom: true }))];
}
async function connect({ id, base, apiKey }) {
  const patch = { providers: { [id]: {} } };
  if (base !== undefined) patch.providers[id].base = base;
  if (apiKey) patch.providers[id].apiKey = apiKey;
  applyFromPage(patch);
  try {
    const models = await listModels(engineSettings(), id);
    applyFromPage({ providers: { [id]: { connected: true, models: models.slice(0, 500), checkedAt: new Date().toISOString(), error: "" } } });
  } catch (e) {
    const msg = /Failed to fetch|NetworkError|CORS/i.test(String(e.message)) ? "This provider cannot be reached from a web page (browser blocked the request). Use another provider or the desktop app." : String(e.message || e);
    applyFromPage({ providers: { [id]: { connected: false, error: msg, checkedAt: new Date().toISOString() } } });
  }
  return publicSettings(rawSettings());
}

// ── files picked or dropped ──
const files = new Map();
let fileSeq = 0;
const keep = (f) => { const id = "web:" + (++fileSeq) + ":" + f.name; files.set(id, f); return id; };

const TEXT_EXT = /\.(md|markdown|txt|csv|tsv|json|ya?ml|xml|log|ini|toml|js|ts|tsx|jsx|py|java|go|rs|cs|php|rb|kt|swift|sql|sh|gd|css|scss|vue|svelte|c|cpp|h)$/i;
const IMG = { png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", webp: "image/webp", gif: "image/gif", bmp: "image/bmp" };
const MAX_CHARS = 120000;
const decodeXml = (s) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n)).replace(/&amp;/g, "&");
const stripTags = (s) => decodeXml(s.replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ").replace(/<br\s*\/?>|<\/p>|<\/div>|<\/h\d>|<\/li>/gi, "\n").replace(/<[^>]+>/g, " ")).replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n\n").trim();
const num = (s) => +(s.match(/(\d+)\.xml$/) || [0, 0])[1];
async function zipTexts(buf, filter) {
  const JSZip = require("jszip");
  const zip = await JSZip.loadAsync(buf);
  const names = Object.keys(zip.files).filter(filter).sort((a, b) => num(a) - num(b));
  const out = [];
  for (const n of names) out.push(await zip.files[n].async("string"));
  return out;
}
const b64 = (buf) => { let s = ""; const u = new Uint8Array(buf); for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000)); return btoa(s); };

async function extractFile(f) {
  const name = f.name;
  const ext = (name.split(".").pop() || "").toLowerCase();
  if (f.size > 60 * 1024 * 1024) throw new Error("File is larger than 60 MB");
  const buf = await f.arrayBuffer();
  if (IMG[ext]) {
    if (f.size > 8 * 1024 * 1024) throw new Error("Image is larger than 8 MB");
    return { name, type: "image", bytes: f.size, text: "", image: { mime: IMG[ext], b64: b64(buf) } };
  }
  const utf8 = () => new TextDecoder("utf-8").decode(buf);
  let text = "";
  if (TEXT_EXT.test(name)) text = utf8();
  else if (ext === "html" || ext === "htm") text = stripTags(utf8());
  else if (ext === "docx") text = (await require("mammoth/mammoth.browser.js").extractRawText({ arrayBuffer: buf })).value;
  else if (ext === "pdf") {
    const { extractText, getDocumentProxy } = await import("unpdf");
    const pdf = await getDocumentProxy(new Uint8Array(buf));
    const r = await extractText(pdf, { mergePages: false });
    text = (r.text || []).map((t, i) => `--- page ${i + 1} ---\n${t}`).join("\n");
  } else if (ext === "pptx") {
    const runs = (x) => (x.match(/<a:t>([\s\S]*?)<\/a:t>/g) || []).map((t) => decodeXml(t.replace(/<\/?a:t>/g, ""))).join(" ");
    const slides = await zipTexts(buf, (n) => /^ppt\/slides\/slide\d+\.xml$/.test(n));
    text = slides.map((s, i) => `--- slide ${i + 1} ---\n${runs(s)}`).join("\n");
  } else if (ext === "xlsx") {
    const [shared] = await zipTexts(buf, (n) => n === "xl/sharedStrings.xml");
    const strs = shared ? (shared.match(/<si>[\s\S]*?<\/si>/g) || []).map((si) => decodeXml((si.match(/<t[^>]*>([\s\S]*?)<\/t>/g) || []).map((t) => t.replace(/<[^>]+>/g, "")).join(""))) : [];
    const sheets = await zipTexts(buf, (n) => /^xl\/worksheets\/sheet\d+\.xml$/.test(n));
    text = sheets.map((s, i) => `--- sheet ${i + 1} ---\n` + (s.match(/<row[\s\S]*?<\/row>/g) || []).map((r) => (r.match(/<c[^>]*?(?:\/>|>[\s\S]*?<\/c>)/g) || []).map((c) => {
      const v = (c.match(/<v>([\s\S]*?)<\/v>/) || [])[1];
      if (/t="s"/.test(c) && v != null) return strs[+v] || "";
      return decodeXml(v != null ? v : (c.match(/<t[^>]*>([\s\S]*?)<\/t>/) || [])[1] || "");
    }).join(" | ")).join("\n")).join("\n");
  } else if (["odt", "ods", "odp"].includes(ext)) {
    const [content] = await zipTexts(buf, (n) => n === "content.xml");
    text = content ? stripTags(content.replace(/<text:(p|h)[^>]*>/g, "\n")) : "";
  } else if (["doc", "ppt", "xls"].includes(ext)) {
    throw new Error("Old binary Office format: please save it as .docx / .pptx / .xlsx");
  } else {
    const u = new Uint8Array(buf.slice(0, 4096));
    if (u.includes(0)) throw new Error("Unsupported file type ." + ext);
    text = utf8();
  }
  text = String(text || "").replace(/\r/g, "").replace(/\u0000/g, "").trim();
  const truncated = text.length > MAX_CHARS;
  if (truncated) text = text.slice(0, MAX_CHARS);
  return { name, type: ext || "text", bytes: f.size, text, chars: text.length, truncated };
}

function pickFiles() {
  return new Promise((resolve) => {
    const inp = document.createElement("input");
    inp.type = "file";
    inp.multiple = true;
    inp.accept = ".md,.txt,.docx,.pdf,.pptx,.xlsx,.odt,.ods,.odp,.html,.htm,.csv,.json,.yaml,.yml,.xml,.png,.jpg,.jpeg,.webp,.gif,.bmp";
    inp.onchange = () => resolve(Array.from(inp.files || []).map(keep));
    inp.oncancel = () => resolve([]);
    inp.click();
  });
}

// ── history (localStorage) ──
const HKEY = "bg.history";
function historyList() {
  return (lsGet(HKEY, [])).map((id) => {
    const s = lsGet("bg.h." + id, null);
    if (!s) return null;
    return { id, created: s.created, project: s.project && (s.project.name || (s.project.brief && s.project.brief.title) || String(s.project.details || "").slice(0, 60)), lang: s.lang,
      members: (s.members || []).length, files: [], avg: s.summary && s.summary.avg, revs: Array.isArray(s.revisions) ? s.revisions.length : 1 };
  }).filter(Boolean).sort((a, b) => String(b.created).localeCompare(String(a.created)));
}
function historySave(session) {
  const id = String(session.id || "").replace(/[^a-zA-Z0-9_-]/g, "") || new Date().toISOString().replace(/[:.]/g, "-");
  lsSet("bg.h." + id, { ...session, id });
  const ids = lsGet(HKEY, []);
  if (!ids.includes(id)) { ids.push(id); lsSet(HKEY, ids); }
  return { id, dir: "browser storage" };
}

// ── export / share ──
function download(blob, name) {
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = name;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 2000);
}
const pngBlob = (b) => new Blob([Uint8Array.from(atob(b), (c) => c.charCodeAt(0))], { type: "image/png" });

function printReport(payload) {
  const w = window.open("", "_blank");
  if (!w) throw new Error("Allow pop-ups for this site to save the PDF");
  w.document.open();
  w.document.write(reportHtml(payload).replace("</body>", "<script>window.onload=function(){setTimeout(function(){window.print()},300)}<\/script></body>"));
  w.document.close();
  return { path: "print dialog → Save as PDF" };
}

async function share({ platform, b64: img, text }) {
  if (platform === "copy-text" || platform === "copy-link") { await navigator.clipboard.writeText(platform === "copy-link" ? location.href : text || ""); return { copied: "text" }; }
  if (img && window.ClipboardItem) { try { await navigator.clipboard.write([new ClipboardItem({ "image/png": pngBlob(img) })]); } catch {} }
  if (platform === "copy-image") return { copied: "image" };
  const t = encodeURIComponent((text || "") + " " + location.origin);
  const urls = { x: `https://x.com/intent/post?text=${t}`, facebook: `https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(location.origin)}`, instagram: "https://www.instagram.com/",
    line: `https://social-plugins.line.me/lineit/share?url=${encodeURIComponent(location.origin)}&text=${t}`, linkedin: `https://www.linkedin.com/sharing/share-offsite/?url=${encodeURIComponent(location.origin)}` };
  if (!urls[platform]) throw new Error("Not available on the web: " + platform);
  window.open(urls[platform], "_blank", "noopener");
  return { opened: platform, imageInClipboard: !!img };
}

// ── API ──
let running = null;
const progressCbs = [];
const progress = (p) => { for (const cb of progressCbs) { try { cb(p); } catch {} } };
const handlers = {
  "app.info": () => ({ version: VERSION, web: true }),
  "settings.get": () => publicSettings(rawSettings()),
  "settings.set": (s) => publicSettings(applyFromPage(s)),
  // full screen on the web is requested by the game itself from the click (see scene_settings.gd)
  "settings.fullscreen": (a) => !!(a && typeof a === "object" ? a.on : a),
  "providers.list": () => providerList(),
  "providers.connect": (a) => connect(a),
  "providers.disconnect": ({ id }) => publicSettings(applyFromPage({ providers: { [id]: { connected: false, models: [], clearKey: true } } })),
  "providers.refreshAll": async () => {
    for (const [id, p] of Object.entries(rawSettings().providers)) {
      if (!p.connected) continue;
      try { const models = await listModels(engineSettings(), id); applyFromPage({ providers: { [id]: { models: models.slice(0, 500), checkedAt: new Date().toISOString(), error: "" } } }); }
      catch (e) { applyFromPage({ providers: { [id]: { error: String(e.message || e) } } }); }
    }
    return publicSettings(rawSettings());
  },
  "providers.addCustom": ({ name, kind, base }) => {
    const s = rawSettings();
    const id = "custom-" + Date.now().toString(36);
    s.customProviders.push({ id, name: String(name || "Custom").slice(0, 40), kind: kind === "anthropic" ? "anthropic" : "openai", base });
    saveRaw(s);
    return { id };
  },
  "providers.removeCustom": ({ id }) => {
    const s = rawSettings();
    s.customProviders = s.customProviders.filter((c) => c.id !== id);
    delete s.providers[id];
    if (s.ai && s.ai.provider === id) s.ai = { provider: "", model: "" };
    return publicSettings(saveRaw(s));
  },
  "providers.models": ({ provider }) => listModels(engineSettings(), provider),
  "providers.test": async ({ provider, model }) => {
    const s = engineSettings();
    const models = await listModels(s, provider);
    let reply = "";
    if (model) reply = await require("../../electron/lib/providers.js").chat(s, provider, model, [{ role: "user", content: 'Reply with JSON {"ok": true}' }], { maxTokens: 50, temperature: 0 });
    return { models: models.length, reply: String(reply).slice(0, 200) };
  },
  "docs.pick": () => pickFiles(),
  "docs.extract": async ({ paths }) => {
    const out = [];
    for (const p of paths || []) {
      const f = files.get(p);
      if (!f) { out.push({ path: p, name: String(p).split(":").slice(2).join(":") || p, error: "File not found (pick it again)" }); continue; }
      try { out.push({ path: p, ...(await extractFile(f)) }); } catch (e) { out.push({ path: p, name: f.name, error: String(e.message || e) }); }
    }
    return out;
  },
  "pipeline.run": async (req) => {
    if (running) running.abort();
    const ac = new AbortController();
    running = ac;
    try {
      if (!req.ai || !req.ai.provider || !req.ai.model) throw new Error("Connect your own AI provider and API key first (Settings → AI Provider), or use the built-in question bank.");
      return await pipeline.run(engineSettings(), req, progress, ac.signal);
    } finally { if (running === ac) running = null; }
  },
  "pipeline.cancel": () => { if (running) running.abort(); return true; },
  "history.list": () => historyList(),
  "history.save": (s) => historySave(s),
  "history.get": ({ id }) => { const s = lsGet("bg.h." + id, null); if (!s) throw new Error("Not found"); return s; },
  "history.delete": ({ id }) => { localStorage.removeItem("bg.h." + id); lsSet(HKEY, lsGet(HKEY, []).filter((x) => x !== id)); return true; },
  "history.open": () => null,
  "export.pdf": (payload) => printReport(payload),
  "export.png": ({ b64: img, fileName }) => { download(pngBlob(img), fileName || "card.png"); return { path: fileName || "card.png" }; },
  "share": (p) => share(p),
  "log.write": ({ level, event, msg }) => { if (level === "error" || level === "warn") console[level]("[game]", event, msg); return true; },
  "log.tail": () => [],
  "log.open": () => null,
  "open.external": ({ url }) => { if (/^https?:\/\//.test(url)) window.open(url, "_blank", "noopener"); return true; },
};

window.baengngan = {
  web: true,
  invoke: async (method, args) => {
    const fn = handlers[method];
    if (!fn) throw new Error("Unknown method " + method);
    return fn(args || {});
  },
  onProgress: (cb) => { progressCbs.push(cb); },
  pathForFile: (f) => keep(f),
};
