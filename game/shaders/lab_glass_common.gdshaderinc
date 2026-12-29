uniform vec3 glass_tint : source_color=vec3(.96,.98,1.);
uniform float face_alpha : hint_range(0.,1.)=.04;
uniform float edge_alpha : hint_range(0.,1.)=.46;
uniform float ior=1.47;
uniform vec4 optical_glass_tint : source_color=vec4(.985,.995,1.,.035);
uniform float glass_roughness=.045;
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

// Quantized cumulative wetness; texture is a tiny 8×8 film map. No
// high-contrast procedural beads or periodic long tails.
vec3 wet_pattern(vec3 p,float amount,out vec2 wet_slope){
 float height=clamp(p.y/max(wet_extent,.1)+(wet_axis<0.? .5:0.),0.,1.);
 float lon=(atan(p.z,p.x)+3.14159265)/6.2831853;
 float cold=height<.5?mix(wet_cold.x,wet_cold.y,height*2.):mix(wet_cold.y,wet_cold.z,height*2.-1.);
 float fog=wet_field_ready?texture(wet_field,vec2(lon,clamp(height,.0625,.9375))).r:amount*cold;
 float grain=sin(p.x*83.+p.y*112.+sin(p.z*74.))*sin(p.y*93.-p.z*87.);
 // Fine optical slope only: no visible dots, no cyan emission.
 wet_slope=vec2(grain,sin(p.z*79.+p.y*81.))*fog*.065;
 return vec3(clamp(fog*(.94+.06*grain)*(1.-wet_film_clear*.78),0.,1.),0.,0.);
}

void vertex(){glass_world_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y;glass_local=VERTEX;glass_axis_x=normalize(MODELVIEW_MATRIX[0].xyz);glass_axis_y=normalize(MODELVIEW_MATRIX[1].xyz);glass_axis_z=normalize(MODELVIEW_MATRIX[2].xyz);}

float dielectric_fresnel(float cosine,float index){float r=(index-1.)/(index+1.);float a=1.-clamp(cosine,0.,1.);return r*r+(1.-r*r)*a*a*a*a*a;}
