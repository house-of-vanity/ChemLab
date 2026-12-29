extends RefCounted
## A read-only projection of the authored evidence files and presentation registry.
## Required-field gaps come from the authored coverage audit when present.
const OPTICAL=preload("res://lab_optical_profiles.gd")
const WETTING=preload("res://lab_wetting.gd")
const REQUIRED={
	"liquid":["density_kg_m3","heat_capacity_j_kg_k","dynamic_viscosity_pa_s","thermal_conductivity_w_m_k","surface_tension_n_m","refractive_index","boiling_point_k","enthalpy_vaporization_j_mol","saturation_curve"],
	"solid":["density_kg_m3","heat_capacity_j_kg_k","melting_point_k","water_partition_evidence"],
	"gas":["heat_capacity_j_kg_k","dynamic_viscosity_pa_s","thermal_conductivity_w_m_k","water_partition_evidence"],
	"unknown":[]
}
const UNITS={"contact_angle_deg":"deg","advancing_contact_angle_deg":"deg","receding_contact_angle_deg":"deg","capillary_length_m":"m","density_kg_m3":"kg/m³","heat_capacity_j_kg_k":"J/(kg K)","dynamic_viscosity_pa_s":"Pa s","thermal_conductivity_w_m_k":"W/(m K)","surface_tension_n_m":"N/m","refractive_index":"dimensionless","boiling_point_k":"K","enthalpy_vaporization_j_mol":"J/mol","melting_point_k":"K","vapor_pressure_pa":"Pa","henry_mol_kg_bar":"mol/(kg bar)","water_solubility_g_l":"g/L","molar_mass_g_mol":"g/mol","temperature_k":"K","pressure_pa":"Pa","p_min_kpa":"kPa","p_max_kpa":"kPa","temperature_min_k":"K","temperature_max_k":"K","pressure_min_pa":"Pa","pressure_max_pa":"Pa","t_min_k":"K","t_max_k":"K","reference_temperature_k":"K","continuation_k":"K","diameter_m":"m","ior":"dimensionless","transport_efficiency":"dimensionless","scattering_coefficient":"m⁻¹","absorption_coefficient":"m⁻¹","transparency":"dimensionless","wavelength_nm":"nm"}
const LABELS={"ambient_reference":"Room air reference","humid_mole_fraction":"Humid mole fraction","dry_mole_fraction":"Dry mole fraction","wetting_references":"Wetting interfaces","contact_angle_deg":"Contact angle (reference)","capillary_length_m":"Capillary length","expected_missing_or_external_fields":"Data gaps / links","expected_missing_count":"Missing fields","model_coverage_status":"Coverage status","related_interactions":"Interactions","optical_references":"Optical profiles","density_kg_m3":"Density","heat_capacity_j_kg_k":"Heat capacity","dynamic_viscosity_pa_s":"Dynamic viscosity","thermal_conductivity_w_m_k":"Thermal conductivity","surface_tension_n_m":"Surface tension","refractive_index":"Refractive index","boiling_point_k":"Boiling point","enthalpy_vaporization_j_mol":"Enthalpy of vaporization","melting_point_k":"Melting point","vapor_pressure_pa":"Vapor pressure","water_solubility_g_l":"Water solubility","henry_mol_kg_bar":"Henry coefficient","molar_mass_g_mol":"Molar mass","saturation_curve":"Saturation curve","water_partition_evidence":"Water partition evidence","ior":"Refractive index (render)","diameter_m":"Particle diameter","transport_efficiency":"Transport efficiency","scattering_coefficient":"Scattering coefficient","absorption_coefficient":"Absorption coefficient","mayr":"Mayr literature references"}
var records:Dictionary={}
var aliases:Dictionary={}
var fields:Dictionary={}
var source_refs:Dictionary={}
var field_refs:Dictionary={}
var coverage:Dictionary={}
var phase_data:Dictionary={}
var registry:Dictionary={}
var origins:Dictionary={}
var loaded=false

static func label(key:String)->String:
	return str(LABELS.get(key,key.replace("_"," ").replace("-"," ").capitalize()))
static func is_empty_value(v:Variant)->bool:
	return v==null or (v is String and v.is_empty())
static func short(v:Variant)->String:
	if v==null:return "No data"
	if v is bool:return "Yes" if v else "No"
	if v is float:return str(v)
	if v is Dictionary:return "%d fields"%v.size()
	if v is Array:return "%d entries"%v.size()
	return str(v)
func _read(provider:Object,method:String,file:String,required:bool=false)->Dictionary:
	var raw=""
	if provider!=null and provider.has_method(method):
		raw=str(provider.call(method))
		origins[file]="Compiled runtime data"
	elif not required and not OS.has_feature("web"):
		# Source checkout preview only; packaged builds have the compiled bridge.
		var path=ProjectSettings.globalize_path("res://").path_join("../crates/sim/data/"+file).simplify_path()
		if FileAccess.file_exists(path):raw=FileAccess.get_file_as_string(path);origins[file]="Working-tree audit (development fallback)"
	if raw.is_empty():origins[file]="Unavailable"
	var parsed=JSON.parse_string(raw) if not raw.is_empty() else null
	return parsed if parsed is Dictionary else {}
func _record(id:String,title:String,category:String,group:String,payload:Dictionary,status:String="",hidden:bool=false)->void:
	records[id]={"id":id,"title":title,"category":category,"group":group,"data":payload,"status":status,"hidden":hidden}
func _alias(value:String,id:String)->void:
	if not value.is_empty() and not aliases.has(value):aliases[value]=id
func _field(key:String,context:String)->void:
	if key=="source" or key=="rules_source" or key.begins_with("["):return
	if not fields.has(key):fields[key]=true;field_refs[key]=[]
	var refs:Array=field_refs[key]
	if not refs.has(context):refs.append(context)
func _scan(v:Variant,context:String,key:String="")->void:
	if v is Dictionary:
		for k in v:
			var n=str(k)
			_field(n,context)
			_scan(v[k],context,n)
	elif v is Array:
		for child in v:_scan(child,context,key)
	elif v is String and key in ["source","rules_source","references"] and not v.is_empty():
		if not source_refs.has(v):source_refs[v]=[]
		var refs:Array=source_refs[v]
		if not refs.has(context):refs.append(context)
func _reference_entries(refs:Array)->Array:
	var result=[]
	for ref in refs:
		if records.has(ref):result.append({"entry":ref,"name":records[ref].title,"status":records[ref].status})
	return result
func load_data()->bool:
	if loaded:return not registry.is_empty()
	loaded=true
	var provider=ClassDB.instantiate("SandboxWorld") if ClassDB.class_exists("SandboxWorld") else null
	registry=_read(provider,"substance_registry_json","substance_properties.json",true)
	coverage=_read(provider,"physics_coverage_json","physics_coverage.json")
	phase_data=_read(provider,"phase_equilibria_json","phase_equilibria.json")
	if registry.is_empty():return false
	var cov_by_id:Dictionary={}
	for item in coverage.get("substances",[]):cov_by_id[str(item.get("id",""))]=item
	var inverse:Dictionary={}
	for s in registry.get("substances",[]):
		var id=str(s.get("id",""));var name=str(s.get("name",id));var phase=str(s.get("phase","unknown"))
		var classification:Dictionary=s.get("classification",{}) if s.get("classification") is Dictionary else {}
		var family=str(classification.get("family","unclassified"))
		var c:Dictionary=cov_by_id.get(id,{})
		var runtime_status=str(c.get("coverage","catalog_only" if phase=="unknown" else "Not audited"))
		var entry_id="substance:"+id
		_record(entry_id,name,"Substances",label(phase)+" / "+label(family),s.duplicate(true),runtime_status)
		_alias(id,entry_id);_alias(name,entry_id);inverse[id]=[]
	for i in registry.get("interactions",[]):
		var id=str(i.get("id",""));var r="interaction:"+id
		_record(r,label(id),"Interactions / reactions",label(str(i.get("kind","other"))),i.duplicate(true),str(i.get("status","")))
		var item:Dictionary=records[r]
		if i.get("model_kind","")=="formal-stoichiometry":item.status="Modeled - formal stoichiometry"
		elif i.get("model_kind","")=="fluorescence-speciation":item.status="Modeled - equilibrium + fluorescence"
		elif i.get("model_kind","")=="aqueous-speciation":item.status="Modeled - dissolved aqueous speciation"
		elif str(i.get("status",""))=="not_modeled" and i.has("visual_result"):item.status="Not modeled · visual only"
		elif str(i.get("status",""))=="not_modeled":item.status="Not modeled"
		elif str(i.get("notes","")).contains("symbolic educational model"):item.status="Illustrative ledger"
		_alias(id,r)
		for participant in i.get("participants",[]):
			if inverse.has(participant):inverse[participant].append(r)
		for term in i.get("formal_products",[]):
			var product=str(term.get("substance",""))
			if inverse.has(product):inverse[product].append(r)
	# Interface evidence is distinct from bulk liquid and wall properties.
	var wetting_by_id={}
	for key in WETTING.PAIRS:
		var pair:Dictionary=WETTING.registry_record(str(key))
		var wet_id="wetting:"+str(key);var species=str(pair["liquid"])
		_record(wet_id,str(key).replace("-"," ").capitalize(),"Optical / material data","Wetting interfaces",pair,str(pair["evidence"]))
		if not wetting_by_id.has(species):wetting_by_id[species]=[]
		wetting_by_id[species].append(wet_id)
	# Per-species render records are linked independently of physical evidence.
	var optical_by_name={}
	var registered_optics=OPTICAL.REFERENCE.duplicate(true)
	for s in registry.get("substances",[]):
		if str(s.get("phase",""))!="liquid":continue
		var p:Dictionary=s.get("properties",{}).get("refractive_index",{})
		if p.is_empty():continue
		registered_optics[str(s.get("name",""))]={"ior":p["value"],"temperature_k":p.get("temperature_k"),"source":p.get("source",""),"provenance":p.get("provenance","reference"),"evidence":p.get("evidence","approximate"),"notes":p.get("notes","")}
	for kind in ["Reference liquids","Particulate optics"]:
		var table:Dictionary=registered_optics if kind=="Reference liquids" else OPTICAL.PARTICULATE
		for name in table:
			var id="optical:"+kind+":"+str(name);var payload:Dictionary=table[name].duplicate(true)
			payload["substance"]=name
			payload["presentation_only"]=true
			var expected_optical=["absorption_coefficient","scattering_coefficient","transparency"] if kind=="Reference liquids" else ["absorption_coefficient","scattering_coefficient"]
			var missing={}
			for field in expected_optical:
				if not payload.has(field):missing[field]={"value":"No data","status":"No direct coefficient registered; applicability / model varies"}
			payload["expected_optical_fields"]=missing
			_record(id,str(name),"Optical / material data",kind,payload,"Reference" if kind=="Reference liquids" else "Illustrative")
			if not optical_by_name.has(name):optical_by_name[name]=[]
			optical_by_name[name].append(id)
	# Atmospheric descriptor is generated from the same constants as the
	# boundary and near-field solver; it references existing compound IDs.
	var ambient_by_id={}
	if provider!=null and provider.has_method("ambient_air_registry_json"):
		var parsed=JSON.parse_string(str(provider.ambient_air_registry_json()))
		if parsed is Dictionary:
			var air_id="ambient:room-air"
			_record(air_id,"Room air (fixed reference)","Optical / material data","Ambient media",parsed,"Model reference")
			for component in parsed.get("components",[]):ambient_by_id[str(component.get("substance",""))]=air_id
	# Bulk wall material and explicit evidence per chemical identity are shared
	# with Rust. This is a reference catalog, not a compatibility verdict.
	var wall_data=_read(provider,"wall_material_registry_json","wall_materials.json")
	var wall_by_substance:Dictionary={}
	var wall:Dictionary=wall_data.get("material",{})
	if not wall.is_empty():
		var material_id=str(wall.get("id",""));var wall_entry="material:"+material_id
		var payload:Dictionary=wall.duplicate(true)
		var wall_refs:Array=[]
		for contact in wall_data.get("contacts",[]):
			var species_id=str(contact.get("substance_id",""));var species_ref="substance:"+species_id
			if not records.has(species_ref):continue
			var contact_id="wall-contact:"+material_id+":"+species_id
			var status=label(str(contact.get("status","unknown")));var body:Dictionary=contact.duplicate(true)
			body["chemical_exchange"]="Not modeled; impermeable numerical boundary"
			_record(contact_id,records[species_ref].title+" / glass","Optical / material data","Wall contact evidence",body,status)
			wall_by_substance[species_id]=contact_id;wall_refs.append(contact_id)
		payload["contact_evidence"]=_reference_entries(wall_refs)
		_record(wall_entry,str(wall.get("name",material_id)),"Optical / material data","Vessel materials",payload,"Reference material")
		_alias(material_id,wall_entry)
	var phase_by_substance:Dictionary={}
	for raw in phase_data.get("pure",[]):
		var id="phase:pure:"+str(raw.get("id",raw.get("name","")));var name=str(raw.get("name",raw.get("id","")))
		_record(id,name,"Phase equilibrium","Pure curves",raw.duplicate(true),str(raw.get("status","")))
		phase_by_substance[str(raw.get("id",""))]=id
	for raw in phase_data.get("pairs",[]):
		var names:Array=raw.get("components",[]);var title=" + ".join(names)
		_record("phase:pair:"+title,title,"Phase equilibrium","Binary models",raw.duplicate(true),str(raw.get("method","")))
	# Actual audited binary pairs. Identity-pair records are exposed through
	# per-species indexes and search rather than 3,000 expanded tree leaves.
	var pair_by_substance:Dictionary={}
	var liquid_by_substance:Dictionary={}
	for raw in coverage.get("liquid_binary_pairs",[]):
		_add_pair(raw,"Liquid binary pairs",liquid_by_substance,false)
	for raw in coverage.get("identity_pairs",[]):
		_add_pair(raw,"Identity pairs",pair_by_substance,true)
	for s in registry.get("substances",[]):
		var id=str(s.get("id",""));var name=str(s.get("name",id));var entry_id="substance:"+id;var row:Dictionary=records[entry_id].data
		var c:Dictionary=cov_by_id.get(id,{})
		if not c.is_empty():row["coverage"]=c.duplicate(true)
		var actual:Dictionary=row.get("properties",{})
		var expected:Dictionary={}
		var phase=str(s.get("phase","unknown"))
		for field in REQUIRED.get(phase,[]):
			var audit=str(c.get("fields",{}).get(field,""))
			if actual.has(field):continue
			# Existing model and render references are not invented physical fields.
			if field=="saturation_curve" and phase_by_substance.has(id):
				expected[field]={"value":phase_by_substance[id],"status":audit if not audit.is_empty() else "Reference"}
			elif field=="water_partition_evidence" and audit=="registered":
				expected[field]={"value":"Registered; see interactions","status":"Registered"}
			elif field=="refractive_index" and optical_by_name.has(name):
				var optical=registered_optics.get(name,{})
				expected[field]={"value":optical.get("ior","No data"),"entry":optical_by_name[name][0],"status":"Render only; physical missing","physical_missing":true,"source":optical.get("source","")}
			else:
				expected[field]={"value":"No data","status":audit if not audit.is_empty() else "Missing"}
		if not expected.is_empty():row["expected_missing_or_external_fields"]=expected
		if phase=="unknown":row["applicability"]="Unknown phase / catalog context; physical requirements are not assumed."
		if phase=="liquid":
			row["bubble_material_model"]={"applicability":"Actual pure bulk liquid only; solvent mixtures use supported solver models or illustrative defaults.","viscosity_precedence":"Solver value at current temperature, then frozen room-temperature reference for appearance only.","foam_stability":actual.get("film_stability",{"value":"Not established","provenance":"illustrative_estimate","status":"Unknown; no stabilization inferred","notes":"Transient bare films may occur; no sustained foam parameter is invented."}),"wetting":"Only known liquid / wall pairs affect capillary attraction; missing angle is neutral.","missing_reference_fallback":{"surface_tension_n_m":{"value":.05,"unit":"N/m","provenance":"illustrative_estimate","status":"Render fallback, not physical data"},"density_kg_m3":{"value":997.,"unit":"kg/m3","provenance":"illustrative_estimate","status":"Render fallback, not physical data"},"refractive_index":{"value":1.333,"unit":"1","provenance":"illustrative_estimate","status":"Render fallback, not physical data"}}}
		elif phase in ["gas","solid"]:row["bubble_material_model"]={"applicability":"Not a bulk liquid; no liquid-film property inferred."}
		row["related_interactions"]=_reference_entries(inverse.get(id,[]))
		if ambient_by_id.has(id):row["ambient_reference"]=_reference_entries([ambient_by_id[id]])
		if wetting_by_id.has(id):row["wetting_references"]=_reference_entries(wetting_by_id[id])
		if wall_by_substance.has(id):row["wall_contact_reference"]=wall_by_substance[id]
		row["model_coverage_status"]=str(c.get("coverage","catalog_only" if phase=="unknown" else "Not audited"))
		var absent:Array=[]
		for f in expected:
			if str(expected[f].get("value",""))=="No data" or bool(expected[f].get("physical_missing",false)):absent.append(f)
		row["expected_missing_count"]=absent.size()
		if not absent.is_empty():row["expected_missing_fields"]=absent
		if phase_by_substance.has(id):row["phase_equilibrium_reference"]=phase_by_substance[id]
		if optical_by_name.has(name):row["optical_references"]=_reference_entries(optical_by_name[name])
		else:row["optical_references"]={"value":"No data","status":"No render profile registered; generic fallback; not evidence of transparency"}
		if pair_by_substance.has(id) or liquid_by_substance.has(id):
			var index_id="coverage:index:"+id
			_record(index_id,name,"Model coverage","Pairs by substance",{"substance":id,"identity_pairs":_reference_entries(pair_by_substance.get(id,[])),"liquid_binary_pairs":_reference_entries(liquid_by_substance.get(id,[]))},"Audit index")
			row["pair_coverage_index"]=index_id
	_record("overview","Registry overview","Overview","",{"registry_schema":registry.get("schema_version"),"substances":registry.get("substances",[]).size(),"interactions":registry.get("interactions",[]).size(),"coverage_summary":coverage.get("summary",{}),"data_origins":origins.duplicate(true),"interpretation":"Missing ≠ inert. Evidence ≠ active calculation."},"Read-only")
	if not coverage.is_empty():_record("coverage:summary","Coverage summary","Model coverage","Audit",coverage.get("summary",{}).duplicate(true),"Audit")
	# Discover field definitions and references directly from actual records.
	for id in records.keys():
		if not records[id].hidden:_scan(records[id].data,id)
	var source_number=0
	for source in source_refs:
		source_number+=1;var id="source:"+str(source_number)
		_record(id,str(source),"Sources","References",{"citation":source,"referenced_by":_reference_entries(source_refs[source])},"Reference")
		_alias(str(source),id)
	for k in fields:
		var count:int=field_refs[k].size()
		_record("field:"+str(k),label(k),"Field definitions","Schema fields",{"key":k,"unit":UNITS.get(k,"Not specified"),"registry_entries":count,"used_by":_reference_entries(field_refs[k]),"interpretation":"This is a discovered field name, not a new physical constant or a model guarantee."},"Schema")
	return true
func _add_pair(raw:Dictionary,group:String,by_substance:Dictionary,hidden:bool)->void:
	var ids:Array=raw.get("participants",[])
	if ids.size()!=2:return
	var names:Array=[]
	for item in ids:
		var ref=aliases.get(str(item),"")
		names.append(records[ref].title if records.has(ref) else str(item))
	var title=" + ".join(names)
	var id="coverage:"+group+":"+":".join(ids)
	_record(id,title,"Model coverage",group,raw.duplicate(true),str(raw.get("status",raw.get("vle",""))),hidden)
	for item in ids:
		if not by_substance.has(item):by_substance[item]=[]
		by_substance[item].append(id)
func resolve(v:Variant)->String:
	if not v is String:return ""
	if records.has(v):return v
	return str(aliases.get(v,""))
func field_link(key:String)->String:
	var id="field:"+key
	return id if records.has(id) else ""
func matching(query:String,cap:int=500)->Array:
	var out=[]
	var q=query.strip_edges().to_lower()
	for id in records:
		var r:Dictionary=records[id]
		if q.is_empty():
			if not r.hidden:out.append(id)
		elif (str(r.title)+" "+id+" "+str(r.group)+" "+str(r.status)+" "+str(r.data.get("formula",""))).to_lower().contains(q):
			out.append(id)
		if out.size()>=cap:break
	return out
