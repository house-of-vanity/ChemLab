extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const NX=48
const NY=40
const NZ=48
const CELL=.1
const DT=.05
const STOCK=.02
const CENTER=Vector3(.3,.5,0)
const GPU_TRANSPORT=preload("res://gpu_liquid_transport.gd")
var gpu=GPU_TRANSPORT.new()
var gpu_enabled=false
var gpu_available=false
var gpu_batches=0
var gpu_resident_supported=true
var resident_active=false
var resident_height=0
var resident_steps=0
var resident_replay:Array[Vector2]=[]
var flow_temperature=25.
var resident_readbacks=0
var backend_label="CPU reference"
const VOLUME_SHADER=preload("res://shaders/lab_chemistry_volume.gdshader")
const SPATIAL_PROBE=preload("res://spatial_probe.gd")
var world
var camera:Camera3D
var grid_texture:ImageTexture3D
var sodium_texture:ImageTexture3D
var indicator_texture:ImageTexture3D
var indicator_demo=false
var pellets:MultiMeshInstance3D
var field_mat:ShaderMaterial
var stir_bar:MeshInstance3D
var stir_lamp:StandardMaterial3D
var live_probe
var frame_sim=0.
var sample_label:Label
var stats_label:Label
var readings_label:Label
var time_label:Label
var dose:HSlider
var dosing_x:HSlider
var dosing_z:HSlider
var stir_toggle:CheckButton
var stir_level:HSlider
var speed:HSlider
var mode:OptionButton
var pause_button:Button
var surface_mesh:MeshInstance3D
var fluid_body:MeshInstance3D
var field_mesh:MeshInstance3D
var dose_drop:MeshInstance3D
var dose_motion:Dictionary={}
var surface_mat:StandardMaterial3D
var paused=false
var wait_remaining=0.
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
	build_scene();build_ui();build_inspector();inspector_bounds=[AABB(CENTER+Vector3(-2.,0.,-2.),Vector3(4.,3.85,4.))];update_camera();update_visuals()
	live_probe.refresh_samples(0.)
	var args=OS.get_cmdline_user_args()
	if "--acid-smoke" not in args and "--base-smoke" not in args and "--local-color-smoke" not in args and "--navigation-smoke" not in args and "--liquid-drop-smoke" not in args:
		gpu_available=gpu.setup(Vector3i(NX,NY,NZ),world.transport_constants(),world.mobility_table())
		gpu_enabled=gpu_available and LabShell.compute_requested_gpu
	LabShell.compute_backend_changed.connect(set_compute_backend)
	backend_label="GPU simulation" if gpu_enabled else "CPU reference"
	if "--liquid-resident-smoke" in args or "--liquid-resident-base-smoke" in args:
		run_resident_comparison("--liquid-resident-base-smoke" in args)
		return
	if "--liquid-gpu-smoke" in args:
		run_gpu_comparison()
		return
	if "--liquid-inertia-smoke" in args:
		flow_memory_smoke();return
	if "--liquid-full-gpu-smoke" in args or "--liquid-still-pellet-smoke" in args:
		run_full_gpu_comparison("--liquid-still-pellet-smoke" in args)
		return
	if "--solver-overlay-preview" in args:
		world.add_acid(1.,24,24);capture_solver_overlay.call_deferred()
	if "--liquid-transition-smoke" in args:
		resident_transition_smoke()
		return
	if "--liquid-live-smoke" in args or "--liquid-turbo-smoke" in args:
		world.add_acid(10.,15,24);world.add_base_pellet(25.,24,24);stir_toggle.button_pressed=true;speed.value=16. if "--liquid-turbo-smoke" in args else 2.;live_gpu_smoke.call_deferred()
	if "--liquid-drop-smoke" in args:
		set_process(false)
		var before:float=world.stats()[0]
		start_liquid_dose(false)
		advance_liquid_dose(.20)
		var in_flight:bool=dose_drop.visible and is_equal_approx(world.stats()[0],before)
		advance_liquid_dose(.30)
		var delta_ml:float=world.stats()[0]-before
		var ok:bool=in_flight and not dose_drop.visible and dose_motion.is_empty() and absf(delta_ml-dose.value)<.01
		print("LIQUID_DROP_SMOKE ",ok," volume_delta=",delta_ml," requested=",dose.value)
		get_tree().quit(0 if ok else 2);return
	if "--acid-smoke" in args:
		var accepted:float=world.add_acid(20.,15,24)
		for i in 1200:world.step(DT,.85)
		var s:PackedFloat32Array=world.stats()
		print("ACID_SMOKE_OK accepted_ml=",accepted," stats=",s)
		get_tree().quit(0 if accepted>0. and s[1]>0. and s[2]<7. and s[3]>24.9 else 2)
	if "--base-smoke" in args:
		world.add_acid(1.,24,24)
		var initial:float=world.stats()[2]
		var accepted:float=world.add_base_pellet(100.,24,24)
		for i in 800:world.step(DT,1.)
		var s:PackedFloat32Array=world.stats()
		var bs:PackedFloat32Array=world.base_stats()
		live_probe.refresh_samples(0.)
		print("BASE_SMOKE initial=",initial," accepted=",accepted," stats=",s," base=",bs," probe=",live_probe.summary())
		get_tree().quit(0 if accepted>0. and s[2]>7. and bs[0]>0. else 2)
	if "--acid-preview" in args:
		world.add_acid(20.,15,24);stir_toggle.button_pressed=true;speed.value=4.;capture_preview.call_deferred()
	if "--acid-diffusion-preview" in args:
		world.add_acid(10.,15,24);capture_diffusion.call_deferred()
	if "--local-color-smoke" in args:
		var before:PackedFloat32Array=world.btb_fields();world.add_base_pellet(100.,24,24)
		for i in 12:world.step(DT,0.)
		var after:PackedFloat32Array=world.btb_fields();var max_change=0.;var far_change=0.
		for y in NY:max_change=maxf(max_change,after[24+NX*(y+NY*24)]-before[24+NX*(y+NY*24)])
		for y in NY:far_change=maxf(far_change,absf(after[15+NX*(y+NY*15)]-before[15+NX*(y+NY*15)]))
		var ok=max_change>.3 and far_change<.03;print("LOCAL_COLOR_SMOKE ",ok," near=",max_change," far=",far_change);get_tree().quit(0 if ok else 2)
	if "--local-color-preview" in args or "--local-color-debug-preview" in args:
		if "--local-color-debug-preview" in args:mode.select(1);mode.item_selected.emit(1)
		world.add_base_pellet(100.,23,32);for i in 90:world.step(DT,0.)
		paused=true;pause_button.text="Resume";update_visuals();capture_local_color.call_deferred()
func mat(c:Color,rough:float=.5)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(size:Vector3,pos:Vector3,m:Material)->MeshInstance3D:
	var g=ASSETS.box(size);var mi=MeshInstance3D.new();mi.mesh=g;mi.material_override=m;mi.position=pos;add_child(mi);return mi
func cylinder(radius:float,height:float,pos:Vector3,m:Material)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=radius;g.bottom_radius=radius;g.height=height;g.radial_segments=64;var mi=MeshInstance3D.new();mi.mesh=g;mi.material_override=m;mi.position=pos;add_child(mi);return mi
func glass()->ShaderMaterial:
	return LAB_VISUALS.glass(Color(.96,.98,1.,.035))
func tube_wall(radius:float,height:float,m:Material)->MeshInstance3D:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(m)
	for i in 96:
		var a=TAU*float(i)/96.;var b=TAU*float(i+1)/96.;var n1=Vector3(cos(a),0,sin(a));var n2=Vector3(cos(b),0,sin(b));var p=n1*radius;var q=n2*radius
		for v in [p,q,q+Vector3.UP*height,p,q+Vector3.UP*height,p+Vector3.UP*height]:
			st.set_normal(Vector3(v.x,0,v.z).normalized());st.add_vertex(v)
	var mi=MeshInstance3D.new();mi.mesh=st.commit();mi.position=CENTER;mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mi);return mi
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("151e2a");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d2e5f8");e.ambient_light_energy=.72;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;LAB_VISUALS.studio(e);env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-52,-30,0);light.light_energy=2.;light.shadow_enabled=true;add_child(light)
	var fill=OmniLight3D.new();fill.position=Vector3(4,5,4);fill.light_color=Color("edf4ff");fill.light_energy=2.;fill.omni_range=16.;add_child(fill)
	camera=Camera3D.new();camera.current=true;camera.fov=43.;add_child(camera)
	var table=mat(Color("344452"),.42);box(Vector3(13,.18,9),Vector3(0,-.19,0),table)
	var machine=mat(Color("253a49"),.35);box(Vector3(4.9,.44,4.8),Vector3(CENTER.x,.13,0),machine)
	var deck=mat(Color("758794"),.25);deck.metallic=.28;cylinder(2.22,.12,Vector3(CENTER.x,.41,0),deck)
	stir_lamp=mat(Color("69d1a5"),.4);stir_lamp.emission_enabled=true;stir_lamp.emission=Color("65ecad");stir_lamp.emission_energy_multiplier=0.;box(Vector3(.28,.045,.09),Vector3(CENTER.x+1.6,.37,2.36),stir_lamp)
	var glass_mat=glass();tube_wall(2.,3.85,glass_mat);cylinder(2.,.045,CENTER+Vector3.UP*.015,glass_mat)
	surface_mat=LAB_VISUALS.liquid(LAB_VISUALS.neutral_liquid(.52));surface_mat.render_priority=2
	surface_mesh=cylinder(1.99,.008,CENTER+Vector3.UP*1.,surface_mat);surface_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body_mat=LAB_VISUALS.liquid(Color(.61,.81,.88,.36));body_mat.render_priority=0
	fluid_body=cylinder(1.99,1.,CENTER+Vector3.UP*.5,body_mat);fluid_body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drop_mat=LAB_VISUALS.liquid(Color(.72,.91,1.,.88));drop_mat.render_priority=2
	var drop_shape=SphereMesh.new();drop_shape.radius=.5;drop_shape.height=1.;drop_shape.radial_segments=24;drop_shape.rings=12
	dose_drop=MeshInstance3D.new();dose_drop.mesh=drop_shape;dose_drop.material_override=drop_mat;dose_drop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(dose_drop);dose_drop.hide()
	for y in [0.,3.85]:
		var ring=TorusMesh.new();ring.inner_radius=1.972;ring.outer_radius=2.03;ring.rings=12;ring.ring_segments=96;var mi=MeshInstance3D.new();mi.mesh=ring;mi.position=CENTER+Vector3.UP*y;mi.material_override=glass_mat;add_child(mi)
	# The real calculated fields are rendered as trilinearly sampled volume.
	grid_texture=ImageTexture3D.new();var blank=PackedFloat32Array();blank.resize(NX*NY*4);var images:Array[Image]=[]
	for z in NZ:images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RGBAF,blank.to_byte_array()))
	grid_texture.create(Image.FORMAT_RGBAF,NX,NY,NZ,false,images)
	sodium_texture=ImageTexture3D.new();var empty=PackedFloat32Array();empty.resize(NX*NY);var sodium_images:Array[Image]=[]
	for z in NZ:sodium_images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,empty.to_byte_array()))
	sodium_texture.create(Image.FORMAT_RF,NX,NY,NZ,false,sodium_images)
	indicator_texture=ImageTexture3D.new();indicator_texture.create(Image.FORMAT_RF,NX,NY,NZ,false,sodium_images)
	field_mat=ShaderMaterial.new();field_mat.shader=VOLUME_SHADER;field_mat.set_shader_parameter("chemistry_tex",grid_texture);field_mat.set_shader_parameter("sodium_tex",sodium_texture);field_mat.set_shader_parameter("indicator_tex",indicator_texture);field_mat.set_shader_parameter("stock_concentration",STOCK);field_mat.set_shader_parameter("grid_dims",Vector3(NX,NY,NZ));field_mat.render_priority=1
	var mesh=ASSETS.box(Vector3.ONE);var vol=MeshInstance3D.new();vol.mesh=mesh;vol.scale=Vector3(NX*CELL,NY*CELL,NZ*CELL);vol.position=CENTER+Vector3.UP*(NY*CELL*.5);vol.material_override=field_mat;vol.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(vol);field_mesh=vol
	var stir_m=mat(Color("f5f0e4"),.14);var capsule=CapsuleMesh.new();capsule.radius=.13;capsule.height=1.3;stir_bar=MeshInstance3D.new();stir_bar.mesh=capsule;stir_bar.material_override=stir_m;stir_bar.rotation.z=PI*.5;stir_bar.position=CENTER+Vector3.UP*.18;add_child(stir_bar)
	var mm=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;var pellet_mesh=SphereMesh.new();pellet_mesh.radial_segments=12;pellet_mesh.rings=6;pellet_mesh.radius=.5;pellet_mesh.height=1.;mm.mesh=pellet_mesh;mm.instance_count=400;mm.visible_instance_count=0;pellets=MultiMeshInstance3D.new();pellets.multimesh=mm;pellets.material_override=mat(Color("f1eee0"),.53);add_child(pellets)
	live_probe=SPATIAL_PROBE.new();add_child(live_probe);live_probe.configure(camera,func(x,y,z):return world.btb_probe(x,y,z) if indicator_demo else world.probe(x,y,z),"pH",CENTER,CENTER+Vector3(-.9,.25,0),true,2.,Vector3i(NX,NY,NZ),CELL)
func label(parent:Control,t:String,size:int=16,c:Color=Color("c2d5e6"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",c);parent.add_child(l);return l
func button(parent:Control,t:String,action:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size=Vector2(0,32);b.pressed.connect(action);parent.add_child(b);b.tooltip_text={"Add virtual NaOH granules":"Introduce a virtual sodium hydroxide pellet; dissolution and neutralization are modeled.","Reset indicator position":"Return the virtual pH strip to its default location.","Pause":"Pause or resume time evolution.","1x":"Restore the normal model-time rate.","Reset experiment":"Restore the virtual beaker to its initial state."}.get(t,"");return b
func slider(parent:Control,lo:float,hi:float,step:float,value:float)->HSlider:
	var s=HSlider.new();s.min_value=lo;s.max_value=hi;s.step=step;s.value=value;s.size_flags_horizontal=Control.SIZE_EXPAND_FILL;s.custom_minimum_size=Vector2(0,22);parent.add_child(s);return s
func coordinate(parent:Control,tag:String,start:float,maximum:float)->HSlider:
	var row=HBoxContainer.new();parent.add_child(row);label(row,tag,12);var a=slider(row,0,maximum,1.,start);var v=label(row,"%02d"%start,12);a.value_changed.connect(func(n):v.text="%02d"%n);return a
func build_ui():
	var panels=LabShell.create_panels(self,"Local indicator reaction" if indicator_demo else "Acid / base");var v=panels[0];var readings=panels[1]
	label(v,"Virtual dilute aqueous model | 25 C reference",12)
	if indicator_demo:
		label(v,"BTB: local yellow / green / blue",12,Color("9ecddc"));button(v,"Uniform optical reference",func():get_tree().change_scene_to_file("res://optics.tscn"))
	stats_label=label(readings,"Starting...",15,Color("e1edf7"));time_label=label(readings,"CPU chemistry",12,Color("79cbb0"));v.add_child(HSeparator.new())
	label(v,"Dose: virtual 0.020 M stock",13);dose=slider(v,1.,30.,1.,10.);var d=label(v,"10 mL",12);dose.value_changed.connect(func(n):d.text="%.0f mL"%n)
	var doses=HBoxContainer.new();v.add_child(doses)
	var dl=VBoxContainer.new();dl.size_flags_horizontal=Control.SIZE_EXPAND_FILL;doses.add_child(dl);dosing_x=coordinate(dl,"X",23 if indicator_demo else 15,NX-1)
	var dr=VBoxContainer.new();dr.size_flags_horizontal=Control.SIZE_EXPAND_FILL;doses.add_child(dr);dosing_z=coordinate(dr,"Z",32 if indicator_demo else 24,NZ-1)
	var adds=HBoxContainer.new();v.add_child(adds)
	var ab=button(adds,"Add acid",func():start_liquid_dose(true));ab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var wb=button(adds,"Add water",func():start_liquid_dose(false));wb.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(v,"Add virtual NaOH granules",func():flush_resident(true);world.add_base_pellet(100.,int(dosing_x.value),int(dosing_z.value));update_visuals())
	stir_toggle=CheckButton.new();stir_toggle.text="Magnetic stirrer";v.add_child(stir_toggle);stir_level=slider(v,0.,1.,.05,.75)
	mode=OptionButton.new();mode.add_item("Clear solution",0);mode.add_item("Composition overlay",1);mode.add_item("pH overlay",2);mode.add_item("Temperature overlay",3);mode.add_item("BTB indicator (local)",4);mode.select((4 if indicator_demo else 0) if LAB_VISUALS.realistic() else 1);v.add_child(mode);var legend=label(v,"BTB: local qualitative color" if indicator_demo and LAB_VISUALS.realistic() else ("Clear liquid" if LAB_VISUALS.realistic() else "Blue: water | warm: sulfate | green: sodium"),11,Color("e7c48f"));mode.item_selected.connect(func(i):field_mat.set_shader_parameter("display_mode",i);legend.text=["Clear liquid","Blue: water | warm: sulfate | green: sodium","Red: acidic | green: near neutral","Blue: cool | red: warmer (scaled)","BTB: local qualitative color"][i])
	label(v,"Move indicator directly in 3D",13)
	label(v,"Left drag: move | Wheel: depth | Shift-drag: vertical",11)
	button(v,"Reset indicator position",func():live_probe.reset())
	readings.add_child(HSeparator.new());sample_label=label(readings,"Live indicator",13,Color("e5edf3"));v.add_child(HSeparator.new())
	label(v,"Simulation time",13);speed=slider(v,.25,16.,.25,1.);var speed_l=label(v,"1.00x (real time)",12);speed.value_changed.connect(func(value):speed_l.text="%.2fx"%value+(" (real time)" if absf(value-1.)<.001 else ""))
	var wait_button=button(v,"Wait 10 min (still)",func():wait_remaining=600. if wait_remaining<=0. else 0.;stir_toggle.button_pressed=false;paused=false;pause_button.text="Pause");wait_button.tooltip_text="Advance actual simulated time using larger stable steps after the liquid settles; click again to cancel."
	var row=HBoxContainer.new();v.add_child(row);pause_button=button(row,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause");button(row,"1x",func():speed.value=1.);button(row,"Reset experiment",reset_experiment)
	field_mat.set_shader_parameter("display_mode",mode.selected)
	LAB_VISUALS.watch_mode(self,func(realistic):mode.select((4 if indicator_demo else 0) if realistic else 1);mode.item_selected.emit(mode.selected))
	dose.tooltip_text="Dimensioned virtual stock/water volume selected for the next addition."
	dosing_x.tooltip_text="X grid coordinate of virtual addition point."
	dosing_z.tooltip_text="Z grid coordinate of virtual addition point."
	ab.tooltip_text="Introduce virtual dilute H2SO4 stock; sulfur species are counted in total sulfate."
	wb.tooltip_text="Add virtual solvent water at the selected point."
	stir_toggle.tooltip_text="Drive circulation. After stopping, residual swirl and return flow decay; molecular diffusion remains active."
	stir_level.tooltip_text="Relative strength of modeled mixing."
	mode.tooltip_text="Choose which modeled field to color; the liquid itself need not have that color."
	speed.tooltip_text="Target simulation speed; actual speed appears in Live readings."
	sample_label.mouse_filter=Control.MOUSE_FILTER_PASS;sample_label.tooltip_text="Local readings of the virtual indicator; drag it to sample other grid cells."
	stats_label.mouse_filter=Control.MOUSE_FILTER_PASS;stats_label.tooltip_text="Bulk totals and predicted well-mixed pH; use the indicator for local values."
	time_label.mouse_filter=Control.MOUSE_FILTER_PASS;time_label.tooltip_text="Solver tick duration, achieved time acceleration and frame rate."
# Visual delivery is a bounded transparent drop, not a smoke emitter.
# The identical solver accepts the exact dose at contact; no visual-only mass.
func start_liquid_dose(is_acid:bool):
	if not dose_motion.is_empty():return
	var x=int(dosing_x.value);var z=int(dosing_z.value)
	var horizontal=Vector2((x+.5-NX*.5)*CELL,(z+.5-NZ*.5)*CELL)
	if horizontal.length()>=1.98:return
	var radius=clampf(pow(dose.value/10.,1./3.)*.19,.09,.29)
	dose_motion={"acid":is_acid,"x":x,"z":z,"ml":dose.value,"elapsed":0.,"radius":radius,"horizontal":horizontal}
	dose_drop.position=CENTER+Vector3(horizontal.x,4.08,horizontal.y)
	dose_drop.scale=Vector3(radius*2.,radius*2.6,radius*2.)
	dose_drop.show()
func advance_liquid_dose(delta:float):
	if dose_motion.is_empty():return
	dose_motion.elapsed+=delta
	var t=clampf(float(dose_motion.elapsed)/.46,0.,1.)
	var horizontal:Vector2=dose_motion.horizontal
	var r:float=dose_motion.radius
	dose_drop.position=CENTER+Vector3(horizontal.x,lerpf(4.08,smooth_height+r,t*t),horizontal.y)
	if t<1.:return
	flush_resident(true)
	if dose_motion.acid:world.add_acid(dose_motion.ml,dose_motion.x,dose_motion.z)
	else:world.add_water(dose_motion.ml,dose_motion.x,dose_motion.z)
	dose_motion.clear();dose_drop.hide();update_visuals()
func update_camera():
	var pivot=Vector3(0.,1.9,0);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if live_probe!=null and live_probe.consume_input(event):
		get_viewport().set_input_as_handled();return
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.04,1.38);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.,distance-.65);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(22.,distance+.65);update_camera()
func _process(delta:float):
	if world==null:return
	frame_clock+=delta;rate_window+=delta
	smooth_height=lerpf(smooth_height,surface_height,1.-exp(-15.*delta));surface_mesh.position=CENTER+Vector3.UP*smooth_height
	fluid_body.scale.y=maxf(.001,smooth_height);fluid_body.position=CENTER+Vector3.UP*smooth_height*.5
	field_mat.set_shader_parameter("fill_fraction",smooth_height/(NY*CELL))
	advance_liquid_dose(delta)
	var stirring=stir_level.value if stir_toggle.button_pressed else 0.
	if stirring>0.:wait_remaining=0.
	if not gpu_enabled:flush_resident(true)
	if not paused and wait_remaining>0. and stirring==0.:
		if gpu_enabled and gpu_resident_supported:
			var batches:int=mini(16,ceili(wait_remaining/DT))
			var started=Time.get_ticks_usec()
			if resident_batch(batches,0.):
				var advanced:float=batches*DT
				wait_remaining=maxf(0.,wait_remaining-advanced);sim_elapsed+=advanced;rate_steps+=advanced;frame_sim+=advanced
				tick_ms=float(Time.get_ticks_usec()-started)/1000./batches
			else:gpu_enabled=false;flush_resident(true)
		else:
			var begin=Time.get_ticks_usec()
			while wait_remaining>0. and Time.get_ticks_usec()-begin<8500:
				var advanced:float=0.
				if world.flow_state().length_squared()==0.:advanced=world.passive_step(wait_remaining)
				if advanced<=0.:step_world(DT,0.);advanced=DT
				backend_label="CPU settled time-lapse"
				wait_remaining=maxf(0.,wait_remaining-advanced);sim_elapsed+=advanced;rate_steps+=advanced;frame_sim+=advanced
	elif not paused:
		accumulator=minf(accumulator+delta*speed.value,1.5);var count=0;var begin=Time.get_ticks_usec()
		if gpu_enabled and gpu_resident_supported:
			var batches:int=mini(8,floori(accumulator/DT))
			if batches>0:
				if resident_batch(batches,stirring):
					var advanced:float=DT*batches
					accumulator-=advanced;sim_elapsed+=advanced;rate_steps+=advanced;frame_sim+=advanced;count+=batches
					tick_ms=float(Time.get_ticks_usec()-begin)/1000./batches
				else:gpu_resident_supported=false;gpu_enabled=false;flush_resident(true)
		while not resident_active and accumulator>=DT and count<24 and Time.get_ticks_usec()-begin<8500:
			var started=Time.get_ticks_usec();step_world(DT,stirring);tick_ms=float(Time.get_ticks_usec()-started)/1000.;accumulator-=DT;sim_elapsed+=DT;rate_steps+=DT;frame_sim+=DT;count+=1
		stir_bar.rotation.y+=delta*speed.value*stirring*16.
	if rate_window>.5:achieved=rate_steps/rate_window;rate_window=0.;rate_steps=0.
	stir_lamp.emission_energy_multiplier=stirring*4.
	refresh+=delta
	if refresh>.1:refresh=0.;update_visuals()
	live_probe.refresh_samples(frame_sim);frame_sim=0.
	sample_label.text=live_probe.summary()
	update_inspector()
func update_visuals():
	flush_resident(false)
	var s:PackedFloat32Array=world.stats()
	if s.size()<8:return
	flow_temperature=s[3]
	surface_mesh.visible=true
	fluid_body.visible=mode.selected==0
	field_mesh.visible=mode.selected!=0
	# Mean free-surface height calculated from accepted volume / discrete beaker area.
	surface_height=clampf(s[0]/(1264.*pow(.25,3.))*CELL,0.,NY*CELL)
	if smooth_height<=0.:smooth_height=surface_height
	var base:PackedFloat32Array=world.base_stats()
	inspector_values=["Beaker | bulk aqueous model\nH2O volume %.2f mL\nTotal sulfate %.4f mmol | Na+ %.4f mmol\nMixed pH %.3f (predicted)\nMean T %.3f C | peak %.3f C"%[s[0],s[1],base[0],s[2],s[3],s[4]]]
	stats_label.text="Vol %.2f mL | sulfate %.4f mmol\nSodium %.4f | solid %.4f mmol\nMixed pH %.3f (pred.)\nT %.3f C | peak %.3f C\nHeat %+.4f J | SD %.5f M"%[s[0],s[1],base[0],base[1],s[2],s[3],s[4],s[6],s[7]]
	time_label.text="%s | %.2f ms/tick\n2.50 mm cells | Time %.1f s\nActual %.2fx | %d FPS"%[backend_label,tick_ms,s[5],achieved,Engine.get_frames_per_second()]
	LabShell.report_solver(self,backend_label,"48×40×48 | 2.5 mm | Δt 50 ms",tick_ms,achieved,s[5])
	var motion:Vector2=world.flow_state()
	time_label.text+="\nFlow: %.0f%% swirl | %.0f%% return"%[motion.x*100.,motion.y*100.]
	if wait_remaining>0.:time_label.text+="\nWaiting: %.0f model s remaining"%wait_remaining
	var show_btb:bool=mode.selected==4
	var fields:PackedFloat32Array=world.visual_fields(show_btb)
	var n:int=NX*NY*NZ
	if fields.size()!=n*(6 if show_btb else 5):return
	var images:Array[Image]=[];var sodium_images:Array[Image]=[];var btb_images:Array[Image]=[]
	var stride:int=NX*NY
	for z in NZ:
		var offset:int=z*stride
		images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RGBAF,fields.slice(offset*4,(offset+stride)*4).to_byte_array()))
		sodium_images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,fields.slice(4*n+offset,4*n+offset+stride).to_byte_array()))
		if show_btb:btb_images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,fields.slice(5*n+offset,5*n+offset+stride).to_byte_array()))
	grid_texture.update(images);sodium_texture.update(sodium_images)
	if show_btb:indicator_texture.update(btb_images)
	var solid:PackedFloat32Array=world.pellet_fields();var count=mini(400,solid.size()/4);pellets.multimesh.visible_instance_count=count
	for i in count:
		var j=i*4;var p=CENTER+Vector3((solid[j]+.5-NX*.5)*CELL,(solid[j+1]+.5)*CELL,(solid[j+2]+.5-NX*.5)*CELL);var size=.245*pow(clampf(solid[j+3],0.,1.),1./3.);pellets.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p))
func reset_experiment():
	dose_motion.clear();dose_drop.hide()
	resident_active=false;resident_steps=0;resident_replay.clear();world.reset();flow_temperature=25.;sim_elapsed=0.;wait_remaining=0.;accumulator=0.;stir_toggle.button_pressed=false;live_probe.reset();update_visuals()
func capture_preview():
	await get_tree().create_timer(3.0).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-acid-preview.png");var result=get_viewport().get_texture().get_image().save_png(path);print("ACID_PREVIEW ",path," error=",result);get_tree().quit(result)

func capture_diffusion():
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("user://chemlab-diffusion.png")
	var result=get_viewport().get_texture().get_image().save_png(path)
	print("DIFFUSION_PREVIEW ",path," error=",result)
	get_tree().quit(result)


# Scene inspector: bounds select an apparatus, readouts describe the whole vessel.
var inspector_panel:PanelContainer
var inspector_text:Label
var inspector_bounds:Array[AABB]=[]
var inspector_values:Array[String]=[]
func build_inspector():
	var layer=CanvasLayer.new();layer.layer=11;add_child(layer)
	inspector_panel=PanelContainer.new();inspector_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	inspector_panel.add_theme_stylebox_override("panel",LabShell.panel_style(9.));layer.add_child(inspector_panel)
	inspector_text=Label.new();inspector_text.mouse_filter=Control.MOUSE_FILTER_IGNORE;inspector_text.add_theme_font_size_override("font_size",13);inspector_panel.add_child(inspector_text);inspector_panel.hide()
func update_inspector():
	if LabShell.compact_layout:
		if inspector_panel!=null:inspector_panel.hide()
		return
	if inspector_panel==null:return
	var vp=get_viewport();var mouse=vp.get_mouse_position()
	if vp.gui_get_hovered_control()!=null or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		inspector_panel.hide();return
	if live_probe!=null and (live_probe.best_index(mouse)>=0 or live_probe.near_handle(mouse)):
		inspector_panel.hide();return
	var pick=-1;var closest=INF
	var origin=camera.project_ray_origin(mouse);var ray=camera.project_ray_normal(mouse)
	for i in inspector_bounds.size():
		var hit=inspector_bounds[i].intersects_ray(origin,ray)
		if hit is Vector3:
			var d=origin.distance_to(hit)
			if d<closest:closest=d;pick=i
	if pick<0 or pick>=inspector_values.size():
		inspector_panel.hide();return
	inspector_text.text=inspector_values[pick]
	inspector_panel.reset_size();inspector_panel.show()
	var dims=vp.get_visible_rect().size
	inspector_panel.position=Vector2(clampf(mouse.x+14.,0.,maxf(0.,dims.x-inspector_panel.size.x-6.)),clampf(mouse.y+14.,0.,maxf(0.,dims.y-inspector_panel.size.y-6.)))

func capture_local_color():
	await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-local-color-debug-preview.png" if "--local-color-debug-preview" in OS.get_cmdline_user_args() else "user://chemlab-local-color-preview.png");print("LOCAL_COLOR_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path));get_tree().quit(0)

func gpu_step(w,dt:float)->bool:
	var plan:PackedFloat32Array=w.transport_plan(dt)
	if plan.size()!=2:return false
	var height:int=w.transport_height()
	var result:PackedFloat32Array=gpu.solve(w.transport_fields(height),plan[1],int(plan[0]),height)
	return w.apply_transport(result,dt)
func step_world(dt:float,stir:float):
	if gpu_enabled and gpu_resident_supported and absf(dt-DT)<.000001:
		if resident_batch(1,stir):return
		gpu_enabled=false;flush_resident(true)
	backend_label="CPU reference"
	var flow:PackedFloat32Array=world.flow_batch(dt,stir,flow_temperature,1)
	world.step_flow(dt,flow[0],flow[1])
func run_gpu_comparison():
	if not gpu_available:print("LIQUID_GPU_UNAVAILABLE");get_tree().quit(2);return
	var cpu=ClassDB.instantiate("AcidWorld")
	var device=ClassDB.instantiate("AcidWorld")
	for w in [cpu,device]:w.add_acid(10.,15,24);w.add_base_pellet(25.,24,24)
	var start=Time.get_ticks_usec()
	for i in 240:cpu.step(DT,0.)
	var cpu_ms=float(Time.get_ticks_usec()-start)/1000.
	start=Time.get_ticks_usec()
	for i in 240:
		if not gpu_step(device,DT):print("LIQUID_GPU_REJECT step=",i);get_tree().quit(2);return
	var gpu_ms=float(Time.get_ticks_usec()-start)/1000.
	var a:PackedFloat32Array=cpu.fields();var b:PackedFloat32Array=device.fields()
	var sa:PackedFloat32Array=cpu.stats();var sb:PackedFloat32Array=device.stats()
	var max_fill=0.;var max_conc=0.;var max_temp=0.
	for i in range(0,a.size(),4):
		max_fill=maxf(max_fill,absf(a[i]-b[i]))
		if a[i]>.01 and b[i]>.01:
			max_conc=maxf(max_conc,absf(a[i+1]-b[i+1]));max_temp=maxf(max_temp,absf(a[i+3]-b[i+3]))
	var err=absf(sa[0]-sb[0]);var ok=err<.0005 and max_fill<.0005 and max_conc<.0001 and max_temp<.01 and absf(sa[1]-sb[1])<.000001
	print("LIQUID_GPU_PARITY ",ok," batches=240"," CPU_ms=",cpu_ms," GPU_ms=",gpu_ms," mass_ml_error=",err," fill_error=",max_fill," conc_M_error=",max_conc," temp_C_error=",max_temp," CPU=",sa," GPU=",sb)
	get_tree().quit(0 if ok else 2)
func live_gpu_smoke():
	await get_tree().create_timer(3.).timeout
	print("LIQUID_GPU_LIVE batches=",gpu_batches," readbacks=",resident_readbacks," resident=",gpu_resident_supported," rate=",achieved," tick_ms=",tick_ms," fps=",Engine.get_frames_per_second())
	get_tree().quit(0 if gpu_batches>0 and gpu_enabled and gpu_resident_supported else 2)
func _exit_tree():gpu.cleanup()

func resident_batch(batches:int,stir:float=0.)->bool:
	if not resident_active:
		resident_height=world.transport_height()
		if not gpu.upload(world.transport_fields(resident_height),resident_height,world.transport_pellets()):return false
		resident_active=true
	var plan:PackedFloat32Array=world.transport_plan(DT)
	if plan.size()!=2:return false
	var flows:PackedFloat32Array=world.flow_batch(DT,stir,flow_temperature,batches)
	gpu.advance(plan[1],int(plan[0]),resident_height,batches,true,stir,flows)
	for i in batches:resident_replay.append(Vector2(flows[i*2],flows[i*2+1]))
	resident_steps+=batches;gpu_batches+=batches;backend_label="GPU simulation | CPU readout"
	return true
func flush_resident(release:bool):
	if not resident_active:return
	if resident_steps>0:
		var dt:float=float(resident_steps)*DT
		var field:PackedFloat32Array=gpu.readback(resident_height)
		resident_readbacks+=1
		if not world.apply_full_resident(field,gpu.readback_pellets(),dt):
			# Recover from the last validated CPU snapshot, replaying all
			# pending ticks with the reference. Never skip model time.
			print("LIQUID_RESIDENT_FALLBACK replay_ticks=",resident_steps)
			for job in resident_replay:
				world.step_flow(DT,job.x,job.y)
			release=true;gpu_resident_supported=false;gpu_enabled=false;backend_label="CPU checkpoint fallback"
		resident_steps=0;resident_replay.clear()
	if release:resident_active=false
func run_resident_comparison(base_case:bool=false):
	if not gpu_available:print("LIQUID_GPU_UNAVAILABLE");get_tree().quit(2);return
	var cpu=ClassDB.instantiate("AcidWorld")
	var device=ClassDB.instantiate("AcidWorld")
	for w in [cpu,device]:
		if base_case:
			w.add_base_pellet(25.,24,24)
			for i in 300:
				if not w.has_solid():break
				w.step(DT,1.)
			if w.has_solid():print("BASE_PREP_NOT_DISSOLVED");get_tree().quit(2);return
			w.add_acid(1.,15,24)
		else:w.add_acid(10.,15,24)
	var start=Time.get_ticks_usec()
	for i in 240:cpu.step(DT,0.)
	var cpu_ms=float(Time.get_ticks_usec()-start)/1000.
	start=Time.get_ticks_usec()
	var h:int=device.transport_height()
	var plan:PackedFloat32Array=device.transport_plan(DT)
	if not gpu.upload(device.transport_fields(h),h):get_tree().quit(2);return
	for i in 30:
		gpu.advance(plan[1],int(plan[0]),h,8,true)
		if not device.apply_resident(gpu.readback(h),DT*8.):
			print("LIQUID_RESIDENT_REJECT batch=",i);get_tree().quit(2);return
	var gpu_ms=float(Time.get_ticks_usec()-start)/1000.
	var a:PackedFloat32Array=cpu.fields();var b:PackedFloat32Array=device.fields()
	var sa:PackedFloat32Array=cpu.stats();var sb:PackedFloat32Array=device.stats()
	var max_fill=0.;var max_conc=0.;var max_temp=0.;var max_ph=0.
	for i in range(0,a.size(),4):
		max_fill=maxf(max_fill,absf(a[i]-b[i]))
		if a[i]>.01 and b[i]>.01:
			max_conc=maxf(max_conc,absf(a[i+1]-b[i+1]));max_temp=maxf(max_temp,absf(a[i+3]-b[i+3]));max_ph=maxf(max_ph,absf(a[i+2]-b[i+2]))
	var err=absf(sa[0]-sb[0]);var ok=err<.0005 and max_fill<.0005 and max_conc<.0001 and max_temp<.01 and max_ph<.01 and absf(sa[1]-sb[1])<.000001
	print("LIQUID_RESIDENT_PARITY ",ok," CPU_ms=",cpu_ms," GPU_ms=",gpu_ms," readbacks=30 uploads=1 volume_error=",err," fill_error=",max_fill," conc_M_error=",max_conc," temp_C_error=",max_temp," pH_error=",max_ph)
	get_tree().quit(0 if ok else 2)

func resident_transition_smoke():
	var ok:bool=gpu_available and resident_batch(6)
	flush_resident(true)
	ok=ok and absf(world.stats()[5]-.3)<.00001
	ok=ok and world.add_water(10.,15,24)>0.
	ok=ok and resident_batch(4)
	flush_resident(true)
	ok=ok and absf(world.stats()[0]-210.)<.0005 and absf(world.stats()[5]-.5)<.00001
	ok=ok and world.add_base_pellet(25.,24,24)>0.
	step_world(DT,0.)
	step_world(DT,1.);flush_resident(true)
	ok=ok and world.has_solid() and absf(world.stats()[5]-.6)<.00001
	LabShell.set_compute_backend(false);step_world(DT,1.);ok=ok and absf(world.stats()[5]-.65)<.00001
	LabShell.set_compute_backend(true);reset_experiment()
	ok=ok and absf(world.stats()[0]-200.)<.0005 and world.stats()[5]==0.
	ok=ok and resident_batch(4);flush_resident(true)
	ok=ok and absf(world.stats()[5]-.2)<.00001 and gpu_resident_supported
	print("LIQUID_RESIDENT_TRANSITION ",ok," total_ml=",world.stats()[0]," time=",world.stats()[5])
	get_tree().quit(0 if ok else 2)

func run_full_gpu_comparison(still:bool=false):
	if not gpu_available:print("LIQUID_GPU_UNAVAILABLE");get_tree().quit(2);return
	var cpu=ClassDB.instantiate("AcidWorld")
	var device=ClassDB.instantiate("AcidWorld")
	for w in [cpu,device]:
		if still:w.add_base_pellet(100.,24,24)
		else:w.add_acid(10.,15,24);w.add_base_pellet(25.,24,24);w.add_base_pellet(25.,24,24)
	var drive=0. if still else .75
	var start=Time.get_ticks_usec()
	for i in 240:cpu.step(DT,drive)
	var cpu_ms=float(Time.get_ticks_usec()-start)/1000.
	start=Time.get_ticks_usec()
	var h:int=device.transport_height()
	var plan:PackedFloat32Array=device.transport_plan(DT)
	if not gpu.upload(device.transport_fields(h),h,device.transport_pellets()):get_tree().quit(2);return
	for i in 30:
		gpu.advance(plan[1],int(plan[0]),h,8,true,drive)
		if not device.apply_full_resident(gpu.readback(h),gpu.readback_pellets(),DT*8.):
			print("LIQUID_FULL_GPU_REJECT batch=",i);get_tree().quit(2);return
	var gpu_ms=float(Time.get_ticks_usec()-start)/1000.
	var a:PackedFloat32Array=cpu.fields();var b:PackedFloat32Array=device.fields()
	var sa:PackedFloat32Array=cpu.stats();var sb:PackedFloat32Array=device.stats()
	var base_a:PackedFloat32Array=cpu.base_stats();var base_b:PackedFloat32Array=device.base_stats()
	var max_fill=0.;var max_conc=0.;var max_temp=0.;var max_ph=0.;var worst=0
	for i in range(0,a.size(),4):
		max_fill=maxf(max_fill,absf(a[i]-b[i]))
		if a[i]>.01 and b[i]>.01:
			max_conc=maxf(max_conc,absf(a[i+1]-b[i+1]));max_temp=maxf(max_temp,absf(a[i+3]-b[i+3]))
			if absf(a[i+2]-b[i+2])>max_ph:max_ph=absf(a[i+2]-b[i+2]);worst=i/4
	var na:PackedFloat32Array=cpu.sodium_fields();var nb:PackedFloat32Array=device.sodium_fields();print("worst pH cell=",worst," CPU=",a.slice(worst*4,worst*4+4)," GPU=",b.slice(worst*4,worst*4+4)," Na=",na[worst],"/",nb[worst]);
	var err=absf(sa[0]-sb[0]);var base_error=absf(base_a[0]+base_a[1]-base_b[0]-base_b[1])
	var ok=err<.0005 and max_fill<.002 and max_conc<.0002 and max_temp<.025 and max_ph<.05 and base_error<.000001 and absf(sa[1]-sb[1])<.000001
	if still:ok=ok and base_a[0]>.002 and absf(base_a[0]-base_b[0])<.00001
	print("LIQUID_FULL_GPU_PARITY still=",still," ",ok," CPU_ms=",cpu_ms," GPU_ms=",gpu_ms," volume_error=",err," fill_error=",max_fill," conc_M_error=",max_conc," temp_C_error=",max_temp," pH_error=",max_ph," sodium_mmol_error=",base_error," base_CPU=",base_a," base_GPU=",base_b)
	get_tree().quit(0 if ok else 2)

func set_compute_backend(want_gpu:bool):
	if not want_gpu:flush_resident(true)
	gpu_enabled=want_gpu and gpu_available and gpu_resident_supported
	if gpu_enabled:backend_label="GPU simulation"
	else:backend_label="CPU reference" if not want_gpu else "CPU fallback | GPU unavailable"
	update_visuals()

func capture_solver_overlay():
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("user://chemlab-solver-overlay.png")
	print("SOLVER_OVERLAY_PREVIEW ",path," result=",get_viewport().get_texture().get_image().save_png(path))
	get_tree().quit(0)

func molecule_snapshots()->Array:
	if world==null:return []
	var s:PackedFloat32Array=world.stats();var b:PackedFloat32Array=world.base_stats()
	if s.size()<8 or b.size()<2:return []
	return [{"title":"Dissolved solute ledger","names":["Sulfate family (total)","Sodium ion"],"keys":["Sulfate","Sodium"],"amounts":[s[1],b[0]],"phases":[0,0],"basis":"mmol · solute totals; sulfate protonation not resolved here"},
	{"title":"Solid phase","names":["Sodium hydroxide"],"amounts":[b[1]],"phases":[1],"basis":"mmol · remaining undissolved granules"},
	{"title":"Solvent","names":["Water"],"amounts":[s[0]],"phases":[0],"basis":"mL · water volume"}]


func flow_memory_smoke():
	if not gpu_available:print("FLOW_GPU_UNAVAILABLE");get_tree().quit(2);return
	var cpu=ClassDB.instantiate("AcidWorld")
	var device=ClassDB.instantiate("AcidWorld")
	for w in [cpu,device]:w.add_acid(10.,15,24);w.add_base_pellet(25.,24,24)
	var h:int=device.transport_height()
	var plan:PackedFloat32Array=device.transport_plan(DT)
	if not gpu.upload(device.transport_fields(h),h,device.transport_pellets()):get_tree().quit(2);return
	var last=Vector2.ZERO;var cutoff=Vector2.ZERO;var ok=true
	for i in range(20):
		var drive=1. if i==0 else 0.
		var a:PackedFloat32Array=cpu.flow_batch(DT,drive,25.,4)
		var b:PackedFloat32Array=device.flow_batch(DT,drive,25.,4)
		for j in range(4):cpu.step_flow(DT,a[2*j],a[2*j+1])
		gpu.advance(plan[1],int(plan[0]),h,4,true,drive,b)
		if not device.apply_full_resident(gpu.readback(h),gpu.readback_pellets(),DT*4.):print("FLOW_CHECKPOINT_REJECT ",i);get_tree().quit(2);return
		last=device.flow_state()
		if i==0:cutoff=last
	var af:PackedFloat32Array=cpu.fields();var bf:PackedFloat32Array=device.fields();var max_ph=0.
	for i in range(0,af.size(),4):
		if af[i]>.01 and bf[i]>.01:max_ph=maxf(max_ph,absf(af[i+2]-bf[i+2]))
	ok=cutoff.x>0. and cutoff.y>0. and last.x>0. and last.x<cutoff.x and last.y>0. and last.y<cutoff.y and max_ph<.05 and cpu.flow_state().distance_to(last)<.000001
	print("FLOW_MEMORY_PARITY ",ok," switch_off=",cutoff," after_3.8s=",last," max_pH_error=",max_ph)
	get_tree().quit(0 if ok else 2)
