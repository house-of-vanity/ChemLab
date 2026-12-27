extends RefCounted
## Exact, two-sided ray picking of the rendered solid/glass surfaces. The
## local AABB is only a rejection test, never a successful hit. Transforms
## are evaluated each query; triangles are cached per mesh instance and
## invalidated when its mesh/material mask changes (e.g. rerouted hoses).
static func visible_surface(instance:MeshInstance3D,index:int)->bool:
	var m=instance.get_active_material(index)
	return not (m is BaseMaterial3D and m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED and m.albedo_color.a<=.001)

static func triangles(instance:MeshInstance3D)->PackedVector3Array:
	var mesh=instance.mesh
	if mesh==null:return PackedVector3Array()
	var surfaces=PackedInt32Array()
	for s in mesh.get_surface_count():
		if (not mesh is ArrayMesh or mesh.surface_get_primitive_type(s)==Mesh.PRIMITIVE_TRIANGLES) and visible_surface(instance,s):surfaces.append(s)
	var signature=[mesh.get_instance_id(),surfaces]
	if instance.get_meta("pick_signature",[])==signature:return instance.get_meta("pick_faces",PackedVector3Array())
	var result=PackedVector3Array()
	for s in surfaces:
		var arrays=mesh.surface_get_arrays(s)
		if arrays.is_empty():continue
		var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:Variant=arrays[Mesh.ARRAY_INDEX]
		if indices==null or indices.is_empty():result.append_array(verts)
		else:
			for i in indices:result.append(verts[i])
	instance.set_meta("pick_signature",signature);instance.set_meta("pick_faces",result)
	return result

static func distance(instance:MeshInstance3D,origin:Vector3,direction:Vector3,limit:float=INF)->float:
	if not is_instance_valid(instance) or not instance.is_visible_in_tree() or instance.mesh==null:return INF
	var inverse=instance.global_transform.affine_inverse()
	var o=inverse*origin;var ray=inverse.basis*direction
	var squared=ray.length_squared()
	if squared<1e-12:return INF
	var bounds=instance.mesh.get_aabb().grow(.0001)
	if not bounds.has_point(o):
		var coarse:Variant=bounds.intersects_ray(o,ray)
		if coarse==null or (coarse-o).dot(ray)/squared>limit:return INF
	var faces=triangles(instance)
	var best=limit
	for i in range(0,faces.size()-2,3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(o,ray,faces[i],faces[i+1],faces[i+2])
		if hit==null:continue
		var t=(hit-o).dot(ray)/squared
		if t>=0. and t<best:best=t
	return best if best<limit else INF
