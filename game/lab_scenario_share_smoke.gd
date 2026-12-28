extends SceneTree
## Run with a clean user storage namespace: godot --headless --path game --script res://lab_scenario_share_smoke.gd
const SHARE=preload("res://lab_scenario_share.gd")
const STORE=preload("res://lab_scenario_store.gd")
func _initialize():
	call_deferred("run")
func raw_code(raw:PackedByteArray)->String:
	return SHARE.PREFIX+Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))
func check(label:String,result:bool)->bool:
	print("SHARE_CHECK ",label," ",result);return result
func run():
	var lab=load("res://sandbox.tscn").instantiate();root.add_child(lab)
	await process_frame
	lab.paused=true;lab.load_preset(15);lab.paused=true
	for i in 12:lab.world.step(.1)
	lab.refresh_world(false)
	var scene:Dictionary=lab.capture_experiment_scene()
	var menu_ok=lab.scenario_ui.entries.any(func(e):return e["type"]=="share") and lab.scenario_ui.entries.any(func(e):return e["type"]=="import")
	var wire:Dictionary=JSON.parse_string(JSON.stringify(scene,"",true,true))
	var name="Share fixture "+STORE.new_id()
	var encoded=SHARE.encode(name,scene);var code:String=encoded.get("code","")
	var parsed=SHARE.decode(code);var ok=check("menu",menu_ok) and check("decode",parsed.has("data") and lab.validate_experiment_scene(parsed["data"]["scene"]).is_empty())
	ok=check("1",parsed["data"]["name"]==name and parsed["data"]["scene"]["graph"]["time"]==scene["graph"]["time"] and parsed["data"]["scene"]["view_pins"]==wire["view_pins"] and parsed["data"]["scene"]["notes"]==wire["notes"]) and ok
	var before:Dictionary=lab.capture_experiment_scene()
	var invalid:Dictionary=scene.duplicate(true);invalid["poses"].pop_back()
	var invalid_scene=SHARE.encode(name,invalid)["code"]
	ok=check("2",lab.scenario_ui.validate_share_code(invalid_scene).has("error") and lab.capture_experiment_scene()==before) and ok
	ok=check("3",SHARE.decode("CL2:"+code.substr(4)).has("error") and SHARE.decode("CL1:%%%%").has("error") and SHARE.decode("CL1:AAAA").has("error")) and ok
	ok=check("4",SHARE.decode("x".repeat(SHARE.MAX_CODE_CHARS+1)).has("error")) and ok
	ok=check("5",SHARE.decode(raw_code("x".repeat(STORE.MAX_BYTES+1).to_utf8_buffer())).has("error")) and ok
	ok=check("6",SHARE.decode(raw_code(("[".repeat(40)+"]".repeat(40)).to_utf8_buffer())).has("error")) and ok
	var wrong_version=raw_code(JSON.stringify({"version":2,"name":name,"scene":scene}).to_utf8_buffer())
	ok=check("7",SHARE.decode(wrong_version).has("error")) and ok
	var old:Dictionary=scene.duplicate(true);old.erase("view_pins")
	ok=check("8",lab.validate_experiment_scene(SHARE.decode(SHARE.encode(name,old)["code"])["data"]["scene"]).is_empty()) and ok
	var store_count=STORE.list_saves().size()
	var error:String=lab.scenario_ui.import_share_copy(parsed["data"])
	var first_id:String=lab.scenario_ui.active_id
	ok=check("9",error.is_empty() and STORE.valid_id(first_id) and STORE.list_saves().size()==store_count+1) and ok
	var first:Dictionary=STORE.read_save(first_id)
	var error2:String=lab.scenario_ui.import_share_copy(parsed["data"])
	var second_id:String=lab.scenario_ui.active_id
	ok=check("10",error2.is_empty() and second_id!=first_id and lab.scenario_ui.active_name==name+" (2)" and STORE.read_save(first_id)==first) and ok
	ok=check("11",lab.capture_experiment_scene()["view_pins"]==wire["view_pins"] and lab.capture_experiment_scene()["notes"]==wire["notes"]) and ok
	var current=lab.scenario_ui.share_result_for("");var saved=lab.scenario_ui.share_result_for(first_id)
	ok=check("12",current.has("code") and saved.has("code") and SHARE.decode(saved["code"])["data"]["name"]==name) and ok
	lab.scenario_ui.show_share(false);await process_frame
	ok=check("13",lab.scenario_ui.share_field.text.begins_with("CL1:") and lab.scenario_ui.share_dialog.visible) and ok
	lab.scenario_ui.share_dialog.hide();lab.scenario_ui.show_share(true);await process_frame
	lab.scenario_ui.share_field.text="INVALID";lab.scenario_ui.share_confirm()
	ok=check("14",lab.scenario_ui.share_dialog.visible and lab.scenario_ui.share_hint.text.begins_with("Expected")) and ok
	if STORE.valid_id(first_id):DirAccess.remove_absolute(STORE.path_for(first_id))
	if STORE.valid_id(second_id) and second_id!=first_id:DirAccess.remove_absolute(STORE.path_for(second_id))
	print("SHARE_SMOKE ",ok," code_chars=",code.length()," json_bytes=",JSON.stringify(scene).to_utf8_buffer().size()," time=",scene["graph"]["time"]," saves_before=",store_count," pins=",scene["view_pins"].size()," notes=",scene["notes"].size())
	quit(0 if ok else 1)
