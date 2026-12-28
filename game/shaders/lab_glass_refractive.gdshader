shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Refraction (normal-driven screen offset and mip blur) adapted from
// Binbun3D Frosted Glass Fast, CC0: https://binbun3d.itch.io/frosted-glass
// ChemLab keeps transparent contents in a separate pass; do not make glass opaque.
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
uniform float refraction_strength : hint_range(0.,.04)=.025;
uniform float liquid_level=-100.;
varying float glass_world_y;
void vertex(){glass_world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;}
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear_mipmap, repeat_disable;

// View-dependent rectangular softboxes in world space. Unlike a circular
// glint, these produce the long bright streaks expected on curved glassware.
float softbox(vec3 r, vec3 axis, vec2 extent, float softness){
 vec3 side=normalize(cross(vec3(0.,1.,0.),axis));
 vec3 up=normalize(cross(axis,side));
 float facing=max(dot(r,axis),.0001);
 vec2 uv=abs(vec2(dot(r,side),dot(r,up)))/facing;
 vec2 mask=1.-smoothstep(extent,extent+vec2(softness),uv);
 return mask.x*mask.y*smoothstep(.02,.24,facing);
}
void fragment(){
 vec3 n=normalize(NORMAL);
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
 vec3 highlights=vec3(1.,.96,.87)*key*1.35+vec3(.77,.90,1.)*strip*1.20+vec3(.92,.97,1.)*ceiling*.48+vec3(.95,.98,1.)*detail*.48;
 float glint=clamp(key*.95+strip*.8+ceiling*.4+detail*.3,0.,1.);
 // The CC0 fast shader's screen offset and mipmap blur, tuned for clear
 // laboratory borosilicate rather than fully frosted privacy glass.
 vec2 shift=vec2(n.x,-n.y)*refraction_strength*grazing;
 vec2 suv=clamp(SCREEN_UV+shift,vec2(.001),vec2(.999));
 vec3 refracted=textureLod(opaque_scene,suv,.25+rim*1.15).rgb;
 vec3 edge_transmission=mix(glass_tint,vec3(.72,.86,.92),rim*.45);
 ALBEDO=mix(glass_tint,vec3(.44,.62,.70),rim*.30)*(.12+.18*f);
 EMISSION=refracted*edge_transmission*.86+highlights+vec3(.04,.07,.09)*rim;
 ROUGHNESS=.085;
 METALLIC=0.;
 SPECULAR=.88;
 // A real transparent material: opaque-screen refraction cannot sample the
 // separate liquid pass. Suppress that contribution below the meniscus.
 float clear_space=smoothstep(liquid_level+.015,liquid_level+.09,glass_world_y);
 float transmission_opacity=mix(.022,.20,clear_space);
 ALPHA=clamp(transmission_opacity+face_alpha*.45+edge_alpha*(f*.50+rim*.59)+glint*.43,0.,.76);
}
