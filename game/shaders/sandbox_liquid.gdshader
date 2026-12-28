shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 base_tint : source_color = vec4(.64,.85,.91,.37);
uniform sampler3D field_tex : filter_linear, repeat_disable;
uniform sampler2D radius_tex : filter_linear, repeat_disable;
uniform bool field_active=false;
uniform float fill_bottom=.2;
uniform float fill_top=1.;
uniform float extent=2.;
uniform float top_radius=.8;
uniform float boil_strength=0.;
uniform float surface_swirl=0.;
uniform float vortex_depth=0.;
uniform float vortex_rim=0.;
uniform float vortex_radius=1.;
uniform float effect_clock=0.;
varying vec3 local_pos;
varying vec3 local_camera;
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;
void vertex(){
 local_pos=VERTEX;
 view_x=normalize(MODELVIEW_MATRIX[0].xyz);
 view_y=normalize(MODELVIEW_MATRIX[1].xyz);
 view_z=normalize(MODELVIEW_MATRIX[2].xyz);
 local_camera=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}
void fragment(){
 vec3 col=base_tint.rgb;
 if(field_active){
  vec3 dir=normalize(local_pos-local_camera);
  vec3 sum=vec3(0.);
  float weight=0.;
  for(int i=0;i<24;i++){
   vec3 p=local_pos+dir*((float(i)+.5)*extent/24.);
   float y=(p.y-fill_bottom)/max(.00001,fill_top-fill_bottom);
   if(y<0.||y>1.)continue;
   float r=texture(radius_tex,vec2(y,.5)).r;
   if(r<.0001||length(p.xz)>r)continue;
   vec3 uv=vec3(p.x/(2.*r)+.5,y,p.z/(2.*r)+.5);
   vec4 field=texture(field_tex,clamp(uv,vec3(.001),vec3(.999)));
   sum+=field.rgb;weight+=field.a;
  }
  if(weight>.001)col=sum/weight;
 }
 // Optical meniscus on the unchanged volume-integrated fill plane.
 // A wetting-liquid surface bends upward very slightly toward the wall;
 // tilt the normal near the perimeter rather than changing the solver fill.
 float target_y=vortex_depth>.0001?vortex_rim-vortex_depth+vortex_depth*pow(clamp(length(local_pos.xz)/max(.001,vortex_radius),0.,1.),2.):fill_top;
 float on_top=step(.73,dot(normalize(NORMAL),normalize(view_y)))*(1.-smoothstep(.006,.026,abs(local_pos.y-target_y)));
 float radial=length(local_pos.xz)/max(.0001,top_radius);
 float wet_edge=on_top*smoothstep(.88,.985,radial);
 vec2 outward=local_pos.xz/max(.0001,length(local_pos.xz));
 vec3 radial_view=normalize(view_x*outward.x+view_z*outward.y+vec3(.000001));
 vec2 ripples=vec2(0.);
 if(boil_strength>.01 && on_top>.0){
  vec2 p=local_pos.xz;
  float phase=effect_clock*5.;
  ripples=vec2(cos(p.x*19.+p.y*11.-phase)+.5*cos(p.x*33.-p.y*16.+phase*1.42),sin(p.y*21.-p.x*12.+phase)+.5*sin(p.y*30.+p.x*15.-phase*1.27));
  ripples*=boil_strength*.13*on_top*(1.-wet_edge*.75);
 }
 NORMAL=normalize(NORMAL-radial_view*(wet_edge*.34+(vortex_depth>.0001?0.:surface_swirl*radial*.20)*on_top)+view_x*ripples.x+view_z*ripples.y);
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float fresnel=.0204+.9796*pow(1.-nv,5.);
 ALBEDO=col;
 EMISSION=vec3(.15,.17,.18)*wet_edge;
 ALPHA=clamp(base_tint.a+fresnel*.055+wet_edge*.07,0.,.95);
 ROUGHNESS=mix(.095,.06,wet_edge);
 SPECULAR=.48;
}
