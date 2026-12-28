extends RefCounted
## Portable versioned envelope: CL1: followed by canonical Base64 of Godot's
## zlib/DEFLATE UTF-8 JSON. No object deserialization, external ID or path.
## This transports the same snapshot as local saves, not transient field history.
const STORE=preload("res://lab_scenario_store.gd")
const PREFIX="CL1:"
const MAX_COMPRESSED=256*1024
const MAX_CODE_CHARS=4+4*((MAX_COMPRESSED+2)/3)
const MAX_DEPTH=32
const ALPHABET="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

static func encode(name:String,scene:Dictionary)->Dictionary:
	if not STORE.valid_name(name):return {"error":"Invalid experiment name"}
	var raw=JSON.stringify({"version":STORE.VERSION,"name":name.strip_edges(),"scene":scene},"",true,true).to_utf8_buffer()
	if raw.size()>STORE.MAX_BYTES:return {"error":"Experiment exceeds share size limit"}
	var compressed=raw.compress(FileAccess.COMPRESSION_DEFLATE)
	if compressed.is_empty() or compressed.size()>MAX_COMPRESSED:return {"error":"Experiment exceeds share size limit"}
	return {"code":PREFIX+Marshalls.raw_to_base64(compressed)}

static func decode(input:String)->Dictionary:
	if input.length()>MAX_CODE_CHARS:return {"error":"Share code is too large"}
	var code=input.strip_edges()
	if not code.begins_with(PREFIX):return {"error":"Unknown share-code version" if code.begins_with("CL") else "Expected a CL1: experiment code"}
	var payload=code.substr(PREFIX.length())
	if payload.is_empty() or payload.length()%4!=0:return {"error":"Incomplete share code"}
	var tail=0
	for c in payload:
		if c=="=":tail+=1
		elif tail>0 or not c in ALPHABET:return {"error":"Invalid share code"}
	if tail>2:return {"error":"Invalid share code"}
	var compressed=Marshalls.base64_to_raw(payload)
	if compressed.is_empty() or compressed.size()>MAX_COMPRESSED or Marshalls.raw_to_base64(compressed)!=payload:return {"error":"Invalid share code"}
	# Positive cap passed directly to the streaming decompressor; never reserve
	# or allocate a size claimed by the input. Godot returns empty on failure.
	if compressed.size()<6 or compressed[0]&15!=8 or (int(compressed[0])*256+int(compressed[1]))%31!=0 or compressed[1]&32!=0:return {"error":"Damaged share code"}
	var raw=compressed.decompress_dynamic(STORE.MAX_BYTES,FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty() or raw.size()>STORE.MAX_BYTES:return {"error":"Damaged share code or expanded size limit exceeded"}
	var json=raw.get_string_from_utf8()
	if json.to_utf8_buffer()!=raw or not bounded_depth(json):return {"error":"Invalid share document"}
	var parser=JSON.new()
	if parser.parse(json)!=OK or not parser.data is Dictionary:return {"error":"Invalid share document"}
	var data:Dictionary=parser.data
	if data.get("version")!=STORE.VERSION:return {"error":"Unsupported experiment format"}
	if not data.get("name") is String or not STORE.valid_name(data["name"]) or not data.get("scene") is Dictionary:return {"error":"Invalid experiment metadata"}
	return {"data":{"name":data["name"].strip_edges(),"scene":data["scene"]}}

# Reject pathological nested JSON before giving it to the parser; account for
# escaped quotes and brackets inside user notes. Syntax is checked by JSON.
static func bounded_depth(json:String)->bool:
	var depth=0;var quoted=false;var escaped=false
	for c in json:
		if quoted:
			if escaped:escaped=false
			elif c=="\\":escaped=true
			elif c=='"':quoted=false
		elif c=='"':quoted=true
		elif c in ["{","["]:
			depth+=1
			if depth>MAX_DEPTH:return false
		elif c in ["}","]"]:
			depth-=1
			if depth<0:return false
	return depth==0 and not quoted
