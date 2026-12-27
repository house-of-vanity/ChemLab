shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D gradient_tex : source_color,filter_linear,repeat_disable;
uniform float bottom_y;
uniform float height;
varying float layer_y;
void vertex(){layer_y=clamp((VERTEX.y-bottom_y)/height,0.,1.);}
void fragment(){vec3 c=texture(gradient_tex,vec2(layer_y,0.5)).rgb;
 // Gentle surface shading keeps the composition colors readable through glass.
 float facing=abs(dot(normalize(NORMAL),normalize(VIEW)));
 ALBEDO=c*(.76+.24*facing);}
