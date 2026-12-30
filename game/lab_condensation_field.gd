extends RefCounted
## Shared finite visual wall film; chemistry owns actual vapor and liquid mass.
## Cells allocate a bounded proxy of available condensate; explicit drops debit
## the film, gather along gravity paths, and return no fictional inventory.
const SIZE=8
const DROP_LIMIT=10
const CELL_VOLUME=.000010
const MIN_DROP_VOLUME=.000012
var film=PackedFloat32Array()
var trails=PackedFloat32Array()
var coverage=PackedFloat32Array()
var prior_coverage=PackedFloat32Array()
var render_peak=0.
var drops:Array[Dictionary]=[]
var image:Image
var texture:ImageTexture
var packed=PackedFloat32Array()
var rng=RandomNumberGenerator.new()
var deposited=0.
var drained=0.
var evaporated=0.
var merged=0
var moving_count=0
var peak=0.
var visual_volume=0.
func _init():
	film.resize(SIZE*SIZE);trails.resize(SIZE*SIZE);coverage.resize(SIZE*SIZE);prior_coverage.resize(SIZE*SIZE);packed.resize(16)
	image=Image.create(SIZE,SIZE,false,Image.FORMAT_R8);image.fill(Color.BLACK);texture=ImageTexture.create_from_image(image)
func index_at(uv:Vector2)->int:
	return clampi(floori(uv.y*SIZE),0,SIZE-1)*SIZE+posmod(floori(uv.x*SIZE),SIZE)
func radius(volume:float)->float:return pow(maxf(0.,volume)*3./(4.*PI),1./3.)
func tick(dt:float,bands:PackedFloat32Array,source:float,available:float,lo:float,hi:float,wall_radius:float,release_r:float,allow_drops=true,mobility=1.,feed=0.,feed_lon=.22,drying_factor=1.):
	if bands.size()!=SIZE:return
	prior_coverage=coverage.duplicate()
	for d in drops:
		d["prior_uv"]=d["uv"];d["prior_volume"]=d["volume"];d["prior_velocity"]=d["velocity"]
	var range_y=maxf(.05,hi)
	# No synthetic droplet birth where the wall is liquid-covered.
	var min_y=clampf(lo/range_y,0.,1.)
	var budget=maxf(0.,minf(source*dt,available-visual_volume))
	# Registered liquid accepted through a wall inlet feeds one upper
	# patch directly, not a fictitious condensable vapor.
	if feed>0.:
		var at=index_at(Vector2(feed_lon,.91))
		var q=feed*dt;film[at]+=q;deposited+=q;visual_volume+=q
	var total=0.
	for y in SIZE:
		if float(y+1)/SIZE>=min_y:
			for x in SIZE:total+=maxf(0.,bands[y])*(.65+.70*fposmod(float(y*SIZE+x+1)*.618034,1.))
	for y in SIZE:
		for x in SIZE:
			var i=y*SIZE+x
			trails[i]=maxf(0.,trails[i]-dt*.82)
			var weight=maxf(0.,bands[y]) if float(y+1)/SIZE>=min_y else 0.
			if total>0. and budget>0.:
				var q=budget*weight*(.65+.70*fposmod(float(i+1)*.618034,1.))/total
				film[i]+=q;deposited+=q;visual_volume+=q
			# Drying wall returns the display proxy to its vapor reservoir.
			var drying=(clampf(-bands[y],0.,1.) if float(y+1)/SIZE>=min_y else 1.) if feed<=0. else 0.
			var loss=film[i]*(1.-exp(-dt*(.015+drying*.7)*drying_factor))
			film[i]-=loss;evaporated+=loss;visual_volume-=loss
	# One new bead each update at the richest film patch; it transfers
	# existing film volume, never adds independent liquid.
	if allow_drops and drops.size()<DROP_LIMIT:
		var best=-1;var greatest=MIN_DROP_VOLUME
		for i in film.size():
			if film[i]>greatest and (bands[i/SIZE]>.01 or feed>0. or film[i]>MIN_DROP_VOLUME*2.):best=i;greatest=film[i]
		if best>=0:
			var q=film[best]*.72;film[best]-=q
			var uv=Vector2((float(best%SIZE)+rng.randf_range(.18,.82))/SIZE,(float(best/SIZE)+rng.randf_range(.16,.84))/SIZE)
			drops.append({"uv":uv,"volume":q,"moving":false,"velocity":0.,"prior_uv":uv,"prior_volume":0.,"prior_velocity":0.})
	var bins:Dictionary={};moving_count=0
	for i in drops.size():
		var d:Dictionary=drops[i];var volume=float(d["volume"])
		if volume<=0.:continue
		var uv:Vector2=d["uv"];var cell=index_at(uv)
		var catch_q=minf(film[cell],film[cell]*dt*(4.5 if d["moving"] else 2.6))
		film[cell]-=catch_q;volume+=catch_q
		var r=radius(volume)
		if r>=release_r:d["moving"]=true
		if bool(d["moving"]):
			moving_count+=1
			var speed=clampf((.025+(r/maxf(.001,release_r)-.75)*.25)*mobility,.008,.46)
			d["velocity"]=lerpf(float(d["velocity"]),speed,1.-exp(-dt*4.))
			trails[cell]=1.
			uv.y-=float(d["velocity"])*dt/range_y
			uv.x=fposmod(uv.x+sin(float(i)*4.71+uv.y*17.)*.008*dt,1.)
			if uv.y<=min_y+.005:
				drained+=volume;visual_volume-=volume;d["volume"]=0.;continue
			cell=index_at(uv);trails[cell]=maxf(trails[cell],.8)
		var loss=volume*(1.-exp(-dt*maxf(0.,-bands[cell/SIZE])*.25*drying_factor)) if feed<=0. else 0.
		volume-=loss;evaporated+=loss;visual_volume-=loss
		d["volume"]=volume;d["uv"]=uv
		var key=Vector2i(cell%SIZE,cell/SIZE);var checks=0;var did_merge=false
		for dx in range(-1,2):
			if checks>=5 or did_merge:break
			for dy in range(-1,2):
				for j in bins.get(Vector2i(posmod(key.x+dx,SIZE),key.y+dy),[]):
					checks+=1
					if checks>5:break
					var other:Dictionary=drops[j]
					if float(other["volume"])<=0.:continue
					var v:Vector2=other["uv"];var du=absf(uv.x-v.x);du=minf(du,1.-du)
					var dist=Vector2(du*TAU*wall_radius,(uv.y-v.y)*range_y).length()
					if dist>(radius(volume)+radius(float(other["volume"])))*.88 or rng.randf()>dt*3.5:continue
					d["volume"]=volume+float(other["volume"]);d["moving"]=bool(d["moving"]) or bool(other["moving"]);other["volume"]=0.;merged+=1;did_merge=true;break
				if checks>=5 or did_merge:break
		if not bins.has(key):bins[key]=[]
		bins[key].append(i)
	drops=drops.filter(func(d):return float(d["volume"])>.00000005)
	visual_volume=maxf(0.,visual_volume)
	update_map()
func update_map():
	peak=0.
	# Preserve physical cold-zone stratification, but display unresolved film as
	# a continuous fine-grained optical background. A single physical track
	# must not erase a whole 1/8-wide patch; narrow paths are shaded separately.
	for y in SIZE:
		var mean=0.
		for x in SIZE:mean+=1.-exp(-film[y*SIZE+x]/CELL_VOLUME)
		mean/=SIZE
		for x in SIZE:
			var i=y*SIZE+x
			var local=clampf(1.-exp(-film[i]/CELL_VOLUME),0.,1.)
			var wet=maxf(local,mean*.77)*(1.-trails[i]*.20)
			coverage[i]=wet;peak=maxf(peak,wet)

# Interpolate across the fixed visual-film interval. The 8x8 field is packed
# only when its six-bit optical values actually differ; cold/dry glass makes
# no texture uploads. The proxy ledger is never modified by interpolation.
func render_map(alpha:float)->bool:
	var changed=false;render_peak=0.
	for i in 16:
		var word=0
		for j in 4:
			var at=i*4+j
			var q=roundi(lerpf(prior_coverage[at],coverage[at],alpha)*63.)
			word|=q<<(6*j);render_peak=maxf(render_peak,float(q)/63.)
		if float(word)==packed[i]:continue
		changed=true;packed[i]=float(word)
		for j in 4:
			var at=i*4+j
			image.set_pixel(at%SIZE,at/SIZE,Color(float((word>>(6*j))&63)/63.,0.,0.))
	if changed:texture.update(image)
	return changed

# A longitude wraps, but its interpolation should follow the short route.
static func render_drop(d:Dictionary,alpha:float)->Vector3:
	var prev:Vector2=d.get("prior_uv",d["uv"]);var curr:Vector2=d["uv"]
	var dx=fposmod(curr.x-prev.x+.5,1.)-.5
	return Vector3(fposmod(prev.x+dx*alpha,1.),lerpf(prev.y,curr.y,alpha),lerpf(float(d.get("prior_volume",d["volume"])),float(d["volume"]),alpha))

# Vapor saturation references come from the existing solver's data registry.
# The IAPWS water expression and Antoine/Clausius relations mirror its
# pure-species domain; no missing mixture or saturation law is invented.
static var vapor_models:Dictionary={}
static func saturation_kpa(name:String,t:float)->float:
	if vapor_models.is_empty() and LabShell.sandbox_world!=null:
		var data=JSON.parse_string(str(LabShell.sandbox_world.phase_equilibria_json()))
		if data is Dictionary:
			for m in data.get("pure",[]):vapor_models[str(m["name"])]=m
	if not vapor_models.has(name):return -1.
	var m:Dictionary=vapor_models[name];var k=t+273.15
	if k<float(m.get("t_min_k",278.15)) or k>float(m.get("t_max_k",393.15)):return -1.
	match str(m["method"]):
		"iapws":
			var z=1.-k/647.096
			return 22064.*exp(647.096/k*(-7.85951783*z+1.84408259*pow(z,1.5)-11.7866497*pow(z,3.)+22.6807411*pow(z,3.5)-15.9618719*pow(z,4.)+1.80122502*pow(z,7.5)))
		"antoine":
			var best=[];var gap=INF
			for f in m.get("segments",[]):
				if f.size()!=5:continue
				var g=maxf(0.,maxf(float(f[0])-k,k-float(f[1])))
				if g<gap:best=f;gap=g
			if gap<=float(m.get("continuation_k",0.)) and best.size()==5:return 100.*pow(10.,float(best[2])-float(best[3])/(k+float(best[4])))
		"clausius_clapeyron":
			return float(m.get("anchor_kpa",0.))*exp(-float(m.get("enthalpy_j_mol",0.))/8.314462618*(1./k-1./float(m.get("anchor_k",k))))
		"antoine_anchor":
			if name=="Propylene glycol":
				if k>=318.7:return 100.*pow(10.,6.07936-2692.187/(k-17.94))
				var ref=100.*pow(10.,6.07936-2692.187/(318.7-17.94));var room=.07*.133322368
				return exp(log(room)+(1./k-1./293.15)/(1./318.7-1./293.15)*(log(ref)-log(room)))
	return -1.
static func vapor_bands(d:Dictionary,wall:PackedFloat32Array)->Dictionary:
	var result=PackedFloat32Array();result.resize(SIZE);result.fill(-1.)
	var temp=clampf(float(d.get("temperature",25.)),5.,120.)
	var head=maxf(1.,float(d.get("capacity",1.))-float(d.get("volume",0.)))
	var gas_ml=0.;var max_ratio=0.;var dominant="";var dominant_vol=0.
	for i in d.get("keys",[]).size():
		if int(d["phases"][i])!=2:continue
		var name=str(d["keys"][i]);var q=float(d["amounts"][i])
		if q<=.000001 or saturation_kpa(name,temp)<=0.:continue
		var partial=q*8.314462618*(temp+273.15)/head
		var vol=q*float(LabShell.sandbox_world.molar_volume(name))
		if vol>dominant_vol:dominant_vol=vol;dominant=name
		gas_ml+=vol
		for y in SIZE:
			var wtemp=float(wall[mini(wall.size()-1,y)]) if wall.size()>0 else lerpf(temp,25.,float(y)/7.)
			var sat=saturation_kpa(name,clampf(wtemp,5.,120.))
			if sat<=0.:continue
			var ratio=partial/maxf(.000001,sat)
			result[y]=maxf(result[y],clampf(log(maxf(.00001,ratio))*.56,-1.,1.));max_ratio=maxf(max_ratio,ratio)
	return {"bands":result,"gas_ml":gas_ml,"supersaturation":max_ratio,"dominant":dominant}
