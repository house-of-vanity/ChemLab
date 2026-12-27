shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
void fragment(){
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 // Approximate dielectric Fresnel for borosilicate (IOR ~1.47, normal R~.036).
 float f=.036+.964*pow(1.-nv,5.);
 ALBEDO=mix(glass_tint,vec3(.91,.97,1.),f*.45);
 ROUGHNESS=.10;METALLIC=0.;SPECULAR=.5;
 ALPHA=mix(face_alpha*.35,edge_alpha*.68,f);
}
