shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 flow_color : source_color=vec4(1.,.12,.16,1.);
uniform float path_uv_length=1.;
uniform float phase=0.;
uniform float direction=1.;
uniform float strength=0.;
uniform float pattern_count=3.;
void fragment(){
 // UV.y is true arc distance divided by tube circumference. A moving
 // chevron follows the curved sleeve, not an external rigid arrow.
 float distance01=UV.y/max(path_uv_length,.0001);
 float around=abs(fract(UV.x*2.)-.5)*2.;
 float v=fract(distance01*pattern_count-phase+direction*(around-.5)*.24);
 float width=mix(.045,.15,strength);
 float stripe=1.-smoothstep(width,width+.025,abs(v-.5));
 ALBEDO=flow_color.rgb;
 ALPHA=stripe*strength*flow_color.a;
}
