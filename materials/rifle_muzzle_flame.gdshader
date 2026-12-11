shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float along = UV.y;
	float taper = pow(1.0 - along, 1.45) * smoothstep(0.0, 0.15, along);
	float flicker = 0.8 + 0.2 * sin(along * 32.0 + intensity * 12.0);
	float edge = abs(p.x + sin(along * 20.0) * 0.035);
	float plume = (1.0 - smoothstep(taper * 0.19, taper * flicker + 0.001, edge));
	float heat = plume * (1.0 - along);
	ALBEDO = mix(vec3(1.0, 0.27, 0.045), vec3(1.0, 0.91, 0.69), heat) * (1.0 + heat * 1.4);
	ALPHA = plume * intensity * (1.0 - smoothstep(0.62, 1.0, along));
}
