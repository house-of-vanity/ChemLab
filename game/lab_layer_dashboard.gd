extends RefCounted
## Compact, read-only presentation of existing solver snapshots. No new
## chemistry, field interpolation, derivation of velocity, or per-frame scans.
const SUMMARY=preload("res://molecule_summary.gd")
const FLOW=preload("res://molecule_flow.gd")
const COMPOSITION=preload("res://lab_composition.gd")
const NAMES=["Appearance","Composition","pH","Temperature","Gas pressure","Motion","Phases","Surface temperature"]
const NA="Not modeled"

static func metric(label:String,value:String)->Array:return [label,value]
static func num(value:Variant,unit:String="",digits:int=2)->String:
	if not (value is float or value is int) or not is_finite(float(value)):return NA
	var q=float(value)
	if absf(q)>0. and absf(q)<pow(10.,-digits):
		# GDScript's format operator does not support C-style %e in Web.
		var exponent=floori(log(absf(q))/log(10.))
		var mantissa=q/pow(10.,exponent) if exponent>=-300 else 0.
		var small="%.2fe%d"%[mantissa,exponent] if exponent>=-300 else str(q)
		return small+(" "+unit if not unit.is_empty() else "")
	return (("%."+str(digits)+"f")%q)+(" "+unit if not unit.is_empty() else "")
static func val(row:Dictionary,key:String,unit:String="",digits:int=2)->String:return num(row.get(key),unit,digits)
static func percent(row:Dictionary,key:String)->String:
	return num(float(row[key])*100.,"%",0) if row.has(key) else NA
static func range_value(a:Variant,unit:String="°C")->String:
	if a==null or a.size()==0:return NA
	return "%.1f–%.1f %s"%[Array(a).min(),Array(a).max(),unit]
static func max_flux(a:Variant,unit:String)->String:
	if a==null or a.size()==0:return NA
	var best=0.
	for q in a:best=maxf(best,absf(float(q)))
	return num(best,unit,3)
static func inventory(row:Dictionary)->Dictionary:
	var totals=[0.,0.,0.];var names=["—","—","—"];var strongest=[0.,0.,0.];var unique={};var amounts=row.get("amounts",[]);var keys=row.get("keys",[]);var phases=row.get("phases",[])
	for i in mini(amounts.size(),mini(keys.size(),phases.size())):
		var phase=int(phases[i]);var amount=float(amounts[i])
		if phase not in [0,1,2] or amount<=0.:continue
		totals[phase]+=amount;unique[str(keys[i])]=true
		if amount>strongest[phase]:
			strongest[phase]=amount;names[phase]=SUMMARY.display_name(row,i,false)
	return {"totals":totals,"names":names,"strongest":strongest,"count":unique.size()}
static func main_phase(i:Dictionary,p:int)->String:
	return str(i["names"][p]) if float(i["totals"][p])>0. else "None"
static func phase_share(i:Dictionary,p:int)->String:
	return SUMMARY.share(float(i["strongest"][p]),float(i["totals"][p])) if float(i["totals"][p])>0. else "—"
static func flow_metrics(sample:Dictionary)->Dictionary:
	var parts=sample.get("flow_samples",[])
	if SUMMARY.is_rate(sample):parts=[sample]
	var totals={"IN":0.,"OUT":0.,"G->L":0.,"L->G":0.}
	var known=false;var partial=false;var main="—";var strongest=0.
	for s in parts:
		var status=str(s.get("flow_status","unknown"))
		known=known or status!="unknown"
		partial=partial or status=="unknown" or str(s.get("flow_label","")).contains("partial")
		for entry in FLOW.rows_from(s):
			var dir=str(entry["direction"]);var q=float(entry["q"])
			if totals.has(dir):totals[dir]+=q
			if dir in ["IN","OUT"] and q>strongest:main=str(entry["key"]);strongest=q
	return {"in":num(totals["IN"],"mmol/s",3) if known else NA,"out":num(totals["OUT"],"mmol/s",3) if known else NA,"condense":num(totals["G->L"],"mmol/s",3) if known else NA,"main":main,"status":"Partial rates" if partial and known else ("Rates available" if known else "Rates unavailable")}
static func build(layer:int,kind:String,sample:Dictionary,row:Dictionary,extra:Dictionary)->Dictionary:
	layer=clampi(layer,0,7)
	var p=bool(extra.get("pinned",false))
	var data={"mode":NAMES[layer]+("  ·  Locked" if p else ""),"layer":layer,"summary":"","basis":"","metrics":[]}
	var m:Array=[]
	if kind=="jetfoil":
		var j:Dictionary=extra.get("jet",{});var foil=j.get("foil",[]);data["summary"]="Stainless steel · thin foil";data["basis"]="Nominal sheet mass / thermal estimate"
		match layer:
			3,7:m=[metric("Center",num(foil[40],"°C",1) if foil.size()==81 else NA),metric("Surface range",range_value(foil)),metric("Heat to foil",val(j,"plate_power","W",3)),metric("Outlet",val(j,"outlet_c","°C",1)),metric("Pump wall",val(j,"wall_c","°C",1)),metric("Model", "Thermal estimate")]
			5:m=[metric("Air throughput",num(float(j["actual_flow"])*1e6,"mL/s",3) if j.has("actual_flow") else NA),metric("Heat to foil",val(j,"plate_power","W",3)),metric("Pump", "On" if j.get("on",false) else "Off"),metric("Drive",percent(j,"power")),metric("Outlet",val(j,"outlet_c","°C",1)),metric("Velocity",NA)]
			2:m=[metric("pH","Not applicable"),metric("Phase","Solid")]
			4:m=[metric("Pressure",NA),metric("Pump","On" if j.get("on",false) else "Off")]
			_:m=[metric("Material","Steel alloy"),metric("Phase","Solid"),metric("Nominal mass","2.048 g")]
	elif kind=="nearfield":
		var f=flow_metrics(sample);var local=0.;var dominant="—";var peak=0.;var keys=sample.get("keys",sample.get("names",[]));var amounts=sample.get("amounts",[])
		for i in mini(keys.size(),amounts.size()):
			var q=float(amounts[i]);local+=q
			if q>peak:peak=q;dominant=str(keys[i])
		data["summary"]=str(extra.get("connection","Local cell"));data["basis"]="Cell diagnostic; flow refers to vent, not cell"
		m=[metric("Tracked cell amount",num(local,"mmol",3)),metric("Dominant excess",dominant),metric("Vent in",f["in"]),metric("Vent out",f["out"]),metric("Cell velocity",NA),metric("Cell pH",NA)]
	elif kind in ["link","vent"]:
		var f=flow_metrics(sample);data["summary"]=str(extra.get("connection",sample.get("title","Local probe")));data["basis"]=str(sample.get("flow_label","Model-time flow"))+" · mmol/s"
		match layer:
			3,7:m=[metric("Wall range",range_value(extra.get("wall",[]))),metric("At inlet",val(extra,"start_temp","°C",1)),metric("At outlet",val(extra,"end_temp","°C",1)),metric("Transport model","Wall estimate"),metric("Mean fluid temp",NA),metric("Heat flux",NA)]
			4:m=[metric("Endpoint A",val(extra,"start_pressure","kPa",2)),metric("Endpoint B",val(extra,"end_pressure","kPa",2)),metric("Valve",str(extra.get("valve","—"))),metric("Gas flow",val(extra,"gas_flow","mmol/s",3)),metric("In",f["in"]),metric("Out",f["out"])]
			5:m=[metric("In",f["in"]),metric("Out",f["out"]),metric("Gas net",val(extra,"gas_flow","mmol/s",3)),metric("Liquid net",val(extra,"liquid_flow","mL/s",3)),metric("Status",f["status"]),metric("Velocity",NA)]
			1,6:m=[metric("Main transit species",f["main"]),metric("In",f["in"]),metric("Out",f["out"]),metric("Medium",str(extra.get("medium","—"))),metric("Basis","Flux, not inventory"),metric("Status",f["status"])]
			2:m=[metric("Local pH",NA),metric("Medium",str(extra.get("medium","—")))]
			_:m=[metric("Medium",str(extra.get("medium","—"))),metric("Valve",str(extra.get("valve","—"))),metric("In",f["in"]),metric("Out",f["out"]),metric("Main species",f["main"]),metric("Status",f["status"])]
	else:
		var i=inventory(row);var totals:Array=i["totals"];var liquid=float(row.get("liquid_ml",0.));var t:Dictionary=extra.get("transport",{});var wall=extra.get("wall",[]);var f=flow_metrics(sample);var ph=float(row.get("ph",-1.))
		data["summary"]=val(row,"liquid_ml","mL",2)+" liquid   |   "+val(row,"pressure","kPa",2)
		data["basis"]="%s · %d species | mmol"%[main_phase(i,0) if totals[0]>0. else main_phase(i,2),int(i["count"])]
		match layer:
			0:m=[metric("Main liquid",main_phase(i,0)),metric("Main gas",main_phase(i,2)),metric("Liquid volume",val(row,"liquid_ml","mL",2)),metric("Temperature",val(row,"temperature","°C",1)),metric("Pressure",val(row,"pressure","kPa",2)),metric("pH",("~" if row.get("ph_outside",false) else "")+num(ph,"",2) if ph>=0. else NA)]
			1:
				var tracer=COMPOSITION.tracer_name(row) if row.has("keys") else "";var q=0.;var keys=row.get("keys",[]);var amounts=row.get("amounts",[]);var phases=row.get("phases",[])
				for n in keys.size():
					if str(keys[n])==tracer and int(phases[n])==0:q+=float(amounts[n])
				m=[metric("Main liquid",main_phase(i,0)),metric("Liquid mol share",phase_share(i,0)),metric("Tracer",tracer if not tracer.is_empty() else "None"),metric("Tracer mean",num(q/liquid,"mol/L",3) if q>0. and liquid>0. else NA),metric("Main gas",main_phase(i,2)),metric("Main solid",main_phase(i,1))]
			2:m=[metric("pH",("~" if row.get("ph_outside",false) else "")+num(ph,"",2) if ph>=0. else NA),metric("Domain","Approx. / outside" if row.get("ph_outside",false) else ("Modeled" if ph>=0. else "Unavailable")),metric("Main liquid",main_phase(i,0)),metric("Reagent",str(t.get("species","—"))),metric("Peak reagent flux",max_flux(t.get("species_flux",[]),"mmol/s")),metric("Liquid volume",val(row,"liquid_ml","mL",2))]
			3:
				var bands=row.get("column_bands",t.get("temperatures",[]))
				if liquid<=0. and not row.has("column_bands"):bands=[]
				m=[metric("Bulk temperature",val(row,"temperature","°C",1)),metric("Stage range" if row.has("column_bands") else "Liquid range",range_value(bands)),metric("Peak heat flux",max_flux(t.get("heat_flux",[]),"W") if not bands.is_empty() else NA),metric("Heater target",val(row,"source_target","°C",1) if row.get("heat",false) else "Off"),metric("Wall range",range_value(wall)),metric("Model limit",val(row,"temp_limit","°C",0))]
			4:m=[metric("Pressure",val(row,"pressure","kPa",2)),metric("Gas amount",num(totals[2],"mmol",3)),metric("Closure",["Open","Sealed","Evacuated"][clampi(int(row.get("closure",1)),0,2)]),metric("Main gas",main_phase(i,2)),metric("In",f["in"]),metric("Out",f["out"])]
			5:
				data["basis"]="Rates per model second · mixing proxies"
				m=[metric("In",f["in"]),metric("Out",f["out"]),metric("Swirl proxy",percent(row,"swirl")),metric("Turnover proxy",percent(row,"turnover")),metric("Condensing",val(row,"condensing","mmol/s",3)),metric("Status",f["status"])]
				if row.has("column_bottom_flow"):
					m[2]=metric("Bottom net",val(row,"column_bottom_flow","mmol/s",3));m[3]=metric("Top net",val(row,"column_top_flow","mmol/s",3));m[5]=metric("Stage range",range_value(row.get("column_bands",[])))
					data["basis"]="Model-time rates · "+str(f["status"])
			6:m=[metric("Liquid / aq.",num(totals[0],"mmol",3)),metric("Main liquid",main_phase(i,0)),metric("Solid",num(totals[1],"mmol",3)),metric("Main solid",main_phase(i,1)),metric("Gas",num(totals[2],"mmol",3)),metric("Main gas",main_phase(i,2))]
			7:m=[metric("Wall range",range_value(wall)),metric("Wall bottom",num(wall[0],"°C",1) if wall.size()>0 else NA),metric("Wall top",num(wall[-1],"°C",1) if wall.size()>0 else NA),metric("Bulk temperature",val(row,"temperature","°C",1)),metric("Heater target",val(row,"source_target","°C",1) if row.get("heat",false) else "Off"),metric("Model","Surface estimate")]
	while m.size()<6:m.append(metric("—","—"))
	data["metrics"]=m
	return data
