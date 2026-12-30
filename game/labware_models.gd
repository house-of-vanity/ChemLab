extends RefCounted
## Procedural borosilicate-style laboratory ware. One smooth measured-style
## silhouette defines both the glass wall and the interior visual fill.
## Gameplay capacities remain authoritative; these are not certified dimensions.
const ASSETS=preload("res://lab_assets.gd")
const GEOM=preload("res://vessel_geometry.gd")
const PATHS=[] # The former low-poly imported shells are no longer preloaded.
static func has_asset(kind:int)->bool:return kind>=0 and kind<4
static func segments()->int:return 48 if OS.has_feature("web") or OS.has_feature("mobile") else 80
static func thickness(kind:int,r:float)->float:return clampf(r*.045,.024,.044) if kind!=5 else .035
static func rim_radius(kind:int,r:float)->float:return r*[1.015,.365,1.04,.415,1.,1.,1.,1.015,1.015][kind]
static func rim_seat(_kind:int,h:float)->float:return h
# Fit the plug itself to the inner meridian. A sub-millimetre visual gap
# avoids intersecting/coplanar dielectric and rubber faces at the rolled rim.
static func sealed_cap_profile(profile:PackedVector2Array,seat:float,r:float,h:float,insert:float)->PackedVector2Array:
	var result=PackedVector2Array()
	for k in range(9):
		var y=lerpf(-insert,.010,float(k)/8.)
		var bore=GEOM.radius_at(profile,seat+y)
		result.append(Vector2(y,maxf(.001,minf(r*lerpf(.68,.94,float(k)/8.),bore-.008))))
	result.append_array(PackedVector2Array([Vector2(.011,r*.98),Vector2(maxf(.024,h*.34),r),Vector2(h*.76,r),Vector2(h*.95,r*.93),Vector2(h,r*.80)]))
	return result

# Shape-preserving Hermite interpolation: no overshoot at the bulb, shoulder,
# floor fillets or lip. Sampling is cached by the immutable mesh resource.
static func smooth_curve(controls:PackedVector2Array,step:float=.045)->PackedVector2Array:
	var result=PackedVector2Array();var n=controls.size();var slopes=PackedFloat32Array();slopes.resize(n)
	for i in n:
		if i==0:slopes[i]=(controls[1].y-controls[0].y)/maxf(.00001,controls[1].x-controls[0].x)
		elif i==n-1:slopes[i]=(controls[i].y-controls[i-1].y)/maxf(.00001,controls[i].x-controls[i-1].x)
		else:
			var a=(controls[i].y-controls[i-1].y)/maxf(.00001,controls[i].x-controls[i-1].x);var b=(controls[i+1].y-controls[i].y)/maxf(.00001,controls[i+1].x-controls[i].x)
			slopes[i]=2.*a*b/(a+b) if a*b>0. else 0.
	for i in range(n-1):
		var a=controls[i];var b=controls[i+1];var h=b.x-a.x;var count=maxi(1,ceili(h/step))
		for k in count:
			var t=float(k)/count;var t2=t*t;var t3=t2*t
			var v=(2.*t3-3.*t2+1.)*a.y+(t3-2.*t2+t)*h*slopes[i]+(-2.*t3+3.*t2)*b.y+(t3-t2)*h*slopes[i+1]
			result.append(Vector2(lerpf(a.x,b.x,t),clampf(v,minf(a.y,b.y),maxf(a.y,b.y))))
	result.append(controls[-1]);return result

static func outer_profile(kind:int,r:float,h:float)->PackedVector2Array:
	var p=PackedVector2Array();var lip=h-.018;var rr=rim_radius(kind,r)
	match kind:
		0,7:
			p=PackedVector2Array([Vector2(.16,r*.84),Vector2(.18,r*.91),Vector2(.22,r*.97),Vector2(.30,r*.99),Vector2(.40,r),Vector2(h-.20,r),Vector2(h-.07,r*.995),Vector2(lip,rr)])
		8:
			p=PackedVector2Array([Vector2(.16,r*.91),Vector2(.18,r*.95),Vector2(.23,r*.98),Vector2(.31,r*.995),Vector2(.42,r),Vector2(lip,rr)])
		1:
			# True, almost spherical round-bottom bulb with a smooth flame-worked neck.
			var center=.17+r
			for i in 37:
				var a=lerpf(.015,PI-.47,float(i)/36.);p.append(Vector2(center-r*cos(a),r*sin(a)))
			p.append(Vector2(center+r*.94,r*.365));p.append(Vector2(center+r*.99,r*.330));p.append(Vector2(h-.13,r*.330));p.append(Vector2(lip,rr))
		2:
			var center=.17+r
			for i in 19:
				var a=lerpf(.015,PI*.5,float(i)/18.);p.append(Vector2(center-r*cos(a),r*sin(a)))
			p.append(Vector2(h-.12,r));p.append(Vector2(lip,rr))
		3:
			p=PackedVector2Array([Vector2(.16,r*.84),Vector2(.18,r*.92),Vector2(.23,r*.98),Vector2(.34,r),Vector2(.50,r*.94),Vector2(h*.53,r*.64),Vector2(h*.69,r*.44),Vector2(h*.78,r*.38),Vector2(h-.12,r*.38),Vector2(lip,rr)])
		5:
			p=PackedVector2Array([Vector2(.91,.26),Vector2(.95,.31),Vector2(1.05,.36),Vector2(1.15,r),Vector2(1.25,r),Vector2(h-.10,r),Vector2(lip,r)])
		_:
			return GEOM.shape(kind,r,h,false)
	return smooth_curve(p)

static func inner_profile(kind:int,r:float,h:float)->PackedVector2Array:
	if kind==4:return GEOM.shape(kind,r,h,true)
	var outside=outer_profile(kind,r,h);var wall=thickness(kind,r);var bottom=outside[0].x+wall;var top=h-.023
	var out=PackedVector2Array()
	# Offset the actual outer profile, leaving a thicker curved bottom. The
	# same profile is passed to liquid, headspace, probes and particle clipping.
	var first=maxf(.0005,GEOM.radius_at(outside,bottom)-wall*1.45)
	if kind in [1,2]:first=.001
	out.append(Vector2(bottom,first))
	for i in range(1,outside.size()):
		var q=outside[i]
		if q.x<=bottom+.002 or q.x>=top:continue
		var t=clampf((q.x-bottom)/maxf(.001,wall*2.),0.,1.)
		var v=maxf(.001,q.y-wall)
		if kind in [1,2]:v*=sqrt(t)
		out.append(Vector2(q.x,v))
	out.append(Vector2(top,maxf(.001,GEOM.radius_at(outside,top)-wall)))
	return out

static func outer_radius_at_side(kind:int,r:float,h:float,local_y:float=.70)->float:
	return GEOM.radius_at(outer_profile(kind,r,h),local_y)

# Revolve a continuous meridian. Normals are shared at every ring; the sign
# follows the direction of the meridian (inner wall faces into the cavity).
# The rolled mouth joins both walls, not two disconnected thin cylinders.
static func lathe_path(path:PackedVector2Array,sides:int)->ArrayMesh:
	var vertices=PackedVector3Array();var normals=PackedVector3Array();var uv=PackedVector2Array();var indices=PackedInt32Array()
	for i in path.size():
		var a=(path[i]-path[maxi(0,i-1)]).normalized();var b=(path[mini(path.size()-1,i+1)]-path[i]).normalized()
		var tangent=(a+b).normalized();if tangent.length_squared()<.001:tangent=b if b.length_squared()>.001 else a
		for j in sides+1:
			var angle=TAU*float(j)/sides;var radial=Vector3(cos(angle),0.,sin(angle));vertices.append(Vector3(radial.x*path[i].y,path[i].x,radial.z*path[i].y));normals.append((radial*tangent.x-Vector3.UP*tangent.y).normalized());uv.append(Vector2(float(j)/sides,float(i)/maxf(1.,path.size()-1)))
		if i>0:
			for j in sides:
				var k=(i-1)*(sides+1)+j;var m=i*(sides+1)+j;indices.append_array(PackedInt32Array([k,k+1,m,m,k+1,m+1]))
	return mesh_arrays(vertices,normals,uv,indices)

static func mesh_arrays(vertices:PackedVector3Array,normals:PackedVector3Array,uv:PackedVector2Array,indices:PackedInt32Array)->ArrayMesh:
	var arr=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);return mesh

static func rounded_cylinder(top:float,bottom:float,h:float,sides:int=48)->Mesh:
	var edge=minf(.024,minf(h*.20,minf(top,bottom)*.14))
	var key=["room-cylinder",top,bottom,h,sides];var cached=ASSETS.lookup(key)
	if cached!=null:return cached
	var path=PackedVector2Array([Vector2(-h*.5,0.),Vector2(-h*.5,maxf(.001,bottom-edge)),Vector2(-h*.5+edge*.29,bottom-edge*.29),Vector2(-h*.5+edge,bottom),Vector2(h*.5-edge,top),Vector2(h*.5-edge*.29,top-edge*.29),Vector2(h*.5,maxf(.001,top-edge)),Vector2(h*.5,0.)])
	return ASSETS.remember(key,lathe_path(path,sides))

## Rounded PTFE-encapsulated magnetic anchor with molded center pivot ring.
## Shape reference: SP Bel-Art Cylindrical Spinbar and IKAFLON slide round.
## One cached, opaque mesh shared by raster and ray-traced renderers.
static func stir_bar_mesh(length:float,radius:float)->ArrayMesh:
	var key=["ptfe-stir-anchor-v1",length,radius];var cached=ASSETS.lookup(key)
	if cached!=null:return cached as ArrayMesh
	var h=length*.5;var r=radius
	var edge=minf(r*.72,h*.24);var ring=r*1.13
	var path=PackedVector2Array([Vector2(-h,0.),Vector2(-h,r*.62),Vector2(-h+edge*.28,r*.83),Vector2(-h+edge*.65,r*.97),Vector2(-h+edge,r),Vector2(-r*.38,r),Vector2(-r*.26,ring*.96),Vector2(-r*.13,ring),Vector2(r*.13,ring),Vector2(r*.26,ring*.96),Vector2(r*.38,r),Vector2(h-edge,r),Vector2(h-edge*.65,r*.97),Vector2(h-edge*.28,r*.83),Vector2(h,r*.62),Vector2(h,0.)])
	var axial=lathe_path(path,20);var arrays=axial.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	# Rotate the mesh into X so the vessel's existing Y rotation stays planar.
	for i in vertices.size():
		var v=vertices[i];vertices[i]=Vector3(v.y,-v.x,v.z)
		var n=normals[i];normals[i]=Vector3(n.y,-n.x,n.z)
	return ASSETS.remember(key,mesh_arrays(vertices,normals,arrays[Mesh.ARRAY_TEX_UV],arrays[Mesh.ARRAY_INDEX])) as ArrayMesh

static func shell_mesh(kind:int,r:float,h:float)->ArrayMesh:
	var key=["smooth-glassware-v2",kind,r,h,segments()];var cached=ASSETS.lookup(key)
	if cached!=null:return cached as ArrayMesh
	var outer=outer_profile(kind,r,h);var inner=inner_profile(kind,r,h)
	var path=PackedVector2Array([Vector2(outer[0].x,.00001)])
	path.append_array(outer)
	var a=outer[-1];var b=inner[-1];var middle=(a.y+b.y)*.5;var radius=(a.y-b.y)*.5
	for i in range(1,9):
		var t=PI*float(i)/9.;path.append(Vector2(maxf(a.x,b.x)+sin(t)*minf(.022,radius),middle+cos(t)*radius))
	for i in range(inner.size()-1,-1,-1):path.append(inner[i])
	path.append(Vector2(inner[0].x,.00001))
	return ASSETS.remember(key,lathe_path(path,segments())) as ArrayMesh

static func build_shell(parent:Node3D,kind:int,r:float,h:float,glass:Material)->MeshInstance3D:
	if kind==4:return null
	var node=MeshInstance3D.new();node.mesh=shell_mesh(kind,r,h);node.material_override=glass;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node);return node

# Condenser's actual process tube and its separate tapered glass jacket.
static func straight_glass(length:float,r:float,wall:float,jacket=false)->ArrayMesh:
	var key=["smooth-tube",length,r,wall,jacket,segments()];var cached=ASSETS.lookup(key)
	if cached!=null:return cached as ArrayMesh
	var half=length*.5;var core=.119
	var outside=PackedVector2Array();var inside=PackedVector2Array()
	if jacket:
		outside=smooth_curve(PackedVector2Array([Vector2(-half,core),Vector2(-half+.045,core+.028),Vector2(-half+.10,r*.76),Vector2(-half+.21,r),Vector2(half-.21,r),Vector2(half-.10,r*.76),Vector2(half-.045,core+.028),Vector2(half,core)]))
		for q in outside:inside.append(Vector2(q.x,maxf(core-.009,q.y-wall)))
	else:
		outside=PackedVector2Array([Vector2(-half,r*.96),Vector2(-half+.012,r),Vector2(half-.012,r),Vector2(half,r*.96)])
		inside=PackedVector2Array([Vector2(-half,r-wall),Vector2(-half+.015,r-wall),Vector2(half-.015,r-wall),Vector2(half,r-wall)])
	var path=outside.duplicate()
	for i in range(inside.size()-1,-1,-1):path.append(inside[i])
	path.append(outside[0]);return ASSETS.remember(key,lathe_path(path,segments())) as ArrayMesh

# Profile-driven socket sweep. The first ring flares into the mounting
# surface, the smooth bore remains open at the mating end.
static func nozzle_mesh(mount,outer:PackedVector2Array=PackedVector2Array(),inner:PackedVector2Array=PackedVector2Array())->ArrayMesh:
	var path:PackedVector3Array=mount.path if not mount.path.is_empty() else PackedVector3Array([mount.seat,mount.origin]);var root=path[0];var r=float(mount.radius);var sides=32 if OS.has_feature("web") else 48
	var key=["smooth-nozzle",path,r,outer,inner,sides];var cached=ASSETS.lookup(key)
	if cached!=null:return cached as ArrayMesh
	var spine=PackedVector3Array();var cumulative=PackedFloat32Array();cumulative.append(0.)
	for i in range(1,path.size()):cumulative.append(cumulative[-1]+path[i].distance_to(path[i-1]))
	var total=cumulative[-1];var rings=18;var index=0
	for i in rings+1:
		var distance=total*float(i)/rings
		while index+1<path.size()-1 and cumulative[index+1]<distance:index+=1
		spine.append(path[index].lerp(path[index+1],clampf((distance-cumulative[index])/maxf(.0001,cumulative[index+1]-cumulative[index]),0.,1.)))
	var verts=PackedVector3Array();var normals=PackedVector3Array();var uv=PackedVector2Array();var triangles=PackedInt32Array();
	# Outer wall and inner bore, with an explicit annular rounded lip.
	var ring_positions:Array=[]
	for pass_index in [0,1]:
		for i in rings+1:
			var k=i if pass_index==0 else rings-i;var t=float(k)/rings;var center=spine[k];var axis=(spine[mini(k+1,rings)]-spine[maxi(k-1,0)]).normalized()
			var a=Vector3.FORWARD-axis*axis.dot(Vector3.FORWARD);if a.length_squared()<.01:a=Vector3.RIGHT-axis*axis.dot(Vector3.RIGHT)
			a=a.normalized();var b=a.cross(axis).normalized()
			var flare=1.-smoothstep(0.,.42,t);var radius=r*(1.+.62*flare+.08*sin(PI*smoothstep(.78,1.,t))) if pass_index==0 else r*.71*(1.+.13*flare)
			var ring=PackedVector3Array()
			for j in sides+1:
				var angle=TAU*float(j)/sides;var radial=a*cos(angle)+b*sin(angle);var point=center+radial*radius
				if not outer.is_empty():
					var profile=outer if pass_index==0 else inner
					var wall=GEOM.radius_at(profile,point.y);var x=signf(root.x)*sqrt(maxf(.00001,wall*wall-point.z*point.z));var blend=1.-smoothstep(0.,.32,t);point.x=lerpf(point.x,x-signf(root.x)*.002,blend)
				ring.append(point)
			ring_positions.append(ring)
	# Weld exact shared ring vertices, with averaged geometric normals. The
	# resulting mouth has no flat face across the bore.
	for ring in ring_positions:
		for j in sides+1:verts.append(ring[j]);normals.append(Vector3.ZERO);uv.append(Vector2(float(j)/sides,float(verts.size())/((sides+1)*ring_positions.size())))
	for i in range(1,ring_positions.size()):
		for j in sides:
			var k=(i-1)*(sides+1)+j;var m=i*(sides+1)+j;triangles.append_array(PackedInt32Array([k,k+1,m,m,k+1,m+1]))
	for i in range(0,triangles.size(),3):
		var a=triangles[i];var b=triangles[i+1];var c=triangles[i+2];var normal=-(verts[b]-verts[a]).cross(verts[c]-verts[a]);normals[a]+=normal;normals[b]+=normal;normals[c]+=normal
	for i in ring_positions.size():
		var a=i*(sides+1);var b=a+sides;var normal=normals[a]+normals[b];normals[a]=normal;normals[b]=normal
	for i in normals.size():normals[i]=normals[i].normalized()
	if not outer.is_empty():
		# Match the wall's optical normal at the saddle around the branch.
		for pass_index in [0,1]:
			var profile=outer if pass_index==0 else inner;var offset=0 if pass_index==0 else (ring_positions.size()-1)*(sides+1)
			for j in sides+1:
				var v=verts[offset+j];var slope=(GEOM.radius_at(profile,v.y+.003)-GEOM.radius_at(profile,v.y-.003))/.006
				var wall_normal=(Vector3(v.x,0.,v.z).normalized()-Vector3.UP*slope).normalized()*(1. if pass_index==0 else -1.)
				normals[offset+j]=wall_normal
	return ASSETS.remember(key,mesh_arrays(verts,normals,uv,triangles)) as ArrayMesh
