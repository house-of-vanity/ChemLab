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
uniform bool wall_film=false;
float stream_pulse(float u,float t,float advance_speed,float flow_activity){
 float p=u*31.-t*advance_speed*5.;
 float flow1=sin(p+1.5*sin(p*.43));
 float flow2=sin(p*1.73+.8*sin(p*.67+2.3));
 return .77+.14*flow1+.09*flow2;
}
void fragment(){
 float u=clamp(UV.y/max(.001,path_uv_length),0.,1.);
 if(direction<0.)u=1.-u;
 float mask=smoothstep(begin_fraction,begin_fraction+.07,u)*(1.-smoothstep(max(begin_fraction+.08,end_fraction-.14),end_fraction,u));
 float x=UV.y*1.35-effect_clock*(is_vapor?speed:1.)*direction*4.;
 float theta=UV.x*6.2831853;
 if(is_vapor){
  // Sparse wisps, not an opaque filled gas or a density measurement.
  float w=.56+.25*sin(x*2.7+theta*2.)+.19*sin(x*4.1-theta*3.+.54*sin(x*2.));
  ALBEDO=vec3(.88,.94,.96);
  ALPHA=mask*activity*.36*clamp(w,0.,1.);
 }else{
  float pulse=stream_pulse(u,effect_clock,1.,activity);
  float w=.5+.5*sin(x*6.2831853+theta*.6+.8*sin(x*1.9));
  float streak=.5+.5*sin(x*8.6+sin(x*2.7+theta)*1.5);
  float edge=pow(1.-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),1.8);
  ALBEDO=mix(vec3(.48,.72,.76),vec3(.98,1.,1.),clamp(edge*.65+w*.24+pow(streak,4.)*.5,0.,1.));
  ALPHA=mask*(.40+.60*pulse)*(.17+.27*activity+.30*edge+.15*pow(streak,4.));
 }
}
