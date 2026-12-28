shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
uniform float reflection_scale : hint_range(.2,1.)=1.;
uniform float wet_axis=1.;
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
// Mobile: world-space broad and narrow softbox bands, no screen copy or blur.
float strip_lobe(vec3 r,vec3 axis,vec2 extent,float soft){
 vec3 side=normalize(cross(vec3(0.,1.,0.),axis));
 vec3 up=cross(axis,side);
 float facing=max(dot(r,axis),.0001);
 vec2 uv=abs(vec2(dot(r,side),dot(r,up)))/facing;
 vec2 d=uv/(extent+vec2(soft*.65));
 return exp(-1.55*dot(d,d))*smoothstep(.02,.24,facing);
}

void fragment(){
 if((aperture_0.w>.0 && distance(glass_local,aperture_0.xyz)<aperture_0.w) || (aperture_1.w>.0 && distance(glass_local,aperture_1.xyz)<aperture_1.w) || (aperture_2.w>.0 && distance(glass_local,aperture_2.xyz)<aperture_2.w) || (aperture_3.w>.0 && distance(glass_local,aperture_3.xyz)<aperture_3.w)) discard;
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float r0=pow((ior-1.)/(ior+1.),2.);
 // A broad, cheap rim envelope keeps thin walls readable at mobile scale.
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=r0+(1.-r0)*rim*rim*grazing;
 vec3 n=normalize(NORMAL);
 vec3 v=normalize(VIEW);
 if(dot(n,v)<0.)n=-n;
 // Softbox specular lobes from fixed studio directions. This small analytic
 // term compensates for alpha-composited highlights on thin dielectric walls.
 vec3 r=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
 float key=strip_lobe(r,normalize(vec3(-.55,.47,.68)),vec2(.08,.50),.10);
 float strip=strip_lobe(r,normalize(vec3(.58,.30,-.76)),vec2(.05,.42),.07);
 float glint=clamp(key*.9+strip*.7,0.,1.)*reflection_scale;
 // Cool desaturated edge tint reads on pale walls as well as dark benches.
 ALBEDO=mix(glass_tint*.88,vec3(.39,.59,.66),rim*.60);
 EMISSION=vec3(.98,.96,.90)*glint*.74+vec3(.07,.10,.12)*rim;
 ROUGHNESS=.16+.09*(1.-reflection_scale);
 METALLIC=0.;
 SPECULAR=.43*reflection_scale;
 ALPHA=clamp(.025+face_alpha*.55+edge_alpha*(f*.48+rim*.62)+glint*.25,0.,.66);
 if(condensation>.002){
  vec2 w=wet_pattern(glass_local,condensation)*smoothstep(condensation_floor+.01,condensation_floor+.09,glass_world_y);
  ALBEDO=mix(ALBEDO,vec3(.76,.83,.85),w.x*.55);
  EMISSION+=vec3(.15,.19,.20)*w.x+vec3(.82,.92,1.)*w.y*.46;
  ROUGHNESS=mix(ROUGHNESS,.43,w.x);
  ALPHA=clamp(ALPHA+w.x*.28+w.y*.24,0.,.85);
 }
 // Back faces are a weaker secondary optical interface, not another full exposed wall.
 ALPHA*=FRONT_FACING?1.:.48;
}
