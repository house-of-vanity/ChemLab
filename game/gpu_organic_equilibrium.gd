extends RefCounted
# Generic molecular-family equilibrium: one invocation per pH point/family.
# Immutable catalog stays on device; the only CPU transfer is the requested readout.
const CODE="""
#version 450
layout(local_size_x=64) in;
layout(set=0,binding=0,std430) readonly buffer Catalog {float v[];} cat;
layout(set=0,binding=1,std430) readonly buffer Ph {float v[];} phs;
layout(set=0,binding=2,std430) writeonly buffer Result {float v[];} outbuf;
layout(push_constant,std430) uniform Params {uint families;uint rows;uint pad0;uint pad1;} p;
void main(){
 uint i=gl_GlobalInvocationID.x;if(i>=p.families*p.rows)return;
 uint base=(i%p.families)*22u;uint n=uint(cat.v[base]);float ph=phs.v[i/p.families];
 float w[7];float high=-1e30;
 for(uint j=0u;j<n;j++){uint k=base+1u+3u*j;w[j]=ph*cat.v[k]+cat.v[k+1u];high=max(high,w[j]);}
 float sum=0.0;
 for(uint j=0u;j<n;j++){w[j]=pow(10.0,w[j]-high);sum+=w[j];}
 float charge=0.0;
 for(uint j=0u;j<7u;j++){
   float f=j<n?w[j]/sum:0.0;outbuf.v[i*8u+j]=f;
   if(j<n)charge+=f*cat.v[base+3u+3u*j];
 }
 outbuf.v[i*8u+7u]=charge;
}
"""
var rd:RenderingDevice
var shader:RID
var pipeline:RID
var catalog:RID
var inputs:RID
var output:RID
var uniforms:RID
var available=false
var family_count=0
var capacity=258
func setup(coefficients:PackedFloat32Array)->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	family_count=coefficients.size()/22
	if family_count<1:return false
	rd=RenderingServer.create_local_rendering_device()
	if rd==null:return false
	var source=RDShaderSource.new();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:return false
	var err=sp.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not err.is_empty():push_error(err);cleanup();return false
	shader=rd.shader_create_from_spirv(sp);pipeline=rd.compute_pipeline_create(shader)
	catalog=rd.storage_buffer_create(coefficients.size()*4,coefficients.to_byte_array())
	inputs=rd.storage_buffer_create(capacity*4)
	output=rd.storage_buffer_create(capacity*family_count*8*4)
	var us:Array[RDUniform]=[]
	for i in 3:
		var u=RDUniform.new();u.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER;u.binding=i;u.add_id([catalog,inputs,output][i]);us.append(u)
	uniforms=rd.uniform_set_create(us,shader,0)
	available=pipeline.is_valid() and uniforms.is_valid();return available
func evaluate(phs:PackedFloat32Array)->PackedFloat32Array:
	if not available or phs.is_empty() or phs.size()>capacity:return PackedFloat32Array()
	var bytes=phs.to_byte_array();rd.buffer_update(inputs,0,bytes.size(),bytes)
	var args=PackedInt32Array([family_count,phs.size(),0,0]).to_byte_array()
	var cl=rd.compute_list_begin();rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	rd.compute_list_set_push_constant(cl,args,args.size())
	rd.compute_list_dispatch(cl,ceili(float(phs.size()*family_count)/64.),1,1)
	rd.compute_list_end();rd.submit();rd.sync()
	return rd.buffer_get_data(output,0,phs.size()*family_count*8*4).to_float32_array()
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,catalog,inputs,output]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null

