// Writes README.md (English) and README.<lang>.md for every language the game supports, from tools/readme_i18n.js.
// Versions in the badges are read from the package files, so run this after updating dependencies or the app version.
// Usage: node tools/gen_readme.js
"use strict";
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const T = require("./readme_i18n");
const TH = require("./readme_i18n_themes");
const ORDER = ["en", "th", "zh-CN", "zh-TW", "ja", "ko", "vi", "id", "ms", "fil", "hi", "ar", "fr", "de", "es", "pt-BR", "it", "ru", "nl", "tr", "pl", "sv", "uk", "el"];
const REPO = "f2dac/baeng-ngan-ai-sdlc-workforce-delegation-webgame";
const WEB = "https://baeng-ngan.solfwareteam.workers.dev";

const appVersion = require(path.join(root, "electron", "package.json")).version;
const lock = (p) => { try { return require(path.join(root, p)).packages || {}; } catch { return {}; } };
const el = lock("electron/package-lock.json");
const wd = lock("web-deploy/package-lock.json");
const v = (pk, n) => ((pk["node_modules/" + n] || {}).version || "");
const godot = (fs.readFileSync(path.join(root, "godot", "project.godot"), "utf8").match(/config\/features=PackedStringArray\("([\d.]+)/) || [0, "4.7"])[1];

const esc = (s) => encodeURIComponent(String(s).replace(/-/g, "--").replace(/_/g, "__"));
const badge = (label, msg, color, logo, link) => {
  const img = `<img src="https://img.shields.io/badge/${esc(label)}-${esc(msg)}-${color}${logo ? `?logo=${logo}&logoColor=white` : ""}" alt="${label} ${msg}">`;
  return link ? `<a href="${link}">${img}</a>` : img;
};

const projectBadges = [
  badge("version", appVersion, "39ff88", "", "CHANGELOG"),
  badge("play", "in the browser", "0ab887", "cloudflare", WEB),
  badge("license", "MIT", "4dd0e1", "", "LICENSE"),
  badge("languages", "24", "ff3ea5", "googletranslate"),
  badge("AI", "BYOK", "ffd166", "openai"),
].map((b) => b.replace('href="CHANGELOG"', `href="https://github.com/${REPO}/commits/main"`));

const stackBadges = [
  badge("Godot", "4.7.2", "478CBF", "godotengine", "https://godotengine.org/"),
  badge("GDScript", "2.0", "355570", "godotengine"),
  badge("WebAssembly", "WebGL 2", "654FF0", "webassembly"),
  badge("Electron", v(el, "electron"), "47848F", "electron", "https://www.electronjs.org/"),
  badge("electron-builder", v(el, "electron-builder"), "2B3137", "electron"),
  badge("Node.js", "20+", "5FA04E", "nodedotjs", "https://nodejs.org/"),
  badge("Cloudflare Workers", "Static Assets", "F38020", "cloudflare", "https://workers.cloudflare.com/"),
  badge("Durable Objects", "SQLite", "F38020", "cloudflare"),
  badge("Wrangler", v(wd, "wrangler"), "F38020", "cloudflareworkers"),
  badge("esbuild", v(wd, "esbuild"), "FFCF00", "esbuild"),
  badge("jsonrepair", v(el, "jsonrepair"), "555555", "json"),
  badge("JSZip", v(el, "jszip"), "555555", "files"),
  badge("mammoth", v(el, "mammoth"), "555555", "microsoftword"),
  badge("unpdf / pdf.js", v(el, "unpdf"), "555555", "adobeacrobatreader"),
];

const SHOTS = [
  ["docs/media/screens/01_controller_project.png", 0],
  ["docs/media/screens/05b_analysis_batch_details.png", 1],
  ["docs/media/screens/11_result_table.png", 2],
  ["docs/media/screens/14_card_front.png", 3],
];

const STACK_TABLE = `| Part | Technology |
| --- | --- |
| Game | Godot 4.7.2 · GDScript · Web export (WebAssembly + WebGL 2) · Kanit + Noto Sans fonts · all art drawn in code |
| Shared back end | JavaScript in \`electron/lib\`: question pipeline, AI provider client (OpenAI-compatible, Anthropic, Ollama), jsonrepair, report HTML |
| Desktop | Electron ${v(el, "electron")} · electron-builder ${v(el, "electron-builder")} (NSIS) · files, history, PDF, JSONL logs |
| Web | \`webbridge.js\` bundled with esbuild ${v(wd, "esbuild")} · localStorage · JSZip, mammoth, unpdf · print-to-PDF |
| Hosting | Cloudflare Workers + Static Assets · Wrangler ${v(wd, "wrangler")} · Durable Object (SQLite) rate limits for a small CORS relay |
| AI | BYOK: LM Studio, Ollama, Docker Model Runner, OpenAI, Anthropic, Gemini, OpenRouter, LLM Gateway, any OpenAI-compatible API |`;

const DEV_CMDS = `\`\`\`bash
git clone https://github.com/${REPO}.git
cd baeng-ngan-ai-sdlc-workforce-delegation-webgame
cd electron && npm install && cd ../web-deploy && npm install && cd ..
godot --headless --path godot --export-release "Web (for Electron)" ../electron/game/index.html
cd electron && npm start            # desktop app
cd web-deploy && npm run dev        # web version on http://localhost:8787
\`\`\``;

const file = (code) => (code === "en" ? "README.md" : `README.${code}.md`);

function readme(code) {
  const t = T[code];
  const ids = ["play", "how-to-play", "features", "tech-stack", "develop", "credits"];
  const nav = t.nav.map((n, i) => `<a href="#${ids[i]}">${i === 0 ? `<b>${n}</b>` : n}</a>`).join(" · ");
  const langs = ORDER.map((c) => (c === code ? `<b>${T[c].langName}</b>` : `<a href="${file(c)}">${T[c].langName}</a>`)).join(" · ");
  const how = code === "th" ? "docs/HOW_TO_PLAY.th.md" : "docs/HOW_TO_PLAY.md";
  const shots = `<table>
  <tr>
${SHOTS.slice(0, 2).map(([src, k]) => `    <td width="50%"><a href="${how}"><img src="${src}" alt="${t.caps[k]}"></a><br><sub>${t.caps[k]}</sub></td>`).join("\n")}
  </tr>
  <tr>
${SHOTS.slice(2).map(([src, k]) => `    <td width="50%"><a href="${how}"><img src="${src}" alt="${t.caps[k]}"></a><br><sub>${t.caps[k]}</sub></td>`).join("\n")}
  </tr>
</table>`;
  return `<!-- generated by tools/gen_readme.js from tools/readme_i18n.js: edit those, then run node tools/gen_readme.js -->
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/brand/baengngan-lockup-dark.svg">
    <img src="docs/media/brand/baengngan-lockup-light.svg" alt="แบ่งงาน · Baeng Ngan" width="420">
  </picture>
</p>

<h3 align="center">${t.tagline}</h3>
<p align="center">${t.sub}</p>

<p align="center">
  ${nav}
</p>

<p align="center">
  ${projectBadges.join("\n  ")}
</p>

<p align="center">
  ${stackBadges.join("\n  ")}
</p>

<p align="center"><sub>${langs}</sub></p>

${t.intro}

<a id="play"></a>

## ${t.nav[0]}

### [${t.playWeb} →](${WEB})

${t.playWebNote}

### ${t.playDesk}

${t.playDeskNote}

<p align="center">
  <a href="${WEB}"><img src="docs/media/screens/11_result_table.png" width="900" alt="${t.caps[2]}"></a>
</p>

<a id="how-to-play"></a>

## ${t.nav[1]}

${t.steps.map((s, i) => `${i + 1}. ${s}`).join("\n")}

${shots}

**[${t.howMore} →](${how})**

<a id="themes"></a>

## ${TH[code][0]}

${TH[code][1]}

<table>
  <tr>
    <td width="33%" align="center"><img src="docs/media/screens/themes/theme_matrix.png" alt="Matrix Hacker"><br><b>Matrix Hacker</b></td>
    <td width="33%" align="center"><img src="docs/media/screens/themes/theme_light_universe.png" alt="Light Universe"><br><b>Light Universe</b></td>
    <td width="33%" align="center"><img src="docs/media/screens/themes/theme_dark_universe.png" alt="Dark Universe"><br><b>Dark Universe</b></td>
  </tr>
  <tr>
    <td></td>
    <td align="center"><img src="docs/media/screens/themes/theme_light_white_hole.png" alt="Light Universe: white hole"><br><sub>white hole</sub></td>
    <td align="center"><img src="docs/media/screens/themes/theme_dark_black_hole.png" alt="Dark Universe: black hole"><br><sub>black hole</sub></td>
  </tr>
</table>

<a id="features"></a>

## ${t.nav[2]}

${t.features.map((f) => `- ${f}`).join("\n")}
- **${TH[code][0]}:** Matrix Hacker · Light Universe · Dark Universe ([↑](#themes))

${t.matchText}

<a id="tech-stack"></a>

## ${t.nav[3]}

${STACK_TABLE}

<a id="develop"></a>

## ${t.nav[4]}

${t.devText}

${DEV_CMDS}

**[${t.devMore} →](docs/DEVELOPMENT.md)**

<a id="credits"></a>

## ${t.nav[5]}

Made In 🇹🇭 Builds wit' ❤️ by [@f2dac](https://github.com/f2dac) (aKu$hmaneWitDaPruze)<br>
Sponsored by **A.I. MACHINE CO., LTD.** (https://www.aimachine.co.th/)

<sub>Fonts: Kanit (© Cadson Demak) and Noto Sans, SIL Open Font License 1.1 · Godot Engine (MIT) · Electron (MIT) · jsonrepair (ISC) · JSZip (MIT) · mammoth (BSD-2) · unpdf / pdf.js (Apache-2.0) · flag-icons (MIT)</sub>

[MIT License](LICENSE)
`;
}

for (const code of ORDER) {
  if (!T[code] || !TH[code]) throw new Error("missing README text for " + code);
  for (const k of ["tagline", "sub", "intro", "playWeb", "playWebNote", "playDesk", "playDeskNote", "howMore", "devText", "devMore", "matchText", "langName"]) if (!T[code][k]) throw new Error(code + " missing " + k);
  if (T[code].nav.length !== 6 || T[code].steps.length !== 8 || T[code].caps.length !== 4 || T[code].features.length !== 6) throw new Error(code + " has the wrong number of items");
  fs.writeFileSync(path.join(root, file(code)), readme(code));
}
console.log("READMEs:", ORDER.length, "· version", appVersion, "· Godot", godot);
