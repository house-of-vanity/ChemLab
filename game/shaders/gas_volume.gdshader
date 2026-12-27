shader_type spatial;
render_mode unshaded,cull_back,blend_mix,depth_draw_never,shadows_disabled;
uniform sampler3D gas_tex : filter_linear, repeat_disable;
uniform bool show_overlay = true;
varying vec3 pos;
varying vec3 cam;
void vertex(){pos=VERTEX;cam=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;}
void fragment(){
 vec3 ray=normalize(pos-cam);vec3 safe=sign(ray)*max(abs(ray),vec3(.00001));
 vec3 t0=(-vec3(.5)-cam)/safe;vec3 t1=(vec3(.5)-cam)/safe;
 vec3 lo=min(t0,t1);vec3 hi=max(t0,t1);float a=max(max(lo.x,lo.y),max(lo.z,0.));float b=min(min(hi.x,hi.y),hi.z);float ds=max(0.,b-a)/56.;
 float alpha=0.;vec3 rgb=vec3(0.);
 for(int i=0;i<56;i++){
  vec3 p=cam+ray*(a+(float(i)+.5)*ds)+vec3(.5);
  float concentration=texture(gas_tex,clamp(p,vec3(.001),vec3(.999))).r;
  float amount=1.-exp(-sqrt(clamp(concentration/5.,0.,1.))*ds*4.5);
  vec3 c=mix(vec3(.25,.78,.62),vec3(.98,.77,.2),clamp(concentration/5.,0.,1.));rgb+=(1.-alpha)*amount*c;alpha+=(1.-alpha)*amount;if(alpha>.96)break;
 }
 ALBEDO=rgb/max(alpha,.001);ALPHA=show_overlay?alpha*.73:0.;
}
