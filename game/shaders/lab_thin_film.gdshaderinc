// Unpolarized three-band Airy film. Signed interface amplitudes preserve
// the phase inversion and the zero-thickness bare-substrate limit.
vec3 lab_film_reflectance(float nv,float n1,float n2,float thickness){
 float ct=sqrt(max(.0000001,1.-(1.-nv*nv)/(n1*n1)));
 float c2=sqrt(max(.0000001,1.-(1.-nv*nv)/(n2*n2)));
 float rs01=(nv-n1*ct)/max(.0001,nv+n1*ct);
 float rs12=(n1*ct-n2*c2)/max(.0001,n1*ct+n2*c2);
 float rp01=(n1*nv-ct)/max(.0001,n1*nv+ct);
 float rp12=(n2*ct-n1*c2)/max(.0001,n2*ct+n1*c2);
 vec3 c=cos(12.5663706*n1*max(0.,thickness)*ct/vec3(650.,550.,450.));
 vec3 rs=(rs01*rs01+rs12*rs12+2.*rs01*rs12*c)/max(vec3(.0001),1.+(rs01*rs12)*(rs01*rs12)+2.*rs01*rs12*c);
 vec3 rp=(rp01*rp01+rp12*rp12+2.*rp01*rp12*c)/max(vec3(.0001),1.+(rp01*rp12)*(rp01*rp12)+2.*rp01*rp12*c);
 return clamp((rs+rp)*.5,0.,1.);
}
// Angular waves integrate to zero over the disk; the wall band has unit
// area-mean weight for the linear ramp. The bounded collected fraction is
// subtracted from the interior instead of adding optical inventory.
float lab_film_thickness(vec2 p,float mean,float coverage,float clock,float swirl,vec2 wall){
 float angle=atan(p.y,p.x)-swirl;
 float len=length(p);
 float edge=sqrt(clamp(coverage,.001,1.))*(1.+.10*sin(angle*5.+coverage*1.9)+.045*cos(angle*8.-coverage));
 if(coverage>.94)edge=mix(edge,1.08,smoothstep(.94,1.,coverage));
 if(len>edge)return -1.;
 float r=clamp(len/max(.001,edge),0.,1.);
 float pattern=1.+smoothstep(.0,.28,r)*(.49*sin(3.*angle+12.*r)+.26*cos(5.*angle-8.*r)+.14*sin(9.*angle+20.*r));
 float taper=mix(mix(.32,1.,smoothstep(0.,.16,edge-len)),1.,smoothstep(.93,1.,coverage));
 float width=max(.001,wall.x),fraction=clamp(wall.y,0.,.18);
 float band=clamp((len-1.+width)/width,0.,1.);
 float band_mean=width-width*width/3.;
 float distributed=(1.-fraction)*pattern*taper+fraction*band/max(.001,band_mean);
 return max(0.,mean/max(.08,coverage)*distributed);
}
// Bounded optical slope at a wetted rim. No extra wall liquid volume or
// fabricated 3-phase capillary rise. Actual contact-line mask gates it.
vec2 lab_film_wall_slope(vec2 p,vec2 wall){
 float len=length(p);
 float ramp=smoothstep(1.-max(.001,wall.x),1.,len);
 return p/max(.001,len)*ramp*clamp(wall.y/.18,0.,1.)*.22;
}
