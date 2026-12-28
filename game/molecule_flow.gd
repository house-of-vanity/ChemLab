extends RefCounted
## Presentation-only directional ledger. Each amount is a measured/accepted
## molar rate from the existing solver. Never derive species flow from pressure,
## composition, visual arrows, or the net volumetric rate.
const IN_COLOR=Color("ff7783")
const OUT_COLOR=Color("65b5ff")
const CHANGE_COLOR=Color("e5bf76")
const UNKNOWN_COLOR=Color("a9b5c5")
const ORDER=["IN","OUT","G->L","L->G","UNKNOWN"]
static func direction(raw:String,reference:int)->String:
	if raw in ["IN","OUT","G->L","L->G"]:return raw
	var e=raw.split("->")
	if e.size()==2 and e[0].is_valid_int() and e[1].is_valid_int() and reference>=0:
		if int(e[1])==reference+1:return "IN"
		if int(e[0])==reference+1:return "OUT"
	return "UNKNOWN"
static func tint(d:String)->Color:
	if d=="IN":return IN_COLOR
	if d=="OUT":return OUT_COLOR
	if d in ["G->L","L->G"]:return CHANGE_COLOR
	return UNKNOWN_COLOR
static func heading(d:String)->String:
	return {"IN":"IN", "OUT":"OUT", "G->L":"CONDENSING (gas to liquid)","L->G":"EVAPORATING (liquid to gas)","UNKNOWN":"Direction unavailable"}.get(d,d)
static func empty_rate(title:String,label:String,status:String="idle")->Dictionary:
	return {"title":title,"basis":"mmol/s","names":[],"keys":[],"amounts":[],"phases":[],"directions":[],"generated_fraction":[],"flow_label":label,"flow_status":status}
static func rows_from(s:Dictionary,reference:int=-1)->Array:
	var result=[];var names=s.get("names",[]);var keys=s.get("keys",names);var qty=s.get("amounts",[]);var phases=s.get("phases",[]);var dirs=s.get("directions",[]);var origin=s.get("generated_fraction",[])
	for i in mini(keys.size(),qty.size()):
		var q=float(qty[i])
		if not is_finite(q) or q<=0.:continue
		var phase=int(phases[i]) if i<phases.size() else -1
		var d=direction(str(dirs[i]) if i<dirs.size() else "",reference)
		result.append({"key":str(keys[i]),"phase":phase,"direction":d,"q":q,"origin":float(origin[i]) if i<origin.size() else -1.})
	return result
static func aggregate(entries:Array,title:String,label:String,status:String="idle")->Dictionary:
	# Aggregate only within the SAME species, phase and direction. Inbound and
	# outbound amounts never cancel, even for the same species on different edges.
	var result=empty_rate(title,label,status);var sums:Dictionary={};var generated:Dictionary={};var unknown:Dictionary={}
	for e in entries:
		var q=float(e.get("q",0.))
		if not is_finite(q) or q<=0.:continue
		var key=[str(e["key"]),int(e["phase"]),str(e["direction"])]
		sums[key]=float(sums.get(key,0.))+q
		var fraction=float(e.get("origin",-1.))
		if fraction<0.:unknown[key]=true
		else:generated[key]=float(generated.get(key,0.))+q*clampf(fraction,0.,1.)
	for key in sums:
		var species=str(key[0]);var phase=int(key[1]);var dir=str(key[2])
		result["names"].append("Water vapor" if species=="Water" and phase==2 else species)
		result["keys"].append(species);result["amounts"].append(sums[key]);result["phases"].append(phase);result["directions"].append(dir);result["generated_fraction"].append(-1. if unknown.has(key) else float(generated.get(key,0.))/float(sums[key]))
	if not sums.is_empty():result["flow_status"]="active"
	return result
static func normalized(s:Dictionary,ref:int,label:String,status:String="idle")->Dictionary:
	var entries=[] if status=="closed" else rows_from(s,ref)
	var result=aggregate(entries,str(s.get("title","Flow")),label,status)
	for k in ["probe_kind","probe_id","summary"]:
		if s.has(k):result[k]=s[k]
	return result
static func rate_groups(s:Dictionary)->Array:
	var out=[];var amounts=s.get("amounts",[]);var names=s.get("names",[]);var dirs=s.get("directions",[])
	for d in ORDER:
		var ids=[];var sum=0.
		for i in mini(names.size(),amounts.size()):
			var actual=direction(str(dirs[i]) if i<dirs.size() else "",-1)
			if actual==d and float(amounts[i])>0.:ids.append(i);sum+=float(amounts[i])
		if ids.is_empty():continue
		ids.sort_custom(func(a,b):return float(amounts[a])>float(amounts[b]))
		out.append({"direction":d,"ids":ids,"total":sum,"phase":-1})
	return out
static func empty_message(status:String)->String:
	return {"closed":"Closed - no flow","unknown":"Species rates not available","idle":"No current modeled flow"}.get(status,"No current modeled flow")
