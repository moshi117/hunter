shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float stroke_width = 0.0010;
uniform vec4 ink : source_color = vec4(0.10, 0.14, 0.17, 1.0);

void vertex() {
	VERTEX += NORMAL * stroke_width;
}

void fragment() {
	ALBEDO = ink.rgb;
}
