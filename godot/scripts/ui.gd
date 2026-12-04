# Shared look & feel: hacker terminal + manga panels. Pure code, no external assets except the Kanit font.
extends RefCounted

const FONT_BOLD = preload("res://assets/fonts/Kanit-SemiBold.ttf")
const MatrixRain = preload("res://scripts/matrix_rain.gd")
const GearIcon = preload("res://scripts/gear_icon.gd")
const Starfield = preload("res://scripts/starfield.gd")

const GREEN := Color("39ff88")
const CYAN := Color("4dd0e1")
const PINK := Color("ff3ea5")
const YELLOW := Color("ffd166")
const WHITE := Color("f2fff6")
const DIM := Color("7fbf9a")
const BG := Color("040906")
const PANEL := Color(0.015, 0.06, 0.035, 0.90)

const SCANLINE_SHADER := """
shader_type canvas_item;
uniform float strength = 0.10;
void fragment() {
	float line = step(0.5, fract(FRAGCOORD.y / 3.0));
	vec2 uv = SCREEN_UV - vec2(0.5);
	float vig = smoothstep(0.38, 0.9, length(uv));
	COLOR = vec4(0.0, 0.0, 0.0, line * strength + vig * 0.5);
}
"""


static func style(bg: Color, border: Color, bw: int = 2, radius: int = 4, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


static func label(text: String, size: int = 18, color: Color = GREEN, bold: bool = false, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", FONT_BOLD)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func button(text: String, size: int = 18, accent: Color = GREEN) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", style(Color(0, 0, 0, 0.55), accent, 2, 4))
	b.add_theme_stylebox_override("hover", style(Color(accent.r, accent.g, accent.b, 0.22), accent, 2, 4))
	b.add_theme_stylebox_override("pressed", style(Color(accent.r, accent.g, accent.b, 0.45), WHITE, 2, 4))
	b.add_theme_stylebox_override("focus", style(Color(0, 0, 0, 0), accent.lightened(0.4), 1, 4))
	b.add_theme_stylebox_override("disabled", style(Color(0, 0, 0, 0.4), accent.darkened(0.6), 1, 4))
	b.add_theme_color_override("font_color", accent)
	b.add_theme_color_override("font_hover_color", WHITE)
	b.add_theme_color_override("font_pressed_color", WHITE)
	b.add_theme_color_override("font_focus_color", accent.lightened(0.3))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


static func line_edit(text: String, placeholder: String = "", min_w: float = 0.0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(min_w, 36)
	e.add_theme_font_size_override("font_size", 16)
	e.add_theme_color_override("font_color", WHITE)
	e.add_theme_color_override("font_placeholder_color", DIM.darkened(0.3))
	e.add_theme_color_override("caret_color", GREEN)
	e.add_theme_stylebox_override("normal", style(Color(0, 0, 0, 0.6), DIM.darkened(0.3), 1, 3, 6))
	e.add_theme_stylebox_override("focus", style(Color(0, 0, 0, 0.6), GREEN, 2, 3, 6))
	return e


static func panel(border: Color = GREEN, bg: Color = PANEL, bw: int = 2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, border, bw, 6, 14))
	return p


# Manga panel: thick white frame, ink-black inside.
static func manga_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := style(Color(0.03, 0.03, 0.05, 0.95), Color.WHITE, 5, 2, 12)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(6, 6)
	p.add_theme_stylebox_override("panel", sb)
	return p


# Speech bubble (manga style). The inner Label is stored as meta "label".
static func bubble(text: String, size: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := style(Color.WHITE, Color.BLACK, 3, 22, 14)
	sb.shadow_color = Color(0.22, 1.0, 0.53, 0.35)
	sb.shadow_size = 4
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text, size, Color(0.05, 0.05, 0.08), false, true)
	p.add_child(l)
	p.set_meta("label", l)
	return p


static func bar(value: float, color: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = 100
	pb.value = clampf(value, 0.0, 100.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(160, 16)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.add_theme_stylebox_override("background", style(Color(0, 0, 0, 0.6), color.darkened(0.5), 1, 2, 0))
	pb.add_theme_stylebox_override("fill", style(color, color, 0, 2, 0))
	return pb


static func header(scene_no: int, title: String, subtitle: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	var tree := Engine.get_main_loop() as SceneTree
	var game = tree.root.get_node_or_null("Game") if tree else null
	# top-left back button on every page that has somewhere to go back to
	if game and game.back_target() != "":
		var bk := button("<< " + Loc.t("back"), 16, CYAN)
		bk.custom_minimum_size = Vector2(0, 40)
		bk.pressed.connect(func(): game.go_back())
		hb.add_child(bk)
	hb.add_child(label(("SCENE %02d //" % scene_no) if scene_no > 0 else "SYS //", 22, PINK, true))
	var t := label(title, 30, GREEN, true)
	hb.add_child(t)
	var s := label(subtitle, 18, DIM)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(s)
	var ver := label("[แบ่งงาน v%s]" % (game.app_version() if game else "3"), 14, DIM.darkened(0.3))
	ver.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(ver)
	# top-right Settings (cog) button, next to the version
	var cur: Node = tree.current_scene if tree else null
	if game and not (cur and cur.scene_file_path == game.SCENE_SETTINGS):
		var gb := button("", 16, GREEN)
		gb.custom_minimum_size = Vector2(44, 40)
		gb.tooltip_text = Loc.t("settings_title")
		var icon := GearIcon.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		gb.add_child(icon)
		gb.pressed.connect(func(): game.goto(game.SCENE_SETTINGS))
		hb.add_child(gb)
	# glitch flicker on the title
	var tw := t.create_tween().set_loops()
	tw.tween_interval(2.6)
	tw.tween_property(t, "modulate", Color(1, 0.3, 0.8, 0.6), 0.05)
	tw.tween_property(t, "modulate", Color(0.4, 1, 1, 1), 0.05)
	tw.tween_property(t, "modulate", Color.WHITE, 0.05)
	return hb


# Background (solid + matrix rain) under everything, CRT scanlines over everything.
static func decorate(root: Control) -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	# theme: "matrix" (hacker green, default), "light_universe" or "dark_universe" (3D starfield)
	var theme := str(Config.g("theme", "matrix"))
	if theme == "light_universe" or theme == "dark_universe":
		var sky := Starfield.new()
		sky.light = theme == "light_universe"
		root.add_child(sky)
		return
	# rain and CRT are always added and follow their settings live (toggling them in Settings applies at once)
	var rain := MatrixRain.new()
	root.add_child(rain)
	rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 10
	root.add_child(layer)
	var crt := ColorRect.new()
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = SCANLINE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	crt.material = mat
	layer.add_child(crt)
	layer.visible = bool(Config.g("crt", true))
	var sync := func():
		if is_instance_valid(layer):
			layer.visible = bool(Config.g("crt", true))
	Config.saved.connect(sync)
	layer.tree_exiting.connect(func():
		if Config.saved.is_connected(sync):
			Config.saved.disconnect(sync))


# Full-screen margin + vbox, returns the vbox.
static func page(root: Control, sep: int = 12) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 22)
	root.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	m.add_child(v)
	return v


static func typewrite(l: Label, text: String, cps: float = 40.0) -> void:
	l.text = text
	if not Config.g("typewriter", true):
		l.visible_ratio = 1.0
		return
	l.visible_ratio = 0.0
	var tw := l.create_tween()
	tw.tween_property(l, "visible_ratio", 1.0, maxf(0.3, text.length() / cps))


static func flash(root: Control, color: Color = Color(0.22, 1.0, 0.53, 0.35)) -> void:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, 0.25)
	tw.tween_callback(r.queue_free)


static func bb_escape(s: String) -> String:
	return s.replace("[", "[lb]")


static func spacer(h: float = 8.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


# Shields-style badge: grey label on the left, coloured value on the right (like the README badges).
static func badge(label_text: String, value: String, color: Color, size: int = 13) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := [[label_text, Color("555555")]]
	if value != "":
		parts.append([value, color])
	for i in parts.size():
		var p := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = parts[i][1]
		sb.content_margin_left = 7
		sb.content_margin_right = 7
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		var r := 4
		sb.corner_radius_top_left = r if i == 0 else 0
		sb.corner_radius_bottom_left = r if i == 0 else 0
		sb.corner_radius_top_right = r if i == parts.size() - 1 else 0
		sb.corner_radius_bottom_right = r if i == parts.size() - 1 else 0
		p.add_theme_stylebox_override("panel", sb)
		var l := label(str(parts[i][0]), size, Color.WHITE, i == 1)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
		l.add_theme_constant_override("shadow_offset_y", 1)
		p.add_child(l)
		hb.add_child(p)
	return hb


# A wrapping row of badges from [[label, value, "hex colour"], …].
static func badges(rows: Array, size: int = 13) -> HFlowContainer:
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 8)
	fl.add_theme_constant_override("v_separation", 8)
	for r in rows:
		fl.add_child(badge(str(r[0]), str(r[1]), Color.html(str(r[2])), size))
	return fl


static func text_edit(text: String, placeholder: String = "", min_h: float = 90.0) -> TextEdit:
	var e := TextEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, min_h)
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	e.add_theme_font_size_override("font_size", 15)
	e.add_theme_color_override("font_color", WHITE)
	e.add_theme_color_override("font_placeholder_color", DIM.darkened(0.3))
	e.add_theme_color_override("caret_color", GREEN)
	e.add_theme_stylebox_override("normal", style(Color(0, 0, 0, 0.6), DIM.darkened(0.3), 1, 3, 6))
	e.add_theme_stylebox_override("focus", style(Color(0, 0, 0, 0.6), GREEN, 2, 3, 6))
	return e


static func check(text: String, on: bool) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_size_override("font_size", 16)
	c.add_theme_color_override("font_color", WHITE)
	c.add_theme_color_override("font_pressed_color", GREEN)
	c.add_theme_color_override("font_hover_color", GREEN)
	return c


static func spin(v: float, lo: float, hi: float, step: float = 1.0, w: float = 120.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.custom_minimum_size = Vector2(w, 34)
	s.get_line_edit().add_theme_font_size_override("font_size", 16)
	s.get_line_edit().add_theme_color_override("font_color", WHITE)
	s.get_line_edit().add_theme_stylebox_override("normal", style(Color(0, 0, 0, 0.6), GREEN, 1, 3, 6))
	return s


static func option(items: Array, selected: int = 0) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(str(it))
	if items.size() > 0:
		o.select(clampi(selected, 0, items.size() - 1))
	o.add_theme_font_size_override("font_size", 16)
	o.add_theme_stylebox_override("normal", style(Color(0, 0, 0, 0.6), GREEN, 1, 3, 6))
	o.add_theme_stylebox_override("hover", style(Color(0.1, 0.3, 0.2, 0.6), GREEN, 1, 3, 6))
	o.add_theme_color_override("font_color", WHITE)
	o.get_popup().add_theme_font_size_override("font_size", 16)
	return o


static func row(children: Array, sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	for c in children:
		h.add_child(c)
	return h


static func expand(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


# Toast message at the bottom of the screen.
static func toast(root: Control, text: String, color: Color = GREEN) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(Color(0, 0, 0, 0.88), color, 2, 8, 12))
	var l := label(text, 16, color, false, true)
	l.custom_minimum_size = Vector2(520, 0)
	p.add_child(l)
	root.add_child(p)
	p.z_index = 50
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	p.position.y -= 90
	p.position.x -= 270
	var tw := p.create_tween()
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


# Plain text from BBCode (for PDFs).
static func strip_bb(s: String) -> String:
	var re := RegEx.new()
	re.compile("\\[/?[a-z_]+(=[^\\]]*)?\\]")
	return re.sub(s.replace("[lb]", "<<LB>>"), "", true).replace("<<LB>>", "[")
