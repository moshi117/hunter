shader_type spatial;
render_mode ambient_light_disabled;

uniform vec4 base_tone : source_color = vec4(1.0);
uniform vec4 shadow_tone : source_color = vec4(0.68, 0.72, 0.82, 1.0);
uniform sampler2D pigment_map : source_color, hint_default_white, filter_linear_mipmap;
uniform bool recolor_pattern = false;
uniform float shadow_cut = 0.43;
uniform float softness = 0.08;

void fragment() {
	vec3 pattern = texture(pigment_map, UV).rgb;
	float tone = dot(pattern, vec3(0.2126, 0.7152, 0.0722));
	ALBEDO = base_tone.rgb * pattern;
	if (recolor_pattern) {
		ALBEDO = base_tone.rgb * (0.73 + tone * 0.43);
	}
	EMISSION = ALBEDO * shadow_tone.rgb * 0.53;
	ROUGHNESS = 0.91;
}

void light() {
	float band = smoothstep(shadow_cut - softness, shadow_cut + softness, max(dot(NORMAL, LIGHT), 0.0));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR / PI * mix(0.22, 0.88, band) * ATTENUATION;
}
