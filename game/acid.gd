extends Node3D
const NX=24
const NY=20
const NZ=24
const CELL=.2
const DT=.05
const STOCK=.02
const CENTER=Vector3(.3,.5,0)
const VOLUME_SHADER=preload("res://shaders/chemistry_volume.gdshader")
var world
var camera:Camera3D
var grid_texture:ImageTexture3D
var field_mat:ShaderMaterial
var stir_bar:MeshInstance3D
var stir_lamp:StandardMaterial3D
var strip:MeshInstance3D
var strip_mat:StandardMaterial3D
var sample_label:Label
var stats_label:Label
var readings_label:Label
var time_label:Label
var dose:HSlider
var dosing_x:HSlider
var dosing_z:HSlider
var sample_x:HSlider
var sample_y:HSlider
var sample_z:HSlider
var stir_toggle:CheckButton
var stir_level:HSlider
var speed:HSlider
var mode:OptionButton
var pause_button:Button
var surface_mesh:MeshInstance3D
var surface_mat:StandardMaterial3D
var paused=false
var yaw=.36
var pitch=.40
var distance=11.8
var accumulator=0.
var refresh=0.
var last_fields:PackedFloat32Array
var tick_ms=0.
var sim_elapsed=0.
var rate_window=0.
var rate_steps=0.
var achieved=0.
var surface_height=0.
var smooth_height=0.
var last_surface=-1.
var frame_clock=0.
var initial_temp=25.
func _ready():
	if not ClassDB.class_exists("AcidWorld"):
		push_error("AcidWorld Rust extension missing")
		get_tree().quit(1);return
	world=ClassDB.instantiate("AcidWorld")
	build_scene();build_ui();update_camera();update_visuals()
	var args=OS.get_cmdline_user_args()
	if "--acid-smoke" in args:
		var accepted:float=world.add_acid(20.,7,12)
		for i in 1200:world.step(DT,.85)
		var s:PackedFloat32Array=world.stats()
		print("ACID_SMOKE_OK accepted_ml=",accepted," stats=",s)
		get_tree().quit(0 if accepted>0. and s[1]>0. and s[2]<7. and s[3]>24.9 else 2)
	if "--acid-preview" in args:
		world.add_acid(20.,7,12);stir_toggle.button_pressed=true;speed.value=4.;capture_preview.call_deferred()
	if "--acid-diffusion-preview" in args:
		world.add_acid(10.,7,12);capture_diffusion.call_deferred()
func mat(c:Color,rough:float=.5)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(size:Vector3,pos:Vector3,m:Material)->MeshInstance3D:
	var g=BoxMesh.new();g.size=size;var mi=MeshInstance3D.new();mi.mesh=g;mi.material_override=m;mi.position=pos;add_child(mi);return mi
func cylinder(radius:float,height:float,pos:Vector3,m:Material)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=radius;g.bottom_radius=radius;g.height=height;g.radial_segments=64;var mi=MeshInstance3D.new();mi.mesh=g;mi.material_override=m;mi.position=pos;add_child(mi);return mi
func glass()->StandardMaterial3D:
	var m=mat(Color(.62,.85,.97,.07),.12);m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.render_priority=2;return m
func tube_wall(radius:float,height:float,m:Material)->MeshInstance3D:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(m)
	for i in 96:
		var a=TAU*float(i)/96.;var b=TAU*float(i+1)/96.;var n1=Vector3(cos(a),0,sin(a));var n2=Vector3(cos(b),0,sin(b));var p=n1*radius;var q=n2*radius
		for v in [p,q,q+Vector3.UP*height,p,q+Vector3.UP*height,p+Vector3.UP*height]:
			st.set_normal(Vector3(v.x,0,v.z).normalized());st.add_vertex(v)
	var mi=MeshInstance3D.new();mi.mesh=st.commit();mi.position=CENTER;mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mi);return mi
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("151e2a");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d2e5f8");e.ambient_light_energy=.72;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-52,-30,0);light.light_energy=2.;light.shadow_enabled=true;add_child(light)
	var fill=OmniLight3D.new();fill.position=Vector3(4,5,4);fill.light_color=Color("75c4ff");fill.light_energy=2.;fill.omni_range=16.;add_child(fill)
	camera=Camera3D.new();camera.current=true;camera.fov=43.;add_child(camera)
	var table=mat(Color("344452"),.42);box(Vector3(13,.18,9),Vector3(0,-.19,0),table)
	var machine=mat(Color("253a49"),.35);box(Vector3(4.9,.44,4.8),Vector3(CENTER.x,.13,0),machine)
	var deck=mat(Color("758794"),.25);deck.metallic=.28;cylinder(2.22,.12,Vector3(CENTER.x,.41,0),deck)
	stir_lamp=mat(Color("69d1a5"),.4);stir_lamp.emission_enabled=true;stir_lamp.emission=Color("65ecad");stir_lamp.emission_energy_multiplier=0.;box(Vector3(.28,.045,.09),Vector3(CENTER.x+1.6,.37,2.36),stir_lamp)
	var glass_mat=glass();tube_wall(2.,3.85,glass_mat);cylinder(2.,.045,CENTER+Vector3.UP*.015,glass_mat)
	surface_mat=mat(Color(.09,.30,.53,.17),.10);surface_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;surface_mat.cull_mode=BaseMaterial3D.CULL_DISABLED;surface_mat.render_priority=0
	surface_mesh=cylinder(1.99,.008,CENTER+Vector3.UP*1.,surface_mat);surface_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for y in [0.,3.85]:
		var ring=TorusMesh.new();ring.inner_radius=1.972;ring.outer_radius=2.03;ring.rings=12;ring.ring_segments=96;var mi=MeshInstance3D.new();mi.mesh=ring;mi.position=CENTER+Vector3.UP*y;mi.material_override=glass_mat;add_child(mi)
	# The real calculated fields are rendered as trilinearly sampled volume.
	grid_texture=ImageTexture3D.new();var blank=PackedFloat32Array();blank.resize(NX*NY*4);var images:Array[Image]=[]
	for z in NZ:images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RGBAF,blank.to_byte_array()))
	grid_texture.create(Image.FORMAT_RGBAF,NX,NY,NZ,false,images)
	field_mat=ShaderMaterial.new();field_mat.shader=VOLUME_SHADER;field_mat.set_shader_parameter("chemistry_tex",grid_texture);field_mat.set_shader_parameter("stock_concentration",STOCK);field_mat.render_priority=1
	var mesh=BoxMesh.new();mesh.size=Vector3.ONE;var vol=MeshInstance3D.new();vol.mesh=mesh;vol.scale=Vector3(NX*CELL,NY*CELL,NZ*CELL);vol.position=CENTER+Vector3.UP*(NY*CELL*.5);vol.material_override=field_mat;vol.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(vol)
	var stir_m=mat(Color("f5f0e4"),.14);var capsule=CapsuleMesh.new();capsule.radius=.13;capsule.height=1.3;stir_bar=MeshInstance3D.new();stir_bar.mesh=capsule;stir_bar.material_override=stir_m;stir_bar.rotation.z=PI*.5;stir_bar.position=CENTER+Vector3.UP*.18;add_child(stir_bar)
	strip_mat=mat(Color("f1eee5"),.45);strip=box(Vector3(.12,1.0,.025),CENTER+Vector3(-1.4,1.1,0),strip_mat);strip.visible=false
func label(parent:Control,t:String,size:int=16,c:Color=Color("c2d5e6"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",c);parent.add_child(l);return l
func button(parent:Control,t:String,action:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size=Vector2(0,32);b.pressed.connect(action);parent.add_child(b);return b
func slider(parent:Control,lo:float,hi:float,step:float,value:float)->HSlider:
	var s=HSlider.new();s.min_value=lo;s.max_value=hi;s.step=step;s.value=value;s.size_flags_horizontal=Control.SIZE_EXPAND_FILL;s.custom_minimum_size=Vector2(0,22);parent.add_child(s);return s
func coordinate(parent:Control,tag:String,start:float,maximum:float)->HSlider:
	var row=HBoxContainer.new();parent.add_child(row);label(row,tag,12);var a=slider(row,0,maximum,1.,start);var v=label(row,"%02d"%start,12);a.value_changed.connect(func(n):v.text="%02d"%n);return a
func build_ui():
	var layer=CanvasLayer.new();add_child(layer)
	var panel=PanelContainer.new();panel.position=Vector2(16,14);panel.custom_minimum_size=Vector2(330,0)
	var style=StyleBoxFlat.new();style.bg_color=Color(.035,.06,.095,.94);style.corner_radius_top_left=12;style.corner_radius_top_right=12;style.corner_radius_bottom_left=12;style.corner_radius_bottom_right=12;style.content_margin_left=14;style.content_margin_right=14;style.content_margin_top=10;style.content_margin_bottom=10;style.border_color=Color("3f5368");style.set_border_width_all(1);panel.add_theme_stylebox_override("panel",style);layer.add_child(panel)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(314,760);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;panel.add_child(scroll)
	var v=VBoxContainer.new();v.size_flags_horizontal=Control.SIZE_EXPAND_FILL;v.add_theme_constant_override("separation",3);scroll.add_child(v)
	label(v,"CHEMLAB",24,Color("eaf4ff"));label(v,"03 / AQUEOUS ACID MIXING",13,Color("78cce9"));label(v,"Virtual dilute H2SO4 solution | 25 C reference",12);v.add_child(HSeparator.new())
	stats_label=label(v,"Starting...",15,Color("e1edf7"));time_label=label(v,"CPU chemistry",12,Color("79cbb0"));v.add_child(HSeparator.new())
	label(v,"Dose: virtual 0.020 M stock",13);dose=slider(v,1.,30.,1.,10.);var d=label(v,"10 mL",12);dose.value_changed.connect(func(n):d.text="%.0f mL"%n)
	var doses=HBoxContainer.new();v.add_child(doses)
	var dl=VBoxContainer.new();dl.size_flags_horizontal=Control.SIZE_EXPAND_FILL;doses.add_child(dl);dosing_x=coordinate(dl,"X",7,23)
	var dr=VBoxContainer.new();dr.size_flags_horizontal=Control.SIZE_EXPAND_FILL;doses.add_child(dr);dosing_z=coordinate(dr,"Z",12,23)
	var adds=HBoxContainer.new();v.add_child(adds)
	var ab=button(adds,"Add acid",func():world.add_acid(dose.value,int(dosing_x.value),int(dosing_z.value));update_visuals());ab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var wb=button(adds,"Add water",func():world.add_water(dose.value,int(dosing_x.value),int(dosing_z.value));update_visuals());wb.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stir_toggle=CheckButton.new();stir_toggle.text="Magnetic stirrer";v.add_child(stir_toggle);stir_level=slider(v,0.,1.,.05,.75)
	mode=OptionButton.new();mode.add_item("Clear solution",0);mode.add_item("Composition overlay",1);mode.add_item("pH overlay",2);mode.add_item("Temperature overlay",3);mode.select(1);v.add_child(mode);var legend=label(v,"Blue: water | warm: acid",11,Color("e7c48f"));mode.item_selected.connect(func(i):field_mat.set_shader_parameter("display_mode",i);legend.text=["Clear liquid","Blue: water | warm: acid","Red: acidic | green: near neutral","Blue: cool | red: warmer (scaled)"][i])
	label(v,"Indicator position (cell coordinates)",13)
	var positions=HBoxContainer.new();v.add_child(positions)
	var pl=VBoxContainer.new();pl.size_flags_horizontal=Control.SIZE_EXPAND_FILL;positions.add_child(pl);sample_x=coordinate(pl,"X",7,23)
	var pr=VBoxContainer.new();pr.size_flags_horizontal=Control.SIZE_EXPAND_FILL;positions.add_child(pr);sample_z=coordinate(pr,"Z",12,23)
	sample_y=coordinate(v,"Depth Y",3,19)
	button(v,"Dip pH indicator strip",sample_indicator);sample_label=label(v,"No sample",14,Color("e5edf3"));v.add_child(HSeparator.new())
	speed=slider(v,.25,16.,.25,1.);var speed_l=label(v,"1.00x (real time)",12);speed.value_changed.connect(func(value):speed_l.text="%.2fx"%value+(" (real time)" if absf(value-1.)<.001 else ""))
	var row=HBoxContainer.new();v.add_child(row);pause_button=button(row,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause");button(row,"1x",func():speed.value=1.);button(row,"Reset",func():world.reset();sim_elapsed=0.;stir_toggle.button_pressed=false;strip.visible=false;sample_label.text="No sample";update_visuals())
	button(v,"Distillation experiment",func():get_tree().change_scene_to_file("res://main.tscn"));label(v,"Drag: orbit | Wheel: zoom | Shift-click: probe",11)
	field_mat.set_shader_parameter("display_mode",1)
func update_camera():
	var pivot=Vector3(-.7,1.9,0);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.04,1.38);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT and event.shift_pressed:
			var plane=Plane(Vector3.UP,CENTER.y+(sample_y.value+.5)*CELL)
			var hit=plane.intersects_ray(camera.project_ray_origin(event.position),camera.project_ray_normal(event.position))
			if hit is Vector3:
				var local:Vector3=hit-CENTER
				var x=floori(local.x/CELL+NX*.5);var z=floori(local.z/CELL+NZ*.5)
				if x>=0 and x<NX and z>=0 and z<NZ:sample_x.value=x;sample_z.value=z;sample_indicator()
			return
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.,distance-.65);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(22.,distance+.65);update_camera()
func _process(delta:float):
	if world==null:return
	frame_clock+=delta;rate_window+=delta
	smooth_height=lerpf(smooth_height,surface_height,1.-exp(-15.*delta));surface_mesh.position=CENTER+Vector3.UP*smooth_height
	var stirring=stir_level.value if stir_toggle.button_pressed else 0.
	if not paused:
		accumulator=minf(accumulator+delta*speed.value,1.5);var count=0;var begin=Time.get_ticks_usec()
		while accumulator>=DT and count<24 and Time.get_ticks_usec()-begin<8500:
			var started=Time.get_ticks_usec();world.step(DT,stirring);tick_ms=float(Time.get_ticks_usec()-started)/1000.;accumulator-=DT;sim_elapsed+=DT;rate_steps+=DT;count+=1
		stir_bar.rotation.y+=delta*speed.value*stirring*16.
	if rate_window>.5:achieved=rate_steps/rate_window;rate_window=0.;rate_steps=0.
	stir_lamp.emission_energy_multiplier=stirring*4.
	refresh+=delta
	if refresh>.1:refresh=0.;update_visuals()
func update_visuals():
	var s:PackedFloat32Array=world.stats()
	if s.size()<8:return
	# Mean free-surface height calculated from accepted volume / discrete beaker area.
	surface_height=clampf(s[0]/(316.*.125)*CELL,0.,NY*CELL)
	stats_label.text="Vol %.2f mL | sulfate %.4f mmol\nMixed pH %.3f (pred.)\nT %.3f C | peak %.3f C\nHeat %+.4f J | SD %.5f M"%[s[0],s[1],s[2],s[3],s[4],s[6],s[7]]
	time_label.text="CPU chemistry  %.2f ms/tick\nTime %.1f s | Actual %.2fx | %d FPS"%[tick_ms,s[5],achieved,Engine.get_frames_per_second()]
	var fields:PackedFloat32Array=world.fields();if fields.size()!=NX*NY*NZ*4:return
	var images:Array[Image]=[];var slice=PackedFloat32Array();slice.resize(NX*NY*4)
	for z in NZ:
		for y in NY:
			for x in NX:
				var off=4*(x+NX*(y+NY*z));var pixel=4*(x+NX*y);var fill=clampf(fields[off],0.,1.);slice[pixel]=fill;slice[pixel+1]=fields[off+1]*fill;slice[pixel+2]=fields[off+2]*fill;slice[pixel+3]=fields[off+3]*fill
		images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RGBAF,slice.to_byte_array()))
	grid_texture.update(images)
func indicator_color(ph:float)->Color:
	if ph<2.:return Color(.82,.06,.08).lerp(Color(1.,.36,.07),ph/2.)
	if ph<4.:return Color(1.,.36,.07).lerp(Color(.96,.89,.13),(ph-2.)/2.)
	if ph<7.:return Color(.96,.89,.13).lerp(Color(.13,.74,.42),(ph-4.)/3.)
	return Color(.13,.74,.42).lerp(Color(.22,.36,.95),clampf((ph-7.)/7.,0.,1.))
func sample_indicator():
	var r:PackedFloat32Array=world.probe(int(sample_x.value),int(sample_y.value),int(sample_z.value))
	if r.size()<3:sample_label.text="Dry / outside liquid";strip.visible=false;return
	var pH:float=r[0];var c=indicator_color(pH);strip_mat.albedo_color=c;strip.visible=true;strip.position=CENTER+Vector3((sample_x.value-11.5)*CELL,(sample_y.value+.5)*CELL+.35,(sample_z.value-11.5)*CELL)
	sample_label.text="Strip ~pH %.0f | model %.3f\nLocal T %.3f C"%[roundf(pH),pH,r[1]];sample_label.add_theme_color_override("font_color",c.lightened(.27))
func capture_preview():
	await get_tree().create_timer(3.0).timeout;sample_indicator();await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-acid-preview.png");var result=get_viewport().get_texture().get_image().save_png(path);print("ACID_PREVIEW ",path," error=",result);get_tree().quit(result)

func capture_diffusion():
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("user://chemlab-diffusion.png")
	var result=get_viewport().get_texture().get_image().save_png(path)
	print("DIFFUSION_PREVIEW ",path," error=",result)
	get_tree().quit(result)
