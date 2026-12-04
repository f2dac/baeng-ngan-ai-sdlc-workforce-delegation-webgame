# ANALYSIS: the selected LLM reads the project context, writes a project brief and the team's questions
# (15 per person, unique, balanced). Falls back to the built-in bank when asked to, or when the model fails.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const Qs = preload("res://scripts/questions.gd")

var _bar: ProgressBar
var _log: Label
var _stage: Label
var _buttons: HBoxContainer
var _lines: Array = []
var _eta: Label
var _t0 := 0
var _q_t0 := 0
var _q_done0 := 0
var _rate := 0.0     # seconds per question (smoothed)
var _done := 0
var _total := 0
var _last_ms := 0
var _feed
var _log_scroll: ScrollContainer
const ActivityFeed = preload("res://scripts/activity_feed.gd")


func _ready() -> void:
	UI.decorate(self)
	if Game.members.is_empty():
		Game.goto(Game.SCENE_SETUP)
		return
	var root := UI.page(self)
	root.add_child(UI.header(2, "THE ANALYSIS", Loc.t("analysis_sub")))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 18)
	root.add_child(hb)
	var mp := UI.manga_panel()
	mp.custom_minimum_size = Vector2(320, 0)
	hb.add_child(mp)
	var av := Avatar.new()
	av.setup(1337, true, UI.CYAN, true)
	mp.add_child(av)
	var p := UI.panel(UI.CYAN)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UI.label("> %s" % Game.project_name(), 24, UI.CYAN, true))
	_stage = UI.label("", 18, UI.WHITE, true, true)
	v.add_child(_stage)
	_bar = UI.bar(0, UI.CYAN)
	v.add_child(_bar)
	_eta = UI.label("", 15, UI.YELLOW)
	v.add_child(_eta)
	_t0 = Time.get_ticks_msec()
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 96)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_log = UI.label("", 15, UI.GREEN, false, true)
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_log)
	_log_scroll = sc
	# collapsible feed of what the AI is doing (plan, research, analysis, each question batch)
	_feed = ActivityFeed.new()
	_feed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_feed)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 12)
	v.add_child(_buttons)
	Bridge.progress.connect(_on_progress)
	if Game.project.get("source", "") == "offline":
		_offline(Loc.t("using_offline"))
	else:
		_run()


# Header back button: stop the running analysis before returning to the Controller.
func on_back() -> bool:
	if _bar != null and _bar.value < 100.0:
		Bridge.call_api("pipeline.cancel")
	if Game.retest_pending:
		Game.cancel_retest()
		return true
	return false


func _exit_tree() -> void:
	if Bridge.progress.is_connected(_on_progress):
		Bridge.progress.disconnect(_on_progress)


func _say(t: String) -> void:
	_lines.append(t)
	if _lines.size() > 40:
		_lines.pop_front()
	_log.text = "\n".join(_lines)
	if _log_scroll:
		_scroll_log.call_deferred()


func _scroll_log() -> void:
	await get_tree().process_frame
	if is_instance_valid(_log_scroll):
		_log_scroll.scroll_vertical = int(_log_scroll.get_v_scroll_bar().max_value)


func _set_buttons(list: Array) -> void:
	for c in _buttons.get_children():
		c.queue_free()
	for b in list:
		_buttons.add_child(b)


func _run() -> void:
	var n := Game.members.size()
	var total := n * Qs.per()
	_stage.text = Loc.t("stage_reading")
	var files: Array = Game.project.get("files", [])
	var docs := 0
	for f in files:
		if str(f.get("error", "")) == "":
			docs += 1
	_say("[1/3] %s · %s: %d" % [Loc.t("project_details"), Loc.t("sec_contexts"), docs])
	_say("[2/3] %s · %s / %s" % [Loc.t("stage_analyse"), _provider(), Game.project["ai"].get("model", "")])
	_say("[3/3] " + Loc.t("stage_questions_plan", [total, n, Qs.per()]))
	var cancel := UI.button(Loc.t("cancel"), 18, UI.PINK)
	cancel.pressed.connect(func():
		Bridge.call_api("pipeline.cancel")
		Game.leave_to_setup())
	_set_buttons([cancel])
	var send_files := []
	for f in files:
		if str(f.get("error", "")) == "":
			send_files.append({"name": f.get("name", ""), "text": f.get("text", ""), "image": f.get("image", null)})
	var req := {
		"ai": Game.project["ai"], "lang": {"code": Loc.code, "name": Loc.info()["en"]},
		"project": {"name": Game.project.get("name", ""), "details": Game.project.get("details", "")},
		"files": send_files, "need": Qs.need(n), "maybeWord": Loc.t("maybe_word"),
	}
	if Game.retest_pending:
		# retest: keep the project brief and do not repeat questions from earlier revisions
		req["brief"] = Game.project.get("brief", {})
		var prev := []
		for r in Game.revisions:
			for m in r.get("members", []):
				for q in m.get("questions", []):
					prev.append(str(q.get("q", "")))
		req["avoid"] = prev
	var r: Dictionary = await Bridge.call_api("pipeline.run", req)
	if not is_inside_tree():
		return
	if not r.get("ok", false):
		_fail(str(r.get("error", "")))
		return
	var data: Dictionary = r["data"]
	Game.project["brief"] = data.get("brief", {})
	var pool: Array = data.get("questions", [])
	for q in pool:
		q["src"] = "ai"
	var short := int(data.get("shortfall", 0))
	_say(Loc.t("questions_ready", [pool.size()]))
	var extra := []
	if short > 0:
		_say(Loc.t("shortfall_note", [short]))
		extra = Qs.offline_pool()
	_finish(pool, extra)


func _provider() -> String:
	return str(Game.project["ai"].get("provider", ""))


func _on_progress(p: Dictionary) -> void:
	var stage := str(p.get("stage", ""))
	if stage == "activity":
		if p.get("activity") is Dictionary:
			_feed.upsert(p["activity"])
		return
	var done := float(p.get("done", 0))
	var total := maxf(1.0, float(p.get("total", 1)))
	if stage == "research":
		if done < total:
			_stage.text = Loc.t("stage_research")
		_bar.value = maxf(_bar.value, 2.0 + 3.0 * done / total)
	elif stage == "analyse":
		_stage.text = Loc.t("stage_analyse")
		_bar.value = maxf(_bar.value, 5.0 + 15.0 * done / total)
	elif stage == "questions":
		_stage.text = Loc.t("stage_questions", [int(done), int(total)])
		_track(int(done), int(total))
		_bar.value = 20.0 + 80.0 * done / total
	if str(p.get("message", "")) != "":
		_say("  · " + str(p["message"]))


func _fail(err: String) -> void:
	_stage.text = Loc.t("analysis_failed")
	_stage.add_theme_color_override("font_color", UI.PINK)
	_say("ERROR: " + err)
	var retry := UI.button(Loc.t("retry"), 18, UI.GREEN)
	retry.pressed.connect(func(): Game.goto(Game.SCENE_GENERATE))
	var off := UI.button(Loc.t("use_offline"), 18, UI.YELLOW)
	off.pressed.connect(func():
		Game.project["source"] = "offline"
		_offline(Loc.t("using_offline")))
	var back := UI.button(Loc.t("back"), 18, UI.PINK)
	back.pressed.connect(func(): Game.leave_to_setup())
	_set_buttons([retry, off, back])


func _offline(msg: String) -> void:
	_stage.text = msg
	_say(msg)
	_feed.upsert({"id": "bank", "title": Loc.t("using_offline"), "status": "ok", "ms": 0,
		"lines": ["%d × %d" % [Game.members.size(), Qs.per()], "source: built-in Thai question bank (150 questions)"]})
	_finish(Qs.offline_pool(), [])


func _finish(pool: Array, extra: Array) -> void:
	var n := Game.members.size()
	var dealt: Dictionary = Qs.deal(pool, n, extra)
	for i in n:
		Game.members[i]["questions"] = dealt["sets"][i]
		Game.members[i]["answers"] = []
		Game.members[i]["times"] = []
	if int(dealt["reused"]) > 0:
		_say(Loc.t("reused_note", [dealt["reused"]]))
	var dl := []
	for i in n:
		var qs: Array = dealt["sets"][i]
		var biz := qs.filter(func(q): return q["pv"] == "BIZ").size()
		dl.append("%s: %d (BIZ %d · DEV %d)" % [str(Game.members[i].get("name", "#%d" % (i + 1))), qs.size(), biz, qs.size() - biz])
	if int(dealt["reused"]) > 0:
		dl.append(Loc.t("reused_note", [dealt["reused"]]))
	_feed.upsert({"id": "deal", "title": Loc.t("activity_deal", [Qs.per(), n]), "status": "ok", "ms": 0, "lines": dl})
	_bar.value = 100.0
	if _eta:
		_eta.text = Loc.t("eta_elapsed", [_fmt((Time.get_ticks_msec() - _t0) / 1000.0)])
	_stage.text = Loc.t("ready_to_play", [Qs.per()])
	_stage.remove_theme_color_override("font_color")
	var go := UI.button(">> " + Loc.t("go_quiz"), 20, UI.GREEN)
	go.custom_minimum_size = Vector2(0, 50)
	go.pressed.connect(func(): Game.goto(Game.SCENE_QUIZ))
	var brief: Dictionary = Game.project.get("brief", {})
	if not brief.is_empty():
		_say("")
		_say("== " + str(brief.get("title", Game.project_name())) + " ==")
		_say(str(brief.get("summary", "")))
		for k in [["requirements", "requirements"], ["designs", "designs"], ["tech_stack", "stack"]]:
			var arr = brief.get(k[0], [])
			if arr is Array and not arr.is_empty():
				_say(Loc.t(k[1]) + ": " + ", ".join(arr.slice(0, 6).map(func(x): return str(x))))
	_set_buttons([go])


# Real-time ETA: smoothed seconds-per-question from the questions that arrived so far.
func _track(done: int, total: int) -> void:
	var now := Time.get_ticks_msec()
	if _q_t0 == 0:
		_q_t0 = now
		_q_done0 = done
		_last_ms = now
	elif done > _done:
		var per := (now - _last_ms) / 1000.0 / float(done - _done)
		_rate = per if _rate == 0.0 else _rate * 0.6 + per * 0.4
		_last_ms = now
	_done = done
	_total = total


func _process(_d: float) -> void:
	if _eta == null or _t0 == 0 or _bar.value >= 100.0:
		return
	var el := (Time.get_ticks_msec() - _t0) / 1000.0
	var s := Loc.t("eta_elapsed", [_fmt(el)])
	if _rate > 0.0 and _total > 0:
		var since := (Time.get_ticks_msec() - _last_ms) / 1000.0
		var left := maxf(0.0, (_total - _done) * _rate - since)
		s += "  ·  " + Loc.t("eta_left", [_fmt(left)]) + "  ·  " + Loc.t("eta_speed", ["%.1f" % (60.0 / _rate)])
	elif _total > 0:
		s += "  ·  " + Loc.t("eta_measuring")
	_eta.text = s


func _fmt(sec: float) -> String:
	var t := int(sec)
	return "%d:%02d" % [t / 60, t % 60]
