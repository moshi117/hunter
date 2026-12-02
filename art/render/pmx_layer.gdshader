shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, specular_disabled;

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 pigment : source_color = vec4(1.0);
uniform bool textured = true;
uniform bool double_sided = false;
uniform bool hidden_layer = false;

void fragment() {
	if (hidden_layer || IN_SHADOW_PASS || (!double_sided && !FRONT_FACING)) {
		discard;
	}
	vec4 color = pigment * (textured ? texture(color_map, UV) : vec4(1.0));
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ROUGHNESS = 0.96;
}
