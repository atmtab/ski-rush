shader_type spatial;
render_mode cull_disabled;
// Обычные предметы: цвет в вершинах + воздушная перспектива.
#include "res://shaders/sky.gdshaderinc"
varying vec4 fog;
void vertex() { fog = aerial((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); }
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.85;
	FOG = fog;
}
