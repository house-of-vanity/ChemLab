extends Control
## Thin, background-free graph, only instantiated for visible card readouts.
const SCI=preload("res://lab_scientific_display.gd")
var points=PackedVector2Array()
var caption=""
var unit=""
var logarithmic=true
var tint=Color("82bde0")
var revision=-1
var press_time=-1
signal held(text:String)
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	custom_minimum_size=Vector2(24,14)
	clip_contents=true
	resized.connect(queue_redraw)
	gui_input.connect(on_input)
func configure(data:PackedVector2Array,label:String,units:String,colour:Color,log_scale:bool,rev:int):
	if revision==rev and caption==label and points==data:return
	points=data;caption=label;unit=units;tint=colour;logarithmic=log_scale;revision=rev
	tooltip_text="History: "+caption
	queue_redraw()
func scaled(value:float)->float:
	return log(1.+maxf(0.,value)) if logarithmic else value
func _draw():
	if points.is_empty():return
	var lo=INF;var hi=-INF
	for p in points:
		if is_finite(p.y):
			var q=scaled(p.y);lo=minf(lo,q);hi=maxf(hi,q)
	if not is_finite(lo):return
	var span=maxf(.000001,points[-1].x-points[0].x)
	var previous=Vector2.ZERO;var connected=false
	for p in points:
		if not is_finite(p.y):connected=false;continue
		var x=size.x*.5 if points.size()==1 else clampf((p.x-points[0].x)/span,0.,1.)*size.x
		var y=size.y*.5 if is_equal_approx(lo,hi) else lerpf(size.y-2.,2.,(scaled(p.y)-lo)/(hi-lo))
		var current=Vector2(x,y)
		if connected:
			faded_segment(previous,current)
		else:draw_circle(current,.7,Color(tint,.65))
		previous=current;connected=true
func faded_segment(a:Vector2,b:Vector2):
	# A segment can cross both fade regions; split at pixel-spaced edge
	# boundaries so even a two-point graph fades instead of a solid stroke.
	var breaks=[0.,1.]
	if b.x>a.x+.001:
		for x in [1.,2.,3.,4.,5.,size.x-5.,size.x-4.,size.x-3.,size.x-2.,size.x-1.]:
			var t=(x-a.x)/(b.x-a.x)
			if t>0. and t<1.:breaks.append(t)
	breaks.sort()
	for j in range(1,breaks.size()):
		var p=a.lerp(b,breaks[j-1]);var q=a.lerp(b,breaks[j])
		var midpoint=(p.x+q.x)*.5;var edge=clampf(minf(midpoint,size.x-midpoint)/5.,0.,1.)
		var c=tint;c.a=lerpf(.05,.9,edge);draw_line(p,q,c,1.,true)
func _get_tooltip(at_position:Vector2)->String:
	if points.is_empty():return caption+" | No recorded samples"
	var lo=INF;var hi=-INF;var total=0.;var count=0;var nearest=Vector2(NAN,NAN);var distance=INF
	var time=lerpf(points[0].x,points[-1].x,clampf(at_position.x/maxf(1.,size.x),0.,1.))
	for p in points:
		if not is_finite(p.y):continue
		lo=minf(lo,p.y);hi=maxf(hi,p.y);total+=p.y;count+=1
		if absf(p.x-time)<distance:distance=absf(p.x-time);nearest=p
	if count==0:return caption+" | No known sample"
	var current=SCI.number(points[-1].y,unit,3)
	return caption+" | "+("log(1+x)" if logarithmic else "linear")+"
"+SCI.number(nearest.y,unit,3)+" at "+SCI.number(nearest.x,"model s",1)+"
Current: "+current+"
Min "+SCI.number(lo,unit,3)+" | Max "+SCI.number(hi,unit,3)+"
Sample avg "+SCI.number(total/count,unit,3)+" | "+str(count)+" points
Window "+SCI.number(points[0].x,"s",1)+" - "+SCI.number(points[-1].x,"s",1)+" model time (last 120 samples)"
func on_input(event:InputEvent):
	if event is InputEventScreenTouch:
		if event.pressed:press_time=Time.get_ticks_msec()
		elif press_time>=0:
			if Time.get_ticks_msec()-press_time>=400:held.emit(_get_tooltip(event.position))
			press_time=-1
