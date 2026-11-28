shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float age : hint_range(0.0, 1.0);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	float teeth = sin(a * 11.0 + r * 15.0) * 0.33
		+ sin(a * 23.0 - r * 13.0) * 0.20
		+ sin(a * 37.0 + r * 22.0) * 0.12;
	float front = mix(0.08, 1.12, pow(age, 0.57));
	float serrated = front + teeth * min(front, 0.28) - r;
	float ground = smoothstep(0.0, 0.026, serrated);
	float detail = sin(r * 39.0 - age * 9.0 + teeth * 4.3);
	float hot_edge = (1.0 - smoothstep(0.009, 0.086, serrated)) * ground;
	float branch = smoothstep(0.27, 0.47, teeth) * smoothstep(0.16, 0.58, r)
		* (0.42 + 0.58 * smoothstep(-0.4, 0.8, detail));
	float hot = max(hot_edge, branch * 0.79 * ground);
	float afterglow = 1.0 - smoothstep(0.37, 0.99, age);
	vec3 coal = vec3(0.037, 0.009, 0.015);
	vec3 ember = mix(vec3(1.25, 0.052, 0.007), vec3(2.7, 0.65, 0.055), hot * hot);
	ALBEDO = mix(coal, ember, hot * afterglow);
	ALPHA = ground * (0.78 + 0.16 * hot) * (1.0 - smoothstep(0.62, 1.0, age));
}
