extends RefCounted
## Runtime-independent registry of validated isomeric SMILES and cached drawings.
static var _entries:Dictionary={}
static var _textures:Dictionary={}
static func info(name:String)->Dictionary:
	if _entries.is_empty():
		var parsed=JSON.parse_string(FileAccess.get_file_as_string("res://molecules/catalog.json"))
		if parsed is Dictionary:_entries=parsed.get("molecules",{})
	return _entries.get(name,{})
static func texture(name:String)->Texture2D:
	if _textures.has(name):return _textures[name]
	var e=info(name)
	if e.is_empty():return null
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
	return _entries.keys()
