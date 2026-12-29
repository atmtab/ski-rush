class_name Hud
extends CanvasLayer
## Меню, приборы (Dash), всплывающие надписи и экран итогов. Всё строится кодом.

signal start_pressed
signal theme_changed(i: int)
signal seed_changed(v: int)
signal ride_changed(i: int)
signal game_changed(i: int)
signal quality_changed(i: int)
signal menu_pressed
signal resume_pressed

var fx: ColorRect
var game: Control
var menu: Control
var result: Control
var pause: Control
var dash := Dash.new()
var big_l: Label
var pop_box: VBoxContainer
var cards: Array[Pick] = []
var rides: Array[Pick] = []
var stats: Array[ProgressBar] = []
var seed_e: LineEdit
var games: Array[Button] = []
var quality_o: OptionButton
var desc_l: Label
var ride_l: Label
var rec_l: Label
var res_title: Label
var res_body: RichTextLabel
var track_l: Label

static var _faces := {}


## Начертание системного Bahnschrift: ширина и насыщенность
static func face(width: int, weight: int) -> SystemFont:
	var k := Vector2i(width, weight)
	if not _faces.has(k):
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Noto Sans", "Arial"])
		f.font_stretch = width
		f.font_weight = weight
		f.generate_mipmaps = true
		_faces[k] = f
	return _faces[k]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	fx = ColorRect.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/speed.gdshader")
	fx.material = m
	add_child(fx)
	var th := Theme.new()
	th.default_font = face(92, 500)
	th.default_font_size = 20
	for q: Array in [["normal", 0.10], ["hover", 0.18], ["pressed", 0.26], ["hover_pressed", 0.26]]:
		for t: String in ["Button", "OptionButton"]:
			th.set_stylebox(q[0], t, _box(Color(1, 1, 1, q[1])))
	for t: String in ["Button", "OptionButton", "CheckButton", "LineEdit"]:
		th.set_stylebox("focus", t, StyleBoxEmpty.new())
		th.set_color("font_color", t, Dash.PAPER)
	for q: String in ["normal", "hover", "pressed", "hover_pressed"]:
		th.set_stylebox(q, "CheckButton", StyleBoxEmpty.new())
	th.set_stylebox("normal", "LineEdit", _box(Color(0, 0, 0, 0.35)))
	th.set_stylebox("panel", "PopupMenu", _box(Color(0.07, 0.09, 0.12, 0.97)))
	game = _root(th)
	menu = _root(th)
	result = _root(th)
	pause = _root(th)
	_build_game()
	_build_menu()
	_build_result()
	_build_pause()
	show_only("menu")


func _unhandled_input(ev: InputEvent) -> void:
	# главный узел на паузе ввод не получает — снимаем паузу отсюда
	if pause.visible and ev.is_pressed() and not ev.is_echo():
		var k := ev as InputEventKey
		var j := ev as InputEventJoypadButton
		if (k and k.physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]) or (j and j.button_index in [JOY_BUTTON_START, JOY_BUTTON_A]):
			get_viewport().set_input_as_handled()
			resume_pressed.emit()


func _root(th: Theme) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.theme = th
	add_child(c)
	return c


func _box(c: Color, r := 4, pad := 10) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(r)
	b.set_content_margin_all(pad)
	b.content_margin_left = pad + 5
	b.content_margin_right = pad + 5
	return b


func _label(p: Node, text: String, size: int, col := Dash.PAPER, width := 92, weight := 500) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", face(width, weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(Dash.INK, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", 5)
	p.add_child(l)
	return l


func _pin(c: Control, a: Vector4, o: Vector4) -> void:
	c.anchor_left = a.x
	c.anchor_top = a.y
	c.anchor_right = a.z
	c.anchor_bottom = a.w
	c.offset_left = o.x
	c.offset_top = o.y
	c.offset_right = o.z
	c.offset_bottom = o.w


func _build_game() -> void:
	dash.set_anchors_preset(Control.PRESET_FULL_RECT)
	dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.add_child(dash)
	pop_box = VBoxContainer.new()
	pop_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pop_box.add_theme_constant_override("separation", 0)
	_pin(pop_box, Vector4(0.5, 0, 0.5, 0), Vector4(-500, 168, 500, 380))
	game.add_child(pop_box)
	big_l = _label(game, "", 132, Dash.PAPER, 78, 700)
	big_l.add_theme_constant_override("shadow_outline_size", 14)
	big_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pin(big_l, Vector4(0, 0, 1, 1), Vector4(0, -150, 0, -150))
	track_l = _label(game, "", 17, Dash.MUTED)
	_pin(track_l, Vector4(0, 1, 0, 1), Vector4(40, -52, 700, -24))


## Затемнение под текст: плотное слева, к середине экрана сходит на нет
func _shade(root: Control) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0.035, 0.05, 0.075, 0.90), Color(0.035, 0.05, 0.075, 0.74), Color(0.035, 0.05, 0.075, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	var r := TextureRect.new()
	r.texture = t
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(r, Vector4(0, 0, 0, 1), Vector4(0, 0, 860, 0))
	root.add_child(r)


const GAMES: Array[Array] = [["Спуск", ""], ["Без финиша", "Трасса не кончается. Сколько продержишься?"],
	["Против ботов", "Двое соперников, толчки и ворота своего цвета у каждого."], ["Точность", "Отвесная гора. Скорость не важна: проходи по центру ворот."]]


func _build_menu() -> void:
	_shade(menu)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	_pin(v, Vector4(0, 0, 0, 1), Vector4(56, 34, 616, -30))
	menu.add_child(v)
	var t := _label(v, "Бешеный спуск", 74, Dash.PAPER, 76, 700)
	t.add_theme_constant_override("line_spacing", -14)
	desc_l = _label(v, "", 20, Dash.MUTED)
	_gap(v, 14)
	for i in Themes.LIST.size():
		var b := Pick.new()
		b.th = Themes.LIST[i]
		b.custom_minimum_size = Vector2(0, 56)
		b.pressed.connect(func() -> void: theme_changed.emit(i))
		v.add_child(b)
		cards.append(b)
	_gap(v, 14)
	var rr := HBoxContainer.new()
	rr.add_theme_constant_override("separation", 6)
	v.add_child(rr)
	for i in Skier.RIDES.size():
		var b := Pick.new()
		b.ride = i
		b.custom_minimum_size = Vector2(0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: ride_changed.emit(i))
		rr.add_child(b)
		rides.append(b)
	_gap(v, 8)
	ride_l = _label(v, "", 18, Dash.MUTED)
	_gap(v, 6)
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 18)
	v.add_child(sr)
	for q: String in ["Скорость", "Прыжок", "Манёвр"]:
		var c := VBoxContainer.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 3)
		sr.add_child(c)
		_label(c, q, 15, Dash.MUTED)
		var b := ProgressBar.new()
		b.show_percentage = false
		b.max_value = 1.0
		b.step = 0.001
		b.custom_minimum_size = Vector2(0, 4)
		b.add_theme_stylebox_override("background", _box(Color(1, 1, 1, 0.15), 2, 0))
		b.add_theme_stylebox_override("fill", _box(Dash.COLD, 2, 0))
		c.add_child(b)
		stats.append(b)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var gr := HBoxContainer.new()
	gr.add_theme_constant_override("separation", 6)
	v.add_child(gr)
	for i in GAMES.size():
		var b := Button.new()
		b.text = GAMES[i][0]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", _box(Color(Dash.ACCENT, 0.85)))
		b.add_theme_stylebox_override("hover_pressed", _box(Dash.ACCENT))
		b.pressed.connect(func() -> void: game_changed.emit(i))
		gr.add_child(b)
		games.append(b)
	_gap(v, 8)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 8)
	v.add_child(r2)
	_label(r2, "Склон №", 18, Dash.MUTED)
	seed_e = LineEdit.new()
	seed_e.custom_minimum_size = Vector2(100, 0)
	seed_e.max_length = 8
	seed_e.text_submitted.connect(func(tx: String) -> void:
		seed_e.release_focus()
		seed_changed.emit(maxi(1, tx.to_int())))
	r2.add_child(seed_e)
	var rb := Button.new()
	rb.text = "Другой"
	rb.focus_mode = Control.FOCUS_NONE
	rb.pressed.connect(func() -> void: seed_changed.emit(randi_range(1, 999999)))
	r2.add_child(rb)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(gap)
	var ex := Button.new()
	ex.text = "Выход"
	ex.focus_mode = Control.FOCUS_NONE
	ex.pressed.connect(func() -> void: get_tree().quit())
	r2.add_child(ex)
	_gap(v, 10)
	var go := _primary("Поехали")
	go.custom_minimum_size = Vector2(0, 62)
	go.pressed.connect(func() -> void: start_pressed.emit())
	v.add_child(go)
	rec_l = _label(menu, "", 22, Dash.PAPER)
	rec_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pin(rec_l, Vector4(1, 0, 1, 0), Vector4(-500, 84, -40, 116))
	quality_o = OptionButton.new()
	quality_o.focus_mode = Control.FOCUS_NONE
	for q: String in ["Графика: быстрая", "Графика: средняя", "Графика: красивая"]:
		quality_o.add_item(q)
	quality_o.add_theme_stylebox_override("normal", _box(Color(0.03, 0.045, 0.07, 0.5)))
	quality_o.item_selected.connect(func(i: int) -> void: quality_changed.emit(i))
	_pin(quality_o, Vector4(1, 0, 1, 0), Vector4(-270, 32, -40, 74))
	menu.add_child(quality_o)
	var kb := Panel.new()
	kb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kb.add_theme_stylebox_override("panel", _box(Color(0.03, 0.045, 0.07, 0.58)))
	_pin(kb, Vector4(1, 1, 1, 1), Vector4(-808, -118, -28, -18))
	menu.add_child(kb)
	var h := _keys([["A D", "руль"], ["W", "стойка"], ["S", "тормоз"], ["Пробел", "прыжок"], ["Shift", "турбо, в полёте грэб"]])
	_pin(h, Vector4(1, 1, 1, 1), Vector4(-820, -104, -40, -70))
	menu.add_child(h)
	h = _keys([["W S", "в полёте сальто"], ["A D", "вращение"], ["Q E", "увод полёта"], ["1 2 3", "снаряд"], ["Enter", "старт"]])
	_pin(h, Vector4(1, 1, 1, 1), Vector4(-820, -62, -40, -28))
	menu.add_child(h)


func _gap(p: Node, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	p.add_child(c)


## Подсказки: клавиша в рамке и подпись
func _keys(list: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 7)
	for q: Array in list:
		var p := PanelContainer.new()
		var b := _box(Color(1, 1, 1, 0.12), 4, 3)
		b.border_color = Color(1, 1, 1, 0.35)
		b.set_border_width_all(1)
		p.add_theme_stylebox_override("panel", b)
		_label(p, q[0], 17)
		h.add_child(p)
		var l := _label(h, q[1], 17, Color(Dash.PAPER, 0.88))
		l.custom_minimum_size.x = l.get_minimum_size().x + 9
	return h


func _primary(tx: String) -> Button:
	var b := Button.new()
	b.text = tx
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", face(88, 700))
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_stylebox_override("normal", _box(Dash.ACCENT))
	b.add_theme_stylebox_override("hover", _box(Dash.ACCENT.lightened(0.18)))
	b.add_theme_stylebox_override("pressed", _box(Dash.ACCENT.darkened(0.12)))
	for q: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(q, Color("1d1209"))
	return b


func _side_panel(root: Control) -> VBoxContainer:
	_shade(root)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	_pin(v, Vector4(0, 0, 0, 1), Vector4(56, 60, 556, -60))
	root.add_child(v)
	return v


func _build_result() -> void:
	var v := _side_panel(result)
	res_title = _label(v, "", 68, Dash.PAPER, 78, 700)
	res_body = RichTextLabel.new()
	res_body.bbcode_enabled = true
	res_body.fit_content = true
	res_body.scroll_active = false
	res_body.add_theme_font_size_override("normal_font_size", 25)
	res_body.add_theme_color_override("default_color", Dash.PAPER)
	v.add_child(res_body)
	_gap(v, 16)
	var a := _primary("Ещё раз")
	a.custom_minimum_size = Vector2(0, 60)
	a.pressed.connect(func() -> void: start_pressed.emit())
	v.add_child(a)
	_plain(v, "В меню")


func _plain(v: Node, tx: String) -> void:
	var b := Button.new()
	b.text = tx
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 50)
	b.pressed.connect(func() -> void: menu_pressed.emit())
	v.add_child(b)


func _build_pause() -> void:
	var v := _side_panel(pause)
	_label(v, "Пауза", 68, Dash.PAPER, 78, 700)
	var a := _primary("Продолжить")
	a.custom_minimum_size = Vector2(0, 60)
	a.pressed.connect(func() -> void: resume_pressed.emit())
	v.add_child(a)
	_plain(v, "В меню")


func show_only(n: String) -> void:
	menu.visible = n == "menu"
	game.visible = n == "game"
	result.visible = n == "result"
	pause.visible = n == "pause"


func select(i: int, ride: int, record: String) -> void:
	desc_l.text = Themes.LIST[i].desc
	rec_l.text = record
	var rd: Dictionary = Skier.RIDES[ride]
	ride_l.text = rd.desc
	stats[0].value = 0.0022 / float(rd.tuck) * 1.4
	stats[1].value = float(rd.jump) / 10.0
	stats[2].value = float(rd.turn) / 5.5
	for j in cards.size():
		cards[j].on = j == i
		cards[j].queue_redraw()
	for j in rides.size():
		rides[j].on = j == ride
		rides[j].queue_redraw()


func track(tx: String) -> void:
	track_l.text = "♪ " + tx
	track_l.modulate.a = 1.0
	var tw := track_l.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(track_l, "modulate:a", 0.0, 1.0)


func pop(text: String, col := Dash.PAPER, size := 32) -> void:
	while pop_box.get_child_count() >= 3:
		var o := pop_box.get_child(0)
		pop_box.remove_child(o)
		o.queue_free()
	var l := _label(pop_box, text, size, col, 84, 600)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.pivot_offset = Vector2(500, 20)
	l.scale = Vector2(0.82, 0.82)
	l.modulate.a = 0.0
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 1.0, 0.10)
	tw.tween_interval(1.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)


func big(text: String, col := Dash.PAPER) -> void:
	big_l.text = text
	big_l.modulate = col
	big_l.pivot_offset = big_l.size / 2
	big_l.scale = Vector2(1.35, 1.35)
	var tw := big_l.create_tween()
	tw.tween_property(big_l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.42)
	tw.tween_property(big_l, "modulate:a", 0.0, 0.2)


func select_game(i: int) -> void:
	for j in games.size():
		games[j].set_pressed_no_signal(j == i)
	if i > 0:
		desc_l.text = GAMES[i][1]


func effect(speed: float, frost: float, tint: Color) -> void:
	var m: ShaderMaterial = fx.material
	m.set_shader_parameter("amount", speed)
	m.set_shader_parameter("frost", frost)
	m.set_shader_parameter("tint", tint)
