shader_type spatial;
render_mode cull_disabled;

global uniform float district_rain;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tint : source_color;
uniform bool iris = false;
uniform bool brows = false;

void fragment() {
	vec4 source = texture(atlas, UV);
	// The eye atlas includes an empty corneal patch. Use the same opaque
	// scissor as the cutout hair cards, never a blended sorting layer.
	ALPHA = source.a;
	ALPHA_SCISSOR_THRESHOLD = brows ? .32 : .40;
	float lum = dot(source.rgb, vec3(.299, .587, .114));
	float detail = 1. - smoothstep(1.5, 5.5, length(VERTEX));
	if (iris) {
		// Measured centres on the two islands in the bundled 512² blue-eye map.
		vec2 texel = UV * 512.;
		float radius = min(distance(texel, vec2(361., 152.)), distance(texel, vec2(149., 360.)));
		float edge = clamp(fwidth(radius), 1., 8.);
		float disc = 1. - smoothstep(58. - edge, 58. + edge, radius);
		float opening = 1. - smoothstep(17. - edge, 17. + edge, radius);
		float spoke = OUTPUT_IS_SRGB ? smoothstep(.065, .426, lum) : smoothstep(.004, .14, lum);
		vec3 pigment = tint.rgb * mix(.34, 1.14, spoke) * (1. - .36 * smoothstep(49., 58., radius));
		// Do not let a coarse atlas mip or a direct specular highlight
		// turn the pupil into a bright spot in a small projection.
		vec3 pupil = min(source.rgb * .70, vec3(OUTPUT_IS_SRGB ? .025 : .002));
		ALBEDO = mix(source.rgb, mix(pigment, pupil, opening), disc);
		ROUGHNESS = mix(.48, .33 + .13 * opening, detail);
		SPECULAR = mix(.22 + detail * .05, .025, opening);
	} else {
		float grain = OUTPUT_IS_SRGB ? smoothstep(.08, .49, lum) : smoothstep(.007, .20, lum);
		float rain = clamp(district_rain, 0., 1.);
		vec3 strand = tint.rgb * (brows ? (.60 + source.a * .35) : mix(.42, 2.0, grain));
		ALBEDO = strand * (1. - rain * .16);
		ROUGHNESS = clamp(.86 - grain * .19 - rain * .20, .45, .91);
		SPECULAR = .14 + .06 * rain;
		AO = .87 + .13 * grain;
	}
}
