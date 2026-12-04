# CREDITS: who made the game and who sponsors it.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")


func _ready() -> void:
	UI.decorate(self)
	var root := UI.page(self)
	root.add_child(UI.header(0, "CREDITS", Loc.t("credits")))
	var p := UI.panel(UI.PINK)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var av := Avatar.new()
	av.setup(1337, true, UI.PINK, true)
	av.custom_minimum_size = Vector2(0, 200)
	v.add_child(av)
	v.add_child(_center(UI.label("Made wit' love", 34, UI.PINK, true)))
	v.add_child(_center(UI.label("by @f2dac (aKushmaneWitDaProoze)", 24, UI.WHITE, true)))
	v.add_child(_link("https://github.com/f2dac", UI.CYAN))
	v.add_child(UI.spacer(16))
	v.add_child(_center(UI.label("Sponsors by A.I. MACHINE CO., LTD.", 24, UI.YELLOW, true)))
	v.add_child(_link("https://www.aimachine.co.th/", UI.CYAN))
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	root.add_child(nav)
	var back := UI.button("<< " + Loc.t("back"), 18, UI.GREEN)
	back.pressed.connect(func(): Game.go_back())
	nav.add_child(back)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(sp)
	var new_b := UI.button(Loc.t("new_game"), 18, UI.PINK)
	new_b.pressed.connect(func():
		Game.reset()
		Game.goto(Game.SCENE_SETUP))
	nav.add_child(new_b)


func _center(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _link(url: String, color: Color) -> Control:
	var b := UI.button(url, 18, color)
	b.flat = true
	b.pressed.connect(func(): OS.shell_open(url))
	var c := CenterContainer.new()
	c.add_child(b)
	return c
