# One page per intern: WHY they got their position, with Match %, rating, rarity, charts, reasons and their project work.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const R = preload("res://scripts/data_roles.gd")
const Charts = preload("res://scripts/charts.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Chars = preload("res://scripts/characters.gd")
const Card = preload("res://scripts/card.gd")
const Explain = preload("res://scripts/explain.gd")
const Exporter = preload("res://scripts/exporter.gd")

var _status: Label
var _key_layer: CanvasLayer


func _ready() -> void:
	UI.decorate(self)
	if Game.results.is_empty():
		Game.goto(Game.SCENE_SETUP)
		return
	var idx := clampi(Game.detail_index, 0, Game.members.size() - 1)
	var m: Dictionary = Game.members[idx]
	var res: Dictionary = Game.results[idx]
	var code: String = res["role"]
	var role: Dictionary = R.ROLES[code]
	var col := Color.html(role["color"])
	var n := Game.members.size()
	var rc: Color = Card.RARITY_COLOR[res["rarity"]]

	var root := UI.page(self)
	root.add_child(UI.header(Game.scene_no_detail(idx), "WHY · " + String(m["name"]).to_upper(), Loc.t("detail_sub", [idx + 1, n])))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 18)
	root.add_child(hb)

	# ── left: character card ──
	var mp := UI.manga_panel()
	mp.custom_minimum_size = Vector2(330, 0)
	hb.add_child(mp)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	mp.add_child(lv)
	var av := Avatar.new()
	av.setup_member(m, col, true)
	av.custom_minimum_size = Vector2(300, 150)
	av.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(av)
	var cname := ""
	if int(m.get("char", -1)) >= 0:
		cname = "  [%s]" % Chars.CHARS[int(m["char"])]["name"]
	var nm := UI.label(String(m["name"]) + cname, 24, UI.WHITE, true)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	lv.add_child(nm)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UI.style(Color(col.r, col.g, col.b, 0.18), col, 2, 14, 6))
	lv.add_child(badge)
	var bl := UI.label("%s\n%s" % [Scoring.role_title(res), role["en"]], 15, col, true, true)
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(bl)
	var kp := HBoxContainer.new()
	kp.alignment = BoxContainer.ALIGNMENT_CENTER
	kp.add_theme_constant_override("separation", 14)
	kp.add_child(UI.label("%d%%" % int(round(float(res["score"]))), 28, UI.GREEN, true))
	kp.add_child(UI.label("%.1f" % float(res["rating"]), 28, rc, true))
	kp.add_child(UI.label(res["rarity"], 28, rc, true))
	lv.add_child(kp)
	lv.add_child(_bar_row(Loc.t("factor_fit") + " (%d%%)" % int(round(Scoring.W_FIT * 100.0)), res["fit"][code], col))
	lv.add_child(_bar_row(Loc.t("factor_time") + " (%d%%)" % int(round(Scoring.W_TIME * 100.0)), res["time_s"][code], UI.CYAN))
	lv.add_child(_bar_row(Loc.t("factor_order") + " (%d%%)" % int(round(Scoring.W_ORDER * 100.0)), res["order_s"][code], UI.YELLOW))
	var mbd: Dictionary = res.get("mbti", {})
	if not mbd.is_empty():
		lv.add_child(_bar_row("MBTI %s · %s (%d%%)" % [mbd["type"], Loc.t("mbti_fit_short"), int(round(Scoring.W_MBTI * 100.0))], float(res.get("mbti_fit", 50.0)), UI.PINK))
	var card_b := UI.button(Loc.t("view_card"), 17, rc)
	card_b.pressed.connect(func():
		Game.card_back_scene = Game.SCENE_DETAIL
		Game.goto(Game.SCENE_CARD))
	lv.add_child(card_b)

	# ── right: charts + reasons ──
	var rp := UI.panel(col)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(rp)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rp.add_child(scroll)
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 10)
	scroll.add_child(rv)

	# ── answer key (collapsed tab): every question, the chosen answer and the points of each option ──
	var kbar := HBoxContainer.new()
	kbar.add_theme_constant_override("separation", 8)
	rv.add_child(kbar)
	var nq := (m.get("questions", []) as Array).size()
	var ktab := UI.button("▶  " + Loc.t("answer_key_title", [nq]), 16, UI.YELLOW)
	ktab.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ktab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kbar.add_child(ktab)
	var kfull := UI.button(Loc.t("maximize"), 15, UI.CYAN)
	kbar.add_child(kfull)
	var key := _key_text(idx)
	key.visible = false
	rv.add_child(key)
	ktab.pressed.connect(func():
		key.visible = not key.visible
		ktab.text = ("▼  " if key.visible else "▶  ") + Loc.t("answer_key_title", [nq]))
	kfull.pressed.connect(func(): _show_key_full(idx))

	var charts := HBoxContainer.new()
	charts.add_theme_constant_override("separation", 12)
	rv.add_child(charts)
	var radar := Charts.Radar.new()
	radar.title = Loc.t("radar_title")
	radar.custom_minimum_size = Vector2(380, 290)
	radar.color = col
	for c in R.ROLE_ORDER:
		radar.labels.append(R.ROLES[c]["short"])
		radar.values.append(res["total"][c])
	radar.highlight = R.ROLE_ORDER.find(code)
	charts.add_child(radar)
	var bv := VBoxContainer.new()
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.add_theme_constant_override("separation", 4)
	charts.add_child(bv)
	bv.add_child(UI.label(Loc.t("card_top_roles"), 14, UI.DIM))
	var bars := Charts.Bars.new()
	bars.label_w = 120.0
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ranked: Array = res["ranked"]
	for k in mini(5, ranked.size()):
		var c: String = ranked[k]
		bars.rows.append({"label": R.ROLES[c]["short"], "value": res["total"][c], "color": Color.html(R.ROLES[c]["color"]), "strong": c == code})
	bv.add_child(bars)
	bv.add_child(UI.spacer(6))
	bv.add_child(UI.label(Loc.t("fit_only"), 14, UI.DIM))
	var fb := Charts.Bars.new()
	fb.label_w = 120.0
	fb.row_h = 20.0
	fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var by_fit: Array = R.ROLE_ORDER.duplicate()
	var fit: Dictionary = res["fit"]
	by_fit.sort_custom(func(a, b): return fit[a] > fit[b])
	for k in mini(4, by_fit.size()):
		var c2: String = by_fit[k]
		fb.rows.append({"label": R.ROLES[c2]["short"], "value": fit[c2], "color": Color.html(R.ROLES[c2]["color"]).darkened(0.15), "strong": c2 == code})
	bv.add_child(fb)

	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_size_override("normal_font_size", 16)
	rt.add_theme_font_size_override("bold_font_size", 17)
	rt.add_theme_font_override("bold_font", UI.FONT_BOLD)
	rt.add_theme_color_override("default_color", UI.WHITE)
	rt.meta_clicked.connect(func(meta): OS.shell_open(str(meta)))
	rt.text = Explain.reasons(idx)
	rv.add_child(rt)


	# ── nav ──
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	root.add_child(nav)
	var back := UI.button("<< THE RESULT", 16, UI.GREEN)
	back.pressed.connect(func(): Game.goto(Game.SCENE_RESULT))
	nav.add_child(back)
	var team := UI.button(Loc.t("team_analytics"), 16, UI.PINK)
	team.pressed.connect(func(): Game.goto(Game.SCENE_TEAM))
	nav.add_child(team)
	var pdf := UI.button(Loc.t("export_pdf_member"), 16, UI.YELLOW)
	pdf.disabled = not Bridge.available
	pdf.pressed.connect(func():
		_status.text = Loc.t("working")
		var r: Dictionary = await Exporter.pdf(self, "member", idx)
		if is_instance_valid(_status):
			_status.text = (Loc.t("saved_to", [str(r["data"].get("path", r["data"].get("historyPath", "")))]) if r.get("ok", false) else Loc.t("failed") + " " + str(r.get("error", ""))))
	nav.add_child(pdf)
	_status = UI.label("", 13, UI.DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	nav.add_child(_status)
	var prev := UI.button("<", 16, UI.CYAN)
	prev.disabled = idx == 0
	prev.pressed.connect(func(): _go(idx - 1))
	nav.add_child(prev)
	var nxt := UI.button(">", 16, UI.CYAN)
	nxt.disabled = idx >= n - 1
	nxt.pressed.connect(func(): _go(idx + 1))
	nav.add_child(nxt)


func _key_text(idx: int) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.selection_enabled = true
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("normal_font_size", 15)
	t.add_theme_font_size_override("bold_font_size", 16)
	t.add_theme_font_override("bold_font", UI.FONT_BOLD)
	t.add_theme_color_override("default_color", UI.WHITE)
	t.text = Explain.answer_key(idx)
	return t


# Answer key over the whole window (Esc or the close button returns).
func _show_key_full(idx: int) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.02, 0.97)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 28)
	layer.add_child(m)
	var p := UI.panel(UI.YELLOW)
	m.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var title := UI.label("%s · %s" % [Loc.t("answer_key_title", [(Game.members[idx].get("questions", []) as Array).size()]), Game.members[idx]["name"]], 22, UI.YELLOW, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := UI.button("X  " + Loc.t("close"), 16, UI.PINK)
	close.pressed.connect(func(): layer.queue_free())
	top.add_child(close)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	sc.add_child(_key_text(idx))
	_key_layer = layer


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_instance_valid(_key_layer):
		_key_layer.queue_free()
		get_viewport().set_input_as_handled()


func _go(i: int) -> void:
	Game.detail_index = i
	Game.goto(Game.SCENE_DETAIL)


func _bar_row(title: String, value: float, color: Color) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var h := HBoxContainer.new()
	var t := UI.label(title, 13, UI.DIM)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	h.add_child(t)
	h.add_child(UI.label("%d" % int(round(value)), 13, color, true))
	v.add_child(h)
	v.add_child(UI.bar(value, color))
	return v
