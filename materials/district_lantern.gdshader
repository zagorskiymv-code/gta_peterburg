shader_type spatial;

global uniform float district_lamplight;
varying vec3 pane;

void vertex() {
	pane = VERTEX;
}

void fragment() {
	float y = pane.y / 0.36 + 0.5;
	float flame = exp(-12.0 * (y - 0.32) * (y - 0.32));
	float grazing = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0);
	ALBEDO = mix(vec3(0.14, 0.16, 0.14), vec3(0.28, 0.30, 0.26), grazing);
	ROUGHNESS = 0.42;
	EMISSION = vec3(1.0, 0.51, 0.19) * district_lamplight * (0.13 + flame * 0.96);
}
