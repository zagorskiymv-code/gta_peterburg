shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = TIME * 1.45 + dot(world.xz, vec2(0.7, 0.43));
	float sway = min(VERTEX.y * VERTEX.y * 0.003, 0.065);
	VERTEX.xz += vec2(sin(phase), cos(phase * 0.78)) * sway;
}

void fragment() {
	vec3 leaf_color = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		leaf_color = pow((leaf_color + 0.055) / 1.055, vec3(2.4));
	}
	ALBEDO = leaf_color;
	ROUGHNESS = 0.88;
	SPECULAR = 0.20;
	BACKLIGHT = leaf_color * 0.28;
}
