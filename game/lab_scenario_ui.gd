extends RefCounted
## Common save/create/rename flow shared by desktop and Web. Owns only the
## selector and small save control; graph and rendering belong to Sandbox.
const STORE=preload("res://lab_scenario_store.gd")
const SHARE=preload("res://lab_scenario_share.gd")
const ICON=preload("res://sandbox_icons.gd")
const PRESETS=preload("res://sandbox_presets.gd")
var lab:Node
var selector:OptionButton
var button:Button
var dialog:ConfirmationDialog
var name_input:LineEdit
var switch_dialog:ConfirmationDialog
var pending:Callable
var entries:Array=[]
var active_id=""
var active_name=""
var baseline_revision=0
var baseline_scene=""
var dirty=false
var last_check=0.
var operation=""
var external_button=false
var share_dialog:AcceptDialog
var share_source:OptionButton
var share_field:LineEdit
var share_hint:Label
var share_clipboard:Button
var share_sources:Array=[]
var importing=false

func setup(owner:Node,select:OptionButton):
	lab=owner;selector=select
	# The compact workspace supplies its own save control; older layouts use
	# the same functionality with a small fallback button alongside selector.
	external_button=lab.has_signal("save_requested") and lab.has_method("set_save_state")
	if external_button:
		button=lab.get("save_button");lab.connect("save_requested",save);lab.set_save_state(false)
	else:
		button=Button.new();button.icon=ICON.icon("save");button.tooltip_text="Save experiment locally";button.custom_minimum_size=Vector2(36,36);button.focus_mode=Control.FOCUS_NONE
		selector.get_parent().add_child(button);button.pressed.connect(save)
	dialog=ConfirmationDialog.new();dialog.ok_button_text="Save";lab.add_child(dialog)
	name_input=LineEdit.new();name_input.placeholder_text="Experiment name";name_input.max_length=64;name_input.custom_minimum_size.x=260;dialog.add_child(name_input);dialog.confirmed.connect(confirm_name);dialog.canceled.connect(func():pending=Callable())
	switch_dialog=ConfirmationDialog.new();switch_dialog.title="Unsaved experiment";switch_dialog.dialog_text="Save your changes before switching experiments?";switch_dialog.ok_button_text="Discard changes";switch_dialog.add_button("Save first",true,"save");lab.add_child(switch_dialog)
	switch_dialog.confirmed.connect(func():
		var cb=pending;pending=Callable();if_valid(cb))
	switch_dialog.custom_action.connect(func(action):
		if action=="save":switch_dialog.hide();save())
	switch_dialog.canceled.connect(func():pending=Callable();rebuild())
	build_share_dialog()
	rebuild()
	position_button()
func if_valid(cb:Callable):
	if cb.is_valid():cb.call()
func position_button():
	if external_button or not is_instance_valid(selector) or not is_instance_valid(button):return
	button.position=Vector2(selector.position.x-41.,selector.position.y)
	button.size=Vector2(36.,selector.size.y)
func rebuild():
	if not is_instance_valid(selector):return
	selector.clear();entries.clear()
	add("My experiments",{"type":"header"},true)
	add("+ New experiment…",{"type":"new"})
	add("Save a copy…",{"type":"copy"})
	add("Share / copy code",{"type":"share"})
	add("Paste / import code",{"type":"import"})
	if not active_id.is_empty():add("Rename experiment…",{"type":"rename"})
	var chosen=-1
	for item in STORE.list_saves():
		add(str(item["name"]),{"type":"saved","id":item["id"]})
		if item["id"]==active_id:chosen=selector.item_count-1
	add("Built-in experiments",{"type":"header"},true)
	for i in PRESETS.VISIBLE:
		add(PRESETS.visible_name(i,str(lab.presets[i]["name"])),{"type":"preset","index":i})
		if active_id.is_empty() and (i==lab.active_preset or (i==PRESETS.BUBBLE_SHOWCASE and lab.active_preset in [PRESETS.LAYERED_SHOWCASE,PRESETS.POTASSIUM_SHOWCASE])):chosen=selector.item_count-1
	if chosen>=0:selector.select(chosen)
	else:
		selector.select(-1)
		if active_id.is_empty():selector.text=str(lab.presets[lab.active_preset]["name"])
func add(title:String,entry:Dictionary,disabled=false):
	selector.add_item(title,1000+int(entry["index"]) if entry["type"]=="preset" else -1);entries.append(entry)
	selector.set_item_disabled(selector.item_count-1,disabled)
func choose(index:int):
	if index<0 or index>=entries.size():return
	var entry:Dictionary=entries[index];rebuild()
	match entry["type"]:
		"new":request_switch(func():ask_name("new","New experiment"))
		"copy":ask_name("copy",active_name+" copy" if not active_name.is_empty() else str(lab.presets[lab.active_preset]["name"])+" copy")
		"rename":ask_name("rename",active_name)
		"share":show_share(false)
		"import":show_share(true)
		"preset":request_switch(func():lab.load_preset(int(entry["index"])))
		"saved":
			if str(entry["id"])!=active_id:request_switch(func():open_saved(str(entry["id"])))
func request_switch(cb:Callable):
	check_dirty()
	if dirty:
		pending=cb;switch_dialog.popup_centered()
	else:cb.call()
func ask_name(what:String,name:String):
	operation=what;dialog.title="New experiment" if what=="new" else ("Rename experiment" if what=="rename" else "Save experiment as")
	name_input.text=name.left(64);dialog.popup_centered();name_input.grab_focus();name_input.select_all()
func confirm_name():
	var name=name_input.text.strip_edges()
	if not STORE.valid_name(name):lab.message("Choose a non-empty experiment name");pending=Callable();return
	if operation=="new":
		# Do not clear the current scene until the durable blank experiment is
		# written. Construct an empty payload independently of the live graph.
		var id=STORE.new_id();var scene=lab.empty_experiment_scene()
		var error=STORE.write_save(id,name,scene,false)
		if not error.is_empty():lab.message(error);return
		open_saved(id);return
	if operation=="rename":
		if active_id.is_empty():return
		write_current(active_id,name,true);return
	write_current(STORE.new_id(),name,false)
func save():
	if active_id.is_empty():ask_name("copy",str(lab.presets[lab.active_preset]["name"]));return
	write_current(active_id,active_name,true)
func write_current(id:String,name:String,existing:bool):
	if not lab.flow_jobs.is_empty():lab.message("Wait for the current transfer before saving");pending=Callable();return
	var scene:Dictionary=lab.capture_experiment_scene()
	var error=STORE.write_save(id,name,scene,existing)
	if not error.is_empty():lab.message(error);pending=Callable();return
	active_id=id;active_name=name
	mark_clean();rebuild()
	lab.message("Saved locally: "+name)
	var cb=pending;pending=Callable();if_valid(cb)
func open_saved(id:String):
	var result=STORE.read_save(id)
	if result.has("error"):lab.message(str(result["error"]));rebuild();return
	var data:Dictionary=result["data"]
	var error:String=lab.restore_experiment_scene(data["scene"])
	if not error.is_empty():lab.message(error);rebuild();return
	active_id=id;active_name=str(data["name"]);mark_clean();rebuild();lab.message("Loaded "+active_name)
func builtin_loaded():
	active_id="";active_name="";mark_clean();rebuild()
func mark_clean():
	baseline_revision=lab.world.scenario_revision();baseline_scene=lab.experiment_edit_signature();dirty=false
	if external_button:lab.set_save_state(false)
	elif is_instance_valid(button):button.modulate=Color.WHITE
func check_dirty():
	dirty=lab.world.scenario_revision()!=baseline_revision or lab.experiment_edit_signature()!=baseline_scene or not lab.flow_jobs.is_empty()
	if external_button:lab.set_save_state(dirty)
func tick(delta:float):
	if not is_instance_valid(button):return
	last_check+=delta
	if last_check>=.25:
		last_check=0.
		check_dirty()
	if not external_button:button.modulate=Color(.42,.85,.58).lerp(Color(.65,1.,.75),.5+.5*sin(Time.get_ticks_msec()/650.)) if dirty else Color.WHITE
	button.tooltip_text="Save unsaved changes locally" if dirty else "Save experiment locally"
func reset():
	if active_id.is_empty():lab.load_preset(lab.active_preset)
	else:open_saved(active_id)

func build_share_dialog():
	share_dialog=AcceptDialog.new();share_dialog.title="Share experiment";share_dialog.dialog_hide_on_ok=false;lab.add_child(share_dialog)
	var content=VBoxContainer.new();content.custom_minimum_size.x=270.;content.add_theme_constant_override("separation",6);share_dialog.add_child(content)
	share_source=OptionButton.new();share_source.clip_text=true;share_source.custom_minimum_size.y=36;content.add_child(share_source);share_source.item_selected.connect(refresh_share_code)
	share_field=LineEdit.new();share_field.placeholder_text="CL1: experiment code";share_field.max_length=SHARE.MAX_CODE_CHARS+1;share_field.custom_minimum_size.y=38;share_field.context_menu_enabled=true;share_field.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_URL;content.add_child(share_field)
	share_clipboard=Button.new();share_clipboard.custom_minimum_size.y=38;content.add_child(share_clipboard);share_clipboard.pressed.connect(share_clipboard_pressed)
	share_hint=Label.new();share_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;share_hint.custom_minimum_size.x=270;share_hint.custom_minimum_size.y=52;content.add_child(share_hint)
	share_dialog.confirmed.connect(share_confirm)
	share_field.text_submitted.connect(func(_value):
		if importing:share_confirm())

func current_name()->String:
	if not active_name.is_empty():return active_name
	return str(lab.presets[lab.active_preset]["name"])
func show_share(as_import:bool):
	importing=as_import
	share_dialog.title="Import experiment" if importing else "Share experiment"
	share_dialog.ok_button_text="Import as copy" if importing else "Close"
	share_source.visible=not importing
	share_field.text=""
	share_clipboard.disabled=false
	share_clipboard.text="Paste code" if importing else "Copy code"
	share_field.editable=true
	share_source.clear();share_sources.clear()
	if importing:
		share_hint.text="Paste a code to save a new local copy. Existing experiments are never replaced."
	else:
		share_source.add_item("Current: "+current_name());share_sources.append("")
		for item in STORE.list_saves():
			share_source.add_item(str(item["name"]));share_sources.append(str(item["id"]))
		share_source.select(0);refresh_share_code(0)
	share_dialog.reset_size();share_dialog.popup_centered()

func share_result_for(source_id:String)->Dictionary:
	var name:String;var scene:Dictionary
	if source_id.is_empty():
		if not lab.flow_jobs.is_empty():return {"error":"Wait for the current transfer before sharing"}
		name=current_name();scene=lab.capture_experiment_scene()
	else:
		var result=STORE.read_save(source_id)
		if result.has("error"):return result
		name=str(result["data"]["name"]);scene=result["data"]["scene"]
	var error:String=lab.validate_experiment_scene(scene)
	if not error.is_empty():return {"error":error}
	return SHARE.encode(name,scene)

func refresh_share_code(index:int):
	if importing or index<0 or index>=share_sources.size():return
	var result=share_result_for(str(share_sources[index]))
	share_field.text=str(result.get("code",""));share_clipboard.disabled=not result.has("code")
	share_hint.text=str(result.get("error","Code includes the saved snapshot and layout. If copying is blocked, select the code and use your device's Copy command."))

func share_clipboard_pressed():
	if importing:
		# Browser clipboard access is gesture/permission dependent. Keep manual
		# paste into the editable field available even when permission is denied.
		var pasted=DisplayServer.clipboard_get()
		if not pasted.is_empty():share_field.text=pasted.left(SHARE.MAX_CODE_CHARS+1)
		share_field.grab_focus();share_field.select_all()
		share_hint.text="If the code was not pasted, use your device's Paste command in the field."
	else:
		if share_field.text.is_empty():return
		DisplayServer.clipboard_set(share_field.text)
		share_field.grab_focus();share_field.select_all()
		share_hint.text="Copy requested. If your browser blocked clipboard access, use Copy on the selected text."

func validate_share_code(code:String)->Dictionary:
	var result=SHARE.decode(code)
	if result.has("error"):return result
	var error:String=lab.validate_experiment_scene(result["data"]["scene"])
	if not error.is_empty():return {"error":error}
	return result

func share_confirm():
	if not importing:share_dialog.hide();return
	var result=validate_share_code(share_field.text)
	if result.has("error"):
		share_hint.text=str(result["error"]);return
	var data:Dictionary=result["data"]
	share_dialog.hide()
	request_switch(func():
		var error=import_share_copy(data)
		if not error.is_empty():lab.message(error))

# Validate again at the actual transaction (after the optional Save first
# dialog). The imported name is never used as a path or an existing ID.
func import_share_copy(data:Dictionary)->String:
	if not data.get("scene") is Dictionary or not data.get("name") is String or not STORE.valid_name(data["name"]):return "Invalid experiment metadata"
	var error:String=lab.validate_experiment_scene(data["scene"])
	if not error.is_empty():return error
	var name=STORE.unique_import_name(data["name"])
	if name.is_empty():return "Local experiment limit reached"
	var id=STORE.new_id()
	error=STORE.write_save(id,name,data["scene"],false)
	if not error.is_empty():return error
	open_saved(id)
	return ""
