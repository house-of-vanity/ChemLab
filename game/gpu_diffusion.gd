extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## Generic masked scalar diffusion, double-buffered on the compute device.
## Scalar units are supplied by the caller; the kernel only knows D*dt/dx².
const CODE="""
#version 450
layout(local_size_x=128) in;
layout(set=0,binding=0,std430) readonly buffer Source {float values[];} src;
layout(set=0,binding=1,std430) writeonly buffer Target {float values[];} dst;
layout(set=0,binding=2,std430) readonly buffer Mask {uint values[];} mask;
layout(push_constant,std430) uniform Args {float nx;float ny;float nz;float k;} p;
float delta(int i,int j){return mask.values[j]==0u?0.0:src.values[j]-src.values[i];}
void main(){
 int nx=int(p.nx),ny=int(p.ny),nz=int(p.nz),i=int(gl_GlobalInvocationID.x);
 if(i>=nx*ny*nz)return;
 if(mask.values[i]==0u){dst.values[i]=0.0;return;}
 int x=i%nx,y=(i/nx)%ny,z=i/(nx*ny),plane=nx*ny;
 float v=0.0;
 if(x>0)v+=delta(i,i-1);if(x+1<nx)v+=delta(i,i+1);
 if(y>0)v+=delta(i,i-nx);if(y+1<ny)v+=delta(i,i+nx);
 if(z>0)v+=delta(i,i-plane);if(z+1<nz)v+=delta(i,i+plane);
 dst.values[i]=max(0.0,src.values[i]+p.k*v);
}
"""
var rd
var shader:RID
var pipeline:RID
var buffers:Array[RID]=[]
var sets:Array[RID]=[]
var mask_buffer:RID
var dims:Vector3i
var n:int
var available=false
var resident=false
var current=0
var uploads=0
var readbacks=0
func setup(size:Vector3i,mask:PackedInt32Array)->bool:
	if rd!=null:cleanup()
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	dims=size;n=size.x*size.y*size.z
	if n<=0 or mask.size()!=n:return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var spirv=rd.shader_compile_spirv_from_source(source)
	if spirv==null or not spirv.get_stage_compile_error(COMPUTE_ACCESS.stage_compute()).is_empty():cleanup();return false
	shader=rd.shader_create_from_spirv(spirv)
	if not shader.is_valid():cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	for i in 2:buffers.append(rd.storage_buffer_create(n*4))
	mask_buffer=rd.storage_buffer_create(n*4,mask.to_byte_array())
	for i in 2:
		var uniforms=COMPUTE_ACCESS.uniforms()
		for j in 3:
			var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=j
			u.add_id([buffers[i],buffers[1-i],mask_buffer][j]);uniforms.append(u)
		sets.append(rd.uniform_set_create(uniforms,shader,0))
	available=pipeline.is_valid() and sets[0].is_valid() and sets[1].is_valid()
	if not available:cleanup()
	return available
func upload(field:PackedFloat32Array)->bool:
	if not available or field.size()!=n:return false
	var bytes=field.to_byte_array()
	if rd.buffer_update(buffers[0],0,bytes.size(),bytes)!=OK:return false
	resident=true;current=0;uploads+=1
	return true

# Dispatch many complete stencil steps without returning the scalar field to
# the host. The last written buffer remains authoritative across dispatches.
func advance(coefficient:float,steps:int)->bool:
	if not available or not resident or not is_finite(coefficient) or coefficient<0. or coefficient>1./6. or steps<1 or steps>512:return false
	var pc=PackedFloat32Array([dims.x,dims.y,dims.z,coefficient]).to_byte_array()
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline)
	for i in steps:
		rd.compute_list_bind_uniform_set(cl,sets[current],0)
		rd.compute_list_set_push_constant(cl,pc,pc.size())
		rd.compute_list_dispatch(cl,ceili(n/128.),1,1)
		current=1-current
		if i<steps-1:rd.compute_list_add_barrier(cl)
	rd.compute_list_end()
	rd.submit();rd.sync()
	return true

func snapshot()->PackedFloat32Array:
	if not available or not resident:return PackedFloat32Array()
	readbacks+=1
	return rd.buffer_get_data(buffers[current]).to_float32_array()

# Retain the one-shot adapter for the shared grid benchmark.
func solve(field:PackedFloat32Array,coefficient:float,steps:int)->PackedFloat32Array:
	if not upload(field) or not advance(coefficient,steps):return PackedFloat32Array()
	return snapshot()
func cleanup():
	available=false;resident=false;current=0
	if rd!=null:
		for rid in sets+buffers+[pipeline,shader,mask_buffer]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
	sets.clear();buffers.clear()
