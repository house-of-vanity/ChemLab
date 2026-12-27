extends CanvasLayer
# A single persistent navigation surface; experiment scenes keep their own solver.
const PATHS=["res://main.tscn","res://acid.tscn","res://gas.tscn","res://corrosion.tscn","res://ester.tscn","res://crystal.tscn","res://exchange.tscn","res://layers.tscn","res://alkylation.tscn","res://aldol.tscn","res://local_color.tscn","res://grignard.tscn","res://organic_lab.tscn","res://sandbox.tscn"]
const NAMES=["Distill","Acid/base","Ammonia","Corrosion","Ester","Crystals","CO2","Viscosity","Alkylation","Aldol","Color","Grignard","Organic","Sandbox"]
const ASSETS=preload("res://lab_assets.gd")
const PANEL_LAYOUT=preload("res://lab_panel_layout.gd")
const VIS=preload("res://lab_visuals.gd")
const LABWARE=preload("res://labware_models.gd")
var tabs:Array[Button]=[]
var switch_start:int=0
var scene_load_status:Label
var touch_owner:WeakRef
var touch_slot=-1
var touch_press:Dictionary={}
# Frozen and world-attached cards use an immutable probe identity, not an array
# index which changes when another link is removed or a gas cell is hovered.
var inspector_target:Dictionary={}
var hover_target:Dictionary={}
var dismissed_target:Dictionary={}
var inspector_mode=0
var hover_tick=0.
var sample_tick=0.
var hover_previous=Rect2()
var mouse_inspect_press:Dictionary={}
var hover_queries=0
var sample_queries=0
const PICK_INTERVAL=.065
const SAMPLE_INTERVAL=.13
var legacy_layout:Node
var prefetching=false
var sandbox_world
var sandbox_initialized=false
var sandbox_positions:Dictionary={}
var sandbox_notes:Array=[]
var sandbox_preset=0
var switching=false
var nav_bar:PanelContainer
var compact_nav:OptionButton
var compute_panel:PanelContainer
var compact_layout=false
signal compact_layout_changed(on:bool)
signal visual_mode_changed(realistic:bool)
var realistic_view=true

# Global compute preference, separate from graphical Real/Debug mode.
signal compute_backend_changed(want_gpu:bool)
var compute_requested_gpu=true
const COMPUTE_CONFIG="user://compute_backend.cfg"
var compute_device_available=false
var compute_toggle:CheckButton
var molecule_inspector:PanelContainer
const MOLECULE_INSPECTOR=preload("res://molecule_inspector.gd")
const MOLECULE_HOVER=preload("res://molecule_hover.gd")
var molecule_hover:PanelContainer
var hover_owner:WeakRef
var hover_properties:Array[String]=[]
var solver_title:Label
var solver_metrics:Label
var solver_details:Label
var solver_owner:WeakRef
var solver_actual="CPU | not registered"
var solver_settings="No GPU backend registered for this scene"
var solver_tick_ms=0.
var solver_rate=0.
var solver_time=0.
var solver_refresh=0.
var solver_rate_clock:int=0
var solver_rate_model=0.
var solver_measured_rate=0.


func _ready():
	layer=20
	var canvas=full_canvas(self)
	var bar=PanelContainer.new();nav_bar=bar;canvas.add_child(bar);bar.anchor_right=1.;bar.offset_left=12.;bar.offset_top=9.;bar.offset_right=-12.;bar.offset_bottom=55.
	bar.add_theme_stylebox_override("panel",panel_style(8.))
	var row=HBoxContainer.new();row.add_theme_constant_override("separation",4);bar.add_child(row)
	var brand=heading("CHEMLAB",19,Color("eaf4ff"));brand.custom_minimum_size.x=87.;row.add_child(brand)
	var group=ButtonGroup.new()
	for i in PATHS.size():
		var b=Button.new();b.text=NAMES[i];b.toggle_mode=true;b.button_group=group;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.custom_minimum_size.y=34.;b.add_theme_font_size_override("font_size",11)
		b.add_theme_stylebox_override("normal",tab_style(Color("243143"),Color("34465b")))
		b.add_theme_stylebox_override("hover",tab_style(Color("34485d"),Color("7facc7")))
		b.add_theme_stylebox_override("pressed",tab_style(Color("21546a"),Color("78cce9")))
		b.tooltip_text="Open "+NAMES[i]+" | starts a fresh experiment";b.pressed.connect(open_tab.bind(i));row.add_child(b);tabs.append(b)
	compact_nav=OptionButton.new();compact_nav.size_flags_horizontal=Control.SIZE_EXPAND_FILL;compact_nav.fit_to_longest_item=false
	for name in NAMES:compact_nav.add_item(name)
	compact_nav.item_selected.connect(open_tab);row.add_child(compact_nav);compact_nav.hide()
	var mode=CheckButton.new();mode.text="Real";mode.button_pressed=realistic_view;mode.tooltip_text="Realistic appearance when data allows; off shows diagnostic composition colors. Switching experiments resets the model.";mode.toggled.connect(func(on):realistic_view=on;mode.text="Real" if on else "Debug";visual_mode_changed.emit(on));row.add_child(mode)
	scene_load_status=heading("",12,Color("d4eef5"))
	scene_load_status.anchor_left=.5;scene_load_status.anchor_right=.5;scene_load_status.offset_left=-100.;scene_load_status.offset_right=100.;scene_load_status.offset_top=57.;scene_load_status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;canvas.add_child(scene_load_status);scene_load_status.hide()
	build_compute_overlay(canvas)
	update_layout_for_device()
	get_tree().scene_changed.connect(sync_selection)
	prewarm_assets.call_deferred()
	if "--navigation-smoke" in OS.get_cmdline_user_args():navigation_smoke.call_deferred()
	if "--solver-navigation-smoke" in OS.get_cmdline_user_args():solver_navigation_smoke.call_deferred()
	if "--molecule-inspector-smoke" in OS.get_cmdline_user_args():molecule_inspector_smoke.call_deferred()

func build_compute_overlay(canvas:Control):
	compute_device_available=not OS.has_feature("web") and RenderingServer.get_current_rendering_method()!="gl_compatibility"
	var config=ConfigFile.new();config.load(COMPUTE_CONFIG)
	compute_requested_gpu=compute_device_available and bool(config.get_value("compute","prefer_gpu",true))
	var panel=PanelContainer.new();compute_panel=panel;canvas.add_child(panel)
	panel.anchor_left=.5;panel.anchor_right=.5;panel.anchor_top=1.;panel.anchor_bottom=1.
	panel.offset_left=-290.;panel.offset_right=290.;panel.offset_top=-95.;panel.offset_bottom=-12.
	panel.add_theme_stylebox_override("panel",panel_style(7.))
	var column=VBoxContainer.new();column.add_theme_constant_override("separation",1);panel.add_child(column)
	var row=HBoxContainer.new();row.add_theme_constant_override("separation",12);column.add_child(row)
	compute_toggle=CheckButton.new();compute_toggle.text="GPU solver (F9)";compute_toggle.button_pressed=compute_requested_gpu;compute_toggle.disabled=not compute_device_available
	compute_toggle.tooltip_text="Global simulation backend preference (not the graphics renderer). Supported scenes checkpoint before switching. Actual backend is shown here."
	compute_toggle.toggled.connect(user_compute_choice);row.add_child(compute_toggle)
	var inspect=Button.new();inspect.text="Molecules";inspect.tooltip_text="Open the shared structural composition inspector (M).";inspect.pressed.connect(toggle_molecules);row.add_child(inspect)
	molecule_inspector=MOLECULE_INSPECTOR.new();canvas.add_child(molecule_inspector)
	molecule_inspector.anchor_left=.5;molecule_inspector.anchor_right=.5;molecule_inspector.anchor_top=.5;molecule_inspector.anchor_bottom=.5
	molecule_inspector.offset_left=-260.;molecule_inspector.offset_right=260.;molecule_inspector.offset_top=-215.;molecule_inspector.offset_bottom=215.
	molecule_inspector.hide()
	molecule_hover=MOLECULE_HOVER.new();canvas.add_child(molecule_hover)
	solver_title=heading("",14,Color("d9edf9"));row.add_child(solver_title)
	solver_details=heading("",12,Color("a7cbd4"));column.add_child(solver_details)
	solver_metrics=heading("",12,Color("a7cbd4"));column.add_child(solver_metrics)
	refresh_solver_overlay()

func user_compute_choice(want_gpu:bool):
	set_compute_backend(want_gpu)
	var config=ConfigFile.new();config.set_value("compute","prefer_gpu",want_gpu);config.save(COMPUTE_CONFIG)

func toggle_molecules():
	if molecule_inspector==null:return
	molecule_inspector.visible=not molecule_inspector.visible
	if molecule_inspector.visible:update_molecule_inspector()

func update_molecule_inspector():
	if molecule_inspector==null or not molecule_inspector.visible:return
	var scene=get_tree().current_scene
	if scene==null:return
	var records=[]
	if scene.has_method("molecule_snapshots"):records=scene.call("molecule_snapshots")
	elif scene.has_method("molecule_snapshot"):records=[scene.call("molecule_snapshot")]
	molecule_inspector.update_snapshots(records)

func _unhandled_key_input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_M:
		toggle_molecules();get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F9 and compute_device_available:
		user_compute_choice(not compute_requested_gpu)
		get_viewport().set_input_as_handled()

func set_compute_backend(want_gpu:bool):
	var actual=want_gpu and compute_device_available
	if compute_toggle!=null:compute_toggle.set_pressed_no_signal(actual)
	if compute_requested_gpu==actual:return
	compute_requested_gpu=actual
	compute_backend_changed.emit(actual)
	refresh_solver_overlay()

func report_solver(owner:Node,actual:String,settings:String,tick_ms:float,rate:float,model_s:float):
	if owner==null or (solver_owner!=null and solver_owner.get_ref()!=owner):return
	solver_owner=weakref(owner);solver_actual=actual;solver_settings=settings
	var now:int=Time.get_ticks_usec()
	if solver_rate_clock==0 or model_s+0.001<solver_rate_model:
		solver_rate_clock=now;solver_rate_model=maxf(0.,model_s);solver_measured_rate=0.
	elif now-solver_rate_clock>=400000:
		solver_measured_rate=maxf(0.,model_s-solver_rate_model)*1000000./float(now-solver_rate_clock)
		solver_rate_clock=now;solver_rate_model=model_s
	solver_tick_ms=maxf(0.,tick_ms);solver_rate=maxf(0.,rate);solver_time=maxf(0.,model_s)
	refresh_solver_overlay()

func reset_solver_report(owner:Node):
	if solver_owner!=null and solver_owner.get_ref()==owner:return
	solver_owner=weakref(owner)
	solver_actual="CPU | unregistered"
	solver_settings="GPU implementation not registered" if compute_device_available else "Compatibility renderer (CPU)"
	solver_tick_ms=0.;solver_rate=0.;solver_time=0.;solver_rate_clock=0;solver_rate_model=0.;solver_measured_rate=0.
	refresh_solver_overlay()

func refresh_solver_overlay():
	if solver_title==null:return
	solver_title.text="Active: "+solver_actual
	solver_details.text=solver_settings
	solver_metrics.text="%.2f ms/tick  |  %.2fx measured  |  t=%.1f  |  %d FPS"%[solver_tick_ms,solver_measured_rate,solver_time,Engine.get_frames_per_second()]
	solver_title.add_theme_color_override("font_color",Color("72dbad") if solver_actual.begins_with("GPU") and not solver_actual.contains("hybrid") else Color("f1d7a4"))

func _process(delta):
	update_inspector(delta)
	solver_refresh+=delta
	if solver_refresh>.25:
		solver_refresh=0.
		update_layout_for_device()
		update_molecule_inspector()
		if Time.get_ticks_usec()-solver_rate_clock>1200000:solver_measured_rate=0.
		refresh_solver_overlay()

func full_canvas(parent:Node)->Control:
	var c=Control.new();parent.add_child(c);c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);c.mouse_filter=Control.MOUSE_FILTER_IGNORE;return c

func panel_style(padding:float=12.)->StyleBoxFlat:
	var s=StyleBoxFlat.new();s.bg_color=Color(.035,.06,.095,.94);s.set_corner_radius_all(10);s.set_border_width_all(1);s.border_color=Color("3f5368");s.content_margin_left=padding;s.content_margin_right=padding;s.content_margin_top=padding;s.content_margin_bottom=padding;return s

func tab_style(bg:Color,border:Color)->StyleBoxFlat:
	var s=panel_style(6.);s.bg_color=bg;s.border_color=border;s.set_corner_radius_all(6);return s

func heading(t:String,font_size:int,color:Color)->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",font_size);l.add_theme_color_override("font_color",color);l.mouse_filter=Control.MOUSE_FILTER_IGNORE;return l

func prewarm_assets():
	# Each immutable scene is loaded once. Do not instance inactive scenes:
	# that would allocate solvers, GPU handles and large simulation grids.
	prefetching=true
	VIS.studio_sky()
	for path in PATHS+LABWARE.PATHS:
		await get_tree().process_frame
		ASSETS.scene(path)
	prefetching=false
	print("LAB_ASSETS_PREFETCH scenes=",ASSETS.sizes().x)

func sync_selection():
	var scene=get_tree().current_scene
	if scene==null:return
	reset_solver_report(scene)
	touch_press.clear()
	var i=10 if scene.scene_file_path=="res://optics.tscn" else PATHS.find(scene.scene_file_path)
	if i>=0:tabs[i].set_pressed_no_signal(true);compact_nav.select(i)
	if scene_load_status!=null:scene_load_status.hide()
	if switch_start>0:
		print("LAB_SWITCH ",NAMES[i] if i>=0 else scene.scene_file_path," build_ms=",(Time.get_ticks_usec()-switch_start)/1000.)
		switch_start=0
	switching=false

func open_tab(i:int):
	if switching or i<0 or i>=PATHS.size():return
	if get_tree().current_scene!=null and get_tree().current_scene.scene_file_path==PATHS[i]:
		sync_selection();return
	switching=true
	hide_touch_summary()
	molecule_inspector.hide()
	scene_load_status.text="Opening "+NAMES[i]+"…";scene_load_status.show()
	switch_start=Time.get_ticks_usec()
	# Paint the loading status before constructing a new solver.
	await get_tree().process_frame
	await get_tree().process_frame
	var packed=ASSETS.scene(PATHS[i])
	var result=get_tree().change_scene_to_packed(packed) if packed!=null else ERR_CANT_OPEN
	if result!=OK:push_error("Switch experiment failed: %s"%result);sync_selection()

func create_panels(owner:Node,title:String)->Array[VBoxContainer]:
	reset_solver_report(owner)
	var layer=CanvasLayer.new();owner.add_child(layer)
	var canvas=full_canvas(layer)
	var left=PanelContainer.new();canvas.add_child(left);left.anchor_bottom=1.;left.offset_left=12.;left.offset_top=66.;left.offset_right=342.;left.offset_bottom=-12.;left.add_theme_stylebox_override("panel",panel_style())
	var scroll=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;left.add_child(scroll)
	var controls=VBoxContainer.new();controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL;controls.add_theme_constant_override("separation",5);scroll.add_child(controls)
	controls.add_child(heading(title,17,Color("eaf4ff")));controls.add_child(heading("CONTROLS",11,Color("78cce9")));controls.add_child(HSeparator.new())
	var right=PanelContainer.new();canvas.add_child(right);right.anchor_left=1.;right.anchor_right=1.;right.offset_left=-318.;right.offset_right=-12.;right.offset_top=66.;right.add_theme_stylebox_override("panel",panel_style())
	var read_scroll=ScrollContainer.new();read_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;right.add_child(read_scroll)
	var readings=VBoxContainer.new();readings.size_flags_horizontal=Control.SIZE_EXPAND_FILL;readings.add_theme_constant_override("separation",7);read_scroll.add_child(readings);readings.add_child(heading("LIVE READINGS",12,Color("78cce9")));readings.add_child(HSeparator.new())
	var layout=PANEL_LAYOUT.new();owner.add_child(layout);layout.configure(canvas,left,right,scroll,read_scroll);legacy_layout=layout
	# Called on initial scene load as well as transitions.
	var ix=10 if owner.scene_file_path=="res://optics.tscn" else PATHS.find(owner.scene_file_path)
	if ix>=0 and ix<tabs.size():tabs[ix].set_pressed_no_signal(true)
	return [controls,readings]

func navigation_smoke():
	while get_tree().current_scene==null:await get_tree().process_frame
	for i in [0,2,3,4,5,6,7,8,9,10,11,12,13,1]:
		if get_tree().current_scene.scene_file_path!=PATHS[i]:
			tabs[i].pressed.emit();await get_tree().scene_changed
		await get_tree().process_frame
		if get_tree().current_scene.scene_file_path!=PATHS[i] or not tabs[i].button_pressed:push_error("NAVIGATION_FAILED");get_tree().quit(2);return
		realistic_view=false;visual_mode_changed.emit(false);await get_tree().process_frame
		realistic_view=true;visual_mode_changed.emit(true);await get_tree().process_frame
		print("NAVIGATION_OK ",NAMES[i])
	get_tree().quit(0)

func solver_navigation_smoke():
	while get_tree().current_scene==null:await get_tree().process_frame
	if not compute_device_available:
		print("SOLVER_NAVIGATION GPU unavailable");get_tree().quit(2);return
	var full=0
	var ok=true
	for i in PATHS.size():
		set_compute_backend(true)
		if get_tree().current_scene.scene_file_path!=PATHS[i]:
			open_tab(i);await get_tree().scene_changed
		await get_tree().create_timer(.25).timeout
		var first=solver_actual
		var time_before=solver_time
		set_compute_backend(false)
		await get_tree().create_timer(.25).timeout
		var cpu=solver_actual
		var time_cpu=solver_time
		set_compute_backend(true)
		await get_tree().create_timer(.25).timeout
		var gpu=solver_actual
		var time_gpu=solver_time
		var pass_gpu=first.begins_with("GPU") and gpu.begins_with("GPU") and not first.to_lower().contains("hybrid") and not gpu.to_lower().contains("hybrid")
		var pass_cpu=cpu.begins_with("CPU") and not cpu.contains("unregistered")
		var preserved=time_cpu+0.001>=time_before and time_gpu+0.001>=time_cpu
		if NAMES[i]=="Sandbox":
			ok=ok and first.begins_with("CPU graph") and gpu.begins_with("CPU graph") and preserved
		elif pass_gpu and pass_cpu and preserved:full+=1
		else:ok=false
		print("SOLVER_NAVIGATION ",NAMES[i]," before=",first," cpu=",cpu," after=",gpu," state_preserved=",preserved)
	print("SOLVER_NAVIGATION_GPU ",full," / ",PATHS.size()-1," | Sandbox CPU graph checked separately")
	get_tree().quit(0 if ok else 2)




func molecule_inspector_smoke():
	while get_tree().current_scene==null:await get_tree().process_frame
	var good=0
	for i in PATHS.size():
		if get_tree().current_scene.scene_file_path!=PATHS[i]:open_tab(i);await get_tree().scene_changed
		await get_tree().create_timer(.20).timeout
		molecule_inspector.show();update_molecule_inspector()
		var items:Array=molecule_inspector.records
		var ok=not items.is_empty()
		for j in items.size():
			var d:Dictionary=items[j]
			ok=ok and d.has("names") and not d["names"].is_empty() and d["names"].size()==d["amounts"].size()
			molecule_inspector.selected=j;molecule_inspector.refresh_cards()
			ok=ok and molecule_inspector.labels.size()==d["names"].size()
		molecule_inspector.hide()
		if ok:good+=1
		print("MOLECULE_INSPECTOR ",NAMES[i]," ",ok)
	print("MOLECULE_INSPECTOR_FULL ",good," / ",PATHS.size())
	get_tree().quit(0 if good==PATHS.size() else 2)


func target_for_slot(scene:Node,slot:int)->Dictionary:
	if slot<0:return {}
	if scene.has_method("molecule_target_for_slot"):return scene.call("molecule_target_for_slot",slot)
	return {"slot":slot}
func pick_target(scene:Node,point:Vector2)->Dictionary:
	hover_queries+=1
	if scene.has_method("molecule_target_at"):return scene.call("molecule_target_at",point)
	if scene.has_method("molecule_slot_at"):return target_for_slot(scene,int(scene.call("molecule_slot_at",point)))
	if scene.has_method("molecule_hover_slot"):return target_for_slot(scene,int(scene.call("molecule_hover_slot")))
	var camera=get_viewport().get_camera_3d();var bounds=scene.get("inspector_bounds")
	if camera!=null and bounds is Array:
		var origin=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point);var nearest=INF;var slot=-1
		for i in bounds.size():
			var hit=bounds[i].intersects_ray(origin,ray)
			if hit is Vector3 and origin.distance_to(hit)<nearest:nearest=origin.distance_to(hit);slot=i
		if slot>=0 and scene.scene_file_path=="res://corrosion.tscn":slot=1-slot
		return target_for_slot(scene,slot)
	return {}
func sample_target(scene:Node,target:Dictionary)->Dictionary:
	sample_queries+=1
	if scene.has_method("molecule_sample_for"):return scene.call("molecule_sample_for",target)
	var records:Array=scene.call("molecule_snapshots") if scene.has_method("molecule_snapshots") else []
	var slot=int(target.get("slot",-1))
	return records[slot] if slot>=0 and slot<records.size() else {}
func refresh_card(scene:Node,target:Dictionary):
	var s=sample_target(scene,target)
	if s.is_empty():
		if inspector_mode>0:hide_touch_summary()
		else:molecule_hover.hide()
		return
	molecule_hover.set_sample(s)
func hover_pick(scene:Node,cursor:Vector2)->Dictionary:
	if inspector_mode>0 or compact_layout or molecule_inspector.visible:return {}
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):return {}
	if scene.has_method("molecule_target_at"):
		if scene.has_method("world_area") and not scene.call("world_area",cursor):return {}
		if scene.has_method("can_inspect") and not scene.call("can_inspect"):return {}
		return pick_target(scene,cursor)
	if scene.scene_file_path=="res://organic_lab.tscn":return {}
	if hover_owner==null or hover_owner.get_ref()!=scene:
		hover_owner=weakref(scene);hover_properties.clear()
		for prop in scene.get_property_list():hover_properties.append(str(prop.name))
	var old:Control=null
	for prop in ["hover","inspector_panel"]:
		if prop in hover_properties:
			old=scene.get(prop)
			if old!=null and old.visible:break
	hover_previous=old.get_rect() if old!=null and old.visible else Rect2()
	if scene.has_method("molecule_hover_slot"):return target_for_slot(scene,int(scene.call("molecule_hover_slot")))
	if old==null or not old.visible:return {}
	return target_for_slot(scene,int(scene.get("mol_hover_slot")) if "mol_hover_slot" in hover_properties else 0)
func update_inspector(delta:float):
	if molecule_hover==null:return
	var scene=get_tree().current_scene
	if scene==null or molecule_inspector.visible:molecule_hover.hide();return
	var cursor=get_viewport().get_mouse_position();var dims=get_viewport().get_visible_rect().size
	hover_tick+=delta;sample_tick+=delta
	if inspector_mode>0:
		if touch_owner==null or touch_owner.get_ref()!=scene:hide_touch_summary();return
		if sample_tick>=SAMPLE_INTERVAL:sample_tick=0.;refresh_card(scene,inspector_target)
		if inspector_mode==2:
			var anchor:Variant=world_anchor(scene,inspector_target)
			var camera=get_viewport().get_camera_3d()
			if anchor==null or camera==null:hide_touch_summary();return
			if camera.is_position_behind(anchor):molecule_hover.hide();return
			var projected=camera.unproject_position(anchor)
			var unit=camera.unproject_position(anchor+camera.global_transform.basis.y).distance_to(projected)
			molecule_hover.position_world(projected,unit);molecule_hover.show()
		else:
			# Frozen screen position never follows the mouse; only clamp on resize.
			molecule_hover.fit_card(dims)
			var pos=molecule_hover.position;var extent=molecule_hover.size
			molecule_hover.position=Vector2(clampf(pos.x,8.,maxf(8.,dims.x-extent.x-8.)),clampf(pos.y,60.,maxf(60.,dims.y-extent.y-8.)))
		return
	if hover_tick>=PICK_INTERVAL:
		hover_tick=0.;hover_previous=Rect2()
		var next=hover_pick(scene,cursor)
		if not dismissed_target.is_empty():
			if next==dismissed_target:next={}
			else:dismissed_target.clear()
		if next!=hover_target:
			hover_target=next;sample_tick=SAMPLE_INTERVAL
		if hover_target.is_empty():molecule_hover.hide();return
	if not hover_target.is_empty() and sample_tick>=SAMPLE_INTERVAL:
		sample_tick=0.;refresh_card(scene,hover_target)
	# Only the presentation transform follows the mouse, at frame rate.
	if molecule_hover.visible:molecule_hover.position_near(cursor,dims,hover_previous)
func world_anchor(scene:Node,target:Dictionary)->Variant:
	if scene.has_method("molecule_anchor_for"):return scene.call("molecule_anchor_for",target)
	var camera=get_viewport().get_camera_3d()
	if camera==null:return null
	var bounds=scene.get("inspector_bounds");var slot=int(target.get("slot",-1))
	if bounds is Array and slot>=0 and slot<bounds.size():return bounds[slot].get_center()
	return target.get("anchor",null)
func toggle_world_inspector():
	if inspector_mode==0 or touch_owner==null:return
	var scene=touch_owner.get_ref()
	if scene==null:return
	if inspector_mode==2:inspector_mode=1;molecule_hover.set_mode(1);return
	if world_anchor(scene,inspector_target)==null:return
	inspector_mode=2;molecule_hover.set_mode(2)
func inspect_target(owner:Node,target:Dictionary,point:Vector2):
	if inspector_mode==2:return # anchored card survives other world clicks
	if target.is_empty() or (inspector_mode==1 and inspector_target==target and touch_owner!=null and touch_owner.get_ref()==owner):
		hide_touch_summary();return
	dismissed_target.clear()
	var preserve=molecule_hover.visible and hover_target==target
	inspector_mode=1;inspector_target=target.duplicate();touch_owner=weakref(owner);touch_slot=int(target.get("slot",-1));molecule_hover.set_mode(1)
	sample_tick=0.;refresh_card(owner,inspector_target)
	if not preserve:
		if compact_layout:molecule_hover.position_pinned(get_viewport().get_visible_rect().size)
		else:molecule_hover.position_near(point,get_viewport().get_visible_rect().size)
func inspect_at(owner:Node,point:Vector2):
	if not is_instance_valid(owner) or owner!=get_tree().current_scene:return
	var target=pick_target(owner,point)
	inspect_target(owner,target,point)


# Text tooltips use their actual non-wrapping minimum size and remain in the viewport.
func place_text_tip(panel:PanelContainer,cursor:Vector2):
	if compact_layout:
		panel.hide()
		return
	panel.reset_size()
	panel.show()
	var extent=panel.get_combined_minimum_size()
	var dims=get_viewport().get_visible_rect().size
	var p=cursor+Vector2(14.,14.)
	if p.x+extent.x>dims.x-8.:p.x=cursor.x-extent.x-14.
	if p.y+extent.y>dims.y-8.:p.y=cursor.y-extent.y-14.
	panel.position=Vector2(clampf(p.x,8.,maxf(8.,dims.x-extent.x-8.)),clampf(p.y,60.,maxf(60.,dims.y-extent.y-8.)))

# Scale the UI in CSS/display-independent logical pixels on small screens.
# Desktop keeps the original 1280x800 canvas.
func update_layout_for_device():
	var physical=DisplayServer.window_get_size()
	var logical=Vector2(physical)
	if OS.has_feature("web"):
		logical=Vector2(float(JavaScriptBridge.eval("window.innerWidth")),float(JavaScriptBridge.eval("window.innerHeight")))
	elif OS.has_feature("mobile"):
		var dpi=clampf(float(DisplayServer.screen_get_dpi())/160.,1.,4.)
		logical/=dpi
	var on=logical.x<940. or logical.y<590.
	var window=get_window()
	var target=Vector2i(maxi(320,roundi(logical.x)),maxi(260,roundi(logical.y))) if on else Vector2i(1280,800)
	var resized=window.content_scale_size!=target
	if resized:window.content_scale_size=target
	if compact_nav==null:return
	if on and get_tree().current_scene!=null:
		var index=PATHS.find(get_tree().current_scene.scene_file_path)
		if index>=0 and compact_nav.selected!=index:compact_nav.select(index)
	if compact_layout==on:
		if resized and on:
			compact_layout_changed.emit(on)
			if molecule_inspector!=null:molecule_inspector.set_compact(true)
		return
	compact_layout=on
	hide_touch_summary()
	if molecule_hover!=null:molecule_hover.set_touch_mode(on)
	for b in tabs:b.visible=not on
	compact_nav.visible=on;compute_panel.visible=not on
	if molecule_inspector!=null and molecule_inspector.has_method("set_compact"):molecule_inspector.set_compact(on)
	compact_layout_changed.emit(on)
func pointer_over_shell(p:Vector2)->bool:
	for c in [nav_bar,compute_panel,molecule_inspector,molecule_hover if inspector_mode>0 else null]:
		if c!=null and c.visible and c.get_global_rect().has_point(p):return true
	return false

func hide_touch_summary():
	if inspector_mode>0:dismissed_target=inspector_target.duplicate()
	touch_owner=null;touch_slot=-1;inspector_target.clear();hover_target.clear();inspector_mode=0
	if molecule_hover!=null:molecule_hover.set_mode(0);molecule_hover.hide()
func show_touch_summary(owner:Node,slot:int):
	inspect_target(owner,target_for_slot(owner,slot),get_viewport().get_mouse_position())
func update_touch_summary():
	if touch_owner!=null and touch_owner.get_ref()!=null:refresh_card(touch_owner.get_ref(),inspector_target)
func open_touch_details():
	var slot=touch_slot
	if touch_owner!=null and touch_owner.get_ref()!=null and touch_owner.get_ref().has_method("molecule_slot_for_target"):
		slot=int(touch_owner.get_ref().call("molecule_slot_for_target",inspector_target))
	hide_touch_summary()
	molecule_inspector.show()
	update_molecule_inspector()
	if slot>=0 and slot<molecule_inspector.records.size():
		molecule_inspector.selected=slot;molecule_inspector.scope.select(slot);molecule_inspector.refresh_cards()

func legacy_pointer_over(point:Vector2)->bool:
	return pointer_over_shell(point) or (is_instance_valid(legacy_layout) and legacy_layout.blocks_point(point))

func _input(event):
	var scene=get_tree().current_scene
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			mouse_inspect_press.clear()
			if inspector_mode>0 and molecule_hover.visible and molecule_hover.get_global_rect().has_point(event.position):return
			if scene==null:return
			var world_ok=not pointer_over_shell(event.position)
			if scene.has_method("world_area"):world_ok=world_ok and scene.call("world_area",event.position)
			if scene.has_method("can_inspect"):world_ok=world_ok and scene.call("can_inspect")
			mouse_inspect_press={"point":event.position,"owner":weakref(scene),"world":world_ok}
		else:
			var prev=mouse_inspect_press;mouse_inspect_press={}
			if not prev.is_empty() and prev["owner"].get_ref()==scene and event.position.distance_to(prev["point"])<=5.:
				if prev["world"]:
					inspect_at.call_deferred(scene,event.position)
				elif inspector_mode==1:hide_touch_summary()
		return
	if not compact_layout:return
	if scene==null or scene.scene_file_path=="res://sandbox.tscn":return
	if not event is InputEventScreenTouch:return
	if event.pressed:
		if not legacy_pointer_over(event.position):touch_press[event.index]=event.position
		return
	if not touch_press.has(event.index):return
	var start:Vector2=touch_press[event.index];touch_press.erase(event.index)
	if event.canceled or start.distance_to(event.position)>10. or legacy_pointer_over(event.position):return
	legacy_touch_at.call_deferred(scene,event.position)

func legacy_touch_at(scene:Node,point:Vector2):
	if not is_instance_valid(scene) or scene!=get_tree().current_scene:return
	var slot=-1
	if scene.has_method("molecule_slot_at"):slot=int(scene.call("molecule_slot_at",point))
	else:
		# Older scenes with registered picking bounds share the same ray test.
		var camera=get_viewport().get_camera_3d()
		if camera!=null:
			var bounds=scene.get("inspector_bounds")
			if bounds is Array:
				var origin=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point);var closest=INF
				for i in bounds.size():
					var hit=bounds[i].intersects_ray(origin,ray)
					if hit is Vector3 and origin.distance_to(hit)<closest:
						slot=i;closest=origin.distance_to(hit)
				if slot>=0 and scene.scene_file_path=="res://corrosion.tscn":slot=1-slot
	if slot>=0:inspect_target(scene,target_for_slot(scene,slot),point)
	elif inspector_mode!=2:hide_touch_summary()
