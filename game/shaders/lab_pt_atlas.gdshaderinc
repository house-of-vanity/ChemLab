// A D-slice horizontal atlas with D-by-D slices (all current fields are cubes).
// Clamp to each slice's texel centres so hardware filtering cannot bleed across slices.
vec2 pt_atlas_uv(vec3 uv,float z,float d){
 vec2 xy=clamp(uv.xy*d-vec2(.5),vec2(0.),vec2(d-1.))+vec2(.5);
 return vec2((xy.x+z*d)/(d*d),xy.y/d);
}
float pt_atlas_z(vec3 uv,float d){return clamp(uv.z*d-.5,0.,d-1.);}
#define PT_ATLAS_SAMPLE(tex,uv,d) mix(texture(tex,pt_atlas_uv(uv,floor(pt_atlas_z(uv,d)),d)),texture(tex,pt_atlas_uv(uv,min(d-1.,floor(pt_atlas_z(uv,d))+1.),d)),fract(pt_atlas_z(uv,d)))
