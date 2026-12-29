// Трипланарная выборка: проекции по трём осям, смешанные по нормали.
// Текстура: RG — наклон, B — яркость, A — затенение впадин.
// Производные передаются явно, поэтому ненужные проекции можно пропускать без артефактов.
vec3 tri_weights(vec3 n) {
	vec3 b = pow(abs(n), vec3(4.0));
	return b / (b.x + b.y + b.z);
}
vec2 triplanar(sampler2D tex, vec3 p, vec3 dx, vec3 dy, vec3 b, inout vec3 bend) {
	vec2 tone = vec2(0.0);
	if (b.x > 0.02) {
		vec4 t = textureGrad(tex, p.zy, dx.zy, dy.zy);
		tone += t.ba * b.x;
		bend += vec3(0.0, t.g - 0.5, t.r - 0.5) * b.x * 2.0;
	}
	if (b.y > 0.02) {
		vec4 t = textureGrad(tex, p.xz, dx.xz, dy.xz);
		tone += t.ba * b.y;
		bend += vec3(t.r - 0.5, 0.0, t.g - 0.5) * b.y * 2.0;
	}
	if (b.z > 0.02) {
		vec4 t = textureGrad(tex, p.xy, dx.xy, dy.xy);
		tone += t.ba * b.z;
		bend += vec3(t.r - 0.5, t.g - 0.5, 0.0) * b.z * 2.0;
	}
	return tone;
}
