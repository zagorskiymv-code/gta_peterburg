shader_type sky;

// GLES fallback. Reuse the district clock and weather palette.
uniform vec4 zenith : source_color;
uniform vec4 horizon : source_color;
uniform vec3 sun_direction;
uniform float sun_strength;
uniform float coverage;

void sky() {
	float t = pow(abs(EYEDIR.y), 0.48);
	float light = max(dot(EYEDIR, sun_direction), 0.0);
	COLOR = mix(horizon.rgb, zenith.rgb, t)
			+ vec3(1., .86, .65) * sun_strength * (1.0 - coverage)
			* (.35 * pow(light, 30.) + 2. * smoothstep(.99984, .99995, light));
}
