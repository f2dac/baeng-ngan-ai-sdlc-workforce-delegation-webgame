# MBTI-style personality profile woven into the same questions (no extra quiz):
# every answer option carries "mb" tags — the preferences it reveals: E/I, S/N, T/F, J/P and identity A (Assertive)
# or X (Turbulent; shown as -T). AI-written questions get their tags from the model; built-in / older questions get
# tags estimated from the position the option points to (and a cautious "Maybe…" option counts as Turbulent).
# Result: a type such as INTJ-A, how clear each preference is, and how well it fits the assigned position.
# The fit with a position counts for 5% of the Match % (Scoring.W_MBTI).
extends RefCounted

const R = preload("res://scripts/data_roles.gd")

const AXES := [["E", "I"], ["S", "N"], ["T", "F"], ["J", "P"], ["A", "X"]]
const AXIS_KEYS := ["EI", "SN", "TF", "JP", "AT"]

# Position → typical MBTI (best + alternatives) and how much each letter matters (0–1) for that work.
const ROLE_FIT := {
	"BA": {"type": "ESTJ", "id": "A", "alt": ["ISTJ", "ENFJ", "INTJ"], "w": [0.5, 0.6, 0.3, 0.9, 0.3]},
	"FS": {"type": "ISTP", "id": "A", "alt": ["INTP", "INTJ", "ESTP"], "w": [0.4, 0.3, 0.8, 0.4, 0.3]},
	"PM": {"type": "ENTJ", "id": "A", "alt": ["ESTJ", "ENFJ", "ESFJ"], "w": [0.9, 0.4, 0.4, 0.9, 0.5]},
	"AR": {"type": "INTJ", "id": "A", "alt": ["INTP", "ENTJ", "ISTJ"], "w": [0.4, 0.9, 0.8, 0.6, 0.4]},
	"QA": {"type": "ISTJ", "id": "X", "alt": ["ISFJ", "ESTJ", "ISTP"], "w": [0.4, 0.8, 0.5, 0.8, 0.3]},
	"DS": {"type": "ISTP", "id": "X", "alt": ["ISTJ", "INTJ", "INTP"], "w": [0.5, 0.6, 0.9, 0.3, 0.4]},
	"UX": {"type": "ENFP", "id": "X", "alt": ["INFP", "ISFP", "INFJ"], "w": [0.3, 0.7, 0.8, 0.5, 0.2]},
	"AI": {"type": "INTP", "id": "A", "alt": ["INTJ", "ENTP", "ISTP"], "w": [0.4, 0.8, 0.8, 0.4, 0.3]},
	"KM": {"type": "INFJ", "id": "X", "alt": ["ISFJ", "ISTJ", "INTJ"], "w": [0.6, 0.4, 0.4, 0.8, 0.2]},
}


# Tags of one answer option (from the model, or estimated from the option's main position).
static func option_tags(o: Dictionary, index: int) -> Array:
	var mb = o.get("mb", "")
	var out := []
	if mb is Array:
		for x in mb:
			out.append(str(x))
	elif str(mb) != "":
		out = str(mb).split(" ", false)
	if not out.is_empty():
		return out
	# estimate: the two clearest letters of the position this option points to
	var best := ""
	var pts := 0
	for tok in str(o.get("w", "")).split(" ", false):
		var p := tok.substr(2).to_int()
		if p > pts:
			pts = p
			best = tok.substr(0, 2)
	if ROLE_FIT.has(best):
		var f: Dictionary = ROLE_FIT[best]
		var order := [0, 1, 2, 3]
		order.sort_custom(func(a, b): return float(f["w"][a]) > float(f["w"][b]))
		for k in order.slice(0, 2):
			out.append(f["type"][k])
	out.append("X" if index == 4 else ("A" if pts >= 3 else ""))
	return out.filter(func(x): return x != "")


# {type: "INTJ-A", axes: {EI: share of E 0–1, …, AT: share of A}, clarity: {EI: 0–100 …}, source}
static func profile(qs: Array, answers: Array) -> Dictionary:
	var cnt := {}
	var tagged := false
	for i in mini(qs.size(), answers.size()):
		var a := int(answers[i])
		if a < 0:
			continue
		var o: Dictionary = qs[i]["o"][a]
		if str(o.get("mb", "")) != "" or o.get("mb") is Array:
			tagged = true
		for t in option_tags(o, a):
			cnt[t] = int(cnt.get(t, 0)) + 1
	var axes := {}
	var clarity := {}
	var letters := ""
	for k in AXES.size():
		var a: String = AXES[k][0]
		var b: String = AXES[k][1]
		var ca := float(cnt.get(a, 0))
		var cb := float(cnt.get(b, 0))
		var share := (ca + 0.5) / (ca + cb + 1.0)   # smoothed: no answers → 50/50
		axes[AXIS_KEYS[k]] = share
		clarity[AXIS_KEYS[k]] = int(round(absf(share - 0.5) * 200.0))
		if k < 4:
			letters += a if share >= 0.5 else b
	var ident := "A" if float(axes["AT"]) >= 0.5 else "T"
	return {"type": letters + "-" + ident, "axes": axes, "clarity": clarity, "source": "answers" if tagged else "estimated"}


# 0–100: how close a profile is to the typical profile of a position.
static func role_fit(p: Dictionary, code: String) -> float:
	if not ROLE_FIT.has(code) or p.is_empty():
		return 50.0
	var f: Dictionary = ROLE_FIT[code]
	var ideal: String = f["type"] + f["id"]
	var num := 0.0
	var den := 0.0
	for k in 5:
		var want_first: bool = ideal[k] == AXES[k][0]
		var share: float = float(p["axes"][AXIS_KEYS[k]])
		var d := absf((1.0 if want_first else 0.0) - share)
		num += float(f["w"][k]) * d
		den += float(f["w"][k])
	return clampf(100.0 * (1.0 - num / maxf(den, 0.01)), 0.0, 100.0)


static func best_types(code: String) -> Array:
	if not ROLE_FIT.has(code):
		return []
	var f: Dictionary = ROLE_FIT[code]
	return [f["type"]] + f["alt"]


# Letters of a type that differ from the position's typical type (for the explanation).
static func letter_names() -> Dictionary:
	return {"E": "Extraversion", "I": "Introversion", "S": "Sensing", "N": "Intuition", "T": "Thinking", "F": "Feeling",
		"J": "Judging", "P": "Perceiving", "A": "Assertive", "X": "Turbulent"}
