shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D day_sky : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D evening_sky : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D night_sky : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sky_weights = vec3(1.0, 0.0, 0.0);

void fragment() {
	vec2 sky_uv = vec2(UV.x * 0.76 + 0.11 + TIME * 0.0017, UV.y * 0.68 + 0.10);
	vec3 color = vec3(0.0);
	if (sky_weights.x > 0.0) {
		color += texture(day_sky, sky_uv).rgb * sky_weights.x;
	}
	if (sky_weights.y > 0.0) {
		color += texture(evening_sky, sky_uv).rgb * sky_weights.y;
	}
	if (sky_weights.z > 0.0) {
		color += texture(night_sky, sky_uv).rgb * sky_weights.z;
	}
	ALBEDO = color;
}
