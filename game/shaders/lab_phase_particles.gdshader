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
varying float fade;
varying float seed;
float profile_radius(float y){return texture(profile_tex,vec2(clamp((y-profile_bottom)/max(.001,profile_top-profile_bottom),0.,1.),.5)).r*radius_scale;}
void vertex(){
 vec4 s=INSTANCE_CUSTOM;
 seed=s.r;
 float a=s.g*6.2831853;
 float t=fract(s.b+effect_clock*mix(.19,.62,activity)*mix(.78,1.22,s.a)*(mist_mode?.26:1.));
 float dy=max(.001,phase_top-phase_bottom);
 float u=mix(.055,.945,t);
 float y=phase_bottom+dy*u;
 float rad=profile_radius(y);
 float diam;
 if(mist_mode){
  diam=min(min(rad*.78,dy*.43),mix(.20,.49,activity))*mix(.78,1.15,s.a);
 }else{
  diam=min(min(rad*.45,dy*.28),mix(.055,.17,activity))*mix(.75,1.25,s.a)*mix(.60,1.14,t);
 }
 diam=min(diam,min(y-phase_bottom,phase_top-y)*1.7);
 float margin=diam*.62+.014;
 // Check the adjacent heights as a conservative bound near sloping walls.
 float room=max(0.,min(rad,min(profile_radius(y-diam*.55),profile_radius(y+diam*.55)))-margin);
 float lateral=room*mix(.13,.78,s.r);
 vec2 center=vec2(cos(a),sin(a))*lateral;
 center+=vec2(sin(effect_clock*2.+a+t*7.),cos(effect_clock*1.6+a+t*5.))*min(room*.15,.065)*activity;
 vec3 p=vec3(center.x,y,center.y);
 fade=smoothstep(.0,.13,t)*(1.-smoothstep(.82,1.,t))*smoothstep(.004,.035,room);
 if(mist_mode){
  vec3 right=normalize(vec3(MODELVIEW_MATRIX[0].x,MODELVIEW_MATRIX[1].x,MODELVIEW_MATRIX[2].x));
  vec3 up=normalize(vec3(MODELVIEW_MATRIX[0].y,MODELVIEW_MATRIX[1].y,MODELVIEW_MATRIX[2].y));
  VERTEX=p+(right*VERTEX.x+up*VERTEX.y)*diam;
 }else VERTEX=p+VERTEX*diam;
}
void fragment(){
 if(mist_mode){
  vec2 p=UV*2.-1.;
  float shape=length(p);
  float swirl=.84+.16*sin(p.x*7.+p.y*5.+effect_clock*.7+seed*9.)+.08*sin(p.y*11.-p.x*4.-effect_clock*.9);
  float cloud=(1.-smoothstep(.16,1.,shape))*swirl;
  ALBEDO=vec3(.86,.92,.94);
  ALPHA=clamp(cloud*fade*activity*.25,0.,.26);
 }else{
  float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
  float edge=pow(1.-nv,1.6);
  float spec=pow(max(0.,dot(normalize(NORMAL),normalize(vec3(-.43,.68,.59)))),18.);
  ALBEDO=mix(vec3(.35,.52,.57),vec3(.96,.99,1.),clamp(edge*.8+spec,0.,1.));
  ALPHA=fade*min(.80,.025+edge*.60+spec*.55)*mix(.55,1.,activity);
 }
}
