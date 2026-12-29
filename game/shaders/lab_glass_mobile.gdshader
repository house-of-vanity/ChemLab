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
uniform float wet_runoff=0.;
uniform float condensation_floor=-100.;
uniform float effect_clock=0.;
uniform float bulk_swirl=0.;
uniform float bulk_boil=0.;
uniform float bulk_clock=0.;
uniform float bulk_floor=-100.;
uniform vec4 surface_wake=vec4(0.);
uniform vec3 wet_cold=vec3(.65);
uniform float wet_extent=2.;
varying vec3 glass_local;
varying vec3 glass_axis_x;
varying vec3 glass_axis_y;
varying vec3 glass_axis_z;
// Low-frequency wall-form error; stable in object coordinates, never animated.
uniform float glass_irregularity : hint_range(0., .04)=.010;
uniform float glass_seed=0.;
vec4 glass_form(vec3 p){
 float a=p.y*5.7+glass_seed,b=p.y*9.1+glass_seed*1.7;
 float c=dot(p,vec3(3.2,3.8,-2.7))+glass_seed*.8;
 // Horizontal bands change slowly with height. Small azimuthal variation
 // breaks symmetry but is an order of magnitude weaker.
 vec3 slope=vec3(.055*cos(c),.68*cos(a)+.24*cos(b)+.035*cos(c),-.045*cos(c));
 return vec4(slope*glass_irregularity,.025*(sin(a)*.70+sin(b)*.23+sin(c)*.07));
}

float wet_hash(float x){return fract(sin(x*127.1+31.7)*43758.5453);}
vec3 wet_rivulets(vec3 p,float wet,float runoff,float t,float axis,float extent,vec3 cold_values,out vec2 wet_slope){
 wet_slope=vec2(0.);
 float height=clamp(p.y/max(extent,.1)+(axis<0.? .5:0.),0.,1.);
 float cold=height<.5?mix(cold_values.x,cold_values.y,height*2.):mix(cold_values.y,cold_values.z,height*2.-1.);
 float moisture=clamp(wet*cold,0.,1.);
 float flux=clamp(runoff*cold,0.,1.);
 float lon=(atan(p.z,p.x)+3.14159265)/6.2831853*15.;
 float lane=floor(lon);
 float seed=wet_hash(lane);
 float h=wet_hash(lane+39.7);
 float depth=axis*p.y;
 float descent=1.-height;
 if(axis<0.)descent=height;
 float curve=.12*sin(depth*mix(3.,7.,h)+seed*31.)+.065*sin(depth*13.+h*23.);
 float join=smoothstep(.22,.85,descent+.14*sin(depth*3.+seed*21.));
 float center=.5+curve+.032*sin(t*.4+seed*35.+depth*8.);
 float separation=mix(.24,.015,join);
 float total=0.;float cleared=0.;
 for(int i=0;i<2;i++){
  float side=float(i)*2.-1.;
  float k=wet_hash(lane*13.9+float(i)*8.71);
  float phase=depth*mix(2.5,5.4,h)+t*mix(.36,.79,seed)+seed*9.3+mix(k*.67,0.,join);
  float rel=fract(phase)-mix(.22,.40,wet_hash(lane*13.9+floor(phase)*4.37));
  float event=wet_hash(lane*23.9+floor(phase)*4.37);
  float x=fract(lon)-center-side*separation;
  float width=mix(.027,.104,pow(flux,.7))*mix(.65,1.35,event)*(1.+join*.35);
  float run=flux*mix(.75,1.0,seed);
  float enabled=smoothstep(k-.07,k+.07,run*.85)*smoothstep(event-.13,event+.13,clamp(run+.26,0.,1.));
  vec2 head_pos=vec2(x/max(width,.001),rel/mix(.071,.17,flux));
  float head=1.-smoothstep(.34,1.,length(head_pos));
  wet_slope+=head_pos*head*enabled*.72;
  float tail=(1.-smoothstep(width*.18,width*.50,abs(x)))*smoothstep(.01,.07,rel)*(1.-smoothstep(.12,mix(.17,.36,flux),rel));
  wet_slope.x+=clamp(x/max(width*.5,.001),-1.,1.)*tail*enabled*.30;
  float continuous=smoothstep(.72,.99,flux)*(1.-smoothstep(width*.15,width*.65,abs(x)))*(.7+.3*sin(phase*6.2831853));
  float drop=max(enabled*max(head,tail*.48),continuous*.72);
  total=1.-(1.-total)*(1.-drop);
  float trail=enabled*(1.-smoothstep(width*.65,width*1.35,abs(x)))*smoothstep(.0,.08,rel)*(1.-smoothstep(.16,.67,rel));
  cleared=max(cleared,max(trail,continuous*.75));
 }
 float grow=1.-cleared;
 vec2 grid=vec2(lon*17.,p.y*37.);
 vec2 cell=floor(grid);
 float bead_seed=wet_hash(cell.x*13.7+cell.y*7.9);
 vec2 bead_center=vec2(wet_hash(bead_seed*41.),wet_hash(bead_seed*71.))*.44+.28;
 vec2 local=fract(grid)-bead_center;
 float mass=clamp(moisture*grow,0.,1.);
 float size=mix(.045,.27,mass)*mix(.65,1.3,bead_seed)*sqrt(grow);
 float bead=(1.-smoothstep(size*.68,size+.035,length(local)))*smoothstep(bead_seed-.08,bead_seed+.08,mass);
 wet_slope+=local/max(size,.01)*bead*.42;
 return vec3(moisture*grow*(.32+.14*bead),total,bead);
}
vec3 wet_pattern(vec3 p,float amount,out vec2 wet_slope){
 return wet_rivulets(p,amount,wet_runoff,effect_clock,wet_axis,wet_extent,wet_cold,wet_slope);
}

void vertex(){glass_world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;glass_local=VERTEX;glass_axis_x=normalize(MODELVIEW_MATRIX[0].xyz);glass_axis_y=normalize(MODELVIEW_MATRIX[1].xyz);glass_axis_z=normalize(MODELVIEW_MATRIX[2].xyz);}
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
 vec4 shape=glass_form(glass_local);
 vec3 surface_n=normalize(NORMAL+glass_axis_x*shape.x+glass_axis_y*shape.y+glass_axis_z*shape.z);
 float nv=clamp(abs(dot(surface_n,normalize(VIEW))),0.,1.);
 float r0=pow((ior-1.)/(ior+1.),2.);
 // A broad, cheap rim envelope keeps thin walls readable at mobile scale.
 float grazing=1.-nv;
 float rim=grazing*grazing;
 float f=r0+(1.-r0)*rim*rim*grazing;
 vec4 form=glass_form(glass_local);
 vec3 n=normalize(NORMAL+glass_axis_x*form.x+glass_axis_y*form.y+glass_axis_z*form.z);
 NORMAL=n;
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
  vec2 wet_slope;vec3 w=wet_pattern(glass_local,condensation,wet_slope)*smoothstep(condensation_floor+.01,condensation_floor+.09,glass_world_y);
  ALBEDO=mix(ALBEDO,vec3(.76,.83,.85),w.x*.55);
  EMISSION+=vec3(.15,.19,.20)*w.x+vec3(.82,.92,1.)*w.y*.30+vec3(.58,.68,.73)*w.z*.23;
  NORMAL=normalize(n+vec3(wet_slope*.32,0.));
  ROUGHNESS=mix(ROUGHNESS,.43,w.x);
  ALPHA=clamp(ALPHA+w.x*.28+w.y*.15+w.z*.06,0.,.85);
 }
 // Back faces are a weaker secondary optical interface, not another full exposed wall.
 ALPHA*=FRONT_FACING?1.:.48;
}
