class_name Skier
extends Node3D
## Физика лыжника + процедурно анимированная модель.

signal took_off
signal landed(result: Dictionary)

const G := 20.0
const THIGH := 0.46

## pow — насколько мягкий снег тормозит.
## Снаряды. turn — отзывчивость, angle — макс. угол к трассе, drag/tuck — сопротивление,
## track — [смещение следа от центра, полуширина следа, число полос]
const AIR_YAW := 0.8           # предел отклонения полёта от оси трассы, рад
const RIDES: Array[Dictionary] = [
	{"name": "Лыжи", "desc": "Послушные, без слабых мест", "turn": 5.0, "angle": 0.62, "drag": 0.0062, "tuck": 0.0040, "brake": 11.0,
		"jump": 7.8, "flip": 6.9, "spin": 7.6, "trick": 1.0, "drift": 1.15, "lives": 3, "lean": 0.72, "pow": 0.055, "track": [0.17, 0.075, 2]},
	{"name": "Сноуборд", "desc": "Выше прыжок, быстрее вращение, трюки x1.5", "turn": 4.2, "angle": 0.68, "drag": 0.0067, "tuck": 0.0047, "brake": 13.0,
		"jump": 9.2, "flip": 7.6, "spin": 9.6, "trick": 1.5, "drift": 1.3, "lives": 3, "lean": 0.66, "pow": 0.02, "track": [0.0, 0.14, 1]},
	{"name": "Сани", "desc": "Самые быстрые, 4 жизни, но неповоротливы", "turn": 2.9, "angle": 0.56, "drag": 0.0052, "tuck": 0.0034, "brake": 7.5,
		"jump": 6.2, "flip": 6.0, "spin": 6.4, "trick": 1.2, "drift": 0.85, "lives": 4, "lean": 0.4, "pow": 0.075, "track": [0.27, 0.05, 2]},
]

var tr: SkiTrack
var ride := 0
var rd: Dictionary = RIDES[0]
var s := 0.0
var x := 0.0
var y := 0.0
var vy := 0.0
var speed := 0.0
var yaw := 0.0
var grounded := true
var state := "wait"          # wait / run / crash / finish
var on_ice := 0.0
var soft := 0.0              # 0 — плотный снег, 1 — пухляк
var boost_t := 0.0
var turbo := false
var invul := 0.0
var rocket_t := 0.0          # ракета: сильная тяга и неуязвимость
var shove := 0.0             # боковая скорость после толчка соперника
var racer := 0               # номер гонщика: 0 — игрок, дальше боты; по нему выбираются ворота
var jacket := JACKET
var magnet_t := 0.0          # притягивает монеты рядом
var shield := false          # щит гасит один удар без потери жизни
var bump_cd := 0.0           # защита от повторного удара при столкновении с другим лыжником
var think := 0.0             # время с последнего решения бота
var ai_wait := 0.0           # свой таймер прыжка через бревно/провал для автопилота (у каждого бота свой)
var air_time := 0.0
var flip := 0.0
var spin := 0.0
var grab_time := 0.0
var grabbing := false
var off_track := 0.0
var carve := 0.0             # -1..1 текущий вираж

# ввод (заполняет main или автопилот)
var in_steer := 0.0
var in_tuck := false
var in_brake := false
var in_jump := false
var in_grab := false
var in_flip := 0.0
var in_drift := 0.0          # Q / E: увод траектории в полёте, -1..1
var _lock_steer := false
var _lock_flip := false

var _crash_t := 0.0
var _squash := 0.0
var _sink := 0.0
var _anim := 0.0
var _up := Vector3.UP
var _jump_buf := 0.0
var _coyote := 0.0
var _on_ramp := false
var _spin_show := 0.0
var _drift := 0.0            # сглаженный увод, он же крен тела

var hero: Hero                   # видимая модель со скелетом; узлы ниже — направляющие позы
var com: Node3D
var body: Node3D
var pelvis: Node3D
var hips: Node3D              # таз: наклоняется на половину наклона корпуса
var torso: Node3D
var head: Node3D
var arms: Array[Node3D] = []
var fores: Array[Node3D] = []
var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var boots: Array[Node3D] = []
var skis: Array[Node3D] = []
var poles: Array[Node3D] = []
var board: Node3D
var sled: Node3D
var _gear_on := true
var pose := {"crouch": 0.25, "pitch": 0.3, "arm": 0.5, "spread": 0.35, "elbow": 0.9, "wedge": 0.0, "stance": 0.17, "lean": 0.0, "twist": 0.0, "cross": 0.0, "skid": 0.0}

var spray: GPUParticles3D
var puff: GPUParticles3D
var _trail: Array[Array] = []     # [левая, правая, вектор вправо]
var _trail_n := 0                 # сколько отметок следа уже забыто: рисунок не ползёт
var _trail_mesh := ArrayMesh.new()
var _trail_mat: ShaderMaterial
var buffs: Buffs                  # есть только у игрока


func _ready() -> void:
	_build_model()
	spray = Fx.emitter(900, 1.1, Fx.process_mat(preload("res://shaders/p_spray.gdshader")), Fx.mote({"hard": 0.1}))
	add_child(spray)
	puff = _particles(70, 0.9, Vector2(0.3, 1.0), true)
	_trail_mat = ShaderMaterial.new()
	_trail_mat.shader = preload("res://shaders/trail.gdshader")
	_trail_mat.set_shader_parameter("tex", Props.texture("snow"))
	var ti := MeshInstance3D.new()
	ti.mesh = _trail_mesh
	ti.material_override = _trail_mat
	ti.top_level = true
	ti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ti)
	if jacket != JACKET:
		hero.mat.set_shader_parameter("suit", jacket)
		hero.mat.set_shader_parameter("suit_k", 1.0)


func _particles(n: int, life: float, sz: Vector2, burst: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.one_shot = burst
	p.explosiveness = 0.95 if burst else 0.0
	p.visibility_aabb = AABB(Vector3(-15, -10, -15), Vector3(30, 20, 30))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.4, 0.05, 0.7)
	m.direction = Vector3(0, 1, 0.4)
	m.spread = 75.0 if burst else 35.0
	m.initial_velocity_min = 2.0
	m.initial_velocity_max = 7.0
	m.gravity = Vector3(0, -9, 0)
	m.scale_min = sz.x
	m.scale_max = sz.y
	m.damping_min = 1.0
	m.damping_max = 3.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.85))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new()
	q.material = soft_mat()
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static func soft_mat() -> StandardMaterial3D:
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	gm.billboard_keep_scale = true
	gm.vertex_color_use_as_albedo = true
	var t := GradientTexture2D.new()
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	t.gradient = g
	gm.albedo_texture = t
	return gm


func set_theme(th: Dictionary) -> void:
	var c: Color = th.snow
	(spray.process_material as ShaderMaterial).set_shader_parameter("tint", c.lightened(0.25))
	(puff.process_material as ParticleProcessMaterial).color = c.lightened(0.2)
	_trail_mat.set_shader_parameter("tone", (th.groomed as Color).darkened(0.12))


# ------------------------------------------------------------ модель
func _n(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _part(g: Geo, parent: Node3D) -> MeshInstance3D:
	return Props.inst(g.commit(), parent)


func _build_model() -> void:
	com = _n(self, Vector3(0, 0.95, 0))
	body = _n(com, Vector3(0, -0.95, 0))
	pelvis = _n(body, Vector3(0, 1.0, 0))
	torso = _n(pelvis, Vector3(0, 0.05, 0))
	head = _n(torso, Vector3(0, 0.68, 0))
	hips = _n(pelvis, Vector3.ZERO)
	for sd: float in [-1.0, 1.0]:
		var a := _n(torso, Vector3(sd * 0.225, 0.5, 0))
		var f := _n(a, Vector3(0, -0.30, 0))
		poles.append(_part(_m_pole(), self))
		arms.append(a)
		fores.append(f)
		var th := _n(pelvis, Vector3(sd * 0.13, 0, 0))
		var sh := _n(th, Vector3(0, -THIGH, 0))
		var bt := _n(sh, Vector3(0, -THIGH, 0))
		var sk := _n(bt, Vector3(0, -0.12, 0))
		_part(_m_ski(), sk)
		thighs.append(th)
		shins.append(sh)
		boots.append(bt)
		skis.append(sk)
	board = _n(body, Vector3(0, 0.03, 0))
	_part(_m_board(), board)
	sled = _n(body, Vector3.ZERO)
	_part(_m_sled(), sled)
	hero = Hero.new()
	com.add_child(hero)
	set_ride(ride)


const JACKET := Color("b04e24")
const DARK := Color("1b1c20")


func _m_pole() -> Geo:
	var g := Geo.new()
	var ax := Vector3(0, 0.25, 0.968)
	var o := Vector3(0, -0.352, 0)
	g.use(Geo.RUBBER, Color("151619"))
	g.tube([o - ax * 0.085, o - ax * 0.078, o - ax * 0.05, o, o + ax * 0.05, o + ax * 0.085], [0.012, 0.021, 0.016, 0.0155, 0.0155, 0.012], 9)
	g.use(Geo.METAL, Color("9aa1ab")).rod(o + ax * 0.08, o + ax * 1.02, 0.0085, 0.0062, 7)
	g.use(Geo.PAINT, jacket).rod(o + ax * 0.20, o + ax * 0.46, 0.0092, 0.0086, 7)
	g.use(Geo.RUBBER, DARK).rod(o + ax * 0.93, o + ax * 0.975, 0.014, 0.011, 7)
	g.xf = Transform3D(Basis(Quaternion(Vector3.UP, ax)), o + ax * 0.945)
	g.loft([[-0.006, 0.043, 0.043], [0.004, 0.047, 0.047], [0.008, 0.02, 0.02]], 3, 14)
	g.home().use(Geo.FABRIC, DARK)         # темляк
	g.tube([o - ax * 0.075, o + Vector3(0.03, 0.03, -0.03), o + Vector3(0.03, 0.055, 0.035), o + Vector3(-0.01, 0.03, 0.03)], [0.006], 4, true)
	return g


## Доска с боковым вырезом: w(z) — полуширина, y(z) — прогиб
func _plank(g: Geo, z0: float, z1: float, w: Callable, y: Callable, th: float, rows: int, paint: Callable) -> void:
	var p := PackedVector3Array()
	var mid := PackedVector3Array()
	var cs := PackedColorArray()
	for j in rows + 1:
		var t := float(j) / rows
		var z := lerpf(z0, z1, t)
		var hw: float = w.call(z)
		var cy: float = y.call(z)
		mid.append(Vector3(0, cy, z))
		for q: Array in [[-1.0, -0.5], [-0.98, 0.1], [-0.86, 0.5], [-0.45, 0.56], [0.0, 0.58], [0.45, 0.56], [0.86, 0.5], [0.98, 0.1], [1.0, -0.5], [0.5, -0.5], [-0.5, -0.5]]:
			p.append(Vector3(q[0] * hw, cy + q[1] * th, z))
			cs.append(Color("8d9299") if q[1] < 0.0 and absf(q[0]) > 0.9 else (Color("141518") if q[1] < 0.0 else paint.call(q[0], z)))
	g.grid(p, 11, rows + 1, true, mid, cs)


func _m_ski() -> Geo:
	var g := Geo.new()
	var base := Color("2a2f38")
	g.use(Geo.PAINT, base)
	_plank(g, -1.10, 0.80, func(z: float) -> float:
		var tip := sqrt(clampf((z + 1.10) / 0.16, 0.0, 1.0))
		var tail := sqrt(clampf((0.80 - z) / 0.05, 0.0, 1.0))
		return maxf(0.004, (0.036 + 0.026 * pow(clampf((-z + 0.02) / 0.95, 0.0, 1.0), 1.6) + 0.018 * pow(clampf((z - 0.02) / 0.75, 0.0, 1.0), 1.6)) * minf(tip, tail)),
		func(z: float) -> float: return 0.16 * pow(clampf((-z - 0.80) / 0.30, 0.0, 1.0), 2.0) + 0.03 * pow(clampf((z - 0.68) / 0.12, 0.0, 1.0), 2.0),
		0.016, 48, func(u: float, z: float) -> Color:
			if z < -0.62 + u * 0.10 and z > -0.92 + u * 0.10:
				return jacket
			if z > 0.40 + u * 0.08 and z < 0.62 + u * 0.08:
				return jacket
			if absf(z + 0.55 - u * 0.10) < 0.022 or absf(z - 0.36 - u * 0.08) < 0.018:
				return Color("e4e2da")
			return base.lightened(0.12) if absf(u) < 0.2 else base)
	# крепления: рельс, головка, пятка, скистоп
	g.use(Geo.RUBBER, Color("191a1d")).at(0, 0.016, -0.03).box(0.056, 0.016, 0.44, 0.2)
	g.use(Geo.PAINT, Color("26282c")).at(0, 0.045, -0.245).loft([[-0.03, 0.036, 0.042], [0.0, 0.034, 0.038], [0.02, 0.020, 0.022]], 6, 14, 0.0, 3.0)
	g.at(0, 0.050, 0.150).loft([[-0.035, 0.032, 0.050], [0.01, 0.030, 0.036], [0.045, 0.018, 0.016]], 6, 14, 0.0, 3.0)
	g.use(Geo.METAL, Color("a9aeb5")).at(0, 0.058, -0.285).box(0.030, 0.010, 0.012, 0.3)
	g.use(Geo.PAINT, jacket).at(0, 0.088, 0.170, Vector3(0.6, 0, 0)).box(0.026, 0.010, 0.050, 0.3)
	return g


func _m_board() -> Geo:
	var g := Geo.new()
	var base := Color("29394a")
	g.use(Geo.PAINT, base)
	_plank(g, -0.80, 0.80, func(z: float) -> float:
		var e := sqrt(clampf(1.0 - pow(clampf((absf(z) - 0.58) / 0.22, 0.0, 1.0), 2.0), 0.0, 1.0))
		return maxf(0.004, (0.125 + 0.028 * pow(absf(z) / 0.58, 2.0) if absf(z) < 0.58 else 0.153) * e),
		func(z: float) -> float: return 0.10 * pow(clampf((absf(z) - 0.55) / 0.25, 0.0, 1.0), 1.8), 0.013, 44,
		func(u: float, z: float) -> Color:
			var r := sin(z * 7.0 + u * 1.6) * 0.5 + 0.35 * sin(z * 15.0 - u * 2.4)   # хребет на рисунке
			if u * 0.9 > r:
				return base if absf(u * 0.9 - r) > 0.13 else Color("e2dccd")
			return Color("bf5a2c") if z < 0.15 + u * 0.2 else Color("d8a04a"))
	for z: float in [-0.28, 0.28]:         # крепления: диск, хайбэк, стропы
		var yw := -0.18 if z < 0.0 else 0.18
		var b := Basis(Vector3.UP, yw)
		for q: Array in [[Geo.RUBBER, Color("1a1b1e"), Vector3(0, 0.018, 0), Vector3(0.235, 0.016, 0.115)], [Geo.RUBBER, Color("24262b"), Vector3(0, 0.030, 0), Vector3(0.20, 0.010, 0.095)]]:
			g.use(q[0], q[1])
			g.xf = Transform3D(b, Vector3(0, 0, z) + b * (q[2] as Vector3))
			g.box(q[3].x, q[3].y, q[3].z, 0.3)
		g.use(Geo.PAINT, Color("23252a"))
		g.xf = Transform3D(b * Basis(Vector3.BACK, -0.22), Vector3(0.125, 0.12, z))
		g.loft([[-0.10, 0.012, 0.050], [0.0, 0.014, 0.056], [0.09, 0.012, 0.044], [0.11, 0.008, 0.026]], 8, 14, 0.0, 3.0)
		for sx: float in [-0.055, 0.035]:
			g.use(Geo.RUBBER, Color("2b2d33"))
			g.xf = Transform3D(b, Vector3(0, 0, z))
			g.tube([Vector3(sx, 0.025, -0.062), Vector3(sx, 0.095, -0.052), Vector3(sx, 0.125, 0.0), Vector3(sx, 0.095, 0.052), Vector3(sx, 0.025, 0.062)], [0.013, 0.015, 0.016, 0.015, 0.013], 6)
			g.use(Geo.METAL, Color("a9aeb5"))
			g.xf = Transform3D(b, Vector3(0, 0, z) + b * Vector3(sx, 0.105, -0.045))
			g.box(0.030, 0.014, 0.024, 0.3)
	return g


## Деревянные сани: гнутые полозья со стальной подковкой, стойки, рейки, верёвка
func _m_sled() -> Geo:
	var g := Geo.new()
	var ash := Color("b88a58")
	for sd: float in [-1.0, 1.0]:
		var run := []
		for q: Array in [[0.74, 0.045], [0.45, 0.028], [0.0, 0.026], [-0.45, 0.028], [-0.72, 0.045], [-0.90, 0.12], [-1.00, 0.24], [-0.98, 0.36], [-0.86, 0.41]]:
			run.append(Vector3(sd * 0.27, q[1], q[0]))
		g.home().use(Geo.WOOD, ash, 0.0).tube(run, [0.021], 8)
		var steel := []
		for v: Vector3 in run.slice(0, 7):
			steel.append(v + Vector3(0, -0.017, 0.0))
		g.use(Geo.METAL, Color("9ba0a7")).tube(steel, [0.013], 6)
		for z: float in [-0.48, 0.02, 0.52]:
			g.home().use(Geo.WOOD, ash.darkened(0.12)).rod(Vector3(sd * 0.27, 0.03, z), Vector3(sd * 0.235, 0.245, z), 0.018, 0.017, 7)
			g.use(Geo.METAL, Color("6c7076")).at(sd * 0.268, 0.055, z).box(0.050, 0.045, 0.030, 0.2)
		g.home().use(Geo.WOOD, ash).rod(Vector3(sd * 0.225, 0.262, -0.92), Vector3(sd * 0.225, 0.262, 0.72), 0.018, 0.018, 7)
	for z: float in [-0.48, 0.02, 0.52]:
		g.use(Geo.WOOD, ash.darkened(0.12)).home().rod(Vector3(-0.25, 0.245, z), Vector3(0.25, 0.245, z), 0.017, 0.017, 7)
	for i in 6:                            # рейки сиденья
		g.use(Geo.WOOD, ash.lightened(0.04 * (i % 3)))
		g.at((i - 2.5) * 0.074, 0.283, 0.02).box(0.054, 0.018, 1.36, 0.3)
		for z: float in [-0.48, 0.52]:
			g.use(Geo.METAL, Color("8a8f96")).at((i - 2.5) * 0.074, 0.293, z).ball(0.008, 6)
	g.use(Geo.WOOD, ash.darkened(0.06)).home().rod(Vector3(-0.29, 0.405, -0.875), Vector3(0.29, 0.405, -0.875), 0.019, 0.019, 8)
	g.use(Geo.FABRIC, Color("8f3a30"), 0.0).at(0, 0.312, 0.30).loft([[-0.018, 0.19, 0.27], [0.0, 0.215, 0.295], [0.022, 0.185, 0.265]], 6, 24, 0.05, 4.5)   # подушка
	g.home().use(Geo.KNIT, Color("9a8a6c")).tube([Vector3(-0.27, 0.37, -0.97), Vector3(-0.16, 0.45, -0.80), Vector3(0.0, 0.475, -0.62), Vector3(0.16, 0.45, -0.80), Vector3(0.27, 0.37, -0.97)], [0.010], 6)
	return g


func set_ride(i: int) -> void:
	ride = i
	rd = RIDES[i]
	_trail.clear()
	_gear(true)


## Показать снаряд под ногами (при падении он отлетает)
func _gear(on: bool) -> void:
	_gear_on = on
	for i in 2:
		skis[i].visible = on and ride == 0
		poles[i].visible = on and ride == 0
	board.visible = on and ride == 1
	sled.visible = on and ride == 2


func is_running() -> bool:
	return state == "run"


func height_above() -> float:
	return y - tr.surface(x, s)


func reset(track: SkiTrack, at_s: float, v := 0.0) -> void:
	tr = track
	s = at_s
	x = tr.center(s)
	y = tr.ground(x, s)
	vy = 0.0
	speed = v
	yaw = atan(tr.heading(s))
	grounded = true
	flip = 0.0
	spin = 0.0
	_spin_show = 0.0
	_drift = 0.0
	turbo = false
	boost_t = 0.0
	rocket_t = 0.0
	shove = 0.0
	magnet_t = 0.0
	shield = false
	bump_cd = 0.0
	off_track = 0.0
	_crash_t = 0.0
	_up = tr.normal(x, s)
	_trail.clear()
	com.rotation = Vector3.ZERO
	_gear(true)
	visible = true


func crash() -> void:
	state = "crash"
	_crash_t = 0.0
	grounded = false
	vy = 6.0 + speed * 0.1
	turbo = false
	puff.restart()


func jump() -> void:
	_jump_buf = 0.15


# ------------------------------------------------------------ физика
func tick(dt: float) -> void:
	_anim += dt
	invul = maxf(0.0, invul - dt)
	on_ice = maxf(0.0, on_ice - dt)
	boost_t = maxf(0.0, boost_t - dt)
	magnet_t = maxf(0.0, magnet_t - dt)
	if rocket_t > 0.0:
		rocket_t = maxf(0.0, rocket_t - dt)
		if rocket_t == 0.0:                # короткий запас, чтобы не врезаться в момент выключения
			invul = maxf(invul, 0.6)
	bump_cd = maxf(0.0, bump_cd - dt)
	_jump_buf -= dt
	if in_jump:
		_jump_buf = 0.13
		in_jump = false
	match state:
		"crash":
			_tick_crash(dt)
		"wait":
			y = tr.ground(x, s)
		_:
			_tick_move(dt)
	_animate(dt)
	hero.fist = move_toward(hero.fist, 1.0 if ride == 0 and _gear_on else (0.85 if ride == 2 and grounded or grabbing else 0.15), dt * 5.0)
	hero.tuck = move_toward(hero.tuck, 1.0 if ride == 0 and in_tuck and grounded and not in_brake and state == "run" else 0.0, dt * 4.0)
	hero.mat.set_shader_parameter("wind", clampf((speed - 8.0) / 22.0, 0.0, 1.0))
	hero.solve(self)
	for i in 2:
		poles[i].global_transform = hero.grips[i] * Transform3D(Basis(), Vector3(0, 0.352, 0))
	_ribbons(dt)
	if buffs:
		buffs.tick(dt)


func _tick_move(dt: float) -> void:
	x += shove * dt
	shove = lerpf(shove, 0.0, 1.0 - exp(-dt * 5.0))
	var th := atan(tr.heading(s))
	var e := absf(x - tr.center(s)) - tr.half_width(s)
	off_track = clampf(e / 4.0, 0.0, 1.0)
	soft = tr.powder(s) * (1.0 - off_track)
	if grounded:
		var rel := wrapf(yaw - th, -PI, PI)
		var grip: float = tr.th.grip
		if on_ice > 0.0:
			grip *= 0.3
		var want := in_steer * (float(rd.angle) + (0.16 if in_brake else 0.0))
		rel = lerpf(rel, want, 1.0 - exp(-dt * float(rd.turn) * grip))
		yaw = th + rel
		carve = lerpf(carve, clampf((want - rel) * 2.2 + rel * 0.7, -1, 1), 1.0 - exp(-dt * 10))
		var dx := sin(yaw)
		var ds := cos(yaw)
		var gy0 := tr.ground(x, s)
		var gr := (tr.ground(x + dx * 1.2, s + ds * 1.2) - gy0) / 1.2
		var acc := -G * gr / sqrt(1.0 + gr * gr)
		acc -= float(rd.tuck if in_tuck and not in_brake else rd.drag) * float(tr.th.get("drag_k", 1.0)) * speed * speed + 0.4 + absf(rel) * 2.0
		if in_brake:
			acc -= float(rd.brake) * float(tr.th.get("brake_k", 1.0)) * grip
		if turbo or boost_t > 0.0:
			acc += 13.0
		if rocket_t > 0.0:
			acc += 24.0
		if speed < 9.0 and not in_brake:
			acc += 6.0
		acc -= off_track * speed * 0.45 + soft * speed * float(rd.pow)
		if state == "finish":
			acc -= 7.0
		speed = clampf(speed + acc * dt, 0.0 if state == "finish" else 4.0, 52.0)
		x += dx * speed * dt
		s += ds * speed * dt
		_on_ramp = tr.ramp_height(x - dx * speed * dt, s - ds * speed * dt) > 0.0
		var gy := tr.ground(x, s)
		var gv := minf((gy - y) / maxf(dt, 0.001), speed * 0.55 + 2.0)
		var nv := vy - G * dt
		if _jump_buf > 0.0 and state == "run":
			vy = maxf(vy, gv) + float(rd.jump)
			_leave()
			y += vy * dt
		elif soft > 0.05 and tr.ramp_height(x, s) <= 0.0 and not _on_ramp and gy > y - 0.6 - speed * dt * 1.2:
			# пухляк держит: на волнах лыжи идут по снегу, в воздух — только прыжком или с трамплина
			y = gy
			vy = lerpf(maxf(gv, nv), gv, minf(1.0, soft * 3.0))
		elif gv < nv - 1.5:
			vy = nv
			_leave()
			y += vy * dt
		else:
			y = gy
			vy = maxf(gv, nv)
	else:
		air_time += dt
		carve = lerpf(carve, 0.0, dt * 6.0)
		vy -= G * dt
		speed = maxf(4.0, speed - 0.0012 * speed * speed * dt)
		if in_steer == 0.0:
			_lock_steer = false
		if in_flip == 0.0:
			_lock_flip = false
		var st := 0.0 if _lock_steer else in_steer
		var fl := 0.0 if _lock_flip else in_flip
		if _lock_steer:
			yaw += in_steer * 0.35 * dt
		_drift = lerpf(_drift, in_drift, 1.0 - exp(-dt * 9.0))
		var off := wrapf(yaw - th, -PI, PI)
		# у предела увод плавно слабеет, обратно к оси работает в полную силу
		var room := clampf((AIR_YAW - off * signf(_drift)) / 0.25, 0.0, 1.0)
		yaw += _drift * float(rd.drift) * room * dt
		x += sin(yaw) * speed * dt
		s += cos(yaw) * speed * dt
		y += vy * dt
		if fl != 0.0:
			flip += fl * float(rd.flip) * dt
		else:  # докрутка до ближайшего полного оборота
			flip = move_toward(flip, roundf(flip / TAU) * TAU, 2.8 * dt)
		if st != 0.0:
			spin += st * float(rd.spin) * dt
		else:
			spin = move_toward(spin, roundf(spin / PI) * PI, 4.0 * dt)
		grabbing = in_grab and air_time > 0.12
		if grabbing:
			grab_time += dt
		var gy := tr.ground(x, s)
		if y <= gy:
			_land(gy, dt)


func _leave() -> void:
	grounded = false
	_jump_buf = 0.0
	air_time = 0.0
	flip = 0.0
	spin = 0.0
	grab_time = 0.0
	_lock_steer = in_steer != 0.0
	_lock_flip = in_flip != 0.0
	took_off.emit()


func _land(gy: float, dt: float) -> void:
	var gv := (tr.ground(x + sin(yaw) * speed * dt, s + cos(yaw) * speed * dt) - gy) / maxf(dt, 0.001)
	var impact := clampf((gv - vy) / 18.0, 0.0, 1.0)
	y = gy
	vy = gv
	grounded = true
	grabbing = false
	var fe := absf(flip - roundf(flip / TAU) * TAU)
	var se := absf(spin - roundf(spin / PI) * PI)
	var res := {
		"air": air_time, "impact": impact, "grab": grab_time,
		"flips": int(roundf(absf(flip) / TAU)), "flip_dir": signf(flip), "spins": int(roundf(absf(spin) / PI)) * 180,
		"ok": fe < 1.15 + 0.5 * soft, "clean": fe < 0.45 and se < 0.6,
	}
	_spin_show = wrapf(spin, -PI, PI)
	flip = wrapf(flip, -PI, PI)
	spin = 0.0
	_squash = maxf(_squash, impact)
	if se > 1.0:
		speed *= 0.8
	if air_time > 0.25:
		puff.restart()
	landed.emit(res)


func _tick_crash(dt: float) -> void:
	_crash_t += dt
	speed = maxf(0.0, speed - (14.0 if grounded else 5.0) * dt)
	x += sin(yaw) * speed * dt
	s += cos(yaw) * speed * dt
	vy -= G * dt
	y += vy * dt
	var gy := tr.surface(x, s)
	if y <= gy:
		y = gy
		if vy < -4.0 and _crash_t < 1.2:
			vy = -vy * 0.45
			puff.restart()
		else:
			vy = maxf(0.0, vy)
			grounded = true


# ------------------------------------------------------------ анимация
## Поправки позы под снаряд
func _ride_pose(tg: Dictionary) -> void:
	var tucked := grounded and in_tuck and not in_brake
	var cheer := state == "finish" and speed < 9.0
	if ride == 1:
		tg.stance = 0.3
		tg.crouch = minf(tg.crouch, 0.5)
		tg.wedge = 0.0
		tg.pitch = 0.2 + (0.35 if tucked else 0.0)
		if grabbing:
			tg.pitch = 1.0
			tg.arm = 0.35
			tg.spread = 0.15
		elif not cheer:
			tg.arm = 0.35
			tg.spread = 0.45 if tucked else 0.95 + 0.12 * sin(_anim * 5.0)
			tg.elbow = 0.4
		if grounded and in_brake:
			tg.skid = 1.15 if in_steer <= 0.0 else -1.15
			tg.lean = 0.0
	elif ride == 2:
		tg.stance = 0.14
		tg.twist = carve * -0.2
		tg.pitch = -0.15
		if tucked:
			tg.pitch = -0.95            # лёг на спину, как саночник
		elif not grounded:
			tg.pitch = 0.25
		elif in_brake:
			tg.pitch = -0.4
		if grabbing:
			tg.pitch = 0.75
			tg.arm = 1.0
			tg.elbow = 0.1
		elif not cheer:
			tg.arm = 0.15 if tucked else 0.75
			tg.spread = 0.25 if grounded else 1.5
			tg.elbow = 0.5 if grounded else 0.2


func _animate(dt: float) -> void:
	var tg := {"crouch": 0.28, "pitch": 0.38, "arm": 0.55, "spread": 0.35, "elbow": 0.95, "wedge": 0.0, "stance": 0.17, "lean": 0.0, "twist": 0.0, "cross": 0.0, "skid": 0.0}
	var rate := 11.0
	_squash = move_toward(_squash, 0.0, dt * 2.6)
	if state == "wait":
		tg.crouch = 0.2 + 0.05 * sin(_anim * 3.0)
		tg.arm = 0.35 + 0.15 * sin(_anim * 3.0)
	elif state == "finish" and speed < 9.0:
		tg.crouch = 0.12 + 0.12 * absf(sin(_anim * 6.0))
		tg.pitch = 0.0
		tg.arm = 2.9 + 0.25 * sin(_anim * 9.0)
		tg.spread = 0.5
		tg.elbow = 0.2
	elif state == "crash":
		tg.crouch = 0.5 + 0.4 * sin(_anim * 13.0)
		tg.arm = 1.5 + 1.4 * sin(_anim * 15.0)
		tg.spread = 1.2
		tg.stance = 0.35
		tg.wedge = 0.6 * sin(_anim * 11.0)
		rate = 18.0
	elif not grounded:
		if grabbing:
			tg.crouch = 0.95
			tg.pitch = 0.9
			tg.arm = 0.2
			tg.elbow = 0.3
			tg.cross = 0.55
		elif absf(flip) > 0.4 or absf(spin) > 0.4:
			tg.crouch = 0.75
			tg.pitch = 0.7
			tg.arm = 0.8
			tg.spread = 0.2
			tg.elbow = 1.7
		else:
			tg.crouch = 0.35 if vy > 0.0 else 0.12
			tg.pitch = 0.35
			tg.arm = 1.0 + 0.3 * sin(_anim * 8.0)
			tg.spread = 1.15 + 0.15 * sin(_anim * 7.0)
			tg.elbow = 0.35
	else:
		var bob := sin(_anim * (6.0 + speed * 0.35)) * 0.035
		tg.crouch = 0.3 + bob + absf(carve) * 0.2
		tg.lean = -carve * minf(1.0, speed / 18.0) * float(rd.lean)
		tg.twist = carve * 0.25
		if in_tuck and not in_brake:
			tg.crouch = 0.72 + bob * 0.6
			tg.pitch = 1.12
			tg.arm = 1.9
			tg.spread = 0.04
			tg.elbow = 1.15
		if in_brake:
			tg.wedge = 0.42
			tg.stance = 0.3
			tg.pitch = 0.2
			tg.arm = 0.8
			tg.spread = 0.8
			tg.crouch = 0.45
		elif speed < 9.0 and state == "run" and ride == 0:   # толкается палками
			tg.arm = 0.6 + 0.9 * sin(_anim * 7.0)
			tg.pitch = 0.45 - 0.25 * sin(_anim * 7.0)
	if state != "crash":
		_ride_pose(tg)
	var k := 1.0 - exp(-dt * rate)
	for q: String in tg:
		pose[q] = lerpf(pose[q], tg[q], k)

	var cr := clampf(float(pose.crouch) + _squash * 0.55, 0.05, 1.0)
	var a := acos(clampf(1.0 - 0.55 * cr, 0.3, 1.0))
	var hip := 2.0 * THIGH * cos(a) + 0.14
	pelvis.position = Vector3(0, hip, 0.12 * cr)
	torso.rotation = Vector3(-float(pose.pitch) - cr * 0.12, float(pose.twist), -float(pose.lean) * 0.55)
	hips.rotation.x = torso.rotation.x * 0.55
	head.rotation = Vector3(float(pose.pitch) * 0.75, carve * -0.3, float(pose.lean) * -0.25)
	pelvis.rotation = Vector3.ZERO
	body.rotation.y = float(pose.skid)
	if ride == 1:                       # боком, левая нога впереди
		pelvis.rotation.y = -PI / 2
		pelvis.position = Vector3(0, hip + 0.03, 0)
		torso.rotation = Vector3(-float(pose.pitch) - cr * 0.12, 0.45 - carve * 0.35, 0)
		head.rotation = Vector3(float(pose.pitch) * 0.6, 1.0, 0)
	elif ride == 2 and state != "crash":  # сидя
		pelvis.position = Vector3(0, 0.46 - _squash * 0.08 + (0.1 if grabbing else 0.0), 0.3)
		head.rotation.x = float(pose.pitch) * 0.8
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		arms[i].rotation = Vector3(float(pose.arm), 0, sd * float(pose.spread))
		fores[i].rotation = Vector3(float(pose.elbow), 0, 0)
		thighs[i].position.x = sd * float(pose.stance)
		thighs[i].rotation = Vector3(a, 0, 0)
		shins[i].rotation = Vector3(-2.0 * a, 0, 0)
		boots[i].rotation = Vector3(a, 0, 0)
		skis[i].rotation = Vector3(float(pose.cross) * 0.5, sd * float(pose.wedge) + float(pose.cross) * sd * 0.5, 0)
		if ride == 2 and state != "crash":
			thighs[i].rotation.x = 1.5
			shins[i].rotation.x = -0.3
			boots[i].rotation.x = -0.75
	if state == "crash" and _gear_on and _crash_t > 0.25:
		_gear(false)
	body.rotation.z = float(pose.lean)

	# ориентация по склону
	var tn := tr.normal(x, s)
	if not grounded and state != "crash":
		tn = tn.slerp(Vector3.UP, 0.55)
	_up = _up.slerp(tn, 1.0 - exp(-dt * (14.0 if grounded else 4.0))).normalized()
	_sink = lerpf(_sink, 0.14 * soft if grounded else 0.0, 1.0 - exp(-dt * 8.0))
	position = Vector3(x, y - _sink, -s)
	var f := Vector3(sin(yaw), 0, -cos(yaw))
	var right := f.cross(_up).normalized()
	basis = Basis(right, _up, right.cross(_up))
	if state == "crash":
		com.rotation += Vector3(-11.0, 3.0, 5.0) * dt * clampf(1.6 - _crash_t, 0.0, 1.0)
	else:
		if grounded:
			flip = lerpf(flip, 0.0, 1.0 - exp(-dt * 12))
			_spin_show = lerpf(_spin_show, 0.0, 1.0 - exp(-dt * 9))
			_drift = lerpf(_drift, 0.0, 1.0 - exp(-dt * 12))
		else:
			_spin_show = spin
		com.basis = Basis(Vector3.BACK, -_drift * 0.42) * Basis(Vector3.UP, -_spin_show) * Basis(Vector3.RIGHT, -flip)
	visible = invul <= 0.0 or state == "crash" or fmod(invul, 0.2) < 0.13

	var sp := 0.0
	if grounded and state != "crash":
		sp = clampf(absf(carve) * 0.9 + (1.0 if in_brake else 0.0) + off_track + soft * 0.75, 0.0, 1.0) * clampf(speed / 16.0, 0.0, 1.0)
	spray.emitting = sp > 0.12
	spray.amount_ratio = clampf(sp, 0.05, 1.0)
	spray.position = Vector3(carve * 0.35, 0.05, 0.4)
	var v := Vector3(sin(yaw), 0, -cos(yaw)) * speed + Vector3(0, minf(vy, 0.0), 0)
	var sm: ShaderMaterial = spray.process_material
	sm.set_shader_parameter("body_vel", v)
	sm.set_shader_parameter("push", v * 0.45 + global_basis.x * -carve * 5.0 + Vector3(0, 2.0 + 2.5 * absf(carve) + 1.5 * soft, 0))
	sm.set_shader_parameter("soft", soft)


func _ribbons(dt: float) -> void:
	# след на снегу
	var r := global_basis.x
	var gp := global_position
	if grounded and state != "crash":
		var c := gp + _up * 0.05
		if _trail.is_empty() or _trail[-1].is_empty() or (_trail[-1][0] as Vector3).distance_to(c - r * float(rd.track[0])) > 0.9:
			_trail.append([c - r * float(rd.track[0]), c + r * float(rd.track[0]), r, tr.height(x, s) - y, tr.wave_amount(tr.profile(s), x)])
	elif not _trail.is_empty() and not _trail[-1].is_empty():
		_trail.append([])
	while _trail.size() > 85:
		_trail.pop_front()
		_trail_n += 1
	_trail_mesh.clear_surfaces()
	var n := _trail.size()
	var lift := PackedFloat32Array()      # след лежит на волнах и движется вместе с ними
	lift.resize(n)
	for i in n:
		if not _trail[i].is_empty() and float(_trail[i][4]) > 0.01:
			var tp: Vector3 = (_trail[i][0] + _trail[i][1]) * 0.5
			lift[i] = float(_trail[i][3]) + tr.surface(tp.x, -tp.z) - tr.height(tp.x, -tp.z) + 0.03
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var w := float(rd.track[1]) * 1.9
	for q in int(rd.track[2]):
		for i in n:
			var m: Array = _trail[i]
			if m.is_empty():
				continue
			var a: Vector3 = m[q] + Vector3(0, lift[i], 0)
			var side: Vector3 = m[2] * w
			var k := v.size()
			v.append(a - side)
			v.append(a + side)
			var fade := Color(1, 1, 1, minf(1.0, i / 25.0))
			c.append(fade)
			c.append(fade)
			var along := (_trail_n + i) * 0.9
			uv.append(Vector2(-1.0, along))
			uv.append(Vector2(1.0, along))
			if i < n - 1 and not _trail[i + 1].is_empty():
				idx.append_array([k, k + 2, k + 3, k, k + 3, k + 1])
	if idx.is_empty():
		return
	var up := PackedVector3Array()
	up.resize(v.size())
	up.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = up
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_trail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
