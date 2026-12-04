# One scene per volunteer: (1) pick who volunteers next, (2) that person chooses a character (cosmetic only),
# (3) 15 questions × 5 choices written for this project, (4) answers stored. Then hand over to the next volunteer.
# Answers are stored silently; nothing is revealed until the whole team has finished.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const Q = preload("res://scripts/data_questions.gd")
const Chars = preload("res://scripts/characters.gd")

const LETTERS := ["A", "B", "C", "D", "E"]

var _slot := 0
var _member := -1
var _title := ""
var _qi := 0
var _q_start_ms := 0
var _busy := false
var _in_quiz := false

var _body: HBoxContainer
var _left: PanelContainer
var _right: PanelContainer
var _progress: ProgressBar
var _meta: Label
var _question: Label
var _opts_box: VBoxContainer


func _ready() -> void:
	UI.decorate(self)
	_slot = Game.answer_order.size()
	if Game.members.is_empty():
		Game.goto(Game.SCENE_SETUP)
		return
	_title = Q.SETS[_slot % Q.SETS.size()]["title"]
	var root := UI.page(self)
	root.add_child(UI.header(3 + _slot, _title, Loc.t("volunteer_of", [_slot + 1, Game.members.size()]) + " · " + Game.project_name()))
	_body = HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 22)
	root.add_child(_body)
	_show_pick()


# Header back button: one step back inside the current volunteer (previous question → character → pick),
# and only from the pick screen back to the Controller (asks first when answers would be lost).
func on_back() -> bool:
	if _busy:
		return true
	if _in_quiz:
		if _qi > 0:
			_qi -= 1
			Game.members[_member]["answers"].pop_back()
			Game.members[_member]["times"].pop_back()
			_show_question()
		else:
			_in_quiz = false
			Game.answer_order.erase(_member)
			Game.members[_member]["char"] = -1
			_show_char(_member)
		return true
	if _member >= 0 and not Game.answer_order.has(_member):
		_member = -1
		_show_pick()
		return true
	if _member >= 0:
		# "stored" screen: reopen this volunteer's last question
		var mi := _member
		var ans: Array = Game.members[mi]["answers"].duplicate()
		var times: Array = Game.members[mi]["times"].duplicate()
		Game.answer_order.erase(mi)
		_start(mi, int(Game.members[mi]["char"]))
		Game.members[mi]["answers"] = ans.slice(0, maxi(0, ans.size() - 1))
		Game.members[mi]["times"] = times.slice(0, maxi(0, times.size() - 1))
		_qi = Game.members[mi]["answers"].size()
		_show_question()
		return true
	if Game.answer_order.is_empty():
		if Game.retest_pending:
			Game.cancel_retest()
			return true
		return false
	var dlg := ConfirmationDialog.new()
	dlg.dialog_text = Loc.t("leave_quiz_confirm", [Game.answer_order.size()])
	dlg.confirmed.connect(func(): Game.leave_to_setup())
	add_child(dlg)
	dlg.popup_centered()
	return true


func _qs() -> Array:
	return Game.members[_member]["questions"] if _member >= 0 else []


func _clear_body() -> void:
	for c in _body.get_children():
		c.queue_free()


func _controller_column(text: String, accent: Color) -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(360, 0)
	_body.add_child(left)
	var bub := UI.bubble("", 17)
	left.add_child(bub)
	UI.typewrite(bub.get_meta("label"), text)
	var mp := UI.manga_panel()
	mp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(mp)
	var av := Avatar.new()
	av.setup(1337, true, accent, true)
	av.custom_minimum_size = Vector2(320, 260)
	mp.add_child(av)


# ── step 1: who volunteers? ──
func _show_pick() -> void:
	_clear_body()
	var remaining := []
	for i in Game.members.size():
		if not Game.answer_order.has(i):
			remaining.append(i)
	var ask := Loc.t("ask_first") if _slot == 0 else (Loc.t("ask_last") if remaining.size() == 1 else Loc.t("ask_next", [_slot + 1]))
	_controller_column(ask, UI.PINK)

	var right := UI.panel(UI.PINK)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(right)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	right.add_child(v)
	v.add_child(UI.label("> STEP 1 · SELECT VOLUNTEER · " + Loc.t("select_volunteer"), 22, UI.PINK, true))
	v.add_child(UI.label(Loc.t("order_note", [remaining.size()]), 16, UI.DIM, false, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3 if remaining.size() > 6 else 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var small := remaining.size() > 6
	for mi in remaining:
		var m: Dictionary = Game.members[mi]
		var b := UI.button("", 18, UI.GREEN)
		b.custom_minimum_size = Vector2(0, 70 if small else 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.add_theme_constant_override("separation", 8)
		b.add_child(hb)
		var a := Avatar.new()
		a.setup_member(m, UI.GREEN)
		a.custom_minimum_size = Vector2(64, 64) if small else Vector2(80, 80)
		a.animate = false
		hb.add_child(a)
		var tv := VBoxContainer.new()
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nl := UI.label(m["name"], 18 if small else 20, UI.WHITE, true)
		nl.clip_text = true
		tv.add_child(nl)
		tv.add_child(UI.label("%s → %s" % [Game.date_str(m["start"]), Game.date_str(m["end"])], 12 if small else 14, UI.DIM))
		for c in tv.get_children():
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tv)
		b.pressed.connect(func(): _show_char(mi))
		grid.add_child(b)


# ── step 2: choose a character (cosmetic only) ──
func _show_char(mi: int) -> void:
	_member = mi
	UI.flash(self, Color(1, 0.24, 0.65, 0.35))
	_clear_body()
	var m: Dictionary = Game.members[mi]
	_controller_column(Loc.t("char_bubble", [m["name"]]), UI.CYAN)

	var right := UI.panel(UI.CYAN)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(right)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	right.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := UI.label("> STEP 2 · CHOOSE CHARACTER · " + Loc.t("choose_char", [m["name"]]), 22, UI.CYAN, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	top.add_child(t)
	var back := UI.button("< " + Loc.t("change_person"), 15, UI.PINK)
	back.pressed.connect(func():
		_member = -1
		_show_pick())
	top.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	var taken := Game.chars_taken()
	for ci in Chars.CHARS.size():
		var c: Dictionary = Chars.CHARS[ci]
		var used := taken.has(ci)
		var b := UI.button("", 14, UI.CYAN)
		b.custom_minimum_size = Vector2(0, 158)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = used
		b.tooltip_text = "%s — %s" % [c["name"], c["vibe"]]
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.add_theme_constant_override("separation", 0)
		b.add_child(vb)
		var a := Avatar.new()
		a.setup_char(ci, UI.CYAN)
		a.animate = false
		a.custom_minimum_size = Vector2(100, 100)
		a.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if used:
			a.modulate = Color(1, 1, 1, 0.25)
		vb.add_child(a)
		var nl := UI.label(c["name"] if not used else "%s · %s" % [c["name"], Loc.t("taken")], 14, UI.WHITE if not used else UI.DIM, true)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nl)
		var vl := UI.label(c["vibe"] if Loc.code == "th" else "", 11, UI.DIM)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vl.clip_text = true
		vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(vl)
		b.pressed.connect(func(): _start(mi, ci))
		grid.add_child(b)


# ── step 3: questions ──
func _start(mi: int, ci: int) -> void:
	_member = mi
	Game.members[mi]["char"] = ci
	Game.answer_order.append(mi)
	Game.members[mi]["answers"] = []
	Game.members[mi]["times"] = []
	_qi = 0
	_in_quiz = true
	UI.flash(self, Color(0.3, 0.85, 1.0, 0.35))
	_clear_body()
	var m: Dictionary = Game.members[mi]
	var c: Dictionary = Chars.CHARS[ci]

	_left = UI.manga_panel()
	_left.custom_minimum_size = Vector2(340, 0)
	_body.add_child(_left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	_left.add_child(lv)
	lv.add_child(UI.label("VOLUNTEER #%d · %s" % [_slot + 1, _title], 16, UI.PINK, true))
	var av := Avatar.new()
	av.setup_char(ci, UI.GREEN, true)
	av.custom_minimum_size = Vector2(300, 280)
	av.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(av)
	var nm := UI.label("%s  [%s]" % [m["name"], c["name"]], 24, UI.WHITE, true)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(nm)
	_progress = UI.bar(0, UI.GREEN)
	lv.add_child(_progress)

	_right = UI.panel(UI.GREEN)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	_right.add_child(rv)
	_meta = UI.label("", 15, UI.CYAN)
	rv.add_child(_meta)
	_question = UI.label("", 23, UI.WHITE, true, true)
	_question.custom_minimum_size = Vector2(0, 90)
	rv.add_child(_question)
	var osc := ScrollContainer.new()
	osc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	osc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(osc)
	_opts_box = VBoxContainer.new()
	_opts_box.add_theme_constant_override("separation", 8)
	_opts_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	osc.add_child(_opts_box)
	rv.add_child(UI.label(Loc.t("shortcuts"), 13, UI.DIM))
	_show_question()


func _show_question() -> void:
	var q: Dictionary = _qs()[_qi]
	var persp := Loc.t("persp_biz") if q["pv"] == "BIZ" else Loc.t("persp_dev")
	_meta.text = "Q%02d/%d  ·  LEVEL %d/5  ·  %s  ·  #%s" % [_qi + 1, _qs().size(), int(q["lv"]), persp, q["tag"]]
	_meta.add_theme_color_override("font_color", UI.YELLOW if q["pv"] == "BIZ" else UI.CYAN)
	UI.typewrite(_question, q["q"], 70.0)
	_progress.value = 100.0 * _qi / maxf(1.0, _qs().size())
	for c in _opts_box.get_children():
		c.queue_free()
	var opts: Array = q["o"]
	for i in opts.size():
		var b := UI.button("%s)  %s" % [LETTERS[i], opts[i]["t"]], 17, UI.GREEN)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(0, 50)
		b.pressed.connect(func(): _answer(i))
		_opts_box.add_child(b)
		b.modulate.a = 0.0
		var tw := b.create_tween()
		tw.tween_interval(0.08 * i)
		tw.tween_property(b, "modulate:a", 1.0, 0.18)
	_q_start_ms = Time.get_ticks_msec()
	_busy = false


func _answer(i: int) -> void:
	if _busy or not _in_quiz:
		return
	_busy = true
	var secs := (Time.get_ticks_msec() - _q_start_ms) / 1000.0
	Game.members[_member]["answers"].append(i)
	Game.members[_member]["times"].append(secs)
	UI.flash(self)
	_qi += 1
	if _qi >= _qs().size():
		_show_stored()
	else:
		_show_question()


# Testing: Ctrl+Shift+D answers for everyone still waiting (random) and opens the results.
func _input(event: InputEvent) -> void:
	var ke := event as InputEventKey
	if ke == null or not ke.pressed or ke.echo or ke.keycode != KEY_D or not ke.ctrl_pressed or not ke.shift_pressed:
		return
	get_viewport().set_input_as_handled()
	var taken := Game.chars_taken()
	var free := range(18).filter(func(c): return not taken.has(c))
	for i in Game.members.size():
		if Game.answer_order.has(i):
			continue
		var m: Dictionary = Game.members[i]
		m["char"] = free.pop_front() if not free.is_empty() else 0
		m["answers"] = []
		m["times"] = []
		for q in m["questions"]:
			m["answers"].append(randi_range(0, 4))
			m["times"].append(randf_range(2.0, 12.0))
		Game.answer_order.append(i)
	Game.goto(Game.SCENE_RESULT)


func _unhandled_input(event: InputEvent) -> void:
	if not _in_quiz or _busy or _opts_box == null:
		return
	var ke := event as InputEventKey
	if ke != null and ke.pressed and not ke.echo:
		var k: int = ke.keycode
		var idx := -1
		if k >= KEY_1 and k <= KEY_5:
			idx = k - KEY_1
		elif k >= KEY_A and k <= KEY_E:
			idx = k - KEY_A
		if idx >= 0:
			_answer(idx)


# ── step 4: encrypted & stored ──
func _show_stored() -> void:
	_in_quiz = false
	_progress.value = 100.0
	for c in _right.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_right.add_child(v)
	var done := Game.answer_order.size() >= Game.members.size()
	v.add_child(UI.label("[ DATA ENCRYPTED & STORED ]", 32, UI.GREEN, true))
	var hash_l := UI.label("", 16, UI.DIM)
	v.add_child(hash_l)
	var h := ""
	for i in 6:
		h += "%08x " % (randi() & 0x7fffffff)
	UI.typewrite(hash_l, "sha256:: " + h, 60.0)
	v.add_child(UI.label(Loc.t("stored_note", [_qs().size()]), 20, UI.WHITE, false, true))
	v.add_child(UI.label(Loc.t("answered_count", [Game.answer_order.size(), Game.members.size()]), 18, UI.YELLOW))
	var b: Button
	if done:
		b = UI.button(">> PROCESS RESULTS · " + Loc.t("process_results"), 22, UI.PINK)
		b.pressed.connect(func(): Game.goto(Game.SCENE_RESULT))
	else:
		b = UI.button(">> NEXT VOLUNTEER · " + Loc.t("next_volunteer"), 22, UI.GREEN)
		b.pressed.connect(func(): Game.goto(Game.SCENE_QUIZ))
	b.custom_minimum_size = Vector2(0, 56)
	v.add_child(b)
