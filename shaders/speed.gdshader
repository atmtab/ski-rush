shader_type canvas_item;
uniform float amount = 0.0;
uniform float frost = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
float hash(float p) { return fract(sin(p * 127.1) * 43758.5453); }
void fragment() {
	vec2 p = UV - vec2(0.5, 0.45);
	float a = atan(p.y, p.x) * 28.0;
	float r = length(p * vec2(1.25, 1.0));
	float id = floor(a);
	float t = fract(TIME * (2.2 + hash(id)) + hash(id + 9.0));
	float ln = smoothstep(0.5, 0.0, abs(fract(a) - 0.5) * 3.2) * step(0.62, hash(id + floor(TIME * 7.0)));
	float s = ln * smoothstep(0.34, 0.75, r) * smoothstep(0.0, 0.4, t) * amount;
	float v = smoothstep(0.38, 0.8, r) * frost;
	COLOR = vec4(tint.rgb, clamp(s * 0.4 + v, 0.0, 0.95));
}
