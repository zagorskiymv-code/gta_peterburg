shader_type spatial;
#include "res://materials/window_schedule.gdshaderinc"

uniform bool window_glass = false;
varying flat float window_glow;
uniform sampler2D diffuse : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.);
uniform float span = 2.;
uniform float metal = 0.;
uniform float glow = 0.;
uniform bool paved = false;
varying vec3 world;
varying vec3 axis;

void vertex() {
	window_glow = 0.0;
	visitor_pose = vec4(0.0);
	visitor_point = vec2(0.0);
	if (window_glass && district_lamplight != 0.0) {
		float seed = window_seed(MODEL_MATRIX[3].xyz);
		window_glow = district_lamplight * window_occupancy(seed);
		vec2 point;
		visitor_pose = window_visit(VERTEX.xy, MODEL_MATRIX, CAMERA_POSITION_WORLD, seed, window_glow, point);
		visitor_point = point;
	}
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(axis);
	bool flat_face = abs(n.y) > 0.65;
	vec3 right = abs(n.x) > abs(n.z) ? vec3(0.,0.,-sign(n.x)) : vec3(sign(n.z),0.,0.);
	if (flat_face) right = vec3(1.,0.,0.);
	vec3 up = flat_face ? vec3(0.,0.,-1.) : vec3(0.,1.,0.);
	vec2 uv = vec2(dot(world,right),-dot(world,up));
	vec3 base = texture(diffuse,uv/span).rgb;
	vec3 detail = texture(relief,uv/span).rgb;
	float dirt = texture(grime,uv*vec2(.13,.054)).r;
	float wet = smoothstep(.29,.44,dirt);
	vec2 bump = detail.rg*2.-1.;
	if (paved) {
		float pool = smoothstep(.41,.47,dirt + .04*sin(world.x*3.));
		bump *= 1.-pool;
		detail.b = mix(detail.b,.075,pool);
	}
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*(right*bump.x+up*bump.y)*.65);
	ALBEDO = base*tint*(1.13-.44*wet);
	AO = clamp(1.-length(bump)*.45,.5,1.);
	ROUGHNESS = clamp(detail.b-.12*wet,.06,1.);
	METALLIC = metal;
	float shadow = window_glass ? window_shadow() : 0.0;
	EMISSION = (glow + window_glow * (1.0 - shadow))*vec3(1.,.48,.15)*(.32+base.r*4.);
}
