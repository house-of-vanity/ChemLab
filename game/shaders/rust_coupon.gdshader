shader_type spatial;
uniform float progress : hint_range(0.,1.) = 0.;
varying vec3 surface_pos;
float hash(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float noise3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);float n00=mix(hash(i),hash(i+vec3(1,0,0)),f.x),n10=mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),n01=mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),n11=mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x);return mix(mix(n00,n10,f.y),mix(n01,n11,f.y),f.z);}
void vertex(){surface_pos=VERTEX;}
void fragment(){float n=.64*noise3(surface_pos*13.)+.36*noise3(surface_pos*45.);float cover=smoothstep(n-.09,n+.09,progress);vec3 rust=mix(vec3(.27,.075,.023),vec3(.69,.22,.052),noise3(surface_pos*30.));vec3 steel=mix(vec3(.18,.22,.27),vec3(.39,.44,.49),noise3(surface_pos*10.));ALBEDO=mix(steel,rust,cover);METALLIC=mix(.82,.02,cover);ROUGHNESS=mix(.29,.84,cover);}
