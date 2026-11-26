shader_type sky;

float hash(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	vec2 smooth_local = local * local * (3.0 - 2.0 * local);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), smooth_local.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), smooth_local.x), smooth_local.y);
}

float clouds(vec2 point) {
	return noise(point) * 0.56 + noise(point * 2.04) * 0.25 + noise(point * 4.12) * 0.11 + noise(point * 9.0) * 0.052;
}

void sky() {
	float altitude = max(EYEDIR.y, 0.0);
	vec3 haze = vec3(0.57, 0.73, 0.84);
	vec3 blue = vec3(0.053, 0.33, 0.72);
	vec3 air = mix(haze, blue, smoothstep(0.0, 0.49, altitude));
	vec2 cloud_plane = EYEDIR.xz / max(0.19, EYEDIR.y + 0.25);
	cloud_plane = vec2(cloud_plane.x * 2.05, cloud_plane.y * 3.5) + vec2(7.9, 15.1);
	float mist = clouds(cloud_plane);
	float cloud = smoothstep(0.52, 0.74, mist) * smoothstep(0.08, 0.2, altitude);
	vec3 cloud_lit = mix(vec3(0.75, 0.80, 0.89), vec3(1.22, 1.19, 1.13), smoothstep(0.52, 0.7, mist));
	float sunlight = pow(max(0.0, dot(EYEDIR, normalize(vec3(-0.72, 0.29, -0.53)))), 16.0);
	COLOR = mix(air, cloud_lit, cloud * 0.95) + sunlight * vec3(0.23, 0.13, 0.045);
}
