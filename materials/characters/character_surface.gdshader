shader_type spatial;

global uniform float district_rain;
global uniform float district_wetness;
uniform float wear : hint_range(0.0, 1.0) = 0.;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 sclera : source_color = vec4(0.847, 0.827, 0.788, 1.0);
uniform int finish = 0;
uniform int profile = 0;
uniform float base_roughness : hint_range(0.0, 1.0) = 0.9;
uniform float base_specular : hint_range(0.0, 1.0) = 0.18;
uniform sampler2D portrait_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D hair_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D wool_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wool_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wool_ao_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D tanned_leather_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tanned_leather = false;

varying vec3 object_metres;
varying vec3 object_normal;
varying vec3 anatomy;
varying float cloth_layout;

float grain_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float cloth_grain(vec2 p) {
	// Evaluate derivatives before branching. Only a fully filtered octave
	// can skip its four sine hashes; keep the full blend in the transition.
	float visibility = 1.0 - smoothstep(0.45, 1.35, length(fwidth(p)));
	if (visibility <= 0.0) {
		return 0.0;
	}
	vec2 cell = floor(p);
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float lower = mix(grain_hash(cell), grain_hash(cell + vec2(1, 0)), weight.x);
	float upper = mix(grain_hash(cell + vec2(0, 1)), grain_hash(cell + vec2(1, 1)), weight.x);
	return (mix(lower, upper, weight.y) - 0.5) * visibility;
}

float spot(vec2 point, vec2 center, vec2 radius) {
	vec2 delta = (point - center) / radius;
	return exp(-dot(delta, delta));
}

vec4 portrait_color(vec3 point, vec3 normal) {
	bool woman = profile == 4 || profile == 8 || profile == 9;
	bool elder = profile == 5 || profile == 10;
	bool weathered = profile == 0 || profile == 7 || profile == 11 || profile == 13;
	vec2 tile = woman ? vec2(0, 1) : (elder ? vec2(1, 1) : (weathered ? vec2(0, 0) : vec2(1, 0)));
	float eye_row = woman ? 0.409 : (elder ? 0.378 : (weathered ? 0.388 : 0.397));
	vec2 face_uv = vec2(0.50 + point.x * 4.12, eye_row + (0.176 - point.y) * 5.37);
	vec2 atlas_uv = (tile + clamp(face_uv, vec2(0.015), vec2(0.985))) * 0.5;
	float eye_width = abs(abs(point.x) - 0.037);
	float eye_gap = spot(vec2(eye_width, point.y), vec2(0.0, 0.176), vec2(0.018, 0.0065));
	float coverage = smoothstep(0.12, 0.58, -normal.z)
		* (1.0 - smoothstep(0.057, 0.078, abs(point.x)))
		* smoothstep(0.062, 0.083, point.y) * (1.0 - smoothstep(0.222, 0.247, point.y));
	coverage *= 1.0 - smoothstep(0.20, 0.75, eye_gap);
	vec3 complexion = mix(vec3(1), clamp(tint.rgb / vec3(0.42, 0.19, 0.11), 0.62, 1.65), 0.25);
	return vec4(texture(portrait_albedo, atlas_uv).rgb * complexion, coverage * 0.96);
}

vec3 fabric_relief(vec3 n, vec3 p, vec2 uv, vec2 relief) {
	vec3 dp_x = dFdx(p);
	vec3 dp_y = dFdy(p);
	vec2 du_x = dFdx(uv);
	vec2 du_y = dFdy(uv);
	float determinant = du_x.x * du_y.y - du_x.y * du_y.x;
	vec3 t = (dp_x * du_y.y - dp_y * du_x.y) * sign(determinant);
	vec3 b = (dp_y * du_x.x - dp_x * du_y.x) * sign(determinant);
	t -= n * dot(t, n);
	b -= n * dot(b, n);
	t *= inversesqrt(max(dot(t, t), 1e-12));
	b *= inversesqrt(max(dot(b, b), 1e-12));
	return normalize(n + (relief.x * t + relief.y * b) * smoothstep(1e-8, 1e-6, abs(determinant)));
}

void vertex() {
	vec3 dimensions = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	object_metres = VERTEX * dimensions;
	anatomy = VERTEX;
	object_normal = NORMAL;
	// 0 = rigid trim, 1 = bound swatch, 2 = unrolled, sewn panel.
	cloth_layout = 2.0 - step(.375, COLOR.a) - step(.75, COLOR.a);
}

void fragment() {
	vec3 albedo = tint.rgb;
	float rough = base_roughness;
	float occlusion = 1.0;
	if (finish == 6) {
		float radius = length((UV - 0.5) * 0.024);
		float width = max(fwidth(radius), 0.00015);
		vec2 eye = UV - 0.5;
		float angle = atan(eye.y, eye.x + 0.00001);
		float fibers = sin(angle * 31.0 + radius * 850.0) * sin(angle * 19.0 - radius * 1700.0);
		float detail = 1.0 - smoothstep(.3, 1.8, fwidth(radius) * 1600.0);
		vec3 iris = tint.rgb * (1.0 + fibers * .19 * detail);
		iris *= 1.0 - .60 * smoothstep(.0045, .0061, radius);
		iris = mix(iris, tint.rgb * vec3(1.22, .89, .64), spot(vec2(radius, 0.0), vec2(.0031, 0.0), vec2(.0006, 1.0)) * .42);
		iris = mix(vec3(0.009), iris, smoothstep(0.00265 - width, 0.00265 + width, radius));
		vec3 white = mix(sclera.rgb * .62, sclera.rgb * vec3(.68, .47, .44), smoothstep(.31, .49, abs(eye.x)));
		albedo = mix(iris, white, smoothstep(0.0061 - width, 0.0061 + width, radius));
	} else if (finish == 7) {
		vec2 face = vec2(abs(anatomy.x), anatomy.y);
		float pores = cloth_grain(anatomy.xy * 1250.0);
		float mottling = cloth_grain(anatomy.xy * 114.0);
		albedo *= 1.0 + pores * .11 + mottling * .09;
		rough += pores * .16;
		float front = smoothstep(0.15, 0.75, -object_normal.z);
		float cheek = spot(face, vec2(.054, .151), vec2(.020, .024)) * front;
		float nose = spot(face, vec2(.011, .143), vec2(.018, .016)) * front;
		albedo += vec3(.034, -.006, -.008) * (cheek + nose * .62);
		rough += cheek * .03 - nose * .035;
		float lip = spot(face, vec2(.0, .110), vec2(.023, .007)) * front;
		float mouth_height = .111 + .0011 * smoothstep(.009, .022, face.x);
		float mouth = spot(face, vec2(.0, mouth_height), vec2(.020, .0010)) * front;
		float corner = spot(face, vec2(.020, .112), vec2(.0032, .0023)) * front;
		float nostril = spot(face, vec2(.011, .139), vec2(.0043, .0027)) * front;
		float orbit = spot(face, vec2(.037, .176), vec2(.011, .0025)) * front;
		albedo *= 1.0 - mouth * .30 - nostril * .24 - corner * .12 - orbit * .16;
		albedo = mix(albedo, albedo * vec3(1.04, .84, .86), lip * .78);
		float under_eye = spot(face, vec2(.041, .165), vec2(.020, .0045)) * front;
		float fold_line = .138 - .78*(face.x - .021);
		float smile_fold = spot(face, vec2(.026, fold_line), vec2(.013, .0016)) * front;
		float age = (profile == 5 || profile == 10) ? .22 : .06;
		float fine_lines = sin(face.y*1330.0 + face.x*81.0) * (1.0 - smoothstep(.4, 2.8, fwidth(face.y*1330.0)));
		float forehead = spot(face, vec2(.028, .211), vec2(.041, .015)) * front;
		albedo *= 1.0 - under_eye*(.035 + age*.29) - smile_fold*age - max(fine_lines,0.0)*forehead*age*.27;
		if (profile == 0 || profile == 7 || profile == 11 || profile == 13) {
			float stubble = spot(face, vec2(.031, .092), vec2(.041, .026)) * front;
			albedo = mix(albedo, albedo * vec3(.71, .76, .80), stubble*(.32 + pores*.64));
		}
		vec4 portrait = portrait_color(anatomy, object_normal);
		albedo = mix(albedo, portrait.rgb, portrait.a);
	} else if (finish == 2) {
		float sweep = anatomy.x + .49 * anatomy.z + .26 * anatomy.y;
		float flow = sweep * 1260.0 + 3.4 * sin(anatomy.y * 36.0 + anatomy.z * 19.0);
		float strands = cos(flow) * (1.0 - smoothstep(.35, 2.7, fwidth(flow)));
		vec2 comb = vec2(sweep * 17.0, anatomy.y * 8.0 + anatomy.z * 2.0);
		vec2 swatch = 1.0 - abs(fract(comb * 0.5) * 2.0 - 1.0);
		vec3 photo = textureGrad(hair_albedo, vec2(.507) + swatch * .486,
			dFdx(comb) * .486, dFdy(comb) * .486).rgb;
		float tone = dot(photo, vec3(.299, .587, .114));
		albedo *= mix(.70, 1.45, smoothstep(.034, .26, tone)) * (1.0 + strands * .05);
		rough = mix(rough, 0.7, smoothstep(.01, .35, tone) * 0.52);
	} else if (finish == 1) {
		float pores = cloth_grain(anatomy.xy * 1080.0);
		albedo *= 1.0 + pores * .08;
		rough += pores * .12;
	} else {
		float bound = min(cloth_layout, 1.0);
		// VERTEX is already posed. Pin not only the PBR maps but also their
		// grain, dye and hide patina to the same rest-pose fibres.
		vec2 projection = object_metres.xy + object_metres.z * vec2(.71, .55);
		vec2 grain_uv = mix(projection, UV2, bound);
		float low = bound * (1. - smoothstep(.20, .52, UV2.y));
		float wet = clamp(district_rain * .78 + low * district_wetness * .54, 0., 1.);
		float grazing = 1. - clamp(dot(NORMAL, VIEW), 0., 1.);
		float sheen = grazing * grazing * (1. - wet * .60);
		float scale = finish == 5 ? 320.0 : (finish == 3 ? 170.0 : 235.0);
		float grain = cloth_grain(grain_uv * scale);
		albedo *= 1.0 + grain * (finish == 0 ? .034 : .017);
		rough += grain * (finish == 3 ? .055 : .035);
		if (finish == 3) {
			float patina = cloth_grain(grain_uv * 31.0);
			albedo *= 1.0 + patina*.23 + grain*.14;
			rough += patina * .19;
			if (use_tanned_leather) {
				vec2 hide_uv = grain_uv * 4.0;
				vec3 dye = texture(tanned_leather_albedo, hide_uv).rgb;
				float grain_value = dot(dye, vec3(.299, .587, .114));
				if (OUTPUT_IS_SRGB) grain_value *= .45;
				albedo *= mix(.74, 1.24, smoothstep(.16, .37, grain_value));
				rough += .07 + (grain_value - .24) * .28;
			}
		}
		if (finish == 8 || finish == 11) {
			// Soft felt versus combed silk plush on top hats and narrow ribbons.
			// Silk catches a broader, brighter grazing highlight. Filter the
			// horizontal ribs away before they can shimmer on distant hats.
			if (finish == 11) {
				float rib = grain_uv.y * 1990.;
				float ribbing = sin(rib) * (1. - smoothstep(.5, 3., fwidth(rib)));
				albedo *= 1. + .047 * ribbing;
				rough += .06 * ribbing;
			}
			albedo = mix(albedo, sqrt(albedo), sheen * (finish == 11 ? .22 : .051));
		}
		if (finish == 9) {
			float line = UV.x * 30.0;
			float edge = max(fwidth(line), 0.045);
			float stripe = (1.0 - smoothstep(0.06, 0.06 + edge, abs(fract(line) - 0.5)))
				* (1.0 - smoothstep(0.3, 0.8, edge));
			albedo = mix(albedo, albedo * vec3(1.16, 1.15, 1.13), stripe);
		}
		if (finish == 0 || finish == 5 || finish == 9 || finish == 10) {
			vec2 cloth_uv = grain_uv * (finish == 5 ? 3.2 : 2.45);
			if (finish == 10) {
				// 32 repeats in the weave tile. Keep its uneven warp, but fit
				// a small 3.5 x 2.6 mm repeat instead of 17 mm checker squares.
				cloth_uv = grain_uv * vec2(8.9, 12.);
			}
			vec3 textile = texture(wool_albedo, cloth_uv).rgb;
			vec2 fabric_channels = texture(wool_ao_roughness, cloth_uv).rg;
			float dye = sin(grain_uv.y * 19.) * sin(grain_uv.x * 17. - grain_uv.y * 7.);
			float weave = dot(textile, vec3(.299, .587, .114));
			// These PBR maps contain no garment dye. Normalize each to its own
			// measured reflectance; GL Compatibility returns sRGB, not linear.
			bool plain = finish == 5 || finish == 10;
			float neutral = OUTPUT_IS_SRGB ? (plain ? .400 : .461) : (plain ? .133 : .180);
			float relief_scale = OUTPUT_IS_SRGB ? 1.20 : 1.48;
			float mottling = clamp((weave - neutral) * relief_scale, -.19, .17);
			albedo *= (.95 + mottling) * (1. + dye * (plain ? .025 : .046));
			rough = mix(rough, fabric_channels.g, 0.68);
			occlusion = mix(1.0, fabric_channels.r, 0.54);
			vec2 relief = (texture(wool_normal, cloth_uv).xy * 2.0 - 1.0) * 0.45;
			float near_weave = 1. - smoothstep(3., 11., length(VERTEX));
			NORMAL = fabric_relief(NORMAL, VERTEX, cloth_uv, relief * near_weave);
			float nap = clamp(.35 + .27 * dye + weave, 0., 1.) * wear;
			albedo = mix(albedo, albedo * .89 + tint.rgb * .20, nap);
			rough += .06 * nap;
			// Light scattered by the wool nap lifts folds without turning dark
			// broadcloth into polished leather. A plain weave stays more matte.
			albedo *= 1. + sheen * (plain ? .10 : .31);
			if (cloth_layout > 1.5) {
				// UV measures signed distance from the side seam and height above
				// the turned hem. Press in the join and bring up the raised edge.
				vec2 footprint = fwidth(UV);
				vec2 dist = abs(UV - vec2(0., .014));
				float edge = min(dist.x, dist.y);
				float px = dist.x < dist.y ? footprint.x : footprint.y;
				float visible = 1. - smoothstep(.006, .024, px);
				float seam = 1. - smoothstep(.0008, .003 + px, edge);
				float roll = 1. - smoothstep(.001, .005 + px, abs(edge - .006));
				float rim = 1. - smoothstep(0., .016, UV.y);
				albedo *= 1. + visible * (.105 * roll - .235 * seam - .13 * rim);
				occlusion *= 1. - .18 * visible * seam;
			}
		}
		albedo *= 1. - wet * (finish == 3 ? .13 : .22);
		rough -= wet * (finish == 3 ? .18 : .11);
	}
	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.15, 1.0);
	METALLIC = 0.0;
	SPECULAR = base_specular;
	AO = occlusion;
}
