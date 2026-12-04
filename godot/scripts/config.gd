# Autoload "Config": the game's settings. Stored by Electron (settings.json in the app's user-data folder),
# or in user://settings.json when running without Electron. API keys never come back to the game, only "hasKey".
extends Node

signal saved

const DEFAULTS := {
	"language": "th",
	"ai": {"provider": "ollama", "model": ""},
	"providers": {},
	"general": {
		"temperature": 0.7, "timeoutSec": 300, "contextChars": 24000, "batchSize": 5, "sendImages": true,
		"defaultTeamSize": 10, "defaultDays": 60, "crt": true, "matrixRain": true, "typewriter": true,
		"fullscreen": false, "saveHistory": true, "askSave": true, "questionsPerPerson": 15, "theme": "matrix",
	},
}

var data: Dictionary = DEFAULTS.duplicate(true)
var loaded := false


func _ready() -> void:
	load_settings()


func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate(true)
	for k in b:
		if b[k] is Dictionary and out.get(k) is Dictionary:
			out[k] = _merge(out[k], b[k])
		else:
			out[k] = b[k]
	return out


func load_settings() -> void:
	# Bridge is an earlier autoload; wait one frame so its JS callbacks are registered.
	await get_tree().process_frame
	var r: Dictionary = await Bridge.call_api("settings.get")
	if r.get("ok", false) and r["data"] is Dictionary:
		data = _merge(DEFAULTS, r["data"])
	else:
		var f := FileAccess.open("user://settings.json", FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				data = _merge(DEFAULTS, d)
	loaded = true
	Loc.set_language(str(data.get("language", "th")))
	saved.emit()


func save(patch: Dictionary = {}) -> void:
	data = _merge(data, patch)
	var r: Dictionary = await Bridge.call_api("settings.set", patch if not patch.is_empty() else data)
	if r.get("ok", false) and r["data"] is Dictionary:
		data = _merge(DEFAULTS, r["data"])
	else:
		var f := FileAccess.open("user://settings.json", FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(data, "\t"))
	saved.emit()


func g(key: String, fallback = null):
	return data.get("general", {}).get(key, fallback)
