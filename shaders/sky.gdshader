shader_type sky;
#include "res://shaders/sky.gdshaderinc"
void sky() {
	COLOR = sky_color(EYEDIR, TIME);
}
