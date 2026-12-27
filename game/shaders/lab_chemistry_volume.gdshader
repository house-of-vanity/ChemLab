shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D chemistry_tex : filter_linear, repeat_disable;
uniform sampler3D sodium_tex : filter_linear, repeat_disable;
uniform sampler3D indicator_tex : filter_linear, repeat_disable;
uniform int display_mode = 0;
uniform float stir = 0.;
uniform float stock_concentration = 0.02;
uniform vec3 grid_dims=vec3(24.,20.,24.);
varying vec3 box_position;
varying vec3 local_camera;
vec3 ph_color(float ph){
 if(ph<2.0)return mix(vec3(.72,.06,.1),vec3(.98,.36,.08),clamp(ph/2.,0.,1.));
 if(ph<4.0)return mix(vec3(.98,.36,.08),vec3(.95,.87,.2),(ph-2.)/2.);
 if(ph<7.0)return mix(vec3(.95,.87,.2),vec3(.12,.72,.49),(ph-4.)/3.);
 return mix(vec3(.12,.72,.49),vec3(.22,.36,.95),clamp((ph-7.)/7.,0.,1.));
}
void vertex(){box_position=VERTEX;local_camera=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;}
void fragment(){
 vec3 ray=normalize(box_position-local_camera);vec3 safe_ray=sign(ray)*max(abs(ray),vec3(.00001));
 vec3 t1=(-vec3(.5)-local_camera)/safe_ray;vec3 t2=(vec3(.5)-local_camera)/safe_ray;
 vec3 lo=min(t1,t2);vec3 hi=max(t1,t2);float near=max(max(lo.x,lo.y),max(lo.z,0.));float far=min(min(hi.x,hi.y),hi.z);
 float len=max(0.,far-near)/96.;float alpha=0.;vec3 rgb=vec3(0.);
 vec3 dims=grid_dims;
 for(int i=0;i<96;i++){
  vec3 p=local_camera+ray*(near+(float(i)+.5)*len)+vec3(.5);
  if(p.x<0. || p.x>=1. || p.y<0. || p.y>=1. || p.z<0. || p.z>=1.)continue;
  // Occupancy uses the exact solver cell, not a smoothed volume texture.
  // Interpolation is exclusively for the displayed chemistry inside wet space.
  vec3 cell=floor(p*dims);vec3 cell_center=(cell+.5)/dims;
  vec4 occupied=texture(chemistry_tex,cell_center);
  float radius=length((p.xz-vec2(.5))*dims.xz);
  if(radius>=dims.x*10./24. || occupied.r<=.00001 || fract(p.y*dims.y)>=clamp(occupied.r,0.,1.))continue;
  vec4 s=texture(chemistry_tex,p);
  float wet=max(s.r,.00001);
  float acid=clamp(s.g/(wet*max(.00001,stock_concentration)),0.,1.);
  vec3 c=vec3(.83,.90,.93);float optical_density=display_mode==0?3.0:7.0;
  if(display_mode==1){
   float base=clamp(texture(sodium_tex,p).r/wet/stock_concentration,0.,1.);
   float strength_a=pow(acid,.30);float strength_b=pow(base,.30);
   c=mix(vec3(.015,.20,.65),vec3(.95,.12,.005),strength_a);
   c=mix(c,vec3(.13,.78,.10),strength_b*.95);
   optical_density=1.2+18.*max(strength_a,strength_b);
  }
  else if(display_mode==2)c=ph_color(s.b/wet);
  else if(display_mode==4){float b=clamp(texture(indicator_tex,p).r/wet,0.,1.);c=b<.5?mix(vec3(.94,.76,.045),vec3(.07,.56,.14),2.*b):mix(vec3(.07,.56,.14),vec3(.006,.045,.45),2.*b-1.);optical_density=.4+32.*pow(b,4.);}
  else if(display_mode==3)c=mix(vec3(.12,.52,.9),vec3(.99,.24,.08),clamp((s.a/wet-25.)/.05,0.,1.));
  float optical=1.-exp(-len*optical_density);
  rgb+=(1.-alpha)*optical*c;alpha+=(1.-alpha)*optical;
  if(alpha>.97)break;
 }
 if(alpha<.00001)discard;
 ALBEDO=rgb/max(alpha,.001);ALPHA=alpha*(display_mode==0?.10:(display_mode==4?.83:.98));
}
