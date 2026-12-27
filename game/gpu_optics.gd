extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## Stateless GPU counterpart of the uniform optical reference. Inputs are
## model controls/validated constants; only readout is copied on a change.
const CODE="""
#version 450
layout(local_size_x=1) in;
layout(set=0,binding=0,std430) writeonly buffer Result {float v[];} result;
layout(push_constant,std430) uniform Args {vec4 a;vec4 b;vec4 c;} p;
void main(){
 float delta=p.a.x-p.a.w,r=pow(10.0,-abs(delta));
 float acid=delta>=0.0?r/(1.0+r):1.0/(1.0+r);
 float base=delta>=0.0?1.0/(1.0+r):r/(1.0+r);
 float cp=p.a.y*.001*p.a.z*.01;
 result.v[0]=p.a.x;result.v[1]=p.a.y;result.v[2]=p.a.z;
 result.v[3]=acid;result.v[4]=base;
 result.v[5]=pow(10.0,-cp*p.b.x);result.v[6]=pow(10.0,-cp*p.b.y);
 result.v[7]=p.b.z;result.v[8]=p.b.w;result.v[9]=p.c.x;result.v[10]=p.c.y;
}
"""
var rd
var shader:RID
var pipeline:RID
var output:RID
var uniforms:RID
var available=false
func setup()->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null or not sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute()).is_empty():cleanup();return false
	shader=rd.shader_create_from_spirv(sp);pipeline=rd.compute_pipeline_create(shader);output=rd.storage_buffer_create(44)
	var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=0;u.add_id(output)
	uniforms=rd.uniform_set_create(COMPUTE_ACCESS.uniforms([u]),shader,0)
	available=pipeline.is_valid() and uniforms.is_valid();return available
func evaluate(input:PackedFloat32Array)->PackedFloat32Array:
	if not available or input.size()!=12:return PackedFloat32Array()
	var bytes=input.to_byte_array()
	var cl=rd.compute_list_begin();rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	rd.compute_list_set_push_constant(cl,bytes,bytes.size());rd.compute_list_dispatch(cl,1,1,1)
	rd.compute_list_end();rd.submit();rd.sync()
	return rd.buffer_get_data(output).to_float32_array()
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,output]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
