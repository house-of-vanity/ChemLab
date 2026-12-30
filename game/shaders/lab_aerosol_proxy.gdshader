shader_type spatial;
// Native PT supports transparent peels, not physically traced refractive
// media. Integrate local extinction along one bounded chord; ordinary lit
// material provides a non-emissive scattering proxy. No screen/3D texture.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform float density=0.;
uniform float motion_clock=0.;
uniform float medium_kind=0.; // 0 moisture jet, 1 fume, 2 uniform headspace
uniform float start_radius=.04;
uniform float end_radius=.20;
uniform vec3 volume_size=vec3(.5,1.,.5);
uniform vec4 radii_a=vec4(.3);
uniform vec4 radii_b=vec4(.3);
varying vec3 model_hit;
varying vec3 camera_local;
#include "res://shaders/lab_aerosol_density.gdshaderinc"
void vertex(){model_hit=VERTEX;camera_local=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;}
float sample_radius(float h){
 float x=clamp(h,0.,1.)*7.;int i=int(floor(x));int j=min(i+1,7);
 float a=i<4?radii_a[i]:radii_b[i-4];float b=j<4?radii_a[j]:radii_b[j-4];
 return mix(a,b,fract(x));
}
float local_density(vec3 p){
 float h=p.y+.5;vec2 xz=p.xz*volume_size.xz;
 if(medium_kind>1.5){
  float radius=max(.001,sample_radius(h));
  return (1.-smoothstep(max(.0,radius-.008),radius,length(xz)))*smoothstep(0.,.025,h)*(1.-smoothstep(.975,1.,h));
 }
 return lab_aerosol_field(vec3(xz.x,h,xz.y),motion_clock,start_radius,end_radius,medium_kind);
}
void fragment(){
 // VIEW is the actual incoming ray direction in the native closest-hit
 // material (including secondary peels), in view space. Convert it to
 // the local box, preserving physical world units for Beer extinction.
 vec3 ray_world=normalize((INV_VIEW_MATRIX*vec4(-VIEW,0.)).xyz);
 vec3 ray_local=(inverse(MODEL_MATRIX)*vec4(ray_world,0.)).xyz;
 vec3 safe=vec3(ray_local.x>=0.?max(ray_local.x,.00001):min(ray_local.x,-.00001),ray_local.y>=0.?max(ray_local.y,.00001):min(ray_local.y,-.00001),ray_local.z>=0.?max(ray_local.z,.00001):min(ray_local.z,-.00001));
 bool inside=all(lessThan(abs(camera_local),vec3(.4999)));
 vec3 from=model_hit;
 if(!FRONT_FACING && inside)from=camera_local;
 if(!FRONT_FACING && !inside)discard;
 vec3 far=max((vec3(-.5)-from)/safe,(vec3(.5)-from)/safe);
 float path=max(0.,min(far.x,min(far.y,far.z)));
 float integral=0.;
 // Six deterministic samples. A homogeneous headspace is only clipped to
 // its measured fill/foam boundary and bore, never mottled with noise.
 for(int i=0;i<6;i++)integral+=local_density(from+ray_local*(path*(float(i)+.5)/6.));
 float alpha=1.-exp(-max(0.,density)*path*integral/6.);
 ALPHA=clamp(alpha,0.,.38);
 ALBEDO=medium_kind>.5 && medium_kind<1.5?vec3(.70,.72,.73):vec3(.94,.96,.97);
 EMISSION=vec3(0.);ROUGHNESS=1.;SPECULAR=0.;METALLIC=0.;
 // Avoid shading the arbitrary proxy box faces as a glass/cube surface.
 NORMAL=normalize(VIEW);
}
