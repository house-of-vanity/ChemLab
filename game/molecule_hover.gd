extends PanelContainer
const CATALOG=preload("res://molecule_catalog.gd")
var heading:Label
var row:HBoxContainer
var key=""
var captions:Array[Label]=[]
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",LabShell.panel_style(7.))
	var col=VBoxContainer.new();col.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(col)
	heading=Label.new();heading.add_theme_font_size_override("font_size",11);heading.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.add_child(heading)
	row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.add_child(row)
	hide()
func set_sample(s:Dictionary):
	var names=s.get("names",[]);var ids=s.get("keys",names);var amounts=s.get("amounts",[])
	var active=[]
	var total=0.
	for i in mini(names.size(),amounts.size()):
		var amount=maxf(0.,float(amounts[i]));total+=amount
		if amount>0.:active.append(i)
	active.sort_custom(func(a,b):return float(amounts[a])>float(amounts[b]))
	if active.is_empty():hide();return
	var shown=active.slice(0,mini(3,active.size()))
	var next_key=str(shown)+str(ids)+str(names)
	if next_key!=key:
		key=next_key;captions.clear()
		for c in row.get_children():row.remove_child(c);c.queue_free()
		for i in shown:
			var card=CATALOG.card(row,str(ids[i]),"",98.,49.)
			card.mouse_filter=Control.MOUSE_FILTER_IGNORE
			var l=card.get_child(card.get_child_count()-1) as Label;l.mouse_filter=Control.MOUSE_FILTER_IGNORE;captions.append(l)
	for k in shown.size():
		var i=shown[k]
		captions[k].text=str(names[i])+"\n%.2f%%"%(100.*float(amounts[i])/total)
	heading.text=str(s.get("title","Sample"))+" · "+str(s.get("basis","Model equivalents")).split("·")[0]+" | M: all"+(" (+"+str(active.size()-shown.size())+")" if active.size()>shown.size() else "")
	reset_size();show()
