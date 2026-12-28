extends Node
## An isolated, experimental desktop compositor. The original simulation and
## all view plumbing keep their shader materials as live data providers.
const RT=preload("res://addons/True_Ray_Tracing/RayTracing.gd")
var effect:RayTracingCompositorEffect
var environment:WorldEnvironment
var lab:Node3D
var enabled=false
var changed:Dictionary={}
var sprite_changes:Dictionary={}
var status:Label
var sample_tick=0.
var started=0
var failure_logged=false
var gpu_average=0.
var scale_tick=0.
var last_scale=1.
var last_window=Vector2i.ZERO
var baseline_exposure=1.
var light_settings:Array=[]
var last_report=0

func build(owner:Node3D,env:WorldEnvironment):
	lab=owner;environment=env
	var overlay=CanvasLayer.new();overlay.layer=20;add_child(overlay)
	status=Label.new();status.position=Vector2(12.,60.);status.add_theme_font_size_override("font_size",14);status.add_theme_color_override("font_color",Color("e3eefa"));status.add_theme_color_override("font_outline_color",Color("152027"));status.add_theme_constant_override("outline_size",6);status.mouse_filter=Control.MOUSE_FILTER_IGNORE;overlay.add_child(status)
	if not RT.hardware_supported():
		status.text="RT unavailable: raster fallback";print("LAB_RT_UNAVAILABLE");return
	# Full hardware pass (not just raster shadows) with bounded desktop cost.
	effect=RT.new();effect.hybrid_mode=false;effect.samples_per_frame=1;effect.max_reflection_bounces=8;effect.max_accumulated_samples=24
	effect.denoiser_enabled=true;effect.denoiser_strength=.64;effect.temporal_accumulation=true
	# Deterministic dielectric rays and one-trace specular instead of noisy
	# diffuse path tracing. Real glass reflection and refraction are retained.
	effect.global_illumination=false;effect.gi_intensity=0.;effect.glossy_reflections=false;effect.frosted_glass=false;effect.soft_shadow_radius=.025;effect.ambient_strength=.48
	effect.sync_world_environment=false;effect.sky_color=Color(.44,.48,.52);effect.sky_horizon_color=Color(.53,.56,.58);effect.sky_ground_color=Color(.27,.29,.30)
	var compositor=Compositor.new();compositor.compositor_effects=[effect];env.compositor=compositor
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED;get_viewport().scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR;get_viewport().fsr_sharpness=.35
	baseline_exposure=environment.environment.tonemap_exposure;environment.environment.tonemap_exposure=.88
	for light in lab.render_room.find_children("*","Light3D",true,false):
		light_settings.append([weakref(light),light.light_energy]);light.light_energy=.78 if light is DirectionalLight3D else (.32 if "fill" in light.name.to_lower() else .23)
	update_resolution(true)
	# Visible studio emitters are actually hit by reflection rays. They no
	# longer spawn two additional costly point lights on every glass hit.
	add_softbox(Vector3(-3.3,6.65,1.4),Vector3(3.0,.07,1.04),Color(.97,.98,1.),2.0)
	add_softbox(Vector3(3.2,6.45,-2.5),Vector3(2.4,.07,.85),Color(1.,.96,.89),1.7)
	# Set to normal optical presentation; existing live controls remain available.
	lab.vessel_view_pins.clear();lab.link_view_pins.clear();lab.set_layer(0)
	enabled=true;started=Time.get_ticks_msec();sync_meshes();status.text="RTX · Ray tracing starting (F9)";print("LAB_RT_HARDWARE true")

func add_softbox(p:Vector3,size:Vector3,tint:Color,energy:float):
	var m=StandardMaterial3D.new();m.albedo_color=tint;m.emission_enabled=true;m.emission=tint;m.emission_energy_multiplier=energy;m.roughness=.55
	var mesh=BoxMesh.new();mesh.size=size;var box=MeshInstance3D.new();box.mesh=mesh;box.material_override=m;box.position=p;box.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lab.add_child(box)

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
	# Notebook and hotplate screen are intentionally raster overlays. Their
	# former alpha test put them in the opaque frame overwritten by RT;
	# moving them to the normal transparent pass restores their live textures.
	for item in lab.find_children("*","Sprite3D",true,false):
		var sprite=item as Sprite3D
		if sprite.alpha_cut==SpriteBase3D.ALPHA_CUT_DISCARD:
			if not sprite_changes.has(sprite.get_instance_id()):sprite_changes[sprite.get_instance_id()]=[weakref(sprite),sprite.alpha_cut,sprite.render_priority]
			sprite.alpha_cut=SpriteBase3D.ALPHA_CUT_DISABLED;sprite.render_priority=5
	for id in sprite_changes.keys():
		if sprite_changes[id][0].get_ref()==null:sprite_changes.erase(id)

# Bound ray count by actual window resolution; adjust slowly with GPU time.
func update_resolution(force=false):
	var size=get_window().size;var area=maxf(1.,float(size.x)*float(size.y))
	var cap=clampf(sqrt(2073600./area),.35,1.)
	var wanted=minf(cap,.90)
	if not force and size==last_window:
		wanted=last_scale
		if gpu_average>19. or (gpu_average>12. and Engine.get_frames_per_second()<45):wanted=maxf(.35,last_scale*.90)
		elif gpu_average>0. and gpu_average<12.5 and Engine.get_frames_per_second()>55:wanted=minf(cap,last_scale+.075)
	wanted=clampf(snappedf(wanted,.025),.35,1.)
	if force or size!=last_window or absf(wanted-last_scale)>.018:
		last_scale=wanted;last_window=size;get_viewport().scaling_3d_scale=wanted;print("LAB_RT_SCALE ",wanted," window=",size)

func toggle():
	if effect==null:return
	enabled=not enabled;effect.enabled=enabled
	if enabled:
		sync_meshes();environment.environment.tonemap_exposure=.88;update_resolution(true)
	else:
		for data in changed.values():
			var node=data[0].get_ref()
			if is_instance_valid(node):node.layers=data[1]
		changed.clear()
		for data in sprite_changes.values():
			var sprite=data[0].get_ref()
			if is_instance_valid(sprite):sprite.alpha_cut=data[1];sprite.render_priority=data[2]
		sprite_changes.clear();get_viewport().scaling_3d_scale=1.;environment.environment.tonemap_exposure=baseline_exposure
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
	var gpu=float(stats.get("gpu_ms",0.))
	if gpu>0.:gpu_average=lerpf(gpu_average,gpu,.3) if gpu_average>0. else gpu
	scale_tick+=.5
	if scale_tick>=2.0:scale_tick=0.;update_resolution()
	status.text="RTX · %.0f%% · %.1f ms GPU · F9"%[last_scale*100.,gpu_average] if gpu>0. else "RTX · Ray tracing starting (F9)"
	if not stats.is_empty() and Time.get_ticks_msec()-last_report>3000:
		last_report=Time.get_ticks_msec();print("LAB_RT_STATS ",stats," fps=",Engine.get_frames_per_second()," scale=",last_scale)
