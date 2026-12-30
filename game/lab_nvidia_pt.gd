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
const DLSS_NAMES={0:"Native/FSR",1:"Quality",2:"Balanced",3:"Performance",4:"Auto",5:"Ultra Performance",6:"Ultra Quality",7:"DLAA"}
const SDK_MODE_IDS={1:3,2:2,3:1,5:4,6:5,7:6}
const SCALE_REQUEST={0:1.,1:.667,2:.58,3:.5,5:.333,6:.77,7:1.}
var mode_support_sr:Dictionary={}
var mode_support_rr:Dictionary={}
var mode_query_available=false
var fast_secondary_budget=true
var queried_size=Vector2i.ZERO

func refresh_mode_support():
	if not dlss_supported:return
	var size=viewport.get_window().size
	if size==queried_size:return
	queried_size=size;mode_support_sr.clear();mode_support_rr.clear()
	mode_query_available=streamline!=null and streamline.has_method("get_supported_dlss_modes")
	if mode_query_available:
		for kind in [false,true]:
			var modes:Dictionary=mode_support_rr if kind else mode_support_sr
			var sizes:Dictionary={}
			var entries:Array=streamline.call("get_supported_dlss_modes",size.x,size.y,kind)
			for sdk_id in [3,2,1,4,6,5]:
				var entry:Dictionary={}
				for possible in entries:
					if int(possible.get("mode",0))==sdk_id:entry=possible;break
				var dims:Vector2i=entry.get("input_size",Vector2i.ZERO)
				# An alias with the same optimal dimensions is not a distinct mode.
				if dims.x<1 or dims.y<1 or sizes.has(dims):continue
				for id in SDK_MODE_IDS:
					if SDK_MODE_IDS[id]==sdk_id:modes[id]=dims;sizes[dims]=true
		print("LAB_DLSS_SUPPORTED output_requested=",size," SR=",mode_support_sr," RR=",mode_support_rr)

func mode_available(id:int,rr:bool)->bool:
	if id in [0,4]:return true
	if not dlss_supported:return false
	if not mode_query_available:return id in [1,2,3]
	return (mode_support_rr if rr else mode_support_sr).has(id)

func mode_scale(id:int)->float:
	var support=mode_support_rr if rr_requested else mode_support_sr
	if support.has(id) and queried_size.x>0 and queried_size.y>0:
		var dims:Vector2i=support[id]
		return .5*(float(dims.x)/queried_size.x+float(dims.y)/queried_size.y)
	return float(SCALE_REQUEST.get(id,1.))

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
	refresh_mode_support()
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

func configure(quality: int,requested_dlss: int,requested_rr: bool,bounce_override:int=-1):
	if not supported:return
	quality=clampi(quality,0,5)
	if telemetry_available:streamline.call("reset_runtime_dlss_status")
	spp=[1,2,3,4,8,16][quality];bounces=[4,4,6,8,8,8][quality] if bounce_override<0 else clampi(bounce_override,0,8)
	refresh_mode_support()
	requested_mode=clampi(requested_dlss,0,7) if dlss_supported else 0
	mode=auto_mode() if requested_mode==4 else requested_mode
	rr_requested=mode>0 and requested_rr and rr_supported and mode_available(mode,true)
	if not mode_available(mode,rr_requested):mode=2 if mode_available(2,rr_requested) else 0
	environment.call("set_pathtracing_samples_per_pixel",spp)
	environment.call("set_pathtracing_max_bounces",bounces)
	if streamline!=null and streamline.has_method("set_rt_peel_budget"):
		var fast=fast_secondary_budget and quality==0 and mode in [3,5]
		streamline.call("set_rt_peel_budget",8,4 if fast else 6,1 if fast else 2,2)
		print("LAB_PT_PEEL_BUDGET ",streamline.call("get_rt_peel_budget"))
	# These scale presets request conventional DLSS SR ratios; the fork chooses
	# the supported optimal rendering mode internally through Streamline.
	viewport.scaling_3d_mode=dlss_enum if mode>0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=mode_scale(mode)
	if environment.has_method("set_pathtracing_denoiser"):
		var denoiser=enum_value(&"RenderingServer",&"PT_DENOISER_DLSS_RAY_RECONSTRUCTION",1) if rr_requested else 0
		environment.call("set_pathtracing_denoiser",denoiser)

func configure_sr(requested_dlss:int):
	if not dlss_supported:return
	if telemetry_available:streamline.call("reset_runtime_dlss_status")
	refresh_mode_support()
	requested_mode=clampi(requested_dlss,0,7)
	mode=auto_mode() if requested_mode==4 else requested_mode
	rr_requested=false
	if not mode_available(mode,false):mode=2 if mode_available(2,false) else 0
	viewport.scaling_3d_mode=dlss_enum if mode>0 else Viewport.SCALING_3D_MODE_FSR
	viewport.scaling_3d_scale=mode_scale(mode)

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
	var requested=str(DLSS_NAMES.get(mode,"Unsupported"))
	if not telemetry_available:return "DLSS %s requested%s"%[requested," · RR requested" if rr_requested else ""]
	var runtime:Dictionary=streamline.call("get_runtime_dlss_status")
	if not bool(runtime.get("evaluated",false)):return "DLSS %s pending%s"%[requested," · RR pending" if rr_requested else ""]
	var mode_names={1:"Performance",2:"Balanced",3:"Quality",4:"Ultra Performance",5:"Ultra Quality",6:"DLAA"}
	var actual=mode_names.get(int(runtime.get("mode",0)),"Unknown mode")
	var actual_rr=bool(runtime.get("ray_reconstruction",false))
	return "DLSS %s via %s evaluated | %s -> %s"%[actual,"RR" if actual_rr else "SR",str(runtime.get("input_size",Vector2i.ZERO)),str(runtime.get("output_size",Vector2i.ZERO))]

func description(confirmed: bool)->String:
	var pending=pending_surfaces()
	var render_label=("PT warming %d materials"%pending if pending>0 else "PT geometry submitted") if confirmed else "PT requested (awaiting GPU geometry)"
	return "%s · %d spp · %d bounces · %s"%[render_label,spp,bounces,effective_dlss_label()]
