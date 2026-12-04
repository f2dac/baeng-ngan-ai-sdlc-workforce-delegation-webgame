// Fails early with a clear message if the Godot web export is missing.
const fs = require("fs"), path = require("path");
const dir = path.join(__dirname, "..", "game");
const need = ["index.html", "index.js", "index.wasm", "index.pck"];
const missing = need.filter((f) => !fs.existsSync(path.join(dir, f)));
if (missing.length) {
  console.error("\n[แบ่งงาน] Godot web export not found in electron/game/ (missing: " + missing.join(", ") + ").");
  console.error("Open godot/project.godot in Godot 4.7 -> Project > Export... -> 'Web (for Electron)' -> Export Project.\n");
  process.exit(1);
}
console.log("[แบ่งงาน] Godot web export found.");
