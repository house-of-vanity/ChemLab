shader_type spatial;
// Equivalent inexpensive optical foam finish for WebGL Compatibility.
// All geometry is one envelope plus a fixed population of visible domes.
uniform vec4 tint:source_color=vec4(.94,.96,.93,1.);
uniform float cell_size=.045;
uniform float liquid_fraction=.16;
uniform float clock=0.;
uniform vec4 dose_spot=vec4(0.);
varying vec3 p;
varying vec3 n;
float hash(vec2 q){return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453);}
void vertex(){p=VERTEX;n=NORMAL;}
void fragment(){
 vec2 plane=abs(n.y)>.68?p.xz:vec2(atan(p.z,p.x)*max(.04,length(p.xz)),p.y);
 vec2 grid=plane/max(.008,cell_size)+vec2(.055*clock,-.12*clock);
 grid=mat2(vec2(.866,-.5),vec2(.5,.866))*grid;
 grid+=vec2(sin(grid.y*.39+grid.x*.13),cos(grid.x*.32-grid.y*.19))*.24;
 vec2 bucket=floor(grid),f=fract(grid);
 float first=10.,second=10.,seed=0.;
 vec2 nearest=vec2(0.);
 for(int y=-1;y<=1;y++){for(int x=-1;x<=1;x++){
  vec2 off=vec2(float(x),float(y)),id=bucket+off;
  float h=hash(id+vec2(13.7,31.2));
  vec2 center=.035+.93*vec2(hash(id+7.),hash(id+53.));
  center+=vec2(sin(clock*.62+h*17.),cos(clock*.43+h*11.))*.045;
  vec2 q=off+center-f;float d=dot(q,q)+.15*smoothstep(.82,1.,fract(clock*(.14+.24*h)+h));
  if(d<first){second=first;first=d;nearest=q;seed=h;}else if(d<second){second=d;}
 }}
 float wet=clamp(liquid_fraction/.24,0.,1.);
 float px=max(.012,length(fwidth(grid))*.8);
 float edge=1.-smoothstep(.028,.075+px,sqrt(second)-sqrt(first));
 float detail=1.-smoothstep(.27,.75,px);
 float lens=1.-smoothstep(.02,.65,sqrt(first));
 vec3 cavity=tint.rgb*(.55+.28*seed)+vec3(.035)*lens;
 vec3 rim=mix(tint.rgb,vec3(.98,.995,1.),.38+wet*.28);
 float spot=abs(n.y)>.68 && dose_spot.z>.003?(1.-smoothstep(0.,max(.01,dose_spot.w),length(p.xz-dose_spot.xy)))*dose_spot.z:0.;
 ALBEDO=mix(mix(tint.rgb,mix(cavity,rim,edge),detail),tint.rgb*.78,spot*.55);
 ROUGHNESS=clamp(mix(.43,.19,wet)+lens*.07-edge*.10*detail,.10,.55);
 SPECULAR=.62;
 // Small inexpensive optical relief; no screen-space refraction layers.
 NORMAL_MAP=vec3(.5+nearest.x*.18*detail*(1.-spot),.5+nearest.y*.18*detail*(1.-spot),1.);
 NORMAL_MAP_DEPTH=.75;
}
