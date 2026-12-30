shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D profile_tex : filter_linear, repeat_disable;
uniform float profile_bottom=.2;
uniform float profile_top=2.;
uniform float radius_scale=1.;
uniform float phase_bottom=.2;
uniform float phase_top=1.;
uniform float activity=0.;
uniform float effect_clock=0.;
uniform bool mist_mode=false;
uniform vec3 foam_boundary_a=vec3(0.);
uniform vec3 foam_boundary_b=vec3(0.);
varying vec3 mist_local;
float foam_boundary_offset(vec3 p){
 float u=mod(atan(p.z,p.x)+6.2831853,6.2831853)*.95492966;
 int i=int(floor(u));
 float v[6]=float[6](foam_boundary_a.x,foam_boundary_a.y,foam_boundary_a.z,foam_boundary_b.x,foam_boundary_b.y,foam_boundary_b.z);
 return mix(v[i],v[(i+1)%6],fract(u));
}
uniform bool stateful_bulk=false;
uniform bool stateful_plume=false;
uniform bool ring_mode=false;
uniform float cycle_clock=0.;
uniform float bubble_size_factor=1.;
uniform float deform_factor=1.;
uniform float vortex_depth=0.;
uniform float vortex_rim=0.;
uniform float vortex_radius=1.;
varying float bubble_stage;
varying float bubble_local_y;
varying float fade;
varying float seed;
varying float particle_activity;
float cloud_hash(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float cloud_noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(cloud_hash(i),cloud_hash(i+vec2(1.,0.)),f.x),mix(cloud_hash(i+vec2(0.,1.)),cloud_hash(i+vec2(1.,1.)),f.x),f.y);}
float profile_radius(float y){return texture(profile_tex,vec2(clamp((y-profile_bottom)/max(.001,profile_top-profile_bottom),0.,1.),.5)).r*radius_scale;}
void vertex(){
 vec4 s=INSTANCE_CUSTOM;
 seed=s.r;
 if(stateful_plume){bubble_stage=s.b;bubble_local_y=VERTEX.y;particle_activity=s.a;fade=smoothstep(0.,.12,s.b)*(1.-smoothstep(.3,1.,s.b));} else if(stateful_bulk){bubble_stage=s.b;bubble_local_y=VERTEX.y;particle_activity=s.a;fade=1.;} else {
 float a=s.g*6.2831853;
 float t=mist_mode?fract(s.b+effect_clock*.15*mix(.78,1.22,s.a)):s.b;
 particle_activity=mist_mode?activity:s.a;
 float variation=mist_mode?s.a:fract(float(INSTANCE_ID+1)*.56984);
 bubble_stage=t;bubble_local_y=VERTEX.y;
 float dy=max(.001,phase_top-phase_bottom);
 float u=mist_mode?mix(.055,.945,t):mix(.055,.97,smoothstep(0.,.78,t));
 float y=phase_bottom+dy*u;
 float rad=profile_radius(y);
 float diam;
 if(mist_mode){
  diam=min(min(rad*1.05,dy*.60),mix(.28,.65,activity))*mix(.85,1.12,s.a);
 }else{
  diam=min(min(profile_radius(phase_top)*.39,dy*.23),mix(.032,.125,particle_activity)*bubble_size_factor)*mix(.7,1.25,variation)*mix(.64,1.14,min(t/.78,1.));
 }
 if(mist_mode)diam=min(diam,min(y-phase_bottom,phase_top-y)*1.7);
 else {diam=min(diam,dy*.23);y=mix(phase_bottom+diam*.6,phase_top-diam*.52,smoothstep(0.,.78,t));}
 float margin=diam*.62+.014;
 // Check the adjacent heights as a conservative bound near sloping walls.
 float room=max(0.,min(rad,min(profile_radius(y-diam*.55),profile_radius(y+diam*.55)))-margin);
 float surface_room=max(0.,profile_radius(phase_top)-diam*.9-.02);
 float lateral=mix(room,surface_room,smoothstep(.62,.80,t))*mix(.15,.80,s.r);
 vec2 center=vec2(cos(a),sin(a))*lateral;
 if(mist_mode)center+=vec2(sin(effect_clock*2.+a+t*7.),cos(effect_clock*1.6+a+t*5.))*min(room*.15,.065)*activity;
 vec3 p=vec3(center.x,y,center.y);
 float local_surface=vortex_depth>.0001?vortex_rim-vortex_depth+vortex_depth*pow(clamp(length(center)/max(.001,vortex_radius),0.,1.),2.):phase_top;
 if(!mist_mode)p.y+=smoothstep(.35,.78,t)*(local_surface-phase_top);
 fade=smoothstep(.0,.24,t)*(1.-smoothstep(.72,1.,t))*smoothstep(.004,.035,room);
 if(ring_mode){
  float age=clamp((t-.94)/.06,0.,1.);
  p.y=local_surface+.002;float d=diam*mix(1.0,2.4,age);
  VERTEX=p+VERTEX*d;fade=step(.94,t)*(1.-age)*particle_activity;
 }else if(mist_mode){
  vec3 right=normalize(vec3(MODELVIEW_MATRIX[0].x,MODELVIEW_MATRIX[1].x,MODELVIEW_MATRIX[2].x));
  vec3 up=normalize(vec3(MODELVIEW_MATRIX[0].y,MODELVIEW_MATRIX[1].y,MODELVIEW_MATRIX[2].y));
  VERTEX=p+(right*VERTEX.x+up*VERTEX.y)*diam;
 }else {
  fade=smoothstep(0.,.08,t)*(1.-smoothstep(.925,.94,t))*smoothstep(.004,.035,room);
  if(t>=.78){p.y=local_surface;diam*=mix(1.,1.22,smoothstep(.78,.91,t));}
  float flattening=mix(1.,.76,smoothstep(.55,1.,variation)*deform_factor);
  vec3 shape=t>=.78?vec3(1.,.72,1.):vec3(inversesqrt(flattening),flattening,inversesqrt(flattening));
  VERTEX=p+VERTEX*diam*shape;
 }
 }
 mist_local=stateful_plume?(MODEL_MATRIX*vec4(VERTEX,1.)).xyz:VERTEX;
}
void fragment(){
 if(ring_mode){
  float rad=length(UV*2.-1.);
  ALBEDO=vec3(.85,.91,.94);ALPHA=fade*(1.-smoothstep(.025,.11,abs(rad-.76)))*.32;
 }else if(mist_mode){
  vec2 p=UV*2.-1.;
  vec2 q=p*vec2(1.7,2.1)+vec2(seed*19.,-effect_clock*.27);
  float n=cloud_noise(q)+.42*cloud_noise(q*2.15+vec2(2.3,-1.7));
  float envelope=exp(-dot(p,p)*3.1)*(1.-smoothstep(.72,1.,length(p)));
  float cloud=envelope*mix(.40,1.,smoothstep(.18,1.25,n));
  ALBEDO=vec3(.91,.935,.94);
  ALPHA=clamp(cloud*fade*activity*.19,0.,.19)*(stateful_plume?1.:smoothstep(phase_bottom+foam_boundary_offset(mist_local),phase_bottom+foam_boundary_offset(mist_local)+.06,mist_local.y));
 }else{
  if(bubble_stage>=.78125)discard;
  float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
  float edge=pow(1.-nv,1.6);
  float spec=pow(max(0.,dot(normalize(NORMAL),normalize(vec3(-.43,.68,.59)))),18.);
  ALBEDO=mix(vec3(.35,.52,.57),vec3(.96,.99,1.),clamp(edge*.8+spec,0.,1.));
  ALPHA=fade*min(.80,.025+edge*.60+spec*.55)*mix(.55,1.,particle_activity);
 }
}
