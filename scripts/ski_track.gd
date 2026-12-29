class_name SkiTrack
extends RefCounted
## Процедурная трасса. s — расстояние вниз по горе (мир: z = -s), x — поперёк.
## Трасса собирается из участков (хафпайп, бугры, хребет...), параметры которых
## плавно перетекают друг в друга по метру. Высота — функция ground(x, s).

const OFF := 80          # запас перед стартом
const CHUNK := 40.0

# параметры профиля, хранятся подряд для каждого метра
enum { CX, BY, HW, EL, ER, PIPE, MOG, RIDGE, TILT, POW, N }

const TITLES := {"pipe": "ХАФПАЙП", "moguls": "БУГРЫ", "ridge": "ХРЕБЕТ", "tilt": "КОСОГОР", "drops": "ОБРЫВЫ", "waves": "ВОЛНЫ", "steep": "КРУТЯК", "powder": ""}

# Волны Герстнера на участках мягкого снега: направление (x, s), длина, амплитуда.
# Отсюда числа уходят и в шейдер, и в физику.
const WAVES: Array[Array] = [[0.15, 1.0, 17.0, 0.27], [-0.5, 0.87, 11.5, 0.17], [0.8, 0.6, 8.0, 0.09], [0.35, 0.94, 25.0, 0.22]]
const STEEP := 0.72       # острота гребней; 1 — предел, дальше волна «захлёстывает»
const WAVE_SPEED := 0.33  # снег ползёт медленнее воды

static var w_dir: Array[Vector4] = []
static var w_push := PackedFloat32Array()
static var w_omega := PackedFloat32Array()
var wave_t := 0.0

var th: Dictionary
var length: float        # INF в бесконечном режиме
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var rocks := FastNoiseLite.new()
var ramps := {}          # номер чанка -> Array[Dictionary]
var drops: Array[float] = []       # где начинаются обрывы
var sections: Array[Array] = []    # [s, вид]

var _p := PackedFloat32Array()
var _cur := PackedFloat32Array()
var _tgt := PackedFloat32Array()
var _n := 0

var _head := 0.0
var _head_v := 0.0
var _head_t := 0.0
var _slope := 0.16
var _slope_t := 0.16
var _roll := 0.0
var _roll_t := 0.0
var _left := 60
var _kind := ""
var _drop_in := -1       # метров до ближайшего обрыва
var _drop_t := 99        # метров с начала обрыва


func _init(theme: Dictionary, seed_value: int, run_length: float) -> void:
	th = theme
	if w_dir.is_empty():
		for w: Array in WAVES:
			var dir := Vector2(w[0], w[1]).normalized()
			var k: float = TAU / float(w[2])
			w_dir.append(Vector4(dir.x, dir.y, k, w[3]))
			w_push.append(STEEP / (k * WAVES.size()))
			w_omega.append(sqrt(9.8 * k) * WAVE_SPEED)
	length = run_length
	rng.seed = hash(seed_value * 31 + 5)
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.028
	noise.fractal_octaves = 2
	rocks.seed = seed_value + 9
	rocks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rocks.frequency = 0.009
	rocks.fractal_octaves = 3
	_cur.resize(N)
	_tgt.resize(N)
	_cur[HW] = th.width * 0.5
	_tgt[HW] = _cur[HW]
	for i: int in [EL, ER]:
		_cur[i] = 0.4
		_tgt[i] = 0.4
	_p.append_array(_cur)
	_n = 1
	ensure(400)


func difficulty(s: float) -> float:
	return clampf(s / 3500.0, 0.0, 1.0)


func ensure(s: float) -> void:
	while _n < int(s) + OFF + 4:
		_step()


func _pick_kind() -> String:
	var bag: Dictionary = th.relief
	var total := 0
	for k: String in bag:
		total += int(bag[k]) if k != _kind else 0
	var r := rng.randi_range(1, total)
	for k: String in bag:
		if k == _kind:
			continue
		r -= int(bag[k])
		if r <= 0:
			return k
	return "plain"


func _new_segment(s: float) -> void:
	var base: float = th.slope * (1.0 + 0.25 * difficulty(s))
	_kind = _pick_kind()
	_left = rng.randi_range(45, 95)
	_roll_t = 0.0
	_drop_in = -1
	for i: int in [PIPE, MOG, RIDGE, TILT, POW]:
		_tgt[i] = 0.0
	_slope_t = base * rng.randf_range(0.85, 1.15)
	_head_t = rng.randf_range(-0.55, 0.55) * float(th.curvy)
	if absf(_head_t - _head) < 0.2:
		_head_t = -_head_t
	_tgt[HW] = float(th.width) * 0.5 * rng.randf_range(0.8, 1.2) * (1.0 - 0.12 * difficulty(s))
	_tgt[EL] = _side()
	_tgt[ER] = _side()
	match _kind:
		"steep":
			_slope_t = base * 1.75
			_left = rng.randi_range(35, 60)
		"flat":
			_slope_t = base * 0.55
			_left = rng.randi_range(30, 50)
		"waves":
			_roll_t = rng.randf_range(0.16, 0.26)
			_left = rng.randi_range(70, 130)
		"pipe":
			_tgt[PIPE] = rng.randf_range(3.2, 5.0)
			_tgt[HW] = maxf(_tgt[HW], 12.0)
			_tgt[EL] = rng.randf_range(0.2, 0.5)
			_tgt[ER] = rng.randf_range(0.2, 0.5)
			_left = rng.randi_range(90, 150)
		"moguls":
			_tgt[MOG] = rng.randf_range(0.28, 0.38)
			_head_t *= 0.5
			_left = rng.randi_range(60, 100)
		"ridge":                      # едем по гребню, по сторонам склоны вниз
			_tgt[RIDGE] = rng.randf_range(1.6, 2.6)
			_tgt[EL] = rng.randf_range(-0.8, -0.45)
			_tgt[ER] = rng.randf_range(-0.8, -0.45)
			_left = rng.randi_range(70, 110)
		"tilt":
			var sd := -1.0 if rng.randf() < 0.5 else 1.0
			_tgt[TILT] = sd * rng.randf_range(0.13, 0.2)
			_tgt[EL] = 0.7 if sd < 0.0 else -0.6
			_tgt[ER] = 0.7 if sd > 0.0 else -0.6
			_left = rng.randi_range(60, 100)
		"powder":
			_tgt[POW] = 1.0
			_slope_t = base * 1.2        # в мягком снегу нужен уклон
			_head_t *= 0.6
			_tgt[HW] *= 1.15
			_left = rng.randi_range(110, 170)
		"drops":
			_slope_t = base * 0.7
			_head_t *= 0.4
			_drop_in = 22
			_left = rng.randi_range(90, 140)
	if TITLES.has(_kind):
		sections.append([s + 12.0, _kind])


func _side() -> float:
	return rng.randf_range(-0.75, -0.4) if rng.randf() < float(th.ridge_side) else rng.randf_range(0.25, 0.8)


func _step() -> void:
	var s := float(_n - OFF)
	if s > length - 75.0:              # перед финишем всё выравнивается
		_kind = ""
		_drop_in = -1
		_head_t = 0.0
		_roll_t = 0.0
		_slope_t = 0.1 if s > length + 10.0 else 0.2
		for i: int in [PIPE, MOG, RIDGE, TILT, POW]:
			_tgt[i] = 0.0
		_tgt[HW] = 17.0
		_tgt[EL] = 0.4
		_tgt[ER] = 0.4
	elif s > 50.0:
		_left -= 1
		if _left <= 0:
			_new_segment(s)
	_head_v = lerpf(_head_v, (_head_t - _head) * 0.035, 0.08)
	_head += _head_v
	_slope = lerpf(_slope, _slope_t, 0.05)
	_roll = lerpf(_roll, _roll_t, 0.05)
	# обрыв: короткий козырёк и резкий уступ
	var extra := 0.0
	if _drop_in > 0:
		_drop_in -= 1
		if _drop_in == 0:
			_drop_t = 0
			drops.append(s)
			_drop_in = rng.randi_range(42, 60) if _left > 55 else -1
	if _drop_t < 11:
		extra = -0.22 if _drop_t < 4 else 0.95 * sin((_drop_t - 3) / 8.0 * PI)
		_drop_t += 1
	_cur[CX] += _head
	_cur[BY] -= _slope + sin(s * TAU / 34.0) * _roll + extra
	_cur[HW] = lerpf(_cur[HW], _tgt[HW], 0.04)
	for i: int in [EL, ER]:
		_cur[i] = lerpf(_cur[i], _tgt[i], 0.03)
	for i: int in [PIPE, MOG, RIDGE, POW]:
		_cur[i] = lerpf(_cur[i], _tgt[i], 0.05)
	# в поворотах внешний край приподнят, как на бобслейной трассе
	_cur[TILT] = lerpf(_cur[TILT], _tgt[TILT] - clampf(_head_v * 9.0, -0.12, 0.12), 0.06)
	_p.append_array(_cur)
	_n += 1


func _at(k: int, s: float) -> float:
	var f := maxf(0.0, s + OFF)
	var i := int(f)
	if i + 1 >= _n:
		ensure(s + 50.0)
	return lerpf(_p[i * N + k], _p[(i + 1) * N + k], f - i)


func center(s: float) -> float:
	return _at(CX, s)


func half_width(s: float) -> float:
	return _at(HW, s)


func pipe(s: float) -> float:
	return _at(PIPE, s)


func tilt(s: float) -> float:
	return _at(TILT, s)


func powder(s: float) -> float:
	return _at(POW, s)


func title(kind: String) -> String:
	return th.powder_name if kind == "powder" else TITLES[kind]


func ridge(s: float) -> float:
	return _at(RIDGE, s)


## Есть ли обрыв на отрезке
func has_drop(a: float, b: float) -> bool:
	for q in drops:
		if q > a and q < b:
			return true
	return false


## dx/ds оси трассы
func heading(s: float) -> float:
	return _at(CX, s + 1.0) - _at(CX, s)


## Все параметры сечения сразу — чтобы не пересчитывать их для каждой вершины ряда
func profile(s: float) -> PackedFloat32Array:
	var f := maxf(0.0, s + OFF)
	var i := int(f)
	if i + 1 >= _n:
		ensure(s + 50.0)
	var t := f - i
	var o := PackedFloat32Array()
	o.resize(N)
	for k in N:
		o[k] = lerpf(_p[i * N + k], _p[(i + 1) * N + k], t)
	return o


func shape(p: PackedFloat32Array, x: float, s: float) -> float:
	var d := x - p[CX]
	var w := p[HW]
	var e := absf(d) - w
	var u := clampf(d / w, -1.0, 1.0)
	var uu := u * u
	var n := noise.get_noise_2d(x, s)
	var h := p[BY] + d * d / w * 0.035 + n * 0.55
	h += p[PIPE] * uu * absf(u) - p[RIDGE] * uu + p[TILT] * u * w
	if p[MOG] > 0.01:
		h += p[MOG] * sin(d * TAU / 7.5) * sin(s * TAU / 12.0) * clampf(1.5 - absf(u) * 1.3, 0.0, 1.0)
	if e > 0.0:
		var k := p[EL] if d < 0.0 else p[ER]
		var side := k * e * e / (e + 7.0)
		var terr: float = th.terrace
		if terr > 0.0 and k > 0.0:      # слоистые уступы каньона
			var q := side / 6.0
			var fl := floorf(q)
			side = lerpf(side, (fl + smoothstep(0.55, 1.0, q - fl)) * 6.0, terr)
		h += side + n * 5.0 * clampf(e / 25.0, 0.0, 1.0) + minf(e, 1.2) * 0.25
		# скальные гряды вдали от трассы
		var far := clampf((e - 6.0) / 45.0, 0.0, 1.0)
		if far > 0.0:
			h += far * far * float(th.rugged) * (1.0 - absf(rocks.get_noise_2d(x, s)) * 3.6) * 17.0
	return h


## Рельеф без трамплинов (по нему строится меш)
func height(x: float, s: float) -> float:
	return shape(profile(s), x, s)


## Сила волн в точке: полная на трассе, гаснет за её краем
func wave_amount(p: PackedFloat32Array, x: float) -> float:
	if p[POW] < 0.01:
		return 0.0
	return p[POW] * (1.0 - smoothstep(0.0, 10.0, absf(x - p[CX]) - p[HW]))


## Смещение точки поверхности (x, вверх, s) — та же формула, что в terrain.gdshader
func gerstner(x: float, s: float, a: float) -> Vector3:
	var o := Vector3.ZERO
	for i in w_dir.size():
		var w := w_dir[i]
		var ph := w.z * (w.x * x + w.y * s) - w_omega[i] * wave_t
		var c := cos(ph) * w_push[i]
		o += Vector3(w.x * c, w.w * sin(ph), w.y * c)
	return o * a


## Видимая поверхность. Герстнер двигает точки и вбок, поэтому сначала ищем,
## какая точка покоя сейчас оказалась под (x, s).
func surface(x: float, s: float) -> float:
	var p := profile(s)
	var a := wave_amount(p, x)
	if a < 0.01:
		return shape(p, x, s)
	var o := gerstner(x, s, a)
	for i in 5:
		o = gerstner(x - o.x, s - o.z, a)
	return shape(profile(s - o.z), x - o.x, s - o.z) + o.y


func ramp_height(x: float, s: float) -> float:
	var list: Array = ramps.get(floori(s / CHUNK), [])
	for r: Dictionary in list:
		var t: float = (s - r.s) / r.len
		if t < 0.0 or t > 1.0:
			continue
		var d: float = absf(x - r.x - r.dir * (s - r.s))
		var side: float = clampf((r.half + 0.8 - d) / 0.8, 0.0, 1.0)
		if side > 0.0:
			return r.h * pow(t, 1.7) * side
	return 0.0


func ground(x: float, s: float) -> float:
	return surface(x, s) + ramp_height(x, s)


func normal(x: float, s: float) -> Vector3:
	var e := 0.7
	var gx := (surface(x + e, s) - surface(x - e, s)) / (2.0 * e)
	var gs := (ground(x, s) - ground(x, s - e)) / e
	return Vector3(-gx, 1.0, gs).normalized()


## Точка на живой поверхности (с учётом волн)
func live(x: float, s: float, up := 0.0) -> Vector3:
	return Vector3(x, surface(x, s) + up, -s)


func point(x: float, s: float, up := 0.0) -> Vector3:
	return Vector3(x, height(x, s) + up, -s)
