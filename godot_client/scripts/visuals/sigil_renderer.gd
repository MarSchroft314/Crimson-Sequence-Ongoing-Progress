class_name OccultSigil
extends Control

@export var sigil_kind: String = "crest"
@export var sigil_id: String = "scarlet_eye"
@export var accent_color: Color = Color("#b89347")
@export var spent: bool = false


func configure(kind: String, id: String, col: Color = Color("#b89347"), is_spent: bool = false) -> void:
	sigil_kind = kind
	sigil_id = id
	accent_color = col
	spent = is_spent
	queue_redraw()


func _draw() -> void:
	var s := size
	if s.x <= 2.0 or s.y <= 2.0:
		return
	var c := s * 0.5
	var r := minf(s.x, s.y) * 0.42
	var col := accent_color if not spent else Color(accent_color.r, accent_color.g, accent_color.b, 0.35)
	var dim := Color(col.r, col.g, col.b, 0.32)

	match sigil_kind:
		"entrance":
			draw_arc(c + Vector2(0, r * 0.1), r * 0.72, PI, TAU, 18, Color("#10b981"), 2.5)
			draw_line(c + Vector2(-r * 0.72, r * 0.1), c + Vector2(-r * 0.72, r * 0.8), Color("#10b981"), 2.5)
			draw_line(c + Vector2(r * 0.72, r * 0.1), c + Vector2(r * 0.72, r * 0.8), Color("#10b981"), 2.5)
			draw_line(c + Vector2(-r * 0.85, r * 0.8), c + Vector2(r * 0.85, r * 0.8), Color("#b89347"), 2.0)
			draw_circle(c + Vector2(0, -r * 0.15), r * 0.16, Color("#10b981"))
		"core":
			draw_circle(c, r * 0.85, Color(0.85, 0.12, 0.18, 0.18))
			draw_arc(c, r * 0.76, 0.0, TAU, 24, Color("#b89347"), 2.0)
			var pts := PackedVector2Array([
				c + Vector2(0, -r * 0.68),
				c + Vector2(r * 0.52, 0),
				c + Vector2(0, r * 0.68),
				c + Vector2(-r * 0.52, 0),
			])
			draw_colored_polygon(pts, Color("#ef4444"))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color("#f3dfb1"), 2.0)
			draw_circle(c, r * 0.2, Color("#fef2f2"))
		"wall":
			var rect := Rect2(c - Vector2(r * 0.88, r * 0.88), Vector2(r * 1.76, r * 1.76))
			draw_rect(rect, Color("#282332"), true)
			draw_rect(rect, Color("#494059"), false, 1.5)
			draw_line(rect.position + Vector2(0, rect.size.y * 0.5), rect.position + Vector2(rect.size.x, rect.size.y * 0.5), Color("#17141d"), 1.5)
			draw_line(rect.position + Vector2(rect.size.x * 0.5, 0), rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5), Color("#17141d"), 1.5)
		"raider":
			draw_circle(c, r * 0.86, Color(0.95, 0.78, 0.35, 0.25))
			var cloak := PackedVector2Array([
				c + Vector2(0, -r * 0.78),
				c + Vector2(r * 0.65, r * 0.62),
				c + Vector2(0, r * 0.38),
				c + Vector2(-r * 0.65, r * 0.62),
			])
			draw_colored_polygon(cloak, Color("#d8b467"))
			draw_polyline(cloak + PackedVector2Array([cloak[0]]), Color("#fff7e2"), 2.0)
			draw_circle(c + Vector2(0, -r * 0.16), r * 0.2, Color("#b91c1c"))
		"guardian":
			_draw_guardian(c, r, col, dim)
		"trap":
			_draw_trap(c, r, col, dim)
		"artifact":
			_draw_artifact(c, r, col, dim)
		"crest", _:
			_draw_crest(c, r, col, dim)


func _draw_crest(c: Vector2, r: float, col: Color, dim: Color) -> void:
	draw_circle(c, r * 0.9, dim)
	draw_arc(c, r * 0.9, 0.0, TAU, 24, col, 2.0)
	match sigil_id:
		"scarlet_eye":
			var eye := PackedVector2Array([
				c + Vector2(-r * 0.75, 0),
				c + Vector2(0, -r * 0.42),
				c + Vector2(r * 0.75, 0),
				c + Vector2(0, r * 0.42),
			])
			draw_polyline(eye + PackedVector2Array([eye[0]]), col, 2.0)
			draw_circle(c, r * 0.24, Color("#ef4444"))
			draw_line(c + Vector2(0, -r * 0.18), c + Vector2(0, r * 0.18), Color.BLACK, 2.0)
		"clockwork_key":
			draw_arc(c + Vector2(0, -r * 0.3), r * 0.28, 0.0, TAU, 16, col, 2.0)
			draw_line(c + Vector2(0, -r * 0.02), c + Vector2(0, r * 0.62), col, 2.5)
			draw_line(c + Vector2(0, r * 0.38), c + Vector2(r * 0.28, r * 0.38), col, 2.0)
			draw_line(c + Vector2(0, r * 0.56), c + Vector2(r * 0.22, r * 0.56), col, 2.0)
		"shattered_mirror":
			var diamond := PackedVector2Array([
				c + Vector2(0, -r * 0.68),
				c + Vector2(r * 0.5, 0),
				c + Vector2(0, r * 0.68),
				c + Vector2(-r * 0.5, 0),
			])
			draw_polyline(diamond + PackedVector2Array([diamond[0]]), Color("#a78bfa"), 2.0)
			draw_line(c + Vector2(-r * 0.3, -r * 0.25), c + Vector2(r * 0.25, r * 0.3), Color("#e6dcc8"), 1.5)
		"ashen_crow":
			var wing := PackedVector2Array([
				c + Vector2(-r * 0.7, r * 0.2),
				c + Vector2(-r * 0.1, -r * 0.55),
				c + Vector2(r * 0.7, -r * 0.1),
				c + Vector2(0, r * 0.35),
			])
			draw_colored_polygon(wing, col)
		"iron_chalice":
			var cup := PackedVector2Array([
				c + Vector2(-r * 0.5, -r * 0.45),
				c + Vector2(r * 0.5, -r * 0.45),
				c + Vector2(r * 0.2, r * 0.15),
				c + Vector2(-r * 0.2, r * 0.15),
			])
			draw_polyline(cup + PackedVector2Array([cup[0]]), col, 2.0)
			draw_line(c + Vector2(0, r * 0.15), c + Vector2(0, r * 0.6), col, 2.5)
			draw_line(c + Vector2(-r * 0.35, r * 0.6), c + Vector2(r * 0.35, r * 0.6), col, 2.5)
		"crimson_moon", _:
			draw_arc(c, r * 0.55, 0.4, PI * 1.65, 20, Color("#ef4444"), 3.0)
			draw_circle(c + Vector2(r * 0.25, -r * 0.2), r * 0.1, col)


func _draw_guardian(c: Vector2, r: float, col: Color, dim: Color) -> void:
	draw_circle(c, r * 0.85, dim)
	draw_arc(c, r * 0.85, 0.0, TAU, 20, col, 2.0)
	match sigil_id:
		"clockwork_hound":
			var jaw := PackedVector2Array([
				c + Vector2(-r * 0.55, r * 0.35),
				c + Vector2(-r * 0.25, -r * 0.5),
				c + Vector2(r * 0.55, -r * 0.1),
				c + Vector2(r * 0.1, r * 0.5),
			])
			draw_colored_polygon(jaw, col)
			draw_circle(c + Vector2(r * 0.12, -r * 0.12), r * 0.12, Color("#ef4444"))
		"ashen_thrall":
			draw_circle(c + Vector2(0, -r * 0.2), r * 0.3, col)
			draw_rect(Rect2(c + Vector2(-r * 0.35, r * 0.08), Vector2(r * 0.7, r * 0.52)), col, false, 2.0)
		"wraith_acolyte":
			var hood := PackedVector2Array([
				c + Vector2(0, -r * 0.68),
				c + Vector2(r * 0.52, r * 0.55),
				c + Vector2(0, r * 0.3),
				c + Vector2(-r * 0.52, r * 0.55),
			])
			draw_polyline(hood + PackedVector2Array([hood[0]]), col, 2.0)
			draw_circle(c + Vector2(0, -r * 0.15), r * 0.14, Color("#a78bfa"))
		"mirror_marionette":
			var hex := PackedVector2Array()
			for i in 6:
				var a := float(i) * TAU / 6.0
				hex.append(c + Vector2(cos(a), sin(a)) * r * 0.55)
			draw_polyline(hex + PackedVector2Array([hex[0]]), col, 2.0)
			draw_line(c + Vector2(-r * 0.4, -r * 0.4), c + Vector2(r * 0.4, r * 0.4), Color("#e6dcc8"), 1.5)
		"cathedral_gargoyle":
			var wings := PackedVector2Array([
				c + Vector2(-r * 0.75, -r * 0.35),
				c + Vector2(0, r * 0.1),
				c + Vector2(r * 0.75, -r * 0.35),
				c + Vector2(0, r * 0.65),
			])
			draw_colored_polygon(wings, col)
		"plague_apothecary":
			var beak := PackedVector2Array([
				c + Vector2(-r * 0.35, -r * 0.3),
				c + Vector2(r * 0.65, 0),
				c + Vector2(-r * 0.35, r * 0.4),
			])
			draw_colored_polygon(beak, Color("#10b981"))
			draw_circle(c + Vector2(-r * 0.1, -r * 0.08), r * 0.1, Color.BLACK)
		"corrupted_bishop":
			var miter := PackedVector2Array([
				c + Vector2(0, -r * 0.72),
				c + Vector2(r * 0.45, r * 0.15),
				c + Vector2(r * 0.3, r * 0.62),
				c + Vector2(-r * 0.3, r * 0.62),
				c + Vector2(-r * 0.45, r * 0.15),
			])
			draw_colored_polygon(miter, Color("#b91c1c"))
			draw_line(c + Vector2(0, -r * 0.38), c + Vector2(0, r * 0.32), Color("#f3dfb1"), 2.0)
			draw_line(c + Vector2(-r * 0.25, -r * 0.05), c + Vector2(r * 0.25, -r * 0.05), Color("#f3dfb1"), 2.0)
		"crimson_abomination", _:
			for i in 8:
				var a := float(i) * TAU / 8.0
				draw_line(c, c + Vector2(cos(a), sin(a)) * r * 0.72, Color("#ef4444"), 2.5)
			draw_circle(c, r * 0.35, Color("#7f1d1d"))
			draw_circle(c, r * 0.16, Color("#fde047"))


func _draw_trap(c: Vector2, r: float, col: Color, dim: Color) -> void:
	var tri := PackedVector2Array([
		c + Vector2(0, -r * 0.72),
		c + Vector2(r * 0.68, r * 0.56),
		c + Vector2(-r * 0.68, r * 0.56),
	])
	draw_colored_polygon(tri, dim)
	draw_polyline(tri + PackedVector2Array([tri[0]]), col, 2.0)
	draw_circle(c + Vector2(0, r * 0.12), r * 0.15, col)


func _draw_artifact(c: Vector2, r: float, col: Color, dim: Color) -> void:
	draw_circle(c, r * 0.85, dim)
	draw_arc(c, r * 0.85, 0.0, TAU, 24, Color("#d8b467"), 2.0)
	draw_arc(c, r * 0.58, 0.0, TAU, 16, col, 1.5)
	for i in 4:
		var a := float(i) * PI * 0.5
		draw_line(
			c + Vector2(cos(a), sin(a)) * r * 0.22,
			c + Vector2(cos(a), sin(a)) * r * 0.78,
			Color("#f3dfb1"),
			2.0
		)
	draw_circle(c, r * 0.2, col)
