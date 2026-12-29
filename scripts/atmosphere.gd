class_name Atmosphere
extends RefCounted
## Однократное рассеяние света в атмосфере: Рэлей (воздух), Ми (пыль, дымка), озон.
## Для каждой горы один раз считается таблица по высоте взгляда; фазовые функции
## (зависимость от угла к солнцу) добавляет шейдер, см. sky.gdshaderinc.
## Строки таблицы: 0 — Рэлей, 1 — Ми, 2 — пропускание вдоль луча.

const W := 128
const R0 := 6360.0                    # радиусы в километрах
const R1 := 6440.0
const RAY := Vector3(0.0058, 0.0135, 0.0331)
const OZONE := Vector3(0.00065, 0.00188, 0.000085)

static var _cache := {}


static func _exp3(v: Vector3) -> Vector3:
	return Vector3(exp(-v.x), exp(-v.y), exp(-v.z))


## Плотности на высоте h: (воздух, пыль, озон)
static func _dens(h: float) -> Vector3:
	return Vector3(exp(-h / 8.0), exp(-h / 1.4), maxf(0.0, 1.0 - absf(h - 25.0) / 15.0))


static func _exit(p: Vector2, d: Vector2) -> float:
	var b := p.dot(d)
	return -b + sqrt(maxf(0.0, b * b - p.length_squared() + R1 * R1))


static func _depth(p: Vector2, d: Vector2, n: int) -> Vector3:
	var l := _exit(p, d)
	var sum := Vector3.ZERO
	var prev := 0.0
	for i in n:                        # шаги гуще у земли
		var t := l * pow(float(i + 1) / n, 2.0)
		var q := p + d * (prev + t) * 0.5
		sum += _dens(maxf(0.0, q.length() - R0)) * (t - prev)
		prev = t
	return sum


static func bake(th: Dictionary) -> ImageTexture:
	if _cache.has(th.name):
		return _cache[th.name]
	var a: Dictionary = th.atm
	var el := deg_to_rad(a.el)
	var sun := Vector2(cos(el), sin(el))
	var mie: float = a.mie
	var tint: Color = a.tint
	var power: float = a.power
	var img := Image.create(W, 3, false, Image.FORMAT_RGBAF)
	for i in W:
		var y := pow(float(i) / (W - 1), 2.0)
		var dir := Vector2(sqrt(1.0 - y * y), y)
		var p := Vector2(0.0, R0 + 1.8)
		var l := _exit(p, dir)
		var od := Vector3.ZERO
		var ray := Vector3.ZERO
		var mi := Vector3.ZERO
		var prev := 0.0
		for j in 20:
			var t := l * pow((j + 1) / 20.0, 2.0)
			var dt := t - prev
			var q := p + dir * (prev + t) * 0.5
			var dn := _dens(maxf(0.0, q.length() - R0))
			od += dn * dt * 0.5
			var s := od + _depth(q, sun, 8)
			var tr := _exp3(RAY * s.x + Vector3.ONE * mie * 1.1 * s.y + OZONE * s.z)
			ray += tr * dn.x * dt
			mi += tr * dn.y * dt
			od += dn * dt * 0.5
			prev = t
		var full := _exp3(RAY * od.x + Vector3.ONE * mie * 1.1 * od.y + OZONE * od.z)
		ray *= RAY * power
		mi *= mie * power
		img.set_pixel(i, 0, Color(ray.x, ray.y, ray.z))
		img.set_pixel(i, 1, Color(mi.x * tint.r, mi.y * tint.g, mi.z * tint.b))
		img.set_pixel(i, 2, Color(full.x, full.y, full.z))
	_cache[th.name] = ImageTexture.create_from_image(img)
	return _cache[th.name]
