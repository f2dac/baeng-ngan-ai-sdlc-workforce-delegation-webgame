# Searchable select: a button that opens a filterable list (used for picking an LLM model).
extends Button

signal picked(id: String)

const UI = preload("res://scripts/ui.gd")

var items: Array = []   # [{id, label}]
var value := ""
var placeholder := "—"
var _popup: PopupPanel
var _filter: LineEdit
var _list: ItemList
var _shown: Array = []


func _ready() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	clip_text = true
	add_theme_font_size_override("font_size", 16)
	add_theme_stylebox_override("normal", UI.style(Color(0, 0, 0, 0.6), UI.GREEN, 1, 3, 6))
	add_theme_stylebox_override("hover", UI.style(Color(0.1, 0.3, 0.2, 0.6), UI.GREEN, 1, 3, 6))
	add_theme_stylebox_override("pressed", UI.style(Color(0.1, 0.3, 0.2, 0.8), UI.GREEN, 2, 3, 6))
	add_theme_color_override("font_color", UI.WHITE)
	custom_minimum_size.y = 36
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UI.style(Color(0.02, 0.06, 0.04, 0.98), UI.GREEN, 2, 4, 8))
	add_child(_popup)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_popup.add_child(v)
	_filter = UI.line_edit("", Loc.t("search_model"), 360)
	_filter.text_changed.connect(func(_t): _refresh())
	_filter.text_submitted.connect(func(_t): if _shown.size() > 0: _choose(0))
	v.add_child(_filter)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(460, 300)
	_list.add_theme_font_size_override("font_size", 15)
	_list.add_theme_color_override("font_color", UI.WHITE)
	_list.add_theme_color_override("font_hovered_color", UI.GREEN)
	_list.item_activated.connect(_choose)
	_list.item_clicked.connect(func(i, _p, _b): _choose(i))
	v.add_child(_list)
	pressed.connect(_open)
	_update_text()


func set_items(arr: Array, current: String = "") -> void:
	items = arr
	if current != "":
		value = current
	_update_text()
	if is_inside_tree() and _list:
		_refresh()


func _update_text() -> void:
	var lbl := value
	for it in items:
		if it["id"] == value:
			lbl = it.get("label", value)
	text = ("▼  " + lbl) if lbl != "" else "▼  " + placeholder


func _open() -> void:
	_filter.text = ""
	_refresh()
	var r := get_global_rect()
	_popup.popup(Rect2i(int(r.position.x), int(r.position.y + r.size.y), int(maxf(r.size.x, 480)), 360))
	_filter.grab_focus()


func _refresh() -> void:
	_list.clear()
	_shown.clear()
	var f := _filter.text.strip_edges().to_lower()
	for it in items:
		var lbl: String = it.get("label", it["id"])
		if f == "" or lbl.to_lower().contains(f) or str(it["id"]).to_lower().contains(f):
			_shown.append(it)
			_list.add_item(lbl)
	if _shown.is_empty():
		_list.add_item(Loc.t("no_models"))
		_list.set_item_disabled(0, true)


func _choose(i: int) -> void:
	if i < 0 or i >= _shown.size():
		return
	value = _shown[i]["id"]
	_update_text()
	_popup.hide()
	picked.emit(value)
