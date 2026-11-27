shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 glass_tint : source_color = vec4(0.38, 0.66, 0.78, 1.0);
uniform vec4 frame_color : source_color = vec4(0.76, 0.84, 0.88, 1.0);
uniform vec4 room_glow : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform float night_glow : hint_range(0.0, 2.0) = 0.18;
uniform vec2 grid_scale = vec2(0.45, 0.32);
uniform sampler2D facade_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_roughness : filter_linear_mipmap, repeat_enable;
uniform bool use_facade_tex = false;

varying vec3 wpos;
varying vec3 wnorm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Triplanar architectural wall UVs (horizontal along facade, vertical in world Y)
	float horiz = abs(wnorm.x) > 0.5 ? wpos.z : wpos.x;
	vec2 uv_wall = vec2(horiz * grid_scale.x, wpos.y * grid_scale.y);
	vec2 cell = floor(uv_wall);
	vec2 f = fract(uv_wall);

	// Aluminum mullions & floor spandrel beams
	float v_frame = step(0.90, f.x) + step(f.x, 0.08);
	float h_frame = step(0.84, f.y) + step(f.y, 0.14);
	float is_frame = clamp(v_frame + h_frame, 0.0, 1.0);

	// Subtle per-room variation & sky reflection
	float rnd = hash21(cell);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.6);
	vec3 sky_refl = mix(vec3(0.55, 0.78, 0.95), vec3(0.95, 0.97, 1.0), fresnel);

	vec3 pane = mix(glass_tint.rgb * (0.78 + rnd * 0.34), sky_refl, 0.36 + fresnel * 0.48);
	float lit_room = step(0.52, rnd) * (1.0 - is_frame);
	vec3 col = mix(pane, frame_color.rgb, is_frame);
	if (use_facade_tex) {
		vec2 tex_uv = vec2(horiz * 0.095, -wpos.y * 0.085);
		vec3 tex_col = texture(facade_tex, tex_uv).rgb;
		vec3 tint = mix(vec3(0.95, 0.99, 1.0), glass_tint.rgb * vec3(1.02, 1.07, 1.05), clamp(night_glow * 0.49, 0.06, 0.69));
		vec3 tinted_tex = tex_col * tint;
		col = mix(tinted_tex, sky_refl, fresnel * 0.22);
		ALBEDO = col;
		ROUGHNESS = 0.22;
		vec3 eye_delta = wpos - CAMERA_POSITION_WORLD;
		float local_detail = 1.0 - smoothstep(4096.0, 8100.0, dot(eye_delta, eye_delta));
		if (local_detail > 0.0) {
			NORMAL_MAP = texture(facade_normal, tex_uv).rgb;
			NORMAL_MAP_DEPTH = local_detail * 0.23;
			ROUGHNESS = mix(0.22, mix(0.15, 0.41, texture(facade_roughness, tex_uv).r), local_detail);
		}
		METALLIC = 0.22;
		SPECULAR = 0.78;
		EMISSION = room_glow.rgb * lit_room * night_glow * 0.85;
	} else {
		ALBEDO = col;
		ROUGHNESS = mix(0.11, 0.48, is_frame);
		METALLIC = mix(0.32, 0.25, is_frame);
		SPECULAR = mix(0.85, 0.45, is_frame);
		EMISSION = room_glow.rgb * lit_room * night_glow * (0.65 + 0.35 * f.y);
	}
}
