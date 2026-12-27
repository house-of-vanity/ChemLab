shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
void fragment(){
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float r0=pow((ior-1.)/(ior+1.),2.);
 float f=r0+(1.-r0)*pow(1.-nv,5.);
 vec3 n=normalize(NORMAL);
 vec3 v=normalize(VIEW);
 // Softbox specular lobes from fixed studio directions. This small analytic
 // term compensates for alpha-composited highlights on thin dielectric walls.
 vec3 r=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
 float key=pow(max(0.,dot(r,normalize(vec3(-.55,.47,.68)))),26.);
 float strip=pow(max(0.,dot(r,normalize(vec3(.58,.30,-.76)))),40.);
 float glint=clamp(key*.65+strip*.45,0.,1.);
 ALBEDO=mix(glass_tint,vec3(.94,.98,1.),f*.5);
 EMISSION=vec3(.98,.96,.90)*glint*1.1;
 ROUGHNESS=.085;
 METALLIC=0.;
 SPECULAR=.5;
 ALPHA=clamp(face_alpha*.44+f*edge_alpha*.73+.018*(1.-nv)+glint*.25,0.,.60);
}
