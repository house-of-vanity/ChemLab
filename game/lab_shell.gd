extends CanvasLayer
# Persistent shell for the unified Sandbox editor.
const SCI=preload("res://lab_scientific_display.gd")
const ASSETS=preload("res://lab_assets.gd")
const VIS=preload("res://lab_visuals.gd")
const LABWARE=preload("res://labware_models.gd")
const RENDER_SCALE=preload("res://lab_render_scale.gd")
var web_render_budget=RENDER_SCALE.new()
const REGISTRY_BROWSER=preload("res://lab_registry_browser.gd")
var registry_browser:Window
var registry_button:Button
var touch_owner:WeakRef
var touch_slot=-1
# Frozen and world-attached cards use an immutable probe identity, not an array
# index which changes when another link is removed or a gas cell is hovered.
var inspector_target:Dictionary={}
var hover_target:Dictionary={}
var dismissed_target:Dictionary={}
var inspector_mode=0
var inspector_tap_ms=-10000
var inspector_actions_open=false
var hover_tick=0.
var sample_tick=0.
var mouse_inspect_press:Dictionary={}
var web_volume_samples=24
var web_quality=1
const WEB_QUALITY_NAMES=["Low","Balanced","High","Ultra"]
const WEB_QUALITY_VOLUME=[12,24,40,64]
var web_scale_choice:OptionButton
var web_samples_choice:OptionButton
var web_reflection_choice:OptionButton
var web_scale_override=-1
var web_reflection_override=-2
var hover_queries=0
var sample_queries=0
const PICK_INTERVAL=.065
const SAMPLE_INTERVAL=.13
var prefetching=false
var sandbox_world
var sandbox_initialized=false
var sandbox_positions:Dictionary={}
var sandbox_platforms:Array=[]
var sandbox_notes:Array=[]
var sandbox_preset=0
var sandbox_vessel_pins:Dictionary={}
var sandbox_link_pins:Dictionary={}
var nav_bar:PanelContainer
var compute_panel:PanelContainer
const DEBUG_DESKTOP_RESERVE=65.
const DIAGNOSTIC_HUD_HEIGHT=22.
const DIAGNOSTIC_HOLD_MOUSE_MS=350
const DIAGNOSTIC_HOLD_TOUCH_MS=780
const DIAGNOSTIC_POINTER_SLOP=9.
var diagnostic_pointer:Dictionary={}
var diagnostic_version="unknown"
var diagnostic_full_text=""
var diagnostic_graph:DiagnosticSparkline
var diagnostic_flash_until=0
var diagnostic_last_glow=-1.
var diagnostic_toast_until=0
var diagnostic_toast:Label
var diagnostic_clipboard_pending=false
var diagnostic_clipboard_poll=0
var solver_settings_button:Button
var solver_settings_dialog:AcceptDialog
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
var solver_step_s=.1
var solver_debt_s=0.
var solver_cap=false
var solver_paused=false
var debug_style:StyleBoxFlat
var debug_suspended=false
var debug_refresh_clock:int=0


# Presets also control actual shading paths. Manual controls remain available.
func save_web_quality():
	if not OS.has_feature("web"):return
	JavaScriptBridge.eval("try {localStorage.setItem('chemlab.webGraphics.v2',"+JSON.stringify(JSON.stringify({"preset":web_quality,"scale":web_scale_override,"steps":web_reflection_override,"samples":web_volume_samples}))+ ")} catch (_) {}")
	JavaScriptBridge.eval("window.chemlabWebQuality="+JSON.stringify({"preset":WEB_QUALITY_NAMES[web_quality],"volume_samples":web_volume_samples,"scale":web_render_budget.scale,"reflection_steps":web_render_budget.reflection_steps}))

func select_web_control(choice:OptionButton,id:int):
	if is_instance_valid(choice):
		var idx=choice.get_item_index(id)
		if idx>=0:choice.select(idx)

func sync_web_controls():
	select_web_control(web_scale_choice,0 if web_render_budget.auto_scale else roundi(web_render_budget.scale*100.))
	select_web_control(web_samples_choice,web_volume_samples)
	select_web_control(web_reflection_choice,100 if web_render_budget.auto_reflection else web_render_budget.reflection_steps)

func apply_web_quality(index:int,remember:bool=true):
	if not OS.has_feature("web"):return
	web_quality=clampi(index,0,3)
	web_scale_override=-1;web_reflection_override=-2
	web_volume_samples=WEB_QUALITY_VOLUME[web_quality]
	web_render_budget.apply_preset(get_window(),web_quality)
	var scene=get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("set_web_quality"):scene.call("set_web_quality",web_quality,web_volume_samples)
	sync_web_controls()
	if remember:save_web_quality()

func restore_web_quality():
	var raw=str(JavaScriptBridge.eval("(()=>{try{return localStorage.getItem('chemlab.webGraphics.v2') || ''}catch(_){return ''}})()"))
	var stored:Variant=JSON.parse_string(raw) if not raw.is_empty() else null
	# Start existing installs in the safe baseline, not a stale heavy preset.
	apply_web_quality(clampi(int(stored.get("preset",1)),0,3) if stored is Dictionary else 1,false)
	if stored is Dictionary:
		web_scale_override=int(stored.get("scale",-1));web_reflection_override=int(stored.get("steps",-2))
		web_volume_samples=clampi(int(stored.get("samples",WEB_QUALITY_VOLUME[web_quality])),12,64)
		if web_scale_override in [0,40,50,65,72,80,90,100,125,150]:web_render_budget.select_scale(get_window(),web_scale_override)
		if web_reflection_override in [-1,0,8,12,16,24,32,48]:web_render_budget.select_reflections(get_window(),web_reflection_override)
	save_web_quality()
func _ready():
	web_render_budget.configure(get_window())
	if OS.has_feature("web"):
		restore_web_quality()
	layer=20
	var canvas=full_canvas(self)
	var bar=PanelContainer.new();nav_bar=bar;canvas.add_child(bar);bar.offset_left=0.;bar.offset_top=0.;bar.offset_right=116.;bar.offset_bottom=51.;bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var brand_bg=StyleBoxFlat.new();brand_bg.bg_color=Color(.08,.095,.105,.77);brand_bg.corner_radius_bottom_right=9
	brand_bg.content_margin_left=7.;brand_bg.content_margin_top=4.;brand_bg.content_margin_right=6.;brand_bg.content_margin_bottom=4.
	bar.add_theme_stylebox_override("panel",brand_bg)
	var row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",5);bar.add_child(row)
	# A small structural-formula mark: one six-membered carbon ring, alternating bonds.
	var ring=TextureRect.new();ring.mouse_filter=Control.MOUSE_FILTER_IGNORE;ring.custom_minimum_size=Vector2(26.,26.);ring.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;ring.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var ring_svg=Image.new();ring_svg.load_svg_from_string('<svg width="32" height="32" viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg"><g fill="none" stroke="#9bdad4" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M16 3 27 9.5V22.5L16 29 5 22.5V9.5Z M8.7 11.6l7.3-4.3m7.4 4.3v8.7m-14.7 0 7.3 4.3"/></g></svg>');ring.texture=ImageTexture.create_from_image(ring_svg);row.add_child(ring)
	var titles=VBoxContainer.new();titles.mouse_filter=Control.MOUSE_FILTER_IGNORE;titles.add_theme_constant_override("separation",0);row.add_child(titles)
	var brand=heading("ChemLab",16,Color("f4f8fb"));brand.mouse_filter=Control.MOUSE_FILTER_IGNORE;titles.add_child(brand)
	# Version is baked into the Rust bridge by Cargo for both native and Web.
	var version="unknown"
	if ClassDB.class_exists("SandboxWorld"):
		var bridge=ClassDB.instantiate("SandboxWorld")
		version=str(bridge.app_version())
	diagnostic_version=version
	var version_label=heading("v"+version,10,Color("bacbd1"));version_label.mouse_filter=Control.MOUSE_FILTER_IGNORE;titles.add_child(version_label)
	print("LAB_VERSION ",version)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.chemlabPreparing && window.chemlabPreparing("+JSON.stringify(version)+")")
	build_compute_overlay(canvas)
	build_registry_button(canvas)
	update_layout_for_device()
	get_tree().scene_changed.connect(func():
		var scene=get_tree().current_scene
		if scene!=null:reset_solver_report(scene))
	prewarm_assets.call_deferred()
	if "--molecule-inspector-smoke" in OS.get_cmdline_user_args():molecule_inspector_smoke.call_deferred()
	if "--registry-browser-smoke" in OS.get_cmdline_user_args():registry_browser_smoke.call_deferred()
	if "--registry-mobile-smoke" in OS.get_cmdline_user_args():registry_mobile_smoke.call_deferred()

# The main sandbox explicitly signals completion of its synchronous setup.
# Wait for the next rendered frame before giving the HTML shell control.
func notify_lab_playable(owner:Node):
	if not OS.has_feature("web"):return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_instance_valid(owner) or get_tree().current_scene!=owner:return
	JavaScriptBridge.eval("window.chemlabReady && window.chemlabReady()")
	print("LAB_WEB_READY")

func build_compute_overlay(canvas:Control):
	compute_device_available=not OS.has_feature("web") and RenderingServer.get_current_rendering_method()!="gl_compatibility"
	var config=ConfigFile.new();config.load(COMPUTE_CONFIG)
	compute_requested_gpu=compute_device_available and bool(config.get_value("compute","prefer_gpu",true))
	var panel=PanelContainer.new();compute_panel=panel;canvas.add_child(panel)
	panel.anchor_left=0.;panel.anchor_right=0.;panel.anchor_top=1.;panel.anchor_bottom=1.
	panel.offset_left=8.;panel.offset_right=192.;panel.offset_top=-30.;panel.offset_bottom=-8.
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	debug_style=panel_style(3.);debug_style.content_margin_top=1.;debug_style.content_margin_bottom=1.;debug_style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel",debug_style)
	var column=VBoxContainer.new();column.mouse_filter=Control.MOUSE_FILTER_IGNORE;column.add_theme_constant_override("separation",1);panel.add_child(column)
	# RTX has its own existing Settings panel. Web settings are independent
	# of GPU compute support and expose only the appropriate install option.
	var web_settings=OS.has_feature("web")
	if web_settings or (compute_device_available and "--raytrace-preview" not in OS.get_cmdline_user_args() and "--nvidia-pt-preview" not in OS.get_cmdline_user_args()):
		solver_settings_button=Button.new();solver_settings_button.text="Settings";solver_settings_button.position=Vector2(124.,8.);canvas.add_child(solver_settings_button)
		solver_settings_dialog=AcceptDialog.new();solver_settings_dialog.title="Settings" if web_settings else "Simulation settings";add_child(solver_settings_dialog)
		var settings=VBoxContainer.new();settings.custom_minimum_size.x=260.;solver_settings_dialog.add_child(settings)
		if web_settings:
			solver_settings_button.text=""
			solver_settings_button.tooltip_text="Settings"
			solver_settings_button.position=Vector2(122.,11.)
			solver_settings_button.custom_minimum_size=Vector2(40.,36.)
			solver_settings_button.size=Vector2(40.,36.)
			solver_settings_button.focus_mode=Control.FOCUS_NONE
			solver_settings_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
			var gear=Image.new();gear.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="#a9e1ed" stroke-width="1.7" stroke-linejoin="round"><path d="M10 3h4l.6 2.7 2 .9 2.4-1.4 2.8 2.8-1.4 2.4.9 2 2.7.6v4l-2.7.6-.9 2 1.4 2.4-2.8 2.8-2.4-1.4-2 .9-.6 2.7h-4l-.6-2.7-2-.9-2.4 1.4-2.8-2.8 1.4-2.4-.9-2-2.7-.6v-4l2.7-.6.9-2-1.4-2.4 2.8-2.8 2.4 1.4 2-.9Z" transform="translate(2 0) scale(.83)"/><circle cx="12" cy="12" r="3.1"/></g></svg>')
			solver_settings_button.icon=ImageTexture.create_from_image(gear)
			var quality_label=Label.new();quality_label.text="Graphics quality";settings.add_child(quality_label)
			var quality_choice=OptionButton.new();quality_choice.custom_minimum_size=Vector2(220.,42.);settings.add_child(quality_choice)
			for quality in WEB_QUALITY_NAMES:quality_choice.add_item(quality)
			quality_choice.select(web_quality)
			quality_choice.item_selected.connect(func(index:int):apply_web_quality(index))
			var resolution_label=Label.new();resolution_label.text="3D resolution";settings.add_child(resolution_label)
			web_scale_choice=OptionButton.new();settings.add_child(web_scale_choice)
			if web_render_budget.mobile:web_scale_choice.add_item("Auto (Android)",0)
			for pct in [40,50,65,72,80,90,100,125,150]:web_scale_choice.add_item(str(pct)+"%",pct)
			web_scale_choice.item_selected.connect(func(idx:int):
				web_scale_override=web_scale_choice.get_item_id(idx);web_render_budget.select_scale(get_window(),web_scale_override);save_web_quality())
			var sample_label=Label.new();sample_label.text="Volume optics samples";settings.add_child(sample_label)
			web_samples_choice=OptionButton.new();settings.add_child(web_samples_choice)
			for samples in [12,24,40,64]:web_samples_choice.add_item(str(samples),samples)
			web_samples_choice.item_selected.connect(func(idx:int):
				web_volume_samples=web_samples_choice.get_item_id(idx)
				var scene=get_tree().current_scene
				if is_instance_valid(scene) and scene.has_method("set_web_volume_samples"):scene.call("set_web_volume_samples",web_volume_samples)
				save_web_quality())
			var reflection_label=Label.new();reflection_label.text="Screen reflections";settings.add_child(reflection_label)
			web_reflection_choice=OptionButton.new();settings.add_child(web_reflection_choice)
			if web_render_budget.mobile:web_reflection_choice.add_item("Auto (Android)",100)
			web_reflection_choice.add_item("Off (analytic)",0)
			for steps in [8,12,16,24,32,48]:web_reflection_choice.add_item(str(steps)+" steps",steps)
			web_reflection_choice.item_selected.connect(func(idx:int):
				web_reflection_override=web_reflection_choice.get_item_id(idx)
				if web_reflection_override==100:web_reflection_override=-1
				web_render_budget.select_reflections(get_window(),web_reflection_override)
				var scene=get_tree().current_scene
				if is_instance_valid(scene) and scene.has_method("set_web_quality"):scene.call("set_web_quality",web_quality,web_volume_samples)
				save_web_quality())
			sync_web_controls()
			settings.add_child(preload("res://lab_web_install.gd").new())
		elif compute_device_available:add_compute_setting(settings)
		solver_settings_button.pressed.connect(func():solver_settings_dialog.popup_centered())
	# The scenario/save toolbar is on canvas layer 21; a modal must sit above it.
	var modal_layer=CanvasLayer.new();modal_layer.layer=30;add_child(modal_layer)
	var modal_canvas=full_canvas(modal_layer)
	var backdrop=ColorRect.new();backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);backdrop.color=Color(0.,0.,0.,.42);backdrop.mouse_filter=Control.MOUSE_FILTER_STOP;modal_canvas.add_child(backdrop);backdrop.hide()
	molecule_inspector=MOLECULE_INSPECTOR.new();modal_canvas.add_child(molecule_inspector)
	molecule_inspector.visibility_changed.connect(func():backdrop.visible=molecule_inspector.visible)
	molecule_inspector.anchor_left=.5;molecule_inspector.anchor_right=.5;molecule_inspector.anchor_top=.5;molecule_inspector.anchor_bottom=.5
	molecule_inspector.offset_left=-260.;molecule_inspector.offset_right=260.;molecule_inspector.offset_top=-215.;molecule_inspector.offset_bottom=215.
	molecule_inspector.hide()
	molecule_hover=MOLECULE_HOVER.new();canvas.add_child(molecule_hover)
	solver_title=heading("",10,Color("d9edf9"));column.add_child(solver_title)
	solver_details=heading("",10,Color("a7cbd4"));solver_details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(solver_details)
	solver_metrics=heading("",10,Color("a7cbd4"));solver_metrics.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(solver_metrics)
	solver_title.hide();solver_details.hide();solver_metrics.hide()
	diagnostic_graph=DiagnosticSparkline.new();diagnostic_graph.custom_minimum_size=Vector2(176.,18.);diagnostic_graph.mouse_filter=Control.MOUSE_FILTER_IGNORE;diagnostic_graph.clip_contents=true;column.add_child(diagnostic_graph)
	solver_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;solver_title.clip_text=true
	style_debug_focus();refresh_solver_overlay()

func build_registry_button(canvas:Control):
	registry_button=Button.new();registry_button.text="Registry";registry_button.tooltip_text="Inspect substance, reaction and model evidence (read only).";registry_button.custom_minimum_size=Vector2(86,28)
	registry_button.anchor_top=1.;registry_button.anchor_bottom=1.;registry_button.offset_left=8.;registry_button.offset_right=96.;registry_button.offset_top=-132.;registry_button.offset_bottom=-102.
	registry_button.add_theme_font_size_override("font_size",12);canvas.add_child(registry_button)
	diagnostic_toast=heading("",11,Color("8ae6b3"));canvas.add_child(diagnostic_toast)
	diagnostic_toast.anchor_top=1.;diagnostic_toast.anchor_bottom=1.;diagnostic_toast.offset_left=102.;diagnostic_toast.offset_right=194.;diagnostic_toast.hide()
	registry_browser=REGISTRY_BROWSER.new();add_child(registry_browser)
	registry_button.pressed.connect(registry_browser.open_registry)
	position_debug_hud()

func registry_mobile_smoke():
	set_process(false)
	var scene=get_tree().current_scene
	if is_instance_valid(scene):scene.set_process(false)
	var root=get_window();var rb=registry_browser;var ok=true
	for dims in [Vector2i(390,844),Vector2i(844,390),Vector2i(320,480)]:
		root.content_scale_size=dims;root.size=dims;compact_layout=true
		await get_tree().process_frame
		registry_button.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		var expected=get_viewport().get_visible_rect().size
		var fits=rb.mobile_root.size.is_equal_approx(expected) and rb.mobile_root.position.is_equal_approx(Vector2.ZERO)
		ok=ok and fits and rb.mobile_mode and rb.mobile_browse.visible and not rb.mobile_detail_scroll.visible and not rb.visible
		ok=ok and rb.mobile_list_scroll.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED and rb.mobile_list.size.x<=rb.mobile_list_scroll.size.x+.1
		if dims==Vector2i(390,844):
			var scroll=rb.mobile_list_scroll
			var point:Vector2=scroll.get_global_rect().position+Vector2(100,130)
			var record:String=rb.current
			var down=InputEventScreenTouch.new();down.position=point;down.pressed=true;get_viewport().push_input(down,true)
			var drag=InputEventScreenDrag.new();drag.position=point-Vector2(0,72);drag.relative=Vector2(0,-72);get_viewport().push_input(drag,true)
			var up=InputEventScreenTouch.new();up.position=drag.position;get_viewport().push_input(up,true)
			var amount:int=scroll.scroll_vertical
			ok=ok and amount>0 and scroll.is_processing() and rb.current==record and rb.mobile_browse.visible
			print("REGISTRY_SCROLL_SWIPE ",amount," inertia=",scroll.is_processing()," ok=",ok)
			scroll.velocity=0.;scroll.set_process(false)
		rb.mobile_search.text="potassium";rb._populate_mobile_list()
		ok=ok and rb.mobile_buttons.has("substance:potassium-metal")
		if rb.mobile_buttons.has("substance:potassium-metal"):
			if dims==Vector2i(390,844):
				await get_tree().process_frame
				var point:Vector2=rb.mobile_buttons["substance:potassium-metal"].get_global_rect().get_center()
				var down=InputEventScreenTouch.new();down.position=point;down.pressed=true;get_viewport().push_input(down,true)
				ok=ok and rb.mobile_browse.visible
				var up=InputEventScreenTouch.new();up.position=point;get_viewport().push_input(up,true)
			else:rb.mobile_buttons["substance:potassium-metal"].pressed.emit()
		await get_tree().process_frame
		ok=ok and rb.current=="substance:potassium-metal" and rb.mobile_detail_scroll.visible and not rb.mobile_browse.visible and rb.mobile_back.visible
		ok=ok and rb.mobile_detail_scroll.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED
		ok=ok and rb.mobile_record.get_child_count()>4 and rb.mobile_record.size.x<=rb.mobile_detail_scroll.size.x+.1
		# Expand interactions lazily, follow one actual registry reference.
		var related:Array=rb.index.records[rb.current].data.related_interactions
		if not related.is_empty():
			for card in rb.mobile_record.get_children():
				if not card is PanelContainer:continue
				var content=card.get_child(0)
				if content.get_child(0).text!="Interactions":continue
				for control in content.get_children():
					if control is Button and control.text.begins_with("Show "):control.pressed.emit();break
				var nested=content.get_child(content.get_child_count()-1)
				if nested is VBoxContainer and nested.get_child_count()>0:
					var child_rows=nested.get_child(0).get_child(0)
					for control in child_rows.get_children():
						if control is Button and control.text.begins_with("Open linked"):
							control.pressed.emit();break
				break
			await get_tree().process_frame
			ok=ok and rb.current==str(related[0].entry) and rb.mobile_record.size.x<=rb.mobile_detail_scroll.size.x+.1
		else:ok=false
		print("REGISTRY_MOBILE ",dims," viewport=",expected," overlay=",rb.mobile_root.size," detail=",rb.mobile_detail_scroll.size," fits=",fits," ok=",ok)
		rb.mobile_back.pressed.emit();ok=ok and rb.mobile_browse.visible and not rb.mobile_detail_scroll.visible
		rb.close_registry();ok=ok and not rb.is_open()
		rb.mobile_search.text=""
	print("REGISTRY_MOBILE_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func registry_browser_smoke():
	set_process(false);get_window().content_scale_size=Vector2i(1280,800);get_window().size=Vector2i(1280,800);compact_layout=false
	await get_tree().process_frame
	registry_button.pressed.emit()
	await get_tree().process_frame
	var rb=registry_browser
	var ok=rb.is_open() and rb.catalog_wide and rb.mobile_browse.visible and rb.mobile_detail_scroll.visible and rb.mobile_grid.columns>=2
	ok=ok and rb.index.registry.get("substances",[]).size()>10
	rb.mobile_search.text="calcium carbonate";rb._populate_mobile_list()
	ok=ok and rb.mobile_buttons.has("substance:calcium-carbonate")
	rb.mobile_search.text="water";rb._populate_mobile_list()
	rb.mobile_buttons["substance:water"].pressed.emit()
	await get_tree().process_frame
	ok=ok and rb.current=="substance:water" and rb.mobile_detail_scroll.visible and rb.mobile_browse.visible and rb.index.records[rb.current].data.has("related_interactions")
	var related:Array=rb.index.records[rb.current].data.related_interactions
	ok=ok and not related.is_empty()
	if not related.is_empty():
		rb.navigate(str(related[0].entry));rb.go_back();ok=ok and rb.current=="substance:water"
		rb.go_forward();ok=ok and rb.current.begins_with("interaction:")
	rb.mobile_search.text="";rb._populate_mobile_list()
	ok=ok and rb.mobile_rendered>20
	get_window().content_scale_size=Vector2i(755,540);get_window().size=Vector2i(755,540)
	await get_tree().process_frame
	ok=ok and not rb.catalog_wide and rb.mobile_detail_scroll.visible and not rb.mobile_browse.visible
	rb._show_browse()
	ok=ok and rb.mobile_browse.visible and not rb.mobile_detail_scroll.visible
	rb.close_registry();ok=ok and not rb.is_open()
	print("REGISTRY_BROWSER_SMOKE ",ok," entries=",rb.index.records.size()," columns=",rb.mobile_grid.columns)
	get_tree().quit(0 if ok else 2)

func style_debug_focus():
	if debug_style==null:return
	debug_style.bg_color=Color(.035,.06,.095,.63)
	debug_style.border_color=Color(.35,.52,.62,.34)
	for l in [solver_title,solver_metrics,solver_details]:l.add_theme_font_override("font",SCI.font());l.modulate.a=.95
	position_debug_hud()

func position_debug_hud():
	if not is_instance_valid(compute_panel):return
	var dims=get_viewport().get_visible_rect().size
	var bottom=64. if compact_layout else 8.
	var height=DIAGNOSTIC_HUD_HEIGHT
	compute_panel.offset_left=8.;compute_panel.offset_right=minf(192.,dims.x-8.)
	compute_panel.offset_top=-bottom-height;compute_panel.offset_bottom=-bottom
	compute_panel.visible=not debug_suspended
	if is_instance_valid(registry_button):registry_button.offset_top=-bottom-height-35.;registry_button.offset_bottom=-bottom-height-5.
	if is_instance_valid(diagnostic_toast):diagnostic_toast.offset_top=-bottom-height-28.;diagnostic_toast.offset_bottom=-bottom-height-5.
	if debug_suspended:cancel_diagnostic_pointer()

func set_debug_suspended(on:bool):
	debug_suspended=on
	position_debug_hud()

func add_compute_setting(parent:Control):
	compute_toggle=CheckButton.new()
	compute_toggle.text="Prefer GPU simulation"
	compute_toggle.set_pressed_no_signal(compute_requested_gpu)
	compute_toggle.disabled=not compute_device_available
	compute_toggle.tooltip_text="Simulation solver preference. Actual backend appears in the debug HUD."
	compute_toggle.toggled.connect(user_compute_choice);parent.add_child(compute_toggle)

func user_compute_choice(want_gpu:bool):
	set_compute_backend(want_gpu)
	var config=ConfigFile.new();config.set_value("compute","prefer_gpu",want_gpu);config.save(COMPUTE_CONFIG)

func toggle_molecules():
	if molecule_inspector==null:return
	molecule_inspector.visible=not molecule_inspector.visible
	if molecule_inspector.visible:
		molecule_inspector.set_compact(compact_layout);update_molecule_inspector()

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

func set_compute_backend(want_gpu:bool):
	var actual=want_gpu and compute_device_available
	if compute_toggle!=null:compute_toggle.set_pressed_no_signal(actual)
	if compute_requested_gpu==actual:return
	compute_requested_gpu=actual
	compute_backend_changed.emit(actual)
	refresh_solver_overlay()

func report_solver(owner:Node,actual:String,settings:String,tick_ms:float,rate:float,model_s:float,step_s:float=.1,debt_s:float=0.,cap:bool=false,is_paused:bool=false):
	if owner==null or (solver_owner!=null and solver_owner.get_ref()!=owner):return
	solver_owner=weakref(owner);solver_actual=actual;solver_settings=settings
	var now:int=Time.get_ticks_usec()
	if solver_rate_clock==0 or model_s+0.001<solver_rate_model:
		solver_rate_clock=now;solver_rate_model=maxf(0.,model_s);solver_measured_rate=0.
	elif now-solver_rate_clock>=400000:
		solver_measured_rate=maxf(0.,model_s-solver_rate_model)*1000000./float(now-solver_rate_clock)
		solver_rate_clock=now;solver_rate_model=model_s
	solver_tick_ms=maxf(0.,tick_ms);solver_rate=maxf(0.,rate);solver_time=maxf(0.,model_s)
	solver_step_s=maxf(.000001,step_s);solver_debt_s=maxf(0.,debt_s);solver_cap=cap;solver_paused=is_paused

func reset_solver_report(owner:Node):
	if solver_owner!=null and solver_owner.get_ref()==owner:return
	solver_owner=weakref(owner)
	solver_actual="CPU | unregistered"
	solver_settings="GPU implementation not registered" if compute_device_available else "Compatibility renderer (CPU)"
	solver_tick_ms=0.;solver_rate=0.;solver_time=0.;solver_rate_clock=0;solver_rate_model=0.;solver_measured_rate=0.;solver_debt_s=0.;solver_cap=false;solver_paused=false
	refresh_solver_overlay()

# Four tiny historical traces, no pointer interception. Fixed bounded memory
# and redrawing only when metrics are sampled (~3 Hz), not each render frame.
class DiagnosticSparkline extends Control:
	const N=24
	const COLORS=[Color("8bcce6"),Color("dec28f"),Color("8bdab3"),Color("bea5e4")]
	const BAD=Color("fa806b")
	const LIMIT=Color(.92,.58,.25,.67)
	var history:Array[PackedFloat32Array]=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
	var budgets:Array[PackedFloat32Array]=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
	var captions:Array[String]=["FPS —","ms —","SIM —","CPU —"]
	var bad_now:Array[bool]=[false,false,false,false]
	var sample_clock=0
	static func violates(i:int,value:float,limit:float)->bool:
		if limit<0.:return false
		return value<limit if i in [0,2] else value>limit
	func update_values(fps:float,frame_ms:float,model_speed:float,tick_ms:float,backend:String,requested:float,step_seconds:float,paused:bool,append_history=true):
		# Fixed, physically meaningful axes. The model and tick traces are
		# fractions of their requested wall-clock budgets, not arbitrary units.
		var active=not paused and requested>.000001
		var model_pct=100.*model_speed/requested if active else -1.
		var tick_pct=100.*tick_ms*requested/maxf(.000001,1000.*step_seconds) if active else -1.
		var values=[fps,frame_ms,model_pct,tick_pct]
		var thresholds=[30.,1000./30.,100. if active else -1.,100. if active else -1.]
		var lag=clampi(roundi(model_pct-100.),-100,999) if active else 0
		var lag_text=("%+d%%"%lag) if active else "—"
		captions=["FPS %d"%clampi(roundi(fps),0,999),"ms >99" if frame_ms>=100. else "ms %.1f"%frame_ms,"SIM "+lag_text,backend+" >99" if tick_ms>=100. else "%s %.1f"%[backend,tick_ms]]
		for i in 4:bad_now[i]=violates(i,values[i],thresholds[i])
		var now=Time.get_ticks_msec()
		if append_history and (sample_clock==0 or now-sample_clock>=500):
			sample_clock=now
			for i in 4:
				var series:PackedFloat32Array=history[i]
				var limits:PackedFloat32Array=budgets[i]
				series.append(values[i]);limits.append(thresholds[i])
				if series.size()>N:series.remove_at(0);limits.remove_at(0)
				history[i]=series;budgets[i]=limits
		queue_redraw()
	func _draw():
		var font=ThemeDB.fallback_font
		var width=size.x*.25
		var bottom=size.y-1.
		var top=10.
		for i in 4:
			var x=float(i)*width
			var tint:Color=COLORS[i]
			var caption_color=BAD if bad_now[i] else tint
			draw_string(font,Vector2(x+1.,8.5),captions[i],HORIZONTAL_ALIGNMENT_LEFT,width-2.,9,caption_color)
			if bad_now[i]:draw_string(font,Vector2(x+1.3,8.5),captions[i],HORIZONTAL_ALIGNMENT_LEFT,width-2.,9,caption_color)
			draw_line(Vector2(x+1.,bottom),Vector2(x+width-2.,bottom),Color(.25,.35,.42,.50),1.)
			var series:PackedFloat32Array=history[i]
			var limits:PackedFloat32Array=budgets[i]
			if series.size()<2:continue
			# All axes are constant across time and across windows; outliers clip.
			var hi:float=[120.,66.67,120.,200.][i]
			var old_x=0.;var old_y=0.;var old_limit_y=0.
			for j in series.size():
				var xx=x+1.+float(j+N-series.size())/float(N-1)*(width-3.)
				var yy=lerpf(bottom,top,clampf(series[j]/hi,0.,1.))
				var limit_y=lerpf(bottom,top,clampf(limits[j]/hi,0.,1.))
				if j>0:
					if limits[j]>=0. and limits[j-1]>=0.:draw_line(Vector2(old_x,old_limit_y),Vector2(xx,limit_y),LIMIT,.8)
					var bad=violates(i,series[j],limits[j]) or violates(i,series[j-1],limits[j-1])
					if series[j]>=0. and series[j-1]>=0.:draw_line(Vector2(old_x,old_y),Vector2(xx,yy),BAD if bad else tint,1. if bad else .8,true)
				old_x=xx;old_y=yy;old_limit_y=limit_y

func refresh_solver_overlay(append_history=true):
	if solver_title==null:return
	var fps=Engine.get_frames_per_second()
	var frame_ms=1000./float(fps) if fps>0 else 0.
	var platform="Web" if OS.has_feature("web") else "Native"
	var rendering=RenderingServer.get_current_rendering_method()
	var backend="CPU" if solver_actual.begins_with("CPU") else solver_actual
	var scene=get_tree().current_scene
	var render_info:Dictionary=scene.call("render_diagnostics") if is_instance_valid(scene) and scene.has_method("render_diagnostics") else {}
	var render_mode=str(render_info.get("mode","GL" if rendering=="gl_compatibility" else "3D"))
	var solver_short="CPU" if backend=="CPU" else "GPU"
	if is_instance_valid(diagnostic_graph):diagnostic_graph.update_values(float(fps),frame_ms,solver_measured_rate,solver_tick_ms,solver_short,solver_rate,solver_step_s,solver_paused,append_history)
	solver_title.text="%d FPS · %s %.1fms · %s"%[fps,solver_short,solver_tick_ms,render_mode]
	solver_details.text="%d FPS  |  %.1f ms/frame\nt %.1f s  |  %.2f / %.2fx%s"%[fps,frame_ms,solver_time,solver_measured_rate,solver_rate," paused" if solver_paused else ""]
	var ticks=solver_measured_rate/solver_step_s
	solver_metrics.text="%.2f ms/tick  |  %.1f ticks/s\nQueue %.2f s%s"%[solver_tick_ms,ticks,solver_debt_s," capped" if solver_cap else ""]
	if OS.has_feature("web"):solver_metrics.text+="\n"+RENDER_SCALE.hud_line(get_window())
	# Clipboard contains only the current values, not the graph history.
	diagnostic_full_text="ChemLab %s | %s %s | %d FPS, frame %.1f ms | %s sim %.2f/%.2fx, tick %.2f ms"%[diagnostic_version,platform,render_mode,fps,frame_ms,solver_short,solver_measured_rate,solver_rate,solver_tick_ms]
	if float(render_info.get("gpu_ms",0.))>0.:diagnostic_full_text+=" | GPU %.1f ms"%float(render_info["gpu_ms"])
	diagnostic_full_text=diagnostic_full_text.left(200)
	solver_title.add_theme_color_override("font_color",Color("f1d7a4") if solver_cap else Color("b8dce8"))

func _process(delta):
	web_render_budget.update(get_window(),delta)
	update_diagnostic_hold()
	update_inspector(delta)
	var now=Time.get_ticks_msec()
	if now-debug_refresh_clock>=300:
		debug_refresh_clock=now
		update_layout_for_device()
		update_molecule_inspector()
		if Time.get_ticks_usec()-solver_rate_clock>1200000:solver_measured_rate=0.
		refresh_solver_overlay()

func diagnostic_hold_pending()->bool:return not diagnostic_pointer.is_empty()
func cancel_diagnostic_pointer():
	diagnostic_pointer.clear()

func observe_diagnostic_pointer(event:InputEvent,start_allowed:bool)->bool:
	if not is_instance_valid(compute_panel) or not compute_panel.visible:return false
	var id=-999
	var pressed=false
	var released=false
	var moving=false
	var cancelled=false
	var pos=Vector2.ZERO
	if event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION and event.button_index==MOUSE_BUTTON_LEFT:
		id=-100;pressed=event.pressed;released=not event.pressed;cancelled=event.canceled;pos=event.position
	elif event is InputEventMouseMotion and event.device!=InputEvent.DEVICE_ID_EMULATION:
		id=-100;moving=true;pos=event.position
	elif event is InputEventScreenTouch:
		id=event.index;pressed=event.pressed;released=not event.pressed;cancelled=event.canceled;pos=event.position
	elif event is InputEventScreenDrag:
		id=event.index;moving=true;pos=event.position
	else:return false
	if pressed:
		if not diagnostic_pointer.is_empty():cancel_diagnostic_pointer();return false
		if start_allowed and compute_panel.get_global_rect().has_point(pos):
			diagnostic_pointer={"id":id,"point":pos,"since":Time.get_ticks_msec(),"duration":DIAGNOSTIC_HOLD_MOUSE_MS if id==-100 else DIAGNOSTIC_HOLD_TOUCH_MS}
		return false
	if diagnostic_pointer.is_empty() or int(diagnostic_pointer["id"])!=id:return false
	if cancelled or pos.distance_to(diagnostic_pointer["point"])>DIAGNOSTIC_POINTER_SLOP:
		cancel_diagnostic_pointer();return false
	if released:
		var armed=Time.get_ticks_msec()-int(diagnostic_pointer["since"])>=int(diagnostic_pointer["duration"])
		cancel_diagnostic_pointer()
		if armed:copy_diagnostics();return true
	return false

func copy_diagnostics():
	refresh_solver_overlay(false)
	if OS.has_feature("web"):
		# execCommand supports a user-initiated copy even on many plain HTTP
		# LAN origins where the asynchronous clipboard API is unavailable.
		var script="(function(t){var a=document.createElement('textarea');a.value=t;a.style.cssText='position:fixed;left:-9999px;top:0;opacity:0';document.body.appendChild(a);var prev=document.activeElement;a.select();var ok=false;try{ok=document.execCommand('copy')}catch(e){}a.remove();if(prev&&prev.focus)prev.focus({preventScroll:true});if(ok)return 'copied';if(navigator.clipboard&&navigator.clipboard.writeText){window.chemlabDiagnosticCopy='pending';navigator.clipboard.writeText(t).then(function(){window.chemlabDiagnosticCopy='copied'},function(){window.chemlabDiagnosticCopy='blocked'});return 'pending'}return 'blocked'})(%s)"%JSON.stringify(diagnostic_full_text)
		var result=str(JavaScriptBridge.eval(script))
		diagnostic_clipboard_pending=result=="pending"
		if diagnostic_clipboard_pending:diagnostic_clipboard_poll=Time.get_ticks_msec();return
		show_diagnostic_copy_result(result=="copied")
	else:
		DisplayServer.clipboard_set(diagnostic_full_text);show_diagnostic_copy_result(true)

func show_diagnostic_copy_result(ok:bool):
	var now=Time.get_ticks_msec()
	if ok:diagnostic_flash_until=now+500
	diagnostic_toast_until=now+850
	diagnostic_toast.text="Copied" if ok else "Copy blocked"
	diagnostic_toast.add_theme_color_override("font_color",Color("8ae6b3") if ok else Color("f1d7a4"))
	diagnostic_toast.show()

func update_diagnostic_hold():
	if not is_instance_valid(compute_panel):return
	var now=Time.get_ticks_msec()
	if diagnostic_clipboard_pending and now-diagnostic_clipboard_poll>=100:
		diagnostic_clipboard_poll=now
		var result=str(JavaScriptBridge.eval("window.chemlabDiagnosticCopy || 'blocked'"))
		if result!="pending":diagnostic_clipboard_pending=false;show_diagnostic_copy_result(result=="copied")
	if is_instance_valid(diagnostic_toast) and diagnostic_toast.visible and now>=diagnostic_toast_until:diagnostic_toast.hide()
	var glow=clampf(float(diagnostic_flash_until-now)/500.,0.,1.)
	if not diagnostic_pointer.is_empty():
		var elapsed=now-int(diagnostic_pointer["since"])
		var duration=int(diagnostic_pointer["duration"])
		if elapsed>=150:glow=maxf(glow,smoothstep(150.,float(duration),float(elapsed))*.8)
	if absf(glow-diagnostic_last_glow)<.004:return
	diagnostic_last_glow=glow
	debug_style.bg_color=Color(.035,.06,.095,.63).lerp(Color(.07,.40,.23,.88),glow)
	debug_style.border_color=Color(.35,.52,.62,.34).lerp(Color(.40,.95,.59,.95),glow)

func full_canvas(parent:Node)->Control:
	var c=Control.new();parent.add_child(c);c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);c.mouse_filter=Control.MOUSE_FILTER_IGNORE;return c

func panel_style(padding:float=12.)->StyleBoxFlat:
	var s=StyleBoxFlat.new();s.bg_color=Color(.035,.06,.095,.94);s.set_corner_radius_all(10);s.set_border_width_all(1);s.border_color=Color("3f5368");s.content_margin_left=padding;s.content_margin_right=padding;s.content_margin_top=padding;s.content_margin_bottom=padding;return s

func style_technical_hud(panel:PanelContainer):
	var style=panel_style(4.);style.bg_color=Color(.035,.06,.095,.46);style.border_color=Color(.24,.33,.41,.42);style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel",style)
	panel.mouse_entered.connect(func():style.bg_color=Color(.035,.06,.095,.95))
	panel.mouse_exited.connect(func():style.bg_color=Color(.035,.06,.095,.46))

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

func target_for_slot(scene:Node,slot:int)->Dictionary:
	return scene.call("molecule_target_for_slot",slot) if slot>=0 else {}
func pick_target(scene:Node,point:Vector2)->Dictionary:
	hover_queries+=1
	return scene.call("molecule_target_at",point)
func sample_target(scene:Node,target:Dictionary)->Dictionary:
	sample_queries+=1
	return scene.call("molecule_sample_for",target)
func refresh_card(scene:Node,target:Dictionary):
	var s=sample_target(scene,target)
	if s.is_empty():
		if inspector_mode>0:hide_touch_summary()
		else:molecule_hover.hide()
		return
	var dashboard:Dictionary=scene.call("molecule_dashboard_for",target,s) if scene.has_method("molecule_dashboard_for") else {}
	molecule_hover.set_sample(s,dashboard)
	var actions:Array=scene.call("molecule_actions_for",target) if molecule_hover.is_interactive() and scene.has_method("molecule_actions_for") else []
	molecule_hover.set_actions(actions)
	molecule_hover.set_view_pin(scene.call("view_pin_state",target) if scene.has_method("view_pin_state") else {})
func toggle_inspector_actions():
	if inspector_mode==0 or touch_owner==null:return
	var scene=touch_owner.get_ref()
	if scene==null:return
	inspector_actions_open=true;refresh_card(scene,inspector_target);avoid_scene_overlay(scene)
func context_at(owner:Node,point:Vector2):
	if not is_instance_valid(owner) or owner!=get_tree().current_scene:return
	var target=pick_target(owner,point)
	if target.is_empty():return
	inspect_target(owner,target,point,true)
func toggle_inspector_view_pin():
	if inspector_mode==0 or touch_owner==null:return
	var scene=touch_owner.get_ref()
	if scene==null or scene!=get_tree().current_scene or not scene.has_method("toggle_view_pin"):return
	scene.call("toggle_view_pin",inspector_target.duplicate())
	refresh_card(scene,inspector_target)
func invoke_inspector_action(action:String):
	if inspector_mode==0 or touch_owner==null:return
	var scene=touch_owner.get_ref()
	if scene==null or scene!=get_tree().current_scene or not scene.has_method("molecule_action"):return
	scene.call("molecule_action",inspector_target.duplicate(),action)
	if inspector_mode>0 and touch_owner!=null:refresh_card(scene,inspector_target)
func invoke_inspector_value(action:String,value:float):
	if inspector_mode==0 or touch_owner==null:return
	var scene=touch_owner.get_ref()
	if scene==null or scene!=get_tree().current_scene or not scene.has_method("molecule_control"):return
	scene.call("molecule_control",inspector_target.duplicate(),action,value)
func hover_pick(scene:Node,cursor:Vector2)->Dictionary:
	if inspector_mode>0 or compact_layout or molecule_inspector.visible:return {}
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):return {}
	if not scene.call("world_area",cursor) or not scene.call("can_inspect"):return {}
	return pick_target(scene,cursor)
func update_inspector(delta:float):
	if molecule_hover==null:return
	var scene=get_tree().current_scene
	if scene==null or not scene.has_method("molecule_target_at") or molecule_inspector.visible:molecule_hover.hide();return
	var cursor=get_viewport().get_mouse_position();var dims=get_viewport().get_visible_rect().size
	hover_tick+=delta;sample_tick+=delta
	if inspector_mode>0:
		if touch_owner==null or touch_owner.get_ref()!=scene:hide_touch_summary();return
		if sample_tick>=SAMPLE_INTERVAL:sample_tick=0.;refresh_card(scene,inspector_target)
		molecule_hover.position_pinned(dims)
		return
	if hover_tick>=PICK_INTERVAL:
		hover_tick=0.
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
	if molecule_hover.visible:molecule_hover.position_pinned(dims)
func avoid_scene_overlay(scene:Node):
	if scene.has_method("inspector_exclusion_rect"):molecule_hover.avoid_overlay(scene.call("inspector_exclusion_rect"))
func world_anchor(scene:Node,target:Dictionary)->Variant:
	return scene.call("molecule_anchor_for",target)
func toggle_world_inspector():
	if inspector_mode==0 or touch_owner==null:return
	var scene=touch_owner.get_ref()
	if scene==null:return
	if inspector_mode==2:inspector_mode=1;molecule_hover.set_mode(1);return
	if world_anchor(scene,inspector_target)==null:return
	inspector_mode=2;molecule_hover.set_mode(2)
func inspect_target(owner:Node,target:Dictionary,point:Vector2,editing=false,touch_input=false):
	if inspector_mode==2 and not editing:return # pinned card survives other world clicks
	if target.is_empty():
		hide_touch_summary();return
	var mobile=touch_input or mobile_inspector_device()
	var same=inspector_target==target and touch_owner!=null and touch_owner.get_ref()==owner
	var now=Time.get_ticks_msec()
	if mobile and not editing:
		editing=same and inspector_mode==3 and now-inspector_tap_ms<=430
		inspector_tap_ms=now
		if same and inspector_mode==1:
			hide_touch_summary();return
	elif not editing and same and inspector_mode==1:
		hide_touch_summary();return
	dismissed_target.clear()
	inspector_mode=3 if mobile and not editing else 1
	inspector_actions_open=inspector_mode==1;inspector_target=target.duplicate();touch_owner=weakref(owner);touch_slot=int(target.get("slot",-1));molecule_hover.set_mode(inspector_mode)
	sample_tick=0.;refresh_card(owner,inspector_target)
	molecule_hover.position_pinned(get_viewport().get_visible_rect().size)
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
func mobile_inspector_device()->bool:
	if OS.has_feature("web"):return bool(JavaScriptBridge.eval("/Android|iPhone|iPad/i.test(navigator.userAgent) || (navigator.maxTouchPoints>1 && Math.min(screen.width,screen.height)<=900)"))
	return OS.has_feature("mobile")
func update_layout_for_device():
	var physical=DisplayServer.window_get_size()
	var logical=Vector2(physical)
	if OS.has_feature("web"):
		logical=Vector2(float(JavaScriptBridge.eval("window.innerWidth")),float(JavaScriptBridge.eval("window.innerHeight")))
	elif OS.has_feature("mobile"):
		var dpi=clampf(float(DisplayServer.screen_get_dpi())/160.,1.,4.)
		logical/=dpi
	var on=logical.x<940. or logical.y<590.
	var touch_inspector=mobile_inspector_device()
	if molecule_hover!=null and molecule_hover.touch_mode!=touch_inspector:molecule_hover.set_touch_mode(touch_inspector)
	var window=get_window()
	var target=Vector2i(maxi(320,roundi(logical.x)),maxi(260,roundi(logical.y))) if on else Vector2i(1280,800)
	var resized=window.content_scale_size!=target
	if resized:window.content_scale_size=target
	if resized:position_debug_hud()
	if molecule_hover!=null and (resized or molecule_hover.safe_area_dims!=Vector2(target)):molecule_hover.update_safe_area(Vector2(target))
	if compact_layout==on:
		if resized and on:
			compact_layout_changed.emit(on)
			if molecule_inspector!=null:molecule_inspector.set_compact(true)
		return
	compact_layout=on
	hide_touch_summary()
	if molecule_hover!=null:molecule_hover.set_touch_mode(touch_inspector)
	position_debug_hud()
	if molecule_inspector!=null and molecule_inspector.has_method("set_compact"):molecule_inspector.set_compact(on)
	compact_layout_changed.emit(on)
func pointer_over_shell(p:Vector2)->bool:
	if is_instance_valid(registry_browser) and registry_browser.is_open():return true
	if molecule_inspector!=null and molecule_inspector.visible:return true
	if is_instance_valid(solver_settings_dialog) and solver_settings_dialog.visible:return true
	for c in [nav_bar,registry_button,solver_settings_button,molecule_inspector,molecule_hover if molecule_hover!=null and molecule_hover.is_interactive() else null]:
		if c!=null and c.visible and c.get_global_rect().has_point(p):return true
	return false

func hide_touch_summary():
	if inspector_mode>0:dismissed_target=inspector_target.duplicate()
	touch_owner=null;touch_slot=-1;inspector_target.clear();hover_target.clear();inspector_mode=0;inspector_actions_open=false
	if molecule_hover!=null:molecule_hover.set_mode(0);molecule_hover.set_actions([]);molecule_hover.hide()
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
	molecule_inspector.set_compact(compact_layout)
	update_molecule_inspector()
	if slot>=0 and slot<molecule_inspector.records.size():
		molecule_inspector.selected=slot;molecule_inspector.scope.select(slot);molecule_inspector.refresh_cards()
func _input(event):
	if is_instance_valid(registry_browser) and registry_browser.mobile_mode and registry_browser.is_open() and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		registry_browser.mobile_escape();get_viewport().set_input_as_handled();return
	var scene=get_tree().current_scene
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			mouse_inspect_press.clear()
			if molecule_hover.is_interactive() and molecule_hover.visible and molecule_hover.get_global_rect().has_point(event.position):return
			if scene==null:return
			var world_ok=not pointer_over_shell(event.position)
			if scene.has_method("world_area"):world_ok=world_ok and scene.call("world_area",event.position)
			if scene.has_method("can_inspect"):world_ok=world_ok and scene.call("can_inspect")
			if world_ok and scene.has_method("uses_world_mouse_gesture") and scene.call("uses_world_mouse_gesture"):return
			mouse_inspect_press={"point":event.position,"owner":weakref(scene),"world":world_ok}
		else:
			var prev=mouse_inspect_press;mouse_inspect_press={}
			if not prev.is_empty() and prev["owner"].get_ref()==scene and event.position.distance_to(prev["point"])<=5.:
				if prev["world"]:
					inspect_at.call_deferred(scene,event.position)
				elif inspector_mode==1:hide_touch_summary()
		return
