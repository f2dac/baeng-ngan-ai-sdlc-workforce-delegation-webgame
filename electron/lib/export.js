// PDF (individual / whole team) and PNG export, plus sharing helpers.
"use strict";
const fs = require("fs");
const path = require("path");
const electron = require("electron");
const { BrowserWindow, dialog, clipboard, nativeImage, shell, app } = electron;

// Electron 45 replaced clipboard.writeImage with the async ClipboardItem API; support both.
async function copyImage(img) {
  if (typeof clipboard.writeImage === "function") return clipboard.writeImage(img);
  const blob = new Blob([img.toPNG()], { type: "image/png" });
  await clipboard.write([new electron.ClipboardItem({ "image/png": blob })]);
}
const store = require("./store");

const { html } = require("./report_html");

async function renderPdf(payload) {
  const win = new BrowserWindow({ show: false, webPreferences: { sandbox: true, javascript: false } });
  try {
    const file = path.join(app.getPath("temp"), `baengngan-${Date.now()}.html`);
    fs.writeFileSync(file, html(payload));
    await win.loadFile(file);
    if (process.env.BG_DEBUG_DIR) { // developer aid: keep a screenshot of the first page
      win.setContentSize(800, 1130);
      const img = await win.webContents.capturePage();
      fs.writeFileSync(path.join(process.env.BG_DEBUG_DIR, "pdf-preview-" + Date.now() + ".png"), img.toPNG());
      fs.writeFileSync(path.join(process.env.BG_DEBUG_DIR, "pdf-preview-" + Date.now() + ".html"), fs.readFileSync(file));
    }
    const pdf = await win.webContents.printToPDF({ pageSize: "A4", printBackground: true, margins: { marginType: "default" } });
    fs.unlinkSync(file);
    return pdf;
  } finally { win.destroy(); }
}

async function saveBytes(buf, { fileName, historyId, ask = true, filters }) {
  const saved = {};
  if (historyId) {
    const p = path.join(store.historyFolder(historyId), fileName);
    fs.writeFileSync(p, buf);
    saved.historyPath = p;
  }
  if (ask) {
    const r = await dialog.showSaveDialog({ defaultPath: path.join(app.getPath("documents"), fileName), filters });
    if (!r.canceled && r.filePath) { fs.writeFileSync(r.filePath, buf); saved.path = r.filePath; }
  }
  return saved;
}

async function exportPdf(payload) {
  const buf = await renderPdf(payload);
  return saveBytes(buf, { fileName: payload.fileName || "baengngan.pdf", historyId: payload.historyId, ask: payload.ask !== false, filters: [{ name: "PDF", extensions: ["pdf"] }] });
}

async function savePng({ b64, fileName, historyId, ask = true }) {
  return saveBytes(Buffer.from(b64, "base64"), { fileName: fileName || "card.png", historyId, ask, filters: [{ name: "PNG image", extensions: ["png"] }] });
}

// Social sharing for a local image: the image goes to the clipboard, then the platform opens so it can be pasted.
// (Facebook and Instagram have no web API to attach a local file; X takes the text through its intent URL.)
async function share({ platform, b64, path: filePath, text }) {
  let img = null;
  if (b64) img = nativeImage.createFromBuffer(Buffer.from(b64, "base64"));
  else if (filePath) img = nativeImage.createFromPath(filePath);
  if (platform === "copy-image") { if (img) await copyImage(img); return { copied: "image" }; }
  if (platform === "copy-text") { clipboard.writeText(text || ""); return { copied: "text" }; }
  if (platform === "copy-link") { clipboard.writeText(filePath ? require("url").pathToFileURL(filePath).href : (text || "")); return { copied: "link" }; }
  if (platform === "reveal") { if (filePath) shell.showItemInFolder(filePath); return { revealed: true }; }
  if (img) await copyImage(img);
  const t = encodeURIComponent(text || "");
  const urls = {
    x: `https://x.com/intent/post?text=${t}`,
    facebook: `https://www.facebook.com/`,
    instagram: `https://www.instagram.com/`,
    line: `https://social-plugins.line.me/lineit/share?text=${t}`,
    linkedin: `https://www.linkedin.com/feed/?shareActive=true&text=${t}`,
  };
  if (!urls[platform]) throw new Error("Unknown platform " + platform);
  await shell.openExternal(urls[platform]);
  return { opened: platform, imageInClipboard: !!img };
}

module.exports = { exportPdf, savePng, share, html };
