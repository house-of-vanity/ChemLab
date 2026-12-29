extends RefCounted
## Editable, declarative starting states. All actions use public SandboxWorld
## operations, never the old scene-specific controls or a fabricated result.
static func vessel(kind:int,x:float,water:float=0.,z:float=0.)->Dictionary:
	return {"kind":kind,"pos":Vector3(x,0,z),"water":water}
static func dose(target:int,name:String,phase:int,mmol:float)->Dictionary:
	return {"kind":1,"target":target,"material":name,"phase":phase,"amount":mmol}
static func equipment(target:int,heat:bool,temp:float,stir:float)->Dictionary:
	return {"kind":2,"target":target,"heat":heat,"temperature":temp,"stir":stir}
static func air(target:int,mode:int)->Dictionary:
	return {"kind":3,"target":target,"mode":mode}
static func note(text:String,x:float,z:float,button:String="",action:Dictionary={})->Dictionary:
	return {"text":text,"pos":Vector3(x,0,z),"button":button,"action":action,"done":false}
const SHOWCASE=13
const CONNECTED=15
const REACTION_CONTACT=20
const ACYL_REFERENCE=21
const PROVENANCE=22
const SURFACE_ACTIVITY=23
const TURBIDITY=24
static func all()->Array:
	var items:Array=[
		{"name":"Free lab","vessels":[],"notes":[]},
		{"name":"Color change","vessels":[vessel(0,0,110.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.002),equipment(0,false,25.,.65)],"notes":[note("Add acid. Watch yellow spread through the stirred liquid.",0,2.0,"Add acid",dose(0,"Acetic acid",0,.08))]},
		{"name":"Acid / base","vessels":[vessel(0,0,100.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(0,"Acetic acid",0,.06),equipment(0,false,25.,.65)],"notes":[note("Add base. Watch blue spread through the stirred liquid.",0,2.0,"Add base",dose(0,"Sodium hydroxide",0,.065))]},
		{"name":"Diffusion & stirring","vessels":[vessel(0,-1.7,120.),vessel(0,1.7,120.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(1,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.002),dose(1,"Sodium hydroxide",0,.002),equipment(1,false,25.,.8)],"notes":[note("Add acid to still water. Watch the color near the surface.",-1.7,2.2,"Add acid",dose(0,"Acetic acid",0,.1)),note("Add acid here. Compare how quickly the color spreads.",1.7,2.2,"Add acid",dose(1,"Acetic acid",0,.1))]},
		{"name":"Salt crystals","vessels":[vessel(0,-3.6,60.),vessel(1,0.,45.),vessel(0,3.6,65.)],"setup":[dose(0,"Sodium chloride",1,390.),equipment(0,true,80.,.25),dose(1,"Sucrose",1,305.),equipment(1,true,48.,.25),dose(2,"Potassium sulfate",1,64.),equipment(2,true,75.,.25)],"notes":[note("NaCl: inventory {{1.amount.Sodium chloride:1}} mmol. Compare weak temperature dependence.",-3.6,2.0,"Cool salt",equipment(0,true,20.,.15)),note("Sucrose: dissolve in the warm flask, then cool. Watch the prismatic crystals.",0.,2.2,"Cool sugar",equipment(1,true,21.,.15)),note("Potassium sulfate: compare the larger solubility change as the solution cools.",3.6,2.0,"Cool sulfate",equipment(2,true,27.,.15))]},
		{"name":"Water distillation","vessels":[vessel(1,-3,100.),vessel(4,0),vessel(3,3)],"links":[[0,1,1,0],[1,3,2,2]],"notes":[note("Warm the water. Watch vapor condense into the receiver.",-3,2.1,"Heat water",equipment(0,true,80.,.3)),note("The cool tube collects water. Look for liquid in the right flask.",3,2.1)]},
		{"name":"Carbon dioxide","vessels":[vessel(0,0,100.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.002),equipment(0,false,25.,.45)],"notes":[note("Admit CO2. Watch it dissolve and lower the pH.",0,2.0,"Add CO2",dose(0,"Carbon dioxide",2,.25))]},
		{"name":"Air & vacuum","vessels":[vessel(1,-1.7,100.),vessel(1,1.7,100.)],"links":[[0,1,1,0]],"notes":[note("Open one flask. Air spreads through the connected glassware.",0,2.0,"Admit air",air(0,0))]},
		{"name":"Gas dissolves in water","vessels":[vessel(0,-1.7,100.),vessel(0,1.7,100.)],"setup":[air(0,0)],"notes":[note("Compare the open cup with the sealed cup. Check Contents.",-1.7,2.2),note("Admit air and watch oxygen enter the water.",1.7,2.2,"Open cup",air(1,0))]},
		{"name":"Organic acid / base","vessels":[vessel(0,0,100.)],"setup":[dose(0,"Glycine",0,.15),dose(0,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.08)],"notes":[note("Glycine changes charge with pH. Add acid; inspect molecular forms.",0,2.1,"Change pH",dose(0,"Acetic acid",0,1.0))]},
		{"name":"Ester equilibrium (model)","vessels":[vessel(1,0,60.)],"setup":[dose(0,"Ethyl acetate",0,10.)],"notes":[note("Water and ester exchange molecules in this simplified equilibrium. Watch Contents.",0,2.1),note("Add water; the equilibrium responds.",2.0,0.9,"Add water",dose(0,"Water",0,500.))]},
		{"name":"Transfer & capacity","vessels":[vessel(0,-1.6,180.),vessel(2,1.6,0.)],"notes":[note("Tap the cup, Pour, then the tube. Choose Fit.",0,2.1)]},
		{"name":"Heat & fluid motion","vessels":[vessel(0,0,150.)],"notes":[note("Start the stirrer. Switch it off on the hotplate and watch the remaining motion.",0,2.0,"Start stirrer",equipment(0,false,25.,.8))]},
		{}, # index 13 is deliberately reused; other built-in indices stay stable.
		{"name":"Warm air jet / thin foil","jet_foil":true,"vessels":[vessel(1,0)],"setup":[air(0,0),dose(0,"Nitrogen",2,15.65),dose(0,"Oxygen",2,4.19),dose(0,"Argon",2,.187),dose(0,"Carbon dioxide",2,.008),dose(0,"Water",2,.32)],"notes":[note("Heat the empty flask. Turn on BLOW. Drag the foil out of the plume.",0,1.8,"Start warm air",{"kind":8,"enabled":true,"temperature":200.}),note("Switch off the heater and pump to watch foil cool.",3.1,2.0,"Stop warm air",{"kind":8,"enabled":false,"temperature":200.})]}
	]
	items[SHOWCASE]=showcase(items[5],items[7],items[14])
	items.append(connected_demo());items.append(azeotrope_demo())
	# These three presets reuse existing sourced aqueous equilibrium models.
	for candidate in [
		["Glycine charge states","Glycine","Amino and carboxyl sites: compare fractions in Contents."],
		["EDTA protonation states","EDTA","Multiple protonation sites: inspect the charge-state distribution."],
		["Acetone / keto-enol states","Acetone","Carbonyl and alpha-H sites: inspect the modeled equilibrium."]
	]:
		items.append({"name":candidate[0],"vessels":[vessel(0,-1.7,100.),vessel(0,1.7,100.)],"setup":[dose(0,candidate[1],0,.1),dose(1,candidate[1],0,.1),dose(0,"Acetic acid",0,.1),dose(1,"Sodium hydroxide",0,.1)],"notes":[note(candidate[2],-1.7,2.1),note("Compare the aqueous pH and molecular forms.",1.7,2.1)]})
	items.append(reaction_contact_demo())
	items.append(acyl_reference_demo())
	items.append(provenance_demo())
	items.append(surface_activity_demo())
	items.append(turbidity_demo())
	return items

# Compose independent stations into a single graph. All local vessel references
# are translated once, before the ordinary preset loader resolves real IDs.
static func append_station(out:Dictionary,spec:Dictionary,offset:Vector3):
	var base:int=out["vessels"].size()
	for original in spec["vessels"]:
		var v:Dictionary=original.duplicate(true);v["pos"]+=offset;out["vessels"].append(v)
	for original in spec.get("setup",[]):
		var a:Dictionary=original.duplicate(true)
		if a.has("target"):a["target"]+=base
		out["setup"].append(a)
	for original in spec.get("links",[]):
		out["links"].append([original[0]+base,original[1],original[2]+base,original[3]])
	for original in spec.get("notes",[]):
		var n:Dictionary=original.duplicate(true);n["pos"]+=offset
		if n["action"].has("target"):n["action"]["target"]+=base
		out["notes"].append(n)
	if spec.get("jet_foil",false):out["jet_foil"]=true;out["jet_source"]=base

static func showcase(distill:Dictionary,vacuum:Dictionary,jet:Dictionary)->Dictionary:
	var out={"name":"Lab Showcase","showcase":true,"vessels":[],"setup":[],"links":[],"notes":[]}
	append_station(out,distill,Vector3(-2.7,0,-3.1))
	append_station(out,vacuum,Vector3(-4.1,0,1.7))
	append_station(out,jet,Vector3(5.5,0,-1.0))
	# Notes are on the bench in clear gaps. The standard loader adds 1.05 z.
	var ns:Array=out["notes"]
	ns[0]["pos"]=Vector3(.0,0,.05);ns[0]["text"]="Distillation: water warms to 70 C. Watch vapor enter the cool tube.";ns[0]["action"]=equipment(0,true,70.,.3)
	ns[1]["pos"]=Vector3(.0,0,-1.85);ns[1]["text"]="The receiver collects condensed water."
	ns[2]["pos"]=Vector3(-4.1,0,2.88);ns[2]["text"]="Vacuum: admit room air. Watch it flow into the connected flasks."
	ns[3]["pos"]=Vector3(3.0,0,1.6);ns[3]["text"]="Warm-air jet: the pump is blowing. Move the thin foil out of its plume."
	ns[4]["pos"]=Vector3(6.0,0,1.6);ns[4]["text"]="Stop the warm-air source and see the foil cool."
	ns.append(note("Try the visualization modes on the right to see different behavior.",-.3,2.85))
	# The simulation runs at 1x. No synthetic time advance or decorative flow.
	out["autostart"]=[equipment(0,true,70.,.3),{"kind":8,"enabled":true,"temperature":200.}]
	return out

# One actual transport graph. The vent-open contact and indicator are
# educational approximations, not a practical chemical procedure.
# Comparative virtual bubble points, at the same atmospheric reference.
# No reaction or production recipe; every vessel uses the shared phase solver.
static func azeotrope_demo()->Dictionary:
	return {"name":"Boiling & azeotrope (ethanol / water)","vessels":[vessel(0,-5.1,70.),vessel(1,-1.7),vessel(0,1.7,30.),vessel(1,5.1,5.)],
		"setup":[air(0,0),air(1,0),air(2,0),air(3,0),dose(1,"Ethanol",0,1100.),dose(2,"Ethanol",0,714.),dose(3,"Ethanol",0,2269.)],
		"notes":[note("Water | T {{1.temp:1}} °C | bubble {{1.bubble_point:1}} °C",-5.1,2.1,"Heat water",equipment(0,true,105.,.3)),
			note("Ethanol | T {{2.temp:1}} °C | bubble {{2.bubble_point:1}} °C",-1.7,2.1,"Heat ethanol",equipment(1,true,86.,.3)),
			note("Mixture | liquid {{3.liquid_share.Ethanol:1}}% / vapor {{3.vapor_ethanol:1}}% EtOH | bubble {{3.bubble_point:1}} °C",1.7,2.1,"Heat mixture",equipment(2,true,90.,.3)),
			note("Near azeotrope | liquid {{4.liquid_share.Ethanol:1}}% / vapor {{4.vapor_ethanol:1}}% EtOH | bubble {{4.bubble_point:1}} °C",5.1,2.1,"Heat mixture",equipment(3,true,86.,.3))]}
static func connected_demo()->Dictionary:
	var spec:Dictionary={
		"name":"Water / glycol separation (model)","connected_demo":true,
		"vessels":[vessel(1,-6.,100.),vessel(5,-3.6),vessel(4,-.6),vessel(3,2.6),vessel(0,5.1,100.)],
		"setup":[air(3,0),air(4,0),dose(0,"Propylene glycol",0,1500.),dose(4,"Helium",2,.04),dose(3,"Calcium carbonate",1,.12),dose(3,"Citric acid",1,.08),dose(4,"Bromothymol blue",0,.001),dose(4,"Sodium hydroxide",0,.0002),equipment(4,false,25.,.45),equipment(1,true,40.,0.)],
		"links":[[0,1,1,0],[1,1,2,0],[2,3,3,2,5],[3,1,4,0],[1,3,0,3,5]],
		"autostart":[equipment(0,true,80.,.3)],
		"notes":[note("Feed PG {{1.liquid_share.Propylene glycol:1}} mol% | {{1.temp:0}} °C",-4.8,1.7,"Heat mixture",equipment(0,true,80.,.3)),note("Product PG {{4.liquid_share.Propylene glycol:3}} mol% | {{4.amount.Propylene glycol:3}} mmol. Water {{4.water:1}} mL.",0.,1.7),note("Watch the shift: pH {{5.ph:2}}.",4.4,1.7),note("Column PG mol%: in {{2.pg_in:2}}, top {{2.pg_top:2}}, reflux {{2.pg_reflux:2}}. dT {{2.stage_delta:1}} C.",-2.6,3.55)]}
	# Distinct local diagnostics while the remaining glass and links inherit global mode.
	spec["vessels"][0]["view_pin"]=3
	spec["vessels"][1]["view_pin"]=3
	spec["vessels"][3]["view_pin"]=1
	spec["vessels"][4]["view_pin"]=2
	return spec


# One real Sandbox scene; both vessels start with the same aqueous composition
# and no stirring. Dosing remains a top-localised inventory operation.
static func reaction_contact_demo()->Dictionary:
	var left=vessel(1,-2.5,120.)
	var right=vessel(1,2.5,120.)
	return {"name":"Reaction contact / stirring","reaction_contact":true,"vessels":[left,right],
		"setup":[dose(0,"Acetic acid",0,.06),dose(1,"Acetic acid",0,.06),dose(0,"Bromothymol blue",0,.001),dose(1,"Bromothymol blue",0,.001),equipment(0,false,25.,0.),equipment(1,false,25.,0.)],
		"notes":[
			note("Still flask | local acetate {{1.acetate:3}} mmol\nContact {{1.contact:3}} mmol", -2.5,2.1,"Add base",dose(0,"Sodium hydroxide",0,.065)),
			note("Stirred flask | local acetate {{2.acetate:3}} mmol\nContact {{2.contact:3}} mmol",2.5,2.1,"Add base",dose(1,"Sodium hydroxide",0,.065)),
			note("Add base to both. Then stir the right flask. Color shows local pH. Compare both at equal time.",0.,.9,"Start right stirrer",equipment(1,false,25.,.85)),
			note("Time {{time:1}} s | pH 1: {{1.ph:2}}  2: {{2.ph:2}}\nContact = co-located acid / base equivalents.",0.,3.1)
		]}


# This preset is a fixed symbolic teaching visualization of the user-supplied
# reaction graph. Real physical inventory remains empty because rates/medium
# are not validated. The usual 3D flasks, field texture and controls render
# normalized model shares, not physical color, pH or lab quantities.
static func acyl_reference_demo()->Dictionary:
	return {"name":"Acyl substitution / amine (model)","acyl_reference":true,"vessels":[vessel(1,0.)],"setup":[air(0,0)],
		"notes":[
			note("Acetyl chloride | electrophile\nAdd first or second.",-4.8,2.4,"Add acetyl chloride",{"kind":9,"target":0,"component":0}),
			note("Diethylamine | nucleophile\nAdd first or second.",-1.6,2.4,"Add diethylamine",{"kind":9,"target":0,"component":1}),
			note("X {{1.model_progress:1}}%  ΔX {{1.model_delta_x:1}} pp/s\nAcid eq. {{1.model_acid_eq:1}}%\nA/B {{1.model_acid_balance:2}}",1.6,2.4),
			note("N {{1.mayr_n:2}} sN {{1.mayr_sn:2}} (ref.)\nk_model {{1.model_rate:2}}",4.8,2.4)
		]}

# A reversible reaction already supported by the ordinary solver. No preset-specific kinetics.
static func provenance_demo()->Dictionary:
	return {"name":"Reaction origin / water cycle","vessels":[vessel(1,-2.,10.),vessel(0,2.,10.)],"setup":[dose(0,"Ethyl acetate",0,100.)],"notes":[
		note("1. Observe water and ester. Green % is reaction-formed share.",-4.8,2.4),
		note("2. Add acid to change equilibrium.",-1.6,2.4,"Add acid",dose(0,"Acetic acid",0,300.)),
		note("3. Add ethanol. Watch regenerated water.",1.6,2.4,"Add ethanol",dose(0,"Ethanol",0,300.)),
		note("4. Pour some liquid into the right vessel. Inspect the mixed origin.",4.8,2.4)]}

static func surface_activity_demo()->Dictionary:
	return {"name":"Surface motion / optical media","vessels":[vessel(0,-4.8,120.),vessel(0,-1.6,120.),vessel(0,1.6,120.),vessel(0,4.8,120.),vessel(0,0.,120.,-2.6)],"setup":[dose(0,"Iron",1,10.),equipment(4,false,25.,.75)],"notes":[
		note("Iron: dense solid settles.",-4.8,2.2),
		note("K: lively. Individual products: KOH + H2.",-1.6,2.2,"Show K",{"kind":10,"target":1,"samples":["Potassium"]}),
		note("Na: calmer. Individual products: NaOH + H2.",1.6,2.2,"Show Na",{"kind":10,"target":2,"samples":["Sodium metal"]}),
		note("Both virtual. KOH / NaOH / H2: individual products, not a mixture prediction.",4.8,2.2,"Compare both",{"kind":10,"target":3,"samples":["Potassium","Sodium metal"]}),
		note("Fine calcite scatters light. Add powder; compare transparent water.",0.,-3.0,"Add chalk",dose(4,"Calcium carbonate",1,1.))]}

static func turbidity_demo()->Dictionary:
	return {"name":"Suspension / turbidity (optical model)","vessels":[vessel(0,-1.6,120.),vessel(0,1.6,120.)],"setup":[equipment(0,false,25.,.85),equipment(1,false,25.,.85)],"notes":[note("Add fine chalk; compare the clear reference.",-1.6,2.1,"Add chalk",dose(0,"Calcium carbonate",1,1.)),note("Clear water reference. Dilute or stop stirring to explore the visual model.",1.6,2.1),note("Optional: existing citrate reaction consumes calcite; product optics unmodeled.",-1.6,-2.1,"Add citric acid",dose(0,"Citric acid",1,.67))]}
