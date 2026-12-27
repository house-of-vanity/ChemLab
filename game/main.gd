extends Node3D
const NX=24
const NY=20
const NZ=24
const CELL=0.2
const TANK_HALF=2.4
const BASE_Y=0.22
const GPU=preload("res://gpu_heat.gd")
var world
var gpu=GPU.new()
var gpu_enabled=false
var camera:Camera3D
var water_mesh:MeshInstance3D
var vapor_mesh:MultiMeshInstance3D
var heater_mesh:MeshInstance3D
var water_material:StandardMaterial3D
var heater_material:StandardMaterial3D
var stats_label:Label
var status_label:Label
var heater_control:HSlider
var cooling_control:CheckButton
var speed_control:HSlider
var backend_control:OptionButton
var pause_button:Button
var paused=false
var yaw=0.57
var pitch=0.48
var distance=10.7
var accumulator=0.0
var refresh=0.0
var tick_ms=0.0
var last_snapshot:PackedFloat32Array
var sim_time=0.0
var smoke=false
func _ready():
	if not ClassDB.class_exists("ChemWorld"):
		push_error("Rust GDExtension ChemWorld missing; run build.ps1")
		get_tree().quit(1)
		return
	world=ClassDB.instantiate("ChemWorld")
	build_scene()
	build_ui()
	# Compute and reference paths must agree on the same heat field.
	if gpu.setup():
		world.prepare(1.0,1000.0,0.0)
		var a:PackedFloat32Array=world.heat_cpu(1.0)
		var b:PackedFloat32Array=gpu.heat(world.fields(),1.0)
		var err=0.0
		if a.size()==b.size():
			for i in a.size():err=maxf(err,absf(a[i]-b[i]))
			gpu_enabled=err<0.0002
		print("GPU heat startup parity: ",gpu_enabled," error=",err)
		world.reset()
	backend_control.set_item_disabled(1,not gpu_enabled)
	backend_control.select(1 if gpu_enabled else 0)
	update_camera()
	update_visuals()
	if "--smoke-test" in OS.get_cmdline_user_args():
		for i in 100:
			step_once(1.0,1500.,0.2)
		var s:PackedFloat32Array=world.stats()
		print("CHEMLAB_SMOKE_OK water_g=",s[0]," vapor_g=",s[1]," maxT=",s[3]," GPU=",gpu_enabled)
		get_tree().quit(0 if s[0]+s[1]>0. and s[1]>0. else 2)
func mat(color:Color,roughness:float=0.7)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=roughness
	return m
func box(size:Vector3,pos:Vector3,material:Material)->MeshInstance3D:
	var mesh=BoxMesh.new()
	mesh.size=size
	var instance=MeshInstance3D.new()
	instance.mesh=mesh
	instance.material_override=material
	instance.position=pos
	add_child(instance)
	return instance
func build_scene():
	var env=WorldEnvironment.new()
	var e=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("111a24")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("c4def6")
	e.ambient_light_energy=0.75
	env.environment=e
	add_child(env)
	var light=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-55,-30,0)
	light.light_energy=2.0
	light.shadow_enabled=true
	add_child(light)
	var fill=OmniLight3D.new()
	fill.position=Vector3(-4,5,4)
	fill.light_color=Color("57aaff")
	fill.light_energy=1.3
	fill.omni_range=15.
	add_child(fill)
	camera=Camera3D.new()
	camera.current=true
	camera.fov=44
	add_child(camera)
	var dark=mat(Color("25323f"))
	var frame=mat(Color("657e92"),0.25)
	box(Vector3(22,.15,22),Vector3(0,-.22,0),dark)
	box(Vector3(5.25,.25,5.25),Vector3(0,-.02,0),frame)
	heater_material=mat(Color("543024"),0.42)
	heater_material.emission_enabled=true
	heater_material.emission=Color("ff6320")
	heater_material.emission_energy_multiplier=0.05
	heater_mesh=box(Vector3(4.78,.07,4.78),Vector3(0,.15,0),heater_material)
	for x in [-2.43,2.43]:
		for z in [-2.43,2.43]:box(Vector3(.055,4.13,.055),Vector3(x,2.26,z),frame)
	for y in [.19,4.27]:
		for x in [-2.43,2.43]:box(Vector3(.055,.055,4.88),Vector3(x,y,0),frame)
		for z in [-2.43,2.43]:box(Vector3(4.88,.055,.055),Vector3(0,y,z),frame)
	var glass=mat(Color(0.32,0.7,0.86,0.035),0.15)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	for x in [-2.45,2.45]:
		var pane=box(Vector3(.008,4.05,4.8),Vector3(x,2.23,0),glass)
		pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-2.45,2.45]:
		var pane=box(Vector3(4.8,4.05,.008),Vector3(0,2.23,z),glass)
		pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_mesh=MeshInstance3D.new()
	water_material=mat(Color.WHITE,0.22)
	water_material.vertex_color_use_as_albedo=true
	water_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	water_material.metallic=0.08
	water_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mesh.material_override=water_material
	water_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mesh)
	vapor_mesh=MultiMeshInstance3D.new()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	var sph=SphereMesh.new()
	sph.radius=.5
	sph.height=1.
	sph.radial_segments=8
	sph.rings=4
	mm.mesh=sph
	mm.instance_count=NX*NY*NZ
	mm.visible_instance_count=0
	vapor_mesh.multimesh=mm
	var mist=mat(Color.WHITE)
	mist.vertex_color_use_as_albedo=true
	mist.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	vapor_mesh.material_override=mist
	vapor_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vapor_mesh)
func label(parent:Control,text_value:String,font_size:int=16,color:Color=Color("b4c7db"))->Label:
	var l=Label.new()
	l.text=text_value
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_color_override("font_color",color)
	parent.add_child(l)
	return l
func button(parent:Control,text_value:String,action:Callable)->Button:
	var b=Button.new()
	b.text=text_value
	b.custom_minimum_size=Vector2(0,34)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
func slider(parent:Control,min_v:float,max_v:float,initial:float)->HSlider:
	var s=HSlider.new()
	s.min_value=min_v
	s.max_value=max_v
	s.step=1.
	s.value=initial
	s.custom_minimum_size=Vector2(230,28)
	parent.add_child(s)
	return s
func build_ui():
	var layer=CanvasLayer.new()
	add_child(layer)
	var panel=PanelContainer.new()
	panel.position=Vector2(18,18)
	panel.custom_minimum_size=Vector2(300,0)
	var style=StyleBoxFlat.new()
	style.bg_color=Color(0.04,.07,.11,.94)
	style.corner_radius_top_left=12
	style.corner_radius_top_right=12
	style.corner_radius_bottom_left=12
	style.corner_radius_bottom_right=12
	style.content_margin_left=18
	style.content_margin_right=18
	style.content_margin_top=16
	style.content_margin_bottom=16
	style.border_color=Color("34485b")
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel",style)
	layer.add_child(panel)
	var v=VBoxContainer.new()
	v.add_theme_constant_override("separation",8)
	panel.add_child(v)
	label(v,"CHEMLAB",27,Color("eff6ff"))
	label(v,"01  /  WATER & STEAM",13,Color("72c8ee"))
	label(v,"24 x 20 x 24 cells  |  SI model",13)
	v.add_child(HSeparator.new())
	stats_label=label(v,"Starting...",16,Color("deecf5"))
	status_label=label(v,"CPU reference",12,Color("81c7be"))
	v.add_child(HSeparator.new())
	label(v,"Heater power (W)",14)
	heater_control=slider(v,0,2500,0)
	var heat_text=label(v,"0 W",13,Color("ed9c6e"))
	heater_control.value_changed.connect(func(value):heat_text.text="%.0f W"%value)
	button(v,"Heat 1500 W",func():heater_control.value=1500.)
	cooling_control=CheckButton.new()
	cooling_control.text="Cool chamber walls"
	v.add_child(cooling_control)
	button(v,"Add 10 g water",func():world.add_water(12,12,10.))
	label(v,"Time scale",14)
	speed_control=slider(v,1,25,10)
	var speed_text=label(v,"10x",13)
	speed_control.value_changed.connect(func(value):speed_text.text="%.0fx"%value)
	backend_control=OptionButton.new()
	backend_control.add_item("CPU reference",0)
	backend_control.add_item("GPU heat / CPU transport",1)
	backend_control.item_selected.connect(func(ind):gpu_enabled=(ind==1 and gpu.available))
	v.add_child(backend_control)
	pause_button=button(v,"Pause",func():paused=not paused;pause_button.text="Resume" if paused else "Pause")
	button(v,"Reset",func():world.reset();heater_control.value=0;cooling_control.button_pressed=false;accumulator=0.;update_visuals())
	v.add_child(HSeparator.new())
	label(v,"Drag mouse: orbit  |  Wheel: zoom",12)
	label(v,"Click controls to heat, cool, add water.",12)
func update_camera():
	var pivot=Vector3(-.35,1.75,0)
	camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):
		yaw-=event.relative.x*.009
		pitch=clampf(pitch-event.relative.y*.009,.06,1.35)
		update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.,distance-.65);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(18.,distance+.65);update_camera()
func step_once(dt:float,heat:float,cool:float):
	var begin=Time.get_ticks_usec()
	if gpu_enabled:
		world.prepare(dt,heat,cool)
		var answer=gpu.heat(world.fields(),dt)
		if not world.apply_heat(answer):
			gpu_enabled=false
			backend_control.select(0)
			world.apply_heat(world.heat_cpu(dt))
		world.finish(dt)
	else:world.step_cpu(dt,heat,cool)
	tick_ms=float(Time.get_ticks_usec()-begin)/1000.
func _process(delta:float):
	if world==null:return
	if not paused:
		accumulator=minf(accumulator+delta*speed_control.value,4.)
		var count=0
		while accumulator>=1.0 and count<2:
			step_once(1.,heater_control.value,1. if cooling_control.button_pressed else 0.)
			accumulator-=1.
			count+=1
	refresh+=delta
	if refresh>.16:refresh=0.;update_visuals()
func h(data:PackedFloat32Array,x:int,z:int)->float:return BASE_Y+data[2*(x+NX*z)]*CELL
func point(data:PackedFloat32Array,x:int,z:int)->Vector3:return Vector3(-TANK_HALF+(x+.5)*CELL,h(data,x,z),-TANK_HALF+(z+.5)*CELL)
func water_color(data:PackedFloat32Array,x:int,z:int)->Color:
	var t=clampf((data[2*(x+NX*z)+1]-20.)/80.,0.,1.)
	return Color(0.015,.48,.72,.83).lerp(Color(.97,.35,.1,.9),t)
func vert(st:SurfaceTool,p:Vector3,n:Vector3,c:Color):
	st.set_normal(n)
	st.set_color(c)
	st.add_vertex(p)
func triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color,n:Vector3=Vector3.UP):
	vert(st,a,n,ca);vert(st,b,n,cb);vert(st,c,n,cc)
func update_visuals():
	var s:PackedFloat32Array=world.stats()
	stats_label.text="Water  %7.2f g\nSteam  %7.3f g\nWater T   %6.1f C\nPeak T    %6.1f C\nSim time  %6.0f s\nEnergy in %6.1f kJ"%[s[0],s[1],s[2],s[3],s[5],s[6]/1000.]
	status_label.text=("GPU HEAT + CPU" if gpu_enabled else "CPU REFERENCE")+"  |  %.2f ms / tick"%tick_ms
	heater_material.emission_energy_multiplier=heater_control.value/800.0
	var data:PackedFloat32Array=world.surface()
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in NZ-1:
		for x in NX-1:
			var a=point(data,x,z)
			var b=point(data,x+1,z)
			var c=point(data,x+1,z+1)
			var d=point(data,x,z+1)
			if maxf(maxf(a.y,b.y),maxf(c.y,d.y))<BASE_Y+.001:continue
			var ca=water_color(data,x,z)
			var cb=water_color(data,x+1,z)
			var cc=water_color(data,x+1,z+1)
			var cd=water_color(data,x,z+1)
			triangle(st,a,c,b,ca,cc,cb)
			triangle(st,a,d,c,ca,cd,cc)
	for i in NX-1:
		for side in 4:
			var x0=0 if side==0 else NX-1 if side==1 else i
			var x1=x0 if side<2 else i+1
			var z0=i if side<2 else 0 if side==2 else NZ-1
			var z1=i+1 if side<2 else z0
			var a=point(data,x0,z0)
			var b=point(data,x1,z1)
			if maxf(a.y,b.y)<BASE_Y+.001:continue
			var c=Vector3(b.x,BASE_Y,b.z)
			var d=Vector3(a.x,BASE_Y,a.z)
			var ca=water_color(data,x0,z0)
			var cb=water_color(data,x1,z1)
			var n=Vector3.LEFT if side==0 else Vector3.RIGHT if side==1 else Vector3.FORWARD if side==2 else Vector3.BACK
			triangle(st,a,b,c,ca,cb,cb,n)
			triangle(st,a,c,d,ca,cb,ca,n)
	water_mesh.mesh=st.commit()
	var vap:PackedFloat32Array=world.vapor()
	var mm=vapor_mesh.multimesh
	var visible=0
	for z in NZ:
		for y in NY:
			for x in NX:
				var i=x+NX*(y+NY*z)
				var m=vap[i]
				if m<2e-10:continue
				var strength=clampf(m*1e7,0.04,1.)
				var size=.15+.45*sqrt(strength)
				var pos=Vector3(-TANK_HALF+(x+.5)*CELL,BASE_Y+(y+.5)*CELL,-TANK_HALF+(z+.5)*CELL)
				mm.set_instance_transform(visible,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),pos))
				mm.set_instance_color(visible,Color(.88,.94,1.,clampf(strength*.31,.015,.29)))
				visible+=1
	mm.visible_instance_count=visible
func _exit_tree():gpu.cleanup()
