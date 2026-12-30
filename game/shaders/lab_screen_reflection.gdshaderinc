// Bounded single-bounce reflection for the GL compatibility hybrid materials.
// The opaque scene snapshot cannot represent other transparent surfaces or
// off-screen geometry. Confidence drops to zero there: callers keep fallback.
uniform sampler2D lab_opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
global uniform int lab_reflection_steps;

bool lab_ssr_project(vec4 clip,out vec2 uv){
 if(clip.w<=.001) return false;
 uv=clip.xy*(.5/clip.w)+.5;
 return all(greaterThan(uv,vec2(.003)))&&all(lessThan(uv,vec2(.997)));
}
float lab_ssr_depth(vec2 uv,mat4 inverse_projection){
 float depth=textureLod(lab_opaque_depth,uv,0.).r;
 // GL Compatibility NDC depth is [-1,1], Forward+ is [0,1].
 // Inverse projection reconstructs the actual linear view distance regardless
 // of reverse-Z or conventional depth, avoiding comparisons of nonlinear Z.
 #if CURRENT_RENDERER == RENDERER_COMPATIBILITY
 vec3 ndc=vec3(uv,depth)*2.-1.;
 #else
 vec3 ndc=vec3(uv*2.-1.,depth);
 #endif
 // Only z/w are needed; this is the identical inverse-project for view depth.
 vec2 zw=inverse_projection[0].zw*ndc.x+inverse_projection[1].zw*ndc.y+inverse_projection[2].zw*ndc.z+inverse_projection[3].zw;
 if(abs(zw.y)<.00001) return 1e4;
 float z=-zw.x/zw.y;
 return z>0.?z:1e4;
}
vec4 lab_ssr_trace(vec3 position,vec3 normal,vec3 view,vec2 screen_uv,mat4 projection,mat4 inverse_projection,float fresnel,float roughness){
 if(lab_reflection_steps<=0||fresnel<.038||roughness>.40) return vec4(0.);
 bool budgeted=lab_reflection_steps<=16;
 // Low-energy reflection is already represented by the analytic environment.
 // On the mobile budget, march only where SSR can appreciably change it.
 if(budgeted&&(fresnel<.055||roughness>.30)) return vec4(0.);
 vec3 direction=normalize(reflect(-view,normal));
 if(dot(direction,normal)<.04) return vec4(0.);
 vec3 origin=position+normal*.025+direction*.035;
 // Project the ray once. Homogeneous coordinates are affine along a ray,
 // so each march/refinement uses a multiply-add instead of another matrix.
 vec4 projected_origin=projection*vec4(origin,1.);
 vec4 projected_direction=projection*vec4(direction,0.);
 // Trace with finer short steps and increasing reach. Never cast through
 // the eye plane, or accept a ray already buried behind opaque geometry.
 float max_distance=mix(13.,6.,clamp(roughness*2.,0.,1.));
 int steps=clamp(lab_reflection_steps,8,48);
 if(fresnel<.10) steps=min(steps,lab_reflection_steps>24?lab_reflection_steps/2:12);
 if(budgeted&&fresnel<.15) steps=min(steps,8);
 float prev_t=0.;
 bool was_front=false;
 for(int i=1;i<=48;i++){
  if(i>steps) break;
  float progress=float(i)/float(steps);
  float t=.035+max_distance*progress*progress;
  float ray_z=origin.z+direction.z*t;
  vec2 uv=vec2(0.);
  if(ray_z>=-.02||!lab_ssr_project(projected_origin+projected_direction*t,uv)) break;
  float gap=-ray_z-lab_ssr_depth(uv,inverse_projection);
  if(gap<-.008){
   was_front=true;
   prev_t=t;
  } else if(was_front){
   // Refine the crossing, then reject discontinuities and thin false hits.
   float lo=prev_t;
   float hi=t;
   bool valid=true;
   for(int j=0;j<4;j++){
    float mid=(lo+hi)*.5;
    if(budgeted&&j>=2) break;
    vec2 middle_uv=vec2(0.);
    if(!lab_ssr_project(projected_origin+projected_direction*mid,middle_uv)){valid=false;break;}
    float middle_gap=-(origin.z+direction.z*mid)-lab_ssr_depth(middle_uv,inverse_projection);
    if(middle_gap<0.) lo=mid; else hi=mid;
   }
   float hit_z=origin.z+direction.z*hi;
   vec2 hit_uv=vec2(0.);
   if(valid&&lab_ssr_project(projected_origin+projected_direction*hi,hit_uv)){
    float hit_depth=lab_ssr_depth(hit_uv,inverse_projection);
    float tolerance=clamp(hit_depth*.018,.035,.19);
    float error=abs(-hit_z-hit_depth);
    if(error<tolerance&&hi>.05&&distance(hit_uv,screen_uv)>.0025){
     vec2 edges=min(hit_uv,1.-hit_uv);
     float confidence=smoothstep(.004,.045,min(edges.x,edges.y))*(1.-smoothstep(tolerance*.40,tolerance,error));
     confidence*=1.-smoothstep(.20,.40,roughness);
     confidence*=1.-smoothstep(max_distance*.78,max_distance,hi);
     return vec4(textureLod(LAB_REFLECTION_COLOR,hit_uv,0.).rgb,confidence);
    }
   }
   was_front=false;
  }
 }
 return vec4(0.);
}
