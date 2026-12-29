extends PanelContainer
## One compact inspector, independent of the solver and pointer. The shell sets
## snapshots at a bounded cadence; mouse and billboard positioning stay cheap.
const CATALOG=preload("res://molecule_catalog.gd")
const SCI=preload("res://lab_scientific_display.gd")
const FLOW=preload("res://molecule_flow.gd")
const HISTORY=preload("res://lab_history.gd")
const SPARK=preload("res://lab_sparkline.gd")
const SUMMARY=preload("res://molecule_summary.gd")
const ICON=preload("res://sandbox_icons.gd")
const SUB_CODES=[8320,8321,8322,8323,8324,8325,8326,8327,8328,8329]
const SUP_CODES=[8304,185,178,179,8308,8309,8310,8311,8312,8313]
const WIDTH=284.
const ROW_HEIGHT=18.
var heading:Label
var meta:Label
var qualitative_result:Label
var dashboard:VBoxContainer
var dashboard_summary:Label
var summary_icon:TextureRect
var summary_second_icon:TextureRect
var summary_second:Label
var summary_row:HBoxContainer
var metric_icons:Array=[]
var contents_header:HBoxContainer
var throughput_header:HBoxContainer
var hint_press:Dictionary={}
var dashboard_basis:Label
var dashboard_mode:Label
var metric_cells:Array=[]
var metric_roots:Array=[]
var metric_plots:Array=[]
var compact_metrics:Label
var metric_grid:GridContainer
var overflow_button:Button
var current_dashboard:Dictionary={}
var rows:VBoxContainer
var scroll:ScrollContainer
var close_button:Button
var pin_button:Button
var view_pin_button:Button
var detail_button:Button
var body:VBoxContainer
var action_grid:HFlowContainer
var action_scroll:ScrollContainer
var equipment_rows:BoxContainer
var header_actions:HBoxContainer
var header_help:Label
var header_press:Dictionary={}
var control_rows:Dictionary={}
var control_specs:Dictionary={}
var sliders:Dictionary={}
var control_values:Dictionary={}
var active_sliders:Dictionary={}
var touch_mode=false
var action_buttons:Dictionary={}
var entries:Dictionary={}
var phase_headers:Dictionary={}
var section_columns:Dictionary={}
var flow_pair:HBoxContainer
var badge_press:Dictionary={}
var current_sample:Dictionary={}
var mode=0 # 0 hover, 1 edit, 2 pinned edit, 3 passive selected preview
func is_interactive()->bool:return mode==1 or mode==2
var row_count=0
var builds=0
var updates=0
var last_height=-1.
var last_width=-1.
var safe_area_dims=Vector2.ZERO
var safe_insets=Vector3.ZERO
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",LabShell.panel_style(6.))
	var c=VBoxContainer.new();c.mouse_filter=Control.MOUSE_FILTER_IGNORE;c.add_theme_constant_override("separation",3);add_child(c)
	var top=HBoxContainer.new();top.mouse_filter=Control.MOUSE_FILTER_IGNORE;top.add_theme_constant_override("separation",2);c.add_child(top)
	heading=tip_label(top,13,Color("bdd9e4"));heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.clip_text=true
	header_actions=HBoxContainer.new();header_actions.mouse_filter=Control.MOUSE_FILTER_IGNORE;header_actions.add_theme_constant_override("separation",1);header_actions.hide();top.add_child(header_actions)
	# Short independent header controls never alter row layout when pinning.
	pin_button=header_button(top,"","Attach to object",func():LabShell.toggle_world_inspector())
	var pin_img=Image.new();pin_img.load_svg_from_string('<svg width="16" height="16" viewBox="0 0 16 16" xmlns="http://www.w3.org/2000/svg"><path d="M6 2h7v2h-1v4l2 2H8l-1 1-3 3 3-4H3l2-2V4H4V2z" fill="#b8dce8"/></svg>');pin_button.icon=ImageTexture.create_from_image(pin_img)
	view_pin_button=header_button(top,"","Lock displayed mode",func():LabShell.toggle_inspector_view_pin());view_pin_button.icon=ICON.icon("open");view_pin_button.add_theme_constant_override("icon_max_width",18);view_pin_button.hide()
	detail_button=header_button(top,"...","Full structural details",func():LabShell.open_touch_details())
	close_button=header_button(top,char(215),"Close",func():LabShell.hide_touch_summary())
	header_help=tip_label(c,10,Color("bdd9e4"));header_help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;header_help.hide()
	scroll=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.mouse_filter=Control.MOUSE_FILTER_IGNORE;scroll.mouse_force_pass_scroll_events=false;c.add_child(scroll)
	body=VBoxContainer.new();body.mouse_filter=Control.MOUSE_FILTER_IGNORE;body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;body.add_theme_constant_override("separation",3);scroll.add_child(body)
	# Actions always appear between the title and statistics in a locked/pinned card.
	# Sharing the bounded scroll body keeps even a short phone's close control reachable.
	action_scroll=ScrollContainer.new();action_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;action_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;action_scroll.mouse_force_pass_scroll_events=false;action_scroll.mouse_filter=Control.MOUSE_FILTER_STOP;body.add_child(action_scroll);action_scroll.hide()
	action_grid=HFlowContainer.new();action_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;action_grid.mouse_filter=Control.MOUSE_FILTER_IGNORE;action_grid.add_theme_constant_override("h_separation",3);action_grid.add_theme_constant_override("v_separation",3);action_scroll.add_child(action_grid)
	equipment_rows=BoxContainer.new();equipment_rows.mouse_filter=Control.MOUSE_FILTER_IGNORE;equipment_rows.add_theme_constant_override("separation",3);body.add_child(equipment_rows);equipment_rows.hide()
	meta=tip_label(body,10,Color("a9c6d5"));meta.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;meta.max_lines_visible=2;meta.clip_text=false
	qualitative_result=tip_label(body,10,Color("98d6a5"));qualitative_result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;qualitative_result.hide()
	rows=VBoxContainer.new();rows.mouse_filter=Control.MOUSE_FILTER_IGNORE;rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;rows.add_theme_constant_override("separation",1);body.add_child(rows)
	dashboard=VBoxContainer.new();dashboard.mouse_filter=Control.MOUSE_FILTER_IGNORE;dashboard.add_theme_constant_override("separation",1);body.add_child(dashboard);body.move_child(dashboard,0)
	summary_row=HBoxContainer.new();summary_row.mouse_filter=Control.MOUSE_FILTER_IGNORE;summary_row.add_theme_constant_override("separation",3);dashboard.add_child(summary_row)
	summary_icon=small_icon(summary_row,12)
	dashboard_summary=tip_label(summary_row,11,Color("dce9ec"));dashboard_summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bind_hint(dashboard_summary)
	summary_second_icon=small_icon(summary_row,12)
	summary_second=tip_label(summary_row,11,Color("dce9ec"));summary_second.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bind_hint(summary_second)
	contents_header=divider_header(rows,"Contents");throughput_header=divider_header(rows,"Throughput")
	dashboard_basis=tip_label(dashboard,10,Color("a9c6d5"))
	dashboard_mode=tip_label(dashboard,11,Color("80c5df"))
	compact_metrics=tip_label(dashboard,10,Color("c7dce2"));compact_metrics.hide()
	metric_grid=GridContainer.new();metric_grid.mouse_filter=Control.MOUSE_FILTER_IGNORE;metric_grid.columns=2;metric_grid.add_theme_constant_override("h_separation",3);metric_grid.add_theme_constant_override("v_separation",1);dashboard.add_child(metric_grid)
	for i in 12:
		var metric_row=HBoxContainer.new();metric_row.add_theme_constant_override("separation",1);metric_row.mouse_filter=Control.MOUSE_FILTER_IGNORE;metric_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL;metric_grid.add_child(metric_row);metric_roots.append(metric_row)
		var metric_icon=small_icon(metric_row,11);metric_icons.append(metric_icon)
		var cell=tip_label(metric_row,10,Color("c7dce2"));cell.custom_minimum_size=Vector2(0,14);cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL;metric_cells.append(cell);bind_hint(cell)
		var plot=SPARK.new();metric_row.add_child(plot);plot.custom_minimum_size.x=33.;plot.held.connect(show_badge_help);plot.hide();metric_plots.append(plot)
	overflow_button=Button.new();overflow_button.flat=true;overflow_button.custom_minimum_size.y=22;overflow_button.add_theme_font_size_override("font_size",10);overflow_button.pressed.connect(LabShell.open_touch_details);body.add_child(overflow_button);overflow_button.hide()

	dashboard.hide()
	set_mode(0)
	hide()
func small_icon(parent:Control,pixels:int)->TextureRect:
	var icon=TextureRect.new();icon.mouse_filter=Control.MOUSE_FILTER_IGNORE;icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;icon.custom_minimum_size=Vector2(pixels,pixels);parent.add_child(icon);return icon
func update_icon(icon:TextureRect,key:String):
	icon.visible=not key.is_empty()
	if icon.visible:icon.texture=ICON.icon(key)
func divider_header(parent:Control,title:String)->HBoxContainer:
	var h=HBoxContainer.new();h.mouse_filter=Control.MOUSE_FILTER_IGNORE;h.add_theme_constant_override("separation",4);parent.add_child(h)
	var caption=tip_label(h,10,Color("98bdc8"));caption.clip_text=false;caption.text=title
	# A thin separator consumes the remaining track, not additional padding.
	var rule=HSeparator.new();rule.size_flags_horizontal=Control.SIZE_EXPAND_FILL;rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var line=StyleBoxLine.new();line.color=Color(.46,.64,.70,.35);line.thickness=1;rule.add_theme_stylebox_override("separator",line);h.add_child(rule)
	h.hide();return h
func bind_hint(target:Control):
	target.gui_input.connect(func(event):
		if not touch_mode or not is_interactive():return
		if event is InputEventScreenTouch:
			if event.pressed:hint_press[target]={"start":Time.get_ticks_msec(),"point":event.position,"index":event.index}
			elif hint_press.has(target):
				var press:Dictionary=hint_press[target];hint_press.erase(target)
				if not event.canceled and event.index==press["index"] and event.position.distance_to(press["point"])<=9. and Time.get_ticks_msec()-int(press["start"])>=400:show_badge_help(target.tooltip_text)
		elif event is InputEventScreenDrag and hint_press.has(target) and event.position.distance_to(hint_press[target]["point"])>9.:hint_press.erase(target))
func header_button(parent:Control,caption:String,hint:String,action:Callable)->Button:
	var b=Button.new();b.text=caption;b.tooltip_text=hint;b.flat=true;b.focus_mode=Control.FOCUS_NONE;b.custom_minimum_size=Vector2(24,22);b.add_theme_font_size_override("font_size",14);b.pressed.connect(action);parent.add_child(b);return b
func set_touch_mode(on:bool):
	touch_mode=on
	equipment_rows.vertical=on
	for b in [pin_button,view_pin_button,detail_button,close_button]:
		if is_instance_valid(b):b.custom_minimum_size=Vector2(36,36) if on else Vector2(24,22)
	for b in action_buttons.values():b.custom_minimum_size.y=36. if on else 26.
	for slider in sliders.values():slider.custom_minimum_size.y=36. if on else 26.
	last_height=-1.
func set_mode(value:int):
	mode=value
	var active=is_interactive()
	mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	if scroll==null:return
	scroll.mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	if metric_grid!=null:
		for cell in metric_cells+[dashboard_summary,summary_second]:cell.mouse_filter=Control.MOUSE_FILTER_PASS if active else Control.MOUSE_FILTER_IGNORE
		for plot in metric_plots:plot.mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	if overflow_button!=null:
		overflow_button.disabled=not active;overflow_button.mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	for b in [pin_button,view_pin_button,detail_button,close_button]:
		# Retain blank width in hover mode, so freezing never shifts the card.
		b.visible=active
		b.modulate.a=1. if active else 0.
		b.mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
		b.disabled=not active
	pin_button.self_modulate=Color("80c5df") if mode==2 else Color.WHITE
	pin_button.tooltip_text="Unpin selection" if mode==2 else "Keep this selection pinned"
	scale=Vector2.ONE
	header_actions.visible=active and header_actions.get_child_count()>0
	if not active:
		header_help.visible=mode==3
		if mode==3:header_help.text="Double-tap object to edit"
		hint_press.clear()
	else:header_help.hide()
	if action_grid!=null:
		action_grid.visible=active and action_grid.get_child_count()>0;action_scroll.visible=action_grid.visible
		equipment_rows.visible=active and not control_rows.is_empty();last_height=-1.
	for h in phase_headers.values():h["text"].mouse_filter=Control.MOUSE_FILTER_PASS if active else Control.MOUSE_FILTER_IGNORE
	for e in entries.values():
		for field in ["formula","qty","plot"]:e[field].mouse_filter=Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
func set_view_pin(state:Dictionary):
	view_pin_button.visible=is_interactive() and not state.is_empty()
	if state.is_empty():return
	var pinned=bool(state["pinned"])
	view_pin_button.icon=ICON.icon("seal" if pinned else "open")
	view_pin_button.self_modulate=Color("80c5df") if pinned else Color.WHITE
	view_pin_button.tooltip_text=("Unlock "+str(state["layer"])+" (follow global mode)") if pinned else ("Lock "+str(state["layer"])+" for this object")
func make_action_button(id:String)->Button:
	var b=Button.new();b.focus_mode=Control.FOCUS_NONE;b.flat=true;b.custom_minimum_size=Vector2(48,48. if touch_mode else 30.);b.add_theme_font_size_override("font_size",11);b.add_theme_constant_override("icon_max_width",16);b.clip_text=false;b.pressed.connect(LabShell.invoke_inspector_action.bind(id));return b
func make_header_action(id:String)->Button:
	var b=Button.new();b.flat=true;b.focus_mode=Control.FOCUS_NONE;b.custom_minimum_size=Vector2(28,32);b.add_theme_constant_override("icon_max_width",17)
	b.button_down.connect(func():header_press[id]=Time.get_ticks_msec())
	b.pressed.connect(func():
		var held=Time.get_ticks_msec()-int(header_press.get(id,Time.get_ticks_msec()))
		if held>=450:
			header_help.text=b.tooltip_text;header_help.show();get_tree().create_timer(1.8).timeout.connect(func():header_help.hide())
		else:LabShell.invoke_inspector_action(id))
	return b
func create_equipment_control(id:String):
	var row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",4);equipment_rows.add_child(row);row.size_flags_horizontal=Control.SIZE_EXPAND_FILL;control_rows[id]=row
	var b=make_action_button(id);b.toggle_mode=true;b.custom_minimum_size=Vector2(34.,36. if touch_mode else 26.);row.add_child(b);action_buttons[id]=b
	var slider=HSlider.new();slider.min_value=0.;slider.max_value=1.;slider.step=.001;slider.focus_mode=Control.FOCUS_NONE;slider.custom_minimum_size=Vector2(30.,36. if touch_mode else 26.);slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL;slider.mouse_force_pass_scroll_events=false;row.add_child(slider);sliders[id]=slider
	var value=tip_label(row,11,Color("bdd9e4"));value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;value.custom_minimum_size.x=48. if id=="heat" else 30.;control_values[id]=value
	slider.drag_started.connect(func():active_sliders[id]=true)
	slider.drag_ended.connect(func(_changed):active_sliders.erase(id))
	slider.value_changed.connect(func(t):change_equipment_value(id,t))
func change_equipment_value(id:String,t:float):
	if not control_specs.has(id):return
	var spec:Dictionary=control_specs[id];var lo=float(spec["min"]);var hi=float(spec["max"])
	# Quadratic mapping gives lower physical values more travel and control.
	var amount=clampf(snappedf(lerpf(lo,hi,t*t),float(spec["step"])),lo,hi)
	if is_equal_approx(amount,float(spec["value"])):return
	spec["value"]=amount
	control_values[id].text=control_caption(id,amount)
	LabShell.invoke_inspector_value(id,amount)
func control_caption(id:String,v:float)->String:
	if id=="heat":
		if v<=0.:return "OFF"
		var limit=float(control_specs.get(id,{}).get("effective_limit",200.))
		return "%.1f>%.0f C"%[v,limit] if v>limit else "%.1f C"%v
	return "%.0f%%"%(v*100.)
func set_actions(actions:Array):
	if action_grid==null:return
	var needed={};var order=0;var control_order=0;var header_order=0
	for action in actions:
		var id=str(action["id"]);needed[id]=true
		var is_control=bool(action.get("control",false));var is_header=id in ["connect","controls"]
		if not action_buttons.has(id):
			if is_control:create_equipment_control(id)
			elif is_header:
				var h=make_header_action(id);header_actions.add_child(h);action_buttons[id]=h
			else:
				var b=make_action_button(id);action_grid.add_child(b);action_buttons[id]=b
		var b:Button=action_buttons[id]
		b.text="" if is_header or is_control else str(action["label"]);b.icon=ICON.icon(str(action["icon"]));b.tooltip_text=str(action.get("hint",action["label"]));b.disabled=bool(action.get("disabled",false))
		if is_control:
			control_specs[id]=action.duplicate();b.set_pressed_no_signal(bool(action["enabled"]));b.self_modulate=Color("80c5df") if b.button_pressed else Color.WHITE
			var slider:HSlider=sliders[id];var lo=float(action["min"]);var hi=float(action["max"]);var v=clampf(float(action["value"]),lo,hi)
			if not active_sliders.has(id):slider.set_value_no_signal(sqrt(clampf((v-lo)/maxf(hi-lo,.001),0.,1.)));control_values[id].text=control_caption(id,v)
			slider.tooltip_text="Target: %s (%s – %s)"%[control_caption(id,v),control_caption(id,lo),control_caption(id,hi)]
			var row:HBoxContainer=control_rows[id]
			if row.get_index()!=control_order:equipment_rows.move_child(row,control_order)
			control_order+=1
		elif is_header:
			if b.get_index()!=header_order:header_actions.move_child(b,header_order)
			header_order+=1
		else:
			if b.get_index()!=order:action_grid.move_child(b,order)
			order+=1
	for id in action_buttons.keys():
		if not needed.has(id):
			if control_rows.has(id):
				equipment_rows.remove_child(control_rows[id]);control_rows[id].queue_free();control_rows.erase(id);sliders.erase(id);control_values.erase(id);control_specs.erase(id);active_sliders.erase(id)
			else:
				var removed=action_buttons[id];removed.get_parent().remove_child(removed);removed.queue_free()
			action_buttons.erase(id)
	header_actions.visible=is_interactive() and header_actions.get_child_count()>0
	action_grid.visible=is_interactive() and action_grid.get_child_count()>0;action_scroll.visible=action_grid.visible
	equipment_rows.visible=is_interactive() and not control_rows.is_empty()
	fit_card(get_viewport().get_visible_rect().size)
func tip_label(parent:Control,font:int,tint:Color)->Label:
	var l=Label.new();l.add_theme_font_override("font",SCI.font());l.add_theme_font_size_override("font_size",font);l.add_theme_color_override("font_color",tint);l.mouse_filter=Control.MOUSE_FILTER_IGNORE;l.clip_text=true;l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.autowrap_mode=TextServer.AUTOWRAP_OFF;parent.add_child(l);return l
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
func create_row(key:String,parent:Control)->Dictionary:
	# Two fixed slots: formula and numerical share. Digits are drawn in a
	# fixed-width field; changing chemistry cannot expand the badge.
	var plate=PanelContainer.new();plate.custom_minimum_size=Vector2(119,ROW_HEIGHT);plate.size_flags_horizontal=Control.SIZE_EXPAND_FILL;plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=StyleBoxFlat.new();style.bg_color=Color(.20,.30,.34,.42);style.set_corner_radius_all(3);style.content_margin_left=4.;style.content_margin_right=4.;style.content_margin_top=0.;style.content_margin_bottom=0.;plate.add_theme_stylebox_override("panel",style)
	parent.add_child(plate)
	var row=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",1);plate.add_child(row)
	var provenance=tip_label(row,8,Color("78d7b0"));provenance.custom_minimum_size.x=23.;provenance.hide()
	var formula=tip_label(row,11,Color("d9edf0"));formula.text=SCI.glyph(formula_for(key),str(CATALOG.info(key).get("formula",key)));formula.size_flags_horizontal=Control.SIZE_EXPAND_FILL;formula.mouse_filter=Control.MOUSE_FILTER_STOP if is_interactive() else Control.MOUSE_FILTER_IGNORE
	var plot=SPARK.new();row.add_child(plot);plot.custom_minimum_size.x=23.;plot.held.connect(show_badge_help);plot.mouse_filter=Control.MOUSE_FILTER_STOP if is_interactive() else Control.MOUSE_FILTER_IGNORE
	var qty=tip_label(row,10,Color("a9c6d5"));qty.custom_minimum_size.x=55.;qty.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	# Keep numeric presentation tabular even when the fallback font is used.
	qty.add_theme_font_override("font",SCI.font()) # bundled tabular figures and fixed field
	for target in [formula,qty]:
		target.mouse_filter=Control.MOUSE_FILTER_STOP if is_interactive() else Control.MOUSE_FILTER_IGNORE
		target.gui_input.connect(func(event):
			if not touch_mode:return
			if event is InputEventScreenTouch:
				if event.pressed:badge_press[formula]=Time.get_ticks_msec()
				elif badge_press.has(formula):
					var held=Time.get_ticks_msec()-int(badge_press[formula]);badge_press.erase(formula)
					if held>=400:show_badge_help(formula.tooltip_text))
	builds+=1
	return {"row":plate,"formula":formula,"name":formula,"qty":qty,"plot":plot,"provenance":provenance}

func show_badge_help(text:String):
	header_help.text=text;header_help.show();get_tree().create_timer(4.0).timeout.connect(func():header_help.hide())

func direction_icon(d:String)->Texture2D:return ICON.icon(SCI.direction_icon(d))
func make_section_header(d:String,parent:Control,columns:int)->Dictionary:
	var root=HBoxContainer.new();root.mouse_filter=Control.MOUSE_FILTER_IGNORE;root.add_theme_constant_override("separation",2);parent.add_child(root)
	var icon=TextureRect.new();icon.mouse_filter=Control.MOUSE_FILTER_IGNORE;icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;icon.custom_minimum_size=Vector2(12,12);root.add_child(icon)
	icon.visible=not d.is_empty()
	if icon.visible:icon.texture=direction_icon(d)
	var phase_icon=small_icon(root,12);phase_icon.hide()
	var text=tip_label(root,10,Color("80c5df"));text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;text.mouse_filter=Control.MOUSE_FILTER_PASS if is_interactive() else Control.MOUSE_FILTER_IGNORE;bind_hint(text)
	var grid=GridContainer.new();grid.columns=columns;grid.mouse_filter=Control.MOUSE_FILTER_IGNORE;grid.add_theme_constant_override("h_separation",3);grid.add_theme_constant_override("v_separation",1);parent.add_child(grid)
	return {"root":root,"text":text,"icon":icon,"phase_icon":phase_icon,"grid":grid}
func split_rate_sections(sample:Dictionary)->Array:
	var result=[]
	for group in FLOW.rate_groups(sample):
		var direction=str(group["direction"]);var amounts=sample.get("amounts",[]);var phases=sample.get("phases",[])
		for phase in [2,0,1,-1]:
			var ids=[];var total=0.
			for i in group["ids"]:
				var p=int(phases[i]) if i<phases.size() else -1
				if p not in [0,1,2]:p=-1
				if p==phase:ids.append(i);total+=float(amounts[i])
			if not ids.is_empty():
				result.append({"key":"flow/"+direction+"/"+str(phase),"title":SUMMARY.phase_short(phase),"tint":FLOW.tint(direction),"ids":ids,"total":total,"direction":direction,"sample":sample,"rate":true})
	return result
func flow_container()->HBoxContainer:
	if is_instance_valid(flow_pair):return flow_pair
	flow_pair=HBoxContainer.new();flow_pair.mouse_filter=Control.MOUSE_FILTER_IGNORE;flow_pair.add_theme_constant_override("separation",4);rows.add_child(flow_pair)
	for d in ["IN","OUT"]:
		var col=VBoxContainer.new();col.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.size_flags_horizontal=Control.SIZE_EXPAND_FILL;col.custom_minimum_size.x=119.;col.add_theme_constant_override("separation",1);flow_pair.add_child(col)
		section_columns[d]=col
	return flow_pair
static func percentage(q:float,total:float)->String:
	return SCI.share(q,total)

func set_sample(s:Dictionary,stats:Dictionary={}):
	updates+=1;current_sample=s;current_dashboard=stats
	var visual_result=str(s.get("qualitative_result",""));qualitative_result.visible=not visual_result.is_empty()
	if qualitative_result.visible:set_text(qualitative_result,"Illustrated products: "+visual_result)
	dashboard.visible=not stats.is_empty();meta.visible=stats.is_empty();rows.visible=true
	if not stats.is_empty():
		var summaries:Array=stats.get("summary_items",[])
		var first:Dictionary=summaries[0] if summaries.size()>0 else {"text":stats.get("summary","")}
		var second:Dictionary=summaries[1] if summaries.size()>1 else {}
		set_text(dashboard_summary,str(first.get("text","")));dashboard_summary.tooltip_text=str(first.get("hint",dashboard_summary.text));update_icon(summary_icon,str(first.get("icon","")))
		set_text(summary_second,str(second.get("text","")));summary_second.tooltip_text=str(second.get("hint",""));summary_second.visible=not second.is_empty();update_icon(summary_second_icon,str(second.get("icon","")))
		set_text(dashboard_basis,str(stats.get("basis","")));set_text(dashboard_mode,str(stats.get("mode","")))
		summary_row.visible=not dashboard_summary.text.is_empty();dashboard_basis.visible=false;dashboard_mode.visible=not dashboard_mode.text.is_empty()
		var slots:Array=stats.get("slots",[]).filter(func(slot):return str(slot["label"]) not in [">","<"]);metric_grid.columns=2 if touch_mode or slots.size()<=8 else 3
		for i in metric_cells.size():
			var cell:Label=metric_cells[i];metric_roots[i].visible=i<slots.size()
			var plot=metric_plots[i];plot.hide()
			if metric_roots[i].visible:
				var slot=slots[i];update_icon(metric_icons[i],str(slot.get("icon",SCI.metric_icon(str(slot["label"])))));set_text(cell,str(slot["label"])+" "+str(slot["value"]));cell.tooltip_text=str(slot["hint"])+": "+str(slot["value"])
				if str(slot["label"])=="T" and stats.has("history"):
					plot.show();plot.configure(stats["history"].get("T",PackedVector2Array()),"Bulk temperature","°C",Color("e5a56d"),false,int(stats.get("history_revision",-1)))
	var inventory:Dictionary=stats.get("inventory_snapshot",s)
	var sections=SUMMARY.sections(inventory).filter(func(x):return str(x["key"]).begins_with("inventory/"))
	var flow_samples=s.get("flow_samples",[])
	if SUMMARY.is_rate(s):flow_samples=[s]
	# Direction is relative to the selected endpoint/apparatus. Combine only
	# accepted flux samples with their explicit direction, never invent a
	# second end's shares from a single net throughput.
	var flow_entries=[];var known=false;var partial=false;var closed=false
	for sample in flow_samples:
		flow_entries.append_array(FLOW.rows_from(sample))
		var status=str(sample.get("flow_status","unknown"))
		known=known or status!="unknown";partial=partial or status=="unknown" or str(sample.get("flow_label","")).contains("partial");closed=closed or status=="closed"
	var flow=FLOW.aggregate(flow_entries,"Flow","","idle" if known else "unknown")
	var flux_sections=split_rate_sections(flow)
	var needed={};var needed_phases={};var order=0;row_count=0;var omitted=0
	var dims=get_viewport().get_visible_rect().size
	var budget=6 if dims.y>=720. else (5 if dims.y>=590. else 2)
	if not flow_samples.is_empty():budget=maxi(1,budget-2)
	var flow_budget=5 if SUMMARY.is_rate(s) and not stats.has("inventory_snapshot") else 3
	if dims.y<590.:flow_budget=2
	contents_header.visible=not sections.is_empty()
	throughput_header.visible=not flow_samples.is_empty()
	if contents_header.visible:rows.move_child(contents_header,order);order+=1
	for section in sections:
		var count=mini(section["ids"].size(),maxi(0,budget*2));omitted+=section["ids"].size()-count
		if count==0:continue
		budget-=ceili(float(count)/2.)
		var key=str(section["key"])
		var h=section_header(key,"",rows,2,needed_phases)
		var inv_basis=str(inventory.get("basis",""))
		set_text(h["text"],str(section["title"])+" | "+("mol%" if inv_basis.begins_with("mmol") else ("mass%" if inv_basis.begins_with("g") else "share%")))
		var phase=int(key.get_slice("/",1));update_icon(h["phase_icon"],SCI.phase_icon(phase));h["text"].tooltip_text=SUMMARY.phase_name(phase)+" inventory — "+str(section["title"])
		h["text"].add_theme_color_override("font_color",section["tint"]);rows.move_child(h["root"],order);order+=1;rows.move_child(h["grid"],order);order+=1
		render_badges(section,h,count,needed)
	if not flow_samples.is_empty():
		rows.move_child(throughput_header,order);order+=1
		var pair=flow_container();rows.move_child(pair,order);order+=1;pair.show()
		for direction in ["IN","OUT"]:
			var col=section_columns[direction];var total=0.
			for section in flux_sections:
				if section["direction"]==direction:total+=float(section["total"])
			var header=section_header("flow/head/"+direction,direction,col,1,needed_phases)
			var value=SCI.molar_rate(total) if known else "--"
			set_text(header["text"],direction+" "+value);header["text"].tooltip_text=str(flow_samples[0].get("flow_label",""))+" | "+direction+" accepted molar transport per model second"+(" (partial rates)" if partial else ("; closed valve" if closed else ""));header["text"].add_theme_color_override("font_color",FLOW.tint(direction));header["icon"].modulate=FLOW.tint(direction);header["grid"].hide();col.move_child(header["root"],0);col.move_child(header["grid"],1)
			var j=2;var remain=flow_budget
			for section in flux_sections:
				if section["direction"]!=direction:continue
				var count=mini(section["ids"].size(),maxi(0,remain));omitted+=section["ids"].size()-count
				if count==0:continue
				remain-=count
				var h=section_header(str(section["key"]),"",col,1,needed_phases)
				var phase=int(str(section["key"]).get_slice("/",2));update_icon(h["phase_icon"],SCI.phase_icon(phase));h["text"].tooltip_text=SUMMARY.phase_name(phase)+" molar share of "+direction+" transport"
				set_text(h["text"],str(section["title"])+" | mol%");h["text"].add_theme_color_override("font_color",FLOW.tint(direction));col.move_child(h["root"],j);j+=1;col.move_child(h["grid"],j);j+=1
				render_badges(section,h,count,needed)
		for section in flux_sections:
			if section["direction"] in ["IN","OUT"]:continue
			var count=mini(section["ids"].size(),maxi(0,budget*2));omitted+=section["ids"].size()-count
			if count==0:continue
			budget-=ceili(float(count)/2.)
			var h=section_header(str(section["key"]),str(section["direction"]),rows,2,needed_phases)
			var phase=int(str(section["key"]).get_slice("/",2));update_icon(h["phase_icon"],SCI.phase_icon(phase));h["text"].tooltip_text=SUMMARY.phase_name(phase)+" phase transfer; molar share"
			set_text(h["text"],str(section["direction"])+" | "+str(section["title"])+" | mol%");h["icon"].modulate=section["tint"];rows.move_child(h["root"],order);order+=1;rows.move_child(h["grid"],order);order+=1
			render_badges(section,h,count,needed)
		if flow_entries.is_empty() or partial:
			var h=section_header("flow/0/status","",rows,2,needed_phases)
			set_text(h["text"],"Partial / unknown rates" if partial and known else FLOW.empty_message("closed" if closed else ("idle" if known else "unknown")));h["grid"].hide();rows.move_child(h["root"],order);order+=1;rows.move_child(h["grid"],order)
	elif is_instance_valid(flow_pair):flow_pair.hide()
	for k in entries.keys():
		if not needed.has(k):
			var row=entries[k]["row"];badge_press.erase(entries[k]["formula"]);row.get_parent().remove_child(row);row.queue_free();entries.erase(k)
	for k in phase_headers.keys():
		if not needed_phases.has(k):
			hint_press.erase(phase_headers[k]["text"])
			for child in [phase_headers[k]["root"],phase_headers[k]["grid"]]:child.get_parent().remove_child(child);child.queue_free()
			phase_headers.erase(k)
	set_text(heading,str(s.get("title","Sample")));heading.tooltip_text=heading.text
	set_text(meta,SUMMARY.meta(s));overflow_button.text="+%d more / Molecular Inspector"%omitted;overflow_button.visible=omitted>0;overflow_button.disabled=not is_interactive();overflow_button.mouse_filter=Control.MOUSE_FILTER_STOP if is_interactive() else Control.MOUSE_FILTER_IGNORE
	fit_card(dims);show()

func section_header(key:String,direction:String,parent:Control,columns:int,needed:Dictionary)->Dictionary:
	needed[key]=true
	if not phase_headers.has(key):phase_headers[key]=make_section_header(direction,parent,columns)
	return phase_headers[key]
func render_badges(section:Dictionary,h:Dictionary,count:int,needed:Dictionary):
	h["grid"].show()
	var sample:Dictionary=section["sample"];var names=sample.get("names",[]);var keys=sample.get("keys",names);var amounts=sample.get("amounts",[])
	var basis=str(sample.get("basis","Model equivalents"));var rate=bool(section.get("rate",false));var tint:Color=section["tint"]
	for j in count:
		var i=int(section["ids"][j]);var substance=str(keys[i]);var unique=str(section["key"])+"|"+substance+"|"+str(names[i])
		needed[unique]=true
		if not entries.has(unique):entries[unique]=create_row(substance,h["grid"])
		var e=entries[unique];var caption=SUMMARY.display_name(sample,i,false)
		var share=percentage(float(amounts[i]),float(section["total"]))
		set_text(e["qty"],share)
		var origin=sample.get("generated_fraction",[])
		var fraction=float(origin[i]) if i<origin.size() else (1. if sample.get("generated_species",[]).has(substance) and not rate else 0.)
		var generated:bool=fraction>0.
		var badge:Label=e["provenance"];badge.visible=generated;e["plot"].visible=not generated
		if generated:badge.text="<1%" if fraction<.01 else ("%d%%"%roundi(fraction*100.))
		var plate_style=e["row"].get_theme_stylebox("panel") as StyleBoxFlat
		if plate_style!=null:
			plate_style.set_border_width(SIDE_LEFT,2 if generated else 0)
			plate_style.border_color=Color("78d7b0")
		var hint=caption+" ("+str(CATALOG.info(substance).get("formula",formula_for(substance)))+") | "+share+" of this phase"+(" and direction (molar flux)" if rate else " inventory")+" | "+SUMMARY.amount(float(amounts[i]),basis)
		if generated:hint+=" | Reaction-formed %.2f%% · original %.2f%%"%[fraction*100.,(1.-fraction)*100.]
		badge.tooltip_text=hint
		e["formula"].tooltip_text=hint;e["qty"].tooltip_text=hint;e["qty"].add_theme_color_override("font_color",tint.lerp(Color.WHITE,.24))
		var phases=sample.get("phases",[]);var phase=int(phases[i]) if i<phases.size() else -1
		var history_key=HISTORY.key(str(section["direction"]) if rate else "I",phase,substance)
		var track:PackedVector2Array=current_dashboard.get("history",{}).get(history_key,PackedVector2Array())
		e["plot"].configure(track,caption+" / "+SUMMARY.phase_short(phase)+(" "+str(section["direction"])+" accepted flux" if rate else " amount"),"mmol/s" if rate else "mmol",tint.lerp(Color.WHITE,.28),true,int(current_dashboard.get("history_revision",-1)))
		if e["row"].get_index()!=j:h["grid"].move_child(e["row"],j)
		row_count+=1

func update_safe_area(dims:Vector2):
	safe_area_dims=dims;safe_insets=Vector3.ZERO
	if OS.has_feature("web"):
		# Canvas uses viewport-fit=cover, so explicitly honor browser cutouts
		# and the gesture/home-indicator inset, scaled to logical UI units.
		var raw=JavaScriptBridge.eval("(function(){const n=document.createElement('div');n.style.cssText='position:fixed;visibility:hidden;padding-left:env(safe-area-inset-left);padding-right:env(safe-area-inset-right);padding-bottom:env(safe-area-inset-bottom)';document.body.appendChild(n);const s=getComputedStyle(n);const r=JSON.stringify([parseFloat(s.paddingLeft)||0,parseFloat(s.paddingRight)||0,parseFloat(s.paddingBottom)||0,innerWidth,innerHeight]);n.remove();return r})()")
		var v=JSON.parse_string(str(raw))
		if v is Array and v.size()==5:
			safe_insets=Vector3(float(v[0])*dims.x/maxf(1.,float(v[3])),float(v[1])*dims.x/maxf(1.,float(v[3])),float(v[2])*dims.y/maxf(1.,float(v[4])))
	last_width=-1.;last_height=-1.
func fit_card(dims:Vector2):
	var margin=8.
	var safe_width=maxf(1.,dims.x-margin*2.-safe_insets.x-safe_insets.y)
	var width=safe_width if touch_mode else minf(WIDTH,safe_width)
	var reserve=bottom_reserve(dims)
	var header=heading.get_combined_minimum_size().y+15.
	if is_interactive():header=maxf(header,48. if touch_mode else 33.)
	if header_help.visible:header+=header_help.get_combined_minimum_size().y+3.
	# Bounded height protects the scene, even when the edit card contains
	# sliders, long inventories or many fluxes. Only edit mode scrolls.
	var available=maxf(32.,dims.y-reserve-76.-header)
	var limit=maxf(24.,minf(available,dims.y*(.52 if is_interactive() else .38)-header))
	if action_scroll.visible:
		action_scroll.custom_minimum_size.y=maxf(34.,action_grid.get_combined_minimum_size().y)
	var content=maxf(1.,body.get_combined_minimum_size().y)
	var height=minf(content,limit)
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO if is_interactive() else ScrollContainer.SCROLL_MODE_DISABLED
	if not is_interactive():scroll.scroll_vertical=0
	if absf(width-last_width)<.5 and absf(height-last_height)<.5:return
	last_width=width;last_height=height
	custom_minimum_size.x=width
	scroll.custom_minimum_size.y=height
	scroll.visible=true
	size=Vector2(width,0.)
func bottom_reserve(_dims:Vector2)->float:
	# Above the permanent phone dock; a consistent inset on desktop.
	return (66. if touch_mode else 8.)+safe_insets.z
func keep_screen_visible(dims:Vector2):
	position_pinned(dims)
func position_near(_point:Vector2,dims:Vector2,_previous:Rect2=Rect2()):
	position_pinned(dims)
func position_pinned(dims:Vector2):
	fit_card(dims)
	scale=Vector2.ONE
	position=Vector2(maxf(8.+safe_insets.x,dims.x-size.x-8.-safe_insets.y),maxf(8.,dims.y-size.y-bottom_reserve(dims)))
func position_world(_point:Vector2,_pixels_per_unit:float):
	position_pinned(get_viewport().get_visible_rect().size)
func avoid_overlay(_rect:Rect2):
	# Fixed bottom alignment takes precedence over cursor/rail positioning.
	pass
