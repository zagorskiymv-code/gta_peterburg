shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

uniform vec4 oak : source_color = vec4(0.52, 0.34, 0.20, 1.0);
uniform vec4 walnut : source_color = vec4(0.28, 0.16, 0.10, 1.0);
uniform vec2 room_size = vec2(13.0, 12.0);
uniform bool inlay = true;
varying vec2 floor_position;

void vertex() {
	floor_position = VERTEX.xz;
}

void fragment() {
	vec2 p = floor_position;
	vec2 parquet = vec2(p.x + p.y, p.y - p.x) * (0.70710678 / 0.89);
	vec2 tile = floor(parquet);
	vec2 within = fract(parquet);
	vec2 direction = mod(tile.x + tile.y, 2.0) < 1.0 ? within : within.yx;
	vec2 strips = direction * vec2(5.0, 1.0);
	vec2 footprint = fwidth(parquet);
	float detail = 1.0 - smoothstep(0.065, 0.33, max(footprint.x, footprint.y));
	float plank = detail_hash(tile * 5.0 + vec2(floor(strips.x), 23.1));
	float grain = surface_noise(direction * vec2(89.0, 3.9) + plank * 17.4);
	float coarse = surface_noise(direction * vec2(22.0, 1.75) + plank * 2.67);
	vec2 distance_to_edge = room_size * 0.5 - abs(p);
	float wall = min(distance_to_edge.x, distance_to_edge.y);
	float tile_edge = min(min(within.x, 1.0 - within.x), min(within.y, 1.0 - within.y));
	float seam = (1.0 - smoothstep(0.005, 0.039, min(fract(strips.x), 1.0 - fract(strips.x)))) * detail;
	vec3 color = mix(oak.rgb, walnut.rgb, 0.12 + plank * 0.41);
	if (inlay) {
		float border = min(abs(wall - 0.35), abs(wall - 0.52));
		float line = 1.0 - smoothstep(0.017, 0.041, border);
		color = mix(color, walnut.rgb, line);
		color = mix(color, walnut.rgb, (1.0 - smoothstep(0.009, 0.026, tile_edge)) * detail * 0.72);
	}
	float shading = 0.84 + coarse * 0.23 + (grain - 0.5) * 0.13 * detail - seam * 0.23;
	ALBEDO = color * shading * (0.79 + 0.21 * smoothstep(0.03, 0.57, wall));
	ROUGHNESS = 0.36 + coarse * 0.19 + seam * 0.14;
}
