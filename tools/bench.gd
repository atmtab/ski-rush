extends SceneTree
## Стоимость постройки кусков трассы, мс. Запуск: godot --headless --path . --script res://tools/bench.gd

func _init() -> void:
	for t in Themes.LIST.size():
		var a := Time.get_ticks_usec()
		var w := SkiWorld.new()
		root.add_child(w)
		w.start(Themes.LIST[t], 11, 2400.0, 3)
		var first := (Time.get_ticks_usec() - a) / 1000.0
		var ms: Array[float] = []
		for i in 360:                     # 5 м за кадр: каждый шаг постройки меряется отдельно
			a = Time.get_ticks_usec()
			w.update_view(i * 5.0)
			ms.append((Time.get_ticks_usec() - a) / 1000.0)
		ms = ms.filter(func(q: float) -> bool: return q > 0.05)
		ms.sort()
		print("BENCH theme=%d start=%.0f median=%.1f p90=%.1f worst=%.1f nodes=%d" % [t, first, ms[ms.size() / 2], ms[int(ms.size() * 0.9)], ms[-1], w.find_children("*", "", true, false).size()])
		w.free()
	quit()
