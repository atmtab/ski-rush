// Небо сцены как функция направления. Его рисует sky.gdshader,
// и его же видят отражения на льду, снегу и снаряжении.
// цвета приходят уже линейными (main.gd)
global uniform vec4 sky_top;
global uniform vec4 sky_hor;
global uniform vec4 sky_ridge;
global uniform vec4 sky_sun;
global uniform vec4 sky_cap;
global uniform vec3 sun_dir;
global uniform float sky_stars;
global uniform float sky_aurora;
global uniform float refl_k;           // 0 — отражения выключены (быстрая графика)

global uniform sampler2D sky_lut : filter_linear, repeat_disable;   // scripts/atmosphere.gd
global uniform float atm_mix;          // доля физического неба, остальное — палитра горы
global uniform float atm_g;            // вытянутость рассеяния Ми к солнцу
global uniform float haze;             // плотность дымки, 1/м
global uniform float haze_y;           // уровень, от которого дымка редеет вверх

float phase_ray(float mu) { return 0.0596831 * (1.0 + mu * mu); }
float phase_mie(float mu) {
	float g2 = atm_g * atm_g;
	return 0.0795775 * (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * atm_g * mu, 1e-3), 1.5);
}
vec3 lut_row(float y, float row) {
	return textureLod(sky_lut, vec2(sqrt(clamp(y, 0.0, 1.0)) * 0.9921875 + 0.00390625, (row + 0.5) / 3.0), 0.0).rgb;
}
// Свет, рассеянный воздухом по направлению e
vec3 atmos(vec3 e) {
	float y = max(e.y, 0.0);
	float mu = dot(e, sun_dir);
	vec3 air = 1.0 - exp(-(lut_row(y, 0.0) * phase_ray(mu) + lut_row(y, 1.0) * phase_mie(mu)));
	vec3 art = mix(sky_hor.rgb, sky_top.rgb, pow(clamp(y * 1.6, 0.0, 1.0), 0.65));
	art += sky_sun.rgb * min(phase_mie(mu), 2.0) * 0.12;
	vec3 c = mix(art, air, atm_mix);
	return max(mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, 1.5), vec3(0.0));   // чуть сочнее натуры
}
// Воздушная перспектива: даль тонет в том же рассеянном свете, внизу дымка гуще
vec4 aerial(vec3 p, vec3 cam) {
	vec3 d = p - cam;
	float l = max(length(d), 0.01);
	const float H = 38.0;
	float x = clamp(d.y / H, -2.2, 2.5);
	float avg = abs(x) < 0.01 ? 1.0 : (1.0 - exp(-x)) / x;
	float tau = haze * l * exp(-clamp((cam.y - haze_y) / H, -1.0, 1.0)) * avg;
	vec3 e = d / l;
	return vec4(atmos(vec3(e.x, max(e.y, 0.015), e.z)), min(1.0 - exp(-tau), 0.97));
}

float sky_hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float sky_n1(float x) { float i = floor(x); float f = fract(x); return mix(sky_hash(vec2(i, 3.0)), sky_hash(vec2(i + 1.0, 3.0)), f * f * (3.0 - 2.0 * f)); }
float sky_peaks(float a, float k) {
	float h = 0.0, m = 0.55;
	for (int i = 0; i < 5; i++) { h += m * abs(fract(a * k + sky_hash(vec2(k, 1.0))) * 2.0 - 1.0) * (0.5 + sky_n1(a * k * 1.7)); k *= 2.13; m *= 0.5; }
	return h;
}
vec3 sky_color(vec3 e, float time) {
	float y = e.y;
	vec3 c = atmos(e);
	float az = atan(e.x, -e.z);
	if (sky_stars > 0.0 && y > 0.0) {
		vec2 g = vec2(az * 60.0, y * 90.0);
		float h = sky_hash(floor(g));
		float r = length(fract(g) - 0.5);
		c += vec3(step(0.975, h) * smoothstep(0.32, 0.0, r) * sky_stars * smoothstep(0.02, 0.35, y) * (0.6 + 0.4 * sin(time * 2.0 + h * 900.0)));
	}
	if (sky_aurora > 0.0 && y > 0.0) {
		float wv = sin(az * 3.0 + time * 0.22) * 0.10 + sin(az * 7.0 - time * 0.33) * 0.05;
		float b = y - 0.24 - wv;
		float ray = 0.55 + 0.45 * sky_n1(az * 34.0 + time * 0.6);
		float a = smoothstep(-0.03, 0.03, b) * exp(-max(b, 0.0) * 6.0) * ray;
		c += mix(vec3(0.1, 1.0, 0.55), vec3(0.6, 0.2, 1.0), clamp(b * 3.5, 0.0, 1.0)) * a * sky_aurora * 0.75;
	}
	float sd = max(dot(e, sun_dir), 0.0);
	c += sky_sun.rgb * mix(vec3(1.0), lut_row(y, 2.0), atm_mix) * (smoothstep(0.99955, 0.99985, sd) * 5.0 + pow(sd, 900.0) * 1.2);
	vec3 low = atmos(normalize(vec3(e.x, 0.015, e.z)));      // воздух у горизонта
	float far_h = sky_peaks(az / 6.28318 + 0.5, 5.0) * 0.20 - 0.035;
	float near_h = sky_peaks(az / 6.28318 + 0.77, 8.0) * 0.13 - 0.06;
	float cap = smoothstep(0.35, 0.8, (y + 0.03) / max(far_h + 0.03, 0.01));
	c = mix(c, mix(mix(sky_ridge.rgb, low, 0.45), mix(low, sky_cap.rgb, 0.6), cap * 0.5), smoothstep(0.002, -0.002, y - far_h));
	c = mix(c, mix(sky_ridge.rgb, low, 0.15), smoothstep(0.002, -0.002, y - near_h));
	c = mix(c, low, smoothstep(0.03, -0.09, y));
	return c;
}

// Размытое отражение для шероховатых поверхностей: без звёзд и силуэтов гор
vec3 sky_soft(vec3 e, float time) {
	vec3 c = atmos(e);
	c += sky_sun.rgb * pow(max(dot(e, sun_dir), 0.0), 40.0) * 0.6;
	if (sky_aurora > 0.0) {
		float b = e.y - 0.24 - sin(atan(e.x, -e.z) * 3.0 + time * 0.22) * 0.10;
		c += vec3(0.12, 0.85, 0.6) * smoothstep(-0.18, 0.08, b) * exp(-max(b, 0.0) * 5.0) * sky_aurora * 0.55;
	}
	return c;
}

// Френель, приближение Шлика: f0 — отражение в упор, к скользящему углу растёт до 1
float fresnel(float f0, float cos_v) {
	return f0 + (1.0 - f0) * pow(1.0 - clamp(cos_v, 0.0, 1.0), 5.0);
}
