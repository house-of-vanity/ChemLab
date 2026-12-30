extends Node3D
## Desktop-only local participating-medium presentation. One persistent
## proxy per source; legacy RTX consumes the descriptor without geometry.
const SHADER=preload("res://shaders/lab_aerosol_proxy.gdshader")
const GEOM=preload("res://vessel_geometry.gd")
const MAX_SOURCES=12
var proxy:MeshInstance3D
var material:ShaderMaterial
var custom_rt=false
var kind=0
var optical_density=0.
var motion_clock=0.
var axial_length=.1
var near_radius=.02
var far_radius=.1
var profile_radii=PackedFloat32Array()
var world_axis=Vector3.UP
var local_origin=Vector3.ZERO
var ready_source=false
static func desktop()->bool:
	return not OS.has_feature("web") and not OS.has_feature("mobile") and RenderingServer.get_current_rendering_method()=="forward_plus"
static func flow_shape(out_mmol_s:float,moisture:float)->Vector3:
	# Actual accepted outward throughput, not a calibrated velocity. The
	# near-field solver's direction is along the mouth normal. Saturating
	# mapping controls only the small optical render envelope.
	var q=maxf(0.,out_mmol_s)
	var strength=1.-exp(-q/.12)
	return Vector3(lerpf(.24,.85,strength),lerpf(.065,.18,strength),clampf(moisture,0.,1.)*lerpf(.16,1.04,strength))
func build(which:int):
	kind=which;add_to_group("lab_aerosol_source")
	proxy=MeshInstance3D.new();proxy.name="Local aerosol integration hull"
	var box=BoxMesh.new();box.size=Vector3.ONE;proxy.mesh=box
	material=ShaderMaterial.new();material.shader=SHADER;material.render_priority=1
	proxy.material_override=material;proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proxy.gi_mode=GeometryInstance3D.GI_MODE_DISABLED;add_child(proxy);proxy.hide()
	material.set_shader_parameter("medium_kind",float(kind))
func set_custom_rt(on:bool):
	custom_rt=on
	if proxy!=null:proxy.visible=ready_source and not custom_rt
func clear():
	optical_density=0.;ready_source=false
	if proxy!=null:proxy.hide()
func jet(origin:Vector3,axis:Vector3,length_value:float,r0:float,r1:float,opacity:float,clock_value:float):
	if proxy==null:return
	local_origin=origin;var local_axis=axis.normalized() if axis.length_squared()>.001 else Vector3.UP
	axial_length=maxf(.025,length_value);near_radius=maxf(.004,r0);far_radius=maxf(near_radius,r1);optical_density=maxf(0.,opacity);motion_clock=clock_value
	world_axis=(global_basis*local_axis).normalized()
	ready_source=optical_density>.002
	if not ready_source:proxy.hide();return
	var half_width=far_radius*1.35
	var size=Vector3(half_width*2.,axial_length,half_width*2.)
	proxy.position=local_origin+local_axis*axial_length*.5
	proxy.basis=Basis(Quaternion(Vector3.UP,local_axis))*Basis.from_scale(size)
	material.set_shader_parameter("volume_size",size);material.set_shader_parameter("density",optical_density)
	material.set_shader_parameter("start_radius",near_radius);material.set_shader_parameter("end_radius",far_radius)
	material.set_shader_parameter("motion_clock",motion_clock);proxy.visible=not custom_rt
func headspace(profile:PackedVector2Array,floor_y:float,ceiling:float,opacity:float):
	if proxy==null:return
	var height=ceiling-floor_y;optical_density=maxf(0.,opacity)
	ready_source=height>.035 and optical_density>.002
	if not ready_source:proxy.hide();return
	var radii=PackedFloat32Array();var widest=0.
	for i in 8:
		# Keep the approximate volume a few millimeters inside the actual
		# bore. Conservative neighbor samples prevent leaking around necks.
		var y=lerpf(floor_y,ceiling,float(i)/7.)
		var radius=maxf(.001,minf(GEOM.radius_at(profile,y),minf(GEOM.radius_at(profile,maxf(floor_y,y-height/14.)),GEOM.radius_at(profile,minf(ceiling,y+height/14.))))-.014)
		radii.append(radius);widest=maxf(widest,radius)
	profile_radii=radii;local_origin=Vector3(0.,floor_y,0.);world_axis=global_basis.y.normalized();axial_length=height;near_radius=widest;far_radius=widest
	var size=Vector3(widest*2.,height,widest*2.)
	proxy.position=Vector3(0.,floor_y+height*.5,0.);proxy.basis=Basis.from_scale(size)
	material.set_shader_parameter("radii_a",Vector4(radii[0],radii[1],radii[2],radii[3]))
	material.set_shader_parameter("radii_b",Vector4(radii[4],radii[5],radii[6],radii[7]))
	material.set_shader_parameter("volume_size",size);material.set_shader_parameter("density",optical_density)
	proxy.visible=not custom_rt
func rt_descriptor()->PackedFloat32Array:
	if not custom_rt or not ready_source:return PackedFloat32Array()
	var origin=to_global(local_origin)
	var data=PackedFloat32Array([origin.x,origin.y,origin.z,optical_density,world_axis.x,world_axis.y,world_axis.z,axial_length,near_radius,far_radius,motion_clock,float(kind)])
	if kind==2:data.append_array(profile_radii)
	else:data.append_array(PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.]))
	return data
