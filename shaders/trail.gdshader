shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// След в снегу: продавленная канавка с тёмным дном и светлыми отвалами. UV.x — поперёк, UV.y — вдоль, м.
#include "res://shaders/sky.gdshaderinc"
uniform sampler2D tex : repeat_enable, filter_linear_mipmap;
uniform vec4 tone : source_color = vec4(0.6, 0.7, 0.8, 1.0);
varying vec4 fog;
void vertex() { fog = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); }
void fragment() {
	vec4 t = texture(tex, vec2(UV.x * 0.15, UV.y * 0.55));
	float e = abs(UV.x) + (t.b - 0.5) * 0.35;
	float groove = smoothstep(0.62, 0.40, e);
	float rim = smoothstep(0.55, 0.72, e) * smoothstep(1.0, 0.80, e);
	ALBEDO = mix(tone.rgb * 1.35, tone.rgb * (0.70 + 0.5 * t.b), groove);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(sign(UV.x) * -0.7 * smoothstep(0.30, 0.55, abs(UV.x)) * groove + (t.r - 0.5) * 0.8, 1.0, (t.g - 0.5) * 0.8)), 0.0)).xyz);
	ALPHA = (groove * 0.72 + rim * 0.45) * COLOR.a;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	FOG = fog;
}
