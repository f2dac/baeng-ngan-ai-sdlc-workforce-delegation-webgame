# Procedural 2D cartoon (manga-ish) avatar. Original art drawn with primitives — no image assets.
# hood = true draws the hooded Controller with glowing eyes and a laptop.
extends Control

var seed_value: int = 1
var hood: bool = false
var accent: Color = Color("39ff88")
var speed_lines: bool = false
var animate: bool = true

var _t := 0.0
var _skin: Color
var _hair: Color
var _iris: Color
var _shirt: Color
var _hair_style := 0
var _acc_type := 0
var _mouth := 0


const Chars = preload("res://scripts/characters.gd")

var char_index: int = -1
var unknown: bool = false   # draws a "?" silhouette (character not chosen yet)


func setup(seed_v: int, is_hood: bool = false, acc: Color = Color("39ff88"), lines: bool = false) -> void:
	seed_value = seed_v
	hood = is_hood
	accent = acc
	speed_lines = lines
	_gen()
	queue_redraw()


# Draw one of the selectable characters (see characters.gd).
func setup_char(idx: int, acc: Color = Color("39ff88"), lines: bool = false) -> void:
	char_index = idx
	unknown = false
	setup(1000 + idx * 31, false, acc, lines)


# Draw a team member: their chosen character, or a "?" silhouette if they have not picked one yet.
func setup_member(m: Dictionary, acc: Color = Color("39ff88"), lines: bool = false) -> void:
	var ci := int(m.get("char", -1))
	if ci >= 0:
		setup_char(ci, acc, lines)
	else:
		char_index = -1
		unknown = true
		setup(int(m.get("seed", 1)), false, acc, lines)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gen()
	_t = float(seed_value % 100) * 0.37


func _gen() -> void:
	if char_index >= 0 and char_index < Chars.CHARS.size():
		var c: Dictionary = Chars.CHARS[char_index]
		_skin = Color(c["skin"])
		_hair = Color(c["hair"])
		_iris = Color(c["iris"])
		_shirt = Color(c["shirt"])
		_hair_style = int(c["hair_style"])
		_acc_type = int(c["acc"])
		_mouth = int(c["mouth"])
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var skins := [Color("ffe0bd"), Color("f1c27d"), Color("e0ac69"), Color("c68642"), Color("ffdbac"), Color("f5d0b0")]
	var hairs := [Color("1b1b2f"), Color("3d2314"), Color("6b3e26"), Color("e8c07d"), Color("ff6fb5"), Color("4dd0e1"), Color("9b5de5"), Color("f4f1de"), Color("2b2d42")]
	var irises := [Color("39ff88"), Color("4dd0e1"), Color("ffd166"), Color("ff3ea5"), Color("7aa2ff"), Color("8d6e63")]
	var shirts := [Color("2b2d42"), Color("1d3557"), Color("3a0ca3"), Color("264653"), Color("6a040f"), Color("14213d")]
	_skin = skins[rng.randi() % skins.size()]
	_hair = hairs[rng.randi() % hairs.size()]
	_iris = irises[rng.randi() % irises.size()]
	_shirt = shirts[rng.randi() % shirts.size()]
	_hair_style = rng.randi() % 5
	_acc_type = rng.randi() % 4
	_mouth = rng.randi() % 3


func _process(delta: float) -> void:
	if animate and is_visible_in_tree():
		_t += delta
		queue_redraw()


func _ell(c: Vector2, rx: float, ry: float, col: Color, rot: float = 0.0, n: int = 28) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	draw_colored_polygon(pts, col)


func _hair_cap(hc: Vector2, r: float, col: Color, spikes: int, spike_len: float) -> void:
	# arc over the top that ends exactly on the fringe line y0, then a zig-zag fringe back (a simple polygon)
	var pts := PackedVector2Array()
	var y0 := hc.y - r * 0.12
	var d := asin(0.12 / 1.12)
	for i in 21:
		var a := PI + d + (PI - 2.0 * d) * i / 20.0
		pts.append(hc + Vector2(cos(a) * r * 1.1, sin(a) * r * 1.12))
	var half_w := r * 1.1 * cos(d)
	var total := spikes * 2
	for k in range(1, total):
		var x := hc.x + half_w - (2.0 * half_w) * k / float(total)
		var y := y0 + (spike_len if k % 2 == 1 else 0.0)
		pts.append(Vector2(x, y))
	draw_colored_polygon(pts, col)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 4.0:
		return
	var bob := sin(_t * 2.0) * s * 0.008
	var c := Vector2(size.x * 0.5, size.y * 0.5 + bob)
	if speed_lines:
		_draw_speed_lines(c, s)
	if hood:
		_draw_hood(c, s)
	elif unknown:
		_draw_unknown(c, s)
	else:
		_draw_intern(c, s)


func _draw_unknown(c: Vector2, s: float) -> void:
	var col := Color(accent.r, accent.g, accent.b, 0.35)
	var head_c := c + Vector2(0, -s * 0.08)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s * 0.34, s * 0.5), c + Vector2(-s * 0.3, s * 0.26), c + Vector2(-s * 0.16, s * 0.17),
		c + Vector2(s * 0.16, s * 0.17), c + Vector2(s * 0.3, s * 0.26), c + Vector2(s * 0.34, s * 0.5)]), col)
	_ell(head_c, s * 0.2, s * 0.21, col)
	var f: Font = ThemeDB.fallback_font
	var fs := int(s * 0.26)
	draw_string(f, head_c + Vector2(-s * 0.2, fs * 0.36), "?", HORIZONTAL_ALIGNMENT_CENTER, s * 0.4, fs, accent)


func _draw_speed_lines(c: Vector2, s: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var phase := int(_t * 12.0)
	for i in 48:
		var a := TAU * i / 48.0 + rng.randf() * 0.05
		var r0 := s * (0.42 + rng.randf() * 0.1)
		var r1 := s * 0.9
		var on := ((i + phase) % 3) != 0
		if on:
			draw_line(c + Vector2(cos(a), sin(a)) * r0, c + Vector2(cos(a), sin(a)) * r1, Color(accent.r, accent.g, accent.b, 0.22), 2.0)


func _draw_intern(c: Vector2, s: float) -> void:
	var head_c := c + Vector2(0, -s * 0.08)
	var r := s * 0.2
	# long hair back layer
	if _hair_style == 1:
		draw_rect(Rect2(head_c + Vector2(-r * 1.08, -r * 0.2), Vector2(r * 2.16, r * 1.7)), _hair)
	# body / shirt
	var body := PackedVector2Array([
		c + Vector2(-s * 0.34, s * 0.5), c + Vector2(-s * 0.3, s * 0.26),
		c + Vector2(-s * 0.16, s * 0.17), c + Vector2(s * 0.16, s * 0.17),
		c + Vector2(s * 0.3, s * 0.26), c + Vector2(s * 0.34, s * 0.5)])
	draw_colored_polygon(body, _shirt)
	# hoodie strings / collar in accent color
	draw_line(c + Vector2(-s * 0.06, s * 0.19), c + Vector2(-s * 0.05, s * 0.33), accent, 3.0)
	draw_line(c + Vector2(s * 0.06, s * 0.19), c + Vector2(s * 0.05, s * 0.33), accent, 3.0)
	# chest badge "</>"
	draw_rect(Rect2(c + Vector2(s * 0.12, s * 0.3), Vector2(s * 0.1, s * 0.06)), accent)
	draw_rect(Rect2(c + Vector2(s * 0.13, s * 0.31), Vector2(s * 0.08, s * 0.04)), _shirt.darkened(0.3))
	# neck + head
	draw_rect(Rect2(c + Vector2(-s * 0.05, s * 0.08), Vector2(s * 0.1, s * 0.11)), _skin.darkened(0.12))
	_ell(head_c, r, r * 1.05, _skin)
	# ears
	_ell(head_c + Vector2(-r * 0.98, r * 0.1), r * 0.14, r * 0.2, _skin.darkened(0.05))
	_ell(head_c + Vector2(r * 0.98, r * 0.1), r * 0.14, r * 0.2, _skin.darkened(0.05))
	# hair front
	match _hair_style:
		0:
			_hair_cap(head_c, r, _hair, 4, r * 0.32)
		1:
			_hair_cap(head_c, r, _hair, 5, r * 0.25)
		2:
			_hair_cap(head_c, r, _hair, 3, r * 0.3)
			for i in 5:
				var x := -r * 0.8 + i * r * 0.4
				draw_colored_polygon(PackedVector2Array([
					head_c + Vector2(x - r * 0.2, -r * 0.8), head_c + Vector2(x + r * 0.2, -r * 0.8),
					head_c + Vector2(x + r * 0.05, -r * 1.45)]), _hair)
		3:
			_hair_cap(head_c, r, _hair, 4, r * 0.22)
			_ell(head_c + Vector2(0, -r * 1.15), r * 0.38, r * 0.32, _hair)
		_:
			_hair_cap(head_c, r, _hair, 2, r * 0.5)
			draw_colored_polygon(PackedVector2Array([
				head_c + Vector2(-r * 1.1, -r * 0.2), head_c + Vector2(r * 0.3, -r * 1.1),
				head_c + Vector2(r * 1.1, -r * 0.5), head_c + Vector2(-r * 0.2, -r * 0.5)]), _hair)
	# eyes (big manga eyes) with blink
	var blink := 0.12 if fmod(_t + float(seed_value % 7), 4.2) < 0.13 else 1.0
	for side in [-1.0, 1.0]:
		var ec := head_c + Vector2(side * r * 0.4, r * 0.12)
		_ell(ec, r * 0.22, r * 0.27 * blink, Color.WHITE)
		if blink > 0.5:
			_ell(ec + Vector2(0, r * 0.03), r * 0.15, r * 0.2, _iris)
			_ell(ec + Vector2(0, r * 0.05), r * 0.08, r * 0.11, Color(0.05, 0.05, 0.1))
			_ell(ec + Vector2(-r * 0.06, -r * 0.06), r * 0.05, r * 0.05, Color.WHITE)
		draw_line(ec + Vector2(-r * 0.22, -r * 0.34), ec + Vector2(r * 0.22, -r * 0.4 if side > 0 else -r * 0.28), _hair.darkened(0.3), 3.0)
	# blush
	_ell(head_c + Vector2(-r * 0.6, r * 0.5), r * 0.14, r * 0.07, Color(1, 0.4, 0.5, 0.35))
	_ell(head_c + Vector2(r * 0.6, r * 0.5), r * 0.14, r * 0.07, Color(1, 0.4, 0.5, 0.35))
	# mouth
	var mc := head_c + Vector2(0, r * 0.62)
	match _mouth:
		0:
			draw_arc(mc + Vector2(0, -r * 0.1), r * 0.16, 0.2 * PI, 0.8 * PI, 12, Color(0.3, 0.1, 0.1), 3.0)
		1:
			_ell(mc, r * 0.1, r * 0.08, Color(0.45, 0.1, 0.15))
		_:
			draw_line(mc + Vector2(-r * 0.12, 0), mc + Vector2(r * 0.12, -r * 0.03), Color(0.3, 0.1, 0.1), 3.0)
	# accessory
	match _acc_type:
		1: # glasses
			for side in [-1.0, 1.0]:
				draw_arc(head_c + Vector2(side * r * 0.4, r * 0.12), r * 0.3, 0, TAU, 24, Color(0.1, 0.1, 0.12), 3.0)
			draw_line(head_c + Vector2(-r * 0.1, r * 0.1), head_c + Vector2(r * 0.1, r * 0.1), Color(0.1, 0.1, 0.12), 3.0)
		2: # headphones
			draw_arc(head_c, r * 1.15, PI * 1.05, PI * 1.95, 24, Color(0.12, 0.12, 0.15), 6.0)
			_ell(head_c + Vector2(-r * 1.1, r * 0.1), r * 0.18, r * 0.3, accent.darkened(0.2))
			_ell(head_c + Vector2(r * 1.1, r * 0.1), r * 0.18, r * 0.3, accent.darkened(0.2))
		3: # headband
			draw_line(head_c + Vector2(-r * 1.05, -r * 0.45), head_c + Vector2(r * 1.05, -r * 0.45), accent, 5.0)
		_:
			pass


func _draw_hood(c: Vector2, s: float) -> void:
	var head_c := c + Vector2(0, -s * 0.1)
	var r := s * 0.24
	var cloak := Color(0.07, 0.08, 0.09)
	# cloak body
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s * 0.42, s * 0.5), c + Vector2(-s * 0.3, s * 0.12),
		head_c + Vector2(-r * 1.0, -r * 0.2), head_c + Vector2(0, -r * 1.35),
		head_c + Vector2(r * 1.0, -r * 0.2), c + Vector2(s * 0.3, s * 0.12),
		c + Vector2(s * 0.42, s * 0.5)]), cloak)
	# hood outline highlight
	draw_arc(head_c + Vector2(0, r * 0.05), r * 1.02, PI * 1.08, PI * 1.92, 24, accent.darkened(0.55), 3.0)
	# face opening (shadow)
	_ell(head_c + Vector2(0, r * 0.15), r * 0.72, r * 0.82, Color(0.01, 0.01, 0.015))
	# glowing eyes with blink
	var blink := 0.15 if fmod(_t, 3.7) < 0.12 else 1.0
	for side in [-1.0, 1.0]:
		var ec := head_c + Vector2(side * r * 0.3, r * 0.1)
		var rot: float = -side * 0.25
		for g in 4:
			var k := 4 - g
			_ell(ec, r * (0.12 + k * 0.05), r * (0.05 + k * 0.03) * blink, Color(accent.r, accent.g, accent.b, 0.08), rot)
		_ell(ec, r * 0.13, r * 0.045 * blink, accent.lightened(0.4), rot)
	# laptop
	var lp := c + Vector2(0, s * 0.36)
	draw_colored_polygon(PackedVector2Array([
		lp + Vector2(-s * 0.26, -s * 0.16), lp + Vector2(s * 0.26, -s * 0.16),
		lp + Vector2(s * 0.22, s * 0.04), lp + Vector2(-s * 0.22, s * 0.04)]), Color(0.16, 0.17, 0.19))
	draw_rect(Rect2(lp + Vector2(-s * 0.3, s * 0.04), Vector2(s * 0.6, s * 0.035)), Color(0.25, 0.26, 0.28))
	# glowing logo + code reflection
	_ell(lp + Vector2(0, -s * 0.06), s * 0.025, s * 0.025, accent)
	var scan := fmod(_t * 0.8, 1.0)
	for i in 4:
		var w := s * (0.08 + fmod(float(i * 37 + seed_value), 7.0) * 0.015)
		draw_line(head_c + Vector2(-r * 0.4, r * (0.55 + i * 0.09)), head_c + Vector2(-r * 0.4 + w, r * (0.55 + i * 0.09)), Color(accent.r, accent.g, accent.b, 0.25 + 0.3 * float(abs(scan - i * 0.25) < 0.2)), 2.0)
