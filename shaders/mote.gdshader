shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Рисует частицу. Мелкая пыль рассеивает свет вперёд: против солнца она ярче (фаза Ми).
#include "res://shaders/sky.gdshaderinc"
uniform bool billboard = true;
uniform float hard = 0.0;              // 0 — пушистая, 1 — чёткая
uniform float glow = 1.0;
uniform float lit = 1.0;
varying vec4 fog;
varying vec4 tone;                     // rgb — подсветка солнцем, a — исчезание у камеры
void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	vec3 d = wp - CAMERA_POSITION_WORLD;
	float l = length(d);
	tone = vec4(sky_sun.rgb * min(phase_mie(dot(d / max(l, 0.01), sun_dir)) * 1.6, 1.6) * lit * 0.5, smoothstep(0.7, 2.2, l));
	fog = aerial(wp, CAMERA_POSITION_WORLD);
	if (billboard) {
		mat4 m = mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
	}
	if (COLOR.a * tone.a < 0.004) VERTEX = vec3(0.0);   // невидимое не рисуем
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = COLOR.rgb * glow + tone.rgb;
	ALPHA = mix(pow(max(1.0 - r, 0.0), 1.5), smoothstep(1.0, 0.75, r), hard) * COLOR.a * tone.a;
	FOG = fog;
}
