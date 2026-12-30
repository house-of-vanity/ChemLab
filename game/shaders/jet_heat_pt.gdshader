shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, blend_mix;
uniform sampler2D heat:filter_linear,repeat_disable;
#include "res://shaders/lab_pt_atlas.gdshaderinc"
uniform float side=2.222;
varying vec3 local_pos;
varying vec3 local_camera;
void vertex(){local_pos=VERTEX;local_camera=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;}
void fragment(){
 vec3 dir=normalize(local_pos-local_camera);
 float density=0.;
 for(int i=0;i<16;i++){
  vec3 p=(local_pos+dir*(float(i)+.5)*side*1.72/16.)/side+.5;
  if(any(lessThan(p,vec3(0.)))||any(greaterThan(p,vec3(1.))))continue;
  float t=PT_ATLAS_SAMPLE(heat,p,5.).r;
  density+=t*smoothstep(0.,.16,min(min(p.x,p.z),min(1.-p.x,1.-p.z)));
 }
 ALBEDO=mix(vec3(.99,.78,.22),vec3(.99,.22,.07),clamp(density*.18,0.,1.));
 ALPHA=clamp(density*.10,0.,.5);
}
