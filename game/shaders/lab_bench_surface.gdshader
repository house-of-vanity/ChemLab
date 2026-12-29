shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform bool authored_ready=false;
uniform sampler2D authored_albedo : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D authored_detail : filter_linear_mipmap,repeat_enable;
uniform float authored_scale=.82;
uniform float authored_normal_strength=.28;
uniform vec3 bench_color : source_color=vec3(.26,.32,.34);
varying vec3 wp;
varying vec3 wx;
varying vec3 wz;
float hash12(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash12(i),hash12(i+vec2(1.,0.)),f.x),mix(hash12(i+vec2(0.,1.)),hash12(i+vec2(1.)),f.x),f.y);}
vec3 coat(vec2 p){
 float broad=noise2(p*.83),fine=noise2(p*39.),grain=noise2(p*135.);
 float specks=smoothstep(.80,.98,hash12(floor(p*92.)));
 return vec3(.91+.14*broad+.06*fine+.035*grain-specks*.055,.44+.16*broad+.08*fine+.055*grain,(fine-.5)*.8+(grain-.5)*.2);
}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wx=normalize(VIEW_MATRIX[0].xyz);wz=normalize(VIEW_MATRIX[2].xyz);}
#include "res://shaders/lab_camera_fade.gdshaderinc"
void fragment(){
 lab_camera_clip(VERTEX,FRAGCOORD.xy);
 if(authored_ready){
  vec2 uv=wp.xz*authored_scale;vec4 detail=texture(authored_detail,uv);
  ALBEDO=mix(bench_color*.88,texture(authored_albedo,uv).rgb,.78);
  ROUGHNESS=clamp(detail.a,.12,.92);NORMAL=normalize(NORMAL+(wx*(detail.r*2.-1.)+wz*(detail.g*2.-1.))*authored_normal_strength);
 }else{vec3 v=coat(wp.xz);ALBEDO=bench_color*v.x;ROUGHNESS=v.y;NORMAL=normalize(NORMAL+wx*v.z*.035+wz*(noise2(wp.xz*40.+17.)-.5)*.026);}
 SPECULAR=.43;METALLIC=0.;}
