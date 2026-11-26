shader_type spatial;

uniform vec4 tint : source_color = vec4(0.13, 0.32, 0.39, 1.0);
varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float elevation = smoothstep(0.38, 8.4, world_point.y);
	float sky_reflection = smoothstep(0.34, 0.75, abs(dot(NORMAL, VIEW)));
	float bands = sin(world_point.y * 2.0 + world_point.x * 0.23 + world_point.z * 0.11);
	float glazing = smoothstep(0.24, 0.35, bands) * 0.12;
	vec3 reflection = mix(vec3(0.10, 0.23, 0.27), vec3(0.32, 0.54, 0.68), elevation * 0.63 + 0.19);
	ALBEDO = tint.rgb * (0.85 + elevation * 0.38) + reflection * (0.21 + sky_reflection * 0.12 + glazing);
	EMISSION = reflection * (0.08 + sky_reflection * 0.07 + glazing);
	ROUGHNESS = 0.33;
	METALLIC = 0.21;
}
