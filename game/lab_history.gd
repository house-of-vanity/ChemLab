extends RefCounted
## Ephemeral bounded observation history. Every point is a solver snapshot,
## never an inferred concentration, interpolation, or reconstructed rate.
const MAX_POINTS=120
const MAX_SERIES=4096
const WALL_MS=250
const MODEL_INTERVAL=.5
var groups:Dictionary={}
var last_time=-INF
var last_wall=-100000
var series_count=0
var revision=0

static func key(direction:String,phase:int,species:String)->String:
	return direction+"|"+str(phase)+"|"+species
static func inventory(row:Dictionary)->Dictionary:
	var values={};var keys=row.get("keys",[]);var phases=row.get("phases",[]);var amounts=row.get("amounts",[])
	for i in mini(keys.size(),mini(phases.size(),amounts.size())):
		var q=float(amounts[i]);var k=key("I",int(phases[i]),str(keys[i]))
		if is_finite(q) and q>=0.:values[k]=float(values.get(k,0.))+q
	var t=float(row.get("temperature",NAN))
	if is_finite(t):values["T"]=t
	return values
static func rates(entries:Array)->Dictionary:
	var values={}
	for e in entries:
		var k=key(str(e["direction"]),int(e["phase"]),str(e["key"]));var q=float(e["q"])
		if is_finite(q) and q>=0.:values[k]=float(values.get(k,0.))+q
	return values
func reset():
	groups.clear();series_count=0;last_time=-INF;last_wall=-100000;revision+=1
func begin(time:float,wall:int,force:bool=false)->bool:
	if time<last_time:reset()
	if not force and (wall-last_wall<WALL_MS or time-last_time<MODEL_INTERVAL):return false
	last_time=time;last_wall=wall;revision+=1;return true
func record(group:String,values:Dictionary,complete:bool):
	if not groups.has(group):groups[group]={}
	var tracks:Dictionary=groups[group]
	# Missing species are zeros ONLY in a complete snapshot of their group;
	# absent unknowable flux is a gap, never fictitious zero.
	for k in tracks:
		if not values.has(k):
			if k=="T":append_point(tracks,k,NAN)
			else:append_point(tracks,k,0. if complete else NAN)
	for k in values:
		if not tracks.has(k):
			if series_count>=MAX_SERIES:continue
			tracks[k]=PackedVector2Array();series_count+=1
		append_point(tracks,k,float(values[k]))
func append_point(tracks:Dictionary,k:String,value:float):
	var points:PackedVector2Array=tracks[k]
	var point=Vector2(last_time,value)
	if not points.is_empty() and points[-1].x==point.x:points[-1]=point
	else:
		if points.size()>=MAX_POINTS:points.remove_at(0)
		points.append(point)
	tracks[k]=points
func prune(active:Dictionary):
	for group in groups.keys():
		if not active.has(group):
			series_count-=groups[group].size();groups.erase(group)
func view(group:String)->Dictionary:
	return groups.get(group,{})
