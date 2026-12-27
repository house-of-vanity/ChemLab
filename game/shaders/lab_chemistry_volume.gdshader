shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D chemistry_tex : filter_linear, repeat_disable;
uniform sampler3D sodium_tex : filter_linear, repeat_disable;
uniform sampler3D indicator_tex : filter_linear, repeat_disable;
uniform int display_mode = 0;
uniform float stir = 0.;
uniform float stock_concentration = 0.02;
uniform vec3 grid_dims=vec3(24.,20.,24.);
// The rendered free surface is the accepted liquid volume, not a fog density.
uniform float fill_fraction = 0.;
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
 vec3 ray=normalize(box_position-local_camera);
 // Intersect a real bounded cylindrical liquid body (including its flat free surface).
 float radius=10./24.;
 float a=dot(ray.xz,ray.xz);
 float b=dot(local_camera.xz,ray.xz);
 float c=dot(local_camera.xz,local_camera.xz)-radius*radius;
 float disc=b*b-a*c;
 if(disc<0. || fill_fraction<=.00001)discard;
 float near=0.;
 float far=1000.;
 if(a>.00000001){
  float root=sqrt(disc);near=max(near,(-b-root)/a);far=min(far,(-b+root)/a);
 } else if(c>0.)discard;
 float top=-.5+clamp(fill_fraction,0.,1.);
 if(abs(ray.y)>.00001){
  float ta=(-.5-local_camera.y)/ray.y;float tb=(top-local_camera.y)/ray.y;
  near=max(near,min(ta,tb));far=min(far,max(ta,tb));
 } else if(local_camera.y<-.5 || local_camera.y>top)discard;
 if(far<=near)discard;
 float len=(far-near)/64.;
 vec3 rgb=vec3(0.);
 float weight=0.;
 vec3 dims=grid_dims;
 for(int i=0;i<64;i++){
  vec3 p=local_camera+ray*(near+(float(i)+.5)*len)+vec3(.5);
  p=clamp(p,vec3(.0001),vec3(.9999));
  vec3 cell=floor(p*dims);vec3 cell_center=(cell+.5)/dims;
  vec4 occupied=texture(chemistry_tex,cell_center);
  // No color from air: only actual solver wet cells contribute chemistry.
  if(occupied.r<=.00001 || fract(p.y*dims.y)>=clamp(occupied.r,0.,1.))continue;
  vec4 s=texture(chemistry_tex,p);
  float wet=max(s.r,.00001);
  float acid=clamp(s.g/(wet*max(.00001,stock_concentration)),0.,1.);
  vec3 col=vec3(.83,.90,.93);
  float w=1.;
  if(display_mode==1){
   float base=clamp(texture(sodium_tex,p).r/wet/stock_concentration,0.,1.);
   float strength_a=pow(acid,.30);float strength_b=pow(base,.30);
   col=mix(vec3(.015,.20,.65),vec3(.95,.12,.005),strength_a);
   col=mix(col,vec3(.13,.78,.10),strength_b*.95);
   w=1.+5.*max(strength_a,strength_b);
  } else if(display_mode==2)col=ph_color(s.b/wet);
  else if(display_mode==4){
   float ind=clamp(texture(indicator_tex,p).r/wet,0.,1.);
   col=ind<.5?mix(vec3(.94,.76,.045),vec3(.07,.56,.14),2.*ind):mix(vec3(.07,.56,.14),vec3(.006,.045,.45),2.*ind-1.);
   w=1.+3.*pow(ind,3.);
  } else if(display_mode==3)col=mix(vec3(.12,.52,.9),vec3(.99,.24,.08),clamp((s.a/wet-25.)/.05,0.,1.));
  rgb+=col*w;weight+=w;
 }
 // Opacity describes the shared liquid boundary, not separate colored clouds.
 // Chemical fields tint that body; the mixture remains optically continuous.
 ALBEDO=weight>.00001?rgb/weight:vec3(.71,.84,.88);
 ALPHA=display_mode==4?.72:.87;
}
