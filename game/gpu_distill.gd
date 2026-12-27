extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## Complete resident finite-volume backend for the water/vapor apparatus.
## No CPU time integration; a checkpoint is read only for display/control.
const NX=24
const NY=20
const NZ=24
const N=NX*NY*NZ
const TUBE=24
const TOTAL=2*N+TUBE
const GROUPS=2*N/128
const CODE="""
#version 450
layout(local_size_x=128) in;
struct State {vec4 a;vec4 b;};
layout(set=0,binding=0,std430) buffer Field {State cells[];} field;
layout(set=0,binding=1,std430) buffer Meter {vec4 m;} meta;
layout(set=0,binding=2,std430) buffer Reduction {vec2 partial[];} reduce;
layout(push_constant,std430) uniform Args {vec4 first;vec3 second;uint faces;} p;
const int NX=24,NY=20,NZ=24,N=11520,TUBE=24,TOTAL=2*N+TUBE,GROUPS=180;
const float DX=.005,VOL=DX*DX*DX,CAP_WATER=1000.0*VOL;
const float CP_WATER=4180.0,CP_VAPOR=2010.0,LATENT=2500000.0,BOIL=100.0;
const float LATENT_BOIL=LATENT+(CP_VAPOR-CP_WATER)*BOIL;
const float AIR_CAP=1.2*1005.0*VOL,TUBE_AREA=3.141592653589793*2.5*2.5,TUBE_VOL=VOL*TUBE_AREA;
const float AMBIENT=20.0,DV=2.5e-5,FALL=.03193;
shared vec2 sums[128];
int idx(int x,int y,int z,int base){return base+x+NX*(y+NY*z);}
float capacity(vec4 c,float vol){return AIR_CAP*vol/VOL+c.x*CP_WATER+c.y*CP_VAPOR;}
float temperature(vec4 c,float vol){return (c.z-c.y*LATENT)/capacity(c,vol);}
float conductivity(vec4 c){return .026+(.60-.026)*clamp(c.x/CAP_WATER,0.0,1.0);}
float gas_fraction(vec4 c,float vol){return clamp(1.0-c.x/(1000.0*vol),.05,1.0);}
float sat_mass(vec4 c,float vol){
 float t=clamp(temperature(c,vol),0.0,100.0);
 float pressure=610.94*exp(17.625*t/(t+243.04));
 return pressure*vol*gas_fraction(c,vol)/(461.5*(t+273.15));
}
float common_transfer(float a,float b,float want){
 float d=max(0.0,min(want,a));
 // The reference ignores transfers far below the f32 grid's resolved
 // inventory. Avoid subnormal ULPs/denormal flush on GPU.
 if(d<=1e-25 || isnan(d) || isinf(d))return 0.0;
 float largest=max(a,b+d);uint exponent=(floatBitsToUint(largest)>>23u)&255u;
 float ulp=exp2(float(int(exponent)-150));
 if(ulp<=0.0 || isnan(ulp)||isinf(ulp))return 0.0;
 return min(a,floor(d/ulp)*ulp);
}
float transfer(inout vec4 a,inout vec4 b,float want,float va,float vb,bool vapor){
 float dm=vapor?common_transfer(a.y,b.y,want):common_transfer(a.x,b.x,min(want,max(0.0,1000.0*vb-b.x)));
 if(dm<=0.0)return 0.0;
 float q=dm*(vapor?LATENT+CP_VAPOR*temperature(a,va):CP_WATER*temperature(a,va));
 if(vapor){a.y-=dm;b.y+=dm;}else{a.x-=dm;b.x+=dm;}
 a.z-=q;b.z+=q;return dm;
}
void phase(inout vec4 c,float dt,float vol){
 float t=temperature(c,vol),water_cap=1000.0*vol;
 if(t>BOIL&&c.x>0.0){
  float excess=max(0.0,c.z-c.y*LATENT-capacity(c,vol)*BOIL);
  float dm=common_transfer(c.x,c.y,excess/LATENT_BOIL);c.x-=dm;c.y+=dm;
 }else if(t<BOIL&&c.y>0.0){
  float excess=max(0.0,c.y-sat_mass(c,vol));
  float room=max(0.0,(BOIL-t)*capacity(c,vol)/LATENT_BOIL);
  float dm=common_transfer(c.y,c.x,min(min(excess*min(8.0*dt,1.0),room),max(0.0,water_cap-c.x)));c.y-=dm;c.x+=dm;
 }
 if(c.x>0.0&&c.x<water_cap*.95&&temperature(c,vol)>5.0){
  float need=max(0.0,sat_mass(c,vol)-c.y);
  float dm=common_transfer(c.x,c.y,min(need*.08*dt,max(0.0,temperature(c,vol)*capacity(c,vol)/LATENT)));
  c.x-=dm;c.y+=dm;
 }
}
void vapor_diffuse(inout vec4 a,inout vec4 b,float dt){
 float fa=gas_fraction(a,VOL),fb=gas_fraction(b,VOL);
 float dm=(DV*dt/(DX*DX))*min(fa,fb)*(a.y/fa-b.y/fb);
 if(dm>0.0)transfer(a,b,dm,VOL,VOL,true);else transfer(b,a,-dm,VOL,VOL,true);
}
void horizontal(int i,float dt,int axis,int parity){
 int base=i/N*N,cell=i%N,x=cell%NX,y=(cell/NX)%NY,z=cell/(NX*NY);
 if(axis==0?(x%2!=parity||x+1>=NX):(z%2!=parity||z+1>=NZ))return;
 int j=axis==0?i+1:i+NX*NY;
 vec4 a=field.cells[i].a,b=field.cells[j].a;
 if(a.w<.5||b.w<.5)return;
 float dm=(a.x-b.x)*min(4.0*dt,.15);
 if(dm>0.0)transfer(a,b,dm,VOL,VOL,false);else transfer(b,a,-dm,VOL,VOL,false);
 vapor_diffuse(a,b,dt);
 field.cells[i].a=a;field.cells[j].a=b;
}
// Exactly the CPU's ordered bottom-to-top gravity/diffusion and reverse
// buoyancy sweeps, independent columns assigned to separate invocations.
void column(int i,float dt,int operation){
 int base=i/(NX*NZ)*N,x=i%NX,z=(i/NX)%NZ;
 for(int k=0;k<NY-1;k++){
  int y=operation==2?NY-2-k:k;
  int ia=idx(x,y,z,base),ib=ia+NX;
  vec4 a=field.cells[ia].a,b=field.cells[ib].a;
  if(a.w<.5||b.w<.5)continue;
  if(operation==0)transfer(b,a,b.x*min(dt/FALL,1.0),VOL,VOL,false);
  else if(operation==1)vapor_diffuse(a,b,dt);
  else{
   float factor=min(max(0.0,temperature(a,VOL)-temperature(b,VOL))/80.0,1.0);
   float speed=.035+.12*factor;
   float fraction=min(speed*dt/DX,.85)*gas_fraction(b,VOL);
   transfer(a,b,a.y*fraction,VOL,VOL,true);
  }
  field.cells[ia].a=a;field.cells[ib].a=b;
 }
}
float connector(int ia,int ib,float va,float vb,float area,float dt,float drift,bool drain){
 vec4 a=field.cells[ia].a,b=field.cells[ib].a;
 float fa=gas_fraction(a,va),fb=gas_fraction(b,vb);
 float ma=a.y/(va/VOL)/fa,mb=b.y/(vb/VOL)/fb;
 float diff=(DV*dt/(DX*DX))*area*min(fa,fb)*(ma-mb);
 float adv=drift*dt/DX*area*min(fa,fb)*(drift>=0.0?ma:mb);
 float dm=diff+adv;
 float net=dm>0.0?transfer(a,b,dm,va,vb,true):-transfer(b,a,-dm,vb,va,true);
 if(drain)transfer(a,b,a.x*min(5.0*dt,.25)*area/(va/VOL),va,vb,false);
 field.cells[ia].a=a;field.cells[ib].a=b;return net;
}
bool face_open(int f){return (p.faces&(1u<<uint(f)))!=0u;}
void tube_exchange(float dt){
 float net=0.0;
 for(int k=0;k<TUBE;k++){vec4 c=field.cells[2*N+k].a;phase(c,dt,TUBE_VOL);field.cells[2*N+k].a=c;}
 vec2 a=vec2(0),b=vec2(0);
 for(int j=0;j<GROUPS/2;j++){a+=reduce.partial[j];b+=reduce.partial[j+GROUPS/2];}
 float ts=a.x>0.0?a.y/a.x:20.0,tr=b.x>0.0?b.y/b.x:20.0;
 float drift=p.faces==((1u<<25)-1u)?.08*clamp((ts-tr)/80.0,-1.0,1.0):0.0;
 for(int parity=0;parity<2;parity++)for(int f=1;f<TUBE;f++)
  if(f%2==parity&&face_open(f))connector(2*N+f-1,2*N+f,TUBE_VOL,TUBE_VOL,TUBE_AREA,dt,drift,true);
 if(face_open(0)){
  for(int z=0;z<NZ;z++)for(int x=0;x<NX;x++){
   int i=idx(x,NY-1,z,0);if(field.cells[i].a.w>.5)connector(i,2*N,VOL,TUBE_VOL,1.0,dt,drift,false);
  }
 }
 if(face_open(TUBE)){
  for(int z=0;z<NZ;z++)for(int x=0;x<NX;x++){
   int i=idx(x,NY-1,z,N);if(field.cells[i].a.w>.5)net+=connector(2*N+TUBE-1,i,TUBE_VOL,VOL,1.0,dt,drift,true);
  }
 }
 meta.m.y+=net;
}
void heat_face(inout float q,vec4 a,int j,float dt){
 vec4 b=field.cells[j].a;if(b.w<.5)return;
 float ka=conductivity(a),kb=conductivity(b);
 float g=min(dt*DX*2.0*ka*kb/(ka+kb),.12*min(capacity(a,VOL),capacity(b,VOL)));
 q+=g*(temperature(b,VOL)-temperature(a,VOL));
}
void main(){
 int i=int(gl_GlobalInvocationID.x),op=int(p.first.x);
 float dt=p.first.y,heater=p.first.z,cool=p.first.w;
 if(op==0){
  if(i==0){float wet=0.0;for(int z=0;z<NZ;z++)for(int x=0;x<NX;x++)for(int y=0;y<2;y++)
   if(field.cells[idx(x,y,z,0)].a.x>CAP_WATER*.01)wet+=1.0;
   meta.m.x=wet;meta.m.y=0.0;}
  return;
 }
 if(op==1){
  if(i>=TOTAL)return;State c=field.cells[i];if(c.a.w<.5)return;
  float vol=i>=2*N?TUBE_VOL:VOL;
  if(i<N && (i/NX)%NY<2 && c.a.x>CAP_WATER*.01 && meta.m.x>0.0){
   float q=dt*clamp(heater,0.0,2500.0)/meta.m.x;
   float input_j=min(q,max(0.0,capacity(c.a,vol)*150.0+c.a.y*LATENT-c.a.z));
   c.a.z+=input_j;c.b.x+=input_j;
  }
  if(c.b.w>.5){
   float coeff=min(dt*(.0005+2.5*clamp(i<N?0.0:cool,0.0,1.0)),.8);
   float q=(AMBIENT-temperature(c.a,vol))*capacity(c.a,vol)*coeff;
   c.a.z+=q;c.b.x+=q;
  }
  field.cells[i]=c;return;
 }
 if(op==2){
  if(i>=2*N)return;vec4 a=field.cells[i].a;if(a.w<.5)return;
  int c=i%N,x=c%NX,y=(c/NX)%NY,z=c/(NX*NY);float q=0.0;
  if(x>0)heat_face(q,a,i-1,dt);if(x+1<NX)heat_face(q,a,i+1,dt);
  if(y>0)heat_face(q,a,i-NX,dt);if(y+1<NY)heat_face(q,a,i+NX,dt);
  if(z>0)heat_face(q,a,i-NX*NY,dt);if(z+1<NZ)heat_face(q,a,i+NX*NY,dt);
  field.cells[i].b.y=a.z+q;return;
 }
 if(op==3){if(i<2*N&&field.cells[i].a.w>.5)field.cells[i].a.z=field.cells[i].b.y;return;}
 if(op==4){if(i<2*N&&field.cells[i].a.w>.5){vec4 c=field.cells[i].a;phase(c,dt,VOL);field.cells[i].a=c;}return;}
 if(op==5){if(i<2*NX*NZ)column(i,dt,int(p.second.x));return;}
 if(op==6){if(i<2*N)horizontal(i,dt,int(p.second.x),int(p.second.y));return;}
 if(op==7){
  uint l=gl_LocalInvocationID.x;
  vec4 a=i<2*N?field.cells[i].a:vec4(0);
  sums[l]=a.w>.5?vec2(a.x,a.x*temperature(a,VOL)):vec2(0);
  barrier();
  for(uint s=64u;s>0u;s>>=1u){if(l<s)sums[l]+=sums[l+s];barrier();}
  if(l==0u)reduce.partial[gl_WorkGroupID.x]=sums[0];return;
 }
 if(op==8){if(i==0)tube_exchange(dt);return;}
 if(op==9){if(i==0)meta.m.z=meta.m.y*1000.0/dt;return;}
}
"""
var rd
var shader:RID
var pipeline:RID
var state:RID
var meter:RID
var reductions:RID
var uniforms:RID
var available=false
var reason="CPU"
func setup()->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":reason="Compatibility renderer";return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:reason="No compute device";return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:reason="Shader unavailable";cleanup();return false
	var error=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not error.is_empty():print("DISTILL_GPU_COMPILE ",error);reason="Shader compile failed";cleanup();return false
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():reason="Shader unavailable";cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	state=rd.storage_buffer_create(TOTAL*32)
	meter=rd.storage_buffer_create(16)
	reductions=rd.storage_buffer_create(GROUPS*8)
	var us=COMPUTE_ACCESS.uniforms()
	for i in 3:
		var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=i;u.add_id([state,meter,reductions][i]);us.append(u)
	uniforms=rd.uniform_set_create(us,shader,0)
	available=pipeline.is_valid() and uniforms.is_valid()
	reason="GPU resident" if available else "Compute unavailable"
	return available
func upload(values:PackedFloat32Array)->bool:
	if not available or values.size()!=TOTAL*8:return false
	var bytes=values.to_byte_array()
	if rd.buffer_update(state,0,bytes.size(),bytes)!=OK:return false
	var zero=PackedFloat32Array([0.,0.,0.,0.]).to_byte_array()
	return rd.buffer_update(meter,0,zero.size(),zero)==OK
func dispatch(cl:int,op:int,dt:float,heater:float,cool:float,axis:int,parity:int,faces:int,count:int):
	var pc=PackedFloat32Array([op,dt,heater,cool,axis,parity,0.]).to_byte_array()
	pc.append_array(PackedInt32Array([faces]).to_byte_array())
	rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,ceili(count/128.),1,1)
	rd.compute_list_add_barrier(cl)
func advance(dt:float,batches:int,heater:float,cool:float,faces:int)->bool:
	if not available or batches<=0 or dt<=0.:return false
	var substeps=maxi(1,ceili(dt/.025-1e-6));var sub:float=dt/substeps
	var cl=rd.compute_list_begin();rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	for batch in batches:
		dispatch(cl,0,dt,heater,cool,0,0,faces,1)
		dispatch(cl,1,dt,heater,cool,0,0,faces,TOTAL)
		dispatch(cl,2,dt,heater,cool,0,0,faces,2*N)
		dispatch(cl,3,dt,heater,cool,0,0,faces,2*N)
		for step in substeps:
			dispatch(cl,4,sub,heater,cool,0,0,faces,2*N)
			dispatch(cl,5,sub,heater,cool,0,0,faces,2*NX*NZ)
			for axis in 2:
				for parity in 2:dispatch(cl,6,sub,heater,cool,axis,parity,faces,2*N)
			dispatch(cl,5,sub,heater,cool,1,0,faces,2*NX*NZ)
			dispatch(cl,5,sub,heater,cool,2,0,faces,2*NX*NZ)
			dispatch(cl,7,sub,heater,cool,0,0,faces,2*N)
			dispatch(cl,8,sub,heater,cool,0,0,faces,1)
		dispatch(cl,9,dt,heater,cool,0,0,faces,1)
	rd.compute_list_end();rd.submit();rd.sync()
	return true
func readback()->PackedFloat32Array:
	return rd.buffer_get_data(state).to_float32_array()
func flow()->float:
	var f=rd.buffer_get_data(meter).to_float32_array();return f[2] if f.size()==4 else 0.
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,state,meter,reductions]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
