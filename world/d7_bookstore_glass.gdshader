shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

void fragment() {
	float grazing = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float reflection = sin(UV.x * 8.0 - UV.y * 6.5);
	float bands = smoothstep(0.80, 0.99, reflection) * 0.065;
	ALBEDO = vec3(0.36, 0.56, 0.63);
	ROUGHNESS = 0.18;
	SPECULAR = 0.62;
	EMISSION = vec3(0.025, 0.051, 0.061) * (grazing + bands);
	ALPHA = 0.055 + grazing * 0.23 + bands;
}
