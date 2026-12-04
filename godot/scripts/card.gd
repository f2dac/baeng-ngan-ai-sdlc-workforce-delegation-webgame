# TCG result card (front or back), 400 × 560, drawn with Controls so it can live in a SubViewport
# (3D viewer texture, PNG export). Rating 0.1–10.0, rarity U (Uncommon) / R / SR / SSR.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const R = preload("res://scripts/data_roles.gd")
const Chars = preload("res://scripts/characters.gd")
const Charts = preload("res://scripts/charts.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Mbti = preload("res://scripts/mbti.gd")

const W := 400
const H := 560
const RARITY_COLOR := {"U": Color("39d98a"), "R": Color("4d9dff"), "SR": Color("ffc83d"), "SSR": Color("ff3ea5")}
const RARITY_NAME := {"U": "UNCOMMON", "R": "RARE", "SR": "SUPER RARE", "SSR": "SSR"}

var idx := 0
var back := false
var _t := 0.0
var _foil: Control


func setup(member_index: int, is_back: bool) -> void:
	idx = member_index
	back = is_back


func _ready() -> void:
	size = Vector2(W, H)
	custom_minimum_size = Vector2(W, H)
	var m: Dictionary = Game.members[idx]
	var res: Dictionary = Game.results[idx]
	var role: Dictionary = R.ROLES[res["role"]]
	var col := Color.html(role["color"])
	var rar: String = res.get("rarity", Game.rarity(float(res["score"])))
	var rc: Color = RARITY_COLOR[rar]
	# frame
	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := UI.style(Color(0.03, 0.05, 0.06), rc, 10, 22, 0)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)
	var inner := Panel.new()
	inner.position = Vector2(18, 18)
	inner.size = Vector2(W - 36, H - 36)
	inner.add_theme_stylebox_override("panel", UI.style(Color(0.02, 0.07, 0.05), col.darkened(0.2), 2, 12, 0))
	add_child(inner)
	var v := VBoxContainer.new()
	v.position = Vector2(30, 28)
	v.size = Vector2(W - 60, H - 56)
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	if back:
		_back(v, m, res, role, col, rc, rar)
	else:
		_front(v, m, res, role, col, rc, rar)
	_foil = Control.new()
	_foil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foil.clip_contents = true
	_foil.size = Vector2(W, H)
	_foil.draw.connect(_draw_foil)
	add_child(_foil)


func _process(delta: float) -> void:
	_t += delta
	if _foil:
		_foil.queue_redraw()


func _draw_foil() -> void:
	# animated foil sweep for SR / SSR
	var rar: String = Game.results[idx].get("rarity", "U")
	if rar == "SR" or rar == "SSR":
		var x := fmod(_t * 160.0, W * 2.0) - W * 0.5
		var col := Color(1, 1, 1, 0.10 if rar == "SR" else 0.16)
		_foil.draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 70, 0), Vector2(x - 110, H), Vector2(x - 180, H)]), col)


func _front(v: VBoxContainer, m: Dictionary, res: Dictionary, role: Dictionary, col: Color, rc: Color, rar: String) -> void:
	var top := HBoxContainer.new()
	v.add_child(top)
	var rb := PanelContainer.new()
	rb.add_theme_stylebox_override("panel", UI.style(rc, rc, 0, 8, 4))
	var rl := UI.label(RARITY_NAME[rar], 15, Color(0.02, 0.02, 0.04), true)
	rb.add_child(rl)
	top.add_child(rb)
	var mb: Dictionary = res.get("mbti", {})
	if not mb.is_empty():
		var mp := PanelContainer.new()
		mp.add_theme_stylebox_override("panel", UI.style(Color(0, 0, 0, 0.5), col, 2, 8, 4))
		mp.add_child(UI.label(str(mb["type"]), 15, col, true))
		top.add_child(mp)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var rating := UI.label("%.1f" % float(res.get("rating", Game.rating(res["score"]))), 34, rc, true)
	top.add_child(rating)
	top.add_child(UI.label("/10", 14, UI.DIM))
	var art := PanelContainer.new()
	art.add_theme_stylebox_override("panel", UI.style(Color(col.r, col.g, col.b, 0.12), col, 2, 10, 0))
	art.custom_minimum_size = Vector2(0, 230)
	v.add_child(art)
	var av := Avatar.new()
	av.setup_member(m, col, true)
	art.add_child(av)
	var nm := UI.label(m["name"], 26, UI.WHITE, true)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	v.add_child(nm)
	var cn := ""
	if int(m.get("char", -1)) >= 0:
		cn = Chars.CHARS[int(m["char"])]["name"]
	var sub := UI.label("%s · %s" % [cn, Scoring.role_title(res)], 15, col, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.clip_text = true
	v.add_child(sub)
	var rt := UI.label(role["en"], 12, UI.DIM)
	rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rt.clip_text = true
	v.add_child(rt)
	var code: String = res["role"]
	for st in [["FIT", res["fit"][code], col], ["TIME", res["time_s"][code], UI.CYAN], ["ORDER", res["order_s"][code], UI.YELLOW], ["MBTI", res.get("mbti_s", {}).get(code, 50.0), UI.PINK]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var l := UI.label(st[0], 12, UI.DIM, true)
		l.custom_minimum_size = Vector2(52, 0)
		h.add_child(l)
		var b := UI.bar(float(st[1]), st[2])
		b.custom_minimum_size = Vector2(0, 10)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		h.add_child(UI.label("%d" % int(round(float(st[1]))), 12, st[2], true))
		v.add_child(h)
	var foot := UI.label("MATCH %d%%  ·  %s  ·  %s" % [int(round(float(res["score"]))), Game.project_name(), Game.today], 11, UI.DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.clip_text = true
	v.add_child(foot)


func _back(v: VBoxContainer, m: Dictionary, res: Dictionary, role: Dictionary, col: Color, rc: Color, rar: String) -> void:
	var code: String = res["role"]
	var t := UI.label(Scoring.role_title(res), 22, col, true)
	t.clip_text = true
	v.add_child(t)
	var focus := str(Game.project.get("brief", {}).get("roles", {}).get(code, {}).get("focus", ""))
	if focus == "":
		focus = role["desc"] if Loc.code == "th" else role["desc_en"]
	var fl := UI.label(focus, 12, UI.WHITE, false, true)
	fl.custom_minimum_size = Vector2(0, 70)
	fl.max_lines_visible = 5
	v.add_child(fl)
	v.add_child(UI.label(Loc.t("card_top_roles"), 13, UI.YELLOW, true))
	var bars := Charts.Bars.new()
	bars.label_w = 110.0
	bars.row_h = 20.0
	var ranked: Array = res["ranked"]
	for k in mini(5, ranked.size()):
		var c: String = ranked[k]
		bars.rows.append({"label": R.ROLES[c]["short"], "value": res["total"][c], "color": Color.html(R.ROLES[c]["color"]), "strong": c == code})
	bars.custom_minimum_size = Vector2(W - 60, 104)
	v.add_child(bars)
	var mbb: Dictionary = res.get("mbti", {})
	if not mbb.is_empty():
		var ml := UI.label("MBTI %s  ·  %s %d%%  ·  %s" % [mbb["type"], Loc.t("mbti_fit_short"), int(round(float(res.get("mbti_fit", 50.0)))), "/".join(Mbti.best_types(code).slice(0, 3))], 12, UI.CYAN, true)
		ml.clip_text = true
		v.add_child(ml)
	v.add_child(UI.label(Loc.t("card_why"), 13, UI.YELLOW, true))
	var ev: Array = res.get("evidence", [])
	for k in mini(3, ev.size()):
		var e: Dictionary = ev[k]
		var el := UI.label("• " + str(e["text"]), 11, UI.WHITE, false, true)
		el.max_lines_visible = 2
		v.add_child(el)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var foot := UI.label("แบ่งงาน · %s · %.1f · %s" % [rar, float(res.get("rating", 0.1)), m["name"]], 11, rc, true)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)
