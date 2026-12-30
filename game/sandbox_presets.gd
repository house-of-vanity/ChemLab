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
const MENISCUS=25
const WALL_GAME=26
# Version-stable internal IDs above stay loadable; this curated list is the
# only built-in chooser surface. New thematic scenes are appended, not reused.
const FLUID_SHOWCASE=27
const THERMAL_SHOWCASE=28
const AMBIENT_SHOWCASE=29
const ACID_SHOWCASE=30
const ORGANIC_SHOWCASE=31
const TRANSFER_SHOWCASE=32
const BUBBLE_SHOWCASE=33
const CONDENSATION_SHOWCASE=34
const LAYERED_SHOWCASE=35
const POTASSIUM_SHOWCASE=36
const FOAM_SHOWCASE=37
const SOAP_BUBBLES=38
const THIN_FILM_SHOWCASE=39
const VISIBLE=[0,SURFACE_ACTIVITY,THERMAL_SHOWCASE,AMBIENT_SHOWCASE,ACID_SHOWCASE,4,ORGANIC_SHOWCASE,TRANSFER_SHOWCASE,BUBBLE_SHOWCASE,FOAM_SHOWCASE,SOAP_BUBBLES,THIN_FILM_SHOWCASE]
const VISIBLE_TITLES={0:"Free lab",SURFACE_ACTIVITY:"Surface motion & optics",FLUID_SHOWCASE:"Fluid motion & wetting",THERMAL_SHOWCASE:"Heat, vapor & separation",AMBIENT_SHOWCASE:"Air, gases & pH",ACID_SHOWCASE:"Acid/base & diffusion",4:"Solubility & crystals",ORGANIC_SHOWCASE:"Organic / reaction origin",TRANSFER_SHOWCASE:"Transfer & wall stress (game)",BUBBLE_SHOWCASE:"Bubbles, condensation & wetting",CONDENSATION_SHOWCASE:"Condensation & wet glass",FOAM_SHOWCASE:"Foam: reaction, heat & gas"}
static func visible_name(index:int, fallback:String)->String:
	return str(VISIBLE_TITLES.get(index,fallback))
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
	items.append(meniscus_demo())
	items.append(wall_game_demo())
	items.append(fluid_showcase(items[MENISCUS]))
	items.append(thermal_showcase(items[5]))
	items.append(ambient_showcase())
	items.append(acid_showcase())
	items.append(organic_showcase())
	items.append(transfer_showcase(items[WALL_GAME]))
	items.append(bubble_showcase())
	items.append(condensation_showcase())
	items.append(layered_showcase())
	items.append(potassium_showcase());items.append(foam_showcase());items.append(soap_bubbles());items.append(thin_film_showcase())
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
	return {"name":"Surface motion / optical media","vessels":[vessel(0,-6.7,120.),vessel(0,-4.0,120.),vessel(0,-1.3,120.),vessel(0,1.4,120.),vessel(0,4.1,120.),vessel(0,6.8,120.)],"setup":[dose(0,"Quinine",0,.003),equipment(0,false,25.,.055),dose(1,"Iron",1,10.),air(2,0),air(3,0),air(4,0),equipment(5,false,25.,.75)],"notes":[
		note("UV: switch warm / UV channels independently. Acid changes quinine forms and blue fluorescence.",-6.7,2.2,"Show fluorescence",{"kind":1,"target":0,"material":"Acetic acid","phase":0,"amount":.15,"single_delivery":true}),
		note("Iron: dense solid settles.",-4.,2.2),
		note("K + water: KOH and released H2.",-1.3,2.2,"Show K",{"kind":10,"target":2,"samples":["Potassium"]}),
		note("Na + water: NaOH and released H2.",1.4,2.2,"Show Na",{"kind":10,"target":3,"samples":["Sodium metal"]}),
		note("Compare two symbolic samples. No mixed-reaction prediction.",4.1,2.2,"Compare both",{"kind":10,"target":4,"samples":["Potassium","Sodium metal"]}),
		note("Fine chalk scatters light. Compare transparent water.",6.8,2.2,"Add chalk",dose(5,"Calcium carbonate",1,1.))]}

# Explicit initial simulated thermal states, not a scripted boiling cue.
# The ordinary pressure/saturation/energy solver evaluates boiling after
# loading. Silicone oil is a pumped gas comparison, not claimed to boil.
static func bubble_showcase()->Dictionary:
	var still=vessel(0,-6.0,135.);still["initial_temperature"]=101.;still["initial_bottom"]=106.
	var stirred=vessel(0,-3.0,135.);stirred["initial_temperature"]=101.;stirred["initial_bottom"]=106.
	var ethanol=vessel(0,0.,0.);ethanol["initial_temperature"]=79.;ethanol["initial_bottom"]=84.
	var oil=vessel(0,3.,0.);oil["aerator"]=true;oil["aerator_start"]=true
	var foam=vessel(0,6.,135.);foam["aerator"]=true;foam["aerator_start"]=true;foam["film_proxy"]=true
	var warm=vessel(1,-6.,145.,-3.65);warm["initial_temperature"]=76.;warm["initial_bottom"]=82.
	var coated=vessel(0,-2.,120.,-3.65);coated["wall_wetting"]="hydrophobic-coated-glass";coated["wall_feed_start"]="Water"
	var glycerol=vessel(0,2.,0.,-3.65);glycerol["wall_feed_start"]="Glycerol"
	var oil_run=vessel(0,6.,0.,-3.65);oil_run["wall_feed_start"]="Silicone oil"
	for v in [still,stirred,ethanol,oil,foam]:v["pos"].z=1.0
	for v in [warm,coated,glycerol,oil_run]:v["pos"].y=1.55
	var rear_notes=[
		note("Warm sealed water: condensation fog, growing drops and runoff. Compare clear tracks.",-6.,-1.0,"Stop warming",equipment(5,false,25.,0.)),
		note("Water on coated glass: rounder drops, different contact angle and meniscus.",-2.,-1.0,"Run water",{"kind":13,"target":6,"material":"Water","amount_ml":.28}),
		note("Glycerol: viscous wall flow and slower drop movement. Compare water and oil.",2.,-1.0,"Run glycerol",{"kind":13,"target":7,"material":"Glycerol","amount_ml":.28}),
		note("Silicone oil on clean glass: spreading film and a flatter contact profile.",6.,-1.0,"Run oil",{"kind":13,"target":8,"material":"Silicone oil","amount_ml":.28})]
	for n in rear_notes:n["attachment"]={"platform":1000000,"face":0,"u":n["pos"].x,"v":.80}
	return {"name":"Bubbles, condensation & wetting","vessels":[still,stirred,ethanol,oil,foam,warm,coated,glycerol,oil_run],"warmup_steps":45,"setup":[
		air(0,0),air(1,0),air(2,0),air(3,0),air(4,0),dose(2,"Ethanol",0,2150.),dose(3,"Silicone oil",0,1200.),
		equipment(0,true,107.,0.),equipment(1,true,107.,.55),equipment(2,true,86.,0.),air(5,1),dose(5,"Water",2,4.),equipment(5,true,80.,0.),air(6,0),air(7,0),air(8,0),dose(7,"Glycerol",0,1600.),dose(8,"Silicone oil",0,1200.)],
		"notes":[
		note("Still water: watch bubbles grow at the heated bottom, rise and rupture. Stop heat to compare.",-6.,2.1,"Stop heat",equipment(0,false,25.,0.)),
		note("Stirred water: compare circulation, coalescence and short-lived surface bubbles with still water.",-3.,2.1,"Stop stir",equipment(1,true,107.,0.)),
		note("Ethanol: lower saturation temperature and short-lived surface bubbles. Compare with water.",0.,2.1,"Stop heat",equipment(2,false,25.,0.)),
		note("Silicone oil: the air pump releases bubbles that rise more slowly through the viscous liquid.",3.,2.1,"Restart air",{"kind":12,"target":3,"film_proxy":false}),
		note("Film-stabilized aqueous solution: watch air bubbles gather, drain, change color and rupture.",6.,2.1,"Restart air",{"kind":12,"target":4,"film_proxy":true}),
		note("Compare liquid layers, light, stirring and emulsions.",0.,3.3,"Layers & emulsion",{"kind":14,"preset":LAYERED_SHOWCASE}),
		]+rear_notes}
# Same public Sandbox operations, no preset-specific phase calculations.
static func layered_showcase()->Dictionary:
	var seq=["Water","Silicone oil","Glycerol","Water","Silicone oil","Glycerol","Water"]
	# Reference ml/mmol from the common sandbox volume ledger. Each staged 32 mL
	# band is ~2.5 cm in the 4 cm inner-diameter vessel. Water/glycerol will mix.
	var mv={"Water":18.01528/1000.,"Silicone oil":.100,"Glycerol":.0730}
	var setup=[air(0,1),air(1,1)]
	for name in seq:setup.append(dose(0,name,0,32./float(mv[name])))
	setup.append(dose(1,"Water",0,70./float(mv["Water"])))
	setup.append(dose(1,"Silicone oil",0,70./float(mv["Silicone oil"])))
	return {"name":"Layers & emulsion","vessels":[vessel(7,-1.8,0.),vessel(0,2.0,0.)],"setup":setup,
		"notes":[
		note("Tall vessel: staged water, glycerol and silicone oil. Start the model and watch the layers change.",-1.8,1.7,"Start stirring",equipment(0,false,25.,1.)),
		note("Aqueous mixing {{1.aqueous_mix:0}}% · oil separation {{1.oil_sep:0}}% · t95 {{1.t95:1}} s",-1.8,3.0,"Stop stirring",equipment(0,false,25.,0.)),
		note("Same engine in a normal beaker: oil + water. Dispersed {{2.dispersed:0}}%. Stir, then stop and watch the oil rise.",2.0,1.6,"Start stirring",equipment(1,false,25.,1.)),
		note("Water/glycerol mix; silicone oil remains a separate phase. Use simulated speed to watch separation.",2.0,3.0,"Stop stirring",equipment(1,false,25.,0.)),
		note("Return to bubbles, condensation and wetting.",0.,3.8,"Bubbles & wetting",{"kind":14,"preset":BUBBLE_SHOWCASE})]}
# Same accepted symbolic reaction model as the existing optics station.
# Two independent virtual capsules; no explosion or temperature/rate claim.
static func potassium_showcase()->Dictionary:
	return {"name":"Potassium · virtual reaction","vessels":[vessel(0,-2.2,120.),vessel(0,2.2,120.)],
		"setup":[air(0,0),air(1,0),equipment(1,false,25.,.45)],
		"notes":[
		note("Virtual potassium sample A: observe movement, the reaction ledger and illustrative light.",-2.2,2.1,"Add virtual sample",{"kind":10,"target":0,"samples":["Potassium"]}),
		note("Virtual potassium sample B: compare with the moving liquid. No explosion is simulated.",2.2,2.1,"Add virtual sample",{"kind":10,"target":1,"samples":["Potassium"]}),
		note("Reset both game samples and their virtual inventories.",0.,-.1,"Reset samples",{"kind":14,"preset":POTASSIUM_SHOWCASE}),
		note("Return to the common bubble and wetting visualization.",0.,-2.1,"Bubbles & wetting",{"kind":14,"preset":BUBBLE_SHOWCASE})]}
static func condensation_showcase()->Dictionary:
	var warm=vessel(1,-2.1,145.);warm["initial_temperature"]=76.;warm["initial_bottom"]=82.
	var cool=vessel(1,2.1,145.)
	return {"name":"Condensation & wet glass","vessels":[warm,cool],"warmup_steps":50,
		"setup":[air(0,1),air(1,1),dose(0,"Water",2,4.),equipment(0,true,80.,0.)],
		"notes":[
		note("Warm water / sealed glass: compare the cloudy film, growing drops and cleared trails. Observe the pressure.",-2.1,2.2,"Stop warming",equipment(0,false,25.,0.)),
		note("Room-temperature water: compare clear glass with the warmer vessel. Both vessels use the same simulation.",2.1,2.2,"Warm water",equipment(1,true,80.,0.))]}
static func turbidity_demo()->Dictionary:
	return {"name":"Suspension / turbidity (optical model)","vessels":[vessel(0,-1.6,120.),vessel(0,1.6,120.)],"setup":[equipment(0,false,25.,.85),equipment(1,false,25.,.85)],"notes":[note("Add fine chalk; compare the clear reference.",-1.6,2.1,"Add chalk",dose(0,"Calcium carbonate",1,1.)),note("Clear water reference. Dilute or stop stirring to explore the visual model.",1.6,2.1),note("Optional: existing citrate reaction consumes calcite; product optics unmodeled.",-1.6,-2.1,"Add citric acid",dose(0,"Citric acid",1,.67))]}

static func meniscus_demo()->Dictionary:
	var clean=vessel(0,-3.2,120.)
	var oil=vessel(0,0.)
	var coated=vessel(0,3.2,120.);coated["wall_wetting"]="hydrophobic-coated-glass"
	return {"name":"Surface tension / meniscus","vessels":[clean,oil,coated],"setup":[dose(1,"Silicone oil",0,1200.)],"notes":[
		note("Water / clean glass: 34 deg reference, concave edge. Tilt the view to compare.",-3.2,2.2,"Stir",equipment(0,false,25.,.4)),
		note("Silicone oil: representative 20 cSt grade; wets glass, smaller capillary length.",0.,2.2,"Stir",equipment(1,false,25.,.4)),
		note("Water / coated glass: estimated 106.5 deg, convex edge. Same water, different wall.",3.2,2.2,"Stir",equipment(2,false,25.,.4))]}

static func wall_game_demo()->Dictionary:
	var sample=vessel(0,0.,135.);sample["wall_game_sample"]=true
	return {"name":"Wall topology / game-only stress preview","vessels":[sample],"setup":[air(0,0)],"notes":[note("Fictional openings merge; blue motion beads fade outside. Only virtual water is debited to the boundary ledger. No chemical or glass-failure model.",0.,2.2,"Start game stress",{"kind":11,"target":0})]}

# Curated, independently operable stations; the existing solver and action
# protocol do all chemistry, vapor flow, and mixing. No scripted outcomes.
static func fluid_showcase(meniscus:Dictionary)->Dictionary:
	var out={"name":"Fluid motion & wetting","vessels":[],"setup":[],"notes":[],"links":[]}
	append_station(out,meniscus,Vector3(-1.6,0.,0.))
	append_station(out,{"vessels":[vessel(0,0.)],"setup":[dose(0,"Glycerol",0,1600.)],"notes":[note("Viscous glycerol: compare stirring and inertia against water and oil.",0.,2.2,"Stir",equipment(0,false,25.,.4))]},Vector3(4.8,0.,0.))
	return out
static func thermal_showcase(distill:Dictionary)->Dictionary:
	var out={"name":"Heat, vapor & separation","vessels":[],"setup":[],"notes":[],"links":[]}
	append_station(out,distill,Vector3(-3.2,0.,0.))
	append_station(out,{"vessels":[vessel(0,0.,70.),vessel(0,3.2,30.)],"setup":[air(0,0),air(1,0),dose(1,"Ethanol",0,714.)],"notes":[note("Pure water: compare calculated bubble point and vapor.",0.,2.2,"Heat water",equipment(0,true,105.,.3)),note("Water/ethanol model: liquid and vapor composition differ.",3.2,2.2,"Heat mixture",equipment(1,true,90.,.3))]},Vector3(3.0,0.,0.))
	return out
static func ambient_showcase()->Dictionary:
	# Open ports exchange with the same fixed atmospheric reservoir as every
	# other experiment; no separate CO2 gas bottle or artificial source here.
	return {"name":"Air, gases & pH","vessels":[vessel(1,-6.4,100.),vessel(1,-3.2,100.),vessel(0,0.,100.),vessel(0,3.2,100.),vessel(0,6.4,100.)],"setup":[air(2,0),dose(4,"Bromothymol blue",0,.0001)],"links":[[0,1,1,0]],"notes":[
		note("Air enters when the vent opens. Pressure {{1.pressure:1}} kPa.",-6.4,2.2,"Admit air",air(0,0)),
		note("Connected flask: gas follows the pressure gradient. {{2.pressure:1}} kPa.",-3.2,2.2),
		note("Open water absorbs real model room air. O2(aq): {{3.liquid_amount.Oxygen:3}} mmol.",0.,2.2),
		note("Isolated water: compare O2(aq) {{4.liquid_amount.Oxygen:3}} mmol before opening.",3.2,2.2,"Open vent",air(3,0)),
		note("Air only: CO2(aq) {{5.liquid_amount.Carbon dioxide:3}} mmol; pH {{5.ph:2}}.",6.4,2.2,"Admit air",air(4,0))]}
static func acid_showcase()->Dictionary:
	return {"name":"Acid/base & diffusion","reaction_contact":true,"vessels":[vessel(1,-3.2,120.),vessel(1,0.,120.),vessel(0,3.2,110.)],"setup":[dose(0,"Acetic acid",0,.06),dose(1,"Acetic acid",0,.06),dose(0,"Bromothymol blue",0,.001),dose(1,"Bromothymol blue",0,.001),equipment(1,false,25.,.45),dose(2,"Bromothymol blue",0,.001),dose(2,"Sodium hydroxide",0,.002),equipment(2,false,25.,.65)],"notes":[
		note("Still: acid/base contact and diffusion. pH {{1.ph:2}}.",-3.2,2.2,"Add base",dose(0,"Sodium hydroxide",0,.065)),
		note("Stirred: same inventory, faster mixing. pH {{2.ph:2}}.",0.,2.2,"Add base",dose(1,"Sodium hydroxide",0,.065)),
		note("Indicator colour follows pH. {{3.ph:2}}.",3.2,2.2,"Add acid",dose(2,"Acetic acid",0,.08))]}
static func organic_showcase()->Dictionary:
	var symbolic=vessel(1,5.1);symbolic["acyl_reference"]=true
	return {"name":"Organic / reaction origin","vessels":[vessel(0,-5.1,100.),vessel(1,-1.7,10.),vessel(0,1.7,10.),symbolic],"setup":[dose(0,"Glycine",0,.15),dose(0,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.08),dose(1,"Ethyl acetate",0,100.),air(3,0)],"notes":[
		note("Glycine charge states change with pH. {{1.ph:2}}.",-5.1,2.2,"Change pH",dose(0,"Acetic acid",0,1.0)),
		note("Reversible water/ester model; green % reports synthesis origin.",-1.7,2.2,"Add acid",dose(1,"Acetic acid",0,300.)),
		note("Add ethanol to the model vessel, or transfer liquid here and inspect origin.",1.2,2.2,"Add ethanol",dose(1,"Ethanol",0,300.)),
		note("Symbolic acyl model (not real kinetics): electrophile virtual input.",3.95,2.2,"Add acetyl chloride",{"kind":9,"target":3,"component":0}),
		note("Symbolic amine input. Observe normalized conversion {{4.model_progress:1}}%.",6.65,2.2,"Add diethylamine",{"kind":9,"target":3,"component":1})]}
static func transfer_showcase(wall:Dictionary)->Dictionary:
	var out={"name":"Transfer & wall stress (game)","vessels":[],"setup":[],"notes":[],"links":[]}
	append_station(out,{"vessels":[vessel(0,-3.3,180.),vessel(2,0.,0.)],"notes":[note("Choose source, Pour, then the tube. Use Fit to respect capacity.",-3.3,2.2),note("Compare source and receiver inventories. Volume transfers, not duplication.",0.,2.2)]},Vector3.ZERO)
	append_station(out,wall,Vector3(3.3,0.,0.))
	return out

# Four comparative virtual film-stability samples. Film strengths are
# illustrative controls, not measured surfactant concentrations or reaction
# rates. The carbonate ledger and air inlet are existing ordinary operations.
static func foam_showcase()->Dictionary:
	var yellow=vessel(0,-4.5,90.);yellow["foam_film_proxy"]=.91
	var green=vessel(0,-1.5,95.);green["foam_film_proxy"]=.65;green["initial_temperature"]=101.;green["initial_bottom"]=106.
	var blue=vessel(0,1.5,95.);blue["foam_film_proxy"]=.37;blue["aerator"]=true;blue["aerator_start"]=true
	var thick=vessel(0,4.5,35.);thick["foam_film_proxy"]=.93;thick["aerator"]=true;thick["aerator_start"]=true
	return {"name":"Foam: reaction, heat & gas","vessels":[yellow,green,blue,thick],"warmup_steps":0,
		"setup":[air(0,0),air(1,0),air(2,0),air(3,0),
			dose(0,"Bromothymol blue",0,.001),dose(0,"Acetic acid",0,.05),
			dose(0,"Calcium carbonate",1,2.4),dose(1,"Bromothymol blue",0,.001),dose(1,"Sodium hydroxide",0,.001),equipment(1,true,107.,.12),
			dose(2,"Bromothymol blue",0,.001),dose(2,"Sodium hydroxide",0,.01),
			dose(3,"Glycerol",0,900.)],
		"autostart":[dose(0,"Citric acid",1,1.6)],
		"notes":[
			note("Acidic yellow sample: actual wet-contact CO2 ledger, stabilized-film visual proxy.",-4.5,2.15,"Release CO2",dose(0,"Citric acid",1,1.6)),
			note("Heated near-neutral indicator, intermediate film retention. Turn heat off to see collapse.",-1.5,2.15,"Stop heating",equipment(1,false,25.,0.)),
			note("Blue alkaline sample, weak film retention; compare coarse, rapidly popping cells.",1.5,2.15,"Restart air",{"kind":12,"target":2,"film_proxy":true,"foam_film_proxy":.37}),
			note("Water/glycerol, actual viscous slip; high illustrative film retention, white microfoam.",4.5,2.15,"Restart air",{"kind":12,"target":3,"film_proxy":true,"foam_film_proxy":.93})]}

static func soap_bubbles()->Dictionary:
	var stable=vessel(0,-1.7,140.);stable["aerator"]=true;stable["film_proxy"]=true;stable["foam_film_proxy"]=.86;stable["soaplike_bubbles"]=true
	var brief=vessel(0,1.7,160.);brief["aerator"]=true
	return {"name":"Thin films: soaplike bubbles","vessels":[stable,brief],"setup":[air(0,0),air(1,0),dose(0,"Glycerol",0,850.)],"notes":[note("Stable, draining liquid films: changing bands in reflected light.",-1.7,2.1,"Start air",{"kind":12,"target":0,"film_proxy":true,"foam_film_proxy":.86}),note("Compare brief air bubbles on water.",1.7,2.1,"Start air",{"kind":12,"target":1,"film_proxy":false})]}
static func thin_film_showcase()->Dictionary:
	return {"name":"Thin films: spreading oil","vessels":[vessel(8,0.,300.)],"setup":[air(0,0)],"notes":[note("Observe the thin surface film as it spreads and changes interference colors.",0.,2.2,"Release film",{"kind":1,"target":0,"material":"Silicone oil","phase":0,"amount":.055,"single_delivery":true}),note("Disperse and then let recover.",-2.,2.2,"Stir",equipment(0,false,25.,.45)),note("Let the layer recover.",2.,2.2,"Stop stirring",equipment(0,false,25.,0.))]}
