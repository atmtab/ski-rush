extends SceneTree
## Снимает каждую модель вблизи:
## godot --path . --script res://tools/gallery.gd -- --test=ГОРА --shots=ПАПКА [--pick=hammer,gate]

const VIEWS := {
	"hammer": [13.0, 3.5, 3.2, 0.25], "log": [9.0, 2.6, 1.0, 0.3], "trap": [3.6, 2.0, 0.2, 0.35], "spikes": [6.0, 2.2, 0.8, 0.3], "boulder": [7.0, 2.4, 0.2, 0.5],
	"snowman": [4.2, 1.7, 1.1, 0.35], "gate": [6.5, 1.9, 1.1, 0.25], "ramp": [11.0, 3.2, 0.6, 0.6], "ramp_side": [9.0, 2.6, 1.0, 2.3], "coin": [2.2, 0.5, 0.0, 0.5],
	"buff_rocket": [8.0, 2.4, 1.6, 0.2], "buff_magnet": [8.0, 2.4, 1.6, 0.2], "buff_shield": [8.0, 2.4, 1.6, 0.2], "ring": [8.0, 2.6, 1.6, 0.3],
	"tree": [9.0, 2.5, 3.4, 0.2], "rock": [5.0, 2.0, 0.4, 0.4], "boost": [8.0, 2.6, 0.2, 0.2], "pit": [10.0, 3.5, 0.0, 0.2], "arch": [17.0, 2.4, 4.0, 0.35], "pole": [3.4, 1.6, 1.1, 0.35], "net": [7.0, 1.8, 0.9, 0.6],
	"rider0": [2.7, 1.5, 0.95, 0.6], "rider0f": [2.7, 1.3, 1.0, 2.6], "rider1": [2.9, 1.5, 0.85, 0.7], "rider2": [2.9, 1.6, 0.6, 0.75],
}


func _initialize() -> void:
	var out := ""
	var pick := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			out = a.trim_prefix("--shots=")
		if a.begins_with("--pick="):
			pick = a.trim_prefix("--pick=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var m: Node3D = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	m.set_process(false)                   # иначе самопроверка закроет игру по таймеру
	m.fx.follow(m.world.tr, 60.0, m.cam)
	for i in 6:
		await process_frame
	m.hud.visible = false
	var tr: SkiTrack = m.world.tr
	for k: String in VIEWS:
		if not pick.is_empty() and k not in pick:
			continue
		var s := 62.0
		var x := tr.center(s)
		var stage := Node3D.new()
		m.add_child(stage)
		for h: Hazard in m.world.each_near(0.0, 200.0):
			h.visible = false
		var kind := "buff" if k.begins_with("buff_") else k.trim_suffix("_side")
		var node: Node3D
		m.skier.visible = kind.begins_with("rider")
		if m.skier.visible:
			m.skier.set_ride(kind.substr(5, 1).to_int())
			m.skier.reset(tr, s)
			m.skier.state = "run"
			m.skier.speed = 14.0
			for i in 40:
				m.skier.speed = 14.0
				m.skier.in_steer = 0.2
				m.skier.tick(0.016)
				await process_frame
			node = m.skier
			s = m.skier.s
			x = m.skier.x
		elif kind == "pole":
			node = Props.inst(Props.pole(tr.th.line), stage, tr.point(x, s))
		elif kind == "net":
			var g := Geo.new()
			for i in 4:
				g.net(tr.point(x - 4 + i * 2, s), tr.point(x - 2 + i * 2, s), 1.58, 1.58, Color("d4532a"))
				Props.inst(Props.net_pole(), stage, tr.point(x - 4 + i * 2, s))
			node = Props.inst(g.commit(), stage)
		else:
			var par: Dictionary = {"hammer": {"ph": 0.5}, "log": {"side": 1.0, "l": 13.0}, "spikes": {"n": 5, "ph": 0.0, "wave": 0.0}, "gate": {"half": 2.6, "c": Color("c8283a")},
				"ramp": {"len": 10.0, "h": 2.2, "half": 3.2}, "tree": {"v": int(tr.th.level) % 3, "sc": 1.0}, "rock": {"sc": 1.0}, "pit": {"w": 9.0, "l": 6.0}, "buff": {"buff": k.trim_prefix("buff_")}, "ring": {"y": tr.height(x, s) + 2.2, "c": Color("38e0ff")},
				"arch": {"text": "ФИНИШ", "board": "БЕШЕНЫЙ СПУСК", "c": Color("a8242f")}}.get(kind, {})
			var h := Hazard.new()
			stage.add_child(h)
			h.setup(tr, kind, x, s, par.duplicate())
			node = h
			if kind == "hammer":
				h.part.rotation.z = 0.5
			if kind == "log":
				h.part.rotation.z = float(h.d.full)
		var v: Array = VIEWS[k]
		var at := tr.point(x, s, v[2]) if kind != "coin" else node.position
		if m.skier.visible:
			at = m.skier.position + Vector3(0, v[2], 0)
		if kind == "ramp":
			at = tr.point(x, s + 7.0, v[2])
		var dir := Vector3(sin(v[3]), 0, cos(v[3]))
		var p := at + dir * float(v[0])
		p.y = maxf(at.y - float(v[2]) + float(v[1]), tr.height(p.x, -p.z) + 0.5)
		m.cam.fov = 55.0
		m.cam.h_offset = 0.0
		m.cam.position = p
		m.cam.look_at(at)
		m.fx.visible = false
		for i in 5:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [out, k])
		stage.queue_free()
		await process_frame
	quit()
