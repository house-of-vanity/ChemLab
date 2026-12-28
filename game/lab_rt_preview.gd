extends Node
## An isolated, experimental desktop compositor. The original simulation and
## all view plumbing keep their shader materials as live data providers.
const RT=preload("res://addons/True_Ray_Tracing/RayTracing.gd")
var effect:RayTracingCompositorEffect
var environment:WorldEnvironment
var lab:Node3D
var enabled=false
var changed:Dictionary={}
var status:Label
var sample_tick=0.
var started=0
var failure_logged=false

func build(owner:Node3D,env:WorldEnvironment):
	lab=owner;environment=env
	var overlay=CanvasLayer.new();overlay.layer=20;add_child(overlay)
	status=Label.new();status.position=Vector2(12.,60.);status.add_theme_font_size_override("font_size",14);status.add_theme_color_override("font_color",Color("e3eefa"));status.add_theme_color_override("font_outline_color",Color("152027"));status.add_theme_constant_override("outline_size",6);status.mouse_filter=Control.MOUSE_FILTER_IGNORE;overlay.add_child(status)
	if not RT.hardware_supported():
		status.text="RT unavailable: raster fallback";print("LAB_RT_UNAVAILABLE");return
	# Full hardware pass (not just raster shadows) with bounded desktop cost.
	effect=RT.new();effect.hybrid_mode=false;effect.samples_per_frame=1;effect.max_reflection_bounces=10;effect.max_accumulated_samples=48;effect.denoiser_enabled=true;effect.denoiser_strength=.65;effect.temporal_accumulation=true;effect.global_illumination=true;effect.gi_intensity=.85;effect.frosted_glass=true;effect.soft_shadow_radius=.25;effect.ambient_strength=.14
	var compositor=Compositor.new();compositor.compositor_effects=[effect];env.compositor=compositor
	# The hardware pass already uses jitter/accumulation, so avoid raster MSAA.
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED;get_viewport().scaling_3d_scale=.75
	add_softbox(Vector3(-3.3,5.55,1.4),Vector3(3.0,.07,1.04),Color(.97,.98,1.),2.5)
	add_softbox(Vector3(3.2,5.35,-2.5),Vector3(2.4,.07,.85),Color(1.,.96,.89),2.1)
	# Set to normal optical presentation; existing live controls remain available.
	lab.vessel_view_pins.clear();lab.link_view_pins.clear();lab.set_layer(0)
	enabled=true;started=Time.get_ticks_msec();sync_meshes();status.text="RTX · Ray tracing starting (F9)";print("LAB_RT_HARDWARE true")

func add_softbox(p:Vector3,size:Vector3,tint:Color,energy:float):
	var m=StandardMaterial3D.new();m.albedo_color=tint;m.emission_enabled=true;m.emission=tint;m.emission_energy_multiplier=energy;m.roughness=.55
	var mesh=BoxMesh.new();mesh.size=size;var box=MeshInstance3D.new();box.mesh=mesh;box.material_override=m;box.position=p;box.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lab.add_child(box)
	var lamp=OmniLight3D.new();lamp.position=p-Vector3.UP*.13;lamp.omni_range=19.;lamp.light_color=tint;lamp.light_energy=1.;lamp.light_size=.82;lamp.shadow_enabled=true;lab.add_child(lamp)

func is_dielectric(node:MeshInstance3D)->bool:
	if not node.material_override is ShaderMaterial:return false
	var sm=node.material_override as ShaderMaterial
	if sm.shader==null:return false
	var path=sm.shader.resource_path
	return path.contains("lab_glass") or path.ends_with("sandbox_liquid.gdshader")

func sync_meshes():
	if not enabled:return
	for item in lab.find_children("*","MeshInstance3D",true,false):
		var node=item as MeshInstance3D
		if not is_dielectric(node):continue
		if not changed.has(node.get_instance_id()):changed[node.get_instance_id()]=[weakref(node),node.layers]
		# The compositor scans geometry independent of camera cull layers. Avoid
		# drawing the old screen-space glass again after the ray-traced frame.
		node.layers=0
	for id in changed.keys():
		if changed[id][0].get_ref()==null:changed.erase(id)

func toggle():
	if effect==null:return
	enabled=not enabled;effect.enabled=enabled
	if enabled:sync_meshes()
	else:
		for data in changed.values():
			var node=data[0].get_ref()
			if is_instance_valid(node):node.layers=data[1]
		changed.clear();get_viewport().scaling_3d_scale=1.
	if enabled:get_viewport().scaling_3d_scale=.75
	status.text="RTX · Ray tracing (F9)" if enabled else "Raster · comparison (F9)"

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F9:
		toggle();get_viewport().set_input_as_handled()

func _process(delta:float):
	if effect==null:return
	sample_tick+=delta
	if sample_tick<.5:return
	sample_tick=0.
	if not enabled:return
	if Time.get_ticks_msec()-started>2000 and effect._init_attempted and not effect.rt_supported:
		if not failure_logged:print("LAB_RT_FAILED; reverting to raster");failure_logged=true
		toggle();status.text="RT initialization failed · raster fallback";return
	sync_meshes()
	var stats:Dictionary=effect.stats
	status.text="RTX · Ray tracing (F9)" if not stats.is_empty() else "RTX · Ray tracing starting (F9)"
	if not stats.is_empty() and not failure_logged:
		print("LAB_RT_STATS ",stats);failure_logged=true
