extends PanelContainer
## Compact, phase-grouped hover. Every amount comes from a scene snapshot.
const CATALOG=preload("res://molecule_catalog.gd")
const SUMMARY=preload("res://molecule_summary.gd")
var heading:Label
var meta:Label
var rows:VBoxContainer
var key=""
var captions:Dictionary={}
var headings:Array=[]
var touch_mode=false
var actions:HBoxContainer
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",LabShell.panel_style(4.))
	var c=VBoxContainer.new();c.mouse_filter=Control.MOUSE_FILTER_IGNORE;c.add_theme_constant_override("separation",1);add_child(c)
	heading=tip_label(c,12,Color("bdd9e4"));heading.custom_minimum_size.x=250.
	meta=tip_label(c,10,Color("a9c6d5"));meta.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;meta.max_lines_visible=2;meta.clip_text=false
	rows=VBoxContainer.new();rows.mouse_filter=Control.MOUSE_FILTER_IGNORE;rows.add_theme_constant_override("separation",1);c.add_child(rows)
	actions=HBoxContainer.new();c.add_child(actions);actions.hide()
	var more=Button.new();more.text="Details";more.custom_minimum_size.y=30.;more.size_flags_horizontal=Control.SIZE_EXPAND_FILL;more.pressed.connect(LabShell.open_touch_details);actions.add_child(more)
	var close=Button.new();close.text="×";close.custom_minimum_size=Vector2(32.,30.);close.pressed.connect(LabShell.hide_touch_summary);actions.add_child(close)
	hide()
func set_touch_mode(on:bool):
	touch_mode=on
	mouse_filter=Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	if actions!=null:actions.visible=on
	key=""
func tip_label(parent:Control,font:int,tint:Color)->Label:
	var l=Label.new();l.add_theme_font_size_override("font_size",font);l.add_theme_color_override("font_color",tint);l.mouse_filter=Control.MOUSE_FILTER_IGNORE;l.clip_text=true;l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.autowrap_mode=TextServer.AUTOWRAP_OFF;parent.add_child(l);return l
func set_sample(s:Dictionary):
	var names=s.get("names",[]);var ids=s.get("keys",names);var amounts=s.get("amounts",[])
	var groups=SUMMARY.groups(s)
	var shown=[]
	for g in groups:
		var count=1 if touch_mode and not s.has("summary") else 2
		var list=g["ids"].slice(0,mini(count,g["ids"].size()))
		# Preserve a significant emitted tracer or reverse-flow species even
		# when baseline nitrogen/oxygen dominate the ordinary mole shares.
		var highlights=s.get("highlight_keys",[]);var directions=s.get("directions",[])
		for i in g["ids"]:
			if i in list:continue
			if str(ids[i]) in highlights:
				list.append(i);break
			if not list.is_empty() and i<directions.size() and list[0]<directions.size() and not str(directions[i]).is_empty() and str(directions[i])!=str(directions[list[0]]):
				list.append(i);break
		shown.append(list)
	var next_key=str(shown)+str(ids)+str(names)+str(s.get("directions",[]))
	if next_key!=key:
		key=next_key;captions.clear();headings.clear()
		for c in rows.get_children():rows.remove_child(c);c.queue_free()
		for j in groups.size():
			var g=groups[j];var l=tip_label(rows,10,Color("80c5df"));headings.append(l)
			for i in shown[j]:
				var row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",3);rows.add_child(row)
				var tex=TextureRect.new();tex.texture=CATALOG.texture(str(ids[i]));tex.custom_minimum_size=Vector2(29,20);tex.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;tex.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;tex.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(tex)
				var name=tip_label(row,11,Color("e1edf0"));name.text=SUMMARY.display_name(s,i);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				var qty=tip_label(row,10,Color("d4e5e9"));qty.custom_minimum_size.x=110.;qty.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;captions[i]=qty
			var extra=g["ids"].size()-shown[j].size()
			if extra>0 and not touch_mode:tip_label(rows,10,Color("9fb3bd")).text=("+%d more (M)"%extra)
	var basis=str(s.get("basis","Model equivalents"))
	for j in groups.size():
		var g=groups[j]
		headings[j].text=SUMMARY.phase_name(g["phase"])+" | "+SUMMARY.amount(g["total"],basis)
		if touch_mode and g["ids"].size()>shown[j].size():headings[j].text+=" | +%d"%(g["ids"].size()-shown[j].size())
		for i in shown[j]:
			captions[i].text=SUMMARY.amount(float(amounts[i]),basis)+" "+SUMMARY.share(float(amounts[i]),float(g["total"]))
	heading.text=str(s.get("title","Sample"))+("" if touch_mode else " | M: all")
	meta.text=SUMMARY.meta(s)
	if meta.text.is_empty():meta.text=basis.split(char(183))[0].strip_edges()
	if not touch_mode and not groups.is_empty() and not s.has("summary"):meta.text+=" | " + ("phase share" if s.has("phases") else "share")
	if groups.is_empty():heading.text=str(s.get("title","Sample"))+(" | no flow" if s.get("basis","")=="mmol/s" else " | empty")
	custom_minimum_size=Vector2(264.,0.);size=Vector2(264.,0.);show()
func position_near(point:Vector2,dims:Vector2,previous:Rect2=Rect2()):
	var extent=Vector2(maxf(size.x,custom_minimum_size.x),maxf(size.y,20.));var p=point+Vector2(12.,12.)
	if previous.size.x>0.:p=Vector2(previous.position.x,previous.end.y+4.)
	if p.x+extent.x>dims.x-8.:p.x=point.x-extent.x-12.
	if p.y+extent.y>dims.y-8.:p.y=(previous.position.y if previous.size.x>0. else point.y)-extent.y-8.
	position=Vector2(clampf(p.x,8.,maxf(8.,dims.x-extent.x-8.)),clampf(p.y,60.,maxf(60.,dims.y-extent.y-8.)))

func position_pinned(dims:Vector2):
	# A compact corner card, independent of touch position. The full
	# structural inspector opens on demand, not on every tap.
	reset_size()
	size=Vector2(minf(264.,dims.x-16.),0.)
	var minimum=get_combined_minimum_size()
	var extent=Vector2(maxf(size.x,minimum.x),maxf(size.y,minimum.y))
	position=Vector2(maxf(8.,dims.x-extent.x-8.),maxf(68.,dims.y-extent.y-62.))
