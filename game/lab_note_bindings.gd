extends RefCounted
## Tiny read-only interpolation grammar. No evaluator, methods, expressions,
## object lookup or script access; only numeric data from current snapshots.
const SCI=preload("res://lab_scientific_display.gd")
const CAT=preload("res://molecule_catalog.gd")
const MAX_CHARS=180
const MAX_TOKENS=8
const EMPTY="—"
const FIELDS={"aqueous_mix":"aqueous_mix_pct","oil_sep":"oil_separation_pct","dispersed":"dispersed_pct","t95":"mixing_t95","mix_time":"mixing_time","temp":"temperature","pressure":"pressure","ph":"ph","liquid":"liquid_ml","volume":"volume","condense":"condensing","stir":"stir","pg_in":"column_pg_in","pg_top":"column_pg_top","pg_reflux":"column_pg_reflux","bubble_point":"bubble_point_c","vapor_ethanol":"vapor_ethanol_pct","acetate":"local_acetate_mmol","contact":"acid_base_contact_mmol","model_progress":"model_progress","model_contact":"model_contact","model_delta_x":"model_delta_x","model_rate":"model_rate","mayr_n":"mayr_n","mayr_sn":"mayr_sn","mayr_e":"mayr_e","mayr_k":"mayr_k","mayr_check":"mayr_scale_check","model_acid_eq":"model_acid_eq","model_acid_balance":"model_acid_balance"}
const OPTIONS=["Temp °C","pH","Pressure kPa","Liquid mL","Water mL","Stage Δ°C","Condense mmol/s","Model time s","Amount mmol","Liquid share mol%","Bubble point °C","Equilibrium ethanol vapor mol%","Local acetate mmol","Acid/base contact mmol"]
const OPTION_FIELDS=["temp","ph","pressure","liquid","water","stage_delta","condense","time","amount","liquid_share","bubble_point","vapor_ethanol","acetate","contact"]
const OPTION_UNITS=[" °C",""," kPa"," mL"," mL"," °C"," mmol/s"," s"," mmol"," mol%"," °C"," mol%"," mmol"," mmol"]

static func compile(text:String)->Array:
	var input=text.left(MAX_CHARS);var result:Array=[];var cursor=0;var count=0
	while cursor<input.length():
		var start=input.find("{{",cursor)
		if start<0:result.append(input.substr(cursor));break
		if start>cursor:result.append(input.substr(cursor,start-cursor))
		var end=input.find("}}",start+2)
		if end<0:result.append(EMPTY);break
		if count>=MAX_TOKENS:result.append(EMPTY);break
		result.append(parse_token(input.substr(start+2,end-start-2).strip_edges()))
		count+=1;cursor=end+2
	return result

static func parse_token(token:String)->Dictionary:
	var spec=token.rsplit(":",true,1);var precision=1
	if spec.size()>1:
		if spec[1] not in ["0","1","2","3"]:return {}
		precision=int(spec[1])
	var target=spec[0].strip_edges()
	if target=="time":return {"field":"time","precision":precision}
	var parts=target.split(".",true,1)
	if parts.size()!=2 or not parts[0].is_valid_int():return {}
	var id=int(parts[0])
	if id<1 or id>1000001 or str(id)!=parts[0]:return {}
	var field=parts[1];var name=""
	if field.begins_with("amount.") or field.begins_with("liquid_share.") or field.begins_with("liquid_amount."):
		name=field.substr(field.find(".")+1)
		if name.is_empty() or name.length()>96 or name.contains("{") or name.contains("}"):return {}
		field=field.substr(0,field.find("."))
	elif field not in FIELDS and field not in ["water","stage_delta"]:return {}
	return {"id":id-1,"field":field,"name":name,"precision":precision}

static func amount(row:Dictionary,name:String,liquid_only:bool)->Variant:
	var keys=row.get("keys",[]);var values=row.get("amounts",[]);var phases=row.get("phases",[])
	var found=false;var sum=0.
	for i in mini(keys.size(),mini(values.size(),phases.size())):
		if str(keys[i])!=name:continue
		found=true
		if not liquid_only or int(phases[i])==0:sum+=float(values[i])
	# A registered or inventory-known material absent from the queried vessel
	# is genuinely zero. A mistyped/unrecognized material is not a fake zero.
	return sum if found or not CAT.info(name).is_empty() or not CAT.registry_info(name).is_empty() else null

static func value(binding:Dictionary,by_id:Dictionary,time:float,water_molar_volume:float)->Variant:
	if binding.is_empty():return null
	var field=str(binding["field"])
	if field=="time":return time
	var row:Dictionary=by_id.get(binding["id"],{})
	if row.is_empty():return null
	if field=="amount":return amount(row,binding["name"],false)
	if field=="liquid_amount":return amount(row,binding["name"],true)
	if field=="liquid_share":
		var q=amount(row,binding["name"],true);var liquid=0.
		var values=row.get("amounts",[]);var phases=row.get("phases",[])
		for i in mini(values.size(),phases.size()):
			if int(phases[i])==0:liquid+=float(values[i])
		return 100.*float(q)/liquid if q!=null and liquid>1e-10 else null
	if field=="water":
		var q=amount(row,"Water",true)
		return float(q)*water_molar_volume if q!=null and water_molar_volume>0. else null
	if field=="stage_delta":
		var bands=row.get("column_bands",PackedFloat32Array())
		if bands.size()<2:return null
		return float(Array(bands).max())-float(Array(bands).min())
	var v=row.get(FIELDS.get(field,""))
	if field in ["ph","t95"] and (v==null or float(v)<0.):return null
	return v

static func render_parts(tokens:Array,by_id:Dictionary,time:float,water_molar_volume:float)->Array:
	var result:Array=[];var remaining=240
	for part in tokens:
		var text:String;var numeric=false
		if part is String:text=part
		else:
			var v=value(part,by_id,time,water_molar_volume)
			numeric=(v is float or v is int) and is_finite(float(v))
			text=SCI.fixed(float(v),clampi(int(part.get("precision",1)),0,3)) if numeric else EMPTY
		text=text.left(remaining);remaining-=text.length()
		result.append({"text":text,"numeric":numeric and text.is_valid_float()})
		if remaining<=0:break
	return result

static func render(tokens:Array,by_id:Dictionary,time:float,water_molar_volume:float)->String:
	var output=""
	for part in render_parts(tokens,by_id,time,water_molar_volume):output+=str(part["text"])
	return output

static func index_rows(rows:Array)->Dictionary:
	var out:Dictionary={}
	for row in rows:out[int(row["id"])]=row
	return out

static func insertion(display_id:int,field_index:int,material:String="")->String:
	if field_index<0 or field_index>=OPTION_FIELDS.size():return ""
	var field=str(OPTION_FIELDS[field_index])
	if field!="time" and display_id<1:return ""
	if field in ["amount","liquid_share"]:
		if material.is_empty():return ""
		field+="."+material
	var target="time" if field=="time" else str(display_id)+"."+field
	return "{{"+target+":1}}"+str(OPTION_UNITS[field_index])
