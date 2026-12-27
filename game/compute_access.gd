extends RefCounted
## Resolve Vulkan-only classes at runtime. The Web build has no RenderingDevice
## entries in ClassDB, but the same CPU paths and scene scripts remain usable.
static func device():
	if OS.has_feature("web") or not RenderingServer.has_method("create_local_rendering_device"):return null
	return RenderingServer.call("create_local_rendering_device")
static func source():
	return ClassDB.instantiate("RDShaderSource")
static func uniform():
	return ClassDB.instantiate("RDUniform")
static func uniforms(values:Array=[])->Array:
	return Array(values,TYPE_OBJECT,&"RDUniform",null)
static func stage_compute()->int:
	return ClassDB.class_get_integer_constant("RenderingDevice","SHADER_STAGE_COMPUTE")
static func storage_buffer()->int:
	return ClassDB.class_get_integer_constant("RenderingDevice","UNIFORM_TYPE_STORAGE_BUFFER")

