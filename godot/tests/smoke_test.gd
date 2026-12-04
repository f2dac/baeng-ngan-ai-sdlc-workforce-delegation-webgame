# Headless logic test: godot --headless --path godot -s tests/smoke_test.gd
# Checks question dealing (15 unique per person, same mix for everyone), the team slot rules,
# Hungarian optimality, rating/rarity, translations, and opens every scene once.
extends SceneTree

const R = preload("res://scripts/data_roles.gd")
const Qs = preload("res://scripts/questions.gd")
const Scoring = preload("res://scripts/scoring.gd")

var fails := 0
var _scenes := []
var _frames := 0
var _phase := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FAIL: ", msg)


func make_team(n: int, rng: RandomNumberGenerator) -> Array:
	var members := []
	var today := 20000
	var dealt: Dictionary = Qs.deal(Qs.offline_pool(), n)
	for i in n:
		var st := today + rng.randi_range(-40, 10)
		var ans := []
		for q in Qs.per():
			ans.append(rng.randi_range(0, 4))
		members.append({"name": "M%d" % i, "start": st, "end": st + rng.randi_range(30, 150), "seed": i, "char": i, "questions": dealt["sets"][i], "answers": ans, "times": [1.0, 2.0]})
	return members


func logic() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# dealing
	for n in [1, 5, 10, 15]:
		var d: Dictionary = Qs.deal(Qs.offline_pool(), n)
		var seen := {}
		for i in n:
			var qs: Array = d["sets"][i]
			check(qs.size() == Qs.per(), "per() questions each (n=%d got %d)" % [n, qs.size()])
			var biz := 0
			var lv := {}
			for q in qs:
				if q["pv"] == "BIZ":
					biz += 1
				lv[int(q["lv"])] = int(lv.get(int(q["lv"]), 0)) + 1
				seen[q["q"]] = int(seen.get(q["q"], 0)) + 1
			check(biz == int(ceil(Qs.per() / 2.0)), "business questions (n=%d got %d)" % [n, biz])
			if n <= 10:
				for l in range(1, 6):
					check(int(lv.get(l, 0)) == 3, "3 questions at level %d (n=%d)" % [l, n])
		if n <= 5:
			for k in seen:
				check(seen[k] == 1, "question unique across team (n=%d)" % n)
		print("deal n=%d reused=%d" % [n, d["reused"]])
	# slots
	for n in [1, 3, 6, 7, 8, 10, 12, 15]:
		for trial in 10:
			var members := make_team(n, rng)
			var order := range(n)
			order.shuffle()
			var res := Scoring.compute(members, order, 20000)
			var have := {}
			var used := {}
			for code in R.ROLE_ORDER:
				have[code] = 0
			for r in res:
				have[r["role"]] += 1
				check(not used.has(r["slot"]), "slot used twice n=%d" % n)
				used[r["slot"]] = true
				check(float(r["rating"]) >= 0.1 and float(r["rating"]) <= 10.0, "rating range")
				check(r["rarity"] in ["U", "R", "SR", "SSR"], "rarity value")
			if n < 7:
				var cov := {}
				for r in res:
					cov[r["role"]] = true
					for c in r["covers"]:
						cov[c] = true
				for need in (["FS", "BA", "QA", "DS"] if n == 1 else ["FS", "QA", "DS", "AR", "UX"]):
					check(cov.has(need), "small team n=%d covers %s" % [n, need])
			if n < 7:
				continue
			var maxs := {}
			var mins := {}
			for code in R.ROLE_ORDER:
				maxs[code] = 0
				mins[code] = 0
			for s in R.SLOTS:
				maxs[s["role"]] += 1
				if s["req"]:
					mins[s["role"]] += 1
			for code in R.ROLE_ORDER:
				check(have[code] <= maxs[code], "max %s n=%d" % [code, n])
				if n >= 7:
					check(have[code] >= mins[code], "min %s n=%d" % [code, n])
	for t in 200:
		var rows := rng.randi_range(1, 5)
		var cols := rng.randi_range(rows, 6)
		var a := []
		for i in rows:
			var row := []
			for j in cols:
				row.append(rng.randf_range(-50, 50))
			a.append(row)
		var pick := Scoring.hungarian(a)
		var got := 0.0
		for i in rows:
			got += a[i][pick[i]]
		check(absf(got - _brute(a, 0, [])) < 1e-6, "hungarian optimal")
	# MBTI: tagged options give the expected type; untagged (bank) questions still give a valid type
	var Mbti = load("res://scripts/mbti.gd")
	var tq := []
	for k in 8:
		tq.append({"o": [{"t": "a", "w": "PM3", "mb": "I N"}, {"t": "b", "w": "BA3", "mb": "T J A"}, {"t": "c", "w": "QA3", "mb": "E"}, {"t": "d", "w": "UX3", "mb": "F P"}, {"t": "e", "w": "KM2", "mb": "X"}]})
	var prof: Dictionary = Mbti.profile(tq, [0, 1, 0, 1, 0, 1, 0, 1])
	check(prof["type"] == "INTJ-A", "mbti tagged type (got %s)" % prof["type"])
	check(prof["source"] == "answers", "mbti source")
	var re := RegEx.create_from_string("^[EI][SN][TF][JP]-[AT]$")
	for r in Scoring.compute(make_team(6, rng), range(6), 20000):
		check(re.search(str(r["mbti"]["type"])) != null, "mbti type format " + str(r["mbti"]["type"]))
		check(float(r["mbti_fit"]) >= 0.0 and float(r["mbti_fit"]) <= 100.0, "mbti fit range")
	check(is_equal_approx(Scoring.W_FIT + Scoring.W_TIME + Scoring.W_ORDER + Scoring.W_MBTI, 1.0), "weights sum to 100%")
	check(Scoring.rarity(90.0) == "SSR" and Scoring.rarity(72.0) == "SR" and Scoring.rarity(56.0) == "R" and Scoring.rarity(20.0) == "U", "rarity tiers")
	check(is_equal_approx(Scoring.rating(0.0), 0.1) and is_equal_approx(Scoring.rating(100.0), 10.0), "rating clamp")
	# translations: every language file has every English key
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://i18n/en.json"))
	var loc = root.get_node("Loc")
	for l in loc.LANGS:
		var f := FileAccess.get_file_as_string("res://i18n/%s.json" % l["code"])
		var d = JSON.parse_string(f)
		check(d is Dictionary, "i18n file %s" % l["code"])
		if d is Dictionary:
			var miss := 0
			for k in en:
				if not d.has(k):
					miss += 1
			check(miss == 0, "i18n %s missing %d keys" % [l["code"], miss])
		check(loc.flag(l["code"]) != null, "flag %s" % l["code"])
	print("logic tests done, fails = ", fails)


func _process(_d: float) -> bool:
	_frames += 1
	if _phase == 0 and _frames == 3:
		_phase = 1
		logic()
		var rng := RandomNumberGenerator.new()
		var game = root.get_node("Game")
		var members := make_team(15, rng)
		game.members = members
		game.today = "2024-10-04"
		game.project = {"name": "Test", "details": "x", "files": [], "brief": {}, "source": "offline"}
		game.answer_order = range(15)
		game.results = Scoring.compute(members, game.answer_order, game.parse_date(game.today))
		# revisions: Rev.1 = current answers; a retest with the same questions adds Rev.2; both can be shown
		game.sync_rev()
		check(game.revisions.size() == 1, "rev1 created")
		var first_answers: Array = (game.members[0]["answers"] as Array).duplicate()
		game.start_retest(false)
		check(game.retest_pending and game.results.is_empty() and (game.members[0]["answers"] as Array).is_empty(), "retest clears answers")
		check(not (game.members[0]["questions"] as Array).is_empty(), "same questions kept")
		for i in 15:
			for q in game.members[i]["questions"]:
				game.members[i]["answers"].append(4)
				game.members[i]["times"].append(1.0)
			game.answer_order.append(i)
		game.finish_retest()
		game.compute_results()
		check(game.revisions.size() == 2 and game.rev == 1, "rev2 created")
		game.load_rev(0)
		check(game.members[0]["answers"] == first_answers, "rev1 answers restored")
		var sess: Dictionary = game.to_session()
		check((sess["revisions"] as Array).size() == 2, "revisions saved in session")
		game.from_session(JSON.parse_string(JSON.stringify(sess)))
		check(game.revisions.size() == 2 and game.rev == 0, "revisions loaded from history")
		game.load_rev(1)
		check(int(game.members[0]["answers"][0]) == 4, "rev2 answers loaded")
		game.load_rev(0)
		game.results = Scoring.compute(game.members, game.answer_order, game.parse_date(game.today))
		_scenes = [game.SCENE_GENERATE, game.SCENE_QUIZ, game.SCENE_RESULT, game.SCENE_TEAM, game.SCENE_DETAIL, game.SCENE_CARD, game.SCENE_REFERENCE, game.SCENE_SETTINGS, game.SCENE_HISTORY, game.SCENE_CREDITS, game.SCENE_SETUP]
		_frames = 0
		_next_scene()
	elif _phase == 1 and _frames == 90:
		_next_scene()
	return false


func _count(n: Node, pred: Callable) -> int:
	var c := 1 if pred.call(n) else 0
	for ch in n.get_children():
		c += _count(ch, pred)
	return c


func _check_header() -> void:
	var cur := current_scene
	if cur == null:
		return
	var p := cur.scene_file_path
	var game = root.get_node("Game")
	var backs := _count(cur, func(x): return x is Button and (x as Button).text.begins_with("<< "))
	var gears := _count(cur, func(x): return x is Button and x.get_child_count() > 0 and x.get_child(0).get_script() == preload("res://scripts/gear_icon.gd"))
	if p != game.SCENE_SETUP:
		check(backs >= 1, "back button on " + p)
	if p != game.SCENE_SETTINGS:
		check(gears == 1, "settings button on " + p)
	var ver := _count(cur, func(x): return x is Label and (x as Label).text.begins_with("[แบ่งงาน v") and (x as Label).text != "[แบ่งงาน v3]")
	check(ver >= 1, "version label on " + p)


func _next_scene() -> void:
	_check_header()
	_frames = 0
	if _scenes.is_empty():
		print("scene tests done, total fails = ", fails)
		quit(1 if fails > 0 else 0)
		return
	var p: String = _scenes.pop_front()
	if p == root.get_node("Game").SCENE_RESULT:
		root.get_node("Game").results = []   # run the processing feed (it recomputes the results)
	print("open ", p)
	change_scene_to_file(p)


func _brute(a: Array, i: int, used: Array) -> float:
	if i == a.size():
		return 0.0
	var b := 1.0e18
	for j in (a[0] as Array).size():
		if used.has(j):
			continue
		var u := used.duplicate()
		u.append(j)
		b = minf(b, float(a[i][j]) + _brute(a, i + 1, u))
	return b
