shader_type spatial;
// Depth-tested billboards: buildings can hide a flame. No shadow or additional
// light source. Godot retains normal distance fog, unlike an on-screen marker.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

global uniform float district_lamplight;
varying float strength;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float distance_to_view = length(center);
	// The glass remains the close-up light source. At distance, its subpixel
	// projection needs a small stable footprint on the actual render target.
	float metres_per_pixel = 2.0 * max(-center.z, 0.01) / max(VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1], 0.01);
	float diameter = clamp(5.5 * metres_per_pixel, 0.68, 2.4);
	VERTEX = center + vec3(VERTEX.xy * diameter, 0.0);
	// Finish before even the lowest city-visibility horizon (410 * .65 m).
	strength = district_lamplight * smoothstep(12.0, 38.0, distance_to_view)
		* (1.0 - smoothstep(200.0, 255.0, distance_to_view));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.10, 0.53, r);
	float halo = 1.0 - smoothstep(0.03, 1.0, r);
	ALBEDO = mix(vec3(1.0, 0.35, 0.075), vec3(1.0, 0.70, 0.32), core);
	ALPHA = strength * (0.72 * core + 0.28 * halo * halo);
}
