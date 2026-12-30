uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
uniform vec4 optical_glass_tint : source_color=vec4(.985,.995,1.,.035);
uniform float glass_roughness=.045;
uniform bool refined_dielectric=false;
uniform float glass_wall_thickness=.035;
uniform float glass_wall_radius=.9;
uniform float reflection_scale : hint_range(.2,1.)=1.;
uniform float wet_axis=1.;
uniform float refraction_strength : hint_range(0.,.05)=.025;
uniform float liquid_level=-100.;
varying float glass_world_y;
uniform float condensation : hint_range(0.,1.)=0.;
uniform vec4 aperture_0=vec4(0.);
uniform vec4 aperture_1=vec4(0.);
uniform vec4 aperture_2=vec4(0.);
uniform vec4 aperture_3=vec4(0.);
uniform float wet_runoff=0.;
uniform float condensation_floor=-100.;
uniform vec3 foam_boundary_a=vec3(0.);
uniform vec3 foam_boundary_b=vec3(0.);
float foam_boundary_offset(vec3 p){
 float u=mod(atan(p.z,p.x)+6.2831853,6.2831853)*.95492966;
 int i=int(floor(u));
 float v[6]=float[6](foam_boundary_a.x,foam_boundary_a.y,foam_boundary_a.z,foam_boundary_b.x,foam_boundary_b.y,foam_boundary_b.z);
 return mix(v[i],v[(i+1)%6],fract(u));
}
uniform float effect_clock=0.;
uniform float bulk_swirl=0.;
uniform float bulk_boil=0.;
uniform float bulk_clock=0.;
uniform float bulk_floor=-100.;
uniform vec4 surface_wake=vec4(0.);
uniform vec3 wet_cold=vec3(.65);
uniform float wet_extent=2.;
uniform sampler2D wet_field : filter_linear, repeat_enable;
uniform bool wet_field_ready=false;
uniform float wet_film_clear=0.;
varying vec3 glass_local;
varying vec3 glass_axis_x;
varying vec3 glass_axis_y;
varying vec3 glass_axis_z;
// Low-frequency wall-form error; stable in object coordinates, never animated.
uniform float glass_irregularity : hint_range(0., .04)=.0025;
uniform float glass_seed=0.;
vec4 glass_form(vec3 p){
 float a=p.y*5.7+glass_seed,b=p.y*9.1+glass_seed*1.7;
 float c=dot(p,vec3(3.2,3.8,-2.7))+glass_seed*.8;
 // Horizontal bands change slowly with height. Small azimuthal variation
 // breaks symmetry but is an order of magnitude weaker.
 vec3 slope=vec3(.055*cos(c),.68*cos(a)+.24*cos(b)+.035*cos(c),-.045*cos(c));
 return vec4(slope*glass_irregularity,.008*(sin(a)*.70+sin(b)*.23+sin(c)*.07));
}

// The optical layer depicts a dense, clinging population of unresolved droplets.
// Larger beads and narrow gravity-wiped lanes are material-space, not extra meshes.
// All three scales stay coherent with the evolving physical condensate coverage.
float condensate_hash(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
vec3 condensate_beads(vec2 uv,vec2 cells,float wet,float threshold,float filter_width){
 vec2 p=uv*cells;
 p.x+=.60*sin(uv.y*61.+1.8*sin(uv.x*43.9823));
 p.y+=.49*sin(uv.x*150.7964+1.5*sin(uv.y*38.));
 p.x+=condensate_hash(vec2(floor(p.y),13.))*.86;
 vec2 c=floor(p);c.x=mod(c.x,cells.x);
 float a=condensate_hash(c+vec2(21.,7.)),b=condensate_hash(c+vec2(51.,19.));
 float rnd=condensate_hash(c+vec2(7.,23.));
 float presence=smoothstep(threshold+rnd*.42,threshold+rnd*.42+.16,wet);
 vec2 d=fract(p)-vec2(.5+(.5-a)*.42,.5+(.5-b)*.42);
 d.y*=mix(.78,1.18,b);
 float radius=mix(.11,.37,smoothstep(.04,.88,wet))*mix(.65,1.14,a);
 float dist=length(d);
 float aa=max(.022,filter_width*max(cells.x,cells.y)*.65);
 float core=presence*(1.-smoothstep(max(.0,radius-aa),radius+aa,dist));
 float ring=presence*smoothstep(radius*.64-aa,radius*.86+aa,dist)*(1.-smoothstep(radius+aa,radius*1.12+aa,dist));
 float light=clamp(.53+.45*dot(d/max(radius,.05),vec2(-.45,.89)),.1,1.);
 return vec3(core,ring*light,ring*(1.-light));
}
vec3 condensate_optics(vec2 uv,float coverage,float clock,float footprint,out vec2 slope){
 slope=vec2(0.); // Keep large-scale wall refraction independent of this microtexture.
 float wet=clamp(coverage,0.,1.);
 float fog=smoothstep(.012,.64,wet);
 // Two dissimilar populations avoid regular tiled beads. At a distance, their
 // subpixel contrast fades to the same diffuse matte instead of sparkling.
 float micro_lod=1.-smoothstep(.004,.012,footprint);
 float mid_lod=1.-smoothstep(.008,.025,footprint);
 vec3 micro=vec3(0.);if(micro_lod>.01)micro=condensate_beads(uv,vec2(268.,132.),wet,.025,footprint)*micro_lod;
 vec3 medium=vec3(0.);if(mid_lod>.01 && wet>.60)medium=condensate_beads(uv+vec2(.018,.007),vec2(108.,52.),wet,.70,footprint)*mid_lod;
 float x=uv.x*38.;float lane=mod(floor(x),38.);
 float seed=condensate_hash(vec2(lane,91.)),speed=condensate_hash(vec2(lane,17.));
 float track=.25+.50*seed+.055*sin(uv.y*13.+seed*21.)+.018*sin(uv.y*34.+speed*8.);
 float lane_dist=abs(fract(x)-track);
 float phase=fract(clock*(.055+.065*speed)+seed);
 float head=1.05-phase*1.12;
 float length_y=.19+.53*speed;
 float strength=smoothstep(.30,.78,wet)*smoothstep(.27,.75,seed);
 float history=smoothstep(head-.018,head+.02,uv.y)*(1.-smoothstep(head+length_y*.75,head+length_y,uv.y));
 float cycle=smoothstep(0.,.07,phase)*(1.-smoothstep(.86,1.,phase));
 float width=mix(.065,.19,speed)*mix(.65,1.12,wet);
 float line=1.-smoothstep(width*.45,width+max(.012,footprint*38.),lane_dist);
 float trail=strength*line*max(cycle*history,.42*smoothstep(.04,.2,uv.y)*(1.-smoothstep(.87,.99,uv.y)));
 float runhead=strength*cycle*(1.-smoothstep(.60,1.12,length(vec2(lane_dist/max(.03,width*1.45),(uv.y-head)/.026))));
 float beads=max(micro.x*.83,medium.x*.78);
 float rim=max(micro.y*.83,medium.y*.95);
 float dark=max(micro.z*.65,medium.z*.76);
 // Clear cores and wiped paths admit more stable transmission; dense tiny
 // beads scatter ambient light, while their asymmetric rim catches it.
 float matte=clamp(fog*(.88-.37*beads+.23*rim-.10*dark)*(1.-trail*.96),0.,1.);
 return vec3(matte,clamp(beads*(1.-trail)+runhead,0.,1.),clamp(rim*(1.-trail)+runhead*.65,0.,1.));
}

vec3 wet_pattern(vec3 p,float amount,out vec2 wet_slope){
 float height=clamp(p.y/max(wet_extent,.1)+(wet_axis<0.? .5:0.),0.,1.);
 float lon=(atan(p.z,p.x)+3.14159265)/6.2831853;
 float cold=height<.5?mix(wet_cold.x,wet_cold.y,height*2.):mix(wet_cold.y,wet_cold.z,height*2.-1.);
 float fog=wet_field_ready?texture(wet_field,vec2(lon,clamp(height,.0625,.9375))).r:amount*cold;
 float footprint=max(fwidth(lon),fwidth(height)); vec3 optical=condensate_optics(vec2(lon,height),clamp(fog,0.,1.),effect_clock,footprint,wet_slope);
 optical.x*=1.-wet_film_clear*.82;
 return optical;
}

void vertex(){glass_world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;glass_local=VERTEX;glass_axis_x=normalize(MODELVIEW_MATRIX[0].xyz);glass_axis_y=normalize(MODELVIEW_MATRIX[1].xyz);glass_axis_z=normalize(MODELVIEW_MATRIX[2].xyz);}

float dielectric_fresnel(float cosine,float index){float r=(index-1.)/(index+1.);float a=1.-clamp(cosine,0.,1.);return r*r+(1.-r*r)*a*a*a*a*a;}
