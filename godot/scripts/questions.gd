# Question pools and fair dealing: every person gets the same number of questions (10–30, default 15) with the same mix —
# levels 1–5 spread evenly and alternating Business/User and Tech/Dev perspective (8 BIZ + 7 DEV),
# drawn at random from the pool so no question is repeated inside the team.
extends RefCounted

const Q = preload("res://scripts/data_questions.gd")
const PER := 15          # default
const PER_MIN := 10
const PER_MAX := 30


# Questions per person from Settings → General (10–30, default 15).
static func per() -> int:
	var cfg = Engine.get_main_loop().root.get_node_or_null("Config")
	var v := PER
	if cfg:
		v = int(cfg.g("questionsPerPerson", PER))
	return clampi(v, PER_MIN, PER_MAX)


# Same mix for everyone: levels 1–5 spread evenly, alternating Business/User and Tech/Dev.
static func pattern(count: int = -1) -> Array:
	if count < 0:
		count = per()
	var out := []
	for k in count:
		out.append({"lv": int(k * 5 / count) + 1, "cat": "BIZ" if k % 2 == 0 else "DEV"})
	return out


# How many questions of each (level, perspective) the whole team needs.
static func need(n: int) -> Array:
	var counts := {}
	for s in pattern():
		var key := "%d-%s" % [s["lv"], s["cat"]]
		counts[key] = int(counts.get(key, 0)) + n
	var out := []
	for lv in range(1, 6):
		for cat in ["BIZ", "DEV"]:
			var key := "%d-%s" % [lv, cat]
			if counts.has(key):
				out.append({"lv": lv, "cat": cat, "count": counts[key]})
	return out


# Built-in bank (Thai, 150 questions) used when no AI provider is available.
static func offline_pool() -> Array:
	var out := []
	for st in Q.SETS:
		for q in st["qs"]:
			out.append({"lv": int(q["lv"]), "pv": q["pv"], "tag": q["tag"], "q": q["q"], "o": q["o"], "src": "bank"})
	return out


# Deal questions to n members. Returns {"sets": Array[Array], "reused": int}.
static func deal(pool: Array, n: int, extra: Array = []) -> Dictionary:
	var buckets := {}
	for q in pool + extra:
		var key := "%d-%s" % [int(q["lv"]), q["pv"]]
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(q)
	for key in buckets:
		buckets[key].shuffle()
	var used := {}
	var reused := 0
	var sets := []
	for i in n:
		var mine := []
		for s in pattern():
			var key := "%d-%s" % [s["lv"], s["cat"]]
			var b: Array = buckets.get(key, [])
			if b.is_empty():
				# nearest level with the same perspective
				for d in [1, -1, 2, -2, 3, -3, 4, -4]:
					var alt := "%d-%s" % [int(s["lv"]) + d, s["cat"]]
					if buckets.has(alt) and not (buckets[alt] as Array).is_empty():
						b = buckets[alt]
						break
			var pick = null
			for q in b:
				if not used.has(q["q"]) and not _has(mine, q):
					pick = q
					break
			if pick == null:
				for q in b:
					if not _has(mine, q):
						pick = q
						reused += 1
						break
			if pick != null:
				used[pick["q"]] = true
				mine.append(pick)
		mine.sort_custom(func(a, b): return int(a["lv"]) < int(b["lv"]))
		sets.append(mine)
	return {"sets": sets, "reused": reused}


static func _has(arr: Array, q: Dictionary) -> bool:
	for x in arr:
		if x["q"] == q["q"]:
			return true
	return false
