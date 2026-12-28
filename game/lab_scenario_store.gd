extends RefCounted
## Versioned, local-only workbench snapshots. Godot's user:// on Web uses
## IndexedDB when persistent browser storage is available.
const VERSION=1
const DIRECTORY="user://experiments"
const MAX_BYTES=2*1024*1024
const MAX_SAVES=100

static func valid_id(id:String)->bool:
	if id.length()!=24:return false
	for c in id:
		if not c in "0123456789abcdef":return false
	return true
static func valid_name(name:String)->bool:
	return not name.strip_edges().is_empty() and name.length()<=64
static func path_for(id:String)->String:
	return DIRECTORY+"/"+id+".json"
static func list_saves()->Array:
	var out:Array=[]
	if not DirAccess.dir_exists_absolute(DIRECTORY):return out
	var files=DirAccess.get_files_at(DIRECTORY)
	for file in files:
		if not file.ends_with(".json"):continue
		var id=file.get_basename()
		if not valid_id(id):continue
		var result=read_save(id)
		if result.has("data"):
			var data:Dictionary=result["data"]
			out.append({"id":id,"name":data["name"],"updated":data.get("updated",0.)})
		else:
			# Keep an unreadable entry visible, so failure isn't mistaken for a
			# disappeared save. Never overwrite it implicitly.
			out.append({"id":id,"name":"Unreadable experiment ("+id.left(6)+")","updated":0.})
	out.sort_custom(func(a,b):return float(a["updated"])>float(b["updated"]))
	return out
static func new_id()->String:
	return Crypto.new().generate_random_bytes(12).hex_encode()
static func read_save(id:String)->Dictionary:
	if not valid_id(id):return {"error":"Invalid experiment ID"}
	var file=FileAccess.open(path_for(id),FileAccess.READ)
	if file==null:return {"error":"Experiment could not be opened"}
	if file.get_length()<=0 or file.get_length()>MAX_BYTES:return {"error":"Experiment file is empty or too large"}
	var parser=JSON.new()
	if parser.parse(file.get_as_text())!=OK or not parser.data is Dictionary:return {"error":"Invalid experiment file"}
	var data:Dictionary=parser.data
	if data.get("version")!=VERSION:return {"error":"Unsupported experiment format"}
	if data.get("id")!=id or not data.get("name") is String or not valid_name(data["name"]) or not data.get("scene") is Dictionary:return {"error":"Invalid experiment metadata"}
	return {"data":data}
static func write_save(id:String,name:String,scene:Dictionary,existing:bool)->String:
	if not OS.is_userfs_persistent() and OS.has_feature("web"):
		return "Browser storage unavailable. Allow site data to save experiments."
	if not valid_id(id) or not valid_name(name):return "Invalid experiment name or ID"
	var path=path_for(id)
	var exists=FileAccess.file_exists(path)
	if existing!=exists:return "Experiment was changed or removed; save a copy instead"
	if existing and not read_save(id).has("data"):return "Cannot overwrite unreadable experiment; save a copy"
	if not existing and list_saves().size()>=MAX_SAVES:return "Local experiment limit reached (100)"
	for item in list_saves():
		if item["id"]!=id and str(item["name"]).nocasecmp_to(name.strip_edges())==0:return "An experiment already has this name; choose a different name"
	var err=DirAccess.make_dir_recursive_absolute(DIRECTORY)
	if err!=OK:return "Unable to create local experiment folder"
	var data={"version":VERSION,"id":id,"name":name.strip_edges(),"updated":Time.get_unix_time_from_system(),"scene":scene}
	var encoded=JSON.stringify(data,"",true,true)
	if encoded.to_utf8_buffer().size()>MAX_BYTES:return "Experiment exceeds local save size limit"
	# Write a complete temporary sibling before replacing the old save. A
	# failed rename leaves the previous save intact.
	var temp=path+".tmp"
	var file=FileAccess.open(temp,FileAccess.WRITE)
	if file==null:return "Unable to open local experiment storage"
	file.store_string(encoded);file.flush();var result=file.get_error();file.close()
	if result!=OK:return "Unable to write the experiment"
	if DirAccess.rename_absolute(temp,path)!=OK:return "Unable to replace the experiment file"
	return ""

## Imported IDs are never accepted from an external code. A case-insensitive
## suffix produces a fresh local copy while keeping the original name readable.
static func unique_import_name(name:String)->String:
	var used:Dictionary={}
	for item in list_saves():used[str(item["name"]).to_lower()]=true
	var base=name.strip_edges().left(64)
	if not used.has(base.to_lower()):return base
	for i in range(2,MAX_SAVES+2):
		var suffix=" (%d)"%i
		var candidate=base.left(64-suffix.length())+suffix
		if not used.has(candidate.to_lower()):return candidate
	return ""
