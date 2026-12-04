<script>
// Bridge between the Godot game and the Electron preload API (window.baengngan).
window.bgBridge = {
  call: function (id, method, argsJson) {
    var done = function (o) { if (window.bgResolve) window.bgResolve(id, JSON.stringify(o)); };
    if (!window.baengngan) { done({ ok: false, error: "no-electron" }); return; }
    var args = {}; try { args = JSON.parse(argsJson || "{}"); } catch (e) {}
    window.baengngan.invoke(method, args).then(function (r) { done({ ok: true, data: r === undefined ? null : r }); })
      .catch(function (e) { done({ ok: false, error: String((e && e.message) || e).replace(/^Error invoking remote method '[^']+': (Error: )?/, "") }); });
  }
};
if (window.baengngan) window.baengngan.onProgress(function (p) { if (window.bgProgress) window.bgProgress(JSON.stringify(p)); });
document.addEventListener("dragover", function (e) { e.preventDefault(); if (e.dataTransfer) e.dataTransfer.dropEffect = "copy"; if (window.bgDragHover) window.bgDragHover(true); });
document.addEventListener("dragleave", function (e) { if (window.bgDragHover) window.bgDragHover(false); });
document.addEventListener("drop", function (e) {
  e.preventDefault();
  var files = e.dataTransfer ? Array.prototype.slice.call(e.dataTransfer.files) : [];
  var paths = files.map(function (f) { try { return window.baengngan ? window.baengngan.pathForFile(f) : f.name; } catch (x) { return ""; } }).filter(Boolean);
  if (window.bgDrop) window.bgDrop(JSON.stringify(paths));
});
</script>
