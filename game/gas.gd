extends Node3D
const NX=24
const NY=20
const NZ=24
const CELL=.2
const DT=.05
const ORIGIN=Vector3(0,.25,0)
const SPATIAL_PROBE=preload("res://spatial_probe.gd")
const GAS_SHADER=preload("res://shaders/gas_volume.gdshader")
var world
var camera:Camera3D
var probe
var density:ImageTexture3D
var field_mat:ShaderMaterial
var stats_label:Label
var status_label:Label
var reading_label:Label
var speed:HSlider
var pause_button:Button
var paused=false
var yaw=.4
var pitch=.4
var distance=12.5
var accumulator=0.
var refresh=0.
var frame_sim=0.
var tick_ms=0.
var rate_window=0.
var rate_sim=0.
var rate=0.
func _ready():
	if not ClassDB.class_exists("GasWorld"):push_error("GasWorld missing");get_tree().quit(1);return
	world=ClassDB.instantiate("GasWorld");build_scene();build_ui();update_camera();update_visuals()
	if "--gas-smoke" in OS.get_cmdline_user_args():
		for i in 1000:world.step(DT)
		var s:PackedFloat32Array=world.stats();print("GAS_SMOKE_OK stats=",s);get_tree().quit(0 if s[0]>0. and s[1]<5. else 2)
	if "--gas-preview" in OS.get_cmdline_user_args():speed.value=12.;capture_preview.call_deferred()
func mat(c:Color,rough:float=.4)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var mesh=BoxMesh.new();mesh.size=size;var mi=MeshInstance3D.new();mi.mesh=mesh;mi.material_override=m;mi.position=p;add_child(mi);return mi
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("151e2a");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d2e5f8");e.ambient_light_energy=.8;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-52,-30,0);light.light_energy=1.9;light.shadow_enabled=true;add_child(light)
	camera=Camera3D.new();camera.current=true;camera.fov=44.;add_child(camera)
	var table=mat(Color("344452"));box(Vector3(13,.14,9),Vector3(0,-.14,0),table)
	var frame=mat(Color("627989"),.24);frame.metallic=.3
	box(Vector3(5.1,.2,5.1),ORIGIN-Vector3.UP*.12,frame)
	var glass=mat(Color(.48,.78,.88,.045),.15);glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.cull_mode=BaseMaterial3D.CULL_DISABLED;glass.render_priority=2
	for x in [-2.4,2.4]:
		for z in [-2.4,2.4]:box(Vector3(.055,4.08,.055),ORIGIN+Vector3(x,2.,z),frame)
	for y in [0.,4.]:
		for x in [-2.4,2.4]:box(Vector3(.055,.055,4.85),ORIGIN+Vector3(x,y,0.),frame)
		for z in [-2.4,2.4]:box(Vector3(4.85,.055,.055),ORIGIN+Vector3(0.,y,z),frame)
	for x in [-2.4,2.4]:
		var m=box(Vector3(.008,4.,4.8),ORIGIN+Vector3(x,2.,0.),glass);m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-2.4,2.4]:
		var m=box(Vector3(4.8,4.,.008),ORIGIN+Vector3(0.,2.,z),glass);m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lid=box(Vector3(4.8,.025,4.8),ORIGIN+Vector3.UP*4.,glass);lid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blank=PackedFloat32Array();blank.resize(NX*NY);var images:Array[Image]=[]
	for z in NZ:images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,blank.to_byte_array()))
	density=ImageTexture3D.new();density.create(Image.FORMAT_RF,NX,NY,NZ,false,images)
	field_mat=ShaderMaterial.new();field_mat.shader=GAS_SHADER;field_mat.set_shader_parameter("gas_tex",density);field_mat.render_priority=1
	var g=BoxMesh.new();g.size=Vector3.ONE;var vol=MeshInstance3D.new();vol.mesh=g;vol.scale=Vector3(NX*CELL,NY*CELL,NZ*CELL);vol.position=ORIGIN+Vector3.UP*2.;vol.material_override=field_mat;vol.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(vol)
	probe=SPATIAL_PROBE.new();add_child(probe);probe.configure(camera,func(x,y,z):return world.probe(x,y,z),"NH3",ORIGIN,ORIGIN+Vector3(-.55,1.8,0.),false,2.4)
func label(p:Control,t:String,n:int=14,c:Color=Color("c8d7e5"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",c);p.add_child(l);return l
func button(p:Control,t:String,action:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size=Vector2(0,34);b.pressed.connect(action);p.add_child(b);return b
func build_ui():
	var layer=CanvasLayer.new();add_child(layer);var panel=PanelContainer.new();panel.position=Vector2(16,16);panel.custom_minimum_size=Vector2(330,0)
	var st=StyleBoxFlat.new();st.bg_color=Color(.035,.06,.095,.94);st.set_corner_radius_all(12);st.set_border_width_all(1);st.border_color=Color("3f5368");st.content_margin_left=15;st.content_margin_right=15;st.content_margin_top=14;st.content_margin_bottom=14;panel.add_theme_stylebox_override("panel",st);layer.add_child(panel)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(315,738);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;panel.add_child(scroll)
	var v=VBoxContainer.new();v.size_flags_horizontal=Control.SIZE_EXPAND_FILL;v.add_theme_constant_override("separation",4);scroll.add_child(v)
	label(v,"CHEMLAB",24,Color("eef6ff"));label(v,"04 / AMMONIA TRACE GAS",13,Color("8de2c6"));label(v,"Sealed virtual chamber, fixed at 25 C",12);label(v,"Molecular diffusion | no physical release",12)
	v.add_child(HSeparator.new());stats_label=label(v,"Starting...",15);status_label=label(v,"",12,Color("80cdb4"));v.add_child(HSeparator.new())
	var overlay=CheckButton.new();overlay.text="Show concentration overlay";overlay.button_pressed=true;overlay.toggled.connect(func(on):field_mat.set_shader_parameter("show_overlay",on));v.add_child(overlay)
	label(v,"Green to yellow = virtual concentration",12,Color("addb8d"));label(v,"Actual ammonia vapor is colorless.",12)
	label(v,"Live damp red litmus indicator",14,Color("f3c1c6"));label(v,"Drag strip | Wheel: depth | Shift-drag: vertical",11);reading_label=label(v,"",13,Color("dae4ef"));button(v,"Reset indicator",func():probe.reset())
	v.add_child(HSeparator.new());label(v,"Simulation time",13);speed=HSlider.new();speed.min_value=1.;speed.max_value=64.;speed.step=1.;speed.value=1.;speed.custom_minimum_size=Vector2(250,24);v.add_child(speed);var speed_l=label(v,"1x (real time)",12);speed.value_changed.connect(func(n):speed_l.text="%.0fx"%n)
	var row=HBoxContainer.new();v.add_child(row);pause_button=button(row,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause");button(row,"1x",func():speed.value=1.);button(row,"Reset experiment",func():world.reset();probe.reset();accumulator=0.;update_visuals())
	button(v,"Aqueous acid/base experiment",func():get_tree().change_scene_to_file("res://acid.tscn"));button(v,"Corrosion / atmosphere",func():get_tree().change_scene_to_file("res://corrosion.tscn"));button(v,"Distillation experiment",func():get_tree().change_scene_to_file("res://main.tscn"))
func update_camera():
	var pivot=Vector3(-.65,1.8,0);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if probe!=null and probe.consume_input(event):get_viewport().set_input_as_handled();return
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.04,1.38);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(7.,distance-.7);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(23.,distance+.7);update_camera()
func _process(delta:float):
	if world==null:return
	rate_window+=delta
	if not paused:
		accumulator=minf(accumulator+delta*speed.value,3.);var count=0;var begin=Time.get_ticks_usec()
		while accumulator>=DT and count<64 and Time.get_ticks_usec()-begin<8000:
			var start=Time.get_ticks_usec();world.step(DT);tick_ms=float(Time.get_ticks_usec()-start)/1000.;accumulator-=DT;frame_sim+=DT;rate_sim+=DT;count+=1
	if rate_window>.5:rate=rate_sim/rate_window;rate_sim=0.;rate_window=0.
	refresh+=delta
	if refresh>.1:refresh=0.;update_visuals()
	probe.refresh_samples(frame_sim);frame_sim=0.;reading_label.text=probe.summary()
func update_visuals():
	var s:PackedFloat32Array=world.stats();if s.size()<4:return
	stats_label.text="Mean  %.4f ppm | Peak %.4f ppm\nGas amount %.3f nmol\nTime %.2f s"%[s[0],s[1],s[3]*1e9,s[2]]
	status_label.text="Diffusion %.3f ms/tick | Actual %.1fx\n%d FPS"%[tick_ms,rate,Engine.get_frames_per_second()]
	var f:PackedFloat32Array=world.fields();if f.size()!=NX*NY*NZ*4:return
	var slice=PackedFloat32Array();slice.resize(NX*NY);var images:Array[Image]=[]
	for z in NZ:
		for i in NX*NY:var off=4*(i+z*NX*NY);slice[i]=f[off+1] if f[off]>.5 else 0.
		images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,slice.to_byte_array()))
	density.update(images)
func capture_preview():
	await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-gas-preview.png");print("GAS_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path));get_tree().quit(0)
