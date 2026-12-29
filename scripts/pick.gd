class_name Pick
extends Button
## Кнопка меню с рисунком: строка горы (мини-пейзаж в её цветах) или снаряд.

var th := {}
var ride := -1
var on := false


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	for q: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		add_theme_stylebox_override(q, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _draw() -> void:
	var b := StyleBoxFlat.new()
	b.set_corner_radius_all(4)
	b.bg_color = Color(1, 1, 1, 0.13) if on else Color(1, 1, 1, 0.07 if is_hovered() else 0.0)
	draw_style_box(b, Rect2(Vector2.ZERO, size))
	if on:
		draw_rect(Rect2(0, 0, 3, size.y) if ride < 0 else Rect2(0, size.y - 3, size.x, 3), Dash.ACCENT)
	var ink := Dash.PAPER if on or is_hovered() else Color(Dash.PAPER, 0.74)
	if ride < 0:
		_view(Rect2(14, 7, 92, size.y - 14))
		draw_string(Hud.face(90, 600), Vector2(124, size.y * 0.5 + 8), th.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
		for i in 5:                        # сложность
			var p := Vector2(size.x - 96 + i * 17, size.y * 0.5 + 5)
			draw_colored_polygon(PackedVector2Array([p, p + Vector2(6, -11), p + Vector2(12, 0)]), Dash.ACCENT if i < int(th.level) else Color(1, 1, 1, 0.17))
	else:
		_gear(Vector2(size.x * 0.5, 30), ink)
		draw_string(Hud.face(90, 600), Vector2(0, size.y - 14), Skier.RIDES[ride].name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, ink)


func _view(r: Rect2) -> void:
	var a: Color = th.sky_top
	var c: Color = th.sky_hor
	draw_polygon(PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]), PackedColorArray([a, a, c, c]))
	var at := func(u: float, v: float) -> Vector2: return r.position + Vector2(u, v) * r.size
	draw_colored_polygon(PackedVector2Array([at.call(0, 0.72), at.call(0.18, 0.42), at.call(0.30, 0.58), at.call(0.52, 0.18), at.call(0.70, 0.50), at.call(0.82, 0.38), at.call(1, 0.66), at.call(1, 1), at.call(0, 1)]), (th.ridge as Color).lerp(c, 0.15))
	draw_colored_polygon(PackedVector2Array([at.call(0.52, 0.18), at.call(0.62, 0.36), at.call(0.55, 0.34), at.call(0.50, 0.42), at.call(0.44, 0.33)]), (th.snow as Color).lightened(0.15))
	draw_colored_polygon(PackedVector2Array([at.call(0, 0.60), at.call(0.35, 0.80), at.call(0.62, 0.74), at.call(1, 0.90), at.call(1, 1), at.call(0, 1)]), th.snow)


func _gear(c: Vector2, ink: Color) -> void:
	match ride:
		0:
			for dx: float in [-7.0, 7.0]:
				draw_polyline(PackedVector2Array([c + Vector2(dx - 13, 17), c + Vector2(dx + 9, -13), c + Vector2(dx + 15, -18), c + Vector2(dx + 19, -18)]), ink, 4.0, true)
		1:
			var p := PackedVector2Array()
			for i in 41:
				var a := i * TAU / 40.0
				p.append(c + (Vector2(signf(cos(a)) * 17.0 + cos(a) * 8.0, sin(a) * 7.5)).rotated(-0.55))
			draw_polyline(p, ink, 2.5, true)
			for q: float in [-9.0, 9.0]:
				draw_line(c + Vector2(q - 1.5, -6).rotated(-0.55), c + Vector2(q + 1.5, 6).rotated(-0.55), ink, 3.0, true)
		2:
			draw_polyline(PackedVector2Array([c + Vector2(-26, 14), c + Vector2(16, 14), c + Vector2(24, 9), c + Vector2(28, 0), c + Vector2(25, -8), c + Vector2(18, -9)]), ink, 3.0, true)
			draw_line(c + Vector2(-26, 0), c + Vector2(20, 0), ink, 5.0, true)
			for q: float in [-18.0, -2.0, 14.0]:
				draw_line(c + Vector2(q, 0), c + Vector2(q, 14), ink, 2.5, true)
