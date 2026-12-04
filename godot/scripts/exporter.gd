# Card images, PDF payloads (individual / team), history saving and sharing.
extends RefCounted

const UI = preload("res://scripts/ui.gd")
const R = preload("res://scripts/data_roles.gd")
const Card = preload("res://scripts/card.gd")
const Explain = preload("res://scripts/explain.gd")
const Scoring = preload("res://scripts/scoring.gd")
const Chars = preload("res://scripts/characters.gd")


# Render one card side off-screen and return it as base64 PNG.
static func capture_card(host: Node, idx: int, back: bool) -> String:
	var vp := SubViewport.new()
	vp.size = Vector2i(Card.W, Card.H)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Card.new()
	c.setup(idx, back)
	vp.add_child(c)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return Marshalls.raw_to_base64(img.save_png_to_buffer())


static func file_base(idx: int = -1) -> String:
	var n := Game.project_name()
	if idx >= 0:
		n += "-" + str(Game.members[idx]["name"])
	var re := RegEx.new()
	re.compile("[\\\\/:*?\"<>|\\s]+")
	return re.sub(n, "_", true).left(80)


# Save the session in History (once per result) and return its id; "" when history is off or unavailable.
static func ensure_history() -> String:
	if Game.session_id != "":
		return Game.session_id
	if not Config.g("saveHistory", true) or not Bridge.available:
		return ""
	var r: Dictionary = await Bridge.call_api("history.save", Game.to_session())
	if r.get("ok", false):
		Game.session_id = str(r["data"]["id"])
	return Game.session_id


static func labels() -> Dictionary:
	var L := {}
	for k in ["project", "date", "match", "rating", "rarity", "position", "name", "team", "composition", "overview", "solution", "requirements", "designs", "stack", "reasons", "deliverables", "research"]:
		L[k] = Loc.t("pdf_" + k)
	L["fit"] = Loc.t("factor_fit")
	L["time"] = Loc.t("factor_time")
	L["order"] = Loc.t("factor_order")
	L["top"] = Loc.t("card_top_roles")
	L["tasks"] = Loc.t("your_work", [Game.project_name()])
	L["prompts"] = Loc.t("agent_prompts")
	L["footer"] = Loc.t("pdf_footer")
	L["mbtiFit"] = Loc.t("mbti_fit_short")
	return L


static func member_payload(idx: int, front: String, back: String) -> Dictionary:
	var m: Dictionary = Game.members[idx]
	var res: Dictionary = Game.results[idx]
	var code: String = res["role"]
	var role: Dictionary = R.ROLES[code]
	var d := Explain.duties(code)
	var radar := []
	for c in R.ROLE_ORDER:
		radar.append({"label": R.ROLES[c]["short"], "value": res["total"][c]})
	var top := []
	var ranked: Array = res["ranked"]
	for k in mini(5, ranked.size()):
		top.append({"label": R.ROLES[ranked[k]]["short"], "value": res["total"][ranked[k]], "color": "#" + Color.html(R.ROLES[ranked[k]]["color"]).to_html(false)})
	var refs := []
	for rid in role["refs"]:
		var ref: Dictionary = R.REFS[rid]
		refs.append({"id": rid, "title": ref["title"], "who": ref["who"], "year": ref["year"], "url": ref["url"]})
	var plain := UI.strip_bb(Explain.reasons(idx))
	var paras := []
	for p in plain.split("\n\n"):
		if p.strip_edges() != "":
			paras.append(p.strip_edges())
	# drop the work + research sections from the reasons (they have their own blocks in the PDF)
	paras = paras.slice(0, maxi(1, paras.size() - 2))
	return {
		"name": m["name"], "character": Chars.CHARS[int(m["char"])]["name"] if int(m.get("char", -1)) >= 0 else "",
		"role": code, "roleTitle": "%s — %s" % [Scoring.role_title(res), role["en"]], "roleColor": "#" + Color.html(role["color"]).to_html(false),
		"slotNote": res["slot_note"], "match": res["score"], "rating": "%.1f" % float(res["rating"]), "rarity": res["rarity"],
		"fit": res["fit"][code], "time": res["time_s"][code], "order": res["order_s"][code],
		"radar": radar, "top": top, "reasons": paras, "tasks": d["tasks"], "deliverables": d["deliverables"], "prompts": d["prompts"], "refs": refs,
		"mbti": str(res.get("mbti", {}).get("type", "")), "mbtiFit": float(res.get("mbti_fit", 0.0)),
		"cardFront": front, "cardBack": back,
	}


# kind "member" (idx) or "team". Returns the Bridge result.
static func pdf(host: Node, kind: String, idx: int = -1) -> Dictionary:
	var hid: String = await ensure_history()
	var members := []
	var ids: Array = [idx] if kind == "member" else range(Game.members.size())
	for i in ids:
		var f: String = await capture_card(host, i, false)
		var b: String = await capture_card(host, i, true)
		members.append(member_payload(i, f, b))
	var comp := []
	var have := {}
	var mins := {}
	var maxs := {}
	for c in R.ROLE_ORDER:
		have[c] = 0
		mins[c] = 0
		maxs[c] = 0
	for s in Scoring.slots_for(Game.members.size()):
		maxs[s["role"]] += 1
		if s["req"]:
			mins[s["role"]] += 1
		for c in s.get("covers", []):
			if int(maxs[c]) == 0:
				maxs[c] = 1
				mins[c] = 1
	for r in Game.results:
		have[r["role"]] += 1
		for c in r.get("covers", []):
			if int(have[c]) == 0:
				have[c] = 1
	for c in R.ROLE_ORDER:
		comp.append({"label": R.ROLES[c]["short"], "color": "#" + Color.html(R.ROLES[c]["color"]).to_html(false), "have": have[c], "min": mins[c], "max": maxs[c]})
	var title := Loc.t("pdf_title_team") if kind == "team" else Loc.t("pdf_title_member", [Game.members[idx]["name"]])
	var payload := {
		"kind": kind, "lang": Loc.code, "rtl": Loc.is_rtl(), "title": title, "date": Game.today,
		"fileName": "%s-%s.pdf" % [file_base(idx if kind == "member" else -1), "team" if kind == "team" else "card"],
		"historyId": hid, "L": labels(),
		"project": {"name": Game.project_name(), "details": Game.project.get("details", ""), "brief": Game.project.get("brief", {})},
		"members": members, "composition": comp, "ask": bool(Config.g("askSave", true)) or hid == "",
	}
	return await Bridge.call_api("export.pdf", payload)


static func save_png(b64: String, idx: int, back: bool) -> Dictionary:
	var hid: String = await ensure_history()
	return await Bridge.call_api("export.png", {"b64": b64, "fileName": "%s-%s.png" % [file_base(idx), "back" if back else "front"], "historyId": hid, "ask": bool(Config.g("askSave", true)) or hid == ""})


static func share_text(idx: int) -> String:
	var res: Dictionary = Game.results[idx]
	return Loc.t("share_text", [Game.members[idx]["name"], R.ROLES[res["role"]]["en"], "%.1f" % float(res["rating"]), res["rarity"], Game.project_name()])
