extends Node3D
## Состояния игры, камера, свет, лавина, счёт, автопилот для фона меню и тестов.

const RUN_LENGTH := 2400.0

var hud := Hud.new()
var snd := Sound.new()
var skier := Skier.new()
var world: SkiWorld
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var fx := Fx.new()
var ava_node := Node3D.new()
var ava_dust: GPUParticles3D

var mode := "menu"            # menu / count / run / over / result
var theme_i := 0
var seed_v := 1
var endless: bool:
	get: return game == ENDLESS
var ride := 0
var quality := 1
var records := {}
var th: Dictionary

var score := 0.0
var coins := 0
var lives := 3
var combo := 1
var combo_t := 0.0
var energy := 0.4
var run_t := 0.0
var best_air := 0.0
var tricks := 0
var gates := 0
var crashes := 0
var top_speed := 0.0
var count_t := 0.0
var over_t := 0.0
var last_safe := 0.0
var prev_s := 0.0

var ava_on := false
var ava_s := 0.0
var ava_end := 0.0
var ava_plan: Array[float] = []
var sect_i := 0

var shake := 0.0
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var slow := 1.0

# вид заезда: обычный, без финиша, против ботов, точность
enum { RUN, ENDLESS, RACE, PRECISE }
const PRECISE_LENGTH := 1300.0
var game := RUN
var bots: Array[Skier] = []
var racer_gates: Array[int] = []       # взятые личные ворота по гонщикам
var finished := 0                      # сколько ботов уже на финише
var place := 0
var air_gates := 0

# точность
var marks: Array[float] = []           # оценка каждых ворот, 0..1
var perfect := 0
var streak := 0
var best_streak := 0
var marker: Node3D                     # стрелка над следующими воротами игрока

var air_slow := 1.0                    # замедление в прыжке
var jump_slow := false
var jump_t := 0.0                      # сколько уже длится замедление, не больше 1.2 с
var give := ""                         # тест: постоянно держать бафф

# тест: godot --path . -- --test=ТЕМА --seed=N [--shots=папка] [--time=сек]
var test := false
var auto := false
var shots := ""
var test_time := 90.0
var shot_n := 0
var god := false
var crash_log := {}
var fps_min := 9999.0
var frames := 0
var meter := PackedFloat32Array()   # длительности кадров после старта, мс
var real0 := 0
var ev_done := {}
var from_s := 0.0
var keys := false
var taken := {}
var bumps := 0
var slow_t := 0.0
var full := false                      # полный экран
var hops := 0                          # отрывы на мягком снегу без прыжка
var soft_air := 0.0
var soft_t := 0.0
var cam_test := 0.0
var only := ""
var result_frames := 0


func _ready() -> void:
	_env()
	add_child(snd)
	add_child(skier)
	add_child(cam)
	add_child(hud)
	add_child(fx)
	cam.far = 900.0
	cam.near = 0.15
	cam.current = true
	skier.took_off.connect(_took_off)
	skier.landed.connect(_landed)
	skier.buffs = Buffs.new()
	skier.add_child(skier.buffs)
	skier.buffs.setup(skier)
	marker = Props.inst(Props.simple("marker", func() -> ArrayMesh:
		var g := Geo.new()
		g.use(Geo.LAMP, Color("ffc02e")).loft([[-0.55, 0.01, 0.01], [0.0, 0.34, 0.34], [0.22, 0.01, 0.01]], 8, 4)
		return g.commit()), self)
	marker.visible = false
	_avalanche_node()
	_load()
	hud.start_pressed.connect(begin)
	hud.theme_changed.connect(func(i: int) -> void:
		theme_i = i
		to_menu())
	hud.seed_changed.connect(func(v: int) -> void:
		seed_v = v
		to_menu())
	hud.ride_changed.connect(_set_ride)
	hud.game_changed.connect(func(i: int) -> void:
		game = i
		to_menu())
	hud.quality_changed.connect(func(i: int) -> void:
		set_quality(i)
		_save())
	hud.menu_pressed.connect(to_menu)
	hud.resume_pressed.connect(func() -> void: _pause(false))
	seed_v = randi_range(1, 999999)
	set_quality(quality)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		match kv[0]:
			"test":
				test = true
				theme_i = kv[1].to_int()
			"seed": seed_v = kv[1].to_int()
			"shots": shots = kv[1]
			"time": test_time = kv[1].to_float()
			"god": god = true
			"only": only = kv[1]
			"cam": cam_test = kv[1].to_float()
			"ride": ride = kv[1].to_int()
			"quality": set_quality(kv[1].to_int())
			"menu": test_time = -1.0
			"from": from_s = kv[1].to_float()
			"keys":
				keys = true
				process_mode = Node.PROCESS_MODE_PAUSABLE
				get_tree().create_timer(9.5).timeout.connect(func() -> void: _press(KEY_ESCAPE, true))
			"endless": game = ENDLESS
			"bots": game = RACE
			"precise": game = PRECISE
			"buff": give = kv[1]
	if full and not test:
		get_window().mode = Window.MODE_FULLSCREEN
	skier.set_ride(ride)
	to_menu()
	if test and test_time > 0.0 and not keys:
		auto = true
		begin()
		if from_s > 0.0:
			world.update_view(from_s, 200)
			skier.reset(world.tr, from_s)
			prev_s = from_s
			_snap_cam()
	real0 = Time.get_ticks_msec()


# ------------------------------------------------------------ окружение
func _env() -> void:
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(sun)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 75.0
	sun.shadow_blur = 1.2
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.05


func set_quality(i: int) -> void:
	quality = i
	hud.quality_o.select(i)
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.65, 0.85, 1.0][i]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][i]
	sun.shadow_enabled = i > 0
	env.glow_enabled = i > 0
	fx.set_quality(i)
	SkiWorld.lod = [30.0, 45.0, 62.0][i]
	RenderingServer.global_shader_parameter_set("refl_k", [0.0, 0.85, 1.0][i])


func _apply_theme() -> void:
	th = Themes.steep(theme_i) if game == PRECISE else Themes.LIST[theme_i]
	for k: Array in [["sky_top", th.sky_top], ["sky_hor", th.sky_hor], ["sky_ridge", th.ridge], ["sky_sun", th.sun], ["sky_cap", th.snow], ["prop_snow", th.snow],
			["sky_stars", th.stars], ["sky_aurora", th.aurora], ["sun_dir", Basis.from_euler((th.sun_rot as Vector3) * PI / 180.0).z]]:
		var val: Variant = k[1]
		if val is Color:
			var c: Color = (val as Color).srgb_to_linear()
			val = Vector4(c.r, c.g, c.b, 1.0)
		RenderingServer.global_shader_parameter_set(k[0], val)
	var at: Dictionary = th.atm
	RenderingServer.global_shader_parameter_set("sky_lut", Atmosphere.bake(th))
	RenderingServer.global_shader_parameter_set("atm_mix", at.mix)
	RenderingServer.global_shader_parameter_set("atm_g", at.g)
	RenderingServer.global_shader_parameter_set("haze", th.fog)
	sun.light_color = th.sun
	sun.light_energy = th.sun_e
	sun.rotation_degrees = th.sun_rot
	env.ambient_light_color = th.amb
	env.ambient_light_energy = th.amb_e
	skier.set_theme(th)
	fx.apply(th)


func _avalanche_node() -> void:
	add_child(ava_node)
	ava_node.visible = false
	for i in 26:
		var b := Props.inst(Props.simple("ava%d" % (i % 3), func() -> ArrayMesh:
			var g := Geo.new()
			g.use(Geo.SNOW, Color.WHITE, 1.4).stone(1.0, i * 5 + 2, 16)
			g.at(0.7, 0.3, 0.2).stone(0.5, i + 9, 10)
			return g.commit()), ava_node)
		b.set_meta("p", Vector3(randf_range(-1.0, 1.0), randf() * TAU, randf_range(1.4, 3.4)))
	ava_dust = GPUParticles3D.new()
	ava_dust.amount = 160
	ava_dust.lifetime = 1.3
	ava_dust.local_coords = false
	ava_dust.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(17, 1.5, 3)
	m.direction = Vector3(0, 0.7, -1)
	m.spread = 30
	m.initial_velocity_min = 14
	m.initial_velocity_max = 32
	m.gravity = Vector3(0, -3, 0)
	m.scale_min = 2.5
	m.scale_max = 6.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	ava_dust.process_material = m
	var q := QuadMesh.new()
	q.material = Skier.soft_mat()
	ava_dust.draw_pass_1 = q
	ava_dust.emitting = false
	ava_node.add_child(ava_dust)


# ------------------------------------------------------------ потоки игры
func _new_world() -> void:
	if world:
		world.queue_free()
	_apply_theme()
	world = SkiWorld.new()
	add_child(world)
	world.start(th, seed_v, INF if endless or mode == "menu" else _length(), SkiWorld.RACERS.size() if game == RACE and mode != "menu" else 1)


func _length() -> float:
	return PRECISE_LENGTH if game == PRECISE else RUN_LENGTH


func _key() -> String:
	return "%d%s%s" % [theme_i, ["", "e", "r", "p"][game], ["", "b", "s"][ride]]


func _set_ride(i: int) -> void:
	ride = i
	skier.set_ride(i)
	_menu_info()
	_save()


func _menu_info() -> void:
	hud.select(theme_i, ride, "Рекорд %s" % Dash.group(int(records[_key()])) if records.has(_key()) else "Рекорда пока нет")
	hud.seed_e.text = str(seed_v)
	hud.select_game(game)


func to_menu() -> void:
	get_tree().paused = false
	mode = "menu"
	slow = 1.0
	_new_world()
	skier.reset(world.tr, 30.0, 14.0)
	skier.state = "run"
	_clear_bots()
	_end_avalanche()
	_snap_cam()
	_menu_info()
	hud.show_only("menu")
	snd.play_track(th.track)


func begin() -> void:
	if mode == "menu" and hud.seed_e.text.to_int() > 0:
		seed_v = hud.seed_e.text.to_int()
	get_tree().paused = false
	mode = "count"
	_new_world()
	skier.reset(world.tr, 0.0)
	skier.state = "wait"
	skier.invul = 0.0
	_clear_bots()
	racer_gates.assign([0])
	if game == RACE:
		for i in range(1, SkiWorld.RACERS.size()):
			var b := Skier.new()
			b.jacket = SkiWorld.RACERS[i][1]
			add_child(b)
			b.racer = i
			b.set_theme(th)
			b.set_ride((ride + i) % 3)
			b.reset(world.tr, 0.0)
			b.state = "wait"
			b.x += 3.2 * (1.0 if i % 2 else -1.0)
			var l := Label3D.new()             # имя над головой
			l.text = SkiWorld.RACERS[i][0]
			l.font = Hud.face(88, 700)
			l.font_size = 64
			l.pixel_size = 0.0075
			l.outline_size = 14
			l.outline_modulate = Color(Dash.INK, 0.75)
			l.modulate = b.jacket.lightened(0.35)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position.y = 2.35
			b.add_child(l)
			bots.append(b)
			racer_gates.append(0)
	score = 0.0
	coins = 0
	lives = 5 if game == PRECISE else int(skier.rd.lives)
	combo = 1
	combo_t = 0.0
	energy = 0.4
	run_t = 0.0
	best_air = 0.0
	tricks = 0
	gates = 0
	air_gates = 0
	marks.clear()
	perfect = 0
	streak = 0
	best_streak = 0
	finished = 0
	place = 0
	air_slow = 1.0
	jump_slow = false
	crashes = 0
	top_speed = 0.0
	count_t = 3.0
	sect_i = 0
	prev_s = 0.0
	slow = 1.0
	_end_avalanche()
	ava_plan.clear()
	var r := RandomNumberGenerator.new()
	r.seed = seed_v + 77
	if game == PRECISE:
		energy = 0.0
	elif endless:
		for i in 40:
			ava_plan.append(700.0 + i * 1300.0 + r.randf_range(-150, 150))
	else:
		ava_plan.append(r.randf_range(800, 1000))
		if th.level >= 3:
			ava_plan.append(r.randf_range(1650, 1750))
	_snap_cam()
	_slope_profile()
	hud.show_only("game")
	hud.track(Sound.NAMES[th.track])
	snd.play_track(th.track)
	fx.warm_up(skier.position + Vector3(0, -25, -30))
	hud.big("3")
	snd.play("beep")


## Высоты всей трассы для приборов: общий уклон ослаблен, чтобы были видны уступы и волны
func _slope_profile() -> void:
	hud.dash.profile = PackedFloat32Array()
	hud.dash.length = 0.0 if endless else _length()
	if endless:
		return
	var tr := world.tr
	var len := _length()
	tr.ensure(len + 80.0)
	var h := PackedFloat32Array()
	var fall := (tr.height(tr.center(0.0), 0.0) - tr.height(tr.center(len), len)) * 0.88
	for i in 97:
		var s := len * i / 96.0
		h.append(tr.height(tr.center(s), s) + fall * i / 96.0)
	var lo := INF
	var hi := -INF
	for q in h:
		lo = minf(lo, q)
		hi = maxf(hi, q)
	for i in h.size():
		h[i] = (h[i] - lo) / maxf(hi - lo, 0.1)
	hud.dash.profile = h


func _exit_tree() -> void:
	# общие меши и материалы лежат в статических полях: отпускаем до выхода
	for q: Dictionary in [Props._cache, Props._tex, Hazard._dyes, Atmosphere._cache, Hud._faces]:
		q.clear()
	Props._ice = null
	Geo._mat = null
	Geo._leaf = null
	Hazard._ice_mat = null
	Fx.field = null


func _pause(on: bool) -> void:
	get_tree().paused = on
	hud.show_only("pause" if on else "game")


func _finish(won: bool) -> void:
	mode = "result"
	var bonus := 0
	if won and game != PRECISE:
		bonus = maxi(0, int((150.0 - run_t) * 40.0)) + lives * 1000
	score += bonus
	var is_rec: bool = score > float(records.get(_key(), 0))
	if is_rec and not test:
		records[_key()] = int(score)
		_save()
	hud.res_title.text = "Финиш" if won else ("Приехали" if not endless else "%s м" % Dash.group(int(skier.s)))
	var lines := [["Очки", Dash.group(int(score)) + ("   [color=#f08a3c]рекорд[/color]" if is_rec else "")], ["Время", _time(run_t)], ["Пройдено", "%d м" % int(minf(skier.s, world.tr.length))],
		["Макс. скорость", "%d км/ч" % int(top_speed * 3.6)], ["Трюки / ворота", "%d / %d" % [tricks, gates]], ["Лучший полёт", "%.1f с" % best_air], ["Монеты", str(coins)]]
	if air_gates > 0:
		lines.append(["Воздушные ворота", str(air_gates)])
	if game == RACE:
		hud.res_title.text = ("Победа!" if place == 1 else "%d-е место" % place) if won else "Не доехал"
		lines.append(["Свои ворота", str(racer_gates[0])])
	if game == PRECISE:
		var acc := accuracy()
		var rank := "S" if acc >= 92 else ("A" if acc >= 80 else ("B" if acc >= 65 else "C"))
		hud.res_title.text = "Ранг %s" % rank if won else "Сорвался"
		lines = [lines[0], ["Точность", "%d%%" % acc], ["Идеально", "%d из %d" % [perfect, marks.size()]], ["Мимо", str(marks.count(0.0))], ["Лучшая серия", str(best_streak)], ["Время", _time(run_t)]]
	elif won:
		lines.insert(1, ["Бонус финиша", "+%d" % bonus])
	var tx := "[table=2]"
	for l: Array in lines:
		tx += "[cell padding=0,5,48,5][color=#a9adb0]%s[/color][/cell][cell padding=0,5,0,5]%s[/cell]" % l
	hud.res_body.text = tx + "[/table]"
	hud.show_only("result")


func _time(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


func _save() -> void:
	if test:
		return
	var c := ConfigFile.new()
	c.set_value("game", "records", records)
	c.set_value("game", "quality", quality)
	c.set_value("game", "ride", ride)
	c.set_value("game", "full", full)
	c.save("user://save.cfg")


func _load() -> void:
	var c := ConfigFile.new()
	var weak := RenderingServer.get_video_adapter_type() in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU]
	quality = 0 if weak else 1         # первый запуск; дальше решает игрок
	full = OS.has_feature("template")
	if c.load("user://save.cfg") == OK:
		records = c.get_value("game", "records", {})
		quality = clampi(c.get_value("game", "quality", quality), 0, 2)
		full = c.get_value("game", "full", full)
		ride = clampi(c.get_value("game", "ride", 0), 0, 2)


## Оверлей Steam, Alt+Tab: заезд встаёт на паузу
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode in ["run", "count"] and not test and not get_tree().paused:
		_pause(true)


func _unhandled_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	var jb := ev as InputEventJoypadButton
	var code := KEY_NONE
	if k and k.pressed and not k.echo:
		code = k.physical_keycode
	elif jb and jb.pressed:
		code = {JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_START: KEY_ESCAPE, JOY_BUTTON_Y: KEY_R, JOY_BUTTON_X: KEY_TAB, JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT}.get(jb.button_index, KEY_NONE)
		if mode != "run" and code == KEY_SPACE:
			code = KEY_ENTER
		elif jb.button_index == JOY_BUTTON_B and mode == "result":
			code = KEY_ESCAPE
		elif mode == "menu" and jb.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			game = posmod(game + (1 if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), Hud.GAMES.size())
			to_menu()
	match code:
		KEY_M:
			snd.toggle_music()
		KEY_N:
			snd.play_track((snd.current + 1) % 3)
			hud.track(Sound.NAMES[snd.current])
		KEY_F11:
			var w := get_window()
			full = w.mode != Window.MODE_FULLSCREEN
			w.mode = Window.MODE_FULLSCREEN if full else Window.MODE_WINDOWED
			_save()
		KEY_ENTER, KEY_KP_ENTER:
			if mode in ["menu", "result"]:
				begin()
		KEY_ESCAPE:
			if mode == "result":
				to_menu()
			elif mode in ["run", "count"]:
				_pause(true)
		KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
			if mode == "menu":
				theme_i = posmod(theme_i + (1 if code in [KEY_RIGHT, KEY_D] else -1), Themes.LIST.size())
				to_menu()
		KEY_1, KEY_2, KEY_3:
			if mode == "menu":
				_set_ride(code - KEY_1)
		KEY_TAB:
			if mode == "menu":
				_set_ride((ride + 1) % 3)
		KEY_R:
			if mode == "menu":
				seed_v = randi_range(1, 999999)
				to_menu()
			elif mode in ["run", "result"]:
				begin()
		KEY_SPACE:
			if mode == "run":
				skier.in_jump = true


func _key_down(list: Array) -> bool:
	for q: Key in list:
		if Input.is_physical_key_pressed(q):
			return true
	return false


func _read_input() -> void:
	var ax := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var ay := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	ax = 0.0 if absf(ax) < 0.2 else ax
	var l := _key_down([KEY_A, KEY_LEFT])
	var r := _key_down([KEY_D, KEY_RIGHT])
	var u := _key_down([KEY_W, KEY_UP]) or ay < -0.5
	var dn := _key_down([KEY_S, KEY_DOWN]) or ay > 0.5
	var sh := _key_down([KEY_SHIFT]) or Input.is_joy_button_pressed(0, JOY_BUTTON_X)
	skier.in_steer = clampf(float(r) - float(l) + ax, -1, 1)
	skier.in_tuck = u
	skier.in_brake = dn
	skier.in_flip = float(u) - float(dn)
	skier.in_grab = sh
	var dl := _key_down([KEY_Q]) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)
	var dr := _key_down([KEY_E]) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER)
	skier.in_drift = float(dr) - float(dl)
	skier.turbo = sh and energy > 0.0 and skier.grounded and mode == "run"


# ------------------------------------------------------------ главный цикл
func _process(real_dt: float) -> void:
	var dt := minf(real_dt, 1.0 / 25.0) * slow
	slow = move_toward(slow, 1.0, real_dt * 1.4)
	_jump_time(real_dt)
	dt *= air_slow
	match mode:
		"menu":
			_autopilot(dt)
			skier.invul = 0.0
			if skier.state == "crash":
				skier.state = "run"
		"count":
			var a := ceili(count_t)
			count_t -= dt
			if ceili(count_t) < a:
				if count_t > 0.0:
					hud.big(str(ceili(count_t)))
					snd.play("beep")
				else:
					hud.big("ПОШЁЛ!", Dash.ACCENT)
					snd.play("go")
					mode = "run"
					skier.state = "run"
					skier.speed = 7.0
					for b in bots:
						b.state = "run"
						b.speed = 7.0
		"run":
			if auto:
				_autopilot(dt)
			else:
				_read_input()
			_run(dt)
		"over", "result":
			skier.in_steer = 0.0
			skier.in_tuck = false
			skier.in_flip = 0.0
			skier.in_drift = 0.0
			skier.turbo = false
			if mode == "over":
				over_t -= dt
				if over_t <= 0.0:
					_finish(skier.state == "finish")
	var before := skier.s
	world.advance(dt)
	skier.tick(dt)
	world.update_view(skier.s)
	if mode in ["run", "menu"]:
		world.tick(dt, self)
		if mode == "run" and skier.state == "run":
			_solids(before)
			_nets(dt)
	if mode != "menu" and not bots.is_empty():
		_bots(dt)
	_mark_next(dt)
	_avalanche(dt)
	_camera(dt)
	_audio(real_dt)
	_update_hud()
	if test:
		_test_tick(real_dt)


func _run(dt: float) -> void:
	if skier.state == "crash":
		over_t -= dt
		if over_t <= 0.0:
			if lives <= 0:
				mode = "over"
				over_t = 0.3
			else:
				var at := skier.s + 4.0
				skier.reset(world.tr, at, 11.0)
				skier.state = "run"
				skier.invul = 2.5
				if ava_on:
					ava_s = minf(ava_s, skier.s - 65.0)
		return
	run_t += dt
	if skier.magnet_t > 0.0:
		_magnet_pull(dt)
	top_speed = maxf(top_speed, skier.speed)
	if game != PRECISE:
		score += maxf(0.0, skier.s - prev_s)
	prev_s = maxf(prev_s, skier.s)
	if skier.turbo:
		energy = maxf(0.0, energy - dt * 0.4)
	elif game != PRECISE:
		energy = minf(1.0, energy + dt * 0.02)
	if combo > 1:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 1
	var sec := world.tr.sections
	while sect_i < sec.size() and skier.s > float(sec[sect_i][0]):
		if skier.s < float(sec[sect_i][0]) + 30.0:
			hud.pop(world.tr.title(sec[sect_i][1]), Dash.PAPER, 30)
		sect_i += 1
	if skier.off_track >= 1.0 and absf(skier.x - world.tr.center(skier.s)) - world.tr.half_width(skier.s) > 21.0:
		on_hit("Вылет с трассы!", "out")
	if skier.s >= world.tr.length:
		skier.state = "finish"
		place = finished + 1
		mode = "over"
		over_t = 3.2
		hud.big("ФИНИШ!" if game != RACE else "%d-Е МЕСТО" % place, Dash.ACCENT)
		for i in 2:
			fx.burst("confetti", skier.position + Vector3(i * 4.0 - 2.0, 2.0, 0), _vel() * 0.6 + Vector3(0, 4, 0))
		snd.play("finish")
		_end_avalanche()


func _solids(before: float) -> void:
	for q in world.solids_near(before - 1.5, skier.s + 1.5):
		var dx := absf(skier.x - q.x)
		if absf(skier.s - q.y) < q.z + 0.2 and dx < q.z and skier.height_above() < q.w:
			on_hit("Прямо в дерево!", "solid")
			return
	for h in world.each_near(before, skier.s + 0.01):
		if h.kind in ["tree", "rock"] and h.s > before and h.s <= skier.s:
			var dx := absf(skier.x - h.x)
			if dx < 2.0 and dx > float(h.d.r) and skier.speed > 18.0 and skier.grounded:
				_add_score(50, "Впритирку!", Dash.COLD)


## Сетка ловит у края: гасит скорость и разворачивает обратно на трассу
func _nets(dt: float) -> void:
	var d := skier.x - world.tr.center(skier.s)
	var sd := signf(d)
	var over := absf(d) - world.tr.half_width(skier.s) - SkiWorld.NET + 0.45
	if over < 0.0 or over > 1.6 or skier.height_above() > 1.6 or not world.net_at(skier.s, sd):
		return
	skier.x -= sd * over
	var rel := wrapf(skier.yaw - atan(world.tr.heading(skier.s)), -PI, PI)
	if rel * sd > 0.06:
		skier.speed = maxf(6.0, skier.speed * (1.0 - 0.45 * minf(1.0, rel * sd * 2.0)))
		skier.yaw -= rel * 1.25
		shake = maxf(shake, 0.35)
		sfx("land", -6.0, 1.5)
		fx.burst("snow", skier.position + Vector3(sd * 0.5, 0.4, 0), _vel() * 0.5)
	else:
		skier.speed = maxf(6.0, skier.speed - 9.0 * dt)


## Монеты слетаются к лыжнику, пока действует магнит
func _magnet_pull(dt: float) -> void:
	var to := skier.position + Vector3(0, 0.9, 0)
	for h in world.each_near(skier.s - 4.0, skier.s + 22.0):
		if h.kind == "coin" and h.position.distance_to(to) < 20.0:
			h.position = h.position.move_toward(to, dt * (skier.speed * 0.4 + 16.0))
			h.x = h.position.x
			h.s = -h.position.z


## Стрелка над ближайшими воротами, которые должен взять игрок
func _mark_next(dt: float) -> void:
	marker.visible = false
	if mode not in ["run", "count"] or game not in [RACE, PRECISE]:
		return
	var best: Hazard = null
	for h in world.each_near(skier.s, skier.s + 130.0):
		if h.kind == "gate" and h.s > skier.s and int(h.d.get("owner", 0)) == 0 and (best == null or h.s < best.s):
			best = h
	if best:
		marker.visible = true
		marker.position = world.tr.point(best.x, best.s, 3.5 + 0.25 * sin(Time.get_ticks_msec() * 0.006))
		marker.rotation.y += dt * 2.5


## Настоящий прыжок идёт в замедлении; к приземлению время возвращается
func _jump_time(real_dt: float) -> void:
	var up := skier.height_above() if mode == "run" and world else 0.0
	if mode != "run" or skier.grounded or skier.state != "run" or (skier.vy < 0.0 and up < 1.7) or jump_t > 1.2:
		jump_slow = false
	elif up > 2.0:
		jump_slow = true
	jump_t = 0.0 if skier.grounded else jump_t + (real_dt if jump_slow else 0.0)
	air_slow = move_toward(air_slow, 0.42 if jump_slow else 1.0, real_dt * (3.5 if jump_slow else 4.5))
	if jump_slow:
		slow_t += real_dt
	for p: GPUParticles3D in [skier.spray, skier.puff, fx.weather, fx.drift]:
		p.speed_scale = air_slow
	snd.music.pitch_scale = lerpf(0.86, 1.0, (air_slow - 0.42) / 0.58)


# ------------------------------------------------------------ точность
func accuracy() -> int:
	var sum := 0.0
	for q in marks:
		sum += q
	return int(roundf(100.0 * sum / marks.size())) if not marks.is_empty() else 100


## Чем ближе к центру ворот, тем выше оценка; скорость не важна
func on_precise(h: Hazard) -> void:
	if mode != "run":
		return
	var e := absf(skier.x - h.x) / float(h.d.half)
	if skier.state != "run" or skier.s - h.s > 4.0:      # проспал ворота лёжа: оценка ноль, но жизнь уже снята
		marks.append(0.0)
		streak = 0
		return
	if e > 1.12:
		marks.append(0.0)
		streak = 0
		combo = 1
		lives -= 1
		shake = maxf(shake, 0.45)
		snd.play("snap", -2.0, 0.7)
		hud.pop("МИМО", Dash.ALERT, 44)
		if lives <= 0:
			mode = "over"
			over_t = 0.8
		return
	var q := 1.0 if e < 0.25 else lerpf(0.9, 0.35, clampf((e - 0.25) / 0.85, 0.0, 1.0))
	marks.append(q)
	if e < 0.25:
		perfect += 1
		streak += 1
		best_streak = maxi(best_streak, streak)
		combo = mini(1 + streak / 2, 8)
		fx.burst("coin", world.tr.point(h.x, h.s, 1.0), _vel() * 0.5)
	else:
		streak = 0
		combo = 1
	combo_t = 6.0
	var pts := int(q * 100.0) * combo
	score += pts
	snd.play("gate", -4.0, 0.85 + q * 0.4)
	var side := "левее" if skier.x > h.x else "правее"      # куда надо было
	hud.pop("ИДЕАЛЬНО  +%d" % pts if e < 0.25 else ("Точно  +%d" % pts if e < 0.6 else "Зацепил, надо %s  +%d" % [side, pts]), Color("7dffa8") if e < 0.25 else (Dash.PAPER if e < 0.6 else Dash.ACCENT))


# ------------------------------------------------------------ против ботов
func _clear_bots() -> void:
	for b in bots:
		b.queue_free()
	bots.clear()
	racer_gates.clear()


func _bots(dt: float) -> void:
	for b in bots:
		var from := b.s
		if b.state == "run":
			b.think += dt                  # решает около 20 раз в секунду, а едет каждый кадр
			if b.think > 0.045:
				_autopilot_for(b, b.think)
				b.think = 0.0
			# держатся рядом: отставший прибавляет, убежавший ждёт
			b.speed = clampf(b.speed + clampf((skier.s - b.s) * 0.12, -7.0, 8.0) * dt, 4.0, 50.0)
		b.tick(dt)
		if b.state == "crash" and b._crash_t > 1.7:
			var off := clampf(b.x - world.tr.center(b.s), -8.0, 8.0)
			b.reset(world.tr, b.s + 3.0, 11.0)
			b.x += off
			b.state = "run"
			b.invul = 1.5
		if skier.s - b.s > 75.0:           # дальше позади трасса уже убрана
			b.s = skier.s - 75.0
		if b.state == "run":
			_bot_pass(b, from)
		if b.state == "run" and b.s >= world.tr.length:
			b.state = "finish"
			finished += 1
			if mode == "run":
				hud.pop("%s на финише" % SkiWorld.RACERS[b.racer][0], b.jacket.lightened(0.3))
	_bump()


## Что бот задел за этот кадр: свои ворота и препятствия
func _bot_pass(b: Skier, from: float) -> void:
	for h in world.each_near(from, b.s + 0.01):
		if h.kind == "gate" and int(h.d.get("owner", 0)) == b.racer and h.s > from and h.s <= b.s:
			if absf(b.x - h.x) < float(h.d.half) + 0.3:
				racer_gates[b.racer] += 1
				b.speed += 1.5
		elif h.kind in ["tree", "rock"] and b.invul <= 0.0 and absf(b.s - h.s) < float(h.d.r) and absf(b.x - h.x) < float(h.d.r) and b.height_above() < float(h.d.h):
			b.crash()
			return


## Столкновения гонщиков: расталкивает вбок, задний теряет скорость, под ракетой соперник падает
func _bump() -> void:
	var all: Array[Skier] = [skier]
	all.append_array(bots)
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a := all[i]
			var b := all[j]
			if a.state != "run" or b.state != "run" or a.bump_cd > 0.0 or b.bump_cd > 0.0:
				continue
			if absf(a.s - b.s) > 1.5 or absf(a.x - b.x) > 1.0 or absf(a.y - b.y) > 1.5:
				continue
			var dir := 1.0 if a.x >= b.x else -1.0
			var hit := 4.0 + minf(4.0, absf(a.speed - b.speed) * 0.4)
			a.shove = dir * hit
			b.shove = -dir * hit
			var back := a if a.s < b.s else b
			back.speed *= 0.86
			a.bump_cd = 0.45
			b.bump_cd = 0.45
			if a == skier:
				bumps += 1
				shake = maxf(shake, 0.4)
				sfx("land", 0.0, 0.8)
				fx.burst("snow", (a.position + b.position) * 0.5 + Vector3(0, 0.6, 0), _vel() * 0.8)
				if a.rocket_t > 0.0:
					b.crash()
					_add_score(200, "Снёс соперника!", Buffs.INFO.rocket.color)


func _buff_list() -> Array:
	var out := []
	for q: Array in [["rocket", skier.rocket_t], ["magnet", skier.magnet_t], ["shield", 1.0 if skier.shield else 0.0]]:
		if q[1] > 0.0 and skier.state == "run":
			var tm: float = Buffs.INFO[q[0]].time
			out.append([q[0], q[1] / tm if tm > 0.0 else 1.0, "%.0f с" % ceilf(q[1]) if tm > 0.0 else "1 удар"])
	return out


## Таблица гонки: [имя, цвет, отрыв от игрока в метрах, ворота], лидер первым
func _standing() -> Array:
	if bots.is_empty():
		return []
	var out := [[SkiWorld.RACERS[0][0], SkiWorld.RACERS[0][1], 0, racer_gates[0]]]
	for b in bots:
		out.append([SkiWorld.RACERS[b.racer][0], b.jacket, int(b.s - skier.s), racer_gates[b.racer]])
	out.sort_custom(func(p: Array, q: Array) -> bool: return p[2] > q[2])
	return out


func _add_score(v: int, text := "", col := Color.WHITE, mult := true) -> void:
	if game == PRECISE:                # здесь очки дают только ворота
		return
	var total := v * (combo if mult else 1)
	score += total
	if text != "":
		hud.pop("%s  +%d" % [text, total], col)
	if mult:
		combo = mini(combo + 1, 8)
		combo_t = 6.0


# ------------------------------------------------------------ события (зовут ловушки)
func sfx(n: String, db := 0.0, pitch := 1.0) -> void:
	if mode != "menu":
		snd.play(n, db, pitch)


func on_coin() -> void:
	if mode != "run":
		return
	coins += 1
	fx.burst("coin", skier.position + Vector3(0, 1.1, 0), _vel() * 0.9)
	score += 25 * combo
	energy = minf(1.0, energy + 0.025)
	snd.play("coin", -9.0, 1.0 + (coins % 8) * 0.04)


func on_boost() -> void:
	skier.boost_t = 1.3
	fx.burst("boost", skier.position + Vector3(0, 0.5, 0), _vel() * 0.8)
	if mode == "run":
		snd.play("boost", -2.0)
		hud.pop("УСКОРЕНИЕ", Dash.COLD)
		shake = maxf(shake, 0.25)


func on_buff(kind: String) -> void:
	var b: Dictionary = Buffs.INFO[kind]
	match kind:
		"rocket": skier.rocket_t = b.time
		"magnet": skier.magnet_t = b.time
		"shield": skier.shield = true
	fx.burst(kind, skier.position + Vector3(0, 0.9, 0), _vel() * 0.95)
	if mode != "run":
		return
	taken[kind] = int(taken.get(kind, 0)) + 1
	snd.play("boost", -1.0, {"rocket": 0.7, "magnet": 1.15, "shield": 1.4}[kind])
	shake = maxf(shake, 0.4 if kind == "rocket" else 0.15)
	hud.pop("%s: %s" % [b.name, b.hint], (b.color as Color).lightened(0.25), 36)


func on_ring(p: Vector3) -> void:
	if mode != "run":
		return
	air_gates += 1
	skier.boost_t = maxf(skier.boost_t, 0.5)
	fx.burst("ring", p, _vel() * 0.7)
	snd.play("gate", -2.0, 1.2)
	shake = maxf(shake, 0.15)
	_add_score(150, "Воздушные ворота", Color("38e0ff"))


func on_gate(ok: bool, own := false) -> void:
	if mode != "run":
		return
	if own and ok:
		racer_gates[0] += 1
	elif own:
		hud.pop("Мимо своих ворот", Dash.ALERT, 26)
	if ok:
		gates += 1
		energy = minf(1.0, energy + 0.08)
		skier.speed += 1.5
		snd.play("gate", -4.0, 1.0 + combo * 0.05)
		_add_score(100, "Ворота", Color("a9dfae"))


func on_smash(_p: Vector3) -> void:
	if mode != "run":
		return
	fx.burst("snow", _p + Vector3(0, 1.0, 0), _vel() * 0.7)
	skier.speed *= 0.93
	shake = maxf(shake, 0.3)
	snd.play("land", 2.0, 1.3)
	skier.puff.restart()
	_add_score(75, "Снеговик!", Dash.PAPER)


func on_quake(p: Vector3) -> void:
	var dd := p.distance_to(skier.position)
	shake = maxf(shake, clampf(1.0 - dd / 60.0, 0.0, 0.6))
	sfx("land", clampf(-dd * 0.3, -20.0, 2.0), 0.6)


func on_hit(text: String, kind: String) -> void:
	if mode != "run" or skier.state != "run" or (skier.invul > 0.0 and kind != "out"):
		return
	if skier.rocket_t > 0.0 and kind != "out":
		return
	crash_log[text] = int(crash_log.get(text, 0)) + 1
	if skier.shield and kind != "out":
		skier.shield = false
		skier.invul = 1.2
		skier.buffs.shatter()
		shake = maxf(shake, 0.5)
		fx.burst("shield", skier.position + Vector3(0, 0.9, 0), _vel() * 0.9)
		snd.play("snap", 0.0, 1.4)
		hud.pop("ЩИТ РАЗБИТ — УДАР ОТРАЖЁН", Buffs.INFO.shield.color)
		return
	if god and kind != "out":
		skier.invul = 1.5
		return
	crashes += 1
	lives -= 1
	combo = 1
	combo_t = 0.0
	over_t = 1.7
	skier.crash()
	fx.burst("snow", skier.position + Vector3(0, 0.6, 0), _vel() * 0.5)
	shake = 1.0
	slow = 0.35
	snd.play("crash", 2.0)
	hud.pop(text, Dash.ALERT, 40)


func _vel() -> Vector3:
	return Vector3(sin(skier.yaw), 0, -cos(skier.yaw)) * skier.speed + Vector3(0, skier.vy, 0)


func _took_off() -> void:
	if test and world.tr.powder(skier.s) > 0.3:
		hops += 1
	if mode == "run":
		snd.play("jump", -8.0, randf_range(0.9, 1.1))


func _landed(r: Dictionary) -> void:
	if mode != "run":
		return
	if r.air > 0.2:
		snd.play("land", -8.0 + 10.0 * float(r.impact), randf_range(0.9, 1.1))
		shake = maxf(shake, float(r.impact) * 0.5)
	if not r.ok:
		on_hit("Недокрутил!", "blow")
		return
	best_air = maxf(best_air, r.air)
	var pts := 0
	var names: Array[String] = []
	if r.flips > 0:
		pts += 300 * r.flips * r.flips
		names.append(("Двойное " if r.flips == 2 else ("Тройное " if r.flips > 2 else "")) + ("сальто" if r.flip_dir > 0 else "сальто назад"))
	if r.spins >= 180:
		pts += int(r.spins) * (1 if r.spins < 540 else 2)
		names.append("вращение %d°" % r.spins)
	if r.grab > 0.25:
		pts += int(r.grab * 250)
		names.append("грэб")
	if names.is_empty():
		if r.air > 0.9:
			_add_score(int(r.air * 100), "Полёт %.1f с" % r.air, Dash.PAPER)
		return
	tricks += 1
	fx.burst("confetti", skier.position + Vector3(0, 1.0, 0), _vel() * 0.95)
	pts = int(pts * (1.0 + 0.5 * (names.size() - 1)) * (1.25 if r.clean else 1.0) * float(skier.rd.trick))
	energy = minf(1.0, energy + 0.12 + pts / 5000.0)
	snd.play("trick", -4.0)
	var nm := " + ".join(names)
	_add_score(pts, nm.left(1).to_upper() + nm.substr(1) + (" ЧИСТО" if r.clean else ""), Dash.ACCENT)


# ------------------------------------------------------------ лавина
func _end_avalanche() -> void:
	ava_on = false
	ava_node.visible = false
	ava_dust.emitting = false


func _avalanche(dt: float) -> void:
	if mode != "run":
		return
	if not ava_on:
		if not ava_plan.is_empty() and skier.s > ava_plan[0]:
			ava_plan.pop_front()
			ava_on = true
			ava_s = skier.s - 75.0
			ava_end = skier.s + 520.0
			ava_node.visible = true
			ava_dust.emitting = true
			hud.pop("ОБВАЛ! ЖМИ!" if th.prop in ["dead", "cactus"] else "ЛАВИНА! ЖМИ!", Dash.ALERT, 44)
			shake = 0.8
		return
	var gap := skier.s - ava_s
	var v: float = 25.0 + 1.5 * float(th.level)
	if gap > 60.0:
		v = maxf(v, skier.speed + 1.0)
	elif gap < 14.0:
		v *= 0.9              # даём шанс вырваться
	if skier.state == "crash":
		v = 8.0
	ava_s += v * dt
	var tr := world.tr
	ava_node.position = tr.point(tr.center(ava_s), ava_s)
	ava_node.rotation.y = -atan(tr.heading(ava_s))
	var tint: Color = th.snow
	(ava_dust.process_material as ParticleProcessMaterial).color = tint.lightened(0.25)
	for b in ava_node.get_children():
		if b is MeshInstance3D:
			var p: Vector3 = b.get_meta("p")
			var ph: float = p.y + Time.get_ticks_msec() * 0.006
			b.position = Vector3(p.x * 17.0, p.z * 0.4 + absf(sin(ph)) * 2.6, 2.0 + cos(ph) * 2.0)
			b.scale = Vector3.ONE * p.z
			b.rotation = Vector3(-ph * 2.0, p.x, 0)
	shake = maxf(shake, clampf(1.0 - gap / 60.0, 0.0, 1.0) * 0.4)
	if gap < 2.0 and skier.state == "run" and skier.invul <= 0.0 and skier.rocket_t <= 0.0:
		on_hit("Накрыло!", "avalanche")
		_end_avalanche()
	elif skier.s > ava_end or skier.s > tr.length - 40.0:
		_end_avalanche()
		_add_score(500, "Ушёл от лавины!", Color("a9dfae"))


# ------------------------------------------------------------ камера, звук, HUD
func _cam_target() -> Array[Vector3]:
	var tr := world.tr
	var ya := lerp_angle(atan(tr.heading(skier.s + 6.0)), skier.yaw, 0.35)
	if mode == "menu":
		ya += sin(Time.get_ticks_msec() * 0.00022) * 0.9
	if mode in ["over", "result"] and skier.state == "finish":
		ya += PI * 0.8 * clampf(1.0 - over_t / 3.2, 0.0, 1.0)
	var f := Vector3(sin(ya), 0, -cos(ya))
	var fast := clampf(skier.speed / 45.0, 0.0, 1.0)
	var pull := 0.0
	if ava_on:
		pull = clampf(1.0 - (skier.s - ava_s) / 45.0, 0.0, 1.0)
	if cam_test != 0.0:   # крупный план для проверки поз
		f = f.rotated(Vector3.UP, cam_test)
		return [skier.position - f * 3.0 + Vector3(0, 1.5, 0), skier.position + Vector3(0, 0.8, 0)]
	var p := skier.position - f * (6.2 + fast * 1.6) + Vector3(0, 2.7 + fast * 0.5 + pull * 0.8, 0)
	if game == PRECISE:                # склон круче: камера выше и смотрит вниз, на ворота
		p.y += 4.6
	p.y = maxf(p.y, tr.ground(p.x, -p.z) + 1.5)
	return [p, skier.position + f * 7.0 + Vector3(0, (-5.2 if game == PRECISE else 0.6) + minf(0.0, tr.ground(skier.x, skier.s) - skier.y) * 0.25, 0)]


func _snap_cam() -> void:
	var t := _cam_target()
	cam_pos = t[0]
	cam_look = t[1]


func _camera(dt: float) -> void:
	var t := _cam_target()
	if cam_pos.distance_to(t[0]) > 40.0:
		_snap_cam()
	# переносим камеру вместе с лыжником, сглаживаем только отклонение
	var fwd := Vector3(sin(skier.yaw), 0, -cos(skier.yaw)) * skier.speed * dt if skier.state != "wait" else Vector3.ZERO
	cam_pos += fwd
	cam_look += fwd
	cam_pos = cam_pos.lerp(t[0], 1.0 - exp(-dt * 7.0))
	cam_look = cam_look.lerp(t[1], 1.0 - exp(-dt * 10.0))
	shake = move_toward(shake, 0.0, dt * 1.3)
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (shake * shake * 0.35 + clampf(skier.speed - 32.0, 0, 20) * 0.0012)
	cam.position = cam_pos + j
	if cam.position.distance_to(cam_look) > 0.1:
		cam.look_at(cam_look + j * 0.5)
	cam.rotate_object_local(Vector3.BACK, -skier.carve * 0.05 * clampf(skier.speed / 25.0, 0, 1))
	var tf := 66.0 + clampf(skier.speed / 45.0, 0, 1) * 22.0 + (8.0 if skier.turbo or skier.boost_t > 0.0 else 0.0) + (14.0 if skier.rocket_t > 0.0 else 0.0) - (1.0 - air_slow) * 14.0
	cam.fov = lerpf(cam.fov, tf, 1.0 - exp(-dt * 4.0))
	cam.h_offset = lerpf(cam.h_offset, -2.5 if mode == "menu" else (-1.8 if mode == "result" else 0.0), 1.0 - exp(-dt * 5.0))
	RenderingServer.global_shader_parameter_set("haze_y", skier.position.y)
	fx.follow(world.tr, skier.s, cam)


func _audio(dt: float) -> void:
	var on := 1.0 if mode in ["run", "over", "count"] else 0.25
	var v := clampf(skier.speed / 42.0, 0.0, 1.0)
	snd.level("wind", v * v * 0.55 * on * (1.3 if not skier.grounded else 1.0), dt, 0.75 + v * 0.7)
	var c := (0.05 + absf(skier.carve) * 0.3 + (0.35 if skier.in_brake else 0.0) + skier.off_track * 0.25) * v if skier.grounded and skier.state != "crash" else 0.0
	snd.level("carve", c * on, dt, 0.8 + v * 0.4)
	snd.level("rumble", clampf(1.2 - (skier.s - ava_s) / 80.0, 0.15, 1.0) if ava_on else 0.0, dt)
	snd.muffle(skier.state == "crash" and mode == "run", dt)


func _update_hud() -> void:
	if mode == "menu" or mode == "result":
		hud.effect(0.0, 0.0, Color.WHITE)
		return
	var da := hud.dash
	da.score = int(score)
	da.coins = coins
	da.combo = combo
	da.combo_left = combo_t / 6.0
	da.lives = maxi(0, lives)
	da.lives_max = 5 if game == PRECISE else int(skier.rd.lives)
	da.accuracy = accuracy() if game == PRECISE else -1
	da.buffs = _buff_list()
	da.racers = _standing()
	da.speed = skier.speed * 3.6
	da.energy = energy
	da.turbo = skier.turbo
	da.time = _time(run_t)
	da.dist = maxf(0.0, skier.s)
	da.chase = maxf(0.0, skier.s - ava_s) if ava_on else -1.0
	da.chase_name = "ОБВАЛ" if th.prop in ["dead", "cactus"] else "ЛАВИНА"
	var fr := clampf(1.0 - (skier.s - ava_s - 4.0) / 30.0, 0.0, 1.0) if ava_on else 0.0
	hud.effect(clampf((skier.speed - 24.0) / 16.0, 0.0, 1.0) + (0.5 if skier.turbo or skier.boost_t > 0.0 or skier.rocket_t > 0.0 else 0.0), fr, (th.snow as Color).lightened(0.3))


# ------------------------------------------------------------ автопилот
func _autopilot(dt: float) -> void:
	_autopilot_for(skier, dt)


## Режим «Точность»: держит умеренную скорость и целится в центр следующих ворот
func _autopilot_precise(k: Skier) -> void:
	var tr := world.tr
	var gx := tr.center(k.s + 20.0)
	var gs := k.s + 20.0
	for h in world.each_near(k.s, k.s + 60.0):
		if h.kind == "gate" and h.s > k.s + 1.0:
			gx = h.x
			gs = h.s
			break
	var want := atan2(gx - k.x, gs - k.s) - atan(tr.heading(k.s))
	k.in_steer = clampf(want / float(k.rd.angle), -1.0, 1.0)
	k.in_brake = k.speed > 15.0
	k.in_tuck = false
	k.in_flip = 0.0
	k.in_drift = 0.0
	k.in_grab = false


func _autopilot_for(k: Skier, dt: float) -> void:
	var tr := world.tr
	if game == PRECISE:
		_autopilot_precise(k)
		return
	var look := maxf(26.0, k.speed * 1.5)
	var near := world.each_near(k.s, k.s + look)
	var solid := world.solids_near(k.s, k.s + look)
	var hw := tr.half_width(k.s) - 1.5
	var cur := k.x - tr.center(k.s)
	var best := cur
	var best_c := 1e9
	var o := -hw
	while o <= hw:
		var c := absf(o - cur) * 0.12 + absf(o) * 0.05
		for h in near:
			var hx := h.x - tr.center(h.s)
			var ds := h.s - k.s
			if ds < -1.0 and h.kind != "pit":
				continue
			var tm := maxf(0.0, ds / maxf(k.speed, 8.0))
			var w := 40.0 / (1.0 + tm)
			var dx := absf(o - hx)
			match h.kind:
				"tree", "rock", "trap":
					c += w if dx < 2.3 else 0.0
				"boulder":
					c += w if dx < 4.5 else 0.0
				"hammer":
					var bx := sin(h.t + tm * 2.0) * 5.2
					c += w if absf(o - hx - bx) < 3.0 or absf(dx - 6.2) < 1.6 else 0.0
				"spikes":
					for i in h.parts.size():
						var cy := fposmod((h.t + tm) * 0.55 + i * float(h.d.wave), 1.0)
						if cy > 0.36 and cy < 0.98 and absf(o + tr.center(h.s) - h.parts[i].position.x) < 2.0:
							c += w
							break
				"pit":
					c += w if dx < float(h.d.w) * 0.5 + 0.5 else 0.0
				"ramp":
					c -= 6.0 if dx < float(h.d.half) - 0.8 else 0.0
					c += 12.0 if absf(dx - float(h.d.half)) < 0.8 else 0.0
				"coin", "boost", "buff":
					c -= 1.2 if dx < 1.2 and k.racer == 0 else 0.0
				"gate":
					c -= 7.0 if dx < 1.6 and int(h.d.get("owner", 0)) == k.racer else 0.0
		for q: Vector4 in solid:
			if absf(o + tr.center(q.y) - q.x) < q.z + 1.0:
				c += 25.0
		if c < best_c:
			best_c = c
			best = o
		o += 0.75
	k.in_steer = clampf((best - cur) * 0.6, -1.0, 1.0) if k.grounded else 0.0
	k.in_tuck = mode == "run" and k.speed < 30.0
	k.in_brake = false
	k.in_flip = 0.0
	k.in_drift = 0.0
	k.in_grab = false
	# трюк на большом прыжке
	if not k.grounded and k.air_time > 0.1 and k.air_time < 1.0:
		var h := k.y - tr.ground(k.x, k.s)
		if k.flip > 0.0 and k.flip < TAU - 0.35 or (h > 1.7 and k.flip == 0.0 and tr.ramps.size() > 0 and k.air_time < 0.4 and k.speed > 21.0):
			k.in_flip = 1.0
	# перепрыгиваем бревно и провал
	for h in near:
		var ds := h.s - k.s
		if k.grounded and ds > 0.0 and ds < k.speed * 0.24 + 1.0 and k.ai_wait <= 0.0:
			if (h.kind == "log" and h.t > 0.0) or (h.kind == "pit" and absf(k.x - h.x) < float(h.d.w) * 0.5 + 0.5):
				k.in_jump = true
				k.ai_wait = 0.5
	k.ai_wait -= dt


# ------------------------------------------------------------ самопроверка
func _press(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _test_keys() -> void:
	# сценарий настоящих нажатий: кадр -> [клавиша, нажата]
	var drift_key := KEY_Q if OS.get_cmdline_user_args().has("--left") else KEY_E
	var script := {10: [KEY_3, true], 12: [KEY_3, false], 20: [KEY_RIGHT, true], 22: [KEY_RIGHT, false], 40: [KEY_ENTER, true], 42: [KEY_ENTER, false], 240: [KEY_W, true],
		330: [KEY_A, true], 350: [KEY_A, false], 360: [KEY_SPACE, true], 362: [KEY_SPACE, false], 364: [drift_key, true], 400: [drift_key, false], 420: [KEY_SHIFT, true], 450: [KEY_SHIFT, false],
		460: [KEY_ESCAPE, true], 462: [KEY_ESCAPE, false]}
	if script.has(frames):
		_press(script[frames][0], script[frames][1])
	if frames in [30, 235, 325, 345, 365, 380, 398, 440, 455, 470]:
		print("KEYS drift=%.0f side=%.2f yaw=%.2f ride=%d f=%d theme=%d mode=%s s=%.1f v=%.1f tuck=%s steer=%.1f ground=%s turbo=%s energy=%.2f paused=%s" % [skier.in_drift, skier.x - world.tr.center(skier.s), skier.yaw - atan(world.tr.heading(skier.s)), ride, frames, theme_i, mode, skier.s, skier.speed, skier.in_tuck, skier.in_steer, skier.grounded, skier.turbo, energy, get_tree().paused])
	if frames == 470:
		get_tree().quit()


func _test_tick(real_dt: float) -> void:
	frames += 1
	if give != "" and mode == "run" and skier.state == "run":
		skier.rocket_t = 2.0 if "rocket" in give else skier.rocket_t
		skier.magnet_t = 6.0 if "magnet" in give else skier.magnet_t
		skier.shield = skier.shield or "shield" in give
	if mode == "run" and world.tr.powder(skier.s) > 0.3:
		soft_t += real_dt
		soft_air += 0.0 if skier.grounded else real_dt
	if keys:
		_test_keys()
	var el := (Time.get_ticks_msec() - real0) / 1000.0
	if run_t > 0.5:
		meter.append(real_dt * 1000.0)
	if frames > 30 and real_dt > 0.0:
		fps_min = minf(fps_min, 1.0 / real_dt)
	var sim := run_t + (3.0 - count_t) if mode != "menu" else el
	if shots != "" and sim > shot_n * 4.0 + 2.0:
		shot_n += 1
		get_viewport().get_texture().get_image().save_png("%s/t%d_%02d.png" % [shots, ride, shot_n])
	if shots != "" and mode != "menu":
		var ev := ""
		if skier.state == "crash" and over_t < 1.35:
			ev = "crash"
		elif skier.state == "finish" and over_t < 1.2 and mode == "over":
			ev = "finish"
		elif mode == "result":
			ev = "result"
		elif absf(skier.flip) > 2.6 and absf(skier.flip) < 4.0:
			ev = "flip"
		elif ava_on and skier.s - ava_s < 16.0:
			ev = "avalanche"
		else:
			for h in world.each_near(skier.s, skier.s + 20.0):
				if h.kind in ["pit", "log", "spikes", "ramp", "trap", "hammer"] and h.s - skier.s > 9.0 and h.s - skier.s < 15.0:
					ev = h.kind
		for q in world.tr.sections:
			var into: float = skier.s - float(q[0])
			if ev == "" and into > 22.0 and into < 45.0 and (only == "" or q[1] == only) and int(ev_done.get("rel%d_%s" % [theme_i, q[1]], 0)) < 2:
				ev = "rel%d_%s" % [theme_i, q[1]]
		if ev != "" and not ev_done.has(ev):
			ev_done[ev] = 1
		elif ev != "" and ev_done[ev] == 1:
			ev_done[ev] = 2
			get_viewport().get_texture().get_image().save_png("%s/r%d_%s.png" % [shots, ride, ev])
	var limit := test_time if test_time > 0.0 else 7.0
	if mode == "result":
		result_frames += 1
	if result_frames > 30 or sim > limit or el > 100.0:
		if meter.size() > 60:
			var sum := 0.0
			var bad := 0
			for q in meter:
				sum += q
				bad += int(q > 34.0)
			meter.sort()
			print("PERF fps=%.0f p99=%.0fms worst=%.0fms slow_frames=%d/%d load=%dms" % [1000.0 * meter.size() / sum, meter[int(meter.size() * 0.99)], meter[-1], bad, meter.size(), real0])
		print("GAME game=%d acc=%d perfect=%d/%d miss=%d racer_gates=%s finished=%d place=%d air_gates=%d buffs=%s bumps=%d slow_t=%.1f soft_hops=%d soft_air=%.1f/%.1f" % [game, accuracy(), perfect, marks.size(), marks.count(0.0), racer_gates, finished, place, air_gates, taken, bumps, slow_t, hops, soft_air, soft_t])
		print("TEST ride=%d theme=%d seed=%d mode=%s s=%.0f t=%.1f top=%.0f score=%d lives=%d coins=%d tricks=%d gates=%d air=%.2f fps=%.0f min=%.0f crashes=%s" % [ride, theme_i, seed_v, mode, skier.s, run_t, top_speed * 3.6, int(score), lives, coins, tricks, gates, best_air, frames / maxf(el, 0.01), fps_min, crash_log])
		get_tree().quit()
