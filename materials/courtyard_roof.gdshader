shader_type spatial;

uniform vec4 roof_color : source_color = vec4(0.31, 0.41, 0.36, 1.0);

void fragment() {
	float panel = UV.x / 0.86;
	float seam_distance = abs(fract(panel + 0.5) - 0.5);
	float seam = 1.0 - smoothstep(0.015, 0.015 + max(fwidth(panel), 0.015), seam_distance);
	float detail = 1.0 - smoothstep(0.15, 0.65, fwidth(panel));
	float panel_variation = sin(floor(panel + 0.5) * 2.71) * 0.025;
	ALBEDO = roof_color.rgb * (1.0 + detail * (panel_variation - seam * 0.23));
	ROUGHNESS = 0.84;
}
