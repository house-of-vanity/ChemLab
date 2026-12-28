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
	sides=clampi(sides,6,40)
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
# Two smooth refractive interfaces, with an open bore and closed glass rim.
# Gravity-aligned circular segment for the visual liquid hold-up. The flat
# upper chord closes the stream, and the bore constrains every vertex.
static func stream(points:PackedVector3Array,radius:float,fill:float)->ArrayMesh:
	if fill>=.98:return tube(points,radius,12)
	var result=ArrayMesh.new();if points.size()<2:return result
	const sides=12
	var vertices=PackedVector3Array();var normals=PackedVector3Array();var uvs=PackedVector2Array();var indices=PackedInt32Array()
	var half=acos(clampf(1.-2.*fill,-1.,1.));var distance=0.;var last_down=Vector3.RIGHT
	for i in points.size():
		var tangent=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		if tangent.length_squared()<.001:tangent=Vector3.UP
		var down=Vector3.DOWN-tangent*tangent.dot(Vector3.DOWN)
		if down.length_squared()<.001:down=last_down-tangent*tangent.dot(last_down)
		if down.length_squared()<.001:down=Vector3.RIGHT-tangent*tangent.dot(Vector3.RIGHT)
		down=down.normalized();last_down=down;var side=tangent.cross(down).normalized()
		if i>0:distance+=points[i].distance_to(points[i-1])
		for j in sides+1:
			var angle=lerpf(-half,half,float(j)/sides);var normal=down*cos(angle)+side*sin(angle)
			vertices.append(points[i]+normal*radius);normals.append(normal);uvs.append(Vector2(float(j)/sides,distance/(TAU*radius)))
		# Separate top-chord vertices for a smooth free-surface normal.
		for sign in [1.,-1.]:
			vertices.append(points[i]+(down*cos(half)+side*sin(half)*sign)*radius);normals.append(-down);uvs.append(Vector2(1. if sign>0. else 0.,distance/(TAU*radius)))
		if i>0:
			var stride=sides+3;var base=(i-1)*stride;var next=i*stride
			for j in sides:indices.append_array(PackedInt32Array([base+j,base+j+1,next+j,next+j,base+j+1,next+j+1]))
			var j=sides+1;indices.append_array(PackedInt32Array([base+j,base+j+1,next+j,next+j,base+j+1,next+j+1]))
	var arrays=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_TEX_UV]=uvs;arrays[Mesh.ARRAY_INDEX]=indices;result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);return result

# Flattened water film hugging the inner glass: large changes in width,
# modest changes in thickness. Geometry is refreshed only at flow buckets.
static func wall_rivulet(points:PackedVector3Array,outward:PackedVector3Array,width:float,thickness:float)->ArrayMesh:
	var result=ArrayMesh.new()
	if points.size()<2:return result
	const sides=10
	var vertices=PackedVector3Array();var normals=PackedVector3Array();var uvs=PackedVector2Array();var indices=PackedInt32Array()
	var distance=0.
	for i in points.size():
		var tangent=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var radial=(outward[i]-tangent*outward[i].dot(tangent)).normalized()
		var side=tangent.cross(radial).normalized()
		if i>0:distance+=points[i].distance_to(points[i-1])
		var w=width*(.82+.13*sin(distance*17.)+.05*sin(distance*37.+1.2))
		for j in sides+1:
			var angle=TAU*float(j)/sides
			var normal=(radial*cos(angle)/thickness+side*sin(angle)/w).normalized()
			vertices.append(points[i]+radial*cos(angle)*thickness+side*sin(angle)*w)
			normals.append(normal);uvs.append(Vector2(float(j)/sides,distance/(TAU*width)))
		if i>0:
			for j in sides:
				var a=(i-1)*(sides+1)+j;var b=i*(sides+1)+j
				indices.append_array(PackedInt32Array([a,a+1,b,b,a+1,b+1]))
	var arrays=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_TEX_UV]=uvs;arrays[Mesh.ARRAY_INDEX]=indices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);return result

static func glass_tube(points:PackedVector3Array,radius:float,sides:int)->ArrayMesh:
	var outer=tube(points,radius,sides)
	if outer.get_surface_count()==0:return outer
	var inner=tube(points,radius*.79,sides)
	var out=outer.surface_get_arrays(0);var inn=inner.surface_get_arrays(0)
	var v:PackedVector3Array=out[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=out[Mesh.ARRAY_NORMAL];var uv:PackedVector2Array=out[Mesh.ARRAY_TEX_UV];var idx:PackedInt32Array=out[Mesh.ARRAY_INDEX]
	var first=v.size();v.append_array(inn[Mesh.ARRAY_VERTEX]);uv.append_array(inn[Mesh.ARRAY_TEX_UV])
	for normal in inn[Mesh.ARRAY_NORMAL]:n.append(-normal)
	var ii:PackedInt32Array=inn[Mesh.ARRAY_INDEX]
	for j in range(0,ii.size(),3):idx.append_array(PackedInt32Array([first+ii[j],first+ii[j+2],first+ii[j+1]]))
	var stride=first/points.size()
	for edge in [0,points.size()-1]:
		var base=int(edge*stride)
		for j in int(stride)-1:
			var a=base+j;var b=a+1;var c=first+a;var d=first+b
			idx.append_array(PackedInt32Array([a,c,b,b,c,d] if edge==0 else [a,b,c,b,d,c]))
	out=[];out.resize(Mesh.ARRAY_MAX);out[Mesh.ARRAY_VERTEX]=v;out[Mesh.ARRAY_NORMAL]=n;out[Mesh.ARRAY_TEX_UV]=uv;out[Mesh.ARRAY_INDEX]=idx
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out);return mesh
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
	instance.mesh=glass_tube(pts,radius,sides)
	instance.set_meta("hose_spine",pts)
	return true
static func collar(parent:Node3D,at:Vector3,axis:Vector3,mat:Material,radius:float=.045,socket_radius:float=0.)->MeshInstance3D:
	var mesh=CylinderMesh.new()
	# Taper from the outer nozzle diameter to the tube diameter, rather than
	# assigning one universal ring which may fail to cover a larger nozzle.
	var socket=socket_radius if socket_radius>0. else radius
	mesh.top_radius=radius*1.22;mesh.bottom_radius=socket*1.14
	mesh.height=maxf(radius,socket)*1.55;mesh.radial_segments=32;mesh.rings=3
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