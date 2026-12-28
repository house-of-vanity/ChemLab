extends RefCounted
## Presentation conventions only. No conversion of stored solver state.
const FONT_PATH="res://assets/fonts/LiberationSansBold.ttf"
static var bundled_font:Font
const QUANTITIES={
	"density":["ρ","Density","kg/m³"],"viscosity":["η","Dynamic viscosity","Pa s"],
	"temperature":["T","Temperature","°C"],"pressure":["p","Pressure","kPa"],
	"ph":["pH","pH",""],"amount":["n","Amount of substance","mmol"],
	"volume":["V","Volume","mL"],"molar_rate":["ṅ","Molar transport rate","mmol/s"],
	"heat_flux":["Q̇","Heat transfer rate","W"]
}
static func font()->Font:
	if bundled_font==null and ResourceLoader.exists(FONT_PATH):bundled_font=load(FONT_PATH) as Font
	return bundled_font if bundled_font!=null else ThemeDB.fallback_font
static func glyph(value:String,fallback:String)->String:
	for ch in value:
		if not font().has_char(ch.unicode_at(0)):return fallback
	return value
static func symbol(key:String)->String:
	var item=QUANTITIES.get(key,[key,key,""])
	return glyph(str(item[0]),str(item[1]))
static func unit(key:String)->String:
	var item=QUANTITIES.get(key,[key,key,""])
	return glyph(str(item[2]),str(item[2]).replace("°"," degrees ").replace("³","^3"))
# Shared scientific icon vocabulary. A quantity has the same glyph on any
# apparatus; endpoint letters and units remain in the short text labels.
const METRIC_ICONS={"X":"phase_change","A/B":"ph","T":"temperature","Range":"temperature","Wall":"temperature","Outlet":"temperature","Center":"temperature","p":"pressure","pA":"pressure","pB":"pressure","pH":"ph","V":"volume","Swirl":"stir","Turnover":"stir","Cond.":"phase_change","Heat":"heat","Bottom":"motion","Top":"motion","Gas net":"motion","L net":"motion","Air":"motion",">":"flow_in","<":"flow_out","Valve":"valve"}
static func metric_icon(label:String)->String:return METRIC_ICONS.get(label,"")
static func phase_icon(phase:int)->String:
	return ["phase_liquid","phase_solid","phase_gas"][phase] if phase in [0,1,2] else "composition"
static func direction_icon(direction:String)->String:
	return {"IN":"flow_in","OUT":"flow_out","G->L":"phase_change","L->G":"phase_change"}.get(direction,"motion")
static func description(key:String)->String:
	var item=QUANTITIES.get(key,[key,key,""])
	return str(item[1])+ (" ("+str(item[2])+")" if not str(item[2]).is_empty() else "")
static func fixed(value:float,digits:int=2)->String:
	return ("%."+str(clampi(digits,0,8))+"f")%value
static func number(value:Variant,unit_text:String="",digits:int=2,small_scientific=true)->String:
	if not (value is float or value is int) or not is_finite(float(value)):return "Not modeled"
	var q=float(value);var text=fixed(q,digits)
	if small_scientific and absf(q)>0. and absf(q)<pow(10.,-digits):
		var exponent=floori(log(absf(q))/log(10.));var mantissa=q/pow(10.,exponent) if exponent>=-300 else 0.
		text="%.2fe%d"%[mantissa,exponent] if exponent>=-300 else str(q)
	return text+(" "+unit_text if not unit_text.is_empty() else "")
static func share(q:float,total:float)->String:
	if total<=0.:return "--"
	var pct=maxf(0.,q/total*100.)
	return "<0.001%" if q>0. and pct<.001 else fixed(pct,3)+"%"
static func molar_rate(value:float)->String:
	# Input basis is mmol/s. Only the displayed prefix changes.
	if value<=0.:return "0 mmol/s"
	if value<1e-9:return number(value*1e9,"pmol/s",3)
	if value<1e-6:return number(value*1e6,"nmol/s",3)
	if value<.001:return number(value*1000.,glyph("µmol/s","umol/s"),3)
	return number(value,"mmol/s",3)
