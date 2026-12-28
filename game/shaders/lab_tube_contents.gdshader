shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform float path_uv_length=1.;
uniform float activity=0.;
uniform float direction=1.;
uniform float effect_clock=0.;
uniform float speed=.22;
uniform float begin_fraction=0.;
uniform float end_fraction=1.;
uniform bool is_vapor=false;
void fragment(){
 float u=clamp(UV.y/max(.001,path_uv_length),0.,1.);
 if(direction<0.)u=1.-u;
 float mask=smoothstep(begin_fraction,begin_fraction+.07,u)*(1.-smoothstep(max(begin_fraction+.08,end_fraction-.14),end_fraction,u));
 float x=UV.y*1.35-effect_clock*speed*direction*4.;
 float theta=UV.x*6.2831853;
 if(is_vapor){
  // Sparse wisps, not an opaque filled gas or a density measurement.
  float w=.56+.25*sin(x*2.7+theta*2.)+.19*sin(x*4.1-theta*3.+.54*sin(x*2.));
  ALBEDO=vec3(.88,.94,.96);
  ALPHA=mask*activity*.36*clamp(w,0.,1.);
 }else{
  float w=.5+.5*sin(x*6.2831853+theta*.6);
  float edge=pow(1.-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),1.8);
  ALBEDO=mix(vec3(.39,.66,.72),vec3(.91,.97,.99),clamp(edge*.65+w*.39,0.,1.));
  ALPHA=mask*activity*(.30+.24*edge+.20*w);
 }
}
