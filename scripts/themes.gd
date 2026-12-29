class_name Themes
## Описание гор: цвета, погода, рельеф и набор ловушек.
## atm — атмосфера: mix — доля расчётного неба, el — высота солнца для расчёта, mie — запылённость,
## g — ореол вокруг солнца, power — яркость. drift — сила позёмки.
## gloss, rock_gloss — сила отражений снега и скал, glaze — доля голого льда.
## relief — веса участков трассы, rugged — скалистость боков, terrace — слоистость уступов.

const LIST: Array[Dictionary] = [
	{
		"name": "Альпийское утро", "desc": "Широкие трассы и солнце. Разминка.", "level": 1, "track": 0,
		"snow": Color("eef4ff"), "groomed": Color("dbe7fb"), "rock": Color("77809a"), "line": Color("3f8cff"),
		"sky_top": Color("2f7fe0"), "sky_hor": Color("cfe6ff"), "ridge": Color("8fb0dc"),
		"sun": Color("fff1d6"), "sun_e": 1.25, "sun_rot": Vector3(-25, 152, 0), "amb": Color("a9c4f0"), "amb_e": 0.75,
		"fog": 0.0035, "stars": 0.0, "aurora": 0.0, "prop": "pine", "density": 42, "weather": "snow", "weather_n": 250,
		"slope": 0.27, "curvy": 0.75, "width": 27.0, "ridge_side": 0.15, "grip": 1.0, "sparkle": 1.0,
		"rugged": 0.8, "terrace": 0.0, "atm": {"mix": 0.9, "el": 25, "mie": 0.006, "g": 0.78, "tint": Color("fff6e8"), "power": 14.0}, "drift": 0.22,
		"gloss": 0.35, "rock_gloss": 0.1, "glaze": 0.0, "powder_name": "ПУХЛЯК", "ground": "snow", "ground_scale": 0.16, "ground_k": 1.0,
		"relief": {"powder": 3, "plain": 3, "flat": 1, "steep": 1, "waves": 2, "pipe": 3, "moguls": 2, "tilt": 1, "drops": 1},
		"bag": {"trees": 3, "ramp": 4, "coins": 2, "slalom": 3, "snowmen": 3, "hammer": 1, "log": 1, "boulder": 1, "trap": 1, "buff": 5},
	},
	{
		"name": "Закатная чаща", "desc": "Узкая просека, капканы, падающие деревья.", "level": 2, "track": 1,
		"snow": Color("ffe3d0"), "groomed": Color("f8cdb8"), "rock": Color("6b4a4e"), "line": Color("ff5a3c"),
		"sky_top": Color("3a2a66"), "sky_hor": Color("ff9a5c"), "ridge": Color("8a4a6a"),
		"sun": Color("ffb070"), "sun_e": 1.35, "sun_rot": Vector3(-13, 163, 0), "amb": Color("a886c0"), "amb_e": 0.7,
		"fog": 0.0055, "stars": 0.25, "aurora": 0.0, "prop": "autumn", "density": 75, "weather": "leaves", "weather_n": 120,
		"slope": 0.29, "curvy": 1.15, "width": 21.0, "ridge_side": 0.0, "grip": 1.0, "sparkle": 0.5,
		"rugged": 0.7, "terrace": 0.0, "atm": {"mix": 0.45, "el": 6, "mie": 0.022, "g": 0.8, "tint": Color("ffb880"), "power": 34.0}, "drift": 0.4,
		"gloss": 0.3, "rock_gloss": 0.1, "glaze": 0.0, "powder_name": "ПУХЛЯК", "ground": "snow", "ground_scale": 0.16, "ground_k": 1.0,
		"relief": {"powder": 3, "plain": 2, "steep": 2, "waves": 2, "pipe": 3, "moguls": 3, "tilt": 2, "drops": 2},
		"bag": {"trees": 5, "ramp": 3, "coins": 1, "slalom": 1, "log": 5, "trap": 4, "hammer": 2, "snowmen": 1, "boulder": 1, "buff": 5},
	},
	{
		"name": "Красные дюны", "desc": "Лыжи по песку: волны, прыжки, кактусы.", "level": 3, "track": 0,
		"snow": Color("cf6a3a"), "groomed": Color("dd8048"), "rock": Color("8e3f28"), "line": Color("fff0c0"),
		"sky_top": Color("2a8fb8"), "sky_hor": Color("ffc79a"), "ridge": Color("c4704a"),
		"sun": Color("fff0c8"), "sun_e": 1.5, "sun_rot": Vector3(-34, 140, 0), "amb": Color("c8a0a0"), "amb_e": 0.6,
		"fog": 0.0024, "stars": 0.0, "aurora": 0.0, "prop": "cactus", "density": 26, "weather": "sand", "weather_n": 200,
		"slope": 0.30, "curvy": 0.9, "width": 28.0, "ridge_side": 0.3, "grip": 0.9, "sparkle": 0.2,
		"rugged": 0.6, "terrace": 0.9, "atm": {"mix": 0.5, "el": 34, "mie": 0.05, "g": 0.72, "tint": Color("ffc080"), "power": 11.0}, "drift": 0.8,
		"gloss": 0.1, "rock_gloss": 0.08, "glaze": 0.0, "powder_name": "ЗЫБУЧИЕ ПЕСКИ", "ground": "sand", "ground_scale": 0.2, "ground_k": 0.9,
		"relief": {"powder": 4, "plain": 1, "steep": 1, "waves": 5, "pipe": 4, "ridge": 3, "tilt": 2, "drops": 3},
		"bag": {"trees": 3, "ramp": 6, "coins": 2, "slalom": 1, "boulder": 3, "pit": 2, "gap": 2, "spikes": 1, "trap": 1, "buff": 5},
	},
	{
		"name": "Синий ледник", "desc": "Голый лёд, трещины и ледяные шипы.", "level": 4, "track": 1,
		"snow": Color("c4e6f8"), "groomed": Color("9fd2f0"), "rock": Color("3f7fae"), "line": Color("ff4f8a"),
		"sky_top": Color("2c5f9c"), "sky_hor": Color("b8e4f4"), "ridge": Color("5f9cc8"),
		"sun": Color("e8f6ff"), "sun_e": 1.05, "sun_rot": Vector3(-22, 205, 0), "amb": Color("88b8e0"), "amb_e": 0.8,
		"fog": 0.0070, "stars": 0.0, "aurora": 0.0, "prop": "ice", "density": 34, "weather": "snow", "weather_n": 700,
		"slope": 0.31, "curvy": 0.95, "width": 25.0, "ridge_side": 0.45, "grip": 0.62, "sparkle": 1.6,
		"rugged": 1.3, "terrace": 0.25, "atm": {"mix": 0.7, "el": 22, "mie": 0.02, "g": 0.76, "tint": Color("eaf6ff"), "power": 13.0}, "drift": 0.7,
		"gloss": 0.6, "rock_gloss": 0.5, "glaze": 0.5, "powder_name": "СНЕЖНОЕ МОРЕ", "ground": "snow", "ground_scale": 0.13, "ground_k": 1.2,
		"relief": {"powder": 3, "plain": 1, "steep": 2, "waves": 1, "pipe": 3, "ridge": 3, "tilt": 2, "drops": 4, "moguls": 1},
		"bag": {"trees": 2, "ramp": 3, "coins": 1, "slalom": 1, "ice": 3, "pit": 4, "gap": 3, "spikes": 5, "boulder": 1, "buff": 5},
	},
	{
		"name": "Полярная ночь", "desc": "Северное сияние, огни и маятники.", "level": 4, "track": 2,
		"snow": Color("7f95d8"), "groomed": Color("8ea6ea"), "rock": Color("2c3260"), "line": Color("38ffd0"),
		"sky_top": Color("050a20"), "sky_hor": Color("1f3a68"), "ridge": Color("142448"),
		"sun": Color("a8c0ff"), "sun_e": 0.7, "sun_rot": Vector3(-19, 196, 0), "amb": Color("5a70c0"), "amb_e": 0.75,
		"fog": 0.0050, "stars": 1.0, "aurora": 1.0, "prop": "lights", "density": 40, "weather": "snow", "weather_n": 300,
		"slope": 0.32, "curvy": 1.1, "width": 24.0, "ridge_side": 0.25, "grip": 0.95, "sparkle": 2.0,
		"rugged": 1.1, "terrace": 0.0, "atm": {"mix": 0.25, "el": 19, "mie": 0.012, "g": 0.8, "tint": Color("b8ccff"), "power": 2.5}, "drift": 0.6,
		"gloss": 0.75, "rock_gloss": 0.35, "glaze": 0.0, "powder_name": "ПУХЛЯК", "ground": "snow", "ground_scale": 0.16, "ground_k": 1.1,
		"relief": {"powder": 3, "plain": 2, "steep": 2, "waves": 2, "pipe": 4, "ridge": 2, "moguls": 3, "tilt": 1, "drops": 2},
		"bag": {"trees": 3, "ramp": 4, "coins": 1, "slalom": 3, "hammer": 5, "spikes": 2, "ice": 2, "gap": 1, "log": 1, "snowmen": 1, "buff": 5},
	},
	{
		"name": "Жерло вулкана", "desc": "Пепел, лава и камнепад. Для безумцев.", "level": 5, "track": 2,
		"snow": Color("544a50"), "groomed": Color("645860"), "rock": Color("241c20"), "line": Color("ff7a1a"),
		"sky_top": Color("1c0c12"), "sky_hor": Color("a83416"), "ridge": Color("3a1414"),
		"sun": Color("ffc096"), "sun_e": 1.5, "sun_rot": Vector3(-16, 158, 0), "amb": Color("8c7c94"), "amb_e": 0.9,
		"fog": 0.0036, "stars": 0.0, "aurora": 0.0, "prop": "dead", "density": 34, "weather": "embers", "weather_n": 260,
		"slope": 0.35, "curvy": 1.15, "width": 25.0, "ridge_side": 0.35, "grip": 0.95, "sparkle": 0.0,
		"rugged": 1.6, "terrace": 0.5, "atm": {"mix": 0.12, "el": 9, "mie": 0.12, "g": 0.78, "tint": Color("ff6a2a"), "power": 22.0}, "drift": 0.6,
		"gloss": 0.16, "rock_gloss": 0.55, "glaze": 0.0, "powder_name": "МОРЕ ПЕПЛА", "ground": "ash", "ground_scale": 0.22, "ground_k": 0.75,
		"relief": {"powder": 3, "plain": 1, "steep": 3, "waves": 1, "pipe": 2, "ridge": 4, "tilt": 3, "drops": 4, "moguls": 1},
		"bag": {"trees": 2, "ramp": 4, "coins": 1, "slalom": 1, "boulder": 6, "pit": 5, "gap": 4, "spikes": 2, "hammer": 2, "buff": 5},
	},
]


## Та же гора для режима «Точность»: отвесная, узкая, с пропастями по бокам и цепким снегом
static func steep(i: int) -> Dictionary:
	var t := LIST[i].duplicate()
	t.merge({
		"precise": true, "slope": 0.74 + 0.03 * float(t.level), "width": 19.0, "curvy": 0.7, "ridge_side": 0.65,
		"grip": maxf(t.grip, 0.85), "rugged": float(t.rugged) * 1.5, "drag_k": 3.6, "brake_k": 2.3,
		"relief": {"plain": 4, "tilt": 2, "ridge": 2},
	}, true)
	return t
