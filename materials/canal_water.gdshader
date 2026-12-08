shader_type spatial;

uniform vec3 festival_glimmer = vec3(0.0);
uniform vec4 water_tint : source_color = vec4(0.151, 0.231, 0.273, 1.0);

varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec2 wave_slope(vec2 point, vec2 direction, float frequency, float speed, float strength) {
	float phase = dot(point, direction) * frequency + TIME * speed;
	return direction * (cos(phase) * strength);
}

void fragment() {
	vec2 current = world_position + vec2(
		sin(world_position.y * 0.37 + TIME * 0.15),
		sin(world_position.x * 0.29 - TIME * 0.23)
	) * 0.82;
	float footprint = max(length(dFdx(world_position)), length(dFdy(world_position)));
	float medium_detail = 1.0 - smoothstep(0.26, 0.72, footprint);
	float fine_detail = 1.0 - smoothstep(0.08, 0.38, footprint);

	vec2 swell = wave_slope(current, vec2(0.62, 0.78), 2.08, -0.75, 0.035);
	swell += wave_slope(current, vec2(-0.88, 0.47), 3.5, 1.05, 0.027);
	vec2 ripples = wave_slope(current, vec2(0.34, 0.94), 6.2, -1.7, 0.057);
	ripples += wave_slope(current, vec2(0.96, -0.28), 8.6, 2.2, 0.035);
	vec2 fine = wave_slope(current, vec2(-0.71, 0.71), 14.5, 3.2, 0.047);
	vec2 slope = swell + ripples * medium_detail + fine * fine_detail;
	vec3 water_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * water_normal);

	float surface_ripple = cos(dot(current, vec2(2.1, 2.7)) - TIME * 0.9)
		* sin(dot(current, vec2(-1.6, 1.3)) + TIME * 0.55);
	float small_ripple = 0.075 * surface_ripple * (1.0 - smoothstep(0.38, 0.82, footprint));
	ALBEDO = water_tint.rgb * (0.96 + 0.64 * slope.y + small_ripple);
	ROUGHNESS = mix(0.36, 0.27, medium_detail);
	SPECULAR = 0.44;

	// Preserve the red light on the Neva and break it up across the wave faces.
	vec2 ship_offset = (world_position - festival_glimmer.xy) / vec2(22.0, 30.0);
	float glimmer = exp(-dot(ship_offset, ship_offset) * 2.4) * festival_glimmer.z;
	float broken_light = smoothstep(-0.045, 0.09, slope.x + slope.y * 0.55);
	EMISSION = water_tint.rgb * 0.12 + vec3(0.22, 0.025, 0.012) * glimmer * mix(0.16, 1.0, broken_light);
}
