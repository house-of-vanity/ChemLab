extends RichTextLabel
## Only displayed digits participate. Flash keys are decimal places, not
## string offsets, so crossing 9.9 -> 10.0 still aligns correctly.
const INK=Color("25384a")
const UP=Color("21814c")
const DOWN=Color("b94448")
const LIFE=1000
var parts:Array=[]
var flashes:Dictionary={}
var plain_text=""

func setup():
	fit_content=true;scroll_active=false;autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	mouse_filter=Control.MOUSE_FILTER_IGNORE;custom_minimum_size.x=190.
	add_theme_font_override("normal_font",preload("res://lab_bench_paper.gd").handwriting())
	add_theme_font_size_override("normal_font_size",19)
	add_theme_color_override("default_color",INK)

static func places(text:String)->Dictionary:
	var result:Dictionary={};var dot=text.find(".")
	if dot<0:dot=text.length()
	for i in text.length():
		if text[i].is_valid_int():result[str(dot-i if i<dot else dot-i+1)]=i
		elif text[i]=="-" or text[i]=="+":result["sign"]=i
	return result

func set_parts(next:Array,now:int)->bool:
	var changed=false;var next_text=""
	for i in next.size():
		var current:String=next[i]["text"];next_text+=current
		if i>=parts.size():continue
		var old:String=parts[i]["text"]
		if old==current:continue
		changed=true
		if not bool(next[i]["numeric"]) or not bool(parts[i]["numeric"]):flashes.erase(i);continue
		var previous=places(old);var present=places(current);var marks:Dictionary=flashes.get(i,{})
		for k in marks.keys():
			if not present.has(k):marks.erase(k)
		var tint=UP if current.to_float()>old.to_float() else DOWN
		for k in present:
			if not previous.has(k) or current[int(present[k])]!=old[int(previous[k])]:marks[k]=[now,tint]
		flashes[i]=marks
	changed=changed or plain_text!=next_text
	parts=next;plain_text=next_text
	if changed:paint(now)
	return changed

func paint(now:int):
	clear()
	for i in parts.size():
		var text:String=parts[i]["text"];var marks:Dictionary=flashes.get(i,{})
		if marks.is_empty():add_text(text);continue
		var positions=places(text);var colored:Dictionary={}
		for k in marks.keys():
			var age=now-int(marks[k][0]);var t=clampf(float(age)/LIFE,0.,1.)
			if t>=1. or not positions.has(k):marks.erase(k);continue
			colored[int(positions[k])]=INK.lerp(marks[k][1],.86*(1.-t)*(1.-t))
		if marks.is_empty():flashes.erase(i);add_text(text);continue
		var start=0
		for j in text.length():
			if not colored.has(j):continue
			if j>start:add_text(text.substr(start,j-start))
			push_color(colored[j]);add_text(text[j]);pop();start=j+1
		if start<text.length():add_text(text.substr(start))

func fade(now:int)->bool:
	if flashes.is_empty():return false
	paint(now);return true
