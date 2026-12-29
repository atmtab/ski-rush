shader_type particles;
// Снег из-под кантов: облако мелкой пыли и тяжёлые комья, падающие на склон.
#include "res://shaders/ground.gdshaderinc"
uniform vec3 push;                     // куда бросает снег
uniform vec3 body_vel;                 // скорость лыжника: размазывает рождение между кадрами
uniform vec4 tint = vec4(1.0);
uniform float soft = 0.0;
void start() {
	uint k = uint(INDEX) * 11u + uint(RANDOM_SEED) + uint(NUMBER) * 131u;
	vec3 r = vec3(rnd(k), rnd(k + 1u), rnd(k + 2u)) * 2.0 - 1.0;
	float w = rnd(k + 3u);
	CUSTOM = vec4(w, rnd(k + 4u), 0.0, 0.0);
	vec3 p = EMISSION_TRANSFORM[3].xyz + EMISSION_TRANSFORM[0].xyz * r.x * 0.35 + EMISSION_TRANSFORM[2].xyz * r.z * 0.6;
	p -= body_vel * rnd(k + 5u) * 0.02;
	bool dust = w < 0.55;
	TRANSFORM = at_scale(p, vec2(dust ? 0.22 + 0.3 * CUSTOM.y : 0.05 + 0.08 * CUSTOM.y));
	VELOCITY = push * (dust ? 0.45 : 1.0) * (0.55 + 0.7 * CUSTOM.y) + r * vec3(1.5, 1.2, 1.5) + vec3(0.0, 1.0, 0.0);
	COLOR = tint;
}
void process() {
	bool dust = CUSTOM.x < 0.55;
	CUSTOM.z += DELTA / LIFETIME;
	float t = clamp(CUSTOM.z, 0.0, 1.0);
	VELOCITY.y -= (dust ? 2.2 : 15.0) * DELTA;
	VELOCITY *= 1.0 - clamp((dust ? 2.4 : 0.5) * DELTA, 0.0, 0.9);
	vec3 p = TRANSFORM[3].xyz;
	float h = ground_at(p) + (dust ? 0.12 : 0.03);
	if (p.y < h) {
		p.y = h;
		VELOCITY.y = abs(VELOCITY.y) * (dust ? 0.1 : 0.25);
		VELOCITY.xz *= 0.6;
	}
	float sz = dust ? (0.22 + 0.3 * CUSTOM.y) * (1.0 + t * (2.2 + 2.0 * soft)) : 0.05 + 0.08 * CUSTOM.y;
	TRANSFORM = at_scale(p, vec2(sz));
	COLOR = vec4(tint.rgb, tint.a * (dust ? 0.42 * (1.0 - t) * smoothstep(0.0, 0.08, t) : 1.0 - t * t));
}
