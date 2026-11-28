shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D horizon : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D campus_silhouette : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 glass_tint : source_color = vec4(0.82, 0.92, 1.0, 1.0);
uniform float daylight : hint_range(0.0, 1.0) = 0.56;

varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ray = normalize(world_point - CAMERA_POSITION_WORLD);
	vec2 sky_uv = vec2(atan(ray.x, ray.z) / TAU + 0.5, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	vec3 view_color = texture(horizon, sky_uv).rgb;
	float azimuth = fract(sky_uv.x * 1.7 + 0.19);
	float elevation = clamp((sky_uv.y - 0.39) * 5.7, 0.0, 1.0);
	vec4 campus = texture(campus_silhouette, vec2(azimuth, elevation));
	vec3 campus_tint = mix(vec3(0.25, 0.37, 0.56), vec3(0.89, 0.92, 0.90), smoothstep(0.43, 0.57, daylight));
	view_color = mix(view_color, campus.rgb * campus_tint, campus.a * 0.90);
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	vec3 reflected_room = glass_tint.rgb * (0.04 + edge * 0.12);
	ALBEDO = mix(view_color * glass_tint.rgb, reflected_room, edge * 0.38) * (0.39 + daylight);
}
