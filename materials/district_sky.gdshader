shader_type sky;
render_mode use_half_res_pass;

uniform vec4 zenith : source_color = vec4(0.31, 0.49, 0.72, 1.0);
uniform vec4 horizon : source_color = vec4(0.72, 0.77, 0.82, 1.0);
uniform vec4 cloud_light : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform vec4 cloud_shadow : source_color = vec4(0.48, 0.56, 0.66, 1.0);
uniform vec3 sun_direction = vec3(0.4, 0.55, -0.73);
uniform vec3 moon_direction = vec3(-0.4, 0.55, 0.73);
uniform vec2 wind;
uniform float coverage = 0.0;
uniform float sun_strength = 0.8;
uniform float moon_strength = 0.0;
uniform int cloud_octaves = 4;

float hash(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float noise_at(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1)), f.x), f.y);
}

float cloud_field(vec2 p) {
	mat2 turn = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
	float shape = 0.53 * noise_at(p);
	p = turn * p + 17.1;
	shape += 0.26 * noise_at(p);
	if (cloud_octaves == 2) {
		return shape + 0.105;
	}
	p = turn * p + 17.1;
	shape += 0.14 * noise_at(p);
	if (cloud_octaves == 3) {
		return shape + 0.035;
	}
	p = turn * p + 17.1;
	return shape + 0.07 * noise_at(p);
}

void sky() {
	float height = EYEDIR.y;
	if (AT_CUBEMAP_PASS) {
		COLOR = mix(horizon.rgb, zenith.rgb, pow(abs(height), 0.48));
	} else if (AT_HALF_RES_PASS) {
		// Both noise fields have zero weight below the cloud horizon.
		// The upstream sample lights clouds only where density is nonzero.
		float opacity = 0.0;
		vec3 scattered = vec3(0.0);
		if (height > 0.015) {
			vec2 p = EYEDIR.xz * (2.9 / (max(height, 0.0) + 0.21)) + wind;
			float field = cloud_field(p);
			float threshold = mix(0.56, 0.25, coverage);
			float density = smoothstep(threshold, threshold + 0.12, field);
			opacity = density * smoothstep(0.015, 0.17, height);
			if (opacity > 0.0) {
				float upstream = cloud_field(p + sun_direction.xz * 0.24);
				float light = clamp(0.56 + (field - upstream) * 4.0 - density * 0.17, 0.0, 1.0);
				scattered = mix(cloud_shadow.rgb, cloud_light.rgb, light) * opacity;
			}
		}
		COLOR = scattered;
		ALPHA = opacity;
	} else {
		vec3 sky_color = mix(horizon.rgb, zenith.rgb, pow(max(height, 0.0), 0.48));
		sky_color *= mix(1.0, 0.66, smoothstep(0.0, 0.8, -height));
		if (sun_strength != 0.0) {
			float sunlight = max(dot(EYEDIR, sun_direction), 0.0);
			float sun = smoothstep(0.99988, 0.99995, sunlight);
			sky_color += sun_strength * vec3(1.0, 0.65, 0.36) *
				(0.28 * pow(sunlight, 26.0) + 0.38 * pow(sunlight, 260.0) + 3.2 * sun);
		}
		if (moon_strength != 0.0) {
			float moonlight = max(dot(EYEDIR, moon_direction), 0.0);
			sky_color += moon_strength * vec3(0.67, 0.77, 1.0) *
				(0.18 * pow(moonlight, 155.0) + 1.8 * smoothstep(0.99985, 0.99994, moonlight));
		}
		COLOR = sky_color * (1.0 - HALF_RES_COLOR.a) + HALF_RES_COLOR.rgb;
	}
}
