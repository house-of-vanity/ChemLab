extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## A shared resident backend for the two existing virtual homogeneous
## reaction ledgers. Inputs are exact CPU-model parameters, not lab kinetics.
const CODE = """
#version 450
layout(local_size_x=1) in;
layout(set=0,binding=0,std430) buffer State { float x[]; } s;
layout(push_constant,std430) uniform Args { vec4 a; vec4 b; } p;
float loss(float v) {
    // Numerically stable equivalent of -expm1(-v) for small positive v.
    if(v<0.001) return v*(1.0-v*(0.5-v*(1.0/6.0-v/24.0)));
    return 1.0-exp(-v);
}
void ester(float dt){
 float a=s.x[0], b=s.x[1], c=s.x[2], d=s.x[3], k=s.x[6];
 float total=a+b+c+d;
 if(total<=0.0) return;
 float lo=-min(c,d), hi=min(a,b);
 for(int j=0;j<64;j++){
  float r=(lo+hi)*0.5;
  float drift=(a-r)*(b-r)-(c+r)*(d+r)/k;
  if(drift>0.0) lo=r; else hi=r;
 }
 float r=(lo+hi)*0.5;
 float q=(1.0-1.0/k)/total, lam=((a+b-2.0*r)+(c+d+2.0*r)/k)/total;
 float x=0.0;
 if(lam>1e-14){
  float l=loss(lam*dt), h=q*r/lam;
  x=r*l*(1.0+h)/(1.0+h*l);
 }
 x=clamp(x,-min(c,d),min(a,b));
 s.x[0]=max(0.0,a-x);s.x[1]=max(0.0,b-x);
 s.x[2]=max(0.0,c+x);s.x[3]=max(0.0,d+x);
 s.x[4]+=dt;s.x[5]+=x;
}
void aldol(float dt,float activity){
 if(activity>0.0){
  int steps=int(clamp(ceil(dt/0.05),1.0,1024.0));
  float h=dt/float(steps);
  for(int j=0;j<steps;j++){
   float b=s.x[0],a=s.x[1],m=s.x[2];
   if(b<=0.0) break;
   float x=a*loss(p.b.x*activity*b*h),y=m*loss(p.b.y*activity*b*h);
   float total=x+y;
   if(total>b){float f=b/total;x*=f;y*=f;}
   s.x[0]=max(0.0,b-x-y);s.x[1]=max(0.0,a-x);s.x[2]=max(0.0,m+x-y);
   s.x[3]+=y;s.x[4]+=x+y;s.x[6]+=x;s.x[7]+=y;
  }
 }
 s.x[5]=min(1e8,s.x[5]+dt);
}
void main(){
 float dt=p.a.x;
 if(!(dt>0.0)||isinf(dt))return;
 if(p.a.y<0.5)ester(dt);else aldol(dt,p.a.z);
}
"""
var rd
var shader:RID
var pipeline:RID
var state:RID
var uniform_set:RID
var available := false
var enabled := false
var failed := false
var model := 0
var k1 := 0.
var k2 := 0.
var pending: Array[Vector3] = []
var uploads := 0
var readbacks := 0
var last_ms := 0.

func setup(kind:int,world)->bool:
	model=kind
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:cleanup();return false
	var error=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not error.is_empty():print("REACTION_GPU_COMPILE ",error);cleanup();return false
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	state=rd.storage_buffer_create(32)
	var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=0;u.add_id(state)
	var uniforms=COMPUTE_ACCESS.uniforms([u])
	uniform_set=rd.uniform_set_create(uniforms,shader,0)
	available=pipeline.is_valid() and uniform_set.is_valid()
	if model==1:
		var constants:PackedFloat32Array=world.gpu_constants()
		k1=constants[0];k2=constants[1]
	return available

func upload(world)->bool:
	var field:PackedFloat32Array=world.gpu_state()
	if field.size()!=8:return false
	var bytes=field.to_byte_array()
	if rd.buffer_update(state,0,bytes.size(),bytes)!=OK:return false
	uploads+=1
	return true

func switch_backend(want:bool,world):
	if want==enabled:return
	if not want:
		checkpoint(world)
		enabled=false
		return
	if available and not failed and upload(world):
		enabled=true
	else:enabled=false

func step_cpu(world,job:Vector3):
	if model==0:world.advance(job.x)
	else:world.advance(job.x,int(job.y),job.z>0.5)

func advance(world,dt:float,kind:int=0,compatible:bool=true):
	if not is_finite(dt) or dt<=0.:return
	var job=Vector3(dt,float(kind),1. if compatible else 0.)
	if enabled:
		pending.append(job)
		if pending.size()>=256:checkpoint(world)
	else:
		var start=Time.get_ticks_usec()
		if model==0:world.advance(dt)
		else:world.advance(dt,kind,compatible)
		last_ms=float(Time.get_ticks_usec()-start)/1000.

func checkpoint(world)->bool:
	if pending.is_empty():return not failed
	var start=Time.get_ticks_usec()
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniform_set,0)
	for job in pending:
		var activity=1. if (job.y==1. or job.y==2.) and job.z>0.5 else 0.
		var pc=PackedFloat32Array([job.x,model,activity,0.,k1,k2,0.,0.]).to_byte_array()
		rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,1,1,1)
		rd.compute_list_add_barrier(cl)
	rd.compute_list_end();rd.submit();rd.sync()
	var field=rd.buffer_get_data(state).to_float32_array()
	readbacks+=1
	last_ms=float(Time.get_ticks_usec()-start)/1000./pending.size()
	var accepted:bool=world.apply_gpu_state(field)
	if not accepted:
		# Reference replay from the last valid CPU state, not the rejected GPU.
		for job in pending:step_cpu(world,job)
		failed=true;enabled=false
		print("REACTION_GPU_CHECKPOINT_FALLBACK model=",model)
	pending.clear()
	return accepted

func after_input(world):
	if enabled and not upload(world):
		failed=true;enabled=false

func actual()->String:
	if enabled:return "GPU resident"
	if failed:return "CPU (GPU checkpoint fallback)"
	return "CPU reference"

func cleanup():
	pending.clear();enabled=false;available=false
	if rd!=null:
		for rid in [uniform_set,pipeline,shader,state]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
