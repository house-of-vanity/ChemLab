extends Node3D
const LAB_VISUALS=preload("res://lab_visuals.gd")
const NX=24
const NY=20
const NZ=24
const CELL=.2
const DT=.05
const ORIGIN=Vector3(0,.25,0)
const SPATIAL_PROBE=preload("res://spatial_probe.gd")
const GPU_DIFFUSION=preload("res://gpu_diffusion.gd")
var gpu=GPU_DIFFUSION.new()
var gpu_min_batch=999
var gpu_batches=0
var last_backend="CPU reference"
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
	world=ClassDB.instantiate("GasWorld");build_scene();build_ui();build_inspector();inspector_bounds=[AABB(ORIGIN+Vector3(-2.4,0,-2.4),Vector3(4.8,4.,4.8))];update_camera();update_visuals()
	if "--gas-smoke" not in OS.get_cmdline_user_args():
		if gpu.setup(Vector3i(NX,NY,NZ),world.active_mask()):calibrate_gpu()
	if "--gpu-diffusion-smoke" in OS.get_cmdline_user_args():
		print("GPU_DIFFUSION_GATE ",gpu_min_batch)
		get_tree().quit(0 if gpu.available and parity_gpu() and masked_gpu_test() else 2)
	if "--gas-smoke" in OS.get_cmdline_user_args():
		for i in 1000:world.step(DT)
		var s:PackedFloat32Array=world.stats();print("GAS_SMOKE_OK stats=",s);get_tree().quit(0 if s[0]>0. and s[1]<5. else 2)
	if "--gpu-play-smoke" in OS.get_cmdline_user_args():speed.value=64.;gpu_play_smoke.call_deferred()
	if "--gas-preview" in OS.get_cmdline_user_args():speed.value=12.;capture_preview.call_deferred()
func mat(c:Color,rough:float=.4)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var mesh=BoxMesh.new();mesh.size=size;var mi=MeshInstance3D.new();mi.mesh=mesh;mi.material_override=m;mi.position=p;add_child(mi);return mi
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("151e2a");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d2e5f8");e.ambient_light_energy=.8;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;LAB_VISUALS.studio(e);env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-52,-30,0);light.light_energy=1.9;light.shadow_enabled=true;add_child(light)
	camera=Camera3D.new();camera.current=true;camera.fov=44.;add_child(camera)
	var table=mat(Color("344452"));box(Vector3(13,.14,9),Vector3(0,-.14,0),table)
	var frame=mat(Color("627989"),.24);frame.metallic=.3
	box(Vector3(5.1,.2,5.1),ORIGIN-Vector3.UP*.12,frame)
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.025),.24)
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
	var b=Button.new();b.text=t;b.custom_minimum_size=Vector2(0,34);b.pressed.connect(action);p.add_child(b);b.tooltip_text={"Reset indicator":"Restore the movable indicator to its initial position.","Pause":"Pause or resume diffusion.","1x":"Restore the normal model-time rate.","Reset experiment":"Restore the fixed reference chamber and reset the indicator."}.get(t,"");return b
func build_ui():
	var panels=LabShell.create_panels(self,"Ammonia");var v=panels[0];var readings=panels[1]
	label(v,"Sealed virtual chamber | 25 C",12);label(v,"Molecular diffusion",12)
	v.add_child(HSeparator.new());stats_label=label(readings,"Starting...",15);status_label=label(readings,"",12,Color("80cdb4"));v.add_child(HSeparator.new())
	var overlay=CheckButton.new();overlay.text="Show concentration overlay";overlay.button_pressed=not LAB_VISUALS.realistic();overlay.toggled.connect(func(on):field_mat.set_shader_parameter("show_overlay",on));v.add_child(overlay);field_mat.set_shader_parameter("show_overlay",overlay.button_pressed);LAB_VISUALS.watch_mode(self,func(realistic):overlay.button_pressed=not realistic)
	label(v,"Green to yellow = virtual concentration",12,Color("addb8d"));label(v,"Actual ammonia vapor is colorless.",12)
	label(v,"Live damp red litmus indicator",14,Color("f3c1c6"));label(v,"Drag strip | Wheel: depth | Shift-drag: vertical",11);readings.add_child(HSeparator.new());reading_label=label(readings,"",13,Color("dae4ef"));button(v,"Reset indicator",func():probe.reset())
	v.add_child(HSeparator.new());label(v,"Simulation time",13);speed=HSlider.new();speed.min_value=1.;speed.max_value=64.;speed.step=1.;speed.value=1.;speed.custom_minimum_size=Vector2(250,24);v.add_child(speed);var speed_l=label(v,"1x (real time)",12);speed.value_changed.connect(func(n):speed_l.text="%.0fx"%n)
	var row=HBoxContainer.new();v.add_child(row);pause_button=button(row,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause");button(row,"1x",func():speed.value=1.);button(row,"Reset experiment",func():world.reset();probe.reset();accumulator=0.;update_visuals())
	overlay.tooltip_text="Color overlay represents the modeled NH3 concentration, not visible gas color."
	speed.tooltip_text="Target simulation-time multiplier. The actual achieved rate can be lower."
	reading_label.mouse_filter=Control.MOUSE_FILTER_PASS;reading_label.tooltip_text="Local virtual probe concentration and qualitative indicator response; no exposure calibration."
	stats_label.mouse_filter=Control.MOUSE_FILTER_PASS;stats_label.tooltip_text="Mean and maximum NH3 concentration across the sealed volume and its model inventory."
	status_label.mouse_filter=Control.MOUSE_FILTER_PASS;status_label.tooltip_text="Measured diffusion tick duration and achieved simulation speed."
func update_camera():
	var pivot=Vector3(0.,1.8,0);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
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
		var batch:int=mini(20,floori(accumulator/DT))
		# A short accumulation window lets high speed use the measured GPU batch.
		var wait_batch:bool=gpu_min_batch<999 and speed.value>=gpu_min_batch*DT/.025 and batch<gpu_min_batch
		if batch>=gpu_min_batch:
			var start=Time.get_ticks_usec()
			var dt:float=batch*DT
			if gpu_step(world,dt):
				gpu_batches+=1;last_backend="GPU diffusion";accumulator-=dt;frame_sim+=dt;rate_sim+=dt;count+=batch
				tick_ms=float(Time.get_ticks_usec()-start)/1000./batch
			else:
				gpu_min_batch=999;last_backend="CPU fallback"
		while not wait_batch and accumulator>=DT and count<64 and Time.get_ticks_usec()-begin<8000:
			last_backend="CPU reference";var start=Time.get_ticks_usec();world.step(DT);tick_ms=float(Time.get_ticks_usec()-start)/1000.;accumulator-=DT;frame_sim+=DT;rate_sim+=DT;count+=1
	if rate_window>.5:rate=rate_sim/rate_window;rate_sim=0.;rate_window=0.
	refresh+=delta
	if refresh>.1:refresh=0.;update_visuals()
	probe.refresh_samples(frame_sim);frame_sim=0.;reading_label.text=probe.summary()
	update_inspector()
func update_visuals():
	var s:PackedFloat32Array=world.stats();if s.size()<4:return
	inspector_values=["Sealed chamber | NH3 in air\nMean %.4f ppm | peak %.4f ppm\nNH3 total %.3f nmol\nReference temperature 25 C"%[s[0],s[1],s[3]*1e9]]
	stats_label.text="Mean  %.4f ppm | Peak %.4f ppm\nGas amount %.3f nmol\nTime %.2f s"%[s[0],s[1],s[3]*1e9,s[2]]
	status_label.text="%s | %.3f ms/tick\nActual %.1fx | %d FPS"%[last_backend,tick_ms,rate,Engine.get_frames_per_second()]
	var f:PackedFloat32Array=world.fields();if f.size()!=NX*NY*NZ*4:return
	var slice=PackedFloat32Array();slice.resize(NX*NY);var images:Array[Image]=[]
	for z in NZ:
		for i in NX*NY:var off=4*(i+z*NX*NY);slice[i]=f[off+1] if f[off]>.5 else 0.
		images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,slice.to_byte_array()))
	density.update(images)
func capture_preview():
	await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-gas-preview.png");print("GAS_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path));get_tree().quit(0)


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
	if inspector_panel==null:return
	var vp=get_viewport();var mouse=vp.get_mouse_position()
	if vp.gui_get_hovered_control()!=null or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		inspector_panel.hide();return
	if probe!=null and (probe.best_index(mouse)>=0 or probe.near_handle(mouse)):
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

func gpu_step(w,dt:float)->bool:
	var plan:PackedFloat32Array=w.diffusion_plan(dt)
	if plan.size()!=3:return false
	var values:PackedFloat32Array=gpu.solve(w.scalar_ppm(),plan[1],int(plan[0]))
	return w.apply_scalar_ppm(values,plan[2])

func parity_gpu()->bool:
	var cpu=ClassDB.instantiate("GasWorld")
	var device=ClassDB.instantiate("GasWorld")
	for j in 4:
		cpu.step(.8)
		if not gpu_step(device,.8):return false
	var a:PackedFloat32Array=cpu.scalar_ppm()
	var b:PackedFloat32Array=device.scalar_ppm()
	var err=0.
	for i in a.size():err=maxf(err,absf(a[i]-b[i]))
	print("GPU_DIFFUSION_PARITY max_ppm=",err," mass_CPU=",cpu.stats()[3]," mass_GPU=",device.stats()[3])
	return err<.00002

func calibrate_gpu():
	if not parity_gpu():gpu.cleanup();return
	# Measure full upload, dispatch, readback and validated CPU application.
	# Warm-up happened in parity_gpu; select GPU only for actual speedup.
	for ticks in [1,4,8,16,20]:
		var cpu=ClassDB.instantiate("GasWorld")
		var device=ClassDB.instantiate("GasWorld")
		var dt:float=ticks*DT
		var start=Time.get_ticks_usec()
		for j in 8:cpu.step(dt)
		var cpu_us:float=float(Time.get_ticks_usec()-start)/8.
		start=Time.get_ticks_usec()
		for j in 8:
			if not gpu_step(device,dt):gpu.cleanup();return
		var gpu_us:float=float(Time.get_ticks_usec()-start)/8.
		print("GPU_DIFFUSION_BENCH ticks=",ticks," cpu_us=",cpu_us," gpu_us=",gpu_us)
		if gpu_min_batch==999 and gpu_us*1.10<cpu_us:gpu_min_batch=ticks
	print("GPU_DIFFUSION_AUTO threshold=",gpu_min_batch)

func _exit_tree():gpu.cleanup()

func masked_gpu_test()->bool:
	# Generic sealed geometry, independent of any species.
	var kernel=GPU_DIFFUSION.new()
	var dims=Vector3i(5,3,4)
	var mask=PackedInt32Array();mask.resize(60);mask.fill(1)
	var q=PackedFloat32Array();q.resize(60);q.fill(0.)
	for z in 4:
		for y in 3:mask[2+5*(y+3*z)]=0
	q[1+5*(1+3)]=1.
	if not kernel.setup(dims,mask):kernel.cleanup();return false
	var out=kernel.solve(q,.1,10)
	kernel.cleanup()
	if out.size()!=60:return false
	var total=0.
	var ok=true
	for i in out.size():
		total+=out[i]
		if i%5>=2:ok=ok and out[i]==0.
		ok=ok and out[i]>=0. and out[i]<=1.
	print("GPU_MASK_INVARIANT ",ok," total=",total)
	return ok and absf(total-1.)<.00001

func gpu_play_smoke():
	await get_tree().create_timer(2.).timeout
	print("GPU_LIVE_BATCHES ",gpu_batches," simulated_s=",world.stats()[2]," actual_rate=",rate)
	get_tree().quit(0 if gpu_batches>0 else 2)
