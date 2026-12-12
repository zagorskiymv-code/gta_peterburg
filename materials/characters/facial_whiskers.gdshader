shader_type spatial;
render_mode cull_disabled;
uniform vec4 pigment : source_color;
uniform sampler2D fibres : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform float district_rain;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float taper = 1.0 - smoothstep(.76, 1., abs(u));
	float track = u * .87 + .04 * sin(v * 4. + u * 3.);
	vec3 nap = texture(fibres, vec2(track, v * .28)).rgb;
	float grain = dot(nap, vec3(.299,.587,.114));
	float breakup = sin(track * 144. + 1.3 * cos(track * 103.));
	float edge = min(v * 1.3, 1. - v) * taper;
	float coverage = smoothstep(.01, .15, edge + breakup * .047);
	ALPHA = coverage;
	ALPHA_SCISSOR_THRESHOLD = .48;
	float tone = OUTPUT_IS_SRGB ? smoothstep(.1, .52, grain) : smoothstep(.01, .19, grain);
	ALBEDO = pigment.rgb * (.48 + .62 * tone + .08 * breakup) * (1. - .13 * district_rain);
	ROUGHNESS = .91 - .1 * district_rain;
	SPECULAR = .09;
}
