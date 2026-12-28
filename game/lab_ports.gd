extends RefCounted
## Single source of truth for both authored glass mounting surfaces and visible
## connectors. A port's origin is the external mating plane, not its body
## center or editor marker. +Y of its attachment transform points outward.
class Mount:
	var seat:Vector3
	var origin:Vector3
	var axis:Vector3
	var radius:float
	var path:PackedVector3Array
	func _init(base:Vector3,tip:Vector3,outward:Vector3,outer_radius:float,curve:PackedVector3Array=PackedVector3Array()):
		seat=base;origin=tip;axis=outward.normalized();radius=outer_radius;path=curve
	func local_transform()->Transform3D:
		return Transform3D(Basis(Quaternion(Vector3.UP,axis)),origin)
	func world_transform(root:Node3D)->Transform3D:
		return root.global_transform*local_transform()
	func is_valid()->bool:
		var valid=seat.is_finite() and origin.is_finite() and axis.is_finite() and absf(axis.length()-1.)<.0001 and radius>0.
		if not valid:return false
		if not path.is_empty():return path.size()>=2 and path[0].is_equal_approx(seat) and path[-1].is_equal_approx(origin) and (path[-1]-path[-2]).normalized().dot(axis)>.9999
		return (origin-seat).cross(axis).length()<.0001 and (origin-seat).dot(axis)>=0.

const CONDENSER_CENTER=Vector3(0.,2.05,0.)
const CONDENSER_CORE_LENGTH=2.75
const CONDENSER_CORE_RADIUS=.115
const HOSE_RADIUS=.065
static func condenser_axis()->Vector3:return Vector3(1.,-.13,0.).normalized()
static func condenser_point(distance:float)->Vector3:return CONDENSER_CENTER+condenser_axis()*distance
static func condenser_mounts()->Array[Mount]:
	var axis=condenser_axis();var out:Array[Mount]=[]
	# Gas openings are the actual two exposed ends of the process core.
	# Their mating planes are not the ends of the shorter cooling jacket.
	for sign in [-1.,1.]:
		var outer=axis*sign;var tip=condenser_point(sign*CONDENSER_CORE_LENGTH*.5)
		out.append(Mount.new(tip-outer*.12,tip,outer,CONDENSER_CORE_RADIUS))
	# Two separate condensate takeoffs branch DOWN from the process core,
	# outside the jacket. They are NOT the coolant nozzles at its top.
	for sign in [-1.,1.]:
		var base=condenser_point(sign*1.275);var drain=Vector3(sign*.80,-.60,0.).normalized()
		# Begin at the outer process-core wall, not inside its chamber.
		var radial=(drain-axis*drain.dot(axis)).length()
		var side_exit=(CONDENSER_CORE_RADIUS-.006)/maxf(.01,radial)
		var end_exit=(CONDENSER_CORE_LENGTH*.5-1.275-.004)/maxf(.01,absf(drain.dot(axis)))
		var wall=base+drain*minf(side_exit,end_exit)
		out.append(Mount.new(wall,base+drain*.34,drain,HOSE_RADIUS))
	return out
static func vessel_mounts(rim:float,h:float,outer_radius_at_side:float,_inner_radius_at_side:float,side_y:float=.70)->Array[Mount]:
	var out:Array[Mount]=[]
	# Cap is 0.09 high. Two gas nozzles flank the central independent vent.
	# A smaller neck requires smaller nozzle radii, but still fits our hose
	# through a tapered coupling. The visible liquid socket starts at the exterior wall.
	var gas_r=minf(HOSE_RADIUS,rim*.19)
	for sign in [-1.,1.]:
		var p=Vector3(sign*rim*.65,h+.084,0.)
		# Glass rising from the lid first turns gradually outward. Exact
		# final tangent is shared with the hose-routing attachment.
		var path=PackedVector3Array()
		for k in 13:
			var t=float(k)/12.;path.append(p+Vector3(sign*.085*t*t,.18*t,0.))
		out.append(Mount.new(p,path[-1],(path[-1]-path[-2]).normalized(),gas_r,path))
	for sign in [-1.,1.]:
		var axis=Vector3(sign,0.,0.);var p=Vector3(sign*maxf(0.,outer_radius_at_side-.006),side_y,0.)
		var tip=Vector3(sign*(outer_radius_at_side+.19),side_y,0.)
		out.append(Mount.new(p,tip,axis,HOSE_RADIUS))
	return out
static func validate(mounts:Array[Mount])->bool:
	if mounts.size()!=4:return false
	for m in mounts:
		if not m.is_valid():return false
	for i in mounts.size():
		for j in range(i+1,mounts.size()):
			if mounts[i].origin.distance_to(mounts[j].origin)<=mounts[i].radius+mounts[j].radius:return false
	return true

# Column gas ports open into the bottom and top stages. Both liquid nozzles
# attach to the elevated bottom receiver; port 3 is the gravity/reflux drain.
static func column_mounts()->Array[Mount]:
	var out:Array[Mount]=[]
	out.append(Mount.new(Vector3(-.42,1.30,0),Vector3(-.66,1.30,0),Vector3.LEFT,.085))
	out.append(Mount.new(Vector3(.42,3.8,0),Vector3(.66,3.8,0),Vector3.RIGHT,.085))
	out.append(Mount.new(Vector3(.3515,1.05,0),Vector3(.46,1.05,0),Vector3.RIGHT,HOSE_RADIUS))
	out.append(Mount.new(Vector3(-.25,1.05,0)+Vector3(-.22,-.09,0).normalized()*.087,Vector3(-.47,.96,0),Vector3(-.22,-.09,0),HOSE_RADIUS))
	return out
