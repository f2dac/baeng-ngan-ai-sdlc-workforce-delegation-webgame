# TEAM ANALYTICS: charts for the whole team — composition vs. NUNG APP targets, match heatmap,
# how each % match is built, and the internship timeline.
extends Control

const UI = preload("res://scripts/ui.gd")
const R = preload("res://scripts/data_roles.gd")
const Charts = preload("res://scripts/charts.gd")
const Scoring = preload("res://scripts/scoring.gd")


func _ready() -> void:
	UI.decorate(self)
	if Game.results.is_empty():
		Game.goto(Game.SCENE_SETUP)
		return
	var n := Game.members.size()
	var root := UI.page(self)
	root.add_child(UI.header(Game.scene_no_team(), "TEAM ANALYTICS", Loc.t("team_sub", [Game.project_name(), n])))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	scroll.add_child(v)

	# ── row 1: composition + key numbers ──
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 14)
	v.add_child(r1)
	var comp_p := _section(Loc.t("composition_title"), UI.GREEN)
	comp_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comp_p.size_flags_stretch_ratio = 1.6
	r1.add_child(comp_p)
	var comp := Charts.Composition.new()
	var have := {}
	var mins := {}
	var maxs := {}
	for code in R.ROLE_ORDER:
		have[code] = 0
		mins[code] = 0
		maxs[code] = 0
	for s in Scoring.slots_for(Game.members.size()):
		maxs[s["role"]] += 1
		if s["req"]:
			mins[s["role"]] += 1
		for c in s.get("covers", []):
			if int(maxs[c]) == 0:
				maxs[c] = 1
				mins[c] = 1
	for res in Game.results:
		have[res["role"]] += 1
	for res in Game.results:
		for c in res.get("covers", []):
			if int(have[c]) == 0:
				have[c] = 1
	for code in R.ROLE_ORDER:
		comp.rows.append({"label": R.ROLES[code]["short"], "color": Color.html(R.ROLES[code]["color"]), "min": mins[code], "max": maxs[code], "have": have[code]})
	comp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	comp_p.get_meta("box").add_child(comp)
	var legend := UI.label(Loc.t("composition_legend"), 12, UI.DIM, false, true)
	comp_p.get_meta("box").add_child(legend)

	var stat_p := _section(Loc.t("key_numbers"), UI.CYAN)
	stat_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(stat_p)
	var sb: VBoxContainer = stat_p.get_meta("box")
	var avg := 0.0
	var best_i := 0
	var low_i := 0
	for i in n:
		var sc: float = Game.results[i]["score"]
		avg += sc
		if sc > float(Game.results[best_i]["score"]):
			best_i = i
		if sc < float(Game.results[low_i]["score"]):
			low_i = i
	avg /= float(n)
	sb.add_child(_big("%d%%" % int(round(avg)), Loc.t("avg_match"), UI.GREEN))
	var req_total := 0
	var req_have := 0
	for code in R.ROLE_ORDER:
		req_total += int(mins[code])
		req_have += mini(int(have[code]), int(mins[code]))
	var dut := 0
	for code in R.ROLE_ORDER:
		if int(mins[code]) > 0 and int(have[code]) > 0:
			dut += 1
	var dut_total := 0
	for code in R.ROLE_ORDER:
		if int(mins[code]) > 0:
			dut_total += 1
	sb.add_child(_big("%d%%" % int(round(100.0 * dut / maxf(1.0, dut_total))), Loc.t("task_coverage"), UI.GREEN if dut >= dut_total else UI.PINK))
	sb.add_child(_big("%d / %d" % [req_have, req_total], Loc.t("required_filled"), UI.GREEN if req_have >= req_total else UI.PINK))
	var all_s := -1000000000
	var all_e := 1000000000
	for m in Game.members:
		all_s = maxi(all_s, int(m["start"]))
		all_e = mini(all_e, int(m["end"]))
	sb.add_child(_big(Loc.t("n_days", [maxi(0, all_e - all_s)]), Loc.t("overlap_window"), UI.CYAN))
	sb.add_child(UI.label(Loc.t("best_low", [
		Game.members[best_i]["name"], int(round(float(Game.results[best_i]["score"]))),
		Game.members[low_i]["name"], int(round(float(Game.results[low_i]["score"])))]), 13, UI.DIM, false, true))
	if req_have < req_total:
		sb.add_child(UI.label(Loc.t("team_too_small", [req_total]), 13, UI.PINK, false, true))

	# ── row 2: heatmap ──
	var hm_p := _section(Loc.t("heatmap_title"), UI.YELLOW)
	v.add_child(hm_p)
	var hm := Charts.Heatmap.new()
	hm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for code in R.ROLE_ORDER:
		hm.col_labels.append(R.ROLES[code]["short"])
		hm.col_colors.append(Color.html(R.ROLES[code]["color"]))
	for i in n:
		var res: Dictionary = Game.results[i]
		hm.row_labels.append(Game.members[i]["name"])
		var row := []
		for code in R.ROLE_ORDER:
			row.append(res["total"][code])
		hm.values.append(row)
		hm.marked.append(R.ROLE_ORDER.find(res["role"]))
	hm_p.get_meta("box").add_child(hm)

	# ── row 3: how each match % is built + timeline ──
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 14)
	v.add_child(r3)
	var st_p := _section(Loc.t("breakdown_title"), UI.PINK)
	st_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r3.add_child(st_p)
	var st := Charts.Stacked.new()
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st.label_w = 120.0
	st.legend = [[Loc.t("factor_fit") + " ×%.2f" % Scoring.W_FIT, UI.GREEN], [Loc.t("factor_time") + " ×%.2f" % Scoring.W_TIME, UI.CYAN], [Loc.t("factor_order") + " ×%.2f" % Scoring.W_ORDER, UI.YELLOW], ["MBTI ×%.2f" % Scoring.W_MBTI, UI.PINK]]
	for i in n:
		var res: Dictionary = Game.results[i]
		var code: String = res["role"]
		st.rows.append({"label": Game.members[i]["name"], "total": res["score"], "segs": [
			[Scoring.W_FIT * float(res["fit"][code]), UI.GREEN],
			[Scoring.W_TIME * float(res["time_s"][code]), UI.CYAN],
			[Scoring.W_ORDER * float(res["order_s"][code]), UI.YELLOW],
			[Scoring.W_MBTI * float(res.get("mbti_s", {}).get(code, 0.0)), UI.PINK]]})
	st_p.get_meta("box").add_child(st)

	var tl_p := _section(Loc.t("timeline_title"), UI.CYAN)
	tl_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r3.add_child(tl_p)
	var tl := Charts.Timeline.new()
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.today = Game.parse_date(Game.today)
	tl.date_fn = func(d: int) -> String: return Game.date_str(d)
	for i in n:
		var m: Dictionary = Game.members[i]
		tl.rows.append({"label": m["name"], "start": m["start"], "end": m["end"], "color": Color.html(R.ROLES[Game.results[i]["role"]]["color"])})
	tl_p.get_meta("box").add_child(tl)

	# ── nav ──
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	root.add_child(nav)
	var back := UI.button("<< THE RESULT", 18, UI.GREEN)
	back.pressed.connect(func(): Game.goto(Game.SCENE_RESULT))
	nav.add_child(back)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(sp)
	var first := UI.button(Loc.t("per_person") + " >", 18, UI.CYAN)
	first.pressed.connect(func():
		Game.detail_index = 0
		Game.goto(Game.SCENE_DETAIL))
	nav.add_child(first)
	var ref_b := UI.button(Loc.t("references") + " >", 18, UI.CYAN)
	ref_b.pressed.connect(func(): Game.goto(Game.SCENE_REFERENCE))
	nav.add_child(ref_b)


func _section(title: String, color: Color) -> PanelContainer:
	var p := UI.panel(color)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	box.add_child(UI.label(title, 17, color, true))
	p.set_meta("box", box)
	return p


func _big(value: String, caption: String, color: Color) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", -4)
	b.add_child(UI.label(value, 30, color, true))
	b.add_child(UI.label(caption, 13, UI.DIM))
	return b
