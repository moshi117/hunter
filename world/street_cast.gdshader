shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;

uniform vec4 pigment : source_color = vec4(1.0);
instance uniform float character_ambient : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	ALBEDO = COLOR.rgb * pigment.rgb;
	float fill_band = smoothstep(0.27, 0.50, dot(NORMAL, normalize(vec3(-0.31, 0.40, 0.86))));
	EMISSION = ALBEDO * mix(vec3(0.19, 0.22, 0.29), vec3(0.34, 0.35, 0.39), fill_band) * character_ambient;
	ROUGHNESS = 0.88;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float band = smoothstep(0.38, 0.54, facing);
	float rim = smoothstep(0.65, 1.0, facing) * 0.13;
	vec3 shade = mix(vec3(0.16, 0.19, 0.27), vec3(0.73, 0.71, 0.69), band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * (shade + rim) * (1.0 / PI);
}
