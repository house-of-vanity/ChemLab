shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 flow_color : source_color=vec4(1.,.12,.16,1.);
uniform float path_uv_length=1.;
uniform float phase=0.;
uniform float head_phase=0.;
uniform float direction=1.;
uniform float visibility=0.;
uniform float pattern_count=1.;
uniform float fade_start=.10;
uniform float fade_end=.10;
uniform bool pressure_mode=false;
void fragment(){
 // One camera-facing ribbon and one arrowhead per spine, rather than
 // four repeated narrow stripes. Slow pulse and head have separate log rates.
 float path=clamp(UV.y/max(path_uv_length,.0001),0.,1.);
 float facing=clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.);
 float across=sqrt(max(0.,1.-facing*facing));
 float pulse=1.-smoothstep(.26,.39,abs(fract(path-phase+.5)-.5));
 float shaft=(1.-smoothstep(.27,.42,across))*(.32+.52*pulse);
 float axial=(fract(path-head_phase+.5)-.5)*direction;
 float head_mask=smoothstep(-.105,-.085,axial)*(1.-smoothstep(.065,.085,axial));
 float width=.87*clamp((.085-axial)/.19,0.,1.);
 float head=(1.-smoothstep(max(.015,width-.08),max(.04,width+.05),across))*head_mask;
 float edge=smoothstep(0.,max(.004,fade_start),path)*smoothstep(0.,max(.004,fade_end),1.-path);
 float toward_inlet=direction>0.?path:1.-path;
 vec3 tint=pressure_mode?mix(vec3(.12,.48,.95),flow_color.rgb,smoothstep(.35,.65,toward_inlet)):flow_color.rgb;
 ALBEDO=mix(tint,tint*.74,head*.7);
 ALPHA=max(shaft,head)*edge*visibility*flow_color.a;
}
