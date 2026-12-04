# TCG CARD VIEWER: the result card in 3D. Drag to tilt, click "Flip" (or double-click) to see the back.
# Save as PNG, export a PDF, or share to social platforms.
extends Control

const UI = preload("res://scripts/ui.gd")
const Card = preload("res://scripts/card.gd")
const Exporter = preload("res://scripts/exporter.gd")

const HOLO_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float holo = 0.0;
uniform float t = 0.0;
void fragment() {
	vec4 c = texture(tex, UV);
	float view = dot(NORMAL, VIEW);
	vec3 rainbow = 0.5 + 0.5 * cos(6.2831 * (UV.x * 0.8 + UV.y * 0.6 + view * 1.5 + t * 0.15) + vec3(0.0, 2.1, 4.2));
	float band = smoothstep(0.35, 0.0, abs(fract(UV.x * 0.6 - UV.y * 0.4 + view * 0.8 + t * 0.1) - 0.5));
	ALBEDO = mix(c.rgb, c.rgb + rainbow * 0.35, holo * (0.35 + band * 0.65));
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""

var _idx := 0
var _pivot: Node3D
var _yaw := 0.0
var _pitch := 0.0
var _target_yaw := 0.0
var _drag := false
var _front_vp: SubViewport
var _back_vp: SubViewport
var _mats: Array = []
var _t := 0.0
var _status: Label
var _last_png := ""


func _ready() -> void:
	UI.decorate(self)
	if Game.results.is_empty():
		Game.goto(Game.SCENE_SETUP)
		return
	_idx = clampi(Game.detail_index, 0, Game.members.size() - 1)
	var m: Dictionary = Game.members[_idx]
	var res: Dictionary = Game.results[_idx]
	var root := UI.page(self)
	root.add_child(UI.header(Game.scene_no_detail(_idx), "CARD · " + String(m["name"]).to_upper(), Loc.t("card_sub", ["%.1f" % float(res["rating"]), res["rarity"]])))
	var hb := HBoxContainer.new()
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 16)
	root.add_child(hb)

	# card textures
	_front_vp = _make_vp(false)
	_back_vp = _make_vp(true)

	# 3D view
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.gui_input.connect(_on_view_input)
	hb.add_child(svc)
	var vp3 := SubViewport.new()
	vp3.transparent_bg = true
	vp3.msaa_3d = Viewport.MSAA_4X
	vp3.own_world_3d = true
	svc.add_child(vp3)
	var world := Node3D.new()
	vp3.add_child(world)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 8.6)
	cam.fov = 45
	world.add_child(cam)
	_pivot = Node3D.new()
	world.add_child(_pivot)
	var holo := 1.0 if res["rarity"] == "SSR" else (0.6 if res["rarity"] == "SR" else 0.0)
	_pivot.add_child(_face(_front_vp.get_texture(), false, holo))
	_pivot.add_child(_face(_back_vp.get_texture(), true, holo * 0.5))
	var edge := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.96, 5.54, 0.05)
	edge.mesh = bm
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color.html(Card.RARITY_COLOR[res["rarity"]].to_html()).darkened(0.3)
	edge.material_override = em
	_pivot.add_child(edge)

	# side panel
	var side := UI.panel(UI.CYAN)
	side.custom_minimum_size = Vector2(330, 0)
	hb.add_child(side)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	side.add_child(sv)
	sv.add_child(UI.label(Loc.t("card_viewer"), 20, UI.CYAN, true))
	sv.add_child(UI.label(Loc.t("card_hint"), 13, UI.DIM, false, true))
	var flip := UI.button(Loc.t("flip"), 18, UI.PINK)
	flip.pressed.connect(func(): _target_yaw = PI if absf(wrapf(_target_yaw, -PI, PI)) < 0.1 else 0.0)
	sv.add_child(flip)
	var sf := UI.button(Loc.t("save_png_front"), 15, UI.GREEN)
	sf.pressed.connect(func(): _save(false))
	var sbk := UI.button(Loc.t("save_png_back"), 15, UI.GREEN)
	sbk.pressed.connect(func(): _save(true))
	sv.add_child(UI.row([UI.expand(sf), UI.expand(sbk)], 8))
	var pdf := UI.button(Loc.t("export_pdf_member"), 15, UI.YELLOW)
	pdf.pressed.connect(_pdf)
	sv.add_child(pdf)
	sv.add_child(UI.label(Loc.t("share"), 15, UI.CYAN, true))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	sv.add_child(g)
	for p in [["facebook", "Facebook"], ["x", "X (Twitter)"], ["instagram", "Instagram"], ["line", "LINE"], ["linkedin", "LinkedIn"], ["copy-image", Loc.t("copy_image")], ["copy-link", Loc.t("copy_link")], ["copy-text", Loc.t("copy_text")], ["reveal", Loc.t("show_in_folder")]]:
		var b := UI.button(p[1], 14, UI.CYAN)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = p[0]
		b.pressed.connect(func(): _share(id))
		b.disabled = not Bridge.available
		g.add_child(b)
	_status = UI.label("", 13, UI.DIM, false, true)
	sv.add_child(_status)
	var spc := Control.new()
	spc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(spc)
	var back := UI.button("<< " + Loc.t("back"), 17, UI.GREEN)
	back.pressed.connect(func(): Game.goto(Game.card_back_scene))
	sv.add_child(back)


func _make_vp(is_back: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(Card.W, Card.H)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Card.new()
	c.setup(_idx, is_back)
	vp.add_child(c)
	add_child(vp)
	return vp


func _face(tex: Texture2D, is_back: bool, holo: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 5.6)
	mi.mesh = q
	var sh := Shader.new()
	sh.code = HOLO_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tex", tex)
	mat.set_shader_parameter("holo", holo)
	mi.material_override = mat
	_mats.append(mat)
	if is_back:
		mi.rotation.y = PI
		mi.position.z = -0.03
	else:
		mi.position.z = 0.03
	return mi


func _process(delta: float) -> void:
	_t += delta
	for m in _mats:
		m.set_shader_parameter("t", _t)
	if not _drag:
		_yaw = lerp_angle(_yaw, _target_yaw + sin(_t * 0.8) * 0.12, minf(1.0, delta * 5.0))
		_pitch = lerpf(_pitch, sin(_t * 0.6) * 0.05, minf(1.0, delta * 5.0))
	if _pivot:
		_pivot.rotation = Vector3(_pitch, _yaw, 0)


func _on_view_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		_drag = mb.pressed
		if mb.double_click:
			_target_yaw = PI if absf(wrapf(_target_yaw, -PI, PI)) < 0.1 else 0.0
		if not mb.pressed:
			# settle on the nearest face
			_target_yaw = PI if absf(wrapf(_yaw, -PI, PI)) > PI / 2.0 else 0.0
	var mm := ev as InputEventMouseMotion
	if mm and _drag:
		_yaw += mm.relative.x * 0.01
		_pitch = clampf(_pitch + mm.relative.y * 0.006, -0.6, 0.6)


func _png(back: bool) -> String:
	var vp := _back_vp if back else _front_vp
	await RenderingServer.frame_post_draw
	return Marshalls.raw_to_base64(vp.get_texture().get_image().save_png_to_buffer())


func _save(back: bool) -> void:
	_status.text = Loc.t("working")
	var b64: String = await _png(back)
	var r: Dictionary = await Exporter.save_png(b64, _idx, back)
	_report(r)
	if r.get("ok", false):
		_last_png = str(r["data"].get("path", r["data"].get("historyPath", "")))


func _pdf() -> void:
	_status.text = Loc.t("working")
	_report(await Exporter.pdf(self, "member", _idx))


func _report(r: Dictionary) -> void:
	if not is_instance_valid(_status):
		return
	if r.get("ok", false):
		var d = r["data"]
		var p := ""
		if d is Dictionary:
			p = str(d.get("path", d.get("historyPath", "")))
		_status.text = Loc.t("saved_to", [p]) if p != "" else Loc.t("saved")
		_status.add_theme_color_override("font_color", UI.GREEN)
	else:
		_status.text = Loc.t("failed") + " " + str(r.get("error", ""))
		_status.add_theme_color_override("font_color", UI.PINK)


func _share(platform: String) -> void:
	_status.text = Loc.t("working")
	var face_back := absf(wrapf(_target_yaw, -PI, PI)) > 0.1
	if platform in ["copy-link", "reveal"] and _last_png == "":
		var b64: String = await _png(face_back)
		var sr: Dictionary = await Exporter.save_png(b64, _idx, face_back)
		if sr.get("ok", false):
			_last_png = str(sr["data"].get("historyPath", sr["data"].get("path", "")))
	var b: String = await _png(face_back)
	var r: Dictionary = await Bridge.call_api("share", {"platform": platform, "b64": b, "path": _last_png, "text": Exporter.share_text(_idx)})
	if not is_instance_valid(_status):
		return
	if r.get("ok", false):
		var d: Dictionary = r["data"]
		if d.has("opened"):
			_status.text = Loc.t("share_opened")
		elif d.has("copied"):
			_status.text = Loc.t("copied")
		else:
			_status.text = Loc.t("done")
		_status.add_theme_color_override("font_color", UI.GREEN)
	else:
		_report(r)
