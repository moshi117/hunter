shader_type spatial;

uniform vec4 base_tint : source_color = vec4(0.35, 0.46, 0.45, 1.0);
uniform vec4 joint_tint : source_color = vec4(0.16, 0.23, 0.24, 1.0);
uniform vec2 tile_size = vec2(1.0);
uniform float bevel = 0.049;
uniform float surface_roughness = 0.7;
varying vec3 world_vertex;

void vertex() {
	world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tiled = world_vertex.xz / tile_size;
	vec2 point = fract(tiled);
	float seam = min(min(point.x, 1.0 - point.x), min(point.y, 1.0 - point.y));
	vec2 tile = floor(tiled);
	float tone = fract(sin(dot(tile, vec2(15.919, 78.233))) * 42357.244);
	float grain = sin(world_vertex.x * 85.0 + cos(world_vertex.z * 177.0)) * sin(world_vertex.z * 121.0);
	float lit_tile = smoothstep(bevel * 0.25, bevel, seam);
	ALBEDO = mix(joint_tint.rgb, base_tint.rgb * (0.92 + tone * 0.17 + grain * 0.025), lit_tile);
	ROUGHNESS = surface_roughness;
	SPECULAR = 0.28;
}
