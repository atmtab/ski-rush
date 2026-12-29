class_name Props
extends RefCounted
## Библиотека моделей: деревья, камни, вешки, рамки. Геометрию строит Geo.

const SPOKES := 0.618 * TAU

static var _cache := {}
static var _tex := {}
static var _ice: ShaderMaterial


## Упакованная текстура с мип-уровнями (лежит в textures/, создаётся tools/make_textures.py)
static func texture(n: String) -> Texture2D:
	if not _tex.has(n):
		var img: Image = (load("res://textures/%s.png" % n) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.generate_mipmaps()
		_tex[n] = ImageTexture.create_from_image(img)
	return _tex[n]


## Прозрачный на вид лёд: отражение неба по Френелю и подсветка изнутри
static func ice_mat() -> ShaderMaterial:
	if not _ice:
		_ice = ShaderMaterial.new()
		_ice.shader = preload("res://shaders/gloss.gdshader")
		_ice.set_shader_parameter("tex", texture("ice"))
	return _ice


## Готовый меш по ключу; make собирает его один раз
static func simple(key: String, make: Callable) -> ArrayMesh:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


static func inst(m: Mesh, parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.position = pos
	parent.add_child(i)
	return i


static func rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	return r


# ------------------------------------------------------------ деревья
## far — упрощённая модель для дальних кусков трассы
static func tree(kind: String, variant: int, far := false) -> ArrayMesh:
	return simple("tree%s%d%s" % [kind, variant, far], func() -> ArrayMesh:
		var g := Geo.new()
		var r := rng(kind + str(variant))
		match kind:
			"pine":
				conifer(g, r, 8.0 + variant * 0.9, 1.75 + 0.16 * variant, [Color("3f5440"), Color("374f42"), Color("485a42")][variant], 0.95, far, Geo.SPRUCE)
			"autumn":
				if variant < 2:
					conifer(g, r, 8.2 + variant, 1.6 + 0.2 * variant, [Color("c98a3a"), Color("b46a30")][variant], 0.35, far, Geo.LARCH)
				else:
					birch(g, r, far)
			"lights":
				conifer(g, r, 7.6 + variant * 0.8, 1.75 + 0.15 * variant, Color("3a5650"), 0.8, far, Geo.SPRUCE)
				_garland(g, 7.6 + variant * 0.8, 1.6 + 0.15 * variant, 26 if far else 54)
			"dead":
				burnt(g, r, far)
			"cactus":
				saguaro(g, r, variant, far)
			"ice":
				return _ice_cluster(r, far)
		return g.commit())


## Хвойное дерево: ствол и мутовки ветвей, внизу обвисших под снегом
static func conifer(g: Geo, r: RandomNumberGenerator, h: float, rad: float, c: Color, sn: float, far: bool, uv: Rect2) -> void:
	g.home().use(Geo.BARK, Color("6a5444"), 0.5)
	g.tube([Vector3(0, -0.6, 0), Vector3(0.03, h * 0.3, 0), Vector3(-0.02, h * 0.7, 0.02), Vector3(0, h * 0.97, 0)], [0.21, 0.15, 0.08, 0.02], 5 if far else 8, false, false)
	if not far:
		for i in 4:                        # корневые лапы
			var a := i * SPOKES
			g.rod(Vector3(cos(a) * 0.34, -0.25, sin(a) * 0.34), Vector3(cos(a) * 0.08, 0.5, sin(a) * 0.08), 0.09, 0.05, 5)
	var levels := 8 if far else 19
	var per := 4 if far else 6
	var k := 0
	for i in levels:
		var t := float(i) / (levels - 1)
		var y := lerpf(0.75, h * 0.94, pow(t, 0.92))
		var l := rad * pow(1.0 - t, 0.86) + 0.40
		for j in per if t < 0.85 else 3:
			k += 1
			var a := k * SPOKES + r.randf_range(-0.25, 0.25)
			var ln := l * r.randf_range(0.82, 1.14)
			var pitch := lerpf(-0.34, 0.16, t) + r.randf_range(-0.1, 0.1)
			var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, r.randf_range(-0.2, 0.2))
			g.use(0, c.lerp(Color("8a8a55"), r.randf() * 0.25).darkened(0.22 * (1.0 - t) + r.randf() * 0.12), sn * r.randf_range(0.7, 1.08))
			g.sway = 0.6 + t
			g.card(Transform3D(b, Vector3(0, y + r.randf_range(-0.12, 0.12), 0)), ln * (1.5 if far else 1.18) + 0.25, ln * 1.12, uv, 0.34 * (1.0 - 0.5 * t), 1 if far else 2, b.inverse() * Vector3(-sin(a), 0.35, -cos(a)) * 0.7)
	g.use(0, c.lightened(0.08), sn * 0.8)         # верхушка
	for j in 2:
		g.card(Transform3D(Basis(Vector3.UP, j * PI / 2) * Basis(Vector3.RIGHT, PI / 2), Vector3(0, h * 0.86, 0)), 0.55, h * 0.17, uv, 0.0, 1, Vector3.ZERO)
	if not far:
		g.home().mound(0.85, 0.42)


## Берёза с редкой осенней листвой
static func birch(g: Geo, r: RandomNumberGenerator, far: bool) -> void:
	var h := 8.6
	var top := Vector3(0.35, h, 0.1)
	g.home().use(Geo.BARK, Color("d9d3c8"), 0.35)
	g.tube([Vector3(0, -0.5, 0), Vector3(0.12, h * 0.35, 0.05), Vector3(0.1, h * 0.7, -0.05), top], [0.19, 0.14, 0.08, 0.015], 5 if far else 8)
	var leaf: Array[Color] = [Color("d9a13a"), Color("c9822e"), Color("b9602c"), Color("e0b552")]
	for i in 7 if far else 15:
		var t := 0.32 + 0.66 * i / (7.0 if far else 15.0)
		var a := i * SPOKES
		var dir := Vector3(cos(a), 1.1, sin(a)).normalized()
		var root := Vector3(0.1, h * t, 0)
		var l := 2.4 * (1.15 - t)
		var tip := root + dir * l
		if not far:
			g.use(Geo.BARK, Color("8a7e74"), 0.6)
			g.tube([root, root + dir * l * 0.5 + Vector3(0, 0.08, 0), tip], [0.05, 0.03, 0.01], 4)
		for j in 2 if far else 4:
			g.use(0, leaf[r.randi() % 4], 0.0)
			g.sway = 1.6
			var b := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(0.2, 1.4))
			var s := (2.0 if far else 1.35) * r.randf_range(0.8, 1.15)
			g.card(Transform3D(b, root + dir * l * r.randf_range(0.35, 0.9)), s, s, Geo.LEAVES, 0.1, 1, b.inverse() * dir)
	if not far:
		g.home().mound(0.7, 0.3)


## Гирлянда: провод по спирали и мелкие лампы
static func _garland(g: Geo, h: float, rad: float, n: int) -> void:
	var cs: Array[Color] = [Color("ffc26a"), Color("ff5a4a"), Color("6ad0ff"), Color("ffc26a"), Color("7dffb0")]
	for i in n:
		var t := float(i) / n
		var a := t * TAU * 7.0
		var rr := (rad * pow(1.0 - t, 0.8) + 0.25) * 0.94
		g.use(Geo.LAMP, cs[i % 5])
		g.at(cos(a) * rr, 0.75 + t * h * 0.88, sin(a) * rr)
		g.ball(0.05, 5)
	g.home()


## Обгоревшее дерево
static func burnt(g: Geo, r: RandomNumberGenerator, far: bool) -> void:
	var limb := func(me: Callable, a: Vector3, d: Vector3, l: float, w: float, depth: int) -> void:
		var pts := [a]
		var rs := [w]
		var p := a
		for i in 4:
			d = (d + Vector3(r.randf_range(-0.28, 0.28), r.randf_range(-0.05, 0.2), r.randf_range(-0.28, 0.28))).normalized()
			p += d * l / 4.0
			pts.append(p)
			rs.append(w * (1.0 - 0.235 * (i + 1)))
		g.tube(pts, rs, 4 if far or depth > 1 else 7)
		if depth < (2 if far else 3):
			for i in 3 if depth < 2 else 2:
				var q := r.randi_range(1, 4)
				var side := Vector3(r.randf_range(-1, 1), r.randf_range(0.1, 0.8), r.randf_range(-1, 1)).normalized()
				me.call(me, pts[q], (d * 0.45 + side).normalized(), l * r.randf_range(0.4, 0.62), float(rs[q]) * 0.62, depth + 1)
	g.home().use(Geo.BARK, Color("3a3030"), 0.35)
	limb.call(limb, Vector3(0, -0.4, 0), Vector3.UP, 5.4, 0.27, 0)
	if not far:
		g.use(Geo.EMBER, Color("2a2020"))    # тлеющее основание
		g.tube([Vector3(0, -0.4, 0), Vector3(0.02, 0.35, 0), Vector3(0, 0.75, 0.02)], [0.42, 0.32, 0.24], 9, false, false)


## Сагуаро: ребристый ствол, согнутые руки, колючки по рёбрам
static func saguaro(g: Geo, r: RandomNumberGenerator, variant: int, far: bool) -> void:
	var ribs := 11
	var c: Color = [Color("6f8a5a"), Color("7d9160"), Color("67825c")][variant]
	var column := func(pts: Array, rad: float) -> void:
		var seg := 10 if far else ribs * 4
		var p := PackedVector3Array()
		var mid := PackedVector3Array()
		var cs := PackedColorArray()
		var side := Vector3.RIGHT
		var n := pts.size() + 4
		for j in n:
			var i := mini(j, pts.size() - 1)
			var d: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - pts[maxi(i - 1, 0)]).normalized()
			side = (side - d * side.dot(d)).normalized()
			var up := d.cross(side)
			var q := maxi(0, j - pts.size() + 1) / 4.0     # купол
			var ctr: Vector3 = (pts[i] as Vector3) + d * rad * sin(q * PI / 2)
			mid.append(ctr - d * 0.05)
			for k in seg:
				var an := k * TAU / seg
				var rib := 0.0 if far else cos(an * ribs)
				var rr := rad * (1.0 + 0.10 * rib) * cos(q * PI / 2 * 0.98)
				p.append(ctr + (side * cos(an) + up * sin(an)) * rr)
				cs.append(c.lerp(Color("d8cfa4"), smoothstep(0.55, 1.0, rib) * 0.6).darkened(0.35 * smoothstep(0.0, -1.0, rib)))
		g.grid(p, seg, n, true, mid, cs)
	g.home().use(Geo.RUBBER, c, 0.12)
	var h := 4.0 + variant * 0.4
	var main := []
	for i in 7:
		main.append(Vector3(0.05 * sin(i * 0.9), -0.4 + i * h / 6.0, 0.04 * cos(i)))
	column.call(main, 0.36)
	for sd: float in ([-1.0, 1.0] if variant != 2 else [1.0]):
		var y := 1.3 + 0.7 * r.randf()
		var a := r.randf_range(-0.4, 0.4)
		var pts := []
		for q: Array in [[0.2, 0.0], [0.55, 0.0], [0.82, 0.1], [0.98, 0.38], [1.0, 0.8], [1.0, 1.3], [0.98, 1.6 + 0.4 * r.randf()]]:
			pts.append(Vector3(sd * q[0] * cos(a), y + q[1], q[0] * sin(a)))
		column.call(pts, 0.2)
	if not far:
		for i in 5:                        # цветы на макушке
			g.use(Geo.FABRIC, Color("f2e4d8") if i % 2 else Color("d85a7a"))
			g.at(cos(i * 1.3) * 0.17, h - 0.15, sin(i * 1.3) * 0.17).ball(0.07, 6)
		g.home().mound(0.7, 0.16)


static func _ice_cluster(r: RandomNumberGenerator, far: bool) -> ArrayMesh:
	var g := Geo.new()
	for i in 4 if far else 9:
		var a := i * SPOKES
		var big := i < 3
		var h := r.randf_range(2.6, 5.0) if big else r.randf_range(0.8, 2.0)
		var d := 0.35 * i * 0.7 if big else r.randf_range(0.7, 1.5)
		g.use(0, Color("8cc4dc").lerp(Color("d6eef6"), r.randf()))
		g.xf = Transform3D(Basis.from_euler(Vector3(sin(a) * 0.36, a, -cos(a) * 0.36) * (0.7 if big else 1.2)), Vector3(cos(a) * d, -0.1, sin(a) * d))
		g.crystal(r.randf_range(0.34, 0.52) if big else r.randf_range(0.14, 0.26), h, i + 3)
	var m := g.commit(null, ice_mat())
	var b := Geo.new()
	b.mound(1.7, 0.5)
	return b.commit(m)


# ------------------------------------------------------------ камни, вешки, сетка
static func rock(th: Dictionary, variant := 0) -> ArrayMesh:
	return simple("rock%s%d" % [th.name, variant], func() -> ArrayMesh:
		var g := Geo.new()
		var c: Color = (th.rock as Color).lerp(Color("8a8784"), 0.35)
		g.use(Geo.ROCK, c, 0.95)
		g.at(0, 0.42, 0).stone(1.12, 5 + variant * 7, 20, Vector3(1.1, 0.85, 1.0))
		g.at(0.95, 0.12, 0.35).stone(0.5, 9 + variant, 14)
		g.at(-0.8, 0.05, 0.6).stone(0.34, 13 + variant, 12)
		g.home().mound(1.75, 0.26)
		return g.commit())


## Вешка края трассы: стеклопластиковый шест, светоотражающие кольца, диск со знаком
static func pole(c: Color, disc := true) -> ArrayMesh:
	return simple("pole%s%s" % [c.to_html(), disc], func() -> ArrayMesh:
		var g := Geo.new()
		var dye := c.lerp(Color("b05a28"), 0.15)
		g.use(Geo.PAINT, Color("26282c"), 0.0).rod(Vector3(0, -0.6, 0), Vector3(0.015, 1.25, 0), 0.021, 0.019, 7)
		g.use(Geo.PAINT, dye).rod(Vector3(0.015, 1.25, 0), Vector3(0.02, 2.05, 0), 0.021, 0.019, 7)
		for y: float in [1.3, 1.95]:
			g.use(Geo.METAL, Color("e8eaec")).rod(Vector3(0.018, y, 0), Vector3(0.018, y + 0.055, 0), 0.0235, 0.0235, 7)
		g.use(Geo.RUBBER, Color("1a1b1d"), 0.9).at(0.02, 2.06, 0).ball(0.03, 7)
		if disc:
			g.use(Geo.PAINT, Color("e9e9e6"), 0.35).at(0.018, 1.62, 0.028, Vector3(PI / 2, 0, 0))
			g.loft([[-0.008, 0.19, 0.19], [0.008, 0.19, 0.19]], 1, 22)
			g.use(Geo.PAINT, dye).at(0.018, 1.62, 0.036, Vector3(PI / 2, 0, 0)).loft([[-0.004, 0.155, 0.155], [0.004, 0.155, 0.155]], 1, 22)
			g.use(Geo.PAINT, Color("e9e9e6"))
			for sd: float in [-1.0, 1.0]:      # шеврон «вниз по склону»
				g.at(0.018 + sd * 0.035, 1.62, 0.042, Vector3(0, 0, sd * -0.85)).box(0.11, 0.028, 0.004)
		g.home().mound(0.24, 0.1)
		return g.commit())


static func net_pole() -> ArrayMesh:
	return simple("net_pole", func() -> ArrayMesh:
		var g := Geo.new()
		g.use(Geo.PAINT, Color("b9bcc0"), 0.0).rod(Vector3(0, -0.6, 0), Vector3(0, 1.72, 0), 0.019, 0.017, 6)
		g.use(Geo.RUBBER, Color("c23a22"), 0.9).at(0, 1.74, 0).ball(0.035, 7)
		g.use(Geo.RUBBER, Color("202124"))
		for y: float in [0.25, 0.85, 1.5]:     # клипсы
			g.at(0, y, 0.02).box(0.05, 0.035, 0.04)
		g.home().mound(0.2, 0.1)
		return g.commit())


# ------------------------------------------------------------ рамки старта и финиша
## Алюминиевая ферма квадратного сечения с раскосами
static func truss(g: Geo, a: Vector3, b: Vector3, w: float, step := 0.55) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.BACK).normalized() * w * 0.5
	var u := d.cross(s).normalized() * w * 0.5
	var k := [s + u, s - u, -s - u, -s + u]
	for q: Vector3 in k:
		g.rod(a + q, b + q, 0.032, 0.032, 6)
	var n := maxi(1, int(a.distance_to(b) / step))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var p2 := a.lerp(b, float(i + 1) / n)
		for f in 4:
			g.rod(p + k[f], p + k[(f + 1) % 4], 0.014, 0.014, 4)
			if i < n:
				g.rod(p + k[f if i % 2 else (f + 1) % 4], p2 + k[(f + 1) % 4 if i % 2 else f], 0.014, 0.014, 4)


static func arch(w: float, c: Color, finish: bool) -> ArrayMesh:
	var g := Geo.new()
	var alu := Color("aeb2b8")
	var h := 7.4
	for sd: float in [-1.0, 1.0]:
		g.home().use(Geo.METAL, alu, 0.25)
		truss(g, Vector3(sd * w, -1.0, 0), Vector3(sd * w, h + 0.55, 0), 0.5)
		# бетонный балласт и защитный мат на стойке
		g.use(Geo.ROCK, Color("9a9a98"), 0.95).at(sd * w, 0.1, -0.5).box(1.5, 0.75, 0.7, 0.08)
		g.use(Geo.RUBBER, c.darkened(0.1), 0.6).at(sd * w, 0.0, 0)
		g.loft([[-0.8, 0.47, 0.47], [0.1, 0.48, 0.48], [0.95, 0.46, 0.46], [2.0, 0.48, 0.48], [2.1, 0.40, 0.40]], 16, 20, 0.035, 5.0)
		g.use(Geo.FABRIC, Color("ddddd8"), 0.0)
		for y: float in [0.62, 1.45]:
			g.at(sd * w, y, 0).loft([[-0.05, 0.495, 0.495], [0.05, 0.495, 0.495]], 1, 20, 0.0, 5.0)
		# колонка и прожектор
		g.use(Geo.RUBBER, Color("1c1d20"), 0.9).at(sd * (w - 0.75), 5.0, 0.1, Vector3(-0.2, sd * -0.4, 0)).box(0.5, 0.8, 0.45, 0.1)
		g.use(Geo.METAL, Color("55585e")).at(sd * (w - 0.75), 5.0, 0.36, Vector3(-0.2, sd * -0.4, 0)).box(0.4, 0.66, 0.02, 0.1)
		g.use(Geo.RUBBER, Color("26282c"), 0.8).at(sd * w, h + 0.75, 0.25, Vector3(0.5, 0, 0)).box(0.55, 0.36, 0.22)
		g.use(Geo.LAMP, Color("fff0d0")).at(sd * w, h + 0.70, 0.37, Vector3(0.5, 0, 0)).box(0.46, 0.27, 0.02)
		g.xf = Transform3D(Basis.IDENTITY, Vector3(sd * w, 0, 0))
		g.mound(1.25, 0.35)
		# растяжки
		g.home().use(Geo.METAL, Color("4a4d52"))
		for z: float in [-3.0, 3.0]:
			g.rod(Vector3(sd * w, h, 0), Vector3(sd * (w + 2.6), -0.4, z), 0.011, 0.011, 4)
		# флаг-перо
		var fx := sd * (w + 1.9)
		g.use(Geo.PAINT, Color("d8dade")).tube([Vector3(fx, -0.5, 1.0), Vector3(fx, 3.2, 1.0), Vector3(fx + 0.1, 4.2, 1.0), Vector3(fx + 0.5, 4.7, 1.0), Vector3(fx + 0.85, 4.62, 1.0)], [0.028, 0.02, 0.014, 0.01, 0.007], 6)
		g.use(Geo.FABRIC, c)
		g.cloth(6, 14, func(u: float, v: float) -> Vector3:
			var y := lerpf(0.9, 4.55, v)
			var full := 0.85 * smoothstep(0.0, 0.12, v)
			return Vector3(fx + 0.02 + u * full + 0.05 * smoothstep(0.7, 1.0, v), y + 0.1 * u * smoothstep(0.8, 1.0, v), 1.0 + 0.09 * u * sin(v * 9.0 + u * 5.0)),
			func(u: float, _v: float) -> float: return 0.07 * u,
			func(u: float, v: float) -> Color: return Color("eceae4") if absf(v - 0.5) < 0.09 or u > 0.9 else c)
	g.home().use(Geo.METAL, alu, 0.4)
	truss(g, Vector3(-w, h, 0), Vector3(w, h, 0), 0.5)
	truss(g, Vector3(-w, h - 2.35, 0), Vector3(w, h - 2.35, 0), 0.3, 0.7)
	# баннер: натянутая ткань с заломами у люверсов
	var hw := w - 0.35
	var checks := int(hw * 2.0 / 0.42)
	for face: float in [0.30, -0.30]:
		var skin := func(u: float, v: float) -> Vector3:
			var pull := 0.03 * sin(u * hw * 7.0) * (pow(v, 6.0) + pow(1.0 - v, 6.0))
			return Vector3((u * 2.0 - 1.0) * hw, h - 2.12 + 1.86 * v + pull, face + 0.035 * sin(u * 23.0 + v * 4.0) * sin(v * PI))
		var flap := func(_u: float, v: float) -> float: return 0.022 * sin(v * PI)
		g.use(Geo.FABRIC, c, 0.0).cloth(int(hw * 9.0), 24, skin, flap, func(_u: float, v: float) -> Color: return c.darkened(0.45) if v < 0.06 or v > 0.94 else c)
		if finish:                         # шахматка — отдельными лоскутами, чтобы клетка была чёткой
			for row: float in [0.03, 0.125, 0.78, 0.875]:
				for i in checks:
					g.use(Geo.FABRIC, Color("e8e6e0") if (i + int(row * 10.6)) % 2 else Color("17181b"))
					g.cloth(1, 1, func(u: float, v: float) -> Vector3: return (skin.call((i + u) / checks, row + v * 0.095) as Vector3) + Vector3(0, 0, signf(face) * 0.03),
						func(_u: float, _v: float) -> float: return 0.0)
	g.use(Geo.METAL, Color("d0d2d6"))
	for i in int(hw * 2.0 / 0.9) + 1:          # стяжки баннера
		var x := -hw + i * 0.9
		g.rod(Vector3(x, h - 0.27, 0.30), Vector3(x, h - 0.12, 0.24), 0.010, 0.010, 4)
	# табло
	g.use(Geo.RUBBER, Color("141518"), 0.9).at(0, h + 0.72, 0.05).box(3.4, 0.86, 0.24, 0.1)
	g.use(Geo.METAL, Color("3c3f45")).at(0, h + 0.72, 0.17).box(3.24, 0.70, 0.02, 0.1)
	g.use(Geo.RUBBER, Color("08090a")).at(0, h + 0.72, 0.185).box(3.12, 0.60, 0.02, 0.1)
	# гирлянда вымпелов
	for sd: float in [-1.0, 1.0]:
		g.home()
		for i in 7:
			var t := (i + 0.5) / 7.0
			var p := Vector3(sd * (w + 2.6 * t), lerpf(h, -0.4, t), 3.0 * t)
			g.use(Geo.FABRIC, c if i % 2 else Color("eceae4"))
			g.cloth(3, 3, func(u: float, v: float) -> Vector3: return p + Vector3(sd * 0.10, -0.29, 0.11) * (u - 0.5) + Vector3(sd * -0.05, -0.40, 0) * v * (1.0 - 2.0 * absf(u - 0.5)),
				func(_u: float, v: float) -> float: return 0.06 * v)
	return g.commit()
