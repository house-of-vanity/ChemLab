shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 base_tint : source_color = vec4(.64,.85,.91,.37);
uniform sampler3D field_tex : filter_linear, repeat_disable;
uniform sampler2D radius_tex : filter_linear, repeat_disable;
uniform bool field_active=false;
uniform float fill_bottom=.2;
uniform float fill_top=1.;
uniform float extent=2.;
varying vec3 local_pos;
varying vec3 local_camera;
void vertex(){
 local_pos=VERTEX;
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
 ALBEDO=col;
 ALPHA=base_tint.a;
 ROUGHNESS=.12;
 SPECULAR=.45;
}
