shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// Краска, распылённая по снегу. mode: 0 — полоса, 1 — стрелки ускорения, 2 — круг, 3 — шахматка финиша
#include "res://shaders/sky.gdshaderinc"
uniform sampler2D tex : repeat_enable, filter_linear_mipmap;
uniform vec3 paint : source_color;
uniform int mode = 0;
uniform vec2 size = vec2(1.0);
uniform float glow = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = texture(tex, wp.xz * 0.9).b * 0.6 + texture(tex, wp.xz * 0.23).b * 0.4;
	vec2 m = UV * size;
	float d;
	vec3 c = paint;
	if (mode == 1) {
		float q = fract(UV.y * 3.0 - abs(UV.x - 0.5) * 1.5);
		d = (0.24 - abs(q - 0.5)) * 2.2;
		d = min(d, min(m.x, size.x - m.x) * 1.2);
	} else if (mode == 2) {
		float r = length(UV - 0.5) * 2.0;
		d = min((0.95 - r) * 2.5, (r - 0.66) * 3.0);
	} else if (mode == 3) {
		vec2 k = floor(m / 0.9);
		c = mix(vec3(0.02), paint, mod(k.x + k.y, 2.0));
		d = min(m.y, size.y - m.y) * 1.5;
	} else {
		d = min(m.y, size.y - m.y) * 2.5;
	}
	float a = smoothstep(0.0, 0.42, d + (g - 0.5) * 1.3);
	float run = 0.5 + 0.5 * sin(UV.y * 9.0 - TIME * 7.0);
	ALBEDO = c * (0.75 + 0.5 * g);
	EMISSION = c * glow * (0.25 + 0.75 * run);
	ALPHA = a * (mode == 1 ? 0.96 : 0.82);
	ROUGHNESS = 0.9;
	FOG = aerial(wp, CAMERA_POSITION_WORLD);
}
