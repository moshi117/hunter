shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, specular_disabled;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.76;
	vec3 cavity = mix(vec3(0.31, 0.32, 0.37), vec3(0.46, 0.46, 0.44), smoothstep(-0.2, 0.8, NORMAL.y));
	EMISSION = COLOR.rgb * cavity;
}

void light() {
	float incidence = max(dot(NORMAL, LIGHT), 0.0);
	float band = smoothstep(0.21, 0.47, incidence);
	float strength = mix(0.27, 0.83, band) * ATTENUATION;
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * (strength / PI);
}
