shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
varying vec3 glass_local;
varying vec3 gx;
varying vec3 gy;
varying vec3 gz;
// Low-frequency wall-form error; stable in object coordinates, never animated.
uniform float glass_irregularity : hint_range(0., .04)=.0025;
uniform float glass_seed=0.;
vec4 glass_form(vec3 p){
 float a=p.y*5.7+glass_seed,b=p.y*9.1+glass_seed*1.7;
 float c=dot(p,vec3(3.2,3.8,-2.7))+glass_seed*.8;
 // Horizontal bands change slowly with height. Small azimuthal variation
 // breaks symmetry but is an order of magnitude weaker.
 vec3 slope=vec3(.055*cos(c),.68*cos(a)+.24*cos(b)+.035*cos(c),-.045*cos(c));
 return vec4(slope*glass_irregularity,.008*(sin(a)*.70+sin(b)*.23+sin(c)*.07));
}
void vertex(){glass_local=VERTEX;gx=normalize(MODELVIEW_MATRIX[0].xyz);gy=normalize(MODELVIEW_MATRIX[1].xyz);gz=normalize(MODELVIEW_MATRIX[2].xyz);}
void fragment(){
 vec4 form=glass_form(glass_local);
 NORMAL=normalize(NORMAL+gx*form.x+gy*form.y+gz*form.z);
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 // Approximate dielectric Fresnel for borosilicate (IOR ~1.47, normal R~.036).
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=.036+.964*rim*rim*grazing;
 ALBEDO=mix(glass_tint,vec3(.39,.59,.66),rim*.60);
 EMISSION=vec3(.07,.10,.12)*rim;
 ROUGHNESS=.10;METALLIC=0.;SPECULAR=.5;
 ALPHA=clamp(.025+face_alpha*.55+edge_alpha*(f*.48+rim*.62),0.,.65);
}
