extends PanelContainer
## One compact inspector, independent of the solver and pointer. The shell sets
## snapshots at a bounded cadence; mouse and billboard positioning stay cheap.
const CATALOG=preload("res://molecule_catalog.gd")
const SUMMARY=preload("res://molecule_summary.gd")
const SUB_CODES=[8320,8321,8322,8323,8324,8325,8326,8327,8328,8329]
const SUP_CODES=[8304,185,178,179,8308,8309,8310,8311,8312,8313]
const WIDTH=284.
const ROW_HEIGHT=32.
var heading:Label
var meta:Label
var rows:VBoxContainer
var scroll:ScrollContainer
var close_button:Button
var pin_button:Button
var detail_button:Button
var entries:Dictionary={}
var phase_headers:Dictionary={}
var current_sample:Dictionary={}
var mode=0 # 0 hover, 1 frozen screen, 2 anchored world billboard
var row_count=0
var builds=0
var updates=0
var last_height=-1.
var last_width=-1.
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",LabShell.panel_style(6.))
	var c=VBoxContainer.new();c.mouse_filter=Control.MOUSE_FILTER_IGNORE;c.add_theme_constant_override("separation",3);add_child(c)
	var top=HBoxContainer.new();top.mouse_filter=Control.MOUSE_FILTER_IGNORE;top.add_theme_constant_override("separation",2);c.add_child(top)
	heading=tip_label(top,13,Color("bdd9e4"));heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	# Short independent header controls never alter row layout when pinning.
	pin_button=header_button(top,"","Attach to object",func():LabShell.toggle_world_inspector())
	var pin_img=Image.new();pin_img.load_svg_from_string('<svg width="16" height="16" viewBox="0 0 16 16" xmlns="http://www.w3.org/2000/svg"><path d="M6 2h7v2h-1v4l2 2H8l-1 1-3 3 3-4H3l2-2V4H4V2z" fill="#b8dce8"/></svg>');pin_button.icon=ImageTexture.create_from_image(pin_img)
	detail_button=header_button(top,"...","Full structural details",func():LabShell.open_touch_details())
	close_button=header_button(top,char(215),"Close",func():LabShell.hide_touch_summary())
	meta=tip_label(c,10,Color("a9c6d5"));meta.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;meta.max_lines_visible=2;meta.clip_text=false
	scroll=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO;scroll.mouse_filter=Control.MOUSE_FILTER_IGNORE;c.add_child(scroll)
	rows=VBoxContainer.new();rows.mouse_filter=Control.MOUSE_FILTER_IGNORE;rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;rows.add_theme_constant_override("separation",1);scroll.add_child(rows)
	set_mode(0)
	hide()
func header_button(parent:Control,caption:String,hint:String,action:Callable)->Button:
	var b=Button.new();b.text=caption;b.tooltip_text=hint;b.flat=true;b.focus_mode=Control.FOCUS_NONE;b.custom_minimum_size=Vector2(24,22);b.add_theme_font_size_override("font_size",14);b.pressed.connect(action);parent.add_child(b);return b
func set_touch_mode(_on:bool):
	# Touch uses the same inspector and layout, with an explicit tap to freeze.
	pass
func set_mode(value:int):
	mode=value
	var active=mode>0
	mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	if scroll==null:return
	scroll.mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	for b in [pin_button,detail_button,close_button]:
		# Retain blank width in hover mode, so freezing never shifts the card.
		b.modulate.a=1. if active else 0.
		b.mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
		b.disabled=not active
	pin_button.self_modulate=Color("80c5df") if mode==2 else Color.WHITE
	pin_button.tooltip_text="Detach from object" if mode==2 else "Attach to object"
	if mode!=2:scale=Vector2.ONE
	for e in entries.values():e["formula"].mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
func tip_label(parent:Control,font:int,tint:Color)->Label:
	var l=Label.new();l.add_theme_font_size_override("font_size",font);l.add_theme_color_override("font_color",tint);l.mouse_filter=Control.MOUSE_FILTER_IGNORE;l.clip_text=true;l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.autowrap_mode=TextServer.AUTOWRAP_OFF;parent.add_child(l);return l
static func formula_for(key:String)->String:
	var catalog_key={"Argon (atomic gas)":"Argon","Water vapor":"Water"}.get(key,key)
	var entry=CATALOG.info(catalog_key)
	# The catalog lacks the representative indicator entry. Silicone oil is a
	# polydisperse polymer, so use its repeat-unit notation rather than inventing a formula.
	if key in ["Bromothymol blue","BTB (indicator)"]:entry={"formula":"C27H28Br2O5S","charge":0}
	if key=="Silicone oil":return "[Si(CH"+char(8323)+")"+char(8322)+"O]n"
	var conventional={"Sodium hydroxide":"NaOH","Sodium chloride":"NaCl","Hydroxide":"OH-","Ammonia":"NH3","Ammonium":"NH4+","Sulfate":"SO4-2","Bicarbonate":"HCO3-","Carbonate":"CO3-2","Sulfuric acid":"H2SO4","Hydrochloric acid":"HCl"}
	var raw=str(conventional.get(key,entry.get("formula","")))
	if raw.is_empty():return char(8212)
	var charge=int(entry.get("charge",0))
	# RDKit writes charge suffix as -2, +, etc.; composition digits are lower.
	if charge!=0:
		var end=raw.rfind("+" if charge>0 else "-")
		if end>=0:raw=raw.substr(0,end)
	var out=""
	for ch in raw:
		var i="0123456789".find(ch)
		out+=char(SUB_CODES[i]) if i>=0 else ch
	if abs(charge)>1:
		for ch in str(abs(charge)):out+=char(SUP_CODES[int(ch)])
	if charge!=0:out+=char(8314) if charge>0 else char(8315)
	return out
func set_text(l:Label,value:String):
	if l.text!=value:l.text=value
func create_row(key:String)->Dictionary:
	var row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.custom_minimum_size.y=ROW_HEIGHT;row.add_theme_constant_override("separation",8);rows.add_child(row)
	var formula=tip_label(row,14,Color("b8dce8"));formula.custom_minimum_size.x=96.;formula.text=formula_for(key);formula.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;formula.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;formula.mouse_filter=Control.MOUSE_FILTER_STOP if mode>0 else Control.MOUSE_FILTER_IGNORE
	var info=CATALOG.info(key)
	formula.tooltip_text=key+("\nFormula: "+str(info.get("formula","")) if not info.is_empty() else "\nFormula unavailable")
	var col=VBoxContainer.new();col.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.size_flags_horizontal=Control.SIZE_EXPAND_FILL;col.add_theme_constant_override("separation",0);row.add_child(col)
	var name=tip_label(col,12,Color("e1edf0"));var qty=tip_label(col,11,Color("a9c6d5"));builds+=1
	return {"row":row,"formula":formula,"name":name,"qty":qty}
func set_sample(s:Dictionary):
	updates+=1;current_sample=s
	var names=s.get("names",[]);var ids=s.get("keys",names);var amounts=s.get("amounts",[]);var directions=s.get("directions",[])
	var groups=SUMMARY.groups(s);var needed={};var needed_phases={};var order=0;row_count=0
	var basis=str(s.get("basis","Model equivalents"))
	for g in groups:
		var phase=int(g["phase"]);needed_phases[phase]=true
		if not phase_headers.has(phase):
			phase_headers[phase]=tip_label(rows,11,Color("80c5df"))
		var title:Label=phase_headers[phase]
		set_text(title,SUMMARY.phase_name(phase)+" | "+SUMMARY.amount(g["total"],basis))
		if title.get_index()!=order:rows.move_child(title,order)
		order+=1
		for i in g["ids"]:
			var substance=str(ids[i]);var direction=str(directions[i]) if i<directions.size() else ""
			var identity=str(phase)+"|"+substance+"|"+direction+"|"+str(names[i])
			# A condenser can report the same named species on several links.
			var unique=identity;var occurrence=2
			while needed.has(unique):unique=identity+"|"+str(occurrence);occurrence+=1
			needed[unique]=true
			if not entries.has(unique):entries[unique]=create_row(substance)
			var e=entries[unique]
			set_text(e["name"],SUMMARY.display_name(s,i));e["name"].tooltip_text=e["name"].text
			set_text(e["qty"],SUMMARY.amount(float(amounts[i]),basis)+" "+char(183)+" "+SUMMARY.share(float(amounts[i]),float(g["total"])))
			if e["row"].get_index()!=order:rows.move_child(e["row"],order)
			order+=1;row_count+=1
	for k in entries.keys():
		if not needed.has(k):rows.remove_child(entries[k]["row"]);entries[k]["row"].queue_free();entries.erase(k)
	for k in phase_headers.keys():
		if not needed_phases.has(k):rows.remove_child(phase_headers[k]);phase_headers[k].queue_free();phase_headers.erase(k)
	var title_text=str(s.get("title","Sample"))
	if groups.is_empty():title_text+=(" | no flow" if s.get("basis","")=="mmol/s" else " | empty")
	set_text(heading,title_text)
	var description=SUMMARY.meta(s)
	if description.is_empty():description=basis
	if not groups.is_empty() and not s.has("summary"):description+=" | "+("phase share" if s.has("phases") else "share")
	set_text(meta,description)
	fit_card(get_viewport().get_visible_rect().size);show()
func fit_card(dims:Vector2):
	var width=minf(WIDTH,maxf(220.,dims.x-16.))
	var limit=maxf(52.,minf(dims.y*.57,dims.y-126.))
	var height=minf(limit,row_count*ROW_HEIGHT+phase_headers.size()*18.+maxi(0,row_count+phase_headers.size()-1))
	if width==last_width and height==last_height:return
	last_width=width;last_height=height
	custom_minimum_size.x=width;scroll.custom_minimum_size.y=height;scroll.visible=row_count>0
	size=Vector2(width,0.)
func position_near(point:Vector2,dims:Vector2,previous:Rect2=Rect2()):
	fit_card(dims)
	var extent=Vector2(maxf(size.x,custom_minimum_size.x),maxf(size.y,20.));var p=point+Vector2(12.,12.)
	if previous.size.x>0.:p=Vector2(previous.position.x,previous.end.y+4.)
	if p.x+extent.x>dims.x-8.:p.x=point.x-extent.x-12.
	if p.y+extent.y>dims.y-8.:p.y=(previous.position.y if previous.size.x>0. else point.y)-extent.y-8.
	position=Vector2(clampf(p.x,8.,maxf(8.,dims.x-extent.x-8.)),clampf(p.y,60.,maxf(60.,dims.y-extent.y-8.)))
func position_pinned(dims:Vector2):
	fit_card(dims)
	var extent=Vector2(maxf(size.x,custom_minimum_size.x),maxf(size.y,20.))
	position=Vector2(maxf(8.,dims.x-extent.x-8.),maxf(68.,dims.y-extent.y-62.))
func position_world(point:Vector2,pixels_per_unit:float):
	# Perspective-projected billboard: one real GUI surface, no render-to-texture,
	# naturally changes scale and screen position as camera approaches or orbits.
	var dims=get_viewport().get_visible_rect().size
	# Avoid inaccessible close/pin controls when a nearby vessel is enlarged.
	# Keep the world projection whenever the card fits; clamp only at the HUD edge.
	var cap=maxf(.35,minf(1.9,minf((dims.x-16.)/maxf(1.,size.x),(dims.y-124.)/maxf(1.,size.y))))
	var factor=clampf(pixels_per_unit/82.,.35,cap)
	scale=Vector2.ONE*factor
	var extent=size*factor;var wanted=point+Vector2(12.,-extent.y*.5)
	position=Vector2(clampf(wanted.x,8.,maxf(8.,dims.x-extent.x-8.)),clampf(wanted.y,114.,maxf(114.,dims.y-extent.y-8.)))
