float detail_hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float surface_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend *= blend * (3.0 - 2.0 * blend);
	return mix(
		mix(detail_hash(cell), detail_hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(detail_hash(cell + vec2(0.0, 1.0)), detail_hash(cell + vec2(1.0)), blend.x),
		blend.y
	);
}

vec3 surface_normal(vec3 normal, vec3 point, float bump) {
	vec3 dx = dFdx(point);
	vec3 dy = dFdy(point);
	vec3 cross_x = cross(dy, normal);
	vec3 cross_y = cross(normal, dx);
	float area = dot(dx, cross_x);
	vec3 gradient = (cross_x * dFdx(bump) + cross_y * dFdy(bump)) * sign(area);
	return normalize(max(abs(area), 0.00000001) * normal - gradient);
}
