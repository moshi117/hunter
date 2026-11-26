shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.36, 0.68, 0.42, 1.0);
uniform vec4 sunlit_color : source_color = vec4(0.62, 0.88, 0.56, 1.0);
uniform float wind_strength = 0.09;
uniform float wind_speed = 1.65;
uniform sampler2D canopy_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_canopy_tex = false;

varying vec3 wpos;
varying float height_factor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	height_factor = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	float sway = sin(TIME * wind_speed + wpos.x * 0.45 + wpos.z * 0.35) * wind_strength * height_factor;
	VERTEX.x += sway;
	VERTEX.z += cos(TIME * wind_speed * 0.8 + wpos.z * 0.5) * wind_strength * 0.6 * height_factor;
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float top_glow = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(base_color.rgb, sunlit_color.rgb, clamp(top_glow * 0.65 + fresnel * 0.45, 0.0, 1.0));
	if (use_canopy_tex) {
		vec3 tex_c = texture(canopy_tex, UV * vec2(2.2, 1.6)).rgb;
		col = mix(tex_c * (0.82 + top_glow * 0.24), sunlit_color.rgb, fresnel * 0.24);
	}
	ALBEDO = col;
	ROUGHNESS = 0.68;
	SPECULAR = 0.18;
	EMISSION = col * (0.06 + fresnel * 0.12);
}
