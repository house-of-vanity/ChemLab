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
static func lathe(p:PackedVector2Array,cap_low=true,cap_high=true)->ArrayMesh:
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if p.size()<2:return st.commit()
	const sides=48
	for i in range(p.size()-1):
		var a=p[i];var b=p[i+1];var slope=(b.y-a.y)/maxf(.00001,b.x-a.x)
		for j in range(sides):
			var t=TAU*float(j)/sides;var u=TAU*float(j+1)/sides
			var d=Vector3(cos(t),0.,sin(t));var e=Vector3(cos(u),0.,sin(u))
			var va=d*a.y+Vector3.UP*a.x;var vb=e*a.y+Vector3.UP*a.x
			var vc=d*b.y+Vector3.UP*b.x;var vd=e*b.y+Vector3.UP*b.x
			var na=(d-Vector3.UP*slope).normalized();var nb=(e-Vector3.UP*slope).normalized()
			st.set_normal(na);st.add_vertex(va);st.set_normal(nb);st.add_vertex(vb);st.set_normal(na);st.add_vertex(vc)
			st.set_normal(nb);st.add_vertex(vb);st.set_normal(nb);st.add_vertex(vd);st.set_normal(na);st.add_vertex(vc)
	for k in range(2):
		if (k==0 and not cap_low) or (k==1 and not cap_high):continue
		var a=p[0] if k==0 else p[p.size()-1]
		var normal=Vector3.DOWN if k==0 else Vector3.UP
		for j in range(sides):
			var t=TAU*float(j)/sides;var u=TAU*float(j+1)/sides
			var v=Vector3(cos(t)*a.y,a.x,sin(t)*a.y);var w=Vector3(cos(u)*a.y,a.x,sin(u)*a.y)
			st.set_normal(normal);st.add_vertex(Vector3(0.,a.x,0.))
			st.set_normal(normal);st.add_vertex(w if k==0 else v)
			st.set_normal(normal);st.add_vertex(v if k==0 else w)
	return st.commit()
