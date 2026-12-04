# SETTINGS: AI provider + model, language (24, with flags), general options.
extends Control

const UI = preload("res://scripts/ui.gd")
const ModelPicker = preload("res://scripts/model_picker.gd")
const StackInfo = preload("res://scripts/stack_info.gd")

const FALLBACK_PROVIDERS := [
	{"id": "lmstudio", "name": "LM Studio", "base": "http://localhost:1234/v1", "key": "none"},
	{"id": "ollama", "name": "Ollama", "base": "http://localhost:11434", "key": "none"},
	{"id": "docker", "name": "Docker Model Runner", "base": "http://localhost:12434/engines/v1", "key": "none"},
	{"id": "openai", "name": "OpenAI", "base": "https://api.openai.com/v1", "key": "required"},
	{"id": "anthropic", "name": "Anthropic (Claude)", "base": "https://api.anthropic.com/v1", "key": "required"},
	{"id": "gemini", "name": "Google Gemini", "base": "https://generativelanguage.googleapis.com/v1beta/openai", "key": "required"},
	{"id": "openrouter", "name": "OpenRouter", "base": "https://openrouter.ai/api/v1", "key": "required"},
	{"id": "custom", "name": "Custom (OpenAI-compatible)", "base": "http://localhost:8000/v1", "key": "optional"},
]

var _tab := "general"
var _content: VBoxContainer
var _tabs_box: VBoxContainer
var _providers: Array = []
var _picker
var _status: Label


func _ready() -> void:
	UI.decorate(self)
	if not Config.loaded:
		await Config.saved
	var root := UI.page(self)
	root.add_child(UI.header(0, Loc.t("settings_title"), Loc.t("settings_sub")))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 18)
	root.add_child(hb)
	_tabs_box = VBoxContainer.new()
	_tabs_box.custom_minimum_size = Vector2(250, 0)
	_tabs_box.add_theme_constant_override("separation", 10)
	hb.add_child(_tabs_box)
	var p := UI.panel(UI.GREEN)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(p)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	sc.add_child(_content)
	var nav := HBoxContainer.new()
	root.add_child(nav)
	var back := UI.button("<< " + Loc.t("back"), 18, UI.GREEN)
	back.pressed.connect(func(): Game.go_back())
	nav.add_child(back)
	var r: Dictionary = await Bridge.call_api("providers.list")
	_providers = r["data"] if r.get("ok", false) else FALLBACK_PROVIDERS
	if Game.has_meta("settings_tab"):
		_tab = str(Game.get_meta("settings_tab"))
		Game.remove_meta("settings_tab")
	_build_tabs()
	_show()


func _build_tabs() -> void:
	for c in _tabs_box.get_children():
		c.queue_free()
	for t in [["general", Loc.t("tab_general")], ["ai", Loc.t("tab_ai")], ["lang", Loc.t("tab_language")], ["about", Loc.t("tab_about")]]:
		var b := UI.button(t[1], 18, UI.PINK if _tab == t[0] else UI.CYAN)
		b.custom_minimum_size = Vector2(0, 52)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var id: String = t[0]
		b.pressed.connect(func():
			_tab = id
			_build_tabs()
			_show())
		_tabs_box.add_child(b)


func _clear() -> void:
	for c in _content.get_children():
		c.queue_free()


func _show() -> void:
	_clear()
	match _tab:
		"ai":
			_ai_tab()
		"lang":
			_lang_tab()
		"general":
			_general_tab()
		_:
			_about_tab()


func _title(t: String, color: Color = UI.GREEN) -> void:
	_content.add_child(UI.label(t, 22, color, true))


func _field(name: String, ctrl: Control, hint: String = "") -> void:
	var l := UI.label(name, 16, UI.CYAN)
	l.custom_minimum_size = Vector2(220, 0)
	var h := UI.row([l, UI.expand(ctrl)])
	_content.add_child(h)
	if hint != "":
		_content.add_child(UI.label(hint, 13, UI.DIM, false, true))


# ── AI providers ("connect" cards) ──
# Pattern: one card per provider, grouped Local / Cloud / Custom. Paste a key or URL → Connect (tests it and
# fetches the live model list) → the card turns green with the masked key and model count → Use picks it.
const LOCAL_IDS := ["lmstudio", "ollama", "docker"]

var _open_edit := {}
var _busy := {}


func _prov_cfg(id: String) -> Dictionary:
	return Config.data.get("providers", {}).get(id, {})


func _apply_public(d) -> void:
	if d is Dictionary:
		Config.data = Config._merge(Config.DEFAULTS, d)
		Config.saved.emit()


func _ai_tab() -> void:
	_title(Loc.t("tab_ai"))
	if not Bridge.available:
		_content.add_child(UI.label(Loc.t("need_desktop"), 16, UI.PINK, false, true))
	_content.add_child(UI.label(Loc.t("conn_intro"), 13, UI.DIM, false, true))

	# active provider + model
	var cur: String = Config.data["ai"].get("provider", "")
	var act := UI.panel(UI.PINK, Color(0.08, 0.02, 0.06, 0.8), 2)
	_content.add_child(act)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 6)
	act.add_child(av)
	var head := HBoxContainer.new()
	head.add_child(UI.expand(UI.label(Loc.t("active_title") + ": " + _prov_name(cur), 17, UI.PINK, true)))
	var ra := UI.button(Loc.t("refresh_all"), 14, UI.CYAN)
	ra.pressed.connect(_refresh_all)
	ra.disabled = not Bridge.available
	head.add_child(ra)
	av.add_child(head)
	_picker = ModelPicker.new()
	_picker.placeholder = Loc.t("choose_model")
	_picker.set_items(_prov_cfg(cur).get("models", []), str(Config.data["ai"].get("model", "")))
	_picker.picked.connect(func(id): Config.save({"ai": {"provider": cur, "model": id}}))
	var test := UI.button(Loc.t("test_connection"), 14, UI.YELLOW)
	test.pressed.connect(_test_ai)
	av.add_child(UI.row([UI.label(Loc.t("model"), 15, UI.CYAN), UI.expand(_picker), test]))
	_status = UI.label("", 13, UI.DIM, false, true)
	av.add_child(_status)

	var cloud := []
	var local := []
	var custom := []
	for p in _providers:
		if p.get("custom", false):
			custom.append(p)
		elif p["id"] in LOCAL_IDS or p["id"] == "custom":
			local.append(p)
		else:
			cloud.append(p)
	for grp in [[Loc.t("grp_local"), local], [Loc.t("grp_cloud"), cloud], [Loc.t("grp_custom"), custom]]:
		_content.add_child(UI.label(grp[0], 14, UI.DIM, true))
		for p in grp[1]:
			_content.add_child(_card(p))
	_content.add_child(_custom_form())

	# options
	_content.add_child(UI.spacer(6))
	_title(Loc.t("ai_options"), UI.CYAN)
	var g: Dictionary = Config.data["general"]
	var temp := UI.spin(float(g["temperature"]), 0.0, 1.5, 0.05)
	temp.value_changed.connect(func(v): _gset("temperature", v))
	_field(Loc.t("temperature"), temp, Loc.t("temperature_hint"))
	var to := UI.spin(float(g["timeoutSec"]), 30, 1800, 10)
	to.value_changed.connect(func(v): _gset("timeoutSec", int(v)))
	_field(Loc.t("timeout"), to)
	var cc := UI.spin(float(g["contextChars"]), 4000, 200000, 1000)
	cc.value_changed.connect(func(v): _gset("contextChars", int(v)))
	_field(Loc.t("context_chars"), cc, Loc.t("context_chars_hint"))
	var bs := UI.spin(float(g["batchSize"]), 2, 10, 1)
	bs.value_changed.connect(func(v): _gset("batchSize", int(v)))
	_field(Loc.t("batch_size"), bs, Loc.t("batch_size_hint"))
	var im := UI.check(Loc.t("send_images"), bool(g["sendImages"]))
	im.toggled.connect(func(on): _gset("sendImages", on))
	_content.add_child(im)
	var fm := UI.check(Loc.t("fast_mode"), bool(g.get("fastMode", true)))
	fm.toggled.connect(func(on): _gset("fastMode", on))
	_content.add_child(fm)
	_content.add_child(UI.label(Loc.t("fast_mode_hint"), 13, UI.DIM, false, true))


func _prov_name(id: String) -> String:
	for p in _providers:
		if p["id"] == id:
			return p["name"]
	return id


func _dot(color: Color) -> Control:
	var d := Panel.new()
	d.custom_minimum_size = Vector2(14, 14)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.add_theme_stylebox_override("panel", UI.style(color, color.lightened(0.3), 1, 7, 0))
	return d


func _card(p: Dictionary) -> Control:
	var id: String = p["id"]
	var pc := _prov_cfg(id)
	var connected: bool = pc.get("connected", false)
	var in_use: bool = Config.data["ai"].get("provider", "") == id
	var border := UI.PINK if in_use else (UI.GREEN if connected else UI.DIM.darkened(0.4))
	var card := UI.panel(border, Color(0.02, 0.06, 0.05, 0.85), 2 if (in_use or connected) else 1)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	top.add_child(_dot(UI.GREEN if connected else (UI.PINK if str(pc.get("error", "")) != "" else UI.DIM.darkened(0.3))))
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(UI.label(p["name"], 17, UI.WHITE, true))
	var st := ""
	if connected:
		st = Loc.t("conn_connected") + " · " + Loc.t("models_count", [(pc.get("models", []) as Array).size()])
	else:
		st = Loc.t("conn_not_connected")
	var stl := UI.label(st, 13, UI.GREEN if connected else UI.DIM)
	info.add_child(stl)
	var sub := str(pc.get("keyMask", "")) if str(pc.get("keyMask", "")) != "" else str(pc.get("base", p.get("base", "")))
	info.add_child(UI.label(sub, 12, UI.DIM))
	if str(pc.get("error", "")) != "" and not connected:
		var el := UI.label(str(pc["error"]).left(160), 12, UI.PINK, false, true)
		info.add_child(el)
	var need_key: bool = p.get("key", "none") != "none"
	var editing: bool = (not connected) or _open_edit.get(id, false)
	var key_in: LineEdit = null
	var url_in: LineEdit = null
	if connected:
		if in_use:
			top.add_child(UI.label(Loc.t("conn_in_use"), 14, UI.PINK, true))
		else:
			var use := UI.button(Loc.t("conn_use"), 14, UI.PINK)
			use.pressed.connect(func():
				var models: Array = pc.get("models", [])
				await Config.save({"ai": {"provider": id, "model": str(models[0]["id"]) if not models.is_empty() else ""}})
				_show())
			top.add_child(use)
		var ed := UI.button(Loc.t("conn_edit"), 14, UI.CYAN)
		ed.pressed.connect(func():
			_open_edit[id] = not _open_edit.get(id, false)
			_show())
		top.add_child(ed)
		var rf := UI.button(Loc.t("refresh_models"), 14, UI.CYAN)
		rf.tooltip_text = Loc.t("refresh_models")
		rf.pressed.connect(func(): _connect(id, null, null))
		top.add_child(rf)
		var dc := UI.button("x", 14, UI.PINK)
		dc.tooltip_text = Loc.t("conn_disconnect")
		dc.pressed.connect(func():
			var r: Dictionary = await Bridge.call_api("providers.disconnect", {"id": id})
			if r.get("ok", false):
				_apply_public(r["data"])
			_show())
		top.add_child(dc)
	if editing:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		if id in LOCAL_IDS or id == "custom" or p.get("custom", false) or _open_edit.get(id, false):
			url_in = UI.line_edit(str(pc.get("base", p.get("base", ""))), "https://…", 0)
			row.add_child(UI.expand(url_in))
		if need_key:
			key_in = UI.line_edit("", Loc.t("api_key_placeholder"), 220)
			key_in.secret = true
			row.add_child(UI.expand(key_in))
		var cn := UI.button(Loc.t("conn_connect"), 15, UI.GREEN)
		cn.disabled = not Bridge.available or _busy.get(id, false)
		cn.pressed.connect(func(): _connect(id, url_in, key_in))
		row.add_child(cn)
		if p.get("custom", false):
			var rm := UI.button(Loc.t("custom_remove"), 14, UI.PINK)
			rm.pressed.connect(func():
				var r: Dictionary = await Bridge.call_api("providers.removeCustom", {"id": id})
				if r.get("ok", false):
					_apply_public(r["data"])
				_reload_providers())
			row.add_child(rm)
		var help := Loc.t("help_" + id)
		if help != "help_" + id:
			v.add_child(UI.label(help, 12, UI.DIM, false, true))
	return card


func _connect(id: String, url_in, key_in) -> void:
	_busy[id] = true
	_status.text = Loc.t("testing") + " " + _prov_name(id)
	var args := {"id": id}
	if url_in != null:
		args["base"] = (url_in as LineEdit).text.strip_edges()
	if key_in != null and (key_in as LineEdit).text.strip_edges() != "":
		args["apiKey"] = (key_in as LineEdit).text.strip_edges()
	var r: Dictionary = await Bridge.call_api("providers.connect", args)
	_busy[id] = false
	if not is_instance_valid(_content):
		return
	if r.get("ok", false):
		_apply_public(r["data"])
		_open_edit[id] = false
		# first connected provider becomes the active one automatically
		var pc := _prov_cfg(id)
		if pc.get("connected", false) and not _prov_cfg(str(Config.data["ai"].get("provider", ""))).get("connected", false):
			var models: Array = pc.get("models", [])
			await Config.save({"ai": {"provider": id, "model": str(models[0]["id"]) if not models.is_empty() else ""}})
	_show()


func _refresh_all() -> void:
	_status.text = Loc.t("loading_models")
	var r: Dictionary = await Bridge.call_api("providers.refreshAll")
	if r.get("ok", false):
		_apply_public(r["data"])
	_show()


func _custom_form() -> Control:
	var card := UI.panel(UI.CYAN.darkened(0.3), Color(0.02, 0.05, 0.07, 0.85), 1)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var nm := UI.line_edit("", Loc.t("custom_name"), 0)
	var fmt := UI.option(["OpenAI-compatible", "Anthropic-compatible"], 0)
	v.add_child(UI.row([UI.expand(nm), fmt]))
	var url := UI.line_edit("", "Base URL (https://api.example.com/v1)", 0)
	v.add_child(url)
	var key := UI.line_edit("", Loc.t("api_key"), 0)
	key.secret = true
	var add := UI.button(Loc.t("custom_add"), 15, UI.GREEN)
	add.disabled = not Bridge.available
	add.pressed.connect(func():
		if url.text.strip_edges() == "":
			return
		var r: Dictionary = await Bridge.call_api("providers.addCustom", {"name": nm.text.strip_edges(), "kind": "anthropic" if fmt.selected == 1 else "openai", "base": url.text.strip_edges()})
		if r.get("ok", false):
			await _reload_providers(false)
			var k := LineEdit.new()
			k.text = key.text
			var u := LineEdit.new()
			u.text = url.text.strip_edges()
			_connect(str(r["data"]["id"]), u, k))
	v.add_child(UI.row([UI.expand(key), add]))
	return card


func _reload_providers(show: bool = true) -> void:
	var r: Dictionary = await Bridge.call_api("providers.list")
	if r.get("ok", false):
		_providers = r["data"]
	var s: Dictionary = await Bridge.call_api("settings.get")
	if s.get("ok", false):
		_apply_public(s["data"])
	if show:
		_show()


func _test_ai() -> void:
	_status.text = Loc.t("testing")
	var r: Dictionary = await Bridge.call_api("providers.test", {"provider": Config.data["ai"]["provider"], "model": Config.data["ai"].get("model", "")})
	if not is_instance_valid(_status):
		return
	if r.get("ok", false):
		_status.text = Loc.t("test_ok", [int(r["data"]["models"]), str(r["data"]["reply"]).strip_edges().left(80)])
		_status.add_theme_color_override("font_color", UI.GREEN)
	else:
		_status.text = Loc.t("provider_error") + " " + str(r.get("error", ""))
		_status.add_theme_color_override("font_color", UI.PINK)



# ── language ──
func _lang_tab() -> void:
	_title(Loc.t("tab_language"))
	_content.add_child(UI.label(Loc.t("language_hint"), 14, UI.DIM, false, true))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content.add_child(grid)
	for l in Loc.LANGS:
		var on: bool = l["code"] == Loc.code
		var b := UI.button("", 15, UI.PINK if on else UI.GREEN)
		b.custom_minimum_size = Vector2(205, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 10
		h.add_theme_constant_override("separation", 10)
		b.add_child(h)
		var fl := TextureRect.new()
		fl.texture = Loc.flag(l["code"])
		fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fl.custom_minimum_size = Vector2(44, 33)
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(fl)
		var tv := VBoxContainer.new()
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		var n1 := UI.label(l["name"], 16, UI.WHITE if not on else UI.PINK, true)
		n1.add_theme_font_override("font", Loc.all_font)
		n1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n2 := UI.label(l["en"], 11, UI.DIM)
		n2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(n1)
		tv.add_child(n2)
		h.add_child(tv)
		var c: String = l["code"]
		b.pressed.connect(func():
			Loc.set_language(c)
			await Config.save({"language": c})
			Game.set_meta("settings_tab", "lang")
			Game.goto(Game.SCENE_SETTINGS))
		grid.add_child(b)


# ── general ──
func _general_tab() -> void:
	_title(Loc.t("tab_general"))
	var g: Dictionary = Config.data["general"]
	# theme toggle: Matrix Hacker / Light Universe / Dark Universe (applies right away)
	_content.add_child(UI.label(Loc.t("theme"), 17, UI.CYAN, true))
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	_content.add_child(th)
	var cur_theme := str(g.get("theme", "matrix"))
	for t in [["matrix", "theme_matrix"], ["light_universe", "theme_light"], ["dark_universe", "theme_dark"]]:
		var tid: String = t[0]
		var tb := UI.button(("▶ " if tid == cur_theme else "") + Loc.t(t[1]), 16, UI.PINK if tid == cur_theme else UI.GREEN)
		tb.custom_minimum_size = Vector2(0, 48)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func():
			if tid == str(Config.g("theme", "matrix")):
				return
			await Config.save({"general": {"theme": tid}})
			Game.set_meta("settings_tab", "general")
			Game.goto(Game.SCENE_SETTINGS))
		th.add_child(tb)
	_content.add_child(UI.label(Loc.t("theme_hint"), 13, UI.DIM, false, true))
	_content.add_child(UI.spacer(6))
	var ts := UI.spin(float(g["defaultTeamSize"]), 1, Game.MAX_MEMBERS, 1)
	ts.value_changed.connect(func(v): _gset("defaultTeamSize", int(v)))
	_field(Loc.t("default_team_size"), ts)
	var qp := UI.spin(float(g.get("questionsPerPerson", 15)), 10, 30, 1)
	qp.value_changed.connect(func(v): _gset("questionsPerPerson", int(v)))
	_field(Loc.t("questions_per_person"), qp, Loc.t("questions_per_person_hint"))
	var dd := UI.spin(float(g["defaultDays"]), 7, 365, 1)
	dd.value_changed.connect(func(v): _gset("defaultDays", int(v)))
	_field(Loc.t("default_days"), dd)
	for k in [["crt", "opt_crt"], ["matrixRain", "opt_rain"], ["typewriter", "opt_typewriter"], ["saveHistory", "opt_history"], ["askSave", "opt_ask_save"]]:
		var key: String = k[0]
		var c := UI.check(Loc.t(k[1]), bool(g[key]))
		c.toggled.connect(func(on): _gset(key, on))
		_content.add_child(c)
	# Full screen. Desktop: the Electron window (remembered for the next start). Web: the browser Fullscreen API,
	# which must be requested from the click itself, so Godot asks for it directly (a browser cannot remember it).
	var fs_now: bool = bool(g["fullscreen"]) if not Bridge.is_web else DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	var fs := UI.check(Loc.t("opt_fullscreen"), fs_now)
	fs.toggled.connect(func(on):
		_gset("fullscreen", on)
		if Bridge.is_web or not Bridge.available:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
		else:
			Bridge.call_api("settings.fullscreen", {"on": on}))
	_content.add_child(fs)
	_content.add_child(UI.spacer(8))
	var logs := UI.button(Loc.t("open_logs"), 16, UI.YELLOW)
	logs.disabled = not Bridge.available
	logs.pressed.connect(func(): Bridge.call_api("log.open", {}))
	var copy := UI.button(Loc.t("copy_logs"), 16, UI.YELLOW)
	copy.disabled = not Bridge.available
	copy.pressed.connect(func():
		var r: Dictionary = await Bridge.call_api("log.tail", {"n": 200})
		if r.get("ok", false):
			var lines := []
			for x in r["data"]:
				lines.append(JSON.stringify(x))
			DisplayServer.clipboard_set("
".join(lines))
			UI.toast(self, Loc.t("copied")))
	_content.add_child(UI.row([logs, copy]))
	var open := UI.button(Loc.t("open_data_folder"), 16, UI.CYAN)
	open.pressed.connect(func(): Bridge.call_api("history.open", {}))
	open.disabled = not Bridge.available
	_content.add_child(UI.row([open]))


func _gset(k: String, v) -> void:
	Config.save({"general": {k: v}})


# ── about ──
func _about_tab() -> void:
	_title(Loc.t("tab_about"))
	var r: Dictionary = await Bridge.call_api("app.info")
	var ver := str(ProjectSettings.get_setting("application/config/version", ""))
	if not is_instance_valid(_content):
		return
	# version + where it runs (desktop: Electron version and the data folder; web: Cloudflare Workers)
	var info: Dictionary = r.get("data", {}) if r.get("ok", false) and r.get("data") is Dictionary else {}
	var plat := [["แบ่งงาน · Baeng Ngan", "v" + ver, "1E9E55"]]
	if info.get("web", false):
		plat.append(["Platform", "Web · Cloudflare Workers", "F38020"])
	elif info.get("electron") != null:
		plat.append(["Platform", "Desktop · Electron " + str(info["electron"]), "47848F"])
	else:
		plat.append(["Platform", "Godot " + Engine.get_version_info()["string"], "478CBF"])
	_content.add_child(UI.badges(plat, 15))
	if info.get("userData") != null:
		_content.add_child(UI.label(Loc.t("about_data", [str(info["userData"])]), 13, UI.DIM, false, true))
	_content.add_child(UI.spacer(6))
	_content.add_child(UI.label(Loc.t("about_text"), 16, UI.WHITE, false, true))
	_content.add_child(UI.spacer(6))
	_content.add_child(UI.label(Loc.t("about_stack"), 16, UI.CYAN, true))
	_content.add_child(UI.badges(StackInfo.STACK))
	_content.add_child(UI.spacer(4))
	_content.add_child(UI.label(Loc.t("about_licenses"), 16, UI.CYAN, true))
	_content.add_child(UI.badges(StackInfo.LICENSES))
	_content.add_child(UI.spacer(6))
	if is_instance_valid(_content):
		var cr := UI.button(Loc.t("credits"), 18, UI.PINK)
		cr.pressed.connect(func(): Game.goto(Game.SCENE_CREDITS))
		_content.add_child(UI.row([cr]))
