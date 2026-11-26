shader_type spatial;
render_mode cull_disabled;

void vertex() {
	float flutter = sin(TIME * 1.6 + VERTEX.x * 2.6 + VERTEX.z);
	VERTEX.x += flutter * 0.035;
	VERTEX.z += flutter * 0.022;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	BACKLIGHT = COLOR.rgb * 0.24;
	ROUGHNESS = 0.91;
	SPECULAR = 0.19;
}
