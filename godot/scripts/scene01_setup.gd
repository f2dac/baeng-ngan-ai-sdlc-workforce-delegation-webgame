# SCENE 01 — THE CONTROLLER: project topic + context documents + AI model + the team.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const ModelPicker = preload("res://scripts/model_picker.gd")
const DatePicker = preload("res://scripts/date_picker.gd")

const DEMO_NAMES := ["มิว", "ภูมิ", "ฟ้า", "บอส", "แพรว", "ต้นกล้า", "ใบเตย", "เจ", "มายด์", "ไอซ์", "ปั้น", "น้ำหวาน", "ออม", "กันต์", "พลอย", "ท็อป", "เฟิร์น", "ซัน"]
const TYPE_ICON := {"image": "IMG", "pdf": "PDF", "docx": "DOC", "pptx": "PPT", "xlsx": "XLS", "md": "MD", "txt": "TXT"}

var _spin: SpinBox
var _today
var _rows_box: VBoxContainer
var _entries: Array = []   # {name, start, end}
var _err: Label
var _bubble: Label
var _name: LineEdit
var _details: TextEdit
var _files: Array = []     # extracted files
var _files_box: VBoxContainer
var _drop: PanelContainer
var _drop_label: Label
var _picker
var _ai_status: Label
var _offline: CheckButton


func _ready() -> void:
	UI.decorate(self)
	if not Config.loaded:
		await Config.saved
	var d: Dictionary = Game.draft
	var root := UI.page(self)
	root.add_child(UI.header(1, "THE CONTROLLER", Loc.t("controller_sub")))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 18)
	root.add_child(hb)

	# ── left: the hooded controller + menu ──
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	left.add_theme_constant_override("separation", 8)
	hb.add_child(left)
	var bub := UI.bubble("", 15)
	left.add_child(bub)
	_bubble = bub.get_meta("label")
	var mp := UI.manga_panel()
	mp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(mp)
	var av := Avatar.new()
	av.setup(1337, true, UI.GREEN, true)
	av.custom_minimum_size = Vector2(260, 180)
	mp.add_child(av)
	var set_b := UI.button(Loc.t("menu_settings"), 17, UI.CYAN)
	set_b.pressed.connect(func():
		_save_draft()
		Game.goto(Game.SCENE_SETTINGS))
	var his_b := UI.button(Loc.t("menu_history"), 17, UI.YELLOW)
	his_b.pressed.connect(func():
		_save_draft()
		Game.goto(Game.SCENE_HISTORY))
	set_b.custom_minimum_size.y = 44
	his_b.custom_minimum_size.y = 44
	left.add_child(UI.row([UI.expand(set_b), UI.expand(his_b)]))

	# ── right: terminal form ──
	var term := UI.panel(UI.GREEN)
	term.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(term)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	term.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 8)
	scroll.add_child(tv)
	tv.add_child(UI.label("root@baengngan:~$ ./setup --team=interns --max=15 --sdlc=full --agents=on", 14, UI.DIM))

	# 1) project
	tv.add_child(UI.label("1 · " + Loc.t("sec_project"), 18, UI.YELLOW, true))
	_name = UI.line_edit(str(d.get("name", "")), Loc.t("project_name_ph"))
	tv.add_child(UI.row([_lbl(Loc.t("project_name")), UI.expand(_name)]))
	tv.add_child(_lbl(Loc.t("project_details") + " *"))
	_details = UI.text_edit(str(d.get("details", "")), Loc.t("project_details_ph"), 96)
	tv.add_child(_details)

	# 2) context documents
	tv.add_child(UI.label("2 · " + Loc.t("sec_contexts"), 18, UI.YELLOW, true))
	_drop = PanelContainer.new()
	_drop.add_theme_stylebox_override("panel", UI.style(Color(0.2, 1, 0.55, 0.05), UI.CYAN.darkened(0.2), 2, 8, 12))
	_drop.custom_minimum_size.y = 70
	tv.add_child(_drop)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 12)
	_drop.add_child(dh)
	_drop_label = UI.label(Loc.t("drop_here"), 15, UI.CYAN, false, true)
	dh.add_child(UI.expand(_drop_label))
	var browse := UI.button(Loc.t("browse"), 15, UI.CYAN)
	browse.pressed.connect(_on_browse)
	browse.disabled = not Bridge.available
	dh.add_child(browse)
	_files_box = VBoxContainer.new()
	_files_box.add_theme_constant_override("separation", 4)
	tv.add_child(_files_box)
	_files = d.get("files", [])
	_render_files()
	Bridge.files_dropped.connect(_on_dropped)
	Bridge.drag_hover.connect(_on_hover)

	# 3) AI model
	tv.add_child(UI.label("3 · " + Loc.t("sec_ai"), 18, UI.YELLOW, true))
	var prov := str(Config.data["ai"].get("provider", ""))
	_picker = ModelPicker.new()
	_picker.placeholder = Loc.t("choose_model")
	_picker.value = str(Config.data["ai"].get("model", ""))
	_picker.picked.connect(func(id): Config.save({"ai": {"model": id}}))
	var refresh := UI.button(Loc.t("refresh_models"), 14, UI.CYAN)
	refresh.pressed.connect(_load_models)
	tv.add_child(UI.row([_lbl(_provider_name(prov)), UI.expand(_picker), refresh]))
	_ai_status = UI.label("", 13, UI.DIM, false, true)
	tv.add_child(_ai_status)
	_offline = UI.check(Loc.t("offline_bank"), bool(d.get("offline", not Bridge.available)))
	tv.add_child(_offline)

	# 4) team
	tv.add_child(UI.label("4 · " + Loc.t("sec_team"), 18, UI.YELLOW, true))
	_today = _date(str(d.get("today", Game.today_str())), 160)
	_spin = UI.spin(float(d.get("count", Config.g("defaultTeamSize", 10))), 1, Game.MAX_MEMBERS, 1, 110)
	tv.add_child(UI.row([_lbl(Loc.t("today")), _today, _lbl(Loc.t("team_size")), _spin]))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	for t in [["#", 36.0], [Loc.t("col_name"), 0.0], [Loc.t("col_start"), 140.0], [Loc.t("col_end"), 140.0], ["", 40.0]]:
		var l := UI.label(t[0], 13, UI.DIM)
		l.custom_minimum_size = Vector2(t[1], 0)
		if t[1] == 0.0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(l)
	tv.add_child(head)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 5)
	tv.add_child(_rows_box)
	var add_b := UI.button(Loc.t("add_member"), 15, UI.CYAN)
	add_b.pressed.connect(_on_add)
	var demo_b := UI.button(Loc.t("demo_data"), 15, UI.YELLOW)
	demo_b.pressed.connect(_on_demo)
	tv.add_child(UI.row([add_b, demo_b]))

	_err = UI.label("", 15, UI.PINK, false, true)
	outer.add_child(_err)
	var go := UI.button(">> START MISSION · " + Loc.t("start"), 21, UI.GREEN)
	go.custom_minimum_size = Vector2(0, 48)
	go.pressed.connect(_on_start)
	outer.add_child(go)

	_entries = d.get("entries", [])
	_spin.value_changed.connect(func(v: float): _sync(int(v)))
	_sync(int(_spin.value))
	UI.typewrite(_bubble, Loc.t("controller_bubble"))
	_load_models()


func _exit_tree() -> void:
	if Bridge.files_dropped.is_connected(_on_dropped):
		Bridge.files_dropped.disconnect(_on_dropped)
	if Bridge.drag_hover.is_connected(_on_hover):
		Bridge.drag_hover.disconnect(_on_hover)


func _on_hover(on: bool) -> void:
	if is_instance_valid(_drop):
		_drop.modulate = Color(1.4, 1.4, 1.4) if on else Color.WHITE


func _lbl(t: String) -> Label:
	var l := UI.label(t, 15, UI.CYAN)
	l.custom_minimum_size = Vector2(150, 0)
	return l


func _provider_name(id: String) -> String:
	for p in [["lmstudio", "LM Studio"], ["ollama", "Ollama"], ["docker", "Docker Model Runner"], ["openai", "OpenAI"], ["anthropic", "Anthropic"], ["gemini", "Gemini"], ["openrouter", "OpenRouter"], ["custom", "Custom"]]:
		if p[0] == id:
			return p[1]
	return id


func _save_draft() -> void:
	Game.draft = {"name": _name.text, "details": _details.text, "files": _files, "entries": _entries, "today": _today.value,
		"count": int(_spin.value), "offline": _offline.button_pressed}


func _load_models() -> void:
	if not Bridge.available:
		_ai_status.text = Loc.t("need_desktop")
		return
	_ai_status.text = Loc.t("loading_models")
	var r: Dictionary = await Bridge.call_api("providers.models", {"provider": Config.data["ai"].get("provider", "ollama")})
	if not is_instance_valid(_ai_status):
		return
	if r.get("ok", false):
		var models: Array = r["data"]
		_picker.set_items(models, str(Config.data["ai"].get("model", "")))
		if models.is_empty():
			_ai_status.text = Loc.t("no_models_hint")
			_ai_status.add_theme_color_override("font_color", UI.YELLOW)
		else:
			_ai_status.text = Loc.t("models_found", [models.size()])
			_ai_status.add_theme_color_override("font_color", UI.GREEN)
	else:
		_ai_status.text = Loc.t("provider_error") + " " + str(r.get("error", "")) + " · " + Loc.t("check_settings")
		_ai_status.add_theme_color_override("font_color", UI.PINK)


# ── context files ──
func _on_browse() -> void:
	var r: Dictionary = await Bridge.call_api("docs.pick")
	if r.get("ok", false):
		_on_dropped(r["data"])


func _on_dropped(paths: Array) -> void:
	if paths.is_empty() or not is_instance_valid(_drop_label):
		return
	_drop_label.text = Loc.t("reading_files", [paths.size()])
	var r: Dictionary = await Bridge.call_api("docs.extract", {"paths": paths})
	if not is_instance_valid(_drop_label):
		return
	_drop_label.text = Loc.t("drop_here")
	if not r.get("ok", false):
		_err.text = str(r.get("error", ""))
		return
	for f in r["data"]:
		var dup := false
		for g in _files:
			if g.get("path", "") == f.get("path", ""):
				dup = true
		if not dup:
			_files.append(f)
	_render_files()


func _render_files() -> void:
	for c in _files_box.get_children():
		c.queue_free()
	for i in _files.size():
		var f: Dictionary = _files[i]
		var typ := str(f.get("type", "?"))
		var bad: bool = str(f.get("error", "")) != ""
		var tag := UI.label(str(TYPE_ICON.get(typ, typ.to_upper().left(4))), 12, UI.BG, true)
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", UI.style(UI.PINK if bad else UI.CYAN, UI.CYAN, 0, 4, 4))
		tp.custom_minimum_size = Vector2(46, 0)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tp.add_child(tag)
		var nl := UI.label(str(f.get("name", "")), 14, UI.WHITE)
		nl.clip_text = true
		var info := ""
		if bad:
			info = "! " + str(f["error"])
		elif typ == "image":
			info = Loc.t("image_attached")
		else:
			info = Loc.t("chars_read", [int(f.get("chars", 0))]) + (" · " + Loc.t("truncated") if f.get("truncated", false) else "")
		var il := UI.label(info, 12, UI.PINK if bad else UI.DIM)
		il.clip_text = true
		var del := UI.button("x", 14, UI.PINK)
		del.custom_minimum_size = Vector2(34, 28)
		var idx := i
		del.pressed.connect(func():
			_files.remove_at(idx)
			_render_files())
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", -2)
		nv.add_child(nl)
		nv.add_child(il)
		_files_box.add_child(UI.row([tp, UI.expand(nv), del], 8))


# ── team rows ──
func _default_entry(i: int) -> Dictionary:
	var t := Game.parse_date(_today.value)
	if t < 0:
		t = Game.parse_date(Game.today_str())
	return {"name": "Intern %d" % (i + 1), "start": Game.date_str(t), "end": Game.date_str(t + int(Config.g("defaultDays", 60)))}


func _sync(n: int) -> void:
	while _entries.size() < n:
		_entries.append(_default_entry(_entries.size()))
	while _entries.size() > n:
		_entries.pop_back()
	_rebuild()


func _rebuild() -> void:
	for c in _rows_box.get_children():
		c.queue_free()
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var num := UI.label("#%d" % (i + 1), 16, UI.GREEN, true)
		num.custom_minimum_size = Vector2(36, 0)
		row.add_child(num)
		var name_e := UI.line_edit(e["name"], Loc.t("col_name"), 0)
		name_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_e.text_changed.connect(func(t: String): _entries[i]["name"] = t)
		row.add_child(name_e)
		var s_e = _date(e["start"], 140)
		s_e.date_changed.connect(func(t: String): _entries[i]["start"] = t)
		row.add_child(s_e)
		var e_e = _date(e["end"], 140)
		e_e.date_changed.connect(func(t: String): _entries[i]["end"] = t)
		row.add_child(e_e)
		var del := UI.button("x", 15, UI.PINK)
		del.custom_minimum_size = Vector2(40, 34)
		del.pressed.connect(func(): _on_remove(i))
		row.add_child(del)
		_rows_box.add_child(row)


func _on_add() -> void:
	if _entries.size() >= Game.MAX_MEMBERS:
		_err.text = Loc.t("max_members", [Game.MAX_MEMBERS])
		return
	_spin.value = _entries.size() + 1


func _on_remove(i: int) -> void:
	if _entries.size() <= 1:
		return
	_entries.remove_at(i)
	_spin.set_value_no_signal(_entries.size())
	_rebuild()


func _on_demo() -> void:
	var t := Game.parse_date(_today.value)
	if t < 0:
		t = Game.parse_date(Game.today_str())
		_today.set_value(Game.today_str())
	var names := DEMO_NAMES.duplicate()
	names.shuffle()
	for i in _entries.size():
		var st := t + randi_range(-45, 15)
		_entries[i] = {"name": names[i % names.size()], "start": Game.date_str(st), "end": Game.date_str(st + randi_range(40, 150))}
	_rebuild()


func _validate_members(today: int) -> Array:
	var members := []
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var nm := String(e["name"]).strip_edges()
		var s := Game.parse_date(e["start"])
		var en := Game.parse_date(e["end"])
		if nm.is_empty():
			_err.text = Loc.t("err_no_name", [i + 1])
			return []
		if s < 0 or en < 0:
			_err.text = Loc.t("err_bad_date", [nm])
			return []
		if en < s:
			_err.text = Loc.t("err_end_before", [nm])
			return []
		if en < today:
			_err.text = Loc.t("err_ended", [nm])
			return []
		members.append({"name": nm, "start": s, "end": en, "seed": abs(nm.hash()) % 100000 + i * 17, "char": -1, "questions": [], "answers": [], "times": []})
	return members


func _on_start() -> void:
	_save_draft()
	var today := Game.parse_date(_today.value)
	if today < 0:
		_err.text = Loc.t("err_today")
		return
	if _details.text.strip_edges().length() < 10:
		_err.text = Loc.t("err_details")
		_details.grab_focus()
		return
	var offline := _offline.button_pressed
	var model := str(Config.data["ai"].get("model", ""))
	if not offline and (not Bridge.available or model == ""):
		_err.text = Loc.t("err_no_model")
		return
	var members := _validate_members(today)
	if members.is_empty():
		return
	Game.reset()
	Game.today = Game.date_str(today)
	Game.members = members
	Game.project = {"name": _name.text.strip_edges(), "details": _details.text.strip_edges(), "files": _files,
		"ai": {"provider": Config.data["ai"].get("provider", ""), "model": model}, "brief": {}, "source": "offline" if offline else "llm"}
	UI.flash(self)
	Game.goto(Game.SCENE_GENERATE)


# Quick demo for testing: Ctrl+Shift+D fills a random team, uses the offline bank, random characters and answers,
# then jumps straight to the results.
func _input(event: InputEvent) -> void:
	var ke := event as InputEventKey
	if ke == null or not ke.pressed or ke.echo or not ke.ctrl_pressed or not ke.shift_pressed:
		return
	if ke.keycode == KEY_G:
		# Ctrl+Shift+G (testing): demo team, but questions are written by the selected AI model
		get_viewport().set_input_as_handled()
		if _details.text.strip_edges().length() < 10:
			_details.text = "Demo project: a mobile app that helps small cafés take orders and loyalty points, with an AI assistant that suggests menus."
		_offline.button_pressed = false
		_on_demo()
		var td := Game.parse_date(_today.value)
		var ms := _validate_members(td)
		if ms.is_empty():
			return
		Game.reset()
		Game.today = Game.date_str(td)
		Game.members = ms.slice(0, 2)   # keep test runs small
		Game.project = {"name": _name.text if _name.text != "" else "Demo Café", "details": _details.text, "files": [],
			"ai": {"provider": Config.data["ai"].get("provider", ""), "model": Config.data["ai"].get("model", "")}, "brief": {}, "source": "llm"}
		Game.goto(Game.SCENE_GENERATE)
		return
	if ke.keycode != KEY_D:
		return
	get_viewport().set_input_as_handled()
	if _details.text.strip_edges().length() < 10:
		_details.text = "Demo project: a mobile app that helps small cafés take orders and loyalty points, with an AI assistant that suggests menus."
	_offline.button_pressed = true
	_on_demo()
	var today := Game.parse_date(_today.value)
	var members := _validate_members(today)
	if members.is_empty():
		return
	Game.reset()
	Game.today = Game.date_str(today)
	Game.members = members
	Game.project = {"name": _name.text if _name.text != "" else "Demo Café", "details": _details.text, "files": [], "ai": {}, "brief": {}, "source": "offline"}
	var Qs = load("res://scripts/questions.gd")
	var dealt: Dictionary = Qs.deal(Qs.offline_pool(), members.size())
	var chars := range(18)
	chars.shuffle()
	var order := range(members.size())
	order.shuffle()
	for k in members.size():
		var mi: int = order[k]
		var m: Dictionary = Game.members[mi]
		m["questions"] = dealt["sets"][mi]
		m["char"] = chars[k % chars.size()]
		for q in m["questions"]:
			m["answers"].append(randi_range(0, 4))
			m["times"].append(randf_range(2.0, 12.0))
		Game.answer_order.append(mi)
	Game.goto(Game.SCENE_RESULT)


func _date(v: String, w: float):
	var p = DatePicker.new()
	p.value = v
	p.custom_minimum_size.x = w
	return p
