shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

global uniform float district_wetness;
varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = ground_position;
	vec2 grid = vec2(p.x / 0.27, p.y / 0.185);
	float distant = smoothstep(0.2, 0.85, max(fwidth(grid.x), fwidth(grid.y)));
	float stain = surface_noise(p * vec2(0.68, 0.26)) * 0.64 + surface_noise(p * 2.35) * 0.36;
	float dirt = smoothstep(0.46, 0.85, stain);
	float wet = district_wetness * mix(0.52, 1.0, smoothstep(0.27, 0.73, stain));
	vec3 distant_stone = mix(vec3(0.129, 0.125, 0.113), vec3(0.15, 0.122, 0.082), dirt);
	if (distant >= 1.0) {
		ALBEDO = distant_stone * (1.0 - 0.31 * wet);
		ROUGHNESS = mix(0.88, 0.50, wet);
	} else {
		float row = floor(grid.y);
		grid.x += detail_hash(vec2(row, 45.0)) * 0.80;
		vec2 cell = floor(grid);
		float id = detail_hash(cell);
		float variation = surface_noise(p * 4.7);
		vec2 local = abs(fract(grid) - vec2(0.5 + (id - 0.5) * 0.055, 0.5));
		vec2 edge = local - vec2(0.325 + 0.035 * id, 0.31 + 0.045 * id);
		float rounded = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0);
		rounded += (variation - 0.5) * 0.105;
		float bevel = 1.0 - smoothstep(0.045, 0.135, rounded);
		float stone = 1.0 - smoothstep(0.131 - fwidth(rounded) * 0.45, 0.139 + fwidth(rounded) * 0.45, rounded);
		float grain = surface_noise(p * 56.0);
		vec3 granite = mix(vec3(0.112, 0.118, 0.114), vec3(0.257, 0.234, 0.203), id);
		granite *= (0.76 + 0.24 * bevel) * (0.89 + 0.18 * grain) * (0.89 + 0.20 * variation);
		vec3 joints = vec3(0.050, 0.044, 0.035) * (0.70 + stain * 0.6);
		vec3 ground = mix(joints, granite, stone);
		ground = mix(ground, vec3(0.123, 0.101, 0.075), dirt * 0.63);
		ALBEDO = mix(ground, distant_stone, distant) * (1.0 - 0.31 * wet);
		ROUGHNESS = mix(mix(0.97, 0.77, stone), mix(0.66, 0.28, stone), wet);
		ROUGHNESS = mix(ROUGHNESS, mix(0.88, 0.50, wet), distant);
		NORMAL = surface_normal(NORMAL, VERTEX, (bevel * 0.012 + grain * stone * 0.0015) * (1.0 - distant));
	}
}
