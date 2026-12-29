// Presentation-only near-camera dissolve. Screen-space dither is stable
// across frames and does not change the chemistry or collision geometry.
float lab_camera_coverage(vec3 view_position) {
 return smoothstep(.16, .80, length(view_position));
}
void lab_camera_clip(vec3 view_position, vec2 pixel) {
 float c=lab_camera_coverage(view_position);
 if(c<1.) {
  float noise=fract(52.9829189*fract(dot(floor(pixel),vec2(.06711056,.00583715))));
  if(noise>=c) discard;
 }
}
