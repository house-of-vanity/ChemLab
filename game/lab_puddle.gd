extends RefCounted
## Reduced visual wetting state, not a second chemistry or fluid inventory.
## Contact-angle spherical caps and capillary/viscous spreading are inspired by
## https://doi.org/10.1006/jcis.1997.5136 and https://www.cambridge.org/core/journals/journal-of-fluid-mechanics/article/role-of-volatility-and-thermal-properties-in-droplet-spreading-a-generalisation-to-tanners-law/2F47CE37393769C51C437193DD0170FB
## The actual bulk volume is supplied by the solver at every refresh.
const RINGS=12
const SIDES=40
const LIMIT=8
var sources:Array=[]
var previous_volume=0.
var bulk=false
var drying=false
var active=false
var visual_height=0.
var volume_error=0.
static var grid=PackedVector2Array()
static var tris=PackedInt32Array()

static func prepare_grid():
	if not grid.is_empty():return
	grid.append(Vector2.ZERO)
	for ring in range(1,RINGS+1):
		for j in SIDES:
			grid.append(Vector2.from_angle(TAU*j/SIDES)*float(ring)/RINGS)
	for ring in range(1,RINGS+1):
		var base=1+(ring-1)*SIDES
		for j in SIDES:
			var a=base+j;var b=base+(j+1)%SIDES
			if ring==1:tris.append_array(PackedInt32Array([0,a,b]))
			else:tris.append_array(PackedInt32Array([a-SIDES,a,b,a-SIDES,b,b-SIDES]))

func deposit(point:Vector2,amount:float):
	if amount<=0.:return
	var best=-1;var distance=INF
	for i in sources.size():
		var d=point.distance_to(sources[i]["point"])
		if d<distance:distance=d;best=i
	if best>=0 and (distance<.28 or sources.size()>=LIMIT):
		var s:Dictionary=sources[best];var total=float(s["volume"])+amount
		s["point"]=Vector2(s["point"]).lerp(point,amount/maxf(total,1e-12));s["volume"]=total
	else:sources.append({"point":point.limit_length(.84),"volume":amount,"radius":0.})

func build(volume:float,radius:float,bottom:float,wet:Dictionary,viscosity:float,inlets:Array,dt:float)->ArrayMesh:
	active=false;visual_height=bottom;volume_error=0.
	if volume<=1e-12:
		sources.clear();previous_volume=0.;bulk=false;drying=false;return null
	if radius<.025:return null
	# Capillary length sets the scale of the final shallow film; partial wetting
	# needs a deeper layer than a readily wettable floor.
	var angle=clampf(float(wet.get("angle",65.)),5.,155.)
	var capillary=maxf(.008,float(wet.get("length_scene",.028)))
	var depth=clampf(capillary*(.42+.85*(1.-cos(deg_to_rad(angle)))),.006,radius*.18)
	var capacity=PI*radius*radius*depth
	if bulk and volume>capacity*.45:
		previous_volume=volume;return null
	if volume>=capacity:
		bulk=true;drying=false;sources.clear();previous_volume=volume;return null
	if bulk:
		bulk=false;drying=true;sources.clear();previous_volume=0.
	elif previous_volume>0. and volume<previous_volume-maxf(1e-12,previous_volume*1e-6):
		drying=true
	elif volume>previous_volume+maxf(1e-12,previous_volume*.05):
		drying=false
	active=true
	var added=maxf(0.,volume-previous_volume)
	if sources.is_empty():added=volume
	if added>0.:
		var total=0.
		for inlet in inlets:total+=maxf(0.,float(inlet["weight"]))
		if total<=1e-12:deposit(Vector2.ZERO,added)
		else:
			for inlet in inlets:deposit(inlet["point"],added*maxf(0.,float(inlet["weight"]))/total)
	elif previous_volume>volume:
		for s in sources:s["volume"]=float(s["volume"])*volume/maxf(previous_volume,1e-12)
	previous_volume=volume
	prepare_grid()
	var blend=smoothstep(.55,1.,volume/capacity)
	var theta=tan(deg_to_rad(angle)*.5)
	var tension=maxf(.001,float(wet.get("surface_tension_n_m",.05)))
	# Tanner-like weak (one tenth power) capillary velocity dependence.
	# Visual-time relaxation is bounded, not a measured contact-line kinetics.
	var speed=clampf(4.*pow((tension/maxf(.0001,viscosity))/.072,.1),1.2,8.)
	for s in sources:
		var v=float(s["volume"])
		var equilibrium=pow(6.*v/(PI*theta*(3.+theta*theta)),1./3.)
		equilibrium=maxf(equilibrium,sqrt(v/maxf(PI*capillary,1e-9)))
		var target=clampf(equilibrium/radius,1.35/RINGS,2.)
		if float(s["radius"])<=0.:s["radius"]=minf(target,1.35/RINGS)
		s["radius"]=lerpf(float(s["radius"]),target,1.-exp(-maxf(.025,dt)*speed))
	# A receding floor film is not a newly dispensed spherical cap. Keep a
	# shallow, rounded-edged footprint whose area and height both decrease
	# with the solver volume; use the same volume integral for both meshes.
	# The fourth-root footprint gives height proportional to sqrt(volume).
	var draw_radius=radius*pow(clampf(volume/maxf(capacity*.45,1e-12),0.,1.),.25) if drying else radius
	var heights=PackedFloat32Array();heights.resize(grid.size())
	for i in grid.size():
		var p=grid[i];var value=0.
		if drying:
			heights[i]=1.-smoothstep(.72,1.,p.length());continue
		for j in sources.size():
			var s=sources[j];var center=Vector2(s["point"])*(1.-blend)
			var r=lerpf(float(s["radius"]),1.22,blend)
			var offset=p-center
			# Spatially stable small lobes, not frame-random flicker. Overlapping
			# compact kernels merge into a single continuous free surface.
			var a=offset.angle();var irregular=1.+.065*sin(a*5.+j*2.7)+.035*sin(a*9.-j)
			var q=offset.length()/maxf(r*irregular,1e-5)
			var kernel=maxf(0.,1.-q*q)
			value+=float(s["volume"])*kernel*kernel/maxf(r*r,1e-6)
		# As the floor wets, remove local height variation smoothly before
		# switching to the existing full-volume lathe/meniscus geometry.
		heights[i]=lerpf(value,volume/PI,blend)
	var integral=0.
	for i in range(0,tris.size(),3):
		var a=tris[i];var b=tris[i+1];var c=tris[i+2]
		var area=absf((grid[b]-grid[a]).cross(grid[c]-grid[a]))*.5*draw_radius*draw_radius
		integral+=area*(heights[a]+heights[b]+heights[c])/3.
	if integral<=1e-30:return null
	var scale=volume/integral
	var vertices=PackedVector3Array();var normals=PackedVector3Array();var indices=PackedInt32Array()
	var count=grid.size()
	vertices.resize(count*2);normals.resize(count*2)
	for i in count:
		var p=grid[i]*draw_radius;var h=maxf(0.,heights[i]*scale)
		heights[i]=h;vertices[i]=Vector3(p.x,bottom+h,p.y);vertices[i+count]=Vector3(p.x,bottom,p.y)
		normals[i]=Vector3.ZERO;normals[i+count]=Vector3.DOWN
		visual_height=maxf(visual_height,bottom+h)
	for i in range(0,tris.size(),3):
		var a=tris[i];var b=tris[i+1];var c=tris[i+2]
		if maxf(heights[a],maxf(heights[b],heights[c]))<=0.:continue
		indices.append_array(PackedInt32Array([a,b,c,a+count,c+count,b+count]))
		var cross=(vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
		for j in [a,b,c]:normals[j]+=cross
	for j in SIDES:
		var a=count-SIDES+j;var b=count-SIDES+(j+1)%SIDES
		if maxf(heights[a],heights[b])>0.:indices.append_array(PackedInt32Array([a,b,a+count,b,b+count,a+count]))
	for i in count:normals[i]=normals[i].normalized() if normals[i].length_squared()>1e-20 else Vector3.UP
	var arrays=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	volume_error=absf(integral*scale-volume)
	return mesh
