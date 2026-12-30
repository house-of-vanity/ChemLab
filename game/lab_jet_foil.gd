extends Node3D
## Reusable reduced demonstration apparatus: existing glass/bench heater,
## electrically driven reversible ambient pump and movable thin steel foil.
const HOSE=preload("res://lab_hose.gd")
const PICKING=preload("res://lab_picking.gd")
const MOTION=preload("res://lab_motion.gd")
const PT_ATLAS=preload("res://lab_pt_atlas.gd")
const GAS_PT_SHADER=preload("res://shaders/jet_heat_pt.gdshader")
const GAS_SHADER=preload("res://shaders/jet_heat.gdshader")
const SCALE=.045
const HEIGHT=.07/SCALE
const SIZE=.072/SCALE
const CUBE=.10/SCALE
var source:Node3D
var control_face:MeshInstance3D
var base_mesh:MeshInstance3D
var switch:MeshInstance3D
var mode_switch:MeshInstance3D
var knob:MeshInstance3D
var switch_mat:StandardMaterial3D
var plate:Node3D
var foil:MeshInstance3D
var thermal_mat:StandardMaterial3D
var normal_mat:StandardMaterial3D
var foil_tex:ImageTexture
var gas_tex:Texture
var plume:MeshInstance3D
var read:Label3D
var source_read:Label3D
var arrows:Array[Node3D]=[]
var radial:Array[Node3D]=[]
var internal:Array[Node3D]=[]
var hose:MeshInstance3D
var sleeve:MeshInstance3D
var source_vessel:Dictionary
var source_id:int
var station_origin=Vector3.ZERO
var inlet:Vector3
var outlet:Vector3
var animation=0.
var drag_offset=Vector3.ZERO
var snapshot:Dictionary={}
var flow_layer=false
var pump_dir=1.
var pump_power=1.
var pump_on=false
func metal(color:Color,rough=.35)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=color;m.roughness=rough;m.metallic=.55;return m
func box(parent:Node3D,size:Vector3,pos:Vector3,m:Material)->MeshInstance3D:
	var b=BoxMesh.new();b.size=size
	var mesh=MeshInstance3D.new();mesh.mesh=b;mesh.position=pos;mesh.material_override=m;parent.add_child(mesh);return mesh
func cylinder(parent:Node3D,radius:float,height:float,pos:Vector3,m:Material)->MeshInstance3D:
	var c=CylinderMesh.new();c.top_radius=radius;c.bottom_radius=radius;c.height=height
	var mesh=MeshInstance3D.new();mesh.mesh=c;mesh.position=pos;mesh.material_override=m;parent.add_child(mesh);return mesh
func label_at(parent:Node3D,pos:Vector3,text:String,size=40)->Label3D:
	var l=Label3D.new();l.position=pos;l.text=text;l.font_size=size;l.pixel_size=.007;l.billboard=BaseMaterial3D.BILLBOARD_ENABLED;l.outline_size=5;l.modulate=Color.WHITE;parent.add_child(l);return l
func arrow(parent:Node3D,color:Color)->Node3D:
	var ar=Node3D.new();parent.add_child(ar)
	var m=StandardMaterial3D.new();m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.albedo_color=color
	cylinder(ar,.025,.27,Vector3(0,0,0),m)
	var cone=CylinderMesh.new();cone.top_radius=0.;cone.bottom_radius=.075;cone.height=.13
	var h=MeshInstance3D.new();h.mesh=cone;h.position.y=.2;h.material_override=m;ar.add_child(h)
	return ar
func setup(world,id:int,vessel:Dictionary):
	source_id=id;source_vessel=vessel;world.jet_enable(id)
	inlet=vessel["port_mounts"][0].world_transform(vessel["root"]).origin
	outlet=vessel["port_mounts"][1].world_transform(vessel["root"]).origin
	station_origin=vessel["root"].position
	source=Node3D.new();source.position=station_origin+Vector3(-3.1,0.,0.);add_child(source)
	var dark=metal(Color("344454"));var steel=metal(Color("8e9ba1"));var paper=metal(Color("e3d4a9"),.9);paper.metallic=0.
	base_mesh=box(source,Vector3(1.65,.45,1.35),Vector3(0,.25,0),dark)
	control_face=box(source,Vector3(1.5,.018,.8),Vector3(0,.486,.25),paper)
	cylinder(source,.26,.12,Vector3(.52,.54,-.2),steel)
	cylinder(source,.065,.13,Vector3(.52,.66,-.2),steel)
	switch_mat=metal(Color("944643"),.65);switch=box(source,Vector3(.30,.14,.25),Vector3(-.48,.57,.53),switch_mat)
	mode_switch=box(source,Vector3(.30,.14,.25),Vector3(-.02,.57,.53),steel)
	box(source,Vector3(.90,.024,.10),Vector3(.10,.51,-.22),dark)
	knob=box(source,Vector3(.13,.13,.19),Vector3(.55,.57,-.22),steel)
	label_at(source,Vector3(-.48,.67,.84),"ON",22);label_at(source,Vector3(-.02,.67,.84),"REV",22)
	label_at(source,Vector3(.08,.72,-.50),"FLOW",22)
	source_read=label_at(source,Vector3(0,1.15,-.50),"Air pump OFF",30)
	hose=MeshInstance3D.new();var rubber=metal(Color(.60,.73,.77,.48),.42);rubber.metallic=0.;rubber.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;hose.material_override=rubber;add_child(hose)
	sleeve=MeshInstance3D.new();var sm=ShaderMaterial.new();sm.shader=preload("res://shaders/hose_flow.gdshader");sm.render_priority=4;sleeve.material_override=sm;sleeve.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(sleeve)
	plate=Node3D.new();plate.position=outlet+Vector3.UP*HEIGHT;add_child(plate)
	normal_mat=metal(Color("a8b7c2"),.25);normal_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	thermal_mat=StandardMaterial3D.new();thermal_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;thermal_mat.cull_mode=BaseMaterial3D.CULL_DISABLED;thermal_mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var plane=PlaneMesh.new();plane.size=Vector2(SIZE,SIZE)
	foil=MeshInstance3D.new();foil.mesh=plane;foil.material_override=normal_mat;plate.add_child(foil)
	# Thin foil mounted on a cantilever frame; its feet are away from glass.
	for side in [-1.,1.]:
		box(plate,Vector3(.07,.08,SIZE+.12),Vector3(side*SIZE*.5,0,0),steel)
	box(plate,Vector3(.08,.11,.73),Vector3(0.,-.015,-SIZE*.5-.34),steel)
	box(plate,Vector3(.12,plate.position.y,.12),Vector3(0.,-plate.position.y*.5,-SIZE*.5-.78),dark)
	box(plate,Vector3(.72,.1,.48),Vector3(0.,-plate.position.y+.05,-SIZE*.5-.78),dark)
	read=label_at(plate,Vector3(0,.35,-.84),"Thin stainless foil",34)
	var plume_mesh=BoxMesh.new();plume_mesh.size=Vector3.ONE*CUBE
	plume=MeshInstance3D.new();plume.mesh=plume_mesh;plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm=ShaderMaterial.new();pm.shader=GAS_PT_SHADER if PT_ATLAS.active() else GAS_SHADER;pm.set_shader_parameter("side",CUBE);plume.material_override=pm;add_child(plume)
	for i in 3:arrows.append(arrow(self,Color("f74235")))
	for i in 2:internal.append(arrow(self,Color("f74235")))
	for i in 4:radial.append(arrow(self,Color("f9a74b")))
	sync_geometry(world);refresh(world,7)
func point_on_height(camera:Camera3D,screen:Vector2,y:float)->Vector3:
	var o=camera.project_ray_origin(screen);var ray=camera.project_ray_normal(screen)
	if absf(ray.y)<.00001:return Vector3(INF,INF,INF)
	var t=(y-o.y)/ray.y
	return o+ray*t if t>0. else Vector3(INF,INF,INF)
# A physical upper pump face never becomes a camera drag. The two
# buttons have mutually exclusive virtual targets; the slider owns its
# entire track plus an invisible padded area.
func hit_info(camera:Camera3D,screen:Vector2,touch=false)->Vector2:
	if switch==null:return Vector2(0,INF)
	var o=camera.project_ray_origin(screen);var ray=camera.project_ray_normal(screen)
	var a=PICKING.distance(switch,o,ray);var b=PICKING.distance(mode_switch,o,ray)
	var f=PICKING.distance(foil,o,ray);var k=PICKING.distance(knob,o,ray)
	var closest=minf(minf(a,b),minf(f,k))
	if is_finite(closest):
		if closest==a:return Vector2(1,a)
		if closest==b:return Vector2(3,b)
		if closest==f:return Vector2(2,f)
		return Vector2(4,k)
	var plane=point_on_height(camera,screen,source.global_position.y+.57)
	if not plane.is_finite():return Vector2(0,INF)
	var p=source.to_local(plane);var pt=Vector2(p.x,p.z);var distance=o.distance_to(plane)
	var pad=.12 if touch else .06
	# Split the gap between the ON and REV keys; they never overlap.
	if pt.x>=-.70-pad and pt.x<-.25 and absf(pt.y-.53)<=.125+pad:return Vector2(1,distance)
	if pt.x>=-.25 and pt.x<=.20+pad and absf(pt.y-.53)<=.125+pad:return Vector2(3,distance)
	if pt.x>=-.35-pad and pt.x<=.55+pad and absf(pt.y+.22)<=.10+pad:return Vector2(4,distance)
	var face_point=point_on_height(camera,screen,source.global_position.y+.475)
	if face_point.is_finite():
		var q=source.to_local(face_point)
		if absf(q.x)<=.825 and absf(q.z)<=.675:return Vector2(5,o.distance_to(face_point))
	return Vector2(0,INF)
func hit(camera:Camera3D,screen:Vector2,touch=false)->int:
	return int(hit_info(camera,screen,touch).x)
func begin_drag(camera:Camera3D,point:Vector2):
	drag_offset=plate.global_position-point_on_height(camera,point,plate.global_position.y)
func move_to(world,camera:Camera3D,point:Vector2):
	var p=point_on_height(camera,point,plate.global_position.y)+drag_offset
	if not p.is_finite():return
	plate.position.x=clampf(p.x,maxf(-7.5,station_origin.x-4.),minf(7.5,station_origin.x+4.));plate.position.z=clampf(p.z,maxf(-4.0,station_origin.z-3.),minf(4.0,station_origin.z+3.))
	sync_geometry(world)
func change_power(world,camera:Camera3D,point:Vector2):
	var p=source.to_local(point_on_height(camera,point,.57))
	if not p.is_finite():return
	pump_power=clampf((p.x+.35)/.90,0.,1.);knob.position.x=-.35+.90*pump_power
	world.jet_pump(pump_on,pump_dir,pump_power)
func toggle(world):
	pump_on=not pump_on;world.jet_pump(pump_on,pump_dir,pump_power)
func reverse(world):
	pump_dir=-pump_dir;world.jet_pump(pump_on,pump_dir,pump_power)
func sync_geometry(world):
	if not is_instance_valid(source_vessel.get("root")):return
	var i:Transform3D=source_vessel["port_mounts"][0].world_transform(source_vessel["root"])
	var o:Transform3D=source_vessel["port_mounts"][1].world_transform(source_vessel["root"])
	inlet=i.origin;outlet=o.origin
	var pump_port=source.to_global(Vector3(.52,.72,-.2))
	if HOSE.update_hose(hose,pump_port,inlet,Vector3.UP,i.basis.y.normalized(),.065):
		var path:PackedVector3Array=hose.get_meta("hose_spine",PackedVector3Array())
		sleeve.mesh=HOSE.tube(path,.066,10)
		var total=0.
		for k in range(1,path.size()):total+=path[k-1].distance_to(path[k])
		sleeve.material_override.set_shader_parameter("path_uv_length",maxf(.001,total/(.066*TAU)))
	plume.position=outlet+Vector3.UP*CUBE*.5
	var p=(plate.global_position-outlet)*SCALE
	world.jet_move(p.x,p.y,p.z)
static func gradient(t:float)->Color:
	if t<25.:return Color(.08,.2,.88).lerp(Color(.20,.70,.90),clampf((t-5.)/20.,0.,1.))
	if t<50.:return Color(.20,.70,.90).lerp(Color(.98,.85,.18),clampf((t-25.)/25.,0.,1.))
	if t<80.:return Color(.98,.85,.18).lerp(Color(.93,.13,.06),clampf((t-50.)/30.,0.,1.))
	if t<120.:return Color(.93,.13,.06).lerp(Color(.88,.16,.80),clampf((t-80.)/40.,0.,1.))
	return Color(.88,.16,.80).lerp(Color(1.,.86,.95),clampf((t-120.)/80.,0.,1.))
func refresh(world,layer:int):
	snapshot=world.jet_snapshot()
	if snapshot.is_empty():return
	pump_on=bool(snapshot["on"]);pump_dir=float(snapshot["direction"]);pump_power=float(snapshot["power"])
	var temps:PackedFloat32Array=snapshot["foil"];var gas:PackedFloat32Array=snapshot["gas"]
	switch_mat.albedo_color=Color("5bbf72") if pump_on else Color("944643")
	source_read.text="PUMP %s | %s %d%%\nWall %.1f°C · outlet %.1f°C"%["ON" if pump_on else "OFF","BLOW" if pump_dir>0. else "SUCTION",roundi(pump_power*100.),snapshot["wall_c"],snapshot["outlet_c"]]
	if not bool(snapshot["valid"]):source_read.text+="\nOnly open empty air flask"
	read.text="Thin steel foil | center %.1f°C"%temps[40]
	if layer in [3,7]:
		read.text+="\n%.1f–%.1f°C | %+.3f W"%[Array(temps).min(),Array(temps).max(),snapshot["plate_power"]]
		var im=Image.create(9,9,false,Image.FORMAT_RGBA8)
		for y in 9:
			for x in 9:im.set_pixel(x,y,gradient(temps[x+9*y]))
		if foil_tex==null:foil_tex=ImageTexture.create_from_image(im)
		else:foil_tex.update(im)
		thermal_mat.albedo_texture=foil_tex;foil.material_override=thermal_mat
	else:foil.material_override=normal_mat
	plume.visible=layer in [3,7] and Array(gas).max()>25.05
	if plume.visible:
		var slices:Array[Image]=[]
		for z in 5:
			var im=Image.create(5,5,false,Image.FORMAT_RGBA8)
			for y in 5:
				for x in 5:
					var f=clampf((gas[x+5*(y+5*z)]-25.)/175.,0.,1.)
					im.set_pixel(x,y,Color(f,0.,0.,1.))
			slices.append(im)
		gas_tex=PT_ATLAS.upload(gas_tex,slices)
		plume.material_override.set_shader_parameter("heat",gas_tex)
	flow_layer=layer in [4,5]
	var active=flow_layer and absf(float(snapshot["actual_flow"]))>.00000001
	for a in arrows:a.visible=active
	for a in internal:a.visible=active
	if not flow_layer:MOTION.clear(sleeve)
	else:MOTION.animate(sleeve,float(snapshot["actual_flow"]),.00000001,.000020,0.,0.)
	var p=plate.global_position-outlet
	for a in radial:a.visible=active and pump_dir>0. and absf(p.x)<SIZE*.5 and absf(p.z)<SIZE*.5 and p.y>0. and p.y<CUBE
func tick(delta:float,paused:bool,rate:float):
	if not paused:animation=fposmod(animation+delta*rate*.8*absf(float(snapshot.get("actual_flow",0.)))/.000020,1.)
	if flow_layer:MOTION.animate(sleeve,float(snapshot.get("actual_flow",0.)),.00000001,.000020,delta,0. if paused else delta*rate)
	var stop=plate.global_position.y-outlet.y if radial[0].visible else CUBE
	for i in arrows.size():
		var a=arrows[i];var f=fposmod(animation+float(i)/arrows.size(),1.)
		a.position=outlet+Vector3.UP*(.20+(f if pump_dir>0. else 1.-f)*maxf(.01,stop-.42))
		a.rotation.z=0. if pump_dir>0. else PI
	for i in internal.size():
		var a=internal[i];var t=fposmod(animation+float(i)*.45,1.);var down= i==0
		a.position=(inlet if down else outlet)-Vector3.UP*(.3+(t if down else 1.-t)*.85)
		a.rotation.z=PI if down==(pump_dir>0.) else 0.
	for i in radial.size():
		var a=radial[i];var theta=float(i)*TAU/4.;var dir=Vector3(cos(theta),0.,sin(theta))
		a.position=Vector3(outlet.x,plate.position.y-.15,outlet.z)+dir*(.17+.5*animation)
		a.basis=Basis(Quaternion(Vector3.UP,dir));a.scale=Vector3.ONE*.65

func foil_sample()->Dictionary:
	var t:PackedFloat32Array=snapshot.get("foil",PackedFloat32Array())
	if t.size()!=81:return {}
	return {"probe_kind":"jetfoil","probe_id":source_id,"title":"Stainless steel foil","names":["Stainless steel alloy"],"keys":["Stainless steel alloy"],"amounts":[2.04768],"phases":[1],"basis":"g (nominal sheet mass)","summary":"Center %.1f°C | edge %.1f°C | heat %+.3f W (estimated)"%[t[40],t[0],snapshot.get("plate_power",0.)]}
