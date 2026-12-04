// Electron shell for the แบ่งงาน Godot web export.
// Serves ./game through a privileged app:// protocol (Godot's .wasm/.pck can't load over file://),
// sends cross-origin-isolation headers, and gives the game a small IPC API (window.baengngan.invoke):
// settings, LLM providers, document extraction, the question pipeline, history, PDF/PNG export and sharing.
const { app, BrowserWindow, protocol, shell, Menu, net, ipcMain, dialog } = require("electron");
const path = require("path");
const fs = require("fs");
const { pathToFileURL } = require("url");
const store = require("./lib/store");
const providers = require("./lib/providers");
const docs = require("./lib/docs");
const pipeline = require("./lib/pipeline");
const exporter = require("./lib/export");
const logger = require("./lib/logger");
const { log } = logger;

const GAME_DIR = path.join(__dirname, "game");
const MIME = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".wasm": "application/wasm",
  ".pck": "application/octet-stream", ".png": "image/png", ".svg": "image/svg+xml",
  ".json": "application/json", ".ico": "image/x-icon", ".css": "text/css",
};

protocol.registerSchemesAsPrivileged([
  { scheme: "app", privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } },
]);

let mainWin = null;
let running = null; // AbortController of the running pipeline

function createWindow() {
  const s = store.loadSettings();
  const win = new BrowserWindow({
    width: 1280, height: 760, minWidth: 960, minHeight: 600, fullscreen: !!(s.general && s.general.fullscreen),
    backgroundColor: "#040906", title: "แบ่งงาน · Baeng Ngan", autoHideMenuBar: true,
    webPreferences: { preload: path.join(__dirname, "preload.js"), contextIsolation: true, sandbox: true },
  });
  mainWin = win;
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https?:\/\//.test(url)) shell.openExternal(url);
    return { action: "deny" };
  });
  win.webContents.on("will-navigate", (e, url) => {
    if (!url.startsWith("app://")) { e.preventDefault(); if (/^https?:\/\//.test(url)) shell.openExternal(url); }
  });
  const hasGame = fs.existsSync(path.join(GAME_DIR, "index.html"));
  if (hasGame) win.loadURL("app://game/index.html");
  else win.loadFile(path.join(__dirname, "missing.html"));
  win.webContents.on("console-message", (e) => { const lv = e.level === "error" ? "error" : e.level === "warning" ? "warn" : null; if (lv) log[lv]("game", "console", e.message, { line: e.lineNumber, src: e.sourceId }); });
  win.webContents.on("render-process-gone", (_e, d) => log.error("main", "renderer_gone", d.reason, d));
  win.webContents.on("did-fail-load", (_e, code, desc, url) => log.error("main", "load_failed", desc, { code, url }));
  win.on("enter-full-screen", () => win.setMenuBarVisibility(false));
}

const progress = (p) => {
  if (p.stage !== "activity") log.debug("llm", "pipeline.progress", p.message || p.stage, { cid: running && running.cid, ...p }); if (mainWin && !mainWin.isDestroyed()) mainWin.webContents.send("bg:progress", p); };

const API = {
  "app.info": () => ({ version: app.getVersion(), electron: process.versions.electron, userData: app.getPath("userData") }),
  "settings.get": () => store.publicSettings(store.loadSettings()),
  "settings.set": (s) => store.publicSettings(store.applyFromPage(store.loadSettings(), s)),
  "settings.fullscreen": (a) => { const on = a && typeof a === "object" ? !!a.on : !!a; if (mainWin) mainWin.setFullScreen(on); return on; },
  "providers.list": () => [...Object.entries(providers.PROVIDERS).map(([id, p]) => ({ id, ...p })),
    ...(store.loadSettings().customProviders || []).map((c) => ({ id: c.id, name: c.name, kind: c.kind, base: c.base, key: "optional", custom: true }))],
  // Connect = save URL/key, test it by fetching the live model list, remember the result.
  "providers.connect": async ({ id, base, apiKey }) => {
    const s = store.loadSettings();
    const patch = { providers: { [id]: {} } };
    if (base !== undefined) patch.providers[id].base = base;
    if (apiKey) patch.providers[id].apiKey = apiKey;
    let next = store.applyFromPage(s, patch);
    try {
      const models = await providers.listModels(next, id);
      next = store.applyFromPage(next, { providers: { [id]: { connected: true, models: models.slice(0, 500), checkedAt: new Date().toISOString(), error: "" } } });
    } catch (e) {
      next = store.applyFromPage(next, { providers: { [id]: { connected: false, error: String(e.message || e), checkedAt: new Date().toISOString() } } });
    }
    return store.publicSettings(next);
  },
  "providers.disconnect": ({ id }) => store.publicSettings(store.applyFromPage(store.loadSettings(), { providers: { [id]: { connected: false, models: [], clearKey: true } } })),
  "providers.refreshAll": async () => {
    let s = store.loadSettings();
    for (const [id, p] of Object.entries(s.providers || {})) {
      if (!p.connected) continue;
      try { const models = await providers.listModels(s, id); s = store.applyFromPage(s, { providers: { [id]: { models: models.slice(0, 500), checkedAt: new Date().toISOString(), error: "" } } }); }
      catch (e) { s = store.applyFromPage(s, { providers: { [id]: { error: String(e.message || e) } } }); }
    }
    return store.publicSettings(s);
  },
  "providers.addCustom": ({ name, kind, base }) => {
    const s = store.loadSettings();
    const id = "custom-" + Date.now().toString(36);
    const list = [...(s.customProviders || []), { id, name: String(name || "Custom").slice(0, 40), kind: kind === "anthropic" ? "anthropic" : "openai", base }];
    store.saveSettings({ ...s, customProviders: list });
    return { id };
  },
  "providers.removeCustom": ({ id }) => {
    const s = store.loadSettings();
    s.customProviders = (s.customProviders || []).filter((c) => c.id !== id);
    if (s.providers) delete s.providers[id];
    if (s.ai && s.ai.provider === id) s.ai = { provider: "ollama", model: "" };
    return store.publicSettings(store.saveSettings(s));
  },
  "providers.models": ({ provider }) => providers.listModels(store.loadSettings(), provider),
  "providers.test": async ({ provider, model }) => {
    const s = store.loadSettings();
    const models = await providers.listModels(s, provider);
    let reply = "";
    if (model) reply = await providers.chat(s, provider, model, [{ role: "user", content: 'Reply with JSON {"ok": true}' }], { maxTokens: 50, temperature: 0 });
    return { models: models.length, reply: String(reply).slice(0, 200) };
  },
  "docs.pick": async () => {
    const r = await dialog.showOpenDialog(mainWin, { properties: ["openFile", "multiSelections"], filters: [
      { name: "Documents & images", extensions: ["md", "txt", "docx", "pdf", "pptx", "xlsx", "odt", "ods", "odp", "rtf", "html", "htm", "csv", "json", "yaml", "yml", "xml", "png", "jpg", "jpeg", "webp", "gif", "bmp"] },
      { name: "All files", extensions: ["*"] }] });
    return r.canceled ? [] : r.filePaths;
  },
  "docs.extract": ({ paths }) => docs.extract(paths),
  "pipeline.run": async (req) => {
    if (running) running.abort();
    running = new AbortController();
    running.cid = req.__cid;
    const ac = running;
    try { return await pipeline.run(store.loadSettings(), req, progress, ac.signal); }
    finally { if (running === ac) running = null; }
  },
  "pipeline.cancel": () => { if (running) running.abort(); return true; },
  "history.list": () => store.historyList(),
  "history.save": (session) => store.historySave(session),
  "history.get": ({ id }) => store.historyGet(id),
  "history.delete": ({ id }) => store.historyDelete(id),
  "history.open": ({ id }) => store.openPath(store.historyFolder(id)),
  "export.pdf": (payload) => exporter.exportPdf(payload),
  "export.png": (payload) => exporter.savePng(payload),
  "share": (payload) => exporter.share(payload),
  "log.write": ({ level, event, msg, data }) => { (log[level] || log.info)("game", event || "game", msg, data); return true; },
  "log.tail": ({ n, level, cid }) => logger.tail(n || 300, { level, cid }),
  "log.open": () => shell.openPath(logger.dir()),
  "open.external": ({ url }) => (/^https?:\/\//.test(url) ? shell.openExternal(url) : null),
};

const QUIET = new Set(["log.write", "log.tail", "settings.get"]);
// Big payloads (a whole saved session, rendered pages) would bloat the log: keep only their shape.
const BULKY = new Set(["history.save", "export.pdf", "export.png", "share"]);
function logArgs(method, a) {
  if (!BULKY.has(method) || !a || typeof a !== "object") return a;
  const out = {};
  for (const [k, v] of Object.entries(a)) out[k] = typeof v === "string" ? (v.length > 120 ? `[${v.length} chars]` : v) : Array.isArray(v) ? `[array ${v.length}]` : v && typeof v === "object" ? `[object ${Object.keys(v).length} keys]` : v;
  return out;
}
ipcMain.handle("bg:invoke", async (_e, method, args) => {
  const fn = API[method];
  const id = logger.cid();
  if (!fn) { log.error("ipc", "unknown_method", method, { cid: id }); throw new Error("Unknown method " + method); }
  const t0 = Date.now();
  if (!QUIET.has(method)) log.info("ipc", "call", method, { cid: id, method, args: logArgs(method, args) });
  try {
    if (args && typeof args === "object") args.__cid = id;
    const r = await logger.ctx.run({ cid: id }, () => fn(args || {}));
    if (!QUIET.has(method)) log.info("ipc", "ok", method, { cid: id, method, ms: Date.now() - t0 });
    return r;
  } catch (e) {
    log.error("ipc", "fail", method + ": " + (e && e.message), { cid: id, method, ms: Date.now() - t0, err: e });
    throw e;
  }
});

app.whenReady().then(() => {
  logger.init(app.getPath("userData"), { name: app.getName(), version: app.getVersion(), packaged: app.isPackaged });
  Menu.setApplicationMenu(null);
  protocol.handle("app", async (req) => {
    const { pathname } = new URL(req.url);
    const rel = decodeURIComponent(pathname).replace(/^\/+/, "");
    const file = path.normalize(path.join(GAME_DIR, rel));
    if (!file.startsWith(GAME_DIR) || !fs.existsSync(file)) return new Response("Not found", { status: 404 });
    const res = await net.fetch(pathToFileURL(file).toString());
    const headers = new Headers(res.headers);
    headers.set("Content-Type", MIME[path.extname(file).toLowerCase()] || "application/octet-stream");
    headers.set("Cross-Origin-Opener-Policy", "same-origin");
    headers.set("Cross-Origin-Embedder-Policy", "require-corp");
    headers.set("Cross-Origin-Resource-Policy", "same-origin");
    return new Response(res.body, { status: 200, headers });
  });
  createWindow();
  app.on("activate", () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
});

app.on("window-all-closed", () => {
  log.info("main", "app.quit", "all windows closed"); if (process.platform !== "darwin") app.quit(); });

// F11 toggles full screen
app.on("browser-window-created", (_e, win) => {
  win.webContents.on("before-input-event", (event, input) => {
    if (input.type === "keyDown" && input.key === "F11") { win.setFullScreen(!win.isFullScreen()); event.preventDefault(); }
  });
});
