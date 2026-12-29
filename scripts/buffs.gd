class_name Buffs
extends Node3D
## Баффы: общие для трассы, лыжника и приборов цвет и силуэт. Узел висит на лыжнике и показывает, что сейчас действует.

const INFO := {
	"rocket": {"name": "РАКЕТА", "hint": "разгон и неуязвимость", "color": Color("ff6a1a"), "time": 3.2},
	"magnet": {"name": "МАГНИТ", "hint": "монеты летят к тебе", "color": Color("b04dff"), "time": 9.0},
	"shield": {"name": "ЩИТ", "hint": "выдержит один удар", "color": Color("1fd98a"), "time": 0.0},
}

var k: Skier
var packs: Array[Node3D] = []
var flames: Array[MeshInstance3D] = []
var smoke: GPUParticles3D
var magnet := Node3D.new()
var rings: Array[MeshInstance3D] = []
var bubble: MeshInstance3D
var _grow := {"rocket": 0.0, "magnet": 0.0, "shield": 0.0}
var _t := 0.0
var _break := 0.0


static func fx_mat(mode: int, c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/buff.gdshader")
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("tint", c)
	return m


## Модель баффа высотой около метра, центр в нуле
static func mesh(kind: String) -> ArrayMesh:
	return Props.simple("buff_" + kind, func() -> ArrayMesh:
		var g := Geo.new()
		var c: Color = INFO[kind].color
		var white := Color("f4f2ec")
		match kind:
			"rocket":
				g.use(Geo.PAINT, white).loft([[-0.40, 0.11, 0.11], [-0.2, 0.17, 0.17], [0.08, 0.17, 0.17], [0.2, 0.14, 0.14]], 12, 18)
				g.use(Geo.PAINT, c).loft([[0.2, 0.142, 0.142], [0.36, 0.085, 0.085], [0.5, 0.008, 0.008]], 9, 18)
				g.loft([[-0.24, 0.172, 0.172], [-0.14, 0.177, 0.177]], 2, 18)
				g.use(Geo.METAL, Color("4a4d54")).loft([[-0.5, 0.12, 0.12], [-0.4, 0.075, 0.075]], 3, 14)
				for i in 3:
					var a := i * TAU / 3.0
					g.xf = Transform3D(Basis(Vector3.UP, a), Vector3.ZERO)
					g.use(Geo.PAINT, c).rod(Vector3(0.13, -0.16, 0), Vector3(0.31, -0.42, 0), 0.035, 0.028, 6)
					g.rod(Vector3(0.31, -0.40, 0), Vector3(0.31, -0.54, 0), 0.032, 0.02, 6)
					g.rod(Vector3(0.12, -0.34, 0), Vector3(0.31, -0.45, 0), 0.03, 0.028, 6)
				g.home().use(Geo.LAMP, Color("5fdcff")).at(0, 0.06, 0.155).ball(0.06, 12)
				g.at(0, 0.06, -0.155).ball(0.06, 12)
			"magnet":
				var u := []
				for i in 17:
					var a := PI + PI * i / 16.0
					u.append(Vector3(cos(a) * 0.32, sin(a) * 0.32 - 0.1, 0))
				u.push_front(Vector3(-0.32, 0.18, 0))
				u.append(Vector3(0.32, 0.18, 0))
				g.use(Geo.PAINT, c).tube(u, [0.125], 12)
				for sd: float in [-1.0, 1.0]:
					g.use(Geo.PAINT, white).rod(Vector3(sd * 0.32, 0.18, 0), Vector3(sd * 0.32, 0.42, 0), 0.13, 0.13, 12)
			"shield":
				var edge := func(e: float) -> Array: return [[-0.55, 0.01 * e, 0.03], [-0.36, 0.20 * e, 0.06], [-0.1, 0.36 * e, 0.07], [0.2, 0.41 * e, 0.07], [0.44, 0.41 * e, 0.06]]
				g.use(Geo.PAINT, white).loft(edge.call(1.0), 16, 26, 0.0, 2.6)
				g.xf = Transform3D(Basis.from_scale(Vector3(0.84, 0.86, 1.35)), Vector3(0, 0.005, 0))
				g.use(Geo.PAINT, c).loft(edge.call(1.0), 16, 26, 0.0, 2.6)
				g.use(Geo.PAINT, white)
				g.at(0, 0.02, 0).box(0.12, 0.56, 0.24)
				g.at(0, 0.10, 0).box(0.44, 0.12, 0.24)
		return g.commit())


static func _torus(r: float, w: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - w
	t.outer_radius = r
	t.rings = 40
	t.ring_segments = 6
	return t


func setup(sk: Skier) -> void:
	k = sk
	var fire := fx_mat(1, INFO.rocket.color)
	for sd: float in [-1.0, 1.0]:              # две ракеты за спиной
		var p := Node3D.new()
		p.position = Vector3(sd * 0.23, 0.26, 0.36)
		k.torso.add_child(p)
		Props.inst(mesh("rocket"), p)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.11
		cone.bottom_radius = 0.0
		cone.height = 1.0
		cone.cap_top = false
		cone.cap_bottom = false
		cone.material = fire
		var f := Props.inst(cone, p, Vector3(0, -1.0, 0))
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		packs.append(p)
		flames.append(f)
	smoke = Fx.emitter(110, 0.7, Fx.process_mat(preload("res://shaders/p_burst.gdshader"), {"power": 1.6, "up": 0.6, "grav": -1.5, "area": 0.22,
		"size": Vector2(0.10, 0.34), "c0": Color("ff6a1a"), "c1": Color("ffd27a")}), Fx.mote({"glow": 1.5, "lit": 0.0}))
	k.torso.add_child(smoke)
	smoke.position = Vector3(0, -0.6, 0.5)
	add_child(magnet)
	Props.inst(mesh("magnet"), magnet)
	for i in 3:                                # поле стягивается к лыжнику
		var r := Props.inst(_torus(1.0, 0.045), self, Vector3(0, 0.25, 0))
		r.material_override = fx_mat(2, INFO.magnet.color)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rings.append(r)
	var sp := SphereMesh.new()
	sp.radius = 1.25
	sp.height = 2.5
	bubble = Props.inst(sp, self, Vector3(0, 0.95, 0))
	bubble.material_override = fx_mat(0, INFO.shield.color)
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tick(0.0)


func shatter() -> void:
	_break = 1.0


func tick(dt: float) -> void:
	_t += dt
	var alive := k.state != "crash"
	var on := {"rocket": k.rocket_t > 0.0 and alive, "magnet": k.magnet_t > 0.0 and alive, "shield": k.shield and alive}
	for q: String in on:
		_grow[q] = move_toward(_grow[q], 1.0 if on[q] else 0.0, dt * 4.5)
	var pop := func(v: float) -> float: return maxf(0.001, v * (1.0 + 0.5 * sin(v * PI)))
	for i in 2:
		packs[i].visible = _grow.rocket > 0.0
		packs[i].scale = Vector3.ONE * 0.78 * float(pop.call(_grow.rocket))
		flames[i].visible = on.rocket
	smoke.emitting = on.rocket
	(smoke.process_material as ShaderMaterial).set_shader_parameter("base_vel", Vector3(sin(k.yaw), 0, -cos(k.yaw)) * k.speed * 0.55)
	# за две секунды до конца магнит мигает
	var blink: bool = k.magnet_t > 2.0 or fmod(k.magnet_t, 0.3) > 0.12
	magnet.visible = _grow.magnet > 0.0 and (blink or not on.magnet)
	magnet.position = Vector3(0, 2.45 + 0.06 * sin(_t * 4.0), 0)
	magnet.rotation.y = sin(_t * 2.2) * 0.5
	magnet.scale = Vector3.ONE * 0.75 * float(pop.call(_grow.magnet))
	for i in rings.size():
		var f := fposmod(_t * 0.9 + i / 3.0, 1.0)
		rings[i].visible = magnet.visible
		rings[i].scale = Vector3.ONE * lerpf(3.2, 0.5, f)
		(rings[i].material_override as ShaderMaterial).set_shader_parameter("power", sin(f * PI) * float(_grow.magnet))
	_break = maxf(0.0, _break - dt * 2.6)      # разбитый щит разлетается наружу
	bubble.visible = on.shield or _break > 0.0
	if _break > 0.0:
		bubble.scale = Vector3.ONE * (1.0 + (1.0 - _break) * 1.6)
		(bubble.material_override as ShaderMaterial).set_shader_parameter("power", _break * 1.5)
	else:
		bubble.scale = Vector3.ONE * float(pop.call(_grow.shield)) * (1.0 + 0.02 * sin(_t * 5.0))
		(bubble.material_override as ShaderMaterial).set_shader_parameter("power", 1.0)
