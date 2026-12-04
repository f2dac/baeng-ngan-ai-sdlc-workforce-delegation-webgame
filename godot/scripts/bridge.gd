# Autoload "Bridge": async calls into the Electron backend (window.baengngan via web/bridge.js).
# Usage:  var r: Dictionary = await Bridge.call_api("settings.get", {})   → {ok: bool, data: Variant, error: String}
# Outside Electron (Godot editor / plain browser) every call returns ok = false, error = "no-electron".
extends Node

signal resolved(id: int)
signal progress(p: Dictionary)
signal files_dropped(paths: Array)
signal drag_hover(on: bool)

var available := false
var is_web := false   # browser build (no Electron): fullscreen goes through the browser Fullscreen API
var _next := 1
var _results := {}
var _window: JavaScriptObject
var _cb_resolve: JavaScriptObject
var _cb_progress: JavaScriptObject
var _cb_drop: JavaScriptObject
var _cb_hover: JavaScriptObject


func _ready() -> void:
	if not OS.has_feature("web"):
		return
	_window = JavaScriptBridge.get_interface("window")
	if _window == null:
		return
	_cb_resolve = JavaScriptBridge.create_callback(_on_resolve)
	_cb_progress = JavaScriptBridge.create_callback(_on_progress)
	_cb_drop = JavaScriptBridge.create_callback(_on_drop)
	_cb_hover = JavaScriptBridge.create_callback(_on_hover)
	_window.bgResolve = _cb_resolve
	_window.bgProgress = _cb_progress
	_window.bgDrop = _cb_drop
	_window.bgDragHover = _cb_hover
	available = bool(JavaScriptBridge.eval("!!(window.baengngan && window.bgBridge)", true))
	is_web = bool(JavaScriptBridge.eval("!!(window.baengngan && window.baengngan.web)", true))


func call_api(method: String, args = {}) -> Dictionary:
	if not available:
		return {"ok": false, "error": "no-electron", "data": null}
	var id := _next
	_next += 1
	_window.bgBridge.call(id, method, JSON.stringify(args))
	while not _results.has(id):
		await resolved
	var r: Dictionary = _results[id]
	_results.erase(id)
	return r


func _on_resolve(args: Array) -> void:
	var id := int(args[0])
	if id < 0:
		return
	var parsed = JSON.parse_string(str(args[1]))
	_results[id] = parsed if parsed is Dictionary else {"ok": false, "error": "bad reply", "data": null}
	resolved.emit(id)


func _on_progress(args: Array) -> void:
	var p = JSON.parse_string(str(args[0]))
	if p is Dictionary:
		progress.emit(p)


func _on_drop(args: Array) -> void:
	var p = JSON.parse_string(str(args[0]))
	if p is Array:
		files_dropped.emit(p)


func _on_hover(args: Array) -> void:
	drag_hover.emit(bool(args[0]))


# Write to application.log (fire-and-forget). level: debug|info|warn|error
func log_event(level: String, event: String, msg: String, data: Dictionary = {}) -> void:
	if not available:
		print("[%s] %s %s" % [level, event, msg])
		return
	_window.bgBridge.call(-1, "log.write", JSON.stringify({"level": level, "event": event, "msg": msg, "data": data}))
