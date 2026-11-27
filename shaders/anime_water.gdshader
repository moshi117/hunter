shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.30, 0.80, 0.86, 0.90);
uniform vec4 deep_color : source_color = vec4(0.12, 0.44, 0.62, 0.95);
uniform vec4 foam_color : source_color = vec4(0.88, 0.98, 1.0, 1.0);
uniform float wave_speed = 0.85;
uniform float wave_scale = 2.6;
uniform float sparkle_strength = 0.45;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ripple = sin(world_pos.x * 2.2 + TIME * wave_speed * 2.1) * cos(world_pos.z * 2.0 - TIME * wave_speed * 1.7);
	VERTEX.y += ripple * 0.022;
}

void fragment() {
	vec2 p = world_pos.xz * wave_scale;
	float w1 = sin(p.x * 1.7 + TIME * wave_speed * 1.6) * cos(p.y * 1.5 - TIME * wave_speed * 1.3);
	float w2 = sin((p.x + p.y) * 2.4 - TIME * wave_speed * 2.2) * 0.5;
	float w3 = cos((p.x - p.y) * 3.8 + TIME * wave_speed * 2.9) * 0.25;
	float h = (w1 + w2 + w3) * 0.5 + 0.5;

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, clamp(h * 0.72 + fresnel * 0.55, 0.0, 1.0));

	// Crisp anime sunlit water caustic shimmer
	float sparkle = smoothstep(0.82, 0.96, h) * sparkle_strength;
	col = mix(col, foam_color.rgb, sparkle + fresnel * 0.35);

	ALBEDO = col;
	NORMAL_MAP = texture(ripple_normal, world_pos.xz * 0.084 + TIME * vec2(0.016, -0.009) * wave_speed).rgb;
	NORMAL_MAP_DEPTH = 0.29;
	ROUGHNESS = 0.09;
	METALLIC = 0.14;
	SPECULAR = 0.85;
	EMISSION = col * (0.14 + sparkle * 0.65);
	ALPHA = mix(shallow_color.a, 0.98, fresnel);
}
