# Page title with a looping glitch: "SCENE 01 // THE CONTROLLER".
# Three copies of the text: a pink and a cyan ghost behind (RGB split) and the real text on top.
# Calm most of the time (1 px split, light flicker); every 1.2–3 s a short burst: the ghosts jump apart,
# the text jitters, and a horizontal slice of the title is torn sideways.
extends Control

const FONT_BOLD = preload("res://assets/fonts/Kanit-SemiBold.ttf")

var _main: HBoxContainer
var _pink: HBoxContainer
var _cyan: HBoxContainer
var _slice_clip: Control
var _slice: HBoxContainer
var _wait := 1.5
var _burst := 0.0
var _step := 0.0


func setup(prefix: String, prefix_color: Color, title: String, title_color: Color) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pink = _row(prefix, title, Color(1.0, 0.24, 0.65, 0.75), Color(1.0, 0.24, 0.65, 0.75))
	_cyan = _row(prefix, title, Color(0.3, 0.9, 1.0, 0.75), Color(0.3, 0.9, 1.0, 0.75))
	_main = _row(prefix, title, prefix_color, title_color)
	add_child(_pink)
	add_child(_cyan)
	add_child(_main)
	_slice_clip = Control.new()
	_slice_clip.clip_contents = true
	_slice_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slice_clip.visible = false
	_slice = _row(prefix, title, prefix_color.lightened(0.3), title_color.lightened(0.3))
	_slice_clip.add_child(_slice)
	add_child(_slice_clip)
	_main.minimum_size_changed.connect(update_minimum_size)
	_wait = randf_range(0.6, 2.0)


func _row(prefix: String, title: String, pc: Color, tc: Color) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := _label(prefix, 22, pc)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(p)
	var t := _label(title, 30, tc)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(t)
	return hb


func _label(text: String, fsize: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", FONT_BOLD)
	return l


func _get_minimum_size() -> Vector2:
	return _main.get_combined_minimum_size() if _main else Vector2.ZERO


func _place(n: Control, off: Vector2) -> void:
	n.size = _main.get_combined_minimum_size()
	n.position = Vector2(0, (size.y - n.size.y) * 0.5) + off


func _process(delta: float) -> void:
	if _main == null:
		return
	if _burst > 0.0:
		_burst -= delta
		_step -= delta
		if _step <= 0.0:
			_step = 0.045
			var k := randf_range(2.0, 7.0)
			_place(_pink, Vector2(-k, randf_range(-2, 2)))
			_place(_cyan, Vector2(k, randf_range(-2, 2)))
			_place(_main, Vector2(randf_range(-3, 3), 0))
			_main.modulate = Color(1, 1, 1, randf_range(0.55, 1.0))
			# torn slice: a thin band of the title shifted sideways
			var h := _main.get_combined_minimum_size()
			var band := randf_range(4.0, h.y * 0.45)
			var y := randf_range(0.0, h.y - band)
			_slice_clip.visible = randf() < 0.8
			_slice_clip.position = Vector2(randf_range(-14, 14), (size.y - h.y) * 0.5 + y)
			_slice_clip.size = Vector2(h.x + 30, band)
			_slice.size = h
			_slice.position = Vector2(0, -y)
		if _burst <= 0.0:
			_slice_clip.visible = false
			_main.modulate = Color.WHITE
			_wait = randf_range(1.2, 3.0)
	else:
		_wait -= delta
		# calm state: a small RGB split that breathes
		var s := 1.0 + sin(Time.get_ticks_msec() * 0.004) * 0.6
		_place(_pink, Vector2(-s, 0))
		_place(_cyan, Vector2(s, 0))
		_place(_main, Vector2.ZERO)
		if _wait <= 0.0:
			_burst = randf_range(0.18, 0.4)
			_step = 0.0
