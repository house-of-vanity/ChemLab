extends PanelContainer
## One compositional inspector for every scene. Only consumes already computed
## snapshots; never asks a GPU solver to synchronize or recompute state.
const CATALOG=preload("res://molecule_catalog.gd")
const SUMMARY=preload("res://molecule_summary.gd")
var title:Label
var scope:OptionButton
var basis:Label
var grid:VBoxContainer
var compact_mode=false
var current_key=""
var labels:Dictionary={}
var records:Array=[]
var selected=0
var close_button:Button
func _ready():
	add_theme_stylebox_override("panel",LabShell.panel_style(10.))
	var outer=VBoxContainer.new();outer.add_theme_constant_override("separation",7);add_child(outer)
	var head=HBoxContainer.new();outer.add_child(head)
	title=Label.new();title.text="MOLECULAR INSPECTOR";title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.add_theme_font_size_override("font_size",16);head.add_child(title)
	close_button=Button.new();close_button.text="Close";close_button.pressed.connect(hide);head.add_child(close_button)
	scope=OptionButton.new();scope.fit_to_longest_item=false;scope.item_selected.connect(func(i):selected=i;refresh_cards());outer.add_child(scope)
	basis=Label.new();basis.custom_minimum_size.x=470.;basis.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;basis.add_theme_font_size_override("font_size",12);outer.add_child(basis)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(470.,240.);scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;outer.add_child(scroll)
	grid=VBoxContainer.new();grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;grid.add_theme_constant_override("separation",5);scroll.add_child(grid)
func update_snapshots(items:Array):
	if items.is_empty():
		items=[{"title":"No composition snapshot","names":[],"amounts":[],"basis":"This scene has no registered composition."}]
	var scope_key=""
	for e in items:scope_key+=str(e.get("title","Sample"))+"|"
	var prev_key=""
	for e in records:prev_key+=str(e.get("title","Sample"))+"|"
	records=items
	if scope_key!=prev_key or scope.item_count==0:
		scope.clear()
		for e in items:scope.add_item(str(e.get("title","Sample")))
		selected=clampi(selected,0,items.size()-1);scope.select(selected)
	refresh_cards()
func refresh_cards():
	if records.is_empty() or grid==null:return
	var s:Dictionary=records[clampi(selected,0,records.size()-1)]
	var names=s.get("names",[]);var keys=s.get("keys",names);var amounts=s.get("amounts",[])
	var groups=SUMMARY.groups(s);var meta=SUMMARY.meta(s)
	basis.text=(meta+"\n" if not meta.is_empty() else "")+str(s.get("basis","Model equivalents"))+"\n"+("Fractions within each phase." if s.has("phases") else "Share of the tracked quantities.")
	var key=str(names)+str(keys)+str(s.get("phases",[]))+str(s.get("directions",[]))+str(groups.map(func(g):return g["ids"]))
	if key!=current_key:
		current_key=key;labels.clear()
		for c in grid.get_children():grid.remove_child(c);c.queue_free()
		for g in groups:
			var heading=Label.new();heading.text=SUMMARY.phase_name(g["phase"]);heading.add_theme_color_override("font_color",Color("8dc9db"));grid.add_child(heading)
			var cards=GridContainer.new();cards.columns=2 if compact_mode else 3;cards.add_theme_constant_override("h_separation",5);cards.add_theme_constant_override("v_separation",5);grid.add_child(cards)
			for i in g["ids"]:
				var c=CATALOG.card(cards,str(keys[i]),"",124.,54.)
				var l=c.get_child(c.get_child_count()-1) as Label;labels[i]=l
	for g in groups:
		for i in g["ids"]:
			var l:Label=labels[i];var q=float(amounts[i]);l.tooltip_text=SUMMARY.display_name(s,i)+" | "+str(CATALOG.info(str(keys[i])).get("smiles","Structure not registered"))
			l.text=SUMMARY.display_name(s,i)+"\n"+SUMMARY.amount(q,str(s.get("basis","Model equivalents")))+" | "+SUMMARY.share(q,float(g["total"]))
func _unhandled_key_input(event):
	if visible and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:hide();get_viewport().set_input_as_handled()




func set_compact(on:bool):
	if basis==null:return
	var vp=get_viewport().get_visible_rect().size
	basis.custom_minimum_size.x=280. if on else 470.
	var scroll=grid.get_parent()
	scroll.custom_minimum_size=Vector2(280.,minf(140.,maxf(54.,vp.y*.22))) if on else Vector2(470.,240.)
	compact_mode=on
	if on:
		anchor_left=0.;anchor_right=1.;anchor_top=.43 if vp.x<650. else 0.;anchor_bottom=1.
		offset_left=8. if vp.x<650. else maxf(8.,vp.x-360.);offset_right=-8.;offset_top=0. if vp.x<650. else 68.;offset_bottom=-60.
	else:
		anchor_left=.5;anchor_right=.5;anchor_top=.5;anchor_bottom=.5
		offset_left=-260.;offset_right=260.;offset_top=-215.;offset_bottom=215.
	current_key=""
	if not records.is_empty():refresh_cards()
