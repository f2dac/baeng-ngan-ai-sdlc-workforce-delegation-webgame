# Date picker: a button showing YYYY-MM-DD that opens a month calendar (prev/next month, today, click a day).
extends Button

signal date_changed(value: String)

const UI = preload("res://scripts/ui.gd")

var value := ""
var _popup: PopupPanel
var _title: Label
var _grid: GridContainer
var _y := 2026
var _m := 1


func _ready() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_theme_font_size_override("font_size", 16)
	add_theme_stylebox_override("normal", UI.style(Color(0, 0, 0, 0.6), UI.DIM.darkened(0.3), 1, 3, 6))
	add_theme_stylebox_override("hover", UI.style(Color(0.1, 0.3, 0.2, 0.6), UI.GREEN, 1, 3, 6))
	add_theme_stylebox_override("pressed", UI.style(Color(0.1, 0.3, 0.2, 0.8), UI.GREEN, 2, 3, 6))
	add_theme_color_override("font_color", UI.WHITE)
	custom_minimum_size.y = 36
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UI.style(Color(0.02, 0.06, 0.04, 0.98), UI.GREEN, 2, 6, 10))
	add_child(_popup)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_popup.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var prev := UI.button("<", 16, UI.CYAN)
	prev.pressed.connect(func(): _shift(-1))
	head.add_child(prev)
	_title = UI.label("", 17, UI.GREEN, true)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var nxt := UI.button(">", 16, UI.CYAN)
	nxt.pressed.connect(func(): _shift(1))
	head.add_child(nxt)
	_grid = GridContainer.new()
	_grid.columns = 7
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(_grid)
	var today := UI.button(Loc.t("today"), 14, UI.YELLOW)
	today.pressed.connect(func(): _pick(Game.today_str()))
	v.add_child(today)
	pressed.connect(_open)
	set_value(value)


func set_value(v: String) -> void:
	value = v
	text = "[ " + v + " ]"


func _open() -> void:
	var d := Game.parse_date(value)
	if d < 0:
		d = Game.parse_date(Game.today_str())
	var s := Game.date_str(d)
	_y = s.substr(0, 4).to_int()
	_m = s.substr(5, 2).to_int()
	_render()
	var r := get_global_rect()
	_popup.popup(Rect2i(int(r.position.x), int(r.position.y + r.size.y), 330, 330))


func _shift(k: int) -> void:
	_m += k
	if _m < 1:
		_m = 12
		_y -= 1
	elif _m > 12:
		_m = 1
		_y += 1
	_render()


func _render() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_title.text = "%04d-%02d" % [_y, _m]
	for w in ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]:
		var l := UI.label(w, 12, UI.DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(40, 0)
		_grid.add_child(l)
	var first := Game.parse_date("%04d-%02d-01" % [_y, _m])
	var wd: int = (first + 3) % 7   # 1970-01-01 was a Thursday → Monday = 0
	for i in wd:
		_grid.add_child(Control.new())
	var today := Game.today_str()
	for day in range(1, 32):
		var s := "%04d-%02d-%02d" % [_y, _m, day]
		if Game.parse_date(s) < 0:
			break
		var col := UI.PINK if s == value else (UI.YELLOW if s == today else UI.GREEN)
		var b := UI.button(str(day), 14, col)
		b.custom_minimum_size = Vector2(40, 34)
		b.pressed.connect(func(): _pick(s))
		_grid.add_child(b)


func _pick(s: String) -> void:
	set_value(s)
	_popup.hide()
	date_changed.emit(s)
