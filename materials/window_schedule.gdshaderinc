global uniform float district_lamplight;
global uniform float district_minutes;

// Sample each room on its own schedule. Both sides of a fade use the
// same clock slot so the lighting also survives a save or a time skip.
float room_light(float seed, float slot) {
	float roll = fract(sin(seed * 413.17 + slot * 17.73) * 15731.31);
	float hour = mod(slot * 24.0, 1440.0) / 60.0;
	float late = smoothstep(21.0, 24.0, hour) + 1.0 - smoothstep(4.0, 7.0, hour);
	return step(roll, mix(0.42, 0.12, late));
}

float window_seed(vec3 center) {
	return fract(sin(dot(center, vec3(12.13, 37.51, 21.63))) * 42161.7);
}

float window_occupancy(float pane_seed) {
	float clock = district_minutes / 24.0 + pane_seed;
	float slot = floor(clock);
	return mix(room_light(pane_seed, slot - 1.0), room_light(pane_seed, slot),
			smoothstep(0.0, 0.065, fract(clock)));
}
