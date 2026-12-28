shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
uniform float refraction_strength : hint_range(0.,.03)=.018;
uniform float liquid_level=-100.;
varying float glass_world_y;
void vertex(){glass_world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;}
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear_mipmap, repeat_disable;
void fragment(){
 vec3 n=normalize(NORMAL);
 vec3 v=normalize(VIEW);
 float nv=clamp(abs(dot(n,v)),0.,1.);
 float r0=pow((ior-1.)/(ior+1.),2.);
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=r0+(1.-r0)*rim*rim*grazing;
 // Softbox specular lobes from fixed studio directions. This small analytic
 // term compensates for alpha-composited highlights on thin dielectric walls.
 vec3 r=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
 float key=pow(max(0.,dot(r,normalize(vec3(-.55,.47,.68)))),26.);
 float strip=pow(max(0.,dot(r,normalize(vec3(.58,.30,-.76)))),40.);
 float glint=clamp(key*.65+strip*.45,0.,1.);
 // Screen-reading approximation samples only the already rendered opaque scene.
 // Keep it a low-opacity contribution so transparent solution remains legible.
 vec2 shift=n.xy*refraction_strength*(.2+.8*(1.-nv));
 vec2 suv=clamp(SCREEN_UV+shift,vec2(.001),vec2(.999));
 vec3 refracted=textureLod(opaque_scene,suv,.35).rgb;
 ALBEDO=mix(glass_tint,vec3(.39,.59,.66),rim*.60)*(.075+.11*f);
 vec3 edge_transmission=mix(vec3(.97,.99,1.),vec3(.68,.83,.88),rim*.75);
 EMISSION=refracted*edge_transmission*.88+vec3(.98,.96,.90)*glint*1.15+vec3(.07,.10,.12)*rim;
 ROUGHNESS=.075;
 METALLIC=0.;
 SPECULAR=.5;
 // Higher transmission contribution in the empty headspace. Where
 // liquid is present, leave most of its transparent pass untouched.
 float clear_space=smoothstep(liquid_level+.015,liquid_level+.09,glass_world_y);
 float transmission_opacity=mix(.018,.13,clear_space);
 ALPHA=clamp(transmission_opacity+face_alpha*.40+edge_alpha*(f*.48+rim*.62)+glint*.23,0.,.66);
}
