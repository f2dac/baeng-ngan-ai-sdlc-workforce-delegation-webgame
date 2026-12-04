// Copies godot/web/bridge.js into the "Web (for Electron)" export preset as html/head_include.
// Run: node tools/set_head_include.js
const fs = require("fs"), path = require("path");
const root = path.join(__dirname, "..");
const js = fs.readFileSync(path.join(root, "godot/web/bridge.js"), "utf8").trim();
const file = path.join(root, "godot/export_presets.cfg");
let cfg = fs.readFileSync(file, "utf8");
const value = js.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
cfg = cfg.replace(/^html\/head_include=".*?(?<!\\)"$/ms, () => 'html/head_include="' + value + '"');
fs.writeFileSync(file, cfg);
console.log("head_include set,", value.length, "chars");
