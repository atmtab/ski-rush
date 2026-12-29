// Карта высот трассы вокруг лыжника: R — высота, G — ось трассы. Заполняет scripts/fx.gd.
// Строка — 3 м вдоль спуска (по кругу), столбец — 3 м поперёк от оси.
uniform sampler2D field : filter_nearest, repeat_disable;
const int F_ROWS = 64;
const int F_COLS = 25;
const float F_STEP = 3.0;

float ground_at(vec3 p) {
	float s = -p.z / F_STEP;
	int r0 = int(floor(s));
	int a = ((r0 % F_ROWS) + F_ROWS) % F_ROWS;
	int b = (a + 1) % F_ROWS;
	float t = fract(s);
	float axis = mix(texelFetch(field, ivec2(0, a), 0).g, texelFetch(field, ivec2(0, b), 0).g, t);
	float d = clamp((p.x - axis) / F_STEP + float(F_COLS / 2), 0.0, float(F_COLS) - 1.001);
	int c = int(d);
	float u = fract(d);
	float ha = mix(texelFetch(field, ivec2(c, a), 0).r, texelFetch(field, ivec2(c + 1, a), 0).r, u);
	float hb = mix(texelFetch(field, ivec2(c, b), 0).r, texelFetch(field, ivec2(c + 1, b), 0).r, u);
	return mix(ha, hb, t);
}
float rnd(uint n) {
	n = (n ^ 61u) ^ (n >> 16u);
	n *= 9u;
	n ^= n >> 4u;
	n *= 0x27d4eb2du;
	n ^= n >> 15u;
	return float(n >> 8u) / 16777216.0;
}
mat4 at_scale(vec3 p, vec2 sz) {
	return mat4(vec4(sz.x, 0.0, 0.0, 0.0), vec4(0.0, sz.y, 0.0, 0.0), vec4(0.0, 0.0, sz.x, 0.0), vec4(p, 1.0));
}
