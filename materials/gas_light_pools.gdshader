shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

// Only a thin empty proxy at street grade is rasterised. Reconstruct the real
// receiver, including kerbs and sloping bridge paving. No screen-colour copy.
global uniform float district_lamplight;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D wall_depth : filter_linear, repeat_enable;
uniform float radius;
uniform vec2 handoff = vec2(0.0, 0.01);

varying flat vec3 source;
varying flat float row;
varying flat float strength;

void vertex() {
	source = MODEL_MATRIX[3].xyz + vec3(0.0, 2.78, 0.0);
	float distance_to_view = length(CAMERA_POSITION_WORLD - source);
	row = (float(INSTANCE_ID) + 0.5) / float(textureSize(wall_depth, 0).y);
	float far_share = smoothstep(handoff.x, handoff.y, distance_to_view);
	float mantle = 0.93 + 0.12 * fract(dot(source.xz, vec2(0.37, 0.13)));
	strength = district_lamplight * mantle * mix(0.04, 1.0, far_share)
		* (1.0 - smoothstep(200.0, 255.0, distance_to_view));
	if (strength <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 receiver = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec3 down = receiver - source;
	// Derivatives still use the full fragment quad across each boundary.
	// Only actual receivers need their normal and sector lookup.
	vec3 dx = dFdx(down);
	vec3 dy = dFdy(down);
	float r2 = dot(down.xz, down.xz);
	float h = -down.y;
	if (h <= 2.15 || h >= 3.4 || r2 >= radius * radius) {
		discard;
	}
	vec3 n = cross(dx, dy);
	if (n.y * n.y < 0.60 * dot(n, n)) {
		discard;
	}
	float span = sqrt(r2);
	float u = atan(down.z, down.x + 0.00001) / TAU + 0.5 / float(textureSize(wall_depth, 0).x);
	float wall = textureLod(wall_depth, vec2(u, row), 0.0).r * radius;
	float mask = (1.0 - smoothstep(wall - 0.35, wall, span))
		* smoothstep(2.15, 2.45, h) * (1.0 - smoothstep(3.18, 3.40, h));
	// A warm downward lobe with Lambert falloff, feathered cutoff, and
	// atmospheric distance fog rather than a floating ring around the pole.
	float cosine = h * inversesqrt(h * h + r2);
	float cone = cosine * cosine * cosine * (1.0 - smoothstep(0.40, 1.0, r2 / (radius * radius)));
	ALBEDO = OUTPUT_IS_SRGB ? vec3(0.292, 0.168, 0.067) : vec3(0.113, 0.051, 0.016);
	ALPHA = strength * cone * mask;
}
