extends CanvasLayer
# A single persistent navigation surface; experiment scenes keep their own solver.
const PATHS=["res://main.tscn","res://acid.tscn","res://gas.tscn","res://corrosion.tscn","res://ester.tscn","res://crystal.tscn","res://exchange.tscn","res://layers.tscn","res://alkylation.tscn","res://aldol.tscn","res://local_color.tscn","res://grignard.tscn"]
const NAMES=["Distill","Acid/base","Ammonia","Corrosion","Ester","Crystals","CO2","Viscosity","Alkylation","Aldol","Color","Grignard"]
var tabs:Array[Button]=[]
var switching=false
signal visual_mode_changed(realistic:bool)
var realistic_view=true

func _ready():
	layer=20
	var canvas=full_canvas(self)
	var bar=PanelContainer.new();canvas.add_child(bar);bar.anchor_right=1.;bar.offset_left=12.;bar.offset_top=9.;bar.offset_right=-12.;bar.offset_bottom=55.
	bar.add_theme_stylebox_override("panel",panel_style(8.))
	var row=HBoxContainer.new();row.add_theme_constant_override("separation",7);bar.add_child(row)
	var brand=heading("CHEMLAB",19,Color("eaf4ff"));brand.custom_minimum_size.x=87.;row.add_child(brand)
	var group=ButtonGroup.new()
	for i in PATHS.size():
		var b=Button.new();b.text=NAMES[i];b.toggle_mode=true;b.button_group=group;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.custom_minimum_size.y=34.;b.add_theme_font_size_override("font_size",12)
		b.add_theme_stylebox_override("normal",tab_style(Color("243143"),Color("34465b")))
		b.add_theme_stylebox_override("hover",tab_style(Color("34485d"),Color("7facc7")))
		b.add_theme_stylebox_override("pressed",tab_style(Color("21546a"),Color("78cce9")))
		b.tooltip_text="Open "+NAMES[i]+" | starts a fresh experiment";b.pressed.connect(open_tab.bind(i));row.add_child(b);tabs.append(b)
	var mode=CheckButton.new();mode.text="Real";mode.button_pressed=realistic_view;mode.tooltip_text="Realistic appearance when data allows; off shows diagnostic composition colors. Switching experiments resets the model.";mode.toggled.connect(func(on):realistic_view=on;mode.text="Real" if on else "Debug";visual_mode_changed.emit(on));row.add_child(mode)
	get_tree().scene_changed.connect(sync_selection)
	if "--navigation-smoke" in OS.get_cmdline_user_args():navigation_smoke.call_deferred()

func full_canvas(parent:Node)->Control:
	var c=Control.new();parent.add_child(c);c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);c.mouse_filter=Control.MOUSE_FILTER_IGNORE;return c

func panel_style(padding:float=12.)->StyleBoxFlat:
	var s=StyleBoxFlat.new();s.bg_color=Color(.035,.06,.095,.94);s.set_corner_radius_all(10);s.set_border_width_all(1);s.border_color=Color("3f5368");s.content_margin_left=padding;s.content_margin_right=padding;s.content_margin_top=padding;s.content_margin_bottom=padding;return s

func tab_style(bg:Color,border:Color)->StyleBoxFlat:
	var s=panel_style(6.);s.bg_color=bg;s.border_color=border;s.set_corner_radius_all(6);return s

func heading(t:String,font_size:int,color:Color)->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",font_size);l.add_theme_color_override("font_color",color);l.mouse_filter=Control.MOUSE_FILTER_IGNORE;return l

func sync_selection():
	var scene=get_tree().current_scene
	if scene==null:return
	var i=10 if scene.scene_file_path=="res://optics.tscn" else PATHS.find(scene.scene_file_path)
	if i>=0:tabs[i].set_pressed_no_signal(true)
	switching=false

func open_tab(i:int):
	if switching:return
	if get_tree().current_scene!=null and get_tree().current_scene.scene_file_path==PATHS[i]:
		sync_selection();return
	switching=true
	var result=get_tree().change_scene_to_file(PATHS[i])
	if result!=OK:push_error("Switch experiment failed: %s"%result);sync_selection()

func create_panels(owner:Node,title:String)->Array[VBoxContainer]:
	var layer=CanvasLayer.new();owner.add_child(layer)
	var canvas=full_canvas(layer)
	var left=PanelContainer.new();canvas.add_child(left);left.anchor_bottom=1.;left.offset_left=12.;left.offset_top=66.;left.offset_right=342.;left.offset_bottom=-12.;left.add_theme_stylebox_override("panel",panel_style())
	var scroll=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;left.add_child(scroll)
	var controls=VBoxContainer.new();controls.size_flags_horizontal=Control.SIZE_EXPAND_FILL;controls.add_theme_constant_override("separation",5);scroll.add_child(controls)
	controls.add_child(heading(title,17,Color("eaf4ff")));controls.add_child(heading("CONTROLS",11,Color("78cce9")));controls.add_child(HSeparator.new())
	var right=PanelContainer.new();canvas.add_child(right);right.anchor_left=1.;right.anchor_right=1.;right.offset_left=-318.;right.offset_right=-12.;right.offset_top=66.;right.add_theme_stylebox_override("panel",panel_style())
	var readings=VBoxContainer.new();readings.add_theme_constant_override("separation",7);right.add_child(readings);readings.add_child(heading("LIVE READINGS",12,Color("78cce9")));readings.add_child(HSeparator.new())
	# Called on initial scene load as well as transitions.
	var ix=10 if owner.scene_file_path=="res://optics.tscn" else PATHS.find(owner.scene_file_path)
	if ix>=0 and ix<tabs.size():tabs[ix].set_pressed_no_signal(true)
	return [controls,readings]

func navigation_smoke():
	while get_tree().current_scene==null:await get_tree().process_frame
	for i in [0,2,3,4,5,6,7,8,9,10,11,1]:
		if get_tree().current_scene.scene_file_path!=PATHS[i]:
			tabs[i].pressed.emit();await get_tree().scene_changed
		await get_tree().process_frame
		if get_tree().current_scene.scene_file_path!=PATHS[i] or not tabs[i].button_pressed:push_error("NAVIGATION_FAILED");get_tree().quit(2);return
		realistic_view=false;visual_mode_changed.emit(false);await get_tree().process_frame
		realistic_view=true;visual_mode_changed.emit(true);await get_tree().process_frame
		print("NAVIGATION_OK ",NAMES[i])
	get_tree().quit(0)
