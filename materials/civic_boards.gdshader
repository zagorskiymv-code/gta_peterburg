shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

uniform vec4 oak : source_color = vec4(0.54, 0.43, 0.30, 1.0);
uniform vec4 walnut : source_color = vec4(0.36, 0.27, 0.21, 1.0);
uniform vec2 room_size = vec2(8.0, 10.0);
varying vec2 floor_position;

void vertex() {
	floor_position = VERTEX.xz;
}

void fragment() {
	vec2 plank_grid = floor_position / vec2(0.176, 2.45);
	plank_grid.y += mod(floor(plank_grid.x), 3.0) / 3.0;
	vec2 plank = floor(plank_grid);
	vec2 inside = fract(plank_grid);
	vec2 edge = min(inside, 1.0 - inside);
	float width = max(fwidth(plank_grid.x), fwidth(plank_grid.y));
	float detail = 1.0 - smoothstep(0.12, 0.65, width);
	float joint = (1.0 - smoothstep(0.018, 0.077, edge.x));
	joint = max(joint, 1.0 - smoothstep(0.003, 0.012, edge.y)) * detail;
	float tint = detail_hash(plank);
	float grain = surface_noise(vec2(floor_position.x * 91.0, floor_position.y * 3.5) + tint * 7.0);
	vec2 distance_to_edge = room_size * 0.5 - abs(floor_position);
	float wall = min(distance_to_edge.x, distance_to_edge.y);
	ALBEDO = mix(oak.rgb, walnut.rgb, 0.15 + tint * 0.45)
			* (0.90 + grain * 0.23 * detail - joint * 0.25)
			* (0.80 + 0.20 * smoothstep(0.04, 0.60, wall));
	ROUGHNESS = 0.60 + joint * 0.18;
}
