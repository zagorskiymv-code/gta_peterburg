shader_type spatial;
render_mode specular_disabled;

uniform sampler2D facade_pattern : source_color, repeat_enable, filter_linear_mipmap;

void fragment() {
	vec3 painted = COLOR.rgb;
	ALBEDO = painted * mix(vec3(1.0), texture(facade_pattern, UV).rgb, COLOR.a);
	ROUGHNESS = 1.0;
}
