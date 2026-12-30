shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
// Original inexpensive RGB approximation to air/liquid/air thin-film
// reflection; wavelengths in nm. See KHR_materials_iridescence and
// Belcour & Barla 2017 for the full spectral BRDF (not copied).
uniform bool ring_mode=false;
uniform float film_ior=1.333;
varying vec4 state;
varying vec3 cap_local;
#include "res://shaders/lab_thin_film.gdshaderinc"
void vertex(){state=INSTANCE_CUSTOM;cap_local=VERTEX;}
void fragment(){
 if(ring_mode){
  float r=length(UV*2.-1.);
  ALBEDO=vec3(.008,.015,.018); ROUGHNESS=.09; METALLIC=0.; SPECULAR=.38;
  ALPHA=(1.-state.a)*(1.-smoothstep(.025,.10,abs(r-.78)))*.27;
 }else{
  float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
  float ct=sqrt(max(0.,1.-(1.-nv*nv)/(film_ior*film_ior)));
  // Drainage creates curved isothickness bands, not a rainbow color ramp.
  float thick=mix(490.,28.,pow(state.r,.72))*(.70+.30*cap_local.y)+30.*sin(cap_local.x*5.+cap_local.y*5.+state.g*6.28+state.r*2.);
  vec3 reflectance=lab_film_reflectance(nv,film_ior,1.,thick);
  vec3 color=clamp(reflectance*4.,0.,1.);
  float rim=pow(1.-nv,2.7);
  float spec=pow(max(0.,dot(normalize(NORMAL),normalize(vec3(-.43,.68,.59)))),35.);
  float film=state.b*(1.-smoothstep(.80,1.,state.r));
  // Transparent central area, narrow bright highlights and thin-film fringes.
  // Film reflects actual lights. Native Godot exposes a scalar dielectric
  // specular control, so weak spectral tint is retained in the wet layer.
  ALBEDO=mix(vec3(.006,.008,.009),color*.045,film);
  float f0=pow((film_ior-1.)/(film_ior+1.),2.);
  SPECULAR=clamp(sqrt(mix(f0,dot(reflectance,vec3(.2126,.7152,.0722)),film)/.16),.20,.95);
  METALLIC=0.; ROUGHNESS=.035;
  float tear=smoothstep(state.a*.9,state.a*.9+.08,fract(atan(cap_local.z,cap_local.x)/6.283+state.g+.7));
  ALPHA=(.012+rim*.72+film*max(max(color.r,color.g),color.b)*.12)*(1.-smoothstep(.82,1.,state.r)*.75)*mix(1.,tear,smoothstep(0.,.35,state.a));
 }
}
