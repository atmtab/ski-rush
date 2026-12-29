shader_type spatial;
render_mode cull_disabled;
// Ледяные кристаллы: отражение неба по Френелю, трещины внутри, свечение толщи.
#include "res://shaders/sky.gdshaderinc"
global uniform vec4 prop_snow;
uniform sampler2D tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec4 fog;
varying vec3 op;
varying vec3 wn;
void vertex() {
	op = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	fog = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
	// два слоя трещин: на грани и в глубине, со сдвигом по взгляду
	vec4 a = texture(tex, vec2(op.x + op.z * 0.7, op.y * 0.6) * 0.55);
	vec3 q = op + v * 0.35;
	vec4 b = texture(tex, vec2(q.x - q.z * 0.6, q.y * 0.5) * 0.4 + 0.37);
	n = normalize(n + vec3(a.r - 0.5, a.g - 0.5, a.r - a.g) * 0.35);
	float nv = max(dot(n, -v), 0.0);
	float f = fresnel(0.06, nv) * refl_k;
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	vec3 deep = c * vec3(0.30, 0.62, 0.78);
	vec3 col = mix(deep, c, 0.35 + 0.5 * a.b);
	col = mix(col, vec3(0.85, 0.94, 1.0), smoothstep(0.6, 0.95, a.b) * 0.55 + smoothstep(0.62, 0.95, b.b) * 0.3);
	float k = smoothstep(0.45, 0.7, wn.y + (a.b - 0.5) * 0.6);
	col = mix(col, prop_snow.rgb, k * 0.85);
	f *= 1.0 - k;
	ALBEDO = col * (1.0 - f);
	EMISSION = sky_soft(reflect(v, n), TIME) * f + deep * sky_hor.rgb * (0.10 + 0.35 * pow(nv, 2.0)) * (1.0 - k);
	BACKLIGHT = c * 0.4;
	FOG = fog;
	ROUGHNESS = 0.15;
	SPECULAR = 0.6;
}
