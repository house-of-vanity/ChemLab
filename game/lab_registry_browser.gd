extends Window
## Floating, read-only registry explorer. All details are built from runtime data.
const DATA=preload("res://lab_registry_index.gd")
const CAT=preload("res://molecule_catalog.gd")
const TEXT=Color("#d4e1e9")
const MUTED=Color("#91a7b5")
const TEAL=Color("#80d2c5")
const WARN=Color("#e5b56c")
const RED=Color("#e28e8e")
var index=DATA.new()
var search:LineEdit
var quick_filter:OptionButton
var read_only_label:Label
var narrow_columns=false
var navigation:Tree
var details:Tree
var breadcrumb:Label
var status_label:Label
var chemical_image:TextureRect
var chemical_formula:Label
var footer:Label
var selected_title:Label
var selected_info:RichTextLabel
var back_button:Button
var forward_button:Button
var open_button:Button
var link_icon:Texture2D
var records_items:Dictionary={}
var history:Array[String]=[]
var history_position=-1
var current=""
var selected_ref=""
var ignore_nav=false
var built=false
var search_timer:Timer

func _ready():
	title="ChemLab · Registry Explorer"
	transient=true;exclusive=true;unresizable=false
	min_size=Vector2i(640,390)
	close_requested.connect(hide)
	visibility_changed.connect(func():if visible:grab_focus())
	build_ui()
	hide()

func style(bg:Color,border:Color=Color("#304553"),pad:float=8.)->StyleBoxFlat:
	var s=StyleBoxFlat.new();s.bg_color=bg;s.border_color=border;s.set_border_width_all(1);s.set_corner_radius_all(6)
	s.content_margin_left=pad;s.content_margin_right=pad;s.content_margin_top=pad;s.content_margin_bottom=pad
	return s
func title_label(text_value:String,px:int,color:Color)->Label:
	var l=Label.new();l.text=text_value;l.add_theme_font_size_override("font_size",px);l.add_theme_color_override("font_color",color);l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	return l
func small_button(text_value:String,tip:String)->Button:
	var b=Button.new();b.text=text_value;b.tooltip_text=tip;b.custom_minimum_size.y=30
	b.add_theme_stylebox_override("normal",style(Color("#1b2d3a"),Color("#34505e"),5))
	b.add_theme_stylebox_override("hover",style(Color("#234354"),Color("#6aabb2"),5))
	b.add_theme_stylebox_override("pressed",style(Color("#163440"),TEAL,5))
	b.add_theme_color_override("font_color",TEXT);b.add_theme_font_size_override("font_size",13)
	return b
func style_tree(tree:Tree):
	tree.add_theme_stylebox_override("panel",style(Color("#111e29"),Color("#354b59"),4))
	tree.add_theme_stylebox_override("selected",style(Color("#203b48"),Color("#396672"),1))
	tree.add_theme_stylebox_override("selected_focus",style(Color("#244754"),TEAL,1))
	tree.add_theme_color_override("font_color",TEXT);tree.add_theme_color_override("font_selected_color",Color.WHITE)
	tree.add_theme_font_size_override("font_size",13)
	tree.add_theme_font_size_override("title_button_font_size",12)
	tree.add_theme_constant_override("v_separation",5)
	tree.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tree.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tree.hide_root=true
func build_ui():
	var theme_ui=Theme.new();theme_ui.default_font_size=13;theme_ui.set_color("font_color","Label",TEXT);theme=theme_ui
	var background=PanelContainer.new();add_child(background);background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.add_theme_stylebox_override("panel",style(Color("#101b26"),Color("#4a6775"),10))
	var outer=VBoxContainer.new();outer.add_theme_constant_override("separation",8);background.add_child(outer)
	var header=HBoxContainer.new();outer.add_child(header)
	header.add_child(title_label("REGISTRY EXPLORER",20,TEAL))
	var filler=Control.new();filler.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(filler)
	read_only_label=title_label("READ ONLY · EVIDENCE / MODEL DATA",12,MUTED);header.add_child(read_only_label)
	var close=small_button("×","Close registry");close.pressed.connect(hide);header.add_child(close)
	var toolbar=HBoxContainer.new();toolbar.add_theme_constant_override("separation",6);outer.add_child(toolbar)
	back_button=small_button("‹","Back (Alt+Left)");back_button.pressed.connect(go_back);toolbar.add_child(back_button)
	forward_button=small_button("›","Forward (Alt+Right)");forward_button.pressed.connect(go_forward);toolbar.add_child(forward_button)
	breadcrumb=title_label("",13,TEAL);breadcrumb.size_flags_horizontal=Control.SIZE_EXPAND_FILL;toolbar.add_child(breadcrumb)
	quick_filter=OptionButton.new();quick_filter.add_item("All");quick_filter.add_item("Missing");quick_filter.add_item("Not modeled");quick_filter.add_item("Catalog");quick_filter.tooltip_text="Filter registry by known coverage flags";toolbar.add_child(quick_filter);quick_filter.item_selected.connect(func(_i):_populate_navigation())
	search=LineEdit.new();search.placeholder_text="Search registry…";search.clear_button_enabled=true;search.custom_minimum_size.x=220;search.tooltip_text="Filter names, formula, record type, model status and IDs";toolbar.add_child(search)
	search_timer=Timer.new();search_timer.one_shot=true;search_timer.wait_time=.14;add_child(search_timer)
	search.text_changed.connect(func(_value):search_timer.start())
	search_timer.timeout.connect(_populate_navigation)
	search.text_submitted.connect(func(_value):_populate_navigation();var first=navigation.get_root().get_first_child() if navigation.get_root()!=null else null;_open_first(first))
	var split=HSplitContainer.new();split.size_flags_vertical=Control.SIZE_EXPAND_FILL;split.dragger_visibility=SplitContainer.DRAGGER_VISIBLE;outer.add_child(split)
	var left=VBoxContainer.new();left.custom_minimum_size.x=205;left.add_theme_constant_override("separation",4);split.add_child(left)
	left.add_child(title_label("REGISTRY TREE",12,MUTED))
	navigation=Tree.new();style_tree(navigation);left.add_child(navigation);navigation.item_selected.connect(_navigate_selected)
	var right=VBoxContainer.new();right.custom_minimum_size.x=280;right.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right.add_theme_constant_override("separation",5);split.add_child(right)
	var right_header=HBoxContainer.new();right.add_child(right_header)
	chemical_image=TextureRect.new();chemical_image.custom_minimum_size=Vector2(60,42);chemical_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;chemical_image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;right_header.add_child(chemical_image);chemical_image.hide()
	selected_title=title_label("Overview",18,TEXT);selected_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right_header.add_child(selected_title)
	chemical_formula=title_label("",14,TEAL);right_header.add_child(chemical_formula);chemical_formula.hide()
	status_label=title_label("",12,WARN);right_header.add_child(status_label)
	details=Tree.new();style_tree(details);details.columns=5;details.column_titles_visible=true
	var col_names=["Field","Value / reference","Type · unit","Evidence / status","Source"]
	var col_min=[180,135,102,108,74]
	for i in 5:
		details.set_column_title(i,col_names[i]);details.set_column_custom_minimum_width(i,col_min[i]);details.set_column_expand(i,i in [0,1,3,4])
	details.select_mode=Tree.SELECT_ROW
	details.item_selected.connect(_detail_selected);details.item_activated.connect(_detail_activated);details.button_clicked.connect(_detail_button)
	right.add_child(details)
	var inspect=PanelContainer.new();inspect.custom_minimum_size.y=88;inspect.add_theme_stylebox_override("panel",style(Color("#142631"),Color("#304c5a"),6));right.add_child(inspect)
	var inspect_rows=VBoxContainer.new();inspect_rows.add_theme_constant_override("separation",3);inspect.add_child(inspect_rows)
	var inspect_header=HBoxContainer.new();inspect_rows.add_child(inspect_header)
	var info_label=title_label("FIELD DETAIL",11,MUTED);info_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;inspect_header.add_child(info_label)
	open_button=small_button("Open reference →","Navigate to a linked entry");open_button.disabled=true;open_button.pressed.connect(func():if not selected_ref.is_empty():navigate(selected_ref));inspect_header.add_child(open_button)
	selected_info=RichTextLabel.new();selected_info.custom_minimum_size.y=55;selected_info.scroll_active=true;selected_info.selection_enabled=true;selected_info.add_theme_font_size_override("normal_font_size",12);selected_info.add_theme_color_override("default_color",TEXT);inspect_rows.add_child(selected_info)
	footer=title_label("Select an entry to inspect. Missing data is not a reaction prediction.",11,MUTED);outer.add_child(footer)
	var svg=Image.new();svg.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><path fill="none" stroke="#80d2c5" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M3 8h10m-4-4 4 4-4 4"/></svg>')
	link_icon=ImageTexture.create_from_image(svg)
	split.split_offset=225
	size_changed.connect(_responsive)
	built=true
func _responsive():
	if not built:return
	var narrow=size.x<820
	search.custom_minimum_size.x=120 if narrow else 220
	read_only_label.visible=size.x>=920
	if narrow!=narrow_columns:
		narrow_columns=narrow
		details.columns=3 if narrow else 5
		var names=["Field","Value / reference","Evidence / status"] if narrow else ["Field","Value / reference","Type · unit","Evidence / status","Source"]
		var widths=[132,130,100] if narrow else [180,135,102,108,74]
		for i in details.columns:
			details.set_column_title(i,names[i]);details.set_column_custom_minimum_width(i,widths[i]);details.set_column_expand(i,true)
		if index.records.has(current):_render_record(index.records[current])
func open_registry():
	if not index.load_data():
		footer.text="The compiled registry is unavailable in this build."
	else:
		if current.is_empty():
			_populate_navigation();navigate("overview")
		if current.is_empty():navigate("overview")
	var vp=get_parent().get_viewport().get_visible_rect().size
	var wanted=Vector2i(mini(1120,maxi(640,int(vp.x)-40)),mini(690,maxi(390,int(vp.y)-76)))
	popup_centered(wanted)
	_responsive()
func _input(event):
	if not visible or not event is InputEventKey or not event.pressed:return
	if event.keycode==KEY_ESCAPE:hide();set_input_as_handled();return
	if event.alt_pressed and event.keycode==KEY_LEFT:go_back();set_input_as_handled()
	if event.alt_pressed and event.keycode==KEY_RIGHT:go_forward();set_input_as_handled()
	if event.ctrl_pressed and event.keycode==KEY_F:search.grab_focus();set_input_as_handled()
func _status_color(s:String)->Color:
	var lower=s.to_lower()
	if "missing" in lower or "no data" in lower or "not_modeled" in lower or "unavailable" in lower:return RED
	if "approximate" in lower or "illustrative" in lower or "unknown" in lower or "uncharacterized" in lower or "catalog" in lower or "review" in lower or "audit" in lower:return WARN
	if "validated" in lower or "verified" in lower or "registered" in lower or "reference" in lower:return TEAL
	return MUTED
func _populate_navigation():
	if not index.loaded:return
	ignore_nav=true;navigation.clear();records_items.clear()
	var root=navigation.create_item()
	var filtered=quick_filter.selected>0
	var matches=index.matching(search.text,2000 if filtered else (500 if not search.text.strip_edges().is_empty() else 2000))
	if filtered:
		matches=matches.filter(func(id):
			var r:Dictionary=index.records[id];var st=str(r.status).to_lower()
			if quick_filter.selected==1:return int(r.data.get("expected_missing_count",0))>0 or "missing" in st or "uncharacterized" in st
			if quick_filter.selected==2:return "not modeled" in st or "not_modeled" in st or "unsupported" in st
			return "catalog" in st)
	var categories={}
	var order=["Overview","Substances","Interactions / reactions","Optical / material data","Phase equilibrium","Model coverage","Sources","Field definitions"]
	# Always render categories in a stable, meaningful order.
	var grouped:Dictionary={}
	for id in matches:
		var r:Dictionary=index.records[id]
		if not grouped.has(r.category):grouped[r.category]=[]
		grouped[r.category].append(id)
	var query=not search.text.strip_edges().is_empty() or filtered
	for category in order:
		if not grouped.has(category):continue
		var bucket:Array=grouped[category]
		if category=="Overview":
			for id in bucket:_nav_leaf(root,id)
			continue
		var node=navigation.create_item(root);node.set_text(0,category+"  ("+str(bucket.size())+")");node.set_custom_color(0,TEAL);node.set_selectable(0,false)
		categories[category]=node
		node.collapsed=not query and category!="Substances"
		var groups={}
		bucket.sort_custom(func(a,b):return str(index.records[a].title).to_lower()<str(index.records[b].title).to_lower())
		for id in bucket:
			var r:Dictionary=index.records[id];var current_parent=node
			if not query and not str(r.group).is_empty():
				for part in str(r.group).split(" / "):
					var key=str(current_parent.get_instance_id())+":"+part
					if not groups.has(key):
						var subgroup=navigation.create_item(current_parent);subgroup.set_text(0,part);subgroup.set_custom_color(0,MUTED);subgroup.set_selectable(0,false);subgroup.collapsed=true;groups[key]=subgroup
					current_parent=groups[key]
			_nav_leaf(current_parent,id)
	if query:
		footer.text="%d matching entries%s · Activate a row to follow references."%[matches.size()," (first 500)" if matches.size()>=500 else ""]
	else:
		footer.text="Select an entry · Arrow buttons open references · Alt+Left / Right to navigate."
	_select_tree(current)
	ignore_nav=false
func _nav_leaf(parent:TreeItem,id:String):
	var r:Dictionary=index.records[id]
	var item=navigation.create_item(parent);item.set_text(0,str(r.title));item.set_text_overrun_behavior(0,TextServer.OVERRUN_TRIM_ELLIPSIS);item.set_metadata(0,id);item.set_tooltip_text(0,str(r.title)+"\n"+id+"\n"+str(r.status));records_items[id]=item
func _open_first(first:TreeItem):
	var item=first
	while item!=null:
		var id=item.get_metadata(0)
		if id is String and index.records.has(id):navigate(id);return
		var child=item.get_first_child()
		if child!=null and not item.collapsed:item=child
		else:
			var next=item.get_next()
			while next==null and item.get_parent()!=null:
				item=item.get_parent();next=item.get_next()
			item=next
func _select_tree(id:String):
	if not records_items.has(id):return
	var node:TreeItem=records_items[id]
	var p=node.get_parent()
	while p!=null:p.collapsed=false;p=p.get_parent()
	node.select(0);navigation.scroll_to_item(node)
func _navigate_selected():
	if ignore_nav:return
	var item=navigation.get_selected()
	if item!=null:
		var id=item.get_metadata(0)
		if id is String:navigate(id)
func navigate(id:String,remember:bool=true):
	if not index.records.has(id):return
	if remember and (current!=id or history.is_empty()):
		if history_position+1<history.size():history.resize(history_position+1)
		history.append(id);history_position=history.size()-1
	current=id
	ignore_nav=true;_select_tree(id);ignore_nav=false
	_render_record(index.records[id])
	_update_history()
func go_back():
	if history_position<=0:return
	history_position-=1;navigate(history[history_position],false)
func go_forward():
	if history_position+1>=history.size():return
	history_position+=1;navigate(history[history_position],false)
func _update_history():
	back_button.disabled=history_position<=0;forward_button.disabled=history_position+1>=history.size()
func _render_record(r:Dictionary):
	breadcrumb.text=str(r.category)+" / "+str(r.title)
	selected_title.text=str(r.title);selected_title.tooltip_text=str(r.id)
	status_label.text=str(r.status).replace("_"," ");status_label.add_theme_color_override("font_color",_status_color(str(r.status)))
	details.clear();var root=details.create_item()
	chemical_image.hide();chemical_formula.hide()
	var priority:Array=[]
	if str(r.id).begins_with("substance:"):
		chemical_image.texture=CAT.texture(str(r.title));chemical_image.visible=chemical_image.texture!=null
		chemical_formula.text=str(r.data.get("formula",""));chemical_formula.visible=not chemical_formula.text.is_empty()
		priority=["formula","phase","model_coverage_status","expected_missing_count","related_interactions","expected_missing_or_external_fields","properties","optical_references","phase_equilibrium_reference","coverage","classification","mayr","pair_coverage_index"]
	elif str(r.id).begins_with("interaction:"):
		priority=["kind","status","participants","products","phases","notes","visual_result","source"]
	for key in priority:
		if r.data.has(key):_row(root,key,r.data[key],0)
	for key in r.data:
		if not priority.has(key):_row(root,str(key),r.data[key],0)
	selected_ref="";open_button.disabled=true
	selected_info.text="Record "+str(r.id)+"\nSelect a field to view its full value, evidence and source. Arrow buttons follow references."
func _type_unit(key:String,v:Variant,unit:String="")->String:
	var t="Null" if v==null else ("Object" if v is Dictionary else ("Array" if v is Array else ("Boolean" if v is bool else ("Number" if v is float or v is int else "Text"))))
	var actual=unit if not unit.is_empty() else str(DATA.UNITS.get(key,""))
	return t+(" · "+actual if not actual.is_empty() else "")
func _row(parent:TreeItem,key:String,v:Variant,depth:int):
	var item=details.create_item(parent)
	var caption=DATA.label(key) if not key.begins_with("[") else key
	var value=v;var status="";var source="";var unit="";var is_value_record=false
	if v is Dictionary and v.has("value"):
		is_value_record=true;value=v.value;status=str(v.get("evidence",v.get("status","")));source=str(v.get("source",""));unit=str(v.get("unit",""))
	elif v is Dictionary:
		status=str(v.get("status",v.get("evidence","")));source=str(v.get("source",""))
		if v.has("entry"):value=str(v.get("name",v.entry))
	if DATA.is_empty_value(value) or (value is String and value=="No data"):
		if status.is_empty():status="No data"
	var ref=index.resolve(value)
	if v is Dictionary and v.has("entry"):ref=index.resolve(v.entry)
	var fref=index.field_link(key)
	var sref=index.resolve(source)
	if key in ["source","rules_source"] and value is String:ref=index.resolve(value)
	var display=DATA.short(value)
	if not ref.is_empty() and index.records.has(ref) and not is_value_record and key not in ["source","rules_source"]:display=str(index.records[ref].title)
	item.set_text(0,caption);item.set_text(1,display.replace("\n"," "))
	var type_description=_type_unit(key,value,unit)
	if narrow_columns:
		item.set_text(2,status.replace("_"," ") if not status.is_empty() else type_description);item.set_custom_color(2,_status_color(status))
	else:
		item.set_text(2,type_description);item.set_text(3,status.replace("_"," "));item.set_text(4,"Reference" if not sref.is_empty() else source)
		item.set_custom_color(2,MUTED);item.set_custom_color(3,_status_color(status))
	if DATA.is_empty_value(value) or (value is String and value=="No data"):item.set_custom_color(1,RED)
	for col in details.columns:item.set_text_overrun_behavior(col,TextServer.OVERRUN_TRIM_ELLIPSIS)
	item.set_tooltip_text(0,key);item.set_tooltip_text(1,display);item.set_tooltip_text(2,type_description+" · "+status)
	if not narrow_columns:item.set_tooltip_text(3,status);item.set_tooltip_text(4,source)
	item.set_metadata(0,{"key":key,"value":display,"status":status,"source":source,"type":type_description,"ref":ref,"field_ref":fref,"source_ref":sref})
	if not fref.is_empty() and fref!=current:item.add_button(0,link_icon,1,false,"Open field definition: "+key)
	if not ref.is_empty() and ref!=current:
		item.add_button(1,link_icon,2,false,"Open linked registry entry");item.set_custom_color(1,TEAL)
	if not sref.is_empty() and sref!=current:
		var source_col=2 if narrow_columns else 4;item.add_button(source_col,link_icon,3,false,"Open evidence source: "+source);item.set_custom_color(source_col,TEAL)
	if depth>=10:return
	if v is Dictionary:
		# Each nested key, even a new schema extension, stays visible.
		for child in v:
			if is_value_record and child in ["value","evidence","status","source","unit"]:continue
			if v.has("entry") and child in ["entry","name","status"]:continue
			_row(item,str(child),v[child],depth+1)
		item.collapsed=depth>0 or key in ["classification","mayr","coverage","identity_pairs","liquid_binary_pairs","registry_entries","used_by","referenced_by"]
	elif v is Array:
		for i in v.size():
			var item_label="[%d]"%(i+1)
			if v[i] is Dictionary and v[i].has("name"):item_label=str(v[i].name)
			_row(item,item_label,v[i],depth+1)
		item.collapsed=depth>0 or v.size()>8
func _detail_selected():
	var item=details.get_selected()
	if item==null:return
	var data=item.get_metadata(0)
	if not data is Dictionary:return
	selected_ref=str(data.ref)
	if selected_ref.is_empty():selected_ref=str(data.source_ref)
	if selected_ref.is_empty():selected_ref=str(data.field_ref)
	open_button.disabled=selected_ref.is_empty() or selected_ref==current
	selected_info.text=str(data.key)+" · "+str(data.type)+"\n"+str(data.value)
	if not str(data.status).is_empty():selected_info.text+="\nEvidence: "+str(data.status)
	if not str(data.source).is_empty():selected_info.text+="\nSource: "+str(data.source)
func _detail_activated():
	var item=details.get_selected()
	if item==null:return
	var data=item.get_metadata(0)
	if data is Dictionary and not str(data.ref).is_empty() and data.ref!=current:navigate(data.ref)
	elif item.get_child_count()>0:item.collapsed=not item.collapsed
func _detail_button(item:TreeItem,_column:int,id:int,_mouse_button:int):
	var data=item.get_metadata(0)
	if not data is Dictionary:return
	var dest=str(data.field_ref if id==1 else data.ref if id==2 else data.source_ref)
	if not dest.is_empty():navigate(dest)
