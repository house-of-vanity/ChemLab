// Shared local aerosol field, consumed by the native transparent volume
// proxy and the custom RTX raygen. Coordinates use x/z as transverse axes
// and y=0..1 along the actual outlet direction. No time-random noise.
float lab_aerosol_field(vec3 p,float clock,float field_start_radius,float field_end_radius,float kind){
 float h=p.y;
 if(h<=0.||h>=1.)return 0.;
 // An invisible near-nozzle zone represents hot vapor prior to cooling.
 float start=kind<.5?.07:.015;
 float fade=smoothstep(start,start+.12,h)*(1.-smoothstep(.64,.995,h));
 float spread=mix(field_start_radius,field_end_radius,pow(h,.82));
 vec2 axis=vec2(sin(h*5.1-clock*.91),cos(h*4.2-clock*.72))*(h*h*field_end_radius*.16);
 vec2 q=p.xz-axis;
 float r=length(q)/max(.004,spread);
 // Broad coherent folds deform the envelope, not its average color.
 float wind=sin(4.3*h-clock*1.18+sin(q.x*11.4+q.y*7.1))*0.12;
 wind+=sin(q.x*19.0-q.y*13.7+h*10.0-clock*1.64)*.065;
 return fade*(1.-smoothstep(.24,.98,r+wind))*mix(.72,1.,smoothstep(-1.,1.,sin(h*8.3+q.x*14.-clock*.92)));
}
