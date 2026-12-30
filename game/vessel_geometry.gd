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
# Prefix maxima preserve the original first segment even for a nonmonotone
# authored profile; prebuild once and use lower-bound during animated caps.
static func radius_prefix(p:PackedVector2Array)->PackedFloat32Array:
	var prefix=PackedFloat32Array();prefix.resize(p.size())
	var high=-INF
	for i in p.size():high=maxf(high,p[i].x);prefix[i]=high
	return prefix
static func radius_at_cached(p:PackedVector2Array,prefix:PackedFloat32Array,y:float)->float:
	if p.is_empty():return 0.
	if y<=p[0].x:return p[0].y
	if y>prefix[-1]:return p[-1].y
	var lo=1;var hi=p.size()-1
	while lo<hi:
		var mid=(lo+hi)>>1
		if y<=prefix[mid]:hi=mid
		else:lo=mid+1
	var a=p[lo-1];var b=p[lo]
	return lerpf(a.y,b.y,clampf((y-a.x)/maxf(.000001,b.x-a.x),0.,1.))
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

# Planar static Young-Laplace first integral. phi is the absolute slope
# angle from horizontal; z=2 L sin(phi/2). The integrated horizontal
# distance is F(phi_wall)-F(phi). A smooth radial coordinate removes the
# axial cusp; this is an edge-layer approximation, not full axisymmetric PDE.
static func meniscus_primitive(phi:float)->float:
	return log(maxf(1e-12,tan(phi*.25)))+2.*cos(phi*.5)
static func meniscus_height(distance:float,length_scale:float,theta:float)->float:
	if length_scale<=.00001 or absf(theta-90.)<.01:return 0.
	var phi=deg_to_rad(clampf(absf(90.-theta),0.,89.9))
	var target=meniscus_primitive(phi)-maxf(0.,distance)/length_scale
	var lo=0.;var hi=phi
	for i in 14:
		var mid=(lo+hi)*.5
		if meniscus_primitive(mid)<target:lo=mid
		else:hi=mid
	return signf(90.-theta)*2.*length_scale*sin((lo+hi)*.25)
# Cap sample coordinates are (radial distance, world Y), with a separate
# contact ring. Concentrate samples where curvature is greatest.
static func wet_cap(radius:float,rim:float,dip:float,lc:float,theta:float)->PackedVector2Array:
	var out=PackedVector2Array();var wall=meniscus_height(0.,lc,theta)
	for i in 21:
		var u=1.-pow(1.-float(i)/20.,2.4)
		var h=meniscus_height(radius*(1.-u*u)*.5,lc,theta)-wall
		out.append(Vector2(radius*u,rim-dip*(1.-u*u)+h))
	out[-1]=Vector2(radius,rim)
	return out
static func cap_volume_delta(cap:PackedVector2Array,rim:float)->float:
	var v=0.
	# Exact annular integral for each linearly interpolated cap segment.
	for i in range(1,cap.size()):
		var a=cap[i-1];var b=cap[i];var w=b.x-a.x;var h0=a.y-rim;var dh=b.y-a.y
		v+=TAU*w*(a.x*h0+.5*(a.x*dh+w*h0)+w*dh/3.)
	return v
static func wet_surface(p:PackedVector2Array,y:float,requested:float,lc:float,theta:float)->Dictionary:
	var old=vortex_shape(p,y,requested)
	if lc<=.00001 or p.size()<2 or y<=p[0].x+.001:return {"rim":old.x,"depth":old.y,"cap":PackedVector2Array(),"volume_error":0.}
	# Actual volume scale comes from vessel capacity; limit edge deformation in
	# narrow, nearly empty or strongly changing-radius interiors.
	var target=volume_until(p,y);var room=minf(y-p[0].x,p[-1].x-y)
	var length_scale=minf(lc,maxf(.00001,room*.38))
	var depth=clampf(requested,0.,minf((y-p[0].x)*.48,(p[-1].x-y)*.8))
	for attempt in 5:
		var rim=clampf(y,p[0].x+.001,p[-1].x-.004);var cap=PackedVector2Array();var err=0.
		for step in 7:
			var rr=maxf(.0001,radius_at(p,rim)-.003)
			cap=wet_cap(rr,rim,depth,length_scale,theta)
			err=volume_until(p,rim)+cap_volume_delta(cap,rim)-target
			rim=clampf(rim-err/maxf(.00001,PI*rr*rr),p[0].x+.001,p[-1].x-.004)
		var radius=maxf(.0001,radius_at(p,rim)-.003)
		cap=wet_cap(radius,rim,depth,length_scale,theta)
		err=absf(volume_until(p,rim)+cap_volume_delta(cap,rim)-target)/maxf(.00001,target)
		var fits=err<.001
		for q in cap:
			if q.y<p[0].x+.001 or q.y>p[-1].x-.001 or q.x>radius_at(p,q.y)-.001:fits=false;break
		if fits:return {"rim":rim,"depth":depth,"cap":cap,"volume_error":err}
		length_scale*=.5;depth*=.5
	return {"rim":old.x,"depth":old.y,"cap":PackedVector2Array(),"volume_error":0.}
static func lathe(p:PackedVector2Array,cap_low=true,cap_high=true,dip:float=0.,surface:PackedVector2Array=PackedVector2Array())->ArrayMesh:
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
		if k==1 and surface.size()>2:
			var center=vertices.size();vertices.append(Vector3(0.,surface[0].y,0.));normals.append(Vector3.UP)
			for ring in range(1,surface.size()):
				var q=surface[ring];var base=vertices.size()
				var a0=surface[ring-1];var b0=surface[mini(ring+1,surface.size()-1)]
				var slope=(b0.y-a0.y)/maxf(.000001,b0.x-a0.x)
				for j in sides:
					var d=_circle[j];vertices.append(d*q.x+Vector3.UP*q.y);normals.append((Vector3.UP-d*slope).normalized())
				for j in sides:
					var v=base+j;var w=base+(j+1)%sides
					if ring==1:indices.append_array(PackedInt32Array([center,v,w]))
					else:
						var iv=v-sides;var iw=w-sides;indices.append_array(PackedInt32Array([iv,v,w,iv,w,iw]))
			continue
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
