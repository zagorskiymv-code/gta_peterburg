shader_type spatial;
render_mode shadows_disabled, cull_disabled, specular_disabled;
#include "res://materials/district_surface_detail.gdshaderinc"

uniform float stain_seed = 0.0;

void fragment() {
	vec2 centered = UV - 0.5;
	vec2 drift = vec2(sin(stain_seed * 2.7), cos(stain_seed * 2.3)) * 0.09;
	float broad = surface_noise(UV * 10.0 + vec2(stain_seed, 0.0));
	float grain = surface_noise(UV * 57.0);
	float stain = 1.0 - smoothstep(0.27, 0.46, length(centered * vec2(1.0, 0.70)) + broad * 0.19);
	float drops = 1.0 - smoothstep(0.028, 0.090, length(centered - drift + vec2(0.0, 0.27)) + grain * 0.045);
	ALBEDO = mix(vec3(0.026, 0.019, 0.014), vec3(0.074, 0.053, 0.024), broad);
	ROUGHNESS = 0.74 - grain * 0.18;
	ALPHA = clamp((stain * 0.58 + drops * 0.39) * (0.56 + grain * 0.44), 0.0, 0.62);
}
