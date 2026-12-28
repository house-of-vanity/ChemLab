extends Node3D
## Cached, depth-tested world-space labels. All rates are last accepted model-time
## species transfers, not concentrations, pump targets or wall-clock rates.
const CAT=preload("res://molecule_catalog.gd")
const EPS=1e-12
var cards:Dictionary={}
const FONT_SIZE=24
const WORLD_PIXEL=.0058
const GAP_PX=8.
const REFRESH_MS=250
var last_refresh_ms=-1000
var last_paused=false
var last_selected=-2
var formatting_updates=0
var geometry_updates=0
var camera_basis=Basis.IDENTITY
var camera_seen=false
const FLOW_IN=Color("a9dfbd")
const FLOW_OUT=Color("f1a6a4")
const MUTED=Color("bbccd4")

static func rate(value:float)->String:
	if value<=EPS:return "0 mmol/s"
	if value<.001:
		if value<.000001:
			if value<.000000001:return "%.2f pmol/s"%(value*1e9)
			return "%.2f nmol/s"%(value*1e6)
		return "%.2f µmol/s"%(value*1000.)
	return "%.3f mmol/s"%value

static func add_species(sums:Dictionary,key:String,value:float)->void:
	if is_finite(value) and value>EPS:sums[key]=float(sums.get(key,0.))+value

static func composition(sums:Dictionary,limit:int=2)->String:
	var keys=sums.keys()
	keys.sort_custom(func(a,b):return float(sums[a])>float(sums[b]) if float(sums[a])!=float(sums[b]) else str(a)<str(b))
	var total=0.
	for key in keys:total+=float(sums[key])
	if total<=EPS:return ""
	var chips:Array[String]=[]
	for i in mini(limit,keys.size()):
		var key=str(keys[i]);var formula=str(CAT.info(key).get("formula",""))
		if formula.is_empty():formula=key if key.length()<=12 else key.left(11)+"…"
		var percent=float(sums[key])*100./total
		chips.append(formula+" "+("<1" if percent<1. else "%.0f"%percent))
	if keys.size()>limit:chips.append("+%d"%(keys.size()-limit))
	return " · ".join(chips)+" mol%"

static func total(sums:Dictionary)->float:
	var n=0.
	for x in sums.values():n+=float(x)
	return n

# Separate directional rows; the bridge supplies magnitudes of each species' net
# flux. A countercurrent gas mixture therefore shows both ways rather than
# silently losing its transport by cancelling opposite species.
static func breakdown(sample:Dictionary,forward:String,reverse:String)->Dictionary:
	var pos:Dictionary={};var neg:Dictionary={}
	var keys=sample.get("keys",[]);var amounts=sample.get("amounts",[]);var directions=sample.get("directions",[])
	for i in mini(keys.size(),mini(amounts.size(),directions.size())):
		var way=str(directions[i])
		if way==forward:add_species(pos,str(keys[i]),absf(float(amounts[i])))
		elif way==reverse:add_species(neg,str(keys[i]),absf(float(amounts[i])))
	var all=pos.duplicate()
	for key in neg:add_species(all,key,float(neg[key]))
	return {"forward":pos,"reverse":neg,"all":all}

# Each direction gets its own actual rate and shares; never cancel or combine
# opposing species. A widget is a single sequence of outlined text segments.
static func segment(text:String,tint:Color)->Dictionary:
	return {"text":text,"tint":tint}

static func flow_segment(arrow:String,sums:Dictionary,tint:Color,limit:int=2)->Dictionary:
	return segment(arrow+" "+rate(total(sums))+" · "+composition(sums,limit),tint)

static func pipe_segments(parts:Dictionary,forward:String,reverse:String,opened:bool,paused:bool)->Array:
	if not opened:return [segment("Closed",MUTED)]
	if paused:return [segment("Paused",MUTED)]
	var result:Array=[]
	var limit=1 if total(parts["forward"])>EPS and total(parts["reverse"])>EPS else 2
	if total(parts["forward"])>EPS:result.append(flow_segment(forward.replace("->",">"),parts["forward"],FLOW_IN,limit))
	if total(parts["reverse"])>EPS:result.append(flow_segment(reverse.replace("->",">"),parts["reverse"],FLOW_OUT,limit))
	if result.is_empty():result.append(segment("Idle",MUTED))
	return result

static func endpoint_segments(parts:Dictionary,paused:bool)->Array:
	if paused:return [segment("Paused",MUTED)]
	var result:Array=[]
	# Toward the equipment / away from the equipment (not spatial up/down).
	var limit=1 if total(parts["in"])>EPS and total(parts["out"])>EPS else 2
	if total(parts["in"])>EPS:result.append(flow_segment(">",parts["in"],FLOW_IN,limit))
	if total(parts["out"])>EPS:result.append(flow_segment("<",parts["out"],FLOW_OUT,limit))
	if result.is_empty():result.append(segment("Idle",MUTED))
	return result

# Decide before gathering bridge traffic or rebuilding formatted strings.
func should_sync(paused:bool,selected:int,force:bool=false)->bool:
	var now=Time.get_ticks_msec()
	if not force and paused==last_paused and selected==last_selected and now-last_refresh_ms<REFRESH_MS:return false
	last_refresh_ms=now;last_paused=paused;last_selected=selected
	return true

func make_group(key:String)->Node3D:
	var row=Node3D.new();row.name="Flow label "+key.replace(":","_");add_child(row)
	for i in 2:
		var label=Label3D.new();label.font=ThemeDB.fallback_font;label.font_size=FONT_SIZE;label.pixel_size=WORLD_PIXEL;label.shaded=false
		label.outline_size=4;label.outline_modulate=Color("19242d");label.no_depth_test=false;label.double_sided=false
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED if key.begins_with("v:") else BaseMaterial3D.BILLBOARD_DISABLED
		label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;label.hide();row.add_child(label)
	row.set_meta("count",0);row.set_meta("widths",[0.,0.]);row.set_meta("available",2.5)
	cards[key]=row;return row

func card(key:String,segments:Array)->void:
	var row:Node3D=cards.get(key)
	if not is_instance_valid(row):row=make_group(key)
	var count=segments.size();var changed=count!=int(row.get_meta("count",0));var widths:Array=row.get_meta("widths")
	for i in 2:
		var label:Label3D=row.get_child(i)
		label.visible=i<count
		if i>=count:continue
		var part:Dictionary=segments[i];var text:String=part["text"]
		if label.text!=text:
			label.text=text;formatting_updates+=1;changed=true
			widths[i]=label.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE).x
		if label.modulate!=part["tint"]:label.modulate=part["tint"]
	row.set_meta("count",count)
	if changed:row.set_meta("widths",widths);fit_group(row)

func fit_group(row:Node3D):
	var count=int(row.get_meta("count",0));var widths:Array=row.get_meta("widths")
	var width=GAP_PX*maxi(0,count-1)
	for i in count:width+=float(widths[i])
	if width<=0.:return
	# Only the physical available length limits this fixed-scale label. No
	# screen font sizing, camera projection or UI layout occurs during motion.
	var pixel_size=minf(WORLD_PIXEL,float(row.get_meta("available",2.5))/width)
	var x=-width*pixel_size*.5
	for i in count:
		var label:Label3D=row.get_child(i);var w=float(widths[i])*pixel_size
		label.pixel_size=pixel_size;label.position=Vector3(x+w*.5,0.,0.);x+=w+GAP_PX*pixel_size
	row.set_meta("world_width",width*pixel_size)

func card_text(key:String)->String:
	if not cards.has(key):return ""
	var out:Array[String]=[];var row:Node3D=cards[key]
	for i in int(row.get_meta("count",0)):out.append(row.get_child(i).text)
	return "  ".join(out)

# Choose the longest almost-straight hose span; this runs only on new tube
# geometry. Exclude mounting stubs, and keep the label on the actual hose.
static func route_anchor(pts:PackedVector3Array)->Dictionary:
	if pts.size()<3:return {}
	var distances=PackedFloat32Array();distances.resize(pts.size())
	for i in range(1,pts.size()):distances[i]=distances[i-1]+pts[i-1].distance_to(pts[i])
	var best=0.;var lo=0;var hi=1
	for i in range(1,pts.size()-2):
		for j in range(i+1,pts.size()-1):
			var chord=pts[i].distance_to(pts[j]);var length=distances[j]-distances[i]
			if chord<=best or chord<length*.965:continue
			var mid=pts[int((i+j)/2)];var segment_mid=(pts[i]+pts[j])*.5
			# Baked points are nearly equally spaced; disallow pronounced bends.
			if mid.distance_to(segment_mid)>maxf(.16,chord*.09):continue
			best=chord;lo=i;hi=j
	if best<.05:return {}
	var axis=(pts[hi]-pts[lo]).normalized();var side=Vector3.UP-axis*axis.dot(Vector3.UP)
	if side.length_squared()<.04:side=Vector3.RIGHT-axis*axis.dot(Vector3.RIGHT)
	var point=pts[int((lo+hi)/2)]+side.normalized()*.20
	return {"point":point,"axis":axis,"available":clampf(best*.92,.55,3.8)}

# Axis-facing label: baseline follows the physical span in world coordinates,
# while its normal turns toward the camera. Camera moves alone do not
# recalculate anchors or text and no 2D collision grid is involved.
func face(row:Node3D,camera:Camera3D):
	if not row.has_meta("axis") or camera==null:return
	var axis:Vector3=row.get_meta("axis");var toward=camera.global_basis.z
	if axis.dot(camera.global_basis.x)<0.:axis=-axis
	var front=toward-axis*toward.dot(axis)
	if front.length_squared()<.0001:front=Vector3.UP-axis*Vector3.UP.dot(axis)
	if front.length_squared()<.0001:front=Vector3.FORWARD-axis*Vector3.FORWARD.dot(axis)
	front=front.normalized();row.global_basis=Basis(axis,front.cross(axis).normalized(),front)

func orient(camera:Camera3D):
	if camera==null:return
	if camera_seen and camera.global_basis.is_equal_approx(camera_basis):return
	camera_seen=true;camera_basis=camera.global_basis
	for row in cards.values():face(row,camera)

func apply_anchor(row:Node3D,data:Dictionary,camera:Camera3D):
	if data.is_empty():row.hide();return
	row.global_position=data["point"];row.set_meta("available",data["available"])
	if data.has("axis"):row.set_meta("axis",data["axis"]);face(row,camera)
	fit_group(row);row.show();geometry_updates+=1

# Called after actual hose transforms or the throttled data refresh. Comparing
# mesh IDs avoids traversing baked points on unchanged geometry.
func sync_geometry(camera:Camera3D,scene_nodes:Dictionary,hoses:Dictionary):
	for key in cards:
		var row:Node3D=cards[key]
		if str(key).begins_with("h:"):
			var hose_key=str(key).substr(2)
			if not hoses.has(hose_key):row.hide();continue
			var tube:MeshInstance3D=hoses[hose_key]["tube"]
			if tube.mesh==null or bool(tube.get_meta("hose_blocked",false)):row.hide();continue
			var mesh_id=tube.mesh.get_instance_id()
			if int(row.get_meta("mesh_id",0))!=mesh_id:
				row.set_meta("mesh_id",mesh_id);apply_anchor(row,route_anchor(tube.get_meta("hose_spine",PackedVector3Array())),camera)
			continue
		var id=int(str(key).substr(2))
		if not scene_nodes.has(id):row.hide();continue
		var n:Dictionary=scene_nodes[id];var root:Node3D=n["root"];var kind=int(n["kind"])
		var transform=root.global_transform
		if row.get_meta("vessel_transform",Transform3D())==transform and int(row.get_meta("vessel_kind",-1))==kind:continue
		row.set_meta("vessel_transform",transform);row.set_meta("vessel_kind",kind)
		if str(key).begins_with("v:"):
			apply_anchor(row,{"point":root.to_global(Vector3(0,float(n["height"])+.14,0)),"available":2.7},camera)
		else:
			var point=Vector3(0,3.65,.50) if kind==5 else Vector3(0,2.10,.42)
			var axis=Vector3.RIGHT if kind==5 else Vector3(1.,-.13,0.).normalized()
			apply_anchor(row,{"point":root.to_global(point),"axis":(transform.basis*axis).normalized(),"available":1.8 if kind==5 else 2.25},camera)

func sync(camera:Camera3D,scene_nodes:Dictionary,hoses:Dictionary,links:PackedFloat32Array,valves:PackedInt32Array,samples:Array,paused:bool,selected:int,_is_compact:bool)->void:
	var keep:Dictionary={};var endpoint:Dictionary={}
	for id in scene_nodes:
		var n:Dictionary=scene_nodes[id]
		# Keep original text for inspectors/tests but render one small world label.
		n["tag"].hide();n["read"].hide()
		var heading=str(n["tag"].text).replace("Round flask","Flask").replace("Staged column","Column")
		var reading=str(n["read"].text)
		var key="v:%d"%id;keep[key]=true
		card(key,[segment(heading+" / "+reading,FLOW_IN if id==selected else MUTED)])
		if int(n["kind"]) in [4,5]:endpoint[id]={"in":{},"out":{}}
	for i in range(0,links.size(),5):
		var index=int(i/5);var a=int(links[i]);var b=int(links[i+2]);var key="%d:%d-%d:%d"%[a,int(links[i+1]),b,int(links[i+3])]
		if not hoses.has(key) or index>=samples.size() or index>=valves.size():continue
		var f="%d->%d"%[a+1,b+1];var r="%d->%d"%[b+1,a+1]
		var parts=breakdown(samples[index],f,r);var opened=valves[index]!=0
		keep["h:"+key]=true;card("h:"+key,pipe_segments(parts,f,r,opened,paused))
		if opened and not paused:
			for id in [a,b]:
				if not endpoint.has(id):continue
				for way in ["in","out"]:
					var source:Dictionary=parts["forward"] if ((id==b)==(way=="in")) else parts["reverse"]
					for species in source:add_species(endpoint[id][way],species,float(source[species]))
	for id in endpoint:
		var key="p:%d"%id;keep[key]=true;card(key,endpoint_segments(endpoint[id],paused))
	for key in cards.keys():
		if not keep.has(key):cards[key].queue_free();cards.erase(key)
	sync_geometry(camera,scene_nodes,hoses)
