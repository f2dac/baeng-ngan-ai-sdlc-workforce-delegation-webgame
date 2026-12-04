// Text extraction for project context files: md, txt, docx, pdf, pptx, xlsx, odt/ods/odp, rtf, html, csv, json, code…
// Images are returned as base64 so vision-capable models can look at them.
"use strict";
const fs = require("fs");
const path = require("path");

const TEXT_EXT = new Set([".md", ".markdown", ".txt", ".csv", ".tsv", ".json", ".yaml", ".yml", ".xml", ".log", ".ini", ".toml",
  ".js", ".ts", ".tsx", ".jsx", ".py", ".java", ".go", ".rs", ".cs", ".php", ".rb", ".kt", ".swift", ".sql", ".sh", ".gd", ".css", ".scss", ".vue", ".svelte", ".c", ".cpp", ".h"]);
const IMG = { ".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".gif": "image/gif", ".bmp": "image/bmp" };
const MAX_FILE_BYTES = 60 * 1024 * 1024;
const MAX_CHARS = 120000;

const decodeXml = (s) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n)).replace(/&amp;/g, "&");
const stripTags = (s) => decodeXml(s.replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ").replace(/<br\s*\/?>|<\/p>|<\/div>|<\/h\d>|<\/li>/gi, "\n").replace(/<[^>]+>/g, " ")).replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n\n").trim();

async function zipTexts(buf, filter, sortKey) {
  const JSZip = require("jszip");
  const zip = await JSZip.loadAsync(buf);
  const names = Object.keys(zip.files).filter(filter).sort(sortKey);
  const out = [];
  for (const n of names) out.push(await zip.files[n].async("string"));
  return out;
}

const num = (s) => +(s.match(/(\d+)\.xml$/) || [0, 0])[1];

async function extractOne(p) {
  const ext = path.extname(p).toLowerCase();
  const name = path.basename(p);
  const st = fs.statSync(p);
  if (!st.isFile()) throw new Error("Not a file");
  if (st.size > MAX_FILE_BYTES) throw new Error("File is larger than 60 MB");
  const buf = fs.readFileSync(p);
  if (IMG[ext]) {
    if (st.size > 8 * 1024 * 1024) throw new Error("Image is larger than 8 MB");
    return { name, type: "image", bytes: st.size, text: "", image: { mime: IMG[ext], b64: buf.toString("base64") } };
  }
  let text = "";
  if (TEXT_EXT.has(ext)) text = buf.toString("utf8");
  else if (ext === ".html" || ext === ".htm") text = stripTags(buf.toString("utf8"));
  else if (ext === ".docx") text = (await require("mammoth").extractRawText({ buffer: buf })).value;
  else if (ext === ".pdf") {
    const { extractText, getDocumentProxy } = await import("unpdf");
    const pdf = await getDocumentProxy(new Uint8Array(buf));
    const r = await extractText(pdf, { mergePages: false });
    text = (r.text || []).map((t, i) => `--- page ${i + 1} ---\n${t}`).join("\n");
  } else if (ext === ".pptx") {
    const slides = await zipTexts(buf, (n) => /^ppt\/slides\/slide\d+\.xml$/.test(n), (a, b) => num(a) - num(b));
    const notes = await zipTexts(buf, (n) => /^ppt\/notesSlides\/notesSlide\d+\.xml$/.test(n), (a, b) => num(a) - num(b));
    const runs = (x) => (x.match(/<a:t>([\s\S]*?)<\/a:t>/g) || []).map((t) => decodeXml(t.replace(/<\/?a:t>/g, ""))).join(" ");
    text = slides.map((s, i) => `--- slide ${i + 1} ---\n${runs(s)}`).join("\n") + (notes.length ? "\n--- speaker notes ---\n" + notes.map(runs).join("\n") : "");
  } else if (ext === ".xlsx") {
    const [shared] = await zipTexts(buf, (n) => n === "xl/sharedStrings.xml", () => 0);
    const strs = shared ? (shared.match(/<si>[\s\S]*?<\/si>/g) || []).map((si) => decodeXml((si.match(/<t[^>]*>([\s\S]*?)<\/t>/g) || []).map((t) => t.replace(/<[^>]+>/g, "")).join(""))) : [];
    const sheets = await zipTexts(buf, (n) => /^xl\/worksheets\/sheet\d+\.xml$/.test(n), (a, b) => num(a) - num(b));
    text = sheets.map((s, i) => {
      const rows = (s.match(/<row[\s\S]*?<\/row>/g) || []).map((r) => (r.match(/<c[^>]*?(?:\/>|>[\s\S]*?<\/c>)/g) || []).map((c) => {
        const v = (c.match(/<v>([\s\S]*?)<\/v>/) || [])[1];
        const is = (c.match(/<t[^>]*>([\s\S]*?)<\/t>/) || [])[1];
        if (/t="s"/.test(c) && v != null) return strs[+v] || "";
        return decodeXml(v != null ? v : is || "");
      }).join(" | "));
      return `--- sheet ${i + 1} ---\n` + rows.join("\n");
    }).join("\n");
  } else if ([".odt", ".ods", ".odp"].includes(ext)) {
    const [content] = await zipTexts(buf, (n) => n === "content.xml", () => 0);
    text = content ? stripTags(content.replace(/<text:(p|h)[^>]*>/g, "\n")) : "";
  } else if (ext === ".rtf") {
    text = buf.toString("latin1").replace(/\\par[d]?/g, "\n").replace(/\{\\\*[^}]*\}/g, "").replace(/\\'([0-9a-f]{2})/gi, (_, h) => String.fromCharCode(parseInt(h, 16))).replace(/\\[a-z]+-?\d* ?/gi, "").replace(/[{}]/g, "").trim();
  } else if (ext === ".doc" || ext === ".ppt" || ext === ".xls") {
    throw new Error("Old binary Office format: please save it as .docx / .pptx / .xlsx");
  } else {
    // unknown: accept if it looks like text
    const sample = buf.subarray(0, 4096);
    if (sample.includes(0)) throw new Error("Unsupported file type " + ext);
    text = buf.toString("utf8");
  }
  text = String(text || "").replace(/\r/g, "").replace(/\u0000/g, "").trim();
  const truncated = text.length > MAX_CHARS;
  if (truncated) text = text.slice(0, MAX_CHARS);
  return { name, type: ext.slice(1) || "text", bytes: st.size, text, chars: text.length, truncated };
}

async function extract(paths) {
  const out = [];
  for (const p of paths || []) {
    try { out.push({ path: p, ...(await extractOne(p)) }); }
    catch (e) { out.push({ path: p, name: path.basename(p), error: String(e.message || e) }); }
  }
  return out;
}

module.exports = { extract, IMG, TEXT_EXT };
