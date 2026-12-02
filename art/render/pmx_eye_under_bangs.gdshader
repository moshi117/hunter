shader_type spatial;
render_mode unshaded, blend_mix, depth_test_inverted, depth_draw_never, cull_back, shadows_disabled;
stencil_mode read, compare_equal, 87;

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 pigment : source_color = vec4(1.0);
uniform float veil : hint_range(0.0, 1.0) = 0.20;

void fragment() {
	vec4 texel = texture(color_map, UV);
	float scene_z = texture(scene_depth, SCREEN_UV).r;
	vec4 occluder = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_z, 1.0);
	float distance_behind = occluder.z / occluder.w - VERTEX.z;
	// 只补离虹膜很近的同角色发片。侧脸、墙后和其他遮挡保持正常深度。
	if (distance_behind <= 0.0007 || distance_behind > 0.039 || texel.a < 0.45) {
		discard;
	}
	float front = smoothstep(0.31, 0.78, dot(NORMAL, VIEW));
	ALBEDO = texel.rgb * pigment.rgb;
	ALPHA = veil * texel.a * front * (1.0 - smoothstep(0.024, 0.039, distance_behind));
}
