shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float clock_s;
uniform float seed;
uniform float intensity : hint_range(0.0, 1.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(147.2, 81.53))) * 41372.64);
}

float moving_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i), hash21(i+vec2(1,0)), f.x),
		mix(hash21(i+vec2(0,1)), hash21(i+vec2(1,1)), f.x), f.y);
}

void fragment() {
	float y = 1.0 - UV.y;
	vec2 n = vec2(UV.x * 6.0 + seed * 9.3, y * 5.4 - clock_s * 7.0);
	float flow = moving_noise(n);
	float curl = moving_noise(n * 1.86 + vec2(2.8, y * 2.1));
	float x = (UV.x - 0.5) * 2.0;
	x += (flow - 0.5) * 0.40 * smoothstep(0.05, 0.7, y);
	float profile = mix(0.79, 0.07, pow(y, 0.82)) + (curl - 0.48) * 0.38;
	float tongue = profile - abs(x);
	tongue += (flow - 0.45) * 0.22;
	float shape = smoothstep(-0.10, 0.08, tongue) * (1.0 - smoothstep(0.62, 0.995, y));
	shape *= smoothstep(0.0, 0.09, y) * smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x));
	float core = smoothstep(0.07, 0.63, tongue) * (1.0 - smoothstep(0.05, 0.72, y));
	vec3 red = vec3(1.70, 0.025, 0.008);
	vec3 amber = vec3(2.1, 0.36, 0.025);
	vec3 yellow = vec3(2.4, 1.02, 0.12);
	ALBEDO = mix(mix(red, amber, core), yellow, core * core * 0.52);
	ALPHA = shape * intensity;
}
