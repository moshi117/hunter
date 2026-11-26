shader_type spatial;
render_mode cull_disabled;

instance uniform float breeze_phase = 0.0;
varying float pleats;

void vertex() {
	float hem = smoothstep(0.0, 0.88, UV.y);
	float fold = sin(UV.x * 28.2743);
	float breeze = TIME * 1.65 + breeze_phase;
	VERTEX.z += 0.045 * fold + hem * (0.055 + 0.046 * sin(breeze - UV.x * 2.4));
	VERTEX.x += hem * 0.105 * sin(breeze * 0.66);
	VERTEX.y += hem * 0.02 * cos(breeze + UV.x * 4.0);
	pleats = fold;
}

void fragment() {
	ALBEDO = mix(vec3(0.66, 0.76, 0.78), vec3(0.98, 0.94, 0.83), 0.55 + pleats * 0.32);
	ROUGHNESS = 0.91;
}
