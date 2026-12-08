shader_type spatial;

uniform vec4 coat : source_color = vec4(0.35, 0.22, 0.15, 1.0);
uniform vec4 marking : source_color = vec4(0.55, 0.40, 0.30, 1.0);
uniform float stripes = 0.0;
uniform float countershade = 0.4;
uniform float sheen = 0.24;

void fragment() {
	float around = UV.x * TAU;
	float belly = smoothstep(0.18, 0.97, -sin(around));
	float mantle = smoothstep(0.24, 0.98, sin(around));
	float irregular = sin(UV.y * 19.0 + cos(around * 3.0) * 0.7);
	float band = sin(UV.y * 56.0 + 2.0 * cos(around * 2.0) + irregular * 0.6);
	float stripe = smoothstep(0.12, 0.88, band) * (1.0 - belly);
	vec3 base = mix(coat.rgb, marking.rgb, belly * countershade);
	base *= 1.0 - 0.13 * mantle - stripes * stripe;
	float grain_phase = UV.y * 1200.0 + 2.0 * sin(around * 37.0);
	float grain = sin(grain_phase) * (1.0 - smoothstep(0.45, 2.5, fwidth(grain_phase)));
	ALBEDO = base * (1.0 + 0.034 * grain + irregular * 0.024);
	ROUGHNESS = 0.82 + mantle * 0.055 + 0.024 * grain;
	SPECULAR = sheen;
}
