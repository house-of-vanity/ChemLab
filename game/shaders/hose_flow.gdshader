shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 flow_color : source_color=vec4(1.,.12,.16,1.);
uniform float path_uv_length=1.;
uniform float phase=0.;
uniform float head_phase=0.;
uniform float direction=1.;
uniform float visibility=0.;
uniform float pattern_count=3.;
uniform bool pressure_mode=false;
void fragment(){
 // Longitudinal UV is physical arc distance along the original spine.
 // A broad, nearly constant-size line drifts slowly. Small triangles
 // advance independently within it; the same signed rates share scales.
 float u=UV.y/max(path_uv_length,.0001)*pattern_count;
 float t=(fract(u-phase+.5)-.5)*direction;
 float segment=1.-smoothstep(.34,.40,abs(t));
 float x=abs(fract(UV.x*4.+.5)-.5);
 float shaft=(1.-smoothstep(.12,.21,x))*segment;
 float head_t=fract((u-head_phase)*direction*3.0);
 float triangle=step(.51,head_t)*(1.-smoothstep(.83,.88,head_t));
 float head_width=.40*clamp((.88-head_t)/.37,0.,1.);
 float heads=(1.-smoothstep(max(0.,head_width),max(0.,head_width)+.07,x))*triangle*segment;
 float path=clamp(UV.y/max(path_uv_length,.0001),0.,1.);
 float toward_inlet=direction>0.?path:1.-path;
 vec3 tint=pressure_mode?mix(vec3(.227,.659,1.),flow_color.rgb,smoothstep(.35,.65,toward_inlet)):flow_color.rgb;
 ALBEDO=mix(tint,mix(tint,vec3(1.),.32),heads);
 ALPHA=max(shaft,heads)*visibility*flow_color.a;
}
