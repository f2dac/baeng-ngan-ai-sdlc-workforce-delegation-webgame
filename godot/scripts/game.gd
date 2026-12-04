# Autoload "Game": global state + scene routing + date helpers + session (history) serialisation.
extends Node

const SCENE_SETUP := "res://scenes/scene01_setup.tscn"
const SCENE_GENERATE := "res://scenes/scene_generate.tscn"  # LLM analysis + question writing
const SCENE_QUIZ := "res://scenes/scene_quiz.tscn"          # one per volunteer: pick → character → 15 questions
const SCENE_RESULT := "res://scenes/scene12_result.tscn"
const SCENE_TEAM := "res://scenes/scene_team.tscn"          # team analytics charts
const SCENE_DETAIL := "res://scenes/scene_detail.tscn"      # one page per intern
const SCENE_CARD := "res://scenes/scene_card.tscn"          # TCG 3D card viewer
const SCENE_REFERENCE := "res://scenes/scene23_reference.tscn"
const SCENE_CREDITS := "res://scenes/scene_credits.tscn"
const SCENE_SETTINGS := "res://scenes/scene_settings.tscn"
const SCENE_HISTORY := "res://scenes/scene_history.tscn"
const MAX_MEMBERS := 15
const QUESTIONS_PER_MEMBER := 15

var today: String = ""
# project: {name, details, files: [{name, type, chars, error, path, text?, image?}], ai: {provider, model}, brief: {}, source: "llm"|"offline"}
var project: Dictionary = {}
# setup entries kept while the user moves between Controller / Settings / History
var draft: Dictionary = {}
# each member: {name, start, end, seed, char, questions: Array, answers: Array[int], times: Array[float]}
var members: Array = []
var answer_order: Array = []
var results: Array = []
var detail_index: int = 0
var session_id := ""
# manual position edits: member index -> slot index (kept in History)
var slot_overrides: Dictionary = {}
var created := ""
var credits_back := ""
var card_back_scene := SCENE_DETAIL


func reset() -> void:
	members.clear()
	answer_order.clear()
	results.clear()
	detail_index = 0
	session_id = ""
	slot_overrides = {}
	created = ""
	revisions = []
	rev = 0
	retest_pending = false


# ── revisions (re-tests) ──
# Every retest of the same team and project is kept as a revision: Rev.1, Rev.2 … Each one stores the questions,
# answers, answer times, characters, volunteer order and manual position edits. The Result page can switch between them.
var revisions: Array = []   # [{rev, created, members: [{questions, answers, times, char}], answer_order, slot_overrides}]
var rev := 0                # index of the revision shown now
var retest_pending := false # a retest was started and is not finished yet


func _snapshot_rev(num: int, when: String) -> Dictionary:
	var ms := []
	for m in members:
		ms.append({"questions": m.get("questions", []), "answers": m.get("answers", []), "times": m.get("times", []), "char": int(m.get("char", -1))})
	return {"rev": num, "created": when, "members": ms, "answer_order": answer_order.duplicate(), "slot_overrides": slot_overrides.duplicate()}


# Store the current answers into the current revision (creating Rev.1 the first time).
func sync_rev() -> void:
	if members.is_empty() or answer_order.size() < members.size():
		return
	if revisions.is_empty():
		revisions.append(_snapshot_rev(1, _created()))
		rev = 0
		return
	rev = clampi(rev, 0, revisions.size() - 1)
	revisions[rev] = _snapshot_rev(int(revisions[rev].get("rev", rev + 1)), str(revisions[rev].get("created", _created())))


# Show revision i: load its answers into the team and recompute the results.
func load_rev(i: int) -> void:
	if i < 0 or i >= revisions.size():
		return
	sync_rev()
	rev = i
	var r: Dictionary = revisions[i]
	var ms: Array = r.get("members", [])
	for k in mini(ms.size(), members.size()):
		members[k]["questions"] = ms[k].get("questions", [])
		members[k]["answers"] = ms[k].get("answers", [])
		members[k]["times"] = ms[k].get("times", [])
		members[k]["char"] = int(ms[k].get("char", -1))
	answer_order = []
	for x in r.get("answer_order", []):
		answer_order.append(int(x))
	slot_overrides = {}
	var ov = r.get("slot_overrides", {})
	if ov is Dictionary:
		for k in ov:
			slot_overrides[int(k)] = int(ov[k])
	compute_results()


# Start a retest: keep the current result as its revision, clear answers. new_questions = write a fresh set.
func start_retest(new_questions: bool) -> void:
	sync_rev()
	retest_pending = true
	answer_order = []
	slot_overrides = {}
	results = []
	for m in members:
		m["answers"] = []
		m["times"] = []
		m["char"] = -1
		if new_questions:
			m["questions"] = []


# "Back to the Controller" from the analysis / quiz: during a retest it returns to the result instead.
func leave_to_setup() -> void:
	if retest_pending:
		cancel_retest()
	else:
		goto(SCENE_SETUP)


# Leave an unfinished retest: show the revision we came from again.
func cancel_retest() -> void:
	retest_pending = false
	load_rev(rev)
	goto(SCENE_RESULT)


# Called when the quiz of a retest is complete: the new answers become a new revision.
func finish_retest() -> void:
	if not retest_pending:
		return
	retest_pending = false
	revisions.append(_snapshot_rev(revisions.size() + 1, Time.get_datetime_string_from_system()))
	rev = revisions.size() - 1


func goto(path: String, going_back: bool = false) -> void:
	var cur := get_tree().current_scene
	var from := cur.scene_file_path if cur else ""
	if path == SCENE_CREDITS:
		credits_back = from
	# Utility pages (Settings, History, Credits, Reference) remember where they were opened from.
	if not going_back and from != path:
		if path in UTILITY:
			if from != "":
				nav_stack.append(from)
		elif not (from in UTILITY):
			nav_stack.clear()
	Bridge.log_event("info", "scene", path.get_file().get_basename(), {"members": members.size(), "answered": answer_order.size(), "session": session_id, "lang": Loc.code})
	get_tree().change_scene_to_file(path)


const UTILITY := [SCENE_SETTINGS, SCENE_HISTORY, SCENE_CREDITS, SCENE_REFERENCE]
var nav_stack: Array = []


func app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "3"))


# Where the top-left back button goes from the current page ("" = no back button: the Controller is home).
func back_target() -> String:
	var cur := get_tree().current_scene
	var p := cur.scene_file_path if cur else ""
	if p in UTILITY:
		while not nav_stack.is_empty() and nav_stack.back() == p:
			nav_stack.pop_back()
		if not nav_stack.is_empty():
			return nav_stack.back()
		return SCENE_RESULT if not results.is_empty() else SCENE_SETUP
	match p:
		SCENE_SETUP:
			return ""
		SCENE_GENERATE, SCENE_QUIZ, SCENE_RESULT:
			return SCENE_SETUP
		SCENE_TEAM, SCENE_DETAIL:
			return SCENE_RESULT
		SCENE_CARD:
			return card_back_scene
	return SCENE_SETUP


# Top-left back button. A page can handle it itself (e.g. the quiz steps back inside one volunteer)
# by defining on_back() -> bool and returning true.
func go_back() -> void:
	var cur := get_tree().current_scene
	if cur and cur.has_method("on_back") and cur.on_back():
		return
	var t := back_target()
	if t == "":
		return
	if not nav_stack.is_empty() and nav_stack.back() == t:
		nav_stack.pop_back()
	goto(t, true)


func scene_no_result() -> int:
	return members.size() + 3


func scene_no_team() -> int:
	return members.size() + 4


func scene_no_detail(i: int) -> int:
	return members.size() + 5 + i


func scene_no_reference() -> int:
	return members.size() * 2 + 5


func today_str() -> String:
	return Time.get_date_string_from_system()


# "YYYY-MM-DD" -> day number (days since 1970-01-01), or -1 when invalid.
func parse_date(s: String) -> int:
	var p := s.strip_edges().split("-")
	if p.size() != 3:
		return -1
	for part in p:
		if not part.is_valid_int():
			return -1
	var y := p[0].to_int()
	var m := p[1].to_int()
	var d := p[2].to_int()
	if y < 1990 or y > 2200 or m < 1 or m > 12 or d < 1 or d > 31:
		return -1
	var unix := Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": 12, "minute": 0, "second": 0})
	var days := int(floor(unix / 86400.0))
	if date_str(days) != "%04d-%02d-%02d" % [y, m, d]:
		return -1
	return days


func date_str(days: int) -> String:
	return Time.get_date_string_from_unix_time(days * 86400 + 43200)


func chars_taken() -> Array:
	var out := []
	for m in members:
		if int(m.get("char", -1)) >= 0:
			out.append(int(m["char"]))
	return out


const _Scoring = preload("res://scripts/scoring.gd")


static func rating(score: float) -> float:
	return _Scoring.rating(score)


static func rarity(score: float) -> String:
	return _Scoring.rarity(score)


func project_name() -> String:
	var n := str(project.get("name", "")).strip_edges()
	if n == "":
		n = str(project.get("brief", {}).get("title", ""))
	if n == "":
		n = str(project.get("details", "")).strip_edges().get_slice("\n", 0).left(40)
	return n if n != "" else "Project"


# ── history ──
# Recompute results and re-apply any saved manual position edits.
func compute_results() -> void:
	results = _Scoring.compute(members, answer_order, parse_date(today))
	if slot_overrides.is_empty():
		return
	var picks := []
	for i in results.size():
		picks.append(int(slot_overrides.get(i, results[i]["slot"])))
	var seen := {}
	for p in picks:
		if seen.has(p):
			slot_overrides = {}
			return
		seen[p] = true
	_Scoring.apply_slots(results, members, picks)


func _created() -> String:
	if created == "":
		created = Time.get_datetime_string_from_system()
	return created


func to_session() -> Dictionary:
	var files := []
	for f in project.get("files", []):
		files.append({"name": f.get("name", ""), "type": f.get("type", ""), "chars": f.get("chars", 0), "error": f.get("error", "")})
	sync_rev()
	var avg := 0.0
	for r in results:
		avg += float(r["score"])
	if not results.is_empty():
		avg /= float(results.size())
	return {
		"id": session_id, "version": 3, "created": _created(), "lang": Loc.code, "today": today,
		"project": {"name": project.get("name", ""), "details": project.get("details", ""), "files": files, "ai": project.get("ai", {}),
			"brief": project.get("brief", {}), "source": project.get("source", "")},
		"members": members, "answer_order": answer_order, "slot_overrides": slot_overrides, "summary": {"avg": snappedf(avg, 0.1), "revs": revisions.size()},
		"revisions": revisions, "rev": rev,
	}


func from_session(s: Dictionary) -> void:
	reset()
	session_id = str(s.get("id", ""))
	today = str(s.get("today", today_str()))
	project = s.get("project", {})
	members = s.get("members", [])
	for m in members:
		for k in ["start", "end", "seed", "char"]:
			m[k] = int(m.get(k, 0))
	created = str(s.get("created", ""))
	slot_overrides = {}
	var ov = s.get("slot_overrides", {})
	if ov is Dictionary:
		for k in ov:
			slot_overrides[int(k)] = int(ov[k])
	answer_order = []
	for i in s.get("answer_order", []):
		answer_order.append(int(i))
	# older sessions have no revisions: their single result becomes Rev.1
	revisions = s.get("revisions", []) if s.get("revisions", []) is Array else []
	rev = clampi(int(s.get("rev", revisions.size() - 1)), 0, maxi(0, revisions.size() - 1))
	sync_rev()
