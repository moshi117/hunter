shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;

uniform float stroke_pixels : hint_range(0.0, 2.0) = 0.78;
uniform vec4 ink : source_color = vec4(0.18, 0.21, 0.29, 1.0);
uniform sampler2D color_map : filter_linear_mipmap_anisotropic;
uniform float alpha_cut = 0.0;

void vertex() {
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 normal_view = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec4 clip = PROJECTION_MATRIX * view_position;
	vec4 raised = PROJECTION_MATRIX * (view_position + vec4(normal_view * 0.01, 0.0));
	if (clip.w > 0.02 && raised.w > 0.02) {
		vec2 direction = (raised.xy / raised.w - clip.xy / clip.w) * VIEWPORT_SIZE;
		direction *= inversesqrt(max(dot(direction, direction), 0.00001));
		float width = stroke_pixels * mix(1.0, 0.28, smoothstep(3.8, 14.0, -view_position.z));
		clip.xy += direction * (2.0 * width / VIEWPORT_SIZE) * clip.w;
	}
	// Forward+ 反向 Z 下给挤出的反面一点深度余量，避免贴在脸颊或发束正面。
	clip.z -= clip.w * 0.00014;
	POSITION = clip;
}

void fragment() {
	if (IN_SHADOW_PASS || (alpha_cut > 0.0 && texture(color_map, UV).a < alpha_cut)) {
		discard;
	}
	ALBEDO = ink.rgb;
}
