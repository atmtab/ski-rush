shader_type spatial;
render_mode cull_disabled;
// Хвоя, листва, защитная сетка: вырезные карточки. R — тон, G — снег, B — древесина, A — форма.
#include "res://shaders/sky.gdshaderinc"
global uniform vec4 prop_snow;
uniform sampler2D cards : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 vn;
varying float cap;
varying vec4 fog;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = wp.x * 0.7 + wp.z * 0.5;
	VERTEX += vec3(sin(TIME * 1.7 + ph), 0.6 * sin(TIME * 2.9 + ph * 2.0), cos(TIME * 1.3 + ph)) * UV2.x * 0.05;
	vn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cap = UV2.y;
	fog = aerial(wp, CAMERA_POSITION_WORLD);
}
void fragment() {
	vec4 t = texture(cards, UV);
	float lod = textureQueryLod(cards, UV).x;
	// мип-уровни съедают тонкую хвою — вдали порог ниже
	float thr = mix(0.45, 0.16, clamp(lod / 4.0, 0.0, 1.0));
	if (UV.x > 0.5 && UV.y > 0.5) {      // сетка: вместо сплошной ленты — редкий растр
		float g = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		thr = mix(0.45, g * 0.8 + 0.12, clamp(lod - 1.0, 0.0, 1.0));
	}
	if (t.a < thr) discard;
	float top = FRONT_FACING ? 1.0 : 0.0;
	vec3 c = pow(COLOR.rgb, vec3(2.2)) * (0.30 + 1.35 * t.r) * mix(0.62, 1.0, top);
	c = mix(c, vec3(0.055, 0.035, 0.022), t.b * 0.8);
	float s = clamp(t.g * 1.4 * cap + max(cap - 0.55, 0.0) * (t.r - 0.2), 0.0, 1.0) * mix(0.35, 1.0, top);
	c = mix(c, prop_snow.rgb * 0.95, s);
	ALBEDO = c;
	NORMAL = vn;
	BACKLIGHT = c * 0.45;                 // хвоя просвечивает против солнца
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	FOG = fog;
}
