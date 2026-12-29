shader_type particles;
// Всплески: искры монет, конфетти, осколки, лавовые фонтаны. Отскакивают от склона.
#include "res://shaders/ground.gdshaderinc"
uniform vec3 base_vel;
uniform float power = 6.0;
uniform float up = 4.0;
uniform float grav = 14.0;
uniform float bounce = 0.4;
uniform float drag = 0.6;
uniform float area = 0.2;
uniform vec2 size = vec2(0.05, 0.12);
uniform vec4 c0 = vec4(1.0);
uniform vec4 c1 = vec4(1.0);
uniform float rainbow = 0.0;
void start() {
	uint k = uint(INDEX) * 11u + uint(RANDOM_SEED) + uint(NUMBER) * 977u;
	vec3 r = vec3(rnd(k), rnd(k + 1u), rnd(k + 2u)) * 2.0 - 1.0;
	float w = rnd(k + 3u);
	vec3 p = EMISSION_TRANSFORM[3].xyz + r.zxy * vec3(area, area * 0.3, area);
	CUSTOM = vec4(w, rnd(k + 4u), 0.0, 0.0);
	TRANSFORM = at_scale(p, vec2(mix(size.x, size.y, w)));
	VELOCITY = base_vel + normalize(r + vec3(0.001)) * power * (0.35 + 0.65 * CUSTOM.y) + vec3(0.0, up * (0.6 + 0.6 * w), 0.0);
	vec3 hue = clamp(abs(fract(CUSTOM.y + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	COLOR = vec4(mix(mix(c0.rgb, c1.rgb, w), hue * 0.9 + 0.1, rainbow), 1.0);
}
void process() {
	CUSTOM.z += DELTA / LIFETIME;
	float t = clamp(CUSTOM.z, 0.0, 1.0);
	VELOCITY.y -= grav * DELTA;
	VELOCITY *= 1.0 - clamp(drag * DELTA, 0.0, 0.9);
	vec3 p = TRANSFORM[3].xyz;
	float h = ground_at(p) + 0.04;
	if (p.y < h && VELOCITY.y < 0.0) {
		p.y = h;
		VELOCITY.y *= -bounce;
		VELOCITY.xz *= 0.75;
	}
	float flip = mix(1.0, 0.25 + 0.75 * abs(sin(TIME * 11.0 + CUSTOM.y * 30.0)), rainbow);
	float sz = mix(size.x, size.y, CUSTOM.x) * (1.0 - 0.5 * t);
	TRANSFORM = at_scale(p, vec2(sz, sz * flip));
	COLOR.a = 1.0 - smoothstep(0.6, 1.0, t);
}
