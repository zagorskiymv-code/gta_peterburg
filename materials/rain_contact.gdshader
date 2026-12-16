shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Each instance is a cached, world-space contact, NOT an unconstrained particle.
// One little mesh carries a falling ribbon, impact ring and three tiny crown droplets.
// No physics lookup or per-drop CPU animation runs on a rendered frame.
uniform float rain_clock = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float ceiling_y = 10.0;
uniform vec2 field_min = vec2(0.0);
uniform vec2 field_max = vec2(0.0);
varying float opacity;
varying float part;

float hash1(float n) { return fract((n * 0.61803399 + 0.173) * 1.324718); }

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 contact = MODEL_MATRIX[3].xyz;
	float kind = INSTANCE_CUSTOM.a; // normalized even on Compatibility: 0 unknown, 0.5 solid, 1 water
	// Unknown contacts and density/field rejects collapse to the same point.
	// Don't run the fall and impact clock at every vertex of a dormant drop.
	bool valid = (kind > 0.25 && strength > hash1(id + 37.0)
		&& all(greaterThanEqual(contact.xz, field_min)) && all(lessThan(contact.xz, field_max)));
	part = UV2.x;
	opacity = 0.0;
	vec3 p = vec3(0.0);
	float height = clamp(ceiling_y - contact.y, 0.0, 80.0);
	// Water only has the ribbon and impact ring, not solid crown drops.
	// Keep the same inactive vertex/opacity without advancing their clock.
	if (valid && height > 0.10 && (part < 1.5 || kind < 0.75)) {
		vec3 camera_right = INV_VIEW_MATRIX[0].xyz;
		float speed = mix(13.5, 19.0, hash1(id + 15.0));
		float fall_time = height / speed;
		float impact_time = (kind > 0.75) ? 0.27 : 0.16;
		float period = fall_time + impact_time + mix(0.04, 0.21, hash1(id + 921.0));
		float phase = mod(rain_clock + INSTANCE_CUSTOM.b * period, period);
		if (part < 0.5 && phase < fall_time) {
			// Lower end reaches the contact. No vertex ever extends below it.
			float above = max(0.0, height - phase * speed);
			vec3 right = normalize(vec3(camera_right.x, 0.0, camera_right.z) + vec3(0.0001, 0.0, 0.0));
			p = vec3(0, above + UV.y * 0.29, 0) + right * (UV.x - 0.5) * 0.016;
			p.x -= UV.y * min(above, 0.25) * 0.075;
			opacity = 0.34;
		} else if (part > 0.5 && phase >= fall_time) {
			float life = clamp((phase - fall_time) / impact_time, 0.0, 1.0);
			if (life < 1.0) {
				// The ribbon and dormant crown vertices never use a surface basis.
				vec2 n_xz = INSTANCE_CUSTOM.rg * 2.0 - 1.0;
				vec3 normal = normalize(vec3(n_xz.x, sqrt(max(0.001, 1.0 - dot(n_xz, n_xz))), n_xz.y));
				vec3 camera_up = INV_VIEW_MATRIX[1].xyz;
				vec3 ground_x = normalize(cross(normal, vec3(0.0, 0.0, 1.0)));
				vec3 ground_z = normalize(cross(ground_x, normal));
				float spread = mix(0.05, 0.095, hash1(id + 291.0));
				if (part < 1.5) {
					float radius = (kind > 0.75 ? 2.0 : 1.0) * spread * mix(0.19, 1.0, life);
					p = ground_x * (UV.x * 2.0 - 1.0) * radius + ground_z * (UV.y * 2.0 - 1.0) * radius + normal * (kind > 0.75 ? 0.027 : 0.009);
					opacity = 0.66 * (1.0 - life);
				} else if (kind < 0.75) {
					float a = 6.28318 * (INSTANCE_CUSTOM.b + UV2.y / 3.0);
					p = (ground_x * cos(a) + ground_z * sin(a)) * spread * (life + 0.10);
					p += normal * (0.012 + spread * 4.2 * life * (1.0 - life));
					p += camera_right * (UV.x - 0.5) * 0.019 + camera_up * (UV.y - 0.5) * 0.024;
					opacity = 0.74 * (1.0 - life);
				}
			}
		}
	}
	VERTEX = p;
}

void fragment() {
	float alpha = opacity;
	if (part > 0.5) {
		float r = length(UV * 2.0 - 1.0);
		if (part < 1.5) {
			float aa = max(fwidth(r), 0.04);
			alpha *= 1.0 - smoothstep(0.09, 0.09 + aa, abs(r - 0.72));
		} else {
			alpha *= 1.0 - smoothstep(0.65, 1.0, r);
		}
	}
	if (alpha < 0.005) { discard; }
	ALBEDO = part < 0.5 ? vec3(0.56, 0.65, 0.74) : vec3(0.71, 0.80, 0.85);
	ALPHA = alpha;
}
