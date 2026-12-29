shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
// Reduced bench-only light transmission footprint of the actual liquid volume.
uniform float extinction=0.;
uniform float path_length=1.;
uniform float strength=.2;
uniform float rim_reflectance=.02;
uniform vec3 optical_color : source_color=vec3(1.);
uniform vec3 light_color : source_color=vec3(1.);
varying vec3 world_position;
void vertex(){world_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 if(abs(world_position.x)>8.49||abs(world_position.z)>5.08)discard;
 float radial=length(UV*2.-1.);
 float footprint=1.-smoothstep(.68,1.,radial);
 float chord=sqrt(max(0.,1.-radial*radial))*path_length;
 vec3 trans=exp(-extinction*chord)*pow(clamp(optical_color,vec3(.08),vec3(1.)),vec3(chord*.7));
 float blocked=1.-dot(trans,vec3(.2126,.7152,.0722));
 float rim=exp(-pow((radial-.77)/.14,2.))*rim_reflectance*exp(-extinction*chord)*strength*.3;
 float shadow=clamp(footprint*(blocked+rim_reflectance*.65)*strength,0.,.50);
 ALBEDO=mix(optical_color*.08,light_color*.9,rim/max(.0001,shadow+rim));
 ALPHA=clamp(shadow+rim,0.,.5);
}
