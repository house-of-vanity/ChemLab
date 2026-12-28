shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Refraction (normal-driven screen offset and mip blur) adapted from
// Binbun3D Frosted Glass Fast, CC0: https://binbun3d.itch.io/frosted-glass
// ChemLab keeps transparent contents in a separate pass; do not make glass opaque.
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
uniform float reflection_scale : hint_range(.2,1.)=1.;
uniform float wet_axis=1.;
uniform float refraction_strength : hint_range(0.,.04)=.025;
uniform float liquid_level=-100.;
varying float glass_world_y;
uniform float condensation : hint_range(0.,1.)=0.;
uniform vec4 aperture_0=vec4(0.);
uniform vec4 aperture_1=vec4(0.);
uniform vec4 aperture_2=vec4(0.);
uniform vec4 aperture_3=vec4(0.);
uniform float condensation_floor=-100.;
uniform float effect_clock=0.;
varying vec3 glass_local;
float wet_hash(float x){return fract(sin(x*127.1+31.7)*43758.5453);}
// Approximate wall wetting by local cylindrical coordinates. Continuous
// streaks move toward the lower end; the pattern is attached to the vessel.
vec2 wet_pattern(vec3 p,float amount){
 float lon=(atan(p.z,p.x)+3.14159265)/6.2831853*24.;
 float lane=floor(lon);
 float h=wet_hash(lane);
 float enabled=step(h,amount*.92);
 // The vertical vessel drains toward -Y; the sloped process core toward +Y.
 float y=fract(p.y*wet_axis*2.2+effect_clock*(.25+.32*h)+h*10.);
 float crossline=abs(fract(lon)-.5+.09*sin(p.y*8.+h*31.));
 float head=(1.-smoothstep(.075,.17,crossline))*(1.-smoothstep(.025,.11,abs(y-.24)));
 float tail=(1.-smoothstep(.023,.055,crossline))*smoothstep(.26,.33,y)*(1.-smoothstep(.65,.97,y));
 float droplet=enabled*max(head,tail*.62);
 float fog=amount*(.68+.21*sin(p.y*7.+lon*.68)+.11*sin(p.y*13.-lon*2.1));
 return vec2(clamp(fog,0.,1.),droplet);
}

void vertex(){glass_world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;glass_local=VERTEX;}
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
void fragment(){
 if((aperture_0.w>.0 && distance(glass_local,aperture_0.xyz)<aperture_0.w) || (aperture_1.w>.0 && distance(glass_local,aperture_1.xyz)<aperture_1.w) || (aperture_2.w>.0 && distance(glass_local,aperture_2.xyz)<aperture_2.w) || (aperture_3.w>.0 && distance(glass_local,aperture_3.xyz)<aperture_3.w)) discard;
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
 vec3 highlights=vec3(1.,.96,.87)*key*.82+vec3(.77,.90,1.)*strip*.77+vec3(.92,.97,1.)*ceiling*.35+vec3(.95,.98,1.)*detail*.30;
 highlights=reflection_scale*highlights/(vec3(1.)+highlights*.85);
 float glint=clamp(key*.95+strip*.8+ceiling*.4+detail*.3,0.,1.)*reflection_scale;
 // The CC0 fast shader's screen offset and mipmap blur, tuned for clear
 // laboratory borosilicate rather than fully frosted privacy glass.
 vec2 shift=vec2(n.x,-n.y)*refraction_strength*grazing;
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
  float wet_zone=smoothstep(condensation_floor+.01,condensation_floor+.09,glass_world_y);
  vec2 w=wet_pattern(glass_local,condensation)*wet_zone;
  vec3 frosted=textureLod(opaque_scene,suv,.9+2.0*w.x).rgb;
  EMISSION=mix(EMISSION,frosted*.76+vec3(.17,.20,.21),w.x*.77)+vec3(.81,.94,1.)*w.y*.42;
  ROUGHNESS=mix(ROUGHNESS,.43,w.x);
  ALPHA=clamp(ALPHA+w.x*.26+w.y*.22,0.,.85);
 }
 // Back faces are a weaker secondary optical interface, not another full exposed wall.
 ALPHA*=FRONT_FACING?1.:.48;
}
