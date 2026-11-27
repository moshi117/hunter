shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float charge : hint_range(0.0, 1.0);
uniform float impact : hint_range(0.0, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;

float band(float at, float radius, float width) {
	return 1.0 - smoothstep(width, width + 0.004, abs(at - radius));
}

float line_segment(vec2 p, vec2 a, vec2 b, float width) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return 1.0 - smoothstep(width, width + 0.005, length(p - a - ab * t));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float spin = atan(p.y, p.x);
	float ticks = step(0.20, fract((spin + 3.1416) / 6.2832 * 24.0));
	float sectors = step(0.19, fract((spin + 3.1416) / 6.2832 * 8.0));
	float perimeter = band(r, 0.82, 0.012) * sectors + band(r, 0.75, 0.026) * ticks * 0.58;
	float track = band(r, 0.65, 0.010) * 0.63;
	float progress = step(fract((spin + 3.1416) / 6.2832 + 0.25), charge);
	float bezel = band(r, 0.59, 0.015) * progress;
	vec2 q = vec2(abs(p.x), p.y);
	float arrows = line_segment(q, vec2(0.0, 0.15), vec2(0.28, -0.11), 0.025)
		+ line_segment(q, vec2(0.0, 0.35), vec2(0.28, 0.09), 0.025);
	float pulse = band(r, mix(0.12, 0.96, impact), 0.036) * sin(impact * 3.1416);
	float mask = clamp(perimeter * 0.76 + track * 0.5 + bezel + arrows + pulse, 0.0, 1.0);
	ALBEDO = mix(vec3(1.0, 0.042, 0.014), vec3(1.0, 0.56, 0.16), clamp(arrows * 0.37 + bezel * 0.34 + pulse, 0.0, 1.0)) * 1.8;
	ALPHA = mask * fade * smoothstep(0.0, 0.13, charge);
}
