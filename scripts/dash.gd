class_name Dash
extends Control
## Приборы заезда: спидометр с дугой турбо, счёт, время, жизни и профиль склона. Рисуется вручную.

const INK := Color(0.03, 0.045, 0.07)
const PAPER := Color("f3f1ec")
const MUTED := Color(0.92, 0.93, 0.93, 0.88)
const ACCENT := Color("f08a3c")
const COLD := Color("7fd6ee")
const ALERT := Color("ff5a48")

var score := 0
var coins := 0
var combo := 1
var combo_left := 0.0
var lives := 3
var lives_max := 3
var speed := 0.0
var energy := 0.0
var turbo := false
var time := ""
var dist := 0.0
var length := 0.0                      # 0 — бесконечный спуск
var profile := PackedFloat32Array()    # высоты вдоль трассы, 0..1
var chase := -1.0                      # отставание лавины в метрах, меньше 0 — её нет
var chase_name := "ЛАВИНА"
var accuracy := -1                     # проценты в режиме «Точность», иначе -1
var buffs := []                        # [вид, остаток 0..1, подпись]
var racers := []                       # [имя, цвет, отрыв, ворота]
var _seen := {}                        # когда бафф появился — для хлопка
var _score := 0.0
var _speed := 0.0
var _hurt := 0.0
var _lives := 3
var _bump := 0.0


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	if absf(score - _score) > 1.0:
		_bump = minf(1.0, _bump + dt * 4.0)
	_score = lerpf(_score, score, 1.0 - exp(-dt * 12.0)) if score >= _score else float(score)
	_speed = lerpf(_speed, speed, 1.0 - exp(-dt * 14.0))
	if lives < _lives:
		_hurt = 1.0
	_lives = lives
	_hurt = maxf(0.0, _hurt - dt * 0.9)
	_bump = maxf(0.0, _bump - dt * 2.0)
	queue_redraw()


static func group(v: int) -> String:
	var t := str(v)
	var o := ""
	for i in t.length():
		if i > 0 and (t.length() - i) % 3 == 0:
			o += " "
		o += t[i]
	return o


## Текст с мягкой тенью. al: -1 влево, 0 по центру, 1 вправо
func text(p: Vector2, t: String, sz: int, c: Color, al := -1, width := 88, weight := 600) -> float:
	var f := Hud.face(width, weight)
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var q := p - Vector2(w * (al + 1) * 0.5, 0)
	draw_string_outline(f, q + Vector2(0, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 8, Color(INK, 0.10 * c.a))
	draw_string_outline(f, q + Vector2(0, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 3, Color(INK, 0.28 * c.a))
	draw_string(f, q, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)
	return w


func _draw() -> void:
	_gauge(Vector2(size.x - 158, size.y - 142))
	_score_block()
	_time_block()
	_slope(Vector2(size.x * 0.5, 30))
	_buffs(Vector2(size.x * 0.5, size.y - 84))
	_race(Vector2(40, 168))


func _gauge(c: Vector2) -> void:
	const A0 := PI * 0.75
	const A1 := PI * 2.25
	const TOP := 200.0
	var r := 96.0
	for i in 5:
		draw_circle(c, r + 26.0 - i * 5.0, Color(INK, 0.09), true, -1, true)
	draw_arc(c, r, A0, A1, 72, Color(PAPER, 0.18), 3.0, true)
	for i in 21:
		var a := lerpf(A0, A1, i / 20.0)
		var d := Vector2(cos(a), sin(a))
		var on := i * 10.0 <= _speed
		var big := i % 5 == 0
		draw_line(c + d * (r - (15.0 if big else 9.0)), c + d * (r - 4.0), Color(PAPER, 0.95 if on else 0.32), 2.5 if big else 1.5, true)
	var k := clampf(_speed / TOP, 0.0, 1.0)
	if k > 0.004:
		var n := maxi(2, int(56 * k))
		for i in n:
			var t0 := k * i / n
			var t1 := k * (i + 1) / n
			draw_arc(c, r, lerpf(A0, A1, t0), lerpf(A0, A1, t1) + 0.01, 3, PAPER.lerp(ACCENT, smoothstep(0.35, 0.65, t0)), 5.0, true)
		var e := lerpf(A0, A1, k)
		draw_circle(c + Vector2(cos(e), sin(e)) * r, 5.0, PAPER, true, -1, true)
	text(c + Vector2(0, 21), str(int(_speed)), 68, PAPER, 0, 76, 600)
	text(c + Vector2(0, 46), "км/ч", 17, MUTED, 0)
	if accuracy >= 0:                      # в «Точности» турбо нет
		return
	# турбо: сегменты по внешней дуге
	const SEGS := 22
	var rt := r + 15.0
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.02)
	for i in SEGS:
		var a := lerpf(A0, A1, (i + 0.14) / SEGS)
		var b := lerpf(A0, A1, (i + 0.86) / SEGS)
		var full := clampf(energy * SEGS - i, 0.0, 1.0)
		draw_arc(c, rt, a, b, 5, Color(PAPER, 0.14), 6.0, true)
		if full > 0.02:
			draw_arc(c, rt, a, lerpf(a, b, full), 5, Color(COLD, pulse if turbo else 0.92), 6.0, true)
	text(c + Vector2(0, 92), "ТУРБО", 15, COLD if energy > 0.05 else MUTED, 0)


func _score_block() -> void:
	text(Vector2(40, 40), "Очки", 17, MUTED)
	var w := text(Vector2(40, 84), group(int(_score + 0.5)), 48 + int(_bump * 3.0), PAPER, -1, 80, 600)
	draw_circle(Vector2(49, 109), 8.0, Color("d9a13c"), true, -1, true)
	draw_arc(Vector2(49, 109), 5.0, 0, TAU, 18, Color("7a5215"), 1.5, true)
	text(Vector2(66, 116), str(coins), 21, PAPER)
	if combo > 1:
		var c := Vector2(40 + maxf(w, 96.0) + 46.0, 68)
		draw_circle(c, 27.0, Color(INK, 0.42), true, -1, true)
		draw_arc(c, 27.0, 0, TAU, 48, Color(PAPER, 0.18), 3.0, true)
		draw_arc(c, 27.0, -PI / 2, -PI / 2 + TAU * clampf(combo_left, 0.0, 1.0), 48, ACCENT, 3.5, true)
		text(c + Vector2(0, 9), "×%d" % combo, 25, PAPER, 0, 85, 700)


func _heart(c: Vector2, s: float, fill: float) -> void:
	var p := PackedVector2Array()
	for i in 41:
		var a := i * TAU / 40.0
		p.append(c + Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))) * s)
	if fill > 0.5:
		draw_colored_polygon(p.slice(0, 40), Color("e5483f"))
		draw_polyline(p, Color("ff8a78"), 1.2, true)
	else:
		draw_colored_polygon(p.slice(0, 40), Color(INK, 0.35))
		draw_polyline(p, Color(PAPER, 0.45), 1.5, true)


func _time_block() -> void:
	var x := size.x - 40
	text(Vector2(x, 40), "Время" if accuracy < 0 else "Точность", 17, MUTED, 1)
	text(Vector2(x, 80), time if accuracy < 0 else "%d%%" % accuracy, 40, PAPER, 1, 80, 600)
	for i in lives_max:
		var idx := lives_max - 1 - i
		var s := 0.66
		if idx == lives and _hurt > 0.0:
			s += 0.5 * _hurt * absf(sin(_hurt * 14.0))
		_heart(Vector2(x - 11 - i * 30, 107), s, 1.0 if idx < lives else 0.0)


## Профиль склона: где едем, сколько осталось, где лавина
func _slope(o: Vector2) -> void:
	if length <= 0.0 or profile.size() < 2:
		text(o + Vector2(0, 26), "%s м" % group(int(dist)), 34, PAPER, 0, 80, 600)
		if chase >= 0.0:
			_chase(o + Vector2(0, 66))
		return
	const W := 460.0
	const H := 40.0
	var n := profile.size()
	var at := func(t: float) -> Vector2:
		var f := clampf(t, 0.0, 1.0) * (n - 1)
		var i := mini(int(f), n - 2)
		return o + Vector2((clampf(t, 0.0, 1.0) - 0.5) * W, H * (1.0 - lerpf(profile[i], profile[i + 1], f - i)))
	var k := clampf(dist / length, 0.0, 1.0)
	var line := PackedVector2Array()
	var done := PackedVector2Array()
	for i in n:
		var t := float(i) / (n - 1)
		line.append(at.call(t))
		if t <= k:
			done.append(at.call(t))
	done.append(at.call(k))
	var area := line.duplicate()
	area.append(o + Vector2(W * 0.5, H + 9))
	area.append(o + Vector2(-W * 0.5, H + 9))
	draw_colored_polygon(area, Color(INK, 0.34))
	draw_polyline(line, Color(PAPER, 0.42), 2.0, true)
	if done.size() > 2:
		draw_polyline(done, ACCENT, 3.5, true)
	var fin: Vector2 = at.call(1.0)                          # клетчатый флажок
	draw_line(fin, fin + Vector2(0, -22), PAPER, 1.5, true)
	for i in 6:
		draw_rect(Rect2(fin + Vector2(1 + (i % 3) * 5, -22 + (i / 3) * 5), Vector2(5, 5)), PAPER if (i + i / 3) % 2 == 0 else INK)
	if chase >= 0.0:
		draw_circle(at.call((dist - chase) / length), 5.0, ALERT, true, -1, true)
	var p: Vector2 = at.call(k)
	draw_circle(p, 7.5, INK, true, -1, true)
	draw_circle(p, 5.5, PAPER, true, -1, true)
	text(o + Vector2(-W * 0.5, H + 31), "%s м" % group(int(dist)), 19, PAPER)
	text(o + Vector2(W * 0.5, H + 31), "до финиша %s м" % group(maxi(0, int(length - dist))), 19, MUTED, 1)
	if chase >= 0.0:
		_chase(o + Vector2(0, H + 74))


func _chase(c: Vector2) -> void:
	var near := clampf(1.0 - chase / 60.0, 0.0, 1.0)
	var blink := 0.72 + 0.28 * sin(Time.get_ticks_msec() * lerpf(0.008, 0.02, near))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ALERT.darkened(0.45), 0.55 + 0.35 * near * blink)
	box.set_corner_radius_all(4)
	draw_style_box(box, Rect2(c + Vector2(-130, -24), Vector2(260, 36)))
	draw_rect(Rect2(c + Vector2(-130, 9), Vector2(260 * near, 3)), ALERT)
	text(c + Vector2(-114, 3), chase_name, 23, Color(PAPER, blink), -1, 85, 700)
	text(c + Vector2(114, 3), "%d м" % int(chase), 23, PAPER, 1, 85, 700)


## Действующие баффы: знак, кольцо остатка и подпись
func _buffs(o: Vector2) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var live := {}
	for i in buffs.size():
		var q: Array = buffs[i]
		var c: Color = Buffs.INFO[q[0]].color
		live[q[0]] = _seen.get(q[0], now)
		var k := 1.0 + 0.55 * exp(-(now - float(live[q[0]])) * 7.0)
		var p := o + Vector2((i - (buffs.size() - 1) * 0.5) * 150.0, 0)
		draw_circle(p, 37.0 * k, Color(INK, 0.62), true, -1, true)
		draw_circle(p, 29.0 * k, Color(c, 0.34), true, -1, true)
		draw_arc(p, 34.0 * k, 0, TAU, 48, Color(PAPER, 0.18), 5.0, true)
		draw_arc(p, 34.0 * k, -PI / 2, -PI / 2 + TAU * clampf(q[1], 0.0, 1.0), 48, c.lightened(0.15), 5.5, true)
		icon(q[0], p, k)
		text(p + Vector2(0, 59), "%s · %s" % [(Buffs.INFO[q[0]].name as String).capitalize(), q[2]], 17, PAPER, 0)
	_seen = live


func icon(kind: String, p: Vector2, k: float) -> void:
	var c: Color = (Buffs.INFO[kind].color as Color).lightened(0.1)
	var at := func(v: Vector2) -> Vector2: return p + v * k
	match kind:
		"rocket":
			var r := func(v: Vector2) -> Vector2: return p + v.rotated(0.7) * k
			draw_colored_polygon(PackedVector2Array([r.call(Vector2(-5, 12)), r.call(Vector2(0, 24)), r.call(Vector2(5, 12))]), Color("ffd257"))
			for sd: float in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([r.call(Vector2(sd * 6, 1)), r.call(Vector2(sd * 14, 14)), r.call(Vector2(sd * 5, 11))]), c)
			draw_colored_polygon(PackedVector2Array([r.call(Vector2(0, -21)), r.call(Vector2(6, -11)), r.call(Vector2(7, 2)), r.call(Vector2(5, 12)), r.call(Vector2(-5, 12)), r.call(Vector2(-7, 2)), r.call(Vector2(-6, -11))]), PAPER)
			draw_circle(r.call(Vector2(0, -5)), 3.2 * k, c, true, -1, true)
		"magnet":
			var u := PackedVector2Array([at.call(Vector2(-11, -8))])
			for i in 17:
				var a := PI - PI * i / 16.0
				u.append(at.call(Vector2(cos(a) * 11.0, 3.0 + sin(a) * 11.0)))
			u.append(at.call(Vector2(11, -8)))
			draw_polyline(u, c, 9.0 * k, true)
			for sd: float in [-1.0, 1.0]:
				draw_line(at.call(Vector2(sd * 11, -16)), at.call(Vector2(sd * 11, -8)), PAPER, 9.0 * k, true)
		"shield":
			var s := PackedVector2Array([Vector2(-15, -15), Vector2(0, -19), Vector2(15, -15), Vector2(14, 3), Vector2(8, 13), Vector2(0, 20), Vector2(-8, 13), Vector2(-14, 3)])
			var a := PackedVector2Array()
			var b := PackedVector2Array()
			for v in s:
				a.append(at.call(v))
				b.append(at.call(v * 0.76))
			draw_colored_polygon(a, PAPER)
			draw_colored_polygon(b, c)
			draw_line(at.call(Vector2(0, -9)), at.call(Vector2(0, 9)), PAPER, 4.0 * k, true)
			draw_line(at.call(Vector2(-8, -2)), at.call(Vector2(8, -2)), PAPER, 4.0 * k, true)


func _race(o: Vector2) -> void:
	for i in racers.size():
		var q: Array = racers[i]
		var me: bool = q[0] == SkiWorld.RACERS[0][0]
		var y := o.y + i * 34.0
		var box := StyleBoxFlat.new()
		box.bg_color = Color(INK, 0.62 if me else 0.4)
		box.set_corner_radius_all(4)
		draw_style_box(box, Rect2(o.x, y, 262, 30))
		draw_rect(Rect2(o.x, y, 5, 30), q[1])
		text(Vector2(o.x + 16, y + 22), "%d  %s" % [i + 1, q[0]], 19, PAPER)
		text(Vector2(o.x + 186, y + 22), "" if me else "%+d м" % q[2], 18, MUTED, 1)
		draw_rect(Rect2(o.x + 206, y + 9, 3, 13), q[1])
		draw_rect(Rect2(o.x + 218, y + 9, 3, 13), q[1])
		draw_rect(Rect2(o.x + 206, y + 9, 14, 6), q[1])
		text(Vector2(o.x + 250, y + 22), str(q[3]), 19, PAPER, 1)
