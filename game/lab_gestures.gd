extends RefCounted
## Shared raw pointer gesture recognizer. No synthetic mouse events or wheel
## ticks are generated. Coordinates are continuous viewport coordinates.
var touches:Dictionary={}
var origin=Vector2.ZERO
var single_previous=Vector2.ZERO
var center_previous=Vector2.ZERO
var span_previous=0.
var axis_previous=Vector2.RIGHT
var pair_pending:Dictionary={}
var pair_since=0
var multi_mode=""
var candidate=""
var candidate_travel=0.
var candidate_samples=0
var pinch_anchor=Vector2.ZERO
const PAIR_WAIT_MS=22
const DOMINANCE=1.35
const SWITCH_DOMINANCE=1.6
var moved=false
var was_multi=false
var primary=-1
const TAP_DISTANCE=9.
func reset():
	touches.clear();primary=-1;was_multi=false;moved=false;span_previous=0.;axis_previous=Vector2.RIGHT;reset_arbitration()
func geometry()->Vector3:
	var ids=touches.keys()
	if ids.size()<2:return Vector3.ZERO
	var a:Vector2=touches[ids[0]];var b:Vector2=touches[ids[1]];var c=(a+b)*.5
	return Vector3(c.x,c.y,maxf(a.distance_to(b),1.))
func pair_axis()->Vector2:
	var ids=touches.keys()
	if ids.size()<2:return Vector2.RIGHT
	return Vector2(touches[ids[1]])-Vector2(touches[ids[0]])
func reset_arbitration():
	pair_pending.clear();pair_since=0;multi_mode="";reset_candidate()
func reset_candidate():
	candidate="";candidate_travel=0.;candidate_samples=0
func reset_pair():
	var g=geometry();center_previous=Vector2(g.x,g.y);span_previous=g.z;axis_previous=pair_axis();pinch_anchor=center_previous;reset_arbitration()
func flush_multi(force=false)->Dictionary:
	if touches.size()<2 or pair_pending.is_empty():return {}
	if not force and pair_pending.size()<2 and Time.get_ticks_msec()-pair_since<PAIR_WAIT_MS:return {}
	var stationary_pair=pair_pending.size()==1
	pair_pending.clear();pair_since=0
	var g=geometry();var center=Vector2(g.x,g.y);var axis=pair_axis()
	var delta=center-center_previous;var factor=g.z/maxf(span_previous,1.);var twist=0.
	if axis.length()>=6. and axis_previous.length()>=6.:twist=atan2(axis_previous.cross(axis),axis_previous.dot(axis))
	# Compare movement components in equivalent per-finger screen pixels.
	# Batched pairs avoid mistaking alternating individual finger events for a pinch.
	var evidence={"multi_pan":delta.length(),"multi_pinch":absf(g.z-span_previous)*.5,"multi_twist":absf(twist)*(g.z+span_previous)*.25,"multi_tilt":0.}
	# Side-by-side fingers moving together vertically are the familiar map
	# tilt gesture. Horizontal/diagonal translation remains pan, and radial
	# or angular changes still win when the fingers pinch or twist.
	var tilt_ratio=1.3 if multi_mode=="multi_tilt" else 1.8
	var side_by_side=absf(axis.x)>=axis.length()*.72 and absf(axis_previous.x)>=axis_previous.length()*.72
	if not stationary_pair and side_by_side and absf(delta.y)>absf(delta.x)*tilt_ratio:
		evidence["multi_tilt"]=absf(delta.y)
		evidence["multi_pan"]=absf(delta.x)
	# If one finger truly stays planted beyond the pair timeout, radial
	# movement of the other is a natural anchor-pinch, not parallel panning.
	if stationary_pair and evidence["multi_pinch"]>=evidence["multi_pan"]*.85 and evidence["multi_twist"]<evidence["multi_pinch"]*.35:evidence["multi_pinch"]*=1.8
	center_previous=center;span_previous=g.z;axis_previous=axis
	var dominant="";var best=0.;var second=0.
	for key in evidence:
		var strength:float=evidence[key]
		if strength>best:second=best;best=strength;dominant=key
		elif strength>second:second=strength
	if best<.45 or best<second*(SWITCH_DOMINANCE if not multi_mode.is_empty() and dominant!=multi_mode else DOMINANCE):dominant=""
	# A different mode needs clear, sustained evidence; discard competing
	# components while deciding so a transition never emits mixed transforms.
	var changed=false
	if dominant!=multi_mode and not dominant.is_empty():
		if candidate!=dominant:candidate=dominant;candidate_travel=0.;candidate_samples=0
		candidate_travel+=best;candidate_samples+=1
		var threshold=8. if dominant in ["multi_twist","multi_tilt"] else (4. if multi_mode.is_empty() else 6.)
		var ready=candidate_travel>=threshold and (multi_mode.is_empty() or candidate_samples>=2 or candidate_travel>=14.)
		if not ready:return {"kind":"hold"}
		multi_mode=dominant;changed=true;reset_candidate()
		if multi_mode=="multi_pinch":pinch_anchor=center
	elif dominant==multi_mode or dominant.is_empty():
		reset_candidate()
	if multi_mode.is_empty():return {"kind":"hold"}
	match multi_mode:
		"multi_pan":
			return {"kind":multi_mode,"position":center,"delta":delta,"changed":changed}
		"multi_pinch":
			return {"kind":multi_mode,"position":pinch_anchor,"factor":clampf(factor,.4,2.5),"changed":changed}
		"multi_twist":
			return {"kind":multi_mode,"twist":twist,"changed":changed}
		"multi_tilt":
			return {"kind":multi_mode,"tilt":delta.y,"changed":changed}
	return {}
func press(index:int,pos:Vector2)->Dictionary:
	if touches.has(index):return {}
	touches[index]=pos
	if touches.size()==1:
		origin=pos;single_previous=pos;primary=index;moved=false;was_multi=false
		return {"kind":"begin","position":pos}
	was_multi=true;moved=true
	reset_pair()
	return {"kind":"multi_begin","position":center_previous}
func drag(index:int,pos:Vector2)->Dictionary:
	if not touches.has(index):return {}
	touches[index]=pos
	if touches.size()>=2:
		var ids=touches.keys()
		if index not in [ids[0],ids[1]]:return {"kind":"hold"}
		if pair_pending.is_empty():pair_since=Time.get_ticks_msec()
		pair_pending[index]=true
		# Both points received in this batch: classify once; otherwise allow
		# a short timeout for a deliberately stationary finger.
		return flush_multi(true) if pair_pending.size()>=2 else {"kind":"hold"}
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
		return {"kind":"cancel" if canceled else ("tap" if tap else "end"),"position":pos}
	if touches.size()==1:
		primary=touches.keys()[0];single_previous=touches[primary];origin=single_previous;moved=true;was_multi=true;reset_arbitration()
	else:
		reset_pair()
	return {"kind":"multi_end"}
