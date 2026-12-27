extends Node
## One reusable mobile drawer for any experiment with controls/readings.
## No widget of an individual scene needs to know viewport dimensions.
var left:PanelContainer
var right:PanelContainer
var left_scroll:ScrollContainer
var right_scroll:ScrollContainer
var dock:PanelContainer
var tabs:Array[Button]=[]
var active=-1
var compact=false
func configure(canvas:Control,l:PanelContainer,r:PanelContainer,ls:ScrollContainer,rs:ScrollContainer):
	left=l;right=r;left_scroll=ls;right_scroll=rs
	dock=PanelContainer.new();dock.name="MobileDock";canvas.add_child(dock);dock.add_theme_stylebox_override("panel",LabShell.panel_style(4.))
	dock.anchor_right=1.;dock.anchor_top=1.;dock.anchor_bottom=1.;dock.offset_left=8.;dock.offset_right=-8.;dock.offset_top=-56.;dock.offset_bottom=-8.
	var row=HBoxContainer.new();dock.add_child(row);row.add_theme_constant_override("separation",4)
	for i in 3:
		var b=Button.new();b.text=["Controls","Readings","Molecules"][i];b.custom_minimum_size.y=40.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(b);tabs.append(b)
		b.pressed.connect(func():
			if i==2:
				show_drawer(-1);LabShell.toggle_molecules()
			else:show_drawer(-1 if active==i else i))
	LabShell.compact_layout_changed.connect(apply_layout)
	apply_layout(LabShell.compact_layout)
func show_drawer(which:int):
	active=which
	if not compact:return
	left.visible=which==0;right.visible=which==1
	for i in 2:
		tabs[i].text=["Controls","Readings"][i]+(" ×" if active==i else "")
	LabShell.hide_touch_summary()
func apply_layout(on:bool):
	if left==null:return
	compact=on
	dock.visible=on
	var vp=get_viewport().get_visible_rect().size
	if on:
		# Never occupy the whole screen: a bottom sheet in portrait,
		# single side drawer in landscape. Scrolling handles oversized contents.
		for p in [left,right]:
			p.anchor_left=0.;p.anchor_right=1.;p.anchor_top=.52;p.anchor_bottom=1.
			p.offset_left=8.;p.offset_right=-8.;p.offset_top=0.;p.offset_bottom=-60.
		if vp.x>=650.:
			left.anchor_right=0.;left.offset_right=310.;right.anchor_left=1.;right.offset_left=-310.
			left.anchor_top=0.;right.anchor_top=0.;left.offset_top=68.;right.offset_top=68.
		left_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
		right_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
		show_drawer(active)
	else:
		active=-1
		left.anchor_left=0.;left.anchor_right=0.;left.anchor_top=0.;left.anchor_bottom=1.
		left.offset_left=12.;left.offset_right=342.;left.offset_top=66.;left.offset_bottom=-12.
		right.anchor_left=1.;right.anchor_right=1.;right.anchor_top=0.;right.anchor_bottom=1.
		right.offset_left=-318.;right.offset_right=-12.;right.offset_top=66.;right.offset_bottom=-12.
		left_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		right_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		left.show();right.show()
func blocks_point(p:Vector2)->bool:
	for c in [left,right,dock]:
		if c!=null and c.visible and c.get_global_rect().has_point(p):return true
	return false
