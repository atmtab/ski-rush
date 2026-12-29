class_name Hazard
extends Node3D
## Любой объект на трассе: ловушка, трамплин, монета, ворота, ускоритель.

var kind := ""
var s := 0.0
var x := 0.0
var d := {}              # параметры типа
var tr: SkiTrack
var dead := false
var t := 0.0
var part: Node3D
var parts: Array[Node3D] = []

static var _ice_mat: ShaderMaterial


func setup(track: SkiTrack, k: String, px: float, ps: float, params := {}) -> Hazard:
	tr = track
	kind = k
	x = px
	s = ps
	d = params
	call("_make_" + k)
	return self


func _align(px: float, ps: float) -> Basis:
	var a := atan(tr.heading(ps))
	var up := tr.normal(px, ps)
	var right := Vector3(sin(a), 0, -cos(a)).cross(up).normalized()
	return Basis(right, up, right.cross(up))


func _place(up := 0.0) -> void:
	position = tr.point(x, s, up - 0.4 * tr.powder(s))


## Сетка, лежащая на рельефе. f(u, v) -> высота над рельефом
func _patch(w: float, l: float, nx: int, ny: int, mat: Material, f: Callable, cx := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var off := x - tr.center(s)
	for j in ny + 1:
		for i in nx + 1:
			var u := float(i) / nx
			var v := float(j) / ny
			var ss := s + v * l
			var xx := (tr.center(ss) + off if cx else x) + (u - 0.5) * w
			st.set_uv(Vector2(u, v))
			st.add_vertex(tr.point(xx, ss, f.call(u, v)))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			for q: int in [a, a + nx + 1, a + nx + 2, a, a + nx + 2, a + 1]:
				st.add_index(q)
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, mat)
	return Props.inst(m, self)


# ------------------------------------------------------------ постройка
static var _dyes := {}


## Краска по снегу: режимы см. в shaders/dye.gdshader
func _dye(c: Color, mode: int, w: float, l: float, glow := 0.0) -> ShaderMaterial:
	var key := "%s%d%.1f%.1f" % [c.to_html(), mode, w, l]
	if not _dyes.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/dye.gdshader")
		m.set_shader_parameter("tex", Props.texture("snow"))
		m.set_shader_parameter("paint", c)
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("size", Vector2(w, l))
		m.set_shader_parameter("glow", glow)
		_dyes[key] = m
	return _dyes[key]


func _make_coin() -> void:
	part = Props.inst(Props.simple("coin", func() -> ArrayMesh:
		var g := Geo.new()
		var gold := Color("cf963c")
		g.use(Geo.GOLD, gold).at(0, 0, 0, Vector3(PI / 2, 0, 0))
		# чеканный профиль: гурт, бортик, поле
		var p := PackedVector3Array()
		var mid := PackedVector3Array()
		for q: Array in [[0.0, -0.028], [0.36, -0.028], [0.385, -0.05], [0.45, -0.05], [0.47, -0.035], [0.47, 0.035], [0.45, 0.05], [0.385, 0.05], [0.36, 0.028], [0.0, 0.028]]:
			mid.append(Vector3.ZERO)
			for i in 32:
				var a := i * TAU / 32
				p.append(Vector3(cos(a) * q[0], q[1], sin(a) * q[0]))
		g.grid(p, 32, 10, true, mid)
		for sd: float in [-1.0, 1.0]:      # снежинка
			for i in 6:
				var a := i * TAU / 6
				var d := Vector3(cos(a), sin(a), 0)
				var n := Vector3(-d.y, d.x, 0)
				var z := Vector3(0, 0, sd * 0.03)
				g.home().rod(z, z + d * 0.29, 0.022, 0.016, 5)
				for k: float in [-1.0, 1.0]:
					g.rod(z + d * 0.17, z + d * 0.24 + n * k * 0.075, 0.016, 0.012, 4)
		return g.commit()), self)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(x, d.y if d.has("y") else tr.height(x, s) + 0.9, -s)


func _make_ramp() -> void:
	var ch := floori(s / SkiTrack.CHUNK)
	var dir := tr.heading(s + d.len * 0.5)
	var r := {"s": s, "x": x, "len": d.len, "h": d.h, "half": d.half, "dir": dir}
	if not tr.ramps.has(ch):
		tr.ramps[ch] = []
	(tr.ramps[ch] as Array).append(r)
	var half: float = d.half
	var base: Color = (tr.th.groomed as Color).lerp(tr.th.snow, 0.4).srgb_to_linear()
	var sharp := FastNoiseLite.new()
	sharp.frequency = 0.45
	var cols: Array[float] = []
	for q: float in [-1.35, -1.0, -0.72, -0.45, -0.2, 0.0]:
		cols.append(-half + q)
	var inner := int(half * 2.0 / 0.42)
	for i in range(1, inner):
		cols.append(-half + 2.0 * half * i / inner)
	for q: float in [0.0, 0.2, 0.45, 0.72, 1.0, 1.35]:
		cols.append(half + q)
	var nc := cols.size()
	var rows := 22
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# сверху — тот же профиль, по которому считает физика; бока осыпаются, спереди спил с наплывами
	var top := func(c: float, tt: float) -> Vector3:
		var ss: float = s + d.len * tt
		var xx: float = x + dir * (ss - s) + c
		var side := clampf((half + 0.8 - absf(c)) / 0.8, 0.0, 1.0)
		var up: float = d.h * pow(tt, 1.7) * side
		up += 0.05 * side + 0.10 * sharp.get_noise_2d(xx * 3.0, ss * 3.0) * smoothstep(0.0, 0.4, 1.0 - side) * tt
		return tr.point(xx, ss, up + 0.05 - 0.22 * smoothstep(half + 0.8, half + 1.35, absf(c)))
	for j in rows + 6:
		var tt := minf(1.0, float(j) / rows)
		for i in nc:
			var c := cols[i]
			var p: Vector3 = top.call(c, tt)
			var paint := 0.0
			if j <= rows:
				paint = 0.62 * smoothstep(0.34, 0.10, absf(absf(c) - half * 0.93)) * smoothstep(0.02, 0.1, tt)
				paint = maxf(paint, 0.75 * smoothstep(0.925, 0.96, tt) * smoothstep(half + 0.15, half - 0.1, absf(c)))
				var q := fposmod(tt * d.len - absf(c) * 0.9, 4.4)
				paint = maxf(paint, 0.55 * smoothstep(0.42, 0.2, absf(q - 2.4)) * smoothstep(1.3, 1.05, absf(c)) * smoothstep(0.1, 0.2, tt) * smoothstep(0.9, 0.8, tt))
			else:
				var k := (j - rows) / 5.0
				var foot := tr.point(p.x + dir * 0.4, s + d.len + 0.5, -0.3)
				p = p.lerp(foot, k)
				p.z += -0.12 * sin(k * PI) - 0.22 * sharp.get_noise_2d(p.x * 5.0, p.y * 7.0) * sin(k * PI)
			st.set_color(Color(base.r, base.g, base.b, paint))
			st.set_uv(Vector2(c, tt * d.len))
			st.add_vertex(p)
	for j in rows + 5:
		for i in nc - 1:
			var a := j * nc + i
			for q: int in [a, a + nc, a + nc + 1, a, a + nc + 1, a + 1]:
				st.add_index(q)
	st.generate_normals()
	var m := st.commit()
	var mt := ShaderMaterial.new()
	mt.shader = preload("res://shaders/kicker.gdshader")
	mt.set_shader_parameter("ground_tex", Props.texture(tr.th.ground))
	mt.set_shader_parameter("line", tr.th.line)
	mt.set_shader_parameter("scale", float(tr.th.ground_scale) * 1.9)
	m.surface_set_material(0, mt)
	Props.inst(m, self)
	for sd: float in [-1.0, 1.0]:
		var e: float = s + d.len
		var fx: float = x + dir * d.len + sd * (half + 1.15)
		Props.inst(Props.simple("lip%s" % (tr.th.line as Color).to_html(), func() -> ArrayMesh:
			var g := Geo.new()
			g.use(Geo.PAINT, Color("e6e6e2")).rod(Vector3(0, -0.6, 0), Vector3(0, 4.3, 0), 0.026, 0.017, 7)
			var c: Color = tr.th.line
			g.use(Geo.FABRIC, c)
			g.cloth(8, 5, func(u: float, v: float) -> Vector3: return Vector3(u * 1.05, 4.2 - 0.62 * v * (1.0 - 0.75 * u) - 0.23 * u, 0.09 * sin(u * 6.0) * u),
				func(u: float, _v: float) -> float: return 0.09 * u)
			g.home().mound(0.3, 0.14)
			return g.commit()), self, Vector3(fx, tr.height(fx, e), -e))


func _make_boost() -> void:
	_patch(3.8, 6.0, 4, 6, _dye(Color("0d9be6"), 1, 3.8, 6.0, 1.7), func(_u: float, _v: float) -> float: return 0.12)
	for sd: float in [-1.0, 1.0]:
		var p := tr.point(x + sd * 2.15, s + 6.0)
		Props.inst(Props.simple("boost_lamp", func() -> ArrayMesh:
			var g := Geo.new()
			g.use(Geo.METAL, Color("6a6e75"), 0.8).rod(Vector3(0, -0.4, 0), Vector3(0, 0.62, 0), 0.045, 0.04, 8)
			g.use(Geo.LAMP, Color("5fdcff")).rod(Vector3(0, 0.64, 0), Vector3(0, 0.92, 0), 0.042, 0.042, 8)
			g.use(Geo.RUBBER, Color("1c1d20"), 0.95).rod(Vector3(0, 0.92, 0), Vector3(0, 0.97, 0), 0.06, 0.05, 8)
			g.home().mound(0.26, 0.12)
			return g.commit()), self, p)


## Бафф: крупный вращающийся символ, столб света и круг на снегу одного цвета
func _make_buff() -> void:
	var c: Color = Buffs.INFO[d.buff].color
	_patch(4.4, 4.4, 6, 6, _dye(c, 2, 4.4, 4.4, 0.5), func(_u: float, _v: float) -> float: return 0.12)
	var at := tr.point(x, s + 2.2)
	part = Props.inst(Buffs.mesh(d.buff), self, at + Vector3(0, 1.6, 0))
	part.scale = Vector3.ONE * 1.75
	part.rotation.y = s
	var beam := CylinderMesh.new()
	beam.top_radius = 0.75
	beam.bottom_radius = 0.95
	beam.height = 7.0
	beam.cap_top = false
	beam.cap_bottom = false
	beam.material = Buffs.fx_mat(3, c)
	Props.inst(beam, self, at + Vector3(0, 3.3, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Воздушные ворота: кольцо над трамплином с бегущими стрелками и мерцающей плёнкой
func _make_ring() -> void:
	var c: Color = d.c
	position = Vector3(x, float(d.y), -s)
	basis = _align(x, s)
	Props.inst(Props.simple("ring" + c.to_html(), func() -> ArrayMesh:
		var g := Geo.new()
		var o := []
		for i in 40:
			var a := i * TAU / 40
			o.append(Vector3(cos(a), sin(a), 0) * 2.0)
		return _commit_ring(g, o, c)), self)
	part = Props.inst(Props.simple("ring_in" + c.to_html(), func() -> ArrayMesh:
		var g := Geo.new()
		g.use(Geo.LAMP, Color.WHITE)
		for i in 8:                        # стрелки к центру
			g.xf = Transform3D(Basis(Vector3.BACK, i * TAU / 8), Vector3.ZERO)
			g.rod(Vector3(1.76, 0.17, 0), Vector3(1.5, 0, 0), 0.045, 0.03, 5)
			g.rod(Vector3(1.76, -0.17, 0), Vector3(1.5, 0, 0), 0.045, 0.03, 5)
		return g.commit()), self)
	var q := QuadMesh.new()
	q.size = Vector2(3.8, 3.8)
	q.material = Buffs.fx_mat(4, c)
	var film := Props.inst(q, self)
	film.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts = [film]


static func _commit_ring(g: Geo, o: Array, c: Color) -> ArrayMesh:
	g.use(Geo.LAMP, c).tube(o, [0.11], 10, true)
	return g.commit()


func _make_ice() -> void:
	if not _ice_mat:
		_ice_mat = ShaderMaterial.new()
		_ice_mat.shader = preload("res://shaders/ice.gdshader")
		_ice_mat.set_shader_parameter("tex", Props.texture("ice"))
	_patch(d.w, d.l, 6, 8, _ice_mat, func(_u: float, _v: float) -> float: return 0.1, true)


func _make_pit() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/pit.gdshader")
	var lava: bool = tr.th.prop == "dead"
	m.set_shader_parameter("size", Vector2(d.w, d.l))
	m.set_shader_parameter("lava", 1.0 if lava else 0.0)
	m.set_shader_parameter("rim", Color("ff8a3a") if lava else (tr.th.snow as Color).lerp(tr.th.rock, 0.3))
	m.set_shader_parameter("deep", Color("1a0604") if lava else (tr.th.rock as Color).darkened(0.8))
	if lava:                           # фонтаны искр над лавой
		for i in 2:
			var c: float = x + (i - 0.5) * float(d.w) * 0.5
			var p := Fx.emitter(48, 1.3, Fx.process_mat(preload("res://shaders/p_burst.gdshader"), {"power": 1.8, "up": 7.5, "grav": 11.0, "area": 1.0,
				"size": Vector2(0.05, 0.16), "c0": Color("ff5a14"), "c1": Color("ffd060"), "bounce": 0.35}), Fx.mote({"glow": 2.6, "hard": 0.3, "lit": 0.0}))
			p.position = tr.point(c, s + d.l * 0.5, 0.1)
			p.visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 16, 16))
			add_child(p)
			p.emitting = true
	_patch(d.w, d.l, maxi(4, int(d.w / 1.5)), 5, m, func(_u: float, _v: float) -> float: return 0.13, true)


func _make_tree() -> void:
	Props.inst(Props.tree(tr.th.prop, d.v), self).scale = Vector3.ONE * float(d.sc)
	rotation.y = x * 3.0
	_place(-0.15)


func _make_rock() -> void:
	Props.inst(Props.rock(tr.th, absi(int(x * 7.0)) % 3), self).scale = Vector3.ONE * float(d.sc)
	rotation.y = x * 3.0
	_place(-0.1)


func _make_snowman() -> void:
	_place()
	rotation.y = randf_range(-0.4, 0.4)
	var c: Color = tr.th.snow
	var i := 0
	for a: Array in [[0.62, 0.5], [0.46, 1.35], [0.33, 2.0]]:
		i += 1
		parts.append(Props.inst(Props.simple("sm%d%s" % [i, c.to_html()], func() -> ArrayMesh:
			var g := Geo.new()
			g.use(Geo.SNOW, c).ball(a[0], 22, 0.10, 2.2, Vector3(1.04, 0.95, 1.0))
			if i == 2:
				for q: float in [0.18, 0.0, -0.18]:   # пуговицы-угольки и руки-ветки
					g.use(Geo.ROCK, Color("1d1c1c")).at(0.01, q, sqrt(0.2 - q * q) + 0.0).stone(0.045, int(q * 50) + 60, 8)
				for sd: float in [-1.0, 1.0]:
					g.home().use(Geo.BARK, Color("5b4636"), 0.5)
					g.tube([Vector3(sd * 0.35, 0.1, 0), Vector3(sd * 0.65, 0.24, 0.05), Vector3(sd * 0.95, 0.52, 0.03)], [0.028, 0.022, 0.012], 5)
					for f: Vector3 in [Vector3(1.12, 0.60, 0.1), Vector3(1.02, 0.74, 0.0), Vector3(0.90, 0.72, -0.08)]:
						g.rod(Vector3(sd * 0.93, 0.5, 0.03), Vector3(sd * f.x, f.y, f.z), 0.012, 0.006, 4)
			elif i == 1:
				g.at(0, -0.52, 0).mound(1.0, 0.16)
			return g.commit()), self, Vector3(0, a[1], 0)))
	Props.inst(Props.simple("sm_face", func() -> ArrayMesh:
		var g := Geo.new()
		g.use(Geo.BARK, Color("d9762e"))
		g.tube([Vector3(0, -0.01, 0.28), Vector3(0.01, 0.0, 0.42), Vector3(0.0, -0.02, 0.56), Vector3(0.02, -0.05, 0.68)], [0.055, 0.045, 0.028, 0.008], 9)
		for q: Vector3 in [Vector3(-0.12, 0.10, 0.295), Vector3(0.12, 0.10, 0.295), Vector3(-0.14, -0.10, 0.285), Vector3(-0.07, -0.145, 0.295), Vector3(0.0, -0.16, 0.295), Vector3(0.07, -0.145, 0.295), Vector3(0.14, -0.10, 0.285)]:
			g.use(Geo.ROCK, Color("191818")).at(q.x, q.y, q.z).stone(0.038 if q.y > 0.0 else 0.024, int(q.x * 90) + 20, 8)
		# мятое ведро вместо шляпы
		g.use(Geo.RUST, Color("8c9298"), 0.75).at(0.03, 0.27, -0.02, Vector3(-0.12, 0.3, -0.16))
		g.loft([[0.0, 0.235, 0.235], [0.03, 0.25, 0.25], [0.04, 0.225, 0.225], [0.2, 0.205, 0.21], [0.37, 0.18, 0.175]], 10, 20, 0.03)
		# вязаный шарф
		g.use(Geo.KNIT, Color("a33a34"), 0.35).home()
		var ring := []
		for k in 18:
			var an := k * TAU / 18
			ring.append(Vector3(cos(an) * 0.29, -0.27 + 0.02 * sin(an * 3.0), sin(an) * 0.29))
		g.tube(ring, [0.075], 9, true)
		g.at(0.17, -0.47, 0.30, Vector3(-0.35, 0.3, 0.12)).box(0.15, 0.42, 0.05, 0.3)
		return g.commit()), parts[2])


func _make_hammer() -> void:
	_place()
	rotation.y = -atan(tr.heading(s))
	t = d.ph
	Props.inst(Props.simple("ham_frame", func() -> ArrayMesh:
		var g := Geo.new()
		var wood := Color("7a5b41")
		for sd: float in [-1.0, 1.0]:
			g.use(Geo.WOOD, wood, 0.9).at(sd * 6.2, 3.1, 0).box(0.42, 8.2, 0.42, 0.1)
			for z: float in [-1.0, 1.0]:   # подкосы
				g.xf = Transform3D(Basis(Vector3.RIGHT, z * -0.42), Vector3(sd * 6.2, 1.0, z * 0.95))
				g.box(0.26, 4.2, 0.26, 0.1)
			g.xf = Transform3D(Basis(Vector3.BACK, sd * PI / 4), Vector3(sd * 5.35, 5.85, 0))
			g.box(0.28, 2.3, 0.28, 0.1)
			# сигнальная лента и стальные хомуты
			for i in 6:
				g.use(Geo.PAINT, Color("d8a21e") if i % 2 else Color("1b1b1c")).at(sd * 6.2, 1.25 + i * 0.2, 0).box(0.44, 0.2, 0.44, 0.1)
			g.use(Geo.RUST, Color("6c7076"))
			g.at(sd * 6.2, 6.35, 0).box(0.47, 0.12, 0.47)
			g.at(sd * 6.2, 7.05, 0).box(0.47, 0.12, 0.47)
			# фонарь
			g.use(Geo.METAL, Color("3b3d41"), 0.9).at(sd * 6.2, 7.62, 0).loft([[-0.02, 0.17, 0.17], [0.03, 0.17, 0.17], [0.16, 0.03, 0.03]], 5, 10)
			g.at(sd * 6.2, 7.24, 0).loft([[-0.03, 0.15, 0.15], [0.03, 0.15, 0.15]], 1, 10)
			g.use(Geo.LAMP, Color("ff6a3c")).at(sd * 6.2, 7.42, 0).loft([[-0.15, 0.09, 0.09], [0.15, 0.09, 0.09]], 1, 10)
			g.xf = Transform3D(Basis.IDENTITY, Vector3(sd * 6.2, 0, 0))
			g.mound(0.95, 0.4)
		g.use(Geo.WOOD, wood.darkened(0.08), 0.95).at(0, 6.7, 0, Vector3(0, 0, PI / 2)).box(0.46, 13.6, 0.46, 0.1)
		g.use(Geo.RUST, Color("5c5f64")).at(0, 6.7, 0).box(0.5, 0.56, 0.52, 0.1)
		return g.commit()), self)
	part = Node3D.new()
	part.position.y = 6.5
	add_child(part)
	Props.inst(Props.simple("ham_ball", func() -> ArrayMesh:
		var g := Geo.new()
		g.use(Geo.RUST, Color("7c8087"))
		for i in 13:                       # цепь: звенья через одно повёрнуты
			var ring := []
			for k in 10:
				var an := k * TAU / 10
				ring.append(Vector3(cos(an) * 0.10, sin(an) * 0.10 + signf(sin(an)) * 0.10, 0))
			g.at(0, -0.15 - i * 0.315, 0, Vector3(0, PI / 2 * (i % 2), 0)).tube(ring, [0.036], 5, true)
		g.use(Geo.RUST, Color("4b4e54"), 0.55).at(0, -5.2, 0).ball(1.0, 28, 0.025, 3.0)
		g.use(Geo.RUST, Color("3a3c41")).at(0, -5.2, 0).loft([[-0.06, 1.012, 1.012], [0.06, 1.012, 1.012]], 1, 30)
		g.at(0, -4.2, 0).loft([[-0.08, 0.26, 0.26], [0.02, 0.24, 0.24], [0.1, 0.12, 0.12]], 4, 12)
		for i in 14:
			var v := Vector3(sin(i * 2.4) * cos(i * 0.9), sin(i * 0.9), cos(i * 2.4) * cos(i * 0.9)).normalized()
			if v.y < 0.8:
				var c := Vector3(0, -5.2, 0)
				g.home().use(Geo.RUST, Color("8a8d93")).tube([c + v * 0.93, c + v * 1.04, c + v * 1.42], [0.19, 0.15, 0.012], 8)
		return g.commit()), part)


func _make_spikes() -> void:
	t = d.ph
	var icy: bool = tr.th.prop != "dead" and tr.th.prop != "cactus"
	for i in int(d.n):
		var px: float = x + (i - (d.n - 1) * 0.5) * 2.3
		var n := Node3D.new()
		n.position = tr.point(px, s)
		add_child(n)
		Props.inst(Props.simple("spk%s%d" % [icy, i % 3], func() -> ArrayMesh:
			var g := Geo.new()
			g.use(Geo.ROCK, Color("bfe0ec") if icy else (tr.th.rock as Color).lightened(0.12))
			for q: Array in [[0.0, 0.0, 0.40, 2.45, 0.0], [0.5, 0.18, 0.25, 1.7, -0.3], [-0.46, -0.1, 0.26, 1.55, 0.32], [0.12, -0.42, 0.17, 1.1, 0.05], [-0.15, 0.45, 0.16, 0.95, 0.1]]:
				g.at(q[0], 0.0, q[1], Vector3(q[1] * 0.6, i * 1.1 + float(q[0]) * 3.0, q[4])).crystal(q[2], q[3], i * 5 + int(q[3] * 10.0))
			return g.commit(null, Props.ice_mat() if icy else null)), n)
		parts.append(n)
		# разлом в насте с красной меткой: видно, откуда вылезут шипы
		Props.inst(Props.simple("spk_mark%s" % (tr.th.snow as Color).to_html(), func() -> ArrayMesh:
			var g := Geo.new()
			g.use(Geo.RUBBER, Color("0d0e12")).at(0, 0.02, 0).loft([[-0.01, 0.66, 0.6], [0.0, 0.66, 0.6]], 1, 14, 0.12)
			for k in 11:
				var a := k * TAU / 11
				g.use(Geo.SNOW, tr.th.snow).at(cos(a) * 0.76, 0.02, sin(a) * 0.72).stone(0.15 + 0.05 * sin(k * 2.7), k + 40, 9, Vector3(1.2, 0.7, 1.0))
			return g.commit()), self, tr.point(px, s, 0.02)).basis = _align(px, s)
		var q := PlaneMesh.new()
		q.size = Vector2(2.3, 2.3)
		q.material = _dye(Color("c22436"), 2, 2.3, 2.3)
		Props.inst(q, self, tr.point(px, s, 0.07)).basis = _align(px, s)


func _make_boulder() -> void:
	d.off = x - tr.center(s)
	d.x0 = d.off
	part = Node3D.new()
	add_child(part)
	var lava: bool = tr.th.prop == "dead"
	var stony: bool = tr.th.prop in ["dead", "cactus"]
	Props.inst(Props.simple("bld" + tr.th.name, func() -> ArrayMesh:
		var g := Geo.new()
		if stony:
			g.use(Geo.EMBER if lava else Geo.ROCK, (tr.th.rock as Color).lightened(0.10)).stone(1.85, 21, 30, Vector3.ONE, 26, 0.86)
		else:                              # снежный ком, набравший веток и камней
			g.use(Geo.SNOW, tr.th.snow).ball(1.72, 30, 0.16, 1.9)
			for i in 9:
				var v := Vector3(sin(i * 2.4) * cos(i * 1.1), sin(i * 1.1), cos(i * 2.4) * cos(i * 1.1))
				g.at(v.x * 1.55, v.y * 1.55, v.z * 1.55).use(Geo.SNOW, tr.th.snow).stone(0.42, i, 10)
				if i % 3 == 0:
					g.home().use(Geo.BARK, Color("54402f")).tube([v * 1.4, v * 1.9 + Vector3(0.1, 0.05, 0), v * 2.25 + Vector3(0.3, 0.2, 0.1)], [0.05, 0.035, 0.012], 5)
				elif i % 3 == 1:
					g.at(v.z * 1.6, v.x * 1.6, v.y * 1.6).use(Geo.ROCK, Color("5d5c60")).stone(0.26, i + 3, 9)
		return g.commit()), part)
	position = tr.point(x, s, 1.6)


func _make_log() -> void:
	# d.side: с какой стороны падает; d.l: длина; угол падения — по уклону под стволом
	d.full = PI * 0.5 + 0.02 + atan((tr.height(x, s) - tr.height(x - d.side * d.l, s)) / d.l)
	_place(-0.2)
	rotation.y = -atan(tr.heading(s))
	part = Node3D.new()
	add_child(part)
	var l: float = d.l
	var kind: String = tr.th.prop
	var burnt: bool = kind == "dead"
	var g := Geo.new()
	var r := RandomNumberGenerator.new()
	r.seed = int(s)
	var bark := Color("6a5444") if not burnt else Color("2c2424")
	g.use(Geo.BARK, bark)
	g.loft([[0.0, 0.56, 0.54], [0.5, 0.47, 0.46], [l * 0.5, 0.40, 0.40], [l, 0.31, 0.31], [l + 3.4, 0.05, 0.05]], 22, 14, 0.05)
	for i in 8:                            # щепа на изломе и обломанные сучья
		var a := i * TAU / 8
		g.use(Geo.WOOD, Color("c49a68") if not burnt else Color("3a2c26"))
		g.rod(Vector3(cos(a) * 0.36, 0.05, sin(a) * 0.36), Vector3(cos(a) * 0.34, -0.25 - r.randf() * 0.4, sin(a) * 0.34), 0.13, 0.01, 4)
	for i in int(l * 1.4):
		var a := i * Props.SPOKES
		var y := 1.2 + i / 1.4
		g.use(Geo.BARK, bark.darkened(0.1))
		g.rod(Vector3(cos(a) * 0.3, y, sin(a) * 0.3), Vector3(cos(a) * 0.72, y + 0.25, sin(a) * 0.72), 0.05, 0.03, 5)
	if kind in ["pine", "lights", "autumn"]:
		for i in 84:
			var q := i / 84.0
			var a := i * Props.SPOKES
			var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.45)
			g.use(0, (Color("c08436") if kind == "autumn" else Color("445c42")).darkened(r.randf() * 0.2), 0.35)
			var ln := 1.9 * (1.0 - q * 0.72)
			var y := Vector3(0, lerpf(l * 0.52, l + 3.0, q), 0)
			var uv := Geo.LARCH if kind == "autumn" else Geo.SPRUCE
			var out := Vector3(-sin(a), 0.2, -cos(a))
			for roll: float in [0.0, PI / 2]:      # крест-накрест: ветка видна с любой стороны
				var br := b * Basis(Vector3.BACK, roll)
				g.card(Transform3D(br, y), ln * 1.1, ln, uv, 0.1, 1, br.inverse() * out)
	Props.inst(g.commit(), part)
	Props.inst(Props.simple("stump%s" % burnt, func() -> ArrayMesh:
		var q := Geo.new()
		q.use(Geo.BARK, bark, 0.8).loft([[-0.5, 0.95, 0.9], [0.1, 0.72, 0.7], [0.42, 0.58, 0.57]], 7, 14, 0.12)
		q.mound(1.4, 0.35)
		return q.commit()), self)


func _make_trap() -> void:
	_place(0.06)
	basis = _align(x, s)
	Props.inst(Props.simple("trap_base", func() -> ArrayMesh:
		var g := Geo.new()
		var steel := Color("6a6d72")
		g.use(Geo.RUST, steel)
		g.at(0, 0.02, 0).box(0.2, 0.035, 2.5, 0.2)
		g.at(0, 0.02, 0).box(1.9, 0.035, 0.16, 0.2)
		g.at(0, 0.09, 0).loft([[-0.02, 0.33, 0.33], [0.0, 0.34, 0.34], [0.02, 0.30, 0.30]], 3, 18)
		for sd: float in [-1.0, 1.0]:      # пружины
			g.home().tube([Vector3(0, 0.05, sd * 1.0), Vector3(0.10, 0.12, sd * 1.28), Vector3(0.0, 0.14, sd * 1.55), Vector3(-0.10, 0.12, sd * 1.28)], [0.035], 6, true)
		for i in 7:                        # цепь к колышку
			var ring := []
			for k in 8:
				var an := k * TAU / 8
				ring.append(Vector3(cos(an) * 0.075, 0, sin(an) * 0.045))
			g.at(1.0 + i * 0.115, 0.05, 0.25 + 0.05 * sin(i * 1.4), Vector3(PI / 2 * (i % 2), 0.2, 0)).tube(ring, [0.016], 4, true)
		g.at(1.86, 0.08, 0.28, Vector3(0, 0, -0.3)).rod(Vector3(0, -0.2, 0), Vector3(0, 0.22, 0), 0.03, 0.03, 6)
		return g.commit()), self)
	var q := PlaneMesh.new()
	q.size = Vector2(3.4, 3.4)
	q.material = _dye(Color("c22436"), 2, 3.4, 3.4)
	Props.inst(q, self, Vector3(0, 0.01, 0))
	for sd: float in [-1.0, 1.0]:
		var jaw := Node3D.new()
		add_child(jaw)
		Props.inst(Props.simple("jaw%d" % int(sd), func() -> ArrayMesh:
			var g := Geo.new()
			var arc := []
			g.use(Geo.RUST, Color("74777d"))
			for i in 15:
				var a := (i / 14.0 - 0.5) * PI
				arc.append(Vector3(sd * cos(a), 0.09, sin(a)))
			g.tube(arc, [0.05], 6)
			for i in 9:                    # зубья
				var a := (i / 8.0 - 0.5) * PI * 0.88
				var c := Vector3(sd * cos(a), 0.09, sin(a))
				g.use(Geo.METAL, Color("a9adb3")).tube([c, c + Vector3(-sd * 0.02, 0.16, 0), c + Vector3(-sd * 0.05, 0.33, 0)], [0.06, 0.045, 0.004], 5)
			return g.commit()), jaw)
		parts.append(jaw)


## Мишень на снегу между древками: центр — идеальный проход
func _bullseye() -> void:
	for q: Array in [[float(d.half) * 1.5, Color("e02b3c")], [float(d.half) * 0.5, Color("f0a020")]]:
		var m := PlaneMesh.new()
		m.size = Vector2(q[0], q[0])
		m.material = _dye(q[1], 2, q[0], q[0], 0.35)
		Props.inst(m, self, tr.point(x, s, 0.12)).basis = _align(x, s)


## Ворота слалома-гиганта: пара гибких древок и полотнище между ними
func _make_gate() -> void:
	var hd := _align(x, s)
	d.soft = tr.powder(s) > 0.02
	if d.has("precise"):
		_bullseye()
	for sd: float in [-1.0, 1.0]:
		var c: Color = d.c
		Props.inst(Props.simple("gate" + c.to_html(), func() -> ArrayMesh:
			var g := Geo.new()
			var dye := c.lerp(Color("803030"), 0.12)
			for px: float in [0.0, 0.95]:
				g.home().use(Geo.PAINT, dye, 0.0).rod(Vector3(px, 0.12, 0), Vector3(px, 2.15, 0), 0.021, 0.019, 8)
				g.use(Geo.RUBBER, Color("191a1c")).rod(Vector3(px, -0.5, 0), Vector3(px, 0.05, 0), 0.03, 0.03, 8)
				g.use(Geo.METAL, Color("b8bcc2")).rod(Vector3(px, 0.03, 0), Vector3(px, 0.14, 0), 0.026, 0.024, 8)   # шарнир
				g.use(Geo.RUBBER, dye.darkened(0.2), 0.8).at(px, 2.16, 0).ball(0.027, 7)
				g.use(Geo.RUBBER, Color("202124"))
				for y: float in [1.02, 1.86]:
					g.at(px, y, 0).box(0.062, 0.05, 0.062)
				g.xf = Transform3D(Basis.IDENTITY, Vector3(px, 0, 0))
				g.mound(0.2, 0.07)
			g.home().use(Geo.FABRIC, dye)
			g.cloth(14, 22, func(u: float, v: float) -> Vector3:
				var sag := 0.03 * sin(u * PI) * (1.0 - 2.0 * v)
				return Vector3(0.02 + u * 0.91, 1.88 - v * 0.88 - sag, 0.05 * sin(u * PI) + 0.018 * sin(u * 11.0 + v * 5.0) * sin(u * PI)),
				func(u: float, v: float) -> float: return 0.035 * sin(u * PI) * (0.4 + 0.6 * sin(v * PI)),
				func(_u: float, v: float) -> Color: return Color("e9e7e1") if absf(v - 0.5) < 0.13 else dye)
			return g.commit()), self, tr.point(x + sd * d.half, s)).basis = Basis(Vector3.UP, atan2(hd.x.x, hd.x.z) - PI / 2 + (0.0 if sd > 0 else PI))


func _make_arch() -> void:
	_place()
	rotation.y = -atan(tr.heading(s))
	var w: float = tr.half_width(s) + 1.0
	var finish: bool = d.text == "ФИНИШ"
	Props.inst(Props.arch(w, d.c, finish), self)
	var white := Color("f1efe9")
	for q: Array in [[d.text, 1.18, 6.36, 0.37, white, 150, 0.0], [d.board, 0.30, 8.12, 0.22, Color("ffa62e"), 90, 0.0], ["БЕШЕНЫЙ СПУСК", 0.5, 6.36, 0.37, white, 90, -0.58], ["БЕШЕНЫЙ СПУСК", 0.5, 6.36, 0.37, white, 90, 0.58]]:
		var l := Label3D.new()
		l.text = q[0]
		l.font = Hud.face(82, 800)
		l.font_size = q[5]
		l.outline_size = 0
		l.pixel_size = float(q[1]) / float(q[5]) * 1.15
		l.modulate = q[4]
		l.position = Vector3(float(q[6]) * w, q[2], q[3])
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		add_child(l)
	var c: Color = Color("e8e6e0") if finish else d.c
	_patch(w * 2.0 - 2.4, 1.8 if finish else 0.7, 12, 2, _dye(c, 3 if finish else 0, w * 2.0 - 2.4, 1.8 if finish else 0.7), func(_u: float, _v: float) -> float: return 0.07, true)


# ------------------------------------------------------------ жизнь и столкновения
func tick(dt: float, g: Node) -> void:
	var k: Skier = g.skier
	var ds := k.s - s
	if dead and kind != "snowman" and kind != "trap":
		return
	match kind:
		"coin":
			rotation.y += dt * 3.5
			if ds > -2.0 and ds < 2.0 and absf(k.x - x) < 1.5 and absf(k.y + 0.9 - position.y) < 2.1:
				dead = true
				visible = false
				g.on_coin()
		"boost":
			if ds > 0.0 and ds < 6.0 and absf(k.x - x) < 2.2 and k.grounded:
				dead = true
				g.on_boost()
		"ice":
			if ds > 0.0 and ds < float(d.l) and k.grounded and absf(k.x - tr.center(k.s) - (x - tr.center(s))) < d.w * 0.5:
				k.on_ice = 0.15
		"pit":
			if ds > 0.6 and ds < d.l - 0.6 and absf(k.x - tr.center(k.s) - (x - tr.center(s))) < d.w * 0.5 - 0.7 and k.height_above() < 0.25:
				g.on_hit("Лава!" if tr.th.prop == "dead" else "В трещину!", "pit")
		"tree", "rock":
			var r: float = d.r
			if absf(ds) < r and absf(k.x - x) < r and k.height_above() < float(d.h):
				g.on_hit("Прямо в дерево!" if kind == "tree" else "О камень!", "solid")
		"snowman":
			if not dead and tr.powder(s) > 0.02 and ds > -90.0:
				position.y = tr.surface(x, s) - 0.1
			if dead:
				if t < 2.0:
					t += dt
					for i in parts.size():
						parts[i].position += (d.v[i] as Vector3) * dt
						d.v[i] += Vector3(0, -16, 0) * dt
						parts[i].rotate_x(dt * 9.0)
				else:
					visible = false
			elif absf(ds) < 1.0 and absf(k.x - x) < 1.1 and k.height_above() < 2.2:
				dead = true
				d.v = []
				rotation.y = 0.0
				for i in 3:
					d.v.append(Vector3((x - k.x) * 4.0 + randf_range(-4, 4), 5.0 + i * 2.5, -k.speed * 1.1))
				g.on_smash(global_position)
		"hammer":
			t += dt * 2.0
			var a := sin(t) * 1.05
			part.rotation.z = a
			if absf(ds) < 1.3:
				var bx := x + sin(a) * 5.2
				var by := position.y + 6.5 - cos(a) * 5.2
				if Vector2(k.x - bx, k.y + 0.9 - by).length() < 1.65:
					g.on_hit("Маятник!", "blow")
				elif (absf(k.x - x + 6.2) < 0.7 or absf(k.x - x - 6.2) < 0.7) and k.y < position.y + 7.0:
					g.on_hit("Прямо в столб!", "solid")
		"spikes":
			t += dt
			for i in parts.size():
				var c := fposmod(t * 0.55 + i * float(d.wave), 1.0)
				var up := smoothstep(0.42, 0.5, c) * (1.0 - smoothstep(0.86, 0.98, c))
				parts[i].scale = Vector3(1, maxf(up, 0.02), 1)
				parts[i].visible = up > 0.02
				if up > 0.55 and absf(ds) < 0.9 and absf(k.x - parts[i].position.x) < 1.15 and k.height_above() < 1.8:
					g.on_hit("Шипы!", "solid")
		"boulder":
			if ds > -60.0:
				t += dt
				s += (9.0 + 5.0 * tr.difficulty(s)) * minf(1.0, t) * dt
				var hw := tr.half_width(s) - 2.0
				d.off = lerpf(d.x0, sin(t * 1.1 + d.x0) * hw, minf(1.0, t * 0.5))
				var nx: float = tr.center(s) + d.off
				part.rotate(Vector3.RIGHT, -dt * 7.0)
				part.rotate(Vector3.BACK, -(nx - x) * 0.55)
				x = nx
				position = tr.live(x, s, 1.6)
				if absf(k.s - s) < 2.0 and absf(k.x - x) < 2.05 and k.y < position.y + 1.4:
					g.on_hit("Раскатало!", "blow")
			if ds > 30.0:
				dead = true
		"log":
			var full: float = d.full
			if t <= 0.0:
				part.rotation.z = sin(Time.get_ticks_msec() * 0.002 + s) * 0.02
				if -ds < maxf(k.speed, 12.0) * 1.9 and ds < 0.0:
					t = 0.001
					g.sfx("snap", -4.0, 0.6)
			elif t < 5.0:
				t += dt
				var q := minf(1.0, t / 1.25)
				var bounce := 0.0
				if t > 1.25:
					bounce = absf(sin((t - 1.25) * 9.0)) * 0.10 * exp(-(t - 1.25) * 4.0)
					if not d.has("boom"):
						d.boom = true
						g.on_quake(global_position)
				part.rotation.z = float(d.side) * (q * q * q * full - bounce)
			if absf(ds) < 0.95 and t > 0.95:
				var along: float = -(k.x - x) * d.side
				if along > -0.5 and along < d.l + 2.5 and k.height_above() < 1.05:
					g.on_hit("Бревно! Надо прыгать", "blow")
		"trap":
			if dead:
				if t < 1.0:
					t = minf(1.0, t + dt * 9.0)
					parts[0].rotation.z = -t * 1.35
					parts[1].rotation.z = t * 1.35
			elif absf(ds) < 1.15 and absf(k.x - x) < 1.1 and k.height_above() < 0.4:
				dead = true
				g.sfx("snap")
				g.on_hit("Капкан!", "solid")
		"gate":
			if d.soft and ds > -90.0:          # флаги качаются на волнах
				position.y = tr.surface(x, s) - tr.height(x, s) - 0.15
			if ds >= 0.0 and int(d.get("owner", 0)) == 0:   # чужие ворота засчитывает Main._bots
				dead = true
				if d.has("precise"):
					g.on_precise(self)
				elif ds < 4.0 and k.is_running():
					g.on_gate(absf(k.x - x) < d.half + 0.3, d.has("owner"))
		"buff":
			t += dt
			part.rotation.y += dt * 2.0
			part.position.y += cos(t * 2.6) * 0.35 * dt
			if absf(ds - 2.2) < 1.8 and absf(k.x - x) < 2.2 and k.height_above() < 3.0 and k.is_running():
				dead = true
				visible = false
				g.on_buff(d.buff)
		"ring":
			t += dt
			part.rotation.z += dt * (9.0 if d.has("hit") else 1.2)
			if d.has("hit"):               # пролетели: кольцо раскрывается и тает
				d.hit += dt * 2.4
				scale = Vector3.ONE * (1.0 + float(d.hit) * 1.4)
				if d.hit >= 1.0:
					dead = true
					visible = false
			elif absf(ds) < 1.3 and Vector2(k.x - x, k.y + 0.9 - position.y).length() < 2.1 and not k.grounded:
				d.hit = 0.0
				parts[0].visible = false
				g.on_ring(global_position)
