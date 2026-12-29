extends RefCounted
## Liquid/gas/wall interface evidence. The bulk material is shared with the
## material registry; wall treatment changes wetting, not glass composition.
const CATALOG=preload("res://molecule_catalog.gd")
const CLEAN="clean-borosilicate-glass"
const COATED="hydrophobic-coated-glass"
const MATERIAL="borosilicate-glass-3.3"
const G=9.80665
const WATER_DENSITY_SOURCE="https://webbook.nist.gov/cgi/fluid.cgi?Action=Page&ID=C7732185"
const OIL_GRADE={"density_kg_m3":950.,"surface_tension_n_m":.021}
const IAPWS="https://iapws.org/technical-guidance/release/Surf-H2O"
const JFM="https://doi.org/10.1017/jfm.2022.248"
const CLEAN_SOURCE="https://doi.org/10.3390/molecules27113388"
const COATED_SOURCE="https://pmc.ncbi.nlm.nih.gov/articles/PMC10851937/"
# A static contact angle is not a universal liquid constant. No dynamic-angle,
# adsorption, oil/water-interface or arbitrary mixture law is inferred.
const PAIRS={
 "water-clean-glass":{"liquid":"water","surface":CLEAN,"material_id":MATERIAL,"gas":"air","contact_angle_deg":34.,"temperature_ref_k":298.15,"temp_min_k":293.15,"temp_max_k":303.15,"source":CLEAN_SOURCE,"evidence":"representative-reference","notes":"Untreated borosilicate: reported ~34 degrees at room temperature; clean glass varies with surface history. Water density and tension reference near 25 C; temperature dependence uses IAPWS."},
 "oil-clean-glass":{"liquid":"silicone-oil","surface":CLEAN,"material_id":MATERIAL,"gas":"air","contact_angle_deg":0.,"temperature_ref_k":298.15,"temp_min_k":293.15,"temp_max_k":303.15,"source":JFM,"evidence":"representative-grade","notes":"Table 2, silicone oil 20 cSt grade (950 kg/m3, 21 mN/m, completely wetting glass). Unspecified in-game silicone oil uses this representative optical grade, not a universal polymer property. Mesh avoids the mathematical vertical tangent at theta=0."},
 "water-coated-glass":{"liquid":"water","surface":COATED,"material_id":MATERIAL,"gas":"air","contact_angle_deg":106.5,"advancing_contact_angle_deg":113.,"receding_contact_angle_deg":100.,"temperature_ref_k":298.15,"temp_min_k":293.15,"temp_max_k":303.15,"source":COATED_SOURCE,"evidence":"estimated-static-angle","notes":"Measured advancing/receding 113/100 degrees on hydrophobic coated glass; static angle uses their midpoint as a visual estimate. No coating preparation or hysteresis model."}
}
static func valid_surface(id:String)->bool:return id in [CLEAN,COATED]
static func water_tension(temperature_k:float)->float:
 # IAPWS R1-76(2014): saturation pure-water reference, used as air proxy.
 var tau=1.-clampf(temperature_k,273.16,373.15)/647.096
 return .2358*pow(tau,1.256)*(1.-.625*tau)
static func capillary_length(tension:float,density:float)->float:
 return sqrt(maxf(0.,tension)/maxf(1.,density-1.2)/G)
# Material properties are resolved once from the bulk registry/reference
# grade and projected onto any number of wall-contact records.
static func reference_properties(liquid:String)->Dictionary:
 if liquid=="water":
  var bulk:Dictionary=CATALOG.registry_info("Water").get("properties",{})
  return {"density_kg_m3":float(bulk.get("density_kg_m3",{}).get("value",997.05)),"surface_tension_n_m":float(bulk.get("surface_tension_n_m",{}).get("value",water_tension(298.15))),"density_source":WATER_DENSITY_SOURCE,"surface_tension_source":IAPWS}
 if liquid=="silicone-oil":
  var bulk:Dictionary=CATALOG.registry_info("Silicone oil").get("properties",{})
  return {"density_kg_m3":float(bulk.get("density_kg_m3",{}).get("value",OIL_GRADE["density_kg_m3"])),"surface_tension_n_m":float(bulk.get("surface_tension_n_m",{}).get("value",OIL_GRADE["surface_tension_n_m"])),"density_source":JFM,"surface_tension_source":JFM}
 return {}
static func registry_record(id:String)->Dictionary:
 if not PAIRS.has(id):return {}
 var pair:Dictionary=PAIRS[id].duplicate(true)
 pair.merge(reference_properties(str(pair["liquid"])))
 pair["capillary_length_m"]=capillary_length(float(pair["surface_tension_n_m"]),float(pair["density_kg_m3"]))
 return pair
static func profile(d:Dictionary,wall:String,scene_volume:float)->Dictionary:
 if not valid_surface(wall) or scene_volume<=.000001:return {}
 var dominant="";var dominant_amount=0.;var total_other=0.;var liquids={}
 # Only actual liquid species with a registered wetting profile. Trace aqueous
 # solutes are tolerated as a dilute reference, not a surface-tension model.
 for i in d.get("keys",[]).size():
  if int(d["phases"][i])!=0:continue
  var name=str(d["keys"][i]);var amount=float(d["amounts"][i])
  if amount<=0.:continue
  if name in ["Water","Silicone oil"]:
   liquids[name]=true
   if amount>dominant_amount:total_other+=dominant_amount;dominant_amount=amount;dominant=name
   else:total_other+=amount
  else:total_other+=amount
 if liquids.size()!=1 or dominant_amount<=0. or total_other>dominant_amount*.015:return {}
 var id=("water-clean-glass" if wall==CLEAN else "water-coated-glass") if dominant=="Water" else ("oil-clean-glass" if wall==CLEAN else "")
 if not PAIRS.has(id):return {}
 var pair:Dictionary=PAIRS[id];var temp=float(d.get("temperature",25.))+273.15
 # Extend the water tension reference over the liquid range; static contact
 # angle remains a frozen room-temperature representative estimate.
 var properties=reference_properties(str(pair["liquid"]))
 var tension=water_tension(temp) if dominant=="Water" else float(properties["surface_tension_n_m"])
 var density=float(properties["density_kg_m3"])
 var physical_scale=pow(maxf(.001,float(d.get("capacity",350.)))*.000001/scene_volume,1./3.)
 var lc=capillary_length(tension,density)
 return {"id":id,"angle":float(pair["contact_angle_deg"]),"capillary_length_m":lc,"length_scene":lc/physical_scale,"surface_tension_n_m":tension,"density_kg_m3":density,"dilute_reference":total_other>0.,"outside_wetting_temperature":temp<float(pair["temp_min_k"]) or temp>float(pair["temp_max_k"])}
