extends Node3D
## Cached, depth-tested world-space labels. All rates are last accepted model-time
## species transfers, not concentrations, pump targets or wall-clock rates.
const SCI=preload("res://lab_scientific_display.gd")
const BADGE=preload("res://lab_world_badge.gd")
const CAT=preload("res://molecule_catalog.gd")
const EPS=1e-12
var cards:Dictionary={}
const FONT_SIZE=BADGE.FONT_SIZE
const WORLD_PIXEL=BADGE.WORLD_PIXEL
const GAP=.09
const MINI_PIXEL=.0052
const MINI_MAX_PX=14.
const MINI_MIN_PX=5.5
const MINI_GAP=.025
const REFRESH_MS=250
var last_refresh_ms=-1000
var last_paused=false
var last_selected=-2
var formatting_updates=0
var geometry_updates=0
var camera_basis=Basis.IDENTITY
var camera_seen=false
var camera_position=Vector3.ZERO
var camera_view=Vector2.ZERO
var anchor_nodes:Dictionary={}
var anchor_hoses:Dictionary={}
const FLOW_IN=Color("a9dfbd")
const FLOW_OUT=Color("f1a6a4")
const MUTED=Color("bbccd4")

static func rate(value:float)->String:
	return SCI.molar_rate(value)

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

# Compact SI-prefix rate marker: the full mol/s units, per-species rates and
# shares remain in the standard flow hover/press inspector. The mini tag
# never implies a different physical magnitude or cancels opposite directions.
static func tiny_rate(mmol_s:float)->String:
	var q=mmol_s;var prefix="m"
	if q<1e-9:q*=1e9;prefix="p"
	elif q<1e-6:q*=1e6;prefix="n"
	elif q<.001:q*=1000.;prefix=SCI.glyph("µ","u")
	elif q>=1000.:q/=1000.;prefix="mol"
	var digits=0 if q>=100. else (1 if q>=1. else (2 if q>=.01 else 3))
	return SCI.fixed(q,digits)+prefix
static func top_formula(sums:Dictionary)->String:
	var best="";var value=-1.
	for key in sums:
		var q=float(sums[key])
		if q>value or (q==value and str(key)<best):best=str(key);value=q
	var formula=str(CAT.info(best).get("formula",best))
	if formula.is_empty():formula=best
	return formula if formula.length()<=8 else formula.left(7)+"."
static func flow_segment(arrow:String,sums:Dictionary,tint:Color,_limit:int=1)->Dictionary:
	return {"text":arrow+" "+top_formula(sums)+" "+tiny_rate(total(sums)),"tint":tint,"active":true}

static func pipe_segments(parts:Dictionary,forward:String,reverse:String,opened:bool,paused:bool)->Array:
	if not opened:return [segment("Closed",MUTED)]
	if paused:return [segment("Paused",MUTED)]
	var result:Array=[]
	var limit=1
	if total(parts["forward"])>EPS:result.append(flow_segment(forward.replace("->",">"),parts["forward"],FLOW_IN,limit))
	if total(parts["reverse"])>EPS:result.append(flow_segment(reverse.replace("->",">"),parts["reverse"],FLOW_OUT,limit))
	if result.is_empty():result.append(segment("Idle",MUTED))
	return result

static func endpoint_segments(parts:Dictionary,paused:bool)->Array:
	if paused:return [segment("Paused",MUTED)]
	var result:Array=[]
	# Toward the equipment / away from the equipment (not spatial up/down).
	var limit=1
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
	var mini=key.begins_with("h:") or key.begins_with("p:");row.set_meta("mini",mini);row.set_meta("valve_badge",key.begins_with("q:"));row.set_meta("anchor_valid",false);row.set_meta("mini_active",false)
	for i in 2:
		var label=Label3D.new();BADGE.style_label(label);label.hide();row.add_child(label)
		if mini or row.get_meta("valve_badge",false):label.pixel_size=MINI_PIXEL;label.outline_size=3
	if not mini:row.set_meta("plate",BADGE.make_plate(row))
	row.set_meta("count",0);row.set_meta("extents",[Vector2.ZERO,Vector2.ZERO]);row.set_meta("available",2.5)
	cards[key]=row;return row

func card(key:String,segments:Array)->void:
	var row:Node3D=cards.get(key)
	if not is_instance_valid(row):row=make_group(key)
	var count=segments.size();var changed=count!=int(row.get_meta("count",0));var extents:Array=row.get_meta("extents")
	for i in 2:
		var label:Label3D=row.get_child(i)
		label.visible=i<count
		if i>=count:continue
		var part:Dictionary=segments[i];var text:String=part["text"]
		if label.text!=text:
			label.text=text;formatting_updates+=1;changed=true
			extents[i]=BADGE.text_extent(text,label.font)
			if row.get_meta("mini",false) or row.get_meta("valve_badge",false):extents[i]*=MINI_PIXEL/WORLD_PIXEL
		if label.modulate!=part["tint"]:label.modulate=part["tint"]
	row.set_meta("count",count)
	if row.get_meta("valve_badge",false) and count>0:
		var plate:MeshInstance3D=row.get_meta("plate");plate.material_override=BADGE.valve_material(str(segments[0]["text"]))
	if row.get_meta("mini",false):
		row.set_meta("mini_active",count>0 and segments[0].get("active",false));update_mini_visibility(row)
	if changed:row.set_meta("extents",extents);fit_group(row)

func fit_group(row:Node3D):
	var count=int(row.get_meta("count",0));var extents:Array=row.get_meta("extents")
	if row.get_meta("mini",false):
		# Opposing species get separate, stacked one-line color tags; no plate.
		var width=0.;var height=MINI_GAP*maxi(0,count-1)
		for i in count:width=maxf(width,extents[i].x);height+=extents[i].y
		var y=height*.5
		for i in count:
			row.get_child(i).position=Vector3(0.,y-extents[i].y*.5,0.);y-=extents[i].y+MINI_GAP
		row.set_meta("world_width",width);row.set_meta("world_height",height);return
	var width=GAP*maxi(0,count-1);var height=0.
	for i in count:width+=extents[i].x;height=maxf(height,extents[i].y)
	if width<=0.:return
	# Never squeeze the text into the tiny physical length of a short hose.
	# A compact two-line badge can overhang the span while staying readable.
	var x=-width*.5
	for i in count:
		var label:Label3D=row.get_child(i);var w:float=extents[i].x
		label.position=Vector3(x+w*.5,0.,0.);x+=w+GAP
	if row.get_meta("valve_badge",false):
		var plate:MeshInstance3D=row.get_meta("plate");plate.scale=Vector3(width+.06,height+.04,1.)
	else:BADGE.fit_plate(row.get_meta("plate"),width,height)
	row.set_meta("world_width",width)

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
	var point=pts[clampi(int(lerpf(float(lo),float(hi),.28)),1,pts.size()-2)]+side.normalized()*.28
	return {"point":point,"axis":axis,"available":clampf(best*.92,.55,3.8)}

# Axis-facing label: baseline follows the physical span in world coordinates,
# while its normal turns toward the camera. Camera moves alone do not
# recalculate anchors or text and no 2D collision grid is involved.
func face(row:Node3D,camera:Camera3D):
	if camera==null:return
	if not row.has_meta("axis"):
		row.global_basis=camera.global_basis
	else:
		var axis:Vector3=row.get_meta("axis");var toward=camera.global_basis.z
		# A short vertical or end-on span would turn the sign nearly edge-on.
		# Keep its physical anchor, but use a readable horizontal sign there.
		if absf(axis.dot(camera.global_basis.x))<.35:row.global_basis=camera.global_basis
		else:
			if axis.dot(camera.global_basis.x)<0.:axis=-axis
			var front=(toward-axis*toward.dot(axis)).normalized()
			row.global_basis=Basis(axis,front.cross(axis).normalized(),front)
	if not row.get_meta("mini",false) and not row.get_meta("valve_badge",false):BADGE.scale_to_camera(row,camera);return
	var depth=-(camera.global_transform.affine_inverse()*row.global_position).z
	var projected=FONT_SIZE*MINI_PIXEL*camera.get_viewport().get_visible_rect().size.y/maxf(.001,depth*2.*tan(deg_to_rad(camera.fov)*.5)) if depth>.05 else 0.
	row.set_meta("projected",projected)
	row.scale=Vector3.ONE*minf(1.,MINI_MAX_PX/maxf(.001,projected))
	if row.get_meta("mini",false):update_mini_visibility(row)

func update_mini_visibility(row:Node3D):
	row.visible=bool(row.get_meta("anchor_valid",false)) and bool(row.get_meta("mini_active",false)) and float(row.get_meta("projected",0.))>=MINI_MIN_PX

# Only the existing inspector's throttled hover/press path calls this. No
# screen card placement, collision sorting or per-frame projected rectangles.
func pick_mini(camera:Camera3D,point:Vector2,touch=false)->String:
	var best="";var distance=INF
	for key in cards:
		var row:Node3D=cards[key]
		if not row.get_meta("mini",false) or not row.visible or camera.is_position_behind(row.global_position):continue
		var center=camera.unproject_position(row.global_position)
		var rx=camera.unproject_position(row.global_position+row.global_basis.x*float(row.get_meta("world_width",0.))*.5)-center
		var ry=camera.unproject_position(row.global_position+row.global_basis.y*float(row.get_meta("world_height",0.))*.5)-center
		var ext=rx.abs()+ry.abs()+Vector2.ONE*(7. if touch else 3.)
		if not Rect2(center-ext,ext*2.).has_point(point):continue
		var d=point.distance_squared_to(center)
		if d<distance:best=str(key);distance=d
	return best

# Try a few nearby front-facing anchors and prefer one away from the
# connected tube's first spans. No global screen sorting/collision solver.
func vessel_anchor(id:int,n:Dictionary,camera:Camera3D)->Vector3:
	var root:Node3D=n["root"]
	var front=camera.global_basis.z;front.y=0.;front=front.normalized()
	var right=camera.global_basis.x;right.y=0.;right=right.normalized()
	var base=root.global_position+Vector3.UP*(float(n["height"])+.38)+front*clampf(float(n.get("rim_radius",.5))*.75,.47,.74)
	var lines:Array=[];var tags:Array[Vector2]=[]
	for k in anchor_hoses:
		var ends=str(k).split("-")
		if ends.size()!=2:continue
		var left=int(ends[0].get_slice(":",0));var last=int(ends[1].get_slice(":",0))
		if id!=left and id!=last:continue
		var tube:MeshInstance3D=anchor_hoses[k]["tube"]
		var pts:PackedVector3Array=tube.get_meta("hose_spine",PackedVector3Array())
		if pts.size()<2:continue
		var pp:Array[Vector2]=[]
		for j in [0,2,5,8]:
			var ix=mini(j,pts.size()-1) if id==left else maxi(0,pts.size()-1-j)
			pp.append(camera.unproject_position(pts[ix]))
		lines.append(pp)
		var tag:Node3D=cards.get("h:"+str(k))
		if is_instance_valid(tag) and tag.visible:tags.append(camera.unproject_position(tag.global_position))
	var best=base;var best_score=-1.
	for offset in [0.,-.48,.48,-.8,.8]:
		var point=base+right*float(offset);var projected=camera.unproject_position(point);var gap=80.
		for line in lines:
			for j in range(1,line.size()):gap=minf(gap,projected.distance_to(Geometry2D.get_closest_point_to_segment(projected,line[j-1],line[j])))
		for tag in tags:gap=minf(gap,projected.distance_to(tag))
		var score=gap-absf(float(offset))*8.
		if score>best_score:best_score=score;best=point
	return best
func orient(camera:Camera3D):
	if camera==null:return
	var view=camera.get_viewport().get_visible_rect().size
	if camera_seen and camera.global_basis.is_equal_approx(camera_basis) and camera.global_position.is_equal_approx(camera_position) and camera_view==view:return
	camera_seen=true;camera_basis=camera.global_basis;camera_position=camera.global_position;camera_view=view
	for key in cards:
		var row:Node3D=cards[key]
		if str(key).begins_with("v:"):
			var id=int(str(key).substr(2))
			if anchor_nodes.has(id):row.global_position=vessel_anchor(id,anchor_nodes[id],camera)
		face(row,camera)

func apply_anchor(row:Node3D,data:Dictionary,camera:Camera3D):
	if data.is_empty():row.set_meta("anchor_valid",false);row.hide();return
	row.global_position=data["point"];row.set_meta("available",data["available"]);row.set_meta("anchor_valid",true)
	if data.has("axis"):row.set_meta("axis",data["axis"])
	face(row,camera)
	fit_group(row)
	if not row.get_meta("mini",false):row.show()
	geometry_updates+=1

# Called after actual hose transforms or the throttled data refresh. Comparing
# mesh IDs avoids traversing baked points on unchanged geometry.
func sync_geometry(camera:Camera3D,scene_nodes:Dictionary,hoses:Dictionary):
	anchor_nodes=scene_nodes;anchor_hoses=hoses
	for key in cards:
		var row:Node3D=cards[key]
		if str(key).begins_with("h:"):
			var hose_key=str(key).substr(2)
			if not hoses.has(hose_key):row.hide();continue
			var tube:MeshInstance3D=hoses[hose_key]["tube"]
			if tube.mesh==null or bool(tube.get_meta("hose_blocked",false)):row.set_meta("anchor_valid",false);row.hide();continue
			var mesh_id=tube.mesh.get_instance_id()
			if int(row.get_meta("mesh_id",0))!=mesh_id or not row.get_meta("anchor_valid",false):
				row.set_meta("mesh_id",mesh_id);apply_anchor(row,route_anchor(tube.get_meta("hose_spine",PackedVector3Array())),camera)
			continue
		if str(key).begins_with("q:"):
			var hose_key=str(key).substr(2)
			if not hoses.has(hose_key):row.hide();continue
			var h:Dictionary=hoses[hose_key];var valve:Dictionary=h["valve"];var root:Node3D=valve["root"]
			if bool(h["tube"].get_meta("hose_blocked",false)) or not root.visible:row.hide();continue
			var anchor:Node3D=valve.get("badge_anchor")
			var point=anchor.global_position+Vector3.UP*.30+root.global_basis.x*.14 if is_instance_valid(anchor) else root.global_position+Vector3.UP*.40
			valve["label"].hide()
			if not row.visible or not row.global_position.is_equal_approx(point):apply_anchor(row,{"point":point,"available":.70},camera)
			continue
		var id=int(str(key).substr(2))
		if not scene_nodes.has(id):row.hide();continue
		var n:Dictionary=scene_nodes[id];var root:Node3D=n["root"];var kind=int(n["kind"])
		var transform=root.global_transform
		if not str(key).begins_with("v:") and row.get_meta("vessel_transform",Transform3D())==transform and int(row.get_meta("vessel_kind",-1))==kind:continue
		row.set_meta("vessel_transform",transform);row.set_meta("vessel_kind",kind)
		if str(key).begins_with("v:"):
			var point=vessel_anchor(id,n,camera)
			if not row.get_meta("anchor_valid",false) or not row.global_position.is_equal_approx(point):apply_anchor(row,{"point":point,"available":2.7},camera)
		else:
			var point=Vector3(0,3.55,.67) if kind==5 else Vector3(0,1.94,.55)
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
		var short_read=reading.length()<=14 and (reading.ends_with(" C") or reading.ends_with(" kPa") or reading.ends_with(" mL") or reading.begins_with("pH "))
		var diagnostic=str(n.get("motion_summary",""))
		if diagnostic.is_empty():diagnostic=str(n.get("field_summary","")) if id==selected else ""
		if not diagnostic.is_empty():reading=diagnostic;short_read=true
		card(key,[segment(heading+("\n"+reading if short_read else ""),Color("d2eee9") if id==selected else Color("c4d6db"))])
		if int(n["kind"]) in [4,5]:endpoint[id]={"in":{},"out":{}}
	for i in range(0,links.size(),5):
		var index=int(i/5);var a=int(links[i]);var b=int(links[i+2]);var key="%d:%d-%d:%d"%[a,int(links[i+1]),b,int(links[i+3])]
		if not hoses.has(key) or index>=samples.size() or index>=valves.size():continue
		var f="%d->%d"%[a+1,b+1];var r="%d->%d"%[b+1,a+1]
		var parts=breakdown(samples[index],f,r);var opened=valves[index]!=0
		keep["h:"+key]=true;card("h:"+key,pipe_segments(parts,f,r,opened,paused))
		# Status and physics remain in the valve controller. Reuse its exact
		# label state (including DRAIN HELD), but draw a smaller contrast badge.
		var valve:Dictionary=hoses[key]["valve"];var state_label:Label3D=valve["label"]
		state_label.hide();var status=state_label.text
		if status.is_empty():status="OPEN" if opened else "CLOSED"
		if status=="DRAIN HELD":status="HELD"
		keep["q:"+key]=true;card("q:"+key,[segment(status,state_label.modulate)])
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
	orient(camera)
