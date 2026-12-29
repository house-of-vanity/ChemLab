shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Satin ceramic tiles, world-sized repeating grout; render-only static backdrop.
uniform bool authored_ready=false;
uniform sampler2D authored_albedo : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D authored_detail : filter_linear_mipmap,repeat_enable;
uniform float authored_scale=1.;
uniform float authored_normal_strength=.22;
uniform vec3 tile_color : source_color = vec3(.59,.64,.60);
uniform vec3 grout_color : source_color = vec3(.34,.38,.35);
uniform vec2 tile_size = vec2(1.20,.69);
varying vec3 world_pos;
varying vec3 world_normal;
void vertex(){
 world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
 vec2 plane=abs(world_normal.z)>.5?world_pos.xy:world_pos.zy;
 vec2 grid=plane/tile_size;
 grid.x+=floor(grid.y)*.5;
 vec2 q=fract(grid);
 float dist=min(min(q.x,1.-q.x)*tile_size.x,min(q.y,1.-q.y)*tile_size.y);
 float grout=1.-smoothstep(.012,.024,dist);
 float bevel=smoothstep(.018,.04,dist);
 float v=fract(sin(dot(floor(grid),vec2(12.9898,78.233)))*43758.5453);
 float glaze=sin(plane.x*21.3+sin(plane.y*12.2))*sin(plane.y*24.8+sin(plane.x*11.));
 float grain=sin(plane.x*155.7+sin(plane.y*74.))*sin(plane.y*143.2+sin(plane.x*82.));
 vec2 slope=vec2(sign(q.x-.5),sign(q.y-.5))*(1.-smoothstep(.020,.043,dist))*.16;
 vec3 face_color=tile_color*(.91+.13*v)*(.88+.12*bevel)*(1.+glaze*.025+grain*.009);
 float face_rough=.31+glaze*.045+grain*.018;
 if(authored_ready){
  vec2 uv=q*authored_scale;vec4 detail=texture(authored_detail,uv);
  face_color=mix(face_color,texture(authored_albedo,uv).rgb*(.93+.10*v),.78);
  face_rough=clamp(detail.a,.12,.9);slope+=(detail.rg*2.-1.)*authored_normal_strength*(1.-grout);
 }else slope+=vec2(glaze*.022,grain*.009)*(1.-grout);
 NORMAL=normalize(NORMAL + TANGENT*slope.x + BINORMAL*slope.y);
 ALBEDO=mix(face_color,grout_color*(.95+grain*.075),grout);
 ROUGHNESS=mix(face_rough,.85,grout);
 SPECULAR=.43;
}
