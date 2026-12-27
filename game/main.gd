extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const NX=24
const NY=20
const NZ=24
const CELL=.2
const DT=.05
const CAP_G=.125
const GPU=preload("res://gpu_distill.gd")
const MIST_SHADER=preload("res://shaders/steam.gdshader")
const SOURCE=Vector3(-2.2,1.20,0)
const RECEIVER=Vector3(2.2,.25,0)
var world
var gpu=GPU.new()
var gpu_enabled=false
var gpu_valid=false
var resident=false
var resident_pending=0
var resident_jobs:Array[Vector3]=[]
var resident_reads=0
var resident_uploads=0
var gpu_reason="GPU untested"
var camera:Camera3D
var flasks:Array[Dictionary]=[]
var profile:PackedFloat32Array
var tube_path:PackedVector3Array
var tube_flow:MultiMeshInstance3D
var flame:MultiMeshInstance3D
var cooling_jacket:StandardMaterial3D
var heater_ring:StandardMaterial3D
var stats_label:Label
var status_label:Label
var heater_control:HSlider
var heater_toggle:CheckButton
var cooling_control:CheckButton
var valve_control:CheckButton
var valve_material:StandardMaterial3D
var speed_control:HSlider
var pause_button:Button
var paused=false
var yaw=.40
var pitch=.36
var distance=19.5
var accumulator=0.0
var refresh=0.0
var tick_ms=0.0
var sim_elapsed=0.0
var rate_window=0.0
var rate_sim=0.0
var actual_rate=0.0
var render_clock=0.0
func _ready():
	if not ClassDB.class_exists("ChemWorld"):
		push_error("Rust extension missing; run build.ps1")
		get_tree().quit(1)
		return
	world=ClassDB.instantiate("ChemWorld")
	profile=world.flask_profile()
	build_scene()
	build_ui();build_inspector();inspector_bounds=[AABB(SOURCE+Vector3(-2.1,0,-2.1),Vector3(4.2,4.,4.2)),AABB(RECEIVER+Vector3(-2.1,0,-2.1),Vector3(4.2,4.,4.2)),AABB(Vector3(-2.5,4.35,-.7),Vector3(5.,1.8,1.4))]
	if world.has_method("gpu_snapshot") and world.has_method("apply_gpu_checkpoint") and gpu.setup():
		gpu_valid=verify_gpu_startup()
		gpu_reason="Verified local compute startup" if gpu_valid else "GPU startup parity failed"
	else:gpu_reason=gpu.reason if world.has_method("gpu_snapshot") else "GPU checkpoint bridge unavailable"
	LabShell.compute_backend_changed.connect(set_backend)
	set_backend(LabShell.compute_requested_gpu)
	update_camera()
	update_visuals()
	if "--capture-preview" in OS.get_cmdline_user_args():capture_preview.call_deferred()
	if "--capture-hot" in OS.get_cmdline_user_args():
		heater_toggle.button_pressed=true
		speed_control.value=12.
		capture_hot.call_deferred()
	if "--distill-full-gpu-smoke" in OS.get_cmdline_user_args():
		run_gpu_comparison()
		return
	if "--smoke-test" in OS.get_cmdline_user_args():
		for i in 1200:step_once(DT,1500.,1.)
		flush_gpu(false)
		var s:PackedFloat32Array=world.stats()
		var r:PackedFloat32Array=world.receiver_stats()
		print("CHEMLAB_DISTILL_OK source_water_g=",s[0]," source_vapor_g=",s[1]," receiver_water_g=",r[0]," receiver_vapor_g=",r[1]," GPU=",gpu_enabled)
		get_tree().quit(0 if s[0]+s[1]>0. and r[0]+r[1]>0. else 2)
func mat(c:Color,rough:float=.5)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(size:Vector3,pos:Vector3,material:Material)->MeshInstance3D:
	var b=ASSETS.box(size)
	var mi=MeshInstance3D.new();mi.mesh=b;mi.material_override=material;mi.position=pos;add_child(mi);return mi
func cylinder(a:Vector3,b:Vector3,radius:float,material:Material)->MeshInstance3D:
	var mesh=CylinderMesh.new();mesh.top_radius=radius;mesh.bottom_radius=radius;mesh.height=a.distance_to(b);mesh.radial_segments=32
	var mi=MeshInstance3D.new();mi.mesh=mesh;mi.material_override=material;mi.position=(a+b)/2.;add_child(mi)
	var dir=(b-a).normalized()
	var q=Quaternion(Vector3.UP,dir)
	mi.quaternion=q
	return mi
func glass_material(color:Color)->StandardMaterial3D:
	return LAB_VISUALS.glass_standard(color)
func radius_at(level:float)->float:
	var f=clampf(level-.5,0.,float(NY-1));var i=floori(f);var j=mini(i+1,NY-1)
	return lerpf(profile[i],profile[j],f-float(i))*CELL
func lathe(height_cells:float,material:Material,cap:bool)->ArrayMesh:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(material)
	var rings=maxi(1,ceili(height_cells*2.));var segments=64
	for k in rings:
		var l0=height_cells*float(k)/float(rings);var l1=height_cells*float(k+1)/float(rings)
		var r0=radius_at(l0);var r1=radius_at(l1)
		for i in segments:
			var a=TAU*float(i)/float(segments);var b=TAU*float(i+1)/float(segments)
			var p0=Vector3(cos(a)*r0,l0*CELL,sin(a)*r0);var p1=Vector3(cos(b)*r0,l0*CELL,sin(b)*r0)
			var p2=Vector3(cos(b)*r1,l1*CELL,sin(b)*r1);var p3=Vector3(cos(a)*r1,l1*CELL,sin(a)*r1)
			var slope=(r0-r1)/maxf(.001,(l1-l0)*CELL);var na=Vector3(cos(a),slope,sin(a)).normalized();var nb=Vector3(cos(b),slope,sin(b)).normalized()
			vertex(st,p0,na);vertex(st,p1,nb);vertex(st,p2,nb);vertex(st,p0,na);vertex(st,p2,nb);vertex(st,p3,na)
	if cap:
		var h=height_cells*CELL;var r=radius_at(height_cells)
		for i in segments:
			var a=TAU*float(i)/float(segments);var b=TAU*float(i+1)/float(segments)
			vertex(st,Vector3(0,h,0),Vector3.UP);vertex(st,Vector3(cos(a)*r,h,sin(a)*r),Vector3.UP);vertex(st,Vector3(cos(b)*r,h,sin(b)*r),Vector3.UP)
	return st.commit()
func vertex(st:SurfaceTool,p:Vector3,n:Vector3):st.set_normal(n);st.add_vertex(p)
func multi_spheres(count:int,material:Material)->MultiMeshInstance3D:
	var mm=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
	var mesh=SphereMesh.new();mesh.radius=.5;mesh.height=1.;mesh.radial_segments=10;mesh.rings=5;mm.mesh=mesh;mm.instance_count=count;mm.visible_instance_count=0
	var view=MultiMeshInstance3D.new();view.multimesh=mm;view.material_override=material;view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(view);return view
func build_flask(center:Vector3,index:int):
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.035))
	var body=MeshInstance3D.new();body.mesh=lathe(float(NY),glass,false);body.position=center;body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(body)
	cylinder(center,center+Vector3.UP*.035,radius_at(0.),glass)
	var rim=LAB_VISUALS.glass(Color(.96,.98,1.,.32),.58)
	for height in [0.,float(NY)*CELL]:
		var r=radius_at(height/CELL);var ring=TorusMesh.new();ring.inner_radius=maxf(.01,r-.035);ring.outer_radius=r+.035;ring.rings=12;ring.ring_segments=64
		var mi=MeshInstance3D.new();mi.mesh=ring;mi.position=center+Vector3(0,height,0);mi.material_override=rim;add_child(mi)
	var liquid=LAB_VISUALS.liquid();liquid.render_priority=0
	var surface=MeshInstance3D.new();surface.position=center;surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(surface)
	var density=ImageTexture3D.new();var blank:PackedFloat32Array;blank.resize(NX*NY)
	var images:Array[Image]=[]
	for z in NZ:images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,blank.to_byte_array()))
	density.create(Image.FORMAT_RF,NX,NY,NZ,false,images)
	var mist=ShaderMaterial.new();mist.shader=MIST_SHADER;mist.set_shader_parameter("density_tex",density);mist.set_shader_parameter("flask_profile",profile);mist.render_priority=1
	var volume=ASSETS.box(Vector3.ONE)
	var vol=MeshInstance3D.new();vol.mesh=volume;vol.scale=Vector3(NX*CELL,NY*CELL,NZ*CELL);vol.position=center+Vector3.UP*NY*CELL*.5;vol.material_override=mist;vol.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(vol)
	var droplets_material=mat(Color.WHITE,.22);droplets_material.vertex_color_use_as_albedo=true;droplets_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var droplets=multi_spheres(12000,droplets_material)
	flasks.append({"center":center,"liquid":surface,"liquid_material":liquid,"density":density,"mist":vol,"drops":droplets,"level":0.,"target":0.,"last_level":-1.,"index":index})
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("131b27");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d0e4fa");e.ambient_light_energy=.7;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;LAB_VISUALS.studio(e);env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-50,-25,0);light.light_energy=2.;light.shadow_enabled=true;add_child(light)
	var glow=OmniLight3D.new();glow.position=Vector3(3,5,4);glow.light_color=Color("f2f6ff");glow.light_energy=3.;glow.omni_range=18.;add_child(glow)
	camera=Camera3D.new();camera.current=true;camera.fov=44.;add_child(camera)
	var table=mat(Color("34414e"),.34);box(Vector3(15,.2,7),Vector3(0,-.17,0),table)
	var steel=mat(Color("78838a"),.24);steel.metallic=.65
	for pos in [SOURCE,RECEIVER]:
		for x in [-1.55,1.55]:
			for z in [-1.15,1.15]:box(Vector3(.09,pos.y,.09),Vector3(pos.x+x,pos.y*.5,z),steel)
		if pos==RECEIVER:box(Vector3(3.45,.09,3.45),Vector3(pos.x,pos.y-.08,0),steel)
		else:
			var ring=TorusMesh.new();ring.inner_radius=1.49;ring.outer_radius=1.65;ring.rings=8;ring.ring_segments=48
			var mount=MeshInstance3D.new();mount.mesh=ring;mount.position=pos-Vector3.UP*.055;mount.material_override=steel;add_child(mount)
	# Burner body and orange/blue procedural flame (visual, heater energy remains in Rust).
	var gas=mat(Color("3b4754"),.3);cylinder(Vector3(SOURCE.x,.03,0),Vector3(SOURCE.x,.30,0),.76,gas);cylinder(Vector3(SOURCE.x,.30,0),Vector3(SOURCE.x,.43,0),.56,steel)
	heater_ring=mat(Color("ff731d"),.3);heater_ring.emission_enabled=true;heater_ring.emission=Color("ff5f19");heater_ring.emission_energy_multiplier=0.;cylinder(Vector3(SOURCE.x,.43,0),Vector3(SOURCE.x,.48,0),.48,heater_ring)
	var flame_mat=mat(Color.WHITE);flame_mat.vertex_color_use_as_albedo=true;flame_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;flame_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	flame=multi_spheres(48,flame_mat)
	build_flask(SOURCE,0);build_flask(RECEIVER,1)
	var tube_glass=LAB_VISUALS.glass(Color(.96,.98,1.,.06))
	# 24*5 mm physical tube at 40 world units per metre. Radius = 2.5*CELL.
	var start=SOURCE+Vector3.UP*4.15;var end=RECEIVER+Vector3.UP*4.15
	tube_path=PackedVector3Array([SOURCE+Vector3.UP*4.0,start,start.lerp(end,.18),start.lerp(end,.82),end,RECEIVER+Vector3.UP*4.0])
	for i in tube_path.size()-1:cylinder(tube_path[i],tube_path[i+1],2.5*CELL,tube_glass)
	cooling_jacket=glass_material(Color(.16,.56,.77,.12));cylinder(tube_path[2],tube_path[3],.69,cooling_jacket)
	valve_material=mat(Color("70b7a7"),.3)
	var valve_pos=tube_path[2].lerp(tube_path[3],.5)
	cylinder(valve_pos+Vector3(0,-.01,0),valve_pos+Vector3(0,.34,0),.14,valve_material)
	for f in [0.10,.90]:
		var p=tube_path[2].lerp(tube_path[3],f)
		cylinder(p,p+Vector3(0,.42,.18),.09,tube_glass)
	var flow_mat=mat(Color.WHITE);flow_mat.vertex_color_use_as_albedo=true;flow_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;flow_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tube_flow=multi_spheres(512,flow_mat)
	var stand=mat(Color("506574"),.4);box(Vector3(.08,4.6,.08),Vector3(0,2.3,.75),stand);box(Vector3(1.3,.1,1.1),Vector3(0,.05,.75),stand)
func label(parent:Control,t:String,size:int=16,color:Color=Color("c1d1e0"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",color);parent.add_child(l);return l
func button(parent:Control,t:String,action:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size=Vector2(0,34);b.pressed.connect(action);parent.add_child(b);b.tooltip_text={"Add 10 g water to boiler":"Adds water to the virtual boiler at the model inlet.","Real time 1x":"Restore one simulated second per real-time second.","Pause":"Pause or resume time evolution.","Reset apparatus":"Restore the initial virtual apparatus and its control settings."}.get(t,"");return b
func slider(parent:Control,lo:float,hi:float,step:float,val:float)->HSlider:
	var s=HSlider.new();s.min_value=lo;s.max_value=hi;s.step=step;s.value=val;s.custom_minimum_size=Vector2(245,25);parent.add_child(s);return s
func build_ui():
	var panels=LabShell.create_panels(self,"Distillation");var v=panels[0];var readings=panels[1]
	label(v,"Water, vapor and energy transport",12)
	stats_label=label(readings,"Starting...",15,Color("e4f0fa"));status_label=label(readings,"CPU reference",12,Color("8ad3ba"));v.add_child(HSeparator.new())
	heater_toggle=CheckButton.new();heater_toggle.text="Burner ON / OFF";v.add_child(heater_toggle)
	heater_control=slider(v,100,2500,50,1500);var heat_text=label(v,"1500 W",12,Color("f5a77f"));heater_control.value_changed.connect(func(value):heat_text.text="%.0f W"%value)
	cooling_control=CheckButton.new();cooling_control.text="Condenser cooling";cooling_control.button_pressed=true;v.add_child(cooling_control)
	valve_control=CheckButton.new();valve_control.text="Vapor channel open";valve_control.button_pressed=true;valve_control.toggled.connect(func(open):flush_gpu(true);world.set_tube_face_open(12,open));v.add_child(valve_control)
	button(v,"Add 10 g water to boiler",func():flush_gpu(true);world.add_water(12,12,10.);update_visuals())
	label(v,"Simulation time",13);speed_control=slider(v,.25,16.,.25,1.);var speed_text=label(v,"1.00x (real time)",12);speed_control.value_changed.connect(func(value):speed_text.text="%.2fx"%value+(" (real time)" if absf(value-1.)<.001 else ""))
	button(v,"Real time 1x",func():speed_control.value=1.)
	pause_button=button(v,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause")
	button(v,"Reset apparatus",func():resident=false;resident_pending=0;resident_jobs.clear();world.reset();heater_toggle.button_pressed=false;valve_control.button_pressed=true;speed_control.value=1.;accumulator=0.;sim_elapsed=0.;update_visuals())
	label(v,"Mouse drag: orbit   |   Wheel: zoom",12)
	heater_toggle.tooltip_text="Toggle the virtual heat source."
	heater_control.tooltip_text="Modeled heat input in watts; applied when burner is enabled."
	cooling_control.tooltip_text="Toggle heat removal from the receiving flask and condenser."
	valve_control.tooltip_text="Open or close the simulated vapor transfer path."
	speed_control.tooltip_text="Target simulated-time / wall-time ratio; actual speed is shown in Live readings."
	stats_label.mouse_filter=Control.MOUSE_FILTER_PASS;stats_label.tooltip_text="Whole-vessel mass and mean temperatures; not point measurements."
	status_label.mouse_filter=Control.MOUSE_FILTER_PASS;status_label.tooltip_text="Measured solver tick duration, actual simulation speed and frame rate."
func update_camera():
	var pivot=Vector3(0.,2.4,0);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):
		yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.02,1.38);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(8.,distance-.8);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(28.,distance+.8);update_camera()
func set_backend(want_gpu:bool):
	if not want_gpu:flush_gpu(true)
	gpu_enabled=want_gpu and gpu_valid
func flush_gpu(release:bool):
	if not resident:return
	if resident_pending>0:
		resident_reads+=1
		if not world.apply_gpu_checkpoint(gpu.readback(),float(resident_pending)*DT,gpu.flow()):
			print("DISTILL_GPU_FALLBACK replay_ticks=",resident_pending)
			for job in resident_jobs:
				for i in int(job.x):world.step_cpu(DT,job.y,job.z)
			gpu_valid=false;gpu_enabled=false;gpu_reason="Checkpoint rejected; CPU replay";release=true
		resident_pending=0;resident_jobs.clear()
	if release:resident=false
func gpu_batch(count:int,heat:float,cool:float)->bool:
	if not resident:
		if not gpu.upload(world.gpu_snapshot()):return false
		resident=true;resident_uploads+=1
	if not gpu.advance(DT,count,heat,cool,world.gpu_face_mask()):return false
	resident_pending+=count;resident_jobs.append(Vector3(float(count),heat,cool))
	return true
func step_once(dt:float,heat:float,cool:float):
	var begin=Time.get_ticks_usec()
	if gpu_enabled and absf(dt-DT)<1e-6:
		if not gpu_batch(1,heat,cool):
			flush_gpu(true);gpu_valid=false;gpu_enabled=false;gpu_reason="GPU submission rejected"
			world.step_cpu(dt,heat,cool)
	else:
		flush_gpu(true);world.step_cpu(dt,heat,cool)
	tick_ms=float(Time.get_ticks_usec()-begin)/1000.;sim_elapsed+=dt;rate_sim+=dt
func _process(delta:float):
	if world==null:return
	render_clock+=delta;rate_window+=delta
	if not paused:
		accumulator=minf(accumulator+delta*speed_control.value,1.5)
		var count=0;var start=Time.get_ticks_usec()
		var heat:float=heater_control.value if heater_toggle.button_pressed else 0.
		var cool:float=1. if cooling_control.button_pressed else 0.
		if gpu_enabled:
			var batches:int=mini(8,floori((accumulator+1e-9)/DT))
			if batches>0:
				if gpu_batch(batches,heat,cool):
					var advanced:float=batches*DT
					accumulator-=advanced;sim_elapsed+=advanced;rate_sim+=advanced
					tick_ms=float(Time.get_ticks_usec()-start)/1000./batches;count+=batches
				else:flush_gpu(true);gpu_valid=false;gpu_enabled=false;gpu_reason="GPU submission rejected"
		while not gpu_enabled and accumulator>=DT and count<24 and Time.get_ticks_usec()-start<9000:
			step_once(DT,heat,cool);accumulator-=DT;count+=1
	if rate_window>.5:actual_rate=rate_sim/rate_window;rate_window=0.;rate_sim=0.
	refresh+=delta
	if refresh>.10:refresh=0.;update_visuals()
	for f in flasks:
		f.level=lerpf(float(f.level),float(f.target),1.-exp(-delta*13.))
		if absf(float(f.level)-float(f.last_level))>.012:
			f.last_level=f.level
			f.liquid.mesh=lathe(float(f.level),f.liquid_material,true) if f.level>.005 else null
	animate_flame()
	update_inspector()
func animate_flame():
	var mm=flame.multimesh;var on=heater_toggle.button_pressed;var power=heater_control.value/2500.
	mm.visible_instance_count=48 if on else 0;heater_ring.emission_energy_multiplier=power*3. if on else 0.
	if not on:return
	for i in 48:
		var phase=render_clock*2.8+float(i)*.618;var t=fposmod(phase,1.);var a=float(i)*2.399+render_clock*.4
		var rad=.32*(1.-t)*(.6+.4*sin(float(i)*4.));var p=Vector3(SOURCE.x+cos(a)*rad,.48+t*.70, sin(a)*rad)
		var scale=Vector3(.08+.09*(1.-t),.16+.25*power,.08+.09*(1.-t));mm.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(scale),p));mm.set_instance_color(i,Color(.20,.6,1.,.55).lerp(Color(1.,.32,.025,.3),t))
func column_fill(cells:float)->float:
	var remaining=cells
	for y in NY:
		var count=0
		for z in NZ:
			for x in NX:
				if Vector2(x+.5-NX*.5,z+.5-NZ*.5).length()<profile[y]:count+=1
		if count>0 and remaining<=float(count):return float(y)+remaining/float(count)
		remaining-=count
	return float(NY)
func density_update(f:Dictionary,vap:PackedFloat32Array,fields:PackedFloat32Array):
	var images:Array[Image]=[];var arr:PackedFloat32Array;arr.resize(NX*NY)
	for z in NZ:
		for y in NY:
			for x in NX:
				var i=x+NX*(y+NY*z);arr[x+NX*y]=clampf(vap[i]*2e7,0.,4.) if fields[4*i+3]>.5 else 0.
		images.append(Image.create_from_data(NX,NY,false,Image.FORMAT_RF,arr.to_byte_array()))
	f.density.update(images)
func update_flask(index:int,stats:PackedFloat32Array,fields:PackedFloat32Array,vap:PackedFloat32Array):
	var f=flasks[index];var center:Vector3=f.center;var settled=0.;var count=0;var mm=f.drops.multimesh
	for z in NZ:
		for x in NX:
			var supported=true
			var seen_active=false
			for y in NY:
				var i=x+NX*(y+NY*z);var mass=fields[i*4]
				if fields[i*4+3]<.5:
					if seen_active:supported=false
					continue
				seen_active=true
				if mass<1e-8:supported=false;continue
				if supported:settled+=mass*1000.
				elif count<mm.instance_count:
					var fill=clampf(mass/.000125,0.,1.);var size=.03+.22*pow(fill,1./3.);var pos=center+Vector3((x+.5-NX*.5)*CELL,(y+.5)*CELL,(z+.5-NZ*.5)*CELL)
					mm.set_instance_transform(count,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),pos));mm.set_instance_color(count,Color(.075,.65,.86,.73));count+=1
	mm.visible_instance_count=count;f.target=column_fill(settled/CAP_G)
	f.liquid_material.albedo_color=LAB_VISUALS.neutral_liquid(.46) if LAB_VISUALS.realistic() else Color(.01,.45,.65,.91).lerp(Color(.09,.69,.96,.91),clampf((stats[2]-20.)/80.,0.,1.))
	f.mist.visible=not LAB_VISUALS.realistic()
	f.drops.visible=not LAB_VISUALS.realistic()
	density_update(f,vap,fields)
func tube_position(t:float)->Vector3:
	var total=0.;var distances:PackedFloat32Array=[]
	for i in tube_path.size()-1:var d=tube_path[i].distance_to(tube_path[i+1]);distances.append(d);total+=d
	var left=clampf(t,0.,1.)*total
	for i in distances.size():
		if left<=distances[i]:return tube_path[i].lerp(tube_path[i+1],left/distances[i])
		left-=distances[i]
	return tube_path[tube_path.size()-1]
func update_tube():
	tube_flow.visible=not LAB_VISUALS.realistic()
	var vapor:PackedFloat32Array=world.tube_vapor();var water:PackedFloat32Array=world.tube_water();var count=0;var mm=tube_flow.multimesh
	for i in vapor.size():
		for sub in 3:
			var blend=(float(sub)+.5)/3.;var strength=clampf(lerpf(vapor[i],vapor[mini(i+1,vapor.size()-1)],blend)*2e7,0.,1.)
			if strength>.003:
				var p=tube_position((float(i)+blend)/float(vapor.size()));var size=.12+.44*sqrt(strength);mm.set_instance_transform(count,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p));mm.set_instance_color(count,Color(.88,.94,1.,strength*.13));count+=1
		if i<water.size() and water[i]>1e-10:
			var p=tube_position((i+.5)/float(vapor.size()))-Vector3.UP*.06;var size=.09+.10*clampf(water[i]*1e6,0.,1.);mm.set_instance_transform(count,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),p));mm.set_instance_color(count,Color(.08,.62,.96,.75));count+=1
	mm.visible_instance_count=count;valve_material.albedo_color=Color("70b7a7") if valve_control.button_pressed else Color("de7366");cooling_jacket.albedo_color=Color(.09,.67,.97,.18) if cooling_control.button_pressed else Color(.45,.54,.63,.075)
func update_visuals():
	flush_gpu(false)
	var s:PackedFloat32Array=world.stats();var r:PackedFloat32Array=world.receiver_stats();var tube:PackedFloat32Array=world.tube_stats();var flow:float=world.transfer_rate()
	inspector_values=["Boiler | bulk H2O\nLiquid %.2f g | vapor %.3f g\nMean temperature %.2f C"%[s[0],s[1],s[2]],"Receiver | bulk H2O\nLiquid %.2f g | vapor %.3f g\nMean temperature %.2f C"%[r[0],r[1],r[2]],"Transfer tube | bulk H2O\nLiquid %.3f g | vapor %.3f g\nNet transfer %.4f g/s"%[tube[0],tube[1],flow]]
	stats_label.text="BOILER    %6.2f g  |  %5.1f C\nSteam     %6.3f g\nRECEIVER  %6.2f g  |  %5.1f C\nSteam     %6.3f g\nTube      %6.3f g\nFlow      %6.4f g/s\nTime      %6.1f s"%[s[0],s[2],s[1],r[0],r[2],r[1],tube[0]+tube[1],flow,s[5]]
	status_label.text=("GPU DEVICE RESIDENT" if gpu_enabled else "CPU REFERENCE")+"  |  %.1f ms\nActual %.2fx  |  %.0f FPS"%[tick_ms,actual_rate,Engine.get_frames_per_second()]
	LabShell.report_solver(self,"GPU | resident" if gpu_enabled else "CPU | reference","2 flasks x 24x20x24 + 24 tube cells" if gpu_enabled else ("2 flasks + tube | "+gpu_reason if LabShell.compute_requested_gpu else "2 flasks x 24x20x24 + 24 tube cells"),tick_ms,actual_rate,s[5])
	update_flask(0,s,world.fields(),world.vapor());update_flask(1,r,world.receiver_fields(),world.receiver_vapor());update_tube()
func _exit_tree():gpu.cleanup()

func capture_preview():
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var image=get_viewport().get_texture().get_image()
	if image!=null:
		var target=ProjectSettings.globalize_path("user://chemlab-preview.png")
		var result=image.save_png(target)
		print("CHEMLAB_PREVIEW ",target," error=",result)

func capture_hot():
	while sim_elapsed<45.:await get_tree().process_frame
	update_visuals()
	await get_tree().create_timer(.25).timeout
	await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("user://chemlab-hot-preview.png")
	var result=get_viewport().get_texture().get_image().save_png(path)
	print("CHEMLAB_HOT_PREVIEW ",path," error=",result," real_rate=",actual_rate)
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
	pass
	var pick=-1;var closest=INF
	var origin=camera.project_ray_origin(mouse);var ray=camera.project_ray_normal(mouse)
	for i in inspector_bounds.size():
		var hit=inspector_bounds[i].intersects_ray(origin,ray)
		if hit is Vector3:
			var d=origin.distance_to(hit)
			if d<closest:closest=d;pick=i
	if pick<0 or pick>=inspector_values.size():
		inspector_panel.hide();return
	mol_hover_slot=pick;inspector_text.text=inspector_values[pick]
	inspector_panel.reset_size();inspector_panel.show()
	var dims=vp.get_visible_rect().size
	inspector_panel.position=Vector2(clampf(mouse.x+14.,0.,maxf(0.,dims.x-inspector_panel.size.x-6.)),clampf(mouse.y+14.,0.,maxf(0.,dims.y-inspector_panel.size.y-6.)))

func verify_gpu_startup()->bool:
	var cpu=ClassDB.instantiate("ChemWorld")
	var device=ClassDB.instantiate("ChemWorld")
	for i in 16:cpu.step_cpu(DT,1500.,1.)
	if not gpu.upload(device.gpu_snapshot()) or not gpu.advance(DT,16,1500.,1.,device.gpu_face_mask()):return false
	if not device.apply_gpu_checkpoint(gpu.readback(),16.*DT,gpu.flow()):return false
	var a:PackedFloat32Array=cpu.fields();var b:PackedFloat32Array=device.fields()
	var mass_error=0.;var energy_error=0.
	for i in range(0,a.size(),4):
		mass_error=maxf(mass_error,maxf(absf(a[i]-b[i]),absf(a[i+1]-b[i+1])))
		energy_error=maxf(energy_error,absf(a[i+2]-b[i+2]))
	var ok=mass_error<1e-7 and energy_error<.002
	print("DISTILL_GPU_STARTUP ",ok," mass_kg=",mass_error," enthalpy_J=",energy_error)
	return ok
func run_gpu_comparison():
	if not gpu_valid:print("DISTILL_GPU_UNAVAILABLE ",gpu_reason);get_tree().quit(2);return
	var cpu=ClassDB.instantiate("ChemWorld");var device=ClassDB.instantiate("ChemWorld")
	if not gpu.upload(device.gpu_snapshot()):get_tree().quit(2);return
	var cpu_ms=0.;var gpu_ms=0.
	for block in 100:
		var started=Time.get_ticks_usec()
		if block==30:cpu.set_tube_face_open(12,false)
		if block==45:cpu.set_tube_face_open(12,true)
		for j in 10:cpu.step_cpu(DT,2500.,1.)
		cpu_ms+=float(Time.get_ticks_usec()-started)/1000.
		started=Time.get_ticks_usec()
		if block==30:device.set_tube_face_open(12,false)
		if block==45:device.set_tube_face_open(12,true)
		if not gpu.advance(DT,10,2500.,1.,device.gpu_face_mask()) or not device.apply_gpu_checkpoint(gpu.readback(),10.*DT,gpu.flow()):
			print("DISTILL_GPU_CHECKPOINT_FAIL block=",block);get_tree().quit(2);return
		gpu_ms+=float(Time.get_ticks_usec()-started)/1000.
	var a:PackedFloat32Array=cpu.stats();var b:PackedFloat32Array=device.stats()
	var ar:PackedFloat32Array=cpu.receiver_stats();var br:PackedFloat32Array=device.receiver_stats()
	var at:PackedFloat32Array=cpu.tube_stats();var bt:PackedFloat32Array=device.tube_stats()
	var error=absf(a[0]+a[1]+ar[0]+ar[1]+at[0]+at[1]-b[0]-b[1]-br[0]-br[1]-bt[0]-bt[1])
	var ok=error<.005 and br[0]>0. and absf(ar[0]-br[0])<maxf(.05,.01*ar[0]) and absf(a[2]-b[2])<.2
	print("DISTILL_FULL_GPU_PARITY ",ok," CPU_ms=",cpu_ms," GPU_ms=",gpu_ms," mass_g_error=",error," CPU=",a," GPU=",b," receiver_cpu=",ar," receiver_gpu=",br," tube_cpu=",at," tube_gpu=",bt)
	get_tree().quit(0 if ok else 2)

func molecule_snapshots()->Array:
	if world==null:return []
	var s:PackedFloat32Array=world.stats();var r:PackedFloat32Array=world.receiver_stats();var t:PackedFloat32Array=world.tube_stats()
	if s.size()<2 or r.size()<2 or t.size()<2:return []
	var keys=["Water","Water"];var names=["Liquid water","Water vapor"]
	return [{"title":"Boiler","names":names,"keys":keys,"amounts":s.slice(0,2),"phases":[0,2],"basis":"g · mass fraction"},
	{"title":"Receiver","names":names,"keys":keys,"amounts":r.slice(0,2),"phases":[0,2],"basis":"g · mass fraction"},
	{"title":"Transfer tube","names":names,"keys":keys,"amounts":t.slice(0,2),"phases":[0,2],"basis":"g · mass fraction"}]

var mol_hover_slot=0
