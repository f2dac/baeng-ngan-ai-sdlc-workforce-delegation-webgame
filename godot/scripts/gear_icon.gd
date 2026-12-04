# Small cog drawn with primitives (no icon font needed), used by the header's Settings button.
extends Control

var color := Color("39ff88")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) * 0.30
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector2(cos(a), sin(a))
		var n := Vector2(-d.y, d.x)
		var p0 := c + d * r * 0.8
		var p1 := c + d * r * 1.42
		draw_colored_polygon(PackedVector2Array([p0 + n * r * 0.26, p1 + n * r * 0.2, p1 - n * r * 0.2, p0 - n * r * 0.26]), color)
	draw_circle(c, r, color)
	draw_circle(c, r * 0.45, Color("040906"))
