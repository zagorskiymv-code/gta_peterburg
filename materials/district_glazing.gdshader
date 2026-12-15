shader_type spatial;

#include "res://materials/window_schedule.gdshaderinc"

varying flat float occupied;
varying vec3 pane_position;
varying flat float pane_seed;

void vertex() {
	pane_position = VERTEX;
	vec3 center = MODEL_MATRIX[3].xyz;
	pane_seed = window_seed(center);
	occupied = window_occupancy(pane_seed);
}

void fragment() {
	float edge = max(abs(pane_position.x), abs(pane_position.y));
	float dust = smoothstep(0.31, 0.50, edge);
	float reflection = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.4);
	float curtain = smoothstep(0.12, 0.43, abs(pane_position.x)) * step(0.54, pane_seed);
	vec3 room = mix(vec3(0.022, 0.026, 0.023), vec3(0.070, 0.062, 0.049), pane_seed);
	room += curtain * vec3(0.054, 0.041, 0.029);
	ALBEDO = mix(room, vec3(0.24, 0.28, 0.29), reflection * 0.54 + dust * 0.13);
	ROUGHNESS = mix(0.29, 0.61, dust);
	EMISSION = vec3(0.94, 0.44, 0.15) * district_lamplight * occupied * (0.65 + 0.35 * pane_seed)
		* (0.24 + 0.22 * curtain) * (1.0 - dust * 0.63);
}
