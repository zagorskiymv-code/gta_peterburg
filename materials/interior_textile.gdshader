shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

uniform vec4 fabric : source_color = vec4(0.43, 0.15, 0.18, 1.0);
uniform vec4 pattern : source_color = vec4(0.63, 0.44, 0.29, 1.0);
uniform bool runner = false;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 p = runner ? local_position.xz : local_position.xy;
	vec2 tile = abs(fract(p * (runner ? vec2(1.7, 1.7) : vec2(4.4, 3.2))) - 0.5);
	float flower = 1.0 - smoothstep(0.18, 0.27, abs(tile.x - tile.y) + (tile.x + tile.y) * 0.65);
	float diamond = 1.0 - smoothstep(0.017, 0.046, abs(tile.x + tile.y - 0.37));
	float woven = surface_noise(p * vec2(156.0, 142.0));
	float fade = 1.0 - smoothstep(0.012, 0.052, max(length(dFdx(p)), length(dFdy(p))));
	float brocade = (flower * 0.29 + diamond * 0.17) * fade;
	if (runner) {
		float edge = 1.0 - smoothstep(0.05, 0.29, 1.25 - abs(p.x));
		brocade = max(brocade, edge * (0.34 + 0.40 * diamond));
	}
	ALBEDO = mix(fabric.rgb, pattern.rgb, brocade) * (0.86 + 0.22 * woven);
	ROUGHNESS = 0.92;
}
