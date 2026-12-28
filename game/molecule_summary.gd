extends RefCounted
## Presentation of a verified solver snapshot; no duplicate chemistry ledger.
const CATALOG=preload("res://molecule_catalog.gd")
const FLOW=preload("res://molecule_flow.gd")
static func groups(s:Dictionary)->Array:
	var names=s.get("names",[]);var amounts=s.get("amounts",[]);var phases=s.get("phases",[])
	var has_phase=phases.size()==names.size() and not names.is_empty()
	var result=[]
	for phase in ([-1] if not has_phase else [0,1,2,-1]):
		var ids=[];var total=0.
		for i in mini(names.size(),amounts.size()):
			var ph=int(phases[i]) if has_phase else -1
			if ph not in [0,1,2]:ph=-1
			var q=float(amounts[i])
			if q>0. and ph==phase:ids.append(i);total+=q
		if ids.is_empty():continue
		ids.sort_custom(func(a,b):return float(amounts[a])>float(amounts[b]))
		result.append({"phase":phase,"ids":ids,"total":total})
	return result
static func phase_name(phase:int)->String:
	return ["Liquid / aqueous","Solid","Gas"][phase] if phase>=0 and phase<3 else "Tracked composition"
static func display_name(s:Dictionary,i:int,with_direction:bool=true)->String:
	var names=s.get("names",[]);var keys=s.get("keys",names);var phases=s.get("phases",[]);var directions=s.get("directions",[])
	var title=str(names[i])
	if phases.size()==names.size():
		title="Water vapor" if str(keys[i])=="Water" and int(phases[i])==2 else str(keys[i])
	if with_direction and i<directions.size() and not str(directions[i]).is_empty():title=str(directions[i]).replace("->",char(8594))+" "+title
	return title
static func amount(q:float,basis:String)->String:
	var unit=basis.split(char(183))[0].split(",")[0].strip_edges()
	if unit=="Model fraction":return "%.1f%% model share"%(q*100.)
	if unit in ["mmol","mmol/s"]:
		var suffix="/s" if unit=="mmol/s" else ""
		if q<.001:return ("%.2f nmol"%(q*1e6))+suffix
		if q<1.:return ("%.2f "%(q*1000.))+char(181)+"mol"+suffix
		return ("%.2f mmol"%q)+suffix
	if unit in ["g","mg","mL","kPa","ppm",char(181)+"mol"]:
		if q<.001 and q>0.:return str(q)+" "+unit
		return "%.2f %s"%[q,unit]
	if q<.001 and q>0.:return str(q)
	return "%.3f"%q
static func share(q:float,total:float)->String:
	if total<=0.:return "--"
	var f=maxf(0.,q/total)
	if f==0.:return "0.0%"
	if f<.000001:return "%.2f ppb"%(f*1e9)
	if f<.001:return "%.1f ppm"%(f*1e6)
	return "%.1f%%"%(100.*f)
static func meta(s:Dictionary)->String:
	if s.has("summary"):return str(s["summary"])
	var parts=[]
	if s.has("liquid_ml"):parts.append("%.1f mL"%float(s["liquid_ml"]))
	if s.has("temperature"):parts.append("%.1f C"%float(s["temperature"]))
	if s.has("pressure"):parts.append("%.2f kPa"%float(s["pressure"]))
	if s.has("ph") and float(s["ph"])>=0.:parts.append("pH %.2f"%float(s["ph"]))
	return " | ".join(parts)

static func is_rate(s:Dictionary)->bool:
	return str(s.get("basis","")).split(char(183))[0].split(",")[0].strip_edges()=="mmol/s"
static func phase_short(phase:int)->String:
	return ["L/aq","Solid","Gas"][phase] if phase>=0 and phase<3 else "Phase ?"
static func sections(s:Dictionary)->Array:
	# One ordered stream of headers/rows shared by vessel, vent, pipe and
	# condenser. Separate units are never mixed into one denominator.
	var result=[];var rate_samples=s.get("flow_samples",[])
	if is_rate(s):rate_samples=[s]
	for k in rate_samples.size():
		var flow:Dictionary=rate_samples[k];var prefix="flow/"+str(k)+"/"
		var description=str(flow.get("flow_label","Measured species flux"))
		if not description.is_empty():result.append({"key":prefix+"label","title":description,"tint":Color("a9c6d5"),"ids":[],"direction":""})
		var grouped=FLOW.rate_groups(flow)
		if grouped.is_empty():result.append({"key":prefix+"status","title":FLOW.empty_message(str(flow.get("flow_status","idle"))),"tint":Color("a9b5c5"),"ids":[],"direction":""})
		for group in grouped:
			var d=str(group["direction"])
			result.append({"key":prefix+d,"title":FLOW.heading(d)+" | "+amount(float(group["total"]),"mmol/s"),"tint":FLOW.tint(d),"ids":group["ids"],"total":group["total"],"direction":d,"sample":flow,"rate":true})
	if not is_rate(s):
		for g in groups(s):
			var phase=int(g["phase"])
			result.append({"key":"inventory/"+str(phase),"title":phase_name(phase)+" | "+amount(float(g["total"]),str(s.get("basis","Model equivalents"))),"tint":Color("80c5df"),"ids":g["ids"],"total":g["total"],"direction":"","sample":s,"rate":false})
	return result
