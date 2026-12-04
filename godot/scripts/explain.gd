# Text that explains a result (BBCode for the detail page; plain text for PDFs), in the selected language.
extends RefCounted

const UI = preload("res://scripts/ui.gd")
const R = preload("res://scripts/data_roles.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Mbti = preload("res://scripts/mbti.gd")


static func level(x: float) -> String:
	if x >= 0.75:
		return Loc.t("level_high")
	if x >= 0.45:
		return Loc.t("level_mid")
	return Loc.t("level_low")


static func role_desc(code: String) -> String:
	var role: Dictionary = R.ROLES[code]
	return role["desc"] if Loc.code == "th" else role["desc_en"]


# Project-specific duties from the AI brief, or the role's typical examples.
static func duties(code: String) -> Dictionary:
	var b: Dictionary = Game.project.get("brief", {}).get("roles", {}).get(code, {})
	var typ: Dictionary = R.ROLES[code]["typical"]
	var out := {"focus": str(b.get("focus", "")), "tasks": b.get("tasks", []), "deliverables": b.get("deliverables", []), "prompts": b.get("prompts", []), "ai": not b.is_empty()}
	if not (out["tasks"] is Array) or (out["tasks"] as Array).is_empty():
		out["tasks"] = typ["tasks"]
		out["deliverables"] = typ["deliverables"]
		out["prompts"] = typ["prompts"]
		out["ai"] = false
	return out


# Answer key for learning: every question, all 5 options with the points each gives to each position,
# the chosen option marked, the option that fits the assigned position best, and the points collected per position.
static func answer_key(idx: int) -> String:
	var m: Dictionary = Game.members[idx]
	var res: Dictionary = Game.results[idx]
	var code: String = res["role"]
	var qs: Array = m.get("questions", [])
	var ans: Array = m.get("answers", [])
	var times: Array = m.get("times", [])
	var letters := ["A", "B", "C", "D", "E"]
	var role_hex := Color.html(R.ROLES[code]["color"]).to_html(false)
	var s := "[color=#7fbf9a]%s[/color]\n\n" % Loc.t("answer_key_hint", [R.ROLES[code]["short"]])
	var got := {}
	var mx := {}
	for i in qs.size():
		var q: Dictionary = qs[i]
		var chosen := int(ans[i]) if i < ans.size() else -1
		var persp := Loc.t("persp_biz") if q.get("pv", "") == "BIZ" else Loc.t("persp_dev")
		var t := ("  ·  " + Loc.t("answer_time", ["%.1f" % float(times[i])])) if i < times.size() else ""
		s += "[b][color=#ffd166]Q%02d · L%d · %s · #%s[/color][/b][color=#7fbf9a]%s[/color]\n" % [i + 1, int(q.get("lv", 1)), persp, UI.bb_escape(str(q.get("tag", ""))), t]
		s += "[b]%s[/b]\n" % UI.bb_escape(str(q.get("q", "")))
		var opts: Array = q.get("o", [])
		var best := -1
		var best_pts := 0
		var per_role_best := {}
		for j in opts.size():
			var w: Dictionary = Scoring.parse_w(str(opts[j].get("w", "")))
			for c in w:
				per_role_best[c] = maxi(int(per_role_best.get(c, 0)), int(w[c]))
			if int(w.get(code, 0)) > best_pts:
				best_pts = int(w.get(code, 0))
				best = j
			var pts := []
			for c in w:
				var tag := "%s+%d" % [R.ROLES[c]["short"] if R.ROLES.has(c) else c, int(w[c])]
				pts.append(("[color=#%s][b]%s[/b][/color]" % [role_hex, tag]) if c == code else tag)
			var mb := " ".join(Mbti.option_tags(opts[j], j).map(func(x): return {"A": "-A", "X": "-T"}.get(x, x)))
			var line := "%s) %s  [color=#7fbf9a](%s%s)[/color]" % [letters[j], UI.bb_escape(str(opts[j].get("t", ""))), ", ".join(pts), (" · MBTI " + mb) if mb != "" else ""]
			if j == chosen:
				s += "[bgcolor=#1d3a2a][b][color=#39ff88]▶ %s[/color][/b][/bgcolor]\n" % line
				for c in w:
					got[c] = int(got.get(c, 0)) + int(w[c])
			else:
				s += "    %s\n" % line
		for c in per_role_best:
			mx[c] = int(mx.get(c, 0)) + int(per_role_best[c])
		if best >= 0 and best != chosen:
			s += "[color=#4dd0e1]%s[/color]\n" % Loc.t("best_for_role", [R.ROLES[code]["short"], letters[best]])
		s += "\n"
	# totals per position from the answers alone
	s += "[b][color=#ff3ea5]%s[/color][/b]\n" % Loc.t("points_total")
	var order: Array = R.ROLE_ORDER.duplicate()
	order.sort_custom(func(a, b): return int(got.get(a, 0)) > int(got.get(b, 0)))
	for c in order:
		var line2 := "%s: %d / %d" % [R.ROLES[c]["short"], int(got.get(c, 0)), int(mx.get(c, 0))]
		s += (" • [b][color=#%s]%s[/color][/b]\n" % [role_hex, line2]) if c == code else (" • %s\n" % line2)
	return s


# "E 62% / I 38% · S 40% / N 60% · …" (plain text, used by the detail page and the PDFs)
static func mbti_axes_text(mb: Dictionary) -> String:
	var parts := []
	for k in Mbti.AXES.size():
		var share := float(mb["axes"][Mbti.AXIS_KEYS[k]])
		var a: String = Mbti.AXES[k][0]
		var b: String = "T" if Mbti.AXES[k][1] == "X" else Mbti.AXES[k][1]
		parts.append("%s %d%% / %s %d%%" % [a, int(round(share * 100.0)), b, 100 - int(round(share * 100.0))])
	return " · ".join(parts)


static func pos_text(pos: int, n: int) -> String:
	if pos == 0:
		return Loc.t("pos_first")
	if pos == n - 1 and n > 1:
		return Loc.t("pos_last")
	return Loc.t("pos_nth", [pos + 1, n])


static func reasons(idx: int) -> String:
	var m: Dictionary = Game.members[idx]
	var res: Dictionary = Game.results[idx]
	var code: String = res["role"]
	var role: Dictionary = R.ROLES[code]
	var n := Game.members.size()
	var hex := Color.html(role["color"]).to_html(false)
	var who := UI.bb_escape(m["name"])
	var s := ""
	s += "[font_size=24][b][color=#%s]%s[/color][/b][/font_size]\n" % [hex, Loc.t("why_title", [who, UI.bb_escape(role["en"]), int(round(float(res["score"])))])]
	s += "[color=#7fbf9a]%s · SDLC: %s · %s[/color]\n" % [role["short"], role["phase"], UI.bb_escape(res["slot_note"])]
	var cov: Array = res.get("covers", [])
	if not cov.is_empty():
		s += "[color=#ff3ea5]%s: %s[/color]
" % [Loc.t("also_covers"), ", ".join(cov.map(func(c): return R.ROLES[c]["short"]))]
	s += "[color=#ffd166]%s %.1f / 10 · %s %s[/color]\n\n" % [Loc.t("rating"), float(res.get("rating", 0.1)), Loc.t("rarity"), res.get("rarity", "U")]
	var d := duties(code)
	s += "%s\n\n" % (d["focus"] if d["focus"] != "" else role_desc(code))

	# 1) answers
	s += "[b][color=#39ff88]1) %s: %d/100 (%d%%)[/color][/b]\n" % [Loc.t("factor_fit"), int(round(float(res["fit"][code]))), int(round(Scoring.W_FIT * 100.0))]
	var ev: Array = res["evidence"]
	if ev.is_empty():
		s += Loc.t("no_evidence") + "\n"
	else:
		s += Loc.t("evidence_intro") + "\n"
		for k in mini(4, ev.size()):
			var e: Dictionary = ev[k]
			s += " • Q%d [color=#ffd166]#%s[/color] — “%s” [color=#39ff88](+%d)[/color]\n" % [e["q"], UI.bb_escape(str(e["tag"])), UI.bb_escape(str(e["text"])), e["pts"]]
	s += "\n"

	# 2) time together
	var t_val: float = res["t_val"]
	s += "[b][color=#4dd0e1]2) %s: %d/100 (%d%%)[/color][/b]\n" % [Loc.t("factor_time"), int(round(float(res["time_s"][code]))), int(round(Scoring.W_TIME * 100.0))]
	s += Loc.t("time_detail", [Game.date_str(m["start"]), Game.date_str(m["end"]), int(res["remaining"]), Game.today, int(round(float(res["overlap"]) * 100.0))]) + "\n"
	s += Loc.t("time_level", [level(t_val), "%.2f" % t_val, level(role["continuity"]), "%.2f" % role["continuity"]])
	s += " [url=%s][lb]R8][/url]\n\n" % R.REFS["R8"]["url"]

	# 3) decision order
	var pos: int = res["pos"]
	s += "[b][color=#ffd166]3) %s: %d/100 (%d%%)[/color][/b]\n" % [Loc.t("factor_order"), int(round(float(res["order_s"][code]))), int(round(Scoring.W_ORDER * 100.0))]
	s += Loc.t("order_detail", [pos_text(pos, n), level(role["initiative"])]) + "\n"
	s += "[color=#7fbf9a]%s[/color]\n" % Loc.t("order_heuristic")
	s += Loc.t("avg_time", ["%.1f" % float(res["avg_time"])]) + "\n\n"

	# MBTI (woven into the same answers; its fit with the position is part of the Match %)
	var mb: Dictionary = res.get("mbti", {})
	if not mb.is_empty():
		s += "[b][color=#ff3ea5]MBTI %s · %s: %d/100 (%d%%)[/color][/b]\n" % [mb["type"], Loc.t("mbti_fit_short"), int(round(float(res.get("mbti_fit", 50.0)))), int(round(Scoring.W_MBTI * 100.0))]
		s += mbti_axes_text(mb) + "\n"
		s += Loc.t("mbti_role_types", [UI.bb_escape(role["short"]), ", ".join(Mbti.best_types(code))]) + "\n"
		s += "[color=#7fbf9a]%s[/color]\n\n" % Loc.t("mbti_note" if mb.get("source", "") == "answers" else "mbti_note_estimated")

	# 4) alternatives
	var ranked: Array = res["ranked"]
	s += "[b][color=#ff3ea5]4) %s[/color][/b]\n" % Loc.t("next_best")
	var shown := 0
	for c in ranked:
		if c == code:
			continue
		s += " • %s — %d%%\n" % [UI.bb_escape(R.ROLES[c]["en"]), int(round(float(res["total"][c])))]
		shown += 1
		if shown >= 3:
			break
	if ranked[0] != code:
		var holders := []
		for j in n:
			if Game.results[j]["role"] == ranked[0]:
				holders.append(UI.bb_escape(Game.members[j]["name"]))
		s += "[color=#ffd166]%s[/color]\n" % Loc.t("team_optimal_note", [R.ROLES[ranked[0]]["short"], ", ".join(holders) if not holders.is_empty() else "—"])
	s += "\n"

	# 5) work in this project
	s += "[b][color=#39ff88]5) %s[/color][/b]%s\n" % [Loc.t("your_work", [UI.bb_escape(Game.project_name())]), "" if d["ai"] else " [color=#7fbf9a](" + Loc.t("typical_examples") + ")[/color]"]
	for t in d["tasks"]:
		s += " • %s\n" % UI.bb_escape(str(t))
	s += "[b]%s:[/b] %s\n" % [Loc.t("deliverables"), UI.bb_escape(", ".join((d["deliverables"] as Array).map(func(x): return str(x))))]
	if not (d["prompts"] as Array).is_empty():
		s += "[b]%s:[/b]\n" % Loc.t("agent_prompts")
		for p in d["prompts"]:
			s += " • [color=#4dd0e1]“%s”[/color]\n" % UI.bb_escape(str(p))
	s += "\n"

	# 6) research basis
	s += "[b][color=#4dd0e1]6) %s[/color][/b]\n" % Loc.t("research")
	for rid in role["refs"]:
		var ref: Dictionary = R.REFS[rid]
		s += " • [url=%s][lb]%s] %s[/url] — %s (%s)\n" % [ref["url"], rid, UI.bb_escape(ref["title"]), UI.bb_escape(ref["who"]), ref["year"]]
	return s
