# แบ่งงาน · Baeng Ngan — AI SDLC Workforce Delegation Web Game

A hacker-style manga game that matches up to **15 interns** to positions in a **Full-SDLC team that works with AI coding agents**.
Describe any project (and drop in context files); an LLM of your choice (**BYOK**) analyses it and writes project-specific
questions with **MBTI** woven in. Each volunteer picks a character and answers; the game then assigns the whole team
(Hungarian algorithm) and shows **Match %**, TCG cards, team charts, an answer key and PDF reports, in **24 languages**.

**Play on the web:** https://baeng-ngan.solfwareteam.workers.dev &nbsp;·&nbsp; **Desktop:** Windows installer (Electron)

---

## Tech stack

| Part | Technology |
|---|---|
| Game | **Godot 4.7.2** (GDScript), Web export (WebAssembly + WebGL 2, single-threaded). All art is drawn in code. Fonts: Kanit + Noto Sans (Thai, Latin, Arabic, Devanagari, CJK). |
| Back end (shared) | Plain JavaScript in `electron/lib/`: question pipeline, AI provider client (OpenAI-compatible, Anthropic, Ollama), `jsonrepair`, report HTML |
| Desktop | **Electron 45** + electron-builder (NSIS installer). Back end runs in Node (files, history, PDF via `printToPDF`, JSONL logs). |
| Web | `web-deploy/src/webbridge.js` bundled with **esbuild**: the same back end running in the browser (localStorage, JSZip / mammoth / unpdf for files, print-to-PDF). |
| Hosting | **Cloudflare Workers** + Static Assets (Wrangler 4). `index.wasm` is served gzipped; a **Durable Object** rate-limits a small relay for AI providers that block browser requests. |
| AI | **BYOK** — LM Studio, Ollama, Docker Model Runner, OpenAI, Anthropic, Gemini, OpenRouter, LLM Gateway or any OpenAI-compatible API. Keys stay on the user's machine / browser. |

```
baengngan/
├─ godot/                  Godot 4.7 project (open godot/project.godot)
│  ├─ scenes/ scripts/     scenes + GDScript (UI, scoring, MBTI, cards, charts, activity feed …)
│  ├─ i18n/                generated translations (from tools/i18n)
│  ├─ web/bridge.js        page ↔ game bridge (injected as the export's head include)
│  └─ tests/smoke_test.gd  headless logic + scene tests
├─ electron/               desktop shell, back end (lib/), installer config
│  └─ game/                ← Godot web export goes here (build output, not in git)
├─ web-deploy/             Cloudflare Worker + browser back end (src/), build.mjs, wrangler.jsonc
└─ tools/                  source data (roles, slots, references, question bank, 24-language strings) + generators
```

## Prerequisites

- **Node.js 20+** (npm)
- **Godot 4.7.2** (standard build) with the **Web export templates** installed (Editor → Manage Export Templates)
- Windows for the NSIS installer (the web build works from any OS)
- Optional: an AI provider — a local one (LM Studio / Ollama) or an API key for a cloud one

In the commands below `godot` means your Godot 4.7.2 executable (on Windows use the `_console.exe` for headless runs).

## Local development

### 1. Install

```bash
git clone https://github.com/f2dac/baeng-ngan-ai-sdlc-workforce-delegation-webgame.git
cd baeng-ngan-ai-sdlc-workforce-delegation-webgame
cd electron && npm install && cd ..
cd web-deploy && npm install && cd ..
```

> npm 11 may skip Electron's install script. If `electron` fails to start, run `node node_modules/electron/install.js` inside `electron/`.

### 2. Generate data (only after editing `tools/`)

```bash
node tools/gen_gd.js         # roles, team slots, references, question bank → godot/scripts/data_*.gd + electron/lib/roles.json
node tools/gen_i18n.js       # tools/i18n/*.json (24 languages, keys and %s checked) → godot/i18n/
node tools/set_head_include.js   # inject godot/web/bridge.js into the web export preset
node tools/sync_version.js       # copy electron/package.json version into godot/project.godot
```

### 3. Run the tests

```bash
cd godot
godot --headless --path . --import            # first time only
godot --headless --path . -s tests/smoke_test.gd   # must end with "total fails = 0"
```

### 4. Export the game for the web

```bash
cd godot
godot --headless --path . --export-release "Web (for Electron)" ../electron/game/index.html
```

You can also run the game straight from the Godot editor (F5); without the Electron/web back end it uses the built-in Thai question bank.

### 5a. Desktop app (Electron)

```bash
cd electron
npm start                 # run the desktop app
npm run dist              # Windows installer → electron/dist/BaengNgan-Setup-<version>.exe
```

Settings, history and `logs/application.log` are kept in `%APPDATA%\Baeng Ngan\`.

### 5b. Web build (Cloudflare Workers)

```bash
cd web-deploy
npm run dev               # build into web-deploy/public and serve locally with wrangler dev
npm run deploy            # build and deploy (run `npx wrangler login` once)
```

Limits for the relay are set in `web-deploy/wrangler.jsonc` (`RELAY_HOSTS`, `LIMIT_IP_PER_MINUTE`, `LIMIT_IP_PER_DAY`, `LIMIT_SITE_PER_DAY`).
The site holds no AI key: every visitor connects their own provider in **Settings → AI Provider**.

### Testing shortcuts

| Where | Keys | What it does |
|---|---|---|
| Controller (setup) | **Ctrl+Shift+D** | random team + built-in questions + random answers → results |
| Controller (setup) | **Ctrl+Shift+G** | 2-person demo team, questions written by the selected AI model |
| Quiz | **Ctrl+Shift+D** | random answers for everyone still waiting → results |

## How the match works

`Match % = 85% answers + 5% time together + 5% volunteer order + 5% MBTI fit with the position`

- **Answers:** every option gives 1–3 points to 1–2 positions; normalised by what the person's own questions could give.
- **Time together:** remaining internship days and date overlap with the team vs. how much continuity the position needs.
- **Volunteer order:** answering first (initiative) or last (reflection) vs. what the position needs.
- **MBTI:** each option is tagged with the preferences it reveals (E/I, S/N, T/F, J/P, -A/-T); the result (e.g. `INTJ-A`) is compared with the typical types of the position.
- **Team assignment:** required positions first, then the Hungarian algorithm maximises the whole team's total. Teams of 1–6 get combined titles (one person can cover up to 4 duties, e.g. *Fullstack · BA/SA · QA Automation · DevSecOps*).
- **Rating** = Match % ÷ 10 (0.1–10.0) · **Rarity:** Uncommon < 5.5 ≤ Rare < 7.0 ≤ Super Rare < 8.5 ≤ SSR.

Every result is saved with its revisions (Rev.1, Rev.2 … one per retest) and can be reopened from History.

## Credits

Made In 🇹🇭 Builds wit' ❤️ by [@f2dac](https://github.com/f2dac) (aKu$hmaneWitDaPruze)
Sponsored by **A.I. MACHINE CO., LTD.** (https://www.aimachine.co.th/)

Fonts: Kanit (© Cadson Demak) and Noto Sans, SIL Open Font License 1.1.
Libraries: Godot Engine (MIT), Electron (MIT), jsonrepair (ISC), JSZip (MIT), mammoth (BSD-2), unpdf / pdf.js (Apache-2.0).

## License

[MIT](LICENSE)
