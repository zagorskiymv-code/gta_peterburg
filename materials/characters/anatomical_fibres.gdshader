shader_type spatial;
render_mode cull_disabled;

global uniform float district_rain;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tint : source_color;
uniform bool brows = false;

void fragment() {
	vec4 source = texture(atlas, UV);
	ALPHA = source.a;
	ALPHA_SCISSOR_THRESHOLD = brows ? .32 : .40;
	float lum = dot(source.rgb, vec3(.299, .587, .114));
	float grain = OUTPUT_IS_SRGB ? smoothstep(.08, .49, lum) : smoothstep(.007, .20, lum);
	float rain = clamp(district_rain, 0., 1.);
	vec3 strand = tint.rgb * (brows ? (.60 + source.a * .35) : mix(.42, 2.0, grain));
	ALBEDO = strand * (1. - rain * .16);
	ROUGHNESS = clamp(.86 - grain * .19 - rain * .20, .45, .91);
	SPECULAR = .14 + .06 * rain;
	AO = .87 + .13 * grain;
}
