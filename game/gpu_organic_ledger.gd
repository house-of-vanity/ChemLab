extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
# Compact GPU-resident educational ledger. CPU supplies model selection and
# immutable stoichiometry only; ticks execute on the device.
const SOURCE="""
#version 450
layout(local_size_x=64) in;
layout(set=0,binding=0,std430) buffer State { float v[]; } s;
layout(set=0,binding=1,std430) readonly buffer Catalog { float v[]; } cat;
layout(push_constant,std430) uniform Args {float dt;float catalyst;float transfer;float condenser;float mode;float p1;float p2;float p3;} p;
shared float clock_t;
float fraction(float x) { return x < 0.001 ? x*(1.0-x*0.5+x*x/6.0) : 1.0-exp(-x); }
float inventory(float t,int i) {
 int stage=min(int(floor(t)),6);
 if(stage==6)return cat.v[6*40+i];
 float f=t-float(stage);
 return cat.v[stage*40+i]*(1.0-f)+cat.v[(stage+1)*40+i]*f;
}
void main() {
 int i=int(gl_LocalInvocationID.x);
 if(p.mode<0.5){
   if(i!=0)return;
   float x=min(s.v[0],s.v[1])*fraction((p.catalyst>0.5?0.4:0.04)*p.dt);
   s.v[0]-=x;s.v[1]-=x;s.v[2]+=x;s.v[3]+=x;s.v[8]+=x;
   if(p.transfer>0.5){
    float a=s.v[0]*fraction(0.08*p.dt),b=s.v[2]*fraction(0.04*p.dt);
    s.v[0]-=a;s.v[2]-=b;s.v[4]+=a;s.v[5]+=b;
   }
   if(p.condenser>0.5){
    float a=s.v[4]*fraction(0.4*p.dt),b=s.v[5]*fraction(0.4*p.dt);
    s.v[4]-=a;s.v[5]-=b;s.v[6]+=a;s.v[7]+=b;
   }
   s.v[9]=min(1e8,s.v[9]+p.dt);
 }else{
   if(i==0){clock_t=min(6.0,s.v[40]+p.dt);s.v[40]=clock_t;}
   barrier();
   if(i<40)s.v[i]=inventory(clock_t,i);
   if(i>=41&&i<47){
    float sum=0.0;
    for(int j=0;j<40;j++)sum+=inventory(clock_t,j)*cat.v[280+(j%10)*6+i-41];
    s.v[i]=sum;
   }
 }
}
"""
var rd
var shader:RID
var pipeline:RID
var state_buffer:RID
var catalog_buffer:RID
var uniforms:RID
var available=false
var ledger_mode=0
var count=0
func setup(mode:int,state:PackedFloat32Array,catalog:PackedFloat32Array)->bool:
	cleanup()
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	ledger_mode=mode;count=state.size()
	if count!=(10 if mode==0 else 47):return false
	if mode==1 and catalog.size()!=340:return false
	if catalog.is_empty():catalog=PackedFloat32Array([0.])
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=SOURCE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:cleanup();return false
	var error=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not error.is_empty():print("ORGANIC_GPU_COMPILE ",error);cleanup();return false
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	state_buffer=rd.storage_buffer_create(count*4,state.to_byte_array())
	catalog_buffer=rd.storage_buffer_create(catalog.size()*4,catalog.to_byte_array())
	var us=COMPUTE_ACCESS.uniforms()
	for i in 2:
		var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=i;u.add_id([state_buffer,catalog_buffer][i]);us.append(u)
	uniforms=rd.uniform_set_create(us,shader,0)
	available=pipeline.is_valid() and uniforms.is_valid()
	if not available:cleanup()
	return available
func step(dt:float,catalyst:bool=false,transfer:bool=false,condenser:bool=false):
	if not available or dt<=0.:return
	var pc=PackedFloat32Array([dt,float(catalyst),float(transfer),float(condenser),ledger_mode,0.,0.,0.]).to_byte_array()
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,1,1,1)
	rd.compute_list_end();rd.submit();rd.sync()
func readback()->PackedFloat32Array:
	if not available:return PackedFloat32Array()
	return rd.buffer_get_data(state_buffer).to_float32_array()
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,state_buffer,catalog_buffer]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
	uniforms=RID();pipeline=RID();shader=RID();state_buffer=RID();catalog_buffer=RID()
