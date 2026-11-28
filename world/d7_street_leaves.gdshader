shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform float breeze = 0.70;
uniform float wetness = 0.0;

void vertex() {
	// 每株树有自己的风相位，风力沿冠层向上增加。
	float elevation = smoothstep(3.15, 4.85, VERTEX.y);
	float phase = TIME * 3.25 + dot(MODEL_MATRIX[3].xz, vec2(0.42, 0.69));
	float slow_sway = sin(phase + 0.7 * VERTEX.y);
	float rustle = sin(phase * 2.10 + 0.86 * VERTEX.x - 1.15 * VERTEX.z);
	vec2 movement = vec2(slow_sway + 0.26 * rustle * UV.x, 0.42 * sin(phase + VERTEX.z));
	VERTEX.xz += movement * (0.029 * breeze * elevation);
}

void fragment() {
	ALBEDO = COLOR.rgb * (1.0 - 0.13 * wetness);
	ROUGHNESS = mix(0.94, 0.72, wetness);
	SPECULAR = 0.15;
}
