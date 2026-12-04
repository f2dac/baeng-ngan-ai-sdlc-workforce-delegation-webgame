# Autoload "Fx": neon glow on every button in the game while the mouse is over it.
# Works for any Button that enters the tree (UI.button, CheckButton, OptionButton, flat link buttons, ...),
# so no page has to opt in. The glow colour is the button's own accent (border or font colour).
extends Node

const META := "_neon"


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is Button and not n.has_meta(META):
		n.set_meta(META, true)
		# wait until the page has set its theme overrides
		n.ready.connect(_setup.bind(n), CONNECT_ONE_SHOT)


func _accent(b: Button) -> Color:
	for s in ["normal", "hover"]:
		var sb := b.get_theme_stylebox(s)
		if sb is StyleBoxFlat and (sb as StyleBoxFlat).border_width_left > 0:
			return (sb as StyleBoxFlat).border_color
	if b.has_theme_color_override("font_color"):
		return b.get_theme_color("font_color")
	return Color("39ff88")


func _setup(b: Button) -> void:
	if not is_instance_valid(b):
		return
	var c := _accent(b)
	# hover box: brighter border + soft outer glow (the shadow pulses while hovered)
	var hover := b.get_theme_stylebox("hover")
	var glow: StyleBoxFlat = null
	if hover is StyleBoxFlat and not b.flat:
		glow = (hover as StyleBoxFlat).duplicate()
		glow.border_color = c.lightened(0.35)
		# near-opaque dark fill tinted by the accent, so the glow shows only around the edge
		glow.bg_color = Color(c.r * 0.18, c.g * 0.18, c.b * 0.18, 0.94)
		glow.shadow_color = Color(c.r, c.g, c.b, 0.65)
		glow.shadow_size = 10
		glow.shadow_offset = Vector2.ZERO
		b.add_theme_stylebox_override("hover", glow)
	# text glow: a wide, transparent outline in the accent colour, grown on hover
	b.add_theme_color_override("font_outline_color", Color(c.r, c.g, c.b, 0.35))
	b.add_theme_constant_override("outline_size", 0)
	var state := {"tw": null}
	b.mouse_entered.connect(func():
		if not is_instance_valid(b) or b.disabled:
			return
		b.add_theme_constant_override("outline_size", 5)
		if glow:
			if state["tw"]:
				state["tw"].kill()
			var tw := b.create_tween().set_loops()
			tw.tween_property(glow, "shadow_size", 16, 0.45).set_trans(Tween.TRANS_SINE)
			tw.tween_property(glow, "shadow_size", 8, 0.45).set_trans(Tween.TRANS_SINE)
			state["tw"] = tw)
	b.mouse_exited.connect(func():
		if not is_instance_valid(b):
			return
		b.add_theme_constant_override("outline_size", 0)
		if state["tw"]:
			state["tw"].kill()
			state["tw"] = null
		if glow:
			glow.shadow_size = 10)
