extends RefCounted
## Feature-detected NVIDIA Godot 4.8 branch integration. All fork-only names
## resolve dynamically, so ordinary Godot never sees a missing enum/method.
const PT_RENDER_INFO: StringName = &"RENDER_INFO_RT_TLAS_INSTANCES"
var environment: Environment
var viewport: Viewport
var api_available := false
var supported := false
var dlss_supported := false
var rr_supported := false
var dlss_enum := -1
var tlas_enum := -1
var spp := 2
var bounces := 4
var mode := 0
var rr_requested := false

func enum_value(type: StringName, member: StringName, fallback := -1) -> int:
	if not ClassDB.class_exists(type) or not ClassDB.class_has_integer_constant(type,member):return fallback
	return ClassDB.class_get_integer_constant(type,member)

func probe(env: Environment,view: Viewport,hardware_rt: bool):
	environment=env;viewport=view
	api_available=env.has_method("set_pathtracing_enabled") and env.has_method("set_pathtracing_samples_per_pixel") and env.has_method("set_pathtracing_max_bounces") and view.has_method("set_use_pathtracing")
	tlas_enum=enum_value(&"Viewport",PT_RENDER_INFO)
	dlss_enum=enum_value(&"Viewport",&"SCALING_3D_MODE_DLSS")
	supported=api_available and hardware_rt and RenderingServer.get_current_rendering_method()=="forward_plus" and not OS.has_feature("web")
	if supported and dlss_enum>=0 and Engine.has_singleton("Streamline"):
		var stream=Engine.get_singleton("Streamline")
		var sr=enum_value(&"Streamline",&"STREAMLINE_CAPABILITY_DLSS")
		var rr=enum_value(&"Streamline",&"STREAMLINE_CAPABILITY_DLSS_RR")
		if stream.has_method("get_capability"):
			dlss_supported=sr>=0 and bool(stream.call("get_capability",sr))
			rr_supported=dlss_supported and rr>=0 and env.has_method("set_pathtracing_denoiser") and bool(stream.call("get_capability",rr))
	print("LAB_PT_CAPABILITIES api=",api_available," hardware=",supported," DLSS SR=",dlss_supported," RR=",rr_supported)

func activate():
	if not supported:return
	viewport.call("set_use_pathtracing",true)
	environment.call("set_pathtracing_enabled",true)

func deactivate():
	if not api_available:return
	environment.call("set_pathtracing_enabled",false)
	viewport.call("set_use_pathtracing",false)

func configure(quality: int,requested_dlss: int,requested_rr: bool):
	if not supported:return
	quality=clampi(quality,0,3)
	spp=[1,2,4,8][quality];bounces=[3,4,6,8][quality]
	mode=clampi(requested_dlss,0,3) if dlss_supported else 0
	rr_requested=mode>0 and requested_rr and rr_supported
	environment.call("set_pathtracing_samples_per_pixel",spp)
	environment.call("set_pathtracing_max_bounces",bounces)
	# These scale presets request conventional DLSS SR ratios; the fork chooses
	# the supported optimal rendering mode internally through Streamline.
	viewport.scaling_3d_mode=dlss_enum if mode>0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=[1.,.667,.58,.5][mode]
	if environment.has_method("set_pathtracing_denoiser"):
		var denoiser=enum_value(&"RenderingServer",&"PT_DENOISER_DLSS_RAY_RECONSTRUCTION",1) if rr_requested else 0
		environment.call("set_pathtracing_denoiser",denoiser)

func tlas_instances()->int:
	return int(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,tlas_enum)) if supported and tlas_enum>=0 else 0

func description(confirmed: bool)->String:
	var render_label="PT geometry submitted" if confirmed else "PT requested (awaiting GPU geometry)"
	var sr_label="DLSS %s requested"%[(["Off","Quality","Balanced","Performance"])[mode]] if mode>0 else "Native resolution"
	return "%s · %d spp · %d bounces · %s%s"%[render_label,spp,bounces,sr_label," · RR requested" if rr_requested else ""]
