# Collapsible "what is the AI doing" feed: a panel header (▼/▶ minimises the whole feed) and one row per activity
# (plan, research, analysis, each question batch…). Click a row's arrow to open its details: requests sent, time,
# tokens (and hidden "thinking" tokens), questions kept or rejected and why.
extends VBoxContainer

const UI = preload("res://scripts/ui.gd")

var _rows := {}        # id -> {box, head, body, data}
var _order: Array = []
var _open := {}        # id -> bool (user's choice per row)
var _list: VBoxContainer
var _scroll: ScrollContainer
var _toggle: Button
var _minimised := false
var _tick := 0.0
var _touched := false   # the person opened or closed something


func touched() -> bool:
	return _touched


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	_toggle = UI.button("", 15, UI.CYAN)
	_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toggle.pressed.connect(func():
		_touched = true
		_minimised = not _minimised
		_scroll.visible = not _minimised
		_refresh_toggle())
	bar.add_child(_toggle)
	var ex := UI.button(Loc.t("expand_all"), 13, UI.DIM)
	ex.pressed.connect(func(): _set_all(true))
	bar.add_child(ex)
	var co := UI.button(Loc.t("collapse_all"), 13, UI.DIM)
	co.pressed.connect(func(): _set_all(false))
	bar.add_child(co)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)
	_refresh_toggle()


func _refresh_toggle() -> void:
	var running := 0
	for id in _rows:
		if str(_rows[id]["data"].get("status", "")) == "run":
			running += 1
	var s := ("▶  " if _minimised else "▼  ") + Loc.t("activity_title") + "  (%d" % _rows.size()
	if running > 0:
		s += " · %d %s" % [running, Loc.t("activity_running")]
	_toggle.text = s + ")"


func _set_all(on: bool) -> void:
	_touched = true
	for id in _rows:
		_open[id] = on
		_apply(id)


# a: {id, title, status: run|ok|warn|fail|skip, lines: [], ms, t0}
func upsert(a: Dictionary) -> void:
	var id := str(a.get("id", ""))
	if id == "":
		return
	if not _rows.has(id):
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		_list.add_child(box)
		var head := Button.new()
		head.flat = true
		head.alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		head.clip_text = true
		head.add_theme_font_size_override("font_size", 15)
		head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		head.mouse_filter = Control.MOUSE_FILTER_PASS   # let the mouse wheel scroll the list
		head.pressed.connect(func():
			_touched = true
			_open[id] = not bool(_open.get(id, false))
			_apply(id))
		box.add_child(head)
		var body := Label.new()
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 13)
		body.add_theme_color_override("font_color", UI.DIM)
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 34)
		m.add_theme_constant_override("margin_bottom", 6)
		m.add_child(body)
		box.add_child(m)
		_rows[id] = {"box": box, "head": head, "body": body, "wrap": m, "data": {}}
		_order.append(id)
		var at_end := _scroll.scroll_vertical >= int(_scroll.get_v_scroll_bar().max_value - _scroll.size.y - 30)
		if at_end:
			_follow.call_deferred()
	var r: Dictionary = _rows[id]
	r["data"] = a
	var lines: Array = a.get("lines", [])
	(r["body"] as Label).text = "\n".join(lines.map(func(x): return str(x))) if not lines.is_empty() else "…"
	_apply(id)
	_refresh_toggle()


func _follow() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _apply(id: String) -> void:
	var r: Dictionary = _rows[id]
	var d: Dictionary = r["data"]
	var open := bool(_open.get(id, false))
	(r["wrap"] as Control).visible = open
	var st := str(d.get("status", "run"))
	var col: Color = {"run": UI.YELLOW, "ok": UI.GREEN, "warn": UI.YELLOW, "fail": UI.PINK, "skip": UI.DIM}.get(st, UI.WHITE)
	var head: Button = r["head"]
	head.add_theme_color_override("font_color", col)
	head.add_theme_color_override("font_hover_color", col.lightened(0.3))
	head.add_theme_color_override("font_pressed_color", col)
	head.add_theme_color_override("font_focus_color", col)
	var tag: String = {"run": "[..]", "ok": "[OK]", "warn": "[!!]", "fail": "[ERR]", "skip": "[SKIP]"}.get(st, "[..]")
	head.text = "%s  %s  %s   %s" % ["▼" if open else "▶", tag, str(d.get("title", id)), _time(d)]


func _time(d: Dictionary) -> String:
	var ms := float(d.get("ms", 0))
	if str(d.get("status", "")) == "run" and d.has("t0"):
		ms = maxf(ms, Time.get_unix_time_from_system() * 1000.0 - float(d["t0"]))
		var dots := ".".repeat(1 + int(Time.get_ticks_msec() / 400) % 3)
		return "%.0f s %s" % [ms / 1000.0, dots]
	return "%.1f s" % (ms / 1000.0)


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.4:
		return
	_tick = 0.0
	for id in _rows:
		if str(_rows[id]["data"].get("status", "")) == "run":
			_apply(id)
