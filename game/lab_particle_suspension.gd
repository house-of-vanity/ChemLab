extends RefCounted
## Finite, read-only display partition of a documented particulate inventory.
## New generated particles begin dispersed; stir transport may resuspend bed
## material. The conservative Stokes settling proxy uses existing particle
## and liquid references only, never creates a new reaction or inventory.
const OPTICAL=preload("res://lab_optical_profiles.gd")
var states:Dictionary={}
var last_time=-1.
func advance(d:Dictionary,model_time:float,depth_m:float,liquid_density:float,liquid_mu:float)->Dictionary:
	var dt=maxf(0.,model_time-last_time) if last_time>=0. else 0.
	last_time=model_time
	var result:Dictionary={};var present:Dictionary={}
	var amounts=d.get("amounts",[]);var phases=d.get("phases",[]);var keys=d.get("keys",[])
	var generation=d.get("generated_fraction",[])
	var activity=clampf(maxf(float(d.get("swirl",0.)),float(d.get("turnover",0.))),0.,1.)
	for i in mini(keys.size(),mini(phases.size(),amounts.size())):
		var name=str(keys[i]);var total=maxf(0.,float(amounts[i]))
		if int(phases[i])!=1 or not OPTICAL.PARTICULATE.has(name) or total<=0.:continue
		present[name]=true
		var generated=total*clampf(float(generation[i]) if i<generation.size() else 0.,0.,1.)
		var prior:Dictionary=states.get(name,{"total":0.,"generated":0.,"suspended":0.})
		var suspended=float(prior.suspended)
		if total<float(prior.total) and float(prior.total)>0.:suspended*=total/float(prior.total)
		suspended=minf(total,suspended+maxf(0.,generated-float(prior.generated)))
		if depth_m<=.00001:suspended=0.
		else:
			var grain:Dictionary=OPTICAL.PARTICULATE[name]
			# Stokes sphere terminal settling speed; only an illustrative
			# representative diameter is known, not a flocculation model.
			var settling=0.
			if liquid_density>0. and liquid_mu>0.:
				settling=9.80665*maxf(0.,float(grain.density_kg_m3)-liquid_density)*pow(float(grain.diameter_m),2.)/(18.*liquid_mu*depth_m)
			var resuspend=activity*activity*.8
			var rate=settling+resuspend
			if rate>0.:
				var balance=total*resuspend/rate
				suspended=lerpf(suspended,balance,1.-exp(-dt*rate))
		# Both render consumers share the same bounded amount. Quantitative
		# inventory, purity, and phase accounting still report the full solid.
		suspended=clampf(suspended,0.,total)
		states[name]={"total":total,"generated":generated,"suspended":suspended}
		result[name]=suspended
	for key in states.keys():
		if not present.has(key):states.erase(key)
	return result
