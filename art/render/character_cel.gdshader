shader_type spatial;
render_mode ambient_light_disabled, cull_back;

uniform vec4 pigment : source_color = vec4(1.0);
uniform vec4 shade_tint : source_color = vec4(0.65, 0.70, 0.85, 1.0);
uniform vec4 strand_tint : source_color = vec4(0.30, 0.40, 0.56, 1.0);
uniform sampler2D pigment_map : source_color, filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform bool painted_style = false;
uniform bool cutout_texture = false;
uniform int surface_kind = 0; // 通用、面部、头发、织物、眼部、颈部。
uniform int eye_layer = 0; // 眼白、虹膜、瞳孔、高光。
uniform float light_cut = 0.41;

instance uniform vec3 head_forward = vec3(0.0, 0.0, 1.0);
instance uniform vec3 head_right = vec3(1.0, 0.0, 0.0);
instance uniform vec3 head_up = vec3(0.0, 1.0, 0.0);
instance uniform vec3 head_center = vec3(0.0, 1.609, 0.0);
varying vec3 head_local;
varying vec3 strand_axis;

void vertex() {
	if (surface_kind == 1 || surface_kind == 2 || surface_kind == 4) {
		vec3 delta = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - head_center;
		head_local = vec3(dot(delta, head_right), dot(delta, head_up), dot(delta, head_forward));
	}
}

float hair_ribbon(vec3 pos) {
	// 亮带沿头冠弯曲，发片各自的法线决定亮带在哪些发束上出现。
	float side = clamp(abs(pos.x) / 0.082, 0.0, 1.0);
	float edge_height = 0.176 + 0.036 * (1.0 - side) + clamp(pos.z * 0.17, -0.014, 0.015);
	return 1.0 - smoothstep(0.007, 0.024, abs(pos.y - edge_height));
}

void fragment() {
	vec3 color = pigment.rgb;
	if (textured) {
		vec4 texel = texture(pigment_map, UV);
		if (cutout_texture && texel.a < 0.4) {
			discard;
		}
		color *= texel.rgb;
	}
	ALBEDO = color;
	ROUGHNESS = 0.92;
	SPECULAR = painted_style ? 0.0 : 0.08;
	strand_axis = BINORMAL;

	// 先保住暗部色彩，额外灯光只负责加光。
	vec3 bounce = mix(color * shade_tint.rgb, color, 0.24);
	EMISSION = bounce * 0.36;
	if (surface_kind == 1) {
		EMISSION = bounce * (painted_style ? 0.52 : 0.62);
	} else if (surface_kind == 5) {
		EMISSION = bounce * 0.43;
	} else if (surface_kind == 2) {
		EMISSION = bounce * 0.61 + strand_tint.rgb * hair_ribbon(head_local) * (painted_style ? 0.025 : 0.083);
	} else if (surface_kind == 4) {
		float lid = smoothstep(0.082, 0.102, head_local.y);
		if (eye_layer < 2) {
			vec3 eye_shade = color * (eye_layer == 0 ? vec3(0.68, 0.76, 0.89) : vec3(0.59, 0.69, 0.87));
			ALBEDO = mix(color, eye_shade, lid * 0.63);
		}
		EMISSION = ALBEDO * (eye_layer == 3 ? 0.99 : (eye_layer == 0 ? 0.59 : 0.67));
	}
}

void light() {
	float incidence = dot(NORMAL, LIGHT);
	float visibility = ATTENUATION;
	if (surface_kind == 1) {
		vec3 direction = normalize(mat3(INV_VIEW_MATRIX) * LIGHT);
		float cheek = clamp(head_local.x / 0.075, -1.0, 1.0);
		float tilt = clamp((head_local.y - 0.074) / 0.16, -0.65, 0.65);
		float front = dot(direction, head_forward);
		float side = dot(direction, head_right);
		float top = max(dot(direction, head_up), 0.0);
		float curved = cheek * (0.82 + 0.18 * abs(cheek));
		float plane = 0.32 + front * 0.53 + side * curved * 0.56 + top * tilt * 0.24;
		if (painted_style) {
			// 在发际和下颌作方向一致的色阶，鼻梁细节交给专用 UV。
			float jaw = 1.0 - smoothstep(0.006, 0.052, head_local.y);
			float hairline = smoothstep(0.106, 0.162, head_local.y + abs(cheek) * 0.014);
			plane -= jaw * (0.23 + 0.1 * abs(cheek)) + hairline * 0.43;
			plane -= 0.15 * abs(cheek) + 0.07;
		}
		incidence = mix(incidence, plane, LIGHT_IS_DIRECTIONAL ? 1.0 : 0.79);
		if (LIGHT_IS_DIRECTIONAL) {
			visibility = painted_style ? mix(0.56, 0.85, ATTENUATION) : 0.74;
		}
	} else if (surface_kind == 3 && LIGHT_IS_DIRECTIONAL) {
		// 保留大面积遮光，压低袖口与翻领处的软阴影抖动。
		visibility = mix(0.73, 0.91, ATTENUATION);
	}
	float edge = surface_kind == 5 ? 0.12 : (surface_kind == 1 ? 0.058 : 0.027);
	float middle = smoothstep(light_cut - 0.19 - edge, light_cut - 0.19 + edge, incidence);
	float lit = smoothstep(light_cut - edge, light_cut + edge, incidence);
	vec3 bands = mix(shade_tint.rgb * 0.27, mix(shade_tint.rgb, vec3(1.0), 0.52) * 0.61, middle);
	bands = mix(bands, vec3(0.96), lit);
	vec3 incoming = min(LIGHT_COLOR / PI, vec3(1.55));
	float energy = visibility * (LIGHT_IS_DIRECTIONAL ? 0.69 : 0.23);
	DIFFUSE_LIGHT += ALBEDO * bands * incoming * energy;

	if (surface_kind == 2) {
		vec3 half_direction = normalize(LIGHT + VIEW);
		float anisotropy = 1.0 - abs(dot(normalize(strand_axis), half_direction));
		float finish = smoothstep(0.71, 0.97, anisotropy) * smoothstep(0.0, 0.50, incidence);
		DIFFUSE_LIGHT += incoming * strand_tint.rgb * hair_ribbon(head_local) * finish * energy * 0.52;
	}
	if (surface_kind == 3) {
		// 织物只在轮廓迎光的一侧留细窄亮边。
		float rim = smoothstep(0.72, 0.91, 1.0 - max(dot(NORMAL, VIEW), 0.0));
		DIFFUSE_LIGHT += ALBEDO * incoming * rim * middle * energy * 0.13;
	}
}
