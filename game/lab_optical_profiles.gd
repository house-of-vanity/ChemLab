extends RefCounted
## Registry-backed pure-liquid appearance. Reference values are display
## proxies when a calibrated solver value is unavailable; no new chemical
## property/mixture law is inferred. REFERENCE is legacy compatibility only.
const CATALOG=preload("res://molecule_catalog.gd")
const REFERENCE={
	"Water": {"ior":1.333,"temperature_k":294.65,"source":"Daimon and Masumura 2007; https://refractiveindex.info/?book=H2O&page=Daimon-21.5C&shelf=main"},
	"Ethanol":{"ior":1.361,"temperature_k":293.,"source":"Kozma et al. 2005; https://refractiveindex.info/?book=ethanol&page=Kozma&shelf=organic"},
	"Acetone":{"ior":1.359,"temperature_k":293.,"source":"Rheims et al. 1997; https://refractiveindex.info/?book=acetone&page=Rheims&shelf=organic"},
	"Glycerol":{"ior":1.472,"temperature_k":298.,"source":"Rheims et al. 1997; https://refractiveindex.info/?book=glycerol&page=Rheims&shelf=organic"}
}
# Particle transport proxy, separate from a pure liquid's optical constants.
# Effective diameter and transport efficiency describe a representative fine
# powder, not all forms of the chemical identity. Unknown particles remain unknown.
const SOLID_APPEARANCE={
	"Calcium carbonate":{"class":"chalk","evidence":"white crystalline powder; representative wet agglomerate","source":"https://pubchem.ncbi.nlm.nih.gov/compound/Calcium-Carbonate"},
	"Calcium citrate (formal ledger)":{"class":"precipitate","evidence":"illustrative, hydration and size unresolved; white powder reference for hydrated calcium citrate only","source":"https://www.fao.org/fileadmin/user_upload/jecfa_additives/docs/monograph4/additive-077-m4.pdf"},
	"Sodium hydroxide":{"class":"crystal","evidence":"white solid reference; granule morphology representative","source":"https://pubchem.ncbi.nlm.nih.gov/compound/Sodium-hydroxide"},
	"Citric acid":{"class":"crystal","evidence":"white or colourless crystals; geometric size illustrative","source":"https://pubchem.ncbi.nlm.nih.gov/compound/Citric-acid"},
	"Iron":{"class":"iron","evidence":"silvery-gray metal and reddish-brown corrosion appearance; no modeled oxide amount","source":"https://pubchem.ncbi.nlm.nih.gov/element/Fe"},
	"Magnesium":{"class":"magnesium","evidence":"neutral metallic reference, no oxide identity/amount inferred from appearance","source":"https://pubchem.ncbi.nlm.nih.gov/element/Mg"},
	"Iodine":{"class":"iodine","evidence":"bluish-black solid; no metallic identity assigned","source":"https://pubchem.ncbi.nlm.nih.gov/element/Iodine"},
}
const PARTICULATE={
	"Calcium carbonate":{"density_kg_m3":2710.,"molar_mass_g_mol":100.09,"diameter_m":1.9e-6,"transport_efficiency":.7,"evidence":"illustrative transport efficiency; measured example size and density","source":"https://pmc.ncbi.nlm.nih.gov/articles/PMC9545571/; https://handbookofmineralogy.org/wp-content/uploads/2022/07/calcite.pdf"}
}
static func scattering_per_m(d:Dictionary)->float:
	var ml=maxf(0.,float(d.get("liquid_ml",0.)))
	if ml<.00001:return 0.
	var keys=d.get("keys",[]);var phases=d.get("phases",[]);var amounts=d.get("amounts",[])
	# The visible suspended fraction tracks model swirl; not a settling solver.
	var dispersed=clampf(float(d.get("swirl",0.)),0.,1.)
	var suspension=lerpf(.015,1.,smoothstep(0.,.65,dispersed))
	var coefficient=0.
	for i in mini(keys.size(),mini(phases.size(),amounts.size())):
		if int(phases[i])!=1 or not PARTICULATE.has(str(keys[i])):continue
		var q:Dictionary=PARTICULATE[str(keys[i])]
		var amount=maxf(0.,float(amounts[i]))
		var suspended=float(d.get("particle_suspended",{}).get(str(keys[i]),amount*suspension))
		var mass_concentration=clampf(suspended,0.,amount)*float(q.molar_mass_g_mol)/ml
		coefficient+=3.*float(q.transport_efficiency)*mass_concentration/(2.*float(q.density_kg_m3)*float(q.diameter_m))
	return maxf(0.,coefficient)
static func scene_scattering(d:Dictionary, geometric_volume:float)->float:
	# Convert the simulated liquid volume to graphical vessel length units.
	var metres_per_unit=pow(maxf(0.,float(d.get("liquid_ml",0.))*1e-6)/maxf(1e-8,geometric_volume),1./3.)
	return clampf(scattering_per_m(d)*metres_per_unit,0.,20.)
# Resolve only one actual liquid-phase species. A gas/solid appearance or
# a solution is not a pure-liquid reference even if it includes a liquid
# catalog identity. Unknown mixtures retain the conservative render defaults.
static func pure_liquid_name(d:Dictionary)->String:
	var names=d.get("keys",[]);var phases=d.get("phases",[]);var amounts=d.get("amounts",[])
	var name=""
	for i in mini(names.size(),mini(phases.size(),amounts.size())):
		if int(phases[i])!=0 or float(amounts[i])<=.000001:continue
		if not name.is_empty() and name!=str(names[i]):return ""
		name=str(names[i])
	return name

# Open vessels can acquire trace ambient humidity. Preserve the fixed
# dominant-liquid reference if only atmospheric species are present below
# 0.01 mol%, not for genuine liquid mixtures or arbitrary solutes.
static func atmospheric_trace_reference_name(d:Dictionary)->String:
	var exact=pure_liquid_name(d)
	if not exact.is_empty():return exact
	var names=d.get("keys",[]);var phases=d.get("phases",[]);var amounts=d.get("amounts",[])
	var main="";var main_q=0.;var total=0.
	for i in mini(names.size(),mini(phases.size(),amounts.size())):
		if int(phases[i])!=0:continue
		var q=maxf(0.,float(amounts[i]));total+=q
		if q>main_q:main_q=q;main=str(names[i])
	if main_q<=0. or total-main_q>main_q*.0001:return ""
	for i in mini(names.size(),mini(phases.size(),amounts.size())):
		if int(phases[i])!=0 or float(amounts[i])<=.000001 or str(names[i])==main:continue
		if str(names[i]) not in ["Water","Oxygen","Nitrogen","Argon","Carbon dioxide"]:return ""
	return main

static func bulk_reference(d:Dictionary)->Dictionary:
	var name=atmospheric_trace_reference_name(d)
	if name.is_empty():return {}
	var record=CATALOG.registry_info(name)
	if str(record.get("phase",""))!="liquid":return {}
	var props:Dictionary=record.get("properties",{})
	var result:Dictionary={"name":name,"reference_only":true}
	for field in ["density_kg_m3","dynamic_viscosity_pa_s","surface_tension_n_m","refractive_index","film_stability"]:
		var p:Dictionary=props.get(field,{})
		var value=float(p.get("value",-1.))
		if not is_finite(value) or (value<0. or (value==0. and field!="film_stability")):continue
		result[field]=value
	# Use a solver-evaluated viscosity preferentially in the caller.
	# These references remain fixed display proxies outside measured T/P.
	return result

static func pure_reference(d:Dictionary)->Dictionary:
	var name=atmospheric_trace_reference_name(d)
	if name.is_empty():return {}
	var record=CATALOG.registry_info(name)
	if str(record.get("phase",""))!="liquid":return {}
	var property:Dictionary=record.get("properties",{}).get("refractive_index",{})
	var ior=float(property.get("value",0.))
	if ior>1. and ior<2.5:return {"ior":ior,"temperature_k":property.get("temperature_k"),"source":property.get("source",""),"reference_only":true}
	return REFERENCE.get(name,{})

## Shared optical transmission descriptor, independent from raster display tint.
## Existing visible color is an illustrative spectral proxy, not measured absorption.
static func transmission_tint(display:Color,decorative=false)->Color:
	if decorative:return display
	if display.is_equal_approx(Color(.64,.85,.91,.37)):return Color(.98,.99,1.,.045)
	return Color(display.r,display.g,display.b,.25)
