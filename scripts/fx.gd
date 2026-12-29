class_name Fx
extends Node3D
## Все GPU-частицы сцены и карта высот, по которой они сталкиваются со склоном.

const ROWS := 64
const COLS := 25
const STEP := 3.0

static var field_img := Image.create(COLS, ROWS, false, Image.FORMAT_RGF)
static var field: ImageTexture

var weather := GPUParticles3D.new()
var drift := GPUParticles3D.new()
var bursts := {}
var th: Dictionary
var quality := 1
var _row := -100000
var _tr: SkiTrack


static func field_tex() -> ImageTexture:
	if not field:
		field = ImageTexture.create_from_image(field_img)
	return field


static func process_mat(shader: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("field", field_tex())
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


static func mote(params := {}) -> QuadMesh:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/mote.gdshader")
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	var q := QuadMesh.new()
	q.material = m
	return q


static func emitter(n: int, life: float, mat: ShaderMaterial, mesh: Mesh, one_shot := false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	_setup(p, n, life, mat, mesh)
	p.one_shot = one_shot
	p.explosiveness = 1.0 if one_shot else 0.0
	p.emitting = false
	return p


static func _setup(p: GPUParticles3D, n: int, life: float, mat: ShaderMaterial, mesh: Mesh) -> void:
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.fixed_fps = 0
	p.interpolate = false
	p.process_material = mat
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-60, -45, -60), Vector3(120, 90, 120))


func _ready() -> void:
	for p: GPUParticles3D in [weather, drift]:
		p.emitting = false
		add_child(p)
	_setup(weather, 100, 3600.0, process_mat(preload("res://shaders/p_weather.gdshader")), mote())
	weather.explosiveness = 1.0
	_setup(drift, 100, 3600.0, process_mat(preload("res://shaders/p_drift.gdshader")), mote({"billboard": false}))
	drift.explosiveness = 1.0
	drift.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_burst("coin", 4, 26, 0.55, {"power": 4.5, "up": 2.5, "size": Vector2(0.05, 0.13), "c0": Color("ffd24a"), "c1": Color("fff6c0")}, {"glow": 2.0, "hard": 0.4, "lit": 0.0})
	_burst("confetti", 2, 130, 1.7, {"power": 7.0, "up": 5.0, "grav": 7.0, "drag": 1.4, "size": Vector2(0.07, 0.15), "rainbow": 1.0}, {"hard": 1.0, "glow": 1.2, "lit": 0.0})
	_burst("snow", 3, 150, 1.1, {"power": 6.5, "up": 4.0, "area": 0.6, "size": Vector2(0.08, 0.34), "bounce": 0.15}, {"hard": 0.15})
	_burst("boost", 2, 70, 0.6, {"power": 5.0, "up": 1.0, "grav": 2.0, "area": 0.8, "size": Vector2(0.05, 0.14), "c0": Color("2fe0ff"), "c1": Color("b8fff4")}, {"glow": 2.0, "lit": 0.0})
	for q: String in Buffs.INFO:
		var c: Color = Buffs.INFO[q].color
		_burst(q, 2, 120, 0.9, {"power": 7.5, "up": 2.5, "grav": 3.0, "area": 0.7, "size": Vector2(0.07, 0.2), "c0": c, "c1": c.lightened(0.45)}, {"glow": 1.8, "hard": 0.6, "lit": 0.0})
	_burst("ring", 2, 60, 0.6, {"power": 5.0, "up": 1.5, "area": 1.0, "size": Vector2(0.04, 0.12), "c0": Color("38e0ff"), "c1": Color("ffffff")}, {"glow": 2.2, "lit": 0.0})


func _burst(n: String, count: int, amount: int, life: float, params: Dictionary, draw: Dictionary) -> void:
	var list: Array[GPUParticles3D] = []
	for i in count:
		var p := emitter(amount, life, process_mat(preload("res://shaders/p_burst.gdshader"), params), mote(draw), true)
		add_child(p)
		list.append(p)
	bursts[n] = list


func burst(n: String, pos: Vector3, vel := Vector3.ZERO) -> void:
	var list: Array[GPUParticles3D] = bursts[n]
	var p: GPUParticles3D = list.pop_front()
	list.append(p)
	p.global_position = pos
	(p.process_material as ShaderMaterial).set_shader_parameter("base_vel", vel)
	p.restart()


## Разогрев: один раз прорисовать всплески под землёй, чтобы первый трюк не дёрнул кадр
func warm_up(at: Vector3) -> void:
	for n: String in bursts:
		for i in (bursts[n] as Array).size():
			burst(n, at)


func set_quality(q: int) -> void:
	quality = q
	if not th.is_empty():
		apply(th)


func apply(theme: Dictionary) -> void:
	th = theme
	var k: float = [0.35, 1.0, 2.0][quality]
	var c: Color = th.snow
	var w := {}
	match th.weather:
		"snow":
			w = {"wind": Vector3(1.5, -3.0, 0.5), "swirl": 0.7, "size": Vector2(0.05, 0.15), "tint": Color(1, 1, 1, 0.9)}
		"leaves":
			w = {"wind": Vector3(3.0, -1.6, 0.6), "swirl": 1.3, "size": Vector2(0.10, 0.22), "tint": Color("ff8a3a")}
		"sand":
			w = {"wind": Vector3(12.0, -0.2, 4.0), "swirl": 0.8, "size": Vector2(0.04, 0.12), "tint": Color(1.0, 0.82, 0.55, 0.6)}
		"embers":
			w = {"wind": Vector3(1.2, 2.2, 0.4), "swirl": 1.5, "size": Vector2(0.04, 0.13), "tint": Color(1.0, 0.42, 0.1), "flicker": 1.0}
	w["flicker"] = w.get("flicker", 0.0)
	for q: String in w:
		(weather.process_material as ShaderMaterial).set_shader_parameter(q, w[q])
	var wm: ShaderMaterial = (weather.draw_pass_1 as QuadMesh).material
	wm.set_shader_parameter("glow", 2.6 if th.weather == "embers" else 1.0)
	wm.set_shader_parameter("lit", 0.0 if th.weather in ["embers", "leaves"] else 1.0)
	wm.set_shader_parameter("hard", 0.8 if th.weather == "leaves" else 0.0)
	weather.amount = int(th.weather_n * 2.0 * k)
	weather.restart()
	var d: Dictionary = {"tint": Color(c.lightened(0.35), th.drift), "wind": Vector2(5.0, -9.0) * (1.5 if th.weather == "sand" else 1.0)}
	for q: String in d:
		(drift.process_material as ShaderMaterial).set_shader_parameter(q, d[q])
	drift.amount = int(650 * k)
	drift.restart()
	for p: GPUParticles3D in bursts.snow:
		(p.process_material as ShaderMaterial).set_shader_parameter("c0", c.lightened(0.3))
		(p.process_material as ShaderMaterial).set_shader_parameter("c1", c)


## Обновляет карту высот по мере спуска: за раз пересчитываются только новые строки
func follow(tr: SkiTrack, s: float, cam: Camera3D) -> void:
	var need := floori((s + 125.0) / STEP)
	if tr != _tr or need < _row - 2 or need - _row > ROWS:
		_tr = tr
		_row = need - ROWS
	var changed := false
	while _row < need:
		_row += 1
		changed = true
		var ss := _row * STEP
		var pr := tr.profile(ss)
		for c in COLS:
			var x := pr[SkiTrack.CX] + (c - COLS / 2) * STEP
			field_img.set_pixel(c, posmod(_row, ROWS), Color(tr.shape(pr, x, ss), pr[SkiTrack.CX], 0))
	if changed:
		field_tex().update(field_img)
	var f := -cam.global_basis.z
	var at := cam.position + f * 20.0
	(weather.process_material as ShaderMaterial).set_shader_parameter("center", at + Vector3(0, 3, 0))
	(drift.process_material as ShaderMaterial).set_shader_parameter("center", at + f * 10.0)
	weather.position = at
	drift.position = at
