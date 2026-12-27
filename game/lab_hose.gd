extends RefCounted
## Pure geometry for flexible lab hoses. No rope-body physics, no per-frame
## solver, no chemistry-side effects. An indexed tube follows a smooth cubic
## spine with explicit outward connector axes and a bounded sag.
static func spine(a:Vector3,b:Vector3,axis_a:Vector3=Vector3.UP,axis_b:Vector3=Vector3.UP,radius:float=.045,floor_y:float=.08)->PackedVector3Array:
	var out=PackedVector3Array()
	var dist=a.distance_to(b)
	if dist<.0001:return out
	var chord=(b-a).normalized()
	var da=axis_a.normalized() if axis_a.length_squared()>.001 else chord
	var db=axis_b.normalized() if axis_b.length_squared()>.001 else -chord
	var lead=clampf(dist*.22,radius*3.,.65)
	var mid=(a+b)*.5
	var sag=minf(.75,dist*.14)
	mid.y=maxf(floor_y+radius*2.,mid.y-sag)
	# Tangents leave each fitting in its axis, then blend into a common
	# midpoint direction. The curve has C1 continuity at its join.
	var tangent=(b-a)
	tangent.y*=.4
	if tangent.length_squared()<.000001:tangent=chord
	tangent=tangent.normalized()*lead
	var c=Curve3D.new()
	c.add_point(a,Vector3.ZERO,da*lead)
	c.add_point(mid,-tangent,tangent)
	c.add_point(b,db*lead,Vector3.ZERO)
	c.bake_interval=clampf(dist/30.,.04,.23)
	var count=clampi(ceili(c.get_baked_length()/.16),12,48)
	var length=c.get_baked_length()
	for i in range(count+1):
		# Use the actual baked curve, with the exact end coordinates.
		var p=a if i==0 else (b if i==count else c.sample_baked(length*float(i)/count,true))
		p.y=maxf(floor_y+radius,p.y) if i!=0 and i!=count else p.y
		out.append(p)
	return out
static func tube(points:PackedVector3Array,radius:float=.045,sides:int=10)->ArrayMesh:
	var result=ArrayMesh.new()
	if points.size()<2 or radius<=0.:return result
	sides=clampi(sides,6,16)
	var vertices=PackedVector3Array()
	var normals=PackedVector3Array()
	var uv=PackedVector2Array()
	var indices=PackedInt32Array()
	var last_normal=Vector3.ZERO
	var distance=0.
	for i in points.size():
		var tangent:Vector3
		if i==0:tangent=points[1]-points[0]
		elif i==points.size()-1:tangent=points[i]-points[i-1]
		else:tangent=points[i+1]-points[i-1]
		if tangent.length_squared()<.0000001:tangent=Vector3.UP
		tangent=tangent.normalized()
		if i>0:distance+=points[i].distance_to(points[i-1])
		# Parallel transport: project the previous ring normal into the
		# next tangent plane, preventing abrupt twisting at vertical bends.
		var n=last_normal-tangent*last_normal.dot(tangent)
		if n.length_squared()<.00001:
			var ref=Vector3.UP if absf(tangent.dot(Vector3.UP))<.9 else Vector3.RIGHT
			n=ref-tangent*ref.dot(tangent)
		n=n.normalized()
		last_normal=n
		var bn=tangent.cross(n).normalized()
		for j in range(sides+1):
			var angle=TAU*float(j)/sides
			var normal=(n*cos(angle)+bn*sin(angle)).normalized()
			vertices.append(points[i]+normal*radius)
			normals.append(normal)
			uv.append(Vector2(float(j)/sides,distance/(radius*TAU)))
		if i>0:
			for j in sides:
				var p=(i-1)*(sides+1)+j
				var q=i*(sides+1)+j
				# Godot clockwise front-face convention.
				indices.append_array(PackedInt32Array([p,p+1,q,q,p+1,q+1]))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result
static func update_hose(instance:MeshInstance3D,a:Vector3,b:Vector3,axis_a:Vector3=Vector3.UP,axis_b:Vector3=Vector3.UP,radius:float=.045,floor_y:float=.08,sides:int=10)->bool:
	var signature=[a,b,axis_a,axis_b,radius,floor_y,sides]
	if instance.get_meta("hose_signature",[])==signature:return false
	instance.set_meta("hose_signature",signature)
	var pts=spine(a,b,axis_a,axis_b,radius,floor_y)
	instance.mesh=tube(pts,radius,sides)
	instance.set_meta("hose_spine",pts)
	return true
static func collar(parent:Node3D,at:Vector3,axis:Vector3,mat:Material,radius:float=.045)->MeshInstance3D:
	var mesh=CylinderMesh.new()
	mesh.top_radius=radius*1.35;mesh.bottom_radius=radius*1.4
	mesh.height=radius*2.7;mesh.radial_segments=12;mesh.rings=1
	var instance=MeshInstance3D.new()
	instance.mesh=mesh
	instance.material_override=mat
	parent.add_child(instance)
	var direction=axis.normalized() if axis.length_squared()>.001 else Vector3.UP
	instance.position=at+direction*mesh.height*.25
	instance.basis=Basis(Quaternion(Vector3.UP,direction))
	return instance
