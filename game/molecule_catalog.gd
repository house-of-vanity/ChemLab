extends RefCounted
## Runtime-independent registry of validated isomeric SMILES and cached drawings.
static var _entries:Dictionary={}
static var _textures:Dictionary={}
static var _registry:Dictionary={}
static var _registry_links:Dictionary={}
static var _registry_loaded=false

static func prepare_registry():
	if _registry_loaded:return
	_registry_loaded=true
	if not ClassDB.class_exists("SandboxWorld"):return
	# Physics bridge validates and exposes the same embedded data on native/Web.
	var provider=ClassDB.instantiate("SandboxWorld")
	if not provider.has_method("substance_registry_json"):return
	var raw=str(provider.substance_registry_json())
	if raw.is_empty():return
	var parsed=JSON.parse_string(raw)
	if not parsed is Dictionary:return
	var by_id:Dictionary={}
	for record in parsed.get("substances",[]):
		var name=str(record.get("name",""));_registry[name]=record;by_id[str(record.get("id",""))]=name
	for link in parsed.get("interactions",[]):
		for id in link.get("participants",[]):
			if by_id.has(id):
				var name=str(by_id[id])
				if not _registry_links.has(name):_registry_links[name]=[]
				_registry_links[name].append(link)

static func registry_info(name:String)->Dictionary:
	prepare_registry()
	return _registry.get(name,{})

static func visual_profile(name:String)->String:
	return str(registry_info(name).get("visual_profile",""))

static func registry_interactions(name:String)->Array:
	prepare_registry()
	return _registry_links.get(name,[])

static func has_structure_entry(name:String)->bool:
	info("")
	return _entries.has(name)

static func info(name:String)->Dictionary:
	if _entries.is_empty():
		var parsed=JSON.parse_string(FileAccess.get_file_as_string("res://molecules/catalog.json"))
		if parsed is Dictionary:_entries=parsed.get("molecules",{})
	var base:Dictionary=_entries.get(name,{})
	var record=registry_info(name)
	if record.is_empty():return base
	var merged=base.duplicate()
	for key in ["formula","molar_mass_g_mol"]:
		if record.get(key)!=null and str(record[key])!="":merged[key]=record[key]
	var classification:Dictionary=record.get("classification",{})
	if not classification.is_empty():
		merged["classification"]=classification
		if classification.get("smiles")!=null:merged["smiles"]=classification["smiles"]
		merged["charge"]=classification.get("formal_charge")
		var groups:Array[String]=[]
		for g in classification.get("groups",[]):groups.append("%s × %d"%[str(g["id"]).replace("-"," "),int(g["count"])])
		merged["groups"]=groups
	return merged
static func texture(name:String)->Texture2D:
	if _textures.has(name):return _textures[name]
	var e=info(name)
	if e.is_empty() or str(e.get("image","")).is_empty():return null
	var pic=load("res://molecules/"+str(e["image"])) as Texture2D
	if pic!=null:_textures[name]=pic
	return pic
static func card(parent:Control,name:String,caption:String="",width:float=120.,height:float=62.)->VBoxContainer:
	var col=VBoxContainer.new();col.custom_minimum_size.x=width;col.add_theme_constant_override("separation",2);parent.add_child(col)
	var image=TextureRect.new();image.texture=texture(name);image.custom_minimum_size=Vector2(width,height)
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.add_child(image)
	var l=Label.new();l.text=name+("\n"+caption if not caption.is_empty() else "");l.add_theme_font_size_override("font_size",11);l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;l.autowrap_mode=TextServer.AUTOWRAP_OFF;l.clip_text=true;l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.custom_minimum_size.x=width;l.max_lines_visible=3;l.tooltip_text=name;col.add_child(l)
	if image.texture==null:image.hide();l.text=name+" | structure not registered\n"+caption
	var e=info(name)
	col.tooltip_text="SMILES: "+str(e.get("smiles","unavailable"))
	return col


static func names()->Array:
	info("")
	var result=_entries.keys()
	for name in _registry.keys():
		if not result.has(name):result.append(name)
	return result
