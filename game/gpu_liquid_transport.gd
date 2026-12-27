extends RefCounted
## Conservative disjoint-face field transport shared by aqueous scenes.
## A single upload and readback bracket batched dependent compute dispatches.
const CODE="""
#version 450
layout(local_size_x=128) in;
struct Cell {vec4 a; vec4 b;};
layout(set=0,binding=0,std430) buffer Field {Cell cells[];} field;
layout(set=0,binding=1,std430) readonly buffer Constants {float c[];} params;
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
 return mix(params.c[15+lo],params.c[15+hi],fract(t));
}
void diffuse(inout Cell a,inout Cell b,float dt){
 if(a.a.x<=params.c[9]||b.a.x<=params.c[9])return;
 float access=min(a.a.x,b.a.x),dx=params.c[0],cap=params.c[1],cp=params.c[7];
 float k=min(params.c[8]*mobility((a.b.z+b.b.z)*.5)*dt/(dx*dx),.15);
 float dn=k*access*(a.a.y/a.a.x-b.a.y/b.a.x);
 if(dn>=0.0)move_sulfate(a,b,dn);else move_sulfate(b,a,-dn);
 dn=k*access*(a.a.z/a.a.x-b.a.z/b.a.x);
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
void main(){
 int nx=int(p.dims.x),ny=int(p.dims.y),nz=int(p.dims.z),axis=int(p.dims.w);
 int i=int(gl_GlobalInvocationID.x);if(i>=nx*ny*nz)return;
 if(int(p.pass.y)==3){Cell a=field.cells[i];if(a.b.w>.5){equilibrium(a);field.cells[i]=a;}return;}
 int x=i%nx,y=(i/nx)%ny,z=i/(nx*ny);
 int coord=axis==0?x:axis==1?y:z,sz=axis==0?nx:axis==1?ny:nz;
 if(coord%2!=int(p.pass.x)||coord+1>=sz)return;
 int stride=axis==0?1:axis==1?nx:nx*ny,j=i+stride;
 Cell a=field.cells[i],b=field.cells[j];if(a.b.w<.5||b.b.w<.5)return;
 int op=int(p.pass.y);float dt=p.pass.z;
 if(op==0){move_liquid(b,a,b.a.x*min(dt/params.c[2],1.0));}
 else if(op==1){float dm=min(4.0*params.c[3]*params.c[3]*dt,.15)*(a.a.x-b.a.x);
  if(dm>0.0)move_liquid(a,b,dm);else move_liquid(b,a,-dm);}
 else diffuse(a,b,dt);
 field.cells[i]=a;field.cells[j]=b;
}
"""
var rd:RenderingDevice
var shader:RID
var pipeline:RID
var state:RID
var parameters:RID
var uniforms:RID
var dims:Vector3i
var n:int
var available=false
func setup(size:Vector3i,constants:PackedFloat32Array,mobility:PackedFloat32Array)->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	dims=size;n=size.x*size.y*size.z
	if constants.size()!=15 or mobility.size()!=101 or n<=0:return false
	rd=RenderingServer.create_local_rendering_device()
	if rd==null:return false
	var source=RDShaderSource.new();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:cleanup();return false
	var error=sp.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not error.is_empty():print("LIQUID_GPU_COMPILE ",error);cleanup();return false
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	state=rd.storage_buffer_create(n*32)
	var args=constants.duplicate();args.append_array(mobility)
	parameters=rd.storage_buffer_create(args.size()*4,args.to_byte_array())
	var us:Array[RDUniform]=[]
	for i in 2:
		var u=RDUniform.new();u.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER;u.binding=i;u.add_id([state,parameters][i]);us.append(u)
	uniforms=rd.uniform_set_create(us,shader,0)
	available=pipeline.is_valid() and uniforms.is_valid()
	return available
func upload(field:PackedFloat32Array,height:int)->bool:
	var count:int=dims.x*height*dims.z
	if not available or height<1 or height>dims.y or field.size()!=count*8:return false
	var bytes=field.to_byte_array()
	return rd.buffer_update(state,0,bytes.size(),bytes)==OK
func advance(dt:float,substeps:int,height:int,batches:int,chemistry:bool):
	var count:int=dims.x*height*dims.z
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	for batch in batches:
		for step in substeps:
			for op in 3:
				var axes:Array=[1] if op==0 else ([0,2] if op==1 else [0,1,2])
				for axis in axes:
					for parity in 2:
						var pc=PackedFloat32Array([dims.x,height,dims.z,axis,parity,op,dt,0.]).to_byte_array()
						rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,ceili(count/128.),1,1)
						rd.compute_list_add_barrier(cl)
		if chemistry:
			var pc=PackedFloat32Array([dims.x,height,dims.z,0,0,3,dt,0.]).to_byte_array()
			rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,ceili(count/128.),1,1)
			rd.compute_list_add_barrier(cl)
	rd.compute_list_end();rd.submit();rd.sync()
func readback(height:int)->PackedFloat32Array:
	return rd.buffer_get_data(state,0,dims.x*height*dims.z*32).to_float32_array()
func solve(field:PackedFloat32Array,dt:float,substeps:int,height:int)->PackedFloat32Array:
	if not upload(field,height):return PackedFloat32Array()
	advance(dt,substeps,height,1,false)
	return readback(height)
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,state,parameters]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
