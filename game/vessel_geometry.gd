extends RefCounted
## Shared interior/exterior lathe profile; liquid, headspace and diagnostics
## are clipped to the same geometry and volume-integrated horizontal level.
static func shape(kind:int,r:float,h:float,inner:bool)->PackedVector2Array:
	var p=PackedVector2Array()
	var shrink=.035 if inner else 0.
	var R=maxf(.01,r-shrink)
	var bottom=.20 if inner else .18
	var top=h-.04 if inner else h
	if kind==1:
		var center=1.22
		var ry=1.06-shrink
		bottom=center-ry+.008
		var shoulder=center+ry*.95
		for i in range(41):
			var y=lerpf(bottom,shoulder,float(i)/40.)
			var q=clampf((y-center)/ry,-1.,1.)
			p.append(Vector2(y,R*sqrt(maxf(0.,1.-q*q))))
		p.append(Vector2(shoulder+.035,R*.32))
		p.append(Vector2(top,R*.32))
	elif kind==5:
		p.append(Vector2(.91,.27-shrink));p.append(Vector2(1.15,R));p.append(Vector2(top,R))
	elif kind==4:
		p.append(Vector2(.20,.095));p.append(Vector2(1.10,.095))
	elif kind==2:
		var c=bottom+R
		for i in range(17):
			var y=lerpf(bottom,c,float(i)/16.)
			p.append(Vector2(y,R*sqrt(maxf(0.,1.-pow((y-c)/R,2.)))))
		p.append(Vector2(top,R))
	elif kind==3:
		p.append(Vector2(bottom,R*.91))
		p.append(Vector2(bottom+.10,R))
		p.append(Vector2(top-.54,R))
		p.append(Vector2(top-.28,R*.40))
		p.append(Vector2(top,R*.40))
	else:
		p.append(Vector2(bottom,R*.94));p.append(Vector2(bottom+.12,R));p.append(Vector2(top,R))
	return p
static func radius_at(p:PackedVector2Array,y:float)->float:
	if p.is_empty():return 0.
	if y<=p[0].x:return p[0].y
	for i in range(1,p.size()):
		if y<=p[i].x:
			var a=p[i-1];var b=p[i]
			return lerpf(a.y,b.y,clampf((y-a.x)/maxf(.000001,b.x-a.x),0.,1.))
	return p[p.size()-1].y
static func segment_volume(a:Vector2,b:Vector2)->float:
	return PI*(b.x-a.x)*(a.y*a.y+a.y*b.y+b.y*b.y)/3.
static func volume_until(p:PackedVector2Array,y:float)->float:
	var total=0.
	for i in range(1,p.size()):
		var a=p[i-1];var b=p[i]
		if y<=a.x:break
		if y<b.x:b=Vector2(y,radius_at(p,y))
		total+=segment_volume(a,b)
		if y<=b.x:break
	return total
static func level(p:PackedVector2Array,fraction:float)->float:
	var lo=p[0].x;var hi=p[p.size()-1].x
	var target=volume_until(p,hi)*clampf(fraction,0.,1.)
	for i in range(24):
		var mid=(lo+hi)*.5
		if volume_until(p,mid)<target:lo=mid
		else:hi=mid
	return (lo+hi)*.5
static func interval(p:PackedVector2Array,from:float,to:float)->PackedVector2Array:
	var out=PackedVector2Array()
	if to<=from+.00001:return out
	out.append(Vector2(from,radius_at(p,from)))
	for q in p:
		if q.x>from and q.x<to:out.append(q)
	out.append(Vector2(to,radius_at(p,to)))
	return out
const ASSETS=preload("res://lab_assets.gd")
static var _circle:PackedVector3Array
static func lathe_static(p:PackedVector2Array,cap_low=true,cap_high=true)->ArrayMesh:
	var key=["lathe",p,cap_low,cap_high]
	var cached=ASSETS.lookup(key)
	if cached!=null:return cached as ArrayMesh
	return ASSETS.remember(key,lathe(p,cap_low,cap_high)) as ArrayMesh
# Parabolic free surface for a reduced forced vortex: z(r)-z(0) = omega^2 r^2/(2g).
# The caller supplies bounded visual depth from the inertial swirl state. Find
# the raised contact line such that the annular liquid volume stays constant.
static func vortex_volume(p:PackedVector2Array,rim:float,dip:float)->float:
	if dip<=.00001:return volume_until(p,rim)
	var cap_radius=radius_at(p,rim);var center=rim-dip;var removed=0.
	for i in 12:
		var f=(float(i)+.5)/12.;var y=center+f*dip
		removed+=PI*minf(pow(radius_at(p,y),2.),cap_radius*cap_radius*f)*dip/12.
	return volume_until(p,rim)-removed

static func vortex_shape(p:PackedVector2Array,y:float,requested:float)->Vector2:
	var depth=clampf(requested,0.,minf((y-p[0].x)*.48,(p[-1].x-y)*.8))
	if depth<.0005:return Vector2(y,0.)
	var target=volume_until(p,y)
	for attempt in 5:
		var lo=y;var hi=minf(p[-1].x-.004,y+depth)
		for i in 13:
			var mid=(lo+hi)*.5
			if vortex_volume(p,mid,depth)<target:lo=mid
			else:hi=mid
		var rim=(lo+hi)*.5;var r=radius_at(p,rim);var fits=true
		for i in range(1,9):
			var u=float(i)/8.;var at=rim-depth+depth*u*u
			if r*u>radius_at(p,at)+.0001:fits=false;break
		if fits:return Vector2(rim,depth)
		depth*=.5
	return Vector2(y,0.)

static func lathe(p:PackedVector2Array,cap_low=true,cap_high=true,dip:float=0.)->ArrayMesh:
	var mesh=ArrayMesh.new()
	if p.size()<2:return mesh
	const sides=48
	if _circle.is_empty():
		for j in sides:
			var t=TAU*float(j)/sides
			_circle.append(Vector3(cos(t),0.,sin(t)))
	var vertices=PackedVector3Array();var normals=PackedVector3Array();var indices=PackedInt32Array()
	for i in p.size():
		var a=(p[i]-p[maxi(0,i-1)]).normalized();var b=(p[mini(i+1,p.size()-1)]-p[i]).normalized();var tangent=(a+b).normalized()
		if tangent.length_squared()<.001:tangent=Vector2.RIGHT
		for j in sides:
			var d=_circle[j];vertices.append(d*p[i].y+Vector3.UP*p[i].x);normals.append((d*tangent.x-Vector3.UP*tangent.y).normalized())
		if i>0:
			for j in sides:
				var a0=(i-1)*sides+j;var b0=(i-1)*sides+(j+1)%sides;var a1=i*sides+j;var b1=i*sides+(j+1)%sides;indices.append_array(PackedInt32Array([a0,b0,a1,b0,b1,a1]))
	for k in range(2):
		if (k==0 and not cap_low) or (k==1 and not cap_high):continue
		var a=p[0] if k==0 else p[p.size()-1]
		var normal=Vector3.DOWN if k==0 else Vector3.UP
		if k==1 and dip>.00001:
			# Tessellated parabolic free surface with analytic normals. Real
			# geometry, so hardware ray tracing refracts against the same shape.
			var center=vertices.size();vertices.append(Vector3(0.,a.x-dip,0.));normals.append(Vector3.UP)
			const rings=8
			for ring in range(1,rings+1):
				var u=float(ring)/rings;var base=vertices.size();var radius=a.y*u
				for j in sides:
					var d=_circle[j];vertices.append(d*radius+Vector3.UP*(a.x-dip+dip*u*u));normals.append((Vector3.UP-d*(2.*dip*u/maxf(a.y,.001))).normalized())
				for j in sides:
					var v=base+j;var w=base+(j+1)%sides
					if ring==1:indices.append_array(PackedInt32Array([center,v,w]))
					else:
						var iv=v-sides;var iw=w-sides;indices.append_array(PackedInt32Array([iv,v,w,iv,w,iw]))
			continue
		var base=vertices.size()
		vertices.append(Vector3(0.,a.x,0.));normals.append(normal)
		for j in sides:
			vertices.append(_circle[j]*a.y+Vector3.UP*a.x);normals.append(normal)
		for j in sides:
			var v=base+1+j;var w=base+1+(j+1)%sides
			indices.append_array(PackedInt32Array([base,w,v] if k==0 else [base,v,w]))
	var arr=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_INDEX]=indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh
