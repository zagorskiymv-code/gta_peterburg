shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

global uniform float district_wetness;
varying vec3 stone_position;
varying vec3 stone_normal;

void vertex() {
	stone_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	stone_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 facing = abs(normalize(stone_normal));
	float across = facing.z > facing.x ? stone_position.x : stone_position.z;
	vec2 p = vec2(across, stone_position.y);
	if (facing.y > max(facing.x, facing.z)) {
		p = stone_position.xz;
	}
	float course = (p.y - 0.15) / 0.97;
	vec2 layout = vec2(p.x / 2.43 + 0.5 * mod(floor(course), 2.0), course);
	vec2 edge = min(fract(layout), 1.0 - fract(layout));
	vec2 width = max(fwidth(layout), vec2(0.001));
	float detail = 1.0 - smoothstep(0.033, 0.16, max(width.x, width.y));
	vec2 faces = smoothstep(vec2(0.002), width + vec2(0.009, 0.012), edge);
	float seam = (1.0 - faces.x * faces.y) * detail;
	float variation = detail_hash(floor(layout)) - 0.5;
	float cloud = surface_noise(p * 0.67);
	float grain = surface_noise(p * 32.0) * detail;
	float streak = surface_noise(p * vec2(3.1, 0.27));
	float foot = 1.0 - smoothstep(0.50, 2.28, stone_position.y + cloud * 0.57);
	float weathering = smoothstep(0.46, 0.93, streak * 0.72 + cloud * 0.28);
	vec3 stone_tone = mix(vec3(0.34, 0.325, 0.299), vec3(0.385, 0.373, 0.352), cloud);
	ALBEDO = stone_tone * (1.0 + variation * 0.12 + grain * 0.05 - seam * 0.17 - weathering * 0.15 - foot * 0.16);
	ALBEDO *= 1.0 - district_wetness * (0.08 + cloud * 0.09);
	ROUGHNESS = mix(0.86, 0.60, district_wetness * (0.35 + foot * 0.53));
	NORMAL = surface_normal(NORMAL, VERTEX, grain * 0.002 - seam * 0.004);
}
