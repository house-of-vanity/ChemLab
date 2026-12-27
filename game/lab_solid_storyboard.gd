extends Node3D
## Conceptual grain-boundary illustration, not a fracture solver.
## Irregular grains share deterministic corners; meshes are built just once.
const NX=7
const NZ=4
const DX=.54
const DZ=.52
const THICK=.20
var pieces:Array[MeshInstance3D]=[]
var centers:Array[Vector3]=[]
var surface_materials:Array[StandardMaterial3D]=[]
var boundary_labels:Label3D
var label:Label3D
var contact_marker:MeshInstance3D
var last_progress=-1.
func corner(x:int,z:int)->Vector2:
	var jx=0. if x==0 or x==NX else sin(float(x*29+z*13))*.13
	var jz=0. if z==0 or z==NZ else cos(float(x*17+z*31))*.12
	return Vector2((float(x)-NX*.5)*DX+jx,(float(z)-NZ*.5)*DZ+jz)
func material(color:Color,metallic:float)->StandardMaterial3D:
	var m=StandardMaterial3D.new()
	m.albedo_color=color;m.metallic=metallic;m.roughness=.38
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m
func tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3):
	st.add_vertex(a);st.add_vertex(b);st.add_vertex(c)
func grain_mesh(polygon:PackedVector2Array,center:Vector2)->ArrayMesh:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top:PackedVector3Array=[];var bottom:PackedVector3Array=[]
	for p in polygon:
		var q:Vector2=(p-center)*.991
		top.append(Vector3(q.x,THICK,q.y));bottom.append(Vector3(q.x,0.,q.y))
	tri(st,top[0],top[2],top[1]);tri(st,top[0],top[3],top[2])
	tri(st,bottom[0],bottom[1],bottom[2]);tri(st,bottom[0],bottom[2],bottom[3])
	for j in 4:
		var k=(j+1)%4
		tri(st,bottom[j],top[j],top[k]);tri(st,bottom[j],top[k],bottom[k])
	st.generate_normals()
	return st.commit()
func tag(text:String,pos:Vector3,size:int,color:Color)->Label3D:
	var l=Label3D.new();l.text=text;l.position=pos;l.modulate=color;l.font_size=size;l.outline_size=6
	l.pixel_size=.007;l.billboard=BaseMaterial3D.BILLBOARD_ENABLED;l.no_depth_test=false
	add_child(l);return l
func _ready():
	# Dark support tray anchors the storyboard on the bench, not in liquid.
	var tray=MeshInstance3D.new()
	var shape=BoxMesh.new();shape.size=Vector3(NX*DX+.6,.08,NZ*DZ+.5)
	tray.mesh=shape;tray.position=Vector3(0,.045,0)
	tray.material_override=material(Color("354047"),.12);add_child(tray)
	for z in NZ:
		for x in NX:
			var polygon=PackedVector2Array([corner(x,z),corner(x+1,z),corner(x+1,z+1),corner(x,z+1)])
			var center=(polygon[0]+polygon[1]+polygon[2]+polygon[3])*.25
			var grain=MeshInstance3D.new()
			grain.mesh=grain_mesh(polygon,center)
			var metallic_shade=.57+.11*sin(float(x*5+z*9))
			var m=material(Color(metallic_shade,metallic_shade+.025,metallic_shade+.05),.64)
			grain.material_override=m
			var p=Vector3(center.x,.09,center.y)
			grain.position=p;add_child(grain);pieces.append(grain);centers.append(p);surface_materials.append(m)
	contact_marker=MeshInstance3D.new()
	var cap=SphereMesh.new();cap.radius=.22;cap.height=.16;cap.radial_segments=24;cap.rings=8
	contact_marker.mesh=cap;contact_marker.position=Vector3(-NX*DX*.5+.22,.31,0.)
	contact_marker.material_override=material(Color("c3d6e5"),.80);add_child(contact_marker)
	boundary_labels=tag("Aluminium grains  /  liquid Ga (schematic)",Vector3(0,.65,-1.35),30,Color("d4eef5"))
	label=tag("",Vector3(0,.65,1.35),26,Color("ffe3a3"))
	show_progress(0.)
func show_progress(value:float):
	var p=clampf(value,0.,1.)
	if absf(p-last_progress)<.001:return
	last_progress=p
	# Stages are chosen to show the concept, not mapped to local strength,
	# diffusion rate, applied load, time, or any real specimen dimensions.
	var contact=smoothstep(.02,.65,p)
	var opening=smoothstep(.68,1.,p)
	for i in pieces.size():
		var x=i%NX;var z=int(i/NX)
		var base=.57+.11*sin(float(x*5+z*9))
		var accent=smoothstep(float(x)/NX-.2,float(x)/NX+.2,contact)
		surface_materials[i].albedo_color=Color(base,base+.025,base+.05).lerp(Color("ac9572"),accent*.45)
		var offset=Vector3(centers[i].x*.095,0.,centers[i].z*.14)*opening
		pieces[i].position=centers[i]+offset
		pieces[i].rotation.y=sin(float(i*7))*.045*opening
	label.text="Illustrative stage %d%%  •  %s"%[int(p*100.),"Contact" if p<.2 else ("Grain boundaries highlighted" if p<.7 else "Schematic separation")]
	if p==1.:label.text="Illustration complete  •  not a strength prediction"
