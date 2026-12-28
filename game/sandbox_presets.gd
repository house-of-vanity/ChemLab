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
static func all()->Array:
	var items:Array=[
		{"name":"Free lab","vessels":[],"notes":[]},
		{"name":"Color change","vessels":[vessel(0,0,110.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.002),equipment(0,false,25.,.65)],"notes":[note("Add acid. Watch yellow spread through the stirred liquid.",0,2.0,"Add acid",dose(0,"Acetic acid",0,.08))]},
		{"name":"Acid / base","vessels":[vessel(0,0,100.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(0,"Acetic acid",0,.06),equipment(0,false,25.,.65)],"notes":[note("Add base. Watch blue spread through the stirred liquid.",0,2.0,"Add base",dose(0,"Sodium hydroxide",0,.065))]},
		{"name":"Diffusion & stirring","vessels":[vessel(0,-1.7,120.),vessel(0,1.7,120.)],"setup":[dose(0,"Bromothymol blue",0,.001),dose(1,"Bromothymol blue",0,.001),dose(0,"Sodium hydroxide",0,.002),dose(1,"Sodium hydroxide",0,.002),equipment(1,false,25.,.8)],"notes":[note("Add acid to still water. Watch the color near the surface.",-1.7,2.2,"Add acid",dose(0,"Acetic acid",0,.1)),note("Add acid here. Compare how quickly the color spreads.",1.7,2.2,"Add acid",dose(1,"Acetic acid",0,.1))]},
		{"name":"Salt crystals","vessels":[vessel(0,0,60.)],"setup":[dose(0,"Sodium chloride",1,390.),equipment(0,true,80.,.25)],"notes":[note("Cool the warm solution. Watch crystals grow.",0,2.0,"Cool water",equipment(0,true,20.,.15))]},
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
	items.append(connected_demo())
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
static func connected_demo()->Dictionary:
	var spec:Dictionary={
		"name":"Water to carbon dioxide (model)","connected_demo":true,
		"vessels":[vessel(1,-6.,100.),vessel(5,-3.6),vessel(4,-.6),vessel(3,2.6),vessel(0,5.1,100.)],
		"setup":[air(3,0),air(4,0),dose(0,"Sodium chloride",1,20.),dose(0,"Sucrose",1,10.),dose(4,"Helium",2,.04),dose(3,"Calcium carbonate",1,.12),dose(3,"Citric acid",1,.08),dose(4,"Bromothymol blue",0,.001),dose(4,"Sodium hydroxide",0,.0002),equipment(4,false,25.,.45),equipment(1,true,40.,0.)],
		"links":[[0,1,1,0],[1,1,2,0],[2,3,3,2,5],[3,1,4,0],[1,3,0,3,5]],
		"notes":[note("1 / Follow water vapor through the staged column. Condensate can return to the boiler.",-4.8,1.7,"Warm water",equipment(0,true,80.,.3)),note("2 / The final cooler collects water. Wet contact consumes solids (illustrative).",0.,1.7),note("3 / Gas passes through the connected headspaces. Both vessels vent to the room.",4.4,1.7),note("Try Motion, pH, Temperature and Contents. Water-only staged condensation; not multi-volatile rectification.",0.,-3.1)]}
	# Distinct local diagnostics while the remaining glass and links inherit global mode.
	spec["vessels"][0]["view_pin"]=3
	spec["vessels"][1]["view_pin"]=3
	spec["vessels"][3]["view_pin"]=1
	spec["vessels"][4]["view_pin"]=2
	return spec
