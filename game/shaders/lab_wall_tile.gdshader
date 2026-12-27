shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Satin ceramic tiles, world-sized repeating grout; render-only static backdrop.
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
 ALBEDO=mix(tile_color*(.92+.10*v)*(.87+.13*bevel),grout_color,grout);
 ROUGHNESS=mix(.37,.84,grout);
 SPECULAR=.43;
}
