// Small, explicit API for the game page. Everything goes through one IPC channel handled in main.js.
const { contextBridge, ipcRenderer, webUtils } = require("electron");

contextBridge.exposeInMainWorld("baengngan", {
  invoke: (method, args) => ipcRenderer.invoke("bg:invoke", method, args),
  onProgress: (cb) => ipcRenderer.on("bg:progress", (_e, p) => cb(p)),
  pathForFile: (file) => webUtils.getPathForFile(file),
});
