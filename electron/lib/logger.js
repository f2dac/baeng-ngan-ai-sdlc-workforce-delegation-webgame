// application.log — one JSON object per line (JSONL) in <userData>/logs/.
// Every line: ts, level, src (main|game|ipc|llm|docs|export), event, msg, sid (app session id), cid (correlation id
// that ties one IPC call / pipeline run to all its sub-steps), plus extra fields. Errors include the stack.
// Files rotate at 5 MB (application.log → application.1.log … .5.log). API keys and tokens are redacted.
"use strict";
const fs = require("fs");
const path = require("path");
const os = require("os");
const crypto = require("crypto");

const MAX_BYTES = 5 * 1024 * 1024;
const KEEP = 5;
const LEVELS = { debug: 10, info: 20, warn: 30, error: 40 };
const { AsyncLocalStorage } = require("async_hooks");
const ctx = new AsyncLocalStorage(); // carries the cid into every log line written during one IPC call
let dir = null;
let file = null;
let minLevel = LEVELS.debug;
const sid = crypto.randomBytes(4).toString("hex");

const SECRET_KEYS = /^(api_?key|apikey|authorization|x-api-key|token|password|secret)$/i;
const SECRET_VALUES = /\b(sk-[A-Za-z0-9_\-]{8,}|sk-ant-[A-Za-z0-9_\-]{8,}|llmgtwy_[A-Za-z0-9]{8,}|AIza[0-9A-Za-z_\-]{20,}|nvapi-[A-Za-z0-9_\-]{8,}|Bearer\s+[A-Za-z0-9._\-]{8,})/g;

function mask(s) {
  return String(s).replace(SECRET_VALUES, (m) => m.slice(0, 6) + "…[redacted]");
}

function scrub(v, depth = 0) {
  if (v == null || depth > 6) return v;
  if (typeof v === "string") return mask(v.length > 4000 ? v.slice(0, 4000) + `…[+${v.length - 4000} chars]` : v);
  if (Array.isArray(v)) return v.length > 50 ? [...v.slice(0, 50).map((x) => scrub(x, depth + 1)), `…[+${v.length - 50} items]`] : v.map((x) => scrub(x, depth + 1));
  if (v instanceof Error) return { name: v.name, message: mask(v.message), stack: mask(String(v.stack || "")), cause: v.cause ? scrub(v.cause, depth + 1) : undefined };
  if (typeof v === "object") {
    const out = {};
    for (const [k, x] of Object.entries(v)) {
      if (SECRET_KEYS.test(k)) out[k] = x ? "[redacted]" : x;
      else if (k === "b64" || k === "cardFront" || k === "cardBack") out[k] = x ? `[base64 ${String(x).length} chars]` : x;
      else if (k === "text" && typeof x === "string" && x.length > 300) out[k] = `[text ${x.length} chars]`;
      else out[k] = scrub(x, depth + 1);
    }
    return out;
  }
  return v;
}

function rotate() {
  try {
    if (!fs.existsSync(file) || fs.statSync(file).size < MAX_BYTES) return;
    for (let i = KEEP - 1; i >= 1; i--) {
      const a = path.join(dir, `application.${i}.log`), b = path.join(dir, `application.${i + 1}.log`);
      if (fs.existsSync(a)) fs.renameSync(a, b);
    }
    fs.renameSync(file, path.join(dir, "application.1.log"));
  } catch {}
}

function write(level, src, event, msg, extra) {
  if (!file || LEVELS[level] < minLevel) return;
  const store = ctx.getStore();
  if (extra && extra.cid == null) delete extra.cid;
  const rec = { ts: new Date().toISOString(), level, src, event, msg: mask(msg || ""), sid, ...(store ? { cid: store.cid } : {}), ...scrub(extra || {}) };
  try {
    rotate();
    fs.appendFileSync(file, JSON.stringify(rec) + "\n");
  } catch {}
  if (process.env.BG_LOG_CONSOLE) console.log(`[${rec.ts}] ${level.toUpperCase()} ${src}/${event} ${rec.msg}`);
}

function init(userData, appInfo) {
  dir = path.join(userData, "logs");
  fs.mkdirSync(dir, { recursive: true });
  file = path.join(dir, "application.log");
  write("info", "main", "app.start", "application started", {
    app: appInfo, os: { platform: process.platform, release: os.release(), arch: process.arch, cpus: os.cpus().length, memGB: Math.round(os.totalmem() / 1e9) },
    versions: { electron: process.versions.electron, chrome: process.versions.chrome, node: process.versions.node },
  });
  process.on("uncaughtException", (e) => write("error", "main", "uncaught", e.message, { err: e }));
  process.on("unhandledRejection", (e) => write("error", "main", "unhandled_rejection", String((e && e.message) || e), { err: e }));
}

const cid = () => crypto.randomBytes(3).toString("hex");
const log = {
  debug: (src, ev, msg, x) => write("debug", src, ev, msg, x),
  info: (src, ev, msg, x) => write("info", src, ev, msg, x),
  warn: (src, ev, msg, x) => write("warn", src, ev, msg, x),
  error: (src, ev, msg, x) => write("error", src, ev, msg, x),
};

function setLevel(name) { if (LEVELS[name]) minLevel = LEVELS[name]; }

// Last n lines (for the in-app viewer / "copy for bug report").
function tail(n = 300, filter = {}) {
  if (!file || !fs.existsSync(file)) return [];
  const lines = fs.readFileSync(file, "utf8").trim().split("\n").slice(-5000);
  let recs = lines.map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean);
  if (filter.level) recs = recs.filter((r) => LEVELS[r.level] >= LEVELS[filter.level]);
  if (filter.cid) recs = recs.filter((r) => r.cid === filter.cid);
  return recs.slice(-n);
}

module.exports = { ctx, init, log, cid, tail, setLevel, scrub, mask, sid, dir: () => dir, file: () => file };
