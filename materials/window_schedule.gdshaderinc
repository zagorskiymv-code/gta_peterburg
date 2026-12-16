global uniform float district_lamplight;
global uniform float district_minutes;

const float ROOM_INTERVAL = 24.0;

// Sample each room on its own schedule. Both sides of a fade use the
// same clock slot so the lighting also survives a save or a time skip.
float room_light(float seed, float slot) {
	float roll = fract(sin(seed * 413.17 + slot * 17.73) * 15731.31);
	float hour = mod(slot * ROOM_INTERVAL, 1440.0) / 60.0;
	float late = smoothstep(21.0, 24.0, hour) + 1.0 - smoothstep(4.0, 7.0, hour);
	return step(roll, mix(0.42, 0.12, late));
}

float window_seed(vec3 center) {
	return fract(sin(dot(center, vec3(12.13, 37.51, 21.63))) * 42161.7);
}

float window_occupancy(float pane_seed) {
	float clock = district_minutes / ROOM_INTERVAL + pane_seed;
	float slot = floor(clock);
	// The previous binary state has zero weight once this room's fade ends.
	float phase = fract(clock);
	float lit = room_light(pane_seed, slot);
	if (phase >= 0.065) {
		return lit;
	}
	return mix(room_light(pane_seed, slot - 1.0), lit, smoothstep(0.0, 0.065, phase));
}

// Window boxes use a unit mesh. Project the figure in metres behind the
// glass, so its proportions survive different frame sizes and rotations.
varying vec2 visitor_point;
varying flat vec4 visitor_pose; // proximity, glance, profile, build

vec4 window_visit(vec2 local, mat4 model, vec3 eye, float seed, float light, out vec2 point) {
	point = vec2(0.0);
	float range_to_eye = distance(model[3].xyz, eye);
	if (light <= 0.001 || range_to_eye > 65.0) {
		return vec4(0.0);
	}
	vec2 size = vec2(length(model[0].xyz), length(model[1].xyz));
	// Exclude cellar lights, narrow sidelights, shop fronts and factory bays.
	if (size.x < 0.54 || size.x > 1.45 || size.y < 0.9 || size.y > 1.95) {
		return vec4(0.0);
	}

	// Keep the entire visit within the steady part of one lighting slot.
	float clock = district_minutes / ROOM_INTERVAL + seed;
	vec4 choice = fract(sin(seed * vec4(93.7, 37.3, 83.1, 23.9)
			+ floor(clock) * vec4(3.1, 7.5, 11.7, 5.3)) * 1245.7);
	float duration = 7.0 + 4.0 * choice.y;
	float t = fract(clock) * ROOM_INTERVAL - 2.0 - choice.z * (ROOM_INTERVAL - 4.0 - duration);
	if (choice.x >= 0.42 || t <= 0.0 || t >= duration) {
		return vec4(0.0);
	}

	float side = choice.w < 0.5 ? -1.0 : 1.0;
	float arrive = smoothstep(0.0, 2.1, t);
	float leave = smoothstep(duration - 2.2, duration, t);
	float near_glass = (arrive - leave) * (1.0 - smoothstep(48.0, 65.0, range_to_eye));
	float pause = clamp((t - 2.1) / (duration - 4.3), 0.0, 1.0);
	float look = smoothstep(0.03, 0.38, pause) - 1.65 * smoothstep(0.55, 0.94, pause);
	look *= 1.0 - leave;
	float step_bob = 0.022 * sin(t * 11.0) * (1.0 - near_glass);
	float shift = mix(size.x * 0.5 + 0.34, size.x * 0.21, near_glass);
	float build = fract(seed * 39.7);
	float head_y = 0.038 + 0.076 * build + step_bob + 0.006 * sin(t * 2.6);
	point = local * size - vec2(side * (shift - 0.026 * look), head_y);
	return vec4(near_glass, -side * look, side * (leave + arrive - 1.0), build);
}

// Soft signed edges simulate light scattered by curtains. The outside
// reflection stays on top of the shadow, as do the physical muntins.
float window_shadow() {
	float proximity = visitor_pose.x;
	if (proximity <= 0.0) {
		return 0.0;
	}
	float look = visitor_pose.y;
	float profile = visitor_pose.z;
	float build = visitor_pose.w;
	vec2 p = visitor_point / (0.78 + 0.22 * proximity);
	// The head turns before the shoulders. The neck and coat tilt with
	// the shift in weight, while the waist remains almost stationary.
	float turn = clamp(look + profile, -1.0, 1.0);
	float lean = 0.042 * look + 0.048 * profile + 0.024 * (build - 0.5);
	vec2 h = p - vec2(lean, -0.024 * abs(look));
	h.y += h.x * 0.21 * look;
	float hair = length((h + vec2(0.011 * turn, -0.029)) * vec2(1.0, 0.92)) - 0.104;
	float jaw = length((h - vec2(0.021 * turn, -0.041)) * vec2(1.0, 0.86)) - 0.078;
	float nose = length((h - vec2(0.098 * turn, -0.024)) * vec2(1.0, 0.76)) - 0.021;
	float neck = max(abs(p.x - lean * 0.76) - 0.055, abs(p.y + 0.15) - 0.073);
	float shape = min(min(hair, jaw), min(neck, nose));
	if (build < 0.44) {
		float bun = length(h - vec2(-0.109 * turn, 0.071)) - 0.055;
		shape = min(shape, bun);
	}

	float width = mix(0.19, 0.245, build) - 0.055 * abs(profile);
	float x = p.x - lean * smoothstep(-0.66, -0.15, p.y) * 0.58;
	float y = p.y + x * 0.13 * turn;
	float collar = max(abs(x) - 0.074, abs(y + 0.174) - 0.035);
	float shoulders = y + 0.155 + 0.44 * abs(x);
	float sleeves = abs(x) - width - 0.016 * sin(13.0 * y) + 0.04 * smoothstep(-0.49, -0.21, y);
	float coat = max(shoulders, sleeves) + 0.018 * (1.0 - smoothstep(0.0, 0.06, abs(shoulders - sleeves)));
	shape = min(shape, min(collar, coat));
	float softness = mix(0.065, 0.024, proximity);
	return 0.79 * smoothstep(0.0, 0.75, proximity) * (1.0 - smoothstep(-softness, softness, shape));
}
