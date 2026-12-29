class_name Hero
extends Node3D
## Персонаж со скелетом (models/hero.glb, собран в Blender скриптами tools/hero).
## Skier задаёт позу своими узлами-направляющими, здесь она переносится на кости:
## корпус гнётся по позвонкам, ноги решаются обратной кинематикой, кисти сжимают палки.

const PITCH := {"pelvis": 0.10, "spine_01": 0.20, "spine_02": 0.28, "spine_03": 0.34, "neck_01": 0.34, "Head": 0.10}
const ANKLE := 0.097                   # щиколотка над подошвой у модели

var sk: Skeleton3D
var mat := ShaderMaterial.new()
var fist := 1.0                        # 0 — раскрытая кисть, 1 — кулак вокруг рукояти
var tuck := 0.0                        # 1 — палки прижаты назад вдоль предплечий
var grips: Array[Transform3D] = [Transform3D(), Transform3D()]   # где рукоять палки, в мировых координатах
var _id := {}
var _rest := {}                        # поза покоя, координаты скелета
var _up := {}                          # она же, но с распрямлённым корпусом
var _cur := {}                         # что уже поставлено в этом кадре
var _fing: Array = []


func _ready() -> void:
	var m: Node3D = (load("res://models/hero.glb") as PackedScene).instantiate()
	add_child(m)
	m.rotation.y = PI                    # модель смотрит на +z, игра — на -z
	sk = m.find_children("*", "Skeleton3D", true, false)[0]
	mat.shader = preload("res://shaders/hero.gdshader")
	for t: String in ["color", "normal", "orm"]:
		mat.set_shader_parameter("t_" + t, load("res://models/hero_%s.png" % t))
	mat.set_shader_parameter("weave", Props.texture("m_fabric"))
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = mat
		mi.extra_cull_margin = 1.0
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		_id[n] = i
		_rest[n] = sk.get_bone_global_rest(i)
		_up[n] = Basis(Vector3.RIGHT, -float(PITCH.get(n, 0.34))) * (_rest[n] as Transform3D).basis
	for sd: String in ["l", "r"]:
		var h: Vector3 = _o("hand_" + sd)
		var down := (_o("index_01_" + sd) - _o("pinky_01_" + sd)).cross(_o("middle_01_" + sd) - h) * (-1.0 if sd == "l" else 1.0)
		for f: String in ["index", "middle", "ring", "pinky", "thumb"]:
			for k in 3:
				var n := "%s_0%d_%s" % [f, k + 1, sd]
				var b := (_rest[n] as Transform3D).basis.orthonormalized()
				var sgn := 1.0 if b.x.cross(b.y).dot(down) > 0.0 else -1.0   # в какую сторону сгибается к ладони
				var bend := Quaternion()
				if f == "thumb" and k == 0:       # большой палец ложится поперёк рукояти, к указательному
					var t := (down.normalized() * 0.55 + (_o("middle_01_" + sd) - h).normalized() * 0.75 + (_o("pinky_01_" + sd) - _o("index_01_" + sd)).normalized() * 0.45).normalized()
					bend = (b.inverse() * Basis(Quaternion(b.y, t)) * b).get_rotation_quaternion()
				_fing.append([_id[n], sk.get_bone_rest(_id[n]).basis.get_rotation_quaternion(), sgn, f == "thumb", k, bend])


func _o(n: String) -> Vector3:
	return (_rest[n] as Transform3D).origin


## Поставить кость в базис b (координаты скелета); начало считается по цепочке
func _put(n: String, b: Basis) -> void:
	var i: int = _id[n]
	var pr := sk.get_bone_parent(i)
	var pt: Transform3D = _cur.get(sk.get_bone_name(pr), _rest[sk.get_bone_name(pr)])
	b = b.orthonormalized()
	sk.set_bone_pose_rotation(i, (pt.basis.inverse() * b).get_rotation_quaternion())
	_cur[n] = Transform3D(b, pt * sk.get_bone_pose_position(i))


static func _aim(b: Basis, d: Vector3) -> Basis:
	var y := b.y.normalized()
	d = d.normalized()
	if y.dot(d) < -0.9999:
		return Basis(b.x.normalized(), PI) * b
	return Basis(Quaternion(y, d)) * b


## Вызывается каждый кадр после того, как Skier расставил направляющие
func solve(k: Skier) -> void:
	_cur.clear()
	var inv := sk.global_transform.affine_inverse()
	var flip := Basis(Vector3.UP, PI)     # направляющие смотрят на -z, скелет — на +z
	var loc := func(n: Node3D) -> Basis: return (inv.basis * n.global_basis).orthonormalized() * flip
	var hips: Basis = loc.call(k.hips)
	var chest: Basis = loc.call(k.torso)
	var face: Basis = loc.call(k.head)
	var qh := hips.get_rotation_quaternion()
	var qc := chest.get_rotation_quaternion()
	# таз: середина тазобедренных суставов — в точке направляющей
	var pb: Basis = hips * (_up.pelvis as Basis)
	var off := (_rest.pelvis as Transform3D).affine_inverse() * ((_o("thigh_l") + _o("thigh_r")) * 0.5)
	var po := inv * k.pelvis.global_position - pb.orthonormalized() * off
	var pi: int = _id.pelvis
	var rt: Transform3D = _rest[sk.get_bone_name(sk.get_bone_parent(pi))]
	sk.set_bone_pose_position(pi, rt.affine_inverse() * po)
	_put("pelvis", pb)
	_put("spine_01", Basis(qh.slerp(qc, 0.30)) * (_up.spine_01 as Basis))
	_put("spine_02", Basis(qh.slerp(qc, 0.68)) * (_up.spine_02 as Basis))
	_put("spine_03", chest * (_up.spine_03 as Basis))
	_put("neck_01", Basis(qc.slerp(face.get_rotation_quaternion(), 0.45)) * (_up.neck_01 as Basis))
	_put("Head", face * (_up.Head as Basis))
	for i in 2:
		var l := "r" if i == 1 else "l"
		# рука: ключица поднимается вслед за плечом
		var du := inv.basis * -k.arms[i].global_basis.y
		var df := inv.basis * -k.fores[i].global_basis.y
		var cb: Basis = chest * (_up["clavicle_" + l] as Basis)
		var ub: Basis = chest * (_up["upperarm_" + l] as Basis)
		var ua := _aim(ub, du)
		var part := Quaternion().slerp((ua * ub.inverse()).orthonormalized().get_rotation_quaternion(), 0.20)
		_put("clavicle_" + l, Basis(part) * cb)
		_put("upperarm_" + l, ua)
		var fb := _aim(ua * ub.inverse() * chest * (_up["lowerarm_" + l] as Basis), df)
		# кисть: линия костяшек вдоль палки
		var pole: Basis = k.fores[i].global_basis * Basis(Vector3.RIGHT, -0.95 * tuck)
		var ax := (inv.basis * (pole * Vector3(0, 0.25, 0.968))).normalized()
		var hr: Basis = (_rest["hand_" + l] as Transform3D).basis.orthonormalized()
		var kr := (_o("pinky_01_" + l) - _o("index_01_" + l)).normalized()
		var fr := Basis(hr.y, (kr - hr.y * kr.dot(hr.y)).normalized(), Vector3.ZERO)
		fr.z = fr.x.cross(fr.y)
		var hy := (df + ax * 0.10).normalized()
		var to := Basis(hy, (ax - hy * ax.dot(hy)).normalized(), Vector3.ZERO)
		to.z = to.x.cross(to.y)
		var hb := to * fr.inverse() * hr
		var tw := _aim(hb * hr.inverse() * (_rest["lowerarm_" + l] as Transform3D).basis, df)
		_put("lowerarm_" + l, Basis(fb.orthonormalized().get_rotation_quaternion().slerp(tw.orthonormalized().get_rotation_quaternion(), 0.55)))
		_put("hand_" + l, hb)
		var ht: Transform3D = _cur["hand_" + l]
		var palm := to.z * (1.0 if ((_o("index_01_" + l) - _o("pinky_01_" + l)).cross(_o("middle_01_" + l) - _o("hand_" + l)) * (-1.0 if l == "l" else 1.0)).dot(fr.z) > 0.0 else -1.0)
		grips[i] = sk.global_transform * Transform3D(Basis(), ht.origin + hy * 0.098 + palm * 0.030)
		grips[i].basis = pole
		# нога: бедро и голень до ботинка, колено — туда же, куда у направляющей
		var bt := k.boots[i].global_transform
		var hip: Vector3 = (_cur.pelvis as Transform3D) * sk.get_bone_pose_position(_id["thigh_" + l])
		var ank := inv * (bt.origin + bt.basis.y.normalized() * (ANKLE - 0.12))
		var l1: float = sk.get_bone_rest(_id["calf_" + l]).origin.length()
		var l2: float = sk.get_bone_rest(_id["foot_" + l]).origin.length()
		var v := ank - hip
		var d := clampf(v.length(), absf(l1 - l2) + 0.05, l1 + l2 - 0.004)
		v = v.normalized()
		var kn := inv * k.shins[i].global_position - hip + hips.z * 0.04
		kn = kn - v * kn.dot(v)
		kn = kn.normalized() if kn.length() > 0.01 else hips.z
		var a := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
		var knee := hip + v * a + kn * sqrt(maxf(0.0, l1 * l1 - a * a))
		var tb: Basis = hips * (_rest["thigh_" + l] as Transform3D).basis
		var ta := _aim(tb, knee - hip)
		_put("thigh_" + l, ta)
		_put("calf_" + l, _aim(ta * tb.inverse() * hips * (_rest["calf_" + l] as Transform3D).basis, hip + v * d - knee))
		_put("foot_" + l, (loc.call(k.boots[i]) as Basis) * (_rest["foot_" + l] as Transform3D).basis)
	for f: Array in _fing:
		var amt := lerpf(0.28, [0.95, 1.35, 0.85][f[4]], fist) if not f[3] else lerpf(0.05, [0.0, 0.75, 0.7][f[4]], fist)
		sk.set_bone_pose_rotation(f[0], (f[1] as Quaternion) * Quaternion().slerp(f[5], fist) * Quaternion(Vector3.RIGHT, amt * float(f[2])))
