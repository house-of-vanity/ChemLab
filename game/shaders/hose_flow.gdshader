shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 flow_color : source_color=vec4(1.,.12,.16,1.);
uniform float path_uv_length=1.;
uniform float phase=0.;
uniform float direction=1.;
uniform float strength=0.;
uniform float pattern_count=3.;
uniform bool pressure_mode=false;
void fragment(){
 // Longitudinal UV is actual curve arc distance. Render a shaft with
 // triangular head on both visible sides, following the original spine.
 float along=fract(UV.y/max(path_uv_length,.0001)*pattern_count-phase+0.5)-0.5;
 float x=abs(fract(UV.x*2.+.5)-.5);
 float t=along*direction;
 float half_len=mix(.12,.25,strength);
 float y=(t+half_len)/(2.*half_len);
 float shaft=(1.-smoothstep(.055,.078,x))*step(0.,y)*step(y,.65);
 float head_width=.25*(1.-(y-.55)/.45);
 float head=(1.-smoothstep(max(0.,head_width),max(0.,head_width)+.022,x))*step(.55,y)*step(y,1.);
 float path=clamp(UV.y/max(path_uv_length,.0001),0.,1.);
 float toward_inlet=direction>0.?path:1.-path;
 ALBEDO=pressure_mode?mix(vec3(.227,.659,1.),flow_color.rgb,smoothstep(.35,.65,toward_inlet)):flow_color.rgb;
 ALPHA=max(shaft,head)*sqrt(strength)*flow_color.a;
}
