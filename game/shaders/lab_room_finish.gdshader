shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Static world-space finish: no texture streaming or screen sampling. The RT
// bridge uses the same analytic grain and slopes on the same mesh.
uniform vec3 finish_color : source_color=vec3(.42,.25,.14);
uniform float finish_kind=1.; // 1 oiled oak, 2 lime plaster, 3 cloth/paper
uniform float finish_roughness=.62;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
#include "res://shaders/lab_camera_fade.gdshaderinc"
void fragment(){
 lab_camera_clip(VERTEX,FRAGCOORD.xy);
 vec3 p=wp;
 float slow=sin(p.x*2.8+sin(p.z*4.+p.y*2.))*sin(p.z*3.5+p.y*4.);
 float a=p.z*47.+p.y*34.+sin(p.x*2.3)*1.9+sin(p.x*7.1+p.z*4.)*.33;
 float b=p.z*137.+p.y*93.+sin(p.x*3.2)*3.8;
 float grain=sin(a)*.65+sin(b)*.25+slow*.10;
 float pores=sin(p.x*79.1+p.y*63.7)*sin(p.z*109.5+p.y*84.1);
 float crossgrain=sin(p.x*4.7+p.z*5.3)*sin(p.z*9.2+p.y*7.4);
 if(finish_kind<1.5){
  ALBEDO=finish_color*(1.+grain*.13+slow*.12+pores*.017);
  ROUGHNESS=clamp(finish_roughness+grain*.035+pores*.022,.2,.92);
  vec3 slope=vec3(sin(p.x*12.)*.008,cos(a)*.018+pores*.002,cos(b)*.010+cos(a)*.012);
  NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*slope);
 }else if(finish_kind<2.5){
  ALBEDO=finish_color*(1.+slow*.035+crossgrain*.043+pores*.015);
  ROUGHNESS=clamp(finish_roughness+pores*.04,.55,.99);
  NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(pores*.008,crossgrain*.008,grain*.008));
 }else{
  ALBEDO=finish_color*(1.+crossgrain*.06+pores*.033);
  ROUGHNESS=clamp(finish_roughness+pores*.04,.55,.99);
  NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(pores*.012,grain*.008,crossgrain*.008));
 }
 SPECULAR=.37;
}
