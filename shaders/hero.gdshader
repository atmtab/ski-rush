shader_type spatial;
render_mode cull_disabled;
// Персонаж: запечённые в Blender цвет, нормали и ORM (затенение, шероховатость, металл) + плетение ткани вблизи.
#include "res://shaders/sky.gdshaderinc"
global uniform vec4 prop_snow;
uniform sampler2D t_color : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D t_normal : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D t_orm : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D weave : repeat_enable, filter_linear_mipmap;
uniform float wind = 0.0;              // 0..1 — ткань трепещет на скорости
uniform vec3 suit : source_color = vec3(1.0);   // чужой цвет куртки у ботов
uniform float suit_k = 0.0;
varying vec4 fog;
varying vec3 wn;
void vertex() {
	float cloth = smoothstep(0.74, 0.79, textureLod(t_orm, UV, 3.0).g);
	vec3 p = VERTEX;
	VERTEX += NORMAL * cloth * wind * 0.0035 * (sin(TIME * 31.0 + p.y * 38.0 + p.x * 17.0) + 0.6 * sin(TIME * 47.0 - p.y * 61.0 + p.z * 29.0));
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	fog = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}
void fragment() {
	vec3 c = texture(t_color, UV).rgb;
	vec3 orm = texture(t_orm, UV).rgb;
	c = mix(c, suit * clamp(c.r / 0.36, 0.0, 1.6), suit_k * smoothstep(0.55, 0.85, (c.r - c.b) / max(c.r, 0.02)) * smoothstep(0.04, 0.12, c.r));
	vec3 nm = texture(t_normal, UV).rgb * 2.0 - 1.0;
	float cloth = smoothstep(0.70, 0.78, orm.g);
	float near = 1.0 - smoothstep(3.0, 9.0, -VERTEX.z);
	vec4 w = texture(weave, UV * 26.0);
	nm.xy += (w.rg - 0.5) * 0.35 * cloth * near;
	c *= mix(1.0, 0.82 + 0.36 * w.b, cloth * near);
	float side = FRONT_FACING ? 1.0 : -1.0;
	vec3 n = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	float ao = orm.r;
	// немного снежной пыли на плечах и рюкзаке
	float k = smoothstep(0.72, 0.98, normalize(wn).y * side + (w.b - 0.5) * 0.5) * cloth * 0.35;
	c = mix(c, prop_snow.rgb, k);
	float metal = orm.b;
	float f0 = mix(orm.g < 0.45 ? 0.045 : 0.0, 0.5, metal);
	vec3 em = vec3(0.0);
	if (f0 > 0.01) {
		vec3 wv = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
		vec3 r = reflect(v, wv);
		vec3 env = orm.g < 0.15 ? sky_color(r, TIME) : sky_soft(r, TIME);
		env = mix(env, prop_snow.rgb * 0.45 * sky_hor.rgb + env * 0.25, smoothstep(0.1, -0.35, r.y));
		float f = fresnel(f0, max(dot(wv, -v), 0.0)) * refl_k * ao;
		em = env * f * mix(vec3(1.0), c * 2.2 + 0.12, metal);
		c *= 1.0 - f * 0.85;
	}
	ALBEDO = c * mix(0.45, 1.0, ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = em;
	NORMAL = n * 1.0;
	ROUGHNESS = orm.g;
	SPECULAR = mix(0.3, 0.8, metal);
	FOG = fog;
}
