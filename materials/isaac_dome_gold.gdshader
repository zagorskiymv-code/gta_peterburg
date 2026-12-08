shader_type spatial;
#include "res://materials/district_surface_detail.gdshaderinc"

varying vec3 dome_position;

void vertex() {
	dome_position = VERTEX;
}

void fragment() {
	float angle = atan(dome_position.z, dome_position.x);
	float latitude = asin(clamp(dome_position.y / 7.15, 0.0, 0.99999));
	vec2 panels = vec2(angle * 3.81972, latitude * 10.2);
	panels.x += mod(floor(panels.y), 2.0) * 0.085;
	float visibility = 1.0 - smoothstep(0.07, 0.33, max(fwidth(panels.x), fwidth(panels.y)));
	float seam = smoothstep(0.45, 0.51, abs(fract(panels.y) - 0.5)) * visibility;
	float variation = detail_hash(floor(panels)) * visibility;
	float age = surface_noise(vec2(angle * 4.0, latitude * 5.6));
	vec3 gilding = mix(vec3(0.63, 0.41, 0.15), vec3(0.81, 0.60, 0.29), 0.31 + variation * 0.37 + age * 0.28);
	ALBEDO = gilding * (1.0 - seam * 0.15);
	METALLIC = 0.63;
	ROUGHNESS = 0.39 + 0.12 * age;
}
