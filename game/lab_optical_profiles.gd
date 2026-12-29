extends RefCounted
## Room-temperature reference IOR at 589 nm, rendering only.
## No new chemical property or mixture model. Unresolved mixtures keep
## the preexisting generic material; do not silently claim measured optics.
const REFERENCE={
	"Water": {"ior":1.333,"temperature_k":294.65,"source":"Daimon and Masumura 2007; https://refractiveindex.info/?book=H2O&page=Daimon-21.5C&shelf=main"},
	"Ethanol":{"ior":1.361,"temperature_k":293.,"source":"Kozma et al. 2005; https://refractiveindex.info/?book=ethanol&page=Kozma&shelf=organic"},
	"Acetone":{"ior":1.359,"temperature_k":293.,"source":"Rheims et al. 1997; https://refractiveindex.info/?book=acetone&page=Rheims&shelf=organic"},
	"Glycerol":{"ior":1.472,"temperature_k":298.,"source":"Rheims et al. 1997; https://refractiveindex.info/?book=glycerol&page=Rheims&shelf=organic"}
}
# Particle transport proxy, separate from a pure liquid's optical constants.
# Effective diameter and transport efficiency describe a representative fine
# powder, not all forms of the chemical identity. Unknown particles remain unknown.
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
		var mass_concentration=maxf(0.,float(amounts[i]))*float(q.molar_mass_g_mol)/ml
		coefficient+=3.*float(q.transport_efficiency)*mass_concentration/(2.*float(q.density_kg_m3)*float(q.diameter_m))*suspension
	return maxf(0.,coefficient)
static func scene_scattering(d:Dictionary, geometric_volume:float)->float:
	# Convert the simulated liquid volume to graphical vessel length units.
	var metres_per_unit=pow(maxf(0.,float(d.get("liquid_ml",0.))*1e-6)/maxf(1e-8,geometric_volume),1./3.)
	return clampf(scattering_per_m(d)*metres_per_unit,0.,20.)
static func pure_reference(d:Dictionary)->Dictionary:
	var names=d.get("keys",[]);var phases=d.get("phases",[]);var amounts=d.get("amounts",[])
	var name=""
	for i in mini(names.size(),mini(phases.size(),amounts.size())):
		if int(phases[i])!=0 or float(amounts[i])<=.000001:continue
		if not name.is_empty() and name!=str(names[i]):return {}
		name=str(names[i])
	return REFERENCE.get(name,{})

## Shared optical transmission descriptor, independent from raster display tint.
## Existing visible color is an illustrative spectral proxy, not measured absorption.
static func transmission_tint(display:Color,decorative=false)->Color:
	if decorative:return display
	if display.is_equal_approx(Color(.64,.85,.91,.37)):return Color(.98,.99,1.,.045)
	return Color(display.r,display.g,display.b,.25)
