shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

global uniform float district_wetness;
uniform vec4 tint : source_color = vec4(0.68, 0.62, 0.52, 1.0);
// Matches DistrictSurfaces.Finish.
uniform int finish = 0;
uniform float plaster_weathering : hint_range(0.0, 1.0) = 1.0;
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = abs(normalize(world_normal));
	vec2 p = mix(world_position.zy, world_position.xy, step(n.x, n.z));
	if (n.y > max(n.x, n.z)) {
		p = world_position.xz;
	}
	float distant = smoothstep(0.012, 0.092, max(length(dFdx(p)), length(dFdy(p))));
	float clouds = surface_noise(p * 0.63);
	float patches = surface_noise(p * 2.7 + 7.0);
	float grain = surface_noise(p * (finish == 3 ? vec2(65.0, 4.5) : vec2(43.0)));
	float damp = smoothstep(0.28, 0.82, clouds * 0.65 + patches * 0.35);
	vec3 color = tint.rgb * (0.72 + 0.35 * clouds + 0.17 * patches);
	float height = (grain - 0.5) * 0.002 + (patches - 0.5) * 0.003;
	float gloss = 0.88;

	if (finish == 0) {
		// Material-uniform branch: other finishes never sample this noise octave.
		float foot = 1.0 - smoothstep(0.12, 1.68 + clouds * 0.57, world_position.y);
		float soot = smoothstep(0.52, 0.89, surface_noise(p * vec2(3.2, 0.36)) * 0.8 + patches * 0.2);
		float worn = smoothstep(0.65, 0.83, patches * 0.69 + clouds * 0.31);
		color = mix(tint.rgb, color, 0.5 + 0.5 * plaster_weathering);
		color = mix(color, vec3(0.36, 0.30, 0.24) * (0.72 + grain * 0.29), worn * 0.45 * plaster_weathering);
		color *= 1.0 - soot * 0.19 * plaster_weathering - foot * (0.08 + 0.27 * damp) * plaster_weathering;
		height -= worn * 0.0025 * plaster_weathering;
	} else if (finish == 2) {
		vec2 tiles = p / vec2(0.96, 0.61);
		tiles.x += 0.5 * mod(floor(tiles.y), 2.0);
		vec2 edge = abs(fract(tiles) - 0.5);
		float seam = smoothstep(0.474, 0.506, max(edge.x, edge.y) + (patches - 0.5) * 0.027);
		float slab = detail_hash(floor(tiles));
		color *= mix(0.80, 1.17, slab);
		color = mix(color, vec3(0.091, 0.077, 0.063), seam * (1.0 - distant) * 0.55);
		height -= seam * 0.004;
		gloss = mix(0.81, 0.43, district_wetness * damp);
	} else if (finish == 3) {
		color *= 0.74 + 0.49 * grain;
		gloss = mix(0.64, 0.87, patches);
	} else if (finish == 4 || finish == 5) {
		float sparse = smoothstep(0.44, 0.74, clouds * 0.58 + patches * 0.42);
		float flecks = (grain - 0.5) * (1.0 - distant);
		vec3 soil = finish == 4 ? vec3(0.164, 0.130, 0.094) : vec3(0.132, 0.110, 0.070);
		color = mix(color, soil, sparse * (finish == 4 ? 0.52 : 0.67));
		color *= 1.0 + flecks * 0.36;
		gloss = mix(0.95, 0.72, district_wetness * damp);
	} else if (finish == 7) {
		vec2 roof = world_position.xz;
		float spacing = roof.x * 1.64 + roof.y * 0.045;
		float standing_seam = smoothstep(0.466, 0.505, abs(fract(spacing) - 0.5)) * (1.0 - distant);
		float sheet = detail_hash(vec2(floor(spacing), floor(roof.y * 0.19)));
		color *= 0.72 + sheet * 0.23 + patches * 0.19;
		color *= 1.0 - 0.33 * standing_seam;
		height += standing_seam * 0.009;
		gloss = mix(0.61, 0.35, district_wetness);
	} else if (finish == 8) {
		float oxidation = smoothstep(0.37, 0.78, clouds * 0.64 + grain * 0.36);
		color = mix(color, vec3(0.107, 0.182, 0.141), oxidation * 0.65);
		METALLIC = mix(0.69, 0.13, oxidation);
		gloss = mix(0.44, 0.80, oxidation);
	} else {
		color *= (0.76 + 0.32 * grain + 0.12 * patches);
		gloss = 0.78;
		if (finish == 6) {
			float saturation_line = 1.0 - smoothstep(-1.98, -0.84, world_position.y + (clouds - 0.5) * 0.52);
			vec2 blocks = p / vec2(1.02, 0.43);
			blocks.x += 0.5 * mod(floor(blocks.y), 2.0);
			vec2 edge = abs(fract(blocks) - 0.5);
			float joint = smoothstep(0.471, 0.503, max(edge.x, edge.y) + (patches - 0.5) * 0.019);
			color *= mix(0.80, 1.14, detail_hash(floor(blocks)));
			color = mix(color, color * 0.55, joint * (1.0 - distant));
			color = mix(color, color * vec3(0.42, 0.52, 0.45), saturation_line * 0.90);
			height -= joint * 0.006;
			gloss = mix(0.79, 0.45, saturation_line);
		}
	}
	float dampness = district_wetness * damp * (finish == 2 ? 0.36 : 0.13);
	ALBEDO = mix(color, tint.rgb * (0.87 + clouds * 0.16), distant * (finish >= 7 ? 0.34 : 0.65)) * (1.0 - dampness);
	ROUGHNESS = gloss;
	NORMAL = surface_normal(NORMAL, VERTEX, height * (1.0 - distant));
}
