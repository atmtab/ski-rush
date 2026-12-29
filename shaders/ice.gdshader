shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Ледяное пятно на трассе: прозрачное в упор, зеркальное под острым углом.
#include "res://shaders/sky.gdshaderinc"
uniform sampler2D tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 t = texture(tex, wp.xz * 0.14);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz);
	n = normalize((n.y < 0.0 ? -n : n) + vec3(t.r - 0.5, 0.0, t.g - 0.5) * 0.16);
	vec3 v = normalize(wp - CAMERA_POSITION_WORLD);
	float f = fresnel(0.06, dot(n, -v)) * refl_k;
	vec3 deep = mix(vec3(0.05, 0.22, 0.36), vec3(0.22, 0.52, 0.68), t.b);
	deep = mix(deep, vec3(0.85, 0.95, 1.0), smoothstep(0.62, 0.9, t.b) * 0.7);   // трещины
	vec2 e = min(UV, 1.0 - UV) * vec2(9.0, 14.0);
	float edge = smoothstep(0.0, 1.0, min(e.x, e.y) - (t.b - 0.4) * 0.6);
	ALBEDO = deep * (1.0 - f);
	EMISSION = sky_color(reflect(v, n), TIME) * f;
	FOG = aerial(wp, CAMERA_POSITION_WORLD);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	ALPHA = edge * mix(0.8, 1.0, f);
}
