shader_type spatial;
// Камни: трипланарная скала в координатах модели (текстура катится вместе с валуном).
#include "res://shaders/tri.gdshaderinc"
#include "res://shaders/sky.gdshaderinc"
uniform sampler2D tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float scale = 0.3;
varying vec3 op;
varying vec3 on;
varying vec4 fog;
void vertex() { op = VERTEX * scale; on = NORMAL; fog = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); }
void fragment() {
	vec3 bend = vec3(0.0);
	vec2 t = triplanar(tex, op, dFdx(op), dFdy(op), tri_weights(normalize(on)), bend);
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c * (0.45 + 1.1 * t.x) * mix(0.55, 1.1, t.y);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bend, 0.0)).xyz * 0.9);
	FOG = fog;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
