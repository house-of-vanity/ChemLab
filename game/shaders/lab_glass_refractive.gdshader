shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shaders/lab_glass_common.gdshaderinc"
// Screen offset and mip blur adapted from Binbun3D Frosted Glass Fast (CC0).
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear_mipmap, repeat_disable;

// View-dependent rectangular softboxes in world space. Unlike a circular
// glint, these produce the long bright streaks expected on curved glassware.
float softbox(vec3 r, vec3 axis, vec2 extent, float softness){
 vec3 side=normalize(cross(vec3(0.,1.,0.),axis));
 vec3 up=normalize(cross(axis,side));
 float facing=max(dot(r,axis),.0001);
 vec2 uv=abs(vec2(dot(r,side),dot(r,up)))/facing;
 vec2 d=uv/(extent+vec2(softness*.65));
 return exp(-1.55*dot(d,d))*smoothstep(.02,.24,facing);
}
#include "res://shaders/lab_camera_fade.gdshaderinc"
void fragment(){
 lab_camera_clip(VERTEX,FRAGCOORD.xy);
 if((aperture_0.w>.0 && distance(glass_local,aperture_0.xyz)<aperture_0.w) || (aperture_1.w>.0 && distance(glass_local,aperture_1.xyz)<aperture_1.w) || (aperture_2.w>.0 && distance(glass_local,aperture_2.xyz)<aperture_2.w) || (aperture_3.w>.0 && distance(glass_local,aperture_3.xyz)<aperture_3.w)) discard;
 vec4 form=glass_form(glass_local);
 vec3 n=normalize(NORMAL+glass_axis_x*form.x+glass_axis_y*form.y+glass_axis_z*form.z);
 NORMAL=n;
 vec3 v=normalize(VIEW);
 if(dot(n,v)<0.) n=-n;
 float nv=clamp(dot(n,v),0.,1.);
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float r0=pow((ior-1.)/(ior+1.),2.);
 float f=r0+(1.-r0)*pow(grazing,5.);
 vec3 r=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
 float key=softbox(r,normalize(vec3(-.55,.47,.68)),vec2(.075,.52),.095);
 float strip=softbox(r,normalize(vec3(.58,.30,-.76)),vec2(.038,.43),.055);
 float ceiling=softbox(r,normalize(vec3(.10,.99,.15)),vec2(.55,.14),.12);
 float detail=softbox(r,normalize(vec3(.79,.18,.58)),vec2(.035,.22),.045);
 vec3 highlights=vec3(1.,.96,.87)*key*.82+vec3(.77,.90,1.)*strip*.77+vec3(.92,.97,1.)*ceiling*.35+vec3(.95,.98,1.)*detail*.30;
 highlights=reflection_scale*highlights/(vec3(1.)+highlights*.85);
 float glint=clamp(key*.95+strip*.8+ceiling*.4+detail*.3,0.,1.)*reflection_scale;
 // The CC0 fast shader's screen offset and mipmap blur, tuned for clear
 // laboratory borosilicate rather than fully frosted privacy glass.
 vec2 shift=vec2(n.x,-n.y)*refraction_strength*(grazing+.035)*(1.+form.w);
 float submerged=1.-smoothstep(liquid_level-.11,liquid_level+.015,glass_world_y);
 if(submerged>.001 && bulk_swirl+bulk_boil+surface_wake.z>.005){
  float ph=glass_local.x*4.+glass_local.z*3.+glass_local.y*7.-bulk_clock*3.*bulk_swirl;
  vec2 wave=vec2(sin(ph),cos(ph+glass_local.y*3.))*bulk_swirl*.003;
  wave+=vec2(sin(glass_local.y*24.+glass_local.x*15.-bulk_clock*5.),cos(glass_local.y*19.-glass_local.z*17.+bulk_clock*4.))*bulk_boil*.002;
  vec2 d=glass_local.xz-surface_wake.xy;float rad=length(d);
  wave+=d/max(.001,rad)*sin(rad*34.-surface_wake.w*13.)*exp(-rad*4.-max(0.,liquid_level-glass_world_y)*2.)*surface_wake.z*.003;
  shift+=wave*submerged*smoothstep(bulk_floor+.015,bulk_floor+.18,glass_local.y);
 }
 vec2 suv=clamp(SCREEN_UV+shift,vec2(.001),vec2(.999));
 vec3 refracted=textureLod(opaque_scene,suv,.25+rim*1.15).rgb;
 vec3 edge_transmission=mix(glass_tint,vec3(.72,.86,.92),rim*.45);
 ALBEDO=mix(glass_tint,vec3(.44,.62,.70),rim*.30)*(.12+.18*f);
 EMISSION=refracted*edge_transmission*.86+highlights+vec3(.04,.07,.09)*rim;
 ROUGHNESS=.14+.095*(1.-reflection_scale);
 METALLIC=0.;
 SPECULAR=.58*reflection_scale;
 // A real transparent material: opaque-screen refraction cannot sample the
 // separate liquid pass. Suppress that contribution below the meniscus.
 float clear_space=smoothstep(liquid_level+.015,liquid_level+.09,glass_world_y);
 float transmission_opacity=mix(.022,.20,clear_space);
 ALPHA=clamp(transmission_opacity+face_alpha*.45+edge_alpha*(f*.50+rim*.59)+glint*.27,0.,.74);
 if(condensation>.002){
  float wet_zone=smoothstep(condensation_floor+foam_boundary_offset(glass_local)+.01,condensation_floor+foam_boundary_offset(glass_local)+.065,glass_world_y)*(1.-smoothstep(.54,.94,abs(dot(n,glass_axis_y))));
  vec2 wet_slope;vec3 w=wet_pattern(glass_local,condensation,wet_slope)*wet_zone;
  wet_slope*=wet_zone;
  vec3 frosted=textureLod(opaque_scene,suv,1.1+2.65*w.x).rgb;
  EMISSION=mix(EMISSION,frosted*.64+vec3(.14),w.x*.91)+vec3(.085)*w.z*(.28+glint);
  NORMAL=normalize(n+vec3(wet_slope*.18,0.));
  ROUGHNESS=mix(ROUGHNESS,.58,w.x);
  ALPHA=clamp(ALPHA+w.x*.56+w.z*.055-w.y*.03,0.,.91);
 }
 // Back faces are a weaker secondary optical interface, not another full exposed wall.
 ALPHA*=FRONT_FACING?1.:.48;
}
