# THE RESULT: process the whole team, then reveal the table: position, Match %, rating 0.1–10 and rarity.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const R = preload("res://scripts/data_roles.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Chars = preload("res://scripts/characters.gd")
const Card = preload("res://scripts/card.gd")
const Exporter = preload("res://scripts/exporter.gd")
const ActivityFeed = preload("res://scripts/activity_feed.gd")

var _root: VBoxContainer
var _status: Label
var _editing := false
var _sel := -1
var _built: Array = []


func _ready() -> void:
	UI.decorate(self)
	if Game.members.is_empty():
		Game.goto(Game.SCENE_SETUP)
		return
	_root = UI.page(self)
	_root.add_child(UI.header(Game.scene_no_result(), "THE RESULT", Loc.t("result_sub", [Game.project_name()])))
	if Game.results.is_empty():
		var retest := Game.retest_pending
		Game.finish_retest()
		Game.compute_results()
		_processing()
		if retest and Game.session_id != "":
			_save_history()   # same history entry, new revision
		else:
			Exporter.ensure_history()
	else:
		_table()


func _processing() -> void:
	var p := UI.panel(UI.PINK)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(UI.label("> PROCESSING TEAM MATRIX ...", 26, UI.PINK, true))
	var pb := UI.bar(0, UI.PINK)
	v.add_child(pb)
	# Each processing step is a row in the activity feed; open a row (▶) to see the real numbers behind it.
	var feed = ActivityFeed.new()
	feed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(feed)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	v.add_child(nav)
	var hint := UI.label("", 14, UI.DIM, false, true)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(hint)
	var go := UI.button(">> " + Loc.t("see_results"), 18, UI.GREEN)
	go.visible = false
	nav.add_child(go)
	var finished := [false]
	var show_table := func():
		if finished[0]:
			return
		finished[0] = true
		p.queue_free()
		UI.flash(self, Color(1, 1, 1, 0.6))
		_table()
	go.pressed.connect(show_table)
	var steps := _processing_steps()
	var tw := create_tween()
	for i in steps.size():
		var st: Dictionary = steps[i]
		st["id"] = "s%d" % i
		tw.tween_callback(func(): feed.upsert({"id": st["id"], "title": st["title"], "status": "run", "lines": [], "t0": Time.get_unix_time_from_system() * 1000.0}))
		tw.tween_property(pb, "value", 100.0 * (i + 1) / steps.size(), 0.35)
		tw.tween_callback(func(): feed.upsert({"id": st["id"], "title": st["title"], "status": "ok", "lines": st["lines"], "ms": 350}))
	tw.tween_callback(func():
		go.visible = true
		hint.text = Loc.t("processing_hint"))
	# continue on its own unless the person opened a row to read the details
	tw.tween_interval(3.5)
	tw.tween_callback(func():
		if not feed.touched():
			show_table.call())


func _processing_steps() -> Array:
	var n := Game.members.size()
	var nq := 0
	for m in Game.members:
		nq += (m.get("questions", []) as Array).size()
	var res: Array = Game.results
	var nm := func(i: int) -> String: return str(Game.members[i].get("name", "#%d" % (i + 1)))
	var s1 := []
	var s2 := []
	var s4 := []
	var s6 := []
	for i in n:
		var m: Dictionary = Game.members[i]
		var r: Dictionary = res[i]
		s1.append("%s: %d/%d %s · %.1f s/q" % [nm.call(i), (m["answers"] as Array).size(), (m.get("questions", []) as Array).size(), Loc.t("answers_word"), float(r.get("avg_time", 0.0))])
		s2.append("%s: %s → %s · %d %s · overlap %d%%" % [nm.call(i), Game.date_str(int(m["start"])), Game.date_str(int(m["end"])), int(r.get("remaining", 0)), Loc.t("days_left_word"), int(round(100.0 * float(r.get("overlap", 0.0))))])
		var top := []
		for code in (r["ranked"] as Array).slice(0, 3):
			top.append("%s %d%%" % [R.ROLES[code]["en"], int(round(float(r["total"][code])))])
		s4.append("%s: %s" % [nm.call(i), " · ".join(top)])
		s6.append("%s → %s · %d%% · %.1f/10 · %s" % [nm.call(i), Scoring.role_title(r), int(round(float(r["score"]))), float(r["rating"]), r["rarity"]])
	var s3 := []
	for k in Game.answer_order.size():
		s3.append("%d. %s" % [k + 1, nm.call(int(Game.answer_order[k]))])
	var s5 := []
	for s in Scoring.slots_for(n):
		var cov: Array = s.get("covers", [])
		s5.append("%s%s%s" % [R.ROLES[s["role"]]["en"], (" + " + ", ".join(cov.map(func(c): return R.ROLES[c]["en"]))) if not cov.is_empty() else "", "  (required)" if s["req"] else ""])
	return [
		{"title": "[1/6] decrypt answers ×%d volunteers (%d questions)" % [n, nq], "lines": s1},
		{"title": "[2/6] time-together matrix (date overlap + remaining days)", "lines": s2},
		{"title": "[3/6] decision order: first = initiative, last = reflection", "lines": s3},
		{"title": "[4/6] role-fit vectors × %d Full-SDLC + AI-agent roles" % R.ROLE_ORDER.size(), "lines": s4},
		{"title": "[5/6] team slots for %d people" % n, "lines": s5},
		{"title": "[6/6] team-optimal assignment (Hungarian) · rating & rarity", "lines": s6},
	]


# Revision dropdown (Rev.1, Rev.2 … one per retest) + Retest button.
func _revision_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.add_child(UI.label(Loc.t("revision"), 16, UI.CYAN, true))
	var dd := OptionButton.new()
	dd.custom_minimum_size = Vector2(300, 38)
	dd.add_theme_font_size_override("font_size", 16)
	Game.sync_rev()
	for i in Game.revisions.size():
		var r: Dictionary = Game.revisions[i]
		var avg := _rev_avg(r) if i != Game.rev else _cur_avg()
		dd.add_item("Rev.%d · %s · %s %d%%" % [int(r.get("rev", i + 1)), str(r.get("created", "")).replace("T", " ").left(16), Loc.t("avg_short"), int(round(avg))], i)
	if Game.revisions.is_empty():
		dd.add_item("Rev.1", 0)
	dd.select(clampi(Game.rev, 0, maxi(0, dd.item_count - 1)))
	dd.disabled = _editing or Game.revisions.size() < 2
	dd.item_selected.connect(func(i):
		if i == Game.rev:
			return
		Game.load_rev(i)
		_sel = -1
		_table()
		_save_history())
	bar.add_child(dd)
	var hint := UI.label(Loc.t("revision_hint", [Game.revisions.size()]), 13, UI.DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(hint)
	var rt := UI.button(Loc.t("retest"), 16, UI.YELLOW)
	rt.disabled = _editing
	rt.pressed.connect(_ask_retest)
	bar.add_child(rt)
	return bar


func _cur_avg() -> float:
	var s := 0.0
	for r in Game.results:
		s += float(r["score"])
	return s / maxf(1.0, float(Game.results.size()))


# Average match of a stored revision (recomputed without touching the current results).
func _rev_avg(r: Dictionary) -> float:
	var ms := []
	var src: Array = r.get("members", [])
	for k in mini(src.size(), Game.members.size()):
		var m: Dictionary = Game.members[k].duplicate()
		m["questions"] = src[k].get("questions", [])
		m["answers"] = src[k].get("answers", [])
		m["times"] = src[k].get("times", [])
		ms.append(m)
	if ms.size() != Game.members.size():
		return 0.0
	var order := []
	for x in r.get("answer_order", []):
		order.append(int(x))
	var res := Scoring.compute(ms, order, Game.parse_date(Game.today))
	var ov = r.get("slot_overrides", {})
	if ov is Dictionary and not ov.is_empty():
		var picks := []
		for i in res.size():
			picks.append(int(ov.get(i, ov.get(str(i), res[i]["slot"]))))
		var uniq := {}
		for p in picks:
			uniq[p] = true
		if uniq.size() == picks.size():
			Scoring.apply_slots(res, ms, picks)
	var s := 0.0
	for x in res:
		s += float(x["score"])
	return s / maxf(1.0, float(res.size()))


func _ask_retest() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = Loc.t("retest")
	dlg.dialog_text = Loc.t("retest_text", [Game.revisions.size() + 1])
	dlg.ok_button_text = Loc.t("retest_new")
	dlg.cancel_button_text = Loc.t("cancel")
	dlg.add_button(Loc.t("retest_same"), true, "same")
	dlg.confirmed.connect(func(): _retest(true))
	dlg.custom_action.connect(func(a):
		if a == "same":
			dlg.hide()
			_retest(false))
	add_child(dlg)
	dlg.popup_centered(Vector2i(620, 220))


func _retest(new_questions: bool) -> void:
	await _save_history()   # the current result is kept as its revision first
	Game.start_retest(new_questions)
	Bridge.log_event("info", "retest", "start", {"new_questions": new_questions, "rev": Game.revisions.size() + 1})
	Game.goto(Game.SCENE_GENERATE if new_questions else Game.SCENE_QUIZ)


func _save_history() -> void:
	if not Bridge.available or not Config.g("saveHistory", true):
		return
	var r: Dictionary = await Bridge.call_api("history.save", Game.to_session())
	if r.get("ok", false):
		Game.session_id = str(r["data"]["id"])


func _cell(text: String, w: float, color: Color, size: int = 17, bold: bool = false) -> Label:
	var l := UI.label(text, size, color, bold)
	l.custom_minimum_size = Vector2(w, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	if w == 0.0:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _table() -> void:
	for c in _built:
		if is_instance_valid(c):
			c.queue_free()
	_built.clear()
	var p := UI.panel(UI.PINK if _editing else UI.GREEN)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(p)
	_built.append(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(_revision_bar())
	v.add_child(UI.label(Loc.t("swap_hint") if _editing else Loc.t("result_hint"), 14, UI.PINK if _editing else UI.DIM, false, true))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	for c in [["#", 28.0], ["", 52.0], [Loc.t("col_name"), 150.0], [Loc.t("pdf_position"), 0.0], ["Match %", 170.0], [Loc.t("rating"), 70.0], [Loc.t("rarity"), 64.0], [Loc.t("col_order"), 80.0]]:
		head.add_child(_cell(c[0], c[1], UI.CYAN, 14, true))
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 5)
	scroll.add_child(rows)
	var n := Game.members.size()
	var row_h := 58 if n <= 8 else 48
	for i in n:
		var res: Dictionary = Game.results[i]
		var m: Dictionary = Game.members[i]
		var role: Dictionary = R.ROLES[res["role"]]
		var col := Color.html(role["color"])
		var b := UI.button("", 16, col)
		b.custom_minimum_size = Vector2(0, row_h)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = res["slot_note"]
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 10)
		b.add_child(hb)
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 8
		hb.offset_right = -8
		hb.add_child(_cell(str(i + 1), 28, UI.DIM, 16, true))
		var av := Avatar.new()
		av.setup_member(m, col)
		av.custom_minimum_size = Vector2(52, row_h - 6)
		hb.add_child(av)
		var nv := VBoxContainer.new()
		nv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nv.alignment = BoxContainer.ALIGNMENT_CENTER
		nv.custom_minimum_size = Vector2(150, 0)
		nv.add_child(_cell(m["name"], 150, UI.WHITE, 17, true))
		nv.add_child(_cell(Chars.CHARS[int(m["char"])]["name"] if int(m.get("char", -1)) >= 0 else "", 150, UI.DIM, 11))
		hb.add_child(nv)
		var rv := VBoxContainer.new()
		rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rv.alignment = BoxContainer.ALIGNMENT_CENTER
		rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rv.add_child(_cell(Scoring.role_title(res) + " · " + role["en"], 0, col, 16, true))
		var mbt := str(res.get("mbti", {}).get("type", ""))
		rv.add_child(_cell(res["slot_note"] + ("  ·  MBTI " + mbt if mbt != "" else ""), 0, UI.DIM, 11))
		hb.add_child(rv)
		var mv := HBoxContainer.new()
		mv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mv.custom_minimum_size = Vector2(170, 0)
		mv.add_theme_constant_override("separation", 6)
		var pct := int(round(float(res["score"])))
		var mb := UI.bar(float(pct), col)
		mb.custom_minimum_size = Vector2(100, 12)
		mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mv.add_child(mb)
		mv.add_child(_cell("%d%%" % pct, 56, UI.GREEN, 18, true))
		hb.add_child(mv)
		var rar: String = res["rarity"]
		hb.add_child(_cell("%.1f" % float(res["rating"]), 70, Card.RARITY_COLOR[rar], 19, true))
		hb.add_child(_cell(rar, 64, Card.RARITY_COLOR[rar], 17, true))
		hb.add_child(_cell(_pos(int(res["pos"]), n), 80, UI.YELLOW, 14))
		if res.get("manual", false):
			b.tooltip_text += "
" + Loc.t("edited_manually")
			rv.get_child(1).text = "* " + Loc.t("edited_manually") + " · " + res["slot_note"]
		if _editing and _sel == i:
			b.add_theme_stylebox_override("normal", UI.style(Color(1, 0.24, 0.65, 0.3), UI.PINK, 3, 4))
		b.pressed.connect(func():
			if _editing:
				_pick(i)
			else:
				Game.detail_index = i
				Game.goto(Game.SCENE_DETAIL))
		rows.add_child(b)

	_status = UI.label("", 13, UI.DIM)
	_root.add_child(_status)
	_built.append(_status)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_root.add_child(bar)
	_built.append(bar)
	var ed := UI.button(Loc.t("swap_done") if _editing else Loc.t("swap_edit"), 16, UI.PINK if not _editing else UI.GREEN)
	ed.pressed.connect(func():
		_editing = not _editing
		_sel = -1
		_table())
	bar.add_child(ed)
	if _editing:
		var rs := UI.button(Loc.t("swap_reset"), 16, UI.YELLOW)
		rs.disabled = Game.slot_overrides.is_empty()
		rs.pressed.connect(func():
			Game.slot_overrides = {}
			Game.compute_results()
			_save_edits())
		bar.add_child(rs)
		return
	var team_b := UI.button(Loc.t("team_analytics"), 16, UI.PINK)
	team_b.pressed.connect(func(): Game.goto(Game.SCENE_TEAM))
	bar.add_child(team_b)
	var pdf_b := UI.button(Loc.t("export_pdf_team"), 16, UI.YELLOW)
	pdf_b.disabled = not Bridge.available
	pdf_b.pressed.connect(func():
		_status.text = Loc.t("working")
		var r: Dictionary = await Exporter.pdf(self, "team")
		_status.text = (Loc.t("saved_to", [str(r["data"].get("path", r["data"].get("historyPath", "")))]) if r.get("ok", false) else Loc.t("failed") + " " + str(r.get("error", ""))))
	bar.add_child(pdf_b)
	var ref_b := UI.button(Loc.t("references"), 16, UI.CYAN)
	ref_b.pressed.connect(func(): Game.goto(Game.SCENE_REFERENCE))
	bar.add_child(ref_b)
	var copy_b := UI.button(Loc.t("copy_text"), 16, UI.CYAN)
	copy_b.pressed.connect(func():
		DisplayServer.clipboard_set(_summary())
		copy_b.text = Loc.t("copied"))
	bar.add_child(copy_b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	var his_b := UI.button(Loc.t("menu_history"), 16, UI.YELLOW)
	his_b.pressed.connect(func(): Game.goto(Game.SCENE_HISTORY))
	bar.add_child(his_b)
	var cr_b := UI.button(Loc.t("credits"), 16, UI.PINK)
	cr_b.pressed.connect(func(): Game.goto(Game.SCENE_CREDITS))
	bar.add_child(cr_b)
	var new_b := UI.button(Loc.t("new_game"), 16, UI.GREEN)
	new_b.pressed.connect(func():
		Game.reset()
		Game.goto(Game.SCENE_SETUP))
	bar.add_child(new_b)


func _pos(pos: int, n: int) -> String:
	if pos == 0:
		return Loc.t("first")
	if pos == n - 1 and n > 1:
		return Loc.t("last")
	return "#%d" % (pos + 1)


func _summary() -> String:
	var out := "แบ่งงาน — %s (%s)\n" % [Game.project_name(), Game.today]
	for i in Game.members.size():
		var res: Dictionary = Game.results[i]
		var role: Dictionary = R.ROLES[res["role"]]
		out += "%d. %s — %s (%s) · %d%% · %.1f/10 · %s\n" % [i + 1, Game.members[i]["name"], Scoring.role_title(res), role["en"], int(round(float(res["score"]))), float(res["rating"]), res["rarity"]]
	return out


# ── manual position edits: click one person, then another, to swap their positions ──
func _pick(i: int) -> void:
	if _sel < 0:
		_sel = i
		_table()
		return
	if _sel == i:
		_sel = -1
		_table()
		return
	var picks := []
	for r in Game.results:
		picks.append(int(r["slot"]))
	var t: int = picks[_sel]
	picks[_sel] = picks[i]
	picks[i] = t
	Scoring.apply_slots(Game.results, Game.members, picks)
	Game.slot_overrides = {}
	for k in Game.results.size():
		if Game.results[k].get("manual", false):
			Game.slot_overrides[k] = int(Game.results[k]["slot"])
	_sel = -1
	_save_edits()


func _save_edits() -> void:
	_table()
	if Bridge.available and Config.g("saveHistory", true):
		var r: Dictionary = await Bridge.call_api("history.save", Game.to_session())
		if r.get("ok", false):
			Game.session_id = str(r["data"]["id"])
			if is_instance_valid(_status):
				_status.text = Loc.t("swap_saved")
