shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 base_tint : source_color = vec4(.64,.85,.91,.37);
uniform float liquid_ior=1.333;
uniform float volume_scattering=0.;
uniform sampler3D field_tex : filter_linear, repeat_disable;
uniform sampler2D radius_tex : filter_linear, repeat_disable;
uniform bool field_active=false;
uniform float fill_bottom=.2;
uniform float fill_top=1.;
uniform float extent=2.;
uniform float top_radius=.8;
uniform float boil_strength=0.;
uniform float surface_swirl=0.;
uniform float bulk_swirl=0.;
uniform vec4 surface_wake=vec4(0.);
uniform vec4 surface_wake_secondary=vec4(0.);
uniform float vortex_depth=0.;
uniform float vortex_rim=0.;
uniform float vortex_radius=1.;
uniform float effect_clock=0.;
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
void fragment(){
 vec3 col=base_tint.rgb;
 if(field_active){
  vec3 dir=normalize(local_pos-local_camera);
  vec3 sum=vec3(0.);
  float weight=0.;
  for(int i=0;i<24;i++){
   vec3 p=local_pos+dir*((float(i)+.5)*extent/24.);
   float y=(p.y-fill_bottom)/max(.00001,fill_top-fill_bottom);
   if(y<0.||y>1.)continue;
   float r=texture(radius_tex,vec2(y,.5)).r;
   if(r<.0001||length(p.xz)>r)continue;
   vec3 uv=vec3(p.x/(2.*r)+.5,y,p.z/(2.*r)+.5);
   vec4 field=texture(field_tex,clamp(uv,vec3(.001),vec3(.999)));
   sum+=field.rgb;weight+=field.a;
  }
  if(weight>.001)col=sum/weight;
 }
 // Optical meniscus on the unchanged volume-integrated fill plane.
 // A wetting-liquid surface bends upward very slightly toward the wall;
 // tilt the normal near the perimeter rather than changing the solver fill.
 float target_y=vortex_depth>.0001?vortex_rim-vortex_depth+vortex_depth*pow(clamp(length(local_pos.xz)/max(.001,vortex_radius),0.,1.),2.):fill_top;
 float on_top=step(.73,dot(normalize(NORMAL),normalize(view_y)))*(1.-smoothstep(.006,.026,abs(local_pos.y-target_y)));
 float radial=length(local_pos.xz)/max(.0001,top_radius);
 float wet_edge=on_top*smoothstep(.88,.985,radial);
 vec2 outward=local_pos.xz/max(.0001,length(local_pos.xz));
 vec3 radial_view=normalize(view_x*outward.x+view_z*outward.y+vec3(.000001));
 vec2 ripples=vec2(0.);
 if(boil_strength>.01 && on_top>.0){
  vec2 p=local_pos.xz;
  float phase=effect_clock*5.;
  ripples=vec2(cos(p.x*19.+p.y*11.-phase)+.5*cos(p.x*33.-p.y*16.+phase*1.42),sin(p.y*21.-p.x*12.+phase)+.5*sin(p.y*30.+p.x*15.-phase*1.27));
  ripples*=boil_strength*.13*on_top*(1.-wet_edge*.75);
 }
 // Cheap optical shear below the meniscus; fades with the solver's spin.
 vec2 bulk=vec2(0.);
 float wet_depth=max(0.,target_y-local_pos.y);
 float depth_mask=smoothstep(.02,.16,wet_depth)*(1.-on_top)*smoothstep(fill_bottom+.015,fill_bottom+.18,local_pos.y);
 if(bulk_swirl+boil_strength>.005){
  float phase=local_pos.x*4.+local_pos.z*3.+local_pos.y*7.-effect_clock*3.*bulk_swirl;
  bulk=vec2(sin(phase),cos(phase+local_pos.y*3.))*bulk_swirl*.045;
  bulk+=vec2(sin(local_pos.y*24.+local_pos.x*15.-effect_clock*5.),cos(local_pos.y*19.-local_pos.z*17.+effect_clock*4.))*boil_strength*.034;
 }
 if(surface_wake.z>.003){
  vec2 d=local_pos.xz-surface_wake.xy;
  float dist=length(d);
  vec2 pulse=d/max(dist,.001)*sin(dist*34.-surface_wake.w*13.)*exp(-dist*4.-wet_depth*2.)*surface_wake.z;
  ripples+=pulse*.12*on_top;bulk+=pulse*.047;
 }
 if(surface_wake_secondary.z>.003){
  vec2 d=local_pos.xz-surface_wake_secondary.xy;
  float dist=length(d);
  vec2 pulse=d/max(dist,.001)*sin(dist*34.-surface_wake_secondary.w*13.)*exp(-dist*4.-wet_depth*2.)*surface_wake_secondary.z;
  ripples+=pulse*.12*on_top;bulk+=pulse*.047;
 }
 ripples+=bulk*depth_mask;
 NORMAL=normalize(NORMAL-radial_view*(wet_edge*.34+(vortex_depth>.0001?0.:surface_swirl*radial*.20)*on_top)+view_x*ripples.x+view_z*ripples.y);
 float nv=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float r0=pow((liquid_ior-1.)/(liquid_ior+1.),2.);
 float fresnel=r0+(1.-r0)*pow(1.-nv,5.);
 // Analytic chord approximation through the displayed volume. It is
 // deliberately bounded: cheap single-scattering, not path tracing on Web.
 vec3 ray=normalize(local_pos-local_camera);
 float b=dot(local_pos.xz,ray.xz);
 float a=max(dot(ray.xz,ray.xz),.0001);
 float c=dot(local_pos.xz,local_pos.xz)-top_radius*top_radius;
 float chord=max(0.,(-b+sqrt(max(0.,b*b-a*c)))/a);
 float vertical=ray.y>0.?(fill_top-local_pos.y)/max(ray.y,.0001):(fill_bottom-local_pos.y)/min(ray.y,-.0001);
 float optical_distance=clamp(min(chord,max(0.,vertical)),0.,extent);
 float cloud=1.-exp(-volume_scattering*optical_distance);
 ALBEDO=mix(col,vec3(.88,.87,.82),cloud);
 EMISSION=vec3(.15,.17,.18)*wet_edge;
 ALPHA=clamp(mix(base_tint.a,.96,cloud)+fresnel*.055+wet_edge*.07,0.,.99);
 ROUGHNESS=mix(.095,.06,wet_edge);
 SPECULAR=.48;
}
