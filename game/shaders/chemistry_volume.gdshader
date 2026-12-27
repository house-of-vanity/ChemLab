shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D chemistry_tex : filter_linear, repeat_disable;
uniform sampler3D sodium_tex : filter_linear, repeat_disable;
uniform int display_mode = 1;
uniform float stir = 0.;
uniform float stock_concentration = 0.02;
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
 float len=max(0.,far-near)/64.;float alpha=0.;vec3 rgb=vec3(0.);
 for(int i=0;i<64;i++){
  vec3 p=local_camera+ray*(near+(float(i)+.5)*len)+vec3(.5);
  vec4 s=texture(chemistry_tex,clamp(p,vec3(.001),vec3(.999)));
  float radius=length((p.xz-vec2(.5))*24.);
  float fill=clamp(s.r,0.,1.)*clamp((10.-radius)*2.,0.,1.);
  // The color is an overlay on the actual computed concentration; no visual diffusion.
  float acid=clamp(s.g/(max(s.r,.01)*max(.00001,stock_concentration)),0.,1.);
  vec3 c=vec3(.04,.25,.55);
  if(display_mode==1){float base=clamp(texture(sodium_tex,clamp(p,vec3(.001),vec3(.999))).r/max(s.r,.01)/stock_concentration,0.,1.);c=mix(vec3(.015,.20,.65),vec3(.95,.12,.005),pow(acid,.33));c=mix(c,vec3(.13,.78,.10),pow(base,.33)*.85);}
  else if(display_mode==2)c=ph_color(s.b/max(s.r,.01));
  else if(display_mode==3)c=mix(vec3(.12,.52,.9),vec3(.99,.24,.08),clamp((s.a/max(s.r,.01)-25.)/.05,0.,1.));
  float optical=1.-exp(-fill*len*(display_mode==0?3.0:4.5));
  rgb+=(1.-alpha)*optical*c;alpha+=(1.-alpha)*optical;
  if(alpha>.97)break;
 }
 ALBEDO=rgb/max(alpha,.001);ALPHA=alpha*(display_mode==0?.35:.93);
}
