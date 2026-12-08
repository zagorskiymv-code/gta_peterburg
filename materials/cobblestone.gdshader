shader_type spatial;

uniform vec4 paving_tint : source_color = vec4(0.316, 0.309, 0.291, 1.0);
uniform float shadow_fill : hint_range(0.0, 1.0) = 0.21;
uniform float stone_relief : hint_range(0.0, 1.0) = 1.0;

varying vec2 ground_position;

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float stone_variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 pattern = ground_position / vec2(0.32, 0.22);
	vec2 footprint = fwidth(pattern);
	float distance_blend = smoothstep(0.35, 0.95, max(footprint.x, footprint.y));
	pattern.x += 0.5 * mod(floor(pattern.y), 2.0);
	vec2 cell = floor(pattern);
	vec2 local = abs(fract(pattern) - 0.5);
	vec2 corners = max(local - vec2(0.31, 0.29), vec2(0.0));
	float edge = length(corners) + min(max(local.x - 0.31, local.y - 0.29), 0.0);
	float smoothing = clamp(fwidth(edge), 0.002, 0.16);
	float stone = 1.0 - smoothstep(0.135 - smoothing, 0.135 + smoothing, edge);
	float shade = stone_variation(cell);
	float bevel = 1.0 - smoothstep(0.06, 0.14, edge);
	float granite = mix(0.94, 1.25, shade) * mix(0.86, 1.0, bevel);
	float texture_shade = mix(0.74, granite, stone);
	float detail = stone_relief * (1.0 - distance_blend);
	ALBEDO = paving_tint.rgb * mix(1.0, texture_shade, detail);
	EMISSION = paving_tint.rgb * shadow_fill;
	ROUGHNESS = 0.91;
}
