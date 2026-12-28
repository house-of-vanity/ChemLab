extends Control
## Lightweight screen-space labels. All rates are last accepted model-time
## species transfers, not concentrations, pump targets or wall-clock rates.
const CAT=preload("res://molecule_catalog.gd")
const EPS=1e-12
var cards:Dictionary={}
var anchors:Dictionary={}
var priorities:Dictionary={}
var leaders:Array=[]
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

static func composition(sums:Dictionary)->String:
	var keys=sums.keys()
	keys.sort_custom(func(a,b):return float(sums[a])>float(sums[b]) if float(sums[a])!=float(sums[b]) else str(a)<str(b))
	var total=0.
	for key in keys:total+=float(sums[key])
	if total<=EPS:return ""
	var chips:Array[String]=[]
	for i in mini(2,keys.size()):
		var key=str(keys[i]);var formula=str(CAT.info(key).get("formula",""))
		if formula.is_empty():formula=key if key.length()<=12 else key.left(11)+"…"
		var percent=float(sums[key])*100./total
		chips.append(formula+" "+("<1" if percent<1. else "%.0f"%percent))
	if keys.size()>2:chips.append("+%d"%(keys.size()-2))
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

static func pipe_text(parts:Dictionary,forward:String,reverse:String,opened:bool,paused:bool)->String:
	if not opened:return "Closed · 0 mmol/s"
	if paused:return "Paused"
	var sum=total(parts["all"])
	if sum<=EPS:return "Idle · 0 mmol/s"
	var way=(forward.replace("->",">") if total(parts["forward"])>EPS else reverse.replace("->",">"))
	if total(parts["forward"])>EPS and total(parts["reverse"])>EPS:way="<>"
	return way+" · "+rate(sum)+" Σ|net|"+"\n"+composition(parts["all"])

static func endpoint_line(title:String,sums:Dictionary)->String:
	var q=total(sums)
	return title+" "+rate(q)+( " · "+composition(sums) if q>EPS else "")

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func card(key:String,accent:bool,priority:int,text:String,point:Vector3)->void:
	anchors[key]=point;priorities[key]=priority
	if not cards.has(key):
		var panel=PanelContainer.new();panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var style=StyleBoxFlat.new();style.bg_color=Color(.045,.075,.093,.88);style.corner_radius_top_left=5;style.corner_radius_top_right=5;style.corner_radius_bottom_left=5;style.corner_radius_bottom_right=5
		style.content_margin_left=6.;style.content_margin_right=6.;style.content_margin_top=3.;style.content_margin_bottom=3.
		style.border_width_left=1;style.border_width_right=1;style.border_width_top=1;style.border_width_bottom=1;style.border_color=Color(.36,.55,.63,.40)
		panel.add_theme_stylebox_override("panel",style);add_child(panel)
		var label=Label.new();label.mouse_filter=Control.MOUSE_FILTER_IGNORE;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;panel.add_child(label);cards[key]=panel
	var panel:PanelContainer=cards[key];var label:Label=panel.get_child(0)
	label.add_theme_font_size_override("font_size",10 if compact else 13)
	label.add_theme_color_override("font_color",Color("9de0c9") if accent else Color("c4d5dd"))
	if label.text!=text:label.text=text
	panel.size=panel.get_combined_minimum_size()

func sync(camera:Camera3D,scene_nodes:Dictionary,hoses:Dictionary,links:PackedFloat32Array,valves:PackedInt32Array,samples:Array,paused:bool,selected:int,is_compact:bool)->void:
	compact=is_compact;anchors.clear();priorities.clear()
	var endpoint:Dictionary={}
	for id in scene_nodes:
		var n:Dictionary=scene_nodes[id]
		# Retain logical tag/read values for inspectors/testing, replacing only
		# the oversized floating rendering with coordinated compact screen UI.
		n["tag"].hide();n["read"].hide()
		var point:Vector3=n["root"].global_position+Vector3.UP*(float(n["height"])+.25)
		var heading=str(n["tag"].text).replace("Round flask","Flask").replace("Staged column","Column")
		var reading=str(n["read"].text)
		card("v:%d"%id,id==selected,0 if id==selected else 20,heading+("\n" if compact else " · ")+reading,point)
		if int(n["kind"]) in [4,5]:endpoint[id]={"in":{},"out":{}}
	for i in range(0,links.size(),5):
		var index=int(i/5);var a=int(links[i]);var b=int(links[i+2]);var key="%d:%d-%d:%d"%[a,int(links[i+1]),b,int(links[i+3])]
		if not hoses.has(key) or index>=samples.size() or index>=valves.size():continue
		var h:Dictionary=hoses[key];var pts:PackedVector3Array=h["tube"].get_meta("hose_spine",PackedVector3Array())
		var route_ok=pts.size()>=3 and not bool(h["tube"].get_meta("hose_blocked",false))
		var f="%d->%d"%[a+1,b+1];var r="%d->%d"%[b+1,a+1]
		var parts=breakdown(samples[index],f,r);var opened=valves[index]!=0
		if route_ok:
			var at=pts[clampi(int(pts.size()*.33),1,pts.size()-2)]+Vector3.UP*.13
			card("h:"+key,false,10,pipe_text(parts,f,r,opened,paused),at)
		if opened and not paused:
			for id in [a,b]:
				if not endpoint.has(id):continue
				for way in ["in","out"]:
					var source:Dictionary=parts["forward"] if ((id==b)==(way=="in")) else parts["reverse"]
					for species in source:add_species(endpoint[id][way],species,float(source[species]))
	for id in endpoint:
		var n:Dictionary=scene_nodes[id];var point:Vector3=n["root"].global_position+Vector3.UP*(float(n["height"])*.66)
		var lines="Paused" if paused else endpoint_line("IN",endpoint[id]["in"])+"\n"+endpoint_line("OUT",endpoint[id]["out"])
		card("p:%d"%id,false,8,lines,point)
	for key in cards.keys():
		if not anchors.has(key):cards[key].queue_free();cards.erase(key)
	layout(camera)

func layout(camera:Camera3D)->void:
	if camera==null:return
	var size_px=get_viewport_rect().size;var occupied:Array[Rect2]=[];leaders.clear()
	# The touch HUD must remain visible and interactive. A portrait overview
	# has free vertical space: favor cards outside the apparatus silhouette,
	# retaining a leader to the measured link rather than obscuring glass.
	var portrait=compact and size_px.x<size_px.y
	if portrait:
		occupied.append(Rect2(Vector2(size_px.x-64.,104.),Vector2(64.,348.)))
		occupied.append(Rect2(Vector2.ZERO,Vector2(size_px.x,105.)))
		occupied.append(Rect2(Vector2(0,size_px.y-118.),Vector2(size_px.x,118.)))
		var silhouette=Rect2();var visible_vessels=0
		for key in anchors:
			if not str(key).begins_with("v:"):continue
			var point:Vector3=anchors[key]
			if camera.is_position_behind(point):continue
			var high=camera.unproject_position(point);var low=camera.unproject_position(point-Vector3.UP*2.7)
			if not Rect2(Vector2.ZERO,size_px).has_point(high):continue
			var box=Rect2(high,Vector2.ZERO).expand(low).grow(14.)
			silhouette=box if visible_vessels==0 else silhouette.merge(box)
			visible_vessels+=1
		if visible_vessels>=4 and silhouette.size.y<size_px.y*.35:
			occupied.append(silhouette)
	var ordered=anchors.keys();ordered.sort_custom(func(a,b):return int(priorities[a])<int(priorities[b]) if priorities[a]!=priorities[b] else str(a)<str(b))
	for key in ordered:
		var panel:PanelContainer=cards[key];var point:Vector3=anchors[key]
		panel.hide()
		if camera.is_position_behind(point):continue
		var pixel=camera.unproject_position(point)
		if not Rect2(Vector2.ZERO,size_px).has_point(pixel):continue
		var extent=panel.get_combined_minimum_size();panel.size=extent
		var base=Vector2(pixel.x-extent.x*.5,pixel.y-extent.y-8.)
		var alternatives=[Vector2.ZERO,Vector2(0,-extent.y-5),Vector2(-extent.x*.60,-extent.y*.6),Vector2(extent.x*.60,-extent.y*.6),Vector2(0,extent.y+16),Vector2(-extent.x-4,0),Vector2(extent.x+4,0),Vector2(0,-2.*extent.y-10),Vector2(0,2.*extent.y+18),Vector2(-extent.x*.65,extent.y+14),Vector2(extent.x*.65,extent.y+14),Vector2(-extent.x*.65,-2.*extent.y-8),Vector2(extent.x*.65,-2.*extent.y-8)]
		if portrait:
			for i in range(3,8):
				var dy=(extent.y+6.)*float(i)
				alternatives.append(Vector2(0,-dy));alternatives.append(Vector2(0,dy))
				alternatives.append(Vector2(-extent.x*.55,-dy));alternatives.append(Vector2(extent.x*.55,-dy))
				alternatives.append(Vector2(-extent.x*.55,dy));alternatives.append(Vector2(extent.x*.55,dy))
		for offset in alternatives:
			var candidate=base+offset
			candidate.x=clampf(candidate.x,4.,maxf(4.,size_px.x-extent.x-4.));candidate.y=clampf(candidate.y,52.,maxf(52.,size_px.y-extent.y-45.))
			var rect=Rect2(candidate,extent);var hit=false
			for other in occupied:
				if rect.grow(3).intersects(other):hit=true;break
			if hit:continue
			panel.position=candidate;panel.show();occupied.append(rect)
			var edge=Vector2(clampf(pixel.x,rect.position.x,rect.end.x),clampf(pixel.y,rect.position.y,rect.end.y))
			if edge.distance_to(pixel)>12.:leaders.append([pixel,edge])
			break
	queue_redraw()

func _draw()->void:
	for line in leaders:draw_line(line[0],line[1],Color(.5,.75,.80,.36),1.,true)
