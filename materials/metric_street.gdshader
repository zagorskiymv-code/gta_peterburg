shader_type spatial;
render_mode cull_disabled;
void fragment() {
	vec2 bay = fract(UV);
	vec2 edge = abs(bay - 0.5);
	vec3 trim = vec3(.79,.71,.56);
	vec3 wall = COLOR.rgb;
	float course = step(.95,bay.y);
	wall *= 1.0 - .18 * step(.975,fract(UV.y*6.0));
	wall = mix(wall,trim,course*.48);
	if (UV2.y > 0. && edge.x < .248 && edge.y < .345) {
		wall = trim;
		if (edge.x < .193 && edge.y < .28) {
			wall = vec3(.055,.085,.11) + vec3(.055) * bay.y;
			if (edge.x < .011 || abs(bay.y-.63)<.012) wall = vec3(.26,.17,.1);
		}
	}
	if (UV.y<.14) wall = vec3(.29,.25,.21);
	if (UV2.y > 0. && UV.y<.81 && abs(UV.x-floor(UV2.x*.5)-.5)<.31 && UV2.x>=4.) {
		wall = vec3(.15,.077,.037);
		if (edge.x<.012 || bay.y>.76) wall*=.48;
	}
	if (UV.y>max(1.,UV2.y)-.11) wall = trim;
	ALBEDO = wall;
	ROUGHNESS = .78;
}
