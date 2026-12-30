extends RefCounted
## Bounded display-only capillary attraction/coalescence. A fixed slot is a
## stable identity; a smaller donor transfers its d^3 to its larger receiver.
## This does not account for, or alter, chemical gas inventory.
var partners=PackedInt32Array()
var contact_age=PackedFloat32Array()
var merge_count=0
var max_volume_error=0.
var checks=0
func configure(n:int):
	partners.resize(n);partners.fill(-1)
	contact_age.resize(n);contact_age.fill(0.)
func reset(i:int):
	partners[i]=-1;contact_age[i]=0.
static func cube(d:float)->float:
	return d*d*d
static func radius_limit(p:Vector2,r:float,d:float)->Vector2:
	return p.limit_length(maxf(0.,r-d*.56-.008))
# Returns the touched arrays explicitly; PackedArray mutation/copy behavior
# does not depend on the caller's property storage.
func step(pos:PackedVector2Array,diam:PackedFloat32Array,eligible:PackedByteArray,film:PackedFloat32Array,dt:float,radius:float,cap_length:float,mobility:float)->Dictionary:
	var n=pos.size()
	if partners.size()!=n:configure(n)
	var contacts=PackedFloat32Array();contacts.resize(n)
	var axes=PackedVector2Array();axes.resize(n)
	var consumed=PackedInt32Array();var grown=PackedInt32Array()
	var max_d=.025
	for i in n:
		if eligible[i]>0:max_d=maxf(max_d,diam[i])
		else:reset(i)
	var reach_extra=clampf(cap_length*1.6,.022,.11)
	var grid_size=maxf(.035,max_d+reach_extra)
	var grid:Dictionary={}
	for i in n:
		if eligible[i]<1:continue
		var p=pos[i];var key=Vector2i(floori(p.x/grid_size),floori(p.y/grid_size))
		if not grid.has(key):grid[key]=[]
		grid[key].append(i)
	# At most eight actual candidate comparisons per live slot, never a
	# complete pair sweep. Position changes are bounded and volume-weighted.
	checks=0
	for i in n:
		if eligible[i]<1:continue
		var p=pos[i];var key=Vector2i(floori(p.x/grid_size),floori(p.y/grid_size))
		var tested=0
		for x in range(-1,2):
			if tested>=8:break
			for y in range(-1,2):
				for j in grid.get(key+Vector2i(x,y),[]):
					if j>=i or eligible[j]<1:continue
					if tested>=8:break
					tested+=1;checks+=1
					var di=maxf(.001,diam[i]);var dj=maxf(.001,diam[j])
					var gap=pos[i]-pos[j];var dist=gap.length()
					var sum_r=(di+dj)*.5
					if dist>sum_r+reach_extra:continue
					var axis=gap/dist if dist>.0001 else Vector2(cos(float(i+j)*2.399963),sin(float(i+j)*2.399963))
					var vi=cube(di);var vj=cube(dj);var weight=vj/maxf(.000000001,vi+vj)
					var near=1.-smoothstep(sum_r,sum_r+reach_extra,dist)
					var pull=clampf((dist-sum_r*.94)*10.,-.45,.45)*dt*clampf(mobility,.15,1.3)*maxf(.35,near)
					# If two caps begin overlapped, separate them before allowing
					# contact. They cannot silently drift through one another.
					if dist<sum_r*.84:pull=minf(pull,dist-sum_r*.84)
					pos[i]=radius_limit(pos[i]-axis*pull*weight,radius,di)
					pos[j]=radius_limit(pos[j]+axis*pull*(1.-weight),radius,dj)
					if dist<=sum_r*1.09:
						contacts[i]+=1.;contacts[j]+=1.;axes[i]+=axis;axes[j]-=axis
						var donor=i if vi<vj else j
						var receiver=j if donor==i else i
						# Preserve the bigger receiver's identity; no chain into
						# a bubble already being consumed by another.
						if partners[donor]<0 and partners[receiver]<0 and pow(vi+vj,1./3.)<radius*.76:
							partners[donor]=receiver;contact_age[donor]=0.
				if tested>=8:break
	# Transfer once per donor and retain a consistent pair after contact.
	# Shrinking donor and growing receiver share exactly the same volume.
	for i in n:
		var j=partners[i]
		if j<0:continue
		if eligible[i]<1 or j>=n or eligible[j]<1 or partners[j]>=0:
			reset(i);continue
		var di=maxf(.001,diam[i]);var dj=maxf(.001,diam[j])
		var gap=pos[i]-pos[j];var distance=gap.length();var sum_r=(di+dj)*.5
		if distance>sum_r+reach_extra:
			reset(i);continue
		contact_age[i]+=dt
		var dwell=lerpf(.055,.20,maxf(film[i],film[j]))
		if contact_age[i]<dwell:continue
		var vi=cube(di);var vj=cube(dj);var combined=vi+vj
		var move=vi*(1.-exp(-dt/.10))
		if contact_age[i]>dwell+.40 or di<.008:move=vi
		var next_i=maxf(0.,vi-move);var next_j=vj+move
		diam[i]=pow(next_i,1./3.);diam[j]=pow(next_j,1./3.)
		max_volume_error=maxf(max_volume_error,absf(cube(diam[i])+cube(diam[j])-combined))
		pos[j]=radius_limit((pos[j]*vj+pos[i]*move)/maxf(.000000001,next_j),radius,diam[j])
		var direction=gap.normalized() if distance>.0001 else Vector2.RIGHT
		pos[i]=radius_limit(pos[j]+direction*(diam[i]+diam[j])*.46,radius,diam[i])
		if not grown.has(j):grown.append(j)
		if next_i<.000000000001:
			diam[i]=0.;eligible[i]=0;consumed.append(i);merge_count+=1;reset(i)
	return {"pos":pos,"diam":diam,"contacts":contacts,"axes":axes,"consumed":consumed,"grown":grown}
