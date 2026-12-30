uniform vec4 base_tint : source_color = vec4(.64,.85,.91,.37);
uniform float liquid_ior=1.333;
uniform vec4 optical_tint : source_color=vec4(.98,.99,1.,.045);
uniform bool normal_optics=true;
uniform bool geometric_meniscus=false;
uniform bool puddle_mode=false;
uniform float liquid_roughness=.032;
#ifdef LAB_HYBRID_OPTICS
uniform sampler2D opaque_liquid_scene : hint_screen_texture, filter_linear, repeat_disable;
#define LAB_REFLECTION_COLOR opaque_liquid_scene
#include "res://shaders/lab_screen_reflection.gdshaderinc"
#undef LAB_REFLECTION_COLOR
#endif
uniform float volume_scattering=0.;
#ifdef LAB_NATIVE_PT_ATLAS
uniform sampler2D fluorescence_tex : filter_linear, repeat_disable;
uniform sampler2D field_tex : filter_linear, repeat_disable;
#include "res://shaders/lab_pt_atlas.gdshaderinc"
#else
uniform sampler3D fluorescence_tex : filter_linear, repeat_disable;
uniform sampler3D field_tex : filter_linear, repeat_disable;
#endif
uniform bool fluorescence_active=false;
uniform sampler2D radius_tex : filter_linear, repeat_disable;
uniform bool field_active=false;
uniform int volume_samples : hint_range(12,64)=24;
uniform float fill_bottom=.2;
uniform float fill_top=1.;
uniform float extent=2.;
uniform float top_radius=.8;
uniform float boil_strength=0.;
uniform float surface_swirl=0.;
uniform float surface_micro=0.;
uniform float surface_micro_frequency=2.15;
uniform float surface_micro_edge=.12;
uniform float bulk_swirl=0.;
uniform vec4 surface_wake=vec4(0.);
uniform vec4 surface_wake_secondary=vec4(0.);
uniform float vortex_depth=0.;
uniform float vortex_rim=0.;
uniform float vortex_radius=1.;
uniform float effect_clock=0.;
uniform vec4 thin_film=vec4(0.);
uniform float thin_film_angle=0.;
uniform vec2 thin_film_wall=vec2(0.);
#include "res://shaders/lab_thin_film.gdshaderinc"
varying vec3 local_pos;
varying vec3 local_camera;
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;
void vertex(){
 local_pos=VERTEX;
 view_x=normalize(MODELVIEW_MATRIX[0].xyz);
 view_y=normalize(MODELVIEW_MATRIX[1].xyz);
 view_z=normalize(MODELVIEW_MATRIX[2].xyz);
 local_camera=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}
#include "res://shaders/lab_camera_fade.gdshaderinc"
// A dose impulse is a localized radial slope, not a periodic surface lattice.
// A negative strength marks a one-shot wave with elapsed age in w.
vec2 optical_wake(vec4 state,vec2 point,float depth){
 vec2 d=point-state.xy;float r=length(d);vec2 axis=d/max(r,.001);
 if(state.z<-.003){
  float age=max(0.,state.w),ring=r-age*.34;
  float width=.045+age*.028;float x=ring/max(.001,width);
  float crest=x*exp(-x*x*1.7);
  float depression=exp(-r*r/.009)*exp(-age*9.)*min(1.,r/.07);
  return axis*(crest*1.6-depression)*(-state.z)*exp(-depth*4.);
 }
 return axis*sin(r*34.-state.w*13.)*exp(-r*4.-depth*2.)*state.z;
}
void fragment(){
 lab_camera_clip(VERTEX,FRAGCOORD.xy);
 vec3 col=base_tint.rgb;
 vec3 fluorescence=vec3(0.);
 if(field_active||fluorescence_active){
  vec3 dir=normalize(local_pos-local_camera);
  vec3 sum=vec3(0.);
  float weight=0.;
  int first_sample=0,last_sample=volume_samples;
#ifdef LAB_NATIVE_PT_ATLAS
  // Bound the loop to the vertical liquid interval. Preserve the exact old
  // sample grid and per-sample shape tests; just skip guaranteed empty steps.
  float spacing=extent/float(volume_samples);
  if(abs(dir.y)>.00001 && spacing>.000001){
   float t0=(fill_bottom-local_pos.y)/dir.y;
   float t1=(fill_top-local_pos.y)/dir.y;
   first_sample=int(clamp(ceil(min(t0,t1)/spacing-.5001),0.,float(volume_samples)));
   last_sample=int(clamp(floor(max(t0,t1)/spacing-.4999)+1.,0.,float(volume_samples)));
  }
#endif
  for(int i=first_sample;i<last_sample;i++){
   vec3 p=local_pos+dir*((float(i)+.5)*extent/float(volume_samples));
   float y=(p.y-fill_bottom)/max(.00001,fill_top-fill_bottom);
   if(y<0.||y>1.)continue;
   float r=texture(radius_tex,vec2(y,.5)).r;
   if(r<.0001||length(p.xz)>r)continue;
   vec3 uv=vec3(p.x/(2.*r)+.5,y,p.z/(2.*r)+.5);
   vec3 lookup=clamp(uv,vec3(.001),vec3(.999));
   #ifdef LAB_NATIVE_PT_ATLAS
   if(field_active){vec4 field=PT_ATLAS_SAMPLE(field_tex,lookup,8.);sum+=field.rgb;weight+=field.a;}
   if(fluorescence_active)fluorescence+=PT_ATLAS_SAMPLE(fluorescence_tex,lookup,8.).rgb*(24./float(volume_samples));
#else
   if(field_active){vec4 field=texture(field_tex,lookup);sum+=field.rgb;weight+=field.a;}
   if(fluorescence_active)fluorescence+=texture(fluorescence_tex,lookup).rgb*(24./float(volume_samples));
#endif
  }
  if(weight>.001)col=sum/weight;
 }
 // Optical meniscus on the unchanged volume-integrated fill plane.
 // A wetting-liquid surface bends upward very slightly toward the wall;
 // tilt the normal near the perimeter rather than changing the solver fill.
 float target_y=vortex_depth>.0001?vortex_rim-vortex_depth+vortex_depth*pow(clamp(length(local_pos.xz)/max(.001,vortex_radius),0.,1.),2.):fill_top;
 float on_top=step(.73,dot(normalize(NORMAL),normalize(view_y)))*(1.-smoothstep(.006,.026,abs(local_pos.y-target_y)));
 float radial=length(local_pos.xz)/max(.0001,top_radius);
 float wet_edge=puddle_mode?0.:on_top*smoothstep(.88,.985,radial);
 vec2 outward=local_pos.xz/max(.0001,length(local_pos.xz));
 vec3 radial_view=normalize(view_x*outward.x+view_z*outward.y+vec3(.000001));
 vec2 ripples=vec2(0.);
 if(surface_micro>.001){
  float up=smoothstep(.22,.80,dot(normalize(NORMAL),normalize(view_y)));
  float upper=up*smoothstep(target_y-.12,target_y-.008,local_pos.y);
  float rim_damping=puddle_mode?1.:1.-.84*smoothstep(1.-surface_micro_edge,1.,radial);
  vec2 p=local_pos.xz;
  float a=sin(dot(p,vec2(18.,11.))-effect_clock*surface_micro_frequency);
  float b=sin(dot(p,vec2(-13.,23.))+effect_clock*surface_micro_frequency*.72);
  ripples=(vec2(.73,.45)*a+vec2(-.37,.66)*b)*surface_micro*upper*rim_damping;
 }
 if(boil_strength>.01 && on_top>.0){
  vec2 p=local_pos.xz;
  float phase=effect_clock*5.;
  // Subtle nonstationary waves; real caps and local wakes carry boiling.
  ripples+=vec2(cos(p.x*8.3+p.y*5.7-phase*.38+.43*sin(p.y*4.1+phase*.14))+.22*cos(p.x*15.1-p.y*8.9+phase*.54),sin(p.y*9.7-p.x*6.1+phase*.44+.37*sin(p.x*3.4-phase*.12))+.22*sin(p.y*13.9+p.x*7.7-phase*.46))*boil_strength*.042*on_top*(1.-wet_edge*.75);
 }
 // Cheap optical shear below the meniscus; fades with the solver's spin.
 vec2 bulk=vec2(0.);
 float wet_depth=max(0.,target_y-local_pos.y);
 float depth_mask=smoothstep(.02,.16,wet_depth)*(1.-on_top)*smoothstep(fill_bottom+.015,fill_bottom+.18,local_pos.y);
 if(bulk_swirl+boil_strength>.005){
  float phase=local_pos.x*4.+local_pos.z*3.+local_pos.y*7.-effect_clock*3.*bulk_swirl;
  bulk=vec2(sin(phase),cos(phase+local_pos.y*3.))*bulk_swirl*.022;
  bulk+=vec2(sin(local_pos.y*24.+local_pos.x*15.-effect_clock*5.),cos(local_pos.y*19.-local_pos.z*17.+effect_clock*4.))*boil_strength*.012;
 }
 if(abs(surface_wake.z)>.003){
  vec2 pulse=optical_wake(surface_wake,local_pos.xz,wet_depth);
  ripples+=pulse*(surface_wake.z<0.?.095:.050)*on_top;bulk+=pulse*.020;
 }
 if(abs(surface_wake_secondary.z)>.003){
  vec2 pulse=optical_wake(surface_wake_secondary,local_pos.xz,wet_depth);
  ripples+=pulse*(surface_wake_secondary.z<0.?.095:.050)*on_top;bulk+=pulse*.020;
 }
 ripples+=bulk*depth_mask;
 if(thin_film.w>.001 && on_top>.01){ripples-=lab_film_wall_slope(local_pos.xz/max(.001,top_radius),thin_film_wall)*on_top;}
 NORMAL=normalize(NORMAL-radial_view*((geometric_meniscus?0.:wet_edge*.34)+(vortex_depth>.0001?0.:surface_swirl*radial*.20)*on_top)+view_x*ripples.x+view_z*ripples.y);
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float r0=pow((liquid_ior-1.)/(liquid_ior+1.),2.);
 float fresnel=r0+(1.-r0)*pow(1.-nv,5.);
 vec3 film_reflection=vec3(fresnel);
 if(thin_film.w>.001 && on_top>.01){
  float thickness=lab_film_thickness(local_pos.xz/max(.001,top_radius),thin_film.x,thin_film.w,effect_clock,thin_film_angle,thin_film_wall);
  if(thickness>=0.){
   vec3 f=lab_film_reflectance(nv,thin_film.y,thin_film.z,thickness);
   film_reflection=mix(vec3(fresnel),f,on_top*(1.-smoothstep(1000.,2500.,thickness)));
  }
 }

 // Analytic chord approximation through the displayed volume. It is
 // deliberately bounded: cheap single-scattering, not path tracing on Web.
 vec3 ray=normalize(local_pos-local_camera);
 float b=dot(local_pos.xz,ray.xz);
 float a=max(dot(ray.xz,ray.xz),.0001);
 float c=dot(local_pos.xz,local_pos.xz)-top_radius*top_radius;
 float chord=max(0.,(-b+sqrt(max(0.,b*b-a*c)))/a);
 float vertical=ray.y>0.?(fill_top-local_pos.y)/max(ray.y,.0001):(fill_bottom-local_pos.y)/min(ray.y,-.0001);
 float optical_distance=clamp(min(chord,max(0.,vertical)),0.,extent);
 if(puddle_mode) optical_distance=clamp((local_pos.y-fill_bottom)/max(abs(ray.y),.16),0.,max(.001,fill_top-fill_bottom)*3.);
 float cloud=1.-exp(-volume_scattering*optical_distance);
 ALBEDO=mix(col,vec3(.88,.87,.82),cloud);
 EMISSION=vec3(.15,.17,.18)*wet_edge+fluorescence*extent*.90+film_reflection*float(thin_film.w>.001)*on_top*.55;
 ALPHA=clamp(max(mix(base_tint.a,.96,cloud)+fresnel*.055+wet_edge*.07,min(.83,max(fluorescence.r,max(fluorescence.g,fluorescence.b))*.45)),0.,.99);
 ROUGHNESS=mix(.095,.06,wet_edge);
 SPECULAR=.48;
#ifdef LAB_NATIVE_PT_ATLAS
 // True fluorescence is the only emitted radiance; use the measured film
 // reflectance to modulate the native dielectric lobe (RGB F0 unavailable).
 EMISSION=fluorescence*extent*.90;
 float reflectance_f0=pow((liquid_ior-1.)/(liquid_ior+1.),2.);
 float film_luma=dot(film_reflection,vec3(.2126,.7152,.0722));
 SPECULAR=clamp(sqrt(mix(reflectance_f0,film_luma,on_top*float(thin_film.w>.001))/.16),.05,1.);
 ROUGHNESS=clamp(liquid_roughness+cloud*.3,.03,.45);
#endif
#ifdef LAB_HYBRID_OPTICS
 if(normal_optics){
  // Bound the Snell displacement using the actual medium path. This is a
  // single-pass approximation: opaque scene only, no recursive rays.
  vec3 n=normalize(NORMAL);vec3 v=normalize(VIEW);if(dot(n,v)<0.)n=-n;
  vec3 transmitted=refract(-v,n,1./max(liquid_ior,1.001));
  vec2 offset=vec2(transmitted.x+v.x,-transmitted.y-v.y)*clamp(optical_distance*.050,puddle_mode?.0001:.012,.105);
  vec3 bg=texture(opaque_liquid_scene,clamp(SCREEN_UV+offset,vec2(.002),vec2(.998))).rgb;
  vec3 tint=field_active?col:optical_tint.rgb;
  vec3 absorption=pow(clamp(tint,vec3(.06),vec3(1.)),vec3(optical_distance*.68));
  float transmittance=1.-cloud;
  // Real lighting colors the non-transmitted part. No global white emissive tint.
  ALBEDO=mix(tint*.035,vec3(.72,.70,.65)*mix(vec3(1.),tint,.22),cloud);
  // The liquid shares the actual opaque-depth reflection pass with glass.
  vec4 reflected=lab_ssr_trace(VERTEX,n,v,SCREEN_UV,PROJECTION_MATRIX,INV_PROJECTION_MATRIX,fresnel,liquid_roughness+cloud*.30+.035);
  vec3 world_reflected=normalize((INV_VIEW_MATRIX*vec4(reflect(-v,n),0.)).xyz);
  vec3 environment=mix(vec3(.10,.13,.16),vec3(.55,.60,.66),smoothstep(-.1,.8,world_reflected.y));
  vec3 reflection=mix(environment,reflected.rgb,reflected.a)*film_reflection*(1.-cloud*.70);
  EMISSION=bg*absorption*transmittance*(vec3(1.)-film_reflection)*.97+reflection+vec3(.10,.12,.13)*wet_edge+fluorescence*extent*.90;
  ALPHA=clamp(.36+transmittance*.38+cloud*.54+fresnel*.15+wet_edge*.06,0.,.97);
  ROUGHNESS=clamp(liquid_roughness+cloud*.3+.035,.04,.42);
  SPECULAR=.38;
 }
#endif
}
