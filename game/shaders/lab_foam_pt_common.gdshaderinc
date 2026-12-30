// Native PT gets a lit dielectric alpha shell, not an emissive card. The
// fork does not expose a true participating-medium shader for this material.
uniform vec4 tint:source_color=vec4(.94,.96,.93,1.);
uniform float cell_size=.045;
uniform float liquid_fraction=.16;
uniform float optical_clear=0.;
uniform float clock=0.;
uniform float film_ior=1.333;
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
 vec2 grid=plane/size+(underside?vec2(0.):vec2(.055*clock,-.12*clock));
 grid=mat2(vec2(.866,-.5),vec2(.5,.866))*grid;
 grid+=vec2(sin(grid.y*.39+grid.x*.13),cos(grid.x*.32-grid.y*.19))*.24;
 vec2 bucket=floor(grid),f=fract(grid),nearest=vec2(0.);
 float first=10.,second=10.,seed=0.;
 for(int y=-1;y<=1;y++){for(int x=-1;x<=1;x++){
  vec2 off=vec2(float(x),float(y)),id=bucket+off;
  float h=hash(id+vec2(13.7,31.2));
  vec2 q=off+.035+.93*vec2(hash(id+7.),hash(id+53.))-f;
  if(!underside)q+=vec2(sin(clock*.62+h*17.),cos(clock*.43+h*11.))*.045;
  float d=dot(q,q);
  if(d<first){second=first;first=d;nearest=q;seed=h;}else if(d<second){second=d;}
 }}
 float edge=sqrt(second)-sqrt(first);
 // Distance-based conservative footprint; no screen derivatives in RT stages.
 float px=max(.015,length(VERTEX)/(720.*size));
 float detail=1.-smoothstep(.25,.72,px);
 float rim=(1.-smoothstep(.028,.075+px,edge))*detail;
 float lens=1.-smoothstep(.02,.65,sqrt(first));
 float wet=clamp(liquid_fraction/.24,0.,1.);
 float clear=clamp(optical_clear,0.,1.);
 float bend=(underside?.045:.37)*detail*smoothstep(.02,.16,edge);
 vec3 slope=(tu*nearest.x+tv*nearest.y)*bend;
 NORMAL=normalize(NORMAL-slope*(FRONT_FACING?1.:-1.));
 // The former opaque foam had readable cell cavities and bright wet
 // borders. Keep exactly that physically lit contrast on the sealed shell.
 vec3 cavity=tint.rgb*(.55+.28*seed)+vec3(.035)*lens;
 vec3 border=mix(tint.rgb,vec3(.98,.995,1.),.38+wet*.28);
 vec3 optical=mix(tint.rgb,mix(cavity,border,rim),detail);
 ROUGHNESS=clamp(mix(.43,.19,wet)+lens*.07-rim*.10-clear*.05,.055,.55);
 float f0=pow((film_ior-1.)/(film_ior+1.),2.);
 SPECULAR=clamp(sqrt(f0/.16),.15,.85);METALLIC=0.;
 #ifdef LAB_FOAM_TRANSPARENT
 // Material changes category only while effectively opaque, so dense foam
 // and clear-film foam share a continuous optical response. Premul source
 // radiance must carry its own opacity; otherwise the volume washes out.
 float opacity=1.-.68*smoothstep(.35,1.,clear);
 ALPHA=clamp(opacity*(FRONT_FACING?1.:.96),.30,1.);
 ALBEDO=optical*ALPHA;
 #else
 ALBEDO=optical;
 #endif
}
