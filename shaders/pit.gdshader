shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Трещина / лава: «ложная глубина» — луч взгляда продолжается внутрь ящика.
#include "res://shaders/sky.gdshaderinc"
uniform vec2 size = vec2(6.0, 5.0);
uniform vec3 rim : source_color;
uniform vec3 deep : source_color;
uniform float lava = 0.0;
varying vec3 wp;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(hash(i), hash(i+vec2(1,0)), f.x), mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 half_s = size * 0.5;
	float jag = (vn(wp.xz * 1.1 + 7.0) * 0.7 + vn(wp.xz * 3.3) * 0.35);
	float edge = min(half_s.x - abs(p.x), half_s.y - abs(p.y)) - jag;
	if (edge < 0.0) discard;
	vec3 dir = normalize(wp - CAMERA_POSITION_WORLD);
	vec2 dv = dir.xz / max(-dir.y, 0.05);
	vec2 tt = (sign(dv) * (half_s - 0.4) - p) / (dv + sign(dv) * 1e-4 + 1e-5);
	float depth = max(min(tt.x, tt.y), 0.0);
	float bottom = lava > 0.5 ? 1.2 : 7.0;
	float k = clamp(depth / bottom, 0.0, 1.0);
	float vein = vn(vec2((wp.x + wp.z) * 1.6, depth * 5.0));       // слои на стенке
	vec3 c = mix(rim * mix(0.38, 0.62, vein), deep, lava > 0.5 ? pow(k, 0.38) : pow(clamp(depth / 1.5, 0.0, 1.0), 0.55));
	vec3 em = vec3(0.0);
	if (lava > 0.5) {
		vec2 q = wp.xz + dv * min(depth, bottom);
		float n = vn(q * 0.9 + TIME * 0.25) * 0.6 + vn(q * 2.3 - TIME * 0.35) * 0.4;
		vec3 l = mix(vec3(0.45, 0.02, 0.0), vec3(1.0, 0.62, 0.12), smoothstep(0.35, 0.72, n));
		em = l * (0.5 + 1.3 * k);
		c = mix(c, vec3(0.05), k);
	}
	float r = smoothstep(0.35, 0.0, edge);
	ALBEDO = mix(c, rim, r);
	EMISSION = mix(em, rim * (lava > 0.5 ? vec3(1.2, 0.4, 0.1) : vec3(0.15)), r);
	FOG = aerial(wp, CAMERA_POSITION_WORLD);
	ROUGHNESS = 1.0;
}
