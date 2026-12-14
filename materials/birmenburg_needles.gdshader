shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

varying vec3 world;
uniform sampler2D speckle : repeat_enable, filter_linear_mipmap;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	float phase = TIME*1.35 + dot(world.xz,vec2(.51,.32));
	VERTEX.xz += vec2(sin(phase),.5*cos(phase))*.048*UV.x;
}

void fragment() {
	vec2 plane = vec2(world.x+world.z*.6,world.y+world.z*.41);
	float noise = texture(speckle,plane*.28).r;
	float grain = texture(speckle,plane*vec2(.76,.19)).r;
	float edge = abs(UV.y) / max(.001,1.-UV.x);
	float needles = fract(UV.x*23.+edge*1.6+noise*2.);
	float density = .58 + (noise+grain-.65)*1.7 + needles*.56;
	ALPHA = density-edge+.38;
	ALPHA_SCISSOR_THRESHOLD = .5;
	ALBEDO = pow(COLOR.rgb,vec3(2.2))*(.45+1.9*grain);
	ROUGHNESS = .91;
	BACKLIGHT = ALBEDO*.23;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
