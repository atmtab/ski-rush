class_name SkiWorld
extends Node3D
## Строит трассу кусками по 40 м впереди игрока и убирает позади.

const C := SkiTrack.CHUNK
const ROWS := 26
const VIEW := 330.0
static var lod := 62.0               # дальше — упрощённые деревья; зависит от качества
const RACERS: Array[Array] = [["Вы", Color("ff7a24")], ["Лёд", Color("2f7dff")], ["Вихрь", Color("d83fc4")]]   # имя, цвет куртки и ворот
const NET := 1.9                     # сетка стоит на столько метров за краем трассы

var tr: SkiTrack
var th: Dictionary
var chunks := {}            # номер -> {node, hazards, solids}
var next := -2
var _steps: Array[Callable] = []   # недостроенное у последнего куска
var mat: ShaderMaterial
var seed_value := 0
var calm := 0
var last_kind := ""
var racers := 1                  # больше одного — у каждого гонщика свои ворота
var precise := false


func start(theme: Dictionary, sd: int, length: float, racers_n := 1) -> void:
	racers = racers_n
	precise = theme.has("precise")
	th = theme
	seed_value = sd
	tr = SkiTrack.new(theme, sd, length)
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("ground_tex", Props.texture(th.ground))
	mat.set_shader_parameter("ice_tex", Props.texture("ice"))
	mat.set_shader_parameter("rock_tex", Props.texture("rock"))
	mat.set_shader_parameter("waves", PackedVector4Array(SkiTrack.w_dir))
	mat.set_shader_parameter("wave_push", SkiTrack.w_push)
	mat.set_shader_parameter("wave_omega", SkiTrack.w_omega)
	for k: String in ["snow", "groomed", "rock", "line", "sparkle", "ground_scale", "ground_k", "gloss", "rock_gloss", "glaze"]:
		mat.set_shader_parameter(k, th[k])
	update_view(0.0, 100)


func update_view(s: float, limit := 1) -> void:
	# за кадр — один шаг постройки: рельеф, склоны и ловушки не попадают в один кадр
	while limit > 0:
		if not _steps.is_empty():
			(_steps.pop_front() as Callable).call()
			if limit > 1:              # загрузка: строим всё сразу
				continue
		elif next * C < s + VIEW:
			_build(next)
			next += 1
			if limit > 1:
				limit -= 1
				continue
		break
	if limit > 1:
		return
	for i: int in chunks.keys():
		if (i + 1) * C < s - 90.0:
			(chunks[i].node as Node3D).queue_free()
			chunks.erase(i)
			tr.ramps.erase(i)


## Двигает волны; шейдер и физика берут одно и то же время
func advance(dt: float) -> void:
	tr.wave_t += dt
	mat.set_shader_parameter("wave_t", tr.wave_t)


func tick(dt: float, g: Node) -> void:
	var c := floori(g.skier.s / C)
	for i in range(c - 3, c + 4):
		if chunks.has(i):
			for h: Hazard in chunks[i].hazards:
				h.tick(dt, g)


func each_near(a: float, b: float) -> Array[Hazard]:
	var out: Array[Hazard] = []
	for i in range(floori(a / C) - 3, floori(b / C) + 1):
		if chunks.has(i):
			for h: Hazard in chunks[i].hazards:
				if not h.dead and h.s > a - 12.0 and h.s < b:
					out.append(h)
	return out


## Есть ли сетка с этой стороны (-1 / 1) на отметке s
func net_at(s: float, sd: float) -> bool:
	var ch: Dictionary = chunks.get(floori(s / C), {})
	return not ch.is_empty() and sd in ch.nets


func solids_near(a: float, b: float) -> Array:
	var out := []
	for i in range(floori(a / C), floori(b / C) + 1):
		if chunks.has(i):
			for q: Vector4 in chunks[i].solids:
				if q.y > a and q.y < b:
					out.append(q)
	return out


func _build(ci: int) -> void:
	var s0 := ci * C
	tr.ensure(s0 + C + 60.0)
	var node := Node3D.new()
	add_child(node)
	var ch := {"node": node, "hazards": [], "solids": [], "nets": []}
	chunks[ci] = ch
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(seed_value, ci))
	var grid := PackedVector3Array()
	var half := ROWS / 2
	grid = _points(s0, -1, half)
	_steps = [
		func() -> void: ch.grid = grid + _points(s0, half, ROWS + 2),
		func() -> void: _terrain(node, s0, ch.grid),
		func() -> void:
			_scenery(ch, r, s0, ch.grid)
			ch.erase("grid"),
		func() -> void:
			_layout(ch, r, ci, s0)
			if racers > 1 and ci > 1 and s0 + C < tr.length - 5.0:
				_personal(ch, r, s0),
	]


static var _cols := PackedFloat32Array()


## Поперечные отсчёты: на трассе через метр, дальше всё реже
static func cols() -> PackedFloat32Array:
	if _cols.is_empty():
		var o: Array[float] = [18, 20, 23, 27, 32, 38, 45, 54, 65, 80, 105]
		for i in range(o.size() - 1, -1, -1):
			_cols.append(-o[i])
		for i in range(-16, 17):
			_cols.append(i)
		_cols.append_array(PackedFloat32Array(o))
	return _cols


## Высота по готовой сетке чанка: деревья стоят ровно на видимой поверхности
func _mesh_y(grid: PackedVector3Array, s0: float, d: float, s: float) -> float:
	var c := cols()
	var i := clampi(c.bsearch(d) - 1, 0, c.size() - 2)
	var fj := (s - s0) / (C / ROWS) + 1.0
	var j := clampi(int(fj), 0, ROWS + 1)
	var u := clampf((d - c[i]) / (c[i + 1] - c[i]), 0.0, 1.0)
	var q := j * c.size() + i
	return lerpf(lerpf(grid[q].y, grid[q + 1].y, u), lerpf(grid[q + c.size()].y, grid[q + c.size() + 1].y, u), fj - j)


## Точки рельефа, ряды from..to-1
func _points(s0: float, from: int, to: int) -> PackedVector3Array:
	var step := C / ROWS
	var cl := cols()
	var p := PackedVector3Array()
	for j in range(from, to):
		var s := s0 + j * step
		var pr := tr.profile(s)
		var c := pr[SkiTrack.CX]
		for d in cl:
			p.append(Vector3(c + d, tr.shape(pr, c + d, s), -s))
	return p


func _terrain(node: Node3D, s0: float, p: PackedVector3Array) -> void:
	var step := C / ROWS
	var cl := cols()
	var nc := cl.size()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in ROWS + 1:
		var s := s0 + j * step
		var pr := tr.profile(s)
		var w := pr[SkiTrack.HW]
		for i in nc:
			var q := (j + 1) * nc + i
			v.append(p[q])
			var across := p[q + (1 if i < nc - 1 else 0)] - p[q - (1 if i > 0 else 0)]
			n.append(across.cross(p[q + nc] - p[q - nc]).normalized())
			uv.append(Vector2(cl[i], s))
			uv2.append(Vector2(w, tr.wave_amount(pr, v[-1].x)))
			if j < ROWS and i < nc - 1:
				var a := j * nc + i
				idx.append_array([a, a + nc, a + nc + 1, a, a + nc + 1, a + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	Props.inst(m, node)


func _multi(node: Node3D, mesh: Mesh, list: Array[Transform3D], from := 0.0, to := 0.0, shade := GeometryInstance3D.SHADOW_CASTING_SETTING_ON) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = shade
	node.add_child(mi)


func _scenery(ch: Dictionary, r: RandomNumberGenerator, s0: float, grid: PackedVector3Array) -> void:
	var trees: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
	var rocks: Array[Transform3D] = []
	for i in int(th.density):
		var s := s0 + r.randf() * C
		var sd := -1.0 if r.randf() < 0.5 else 1.0
		var e := 3.0 + pow(r.randf(), 1.6) * 62.0
		var d := sd * (tr.half_width(s) + e)
		var x := tr.center(s) + d
		var y := _mesh_y(grid, s0, d, s) - 0.45 * tr.wave_amount(tr.profile(s), x)
		var sc := r.randf_range(0.75, 1.5)
		var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(sc, sc * r.randf_range(0.9, 1.25), sc))
		if r.randf() < 0.14:
			rocks.append(Transform3D(b, Vector3(x, y - 0.2, -s)))
		else:
			(trees[r.randi() % 3] as Array[Transform3D]).append(Transform3D(b, Vector3(x, y - 0.3, -s)))
		if e < 22.0 and s > 12.0:
			(ch.solids as Array).append(Vector4(x, s, 0.75 * sc, 4.0))
	for i in 3:                        # вдали — упрощённые деревья
		_multi(ch.node, Props.tree(th.prop, i), trees[i], 0.0, lod, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var low := Props.tree(th.prop, i, true)
		_multi(ch.node, low, trees[i], 0.0, lod, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		_multi(ch.node, low, trees[i], lod, 0.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_multi(ch.node, Props.rock(th, r.randi() % 3), rocks)
	var signs: Array[Transform3D] = []
	var poles: Array[Transform3D] = []
	for i in 4:
		var s := s0 + 5.0 + i * 10.0
		var face := Basis(Vector3.UP, -atan(tr.heading(s)))
		for sd: float in [-1.0, 1.0]:
			var lean := Basis.from_euler(Vector3(r.randf_range(-0.05, 0.05), 0, r.randf_range(-0.06, 0.06)))
			(signs if i % 2 == 0 else poles).append(Transform3D(lean * face, tr.point(tr.center(s) + sd * (tr.half_width(s) + 0.4), s, -0.5 * tr.powder(s))))
	_multi(ch.node, Props.pole(th.line), signs)
	_multi(ch.node, Props.pole(th.line, false), poles)
	_nets(ch, r, s0)


## Защитная сетка: снаружи виражей и кое-где на прямых. Лыжника она ловит, см. Main._nets
func _nets(ch: Dictionary, r: RandomNumberGenerator, s0: float) -> void:
	if s0 < C or tr.powder(s0) + tr.powder(s0 + C * 0.5) + tr.powder(s0 + C) > 0.02:
		return
	var turn := tr.heading(s0 + C) - tr.heading(s0)
	var posts: Array[Transform3D] = []
	for sd: float in [-1.0, 1.0]:
		var outer := -turn * sd > 0.10
		if r.randf() > (0.85 if outer else 0.10):
			continue
		(ch.nets as Array).append(sd)
		var g := Geo.new()
		var last := Vector3.ZERO
		for i in 21:
			var s := s0 + i * 2.0
			var x := tr.center(s) + sd * (tr.half_width(s) + NET)
			var p := tr.point(x, s)
			if i % 2 == 0:
				posts.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(0.0, 0.06)), p))
			if i > 0:
				var sag0 := 0.0 if i % 2 else 0.07
				var sag1 := 0.07 - sag0
				g.net(last, p, 1.58 - sag0, 1.58 - sag1, Color("d4532a"))
			last = p
		Props.inst(g.commit(), ch.node).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multi(ch.node, Props.net_pole(), posts)


func _add(ch: Dictionary, kind: String, off: float, s: float, params := {}) -> Hazard:
	var h := Hazard.new()
	(ch.node as Node3D).add_child(h)
	h.setup(tr, kind, tr.center(s) + off, s, params)
	(ch.hazards as Array).append(h)
	return h


func _coins(ch: Dictionary, r: RandomNumberGenerator, s0: float, n: int) -> void:
	var w := tr.half_width(s0 + 10.0) - 3.0
	var a := r.randf_range(-w, w) * 0.6
	var amp := r.randf_range(0.0, w * 0.5)
	for i in n:
		_add(ch, "coin", clampf(a + sin(i * 0.6) * amp, -w, w), s0 + i * 3.6)


## Личные ворота: по одним на гонщика в каждом куске, в стороне от ловушек
func _personal(ch: Dictionary, r: RandomNumberGenerator, s0: float) -> void:
	for i in racers:
		for attempt in 12:
			var s := s0 + 3.0 + (i + r.randf() * 0.8) * (C - 4.0) / racers
			var w := tr.half_width(s) - 3.5
			var off := r.randf_range(-w, w)
			var free := true
			for h: Hazard in ch.hazards:
				var long: float = h.d.get("l", 0.0) if h.kind in ["pit", "ice"] else h.d.get("len", 0.0)
				if h.kind != "coin" and s > h.s - 5.0 and s < h.s + long + 6.0 and (absf(tr.center(s) + off - h.x) < 5.0 or h.kind in ["log", "spikes", "pit"]):
					free = false
			if free:
				_add(ch, "gate", off, s, {"half": 2.3, "c": RACERS[i][1], "owner": i})
				break


const GATE_STEP := 23.0

## Точность: частые ворота змейкой, к финишу всё уже
func _precise(ch: Dictionary, s0: float) -> void:
	for n in range(ceili((s0 - 75.0) / GATE_STEP), ceili((s0 + C - 75.0) / GATE_STEP)):
		var s := 75.0 + n * GATE_STEP
		if n < 0 or s > tr.length - 25.0:
			continue
		var a := _gate_off(n)
		var c := Color("c8283a") if n % 2 == 0 else Color("2458b8")
		_add(ch, "gate", a, s, {"half": lerpf(2.4, 1.5, clampf(s / 1300.0, 0.0, 1.0)), "c": c, "precise": true})
		var r := RandomNumberGenerator.new()
		r.seed = hash(Vector2i(seed_value + 5, n))
		var mid := (a + _gate_off(n + 1)) * 0.5
		var off := mid + (5.5 + r.randf() * 2.0) * (-1.0 if r.randf() < 0.5 else 1.0)
		if r.randf() < 0.55 and absf(off) < tr.half_width(s) and s + 11.0 < tr.length - 25.0:   # камень рядом с линией
			_add(ch, "rock", off, s + 11.0, {"sc": 1.0, "r": 1.2, "h": 1.3})


func _gate_off(n: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(seed_value, n))
	return (1.0 if n % 2 == 0 else -1.0) * r.randf_range(0.8, 4.6)


func _layout(ch: Dictionary, r: RandomNumberGenerator, ci: int, s0: float) -> void:
	if ci == 0:
		_add(ch, "arch", 0.0, 9.0, {"text": "СТАРТ", "board": (th.name as String).to_upper(), "c": Color("1f3f78")})
	if s0 <= tr.length and tr.length < s0 + C:
		_add(ch, "arch", 0.0, tr.length, {"text": "ФИНИШ", "board": "БЕШЕНЫЙ СПУСК", "c": Color("a8242f")})
	if precise:
		_precise(ch, s0)
		return
	if ci < 1 or s0 + C > tr.length - 5.0:
		return
	if ci == 1:
		_coins(ch, r, s0 + 5.0, 8)
		return
	var df := tr.difficulty(s0)
	var w := tr.half_width(s0 + 20.0)
	if tr.has_drop(s0 - 12.0, s0 + C):   # обрыв сам по себе трамплин
		calm = maxi(calm, 1)
	if calm > 0:                       # зона приземления — без смертельного
		calm -= 1
		if r.randf() < 0.6:
			_coins(ch, r, s0 + 12.0, 7)
		return
	var bag: Dictionary = th.bag.duplicate()
	if racers > 1:                     # общий слалом путался бы с личными воротами
		bag.erase("slalom")
	var mid := s0 + 20.0
	var soft := tr.powder(s0) + tr.powder(mid) + tr.powder(s0 + C) > 0.05
	if soft:                           # на живой поверхности — только то, что умеет качаться
		for k: String in bag.keys():
			if k not in ["trees", "coins", "snowmen", "slalom", "boulder"]:
				bag.erase(k)
	elif tr.pipe(mid) > 1.0:             # эти ловушки рассчитаны на ровное сечение
		for k: String in ["log", "hammer", "gap"]:
			bag.erase(k)
	elif absf(tr.tilt(mid)) > 0.07 or tr.ridge(mid) > 1.0:
		bag.erase("hammer")
	var total := 0
	for k: String in bag:
		total += int(bag[k]) if k != last_kind else 0
	var roll := r.randi_range(1, total)
	var kind := ""
	for k: String in bag:
		if k == last_kind:
			continue
		roll -= int(bag[k])
		if roll <= 0:
			kind = k
			break
	last_kind = kind
	var sd := -1.0 if r.randf() < 0.5 else 1.0
	var extra := true
	match kind:
		"trees":
			var n := r.randi_range(3, 4 + int(df * 4.0))
			for i in n:
				var s := s0 + 5.0 + i * (30.0 / n)
				var off := r.randf_range(-w + 1.5, w - 1.5)
				if r.randf() < 0.72:
					_add(ch, "tree", off, s, {"v": r.randi() % 3, "sc": r.randf_range(0.8, 1.15), "r": 0.95, "h": 4.0})
				else:
					_add(ch, "rock", off, s, {"sc": r.randf_range(0.8, 1.2), "r": 1.2, "h": 1.3})
		"ramp", "gap":
			var big := r.randf() < 0.4
			var gap := kind == "gap"
			var half := 4.6 if gap else r.randf_range(2.6, 3.6)
			var l := 13.0 if big else 10.0
			var h := 3.4 if big else 2.2
			var off := r.randf_range(-w + half + 1.0, w - half - 1.0) * (0.5 if gap else 0.9)
			var a := s0 + 12.0
			var rx := tr.center(a) + off
			_add(ch, "ramp", off, a, {"len": l, "h": h, "half": half})
			var lip := a + l
			var dir := tr.heading(a + l * 0.5)
			if gap:
				_add(ch, "pit", 0.0, lip + 2.0, {"w": w * 2.0 + 4.0, "l": 6.0 + 2.0 * df})
			var v := 27.0
			var lx := rx + dir * l
			var y0 := tr.height(lx, lip) + h
			var vy := v * ((tr.height(lx, lip) - tr.height(lx, lip - 2.0)) / 2.0 + 1.7 * h / l)
			for i in range(1, 7):
				var t := i * 0.17
				var c := _add(ch, "coin", lx + dir * v * t - tr.center(lip + v * t), lip + v * t, {"y": y0 + vy * t - 10.0 * t * t + 0.9})
				c.d.air = true
			if big and r.randf() < 0.6:
				var rings: Array[Color] = [Color("38e0ff"), Color("ffcf3d"), Color("ff5ad0")]
				var rt := 3 * 0.17
				_add(ch, "ring", lx + dir * v * rt - tr.center(lip + v * rt), lip + v * rt, {"y": y0 + vy * rt - 10.0 * rt * rt + 1.3, "c": rings[r.randi() % rings.size()]})
			calm = 1
			extra = false
		"coins":
			_coins(ch, r, s0 + 3.0, 10)
			var bx := r.randf_range(-w + 3, w - 3)
			if not soft:
				_add(ch, "boost", bx, s0 + 10.0)
			extra = false
		"buff":
			var kinds: Array = Buffs.INFO.keys()
			_add(ch, "buff", r.randf_range(-w + 3, w - 3), s0 + 6.0, {"buff": kinds[r.randi() % kinds.size()]})
			_coins(ch, r, s0 + 14.0, 7)
			extra = false
		"slalom":
			var cs: Array[Color] = [Color("c8283a"), Color("2458b8"), Color("c8283a")]
			for i in 3:
				_add(ch, "gate", sd * (w - 5.0) * r.randf_range(0.25, 0.75), s0 + 6.0 + i * 13.0, {"half": 2.6, "c": cs[i]})
				sd = -sd
			extra = false
		"snowmen":
			for i in 5:
				_add(ch, "snowman", r.randf_range(-w + 2, w - 2), s0 + 6.0 + i * 6.0)
		"hammer":
			_add(ch, "hammer", -w * 0.5 + 0.5, s0 + 14.0, {"ph": r.randf() * TAU})
			_add(ch, "hammer", w * 0.5 - 0.5, s0 + (14.0 if df < 0.3 else 28.0), {"ph": r.randf() * TAU})
		"log":
			_add(ch, "log", -sd * (w + 1.0) * -1.0, s0 + 20.0, {"side": sd, "l": w * r.randf_range(1.15, 1.6)})
		"boulder":
			for i in (1 if df < 0.35 else 2):
				_add(ch, "boulder", r.randf_range(-w + 3, w - 3), s0 + 8.0 + i * 20.0)
		"trap":
			for i in 4 + int(df * 3.0):
				_add(ch, "trap", r.randf_range(-w + 1.5, w - 1.5), s0 + 6.0 + i * 5.0)
		"pit":
			var pw := w * r.randf_range(0.8, 1.15)
			_add(ch, "pit", sd * (w - pw * 0.5 + 1.0), s0 + 8.0, {"w": pw, "l": 6.0})
			_add(ch, "pit", -sd * (w - pw * 0.5 + 1.0), s0 + 28.0, {"w": pw, "l": 6.0})
		"spikes":
			_add(ch, "spikes", 0.0, s0 + 10.0, {"n": int(w * 2.0 / 2.3), "ph": r.randf() * 5.0, "wave": 0.14 * sd})
			if df > 0.3:
				_add(ch, "spikes", 0.0, s0 + 28.0, {"n": int(w * 2.0 / 2.3), "ph": r.randf() * 5.0, "wave": -0.14 * sd})
		"ice":
			_add(ch, "ice", sd * w * 0.3, s0 + 5.0, {"w": w * 1.3, "l": 24.0})
			for i in 3:
				_add(ch, "rock", r.randf_range(-w + 2, w - 2), s0 + 12.0 + i * 9.0, {"sc": 1.0, "r": 1.2, "h": 1.3})
	if extra and r.randf() < 0.45:
		_coins(ch, r, s0 + 8.0, 6)
