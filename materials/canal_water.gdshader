shader_type spatial;

global uniform float district_rain;
global uniform float district_water_detail;
uniform float river_exposure : hint_range(0.0, 1.0) = 0.0;
uniform vec3 festival_glimmer = vec3(0.0);
uniform vec3 basin_center = vec3(0.0);

const vec3 DEEP_WATER = vec3(0.030, 0.062, 0.067);
const vec3 LIGHT_WATER = vec3(0.055, 0.100, 0.105);

varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec2 wave_slope(vec2 point, vec2 direction, float frequency, float speed, float strength) {
	float phase = dot(point, direction) * frequency + TIME * speed;
	return direction * (cos(phase) * strength);
}

vec2 rain_slope(vec2 point) {
	vec2 grid = point * 2.6;
	vec2 cell = floor(grid);
	vec2 jitter = fract(sin(vec2(dot(cell, vec2(127.1, 311.7)),
		dot(cell, vec2(269.5, 183.3)))) * 43758.54);
	vec2 radial = fract(grid) - mix(vec2(0.26), vec2(0.74), jitter);
	float radius = length(radial);
	// The existing splash envelope is exactly zero outside this circle.
	if (radius >= 0.24) {
		return vec2(0.0);
	}
	float age = fract(TIME * (0.97 + jitter.y * 0.48) + jitter.x);
	float front = radius - age * 0.32;
	float ripple = sin(front * 57.0) * exp(-abs(front) * 31.0);
	float envelope = smoothstep(0.0, 0.12, age) * (1.0 - age) * (1.0 - smoothstep(0.19, 0.24, radius));
	return radial / max(radius, 0.01) * ripple * envelope;
}

void fragment() {
	vec2 current = world_position + vec2(
		sin(world_position.y * 0.20 + TIME * 0.13),
		sin(world_position.x * 0.24 - TIME * 0.16)
	) * 0.32;
	float footprint = max(length(dFdx(world_position)), length(dFdy(world_position)));
	float fine_detail = 1.0 - smoothstep(0.055, 0.30, footprint);
	float medium_detail = 1.0 - smoothstep(0.18, 0.85, footprint);

	vec2 swell = wave_slope(current, vec2(0.80, 0.60), 1.25, -0.75, 0.12);
	swell += wave_slope(current, vec2(-0.45, 0.89), 2.45, 1.05, 0.085);
	vec2 slope = swell * mix(0.48, 1.17, river_exposure);
	if (medium_detail > 0.0) {
		slope += wave_slope(current, vec2(0.34, 0.94), 5.2, -1.7, 0.092) * medium_detail;
		if (district_water_detail > 0.25) {
			slope += wave_slope(current, vec2(0.96, -0.28), 8.6, 2.2, 0.062) * medium_detail;
		}
	}
	if (fine_detail > 0.0 && district_water_detail > 0.25) {
		slope += wave_slope(current, vec2(-0.71, 0.71), 14.5, 3.2, 0.065) * fine_detail * district_water_detail;
	}
	if (district_rain > 0.01 && fine_detail > 0.0 && district_water_detail > 0.25) {
		slope += rain_slope(current) * 0.25 * district_rain * fine_detail * district_water_detail;
	}
	if (basin_center.z > 0.0) {
		vec2 radial = world_position - basin_center.xy;
		float radius = length(radial);
		float ring = cos(radius * 25.0 - TIME * 9.0) * 0.1 * (1.0 - smoothstep(0.36, 1.95, radius));
		slope = slope * 0.32 + radial / max(radius, 0.01) * ring;
	}
	vec3 water_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * water_normal);

	float broad_variation = sin(current.x * 0.32 + current.y * 0.47 - TIME * 0.22);
	float body_tint = 0.43 + broad_variation * 0.17 + slope.y * 0.28;
	ALBEDO = mix(DEEP_WATER, LIGHT_WATER, body_tint);
	ROUGHNESS = mix(0.33, 0.20, medium_detail) + district_rain * 0.07;
	SPECULAR = 0.55;

	// Preserve the red light on the Neva and break it up across the wave faces.
	EMISSION = vec3(0.0);
	if (festival_glimmer.z > 0.0) {
		vec2 ship_offset = (world_position - festival_glimmer.xy) / vec2(22.0, 30.0);
		float glimmer = exp(-dot(ship_offset, ship_offset) * 2.4) * festival_glimmer.z;
		float broken_light = smoothstep(-0.07, 0.20, slope.x + slope.y * 0.55);
		EMISSION = vec3(0.22, 0.025, 0.012) * glimmer * mix(0.16, 1.0, broken_light);
	}
}
