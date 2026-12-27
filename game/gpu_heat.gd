extends RefCounted
const N=24*20*24
var rd: RenderingDevice
var shader: RID
var pipeline: RID
var source: RID
var target: RID
var uniform_set: RID
var available=false
var reason="CPU mode"
func setup() -> bool:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		reason="Compatibility renderer: CPU"
		return false
	rd=RenderingServer.create_local_rendering_device()
	if rd==null:
		reason="No compute device"
		return false
	var sf=load("res://shaders/heat.glsl") as RDShaderFile
	if sf==null:
		reason="Shader unavailable"
		return false
	var spirv=sf.get_spirv()
	if spirv==null or not spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE).is_empty():
		reason="Compute shader failed to compile"
		return false
	shader=rd.shader_create_from_spirv(spirv)
	if not shader.is_valid(): return false
	pipeline=rd.compute_pipeline_create(shader)
	source=rd.storage_buffer_create(N*16)
	target=rd.storage_buffer_create(N*4)
	var a=RDUniform.new()
	a.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	a.binding=0
	a.add_id(source)
	var b=RDUniform.new()
	b.uniform_type=RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	b.binding=1
	b.add_id(target)
	uniform_set=rd.uniform_set_create([a,b],shader,0)
	available=pipeline.is_valid() and uniform_set.is_valid()
	reason="GPU heat / CPU transport" if available else "Compute unavailable"
	return available
func heat(fields: PackedFloat32Array,dt:float)->PackedFloat32Array:
	if not available or fields.size()!=N*4:return PackedFloat32Array()
	var bytes=fields.to_byte_array()
	if rd.buffer_update(source,0,bytes.size(),bytes)!=OK:return PackedFloat32Array()
	var pc=PackedFloat32Array([dt,0.,0.,0.]).to_byte_array()
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline)
	rd.compute_list_bind_uniform_set(cl,uniform_set,0)
	rd.compute_list_set_push_constant(cl,pc,pc.size())
	rd.compute_list_dispatch(cl,ceili(float(N)/64.),1,1)
	rd.compute_list_end()
	rd.submit()
	rd.sync()
	return rd.buffer_get_data(target).to_float32_array()
func cleanup():
	if rd!=null:
		for rid in [uniform_set,pipeline,shader,source,target]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free()
		rd=null
