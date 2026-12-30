shader_type spatial;
render_mode cull_disabled;
uniform sampler2D face_tex : source_color, filter_linear_mipmap, repeat_disable;
void fragment(){
 vec3 ink=texture(face_tex,UV).rgb;
 ALBEDO=ink*vec3(.86,.87,.85);
 ROUGHNESS=.72; METALLIC=0.; SPECULAR=.34;
 // Only the actual LCD's active green segments emit. Ink and panel do not.
 vec2 px=UV*vec2(360.,126.);
 float lcd=float(px.x>87.&&px.x<175.&&px.y>32.&&px.y<75.);
 float lit=smoothstep(.19,.62,ink.g)*smoothstep(.06,.22,ink.g-ink.r);
 EMISSION=ink*lit*lcd*.45;
}
