shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

uniform vec4 stone : source_color = vec4(0.7, 0.6, 0.45, 1.0);
uniform vec4 vein : source_color = vec4(0.35, 0.3, 0.25, 1.0);
uniform float polish = 0.38;
uniform int mineral = 0;
varying vec3 world_position;
varying vec3 face_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face_normal = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	vec3 n = abs(normalize(face_normal));
	vec2 p = mix(world_position.zy, world_position.xy, step(n.x, n.z));
	if (n.y > max(n.x, n.z)) {
		p = world_position.xz;
	}
	float fine = 1.0 - smoothstep(0.033, 0.17, max(length(dFdx(p)), length(dFdy(p))));
	float cloud = surface_noise(p * 1.4);
	float crystallization = surface_noise(p * 7.3);
	float color_fraction = 0.0;
	if (mineral == 1) {
		vec2 layer = p + vec2(cloud, crystallization * 0.11) * 0.18;
		vec2 cut = floor(layer * 1.48);
		vec2 local = fract(layer * 1.48) - vec2(0.13 + detail_hash(cut) * 0.70, 0.19);
		float accretion = length(local * vec2(1.09, 0.67));
		float bands = sin(accretion * 38.0 + cloud * 3.6);
		color_fraction = 0.15 + 0.55 * smoothstep(-0.24, 0.88, bands) * fine;
	} else if (mineral == 2) {
		color_fraction = cloud * 0.31 + crystallization * 0.27 * fine;
	} else {
		float warp = (cloud - 0.5) * 3.4 + (crystallization - 0.5) * 0.29;
		float ribbon = sin(p.x * 2.18 - p.y * 1.16 + warp);
		color_fraction = cloud * 0.18 + smoothstep(0.86, 0.99, ribbon) * 0.29 * fine;
	}
	vec3 color = mix(stone.rgb, vein.rgb, color_fraction);
	if (mineral == 2) {
		float pyrite = smoothstep(0.975, 1.0, detail_hash(floor(p * 28.0))) * fine;
		color = mix(color, vec3(0.51, 0.32, 0.097), pyrite * 0.61);
	}
	ALBEDO = color;
	ROUGHNESS = clamp(polish + (cloud - 0.5) * 0.14, 0.18, 0.80);
}
