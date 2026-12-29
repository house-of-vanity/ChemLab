extends Node3D
## A structural editor part, independent from solver vessels.
const ROOM=preload("res://lab_render_room.gd")
const DEFAULT_SIZE=Vector2(4.8,3.2)
const DEFAULT_HEIGHT=1.30
var platform_id=-1
var footprint=DEFAULT_SIZE
var rise=DEFAULT_HEIGHT
func box_mesh(size:Vector3,p:Vector3,m:Material):
	var shape=BoxMesh.new();shape.size=size
	var node=MeshInstance3D.new();node.mesh=shape;node.position=p;node.material_override=m
	add_child(node);return node
func build(id:int,size:Vector2,height:float):
	platform_id=id;footprint=size;rise=height;name="Workbench platform "+str(id)
	var top=ROOM._bench_material();var steel=ROOM.metal(Color("899b98"),.40)
	var enamel=ROOM.solid(Color("52676a"),.54)
	var deck=box_mesh(Vector3(size.x,.16,size.y),Vector3(0.,height-.08,0.),top);deck.name="Platform work surface"
	for x in [-size.x*.5+.14,size.x*.5-.14]:
		for z in [-size.y*.5+.14,size.y*.5-.14]:
			box_mesh(Vector3(.14,height-.16,.14),Vector3(x,(height-.16)*.5,z),steel)
			box_mesh(Vector3(.30,.08,.30),Vector3(x,.04,z),enamel)
	# Full-width enamel apron and side panels provide real sticker surfaces;
	# the frame remains visibly supported on four broad footings.
	for z in [-size.y*.5+.035,size.y*.5-.035]:
		box_mesh(Vector3(size.x-.14,height-.24,.07),Vector3(0.,(height-.24)*.5+.12,z),enamel)
	for x in [-size.x*.5+.035,size.x*.5-.035]:
		box_mesh(Vector3(.07,height-.24,size.y-.14),Vector3(x,(height-.24)*.5+.12,0.),enamel)
	# Front polished trim on the raised work surface.
	box_mesh(Vector3(size.x,.075,.045),Vector3(0.,height-.072,size.y*.5+.01),steel)
func upper_y()->float:return position.y+rise
func contains(center:Vector3,half:Vector2=Vector2.ZERO)->bool:
	return absf(center.x-position.x)+half.x<=footprint.x*.5+.0005 and absf(center.z-position.z)+half.y<=footprint.y*.5+.0005
func intersects(center:Vector3,half:Vector2)->bool:
	return absf(center.x-position.x)<footprint.x*.5+half.x-.005 and absf(center.z-position.z)<footprint.y*.5+half.y-.005
func parts()->Array:return get_children()
func side_hit(origin:Vector3,ray:Vector3)->Dictionary:
	var best=INF;var result={}
	for face in 4:
		var normal=[Vector3.BACK,Vector3.RIGHT,Vector3.FORWARD,Vector3.LEFT][face]
		var half=footprint.y*.5 if face in [0,2] else footprint.x*.5
		var plane=position+normal*half
		var den=normal.dot(ray)
		if den>=-.001:continue
		var dist=normal.dot(plane-origin)/den
		if dist<=0. or dist>=best:continue
		var hit=origin+ray*dist;var rel=hit-position
		var u=rel.x if face in [0,2] else rel.z
		var width=footprint.x if face in [0,2] else footprint.y
		if absf(u)>width*.5 or rel.y<.09 or rel.y>rise-.09:continue
		result={"platform":platform_id,"face":face,"u":u,"v":rel.y,"distance":dist};best=dist
	return result
func note_pose(attachment:Dictionary,half_size:Vector2)->Dictionary:
	var face=clampi(int(attachment.get("face",0)),0,3)
	var width=footprint.x if face in [0,2] else footprint.y
	var note_scale=minf(.70,minf((rise-.16)/maxf(.01,half_size.y*2.),(width-.12)/maxf(.01,half_size.x*2.)))
	var u=clampf(float(attachment.get("u",0.)),-maxf(0.,width*.5-half_size.x*note_scale-.04),maxf(0.,width*.5-half_size.x*note_scale-.04))
	var v=clampf(float(attachment.get("v",rise*.5)),half_size.y*note_scale+.08,rise-half_size.y*note_scale-.08)
	var local=Vector3(u,v,footprint.y*.5+.014) if face==0 else Vector3(footprint.x*.5+.014,v,u) if face==1 else Vector3(u,v,-footprint.y*.5-.014) if face==2 else Vector3(-footprint.x*.5-.014,v,u)
	return {"position":position+local,"rotation":Vector3(0.,float(face)*PI*.5,0.),"scale":note_scale}
