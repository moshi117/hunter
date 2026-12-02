shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
stencil_mode write, compare_always, 87;

void vertex() {
	// Forward+ 会丢弃深度完全相同的像素，标记轻微前移以覆盖本发片。
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.z += clip.w * 0.000004;
	POSITION = clip;
}

void fragment() {
	ALPHA = 0.0;
}
