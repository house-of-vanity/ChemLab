extends CanvasLayer
# Persistent shell for the unified Sandbox editor.
const ASSETS=preload("res://lab_assets.gd")
const VIS=preload("res://lab_visuals.gd")
const LABWARE=preload("res://labware_models.gd")
var touch_owner:WeakRef
var touch_slot=-1
var prefetching=false
var sandbox_world
var sandbox_initialized=false
var sandbox_positions:Dictionary={}
var sandbox_notes:Array=[]
var sandbox_preset=0
var nav_bar:PanelContainer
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
	build_compute_overlay(canvas)
	update_layout_for_device()
	get_tree().scene_changed.connect(func():
		var scene=get_tree().current_scene
		if scene!=null:reset_solver_report(scene))
	prewarm_assets.call_deferred()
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
	solver_refresh+=delta
	if solver_refresh>.25:
		solver_refresh=0.
		update_layout_for_device()
		update_molecule_inspector()
		update_molecule_hover()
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
	for path in LABWARE.PATHS:
		await get_tree().process_frame
		ASSETS.scene(path)
	prefetching=false
	print("LAB_ASSETS_PREFETCH scenes=",ASSETS.sizes().x)

func molecule_inspector_smoke():
	while get_tree().current_scene==null:await get_tree().process_frame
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
	print("MOLECULE_INSPECTOR Sandbox ",ok)
	get_tree().quit(0 if ok else 2)

func update_molecule_hover():
	if molecule_hover==null:return
	if compact_layout:
		update_touch_summary()
		return
	var scene=get_tree().current_scene
	if scene==null or molecule_inspector.visible:
		molecule_hover.hide();return
	if hover_owner==null or hover_owner.get_ref()!=scene:
		hover_owner=weakref(scene);hover_properties.clear()
		for prop in scene.get_property_list():hover_properties.append(str(prop.name))
	var old:Control=null
	for prop in ["hover","inspector_panel"]:
		if prop in hover_properties:
			old=scene.get(prop)
			if old!=null and old.visible:break
	var slot=0
	if "mol_hover_slot" in hover_properties:slot=int(scene.get("mol_hover_slot"))
	if scene.has_method("molecule_hover_slot"):slot=int(scene.call("molecule_hover_slot"))
	elif old==null or not old.visible:molecule_hover.hide();return
	if slot<0 or not scene.has_method("molecule_snapshots"):molecule_hover.hide();return
	var items:Array=scene.call("molecule_snapshots")
	if slot>=items.size():molecule_hover.hide();return
	molecule_hover.set_sample(items[slot])
	if not molecule_hover.visible:return
	var dims=get_viewport().get_visible_rect().size
	var cursor=get_viewport().get_mouse_position()
	molecule_hover.position_near(cursor,dims,old.get_rect() if old!=null else Rect2())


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
	if compact_layout==on:
		if resized and on:
			compact_layout_changed.emit(on)
			if molecule_inspector!=null:molecule_inspector.set_compact(true)
		return
	compact_layout=on
	hide_touch_summary()
	if molecule_hover!=null:molecule_hover.set_touch_mode(on)
	compute_panel.visible=not on
	if molecule_inspector!=null and molecule_inspector.has_method("set_compact"):molecule_inspector.set_compact(on)
	compact_layout_changed.emit(on)
func pointer_over_shell(p:Vector2)->bool:
	for c in [nav_bar,compute_panel,molecule_inspector,molecule_hover if compact_layout else null]:
		if c!=null and c.visible and c.get_global_rect().has_point(p):return true
	return false

func hide_touch_summary():
	touch_owner=null;touch_slot=-1
	if molecule_hover!=null:molecule_hover.hide()

func show_touch_summary(owner:Node,slot:int):
	if not compact_layout or slot<0:return
	touch_owner=weakref(owner);touch_slot=slot
	update_touch_summary()

func update_touch_summary():
	if touch_owner==null or molecule_inspector.visible:
		molecule_hover.hide();return
	var scene=touch_owner.get_ref()
	if scene==null or scene!=get_tree().current_scene:
		hide_touch_summary();return
	var records:Array=scene.call("molecule_snapshots") if scene.has_method("molecule_snapshots") else []
	if touch_slot<0 or touch_slot>=records.size():
		hide_touch_summary();return
	molecule_hover.set_sample(records[touch_slot])
	molecule_hover.position_pinned(get_viewport().get_visible_rect().size)

func open_touch_details():
	var slot=touch_slot
	hide_touch_summary()
	molecule_inspector.show()
	update_molecule_inspector()
	if slot>=0 and slot<molecule_inspector.records.size():
		molecule_inspector.selected=slot;molecule_inspector.scope.select(slot);molecule_inspector.refresh_cards()
