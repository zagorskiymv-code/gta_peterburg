shader_type canvas_item;
float hash(vec2 p){return fract(sin(dot(p,vec2(71.3,133.7)))*43758.5);}
void fragment(){
	vec2 uv=UV*.976+.012+vec2(.009*sin(TIME*.095),.005*cos(TIME*.14));
	vec3 c=texture(TEXTURE,uv).rgb;
	vec2 p=vec2(uv.x+.14*uv.y,uv.y)*vec2(190.,6.);
	p.y-=TIME*3.1;
	float rain=step(.84,hash(floor(p)))*smoothstep(.88,1.,fract(p.y))*smoothstep(.26,0.,abs(fract(p.x)-.5));
	float lamp=exp(-19.*distance(uv,vec2(.694,.197)));
	c+=vec3(1.,.51,.19)*lamp*(.13+.045*sin(TIME*9.)+.02*sin(TIME*23.));
	c+=rain*.17+(.5-hash(floor(FRAGCOORD.xy)+floor(TIME*16.)))*.026;
	COLOR=vec4(c*smoothstep(-.25,.62,uv.x),1.)*COLOR.a;
}
