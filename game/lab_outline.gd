extends MeshInstance3D
## One native one-pixel silhouette pass per active object, not a framebuffer
## postprocess or an inflated hull (which would fill transparent glass).
## The edge topology is welded/cached from the very same visible triangles
## used for picking. Only the view-dependent front/back edge set changes.
const PICKING=preload("res://lab_picking.gd")
const HOVER=Color(.73,.88,1.,.94)
const SELECTED=Color(.40,.97,.72,.98)
var source:MeshInstance3D
var geometry_signature=[]
var eye_last=Vector3(INF,INF,INF)
var topology:Dictionary={}
var line_material:StandardMaterial3D
var edge_count=0
var last_update_msec=0

func _ready():
	name="Object silhouette"
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line_material=StandardMaterial3D.new()
	line_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	line_material.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	line_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	line_material.render_priority=5
	line_material.albedo_color=HOVER
	material_override=line_material
	hide()

static func edge_topology(instance:MeshInstance3D)->Dictionary:
	var faces=PICKING.triangles(instance)
	var signature:Variant=instance.get_meta("pick_signature",[])
	if instance.get_meta("outline_signature",[])==signature and instance.has_meta("outline_topology"):
		return instance.get_meta("outline_topology")
	var ids:Dictionary={};var verts=PackedVector3Array();var normals=PackedVector3Array();var centers=PackedVector3Array();var edges:Dictionary={}
	for i in range(0,faces.size()-2,3):
		var a=faces[i];var b=faces[i+1];var c=faces[i+2]
		# Godot uses clockwise front faces. The sign matters for open rims.
		var normal=(c-a).cross(b-a)
		if normal.length_squared()<1e-14:continue
		var face=normals.size();normals.append(normal.normalized());centers.append((a+b+c)/3.)
		var corners=PackedInt32Array()
		for p in [a,b,c]:
			# Imported meshes duplicate UV seams and normal splits. Weld just
			# those coordinates, not nearby inner/outer glass surfaces.
			var key=Vector3i(roundi(p.x*100000.),roundi(p.y*100000.),roundi(p.z*100000.))
			if not ids.has(key):ids[key]=verts.size();verts.append(p)
			corners.append(ids[key])
		for j in 3:
			var v=corners[j];var w=corners[(j+1)%3]
			if v==w:continue
			var key=Vector2i(mini(v,w),maxi(v,w))
			if not edges.has(key):edges[key]=[]
			edges[key].append(face)
	var result={"verts":verts,"normals":normals,"centers":centers,"edges":edges}
	instance.set_meta("outline_signature",signature);instance.set_meta("outline_topology",result)
	return result

static func silhouette_lines(data:Dictionary,eye:Vector3)->PackedVector3Array:
	var verts:PackedVector3Array=data["verts"];var normals:PackedVector3Array=data["normals"];var centers:PackedVector3Array=data["centers"]
	var edges:Dictionary=data["edges"]
	var front=PackedByteArray();front.resize(normals.size())
	for i in normals.size():front[i]=1 if normals[i].dot(eye-centers[i])>=0. else 0
	var lines=PackedVector3Array()
	for e in edges:
		var faces:Array=edges[e];var has_front=false;var has_back=false
		for f in faces:
			if front[f]!=0:has_front=true
			else:has_back=true
		# Open glass has legitimate rim boundaries. Welded shared coplanar
		# triangles are not drawn, so there is no wireframe or internal grid.
		if not (has_front and (has_back or faces.size()==1)):continue
		for index in [e.x,e.y]:
			var v=verts[index]
			# Tiny shift toward camera avoids depth fighting with the surface
			# itself, whilst preserving occlusion by nearer real geometry.
			lines.append(v+(eye-v)*.00008)
	return lines

func show_target(target:MeshInstance3D,camera:Camera3D,selected:bool=false):
	if not is_instance_valid(target) or not target.is_visible_in_tree() or target.mesh==null or not is_instance_valid(camera):
		hide();source=null;geometry_signature=[];return
	if source!=target or geometry_signature.is_empty() or geometry_signature[0]!=target.mesh.get_instance_id():
		source=target;topology=edge_topology(target);geometry_signature=target.get_meta("pick_signature",[]);eye_last=Vector3(INF,INF,INF)
		last_update_msec=0
	# Transform is kept live even for a moving vessel or hose. A fixed camera
	# and fixed object reuse the line mesh; no per-frame geometry rebuild.
	global_transform=target.global_transform
	var eye=target.to_local(camera.global_position)
	var now=Time.get_ticks_msec()
	if not eye_last.is_finite() or (now-last_update_msec>=33 and eye.distance_squared_to(eye_last)>maxf(.000004,eye.length_squared()*.000001)):
		last_update_msec=now
		var vertices=silhouette_lines(topology,eye);edge_count=int(vertices.size()/2);eye_last=eye
		var lines=ArrayMesh.new()
		if not vertices.is_empty():
			var arrays=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices
			lines.add_surface_from_arrays(Mesh.PRIMITIVE_LINES,arrays)
		mesh=lines
	var tint=SELECTED if selected else HOVER
	if line_material.albedo_color!=tint:line_material.albedo_color=tint
	visible=edge_count>0
