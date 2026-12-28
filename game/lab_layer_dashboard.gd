extends RefCounted
## Compact, read-only presentation of existing solver snapshots. No new
## chemistry, field interpolation, derivation of velocity, or per-frame scans.
const SCI=preload("res://lab_scientific_display.gd")
const SUMMARY=preload("res://molecule_summary.gd")
const FLOW=preload("res://molecule_flow.gd")
const COMPOSITION=preload("res://lab_composition.gd")
const NAMES=["Appearance","Composition","pH","Temperature","Gas pressure","Motion","Phases","Surface temperature"]
const NA="Not modeled"

static func metric(label:String,value:String)->Array:return [label,value]
static func num(value:Variant,unit:String="",digits:int=2)->String:
	return SCI.number(value,unit,digits)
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
static func slot(label:String,value:String,hint:String,zero_dash=false)->Dictionary:
	var token=value.split(" ",false)[0].replace("%","") if not value.is_empty() else ""
	if value in [NA,"-","None","Unavailable","Rates unavailable"] or (zero_dash and token.is_valid_float() and float(token)==0.):value="--"
	return {"label":label,"value":value,"hint":hint,"icon":SCI.metric_icon(label)}

static func group(title:String,items:Array)->Dictionary:
	var values:Array[String]=[]
	for pair in items:
		var value=str(pair[1])
		if value in [NA,"-","None","Unavailable","Rates unavailable"]:continue
		values.append(str(pair[0])+" "+value)
	return {"title":title,"text":"  |  ".join(values)}

static func build(layer:int,kind:String,sample:Dictionary,row:Dictionary,extra:Dictionary)->Dictionary:
	# Layer is metadata for the independent view lock only. Every physical
	# readout below depends on probe type and measured state, never view mode.
	layer=clampi(layer,0,7)
	var p=bool(extra.get("pinned",false))
	var data={"mode":("View: "+NAMES[layer]+" - Locked") if p else "","layer":layer,"summary":"","basis":"","metrics":[],"groups":[]}
	var groups:Array=[];var f=flow_metrics(sample)
	if kind=="jetfoil":
		var j:Dictionary=extra.get("jet",{});var foil=j.get("foil",[])
		data["summary"]="Stainless steel / thin foil";data["basis"]="Nominal sheet mass / thermal estimate"
		groups.append(group("Thermal",[metric("Center",num(foil[40],"°C",1) if foil.size()==81 else NA),metric("Range",range_value(foil)),metric("Heat",val(j,"plate_power","W",3)),metric("Outlet",val(j,"outlet_c","°C",1)),metric("Wall",val(j,"wall_c","°C",1))]))
		groups.append(group("Motion",[metric("Air",num(float(j["actual_flow"])*1e6,"mL/s",3) if j.has("actual_flow") else NA),metric("Pump","On" if j.get("on",false) else "Off"),metric("Drive",percent(j,"power"))]))
	elif kind=="nearfield":
		var local=0.
		for q in sample.get("amounts",[]):local+=maxf(0.,float(q))
		data["summary"]=str(extra.get("connection","Local cell"));data["basis"]="Local diagnostic; vent flux is not cell-local"
		groups.append(group("Cell",[metric("Amount",num(local,"mmol",3))]))
		groups.append(group("Vent",[metric("In",f["in"]),metric("Out",f["out"]),metric("",f["status"])]))
	elif kind in ["link","vent"]:
		data["summary"]=str(extra.get("connection",sample.get("title","Probe")))+" | "+str(extra.get("medium",""));data["basis"]="Model-time flux | mmol/s"
		groups.append(group("State",[metric("A",val(extra,"start_pressure","kPa",2)),metric("B",val(extra,"end_pressure","kPa",2)),metric("Valve",str(extra.get("valve","-"))),metric("Wall",range_value(extra.get("wall",[])))]))
		groups.append(group("Flow",[metric("In",f["in"]),metric("Out",f["out"]),metric("Gas net",val(extra,"gas_flow","mmol/s",3)),metric("Liquid net",val(extra,"liquid_flow","mL/s",3)),metric("",f["status"])]))
	else:
		var i=inventory(row);var totals:Array=i["totals"];var liquid=float(row.get("liquid_ml",0.));var t:Dictionary=extra.get("transport",{});var ph=float(row.get("ph",-1.))
		data["summary"]=val(row,"liquid_ml","mL",2)+" liquid | "+val(row,"pressure","kPa",2)
		data["basis"]="%d species | amounts in mmol"%int(i["count"])
		var bands=row.get("column_bands",t.get("temperatures",[]))
		if liquid<=0. and not row.has("column_bands"):bands=[]
		groups.append(group("State",[metric(SCI.symbol("temperature"),val(row,"temperature",SCI.unit("temperature"),1)),metric("pH",("~" if row.get("ph_outside",false) else "")+num(ph,"",2) if ph>=0. else NA),metric("",["Open","Sealed","Evacuated"][clampi(int(row.get("closure",1)),0,2)])]))
		groups.append(group("Thermal",[metric("Stages" if row.has("column_bands") else "Liquid",range_value(bands)),metric("Wall",range_value(extra.get("wall",[]))),metric("Peak heat",max_flux(t.get("heat_flux",[]),"W") if not bands.is_empty() else NA)]))
		groups.append(group("Motion",[metric("In",f["in"]),metric("Out",f["out"]),metric("Swirl",percent(row,"swirl")),metric("Turnover",percent(row,"turnover")),metric("Cond.",val(row,"condensing","mmol/s",3))]))
		if row.has("column_bottom_flow"):groups.append(group("Column",[metric("Bottom net",val(row,"column_bottom_flow","mmol/s",3)),metric("Top net",val(row,"column_top_flow","mmol/s",3))]))
		if t.has("species_flux"):groups.append(group("Transport",[metric(str(t.get("species","Reagent"))+" peak",max_flux(t["species_flux"],"mmol/s"))]))
	data["groups"]=groups.filter(func(g):return not str(g["text"]).is_empty())
	# Stable compact metric slots. Zero transport is indicated by a dash;
	# actual zero in pressure, pH or temperature remains a measured value.
	var slots:Array=[]
	if kind in ["link","vent"]:
		slots=[slot("pA",val(extra,"start_pressure","kPa",2),"Pressure at endpoint A"),slot("pB",val(extra,"end_pressure","kPa",2),"Pressure at endpoint B"),slot("Wall",range_value(extra.get("wall",[])),"Modeled wall temperature range"),slot("Valve",str(extra.get("valve","--")),"Actual open/closed state"),slot(">",f["in"],"Accepted inward molar flux, per model second",true),slot("<",f["out"],"Accepted outward molar flux, per model second",true),slot("Gas net",val(extra,"gas_flow","mmol/s",3),"Signed actual gas flow",true),slot("L net",val(extra,"liquid_flow","mL/s",3),"Signed actual liquid flow",true)]
	elif kind=="jetfoil":
		var j:Dictionary=extra.get("jet",{});var foil=j.get("foil",[])
		slots=[slot("T",num(foil[40],"°C",1) if foil.size()==81 else NA,"Center of foil"),slot("Range",range_value(foil),"Foil surface temperature range"),slot("Heat",val(j,"plate_power","W",3),"Estimated heat to foil",true),slot("Outlet",val(j,"outlet_c","°C",1),"Pump outlet temperature"),slot("Wall",val(j,"wall_c","°C",1),"Pump wall temperature"),slot("Air",num(float(j["actual_flow"])*1e6,"mL/s",3) if j.has("actual_flow") else NA,"Actual air throughput",true)]
	elif kind=="nearfield":
		slots=[slot(">",f["in"],"Vent inward molar flux, not cell-local",true),slot("<",f["out"],"Vent outward molar flux, not cell-local",true)]
	else:
		var t:Dictionary=extra.get("transport",{});var bands=row.get("column_bands",t.get("temperatures",[]));var ph=float(row.get("ph",-1.))
		if float(row.get("liquid_ml",0.))<=0. and not row.has("column_bands"):bands=[]
		slots=[slot("T",val(row,"temperature","°C",1),"Bulk temperature"),slot("p",val(row,"pressure","kPa",2),"Gas pressure"),slot("pH",("~" if row.get("ph_outside",false) else "")+num(ph,"",2) if ph>=0. else NA,"Modeled pH; ~ means outside domain"),slot("V",val(row,"liquid_ml","mL",2),"Occupied liquid volume"),slot("Range",range_value(bands),"Liquid or column stage temperature range"),slot("Wall",range_value(extra.get("wall",[])),"Modeled wall range"),slot(">",f["in"],"Accepted inward molar flux, per model second",true),slot("<",f["out"],"Accepted outward molar flux, per model second",true),slot("Swirl",percent(row,"swirl"),"Dimensionless modeled swirl proxy",true),slot("Turnover",percent(row,"turnover"),"Dimensionless modeled mixing proxy",true),slot("Cond.",val(row,"condensing","mmol/s",3),"Signed water phase transfer, condensation positive",true),slot("Heat",max_flux(t.get("heat_flux",[]),"W") if not bands.is_empty() else NA,"Peak magnitude of modeled heat flux",true)]
		if row.has("column_bottom_flow"):
			slots[8]=slot("Bottom",val(row,"column_bottom_flow","mmol/s",3),"Signed column bottom gas flow",true)
			slots[9]=slot("Top",val(row,"column_top_flow","mmol/s",3),"Signed column top gas flow",true)
	# Reaction quantities are optional for any sample. Use existing metric
	# slots, never build a reaction-specific card. X is fractional conversion.
	var reaction:Dictionary=sample.get("reaction_metrics",{})
	if reaction.has("conversion"):
		var conversion=slot("X",num(100.*float(reaction["conversion"]),"%",1),"Conversion of "+str(reaction.get("reactant","limiting reactant"))+" (model)")
		var replacement=-1
		for i in range(slots.size()-1,-1,-1):
			if slots[i]["value"]=="--" and slots[i]["label"] not in [">","<"]:
				replacement=i;break
		if replacement>=0:slots[replacement]=conversion
		elif slots.size()<12:slots.append(conversion)
		else:slots[-1]=conversion
	if reaction.has("acid_balance"):
		var ab=slot("A/B",num(float(reaction["acid_balance"]), "",2),"Formal acid/base-equivalent balance; not pH")
		var pos=-1
		for i in range(slots.size()-1,-1,-1):
			if slots[i]["value"]=="--" and slots[i]["label"] not in [">","<","pH","X"]:pos=i;break
		if pos>=0:slots[pos]=ab
	if sample.get("relative_composition",false):
		# Render known vessel state normally, and show a visual fill fraction
		# where a solver supplies relative composition instead of physical inventory.
		var fill_text=num(clampf(float(sample.get("model_fill",0.)),0.,1.)*100.,"%",0)
		for idx in slots.size():
			if slots[idx]["label"]=="V":slots[idx]=slot("Fill",fill_text,"Visual fill fraction")
			if slots[idx]["label"]=="p" and int(row.get("closure",2))==0:slots[idx]=slot("p",num(101.325,"kPa",2),"Room atmospheric reference")
		# No empty diagnostic placeholders for a relative-composition sample.
		slots=slots.filter(func(m):return str(m["value"])!="--" and str(m["label"]) not in ["Cond.","Heat"])
		data["summary"]=str(sample.get("summary","Model composition"))
		data["basis"]=str(sample.get("basis","Model fraction"))
	data["slots"]=slots
	# Keep one-line summaries readable with semantic icons on each quantity.
	if sample.get("relative_composition",false):
		var fill_text=num(clampf(float(sample.get("model_fill",0.)),0.,1.)*100.,"%",0)
		data["summary_items"]=[{"icon":"volume","text":fill_text+" fill","hint":"Visual fill; vessel capacity "+val(row,"capacity","mL",0)},{"icon":"pressure","text":num(101.325,"kPa",2) if int(row.get("closure",2))==0 else val(row,"pressure","kPa",2),"hint":"Room atmospheric reference" if int(row.get("closure",2))==0 else "Gas pressure"}]
	elif kind in ["vessel","condenser"]:
		data["summary_items"]=[{"icon":"volume","text":val(row,"liquid_ml","mL",2)+" liquid","hint":"Occupied liquid volume"},{"icon":"pressure","text":val(row,"pressure","kPa",2),"hint":"Gas pressure"}]
	else:
		data["summary_items"]=[{"icon":"phase_solid" if kind=="jetfoil" else ("connect" if kind=="link" else "phase_gas"),"text":data["summary"],"hint":data["summary"]}]
	return data
