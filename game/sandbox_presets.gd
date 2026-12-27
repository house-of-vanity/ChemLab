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
static func all()->Array:
	return [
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
		{"name":"Metal grains (Al / Ga illustration)","vessels":[],"solid_storyboard":true,"notes":[note("Grain boundaries, schematic only. Not a strength prediction.",0,2.0,"Play illustration",{"kind":4})]},
		{"name":"Warm air jet / thin foil","jet_foil":true,"vessels":[vessel(1,0)],"setup":[air(0,0),dose(0,"Nitrogen",2,15.65),dose(0,"Oxygen",2,4.19),dose(0,"Argon",2,.187),dose(0,"Carbon dioxide",2,.008),dose(0,"Water",2,.32)],"notes":[note("Set the empty flask heater, then switch the air pump to BLOW. Drag foil away to stop direct heating.",0,2.4,"Start warm air",{"kind":8,"enabled":true}),note("Switch off the heater and pump to watch foil cool.",3.1,2.0,"Stop warm air",{"kind":8,"enabled":false})]}
	]
