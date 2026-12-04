# CREDITS: who made the game and who sponsors it.
extends Control

const UI = preload("res://scripts/ui.gd")
const Avatar = preload("res://scripts/avatar.gd")
const StackInfo = preload("res://scripts/stack_info.gd")


func _ready() -> void:
	UI.decorate(self)
	var root := UI.page(self)
	root.add_child(UI.header(0, "CREDITS", Loc.t("credits")))
	var p := UI.panel(UI.PINK)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var av := Avatar.new()
	av.setup(1337, true, UI.PINK, true)
	av.custom_minimum_size = Vector2(0, 100)
	v.add_child(av)
	v.add_child(_center(UI.label("Made wit' love", 30, UI.PINK, true)))
	v.add_child(_center(UI.label("by @f2dac (aKushmaneWitDaProoze)", 20, UI.WHITE, true)))
	v.add_child(_link("https://github.com/f2dac", UI.CYAN))
	v.add_child(UI.spacer(4))
	v.add_child(_center(UI.label("Sponsors by A.I. MACHINE CO., LTD.", 20, UI.YELLOW, true)))
	v.add_child(_link("https://www.aimachine.co.th/", UI.CYAN))
	# built with (versions) and open-source licenses, as badges like the README
	v.add_child(UI.spacer(4))
	v.add_child(_center(UI.label(Loc.t("about_stack"), 15, UI.DIM, true)))
	var st := UI.badges(StackInfo.STACK)
	st.alignment = FlowContainer.ALIGNMENT_CENTER
	v.add_child(st)
	v.add_child(_center(UI.label(Loc.t("about_licenses"), 15, UI.DIM, true)))
	var li := UI.badges(StackInfo.LICENSES)
	li.alignment = FlowContainer.ALIGNMENT_CENTER
	v.add_child(li)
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
	var b := UI.button(url, 16, color)
	b.flat = true
	b.pressed.connect(func(): OS.shell_open(url))
	var c := CenterContainer.new()
	c.add_child(b)
	return c
