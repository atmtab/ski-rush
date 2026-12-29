class_name Geo
extends RefCounted
## Сборщик моделей: лофты, трубы, сколотые камни, карточки хвои — всё в один меш.
## Каждая вершина несёт цвет, номер материала (UV2.x) и сколько на ней лежит снега (UV2.y).
## UV.x — насколько вершину качает ветер, UV.y — запас для карточек.

enum {FABRIC, BARK, WOOD, METAL, PAINT, RUBBER, SNOW, RUST, KNIT, ROCK, EMBER, MIRROR, LAMP, SKIN, GOLD}
const LAYERS: Array[String] = ["m_fabric", "m_bark", "m_wood", "m_metal", "m_paint", "m_rubber", "snow", "m_rust", "m_knit", "rock"]
const SPRUCE := Rect2(0.0, 0.0, 0.5, 0.5)
const LARCH := Rect2(0.5, 0.0, 0.5, 0.5)
const LEAVES := Rect2(0.0, 0.5, 0.5, 0.5)
const NET := Rect2(0.5, 0.5, 0.5, 0.5)

static var _mat: ShaderMaterial
static var _leaf: ShaderMaterial

var xf := Transform3D.IDENTITY         # текущее положение детали
var mat := PAINT
var col := Color.WHITE
var snow := 0.0
var sway := 0.0
var solid := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array(), "m": PackedVector2Array(), "i": PackedInt32Array()}
var leaf := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array(), "m": PackedVector2Array(), "i": PackedInt32Array()}
var _noise := FastNoiseLite.new()


static func prop_mat() -> ShaderMaterial:
	if not _mat:
		var list: Array[Image] = []
		for n in LAYERS:
			var img: Image = (load("res://textures/%s.png" % n) as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			if not img.has_mipmaps():
				img.generate_mipmaps()
			list.append(img)
		var arr := Texture2DArray.new()
		arr.create_from_images(list)
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/prop.gdshader")
		_mat.set_shader_parameter("mats", arr)
	return _mat


static func leaf_mat() -> ShaderMaterial:
	if not _leaf:
		_leaf = ShaderMaterial.new()
		_leaf.shader = preload("res://shaders/leaf.gdshader")
		_leaf.set_shader_parameter("cards", Props.texture("cards"))
	return _leaf


func _init() -> void:
	_noise.seed = 3
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2


## Выбор материала для следующих деталей
func use(m: int, c: Color, sn := 0.0) -> Geo:
	mat = m
	col = c
	snow = sn
	sway = 0.0
	return self


func at(x: float, y: float, z: float, rot := Vector3.ZERO, sc := Vector3.ONE) -> Geo:
	xf = Transform3D(Basis.from_euler(rot) * Basis.from_scale(sc), Vector3(x, y, z))
	return self


func home() -> Geo:
	xf = Transform3D.IDENTITY
	return self


func noise(p: Vector3) -> float:
	return _noise.get_noise_3dv(p)


func _put(d: Dictionary, p: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	d.v.append(p)
	d.n.append(n)
	d.c.append(c)
	d.u.append(uv)
	d.m.append(Vector2(mat, snow))


## Лицевая сторона в Godot — по часовой стрелке; порядок вершин подбирается по нормали
func _tri(d: Dictionary, a: int, b: int, c: int) -> void:
	var v: PackedVector3Array = d.v
	var n: PackedVector3Array = d.n
	var g := (v[b] - v[a]).cross(v[c] - v[a])
	if g.length_squared() < 1e-14:
		return
	if g.dot(n[a] + n[b] + n[c]) > 0.0:
		d.i.append_array([a, c, b])
	else:
		d.i.append_array([a, b, c])


## Сетка cols×rows в локальных координатах; wrap — замкнута по столбцам.
## mid(j) — центр ряда: по нему нормали разворачиваются наружу. sharp — огранённая поверхность.
func grid(p: PackedVector3Array, cols: int, rows: int, wrap: bool, mid: PackedVector3Array, colors := PackedColorArray(), sharp := false) -> void:
	var q := PackedVector3Array()
	q.resize(p.size())
	for i in p.size():
		q[i] = xf * p[i]
	var paint := not colors.is_empty()
	var span := cols if wrap else cols - 1
	if sharp:
		for j in rows - 1:
			var ctr := xf * ((mid[j] + mid[j + 1]) * 0.5)
			for i in span:
				var a := j * cols + i
				var b := j * cols + (i + 1) % cols
				for t: Array in [[a, b, b + cols], [a, b + cols, a + cols]]:
					var n := (q[t[1]] - q[t[0]]).cross(q[t[2]] - q[t[0]])
					if n.length_squared() < 1e-14:
						continue
					n = n.normalized()
					if n.dot((q[t[0]] + q[t[1]] + q[t[2]]) / 3.0 - ctr) < 0.0:
						n = -n
					var s: int = solid.v.size()
					for k in 3:
						_put(solid, q[t[k]], n, colors[t[k]] if paint else col, Vector2(sway, 0))
					_tri(solid, s, s + 1, s + 2)
		return
	var base: int = solid.v.size()
	var norms := PackedVector3Array()
	var vote := 0.0                        # куда смотрит вся сетка: наружу или внутрь
	for j in rows:
		var ctr := xf * mid[j]
		for i in cols:
			var a := j * cols + i
			var l := j * cols + (posmod(i - 1, cols) if wrap else maxi(i - 1, 0))
			var r := j * cols + ((i + 1) % cols if wrap else mini(i + 1, cols - 1))
			var u := q[mini(j + 1, rows - 1) * cols + i]
			var w := q[maxi(j - 1, 0) * cols + i]
			var n := (q[r] - q[l]).cross(u - w)
			n = n.normalized() if n.length_squared() > 1e-14 else Vector3.ZERO
			vote += n.dot(q[a] - ctr)
			norms.append(n)
	var turn := -1.0 if vote < 0.0 else 1.0
	for i in q.size():
		var n := norms[i] * turn
		if n == Vector3.ZERO:              # полюс: берём направление от центра
			var c := q[i] - xf * mid[i / cols]
			n = c.normalized() if c.length_squared() > 1e-10 else xf.basis.y.normalized() * (1.0 if i > q.size() / 2 else -1.0)
		_put(solid, q[i], n, colors[i] if paint else col, Vector2(sway, 0))
	for j in rows - 1:
		for i in span:
			var a := base + j * cols + i
			var b := base + j * cols + (i + 1) % cols
			_tri(solid, a, b, b + cols)
			_tri(solid, a, b + cols, a + cols)


func _cap(ring: PackedVector3Array, n: Vector3) -> void:
	var c := Vector3.ZERO
	for p in ring:
		c += p
	var b: int = solid.v.size()
	n = (xf.basis * n).normalized()
	_put(solid, xf * (c / ring.size()), n, col, Vector2(sway, 0))
	for p in ring:
		_put(solid, xf * p, n, col, Vector2(sway, 0))
	for i in ring.size():
		_tri(solid, b, b + 1 + i, b + 1 + (i + 1) % ring.size())


## Тело вращения с произвольными сечениями вдоль Y.
## keys: [y, радиус x, радиус z, сдвиг x, сдвиг z]; pw — показатель суперэллипса (2 — овал, 5 — почти короб);
## fold — глубина складок; paint(угол 0..1, высота 0..1, y) -> Color
func loft(keys: Array, rows: int, seg: int, fold := 0.0, pw := 2.0, paint := Callable(), fold_f := 5.0) -> void:
	var p := PackedVector3Array()
	var mid := PackedVector3Array()
	var cs := PackedColorArray()
	var nk := keys.size() - 1
	for j in rows + 1:
		var f := float(j) / rows * nk
		var i := mini(int(f), nk - 1)
		var t := f - i
		var k: Array[float] = []
		for q in 5:
			var g := func(z: int) -> float: return keys[clampi(z, 0, nk)][q] if keys[clampi(z, 0, nk)].size() > q else 0.0
			k.append(cubic_interpolate(g.call(i), g.call(i + 1), g.call(i - 1), g.call(i + 2), t))
		var c := Vector3(k[3], k[0], k[4])
		mid.append(c)
		for a in seg:
			var an := a * TAU / seg
			var ca := cos(an)
			var sa := sin(an)
			var e := pow(pow(absf(ca), pw) + pow(absf(sa), pw), -1.0 / pw)
			var v := Vector3(ca * e * maxf(k[1], 0.0), 0, sa * e * maxf(k[2], 0.0))
			if fold > 0.0:
				var w := noise(xf.origin * 3.0 + Vector3(ca * 1.2, k[0] * fold_f, sa * 1.2)) + 0.6 * noise(Vector3(ca * 2.5 + 9.0, k[0] * fold_f * 2.4 + an, sa * 2.5))
				v *= 1.0 + w * fold
			p.append(c + v)
			if paint.is_valid():
				cs.append(paint.call(float(a) / seg, float(j) / rows, k[0]))
	grid(p, seg, rows + 1, true, mid, cs)
	_cap(p.slice(0, seg), Vector3.DOWN)
	_cap(p.slice(rows * seg), Vector3.UP)


## Труба по точкам; r — радиусы в тех же точках
func tube(pts: Array, r: Array, seg := 6, closed := false, cap := true) -> void:
	var p := PackedVector3Array()
	var mid := PackedVector3Array()
	var n := pts.size()
	var side := Vector3.ZERO
	var rows := n + (1 if closed else 0)
	for j in rows:
		var i := j % n
		var a: Vector3 = pts[posmod(i - 1, n)] if closed else pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[(i + 1) % n] if closed else pts[mini(i + 1, n - 1)]
		var d := (b - a).normalized()
		if side == Vector3.ZERO:
			side = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - d * side.dot(d)).normalized()
		var up := d.cross(side)
		var c: Vector3 = pts[i]
		var rr: float = r[mini(i, r.size() - 1)]
		mid.append(c)
		for k in seg:
			var an := k * TAU / seg
			p.append(c + (side * cos(an) + up * sin(an)) * rr)
	grid(p, seg, rows, true, mid)
	if cap and not closed:
		_cap(p.slice(0, seg), ((pts[0] as Vector3) - pts[1]).normalized())
		_cap(p.slice((rows - 1) * seg), ((pts[n - 1] as Vector3) - pts[n - 2]).normalized())


func rod(a: Vector3, b: Vector3, r0: float, r1 := -1.0, seg := 6) -> void:
	tube([a, b], [r0, r0 if r1 < 0.0 else r1], seg)


## Брусок с фасками
func box(sx: float, sy: float, sz: float, bev := 0.12) -> void:
	var b := minf(sx, minf(sy, sz)) * bev
	var h := Vector3(sx, sy, sz) * 0.5
	var p := PackedVector3Array()
	for l: Array in [[-h.y, b], [-h.y + b, 0.0], [h.y - b, 0.0], [h.y, b]]:
		var x: float = h.x - l[1]
		var z: float = h.z - l[1]
		for q: Array in [[x, z - b], [x - b, z], [-x + b, z], [-x, z - b], [-x, -z + b], [-x + b, -z], [x - b, -z], [x, -z + b]]:
			p.append(Vector3(q[0], l[0], q[1]))
	grid(p, 8, 4, true, PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]), PackedColorArray(), true)
	_cap(p.slice(0, 8), Vector3.DOWN)
	_cap(p.slice(24), Vector3.UP)


## Шар; bump — неровность, f — её частота
func ball(r: float, seg := 12, bump := 0.0, f := 1.5, sc := Vector3.ONE) -> void:
	var p := PackedVector3Array()
	var mid := PackedVector3Array()
	var rows := maxi(4, int(seg * 0.6))
	for j in rows + 1:
		var a := PI * j / rows
		mid.append(Vector3.ZERO)
		for i in seg:
			var v := Vector3(sin(a) * cos(i * TAU / seg), -cos(a), sin(a) * sin(i * TAU / seg))
			p.append(v * sc * r * (1.0 + bump * (noise(v * f + xf.origin) + 0.5 * noise(v * f * 2.7))))
	grid(p, seg, rows + 1, true, mid)


## Камень: шар, стёсанный случайными плоскостями
func stone(r: float, sd: int, seg := 18, sc := Vector3.ONE, planes := 14, flat := 0.74) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = sd
	var pl: Array[Vector4] = []
	for i in planes:
		var y := 1.0 - 2.0 * (i + 0.5) / planes      # равномерно по сфере, со сдвигом
		var a := i * 2.39996 + sd
		var v := (Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y)) + Vector3(g.randfn(), g.randfn(), g.randfn()) * 0.22).normalized()
		pl.append(Vector4(v.x, v.y, v.z, g.randf_range(flat, 0.97)))
	var p := PackedVector3Array()
	var mid := PackedVector3Array()
	var rows := int(seg * 0.65)
	for j in rows + 1:
		var a := PI * j / rows
		mid.append(Vector3.ZERO)
		for i in seg:
			var v := Vector3(sin(a) * cos(i * TAU / seg), -cos(a), sin(a) * sin(i * TAU / seg))
			var d := 1.12
			for q in pl:
				var k := v.x * q.x + v.y * q.y + v.z * q.z
				if k > 0.05:
					d = minf(d, q.w / k)
			p.append(v * sc * r * d * (1.0 + 0.07 * noise(v * 3.0 + Vector3(sd, 0, 0))))
	grid(p, seg, rows + 1, true, mid)


## Ледяной кристалл: гранёная призма со скошенной вершиной
func crystal(r: float, h: float, sd: int) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = sd
	var p := PackedVector3Array()
	var tip := Vector3(g.randf_range(-0.4, 0.4) * r, h, g.randf_range(-0.4, 0.4) * r)
	var n := 6
	var ks: Array[float] = []
	for i in n:
		ks.append(g.randf_range(0.8, 1.15))
	for l: Array in [[-0.1, 1.0], [0.45, 0.93], [0.74, 0.78], [1.0, 0.0]]:
		for i in n:
			var a := i * TAU / n
			var y: float = l[0] * h - (0.0 if l[1] == 0.0 or l[0] < 0.5 else ks[i] * r * 0.5)
			p.append(Vector3(cos(a) * r * ks[i] * l[1], y, sin(a) * r * ks[i] * l[1]) if l[1] > 0.0 else tip)
	grid(p, n, 4, true, PackedVector3Array([Vector3.ZERO, Vector3(0, h * 0.45, 0), Vector3(0, h * 0.6, 0), Vector3(0, h * 0.7, 0)]), PackedColorArray(), true)


## Наметённый холмик у основания
func mound(r: float, h: float, tint := Color.WHITE) -> void:
	var keep := [mat, col, snow]
	use(SNOW, tint, 1.0)
	var p := PackedVector3Array()
	var mid := PackedVector3Array()
	for j in 5:
		var t := j / 4.0
		mid.append(Vector3(0, -h * 3.0, 0))
		for i in 12:
			var a := i * TAU / 12
			var k := 1.0 + 0.25 * noise(Vector3(cos(a), sin(a), r) * 1.4)
			p.append(Vector3(cos(a) * r * (1.0 - t) * k, h * (1.0 - pow(1.0 - t, 2.0)) - 0.06 * (1.0 - t), sin(a) * r * (1.0 - t) * k))
	grid(p, 12, 5, true, mid)
	mat = keep[0]
	col = keep[1]
	snow = keep[2]


## Полотно: f(u, v) -> точка; качается по sw(u, v)
func cloth(nx: int, ny: int, f: Callable, sw: Callable, paint := Callable()) -> void:
	var base: int = solid.v.size()
	for j in ny + 1:
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / ny
			var p: Vector3 = f.call(u, v)
			var n := ((f.call(u + 0.02, v) as Vector3) - p).cross((f.call(u, v + 0.02) as Vector3) - p).normalized()
			_put(solid, xf * p, (xf.basis * n).normalized(), paint.call(u, v) if paint.is_valid() else col, Vector2(sw.call(u, v), 0))
	for j in ny:
		for i in nx:
			var a := base + j * (nx + 1) + i
			_tri(solid, a, a + 1, a + nx + 2)
			_tri(solid, a, a + nx + 2, a + nx + 1)


## Карточка ветки: основание в origin, растёт вдоль -Z матрицы t, лицом по Y; droop — провисание
func card(t: Transform3D, w: float, l: float, r: Rect2, droop := 0.0, n := 3, puff := Vector3.ZERO) -> void:
	var base: int = leaf.v.size()
	var wide := 3 if n > 1 else 2
	for j in n + 1:
		var v := float(j) / n
		for i in wide:
			var u := float(i) / (wide - 1)
			var p := Vector3((u - 0.5) * w, -droop * v * v * l - absf(u - 0.5) * w * 0.28, -v * l * (1.0 - 0.18 * absf(droop) * v))
			var q := xf * (t * p)
			var nn := (xf.basis * (t.basis.y + puff)).normalized()
			_put(leaf, q, nn, col, Vector2(r.position.x + (0.012 + 0.976 * u) * r.size.x, r.position.y + (0.012 + 0.976 * (1.0 - v)) * r.size.y))
			leaf.m[-1] = Vector2(sway * v, snow)
	for j in n:
		for i in wide - 1:
			var a := base + j * wide + i
			_tri(leaf, a, a + 1, a + wide + 1)
			_tri(leaf, a, a + wide + 1, a + wide)


## Пролёт защитной сетки между точками a и b
func net(a: Vector3, b: Vector3, ha: float, hb: float, c: Color) -> void:
	use(0, c, 0.0)
	var base: int = leaf.v.size()
	var n := (b - a).cross(Vector3.UP).normalized() * 0.6 + Vector3.UP * 0.7
	var lx := NET.position.x + 0.004
	var hx := NET.end.x - 0.004
	for q: Array in [[a, 0.12, lx, 1.0], [b, 0.12, hx, 1.0], [b, hb, hx, 0.0], [a, ha, lx, 0.0]]:
		_put(leaf, (q[0] as Vector3) + Vector3(0, q[1], 0), n, c, Vector2(q[2], lerpf(NET.position.y + 0.004, NET.end.y - 0.004, q[3])))
	_tri(leaf, base, base + 1, base + 2)
	_tri(leaf, base, base + 2, base + 3)


## into — дописать поверхности в готовый меш; over — свой материал для сплошной части
func commit(into: ArrayMesh = null, over: Material = null) -> ArrayMesh:
	var out := into if into else ArrayMesh.new()
	for d: Dictionary in [solid, leaf]:
		if d.v.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = d.v
		a[Mesh.ARRAY_NORMAL] = d.n
		a[Mesh.ARRAY_COLOR] = d.c
		a[Mesh.ARRAY_TEX_UV] = d.u
		a[Mesh.ARRAY_TEX_UV2] = d.m
		a[Mesh.ARRAY_INDEX] = d.i
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(out.get_surface_count() - 1, (over if over else prop_mat()) if is_same(d, solid) else leaf_mat())
	return out
