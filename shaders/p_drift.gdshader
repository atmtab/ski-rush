shader_type particles;
// Позёмка: струи снега (песка, пепла) стелются по рельефу.
#include "res://shaders/ground.gdshaderinc"
uniform vec3 center;
uniform vec2 ext = vec2(30.0, 42.0);
uniform vec2 wind = vec2(5.0, -9.0);
uniform vec4 tint = vec4(1.0);
void start() {
	uint k = uint(INDEX) * 5u + 91u;
	CUSTOM = vec4(rnd(k), rnd(k + 1u), rnd(k + 2u), rnd(k + 3u));
	TRANSFORM = at_scale(center + vec3((CUSTOM.x * 2.0 - 1.0) * ext.x, 0.0, (CUSTOM.y * 2.0 - 1.0) * ext.y), vec2(0.1));
	COLOR = vec4(0.0);
}
void process() {
	vec3 p = TRANSFORM[3].xyz;
	p.xz = center.xz - ext + mod(p.xz - center.xz + ext, ext * 2.0);
	float lane = sin(p.x * 0.33 + p.z * 0.05 + TIME * 0.35) + sin(p.x * 0.12 - p.z * 0.09 - TIME * 0.5);
	float gust = smoothstep(0.1, 1.5, lane + 0.5 * sin(TIME * 0.7 + p.z * 0.03));
	vec2 v = wind * (0.6 + 0.8 * CUSTOM.z) * (0.6 + 0.7 * gust) + vec2(sin(p.z * 0.4 + TIME * 2.0 + CUSTOM.w * 6.0) * 1.6, 0.0);
	float h = ground_at(p);
	float hop = 0.06 + 0.55 * CUSTOM.w * CUSTOM.w * abs(sin(TIME * (1.5 + 2.0 * CUSTOM.z) + CUSTOM.x * 20.0));
	float ahead = ground_at(p + vec3(v.x, 0.0, v.y) * 0.12);
	VELOCITY = vec3(v.x, (ahead - h) / 0.12, v.y);
	p.y = h + hop;
	vec2 sz = vec2(0.12 + 0.26 * CUSTOM.z, 0.9 + 2.0 * CUSTOM.y);
	TRANSFORM = at_scale(p, sz);
	COLOR = vec4(tint.rgb, tint.a * gust * (1.0 - 0.6 * CUSTOM.w));
}
