shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Original procedural materials, sized in world metres. No decals, scrolling
// textures, per-kerbstone geometry or extra surfaces on top of the carriageway.
global uniform float district_wetness;
global uniform float district_rain;
uniform vec4 stone : source_color;
uniform vec2 module;
uniform int pattern; // 0 field cobble, 1 dressed setts, 2 end grain, 3 flags, 4 lane setts
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
float h(vec2 p){return fract(sin(dot(mod(p,vec2(367.0)),vec2(27.27,87.31)))*4375.13);}
float weathering(vec2 p){
 vec2 a=floor(p), t=smoothstep(vec2(0.),vec2(1.),fract(p));
 return mix(mix(h(a),h(a+vec2(1,0)),t.x),mix(h(a+vec2(0,1)),h(a+vec2(1)),t.x),t.y);
}
void fragment(){
 vec2 uv=wp.xz/module;
 // Measure the footprint before staggering rows to avoid seams in the distance.
 vec2 footprint=fwidth(uv);
 float age=weathering(wp.xz*0.85);
 // Setts and end-grain wood never consume this noise octave.
 float fleck=0.0;
 bool lipped=pattern==3 || pattern==0 || pattern==4;
 if(lipped){fleck=weathering(wp.xz*13.0);}
 if(pattern==0 || pattern==3){uv+=(fleck-0.5)*(pattern==0?0.052:0.009);}
 if(pattern==4){uv.y+=0.04*sin(wp.x*5.0+wp.z);}
 float row=floor(uv.y);
 uv.x+=mod(row,2.0)*0.5;
 if(pattern==0){uv.x+=0.22*h(vec2(row,3.0)); uv.y+=0.035*sin(wp.x*8.0+row);}
 if(pattern==4) {
  // Offset courses, not entire houses: keep joints continuous across slabs.
  uv.x+=0.48*h(vec2(row,3.0));
 }
 vec2 id=floor(uv), f=fract(uv)-0.5;
 float variant=h(id), grain=h(floor(wp.xz*113.0));

 float sd=max(abs(f.x),abs(f.y));
 if(pattern==4 || pattern==0) {
  // Worn rectangular lane stones, rather than a grid of identical discs.
  float radius=(pattern==0?0.19:0.09)+0.14*variant;
  vec2 edge=abs(f)-vec2(0.5-radius);
  sd=length(max(edge,vec2(0.0)))+min(max(edge.x,edge.y),0.0)+0.5-radius;
  sd+=0.03*(variant-0.5);
 }
 float aa=max(fwidth(sd),0.015), mortar=smoothstep(0.47-aa,0.5+aa,sd);
 float detail=1.0-smoothstep(0.20,0.85,max(footprint.x,footprint.y));
 float rings=(pattern==2)?0.035*sin(length(f+vec2(variant*0.6,0.15))*72.0+variant*3.0):0.0;
 float intensity=(0.89+0.18*variant+0.065*(grain-0.5)+rings)*(1.0-0.34*mortar);
 if(pattern==4 || pattern==0) {
  float bevel=smoothstep(0.37,0.49,sd);
  intensity*=(1.0-0.24*bevel)*(0.86+0.28*variant);
 }
 if(lipped){
  float lip=smoothstep(pattern==3?0.455:0.39,0.495,sd);
  vec2 slope=sign(f)*smoothstep(vec2(0.31),vec2(0.48),abs(f));
  vec3 tilt=mat3(VIEW_MATRIX)*vec3(slope.x,0.,slope.y);
  NORMAL=normalize(NORMAL+tilt*lip*detail*0.32);
  intensity*=1.0+0.11*(fleck-0.5)-0.14*lip;
 }
 float wet=clamp(district_wetness*(0.62+0.28*age)+district_rain*0.08,0.0,1.0);
 ALBEDO=stone.rgb*mix(0.91,intensity,detail)*(1.0-wet*0.20)*(0.91+0.17*age);
 ROUGHNESS=mix((pattern==2)?0.84:0.92,0.45,wet)+0.01*grain;
 SPECULAR=mix(0.26,0.46,wet);
}
