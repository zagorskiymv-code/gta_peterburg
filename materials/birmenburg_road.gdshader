shader_type spatial;

uniform sampler2D soil : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D stone_detail : repeat_enable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float distance_along = UV.x;
	float offset = abs(UV.y);
	vec3 earth = texture(soil,p*.37).rgb;
	vec3 grain = texture(soil_detail,p*.37).rgb;
	float cloud = texture(soil,p*.049).r;
	float noise = cloud*4. + earth.r*1.6;
	float forest = smoothstep(122.,178.,distance_along);
	float side = smoothstep(3.2,5.6,offset + noise - .65);
	float track = 1.-smoothstep(.10,.36,abs(offset-.87+.08*sin(distance_along*.49)+.09*(noise-.6)));
	float verge = smoothstep(.1,.8,side);
	float grass = max(verge,.42*(1.-smoothstep(.1,.72,offset)));
	float footpath = UV.y>0. ? min(abs(UV.x-47.65),abs(UV.x-96.65)) : min(abs(UV.x-71.35),abs(UV.x-127.35));
	grass *= 1.-(1.-smoothstep(.64,1.42,footpath+noise*.32))*(1.-smoothstep(10.,14.,offset));
	float paved = (1.-smoothstep(24.,63.,distance_along+noise*5.)) + smoothstep(301.,320.,distance_along);
	paved *= 1.-smoothstep(4.5,5.1,offset);
	vec3 turf = mix(vec3(.84,1.56,.54),vec3(.39,.89,.45),forest);
	vec3 mud = earth*mix(vec3(1.63,1.56,1.31),turf,grass)*(1.36-.54*forest);
	mud *= (1.-.37*track)*(.65+.57*noise);
	float water = smoothstep(.67,.93,noise)*max(track,1.-smoothstep(.1,.59,abs(offset-5.8)));
	mud *= 1.-.33*water;
	vec3 rock = texture(stone,p*.5).rgb;
	vec3 detail = mix(grain,texture(stone_detail,p*.5).rgb,paved);
	ALBEDO = mix(mud,rock,paved);
	ROUGHNESS = mix(detail.b,.09,water*(1.-paved));
	vec2 slope = (detail.rg-.5)*(1.-water);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(slope.x,0.,slope.y));
}
