shader_type particles;
// Снег, листья, песок, искры: постоянный рой в коробке вокруг камеры. Частица, вышедшая
// за край, появляется с другой стороны; у земли гаснет по карте высот.
#include "res://shaders/ground.gdshaderinc"
uniform vec3 center;
uniform vec3 ext = vec3(26.0, 14.0, 32.0);
uniform vec3 wind;
uniform float swirl = 1.0;
uniform vec2 size = vec2(0.06, 0.16);
uniform vec4 tint = vec4(1.0);
uniform float flicker = 0.0;
void start() {
	uint k = uint(INDEX) * 7u + 13u;
	vec3 r = vec3(rnd(k), rnd(k + 1u), rnd(k + 2u));
	CUSTOM = vec4(r, rnd(k + 3u));
	TRANSFORM = at_scale(center + (r * 2.0 - 1.0) * ext, vec2(mix(size.x, size.y, CUSTOM.w)));
	COLOR = tint;
}
void process() {
	vec3 p = TRANSFORM[3].xyz;
	vec3 q = p * 0.22 + CUSTOM.xyz * 3.0;
	vec3 curl = vec3(sin(q.y * 1.7 + TIME * 0.9) + cos(q.z * 1.3), sin(q.z * 1.9 + TIME * 0.7) * 0.6, cos(q.x * 1.5 - TIME * 0.8) + sin(q.y * 1.1));
	float gust = 0.75 + 0.45 * sin(TIME * 0.6 + p.x * 0.04) * sin(TIME * 0.23);
	VELOCITY = wind * (0.65 + 0.7 * CUSTOM.w) * gust + curl * swirl;
	vec3 o = p - center + ext;
	p = center - ext + mod(o, ext * 2.0);
	TRANSFORM[3].xyz = p;
	float h = p.y - ground_at(p);
	COLOR = tint;
	COLOR.a *= smoothstep(0.02, 0.5, h) * mix(1.0, 0.5 + 0.5 * sin(TIME * (6.0 + 9.0 * CUSTOM.x) + CUSTOM.y * 40.0), flicker);
}
