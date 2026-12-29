shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Полупрозрачные эффекты баффов. mode: 0 — пузырь щита, 1 — пламя, 2 — кольцо поля, 3 — столб света, 4 — плёнка воздушных ворот
#include "res://shaders/sky.gdshaderinc"
uniform int mode = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float power = 1.0;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
	if (mode == 1) {
		VERTEX.xz *= 1.0 + 0.16 * sin(TIME * 47.0 + VERTEX.y * 9.0);
		VERTEX.y *= 0.88 + 0.12 * sin(TIME * 61.0);
	}
}
void fragment() {
	vec3 c = tint.rgb;
	float a = 0.0;
	if (mode == 0) {
		float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
		vec2 q = vec2(atan(lp.x, lp.z) * 3.82, lp.y * 6.0);
		q.x += 0.5 * mod(floor(q.y), 2.0);
		vec2 e = abs(fract(q) - 0.5);
		float cell = smoothstep(0.42, 0.5, max(e.x, e.y));
		float band = smoothstep(0.16, 0.0, abs(fract(lp.y * 0.4 - TIME * 0.5) - 0.5));
		a = 0.07 + 0.85 * rim + cell * (0.10 + 0.4 * band);
		c *= 1.0 + 0.6 * rim;
	} else if (mode == 1) {
		c = mix(vec3(2.2, 1.8, 0.9), c * 1.5, smoothstep(0.0, 0.55, UV.y));
		a = 1.0 - smoothstep(0.35, 1.0, UV.y);
	} else if (mode == 2) {
		a = 0.85;
		c *= 1.25;
	} else if (mode == 3) {
		a = UV.y * UV.y * 0.6 * (0.8 + 0.2 * sin(TIME * 3.0));
		a *= smoothstep(1.0, 3.5, -VERTEX.z);
	} else {
		float r = length(lp.xy);
		float w = 0.5 + 0.5 * sin(r * 9.0 - TIME * 6.0 + 3.0 * atan(lp.y, lp.x));
		a = 0.10 + 0.24 * w * smoothstep(0.2, 1.8, r);
		a *= 1.0 - smoothstep(1.8, 1.88, r);
	}
	ALBEDO = c;
	ALPHA = clamp(a * power, 0.0, 1.0);
	FOG = vec4(0.0);
}
