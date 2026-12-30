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
var requested_mode := 0
var pending_enum := -1
var rr_requested := false
var streamline: Object
var telemetry_available := false

func enum_value(type: StringName, member: StringName, fallback := -1) -> int:
	if not ClassDB.class_exists(type) or not ClassDB.class_has_integer_constant(type,member):return fallback
	return ClassDB.class_get_integer_constant(type,member)

func probe(env: Environment,view: Viewport,hardware_rt: bool):
	environment=env;viewport=view
	api_available=env.has_method("set_pathtracing_enabled") and env.has_method("set_pathtracing_samples_per_pixel") and env.has_method("set_pathtracing_max_bounces") and view.has_method("set_use_pathtracing")
	tlas_enum=enum_value(&"Viewport",PT_RENDER_INFO)
	pending_enum=enum_value(&"Viewport",&"RENDER_INFO_RT_PENDING_SURFACES")
	dlss_enum=enum_value(&"Viewport",&"SCALING_3D_MODE_DLSS")
	supported=api_available and hardware_rt and RenderingServer.get_current_rendering_method()=="forward_plus" and not OS.has_feature("web")
	if supported and dlss_enum>=0 and Engine.has_singleton("Streamline"):
		var stream=Engine.get_singleton("Streamline");streamline=stream
		telemetry_available=stream.has_method("get_runtime_dlss_status") and stream.has_method("reset_runtime_dlss_status")
		var sr=enum_value(&"Streamline",&"STREAMLINE_CAPABILITY_DLSS")
		var rr=enum_value(&"Streamline",&"STREAMLINE_CAPABILITY_DLSS_RR")
		if stream.has_method("get_capability"):
			dlss_supported=sr>=0 and bool(stream.call("get_capability",sr))
			rr_supported=dlss_supported and rr>=0 and env.has_method("set_pathtracing_denoiser") and bool(stream.call("get_capability",rr))
	print("LAB_PT_CAPABILITIES api=",api_available," hardware=",supported," DLSS SR=",dlss_supported," RR=",rr_supported," runtime telemetry=",telemetry_available)

func activate():
	if not supported:return
	viewport.call("set_use_pathtracing",true)
	environment.call("set_pathtracing_enabled",true)

func deactivate():
	if not api_available:return
	if telemetry_available:streamline.call("reset_runtime_dlss_status")
	environment.call("set_pathtracing_enabled",false)
	viewport.call("set_use_pathtracing",false)

func configure(quality: int,requested_dlss: int,requested_rr: bool):
	if not supported:return
	quality=clampi(quality,0,3)
	if telemetry_available:streamline.call("reset_runtime_dlss_status")
	spp=[1,2,3,4][quality];bounces=[4,4,6,8][quality]
	requested_mode=clampi(requested_dlss,0,4) if dlss_supported else 0
	mode=auto_mode() if requested_mode==4 else requested_mode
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

func configure_sr(requested_dlss:int):
	if not dlss_supported:return
	if telemetry_available:streamline.call("reset_runtime_dlss_status")
	requested_mode=clampi(requested_dlss,0,4)
	mode=auto_mode() if requested_mode==4 else requested_mode
	rr_requested=false
	viewport.scaling_3d_mode=dlss_enum if mode>0 else Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale=[1.,.667,.58,.5][mode]

func auto_mode()->int:
	var size=viewport.get_window().size
	var pixels=size.x*size.y
	return 1 if pixels<1450000. else (2 if pixels<2600000. else 3)

func pending_surfaces()->int:
	return int(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,pending_enum)) if supported and pending_enum>=0 else 0

func tlas_instances()->int:
	return int(viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,tlas_enum)) if supported and tlas_enum>=0 else 0

func effective_dlss_label()->String:
	if mode==0:return "Native resolution"
	var requested=["Off","Quality","Balanced","Performance"][mode]
	if not telemetry_available:return "DLSS %s requested%s"%[requested," · RR requested" if rr_requested else ""]
	var runtime:Dictionary=streamline.call("get_runtime_dlss_status")
	if not bool(runtime.get("evaluated",false)):return "DLSS %s pending%s"%[requested," · RR pending" if rr_requested else ""]
	var mode_names={1:"Performance",2:"Balanced",3:"Quality",4:"Ultra Performance",5:"Ultra Quality",6:"DLAA"}
	var actual=mode_names.get(int(runtime.get("mode",0)),"Unknown mode")
	var actual_rr=bool(runtime.get("ray_reconstruction",false))
	return "DLSS %s evaluated%s"%[actual," · RR evaluated" if actual_rr else (" · RR not active" if rr_requested else " · SR")]

func description(confirmed: bool)->String:
	var pending=pending_surfaces()
	var render_label=("PT warming %d materials"%pending if pending>0 else "PT geometry submitted") if confirmed else "PT requested (awaiting GPU geometry)"
	return "%s · %d spp · %d bounces · %s"%[render_label,spp,bounces,effective_dlss_label()]
