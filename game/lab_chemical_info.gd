extends RefCounted
const SCI=preload("res://lab_scientific_display.gd")
## Catalog facts only. Values are read from the bundled RDKit registry and
## reduced sandbox model. Missing fields remain unknown; no real-world recipes.
const CAT=preload("res://molecule_catalog.gd")
static func text(parent:Control,value:String,n:int=13,tint:Color=Color("e1edf1"))->Label:
	var l=Label.new();l.text=value;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",tint);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(l);return l
static func card(name:String,phases:Array,volume:float,compact=false)->VBoxContainer:
	var d=CAT.info(name);var record=CAT.registry_info(name);var col=VBoxContainer.new();col.custom_minimum_size.x=230.;col.add_theme_constant_override("separation",4);col.mouse_filter=Control.MOUSE_FILTER_IGNORE
	text(col,name,15,Color("a9e1ed"))
	var formula=str(d.get("formula","Unknown"))
	text(col,formula,14)
	var phase_names:Array[String]=[]
	for p in phases:phase_names.append(["Liquid / aqueous","Solid","Gas"][clampi(int(p),0,2)])
	text(col,"Model dosing: "+(" / ".join(phase_names) if not phase_names.is_empty() else "Unknown"),12,Color("aac8d5"))
	var mw=d.get("molar_mass_g_mol")
	text(col,"Molar mass: "+("%.3f g/mol"%float(mw) if mw is float or mw is int else "Unknown") + (" (RDKit registry)" if record.get("molar_mass_g_mol")==null and (mw is float or mw is int) else ""),13)
	if not record.is_empty():text(col,"Reference phase: "+str(record.get("phase","unknown")),12,Color("aac8d5"))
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
		text(col,"Structural descriptors are estimates from the bundled RDKit registry. Dosing phases are model inputs, not a real-world phase diagram.",11,Color("aac8d5"))
	append_classification(col,d.get("classification",{}),compact)
	append_registry(col,name,record,compact)
	return col

static func append_classification(col:Control,c:Dictionary,compact:bool):
	if c.is_empty():return
	text(col,"Structure: "+str(c.get("status","unknown")).replace("-"," "),12,Color("a9e1ed"))
	if c.get("status")=="material-family":
		text(col,str(c.get("family","material"))+" | molecular counts unknown",12);return
	var roles:Dictionary={}
	for site in c.get("sites",[]):
		for role in site.get("roles",[]):
			if not roles.has(role):roles[role]=0
			roles[role]+=1
	if compact:
		var list:Array[String]=[]
		for role in ["electron-pair-donor","electrophile-candidate","alpha-h-site"]:
			if roles.has(role):list.append("%s × %d"%[role.replace("-"," "),roles[role]])
		if not list.is_empty():text(col,", ".join(list),11)
		return
	var use_roles:Array= c.get("material_roles",[])
	if not use_roles.is_empty():text(col,"Material roles: "+", ".join(use_roles),12)
	for site in c.get("sites",[]):
		var site_roles:Array=site.get("roles",[])
		var pairs=site.get("lone_pairs")
		if pairs==null and site_roles==["pi-donor-candidate"]:continue
		if pairs==null and site_roles.is_empty():continue
		var line="%s #%d"%[site["element"],int(site["atom_index"])+1]
		if pairs!=null:line+=": "+str(int(pairs))+" lone pair(s)"
		if not site_roles.is_empty():line+=" | "+", ".join(site_roles).replace("-"," ")
		line+=" ("+str(site["availability"]).replace("-"," ")+")"
		text(col,line,11)
	text(col,"Structural roles only; no automatic reaction or pKa inference.",11,Color("aac8d5"))
	text(col,str(c.get("source","")),10,Color("aac8d5"))

static func append_registry(col:Control,name:String,record:Dictionary,compact:bool):
	if record.is_empty():
		text(col,"Evidence registry: not registered. Interaction coverage unknown.",11,Color("aac8d5"));return
	var props:Dictionary=record.get("properties",{})
	var links=CAT.registry_interactions(name)
	var mayr=record.get("mayr",[])
	if mayr is Array and not mayr.is_empty():
		for m in mayr:
			var desc="Mayr: "+str(m["scale"])+" | "+str(m["solvent"])
			if m.get("n")!=null:desc+=" | N %.2f, sN %.2f"%[float(m["n"]),float(m["s_n"])]
			if m.get("e")!=null:desc+=" | E %.2f"%float(m["e"])
			text(col,desc,12,Color("a9e1ed"))
			if not compact:text(col,str(m["source"]),10,Color("aac8d5"))
	elif not compact:text(col,"Mayr data: not audited / unavailable; not used in kinetics.",11,Color("aac8d5"))
	text(col,"Evidence registry: "+str(props.size())+" sourced properties, "+str(links.size())+" coverage entries.",12,Color("a9e1ed"))
	if not compact:
		var identity_source=str(record.get("source",""))
		if not identity_source.is_empty():text(col,"Identity source: "+identity_source,11,Color("aac8d5"))
	var names:Dictionary={"density_kg_m3":SCI.symbol("density")+" (density)","dynamic_viscosity_pa_s":SCI.symbol("viscosity")+" (dynamic viscosity)","heat_capacity_j_kg_k":"Heat capacity","vapor_pressure_pa":"Vapor pressure","water_solubility_g_l":"Water solubility","melting_point_k":"Melting point","boiling_point_k":"Boiling point","henry_mol_kg_bar":"Henry constant","diffusivity_m2_s":"Diffusivity"}
	var shown=0
	for key in props.keys():
		if compact and shown>=2:break
		var p:Dictionary=props[key]
		var line=str(names.get(key,key))+": "+SCI.number(p["value"],str(p["unit"]),3)
		var conditions:Array[String]=[]
		if p.get("temperature_k")!=null:conditions.append("%.2f K"%float(p["temperature_k"]))
		if p.get("pressure_pa")!=null:conditions.append(str(p["pressure_pa"])+" Pa")
		if not conditions.is_empty():line+=" ("+", ".join(conditions)+")"
		line+=" ["+str(p["evidence"])+"]"
		text(col,line,12)
		if not compact:
			text(col,str(p.get("source","")),10,Color("aac8d5"))
			if not str(p.get("notes","")).is_empty() and p.get("notes")!=null:text(col,str(p["notes"]),11,Color("aac8d5"))
		shown+=1
	if props.is_empty():text(col,"Additional physical properties: unknown.",11,Color("aac8d5"))
	elif compact and shown<props.size():text(col,"Open chemical reference for remaining data.",11,Color("aac8d5"))
	if not compact:
		for link in links:
			text(col,str(link.get("kind","other"))+" / "+str(link.get("status","unknown"))+": "+", ".join(link.get("participants",[])),12)
			var note=link.get("notes")
			if note!=null and not str(note).is_empty():text(col,str(note),11,Color("aac8d5"))
			var source=str(link.get("source",""))
			if not source.is_empty():text(col,source,10,Color("aac8d5"))
	text(col,"Unlisted interactions are unknown, not proof of inertness. Reference data does not by itself enable a modeled reaction.",11,Color("aac8d5"))