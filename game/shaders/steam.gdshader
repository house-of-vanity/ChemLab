shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler3D density_tex : filter_linear, repeat_disable;
uniform float flask_profile[20];
uniform vec3 mist_color : source_color = vec3(0.82,0.91,0.98);
// Visual-only modulation. Physical mass is exclusively in the simulation texture.
varying vec3 box_position;
varying vec3 local_camera;
void vertex(){box_position=VERTEX;local_camera=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;}
void fragment(){
 vec3 ray=normalize(box_position-local_camera);
 vec3 safe_ray=sign(ray)*max(abs(ray),vec3(0.00001));
 vec3 t1=(-vec3(0.5)-local_camera)/safe_ray;
 vec3 t2=(vec3(0.5)-local_camera)/safe_ray;
 vec3 lo=min(t1,t2); vec3 hi=max(t1,t2);
 float near=max(max(lo.x,lo.y),max(lo.z,0.0)); float far=min(min(hi.x,hi.y),hi.z);
 float distance=max(0.0,far-near); float step_len=distance/48.0;
 float alpha=0.0; vec3 rgb=vec3(0.0);
 for(int i=0;i<48;i++){
  vec3 p=local_camera+ray*(near+(float(i)+0.5)*step_len)+vec3(0.5);
  float fy=clamp(p.y*20.0-0.5,0.0,19.0); int iy=int(floor(fy));
  float radius=mix(flask_profile[iy],flask_profile[min(iy+1,19)],fract(fy));
  float radial=length((p.xz-vec2(0.5))*24.0);
  float d=texture(density_tex,clamp(p,vec3(0.001),vec3(0.999))).r*clamp((radius-radial)*2.0,0.0,1.0);
  float noise=0.85+0.15*sin(p.x*23.0+p.y*17.0+TIME*1.3)*sin(p.z*19.0-p.y*11.0-TIME);
  float optical=1.0-exp(-d*step_len*6.0*noise);
  vec3 c=mist_color*(0.82+0.18*p.y);
  rgb+=(1.0-alpha)*optical*c; alpha+=(1.0-alpha)*optical;
  if(alpha>0.96){break;}
 }
 ALBEDO=rgb/max(alpha,0.001); ALPHA=alpha*0.8;
}
