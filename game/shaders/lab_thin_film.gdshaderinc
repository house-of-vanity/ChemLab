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
// Evolving non-round front with smooth, bounded optical thickness gradient.
// No texture reads, particles or iterative cell search.
float lab_film_thickness(vec2 p,float mean,float coverage,float clock,float swirl){
 float angle=atan(p.y,p.x)-swirl;
 float len=length(p);
 float edge=sqrt(clamp(coverage,.001,1.))*(1.+.10*sin(angle*5.+clock*.30)+.045*cos(angle*8.-clock*.22));
 if(coverage>.94)edge=mix(edge,1.1,smoothstep(.94,1.,coverage));
 if(len>edge)return -1.;
 vec2 q=vec2(cos(angle),sin(angle))*len;
 float pattern=.95+.40*sin(q.x*9.+q.y*7.+.65*sin(q.y*13.-clock*.22))+.17*cos(q.y*15.-q.x*6.+clock*.31)+.13*sin(q.x*27.+q.y*19.-clock*.12);
 float taper=mix(.32,1.,smoothstep(0.,.16,edge-len));
 return max(0.,mean/max(.08,coverage)*pattern*taper);
}
