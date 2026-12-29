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
var mobile_mode=false
var mobile_details=false
var header_title:Label
var header:HBoxContainer
var close_button:Button
var browse_button:Button
var toolbar:HBoxContainer
var search_row:HBoxContainer
var split:HSplitContainer
var left:VBoxContainer
var right:VBoxContainer
var inspect:PanelContainer
var header_status_row:HBoxContainer
var detail_columns=5
var touch_start:Dictionary={}
var mouse_start:Dictionary={}
var last_touch_ms=-1000
var resizing=false
# A real root-viewport overlay on phones/tablets, not an embedded desktop
# Window. No window DPI scaling, splitters, indented trees or column minima.
var mobile_root:Control
var mobile_header:Label
var mobile_back:Button
var mobile_search:LineEdit
var mobile_category:OptionButton
var mobile_filter:OptionButton
var mobile_browse:VBoxContainer
var mobile_detail_scroll:ScrollContainer
var mobile_list_scroll:ScrollContainer
var mobile_list:VBoxContainer
var mobile_grid:GridContainer
var mobile_columns:HBoxContainer
var catalog_wide=false
var web_registry_open=false
var web_close_callback:JavaScriptObject
var mobile_record:VBoxContainer
var mobile_count:Label
var mobile_search_timer:Timer
var mobile_results:Array=[]
var mobile_buttons:Dictionary={}
var mobile_rendered=0
const MOBILE_PAGE=80
const MOBILE_CATEGORIES=["","Overview","Substances","Interactions / reactions","Optical / material data","Phase equilibrium","Model coverage","Sources","Field definitions"]

func _ready():
	title="ChemLab · Registry Explorer"
	transient=true;exclusive=true;unresizable=false
	min_size=Vector2i(640,390)
	close_requested.connect(close_registry)
	visibility_changed.connect(func():if visible:grab_focus())
	build_ui()
	build_mobile_ui()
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
	header=HBoxContainer.new();outer.add_child(header)
	header_title=title_label("REGISTRY EXPLORER",20,TEAL);header.add_child(header_title)
	var filler=Control.new();filler.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(filler)
	read_only_label=title_label("READ ONLY · EVIDENCE / MODEL DATA",12,MUTED);header.add_child(read_only_label)
	close_button=small_button("x","Close registry");close_button.pressed.connect(close_registry);header.add_child(close_button)
	toolbar=HBoxContainer.new();toolbar.add_theme_constant_override("separation",6);outer.add_child(toolbar)
	back_button=small_button("‹","Back (Alt+Left)");back_button.pressed.connect(go_back);toolbar.add_child(back_button)
	browse_button=small_button("Browse","Return to registry tree");browse_button.pressed.connect(_show_browse);toolbar.add_child(browse_button);browse_button.hide()
	forward_button=small_button("›","Forward (Alt+Right)");forward_button.pressed.connect(go_forward);toolbar.add_child(forward_button)
	breadcrumb=title_label("",13,TEAL);breadcrumb.size_flags_horizontal=Control.SIZE_EXPAND_FILL;toolbar.add_child(breadcrumb)
	quick_filter=OptionButton.new();quick_filter.add_item("All");quick_filter.add_item("Missing");quick_filter.add_item("Not modeled");quick_filter.add_item("Catalog");quick_filter.tooltip_text="Filter registry by known coverage flags";toolbar.add_child(quick_filter);quick_filter.item_selected.connect(func(_i):_populate_navigation())
	search=LineEdit.new();search.placeholder_text="Search registry…";search.clear_button_enabled=true;search.custom_minimum_size.x=220;search.tooltip_text="Filter names, formula, record type, model status and IDs";toolbar.add_child(search)
	search_row=HBoxContainer.new();search_row.add_theme_constant_override("separation",6);outer.add_child(search_row);search_row.hide()
	search_timer=Timer.new();search_timer.one_shot=true;search_timer.wait_time=.14;add_child(search_timer)
	search.text_changed.connect(func(_value):search_timer.start())
	search_timer.timeout.connect(_populate_navigation)
	search.text_submitted.connect(func(_value):_populate_navigation();var first=navigation.get_root().get_first_child() if navigation.get_root()!=null else null;_open_first(first))
	split=HSplitContainer.new();split.size_flags_vertical=Control.SIZE_EXPAND_FILL;split.dragger_visibility=SplitContainer.DRAGGER_VISIBLE;outer.add_child(split)
	left=VBoxContainer.new();left.custom_minimum_size.x=205;left.size_flags_horizontal=Control.SIZE_EXPAND_FILL;left.add_theme_constant_override("separation",4);split.add_child(left)
	left.add_child(title_label("REGISTRY TREE",12,MUTED))
	navigation=Tree.new();style_tree(navigation);left.add_child(navigation);navigation.item_selected.connect(_navigate_selected);navigation.gui_input.connect(_tree_input.bind(navigation,true))
	right=VBoxContainer.new();right.custom_minimum_size.x=280;right.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right.add_theme_constant_override("separation",5);split.add_child(right)
	var right_header=HBoxContainer.new();right.add_child(right_header)
	chemical_image=TextureRect.new();chemical_image.custom_minimum_size=Vector2(60,42);chemical_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;chemical_image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;right_header.add_child(chemical_image);chemical_image.hide()
	selected_title=title_label("Overview",18,TEXT);selected_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right_header.add_child(selected_title)
	chemical_formula=title_label("",14,TEAL);right_header.add_child(chemical_formula);chemical_formula.hide()
	status_label=title_label("",12,WARN);right_header.add_child(status_label)
	header_status_row=HBoxContainer.new();right.add_child(header_status_row);header_status_row.hide()
	details=Tree.new();style_tree(details);details.columns=5;details.column_titles_visible=true
	var col_names=["Field","Value / reference","Type · unit","Evidence / status","Source"]
	var col_min=[180,135,102,108,74]
	for i in 5:
		details.set_column_title(i,col_names[i]);details.set_column_custom_minimum_width(i,col_min[i]);details.set_column_expand(i,i in [0,1,3,4])
	details.select_mode=Tree.SELECT_ROW
	details.item_selected.connect(_detail_selected);details.item_activated.connect(_detail_activated);details.button_clicked.connect(_detail_button);details.gui_input.connect(_tree_input.bind(details,false))
	right.add_child(details)
	inspect=PanelContainer.new();inspect.custom_minimum_size.y=88;inspect.add_theme_stylebox_override("panel",style(Color("#142631"),Color("#304c5a"),6));right.add_child(inspect)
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
	get_parent().get_viewport().size_changed.connect(_root_resized)
	LabShell.compact_layout_changed.connect(_on_compact_changed)
	built=true
func build_mobile_ui():
	# Parent is LabShell (the root CanvasLayer); this control follows its
	# viewport logical pixels in portrait/landscape and browser zoom.
	mobile_root=Control.new();get_parent().add_child.call_deferred(mobile_root)
	# _ready executes while the parent's child list is still being constructed.
	_finish_mobile_ui.call_deferred()
func _finish_mobile_ui():
	if not is_instance_valid(mobile_root) or not mobile_root.is_inside_tree():return
	mobile_root.name="MobileRegistry";mobile_root.theme=theme;mobile_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mobile_root.z_index=100;mobile_root.clip_contents=true;mobile_root.mouse_filter=Control.MOUSE_FILTER_STOP;mobile_root.hide()
	var backdrop=PanelContainer.new();mobile_root.add_child(backdrop);backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_theme_stylebox_override("panel",style(Color("#101b26"),Color("#304553"),5))
	var stack=VBoxContainer.new();stack.add_theme_constant_override("separation",5);backdrop.add_child(stack)
	var top=HBoxContainer.new();top.add_theme_constant_override("separation",5);stack.add_child(top)
	mobile_back=small_button("‹ List","Return to search and list");mobile_back.custom_minimum_size=Vector2(58,42);mobile_back.pressed.connect(_show_browse);top.add_child(mobile_back);mobile_back.hide()
	mobile_header=title_label("Registry",19,TEAL);mobile_header.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_header.clip_text=true;top.add_child(mobile_header)
	var close=small_button("Close","Close registry");close.custom_minimum_size=Vector2(60,42);close.pressed.connect(close_registry);top.add_child(close)
	mobile_columns=HBoxContainer.new();mobile_columns.size_flags_vertical=Control.SIZE_EXPAND_FILL;mobile_columns.add_theme_constant_override("separation",8);stack.add_child(mobile_columns)
	mobile_browse=VBoxContainer.new();mobile_browse.size_flags_vertical=Control.SIZE_EXPAND_FILL;mobile_browse.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_browse.size_flags_stretch_ratio=.82;mobile_browse.add_theme_constant_override("separation",4);mobile_columns.add_child(mobile_browse)
	mobile_search=LineEdit.new();mobile_search.placeholder_text="Search registry";mobile_search.clear_button_enabled=true;mobile_search.custom_minimum_size.y=40;mobile_search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_browse.add_child(mobile_search)
	var filters=HBoxContainer.new();filters.add_theme_constant_override("separation",5);mobile_browse.add_child(filters)
	mobile_category=OptionButton.new();mobile_category.fit_to_longest_item=false;mobile_category.clip_text=true;mobile_category.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_category.custom_minimum_size.y=38
	for label in ["All categories","Overview","Substances","Interactions","Optics / materials","Phase equilibrium","Coverage","Sources","Field definitions"]:mobile_category.add_item(label)
	filters.add_child(mobile_category)
	mobile_filter=OptionButton.new();mobile_filter.fit_to_longest_item=false;mobile_filter.clip_text=true;mobile_filter.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_filter.custom_minimum_size.y=38
	for label in ["All evidence","Missing","Not modeled","Catalog"]:mobile_filter.add_item(label)
	filters.add_child(mobile_filter)
	mobile_count=title_label("",11,MUTED);mobile_count.clip_text=true;mobile_browse.add_child(mobile_count)
	mobile_list_scroll=preload("res://lab_touch_scroll.gd").new();mobile_list_scroll.scroll_deadzone=12;mobile_list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;mobile_list_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO;mobile_list_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;mobile_browse.add_child(mobile_list_scroll)
	mobile_list=VBoxContainer.new();mobile_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_list.add_theme_constant_override("separation",4);mobile_list_scroll.add_child(mobile_list)
	mobile_grid=GridContainer.new();mobile_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_grid.add_theme_constant_override("h_separation",5);mobile_grid.add_theme_constant_override("v_separation",5);mobile_list.add_child(mobile_grid)
	mobile_detail_scroll=preload("res://lab_touch_scroll.gd").new();mobile_detail_scroll.scroll_deadzone=12;mobile_detail_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;mobile_detail_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO;mobile_detail_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;mobile_detail_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_detail_scroll.size_flags_stretch_ratio=1.18;mobile_columns.add_child(mobile_detail_scroll);mobile_detail_scroll.hide()
	mobile_record=VBoxContainer.new();mobile_record.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mobile_record.add_theme_constant_override("separation",5);mobile_detail_scroll.add_child(mobile_record)
	mobile_search_timer=Timer.new();mobile_search_timer.wait_time=.13;mobile_search_timer.one_shot=true;mobile_root.add_child(mobile_search_timer)
	mobile_search.text_changed.connect(func(_v):mobile_search_timer.start())
	mobile_search_timer.timeout.connect(_populate_mobile_list)
	mobile_search.text_submitted.connect(func(_v):_populate_mobile_list();mobile_search.release_focus())
	mobile_category.item_selected.connect(func(_i):_populate_mobile_list())
	mobile_filter.item_selected.connect(func(_i):_populate_mobile_list())

func _mobile_wanted()->bool:
	var vp=get_parent().get_viewport().get_visible_rect().size
	if LabShell.compact_layout or vp.x<940. or vp.y<590.:return true
	# Some Android desktop-site UAs still report touch and a phone-size CSS screen.
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("/Android|iPhone|iPad/i.test(navigator.userAgent) || (navigator.maxTouchPoints>1 && Math.min(screen.width,screen.height)<=900)"))
	return OS.has_feature("mobile")
func is_open()->bool:
	return web_registry_open or visible or (is_instance_valid(mobile_root) and mobile_root.visible)
func close_registry():
	if web_registry_open:
		web_registry_open=false
		var win=JavaScriptBridge.get_interface("window")
		if win!=null:win.chemlabRegistryClose()
	hide()
	if is_instance_valid(mobile_root):mobile_root.hide()
	if is_instance_valid(mobile_search):mobile_search.release_focus()
func mobile_escape():
	if not mobile_mode or not is_open():return
	if mobile_details:_show_browse()
	else:close_registry()
func _on_compact_changed(_on:bool):
	if is_open():_root_resized.call_deferred()
func _root_resized():
	if not is_open() or resizing or web_registry_open:return
	if mobile_mode:
		_layout_catalog();return
	var want=_mobile_wanted()
	if want==mobile_mode:
		if not want:_responsive()
		return
	resizing=true;close_registry();mobile_mode=want
	if want:
		mobile_root.show();_populate_mobile_list()
		if not current.is_empty() and current!="overview":_render_mobile_record(index.records[current]);_show_details()
		else:_show_browse()
	else:
		_populate_navigation();navigate(current if not current.is_empty() else "overview",false);popup_centered(_desktop_size());_responsive()
	resizing=false
func _desktop_size()->Vector2i:
	var vp=get_parent().get_viewport().get_visible_rect().size
	return Vector2i(mini(1120,maxi(640,int(vp.x)-40)),mini(690,maxi(390,int(vp.y)-76)))
func _show_browse():
	if not mobile_mode or not is_instance_valid(mobile_browse):return
	mobile_details=false;mobile_browse.show();mobile_detail_scroll.visible=catalog_wide;mobile_back.hide();mobile_header.text="Registry"
func _show_details():
	if not mobile_mode or not is_instance_valid(mobile_browse):return
	mobile_details=true;mobile_browse.visible=catalog_wide;mobile_detail_scroll.show();mobile_back.visible=not catalog_wide;mobile_header.text="Registry entry"
	mobile_search.release_focus();mobile_detail_scroll.scroll_vertical=0
func _responsive():
	if not built or mobile_mode:return
	var narrow=size.x<820;var wanted=3 if narrow else 5
	search.custom_minimum_size.x=120 if narrow else 220
	read_only_label.visible=size.x>=920
	narrow_columns=wanted<5
	if detail_columns!=wanted:
		detail_columns=wanted;details.columns=wanted
		var names=["Field","Value / reference","Evidence / status"] if wanted==3 else ["Field","Value / reference","Type · unit","Evidence / status","Source"]
		var widths=[132,130,100] if wanted==3 else [180,135,102,108,74]
		for i in details.columns:
			details.set_column_title(i,names[i]);details.set_column_custom_minimum_width(i,widths[i]);details.set_column_expand(i,true)
		if index.records.has(current):_render_record(index.records[current])
func _layout_catalog():
	if not is_instance_valid(mobile_grid):return
	var vp=get_parent().get_viewport().get_visible_rect().size
	catalog_wide=vp.x>=940. and vp.y>=590. and not LabShell.compact_layout
	var width=(vp.x*.39 if catalog_wide else vp.x)-30.
	mobile_grid.columns=maxi(1,int(width/132.))
	mobile_browse.visible=catalog_wide or not mobile_details
	mobile_detail_scroll.visible=catalog_wide or mobile_details
	mobile_back.visible=not catalog_wide and mobile_details
func _web_closed(args):
	if args.is_empty() or str(args[0])=="close":web_registry_open=false;return
	if str(args[0])=="record" and args.size()>1 and web_registry_open:
		var id=str(args[1])
		if index.records.has(id):
			var win=JavaScriptBridge.get_interface("window")
			win.chemlabRegistryRecord(JSON.stringify(index.records[id]))
func _web_catalog()->Dictionary:
	var summaries={}
	for id in index.records:
		var r:Dictionary=index.records[id]
		var d:Dictionary=r.data
		summaries[id]={"id":id,"title":r.title,"category":r.category,"group":r.group,"status":r.status,"hidden":r.hidden,"data":{"formula":d.get("formula",""),"phase":d.get("phase",""),"expected_missing_count":d.get("expected_missing_count",0)}}
	return summaries
func open_registry():
	if not index.load_data():
		footer.text="The compiled registry is unavailable in this build."
	if current.is_empty():current="overview";history=["overview"];history_position=0
	if OS.has_feature("web"):
		var win=JavaScriptBridge.get_interface("window")
		if win!=null and bool(JavaScriptBridge.eval("typeof window.chemlabRegistryOpen === 'function'")):
			web_close_callback=JavaScriptBridge.create_callback(_web_closed)
			var payload=JSON.stringify({"records":_web_catalog(),"aliases":index.aliases,"labels":DATA.LABELS,"units":DATA.UNITS})
			web_registry_open=true
			if bool(win.chemlabRegistryOpen(payload,web_close_callback)):return
			web_registry_open=false
	# Native builds use the same compact catalog and a responsive browse/detail split.
	mobile_mode=true
	hide();mobile_root.show();_layout_catalog();_populate_mobile_list();_show_browse()
	if catalog_wide:_render_mobile_record(index.records[current])

func _clear_children(parent:Node):
	for child in parent.get_children():parent.remove_child(child);child.queue_free()
func _mobile_match(id:String)->bool:
	var r:Dictionary=index.records[id]
	var cat:String=MOBILE_CATEGORIES[mobile_category.selected]
	if not cat.is_empty() and r.category!=cat:return false
	var st=str(r.status).to_lower()
	match mobile_filter.selected:
		1:return int(r.data.get("expected_missing_count",0))>0 or "missing" in st or "uncharacterized" in st
		2:return "not modeled" in st or "not_modeled" in st or "unsupported" in st
		3:return "catalog" in st
	return true
func _populate_mobile_list():
	if not is_instance_valid(mobile_list):return
	_clear_children(mobile_grid)
	var more=mobile_list.get_node_or_null("More")
	if more!=null:mobile_list.remove_child(more);more.queue_free()
	mobile_buttons.clear();mobile_rendered=0
	if not index.loaded or index.registry.is_empty():
		mobile_count.text="Compiled registry unavailable";return
	mobile_results=index.matching(mobile_search.text,index.records.size()).filter(_mobile_match)
	mobile_results.sort_custom(func(a,b):
		var ra:Dictionary=index.records[a];var rb:Dictionary=index.records[b]
		var ca=MOBILE_CATEGORIES.find(ra.category);var cb=MOBILE_CATEGORIES.find(rb.category)
		return ca<cb if ca!=cb else str(ra.title).to_lower()<str(rb.title).to_lower())
	mobile_list_scroll.scroll_vertical=0
	_mobile_more()
func _mobile_more():
	var prev=mobile_list.get_node_or_null("More")
	if prev!=null:mobile_list.remove_child(prev);prev.queue_free()
	var stop=mini(mobile_results.size(),mobile_rendered+MOBILE_PAGE)
	for n in range(mobile_rendered,stop):
		var id:String=mobile_results[n];var r:Dictionary=index.records[id]
		var formula=str(r.data.get("formula",""));var phase=str(r.data.get("phase",r.group))
		var sub=phase if formula.is_empty() else formula+" · "+phase
		var b=small_button(str(r.title)+"\n"+sub,str(r.category)+" / "+str(r.status));b.custom_minimum_size.y=58
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT;b.clip_text=true;b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(navigate.bind(id));mobile_grid.add_child(b);mobile_buttons[id]=b
	mobile_rendered=stop
	mobile_count.text="%d / %d records"%[mobile_rendered,mobile_results.size()]
	if mobile_rendered<mobile_results.size():
		var more=small_button("Show more","Load the next records");more.name="More";more.custom_minimum_size.y=42;more.pressed.connect(_mobile_more);mobile_list.add_child(more)
	elif mobile_rendered==0:
		mobile_grid.add_child(_mobile_text("No matching records.",14,MUTED))
func _mobile_text(value:String,px:int,color:Color=TEXT)->Label:
	var l=Label.new();l.text=value;l.add_theme_font_size_override("font_size",px);l.add_theme_color_override("font_color",color)
	l.autowrap_mode=TextServer.AUTOWRAP_ARBITRARY;l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.clip_text=true
	return l
func _mobile_ref(parent:Control,text_value:String,id:String):
	if id.is_empty() or id==current or not index.records.has(id):return
	var b=small_button(text_value,"Open "+str(index.records[id].title));b.clip_text=true;b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;b.custom_minimum_size.y=35;b.alignment=HORIZONTAL_ALIGNMENT_LEFT;b.pressed.connect(navigate.bind(id));parent.add_child(b)
func _render_mobile_record(r:Dictionary):
	if not is_instance_valid(mobile_record):return
	_clear_children(mobile_record)
	mobile_record.add_child(_mobile_text(str(r.title),19,TEXT))
	mobile_record.add_child(_mobile_text(str(r.category)+" / "+str(r.id),11,MUTED))
	if not str(r.status).is_empty():mobile_record.add_child(_mobile_text(str(r.status).replace("_"," "),12,_status_color(str(r.status))))
	if str(r.id).begins_with("substance:"):
		var icon=CAT.texture(str(r.title))
		if icon!=null:
			var image=TextureRect.new();image.texture=icon;image.custom_minimum_size=Vector2(0,72);image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;mobile_record.add_child(image)
	var keys:Array=r.data.keys()
	var priority=["formula","phase","model_coverage_status","expected_missing_count","related_interactions","expected_missing_or_external_fields","properties","optical_references","phase_equilibrium_reference","coverage","classification","mayr","pair_coverage_index","kind","status","participants","products","phases","provenance","derivation_method","derivation_domain","derivation_uncertainty","references","notes","visual_result","source"]
	for key in priority:
		if keys.has(key):_mobile_field(mobile_record,key,r.data[key],0);keys.erase(key)
	for key in keys:_mobile_field(mobile_record,str(key),r.data[key],0)
	mobile_detail_scroll.scroll_vertical=0
func _mobile_field(parent:VBoxContainer,key:String,v:Variant,depth:int):
	var card=PanelContainer.new();card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel",style(Color("#142631"),Color("#304c5a"),4));parent.add_child(card)
	var rows=VBoxContainer.new();rows.add_theme_constant_override("separation",3);card.add_child(rows)
	rows.add_child(_mobile_text(DATA.label(key) if not key.begins_with("[") else key,13,TEAL))
	var value=v;var status="";var source="";var unit=""
	if v is Dictionary:
		if v.has("value"):value=v.value
		elif v.has("entry"):value=str(v.get("name",v.entry))
		status=str(v.get("evidence",v.get("status","")));source=str(v.get("source",""));unit=str(v.get("unit",""))
		var provenance=str(v.get("provenance",""))
		if not provenance.is_empty():status=(status+" / " if not status.is_empty() else "")+provenance
	if DATA.is_empty_value(value) or (value is String and value=="No data"):
		if status.is_empty():status="No data"
	rows.add_child(_mobile_text(DATA.short(value),13,RED if DATA.is_empty_value(value) else TEXT))
	var type_text=_type_unit(key,value,unit)
	rows.add_child(_mobile_text(type_text+((" · "+status.replace("_"," ")) if not status.is_empty() else ""),11,_status_color(status) if not status.is_empty() else MUTED))
	if not source.is_empty():rows.add_child(_mobile_text("Source: "+source,11,MUTED))
	var ref=index.resolve(v.entry if v is Dictionary and v.has("entry") else value)
	_mobile_ref(rows,"Open linked record ›",ref)
	_mobile_ref(rows,"Evidence source ›",index.resolve(source))
	_mobile_ref(rows,"Field definition ›",index.field_link(key))
	# Lazy recursive sections preserve all original fields (including new schema
	# extensions) without generating thousands of controls before users need them.
	if v is Dictionary or v is Array:
		var count=v.size()
		if count==0:return
		var expand=small_button("Show %d fields / entries ›"%count,"Expand nested data");expand.clip_text=true;expand.custom_minimum_size.y=36;expand.alignment=HORIZONTAL_ALIGNMENT_LEFT;rows.add_child(expand)
		var children=VBoxContainer.new();children.size_flags_horizontal=Control.SIZE_EXPAND_FILL;children.add_theme_constant_override("separation",3);rows.add_child(children);children.hide()
		expand.pressed.connect(func():
			if children.visible:children.hide();expand.text="Show %d fields / entries ›"%count;return
			if children.get_child_count()==0:
				if v is Dictionary:
					for child in v:_mobile_field(children,str(child),v[child],depth+1)
				else:
					for i in v.size():
						var caption=str(v[i].get("name","[%d]"%(i+1))) if v[i] is Dictionary else "[%d]"%(i+1)
						_mobile_field(children,caption,v[i],depth+1)
			children.show();expand.text="Hide nested data")

# Switch pages only on a completed tap. A drag scrolls the Tree without
# navigating from the item selected at the beginning of a swipe.
func _tree_input(event:InputEvent,tree:Tree,is_navigation:bool):
	if not mobile_mode:return
	var key=tree.get_instance_id()
	if event is InputEventScreenTouch:
		last_touch_ms=Time.get_ticks_msec()
		if event.pressed:touch_start[key]={"position":event.position,"dragged":false}
		elif touch_start.has(key):
			var gesture=touch_start[key];touch_start.erase(key)
			if is_navigation and not gesture.dragged and event.position.distance_to(gesture.position)<12.:
				_tap_record(tree,event.position)
	elif event is InputEventScreenDrag and touch_start.has(key):
		last_touch_ms=Time.get_ticks_msec()
		var gesture=touch_start[key]
		if gesture.dragged or event.position.distance_to(gesture.position)>9.:
			gesture.dragged=true
			var scrollbar=tree.get_v_scroll_bar()
			scrollbar.value-=event.relative.y
			tree.accept_event()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and Time.get_ticks_msec()-last_touch_ms>450:
		if event.pressed:mouse_start[key]=event.position
		elif mouse_start.has(key):
			var at:Vector2=mouse_start[key];mouse_start.erase(key)
			if is_navigation and event.position.distance_to(at)<10.:_tap_record(tree,event.position)

func _tap_record(tree:Tree,where:Vector2):
	var item=tree.get_item_at_position(where)
	if item!=null:
		var id=item.get_metadata(0)
		if id is String and index.records.has(id):navigate.call_deferred(id)
func _input(event):
	if not visible or not event is InputEventKey or not event.pressed:return
	if event.keycode==KEY_ESCAPE:
		if mobile_mode and mobile_details:_show_browse()
		else:hide()
		set_input_as_handled();return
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
	if mobile_mode:
		footer.text="%d matching entries"%matches.size() if query else "Tap a record to open."
	elif query:
		footer.text="%d matching entries%s · Activate a row to follow references."%[matches.size()," (first 500)" if matches.size()>=500 else ""]
	else:
		footer.text="Select an entry · Arrow buttons open references · Alt+Left / Right to navigate."
	_select_tree(current)
	ignore_nav=false
func _nav_leaf(parent:TreeItem,id:String):
	var r:Dictionary=index.records[id]
	var item=navigation.create_item(parent);item.set_custom_minimum_height(24 if mobile_mode else 0);item.set_text(0,str(r.title));item.set_text_overrun_behavior(0,TextServer.OVERRUN_TRIM_ELLIPSIS);item.set_metadata(0,id);item.set_tooltip_text(0,str(r.title)+"\n"+id+"\n"+str(r.status));records_items[id]=item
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
	if ignore_nav or mobile_mode:return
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
	if mobile_mode:
		_render_mobile_record(index.records[id]);_show_details();return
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
		chemical_formula.custom_minimum_size.x=48 if mobile_mode else 0
		priority=["formula","phase","model_coverage_status","expected_missing_count","related_interactions","expected_missing_or_external_fields","properties","optical_references","phase_equilibrium_reference","coverage","classification","mayr","pair_coverage_index"]
	elif str(r.id).begins_with("interaction:"):
		priority=["kind","status","participants","products","phases","provenance","derivation_method","derivation_domain","derivation_uncertainty","references","notes","visual_result","source"]
	for key in priority:
		if r.data.has(key):_row(root,key,r.data[key],0)
	for key in r.data:
		if not priority.has(key):_row(root,str(key),r.data[key],0)
	selected_ref="";open_button.disabled=true
	selected_info.text="Tap a field for its full value and source." if mobile_mode else "Record "+str(r.id)+"\nSelect a field to view its full value, evidence and source. Arrow buttons follow references."
func _type_unit(key:String,v:Variant,unit:String="")->String:
	var t="Null" if v==null else ("Object" if v is Dictionary else ("Array" if v is Array else ("Boolean" if v is bool else ("Number" if v is float or v is int else "Text"))))
	var actual=unit if not unit.is_empty() else str(DATA.UNITS.get(key,""))
	return t+(" · "+actual if not actual.is_empty() else "")
func _row(parent:TreeItem,key:String,v:Variant,depth:int):
	var item=details.create_item(parent)
	if mobile_mode:item.set_custom_minimum_height(24)
	var caption=DATA.label(key) if not key.begins_with("[") else key
	var value=v;var status="";var source="";var unit="";var is_value_record=false
	if v is Dictionary and v.has("value"):
		is_value_record=true;value=v.value;status=str(v.get("evidence",v.get("status","")));source=str(v.get("source",""));unit=str(v.get("unit",""))
		var provenance=str(v.get("provenance",""))
		if not provenance.is_empty():status=(status+" / " if not status.is_empty() else "")+provenance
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
	if detail_columns==2:
		var annotation=status.replace("_"," ") if not status.is_empty() else unit
		if not annotation.is_empty() and display!="No data":item.set_text(1,display.replace("\n"," ")+"  · "+annotation)
		if not status.is_empty():item.set_custom_color(1,_status_color(status))
	elif narrow_columns:
		item.set_text(2,status.replace("_"," ") if not status.is_empty() else type_description);item.set_custom_color(2,_status_color(status))
	else:
		item.set_text(2,type_description);item.set_text(3,status.replace("_"," "));item.set_text(4,"Reference" if not sref.is_empty() else source)
		item.set_custom_color(2,MUTED);item.set_custom_color(3,_status_color(status))
	if DATA.is_empty_value(value) or (value is String and value=="No data"):item.set_custom_color(1,RED)
	for col in details.columns:item.set_text_overrun_behavior(col,TextServer.OVERRUN_TRIM_ELLIPSIS)
	item.set_tooltip_text(0,key);item.set_tooltip_text(1,display+"\n"+type_description+"\n"+status)
	if detail_columns>2:item.set_tooltip_text(2,type_description+" · "+status)
	if not narrow_columns:item.set_tooltip_text(3,status);item.set_tooltip_text(4,source)
	item.set_metadata(0,{"key":key,"value":display,"status":status,"source":source,"type":type_description,"ref":ref,"field_ref":fref,"source_ref":sref})
	if not mobile_mode and not fref.is_empty() and fref!=current:item.add_button(0,link_icon,1,false,"Open field definition: "+key)
	if not ref.is_empty() and ref!=current:
		item.add_button(1,link_icon,2,false,"Open linked registry entry");item.set_custom_color(1,TEAL)
	if not mobile_mode and not sref.is_empty() and sref!=current:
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
