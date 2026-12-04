// Builds the web site in ./public from the Godot web export (../electron/game):
//  1) bundle src/webbridge.js (the browser version of the desktop app's back end) → public/webbridge.js
//  2) copy the game files, gzip index.wasm (39 MB → ~10 MB, the asset limit is 25 MiB)
//  3) load webbridge.js before the game's own bridge script in index.html
// Usage: node build.mjs   then   npx wrangler deploy
import * as esbuild from "esbuild";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const game = path.join(here, "..", "electron", "game");
const out = path.join(here, "public");
const version = JSON.parse(fs.readFileSync(path.join(here, "..", "electron", "package.json"), "utf8")).version;

fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });

await esbuild.build({
  entryPoints: [path.join(here, "src", "webbridge.js")],
  bundle: true,
  format: "iife",
  platform: "browser",
  target: "es2022",
  minify: true,
  outfile: path.join(out, "webbridge.js"),
  nodePaths: [path.join(here, "..", "electron", "node_modules")],
  define: { __VERSION__: JSON.stringify(version), "process.env.NODE_ENV": '"production"' },
  plugins: [{
    name: "web-stubs",
    setup(b) {
      // the desktop logger writes files; in the browser it logs to the console
      b.onResolve({ filter: /^\.\/logger$/ }, () => ({ path: path.join(here, "src", "logger-stub.js") }));
    },
  }],
  logLevel: "warning",
});
// __VERSION__ is a string literal in the source
const wb = path.join(out, "webbridge.js");
fs.writeFileSync(wb, fs.readFileSync(wb, "utf8").replace(/__VERSION__/g, version));

for (const f of fs.readdirSync(game)) {
  if (!f.startsWith("index.")) continue;
  if (f === "index.wasm") fs.writeFileSync(path.join(out, "index.wasm.gz"), zlib.gzipSync(fs.readFileSync(path.join(game, f)), { level: 9 }));
  else fs.copyFileSync(path.join(game, f), path.join(out, f));
}
let html = fs.readFileSync(path.join(out, "index.html"), "utf8");
html = html.replace("<head>", '<head>\n<script src="webbridge.js"></script>');
fs.writeFileSync(path.join(out, "index.html"), html);
for (const f of fs.readdirSync(out)) console.log(f.padEnd(34), (fs.statSync(path.join(out, f)).size / 1048576).toFixed(2), "MB");
console.log("version", version);
