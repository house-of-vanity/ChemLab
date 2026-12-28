extends RefCounted
## Catalog facts only. Values are read from the bundled RDKit registry and
## reduced sandbox model. Missing fields remain unknown; no real-world recipes.
const CAT=preload("res://molecule_catalog.gd")
static func text(parent:Control,value:String,n:int=13,tint:Color=Color("e1edf1"))->Label:
	var l=Label.new();l.text=value;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",tint);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(l);return l
static func card(name:String,phases:Array,volume:float,compact=false)->VBoxContainer:
	var d=CAT.info(name);var col=VBoxContainer.new();col.custom_minimum_size.x=230.;col.add_theme_constant_override("separation",4);col.mouse_filter=Control.MOUSE_FILTER_IGNORE
	text(col,name,15,Color("a9e1ed"))
	var formula=str(d.get("formula","Unknown"))
	text(col,formula,14)
	var phase_names:Array[String]=[]
	for p in phases:phase_names.append(["Liquid / aqueous","Solid","Gas"][clampi(int(p),0,2)])
	text(col,"Model dosing: "+(" / ".join(phase_names) if not phase_names.is_empty() else "Unknown"),12,Color("aac8d5"))
	var mw=d.get("molar_mass_g_mol")
	text(col,"Molar mass: "+("%.3f g/mol"%float(mw) if mw is float or mw is int else "Unknown"),13)
	var pic=CAT.texture(name)
	if pic!=null:
		var image=TextureRect.new();image.texture=pic;image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;image.custom_minimum_size=Vector2(205.,66. if compact else 104.);image.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.add_child(image)
	else:text(col,"Structure diagram: not in registry",12,Color("aac8d5"))
	var smiles=str(d.get("smiles","Unknown"))
	text(col,"SMILES: "+smiles,12,Color("c2d3dc"))
	if not compact:
		var charge=d.get("charge");text(col,"Formal charge: "+(str(charge) if charge!=null else "Unknown"),13)
		var logp=d.get("logp_estimate");text(col,"RDKit logP estimate: "+("%.3f"%float(logp) if logp is float or logp is int else "Unknown"),13)
		var groups=d.get("groups",[]);text(col,"Groups: "+(", ".join(groups) if groups is Array and not groups.is_empty() else "Unknown"),12)
		text(col,"Model liquid molar volume: "+("%.5f mL/mmol"%volume if volume>0. else "Not registered"),12)
		text(col,"Reference: bundled RDKit molecular registry and the reduced sandbox model. Dosing phases are model inputs, not a real-world phase diagram. Estimates are not measurements.",11,Color("aac8d5"))
	return col
