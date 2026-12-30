extends Node3D
## The clock is an analogue display of committed model time, not a separate
## animation clock. Static dial geometry is batched; only three real hand
## meshes are dynamic RTX instances. No per-frame mesh rebuilds.
const AUTHORED=preload("res://lab_authored_materials.gd")
const CLOCK_FONT=preload("res://assets/fonts/LiberationSansBold.ttf")
const ROOM_LAYER=512
const FACE_Z=.105
const START_SECONDS=0.0
var model_owner:Node
var model_seconds:=0.0
var displayed_tick:=-1
var hour_hand:MeshInstance3D
var minute_hand:MeshInstance3D
var second_hand:MeshInstance3D
var minute_marks:MeshInstance3D
var hour_marks:MeshInstance3D
var face_numbers:MeshInstance3D

func _material(tint:Color, roughness:float, metallic:float=0.)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=tint;m.roughness=roughness;m.metallic=metallic
	if metallic>.5:
		m.set_meta("rt_finish","brushed");AUTHORED.apply_standard(m,"brushed_metal",2.0,.28)
	return m

func _mesh(label:String,mesh:Mesh,mat:Material,at:Vector3=Vector3.ZERO,dynamic:bool=false)->MeshInstance3D:
	var item=MeshInstance3D.new()
	item.name=label;item.mesh=mesh;item.material_override=mat;item.position=at
	# Moving hands are deliberately excluded from the static reflection probe;
	# the live RTX path re-reads their transforms for real reflections/shadows.
	item.layers=1 if dynamic else 1|ROOM_LAYER
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(item)
	if dynamic:item.add_to_group("rt_dynamic")
	return item

func _disk(label:String,radius:float,depth:float,z:float,mat:Material)->MeshInstance3D:
	var m=CylinderMesh.new();m.top_radius=radius;m.bottom_radius=radius;m.height=depth;m.radial_segments=64;m.rings=1
	var node=_mesh(label,m,mat,Vector3(0,0,z));node.rotation.x=PI*.5
	return node

func _ring(label:String,inner:float,outer:float,z:float,mat:Material)->MeshInstance3D:
	var m=TorusMesh.new();m.inner_radius=inner;m.outer_radius=outer;m.rings=64;m.ring_segments=10
	var node=_mesh(label,m,mat,Vector3(0,0,z));node.rotation.x=PI*.5
	return node

func _ticks(label:String,major:bool,mat:Material)->MeshInstance3D:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var unit=BoxMesh.new()
	unit.size=Vector3(.016 if major else .008,.055 if major else .023,.007 if major else .004)
	var r=.435 if major else .447
	for n in 60:
		if (n%5==0)!=major:continue
		var a=TAU*float(n)/60.
		var origin=Vector3(sin(a)*r,cos(a)*r,FACE_Z+.017)
		st.append_from(unit,0,Transform3D(Basis(Vector3(0,0,1),-a),origin))
	return _mesh(label,st.commit(),mat)

func _numbers(mat:Material)->MeshInstance3D:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 12:
		var digit=TextMesh.new();digit.text=str(12 if n==0 else n);digit.font=CLOCK_FONT
		digit.font_size=64;digit.pixel_size=.00125;digit.depth=.005;digit.curve_step=1.6
		digit.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;digit.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		var a=TAU*float(n)/12.
		var center=Vector3(sin(a)*.348,cos(a)*.348,FACE_Z+.016)
		for surface in digit.get_surface_count():
			st.append_from(digit,surface,Transform3D(Basis.IDENTITY,center))
	return _mesh("Raised enamel face numerals",st.commit(),mat)

func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3):
	st.set_normal(normal);st.add_vertex(a)
	st.set_normal(normal);st.add_vertex(b)
	st.set_normal(normal);st.add_vertex(c)

func _hand_mesh(points:PackedVector2Array,thickness:float)->ArrayMesh:
	# Explicit front, back and bevel-free side triangles. Godot uses clockwise
	# front-face winding; the normal is supplied for each physical surface.
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri=Geometry2D.triangulate_polygon(points)
	var front=thickness*.5
	var back=-front
	for i in range(0,tri.size(),3):
		var a=points[tri[i]];var b=points[tri[i+1]];var c=points[tri[i+2]]
		if (b-a).cross(c-a)>0.:
			var swap=b;b=c;c=swap
		_triangle(st,Vector3(a.x,a.y,front),Vector3(b.x,b.y,front),Vector3(c.x,c.y,front),Vector3(0,0,1))
		_triangle(st,Vector3(a.x,a.y,back),Vector3(c.x,c.y,back),Vector3(b.x,b.y,back),Vector3(0,0,-1))
	var area=0.
	for i in points.size():area+=points[i].cross(points[(i+1)%points.size()])
	for i in points.size():
		var a=points[i];var b=points[(i+1)%points.size()]
		if area<0.:
			var swap=a;a=b;b=swap
		var outward=Vector2(b.y-a.y,a.x-b.x).normalized()
		var norm=Vector3(outward.x,outward.y,0.)
		_triangle(st,Vector3(a.x,a.y,back),Vector3(a.x,a.y,front),Vector3(b.x,b.y,front),norm)
		_triangle(st,Vector3(a.x,a.y,back),Vector3(b.x,b.y,front),Vector3(b.x,b.y,back),norm)
	return st.commit()

func build():
	name="Laboratory analogue clock"
	process_priority=10
	var shell=_material(Color("#57483b"),.40,.72)
	var brass=_material(Color("#bda174"),.31,.84)
	var polished=_material(Color("#d7c49a"),.21,.90)
	var enamel=_material(Color("#eee9d8"),.48)
	var ink=_material(Color("#273331"),.42,0. if preload("res://lab_pt_atlas.gd").active() else .11)
	var dark_metal=_material(Color("#252c2d"),.32,.68)
	var red=_material(Color("#a62f29"),.29,0. if preload("res://lab_pt_atlas.gd").active() else .32)
	# Cylindrical housing, face and two rolled metallic rims are actual solids.
	_disk("Clock housing back",.535,.112,.015,shell)
	_disk("Clock enamel dial",.482,.026,FACE_Z,enamel)
	_ring("Clock rolled brass rim",.476,.543,.109,brass)
	_ring("Clock polished inner lip",.471,.485,.125,polished)
	minute_marks=_ticks("48 raised minute marks",false,ink)
	hour_marks=_ticks("12 raised hour marks",true,dark_metal)
	face_numbers=_numbers(ink)
	# Broad hour hand, tapered minute hand and a fine separate red second
	# hand with counterweight; each rotates about its own fixed spindle.
	hour_hand=_mesh("Clock hour hand",_hand_mesh(PackedVector2Array([
		Vector2(-.016,-.039),Vector2(-.029,.018),Vector2(-.019,.198),
		Vector2(0,.244),Vector2(.019,.198),Vector2(.029,.018),Vector2(.016,-.039)]),.012),dark_metal,Vector3(0,0,.146),true)
	minute_hand=_mesh("Clock minute hand",_hand_mesh(PackedVector2Array([
		Vector2(-.012,-.049),Vector2(-.016,.026),Vector2(-.011,.312),
		Vector2(0.,.368),Vector2(.011,.312),Vector2(.016,.026),Vector2(.012,-.049)]),.009),dark_metal,Vector3(0,0,.164),true)
	second_hand=_mesh("Clock second hand",_hand_mesh(PackedVector2Array([
		Vector2(-.014,-.100),Vector2(-.014,-.055),Vector2(-.005,-.033),
		Vector2(-.005,.394),Vector2(0.,.422),Vector2(.005,.394),
		Vector2(.005,-.033),Vector2(.014,-.055),Vector2(.014,-.100)]),.006),red,Vector3(0,0,.180),true)
	_disk("Clock spindle brass collar",.031,.014,.189,brass)
	_disk("Clock spindle polished pin",.016,.010,.201,polished)
	set_model_time(0.)

func bind_model_owner(owner:Node):
	model_owner=owner
	sync_from_model()

func set_model_time(seconds:float):
	if not is_finite(seconds):return
	model_seconds=maxf(0.,seconds)
	var tick=int(floor(model_seconds+1.e-8))
	if displayed_tick==tick:return
	displayed_tick=tick
	var dial_time=float(tick)+START_SECONDS
	# Integer mechanical seconds; the hour/minute hands advance one honest
	# simulated second at each tick and reset with the simulation world.
	if is_instance_valid(hour_hand):hour_hand.rotation.z=-TAU*fposmod(dial_time,43200.)/43200.
	if is_instance_valid(minute_hand):minute_hand.rotation.z=-TAU*fposmod(dial_time,3600.)/3600.
	if is_instance_valid(second_hand):second_hand.rotation.z=-TAU*fposmod(dial_time,60.)/60.

func sync_from_model():
	if not is_instance_valid(model_owner):return
	# Sandbox replaces world on preset/reset/import, so resolve the current
	# instance each time rather than capturing a stale world reference.
	var solver=model_owner.get("world")
	if solver!=null and is_instance_valid(solver) and solver.has_method("time"):
		set_model_time(float(solver.time()))

func _process(_delta:float):
	sync_from_model()
