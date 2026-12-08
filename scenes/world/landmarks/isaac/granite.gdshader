shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

global uniform float district_wetness;
varying vec3 stone_position;

void vertex() {
	stone_position = VERTEX;
}

void fragment() {
	vec2 p = vec2(stone_position.x + stone_position.z * 0.72, stone_position.y);
	vec2 grain_cell = p * 56.0;
	float detail = 1.0 - smoothstep(0.30, 0.95, length(fwidth(grain_cell)));
	float speckle = (detail_hash(floor(grain_cell)) - 0.5) * detail;
	float mineral = surface_noise(p * 7.1 + vec2(stone_position.z * 8.0, 0.0));
	float quartz = smoothstep(0.67, 0.93, mineral) * speckle;
	vec3 granite_tone = mix(vec3(0.19, 0.105, 0.084), vec3(0.224, 0.139, 0.115), mineral);
	ALBEDO = granite_tone * (1.0 + 0.28 * speckle + 0.37 * quartz - district_wetness * 0.13);
	ROUGHNESS = 0.52 + 0.11 * speckle - district_wetness * 0.12;
	SPECULAR = 0.35;
}
