// Copies electron/package.json "version" into godot/project.godot (application/config/version),
// so the header label "[แบ่งงาน vX.Y.Z]" always shows the version of the installer being built.
"use strict";
const fs = require("fs");
const path = require("path");
const root = path.join(__dirname, "..");
const ver = require(path.join(root, "electron", "package.json")).version;
const f = path.join(root, "godot", "project.godot");
const src = fs.readFileSync(f, "utf8");
const out = /config\/version=".*?"/.test(src) ? src.replace(/config\/version=".*?"/, `config/version="${ver}"`) : src.replace(/(config\/name=.*\n)/, `$1config/version="${ver}"\n`);
fs.writeFileSync(f, out);
console.log("project.godot version =", ver);
