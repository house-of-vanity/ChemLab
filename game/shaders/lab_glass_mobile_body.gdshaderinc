// Mobile: world-space broad and narrow softbox bands, no screen copy or blur.
float strip_lobe(vec3 r,vec3 axis,vec2 extent,float soft){
 vec3 side=normalize(cross(vec3(0.,1.,0.),axis));
 vec3 up=cross(axis,side);
 float facing=max(dot(r,axis),.0001);
 vec2 uv=abs(vec2(dot(r,side),dot(r,up)))/facing;
 vec2 d=uv/(extent+vec2(soft*.65));
 return exp(-1.55*dot(d,d))*smoothstep(.02,.24,facing);
}

#ifdef LAB_HYBRID_OPTICS
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
#define LAB_REFLECTION_COLOR opaque_scene
#include "res://shaders/lab_screen_reflection.gdshaderinc"
#undef LAB_REFLECTION_COLOR
#endif
#include "res://shaders/lab_camera_fade.gdshaderinc"
void fragment(){
 lab_camera_clip(VERTEX,FRAGCOORD.xy);
 if((aperture_0.w>.0 && distance(glass_local,aperture_0.xyz)<aperture_0.w) || (aperture_1.w>.0 && distance(glass_local,aperture_1.xyz)<aperture_1.w) || (aperture_2.w>.0 && distance(glass_local,aperture_2.xyz)<aperture_2.w) || (aperture_3.w>.0 && distance(glass_local,aperture_3.xyz)<aperture_3.w)) discard;
 vec4 form=glass_form(glass_local);
 vec3 n=normalize(NORMAL+glass_axis_x*form.x+glass_axis_y*form.y+glass_axis_z*form.z);
 // Shared film field, evaluated only on wet glass. The perturbed normal
 // now affects the same single screen refraction sample as dry glass.
 vec3 w=vec3(0.);
 vec2 wet_slope=vec2(0.);
 if(condensation>.002){
  float floor_at_cell=condensation_floor+foam_boundary_offset(glass_local);
  float wet_zone=smoothstep(floor_at_cell+.01,floor_at_cell+.065,glass_world_y)*(1.-smoothstep(.54,.94,abs(dot(n,glass_axis_y))));
#ifdef LAB_NATIVE_PT_GLASS
  // A dry or foam-covered hit has exactly zero condensate contribution.
  // Avoid the expensive drop/flow field evaluation for that entire layer.
  if(wet_zone>0.){
#endif
   w=wet_pattern(glass_local,condensation,wet_slope)*wet_zone;
   wet_slope*=wet_zone;
   n=normalize(n+vec3(wet_slope*.18,0.));
#ifdef LAB_NATIVE_PT_GLASS
  }
#endif
 }
 NORMAL=n;
 vec3 v=normalize(VIEW);
 if(dot(n,v)<0.)n=-n;
 float nv=clamp(dot(n,v),0.,1.);
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=dielectric_fresnel(nv,ior);
 // Softbox specular lobes from fixed studio directions. This small analytic
 // term compensates for alpha-composited highlights on thin dielectric walls.
 vec3 r=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
 float key=strip_lobe(r,normalize(vec3(-.55,.47,.68)),vec2(.08,.50),.10);
 float strip=strip_lobe(r,normalize(vec3(.58,.30,-.76)),vec2(.05,.42),.07);
 float glint=clamp(key*.9+strip*.7,0.,1.)*reflection_scale;
 // Same tint, IOR and face/edge coefficients as the desktop descriptor.
 ALBEDO=mix(glass_tint*.88,vec3(.39,.59,.66),rim*.60);
 EMISSION=vec3(.98,.96,.90)*glint*.74+vec3(.07,.10,.12)*rim;
 ROUGHNESS=.16+.09*(1.-reflection_scale);
 METALLIC=0.;
 SPECULAR=.43*reflection_scale;
 ALPHA=clamp(.025+face_alpha*.55+edge_alpha*(f*.48+rim*.62)+glint*.25,0.,.66);
#ifdef LAB_NATIVE_PT_GLASS
 // The NVIDIA renderer alpha-peels transparents (no refracted ray). Avoid
 // injecting unavailable screen pixels into emission. Real light drives the
 // low-roughness wet glass highlight; Fresnel controls thin-wall opacity.
 // Premultiplied transparent layers retain the full native specular
 // contribution instead of attenuating it twice by the glass opacity.
 // Low diffuse and Fresnel transmission preserve clear face/silhouette.
 ALBEDO=mix(glass_tint*.008,glass_tint*.075,rim*.65);
 EMISSION=vec3(.0);
 ROUGHNESS=max(.035,glass_roughness);
 SPECULAR=.52;
 ALPHA=clamp(face_alpha*.65+f*.65+edge_alpha*rim*.58+.016,0.,.78);
 if(refined_dielectric){
  // The actual lathed shell contains both faces, its rolled lip and thick
  // base. Each interface contributes Fresnel reflectance and the bounded
  // optical path through the wall; do not draw a fake emissive outline.
  float f0=pow((ior-1.)/(ior+1.),2.);
  float wall=max(.001,glass_wall_thickness*(1.+form.w));
  float curvature_limit=sqrt(max(1.,2.*glass_wall_radius/wall));
  float optical_path=min(1./max(.045,nv),curvature_limit);
  float absorption=1.-exp(-min(.014,face_alpha*.18)*optical_path);
  SPECULAR=clamp(sqrt(f0/.16),.0,1.);
  // Thick oblique edges have a tiny neutral/greenish scattering term, not emission.
  float edge_path=smoothstep(1.7,curvature_limit,optical_path);
  ALBEDO=glass_tint*mix(.004,.035,absorption)+vec3(.023,.037,.031)*edge_path;
  float polished_rim=smoothstep(.55,.93,abs(dot(n,glass_axis_y)));
  ROUGHNESS=mix(max(.045,glass_roughness*1.35),max(.025,glass_roughness*.85),polished_rim);
  ALPHA=clamp(f+(1.-f)*absorption,0.,.98);
  // The native renderer still composes straight peels, not refracted paths.
  // Fresnel and shell geometry are physical; transmission direction is not
  // replaced by a fabricated screen-space reflection in this PT mode.
 }
#endif
#ifdef LAB_HYBRID_OPTICS
 // A single opaque-scene sample shared across all transmissive surfaces.
 // The bounded Snell deviation uses each optical material's actual IOR.
 // Below the measured fill line do not paint the opaque scene over liquid.
 vec3 t=refract(-v,n,1./max(1.001,ior));
 vec2 shift=vec2(t.x+v.x,-t.y-v.y)*refraction_strength*(1.+form.w);
 float air=smoothstep(liquid_level+.015,liquid_level+.105,glass_world_y);
 float transmission=air*(1.-f);
 // Below the fill line transmission is zero. Avoid a full-screen sample
 // on that glass interface, where it cannot contribute to the image.
 vec3 bg=vec3(0.);
 if(transmission>.002) bg=texture(opaque_scene,clamp(SCREEN_UV+shift,vec2(.002),vec2(.998))).rgb;
 vec3 highlight=vec3(1.,.96,.88)*key*.52+vec3(.80,.90,1.)*strip*.48;
 ALBEDO=glass_tint*.05;
 // Refraction remains independent. Fresnel apportions real reflected
 // scene radiance; analytic lighting is retained where the ray misses.
 vec3 fallback_reflection=EMISSION*.64*(1.-transmission)+highlight*(.55*transmission+.12);
 vec4 reflected=vec4(0.);
 if(FRONT_FACING) reflected=lab_ssr_trace(VERTEX,n,v,SCREEN_UV,PROJECTION_MATRIX,INV_PROJECTION_MATRIX,f,glass_roughness+w.x*.26);
 EMISSION=bg*optical_glass_tint.rgb*.99*transmission+mix(fallback_reflection,reflected.rgb*f+highlight*.08,reflected.a*reflection_scale);
 ALPHA=clamp(ALPHA*.72+transmission*.68*(FRONT_FACING?1.:.35)+reflected.a*f*.18,0.,.86);
 ROUGHNESS=max(.075,glass_roughness+.05+.07*(1.-reflection_scale));
#endif
 if(condensation>.002){
  ALBEDO=mix(ALBEDO,vec3(.77,.79,.80),w.x*.57);
  #ifdef LAB_NATIVE_PT_GLASS
  EMISSION=vec3(0.);
#else
  EMISSION=EMISSION*(1.-w.x*.66)+vec3(.14)*w.x+vec3(.11)*w.z*(.28+glint);
#endif
  ROUGHNESS=mix(ROUGHNESS,.69,w.x*.90);
  ALPHA=clamp(ALPHA+w.x*.56+w.z*.06-w.y*.03,0.,.91);
 }
 // Back faces are a weaker secondary optical interface, not another full exposed wall.
 #ifdef LAB_NATIVE_PT_GLASS
 if(!refined_dielectric)ALPHA*=FRONT_FACING?1.:.48;
#else
 ALPHA*=FRONT_FACING?1.:.48;
#endif
}
