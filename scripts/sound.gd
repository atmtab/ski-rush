class_name Sound
extends Node
## Музыка и эффекты. Все файлы синтезированы tools/make_audio.py.

const NAMES: Array[String] = ["«Лавина»", "«Свободное падение»", "«Чёрная трасса»"]
var tracks: Array[AudioStreamWAV] = []
var music := AudioStreamPlayer.new()
var loops := {}
var fx := {}
var pool: Array[AudioStreamPlayer] = []
var current := -1
var lowpass := AudioEffectLowPassFilter.new()
var music_on := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b: String in ["Music", "Sfx"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	lowpass.cutoff_hz = 20500.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), lowpass)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for i in 3:
		tracks.append(_loop(load("res://audio/track%d.wav" % (i + 1))))
	music.bus = "Music"
	music.volume_db = -5.0
	add_child(music)
	for n: String in ["wind", "carve", "rumble"]:
		var p := AudioStreamPlayer.new()
		p.stream = _loop(load("res://audio/%s.wav" % n))
		p.volume_db = -60.0
		p.bus = "Sfx"
		add_child(p)
		p.play()
		loops[n] = p
	for n: String in ["jump", "land", "crash", "coin", "boost", "trick", "gate", "snap", "beep", "go", "finish"]:
		fx[n] = load("res://audio/%s.wav" % n)
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		pool.append(p)


func _loop(w: AudioStreamWAV) -> AudioStreamWAV:
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(w.get_length() * w.mix_rate)
	return w


func play_track(i: int) -> void:
	if i == current and music.playing:
		return
	current = i
	music.stream = tracks[i]
	if music_on:
		music.play()


func toggle_music() -> void:
	music_on = not music_on
	if music_on:
		music.play()
	else:
		music.stop()


func muffle(on: bool, dt: float) -> void:
	lowpass.cutoff_hz = lerpf(lowpass.cutoff_hz, 750.0 if on else 20500.0, 1.0 - exp(-dt * (6.0 if on else 3.0)))


func play(n: String, db := 0.0, pitch := 1.0) -> void:
	for p in pool:
		if not p.playing:
			p.stream = fx[n]
			p.volume_db = db
			p.pitch_scale = pitch
			p.play()
			return


func level(n: String, v: float, dt: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer = loops[n]
	p.volume_db = linear_to_db(lerpf(db_to_linear(p.volume_db), maxf(v, 0.0005), 1.0 - exp(-dt * 10)))
	p.pitch_scale = pitch
