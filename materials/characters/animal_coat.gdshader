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

// Only the head uses this local-space mask. Marks and wet eye highlights
// follow the skull with no floating decals or additional material surfaces.
uniform bool horse_face = false;
varying vec3 face_point;

void vertex() {
	face_point = VERTEX;
}

void horse_features(inout vec3 albedo, inout float rough, inout float spec, vec3 p) {
	float nose = 1.0 - smoothstep(-.754, -.565, p.y + p.z);
	albedo = mix(albedo, albedo * .24 + vec3(.030, .019, .016), nose);
	float lip = abs(p.y + .369 - .025 * smoothstep(-.488, -.352, p.z));
	float mouth = (1.0 - smoothstep(.001, .005, lip)) * (1.0 - smoothstep(-.401, -.357, p.z));
	albedo *= 1.0 - .65 * mouth;

	// On the two marked coats a broken blaze tapers down the bridge.
	if (coat_pattern == 1.0 || coat_pattern == 3.0) {
		float width = .009 + .024 * smoothstep(-.18, .048, p.y) + .003 * sin(77.0 * p.y);
		float blaze = (1.0 - smoothstep(width, width + .006, abs(p.x))) *
			smoothstep(.121, .163, p.y - p.z) * smoothstep(-.282, -.167, p.y) *
			(1.0 - smoothstep(.059, .104, p.y));
		albedo = mix(albedo, vec3(.70, .63, .52) * (.75 + rough * .25), blaze);
	}

	// Side of the muzzle, including a lighter raised wing above the nostril.
	vec2 snip = (p.zy - vec2(-.447, -.305)) / vec2(.035, .022);
	float nostril = length(vec2(snip.x, snip.y - .42 * snip.x + .41 * snip.x * snip.x));
	albedo *= 1.0 + .29 * (1.0 - smoothstep(1.1, 1.7, nostril));
	albedo = mix(albedo, vec3(.004, .002, .002), 1.0 - smoothstep(.67, 1.0, nostril));

	// Elliptical lid with a horizontal pupil, not a round white eyeball.
	vec2 eye = (p.zy - vec2(-.189, -.010)) / vec2(.032, .020);
	eye.y -= eye.x * .27;
	float socket = length(eye * vec2(.56, .47));
	albedo *= .43 + .57 * smoothstep(.58, 1.45, socket);
	float lid = length(vec2(eye.x, eye.y * (1.0 + .39 * abs(eye.x))));
	float cornea = 1.0 - smoothstep(.78, .99, lid);
	vec3 iris = mix(vec3(.004, .002, .001), vec3(.060, .026, .007),
		smoothstep(.28, .43, length(eye * vec2(.44, 1.0))));
	float glint = 1.0 - smoothstep(.09, .27, length(eye - vec2(-.17, .31)));
	albedo = mix(albedo, iris + vec3(.43) * glint, cornea);
	rough = mix(rough, .20, cornea);
	spec = mix(spec, .58, cornea);
}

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
	if (fur_tile == 3) {
		// Fine locks in the existing mane/tail chart, faded below pixel size.
		float strand = UV.x * 390.0 + 2.6 * sin(UV.y * 5.0 + 19.0 * UV.x);
		float visible = 1.0 - smoothstep(.4, 2.6, fwidth(strand));
		base *= 1.0 + .105 * sin(strand) * visible;
	}
	vec3 albedo = base * mix(0.66, 1.53, fiber) * (1.0 + irregular * 0.058);
	float rough = mix(0.88, 0.65, fiber) + mantle * 0.052;
	float spec = sheen;
	if (horse_face) {
		horse_features(albedo, rough, spec, face_point);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
