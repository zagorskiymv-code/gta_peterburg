shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

global uniform float district_wetness;
varying vec3 stone_position;

void vertex() {
	stone_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = stone_position.xy + stone_position.z * vec2(0.71, -0.53);
	float grain = surface_noise(uv * 95.0);
	float fleck = smoothstep(0.68, 0.91, grain);
	float detail = 1.0 - smoothstep(0.004, 0.017, length(fwidth(uv)));
	float mottling = surface_noise(uv * 6.0);
	// Vertex colours store the occlusion of the sculpted folds and hollows.
	ALBEDO = vec3(0.088, 0.087, 0.084) * COLOR.rgb
			* (0.85 + 0.28 * mottling + detail * (0.75 * fleck + 0.28 * (grain - 0.5)));
	ROUGHNESS = 0.47 + 0.12 * mottling - 0.19 * district_wetness;
}
