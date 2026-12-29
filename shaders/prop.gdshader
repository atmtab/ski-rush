shader_type spatial;
render_mode cull_disabled;
// Все предметы игры: материал выбирается номером в UV2.x (см. Geo), рисунок — трипланарно
// из массива текстур, сверху ложится снег (песок, пепел) этой горы.
#include "res://shaders/tri.gdshaderinc"
#include "res://shaders/sky.gdshaderinc"
global uniform vec4 prop_snow;
uniform sampler2DArray mats : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool by_uv = false;            // шарф: рисунок по UV, а не по координатам
uniform vec4 tint = vec4(1.0);
//                          ткань кора  дерево металл краска резина снег ржавч вязка скала угли  зерк. лампа кожа  золото
const int LAYER[15] =   {0,    1,    2,    3,    4,    5,    6,    7,    8,    9,    9,    4,    4,    5,    3};
const float SCALE[15] = {3.0,  0.75, 0.9,  1.6,  1.3,  3.5,  0.42, 0.8,  4.5,  0.34, 0.3,  1.0,  1.0,  6.0,  1.5};
const float BUMP[15] =  {0.7,  1.3,  0.8,  0.4,  0.35, 0.5,  0.7,  0.9,  0.9,  1.2,  1.2,  0.05, 0.0,  0.15, 0.4};
const float TONE[15] =  {1.0,  1.6,  1.7,  1.2,  1.0,  1.0,  0.6,  1.7,  1.5,  1.7,  1.7,  0.1,  0.0,  0.3,  0.8};
const float ROUGH[15] = {0.86, 0.95, 0.8,  0.38, 0.42, 0.75, 0.95, 0.7,  0.95, 0.9,  0.9,  0.1,  0.6,  0.6,  0.3};
const float F0[15] =    {0.0,  0.0,  0.01, 0.42, 0.035,0.012,0.0,  0.10, 0.0,  0.0,  0.0,  0.55, 0.0,  0.02, 0.62};
varying vec3 op;
varying vec3 on;
varying vec3 wn;
varying flat int id;
varying float cap;
varying vec4 fog;
void vertex() {
	op = by_uv ? vec3(UV, 0.0) : VERTEX;
	on = by_uv ? vec3(0.0, 0.0, 1.0) : NORMAL;
	id = int(UV2.x + 0.5);
	cap = UV2.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!by_uv && UV.x > 0.0) {
		float ph = wp.x * 1.7 + wp.y * 2.3 + wp.z * 1.1;
		VERTEX += NORMAL * UV.x * (sin(TIME * 7.0 + ph) + 0.5 * sin(TIME * 12.3 + ph * 1.9));
	}
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	fog = aerial(wp, CAMERA_POSITION_WORLD);
}
void fragment() {
	float dist = -VERTEX.z;
	vec3 c = pow(COLOR.rgb, vec3(2.2)) * tint.rgb;
	vec2 t = vec2(0.5, 0.8);
	vec3 bend = vec3(0.0);
	float near = 1.0 - smoothstep(35.0, 70.0, dist);
	if (near > 0.0) {
		vec3 b = tri_weights(normalize(on));
		vec3 p = op * SCALE[id];
		vec3 dx = dFdx(p), dy = dFdy(p);
		float l = float(LAYER[id]);
		vec2 s = vec2(0.0);
		if (b.x > 0.04) { vec4 q = textureGrad(mats, vec3(p.zy, l), dx.zy, dy.zy); s += q.ba * b.x; bend += vec3(0.0, q.g - 0.5, q.r - 0.5) * b.x; }
		if (b.y > 0.04) { vec4 q = textureGrad(mats, vec3(p.xz, l), dx.xz, dy.xz); s += q.ba * b.y; bend += vec3(q.r - 0.5, 0.0, q.g - 0.5) * b.y; }
		if (b.z > 0.04) { vec4 q = textureGrad(mats, vec3(p.xy, l), dx.xy, dy.xy); s += q.ba * b.z; bend += vec3(q.r - 0.5, q.g - 0.5, 0.0) * b.z; }
		t = mix(t, s, near);
		bend *= 2.0 * near;
	}
	float tone = (t.x - 0.5) * TONE[id];
	vec3 col = c * max(1.0 + tone * 1.25, 0.12) * mix(1.0, clamp(t.y * 1.2, 0.0, 1.1), min(TONE[id], 1.0) * 0.75);
	float f0 = F0[id];
	float rough = ROUGH[id];
	vec3 n = NORMAL;
	if (!by_uv) n = normalize(n + (VIEW_MATRIX * MODEL_MATRIX * vec4(bend, 0.0)).xyz * BUMP[id]);
	vec3 em = vec3(0.0);
	if (id == 7) col = mix(col, vec3(0.20, 0.065, 0.022) * (0.6 + t.x), smoothstep(0.52, 0.72, t.x) * 0.85);
	if (id == 10) {                      // раскалённые трещины
		float hot = smoothstep(0.62, 0.40, t.y) * near;
		em = vec3(1.0, 0.17, 0.02) * hot * (2.2 + 0.7 * sin(TIME * 2.0 + op.x * 3.0));
	}
	// снег лежит на том, что смотрит вверх; край неровный
	if (cap > 0.0) {
		float up = normalize(wn).y * (FRONT_FACING ? 1.0 : -1.0) + (t.x - 0.5) * 0.7 + (cap - 1.0);
		float k = smoothstep(0.42, 0.62, up);
		col = mix(col, prop_snow.rgb * (0.88 + 0.25 * (t.x - 0.5)), k);
		rough = mix(rough, 0.95, k);
		f0 *= 1.0 - k;
		em *= 1.0 - k;
		n = normalize(mix(n, NORMAL, k * 0.6));
	}
	if (id == 12) em = c * 2.4;
	if (f0 > 0.0) {
		vec3 w = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
		vec3 r = reflect(v, w);
		float f = fresnel(f0, dot(w, -v)) * mix(0.75, 1.0, t.x) * refl_k;
		vec3 env = id == 11 ? sky_color(r, TIME) : sky_soft(r, TIME);
		env = mix(env, prop_snow.rgb * 0.45 * sky_hor.rgb + env * 0.25, smoothstep(0.1, -0.35, r.y));   // снизу отражается склон
		if (id == 3 || id == 14) env *= mix(0.30, 1.7, smoothstep(-0.25, 0.65, r.y));   // контраст блика
		vec3 metal = id == 3 || id == 11 || id == 14 || id == 7 ? c * 1.5 : vec3(1.0);
		em += env * f * metal;
		col *= 1.0 - f * 0.85;
		if (id == 14) em += c * 0.12;
	}
	ALBEDO = col;
	EMISSION = em;
	NORMAL = n;
	ROUGHNESS = rough;
	SPECULAR = id == 3 || id == 11 || id == 14 ? 0.8 : 0.3;
	FOG = id == 12 ? vec4(fog.rgb, fog.a * 0.7) : fog;
}
