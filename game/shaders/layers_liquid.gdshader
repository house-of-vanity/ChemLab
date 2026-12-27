shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never;
uniform sampler2D gradient_tex : source_color,filter_linear,repeat_disable;
uniform sampler2D stir_tex : filter_linear,repeat_disable;
uniform bool show_flow=true;
uniform bool show_composition=true;
uniform float bottom_y;
uniform float height;
varying float layer_y;
varying vec2 azimuth_pos;
void vertex(){layer_y=clamp((VERTEX.y-bottom_y)/height,0.,1.);azimuth_pos=VERTEX.xz;}
void fragment(){vec3 c=texture(gradient_tex,vec2(layer_y,0.5)).rgb;
 float facing=abs(dot(normalize(NORMAL),normalize(VIEW)));
 vec3 motion=texture(stir_tex,vec2(layer_y,.5)).rgb;
 float a=atan(azimuth_pos.y,azimuth_pos.x)*4.+layer_y*20.;
 float swirl=sin(a)*(motion.g*2.-1.)-cos(a)*(motion.b*2.-1.);
 // Optional diagnostic field: weakly highlight rotating bands only at active heights.
 float mask=show_flow?pow(abs(swirl),7.)*sqrt(clamp(motion.r,0.,1.))*.22:0.;
 float oil=texture(gradient_tex,vec2(layer_y,.5)).a;
 float phase_edge=abs(texture(gradient_tex,vec2(clamp(layer_y-.012,0.,1.),.5)).a-texture(gradient_tex,vec2(clamp(layer_y+.012,0.,1.),.5)).a);
 vec3 neutral=mix(vec3(.68,.81,.87),vec3(.83,.85,.83),oil);
 ALBEDO=mix((show_composition?c:neutral)*(.76+.24*facing),vec3(.85,.96,1.),mask);
 ALPHA=show_composition?.94:clamp(.24+.09*oil+.35*phase_edge,.22,.62);}
