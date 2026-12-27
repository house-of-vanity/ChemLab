#[compute]
#version 450
layout(local_size_x=64,local_size_y=1,local_size_z=1) in;
layout(set=0,binding=0,std430) readonly buffer InFields { vec4 cells[]; } source;
layout(set=0,binding=1,std430) writeonly buffer OutEnergy { float energies[]; } target;
layout(push_constant,std430) uniform Args{float dt;float p0;float p1;float p2;} args;
const int NX=24, NY=20, NZ=24, N=11520;
const float DX=0.005, AIR_CAP=1.2*1005.0*DX*DX*DX, CAP_WATER=1000.0*DX*DX*DX;
float cap(vec4 a){return AIR_CAP+a.x*4180.0+a.y*2010.0;}
float temp(vec4 a){return (a.z-a.y*2500000.0)/cap(a);}
float cond(vec4 a){return 0.026+(0.6-0.026)*clamp(a.x/CAP_WATER,0.0,1.0);}
int id(int x,int y,int z){return x+NX*(y+NY*z);}
float flux(vec4 a,vec4 b){if(a.w<0.5||b.w<0.5)return 0.0;float ka=cond(a),kb=cond(b);float g=min(clamp(args.dt,0.0,1.0)*DX*2.0*ka*kb/(ka+kb),0.12*min(cap(a),cap(b)));return g*(temp(b)-temp(a));}
void main(){int i=int(gl_GlobalInvocationID.x);if(i>=N)return;int x=i%NX,y=(i/NX)%NY,z=i/(NX*NY);vec4 a=source.cells[i];float q=0.0;
 if(x>0) q+=flux(a,source.cells[id(x-1,y,z)]);if(x+1<NX)q+=flux(a,source.cells[id(x+1,y,z)]);
 if(y>0) q+=flux(a,source.cells[id(x,y-1,z)]);if(y+1<NY)q+=flux(a,source.cells[id(x,y+1,z)]);
 if(z>0) q+=flux(a,source.cells[id(x,y,z-1)]);if(z+1<NZ)q+=flux(a,source.cells[id(x,y,z+1)]);target.energies[i]=a.z+q;
}
