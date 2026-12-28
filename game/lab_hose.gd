extends RefCounted
const ROUTER=preload("res://lab_hose_router.gd")
## Pure geometry for flexible lab hoses. No rope-body physics, no per-frame
## solver, no chemistry-side effects. An indexed tube follows a smooth cubic
## spine with explicit outward connector axes and a bounded sag.
static func spine(a:Vector3,b:Vector3,axis_a:Vector3=Vector3.UP,axis_b:Vector3=Vector3.UP,radius:float=.045,floor_y:float=.08,gravity:bool=false)->PackedVector3Array:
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
	# First/last hose rings exactly match the mounting axis. A short straight
	# neck lets the collar overlap without a visible bend inside the joint.
	var stub=minf(radius*1.6,dist*.15)
	var vertical=absf(b.y-a.y);var sign_y=signf(b.y-a.y)
	var slope_fit=gravity and vertical>1.e-4 and da.y*sign_y>=-.00001 and db.y*sign_y<=.00001
	if slope_fit:stub=minf(stub,vertical*.65/maxf(.0001,absf(da.y)+absf(db.y)))
	var aa=a+da*stub;var bb=b+db*stub
	var c=Curve3D.new()
	if slope_fit:
		# One monotonic cubic for an unobstructed gravity drain. Keep both
		# control heights inside its endpoint range; exact fitting tangents.
		var drop=absf(bb.y-aa.y)
		var la=minf(lead,drop*.45/maxf(absf(da.y),.00001))
		var lb=minf(lead,drop*.45/maxf(absf(db.y),.00001))
		c.add_point(aa,Vector3.ZERO,da*la)
		c.add_point(bb,db*lb,Vector3.ZERO)
	else:
		c.add_point(aa,Vector3.ZERO,da*lead)
		c.add_point(mid,-tangent,tangent)
		c.add_point(bb,db*lead,Vector3.ZERO)
	c.bake_interval=clampf(dist/30.,.04,.23)
	var count=clampi(ceili(c.get_baked_length()/.16),12,46)
	var length=c.get_baked_length()
	out.append(a)
	for i in range(count+1):
		var p=aa if i==0 else (bb if i==count else c.sample_baked(length*float(i)/count,true))
		p.y=maxf(floor_y+radius,p.y) if i!=0 and i!=count else p.y
		out.append(p)
	out.append(b)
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
static func update_hose(instance:MeshInstance3D,a:Vector3,b:Vector3,axis_a:Vector3=Vector3.UP,axis_b:Vector3=Vector3.UP,radius:float=.045,floor_y:float=.08,sides:int=10,obstacles:Array=[],owner_a:int=-1,owner_b:int=-1,gravity:bool=false)->bool:
	# Only nearby obstacles can affect a compact hose. Include its last
	# geometry envelope too, so any obstacle entering an existing detour
	# invalidates the cache even when it did not move either endpoint.
	var area=AABB(a.min(b),(a-b).abs()).grow(2.5)
	var old:PackedVector3Array=instance.get_meta("hose_spine",PackedVector3Array())
	for pt in old:area=area.expand(pt+Vector3.ONE*(radius+.015)).expand(pt-Vector3.ONE*(radius+.015))
	var nearby=[]
	for obstacle in obstacles:
		if int(obstacle["owner"]) in [owner_a,owner_b] or area.intersects(obstacle["box"]):nearby.append(obstacle)
	var signature=[a,b,axis_a,axis_b,radius,floor_y,sides,nearby,owner_a,owner_b,gravity]
	if instance.get_meta("hose_signature",[])==signature:return false
	instance.set_meta("hose_signature",signature)
	var pts=spine(a,b,axis_a,axis_b,radius,floor_y,gravity)
	pts=ROUTER.route(pts,a,b,axis_a.normalized(),axis_b.normalized(),radius,floor_y+radius,obstacles,owner_a,owner_b)
	instance.set_meta("hose_blocked",pts.size()<2)
	instance.mesh=tube(pts,radius,sides)
	instance.set_meta("hose_spine",pts)
	return true
static func collar(parent:Node3D,at:Vector3,axis:Vector3,mat:Material,radius:float=.045,socket_radius:float=0.)->MeshInstance3D:
	var mesh=CylinderMesh.new()
	# Taper from the outer nozzle diameter to the tube diameter, rather than
	# assigning one universal ring which may fail to cover a larger nozzle.
	var socket=socket_radius if socket_radius>0. else radius
	mesh.top_radius=radius*1.22;mesh.bottom_radius=socket*1.14
	mesh.height=maxf(radius,socket)*1.55;mesh.radial_segments=12;mesh.rings=1
	var instance=MeshInstance3D.new()
	instance.mesh=mesh
	instance.material_override=mat
	parent.add_child(instance)
	place_collar(instance,at,axis)
	return instance
static func place_collar(instance:MeshInstance3D,at:Vector3,axis:Vector3)->void:
	var direction=axis.normalized() if axis.length_squared()>.001 else Vector3.UP
	var mesh=instance.mesh as CylinderMesh
	instance.position=at+direction*(mesh.height*.5-minf(.012,mesh.height*.12))
	instance.basis=Basis(Quaternion(Vector3.UP,direction))

## Arc-length interpolation on the *actual routed* spine, shared by the two
## stopcock spigots. Tangents use a small centered neighborhood, not an
## unrelated straight line from one vessel to the other.
static func point_at(points:PackedVector3Array,distance:float)->Vector3:
	if points.is_empty():return Vector3.ZERO
	var remaining=maxf(0.,distance)
	for i in range(1,points.size()):
		var length=points[i].distance_to(points[i-1])
		if remaining<=length and length>1e-7:return points[i-1].lerp(points[i],remaining/length)
		remaining-=length
	return points[-1]

static func valve_seat(points:PackedVector3Array)->Dictionary:
	if points.size()<2:return {}
	var length=ROUTER.length(points)
	if length<.0001:return {}
	var middle=length*.5;var half=minf(.19,length*.28);var step=minf(.035,half*.4)
	var first=point_at(points,middle-half);var last=point_at(points,middle+half)
	var axis=(last-first).normalized()
	if axis.length_squared()<.001:axis=(point_at(points,middle+step)-point_at(points,middle-step)).normalized()
	if axis.length_squared()<.001:return {}
	var first_tangent=(point_at(points,middle-half+step)-point_at(points,middle-half-step)).normalized()
	var last_tangent=(point_at(points,middle+half+step)-point_at(points,middle+half-step)).normalized()
	return {"center":point_at(points,middle),"axis":axis,"first":first,"last":last,"first_tangent":first_tangent,"last_tangent":last_tangent,"scale":half/.19}