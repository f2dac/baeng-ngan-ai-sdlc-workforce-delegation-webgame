# Scoring + team-optimal assignment of interns to NUNG APP team slots.
#  match(role) = 0.85 * Fit + 0.05 * TimeTogether + 0.05 * DecisionOrder + 0.05 * MBTI fit      (0..100 %)
#  Fit:   answers -> role weights, normalised by the max reachable in that intern's own question set
#  Time:  how well the intern's continuity (remaining days + date overlap with the team) matches the role's need
#  Order: how well volunteering first (initiative) or last (reflection) matches the role
# Assignment: each intern gets one slot (see data_roles.gd SLOTS: 1–2 BA, 2–4 Fullstack, 1 PM, 1 Architect, 1 QA,
# 1 DevSecOps, 0–2 UI/UX, 0–2 AI Pipeline, 0–1 Knowledge/Docs). Required slots are filled first, then the team's
# total match is maximised with the Hungarian algorithm — not just each person's top pick.
extends RefCounted

const R = preload("res://scripts/data_roles.gd")
const Q = preload("res://scripts/data_questions.gd")
const Mbti = preload("res://scripts/mbti.gd")

const W_FIT := 0.85
const W_TIME := 0.05
const W_ORDER := 0.05
const W_MBTI := 0.05
const REQ_BONUS := 1000.0


# Rating 0.1–10.0 and rarity (U = Uncommon, R = Rare, SR = Super Rare, SSR) from a 0–100 match.
static func rating(score: float) -> float:
	return clampf(snappedf(score / 10.0, 0.1), 0.1, 10.0)


static func rarity(score: float) -> String:
	var r := rating(score)
	if r >= 8.5:
		return "SSR"
	if r >= 7.0:
		return "SR"
	if r >= 5.5:
		return "R"
	return "U"


# Position title. A person who covers missing team members gets a combined title (max 4 duties), e.g. "Fullstack · BA · QA · DevSecOps".
static func role_title(res: Dictionary) -> String:
	var role: Dictionary = R.ROLES[res["role"]]
	var t: String = role["short"]
	var cov: Array = res.get("covers", [])
	if not cov.is_empty():
		var parts := [t]
		for c in cov:
			parts.append(R.ROLES[c]["short"])
		return " · ".join(parts)
	if int(res.get("role_count", 1)) > 1:
		return "%s #%d" % [t, int(res["role_no"])]
	return t


static func parse_w(w: String) -> Dictionary:
	var out := {}
	for tok in w.split(" ", false):
		out[tok.substr(0, 2)] = tok.substr(2).to_int()
	return out


static func fit_scores(qs: Array, answers: Array) -> Dictionary:
	var raw := {}
	var mx := {}
	for code in R.ROLE_ORDER:
		raw[code] = 0.0
		mx[code] = 0.0
	for i in qs.size():
		var opts: Array = qs[i]["o"]
		var best := {}
		for o in opts:
			var w := parse_w(o["w"])
			for code in w:
				best[code] = maxi(int(best.get(code, 0)), int(w[code]))
		for code in best:
			mx[code] += best[code]
		if i < answers.size() and int(answers[i]) >= 0:
			var chosen := parse_w(opts[int(answers[i])]["w"])
			for code in chosen:
				raw[code] += chosen[code]
	var fit := {}
	for code in R.ROLE_ORDER:
		fit[code] = clampf(100.0 * float(raw[code]) / maxf(float(mx[code]), 6.0), 0.0, 100.0)
	return fit


# Answers that pushed this member toward `code`, strongest first.
static func evidence(qs: Array, answers: Array, code: String) -> Array:
	var out := []
	for i in mini(qs.size(), answers.size()):
		var a := int(answers[i])
		if a < 0:
			continue
		var w := parse_w(qs[i]["o"][a]["w"])
		if w.has(code):
			out.append({"q": i + 1, "tag": qs[i]["tag"], "text": qs[i]["o"][a]["t"], "pts": int(w[code])})
	out.sort_custom(func(x, y): return x["pts"] > y["pts"])
	return out


static func compute(members: Array, order: Array, today_days: int) -> Array:
	var n := members.size()
	var remaining := []
	var overlap := []
	var max_rem := 1.0
	for i in n:
		var m: Dictionary = members[i]
		var rem := maxf(0.0, float(m["end"] - maxi(today_days, int(m["start"]))))
		remaining.append(rem)
		max_rem = maxf(max_rem, rem)
		var dur := maxf(1.0, float(m["end"] - m["start"]))
		var acc := 0.0
		for j in n:
			if j == i:
				continue
			var o: Dictionary = members[j]
			acc += maxf(0.0, float(mini(int(m["end"]), int(o["end"])) - maxi(int(m["start"]), int(o["start"])))) / dur
		overlap.append(1.0 if n == 1 else acc / float(n - 1))

	var per := []
	for i in n:
		var m: Dictionary = members[i]
		var pos := order.find(i)
		var fit := fit_scores(m.get("questions", []), m["answers"])
		var t_val: float = 0.5 * float(remaining[i]) / max_rem + 0.5 * float(overlap[i])
		var o_val: float = 0.5 if n == 1 else 1.0 - float(pos) / float(n - 1)
		var time_s := {}
		var order_s := {}
		var mbti_s := {}
		var total := {}
		var prof: Dictionary = Mbti.profile(m.get("questions", []), m["answers"])
		for code in R.ROLE_ORDER:
			var role: Dictionary = R.ROLES[code]
			time_s[code] = 100.0 * (1.0 - absf(t_val - float(role["continuity"])))
			order_s[code] = 100.0 * (1.0 - absf(o_val - float(role["initiative"])))
			mbti_s[code] = Mbti.role_fit(prof, code)
			total[code] = clampf(W_FIT * fit[code] + W_TIME * time_s[code] + W_ORDER * order_s[code] + W_MBTI * mbti_s[code], 0.0, 100.0)
		var times: Array = m["times"]
		var avg_t := 0.0
		for t in times:
			avg_t += float(t)
		if times.size() > 0:
			avg_t /= float(times.size())
		var ranked: Array = R.ROLE_ORDER.duplicate()
		ranked.sort_custom(func(a, b): return total[a] > total[b])
		per.append({
			"member": i, "pos": pos, "fit": fit, "time_s": time_s, "order_s": order_s,
			"total": total, "ranked": ranked, "remaining": remaining[i], "overlap": overlap[i], "t_val": t_val, "o_val": o_val,
			"avg_time": avg_t, "mbti": prof, "mbti_s": mbti_s,
		})

	# cost matrix members × slots (negated score + slot priority)
	var slots: Array = slots_for(n)
	var cost := []
	for i in n:
		var row := []
		for s in slots:
			var bonus: float = (REQ_BONUS + float(s["pri"])) if s["req"] else -float(s["pen"])
			row.append(-(slot_score(per[i], s) + bonus))
		cost.append(row)
	var picks := hungarian(cost)
	for i in n:
		per[i]["auto_slot"] = picks[i]
	apply_slots(per, members, picks)
	return per


# Teams smaller than 7 use a plan where each person covers several duties (idea → production).
static func slots_for(n: int) -> Array:
	if R.SMALL_TEAM_PLANS.has(str(n)):
		return R.SMALL_TEAM_PLANS[str(n)]
	return R.SLOTS


# Match % for a slot: main role (Fullstack: always 100% Fullstack), otherwise 60% main + 40% average of covered roles.
static func slot_score(p: Dictionary, s: Dictionary) -> float:
	var main: float = p["total"][s["role"]]
	var cov: Array = s.get("covers", [])
	# Fullstack is end-to-end by definition: its match is 100% the Fullstack score; covered duties are listed, not blended.
	if cov.is_empty() or s["role"] == "FS":
		return main
	var sum := 0.0
	for c in cov:
		sum += float(p["total"][c])
	return 0.6 * main + 0.4 * sum / float(cov.size())


# Put each member in the given slot (index into R.SLOTS) and refresh role, score, rating, rarity and #numbers.
# Used by the automatic assignment and by manual swaps on the result page.
static func apply_slots(per: Array, members: Array, picks: Array) -> void:
	var n := per.size()
	var slots: Array = slots_for(n)
	for i in n:
		var s: Dictionary = slots[int(picks[i])]
		var code: String = s["role"]
		per[i]["slot"] = int(picks[i])
		per[i]["role"] = code
		per[i]["slot_note"] = s["note"]
		per[i]["covers"] = s.get("covers", [])
		per[i]["score"] = slot_score(per[i], s)
		per[i]["evidence"] = evidence(members[i].get("questions", []), members[i]["answers"], code)
		per[i]["rating"] = rating(float(per[i]["score"]))
		per[i]["rarity"] = rarity(float(per[i]["score"]))
		per[i]["mbti_fit"] = Mbti.role_fit(per[i].get("mbti", {}), code)
		per[i]["manual"] = int(picks[i]) != int(per[i].get("auto_slot", picks[i]))
	var counts := {}
	for code in R.ROLE_ORDER:
		counts[code] = 0
	var by_slot := range(n)
	by_slot.sort_custom(func(x, y): return int(per[x]["slot"]) < int(per[y]["slot"]))
	for i in by_slot:
		counts[per[i]["role"]] += 1
		per[i]["role_no"] = counts[per[i]["role"]]
	for i in n:
		per[i]["role_count"] = counts[per[i]["role"]]


# Min-cost assignment of n rows to m >= n columns (Hungarian algorithm, O(n²m)). Returns the column for each row.
static func hungarian(a: Array) -> Array:
	var n := a.size()
	var m: int = (a[0] as Array).size() if n > 0 else 0
	var inf := 1.0e18
	var u := PackedFloat64Array()
	u.resize(n + 1)
	u.fill(0.0)
	var v := PackedFloat64Array()
	v.resize(m + 1)
	v.fill(0.0)
	var p := PackedInt32Array()
	p.resize(m + 1)
	p.fill(0)
	var way := PackedInt32Array()
	way.resize(m + 1)
	way.fill(0)
	for i in range(1, n + 1):
		p[0] = i
		var j0 := 0
		var minv := PackedFloat64Array()
		minv.resize(m + 1)
		minv.fill(inf)
		var used := []
		used.resize(m + 1)
		used.fill(false)
		while true:
			used[j0] = true
			var i0 := p[j0]
			var delta := inf
			var j1 := 0
			for j in range(1, m + 1):
				if not used[j]:
					var cur: float = float(a[i0 - 1][j - 1]) - u[i0] - v[j]
					if cur < minv[j]:
						minv[j] = cur
						way[j] = j0
					if minv[j] < delta:
						delta = minv[j]
						j1 = j
			for j in range(0, m + 1):
				if used[j]:
					u[p[j]] += delta
					v[j] -= delta
				else:
					minv[j] -= delta
			j0 = j1
			if p[j0] == 0:
				break
		while true:
			var j1 := way[j0]
			p[j0] = p[j1]
			j0 = j1
			if j0 == 0:
				break
	var res := []
	res.resize(n)
	for j in range(1, m + 1):
		if p[j] != 0:
			res[p[j] - 1] = j - 1
	return res
