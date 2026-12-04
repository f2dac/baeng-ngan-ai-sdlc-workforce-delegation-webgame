# HISTORY: past evaluations (results, PDFs and card images). Open one to view, re-export or re-share it.
extends Control

const UI = preload("res://scripts/ui.gd")
const Scoring = preload("res://scripts/scoring.gd")

var _list: VBoxContainer
var _status: Label
var _confirm := ""


func _ready() -> void:
	UI.decorate(self)
	var root := UI.page(self)
	root.add_child(UI.header(0, Loc.t("history_title"), Loc.t("history_sub")))
	var p := UI.panel(UI.YELLOW)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	_status = UI.label("", 14, UI.DIM, false, true)
	v.add_child(_status)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	sc.add_child(_list)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	root.add_child(nav)
	var back := UI.button("<< " + Loc.t("back"), 18, UI.GREEN)
	back.pressed.connect(func(): Game.go_back())
	nav.add_child(back)
	var folder := UI.button(Loc.t("open_data_folder"), 18, UI.CYAN)
	folder.pressed.connect(func(): Bridge.call_api("history.open", {}))
	folder.disabled = not Bridge.available
	nav.add_child(folder)
	_load()


func _load() -> void:
	for c in _list.get_children():
		c.queue_free()
	if not Bridge.available:
		_status.text = Loc.t("need_desktop")
		return
	var r: Dictionary = await Bridge.call_api("history.list")
	if not is_instance_valid(_status):
		return
	if not r.get("ok", false):
		_status.text = Loc.t("failed") + " " + str(r.get("error", ""))
		return
	var items: Array = r["data"]
	_status.text = Loc.t("history_count", [items.size()]) if not items.is_empty() else Loc.t("history_empty")
	for it in items:
		_list.add_child(_row(it))


func _row(it: Dictionary) -> Control:
	var p := UI.panel(UI.GREEN.darkened(0.3), Color(0, 0, 0, 0.5), 1)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var fl := TextureRect.new()
	fl.texture = Loc.flag(str(it.get("lang", "en")))
	fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fl.custom_minimum_size = Vector2(36, 27)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(fl)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	var title := str(it.get("project", ""))
	tv.add_child(UI.label(title if title != "" else "—", 18, UI.WHITE, true))
	var files: Array = it.get("files", [])
	var pdfs := files.filter(func(f): return str(f).ends_with(".pdf")).size()
	var pngs := files.filter(func(f): return str(f).ends_with(".png")).size()
	tv.add_child(UI.label(Loc.t("history_line", [str(it.get("created", "")).replace("T", " ").left(16), int(it.get("members", 0)), float(it.get("avg", 0.0)), pdfs, pngs]) + ("  ·  Rev.1–%d" % int(it.get("revs", 1)) if int(it.get("revs", 1)) > 1 else ""), 13, UI.DIM))
	h.add_child(tv)
	var id := str(it["id"])
	var open := UI.button(Loc.t("open"), 15, UI.GREEN)
	open.pressed.connect(func(): _open(id))
	h.add_child(open)
	var folder := UI.button(Loc.t("files"), 15, UI.CYAN)
	folder.pressed.connect(func(): Bridge.call_api("history.open", {"id": id}))
	h.add_child(folder)
	var del := UI.button(Loc.t("delete"), 15, UI.PINK)
	del.pressed.connect(func():
		if _confirm != id:
			_confirm = id
			del.text = Loc.t("confirm_delete")
			return
		await Bridge.call_api("history.delete", {"id": id})
		_confirm = ""
		_load())
	h.add_child(del)
	return p


func _open(id: String) -> void:
	_status.text = Loc.t("working")
	var r: Dictionary = await Bridge.call_api("history.get", {"id": id})
	if not r.get("ok", false):
		_status.text = Loc.t("failed") + " " + str(r.get("error", ""))
		return
	Game.from_session(r["data"])
	if Game.members.is_empty():
		_status.text = Loc.t("failed")
		return
	Game.compute_results()
	Game.goto(Game.SCENE_RESULT)
