extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## Conservative disjoint-face field transport shared by aqueous scenes.
## A single upload and readback bracket batched dependent compute dispatches.
const CODE="""
#version 450
layout(local_size_x=128) in;
struct Cell {vec4 a; vec4 b;};
layout(set=0,binding=0,std430) buffer Field {Cell cells[];} field;
layout(set=0,binding=1,std430) readonly buffer Constants {float c[];} params;
struct Pellet {vec4 a;vec4 b;};
layout(set=0,binding=2,std430) buffer Particles {Pellet grains[];} solids;
layout(push_constant,std430) uniform Args {vec4 dims;vec4 pass;} p;
void move_liquid(inout Cell a,inout Cell b,float want){
 float n=max(0.0,min(want,min(a.a.x,1.0-b.a.x)));
 if(n<=0.0)return;
 float r=n/a.a.x;vec4 parcel=a.a*r;parcel.x=n;vec2 e=a.b.xy*r;
 a.a-=parcel;b.a+=parcel;a.b.xy-=e;b.b.xy+=e;
}
void move_sulfate(inout Cell a,inout Cell b,float want){
 float n=max(0.0,min(want,a.a.y));if(n<=0.0)return;
 float q=a.b.y*(n/a.a.y),e=params.c[4]*q;
 a.a.y-=n;b.a.y+=n;a.b.y-=q;b.b.y+=q;a.b.x-=e;b.b.x+=e;
}
void move_sodium(inout Cell a,inout Cell b,float want){
 float n=max(0.0,min(want,a.a.z));if(n<=0.0)return;
 float q=a.a.w*n/a.a.z,e=params.c[5]*n-params.c[6]*q;
 a.a.z-=n;b.a.z+=n;a.a.w-=q;b.a.w+=q;a.b.x-=e;b.b.x+=e;
}
float mobility(float t){
 t=clamp(t,0.0,100.0);int lo=int(floor(t)),hi=min(lo+1,100);
 return mix(params.c[23+lo],params.c[23+hi],fract(t));
}
// Same conservative vertical face exchange as the CPU.
void buoyant_exchange(inout Cell a,inout Cell b,float dt){
 if(a.a.x<=params.c[9]||b.a.x<=params.c[9])return;
 float contrast=params.c[20]*(b.a.z/b.a.x-a.a.z/a.a.x)+params.c[21]*(b.a.y/b.a.x-a.a.y/a.a.x)-params.c[22]*(b.b.z-a.b.z);
 if(contrast<=1e-8)return;
 float buoyancy=9.81*contrast,dx=params.c[0],nu=8.9e-7/mobility((a.b.z+b.b.z)*.5);
 float speed=min(sqrt(buoyancy*dx),buoyancy*dx*dx/(12.0*nu));
 float amount=min(.25*speed*dt/dx,.15)*min(a.a.x,b.a.x);
 float ra=amount/a.a.x,rb=amount/b.a.x;
 vec3 flux=b.a.yzw*rb-a.a.yzw*ra;vec2 e=b.b.xy*rb-a.b.xy*ra;
 a.a.yzw+=flux;b.a.yzw-=flux;a.b.xy+=e;b.b.xy-=e;
}
void diffuse(inout Cell a,inout Cell b,float dt){
 if(a.a.x<=params.c[9]||b.a.x<=params.c[9])return;
 float access=min(a.a.x,b.a.x),dx=params.c[0],cap=params.c[1],cp=params.c[7];
 float k=min((params.c[8]*mobility((a.b.z+b.b.z)*.5)+params.c[15]*p.pass.w)*dt/(dx*dx),.15);
 float dn=k*access*(a.a.y/a.a.x-b.a.y/b.a.x);
 if(dn>=0.0)move_sulfate(a,b,dn);else move_sulfate(b,a,-dn);
 float kna=min((params.c[18]*mobility((a.b.z+b.b.z)*.5)+params.c[15]*p.pass.w)*dt/(dx*dx),.15);
 dn=kna*access*(a.a.z/a.a.x-b.a.z/b.a.x);
 if(dn>=0.0)move_sodium(a,b,dn);else move_sodium(b,a,-dn);
 float conduct=min(.60*dx*dt*access/cap,.12*cp*access);
 float q=conduct*(a.b.z-b.b.z);a.b.x-=q;b.b.x+=q;
}

float vanthoff(float refv,float dh,float t){
 return refv*exp(-dh/params.c[12]*(1.0/(t+273.15)-1.0/params.c[13]));
}
vec2 speciate(float total,float sodium,float T){
 float ka=vanthoff(params.c[10],params.c[4],T),kw=vanthoff(params.c[11],params.c[6],T);
 float c=max(0.0,total),na=max(0.0,sodium),h;
 if(na<=0.0){
  float bb=ka-c,disc=sqrt(bb*bb+8.0*c*ka);
  h=max(c==0.0?0.0:bb>=0.0?4.0*c*ka/(disc+bb):(disc-bb)*.5,sqrt(kw));
  if(c>0.0)for(int j=0;j<8;j++){
    float q=h+ka,f=h-kw/h-c*(1.0+ka/q),df=1.0+kw/(h*h)+c*ka/(q*q);
    float next=max(h-f/df,sqrt(kw));if(next==h)break;h=next;
  }
 }else{
  float net=2.0*c-na,r=sqrt(net*net+4.0*kw);
  h=net>=0.0?(r+net)*.5:2.0*kw/(r-net);
  float lo=kw/(na+2.0*c+sqrt(kw)),hi=max(h,lo);
  for(int j=0;j<32;j++){
   // Algebraically equivalent charge equation with less cancellation.
   float q=h+ka,f=h-kw/h+(na-2.0*c)+c*h/q;
   if(abs(f)<2e-15)break;
   if(f>0.0)hi=h;else lo=h;
   float df=1.0+kw/(h*h)+c*ka/(q*q),next=h-f/df;
   next=(next>lo&&next<hi)?next:sqrt(lo*hi);
   if(next==h)break;h=next;
  }
 }
 return vec2(c*ka/(h+ka),kw/h);
}
float chem(Cell a){return params.c[4]*a.b.y+params.c[5]*a.a.z-params.c[6]*a.a.w;}
void equilibrium(inout Cell a){
 if(a.a.x<=params.c[9]){if(a.a.x==0.0)a.b.z=params.c[14];return;}
 float cap=params.c[7]*a.a.x;
 if(a.a.y==0.0&&a.a.z==0.0){a.a.w=0.0;a.b.y=0.0;a.b.z=params.c[14]+a.b.x/cap;return;}
 float c=a.a.y/a.a.x,na=a.a.z/a.a.x,t=params.c[14]+(a.b.x-chem(a))/cap;
 for(int i=0;i<6;i++){
  vec2 eq=speciate(c,na,t);
  float q=eq.x*a.a.x,neutral=clamp(a.a.z-eq.y*a.a.x,0.0,a.a.z);
  float next=params.c[14]+(a.b.x-params.c[4]*q-params.c[5]*a.a.z+params.c[6]*neutral)/cap;
  if(next==t)break;t=next;
 }
 vec2 eq=speciate(c,na,t);
 a.b.y=eq.x*a.a.x;a.a.w=clamp(a.a.z-eq.y*a.a.x,0.0,a.a.z);
 a.b.z=params.c[14]+(a.b.x-chem(a))/cap;
}
int index3(int x,int y,int z,int nx,int ny){return x+nx*(y+ny*z);}
int ring_index(int q,int r,int y,int nx,int ny){
 int lo=nx/2-r,hi=nx/2+r-1,side=2*r-1;
 if(q<side)return index3(lo+q,y,lo,nx,ny);q-=side;
 if(q<side)return index3(hi,y,lo+q,nx,ny);q-=side;
 if(q<side)return index3(hi-q,y,hi,nx,ny);q-=side;
 return index3(lo,y,hi-q,nx,ny);
}
int turn_index(int q,int x,int y,int z,int nx,int ny){
 if(x>=nx/2)q=3-q;
 return index3(x+((q==1||q==2)?1:0),y+(q>=2?1:0),z,nx,ny);
}
int path_index(int q,int r,int x,int y,int z,int nx,int ny,bool ring){
 return ring?ring_index(q,r,y,nx,ny):turn_index(q,x,y,z,nx,ny);
}
// Exactly equal-volume rotation along a closed, nonoverlapping path.
// One invocation owns one ring or four-cell plaquette.
void rotate_path(int r,int x,int y,int z,int nx,int ny,float fraction,bool ring){
 int len=ring?4*(2*r-1):4;
 float least=1.0;
 for(int k=0;k<len;k++){
  Cell a=field.cells[path_index(k,r,x,y,z,nx,ny,ring)];
  if(a.b.w<.5)return;least=min(least,a.a.x);
 }
 float amount=least*fraction;if(amount<=params.c[9])return;
 Cell prev=field.cells[path_index(len-1,r,x,y,z,nx,ny,ring)];
 float part=amount/prev.a.x;vec4 pa=prev.a*part;vec2 pb=prev.b.xy*part;
 for(int k=0;k<len;k++){
  int i=path_index(k,r,x,y,z,nx,ny,ring);Cell a=field.cells[i];
  part=amount/a.a.x;vec4 own=a.a*part;vec2 en=a.b.xy*part;
  float fill=a.a.x;a.a=a.a-own+pa;a.a.x=fill;a.b.xy=a.b.xy-en+pb;
  field.cells[i]=a;pa=own;pb=en;
 }
}
void ring_motion(int i,int nx,int ny,float dt,float s){
 int rings=int(7.0*params.c[3]),r=i%rings+1,y=i/rings;if(y>=ny)return;
 float att=1.0/(1.0+pow(float(y)/(5.0*params.c[3]),2.0));
 rotate_path(r,0,y,0,nx,ny,min(.08*dt/params.c[0]*s*att,.4),true);
}
void turn_motion(int i,int nx,int ny,int nz,float dt,float s,int parity){
 int cx=(nx-4)/2,cz=(nz-4)/2;
 int y=2*(i/(cx*cz))+parity;if(y+1>=ny)return;
 int x=2+2*(i%cx),z=2+2*((i/cx)%cz);
 float att=1.0/(1.0+pow(float(y)/(5.0*params.c[3]),2.0));
 rotate_path(0,x,y,z,nx,ny,min(.025*dt/params.c[0]*s*att,.15),false);
}
// Small particle buffer is intentionally one ordered GPU invocation:
 // grains may dissolve into the same cell. No cross-workgroup atomics/races.
void dissolve_grains(int nx,int ny,int nz,float dt,float stir){
 for(int i=0;i<256;i++){
  Pellet p=solids.grains[i];if(p.b.x<=0.0)continue;
  int x=int(p.a.x),y=int(floor(p.a.y+1e-5)),z=int(p.a.z);
  if(x<0||x>=nx||y<0||y>=ny||z<0||z>=nz)continue;
  Cell a=field.cells[index3(x,y,z,nx,ny)];
  float speed=params.c[3]*(a.a.x>params.c[9]?3.0:30.0);
  p.a.y=round(max(0.0,p.a.y-speed*dt)*10000.0)/10000.0;y=int(floor(p.a.y+1e-5));
  int j=index3(x,y,z,nx,ny);a=field.cells[j];
  if(a.b.w>.5&&a.a.x>params.c[9]){
   float capacity=max(0.0,params.c[17]*a.a.x-a.a.z);
   float radius=pow(3.0*p.b.x*params.c[1]*params.c[16]/(4.0*3.141592653589793),1.0/3.0);
   float mob=mobility(a.b.z),d=params.c[18]*mob;
   float viscosity=.00089*(a.b.z+273.15)/(params.c[13]*mob);
   float height=p.a.y/(5.0*params.c[3]);
   float velocity=.08*stir/(1.0+height*height);
   float re=1000.0*velocity*2.0*radius/viscosity,sc=viscosity/(1000.0*d);
   float enhancement=1.0+.3*sqrt(re)*pow(sc,1.0/3.0);
   float rate=4.0*3.141592653589793*radius*d*1000.0*max(0.0,params.c[19]-a.a.z/a.a.x)*enhancement;
   float mol=min(p.b.x,min(rate*clamp(a.a.x,0.0,1.0)*dt/params.c[1],capacity));
   a.a.z+=mol;p.b.x=max(0.0,p.b.x-mol);field.cells[j]=a;
  }
  solids.grains[i]=p;
 }
}
void main(){
 int nx=int(p.dims.x),ny=int(p.dims.y),nz=int(p.dims.z),axis=int(p.dims.w);
 int i=int(gl_GlobalInvocationID.x);if(i>=nx*ny*nz)return;
 if(int(p.pass.y)==3){Cell a=field.cells[i];if(a.b.w>.5){equilibrium(a);field.cells[i]=a;}return;}
 if(int(p.pass.y)==4){ring_motion(i,nx,ny,p.pass.z,p.pass.w);return;}
 if(int(p.pass.y)==5){turn_motion(i,nx,ny,nz,p.pass.z,p.pass.w,int(p.pass.x));return;}
 if(int(p.pass.y)==6){if(i==0)dissolve_grains(nx,ny,nz,p.pass.z,p.pass.w);return;}

 int x=i%nx,y=(i/nx)%ny,z=i/(nx*ny);
 int coord=axis==0?x:axis==1?y:z,sz=axis==0?nx:axis==1?ny:nz;
 if(coord%2!=int(p.pass.x)||coord+1>=sz)return;
 int stride=axis==0?1:axis==1?nx:nx*ny,j=i+stride;
 Cell a=field.cells[i],b=field.cells[j];if(a.b.w<.5||b.b.w<.5)return;
 int op=int(p.pass.y);float dt=p.pass.z;
 if(op==0){move_liquid(b,a,b.a.x*min(dt/params.c[2],1.0));}
 else if(op==1){float dm=min(4.0*params.c[3]*params.c[3]*dt,.15)*(a.a.x-b.a.x);
  if(dm>0.0)move_liquid(a,b,dm);else move_liquid(b,a,-dm);}
 else {if(axis==1)buoyant_exchange(a,b,dt);diffuse(a,b,dt);}
 field.cells[i]=a;field.cells[j]=b;
}
"""
var rd
var shader:RID
var pipeline:RID
var state:RID
var parameters:RID
var particle_buffer:RID
var uniforms:RID
var dims:Vector3i
var n:int
var ring_count:int
var available=false
func setup(size:Vector3i,constants:PackedFloat32Array,mobility:PackedFloat32Array)->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	dims=size;n=size.x*size.y*size.z;ring_count=int(7.*constants[3])
	if constants.size()!=23 or mobility.size()!=101 or n<=0:return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:cleanup();return false
	var error=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not error.is_empty():print("LIQUID_GPU_COMPILE ",error);cleanup();return false
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	state=rd.storage_buffer_create(n*32)
	var args=constants.duplicate();args.append_array(mobility)
	parameters=rd.storage_buffer_create(args.size()*4,args.to_byte_array())
	var blank=PackedFloat32Array();blank.resize(256*8);blank.fill(0.)
	particle_buffer=rd.storage_buffer_create(blank.size()*4,blank.to_byte_array())
	var us=COMPUTE_ACCESS.uniforms()
	for i in 3:
		var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=i;u.add_id([state,parameters,particle_buffer][i]);us.append(u)
	uniforms=rd.uniform_set_create(us,shader,0)
	available=pipeline.is_valid() and uniforms.is_valid()
	return available
func upload(field:PackedFloat32Array,height:int,particles:PackedFloat32Array=PackedFloat32Array())->bool:
	var count:int=dims.x*height*dims.z
	if not available or height<1 or height>dims.y or field.size()!=count*8:return false
	var bytes=field.to_byte_array()
	if particles.is_empty():particles.resize(256*8);particles.fill(0.)
	if particles.size()!=256*8:return false
	var pbytes=particles.to_byte_array()
	return rd.buffer_update(state,0,bytes.size(),bytes)==OK and rd.buffer_update(particle_buffer,0,pbytes.size(),pbytes)==OK
func dispatch(cl:int,height:int,axis:int,parity:int,op:int,dt:float,stir:float,count:int):
	var pc=PackedFloat32Array([dims.x,height,dims.z,axis,parity,op,dt,stir]).to_byte_array()
	rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,ceili(count/128.),1,1)
	rd.compute_list_add_barrier(cl)
func advance(dt:float,substeps:int,height:int,batches:int,chemistry:bool,stir:float=0.,flows:PackedFloat32Array=PackedFloat32Array()):
	var count:int=dims.x*height*dims.z
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	for batch in batches:
		var swirl=flows[batch*2] if flows.size()==batches*2 else stir
		var turn=flows[batch*2+1] if flows.size()==batches*2 else stir
		var mixing=maxf(swirl,turn)
		for step in substeps:
			for op in 3:
				# Same stage ordering as CPU: gravity, level, stir, diffuse.
				if op==2:
					if swirl>0.:dispatch(cl,height,0,0,4,dt,swirl,ring_count*height)
					if turn>0.:
						for parity in 2:dispatch(cl,height,0,parity,5,dt,turn,ceili(height/2.)*int((dims.x-4)/2)*int((dims.z-4)/2))
				var axes:Array=[1] if op==0 else ([0,2] if op==1 else [0,1,2])
				for axis in axes:
					for parity in 2:dispatch(cl,height,axis,parity,op,dt,mixing,count)
			# The stirred CPU reference couples chemistry at each substep.
			if chemistry and mixing>0.:
				dispatch(cl,height,0,0,6,dt,mixing,1)
				dispatch(cl,height,0,0,3,dt,mixing,count)
		if chemistry and mixing<=0.:
			dispatch(cl,height,0,0,6,dt*substeps,mixing,1)
			dispatch(cl,height,0,0,3,dt,mixing,count)
	rd.compute_list_end();rd.submit();rd.sync()
func readback_pellets()->PackedFloat32Array:
	return rd.buffer_get_data(particle_buffer).to_float32_array()
func readback(height:int)->PackedFloat32Array:
	return rd.buffer_get_data(state,0,dims.x*height*dims.z*32).to_float32_array()
func solve(field:PackedFloat32Array,dt:float,substeps:int,height:int)->PackedFloat32Array:
	if not upload(field,height):return PackedFloat32Array()
	advance(dt,substeps,height,1,false)
	return readback(height)
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,state,parameters,particle_buffer]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
