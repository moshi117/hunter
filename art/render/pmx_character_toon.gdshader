shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 pigment : source_color = vec4(1.0);
uniform vec4 shadow_tone : source_color = vec4(0.75, 0.77, 0.87, 1.0);
uniform bool textured = true;
uniform bool double_sided = false;
uniform bool cast_detail_shadow = true;
uniform float alpha_cut = 0.0;
uniform float cloth_edge_softness = 0.055;
instance uniform float character_ambient : hint_range(0.0, 1.0) = 1.0;
uniform int surface_kind = 0; // 布料、脸、发束、皮肤、眼白、虹膜、高光、金属、眼线。

void fragment() {
	if ((!double_sided && !FRONT_FACING) || (IN_SHADOW_PASS && !cast_detail_shadow)) {
		discard;
	}
	vec4 color = pigment * (textured ? texture(color_map, UV) : vec4(1.0));
	if (color.a < alpha_cut) {
		discard;
	}
	ALBEDO = color.rgb;
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
	float indirect = 0.23;
	if (surface_kind == 1 || surface_kind == 3) {
		indirect = mix(0.39, 0.48, float(surface_kind == 1));
	} else if (surface_kind >= 4 && surface_kind <= 6) {
		indirect = surface_kind == 6 ? 0.72 : 0.40;
	}
	// 原生法线决定明暗，肤色用更缓的色阶边缘和少量暖色反射光。
	EMISSION = color.rgb * mix(shadow_tone.rgb, vec3(1.0), 0.55) * indirect * character_ambient;
}

void light() {
	bool skin = surface_kind == 1 || surface_kind == 3;
	float facing = dot(NORMAL, LIGHT);
	float soft = skin ? 0.20 : cloth_edge_softness;
	float mid = smoothstep(-0.12 - soft, -0.12 + soft, facing);
	float lit = smoothstep(0.46 - soft, 0.46 + soft, facing);
	vec3 shade = mix(shadow_tone.rgb * (skin ? 0.63 : 0.43), vec3(0.83), mid);
	shade = mix(shade, vec3(1.0), lit);
	float visibility = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL && skin) {
		visibility = mix(0.53, 1.0, ATTENUATION);
	}
	vec3 incoming = min(LIGHT_COLOR / PI, vec3(1.36));
	DIFFUSE_LIGHT += ALBEDO * shade * incoming * visibility * (LIGHT_IS_DIRECTIONAL ? 0.60 : 0.35);
	if (surface_kind == 2 || surface_kind == 7) {
		float shimmer = smoothstep(0.93, 0.988, dot(NORMAL, normalize(LIGHT + VIEW)));
		float strength = surface_kind == 2 ? 0.085 : 0.24;
		SPECULAR_LIGHT += incoming * visibility * shimmer * strength;
	}
}
