# Small chart widgets drawn with Godot's 2D API (no plugins): radar, horizontal bars, stacked bars,
# heatmap, timeline (Gantt) and team composition. Use as Charts.Radar.new(), Charts.Bars.new(), …
extends RefCounted

const GREEN := Color("39ff88")
const DIM := Color("7fbf9a")
const WHITE := Color("f2fff6")
const GRID := Color(0.5, 1.0, 0.7, 0.16)
const PINK := Color("ff3ea5")
const YELLOW := Color("ffd166")


static func _font(c: Control) -> Font:
	return c.get_theme_font("font", "Label")


# ── Radar: one value (0..100) per axis ──
class Radar extends Control:
	var labels: Array = []
	var values: Array = []
	var color: Color = Color("39ff88")
	var highlight: int = -1
	var title: String = ""
	var _grow := 0.0

	func _ready() -> void:
		var tw := create_tween()
		tw.tween_method(_set_grow, 0.0, 1.0, 0.7)

	func _set_grow(x: float) -> void:
		_grow = x
		queue_redraw()

	func _draw() -> void:
		var f: Font = get_theme_font("font", "Label")
		var n := labels.size()
		if n < 3:
			return
		var top := 22.0 if title != "" else 0.0
		if title != "":
			draw_string(f, Vector2(0, 16), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, DIM)
		var c := Vector2(size.x * 0.5, top + (size.y - top) * 0.5)
		var r := minf(size.x * 0.5 - 95.0, (size.y - top) * 0.5 - 22.0)
		if r < 20.0:
			return
		for ring in [0.25, 0.5, 0.75, 1.0]:
			var pts := PackedVector2Array()
			for i in n + 1:
				var a := -PI / 2.0 + TAU * (i % n) / float(n)
				pts.append(c + Vector2(cos(a), sin(a)) * r * ring)
			draw_polyline(pts, GRID, 1.0)
		var poly := PackedVector2Array()
		for i in n:
			var a := -PI / 2.0 + TAU * i / float(n)
			var dir := Vector2(cos(a), sin(a))
			draw_line(c, c + dir * r, GRID, 1.0)
			var v: float = clampf(float(values[i]) / 100.0, 0.0, 1.0) * _grow
			poly.append(c + dir * r * maxf(v, 0.02))
			var lp := c + dir * (r + 14.0)
			var col := WHITE if i == highlight else DIM
			var txt := "%s %d" % [labels[i], int(round(float(values[i])))]
			var w := 130.0
			var x := lp.x - w * 0.5
			var align := HORIZONTAL_ALIGNMENT_CENTER
			if dir.x > 0.3:
				x = lp.x
				align = HORIZONTAL_ALIGNMENT_LEFT
			elif dir.x < -0.3:
				x = lp.x - w
				align = HORIZONTAL_ALIGNMENT_RIGHT
			x = clampf(x, 0.0, size.x - w)
			draw_string(f, Vector2(x, lp.y + 5.0), txt, align, w, 12 if i != highlight else 13, col)
		draw_colored_polygon(poly, Color(color.r, color.g, color.b, 0.28))
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, color, 2.0)
		for i in n:
			draw_circle(poly[i], 5.0 if i == highlight else 2.5, WHITE if i == highlight else color)


# ── Bars: horizontal bars, rows = [{label, value 0..100, color, tag?}] ──
class Bars extends Control:
	var rows: Array = []
	var label_w: float = 170.0
	var row_h: float = 24.0
	var _grow := 0.0

	func _ready() -> void:
		custom_minimum_size.y = rows.size() * row_h + 4.0
		var tw := create_tween()
		tw.tween_method(_set_grow, 0.0, 1.0, 0.6)

	func _set_grow(x: float) -> void:
		_grow = x
		queue_redraw()

	func _draw() -> void:
		var f: Font = get_theme_font("font", "Label")
		var bw := size.x - label_w - 54.0
		for i in rows.size():
			var row: Dictionary = rows[i]
			var y := i * row_h
			var col: Color = row.get("color", GREEN)
			draw_string(f, Vector2(0, y + row_h * 0.7), str(row["label"]), HORIZONTAL_ALIGNMENT_LEFT, label_w - 6.0, 13, WHITE if row.get("strong", false) else DIM)
			draw_rect(Rect2(label_w, y + 5.0, bw, row_h - 10.0), Color(0, 0, 0, 0.5))
			var v: float = clampf(float(row["value"]) / 100.0, 0.0, 1.0) * _grow
			draw_rect(Rect2(label_w, y + 5.0, bw * v, row_h - 10.0), col)
			if row.get("strong", false):
				draw_rect(Rect2(label_w - 1.0, y + 4.0, bw + 2.0, row_h - 8.0), WHITE, false, 1.0)
			draw_string(f, Vector2(label_w + bw + 6.0, y + row_h * 0.7), "%d%%" % int(round(float(row["value"]))), HORIZONTAL_ALIGNMENT_LEFT, 48.0, 13, col)


# ── Stacked: rows = [{label, segs: [[value, color]], total}] where segs add up to total (0..100) ──
class Stacked extends Control:
	var rows: Array = []
	var legend: Array = []   # [[text, color]]
	var label_w: float = 150.0
	var row_h: float = 24.0

	func _ready() -> void:
		custom_minimum_size.y = rows.size() * row_h + 26.0

	func _draw() -> void:
		var f: Font = get_theme_font("font", "Label")
		var bw := size.x - label_w - 54.0
		var lx := label_w
		for lg in legend:
			draw_rect(Rect2(lx, 6.0, 10.0, 10.0), lg[1])
			draw_string(f, Vector2(lx + 14.0, 15.0), lg[0], HORIZONTAL_ALIGNMENT_LEFT, 200.0, 12, DIM)
			lx += 14.0 + f.get_string_size(lg[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0
		for i in rows.size():
			var row: Dictionary = rows[i]
			var y := 24.0 + i * row_h
			draw_string(f, Vector2(0, y + row_h * 0.7), str(row["label"]), HORIZONTAL_ALIGNMENT_LEFT, label_w - 6.0, 13, WHITE)
			draw_rect(Rect2(label_w, y + 5.0, bw, row_h - 10.0), Color(0, 0, 0, 0.5))
			var x := label_w
			for sg in row["segs"]:
				var w: float = bw * clampf(float(sg[0]) / 100.0, 0.0, 1.0)
				draw_rect(Rect2(x, y + 5.0, w, row_h - 10.0), sg[1])
				x += w
			draw_string(f, Vector2(label_w + bw + 6.0, y + row_h * 0.7), "%d%%" % int(round(float(row["total"]))), HORIZONTAL_ALIGNMENT_LEFT, 48.0, 13, GREEN)


# ── Heatmap: rows (members) × cols (roles), values 0..100, marked = assigned cell per row ──
class Heatmap extends Control:
	var row_labels: Array = []
	var col_labels: Array = []
	var col_colors: Array = []
	var values: Array = []   # [row][col]
	var marked: Array = []   # col index per row
	var label_w: float = 120.0
	var head_h: float = 58.0
	var row_h: float = 26.0

	func _ready() -> void:
		custom_minimum_size.y = head_h + row_labels.size() * row_h + 4.0

	func _draw() -> void:
		var f: Font = get_theme_font("font", "Label")
		var nc := col_labels.size()
		if nc == 0:
			return
		var cw := (size.x - label_w) / float(nc)
		for j in nc:
			var col: Color = col_colors[j] if j < col_colors.size() else DIM
			draw_string(f, Vector2(label_w + j * cw, head_h - 30.0), str(col_labels[j]), HORIZONTAL_ALIGNMENT_CENTER, cw, 12, col)
			draw_rect(Rect2(label_w + j * cw + 4.0, head_h - 16.0, cw - 8.0, 4.0), col)
		for i in row_labels.size():
			var y := head_h + i * row_h
			draw_string(f, Vector2(0, y + row_h * 0.7), str(row_labels[i]), HORIZONTAL_ALIGNMENT_LEFT, label_w - 6.0, 13, WHITE)
			for j in nc:
				var v: float = clampf(float(values[i][j]) / 100.0, 0.0, 1.0)
				var base := Color(0.02, 0.08, 0.05)
				var hot: Color = col_colors[j] if j < col_colors.size() else GREEN
				var cell := Rect2(label_w + j * cw + 2.0, y + 2.0, cw - 4.0, row_h - 4.0)
				draw_rect(cell, base.lerp(hot, 0.15 + v * 0.75))
				draw_string(f, Vector2(cell.position.x, y + row_h * 0.7), str(int(round(v * 100.0))), HORIZONTAL_ALIGNMENT_CENTER, cell.size.x, 12, Color(0, 0, 0, 0.85) if v > 0.55 else WHITE)
				if i < marked.size() and int(marked[i]) == j:
					draw_rect(cell.grow(1.0), WHITE, false, 2.0)


# ── Timeline (Gantt): rows = [{label, start, end, color}] in day numbers, today = day number ──
class Timeline extends Control:
	var rows: Array = []
	var today: int = 0
	var label_w: float = 120.0
	var row_h: float = 22.0
	var date_fn: Callable

	func _ready() -> void:
		custom_minimum_size.y = rows.size() * row_h + 56.0

	func _draw() -> void:
		var f: Font = get_theme_font("font", "Label")
		if rows.is_empty():
			return
		var lo := today
		var hi := today
		for r in rows:
			lo = mini(lo, int(r["start"]))
			hi = maxi(hi, int(r["end"]))
		hi = maxi(hi, lo + 1)
		var w := size.x - label_w - 10.0
		var xof := func(d: int) -> float: return label_w + w * float(d - lo) / float(hi - lo)
		# overlap window where everyone is present
		var all_s := -1000000000
		var all_e := 1000000000
		for r in rows:
			all_s = maxi(all_s, int(r["start"]))
			all_e = mini(all_e, int(r["end"]))
		var h := rows.size() * row_h
		if all_e > all_s:
			draw_rect(Rect2(xof.call(all_s), 0, xof.call(all_e) - xof.call(all_s), h), Color(0.22, 1.0, 0.53, 0.16))
			draw_rect(Rect2(xof.call(all_s), 0, xof.call(all_e) - xof.call(all_s), h), Color(0.22, 1.0, 0.53, 0.5), false, 1.0)
		for i in rows.size():
			var r: Dictionary = rows[i]
			var y := i * row_h
			draw_string(f, Vector2(0, y + row_h * 0.72), str(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, label_w - 6.0, 13, WHITE)
			var x0: float = xof.call(int(r["start"]))
			var x1: float = xof.call(int(r["end"]))
			var col: Color = r.get("color", GREEN)
			draw_rect(Rect2(x0, y + 5.0, maxf(2.0, x1 - x0), row_h - 10.0), Color(col.r, col.g, col.b, 0.75))
		var tx: float = xof.call(today)
		draw_line(Vector2(tx, -2.0), Vector2(tx, h + 4.0), PINK, 2.0)
		if date_fn.is_valid():
			draw_string(f, Vector2(label_w, h + 20.0), date_fn.call(lo), HORIZONTAL_ALIGNMENT_LEFT, 120.0, 12, DIM)
			draw_string(f, Vector2(size.x - 130.0, h + 20.0), date_fn.call(hi), HORIZONTAL_ALIGNMENT_RIGHT, 120.0, 12, DIM)
			draw_string(f, Vector2(tx - 60.0, h + 34.0), Loc.t("today") + " " + date_fn.call(today), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, PINK)
		if all_e > all_s:
			draw_string(f, Vector2(label_w, h + 50.0), Loc.t("overlap_legend", [all_e - all_s]), HORIZONTAL_ALIGNMENT_LEFT, 320.0, 12, GREEN)


# ── Composition: rows = [{label, color, min, max, have}] → boxes per slot ──
class Composition extends Control:
	var rows: Array = []
	var label_w: float = 210.0
	var row_h: float = 30.0

	func _ready() -> void:
		custom_minimum_size.y = rows.size() * row_h + 4.0

	func _draw() -> void:
		var f: Font = get_theme_font("font", "Label")
		var box := row_h - 8.0
		for i in rows.size():
			var r: Dictionary = rows[i]
			var y := i * row_h
			var col: Color = r["color"]
			draw_string(f, Vector2(0, y + row_h * 0.68), str(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, label_w - 6.0, 13, WHITE)
			var mx := int(r["max"])
			var mn := int(r["min"])
			var have := int(r["have"])
			for k in mx:
				var rect := Rect2(label_w + k * (box + 6.0), y + 4.0, box, box)
				if k < have:
					draw_rect(rect, col)
				elif k < mn:
					draw_rect(rect, PINK, false, 2.0)
				else:
					draw_rect(rect, Color(col.r, col.g, col.b, 0.35), false, 1.0)
			var status := Loc.t("comp_status", [have, ("%d" % mn) if mn == mx else ("%d–%d" % [mn, mx])])
			var ok := have >= mn
			draw_string(f, Vector2(label_w + 4 * (box + 6.0) + 10.0, y + row_h * 0.68), status + ("" if ok else "  · " + Loc.t("missing")), HORIZONTAL_ALIGNMENT_LEFT, 260.0, 13, DIM if ok else PINK)
