# Falling "code rain" with Thai consonants + hex, drawn procedurally.
extends Control

const CHARS := "01กขคงจฉชซญฐณดตถทนบปผพฟภมยรลวศสหอฮ<>/{}[]#$%&ABCDEF"
const FSIZE := 18

var _cols: Array = []
var _font: Font
var _acc := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	resized.connect(_init_cols)
	_init_cols()


func _init_cols() -> void:
	_cols.clear()
	var n := int(size.x / FSIZE) + 1
	for i in n:
		_cols.append({
			"y": randf() * maxf(size.y, 1.0),
			"speed": randf_range(30.0, 140.0),
			"len": randi_range(5, 20),
			"seed": randi() % 1000,
			"on": randf() < 0.55,
		})


func _process(delta: float) -> void:
	# follows Settings > General > Matrix rain live (no page reload needed)
	visible = bool(Config.g("matrixRain", true))
	if not visible:
		return
	for c in _cols:
		c["y"] += c["speed"] * delta
		if c["y"] - c["len"] * FSIZE > size.y:
			c["y"] = 0.0
			c["speed"] = randf_range(30.0, 140.0)
			c["on"] = randf() < 0.55
	_acc += delta
	if _acc > 1.0 / 30.0:
		_acc = 0.0
		queue_redraw()


func _draw() -> void:
	if _font == null:
		return
	var nchar := CHARS.length()
	for i in _cols.size():
		var c: Dictionary = _cols[i]
		if not c["on"]:
			continue
		var head_row := int(c["y"] / FSIZE)
		for k in int(c["len"]):
			var y: float = c["y"] - k * FSIZE
			if y < 0.0 or y > size.y + FSIZE:
				continue
			var ch := CHARS[posmod(int(c["seed"]) + (head_row - k) * 7, nchar)]
			var a := (1.0 - float(k) / float(c["len"])) * 0.30
			var col := Color(0.75, 1.0, 0.85, 0.55) if k == 0 else Color(0.2, 1.0, 0.5, a)
			draw_string(_font, Vector2(i * FSIZE, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FSIZE, col)
