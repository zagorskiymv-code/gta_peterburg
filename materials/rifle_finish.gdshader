shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.25, 0.27, 0.30, 1.0);
uniform bool walnut = false;
varying vec3 model_position;

void vertex() {
	model_position = VERTEX;
}

void fragment() {
	vec2 surface = vec2(model_position.x + 0.63 * model_position.y, model_position.z);
	float fading = 1.0 - smoothstep(0.0015, 0.007, length(fwidth(surface)));
	float mottling = surface_noise(surface * vec2(65.0, 29.0));
	float scratches = surface_noise(surface * vec2(520.0, 11.0) + vec2(mottling * 0.7, 0.0));
	if (walnut) {
		float warp = surface_noise(surface * vec2(82.0, 9.0));
		float growth = surface_noise(vec2(surface.x * 355.0 + warp * 1.8, surface.y * 6.0));
		ALBEDO = tint.rgb * (0.78 + mottling * 0.32 + (growth - 0.5) * 0.37 * fading);
		ROUGHNESS = mix(0.44, 0.68, warp);
	} else {
		float wear = smoothstep(0.57, 0.89, mottling * 0.45 + scratches * 0.55) * fading;
		ALBEDO = tint.rgb * (0.86 + mottling * 0.23 + wear * 0.21);
		METALLIC = 0.72;
		ROUGHNESS = mix(0.49, 0.34, wear);
	}
}
