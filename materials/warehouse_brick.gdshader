shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

global uniform float district_wetness;
uniform bool curved_uv = false;
uniform bool sheltered = false;
uniform float damp_origin = 0.0;
uniform float joint_relief = 0.0040;
uniform vec4 brick_color : source_color = vec4(0.55, 0.33, 0.26, 1.0);

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 facing = abs(normalize(world_normal));
	vec2 p = vec2(mix(world_position.z, world_position.x, step(facing.x, facing.z)), world_position.y);
	// The underside of a vault needs the bond to travel along the vault rather than across its front.
	if (facing.y > max(facing.x, facing.z)) {
		p = world_position.xz;
	}
	if (curved_uv) {
		p = UV;
	}
	vec2 tile = p / vec2(0.29, 0.084);
	float footprint = max(fwidth(tile.x), fwidth(tile.y));
	float bond_lod = 1.0 - smoothstep(0.18, 0.72, footprint);
	tile.x += mod(floor(tile.y), 2.0) * 0.5;
	float weathering = surface_noise(p * 0.69);
	vec2 aa = clamp(fwidth(tile) * 0.53, vec2(0.002), vec2(0.18));
	float patina = smoothstep(0.38, 0.83, weathering);
	float damp = (1.0 - smoothstep(-0.2, 1.25, world_position.y - damp_origin + weathering * 0.44)) * patina;
	vec3 wall = brick_color.rgb;
	float height = 0.0;
	if (bond_lod > 0.0) {
		// Once the existing distant blend reaches zero, the bonds,
		// fine grain and individual batches no longer affect the pixel.
		float batch = detail_hash(floor(tile));
		float grain = surface_noise(p * 49.0);
		vec2 edge = abs(fract(tile) - 0.5);
		edge += (grain - 0.5) * 0.028;
		vec2 inside = 1.0 - smoothstep(vec2(0.476, 0.442) - aa, vec2(0.476, 0.442) + aa, edge);
		float bond = inside.x * inside.y;
		vec3 fired_clay = brick_color.rgb * mix(0.65, 1.26, batch) * (0.86 + grain * 0.23);
		vec3 mortar = mix(vec3(0.147, 0.119, 0.092), vec3(0.238, 0.202, 0.16), weathering);
		wall = mix(brick_color.rgb, mix(mortar, fired_clay, bond), bond_lod);
		height = (bond * joint_relief + grain * bond * joint_relief * 0.32) * bond_lod;
	}
	wall *= 0.83 + weathering * 0.28;
	float wetness = sheltered ? damp : max(damp, district_wetness * patina * 0.63);
	ALBEDO = wall * (1.0 - wetness * 0.31);
	ROUGHNESS = mix(0.88, 0.64, wetness);
	// Keep height derivatives outside the branch, including across fade boundaries.
	NORMAL = surface_normal(NORMAL, VERTEX, height);
}
