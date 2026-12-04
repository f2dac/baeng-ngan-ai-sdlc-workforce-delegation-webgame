// Browser stand-in for electron/lib/logger.js: same API, writes to the console (warnings and errors only).
"use strict";
const noop = () => {};
const out = (lv) => (src, ev, msg, x) => { if (lv === "warn" || lv === "error") console[lv](`[${src}/${ev}] ${msg || ""}`, x || ""); };
const log = { debug: noop, info: noop, warn: out("warn"), error: out("error") };
const ctx = { run: (_s, fn) => fn(), getStore: () => null };
module.exports = { ctx, log, init: noop, cid: () => Math.random().toString(16).slice(2, 8), tail: () => [], setLevel: noop, scrub: (x) => x, mask: (x) => x, sid: "web", dir: () => "", file: () => "" };
