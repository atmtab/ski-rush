shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://shaders/sky.gdshaderinc"
varying vec4 fog;
void vertex() { fog = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); }
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * 1.7;
	vec4 f = fog;
	FOG = vec4(f.rgb, f.a * 0.7);      // огни пробивают дымку дальше
}
