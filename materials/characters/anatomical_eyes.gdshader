shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tint : source_color;

void fragment() {
	// The unmodified hero mesh includes a second, fully transparent cornea
	// mapped to the empty bottom-right island. Discard it by UV even if a
	// distant mip would bleed opaque sclera into that part of the atlas.
	vec3 sclera = texture(atlas, UV).rgb;
	vec2 texel = UV * 512.;
	vec2 offset = texel - (texel.y < texel.x ? vec2(361., 152.) : vec2(149., 360.));
	float radius = length(offset);
	float edge = clamp(fwidth(radius), 1., 8.);
	if (UV.x > .86 && UV.y > .86) {
		discard;
	}
	float disc = 1. - smoothstep(58. - edge, 58. + edge, radius);
	float opening = 1. - smoothstep(18. - edge, 18. + edge, radius);
	float lum = dot(sclera, vec3(.299, .587, .114));
	float spoke = OUTPUT_IS_SRGB ? smoothstep(.065, .426, lum) : smoothstep(.004, .14, lum);
	vec3 pigment = tint.rgb * mix(.36, .94, spoke) * (1. - .51 * smoothstep(47., 58., radius));
	vec3 pupil = min(sclera * .7, vec3(OUTPUT_IS_SRGB ? .025 : .002));
	vec3 iris = mix(pigment, pupil, opening);
	// The recessed MakeHuman iris would otherwise reflect the whole sky
	// at grazing angles. Use a small, view-dependent catchlight modulated
	// by the scene lighting, never a self-lit dot or a second blended mesh.
	float detail = 1. - smoothstep(.7, 2.5, length(VERTEX));
	vec2 highlight = offset - vec2(18., -19.) + VIEW.xy * 14.;
	float shine = 1. - smoothstep(1., 8. + .35 * edge, length(highlight));
	ALBEDO = mix(sclera * .91, iris + vec3(.32 * detail * shine), disc);
	ROUGHNESS = .62;
	SPECULAR = 0.;
}
