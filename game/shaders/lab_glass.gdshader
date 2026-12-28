shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
void fragment(){
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 // Approximate dielectric Fresnel for borosilicate (IOR ~1.47, normal R~.036).
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=.036+.964*rim*rim*grazing;
 ALBEDO=mix(glass_tint,vec3(.39,.59,.66),rim*.60);
 EMISSION=vec3(.07,.10,.12)*rim;
 ROUGHNESS=.10;METALLIC=0.;SPECULAR=.5;
 ALPHA=clamp(.025+face_alpha*.55+edge_alpha*(f*.48+rim*.62),0.,.65);
}
