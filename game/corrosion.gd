extends Node3D
const RUST_SHADER=preload("res://shaders/rust_coupon.gdshader")
const SECONDS_PER_DAY=86400.
const YEAR=365.*86400.
const SCALES=[1.,60.,3600.,86400.,604800.,2592000.]
var world
var camera:Camera3D
var coupon_mat:ShaderMaterial
var stats_label:Label
var atmosphere_label:Label
var status_label:Label
var air_selector:OptionButton
var speed_selector:OptionButton
var pause_button:Button
var paused=false
var yaw=.42
var pitch=.43
var distance=8.6
var rate=86400.
var refresh=0.
func _ready():
	if not ClassDB.class_exists("CorrosionWorld"):push_error("CorrosionWorld missing");get_tree().quit(1);return
	world=ClassDB.instantiate("CorrosionWorld");world.reset(false);build_scene();build_ui();update_camera();update_visuals()
	if "--corrosion-smoke" in OS.get_cmdline_user_args():
		world.advance(YEAR);var a:PackedFloat32Array=world.stats();world.reset(true);world.advance(YEAR);var b:PackedFloat32Array=world.stats();print("CORROSION_SMOKE_OK air=",a," vacuum=",b);get_tree().quit(0 if a[1]>0. and b[1]==0. else 2)
	if "--corrosion-preview" in OS.get_cmdline_user_args():world.advance(YEAR*.65);paused=true;update_visuals();capture_preview.call_deferred()
func mat(c:Color,rough:float=.4)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var mesh=BoxMesh.new();mesh.size=size;var mi=MeshInstance3D.new();mi.mesh=mesh;mi.material_override=m;mi.position=p;add_child(mi);return mi
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("182231");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d7e9ff");e.ambient_light_energy=.65;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env.environment=e;add_child(env)
	var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-48,-31,0);sun.light_energy=2.3;sun.shadow_enabled=true;add_child(sun)
	var fill=OmniLight3D.new();fill.position=Vector3(2,4,3);fill.light_color=Color("b0d6ec");fill.light_energy=2.2;fill.omni_range=14.;add_child(fill)
	camera=Camera3D.new();camera.current=true;camera.fov=43.;add_child(camera)
	var table=mat(Color("344452"));box(Vector3(12,.18,8.),Vector3(0,-.18,0),table)
	var steel=mat(Color("6a7e91"),.25);steel.metallic=.35;var dark=mat(Color("233442"));box(Vector3(5.4,.22,4.5),Vector3(0,.02,0),steel);box(Vector3(4.9,.1,4.0),Vector3(0,.16,0),dark)
	var glass=mat(Color(.44,.73,.84,.045),.12);glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.cull_mode=BaseMaterial3D.CULL_DISABLED;glass.render_priority=2
	for x in [-2.5,2.5]:
		for z in [-2.,2.]:box(Vector3(.055,3.1,.055),Vector3(x,1.75,z),steel)
	for y in [.2,3.3]:
		for x in [-2.5,2.5]:box(Vector3(.055,.055,4.05),Vector3(x,y,0.),steel)
		for z in [-2.,2.]:box(Vector3(5.05,.055,.055),Vector3(0.,y,z),steel)
	for x in [-2.5,2.5]:var m=box(Vector3(.008,3.1,4.0),Vector3(x,1.75,0.),glass);m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-2.,2.]:var m=box(Vector3(5.,3.1,.008),Vector3(0.,1.75,z),glass);m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lid=box(Vector3(5.,.02,4.),Vector3(0,3.3,0),glass);lid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Magnified coupon rendering: actual loss is micrometres and is displayed numerically.
	coupon_mat=ShaderMaterial.new();coupon_mat.shader=RUST_SHADER
	var coupon=box(Vector3(2.5,.16,1.55),Vector3(0,1.0,0),coupon_mat);coupon.rotation_degrees=Vector3(10,0,0)
	for x in [-1.,1.]:box(Vector3(.18,.8,.18),Vector3(x,.58,0),steel)
func label(p:Control,t:String,n:int=14,c:Color=Color("cad8e5"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",c);p.add_child(l);return l
func button(p:Control,t:String,action:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size=Vector2(0,34);b.pressed.connect(action);p.add_child(b);return b
func build_ui():
	var layer=CanvasLayer.new();add_child(layer);var panel=PanelContainer.new();panel.position=Vector2(16,16);panel.custom_minimum_size=Vector2(345,0)
	var style=StyleBoxFlat.new();style.bg_color=Color(.035,.06,.095,.94);style.set_corner_radius_all(12);style.set_border_width_all(1);style.border_color=Color("3e5165");style.content_margin_left=16;style.content_margin_right=16;style.content_margin_top=14;style.content_margin_bottom=14;panel.add_theme_stylebox_override("panel",style);layer.add_child(panel)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(315,738);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;panel.add_child(scroll)
	var v=VBoxContainer.new();v.size_flags_horizontal=Control.SIZE_EXPAND_FILL;v.add_theme_constant_override("separation",4);scroll.add_child(v)
	label(v,"CHEMLAB",24,Color("edf6ff"));label(v,"05 / CARBON STEEL OXIDATION",13,Color("f5a278"));label(v,"Reference: Fukui rural exposure, first year",12);label(v,"Measured annual penetration: 22 um/year",12)
	label(v,"Atmosphere",14);air_selector=OptionButton.new();air_selector.add_item("Standard air + moisture",0);air_selector.add_item("Vacuum (no gas oxygen)",1);air_selector.item_selected.connect(func(i):world.reset(i==1);update_visuals());v.add_child(air_selector)
	atmosphere_label=label(v,"",14);v.add_child(HSeparator.new());stats_label=label(v,"",15);status_label=label(v,"",12,Color("9fd4b9"))
	label(v,"Time acceleration (analytic extent)",14);speed_selector=OptionButton.new()
	for t in ["1x real time","60x","1 hour / sec","1 day / sec","1 week / sec","30 days / sec"]:speed_selector.add_item(t)
	speed_selector.select(3);speed_selector.item_selected.connect(func(i):rate=SCALES[i]);v.add_child(speed_selector)
	var r=HBoxContainer.new();v.add_child(r);button(r,"Advance 1 day",func():world.advance(SECONDS_PER_DAY);update_visuals());button(r,"Advance 30 days",func():world.advance(30.*SECONDS_PER_DAY);update_visuals())
	pause_button=button(v,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause")
	button(v,"Reset experiment",func():world.reset(air_selector.selected==1);update_visuals());label(v,"Color coverage is magnified for display only.",12,Color("dfb997"));label(v,"Reference average, not a universal corrosion law.",12)
	button(v,"Aqueous acid/base experiment",func():get_tree().change_scene_to_file("res://acid.tscn"));button(v,"Ammonia trace gas",func():get_tree().change_scene_to_file("res://gas.tscn"));button(v,"Distillation experiment",func():get_tree().change_scene_to_file("res://main.tscn"));label(v,"Drag: orbit | Wheel: zoom",12)
func update_camera():
	var pivot=Vector3(-.7,1.4,0);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.04,1.38);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(5.,distance-.6);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(18.,distance+.6);update_camera()
func _process(delta:float):
	if world==null:return
	if not paused:world.advance(delta*rate)
	refresh+=delta
	if refresh>.10:refresh=0.;update_visuals()
func update_visuals():
	var s:PackedFloat32Array=world.stats();if s.size()<10:return
	atmosphere_label.text="O2 %.3f%% | CO2 %.1f ppm\nP %.2f kPa | T %.1f C"%[s[3]/10000.,s[4],s[5]/1000.,s[6]]
	stats_label.text="Elapsed %.2f days\nMetal loss %.4f um\nIron lost %.4f mg\nOxide %.4f mg\nIron remaining %.3f mg"%[s[0]/SECONDS_PER_DAY,s[1],s[2],s[7],s[9]]
	status_label.text="Analytic long-step | %.0f FPS"%Engine.get_frames_per_second()
	coupon_mat.set_shader_parameter("progress",clampf(s[1]/22.,0.,1.))
func capture_preview():
	await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-corrosion-preview.png");print("CORROSION_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path));get_tree().quit(0)
