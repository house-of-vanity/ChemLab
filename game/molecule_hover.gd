extends PanelContainer
## One deliberately compact, non-wrapping tooltip for every scene.
const CATALOG=preload("res://molecule_catalog.gd")
const CARD_WIDTH=105.
const CARD_HEIGHT=56.
var heading:Label
var row:HBoxContainer
var key=""
var captions:Array[Label]=[]
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",LabShell.panel_style(8.))
	var col=VBoxContainer.new();col.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.add_theme_constant_override("separation",5);add_child(col)
	heading=Label.new();heading.add_theme_font_size_override("font_size",12);heading.mouse_filter=Control.MOUSE_FILTER_IGNORE
	heading.autowrap_mode=TextServer.AUTOWRAP_OFF;heading.clip_text=true;heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(heading)
	row=HBoxContainer.new();row.alignment=BoxContainer.ALIGNMENT_CENTER;row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",4);col.add_child(row)
	hide()
func set_sample(s:Dictionary):
	var names=s.get("names",[]);var ids=s.get("keys",names);var amounts=s.get("amounts",[])
	var active=[]
	var total=0.
	for i in mini(names.size(),amounts.size()):
		var amount=maxf(0.,float(amounts[i]));total+=amount
		if amount>0.:active.append(i)
	active.sort_custom(func(a,b):return float(amounts[a])>float(amounts[b]))
	var shown=active.slice(0,mini(3,active.size()))
	var next_key=str(shown)+str(ids)+str(names)
	if next_key!=key:
		key=next_key;captions.clear()
		for c in row.get_children():row.remove_child(c);c.queue_free()
		for i in shown:
			var card=CATALOG.card(row,str(ids[i]),"",CARD_WIDTH,CARD_HEIGHT)
			card.mouse_filter=Control.MOUSE_FILTER_IGNORE
			var l=card.get_child(card.get_child_count()-1) as Label;l.mouse_filter=Control.MOUSE_FILTER_IGNORE;l.max_lines_visible=2;captions.append(l)
	for k in shown.size():
		var i=shown[k]
		captions[k].text=str(names[i])+"\n%.2f%%"%(100.*float(amounts[i])/total)
	var title=str(s.get("title","Sample"))
	heading.text=title+" | M: all"+(" (+"+str(active.size()-shown.size())+")" if active.size()>shown.size() else "")
	if shown.is_empty():heading.text=title+" | no tracked solute"
	var basis=str(s.get("basis","Model equivalents")).split("·")[0].strip_edges()
	if not shown.is_empty():heading.text+=" | "+basis
	custom_minimum_size=Vector2(maxf(235.,float(shown.size())*(CARD_WIDTH+4.)+16.),0.)
	size=Vector2(custom_minimum_size.x,0.)
	show()
func position_near(point:Vector2,dims:Vector2,previous:Rect2=Rect2()):
	var extent=Vector2(maxf(size.x,custom_minimum_size.x),maxf(size.y,28.))
	var p=point+Vector2(16.,16.)
	if previous.size.x>0.:p=Vector2(previous.position.x,previous.end.y+4.)
	if p.x+extent.x>dims.x-8.:p.x=point.x-extent.x-16.
	if p.y+extent.y>dims.y-8.:p.y=(previous.position.y if previous.size.x>0. else point.y)-extent.y-8.
	position=Vector2(clampf(p.x,8.,maxf(8.,dims.x-extent.x-8.)),clampf(p.y,60.,maxf(60.,dims.y-extent.y-8.)))


