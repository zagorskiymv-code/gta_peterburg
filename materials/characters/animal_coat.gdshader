shader_type spatial;

uniform vec4 coat : source_color = vec4(0.35, 0.22, 0.15, 1.0);
uniform vec4 marking : source_color = vec4(0.55, 0.40, 0.30, 1.0);
uniform float stripes = 0.0;
uniform float countershade = 0.4;
uniform float sheen = 0.24;
uniform float dark_lower_leg = 0.0;
uniform sampler2D fur_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int fur_tile = 0;
uniform float coat_pattern = 0.0;

void fragment() {
	float around = UV.x * TAU;
	float belly = smoothstep(0.18, 0.97, -sin(around));
	float mantle = smoothstep(0.24, 0.98, sin(around));
	float irregular = sin(UV.y * 19.0 + cos(around * 3.0) * 0.7);
	vec2 tile = vec2(float(fur_tile % 2), float(fur_tile / 2));
	// Mirroring keeps the longitudinal seam and the rim of each swatch out of view.
	vec2 fibers = UV * vec2(3.0, 1.55);
	vec2 mirrored = 1.0 - abs(fract(fibers * 0.5) * 2.0 - 1.0);
	vec3 photo = textureGrad(fur_albedo, (tile + mix(vec2(.012), vec2(.988), mirrored)) * .5,
		dFdx(fibers) * .49, dFdy(fibers) * .49).rgb;
	float fiber_tone = dot(photo, vec3(.299, .587, .114));
	float marks = sin(around * 3.0 + UV.y * 11.0 + coat_pattern) * cos(UV.y * 7.0 - around);
	float band = sin(UV.y * 45.0 + 2.35 * cos(around * 2.0 + coat_pattern) + irregular + marks * 1.5);
	float stripe = smoothstep(0.12, 0.88, band) * (1.0 - belly);
	vec3 base = mix(coat.rgb, marking.rgb, belly * countershade);
	base *= (1.0 - 0.17 * mantle - stripes * stripe) * (1.0 + marks * 0.055);
	base *= 1.0 - dark_lower_leg * smoothstep(0.35, 0.92, UV.y);
	float fiber = smoothstep(0.037, 0.31, fiber_tone);
	ALBEDO = base * mix(0.66, 1.53, fiber) * (1.0 + irregular * 0.058);
	ROUGHNESS = mix(0.88, 0.65, fiber) + mantle * 0.052;
	SPECULAR = sheen;
}
