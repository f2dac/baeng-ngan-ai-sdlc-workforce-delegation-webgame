// Settings + evaluation history, stored as JSON in the app's user-data folder.
"use strict";
const fs = require("fs");
const path = require("path");
const { app, shell } = require("electron");

const DEFAULTS = {
  language: "th",
  ai: { provider: "ollama", model: "" },
  providers: {},            // { [id]: { base, apiKey, connected, models, checkedAt, error } }
  customProviders: [],      // [{ id, name, kind: "openai"|"anthropic", base }]
  general: {
    temperature: 0.7,
    timeoutSec: 300,
    contextChars: 24000,
    batchSize: 5,
    sendImages: true,
    defaultTeamSize: 10,
    defaultDays: 60,
    crt: true,
    matrixRain: true,
    typewriter: true,
    fullscreen: false,
    saveHistory: true,
    askSave: true,
    questionsPerPerson: 15,
    theme: "matrix",          // matrix | light_universe | dark_universe
    fastMode: true,          // low reasoning effort + parallel requests while writing questions
    parallel: 0,             // 0 = auto (cloud 6, local 1)
  },
};

const dir = () => app.getPath("userData");
const settingsFile = () => path.join(dir(), "settings.json");
const historyDir = () => path.join(dir(), "history");

function deepMerge(a, b) {
  const out = { ...a };
  for (const [k, v] of Object.entries(b || {})) out[k] = v && typeof v === "object" && !Array.isArray(v) && a[k] && typeof a[k] === "object" ? deepMerge(a[k], v) : v;
  return out;
}

function loadSettings() {
  try { return deepMerge(DEFAULTS, JSON.parse(fs.readFileSync(settingsFile(), "utf8"))); }
  catch { return JSON.parse(JSON.stringify(DEFAULTS)); }
}

function saveSettings(s) {
  const merged = deepMerge(DEFAULTS, s || {});
  fs.mkdirSync(dir(), { recursive: true });
  fs.writeFileSync(settingsFile(), JSON.stringify(merged, null, 2));
  return merged;
}

// Settings as the page sees them: API keys are never sent back, only whether one is set.
function publicSettings(s) {
  const c = JSON.parse(JSON.stringify(s));
  for (const p of Object.values(c.providers || {})) {
    p.hasKey = !!p.apiKey;
    p.keyMask = p.apiKey ? (p.apiKey.length > 12 ? p.apiKey.slice(0, 7) + "••••••" + p.apiKey.slice(-4) : "••••••") : "";
    delete p.apiKey;
  }
  return c;
}

function applyFromPage(cur, incoming) {
  const next = deepMerge(cur, incoming || {});
  // keep stored keys unless the page sent a new one; empty string "" with clearKey removes it
  for (const [id, p] of Object.entries((incoming && incoming.providers) || {})) {
    const old = (cur.providers && cur.providers[id]) || {};
    next.providers[id] = { ...old, ...p };
    if (p.apiKey === undefined) next.providers[id].apiKey = old.apiKey;
    if (p.clearKey) next.providers[id].apiKey = "";
    delete next.providers[id].clearKey; delete next.providers[id].hasKey;
  }
  return saveSettings(next);
}

const safeId = (id) => String(id || "").replace(/[^a-zA-Z0-9_-]/g, "");

function historyList() {
  const d = historyDir();
  if (!fs.existsSync(d)) return [];
  return fs.readdirSync(d).map((id) => {
    try {
      const s = JSON.parse(fs.readFileSync(path.join(d, id, "session.json"), "utf8"));
      const files = fs.readdirSync(path.join(d, id)).filter((f) => f !== "session.json");
      return { id, created: s.created, project: s.project && (s.project.name || (s.project.brief && s.project.brief.title) || String(s.project.details || "").slice(0, 60)), lang: s.lang, members: (s.members || []).length, files, avg: s.summary && s.summary.avg, revs: Array.isArray(s.revisions) ? s.revisions.length : 1 };
    } catch { return null; }
  }).filter(Boolean).sort((a, b) => String(b.created).localeCompare(String(a.created)));
}

function historySave(session) {
  const id = safeId(session.id) || new Date().toISOString().replace(/[:.]/g, "-");
  const d = path.join(historyDir(), id);
  fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(path.join(d, "session.json"), JSON.stringify({ ...session, id }, null, 1));
  return { id, dir: d };
}

function historyGet(id) {
  return JSON.parse(fs.readFileSync(path.join(historyDir(), safeId(id), "session.json"), "utf8"));
}

function historyDelete(id) {
  const d = path.join(historyDir(), safeId(id));
  if (fs.existsSync(d)) fs.rmSync(d, { recursive: true, force: true });
  return true;
}

function historyFolder(id) {
  const d = id ? path.join(historyDir(), safeId(id)) : historyDir();
  fs.mkdirSync(d, { recursive: true });
  return d;
}

function openPath(p) { return shell.openPath(p); }

module.exports = { DEFAULTS, loadSettings, saveSettings, publicSettings, applyFromPage, historyList, historySave, historyGet, historyDelete, historyFolder, openPath };
