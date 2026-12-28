shader_type spatial;
render_mode unshaded, cull_disabled;
// Diagnostic opaque surface only. Physical rendering remains unchanged outside this layer.
uniform float temperatures[8];
uniform vec3 origin;
uniform vec3 axis = vec3(0.,1.,0.);
uniform float extent = 1.;
uniform bool by_uv = false;
uniform float uv_extent = 1.;
varying vec3 world_pos;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
vec3 palette(float c){
 // The same declared scale for every surface (not per-object auto contrast).
 if(c<25.)return mix(vec3(.08,.20,.88),vec3(.20,.70,.90),clamp((c-5.)/20.,0.,1.));
 if(c<50.)return mix(vec3(.20,.70,.90),vec3(.98,.85,.18),clamp((c-25.)/25.,0.,1.));
 if(c<80.)return mix(vec3(.98,.85,.18),vec3(.93,.13,.06),clamp((c-50.)/30.,0.,1.));
 if(c<120.)return mix(vec3(.93,.13,.06),vec3(.88,.16,.80),clamp((c-80.)/40.,0.,1.));
 return mix(vec3(.88,.16,.80),vec3(1.,.86,.95),clamp((c-120.)/80.,0.,1.));
}
void fragment(){
 float u=clamp(by_uv ? UV.y/max(uv_extent,.0001) : dot(world_pos-origin,axis)/max(extent,.0001),0.,1.);
 float f=u*7.;int i=int(floor(f));int j=min(7,i+1);
 float t=mix(temperatures[i],temperatures[j],fract(f));
 vec3 color=palette(t);
 // Retain a small orientation cue in the opaque diagnostic so round glass is legible.
 float facing=.85+.15*abs(dot(normalize(NORMAL),normalize(VIEW)));
 ALBEDO=color*facing;
}
