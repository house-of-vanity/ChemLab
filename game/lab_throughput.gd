extends Control
## Lightweight screen-space labels. All rates are last accepted model-time
## species transfers, not concentrations, pump targets or wall-clock rates.
const CAT=preload("res://molecule_catalog.gd")
const EPS=1e-12
var cards:Dictionary={}
var anchors:Dictionary={}
var priorities:Dictionary={}
var font_sizes:Dictionary={}
const FLOW_IN=Color("a9dfbd")
const FLOW_OUT=Color("f1a6a4")
const MUTED=Color("bbccd4")
var compact=false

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

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func card(key:String,priority:int,segments:Array,point:Vector3)->void:
	anchors[key]=point;priorities[key]=priority
	if not cards.has(key):
		var row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation",7)
		add_child(row);cards[key]=row
	var row:HBoxContainer=cards[key]
	while row.get_child_count()>segments.size():
		var old=row.get_child(row.get_child_count()-1);row.remove_child(old);old.queue_free()
	while row.get_child_count()<segments.size():
		var item=Label.new();item.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(item)
	for i in segments.size():
		var label:Label=row.get_child(i);var part:Dictionary=segments[i]
		label.add_theme_color_override("font_color",part["tint"])
		label.add_theme_color_override("font_outline_color",Color("19242d"))
		if label.text!=part["text"]:label.text=part["text"]
		var sz=int(font_sizes.get(key,11))
		label.add_theme_font_size_override("font_size",sz);label.add_theme_constant_override("outline_size",maxi(1,roundi(sz*.18)))

func card_text(key:String)->String:
	if not cards.has(key):return ""
	var out:Array[String]=[]
	for child in cards[key].get_children():out.append(child.text)
	return "  ".join(out)

func sync(camera:Camera3D,scene_nodes:Dictionary,hoses:Dictionary,links:PackedFloat32Array,valves:PackedInt32Array,samples:Array,paused:bool,selected:int,is_compact:bool)->void:
	compact=is_compact;anchors.clear();priorities.clear()
	var endpoint:Dictionary={}
	for id in scene_nodes:
		var n:Dictionary=scene_nodes[id]
		# Retain logical tag/read values for inspectors/testing, replacing only
		# the oversized floating rendering with coordinated compact screen UI.
		n["tag"].hide();n["read"].hide()
		var point:Vector3=n["root"].global_position+Vector3.UP*(float(n["height"])+.10)
		var heading=str(n["tag"].text).replace("Round flask","Flask").replace("Staged column","Column")
		var reading=str(n["read"].text)
		card("v:%d"%id,0 if id==selected else 20,[segment(heading+" · "+reading,FLOW_IN if id==selected else MUTED)],point)
		if int(n["kind"]) in [4,5]:endpoint[id]={"in":{},"out":{}}
	for i in range(0,links.size(),5):
		var index=int(i/5);var a=int(links[i]);var b=int(links[i+2]);var key="%d:%d-%d:%d"%[a,int(links[i+1]),b,int(links[i+3])]
		if not hoses.has(key) or index>=samples.size() or index>=valves.size():continue
		var h:Dictionary=hoses[key];var pts:PackedVector3Array=h["tube"].get_meta("hose_spine",PackedVector3Array())
		var route_ok=pts.size()>=3 and not bool(h["tube"].get_meta("hose_blocked",false))
		var f="%d->%d"%[a+1,b+1];var r="%d->%d"%[b+1,a+1]
		var parts=breakdown(samples[index],f,r);var opened=valves[index]!=0
		if route_ok:
			var at=pts[clampi(int(pts.size()*.38),1,pts.size()-2)]+Vector3.UP*.14
			card("h:"+key,10,pipe_segments(parts,f,r,opened,paused),at)
		if opened and not paused:
			for id in [a,b]:
				if not endpoint.has(id):continue
				for way in ["in","out"]:
					var source:Dictionary=parts["forward"] if ((id==b)==(way=="in")) else parts["reverse"]
					for species in source:add_species(endpoint[id][way],species,float(source[species]))
	for id in endpoint:
		var n:Dictionary=scene_nodes[id]
		# Column top, and the cooler jacket itself, rather than a detached panel.
		var point:Vector3=n["root"].global_position+Vector3.UP*(float(n["height"])+.36 if int(n["kind"])==5 else 2.22)
		card("p:%d"%id,8,endpoint_segments(endpoint[id],paused),point)
	for key in cards.keys():
		if not anchors.has(key):cards[key].queue_free();cards.erase(key);font_sizes.erase(key)
	layout(camera)

func layout(camera:Camera3D)->void:
	if camera==null:return
	var size_px=get_viewport_rect().size;var occupied:Array[Rect2]=[]
	# Reserve actual HUD bands. Try only nearby offsets; suppress labels that
	# cannot fit without obscuring controls rather than detaching them.
	var top=104. if compact else 56.
	occupied.append(Rect2(Vector2.ZERO,Vector2(size_px.x,top)))
	occupied.append(Rect2(Vector2(size_px.x-64.,top),Vector2(64.,minf(348.,size_px.y-top))))
	if compact:occupied.append(Rect2(Vector2(0,size_px.y-65.),Vector2(size_px.x,65.)))
	var ordered=anchors.keys();ordered.sort_custom(func(a,b):return int(priorities[a])<int(priorities[b]) if priorities[a]!=priorities[b] else str(a)<str(b))
	for key in ordered:
		var row:HBoxContainer=cards[key];var point:Vector3=anchors[key]
		row.hide()
		if camera.is_position_behind(point):continue
		var pixel=camera.unproject_position(point)
		if not Rect2(Vector2.ZERO,size_px).has_point(pixel):continue
		# Project a fixed world-height billboard glyph. Perspective zoom, FOV,
		# orientation and screen aspect all affect the label just like glassware.
		var world_h=.23 if str(key).begins_with("v:") else .20
		var scale_px=pixel.distance_to(camera.unproject_position(point+camera.global_basis.y*world_h))
		var sz=clampi(roundi(scale_px),5,24)
		if int(font_sizes.get(key,-1))!=sz:
			font_sizes[key]=sz
			row.add_theme_constant_override("separation",maxi(3,roundi(sz*.45)))
			for label in row.get_children():
				label.add_theme_font_size_override("font_size",sz)
				label.add_theme_constant_override("outline_size",maxi(1,roundi(sz*.18)))
		var extent=row.get_combined_minimum_size();row.size=extent
		var base=Vector2(pixel.x-extent.x*.5,pixel.y-extent.y-2.)
		# Local collision avoidance only, never fan cards out into a distant
		# area. If all nearby candidates are obstructed, hide until the next
		# camera move (the data remains in the normal inspector).
		var step=maxf(6.,extent.y+2.)
		var alternatives=[Vector2.ZERO,Vector2(0,-step),Vector2(0,step),Vector2(-step,-step*.5),Vector2(step,-step*.5),Vector2(0,-step*2.),Vector2(-step,step),Vector2(step,step)]
		for offset in alternatives:
			var candidate=base+offset
			var rect=Rect2(candidate,extent)
			if not Rect2(Vector2(2,2),size_px-Vector2(4,4)).encloses(rect):continue
			var hit=false
			for other in occupied:
				if rect.grow(1.).intersects(other):hit=true;break
			if hit:continue
			row.position=candidate;row.show();occupied.append(rect);break
