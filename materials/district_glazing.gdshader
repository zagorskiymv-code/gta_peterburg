shader_type spatial;

#include "res://materials/window_schedule.gdshaderinc"

varying flat float window_glow;
varying vec3 pane_position;
varying flat float pane_seed;

void vertex() {
	pane_position = VERTEX;
	vec3 center = MODEL_MATRIX[3].xyz;
	pane_seed = window_seed(center);
	// Daytime glass still needs the seed for its room colour and curtains.
	window_glow = 0.0;
	visitor_pose = vec4(0.0);
	visitor_point = vec2(0.0);
	if (district_lamplight != 0.0) {
		window_glow = district_lamplight * window_occupancy(pane_seed);
		vec2 point;
		visitor_pose = window_visit(VERTEX.xy, MODEL_MATRIX, CAMERA_POSITION_WORLD, pane_seed, window_glow, point);
		visitor_point = point;
	}
}

void fragment() {
	float edge = max(abs(pane_position.x), abs(pane_position.y));
	float dust = smoothstep(0.31, 0.50, edge);
	float reflection = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.4);
	float curtain = smoothstep(0.12, 0.43, abs(pane_position.x)) * step(0.54, pane_seed);
	vec3 room = mix(vec3(0.022, 0.026, 0.023), vec3(0.070, 0.062, 0.049), pane_seed);
	room += curtain * vec3(0.054, 0.041, 0.029);
	float shadow = window_shadow();
	room *= 1.0 - 0.72 * shadow * window_glow;
	ALBEDO = mix(room, vec3(0.24, 0.28, 0.29), reflection * 0.54 + dust * 0.13);
	ROUGHNESS = mix(0.29, 0.61, dust);
	EMISSION = vec3(0.94, 0.44, 0.15) * window_glow * (1.0 - shadow) * (0.65 + 0.35 * pane_seed)
		* (0.24 + 0.22 * curtain) * (1.0 - dust * 0.63);
}
