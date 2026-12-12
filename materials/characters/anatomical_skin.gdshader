shader_type spatial;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
render_mode sss_mode_skin;
#else
render_mode diffuse_lambert_wrap;
#endif

// UVs are shared by the MakeHuman face, neck and arm cuts. These coefficients
// locate the forehead and orbital area on that atlas, not in posed world space.
global uniform float district_rain;
uniform sampler2D dermis : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tint : source_color = vec4(0.769, 0.549, 0.435, 1.0);
uniform vec4 reference : source_color = vec4(0.769, 0.549, 0.435, 1.0);
uniform float maturity : hint_range(0.0, 1.0) = 0.0;

float oval(vec2 p, vec2 centre, vec2 radius) {
	vec2 offset = (p - centre) / radius;
	return exp(-dot(offset, offset));
}

void fragment() {
	vec3 colour = texture(dermis, UV).rgb;
	vec3 balance = tint.rgb / max(reference.rgb, vec3(.01));
	colour *= mix(vec3(1.), clamp(balance, vec3(.40), vec3(1.63)), .83);
	float detail = 1.0 - smoothstep(1.4, 5.5, length(VERTEX));
	float rain = clamp(district_rain, 0.0, 1.0);
	float gloss = 0.0;
	float creases = 0.0;
	float pore = 0.0;
	if (detail > 0.0) {
		vec2 mask = vec2(abs(UV.y - .515), UV.x);
		float forehead = oval(mask, vec2(.013, .795), vec2(.039, .019));
		float orbit = oval(mask, vec2(.038, .853), vec2(.017, .006));
		float nose = oval(mask, vec2(0., .867), vec2(.016, .020));
		// Compress the lines round the eye; do not tile them over the cheek or hand.
		float furrow = mask.y * 1080. + 2.2 * sin(mask.x * 73.) + 1.3 * sin(mask.y * 302.);
		float resolved = 1. - smoothstep(.65, 2.9, fwidth(furrow));
		float breaks = .65 + .25 * sin(UV.y * 275. + mask.y * 127.);
		creases = resolved * max(0., cos(furrow)) * (forehead + orbit) * maturity * maturity * breaks;
		float lum = dot(colour, vec3(.299, .587, .114));
		// The original albedo carries fine grain. Its local gradients perturb
		// the normal in view space, so no tangent stream or generated map is needed.
		vec2 slope = vec2(dFdx(lum), dFdy(lum));
		pore = clamp(length(slope) * 3., 0., .19);
		vec2 ridge = vec2(dFdx(creases), dFdy(creases));
		vec2 micro = clamp(.48 * slope - .023 * ridge, vec2(-.046), vec2(.046));
		NORMAL = normalize(NORMAL - vec3(micro, 0.) * detail);
		gloss = nose * .16 + forehead * .048;
		colour *= 1. - detail * (creases * .100 + orbit * .055 * maturity);
	}
	ALBEDO = colour * ((OUTPUT_IS_SRGB ? .975 : 1.) - rain * .035);
	ROUGHNESS = clamp(.68 + .05 * maturity + detail * (pore - gloss) - .15 * rain, .32, .88);
	SPECULAR = .24 + .065 * rain;
	AO = 1. - .065 * creases * detail;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Honour the project's SSS quality switch; don't turn it on globally.
	SSS_STRENGTH = detail * .095;
#endif
}
