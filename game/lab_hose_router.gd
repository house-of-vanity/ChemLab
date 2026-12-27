extends RefCounted
## Conservative, deterministic geometry-only hose routing. Obstacle AABBs
## belong to physical model meshes; all are inflated by hose radius plus a
## small clearance. Only the exact outward neck corridor of a connected port
## can overlap that port's own equipment volume. No scene physics or rope sim.
static func expanded(obstacles:Array,radius:float)->Array:
	var result=[]
	for obstacle in obstacles:
		result.append({"owner":obstacle["owner"],"box":obstacle["box"].grow(radius+.015)})
	return result
static func interval(a:Vector3,b:Vector3,box:AABB)->Vector2:
	var lo=0.;var hi=1.;var d=b-a
	for k in range(3):
		if absf(d[k])<.000001:
			if a[k]<box.position[k] or a[k]>box.end[k]:return Vector2(-1.,-1.)
		else:
			var p=(box.position[k]-a[k])/d[k];var q=(box.end[k]-a[k])/d[k]
			lo=maxf(lo,minf(p,q));hi=minf(hi,maxf(p,q))
			if lo>hi:return Vector2(-1.,-1.)
	return Vector2(lo,hi)
static func in_corridor(p:Vector3,c:Dictionary,owner:int)->bool:
	if c["owner"]!=owner:return false
	var delta:Vector3=p-c["origin"];var axis:Vector3=c["axis"];var along=delta.dot(axis)
	return along>=-.0001 and along<=float(c["length"])+.0001 and (delta-axis*along).length()<.002
static func segment_clear(a:Vector3,b:Vector3,obstacles:Array,corridors:Array,floor:float)->bool:
	if minf(a.y,b.y)<floor-.0001:return false
	for obstacle in obstacles:
		var hit=interval(a,b,obstacle["box"])
		if hit.x<0.:continue
		var permitted=false
		for c in corridors:
			if in_corridor(a.lerp(b,hit.x),c,int(obstacle["owner"])) and in_corridor(a.lerp(b,hit.y),c,int(obstacle["owner"])):permitted=true;break
		if not permitted:return false
	return true
static func clear_path(points:PackedVector3Array,obstacles:Array,corridors:Array,floor:float)->bool:
	if points.size()<2:return false
	for i in range(1,points.size()):
		if not segment_clear(points[i-1],points[i],obstacles,corridors,floor):return false
	return true
static func escape(origin:Vector3,axis:Vector3,owner:int,obstacles:Array,radius:float)->Dictionary:
	# Determine how much straight fitting neck is inside its own conservative
	# box, then continue a little more to give rounded bends room to start.
	var reach=radius*1.6
	var max_reach=maxf(.85,radius*6.)
	for obstacle in obstacles:
		if int(obstacle["owner"])!=owner:continue
		var hit=interval(origin,origin+axis*max_reach,obstacle["box"])
		if hit.x<0.:continue
		# Only permit contiguous local fitting overlap, not a second obstacle
		# on the same vessel farther down the intended route.
		if hit.x<.0001:reach=maxf(reach,hit.y*max_reach+radius*.7)
	return {"owner":owner,"origin":origin,"axis":axis,"length":reach,"point":origin+axis*reach}
static func length(points:PackedVector3Array)->float:
	var total=0.
	for i in range(1,points.size()):total+=points[i-1].distance_to(points[i])
	return total
static func bend(points:PackedVector3Array,radius:float,factor:float)->PackedVector3Array:
	if points.size()<3:return points
	var out=PackedVector3Array([points[0]])
	for i in range(1,points.size()-1):
		var a=points[i-1];var p=points[i];var b=points[i+1]
		var trim=minf(radius*2.7,minf(a.distance_to(p),b.distance_to(p))*.32)*factor
		if trim<.001:out.append(p);continue
		var u=p+(a-p).normalized()*trim;var v=p+(b-p).normalized()*trim
		out.append(u)
		for k in range(1,5):
			var t=float(k)/4.;out.append(u.lerp(p,t).lerp(p.lerp(v,t),t))
	out.append(points[-1]);return out
static func safe_bend(points:PackedVector3Array,obs:Array,corridors:Array,floor:float,radius:float)->PackedVector3Array:
	var clean=PackedVector3Array()
	for p in points:
		if clean.is_empty() or clean[-1].distance_to(p)>.0001:clean.append(p)
	for f in [1.,.55,.25]:
		var rounded=bend(clean,radius,f)
		if rounded.size()<=49 and clear_path(rounded,obs,corridors,floor):return rounded
	# A hard angular join is not presented as a rubber hose.
	return PackedVector3Array()
static func route(preferred:PackedVector3Array,a:Vector3,b:Vector3,da:Vector3,db:Vector3,radius:float,floor:float,source:Array,owner_a:int,owner_b:int)->PackedVector3Array:
	if source.is_empty():return preferred
	var obs=expanded(source,radius)
	var ca=escape(a,da,owner_a,obs,radius);var cb=escape(b,db,owner_b,obs,radius)
	var corridors=[ca,cb]
	if clear_path(preferred,obs,corridors,floor):return preferred
	var pa:Vector3=ca["point"];var pb:Vector3=cb["point"]
	if not segment_clear(a,pa,obs,corridors,floor) or not segment_clear(b,pb,obs,corridors,floor):return PackedVector3Array()
	# Escape points that start too close to the obstacle for rounding have a
	# second tangent point beyond the legal overlap. The original socket ring
	# and first segment remain exactly aligned.
	var aa=pa+da*radius*1.5;var bb=pb+db*radius*1.5
	if not segment_clear(pa,aa,obs,corridors,floor):aa=pa
	if not segment_clear(pb,bb,obs,corridors,floor):bb=pb
	var best=PackedVector3Array()
	var groups={}
	# AABB of each piece of equipment, solely to generate compact detour
	# candidates; collision checking still uses separate measured meshes.
	for obstacle in obs:
		var owner=int(obstacle["owner"]);var box:AABB=obstacle["box"]
		groups[owner]=groups[owner].merge(box) if groups.has(owner) else box
	var pad=radius*2.5+.035
	var candidates:Array[Vector3]=[]
	for owner in groups:
		var box:AABB=groups[owner]
		# Restrict candidates to a local corridor around the two endpoints.
		var mid=(aa+bb)*.5
		if box.get_center().distance_to(mid)>aa.distance_to(bb)*.5+3.:continue
		var outer=box.grow(pad)
		var y=maxf(floor+.02,clampf(mid.y,outer.position.y,outer.end.y))
		# Side corner waypoints and four top corners; short routes can go
		# around or just above a fixture instead of making a far-away loop.
		for x in [outer.position.x,outer.end.x]:
			for z in [outer.position.z,outer.end.z]:
				candidates.append(Vector3(x,y,z));candidates.append(Vector3(x,outer.end.y,z))
		candidates.append(Vector3(outer.get_center().x,outer.end.y,outer.get_center().z))
	# Test shortest visible route using only the two escape points first.
	var base=PackedVector3Array([a,pa,aa,bb,pb,b]);best=safe_bend(base,obs,corridors,floor,radius)
	if not best.is_empty():return best
	# Deterministic visibility graph: Dijkstra minimizes length, small bend
	# penalty prefers fewer joints; only the final rounded curve is accepted.
	var vertices:Array[Vector3]=[aa,bb]
	for p in candidates:vertices.append(p)
	var count=vertices.size();var distances:Array[float]=[];var prev:Array[int]=[];var seen:Array[bool]=[]
	for i in count:distances.append(INF);prev.append(-1);seen.append(false)
	distances[0]=0.
	for iteration in count:
		var u=-1
		for i in count:
			if not seen[i] and (u<0 or distances[i]<distances[u]):u=i
		if u<0 or not is_finite(distances[u]):break
		if u==1:break
		seen[u]=true
		for v in count:
			if v==u or seen[v]:continue
			var alt=distances[u]+vertices[u].distance_to(vertices[v])+.08
			if alt>=distances[v]:continue
			if segment_clear(vertices[u],vertices[v],obs,corridors,floor):distances[v]=alt;prev[v]=u
	if not is_finite(distances[1]):return best
	var reverse:Array[Vector3]=[];var v=1
	while v>0:reverse.append(vertices[v]);v=prev[v]
	if v!=0:return best
	var path=PackedVector3Array([a,pa,aa]);reverse.reverse()
	for point in reverse:path.append(point)
	path.append(pb);path.append(b)
	var curved=safe_bend(path,obs,corridors,floor,radius)
	if not curved.is_empty() and length(curved)<=a.distance_to(b)*2.5+1.6:best=curved
	return best
