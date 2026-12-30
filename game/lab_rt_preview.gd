extends Node
## An isolated, experimental desktop compositor. The original simulation and
## all view plumbing keep their shader materials as live data providers.
const RT=preload("res://addons/True_Ray_Tracing/RayTracing.gd")
const PT_DENOISE=preload("res://lab_pt_denoise.gd")
const PT_IMMERSION=preload("res://lab_pt_immersion.gd")
const VESSEL_GEOM=preload("res://vessel_geometry.gd")
const PT_RENDER_STATE=preload("res://lab_pt_atlas.gd")
const NVIDIA_PT=preload("res://lab_nvidia_pt.gd")
var native_pt
var pt_profile=false
var legacy_dlss:OptionButton
var legacy_dlss_status:Label
var fallback_denoiser
var immersion_effect
var immersion_vessel=-1
var fallback_compositor:Compositor
var pt_mode:OptionButton
var raster_resolution_control:OptionButton
var raster_aa_control:OptionButton
var pt_dlss:OptionButton
var pt_bounce:OptionButton
var pt_personal:OptionButton
var applying_personal=false
var pt_bounce_override=-1
# Candidate settings, overwritten only after actual active 2K measurements.
const PERSONAL_PRESETS=[[0,5,4,true],[0,3,4,true],[0,1,6,true],[4,7,8,true]]
var pt_rr:CheckButton
var pt_status:Label
var pt_active=false
var pt_ready=false
var warmup_layer:CanvasLayer
var warmup_text:Label
var warmup_started=0
var warmup_clean_frames=0
var warmup_saved_pause=false
var warmup_cancel:Button
var warmup_visible=false
var warmup_seen_pending=false
var warmup_peak=0
var warmup_last_job_signature=""
var warmup_evidence_saved=false
var warmup_progress:ProgressBar
var benchmark_requested=false
var recommended_2k=false
var benchmark_finished=false
var benchmark_running=false
var benchmark_cancel_requested=false
var pt_last_report=0
var last_history_camera:Camera3D
var last_history_transform=Transform3D.IDENTITY
var last_history_fov=0.
var last_history_lamp_on=true
var last_history_daylight=0.
var last_history_lamp_aim=Vector3.ZERO
var history_initialized=false
var effect:RayTracingCompositorEffect
var environment:WorldEnvironment
var lab:Node3D
var enabled=false
var changed:Dictionary={}
var sprite_changes:Dictionary={}
var sprite_pending:Dictionary={}
var status:Label
var rt_switch:CheckButton
var sample_tick=0.
var started=0
var failure_logged=false
var gpu_average=0.
var scale_tick=0.
var last_scale=1.
var last_window=Vector2i.ZERO
var baseline_exposure=1.
var exposure_choice=.64
var raster_exposure=.64
var pt_exposure=.92
var exposure_control:HSlider
var exposure_readout:Label
var hdr_status:Label
var hdr_toggle:CheckButton
var light_settings:Array=[]
var last_report=0
var quality_index=1
var resolution_choice=1.0
var automatic_resolution=true
var resolution_cooldown=0.
var fast_enough_time=0.
const RT_GPU_TARGET_MS=13.5
const RT_INITIAL_PIXEL_BUDGET=1450000.
var raster_msaa=Viewport.MSAA_2X
var settings_panel:PanelContainer
var quality_control:OptionButton
var quality_description:Label
var settings_enabled:CheckButton


func build(owner:Node3D,env:WorldEnvironment):
	lab=owner;environment=env
	if is_instance_valid(LabShell.solver_settings_button):LabShell.solver_settings_button.hide()
	native_pt=NVIDIA_PT.new();native_pt.probe(env.environment,get_viewport(),RT.hardware_supported())
	pt_profile=PT_RENDER_STATE.active()
	benchmark_requested=pt_profile and "--pt-benchmark" in OS.get_cmdline_user_args()
	recommended_2k=pt_profile and (PT_RENDER_STATE.installed_desktop() or "--pt-recommended-2k" in OS.get_cmdline_user_args() or get_window().mode==Window.MODE_FULLSCREEN) and not "--pt-matrix" in OS.get_cmdline_user_args()
	if recommended_2k:get_window().content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	if pt_profile or native_pt.api_available:quality_index=PERSONAL_PRESETS[1][0] if recommended_2k else (1 if benchmark_requested else 0)
	var overlay=CanvasLayer.new();overlay.layer=20;add_child(overlay)
	status=Label.new();status.position=Vector2(12.,60.);status.add_theme_font_size_override("font_size",14);status.add_theme_color_override("font_color",Color("e3eefa"));status.add_theme_color_override("font_outline_color",Color("152027"));status.add_theme_constant_override("outline_size",6);status.mouse_filter=Control.MOUSE_FILTER_IGNORE;overlay.add_child(status);status.hide() # Fold status into the passive unified diagnostics HUD.
	rt_switch=CheckButton.new();rt_switch.text="Path tracing" if pt_profile else "Ray tracing";rt_switch.position=Vector2(205.,12.);rt_switch.add_theme_font_size_override("font_size",16);rt_switch.add_theme_color_override("font_color",Color("e3eefa"));overlay.add_child(rt_switch);rt_switch.set_pressed_no_signal(not pt_profile);rt_switch.toggled.connect(func(_value:bool):toggle())
	build_graphics_settings(overlay)
	if pt_profile:
		# Native PT profile loads atlas-backed shaders. Legacy optics are in
		# the separate default startup profile, which uses 3D fields.
		print("LAB_PT_FORK_NATIVE_PROFILE")
		rt_switch.disabled=not native_pt.supported
		baseline_exposure=environment.environment.tonemap_exposure
		environment.environment.tonemap_exposure=exposure_choice
		get_viewport().scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR
		get_viewport().msaa_3d=raster_msaa
		native_pt.deactivate()
		lab.vessel_view_pins.clear();lab.link_view_pins.clear();lab.set_layer(0)
		if native_pt.supported and (PT_RENDER_STATE.installed_desktop() or "--nvidia-pt-preview" in OS.get_cmdline_user_args()):set_native_pt(true)
		if benchmark_requested:run_pt_benchmark.call_deferred()
		if "--renderer-handoff-smoke" in OS.get_cmdline_user_args():renderer_handoff_smoke.call_deferred()
		if "--nvidia-pt-smoke" in OS.get_cmdline_user_args():native_pt_smoke.call_deferred()
		return
	if native_pt.api_available:native_pt.deactivate()
	if not RT.hardware_supported() or PT_RENDER_STATE.profile()=="raster":
		rt_switch.set_pressed_no_signal(false);rt_switch.disabled=true;quality_control.disabled=true;status.text="Raster graphics | hardware RT not selected or unavailable";print("LAB_RT_RASTER_FALLBACK");return
	# Full hardware pass (not just raster shadows) with bounded desktop cost.
	effect=RT.new();effect.hybrid_mode=false;effect.hybrid_interleave=false;effect.samples_per_frame=4;effect.max_reflection_bounces=10;effect.max_accumulated_samples=24;effect.live_stable_sampling=true
	effect.denoiser_enabled=true;effect.denoiser_strength=.68;effect.temporal_accumulation=true
	# Deterministic dielectric rays and one-trace specular instead of noisy
	# diffuse path tracing. Real glass reflection and refraction are retained.
	effect.global_illumination=false;effect.gi_intensity=0.;effect.glossy_reflections=false;effect.frosted_glass=false;effect.soft_shadow_radius=.075;effect.ambient_strength=.12
	effect.sync_world_environment=false;effect.sky_color=Color(.095,.075,.052);effect.sky_horizon_color=Color(.11,.082,.054);effect.sky_ground_color=Color(.065,.052,.040)
	var compositor=Compositor.new();compositor.compositor_effects=[effect];env.compositor=compositor
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED;get_viewport().scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR;get_viewport().fsr_sharpness=.15
	baseline_exposure=environment.environment.tonemap_exposure;print("LAB_HDR_INITIAL requested=",get_window().hdr_output_requested," active=",DisplayServer.window_is_hdr_output_enabled());get_window().hdr_output_requested=false;environment.environment.tonemap_exposure=exposure_choice;update_hdr_status()
	apply_quality(quality_index)
	update_resolution(true)
	# Set to normal optical presentation; existing live controls remain available.
	lab.vessel_view_pins.clear();lab.link_view_pins.clear();lab.set_layer(0)
	enabled=true;started=Time.get_ticks_msec();sync_meshes();status.text="RTX · Ray tracing starting (F9)";print("LAB_RT_HARDWARE true")
	if native_pt.dlss_supported:apply_legacy_dlss()
	if "--nvidia-pt-smoke" in OS.get_cmdline_user_args():native_pt_smoke.call_deferred()

func add_softbox(p:Vector3,size:Vector3,tint:Color,energy:float):
	var m=StandardMaterial3D.new();m.albedo_color=tint;m.emission_enabled=true;m.emission=tint;m.emission_energy_multiplier=energy;m.roughness=.55
	var mesh=BoxMesh.new();mesh.size=size;var box=MeshInstance3D.new();box.mesh=mesh;box.material_override=m;box.position=p;box.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lab.add_child(box)

func is_dielectric(node:GeometryInstance3D)->bool:
	if node.material_override is BaseMaterial3D and (node.material_override.has_meta("rt_crystal_ior") or node.material_override.has_meta("rt_gas_diagnostic")):return true
	if not node.material_override is ShaderMaterial:return false
	var sm=node.material_override as ShaderMaterial
	if sm.shader==null:return false
	var path=sm.shader.resource_path
	return path.contains("lab_glass") or path.ends_with("sandbox_liquid.gdshader") or path.ends_with("surface_temperature.gdshader") or (path.ends_with("lab_tube_contents.gdshader") and not bool(sm.get_shader_parameter("is_vapor")))

func sync_meshes():
	if not enabled:return
	for n in lab.nodes.values():n["phase_fx"].set_rt_enabled(true)
	var renderables:Array=lab.find_children("*","MeshInstance3D",true,false)
	renderables.append_array(lab.find_children("*","MultiMeshInstance3D",true,false))
	for item in renderables:
		var node=item as GeometryInstance3D
		if not is_dielectric(node):continue
		if not changed.has(node.get_instance_id()):changed[node.get_instance_id()]=[weakref(node),node.layers]
		# The compositor scans geometry independent of camera cull layers. Avoid
		# drawing the old screen-space glass again after the ray-traced frame.
		node.layers=0
	for id in changed.keys():
		var tracked=changed[id][0].get_ref()
		if tracked==null:changed.erase(id)
		elif not is_dielectric(tracked):tracked.layers=changed[id][1];changed.erase(id)
	# Physical labels participate in ray traversal, unlike UI overlays.
	for item in lab.find_children("*","Sprite3D",true,false):
		var sprite=item as Sprite3D
		if sprite.alpha_cut==SpriteBase3D.ALPHA_CUT_DISCARD and sprite.texture!=null:
			sync_physical_sprite(sprite)
	for id in sprite_changes.keys():
		if sprite_changes[id].sprite.get_ref()==null:sprite_changes.erase(id)

func sync_physical_sprite(sprite:Sprite3D):
	var id=sprite.get_instance_id();var revision=int(sprite.get_meta("rt_revision",0))
	var existing:Dictionary=sprite_changes.get(id,{})
	var source=sprite.texture
	var sz=Vector2(source.get_size())
	if sz.x<1. or sz.y<1.:return
	if not existing.is_empty() and existing.revision==revision and existing.size==sz:return
	if source is ViewportTexture:
		if sprite_pending.has(id):return
		sprite_pending[id]=true
		await RenderingServer.frame_post_draw
		sprite_pending.erase(id)
		if not enabled or not is_instance_valid(sprite):return
		revision=int(sprite.get_meta("rt_revision",0))
		existing=sprite_changes.get(id,{})
		source=sprite.texture
		sz=Vector2(source.get_size())
	# Read back only an updated physical label, never once per ray or frame.
	var image=source.get_image()
	if image==null or image.is_empty():return
	# Viewport texture allocation can initially return all-zero pixels.
	# Do not replace a readable face with an unrendered/black capture.
	if source is ViewportTexture:
		var usable=false
		for xx in [0.16,.5,.84]:
			for yy in [.16,.5,.84]:
				var c=image.get_pixel(clampi(int(sz.x*xx),0,image.get_width()-1),clampi(int(sz.y*yy),0,image.get_height()-1))
				if c.a>.05 and maxf(c.r,maxf(c.g,c.b))>.025:usable=true
		if not usable:return
	if existing.is_empty():
		var mat=StandardMaterial3D.new();mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR;mat.alpha_scissor_threshold=.43
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED;mat.roughness=.76;mat.metallic=0.
		var mesh=QuadMesh.new();mesh.size=sz*sprite.pixel_size
		var proxy=MeshInstance3D.new();proxy.mesh=mesh;proxy.material_override=mat;proxy.layers=0;proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sprite.add_child(proxy)
		var tex=ImageTexture.create_from_image(image);mat.albedo_texture=tex
		existing={"sprite":weakref(sprite),"layers":sprite.layers,"proxy":proxy,"texture":tex,"size":sz,"revision":revision}
		sprite_changes[id]=existing
	else:
		var tex:ImageTexture=existing.texture
		if existing.size!=sz:tex.set_image(image);existing.proxy.mesh.size=sz*sprite.pixel_size
		else:tex.update(image)
		existing.size=sz;existing.revision=revision
		if effect!=null:effect._on_texture_changed(tex.get_rid().get_id())
	sprite.layers=0
	existing.proxy.visible=true

# Keep the selected material and ray depth; regulate ray count through the
# internal render size, leaving the full-resolution UI and FSR output.
func update_resolution(force=false):
	if is_instance_valid(legacy_dlss) and native_pt.mode>0:
		if native_pt.requested_mode==4 and native_pt.auto_mode()!=native_pt.mode:apply_legacy_dlss()
		return
	var size=get_window().size;var area=maxf(1.,float(size.x)*float(size.y))
	var resized=size!=last_window
	var wanted=resolution_choice
	if automatic_resolution:
		var cap=clampf(sqrt(RT_INITIAL_PIXEL_BUDGET/area),.45,1.)
		wanted=cap if resized or force else last_scale
		if not resized and not force and resolution_cooldown<=0. and gpu_average>0.:
			if gpu_average>RT_GPU_TARGET_MS*1.16:
				wanted=last_scale*clampf(sqrt(RT_GPU_TARGET_MS/gpu_average),.78,.96)
				fast_enough_time=0.
			elif fast_enough_time>=6.:
				wanted=minf(1.,last_scale+.05);fast_enough_time=0.
		wanted=clampf(snappedf(wanted,.025),.45,1.)
	else:
		wanted=clampf(resolution_choice,.45,1.)
	if force or resized or absf(wanted-last_scale)>.018:
		last_scale=wanted;last_window=size;get_viewport().scaling_3d_scale=wanted
		resolution_cooldown=2.5;gpu_average=0.;fast_enough_time=0.
		print("LAB_RT_SCALE ",wanted," window=",size," auto=",automatic_resolution)

func toggle():
	if pt_profile:
		set_native_pt(not pt_active)
		return
	if effect==null:return
	enabled=not enabled;effect.enabled=enabled;rt_switch.set_pressed_no_signal(enabled)
	if is_instance_valid(settings_enabled):settings_enabled.set_pressed_no_signal(enabled)
	if enabled:
		get_viewport().msaa_3d=Viewport.MSAA_DISABLED;sync_meshes();environment.environment.tonemap_exposure=exposure_choice;update_resolution(true)
	else:
		for n in lab.nodes.values():n["phase_fx"].set_rt_enabled(false)
		for data in changed.values():
			var node=data[0].get_ref()
			if is_instance_valid(node):node.layers=data[1]
		changed.clear()
		for data in sprite_changes.values():
			var sprite=data.sprite.get_ref()
			if is_instance_valid(sprite):
				sprite.layers=int(data.layers)
				if is_instance_valid(data.proxy):data.proxy.queue_free()
		sprite_changes.clear();get_viewport().msaa_3d=raster_msaa;get_viewport().scaling_3d_scale=resolution_choice;environment.environment.tonemap_exposure=exposure_choice
		if native_pt.dlss_supported:apply_legacy_dlss()
	status.text="RTX · Ray tracing (F9)" if enabled else "Raster · comparison (F9)"

func _input(event):
	if warmup_visible:return
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE and is_instance_valid(settings_panel) and settings_panel.visible:
		settings_panel.hide();get_viewport().set_input_as_handled();return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F9:
		toggle();get_viewport().set_input_as_handled()

func _process(delta:float):
	if pt_active or (is_instance_valid(legacy_dlss) and native_pt.mode>0):track_history_discontinuity()
	if pt_active:
		update_camera_medium()
		update_warmup()
		update_native_pt_status()
		return
	if effect==null:return
	sample_tick+=delta
	if sample_tick<.5:return
	sample_tick=0.
	update_hdr_status()
	if is_instance_valid(legacy_dlss_status):legacy_dlss_status.text=native_pt.effective_dlss_label()+" (SR; glass motion guides limited)"
	if not enabled:return
	if Time.get_ticks_msec()-started>2000 and effect._init_attempted and not effect.rt_supported:
		if not failure_logged:print("LAB_RT_FAILED; reverting to raster");failure_logged=true
		toggle();status.text="RT initialization failed · raster fallback";return
	sync_meshes()
	var stats:Dictionary=effect.stats
	var gpu=float(stats.get("gpu_ms",0.))
	if gpu>0.:gpu_average=lerpf(gpu_average,gpu,.3) if gpu_average>0. else gpu
	resolution_cooldown=maxf(0.,resolution_cooldown-.5)
	if gpu_average>0. and gpu_average<RT_GPU_TARGET_MS*.76:fast_enough_time+=.5
	else:fast_enough_time=0.
	scale_tick+=.5
	if scale_tick>=2.0:scale_tick=0.;update_resolution()
	status.text="RTX · %.0f%% · %.1f ms GPU · F9"%[last_scale*100.,gpu_average] if gpu>0. else "RTX · Ray tracing starting (F9)"
	if not stats.is_empty() and Time.get_ticks_msec()-last_report>3000:
		last_report=Time.get_ticks_msec();print("LAB_RT_STATS ",stats," fps=",Engine.get_frames_per_second()," scale=",last_scale," ",native_pt.effective_dlss_label() if is_instance_valid(legacy_dlss) else "")

func track_history_discontinuity():
	var camera=get_viewport().get_camera_3d()
	if camera==null:return
	var pose=camera.global_transform
	var room=lab.get_node_or_null("Laboratory room")
	var lamp=room.desk_lamp if is_instance_valid(room) else null
	var lamp_on=lamp.enabled if is_instance_valid(lamp) else true
	var lamp_aim=lamp.aim if is_instance_valid(lamp) else Vector3.ZERO
	var daylight=room.daylight_lamp if is_instance_valid(room) else null
	var daylight_output=float(daylight.brightness) if is_instance_valid(daylight) else 0.
	# Ordinary camera and lamp motion uses RR's temporal reprojection. Reset
	# only camera cuts, lens jumps or abrupt light switches/large pose jumps.
	var reset=history_initialized and (last_history_camera!=camera or pose.origin.distance_to(last_history_transform.origin)>3.5 or pose.basis.z.dot(last_history_transform.basis.z)<.80 or absf(camera.fov-last_history_fov)>9. or lamp_on!=last_history_lamp_on or (lamp_on and lamp_aim.dot(last_history_lamp_aim)<.72) or absf(daylight_output-last_history_daylight)>.32)
	if reset:
		if native_pt.telemetry_available:native_pt.streamline.call("reset_runtime_dlss_status")
		if fallback_denoiser!=null:fallback_denoiser.reset_history()
		print("LAB_PT_HISTORY_RESET camera/light discontinuity")
	last_history_camera=camera;last_history_transform=pose;last_history_fov=camera.fov;last_history_lamp_on=lamp_on;last_history_lamp_aim=lamp_aim;last_history_daylight=daylight_output;history_initialized=true

func diagnostics()->Dictionary:
	if pt_active:return {"mode":"PT" if pt_ready else "PT pending","gpu_ms":0.}
	return {"mode":"RTX" if enabled else "Raster","gpu_ms":gpu_average if enabled else 0.}

func build_graphics_settings(overlay:CanvasLayer):
	var gear=Button.new();gear.text="Settings";gear.tooltip_text="Graphics settings";gear.position=Vector2(385.,12.);gear.custom_minimum_size=Vector2(44.,36.);gear.add_theme_font_size_override("font_size",22);overlay.add_child(gear)
	settings_panel=PanelContainer.new();settings_panel.custom_minimum_size=Vector2(440.,450.);settings_panel.mouse_filter=Control.MOUSE_FILTER_STOP;settings_panel.z_index=10;overlay.add_child(settings_panel)
	var style=StyleBoxFlat.new();style.bg_color=Color("19252c");style.border_color=Color("52737d");style.set_border_width_all(1);style.set_corner_radius_all(12);style.content_margin_left=22.;style.content_margin_right=22.;style.content_margin_top=20.;style.content_margin_bottom=20.;settings_panel.add_theme_stylebox_override("panel",style)
	var settings_scroll=ScrollContainer.new();settings_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;settings_scroll.custom_minimum_size=Vector2(410.,minf(605.,get_viewport().get_visible_rect().size.y-110.));settings_panel.add_child(settings_scroll)
	var col=VBoxContainer.new();col.size_flags_horizontal=Control.SIZE_EXPAND_FILL;col.add_theme_constant_override("separation",10);settings_scroll.add_child(col)
	var header=HBoxContainer.new();col.add_child(header)
	var title=Label.new();title.text="Settings";title.add_theme_font_size_override("font_size",23);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(title)
	var close=Button.new();close.text="X";header.add_child(close);close.pressed.connect(func():settings_panel.hide())
	if not pt_profile:
		settings_enabled=CheckButton.new();settings_enabled.text="Hardware ray tracing";settings_enabled.set_pressed_no_signal(true);col.add_child(settings_enabled);settings_enabled.toggled.connect(func(v):
			if effect!=null and enabled!=v:toggle()
		)
	LabShell.add_compute_setting(col)
	if pt_profile:build_native_pt_settings(col)
	elif native_pt.api_available:build_legacy_dlss_settings(col)
	if PT_RENDER_STATE.installed_desktop():build_profile_switch(col)
	quality_control=OptionButton.new()
	var quality_labels=["Interactive - 1 spp", "Balanced - 2 spp", "High - 3 spp", "Ultra - 4 spp", "Studio - 8 spp", "Experimental - 16 spp (GPU watchdog risk)"] if pt_profile else ["Fast - 2 rays", "Balanced - 4 rays", "High - 6 rays", "Ultra - 8 rays"]
	for label in quality_labels:quality_control.add_item(label)
	quality_control.select(quality_index);graphics_row(col,"PT quality" if pt_profile else "RTX quality",quality_control);quality_control.item_selected.connect(request_quality)
	quality_control.disabled=pt_profile
	quality_description=Label.new();quality_description.text="Path tracing quality is available in PT mode." if pt_profile else "Balanced: clear glass, soft shadows, stable motion.";quality_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;quality_description.custom_minimum_size.x=390.;col.add_child(quality_description)
	var resolution=OptionButton.new();for label in ["Auto - GPU budget", "100% - Native", "85% - Performance", "70% - Fast", "55% - Fastest"]:resolution.add_item(label)
	raster_resolution_control=resolution;resolution.select(0);graphics_row(col,"Raster resolution" if pt_profile else "Render resolution",resolution);resolution.item_selected.connect(func(i):
		automatic_resolution=i==0
		resolution_choice=[1.,1.,.85,.70,.55][i]
		if pt_active or (is_instance_valid(legacy_dlss) and native_pt.mode>0):return
		if enabled:update_resolution(true)
		else:get_viewport().scaling_3d_scale=resolution_choice
	)
	var aa=OptionButton.new();for label in ["Off", "2× MSAA", "4× MSAA"]:aa.add_item(label)
	raster_aa_control=aa;aa.select(1);graphics_row(col,"Raster antialiasing",aa);aa.item_selected.connect(func(i):
		raster_msaa=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][i]
		if not enabled and not pt_active:get_viewport().msaa_3d=raster_msaa
	)
	hdr_toggle=CheckButton.new();hdr_toggle.text="HDR display output";hdr_toggle.set_pressed_no_signal(false);col.add_child(hdr_toggle)
	hdr_toggle.disabled=not DisplayServer.has_feature(DisplayServer.FEATURE_HDR_OUTPUT)
	hdr_toggle.toggled.connect(func(on):
		get_window().hdr_output_requested=on
		update_hdr_status()
	)
	hdr_status=Label.new();hdr_status.add_theme_font_size_override("font_size",12);hdr_status.add_theme_color_override("font_color",Color("9fb8c0"));col.add_child(hdr_status)
	update_hdr_status()
	var exposure_row=HBoxContainer.new();col.add_child(exposure_row)
	var exposure_label=Label.new();exposure_label.text="Exposure";exposure_row.add_child(exposure_label)
	var slider=HSlider.new();exposure_control=slider;slider.min_value=.30;slider.max_value=3.0 if pt_profile else 1.25;slider.step=.025;slider.value=exposure_choice;slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;exposure_row.add_child(slider)
	var value=Label.new();exposure_readout=value;value.text="%.2f"%exposure_choice;exposure_row.add_child(value)
	slider.value_changed.connect(func(v):
		exposure_choice=v;value.text="%.2f"%v
		if pt_profile:
			if pt_active:pt_exposure=v
			else:raster_exposure=v
		if environment!=null:environment.environment.tonemap_exposure=v
	)
	var hint=Label.new();hint.text="F9 switches Raster / Path tracing. Legacy optics use the default startup profile." if pt_profile else "Changes apply immediately. F9 toggles RTX.";hint.add_theme_color_override("font_color",Color("9fb8c0"));col.add_child(hint)
	settings_panel.hide();gear.pressed.connect(func():
		settings_panel.visible=not settings_panel.visible
		if settings_panel.visible:settings_panel.position=(get_viewport().get_visible_rect().size-settings_panel.size)*.5
	)

func update_hdr_status():
	if hdr_status==null:return
	var active=DisplayServer.window_is_hdr_output_enabled()
	hdr_status.text="HDR active" if active else ("SDR (HDR unavailable on this display/driver)" if hdr_toggle.disabled or get_window().hdr_output_requested else "SDR active")

func graphics_row(col:VBoxContainer,label:String,control:Control):
	var row=HBoxContainer.new();col.add_child(row);var l=Label.new();l.text=label;l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(l);row.add_child(control)

func request_quality(index:int):
	if not pt_profile or index!=5:apply_quality(index);return
	quality_control.select(quality_index)
	var confirm=ConfirmationDialog.new();confirm.title="Experimental heavy path tracing";confirm.dialog_text="16 samples per pixel can exceed the GPU watchdog at high resolution, especially with complex glass. Windows may reset the renderer. The studio preset is the highest validated interactive configuration. Continue with 16 samples at your own risk?"
	confirm.confirmed.connect(func():quality_control.select(5);apply_quality(5);confirm.queue_free())
	confirm.canceled.connect(confirm.queue_free);add_child(confirm);confirm.popup_centered()

func apply_quality(index:int):
	quality_index=clampi(index,0,5 if pt_profile else 3)
	if pt_profile:mark_manual()
	if pt_active:
		apply_native_pt_quality()
		return
	if effect==null:return
	effect.samples_per_frame=[2,4,6,8][quality_index]
	effect.max_reflection_bounces=[8,10,12,12][quality_index]
	effect.live_shadow_samples=2 if quality_index==3 else 1
	effect.glossy_reflections=quality_index>=2;effect.frosted_glass=quality_index>=2
	effect.soft_shadow_radius=[.055,.075,.08,.085][quality_index]
	effect.denoiser_strength=[.64,.62,.65,.68][quality_index]
	if is_instance_valid(quality_description):quality_description.text=["Fast: crisp optics, lowest ray cost.","Balanced: clear glass, soft shadows, stable motion.","High: rough reflections and softer shadows.","Ultra: sixteen key-light shadow samples; expensive close-up."][quality_index]
	print("LAB_RT_QUALITY ",quality_index," spp=",effect.samples_per_frame," shadow_samples=",effect.live_shadow_samples)


func build_legacy_dlss_settings(col:VBoxContainer):
	legacy_dlss=OptionButton.new()
	populate_dlss_choices(legacy_dlss,false)
	select_dlss(legacy_dlss,4 if native_pt.dlss_supported else 0);legacy_dlss.disabled=not native_pt.dlss_supported
	graphics_row(col,"DLSS Super Resolution",legacy_dlss)
	legacy_dlss.item_selected.connect(func(_i):apply_legacy_dlss())
	legacy_dlss_status=Label.new();legacy_dlss_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;legacy_dlss_status.custom_minimum_size.x=390.;col.add_child(legacy_dlss_status)
	var note=Label.new();note.text="Classic RTX optical refraction; DLSS SR on supported hardware. Ray Reconstruction belongs to native PT only.";note.custom_minimum_size.x=390.;note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(note)

func _exit_tree():
	if is_instance_valid(LabShell.solver_settings_button):LabShell.solver_settings_button.show()

func build_profile_switch(col:VBoxContainer):
	var credit=Label.new();credit.text="Graphics technology: NVIDIA DLSS Super Resolution / Ray Reconstruction on supported hardware. NVIDIA, RTX and DLSS are trademarks of NVIDIA Corporation.";credit.custom_minimum_size.x=390.;credit.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;credit.add_theme_font_size_override("font_size",12);col.add_child(credit)
	var label=Label.new();label.text="Renderer profile (restarts and restores current experiment)";label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(label)
	var current=PT_RENDER_STATE.profile()
	if is_instance_valid(LabShell.solver_settings_dialog):
		var solver=Button.new();solver.text="Simulation settings";col.add_child(solver);solver.pressed.connect(func():settings_panel.hide();LabShell.solver_settings_dialog.popup_centered())
	var can_trial=current=="raster" and PT_RENDER_STATE.installed_desktop()
	for pair in [["native","Native path tracing + RR"],["legacy","Classic hardware RTX + SR"],["raster","Safe raster renderer"]]:
		var b=Button.new();b.text=pair[1]+(" (current)" if current==pair[0] else "");b.disabled=current==pair[0] or (pair[0]=="native" and not PT_RENDER_STATE.prefer_native_supported() and not can_trial) or (pair[0]=="legacy" and not PT_RENDER_STATE.hardware_rt() and not can_trial);col.add_child(b)
		b.pressed.connect(switch_renderer_profile.bind(pair[0]))

func switch_renderer_profile(mode:String):
	if benchmark_running or warmup_visible:return
	var file=FileAccess.open("user://renderer-resume.json",FileAccess.WRITE)
	if file==null:lab.message("Could not save your experiment before restart.");return
	var scene:Dictionary=lab.capture_experiment_scene()
	scene["renderer_handoff"]={"paused":lab.paused,"rate":lab.rate,"pivot":[lab.pivot.x,lab.pivot.y,lab.pivot.z],"zoom":lab.zoom,"yaw":lab.yaw,"pitch":lab.pitch}
	file.store_string(JSON.stringify(scene,"",true,true));file.close()
	print("LAB_RENDERER_HANDOFF_SAVE mode=",mode," vessels=",lab.nodes.size()," paused=",lab.paused," rate=",lab.rate)
	var cfg=ConfigFile.new();cfg.load("user://renderer-profile.cfg");cfg.set_value("renderer","mode",mode)
	if cfg.save("user://renderer-profile.cfg")!=OK:lab.message("Could not save renderer preference.");return
	# Default device selection may fall back on unsupported hardware; only
	# explicitly choose compatibility when the user requests Safe Raster.
	var args=PackedStringArray()
	if mode=="raster":args.append_array(PackedStringArray(["--rendering-method","gl_compatibility"]))
	if get_window().mode==Window.MODE_FULLSCREEN:args.append("--fullscreen")
	else:args.append_array(PackedStringArray(["--resolution","%dx%d"%[get_window().size.x,get_window().size.y]]))
	args.append_array(PackedStringArray(["--","--renderer-resume"]))
	OS.set_restart_on_exit(true,args);get_tree().quit()

func renderer_handoff_smoke():
	var deadline=Time.get_ticks_msec()+90000
	while warmup_visible and Time.get_ticks_msec()<deadline:await get_tree().process_frame
	if warmup_visible:push_error("LAB_RENDERER_HANDOFF warmup timeout");return
	lab.paused=true;lab.set_rate(3.);switch_renderer_profile("legacy")

func apply_legacy_dlss():
	if not is_instance_valid(legacy_dlss) or not native_pt.dlss_supported:return
	native_pt.configure_sr(legacy_dlss.get_selected_id())
	if native_pt.mode==0:
		if enabled:update_resolution(true)
		else:get_viewport().scaling_3d_scale=resolution_choice
	else:
		last_scale=get_viewport().scaling_3d_scale;get_viewport().msaa_3d=Viewport.MSAA_DISABLED
	if is_instance_valid(raster_resolution_control):raster_resolution_control.disabled=native_pt.mode>0
	print("LAB_LEGACY_DLSS_CONFIG ",native_pt.effective_dlss_label())

func populate_dlss_choices(button:OptionButton,rr:bool):
	button.clear()
	button.add_item("Off - Native",0)
	for id in [1,2,3]:button.add_item(native_pt.DLSS_NAMES[id],id)
	button.add_item("Auto - size-based",4)
	for id in [5,6,7]:
		if native_pt.mode_available(id,rr) or native_pt.mode_available(id,false):button.add_item(native_pt.DLSS_NAMES[id],id)
	refresh_dlss_disabled(button,rr)

func refresh_dlss_disabled(button:OptionButton,rr:bool):
	if not is_instance_valid(button):return
	for i in button.item_count:
		var id=button.get_item_id(i)
		button.set_item_disabled(i,not native_pt.mode_available(id,rr))

func select_dlss(button:OptionButton,id:int):
	var i=button.get_item_index(id)
	if i<0:i=button.get_item_index(2)
	if i>=0:button.select(i)

func mark_manual():
	if not applying_personal and is_instance_valid(pt_personal):pt_personal.select(0)

func set_bounce_override(value:int):
	pt_bounce_override=value
	if is_instance_valid(pt_bounce):
		var i=pt_bounce.get_item_index(value+1)
		if i>=0:pt_bounce.select(i)

func apply_personal_preset(index:int):
	if index<1 or index>4:return
	applying_personal=true
	var cfg:Array=PERSONAL_PRESETS[index-1]
	quality_index=cfg[0];quality_control.select(quality_index);set_bounce_override(cfg[2]);pt_rr.set_pressed_no_signal(cfg[3] and native_pt.rr_supported)
	refresh_dlss_disabled(pt_dlss as OptionButton,pt_rr.button_pressed)
	select_dlss(pt_dlss,cfg[1] if native_pt.mode_available(cfg[1],pt_rr.button_pressed) else (2 if index!=4 else 1))
	if not pt_active:set_native_pt(true)
	else:apply_native_pt_quality()
	applying_personal=false;pt_personal.select(index)

func build_native_pt_settings(col:VBoxContainer):
	pt_mode=OptionButton.new();pt_mode.add_item("Raster");pt_mode.add_item("NVIDIA Path tracing")
	pt_mode.set_item_disabled(1,not native_pt.supported);pt_mode.select(0)
	graphics_row(col,"Renderer",pt_mode);pt_mode.item_selected.connect(func(i):mark_manual();set_native_pt(i==1))
	pt_personal=OptionButton.new()
	for label in ["Manual controls", "Fast · 120 FPS target", "Responsive · 60 FPS target", "Quality · 30 FPS target", "Maximum fidelity"]:pt_personal.add_item(label)
	pt_personal.select(2 if recommended_2k and not benchmark_requested else 0)
	pt_personal.tooltip_text="Personal targets, not guaranteed frame rates. All four use actual GPU path tracing; no frame generation. Manual controls remain available."
	graphics_row(col,"Personal preset",pt_personal);pt_personal.item_selected.connect(apply_personal_preset)
	var demo=Button.new();demo.text="Run cinematic benchmark · 50 s";col.add_child(demo);demo.pressed.connect(func():
		if not benchmark_running and pt_active:run_interactive_cinematic.call_deferred())
	pt_dlss=OptionButton.new();populate_dlss_choices(pt_dlss,native_pt.rr_supported)
	select_dlss(pt_dlss,(PERSONAL_PRESETS[1][1] if recommended_2k else (1 if benchmark_requested else 4)) if native_pt.dlss_supported else 0);pt_dlss.disabled=true
	graphics_row(col,"PT DLSS mode",pt_dlss)
	pt_dlss.item_selected.connect(func(_i):mark_manual();apply_native_pt_quality())
	pt_rr=CheckButton.new();pt_rr.text="DLSS Ray Reconstruction";pt_rr.set_pressed_no_signal(native_pt.rr_supported);pt_rr.disabled=true;col.add_child(pt_rr)
	pt_rr.toggled.connect(func(on):mark_manual();refresh_dlss_disabled(pt_dlss,on);apply_native_pt_quality())
	pt_bounce=OptionButton.new();pt_bounce.add_item("Quality preset default",0)
	for value in range(2,9):pt_bounce.add_item("%d bounces"%value,value+1)
	pt_bounce.select(0);pt_bounce.disabled=true;graphics_row(col,"PT bounce depth",pt_bounce)
	pt_bounce.item_selected.connect(func(_i):mark_manual();pt_bounce_override=pt_bounce.get_selected_id()-1;apply_native_pt_quality())
	pt_status=Label.new();pt_status.custom_minimum_size.x=390.;pt_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;pt_status.add_theme_font_size_override("font_size",12);col.add_child(pt_status)
	pt_status.text="Native PT profile; legacy optics remain available via separate launch." if native_pt.supported else "Path tracing unavailable on this renderer/device."
	settings_panel.custom_minimum_size.y=635.

func build_warmup_overlay():
	if is_instance_valid(warmup_layer):return
	warmup_layer=CanvasLayer.new();warmup_layer.layer=100;add_child(warmup_layer)
	var cover=ColorRect.new();cover.color=Color("142026");cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);cover.mouse_filter=Control.MOUSE_FILTER_STOP;warmup_layer.add_child(cover)
	var center=CenterContainer.new();center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);cover.add_child(center)
	var panel=PanelContainer.new();panel.custom_minimum_size=Vector2(420.,0.);center.add_child(panel)
	var style=StyleBoxFlat.new();style.bg_color=Color("1e2d34");style.border_color=Color("52737d");style.set_border_width_all(1);style.set_corner_radius_all(10);style.content_margin_left=26.;style.content_margin_right=26.;style.content_margin_top=20.;style.content_margin_bottom=20.;panel.add_theme_stylebox_override("panel",style)
	var column=VBoxContainer.new();column.add_theme_constant_override("separation",12);panel.add_child(column)
	var title=Label.new();title.text="Preparing path-traced materials";title.add_theme_font_size_override("font_size",22);title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;column.add_child(title)
	warmup_text=Label.new();warmup_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;warmup_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;warmup_text.custom_minimum_size.x=360.;column.add_child(warmup_text)
	warmup_progress=ProgressBar.new();warmup_progress.custom_minimum_size=Vector2(360.,7.);warmup_progress.show_percentage=false;warmup_progress.max_value=1.;warmup_progress.value=0.;warmup_progress.indeterminate=true;column.add_child(warmup_progress)
	var hint=Label.new();hint.text="Simulation is held at its current state.";hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;hint.add_theme_color_override("font_color",Color("9fb8c0"));column.add_child(hint)
	warmup_cancel=Button.new();warmup_cancel.text="Use Raster instead";column.add_child(warmup_cancel);warmup_cancel.pressed.connect(func():set_native_pt(false))
	warmup_layer.hide()

func start_warmup():
	build_warmup_overlay()
	if not warmup_visible:
		warmup_saved_pause=lab.paused
		lab.render_warmup_hold=true
		lab.paused=true
	warmup_visible=true;warmup_started=Time.get_ticks_msec();warmup_clean_frames=0;warmup_seen_pending=false;warmup_peak=0;warmup_progress.value=0.;warmup_progress.indeterminate=true;pt_ready=false;warmup_last_job_signature="";warmup_evidence_saved=false
	warmup_text.text="Preparing GPU pipeline…";warmup_layer.show()
	if is_instance_valid(settings_panel):settings_panel.hide()
	print("LAB_PT_WARMUP_START paused_before=",warmup_saved_pause)

func end_warmup(reason:String):
	if not warmup_visible:return
	warmup_visible=false;warmup_layer.hide();lab.render_warmup_hold=false;lab.paused=warmup_saved_pause
	print("LAB_PT_WARMUP_END reason=",reason," ms=",Time.get_ticks_msec()-warmup_started," paused_restored=",lab.paused)

func update_warmup():
	if not warmup_visible:return
	var pending=native_pt.pending_surfaces();var count=native_pt.tlas_instances();var elapsed=Time.get_ticks_msec()-warmup_started
	warmup_seen_pending=warmup_seen_pending or pending>0
	warmup_peak=maxi(warmup_peak,pending)
	# Native compiler often links an entire batch together. An animated
	# indeterminate sweep is honest when there is no sub-batch count.
	var completed=maxi(0,warmup_peak-pending)
	warmup_progress.indeterminate=warmup_peak==0 or (completed==0 and pending>0)
	warmup_progress.value=(float(completed)/float(warmup_peak) if warmup_peak>0 else 0.)
	warmup_clean_frames=warmup_clean_frames+1 if pending==0 and count>0 else 0
	# Require several complete submissions, not just the first zero observed
	# before the asynchronous compiler has queued this scene's materials.
	var seconds=float(elapsed)/1000.
	warmup_text.text=("Compiling / linking GPU material batch\n%d of %d observed surfaces pending | %.1fs"%[pending,warmup_peak,seconds]) if pending>0 else (("Preparing acceleration structures | %.1fs"%seconds) if count==0 else ("Validating complete GPU frames | %.1fs"%seconds))
	if native_pt.streamline!=null and native_pt.streamline.has_method("get_rt_compile_progress"):
		var compile:Dictionary=native_pt.streamline.call("get_rt_compile_progress")
		var total=int(compile.get("total",0));var done=int(compile.get("completed",0));var failed=int(compile.get("failed",0));var stage=int(compile.get("stage",0))
		var signature="%d/%d/%d/%d"%[stage,done,total,failed]
		if signature!=warmup_last_job_signature:
			warmup_last_job_signature=signature;print("LAB_PT_COMPILE_PROGRESS stage=",stage," completed=",done," total=",total," failed=",failed," pending_surfaces=",pending," ms=",elapsed)
		if stage in [1,2] and total>0:
			warmup_progress.indeterminate=false;warmup_progress.value=float(done)/float(total)
			warmup_text.text=("Compiling material programs" if stage==1 else "Linking completed material programs")+"\n%d / %d shader builds complete%s | %.1fs\n%d scene surfaces waiting for GPU pipeline"%[done,total," (%d failed)"%failed if failed>0 else "",seconds,pending]
			if not warmup_evidence_saved and "--pt-warmup-evidence" in OS.get_cmdline_user_args() and done>1 and done<total:
				warmup_evidence_saved=true;capture_compile_progress.call_deferred(done,total)
	if warmup_clean_frames>=4 and elapsed>=450:
		end_warmup("complete")
	elif elapsed>=45000:
		warmup_text.text="%d material surfaces remaining | %.1fs\nYou can continue in Raster or keep waiting."%[pending,seconds]

func capture_compile_progress(done:int,total:int):
	await RenderingServer.frame_post_draw
	if not warmup_visible:return
	var image=get_viewport().get_texture().get_image()
	if image!=null and not image.is_empty():
		var path=OS.get_executable_path().get_base_dir().path_join("warmup-real-%d-of-%d.png"%[done,total]);image.save_png(path);print("LAB_PT_WARMUP_IMAGE ",path)

func set_native_pt(on:bool):
	if not pt_profile or on==pt_active:return
	if on and not native_pt.supported:
		if is_instance_valid(pt_mode):pt_mode.select(0)
		rt_switch.set_pressed_no_signal(false)
		return
	pt_active=on;pt_ready=false
	PT_RENDER_STATE.native_render_active=on
	if not on and fallback_denoiser!=null:fallback_denoiser.enabled=false;fallback_denoiser.reset_history()
	if not on and immersion_effect!=null:immersion_effect.set_medium({});immersion_vessel=-1
	if on:raster_exposure=exposure_choice;exposure_choice=pt_exposure
	else:pt_exposure=exposure_choice;exposure_choice=raster_exposure
	if is_instance_valid(exposure_control):exposure_control.set_value_no_signal(exposure_choice)
	if is_instance_valid(exposure_readout):exposure_readout.text="%.2f"%exposure_choice
	environment.environment.tonemap_exposure=exposure_choice
	var room=lab.get_node_or_null("Laboratory room")
	if is_instance_valid(room):room.set_native_pt_lighting(on)
	if on:
		get_viewport().msaa_3d=Viewport.MSAA_DISABLED
		start_warmup();native_pt.activate();apply_native_pt_quality()
	else:
		end_warmup("raster selected")
		native_pt.deactivate()
		get_viewport().scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR
		get_viewport().scaling_3d_scale=resolution_choice
		get_viewport().msaa_3d=raster_msaa
		if is_instance_valid(pt_status):pt_status.text="Raster active. Legacy optics available in the default startup profile."
		if is_instance_valid(quality_description):quality_description.text="Path tracing quality is available in PT mode."
	rt_switch.set_pressed_no_signal(pt_active)
	if is_instance_valid(pt_mode):pt_mode.select(1 if pt_active else 0)
	if is_instance_valid(pt_dlss):pt_dlss.disabled=not pt_active or not native_pt.dlss_supported
	if is_instance_valid(pt_rr):pt_rr.disabled=not pt_active or not native_pt.rr_supported or pt_dlss.get_selected_id()==0
	if is_instance_valid(quality_control):quality_control.disabled=not pt_active
	if is_instance_valid(pt_bounce):pt_bounce.disabled=not pt_active
	if is_instance_valid(raster_resolution_control):raster_resolution_control.disabled=pt_active
	if is_instance_valid(raster_aa_control):raster_aa_control.disabled=pt_active
	print("LAB_PT_REQUEST ",pt_active)

func apply_native_pt_quality():
	if not pt_active:return
	var mode=pt_dlss.get_selected_id() if is_instance_valid(pt_dlss) else 0
	var rr=is_instance_valid(pt_rr) and pt_rr.button_pressed
	if rr and not native_pt.mode_available(mode,true):
		pt_rr.set_pressed_no_signal(false);rr=false;refresh_dlss_disabled(pt_dlss,false)
	var new_rr=rr and native_pt.rr_supported and mode!=0 and native_pt.mode_available(mode,true)
	var wanted_spp=[1,2,3,4,8,16][clampi(quality_index,0,5)]
	var wanted_bounces=[4,4,6,8,8,8][clampi(quality_index,0,5)] if pt_bounce_override<0 else pt_bounce_override
	# Sample/bounce changes share the dynamic quality pipeline in the fork.
	# RR remains a genuinely different shader variant and needs a warm-up.
	if (native_pt.rr_requested!=new_rr or native_pt.spp!=wanted_spp or native_pt.bounces!=wanted_bounces) and not warmup_visible:start_warmup()
	native_pt.configure(quality_index,mode,rr,pt_bounce_override)
	PT_RENDER_STATE.native_detail=clampi(quality_index,0,3)
	PT_RENDER_STATE.native_fast_optics=quality_index==0 and mode==5
	ensure_native_effects();set_fallback_denoiser(not native_pt.rr_requested)
	if is_instance_valid(pt_rr):pt_rr.disabled=not native_pt.rr_supported or mode==0
	if is_instance_valid(quality_description):quality_description.text="Path tracing: %d spp, %d bounces. No frame generation."%[native_pt.spp,native_pt.bounces]
	if is_instance_valid(pt_status):pt_status.text=native_pt.description(false)+fallback_denoise_label()
	print("LAB_PT_CONFIG ",native_pt.description(false))

func update_native_pt_status():
	if Time.get_ticks_msec()-pt_last_report<2000:return
	pt_last_report=Time.get_ticks_msec()
	if native_pt.requested_mode==4 and native_pt.auto_mode()!=native_pt.mode:apply_native_pt_quality()
	var count=native_pt.tlas_instances();pt_ready=count>0 and native_pt.pending_surfaces()==0 and not warmup_visible
	if is_instance_valid(pt_status):pt_status.text=native_pt.description(pt_ready)+fallback_denoise_label()
	print("LAB_PT_STATS requested=true TLAS=",count," pending=",native_pt.pending_surfaces()," warmup=",warmup_visible," fps=",Engine.get_frames_per_second()," ",native_pt.description(pt_ready),fallback_denoise_label())

# Opt-in desktop GPU smoke, never called during normal play. A positive native
# TLAS count is evidence of PT geometry submission, not DLSS image quality.
func native_pt_smoke():
	if not pt_active:
		print("LAB_PT_SMOKE false unsupported")
		get_tree().quit(2)
		return
	var limit=Time.get_ticks_msec()+90000
	while (native_pt.tlas_instances()<=0 or warmup_visible) and Time.get_ticks_msec()<limit:
		await get_tree().create_timer(.2).timeout
	var submitted=native_pt.tlas_instances()
	if submitted>0:
		for i in range(10):await RenderingServer.frame_post_draw
		var image=get_viewport().get_texture().get_image()
		if image!=null and not image.is_empty():image.save_png("user://nvidia-pt-smoke.png")
	var requested_mode=int(native_pt.mode)
	set_native_pt(false)
	await get_tree().process_frame
	var fallback=not enabled and not pt_active and effect==null and not bool(environment.environment.call("is_pathtracing_enabled"))
	print("LAB_PT_SMOKE ",submitted>0 and fallback," TLAS=",submitted," dlss_requested_mode=",requested_mode," restored_raster=",fallback)
	get_tree().quit(0 if submitted>0 and fallback else 2)


func set_fallback_denoiser(on:bool):
	if not on:
		if fallback_denoiser!=null:fallback_denoiser.enabled=false;fallback_denoiser.reset_history()
		return
	ensure_native_effects()
	fallback_denoiser.reset_history();fallback_denoiser.enabled=true

func ensure_native_effects():
	if fallback_denoiser==null:
		fallback_denoiser=PT_DENOISE.new();fallback_denoiser.enabled=false
	if immersion_effect==null:immersion_effect=PT_IMMERSION.new()
	if fallback_compositor==null:
		fallback_compositor=Compositor.new();fallback_compositor.compositor_effects=[immersion_effect,fallback_denoiser];environment.compositor=fallback_compositor

func update_camera_medium():
	if not pt_active:return
	var cam=get_viewport().get_camera_3d()
	if cam==null:return
	var medium:Dictionary={};var id_found=-1
	for id in lab.nodes:
		var n:Dictionary=lab.nodes[id]
		if not n["liquid"].visible or int(n["kind"]) in [4,5]:continue
		var pose:Transform3D=n["root"].global_transform
		if Vector2(pose.origin.x-cam.global_position.x,pose.origin.z-cam.global_position.z).length_squared()>pow(float(n["radius"])*1.1,2.):continue
		var local=pose.affine_inverse()*cam.global_position
		var profile:PackedVector2Array=n["profile"]
		if profile.size()<2:continue
		var bottom=profile[0].x;var top=float(n["level"]);var radius=VESSEL_GEOM.radius_at(profile,local.y)
		if local.y<=bottom+.002 or local.y>=top-.002 or Vector2(local.x,local.z).length()>=radius-.003:continue
		var fm:ShaderMaterial=n["fluid_mat"];var c:Color=fm.get_shader_parameter("base_tint");var scatter=maxf(0.,float(fm.get_shader_parameter("volume_scattering")))
		medium={"center":pose.origin,"bottom":pose.origin.y+bottom,"top":pose.origin.y+top,"radius":radius,"extinction":Vector3(-log(clampf(c.r,.04,1.)),-log(clampf(c.g,.04,1.)),-log(clampf(c.b,.04,1.)))*.55,"tint":Vector3(c.r,c.g,c.b),"scatter":scatter};id_found=id;break
	if id_found>=0:ensure_native_effects()
	var previous=immersion_vessel
	if id_found!=immersion_vessel:
		print("LAB_PT_IMMERSION ","enter" if id_found>=0 else "exit"," vessel=",id_found)
		immersion_vessel=id_found
		if native_pt.telemetry_available:native_pt.streamline.call("reset_runtime_dlss_status")
		if fallback_denoiser!=null:fallback_denoiser.reset_history()
	if immersion_effect!=null and (id_found>=0 or previous>=0):immersion_effect.set_medium(medium)

func fallback_denoise_label()->String:
	if native_pt.rr_requested:return ""
	if fallback_denoiser!=null and fallback_denoiser.dispatched:return " · local temporal+spatial denoise"
	return " · local denoise pending"

func percentile(samples:Array,p:float)->float:
	if samples.is_empty():return -1.
	var sorted=samples.duplicate();sorted.sort();return float(sorted[clampi(int(ceil(p*sorted.size()))-1,0,sorted.size()-1)])

func run_pt_benchmark():
	if not pt_active:return
	var args=OS.get_cmdline_user_args()
	var orbit="--pt-camera-path" in args
	var personal_orbit="--pt-personal-orbit" in args
	var fast_only="--pt-fast-only" in args
	var target_orbit="--pt-target-orbit" in args
	var depth_orbit="--pt-depth-orbit" in args
	var budget_ab="--pt-budget-ab" in args
	var release_matrix="--pt-release-matrix" in args
	var responsive_ab="--pt-responsive-ab" in args
	var presets_test="--pt-preset-matrix" in args or personal_orbit or fast_only or target_orbit or depth_orbit or budget_ab or release_matrix or responsive_ab
	var matrix="--pt-matrix" in args or presets_test
	if matrix or recommended_2k:
		get_window().mode=Window.MODE_FULLSCREEN
		# Use the full physical output rather than the desktop's 16:10 letterbox.
		get_window().content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
		await get_tree().process_frame
		print("LAB_PT_MATRIX_SCREEN physical=",DisplayServer.screen_get_size()," window=",get_window().size)
	warmup_saved_pause=true;lab.paused=true;lab.render_warmup_hold=true
	lab.prepare_native_pt_benchmark()
	var cases=[[2,1,4,true],[2,2,4,true],[2,3,4,true],[1,1,4,true],[1,2,4,true],[1,3,4,true]] if matrix else ([[ [1,2,3,4,8,16][PERSONAL_PRESETS[1][0]],PERSONAL_PRESETS[1][1],PERSONAL_PRESETS[1][2],PERSONAL_PRESETS[1][3] ]] if recommended_2k else [[2,1,4,true]])
	if presets_test:
		native_pt.refresh_mode_support()
		var fast_rr_mode=5 if native_pt.mode_available(5,true) else 3
		var fast_sr_mode=5 if native_pt.mode_available(5,false) else 3
		var max_mode=7 if native_pt.mode_available(7,true) else 1
		cases=[[1,fast_rr_mode,4,true],[1,fast_sr_mode,4,false],[1,fast_rr_mode,3,true],[1,fast_rr_mode,2,true],[1,2,4,true],[1,3,4,true],[2,2,4,true],[2,2,6,true],[2,2,8,true],[16,max_mode,8,true]]
		if personal_orbit:
			cases=[]
			for cfg in PERSONAL_PRESETS:cases.append([[1,2,3,4,8,16][cfg[0]],cfg[1],cfg[2],cfg[3]])
	if fast_only:cases=[[1,5,4,true]]
	if target_orbit:cases=[[1,3,4,true],[2,3,8,true]]
	if depth_orbit:cases=[[1,5,4,true],[1,5,3,true],[1,3,3,true]]
	if budget_ab:cases=[[1,5,4,true,false],[1,5,4,true,true],[2,5,4,true,false],[2,3,6,true,false]]
	if release_matrix:cases=[[1,5,4,true],[1,3,4,true],[2,3,4,true],[2,3,6,true],[8,7,8,true]]
	if responsive_ab:cases=[[1,3,4,true,false],[1,3,4,true,true],[1,1,6,true,false],[8,7,8,true,false]]
	var results:Array=[]
	for entry in cases:
		if presets_test:
			lab.paused=true;start_warmup();lab.prepare_native_pt_benchmark(true)
		if budget_ab or responsive_ab:native_pt.fast_secondary_budget=bool(entry[4])
		quality_index=maxi(0,[1,2,3,4,8,16].find(entry[0]))
		quality_control.select(quality_index);set_bounce_override(entry[2]);pt_rr.set_pressed_no_signal(entry[3]);refresh_dlss_disabled(pt_dlss,entry[3]);select_dlss(pt_dlss,entry[1])
		apply_native_pt_quality()
		var label="%dspp-%s-%db-%s"%[entry[0],native_pt.DLSS_NAMES[entry[1]].replace(" ","-"),entry[2],"RR" if entry[3] else "SR-local"]
		if budget_ab or responsive_ab:label+=("-peels-fast" if entry[4] else "-peels-full")
		var result:Dictionary=await sample_pt_benchmark(label,entry[0],entry[1],entry[2],entry[3],presets_test or ("--pt-bench-live" in args and not matrix),orbit or personal_orbit or target_orbit or depth_orbit or budget_ab or release_matrix or responsive_ab)
		if result.is_empty() or bool(result.get("cancelled",false)):
			lab.paused=false;return
		results.append(result)
		if matrix:print("LAB_PT_MATRIX_RESULT ",JSON.stringify(result))
	benchmark_finished=true
	if matrix and not presets_test:
		# Prefer the most detail; a stable target has both median and p95
		# under the 60 FPS frame budget. Report all candidates regardless.
		var chosen:Dictionary={}
		for idx in [0,1,3,2,4,5]:
			if idx<results.size() and float(results[idx].p95_ms)<=1000./60.:
				chosen=results[idx];break
		if chosen.is_empty():
			for r in results:
				if chosen.is_empty() or float(r.median_fps)>float(chosen.median_fps):chosen=r
		print("LAB_PT_MATRIX_RECOMMENDED ",JSON.stringify(chosen))
	if "--pt-benchmark-quit" in args:get_tree().quit()
	else:lab.paused=false

func run_interactive_cinematic():
	if benchmark_running or not pt_active:return
	settings_panel.hide();var before=lab.paused
	var _result=await sample_pt_benchmark("current-cinematic",native_pt.spp,native_pt.mode,native_pt.bounces,native_pt.rr_requested,true,true)
	lab.paused=before

func restore_benchmark_daylight(daylight:Node3D,saved:Dictionary):
	if not is_instance_valid(daylight) or saved.is_empty():return
	daylight.set_power(false)
	if bool(saved.get("enabled",false)):
		daylight.set_power(true,164)
		if bool(saved.get("stable",false)):daylight.advance_startup(2.)
		elif bool(saved.get("starting",false)):daylight.advance_startup(float(saved.get("elapsed",0.)))

func sample_pt_benchmark(label:String,expected_spp:int,expected_mode:int,expected_bounces:int,expected_rr:bool,live:bool,orbit:bool=false)->Dictionary:
	var deadline=Time.get_ticks_msec()+180000
	var stable=0
	while Time.get_ticks_msec()<deadline and pt_active:
		await get_tree().process_frame
		var info:Dictionary=native_pt.streamline.call("get_runtime_dlss_status") if native_pt.telemetry_available else {}
		var correct_mode=expected_mode==0 or bool(info.get("evaluated",false)) and bool(info.get("ray_reconstruction",false))==expected_rr and int(info.get("mode",0))==int(native_pt.SDK_MODE_IDS.get(expected_mode,-1))
		if not expected_rr:correct_mode=correct_mode and fallback_denoiser!=null and fallback_denoiser.dispatched
		stable=stable+1 if not warmup_visible and native_pt.pending_surfaces()==0 and native_pt.tlas_instances()>0 and correct_mode else 0
		if stable>=30:break
	if stable<30:
		print("LAB_PT_BENCH_FAILED case=",label," pending=",native_pt.pending_surfaces()," TLAS=",native_pt.tlas_instances());return {}
	if live:lab.paused=false
	benchmark_running=true;benchmark_cancel_requested=false
	var capture_profile=not "--pt-no-profile" in OS.get_cmdline_user_args()
	if capture_profile and RenderingServer.has_method("set_frame_profiling_enabled"):RenderingServer.call("set_frame_profiling_enabled",true)
	for _i in range(20):await RenderingServer.frame_post_draw
	var camera=get_viewport().get_camera_3d()
	var fixed_camera=camera.global_transform
	var fixed_output=get_window().size
	var saved_pose=[lab.pivot,lab.zoom,lab.yaw,lab.pitch]
	var daylight:Node3D=lab.render_room.daylight_lamp if orbit and is_instance_valid(lab.render_room) else null
	var prior_light:Dictionary={};var lamp_stage=0;var lamp_time=0.
	if orbit:
		lab.cinematic_set_optics(true);lab.cinematic_pose(0.)
		if is_instance_valid(daylight):prior_light=daylight.power_snapshot();daylight.set_power(false)
	var marker=CanvasLayer.new();marker.layer=101;add_child(marker)
	var marker_label=Label.new();marker_label.text="GPU benchmark · please do not interact";marker_label.position=Vector2(16.,105.);marker_label.add_theme_font_size_override("font_size",14);marker_label.add_theme_color_override("font_outline_color",Color("152027"));marker_label.add_theme_constant_override("outline_size",8);marker.add_child(marker_label)
	var stop_button=Button.new();stop_button.text="Stop benchmark";stop_button.position=Vector2(16.,137.);marker.add_child(stop_button);stop_button.pressed.connect(func():benchmark_cancel_requested=true)
	lab.render_warmup_hold=true
	var runtime:Dictionary=native_pt.streamline.call("get_runtime_dlss_status") if native_pt.telemetry_available else {}
	print("LAB_PT_BENCH_BEGIN case=",label," window=",get_window().size," output=",runtime.get("output_size")," input=",runtime.get("input_size")," spp=",native_pt.spp," bounces=",native_pt.bounces," RR=",runtime.get("ray_reconstruction")," mode=",runtime.get("mode")," camera=",camera.global_transform," world_time=",lab.world.time()," frozen=",lab.paused)
	var frame_ms:Array=[];var stage_samples:Dictionary={};var cpu_samples:Dictionary={};var last_frame=-1;var last_tick=Time.get_ticks_usec();var duration=50000000 if orbit else 30000000;var stop=last_tick+duration;var dropped=0;var checkpoints=[.12,.22,.24,.28,.31,.36,.42,.55,.63,.70,.86,.98] if orbit else [];var shot=0;var captures=0;var last_countdown=-1;var observations=0
	while Time.get_ticks_usec()<stop and pt_active and not benchmark_cancel_requested:
		if orbit:
			var route_progress=clampf(1.-float(stop-Time.get_ticks_usec())/float(duration),0.,1.)
			lab.cinematic_pose(route_progress)
			if is_instance_valid(daylight):
				var elapsed=route_progress*50.
				if lamp_stage==0 and elapsed>=11.5:
					daylight.set_power(true,164);daylight.set_process(false);lamp_stage=1;lamp_time=11.5;print("LAB_PT_CINEMATIC_LIGHT starter seeded164 t=",elapsed)
				if lamp_stage==1 and elapsed<17.0:
					daylight.advance_startup(elapsed-lamp_time);lamp_time=elapsed
					if daylight.is_stable():lamp_stage=2;print("LAB_PT_CINEMATIC_LIGHT stable t=",elapsed)
				if lamp_stage in [1,2] and elapsed>=17.0:
					daylight.set_power(false);lamp_stage=3;print("LAB_PT_CINEMATIC_LIGHT off t=",elapsed)
		await RenderingServer.frame_post_draw
		var now=Time.get_ticks_usec();var dt=float(now-last_tick)/1000.;last_tick=now
		var left=maxi(0,int(ceil(float(stop-now)/1000000.)))
		if left!=last_countdown:marker_label.text="GPU benchmark | %s | %ds left"%[label,left];last_countdown=left
		if (not orbit and not camera.global_transform.is_equal_approx(fixed_camera)) or get_window().size!=fixed_output or native_pt.spp!=expected_spp or native_pt.bounces!=expected_bounces or native_pt.mode!=expected_mode or native_pt.rr_requested!=expected_rr:
			print("LAB_PT_BENCH_INVALID camera, output or quality changed; no comparable result")
			marker.queue_free();lab.render_warmup_hold=false;benchmark_running=false
			restore_benchmark_daylight(daylight,prior_light)
			if orbit:lab.cinematic_set_optics(false);lab.pivot=saved_pose[0];lab.zoom=saved_pose[1];lab.yaw=saved_pose[2];lab.pitch=saved_pose[3];lab.update_camera()
			if RenderingServer.has_method("set_frame_profiling_enabled"):RenderingServer.call("set_frame_profiling_enabled",false)
			return {}
		if native_pt.pending_surfaces()!=0:dropped+=1;continue
		var progress=1.-float(stop-now)/float(duration)
		if shot<checkpoints.size() and progress>=checkpoints[shot]:
			# GPU readback explicitly excluded; extend interval by capture cost.
			var capture_start=Time.get_ticks_usec()
			var checkpoint_image=get_viewport().get_texture().get_image()
			if checkpoint_image!=null and not checkpoint_image.is_empty():
				var checkpoint_path=OS.get_executable_path().get_base_dir().path_join("cinematic-%s-%02d.png"%[label,shot]);checkpoint_image.save_png(checkpoint_path);print("LAB_PT_CINEMATIC_IMAGE shot=",shot," progress=",progress," camera=",camera.global_position," daylight=",float(daylight.brightness) if is_instance_valid(daylight) else 0.," path=",checkpoint_path)
			shot+=1;captures+=1;last_tick=Time.get_ticks_usec();stop+=last_tick-capture_start;continue
		frame_ms.append(dt);observations+=1
		if observations%4==0:
			for stage in lab.render_cpu_profile:
				if not cpu_samples.has(stage):cpu_samples[stage]=[]
				cpu_samples[stage].append(lab.render_cpu_profile[stage])
		if capture_profile and observations%4==0 and RenderingServer.has_method("chemlab_get_frame_profile"):
			var serial=int(RenderingServer.call("get_frame_profile_frame"))
			if serial!=last_frame:
				last_frame=serial
				var stamps:Array=RenderingServer.call("chemlab_get_frame_profile")
				for i in range(stamps.size()-1):
					var name:String=stamps[i].name
					if not stage_samples.has(name):stage_samples[name]=[]
					stage_samples[name].append(float(stamps[i+1].gpu_ms)-float(stamps[i].gpu_ms))
	if RenderingServer.has_method("set_frame_profiling_enabled"):RenderingServer.call("set_frame_profiling_enabled",false)
	var result={"case":label,"world_time_end":lab.world.time(),"peel_budget":native_pt.streamline.call("get_rt_peel_budget") if native_pt.streamline.has_method("get_rt_peel_budget") else {},"orbit":orbit,"captures_excluded":captures,"cancelled":benchmark_cancel_requested or not pt_active,"spp":expected_spp,"mode":expected_mode,"bounces":expected_bounces,"rr":expected_rr,"live":live,"input":str(runtime.get("input_size")),"output":str(runtime.get("output_size")),"frames":frame_ms.size(),"dropped_pending":dropped,"median_ms":percentile(frame_ms,.5),"p95_ms":percentile(frame_ms,.95),"median_fps":1000./maxf(.001,percentile(frame_ms,.5)),"pathtrace_ms":percentile(stage_samples.get("Pathtracer",[]),.5),"dlss_ms":percentile(stage_samples.get("DLSS",[]),.5)}
	print("LAB_PT_BENCH_RESULT ",JSON.stringify(result))
	for name in stage_samples:
		print("LAB_PT_BENCH_GPU ",name," median_ms=",percentile(stage_samples[name],.5)," p95_ms=",percentile(stage_samples[name],.95))
	for name in cpu_samples:print("LAB_PT_BENCH_CPU ",name," median_ms=",percentile(cpu_samples[name],.5)," p95_ms=",percentile(cpu_samples[name],.95))
	marker.hide();restore_benchmark_daylight(daylight,prior_light);await RenderingServer.frame_post_draw;lab.render_warmup_hold=false;marker.queue_free();benchmark_running=false
	if orbit:lab.cinematic_set_optics(false);lab.pivot=saved_pose[0];lab.zoom=saved_pose[1];lab.yaw=saved_pose[2];lab.pitch=saved_pose[3];lab.update_camera()
	var image=get_viewport().get_texture().get_image()
	if image!=null and not image.is_empty():
		var path=OS.get_executable_path().get_base_dir().path_join("benchmark-%s-%dx%d.png"%[label,get_window().size.x,get_window().size.y]);image.save_png(path);print("LAB_PT_BENCH_IMAGE ",path)
	return result
