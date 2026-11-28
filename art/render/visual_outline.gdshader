shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float stroke_pixels : hint_range(0.0, 2.0) = 1.1;
uniform vec4 ink : source_color = vec4(0.15, 0.17, 0.23, 1.0);

void vertex() {
	vec4 view_vertex = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 direction = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec4 point = PROJECTION_MATRIX * view_vertex;
	vec4 probe = PROJECTION_MATRIX * (view_vertex + vec4(direction * 0.01, 0.0));
	if (point.w > 0.02 && probe.w > 0.02) {
		vec2 pixel_direction = (probe.xy / probe.w - point.xy / point.w) * VIEWPORT_SIZE;
		pixel_direction *= inversesqrt(max(dot(pixel_direction, pixel_direction), 0.00001));
		// 全身镜头留细线，远景淡到亚像素，避免黑边压过发梢和衣角。
		float width = stroke_pixels * mix(1.0, 0.28, smoothstep(3.8, 14.0, -view_vertex.z));
		point.xy += pixel_direction * (2.0 * width / VIEWPORT_SIZE) * point.w;
	}
	POSITION = point;
}

void fragment() {
	ALBEDO = ink.rgb;
}
