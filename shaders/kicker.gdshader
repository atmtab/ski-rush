shader_type spatial;
render_mode cull_disabled;
// Снежный трамплин: тот же грунт, что на трассе, вельвет от ратрака и распылённая краска.
// COLOR.rgb — основа, COLOR.a — сколько краски; UV — метры поперёк и вдоль.
#include "res://shaders/tri.gdshaderinc"
#include "res://shaders/sky.gdshaderinc"
uniform sampler2D ground_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 line : source_color;
uniform float scale = 0.3;
varying vec3 wp;
varying vec3 wn;
varying vec4 fog;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
	fog = aerial(wp, CAMERA_POSITION_WORLD);
}
void fragment() {
	vec3 bend = vec3(0.0), fine = vec3(0.0);
	vec3 n = normalize(wn), p = wp * scale, q = wp * scale * 4.3;
	vec3 b = tri_weights(n);
	vec2 t = triplanar(ground_tex, p, dFdx(p), dFdy(p), b, bend);
	vec2 g = triplanar(ground_tex, q, dFdx(q), dFdy(q), b, fine);
	float near = 1.0 - smoothstep(12.0, 40.0, -VERTEX.z);
	float cord = sin(UV.x * 16.0) * near * step(0.6, n.y);
	vec3 c = COLOR.rgb * (0.95 + (t.x - 0.5) * 0.9 + (g.x - 0.5) * 0.55 * near + cord * 0.05) * mix(1.0, t.y * 1.2, 0.5);
	float k = smoothstep(0.30, 0.62, COLOR.a + (g.x - 0.5) * 1.6 * near + (t.x - 0.5) * 0.5);
	c = mix(c, c * 0.25 + line * 0.7, k * 0.8);
	ALBEDO = c;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bend * 0.6 + fine * 0.35 * near + vec3(cord * 0.10, 0.0, 0.0)), 0.0)).xyz);
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	FOG = fog;
}
