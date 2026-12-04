// Validates tools/i18n/<code>.json against en.json (same keys, same number of %s placeholders)
// and copies them to godot/i18n/. Run: node tools/gen_i18n.js
const fs = require("fs"), path = require("path");
const src = path.join(__dirname, "i18n"), out = path.join(__dirname, "..", "godot", "i18n");
fs.mkdirSync(out, { recursive: true });
const en = JSON.parse(fs.readFileSync(path.join(src, "en.json"), "utf8"));
const count = (s) => (String(s).match(/%s/g) || []).length;
let bad = 0;
for (const f of fs.readdirSync(src).filter((f) => f.endsWith(".json"))) {
  const code = f.replace(/\.json$/, "");
  const d = JSON.parse(fs.readFileSync(path.join(src, f), "utf8"));
  const missing = Object.keys(en).filter((k) => !(k in d));
  const extra = Object.keys(d).filter((k) => !(k in en));
  const ph = Object.keys(en).filter((k) => k in d && count(en[k]) !== count(d[k]));
  if (missing.length || extra.length || ph.length) { bad++; console.log(code, { missing, extra, placeholders: ph }); }
  const merged = {};
  for (const k of Object.keys(en)) merged[k] = k in d ? d[k] : en[k];
  fs.writeFileSync(path.join(out, f), JSON.stringify(merged, null, 1));
}
console.log("languages:", fs.readdirSync(out).length, bad ? `(${bad} with problems)` : "(all complete)");
