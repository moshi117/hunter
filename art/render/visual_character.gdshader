shader_type spatial;
render_mode ambient_light_disabled, cull_back;

uniform vec4 pigment : source_color = vec4(1.0);
uniform vec4 shade_tint : source_color = vec4(0.56, 0.60, 0.73, 1.0);
uniform vec4 strand_tint : source_color = vec4(0.37, 0.43, 0.59, 1.0);
uniform sampler2D pigment_map : source_color, filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform int surface_kind = 0; // 通用、脸部、发束、布料、眼睛。
uniform float light_cut = 0.41;
uniform float edge_softness = 0.045;
uniform float strand_strength = 0.43;

instance uniform vec3 head_forward = vec3(0.0, 0.0, 1.0);
instance uniform vec3 head_right = vec3(1.0, 0.0, 0.0);
instance uniform vec3 head_center = vec3(0.0, 1.69, 0.0);
varying float cheek;
varying vec3 hair_across;

float strand_mask(vec2 uv) {
	float center = 0.48 + 0.085 * (1.0 - pow(abs(uv.x * 2.0 - 1.0), 2.0));
	float band = 1.0 - smoothstep(0.022, 0.087, abs(uv.y - center));
	return band * smoothstep(0.0, 0.12, uv.x) * (1.0 - smoothstep(0.87, 1.0, uv.x));
}

void vertex() {
	// 以头骨朝向定义脸颊平面，让转头时明暗不会黏在屏幕上。
	vec3 world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cheek = clamp(dot(world_vertex - head_center, head_right) / 0.069, -1.0, 1.0);
}

void fragment() {
	vec3 base = pigment.rgb;
	if (textured) {
		base *= texture(pigment_map, UV).rgb;
	}
	ALBEDO = base;
	hair_across = BINORMAL;
	ROUGHNESS = 0.92;
	SPECULAR = 0.18;
	vec3 shade = mix(base * shade_tint.rgb, base, 0.38);
	EMISSION = shade * (surface_kind == 1 ? 0.66 : 0.47);
	if (surface_kind == 2) {
		EMISSION += strand_tint.rgb * strand_mask(UV) * 0.085;
	}
	if (surface_kind == 4) {
		EMISSION = base * 0.56;
	}
}

void light() {
	float incidence = dot(NORMAL, LIGHT);
	float attenuation = ATTENUATION;
	if (surface_kind == 1 && LIGHT_IS_DIRECTIONAL) {
		vec3 world_light = normalize(mat3(INV_VIEW_MATRIX) * LIGHT);
		float face_plane = 0.29 + 0.65 * dot(world_light, head_forward)
			+ 0.52 * dot(world_light, head_right) * cheek;
		incidence = mix(incidence, face_plane, 0.82);
		attenuation = mix(0.39, 1.0, ATTENUATION);
	}

	float middle = smoothstep(light_cut - 0.19, light_cut - 0.19 + edge_softness, incidence);
	float bright = smoothstep(light_cut - edge_softness, light_cut + edge_softness, incidence);
	vec3 bands = mix(shade_tint.rgb * 0.31, vec3(0.55), middle);
	bands = mix(bands, vec3(0.91), bright);
	vec3 incoming = min(LIGHT_COLOR / PI, vec3(1.65));
	// 局部灯只补明暗和色温，防止餐厅里多个暖灯叠白脸部和外套。
	float gain = attenuation * (LIGHT_IS_DIRECTIONAL ? 0.72 : 0.22);
	DIFFUSE_LIGHT += ALBEDO * bands * incoming * gain;

	if (surface_kind == 2) {
		vec3 across = normalize(hair_across);
		vec3 half_vector = normalize(LIGHT + VIEW);
		float strand_dot = dot(across, half_vector);
		float anisotropy = sqrt(max(0.0, 1.0 - strand_dot * strand_dot));
		float highlight = strand_mask(UV) * smoothstep(0.78, 0.99, anisotropy)
			* smoothstep(-0.10, 0.48, incidence);
		DIFFUSE_LIGHT += incoming * strand_tint.rgb * highlight * gain * strand_strength;
	}
	if (surface_kind == 3) {
		float rim = smoothstep(0.67, 0.94, 1.0 - max(dot(VIEW, NORMAL), 0.0));
		DIFFUSE_LIGHT += ALBEDO * incoming * rim * middle * gain * 0.065;
	}
}
