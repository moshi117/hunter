shader_type spatial;
render_mode ambient_light_disabled;

uniform vec4 base_tone : source_color = vec4(0.79, 0.72, 0.63, 1.0);
uniform vec4 shadow_tone : source_color = vec4(0.34, 0.39, 0.53, 1.0);
uniform float shadow_cut = 0.48;
uniform float softness = 0.062;
uniform float main_strength = 0.77;
uniform float sheen = 0.02;
uniform float rim_strength = 0.029;

void fragment() {
	float horizon = 0.91 + max(NORMAL.y, 0.0) * 0.09;
	ALBEDO = base_tone.rgb;
	EMISSION = base_tone.rgb * shadow_tone.rgb * horizon * 0.57;
	ROUGHNESS = 0.90;
}

void light() {
	float incidence = max(dot(NORMAL, LIGHT), 0.0);
	float band = smoothstep(shadow_cut - softness, shadow_cut + softness, incidence);
	float diffuse = mix(0.13, 0.95, band);
	vec3 incoming = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += base_tone.rgb * incoming * (diffuse * main_strength * ATTENUATION);
	vec3 half_vector = normalize(LIGHT + VIEW);
	float gleam = smoothstep(0.82, 0.94, max(dot(half_vector, NORMAL), 0.0));
	float rim = smoothstep(0.59, 0.91, 1.0 - max(0.0, dot(NORMAL, VIEW))) * band;
	SPECULAR_LIGHT += incoming * (gleam * sheen + rim * rim_strength) * ATTENUATION;
}
