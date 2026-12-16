float detail_hash_fraction(vec2 fraction) {
	vec3 v = fraction.xyx;
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float detail_hash(vec2 p) {
	return detail_hash_fraction(fract(p * 0.1031));
}

float surface_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend *= blend * (3.0 - 2.0 * blend);
	// The two x and two y fractions are shared by all four lattice corners.
	// Keep the original multiplications, dot order, hashes and blend.
	vec2 lower = fract(cell * 0.1031);
	vec2 upper = fract((cell + vec2(1.0)) * 0.1031);
	return mix(
		mix(detail_hash_fraction(lower), detail_hash_fraction(vec2(upper.x, lower.y)), blend.x),
		mix(detail_hash_fraction(vec2(lower.x, upper.y)), detail_hash_fraction(upper), blend.x),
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
