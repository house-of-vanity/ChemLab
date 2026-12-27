extends RefCounted
## Common save/create/rename flow shared by desktop and Web. Owns only the
## selector and small save control; graph and rendering belong to Sandbox.
const STORE=preload("res://lab_scenario_store.gd")
const ICON=preload("res://sandbox_icons.gd")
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
	if not active_id.is_empty():add("Rename experiment…",{"type":"rename"})
	var chosen=-1
	for item in STORE.list_saves():
		add(str(item["name"]),{"type":"saved","id":item["id"]})
		if item["id"]==active_id:chosen=selector.item_count-1
	add("Built-in experiments",{"type":"header"},true)
	for i in lab.presets.size():
		add(str(lab.presets[i]["name"]),{"type":"preset","index":i})
		if active_id.is_empty() and i==lab.active_preset:chosen=selector.item_count-1
	if chosen>=0:selector.select(chosen)
	else:selector.select(-1)
func add(title:String,entry:Dictionary,disabled=false):
	selector.add_item(title);entries.append(entry)
	selector.set_item_disabled(selector.item_count-1,disabled)
func choose(index:int):
	if index<0 or index>=entries.size():return
	var entry:Dictionary=entries[index];rebuild()
	match entry["type"]:
		"new":request_switch(func():ask_name("new","New experiment"))
		"copy":ask_name("copy",active_name+" copy" if not active_name.is_empty() else str(lab.presets[lab.active_preset]["name"])+" copy")
		"rename":ask_name("rename",active_name)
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
