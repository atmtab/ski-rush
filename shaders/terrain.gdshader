shader_type spatial;
#include "res://shaders/tri.gdshaderinc"
#include "res://shaders/sky.gdshaderinc"
uniform vec3 snow : source_color;
uniform vec3 groomed : source_color;
uniform vec3 rock : source_color;
uniform vec3 line : source_color;
uniform float sparkle = 1.0;
uniform sampler2D ground_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ice_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float gloss = 0.2;              // блеск снежной корки
uniform float rock_gloss = 0.1;
uniform float glaze = 0.0;             // доля голого льда
uniform float ground_scale = 0.16;
uniform float ground_k = 1.0;          // контраст рисунка грунта
// Волны Герстнера: xy — направление (x, s), z — волновое число, w — амплитуда.
// Те же числа использует физика (ski_track.gd), менять только там.
uniform vec4 waves[4];
uniform float wave_push[4];
uniform float wave_omega[4];
uniform float wave_t = 0.0;
varying vec3 rest;                     // точка до смещения: текстура движется вместе со снегом
varying vec3 wn;
varying float crest;
varying vec4 fog;                      // воздушная перспектива считается по вершинам: дёшево и гладко

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + 70000) * uvec2(1597334677u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334677u;
	n ^= n >> 15u;
	return float((n * 2246822519u) >> 8u) / 16777216.0;
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	rest = VERTEX;
	wn = NORMAL;
	crest = 0.0;
	float a = UV2.y;                   // 0 — плотный снег, 1 — пухляк
	if (a > 0.001) {
		vec2 p = vec2(VERTEX.x, -VERTEX.z);
		vec2 push = vec2(0.0), slope = vec2(0.0);
		float up = 0.0, squeeze = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 dir = waves[i].xy;
			float k = waves[i].z;
			float ph = k * dot(dir, p) - wave_omega[i] * wave_t;
			float c = cos(ph), s = sin(ph);
			push += dir * wave_push[i] * c;
			up += waves[i].w * s;
			slope += dir * k * waves[i].w * c;
			squeeze += k * wave_push[i] * s;
		}
		slope *= a / max(1.0 - squeeze * a, 0.2);
		VERTEX += vec3(push.x, up, -push.y) * a;
		wn = normalize(vec3(NORMAL.x / NORMAL.y - slope.x, 1.0, NORMAL.z / NORMAL.y + slope.y));
		NORMAL = wn;
		crest = up * a;
	}
	fog = aerial(VERTEX, CAMERA_POSITION_WORLD);
}
void fragment() {
	FOG = fog;
	float d = UV.x, w = UV2.x, soft = UV2.y;
	float dist = -VERTEX.z;
	vec3 rn = normalize(wn);
	float in_t = 1.0 - smoothstep(w - 0.8, w + 0.8, abs(d));
	float packed = in_t * (1.0 - smoothstep(0.05, 0.6, soft));   // укатанный снег
	vec2 q = rest.xz;
	float n = vnoise(q * 0.35) * 0.6 + vnoise(q * 1.7) * 0.4;
	float near = 1.0 - smoothstep(10.0, 45.0, dist);
	float mid = 1.0 - 0.65 * smoothstep(30.0, 140.0, dist);
	float steep = smoothstep(0.72, 0.52, rn.y + (n - 0.5) * 0.2) * (1.0 - in_t);
	vec3 b = tri_weights(rn);
	vec3 rdx = dFdx(rest), rdy = dFdy(rest);

	vec3 bend = vec3(0.0);
	vec3 col = vec3(0.0);
	if (steep < 0.99) {
		vec3 gb = vec3(0.0);
		vec2 t = triplanar(ground_tex, rest * ground_scale, rdx * ground_scale, rdy * ground_scale, b, gb);
		float k = ground_k * mid * mix(1.0, 0.5, packed);
		float cord = 1.0 + (sin(d * 16.0) * 0.045 + sin(UV.y * 0.9 + n * 2.0) * 0.012) * near;
		vec3 loose = snow * (0.88 + 0.16 * n);
		vec3 hard = groomed * cord * (0.95 + 0.08 * n);
		col = mix(loose, hard, packed) * (1.0 + (t.x - 0.5) * 1.3 * k) * mix(1.0, t.y * 1.22, 0.6 * k);
		bend += gb * k * 0.8 * (1.0 - steep);
	}
	if (steep > 0.01) {
		vec3 rb = vec3(0.0);
		const float RS = 0.075;
		vec2 t = triplanar(rock_tex, rest * RS, rdx * RS, rdy * RS, b, rb);
		vec3 rc = rock * (0.4 + 1.15 * t.x) * mix(0.5, 1.12, t.y);
		// снег держится в складках породы
		float edge = smoothstep(0.25, 0.75, steep + (t.x - 0.5) * 0.9);
		col = mix(col, rc, edge);
		bend += rb * edge * 1.1 * mid;
	}
	// пухляк: гребни светятся, ложбины уходят в тень
	col *= 1.0 + clamp(crest * 0.42, -0.24, 0.16);

	// край трассы: краска из баллона — пятнами, с рваными краями и неровным нажимом
	float ln = 0.0;
	if (abs(abs(d) - w) < 0.6) {
		float grit = vnoise(q * 9.0) * 0.55 + vnoise(q * 31.0) * 0.45 * near + 0.22 * (1.0 - near);
		ln = smoothstep(0.30, 0.02, abs(abs(d) - w - (vnoise(q * 0.8) - 0.5) * 0.22));
		ln *= smoothstep(0.30, 0.42, abs(fract(UV.y / 7.0) - 0.5) + 0.12 * vnoise(q * 1.3));
		ln = smoothstep(0.25, 0.85, ln * (0.55 + grit)) * 0.8;
	}
	col = mix(col, col * 0.3 + line * 0.55, ln);
	// утрируем наклоны относительно общего уклона, чтобы бугры и борта читались на снегу
	vec3 ex = normalize(vec3(rn.x * 1.9, rn.y, -0.28 + (rn.z + 0.28) * 2.2));
	vec3 nn = normalize(mix(rn, ex, 0.4 + 0.6 * in_t) + bend);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	col *= 1.0 + clamp((rn.z + 0.28) * 0.9, -0.22, 0.12) * in_t;

	// отражение неба: у снега мягкое, у голого льда зеркальное
	vec3 view = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
	vec3 refl = vec3(0.0);
	if (refl_k > 0.0) {
		vec3 sn = normalize(mix(rn, nn, 0.45));
		float fs = fresnel(0.03, dot(sn, -view)) * mix(gloss, rock_gloss, steep) * (1.0 - 0.6 * soft) * refl_k;
		refl = sky_soft(reflect(view, sn), TIME) * fs;
		col *= 1.0 - fs;
		float ice = 0.0;
		if (glaze > 0.0) {
			float m = vnoise(q * 0.075) * 0.7 + vnoise(q * 0.21 + 40.0) * 0.3;
			ice = smoothstep(1.0 - glaze, 1.06 - glaze, m) * (1.0 - steep) * (1.0 - smoothstep(0.0, 0.3, soft));
		}
		if (ice > 0.01) {
			vec4 t = textureGrad(ice_tex, rest.xz * 0.11, rdx.xz * 0.11, rdy.xz * 0.11);
			vec3 in_ = normalize(rn + vec3(t.r - 0.5, 0.0, t.g - 0.5) * 0.14 * mid);
			float fi = fresnel(0.05, dot(in_, -view)) * refl_k;
			vec3 body = mix(rock * 0.55, groomed * 0.8, t.b);
			body = mix(body, vec3(0.9, 0.97, 1.0), smoothstep(0.62, 0.9, t.b) * 0.6);
			col = mix(col, body * (1.0 - fi), ice * (1.0 - ln));
			refl = mix(refl, sky_color(reflect(view, in_), TIME) * fi, ice);
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.88;
	SPECULAR = 0.2;
	vec2 cell = q * 30.0;
	float sp = hash(floor(cell) + floor(VIEW.xy * 6.0));
	vec2 dot_c = 0.3 + 0.4 * vec2(hash(floor(cell) + 17.0), hash(floor(cell) + 43.0));
	float px = length(fwidth(cell));
	float grain = smoothstep(0.13 + px * 0.6, 0.02, length(fract(cell) - dot_c)) * clamp(1.6 - px, 0.0, 1.0);
	float thr = mix(0.9975, 0.994, soft);
	EMISSION = vec3(step(thr, sp) * grain * 1.6 * sparkle * (1.0 - smoothstep(5.0, 16.0, dist)) * 0.9) * (1.0 - steep) + refl;
}
