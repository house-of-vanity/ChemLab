shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
void fragment(){
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float r0=pow((ior-1.)/(ior+1.),2.);
 // A broad, cheap rim envelope keeps thin walls readable at mobile scale.
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=r0+(1.-r0)*rim*rim*grazing;
 vec3 n=normalize(NORMAL);
 vec3 v=normalize(VIEW);
 // Softbox specular lobes from fixed studio directions. This small analytic
 // term compensates for alpha-composited highlights on thin dielectric walls.
 vec3 r=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
 float key=pow(max(0.,dot(r,normalize(vec3(-.55,.47,.68)))),26.);
 float strip=pow(max(0.,dot(r,normalize(vec3(.58,.30,-.76)))),40.);
 float glint=clamp(key*.65+strip*.45,0.,1.);
 // Cool desaturated edge tint reads on pale walls as well as dark benches.
 ALBEDO=mix(glass_tint,vec3(.39,.59,.66),rim*.60);
 EMISSION=vec3(.98,.96,.90)*glint*1.15+vec3(.07,.10,.12)*rim;
 ROUGHNESS=.10;
 METALLIC=0.;
 SPECULAR=.5;
 ALPHA=clamp(.025+face_alpha*.55+edge_alpha*(f*.48+rim*.62)+glint*.23,0.,.65);
}
