shader_type spatial;

uniform vec4 tint : source_color = vec4(0.35, 0.37, 0.31, 1.0);
uniform int finish = 0;
uniform float metalness = 0.0;
uniform float matte = 0.65;

varying vec3 model_point;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float surface_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(cell), grain(cell + vec2(1, 0)), blend.x),
		mix(grain(cell + vec2(0, 1)), grain(cell + vec2(1)), blend.x), blend.y);
}

float detail_visibility(vec2 pattern) {
	return 1.0 - smoothstep(0.32, 1.5, length(fwidth(pattern)));
}

// Do not evaluate four hash taps for a feature already filtered to zero.
float filtered_noise(vec2 uv, float mid) {
	float weight = detail_visibility(uv);
	if (weight <= 0.0) {
		return 0.0;
	}
	return (surface_noise(uv) - mid) * weight;
}

void vertex() {
	model_point = VERTEX;
}

void fragment() {
	vec3 p = model_point;
	vec2 panel = vec2(p.x + p.z * 0.68, p.y + p.z * 0.43);
	float blotches = surface_noise(panel * 13.0) - 0.5;
	vec2 fine_uv = panel * 570.0;
	float pores = filtered_noise(fine_uv, 0.5);
	vec3 base = tint.rgb * (1.0 + 0.17 * blotches + 0.09 * pores);
	float rough = matte + blotches * 0.10;
	float ao = 1.0;
	if (finish == 0) {
		float dirt = smoothstep(0.02, 0.37, -p.y + (blotches * 0.17));
		float marks = smoothstep(0.92, 0.99, surface_noise(panel * vec2(165.0, 38.0)));
		base *= 1.0 - dirt * 0.30;
		base += (marks * 0.026 + pores * 0.012) * (1.0 - dirt);
		rough += dirt * 0.27;
	} else if (finish == 1) {
		float patina = smoothstep(0.22, 0.68, surface_noise(panel * 28.0));
		float polish = filtered_noise(panel * vec2(115.0, 690.0), 0.5);
		base *= mix(vec3(0.71, 0.66, 0.51), vec3(1.19, 1.17, 1.06), patina);
		base += 0.034 * polish;
		rough += (1.0 - patina) * 0.24;
	} else if (finish == 2) {
		vec2 fibres = panel * vec2(345.0, 23.0);
		float rings = sin(fibres.x + sin(p.y * 22.0) * 2.2 + surface_noise(panel * 17.0));
		base *= 1.0 + rings * 0.19 * detail_visibility(fibres);
	} else if (finish == 3) {
		vec2 pebble = panel * 390.0;
		float grain_value = filtered_noise(pebble, 0.0);
		base *= 0.94 + grain_value * 0.28;
		rough += grain_value * 0.14;
	} else if (finish == 4) {
		float shoulder = smoothstep(0.044, 0.078, abs(p.x));
		float across = abs(UV.y * 2.0 - 1.0);
		vec2 tread_uv = vec2(UV.x * 45.0 - across * 1.10, UV.y);
		float channel = (1.0 - smoothstep(0.08, 0.23, abs(fract(tread_uv.x) - 0.5)))
			* (1.0 - smoothstep(0.57, 0.91, across)) * detail_visibility(tread_uv);
		base *= 0.84 + pores * 0.24 + smoothstep(-0.15, 0.4, blotches) * 0.36;
		base += vec3(0.008, 0.007, 0.006) * shoulder;
		base *= 1.0 - channel * 0.43;
	} else if (finish == 5) {
		vec2 grid = vec2(p.x, p.y) * vec2(173.0, 128.0);
		vec2 rib = 1.0 - smoothstep(vec2(0.13), vec2(0.31), abs(fract(grid) - 0.5));
		float wire = mix(0.38, max(rib.x, rib.y), detail_visibility(grid));
		base *= mix(0.26, 1.41, wire);
		ao = mix(0.55, 1.0, wire);
	}
	ALBEDO = max(base, vec3(0.0));
	METALLIC = metalness;
	ROUGHNESS = clamp(rough, 0.16, 1.0);
	AO = ao;
}
