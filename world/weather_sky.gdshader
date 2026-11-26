shader_type sky;

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform vec4 cloud_color : source_color = vec4(0.58, 0.67, 0.75, 1.0);
uniform float cover = 0.75;
uniform float sky_energy = 1.0;

void sky() {
	vec3 base = texture(panorama, SKY_COORDS).rgb;
	float cloud_shapes = smoothstep(0.14, 0.7, dot(base, vec3(0.2126, 0.7152, 0.0722)));
	vec3 overcast = cloud_color.rgb * (0.73 + 0.27 * cloud_shapes);
	COLOR = mix(base, overcast, cover) * sky_energy;
}
