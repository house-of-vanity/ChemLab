extends RefCounted
## Shared raw pointer gesture recognizer. No synthetic mouse events or wheel
## ticks are generated. Coordinates are continuous viewport coordinates.
var touches:Dictionary={}
var origin=Vector2.ZERO
var single_previous=Vector2.ZERO
var center_previous=Vector2.ZERO
var span_previous=0.
var moved=false
var was_multi=false
var primary=-1
const TAP_DISTANCE=3.
func reset():
	touches.clear();primary=-1;was_multi=false;moved=false;span_previous=0.
func geometry()->Vector3:
	var ids=touches.keys()
	if ids.size()<2:return Vector3.ZERO
	var a:Vector2=touches[ids[0]];var b:Vector2=touches[ids[1]];var c=(a+b)*.5
	return Vector3(c.x,c.y,maxf(a.distance_to(b),1.))
func press(index:int,pos:Vector2)->Dictionary:
	if touches.has(index):return {}
	touches[index]=pos
	if touches.size()==1:
		origin=pos;single_previous=pos;primary=index;moved=false;was_multi=false
		return {"kind":"begin","position":pos}
	was_multi=true;moved=true
	var g=geometry();center_previous=Vector2(g.x,g.y);span_previous=g.z
	return {"kind":"multi_begin","position":center_previous}
func drag(index:int,pos:Vector2)->Dictionary:
	if not touches.has(index):return {}
	touches[index]=pos
	if touches.size()>=2:
		var g=geometry();var center=Vector2(g.x,g.y)
		var delta=center-center_previous;var factor=g.z/maxf(span_previous,1.)
		center_previous=center;span_previous=g.z
		return {"kind":"pinch","position":center,"delta":delta,"factor":clampf(factor,.4,2.5)}
	if not moved and origin.distance_to(pos)<TAP_DISTANCE:return {"kind":"hold"}
	var previous=single_previous
	if not moved:previous=origin
	moved=true;single_previous=pos
	return {"kind":"drag","position":pos,"delta":pos-previous,"from_multi":was_multi}
func release(index:int,pos:Vector2,canceled=false)->Dictionary:
	if not touches.has(index):return {}
	var tap=not moved and not was_multi and touches.size()==1 and not canceled and origin.distance_to(pos)<TAP_DISTANCE
	touches.erase(index)
	if touches.is_empty():
		reset()
		return {"kind":"tap" if tap else "end","position":pos}
	if touches.size()==1:
		primary=touches.keys()[0];single_previous=touches[primary];origin=single_previous;moved=true;was_multi=true
	else:
		var g=geometry();center_previous=Vector2(g.x,g.y);span_previous=g.z
	return {"kind":"multi_end"}
