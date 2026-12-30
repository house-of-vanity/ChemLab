shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled;
// Native PT gets a lit dielectric alpha shell, not an emissive card. The
// fork does not expose a true participating-medium shader for this material.
uniform vec4 tint:source_color=vec4(.94,.96,.93,1.);
uniform float cell_size=.045;
uniform float liquid_fraction=.16;
uniform float optical_clear=0.;
varying vec3 p;
varying vec3 n;
varying vec3 tu;
varying vec3 tv;
float hash(vec2 q){return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453);}
void vertex(){
 p=VERTEX;n=NORMAL;
 bool cap=abs(n.y)>.68;
 tu=normalize(MODELVIEW_NORMAL_MATRIX*(cap?vec3(1.,0.,0.):normalize(vec3(-p.z,0.,p.x)+vec3(.0001))));
 tv=normalize(MODELVIEW_NORMAL_MATRIX*(cap?vec3(0.,0.,1.):vec3(0.,1.,0.)));
}
void fragment(){
 bool cap=abs(n.y)>.68;
 bool underside=n.y<-.68;
 float size=max(.008,cell_size)*(underside?.32:1.);
 vec2 plane=cap?p.xz:vec2(atan(p.z,p.x)*max(.04,length(p.xz)),p.y);
 vec2 grid=mat2(vec2(.866,-.5),vec2(.5,.866))*plane/size;
 vec2 bucket=floor(grid),f=fract(grid),nearest=vec2(0.);
 float first=10.,second=10.;
 for(int y=-1;y<=1;y++){for(int x=-1;x<=1;x++){
  vec2 off=vec2(float(x),float(y)),id=bucket+off;
  vec2 q=off+.10+.80*vec2(hash(id+7.),hash(id+53.))-f;
  float d=dot(q,q);
  if(d<first){second=first;first=d;nearest=q;}else if(d<second){second=d;}
 }}
 float edge=sqrt(second)-sqrt(first);
 // Distance-based conservative footprint; no screen derivatives in RT stages.
 float px=max(.015,length(VERTEX)/(720.*size));
 float detail=1.-smoothstep(.25,.72,px);
 float rim=(1.-smoothstep(.03,.10+px,edge))*detail;
 float wet=clamp(liquid_fraction/.24,0.,1.);
 float clear=clamp(optical_clear,0.,1.);
 float bend=(underside?.045:.37)*detail*smoothstep(.02,.16,edge);
 vec3 slope=(tu*nearest.x+tv*nearest.y)*bend;
 NORMAL=normalize(NORMAL-slope*(FRONT_FACING?1.:-1.));
 ALBEDO=mix(tint.rgb,vec3(.98,.995,1.),rim*.20);
 ROUGHNESS=clamp(mix(.34,.13,wet)-clear*.07+rim*.05,.06,.4);
 SPECULAR=.52;METALLIC=0.;
 // Both boundaries transmit; a clear glycerol film is less opaque.
 // No extra emission, no dependence on screen texture or camera facing.
 float opacity=mix(.68,.11,clear);
 ALPHA=clamp(opacity*(FRONT_FACING?1.:.75)+rim*.08,.06,.81);
}
