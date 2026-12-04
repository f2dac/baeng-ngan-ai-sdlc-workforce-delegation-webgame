# THE REFERENCE: every source behind the game, with owners and links.
extends Control

const UI = preload("res://scripts/ui.gd")
const R = preload("res://scripts/data_roles.gd")


func _ready() -> void:
	UI.decorate(self)
	var root := UI.page(self)
	root.add_child(UI.header(Game.scene_no_reference(), "THE REFERENCE", Loc.t("ref_sub")))
	var p := UI.panel(UI.CYAN)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(p)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(scroll)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.add_theme_font_size_override("normal_font_size", 16)
	rt.add_theme_font_override("bold_font", UI.FONT_BOLD)
	rt.add_theme_color_override("default_color", UI.WHITE)
	rt.meta_clicked.connect(func(meta): OS.shell_open(str(meta)))
	scroll.add_child(rt)

	var s := "[b][color=#ffd166]%s[/color][/b]\n" % Loc.t("methodology")
	s += Loc.t("methodology_text") + "\n"
	s += "[color=#7fbf9a]%s[/color]\n\n" % Loc.t("disclaimer")
	s += "[b][color=#39ff88]%s[/color][/b]\n\n" % Loc.t("sources")
	for rid in R.REFS:
		var ref: Dictionary = R.REFS[rid]
		s += "[b][color=#4dd0e1][lb]%s][/color] %s[/b]\n" % [rid, ref["title"]]
		s += "[color=#ffd166]%s:[/color] %s · %s\n" % [Loc.t("authors"), ref["who"], ref["year"]]
		s += "[color=#ff3ea5][url=%s]%s[/url][/color]\n" % [ref["url"], ref["url"]]
		if Loc.code == "th":
			s += "[color=#7fbf9a]ใช้ในเกม:[/color] %s\n" % ref["use"]
		s += "\n"
	s += "[b][color=#39ff88]%s[/color][/b]\n" % Loc.t("tools_res")
	s += " • Godot Engine (MIT) — [url=https://godotengine.org]godotengine.org[/url]\n"
	s += " • Electron (MIT) — [url=https://www.electronjs.org]electronjs.org[/url]\n"
	s += " • Kanit (Cadson Demak) & Noto Sans / Noto Sans CJK (Google) — SIL Open Font License 1.1\n"
	s += " • flag-icons (MIT) — [url=https://github.com/lipis/flag-icons]github.com/lipis/flag-icons[/url]\n"
	s += " • mammoth (BSD-2), JSZip (MIT), unpdf / pdf.js (Apache-2.0)\n"
	s += " • " + Loc.t("procedural_art") + "\n"
	rt.text = s

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	root.add_child(nav)
	var back := UI.button("<< " + Loc.t("back"), 18, UI.GREEN)
	back.pressed.connect(func(): Game.go_back())
	nav.add_child(back)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(sp)
	var cr_b := UI.button(Loc.t("credits"), 18, UI.PINK)
	cr_b.pressed.connect(func(): Game.goto(Game.SCENE_CREDITS))
	nav.add_child(cr_b)
	var new_b := UI.button(Loc.t("new_game"), 18, UI.PINK)
	new_b.pressed.connect(func():
		Game.reset()
		Game.goto(Game.SCENE_SETUP))
	nav.add_child(new_b)
