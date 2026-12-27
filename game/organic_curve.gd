extends Control
const PALETTE=[Color("70d6ff"),Color("f3bb69"),Color("d59fff"),Color("7ee1a8"),Color("ff889a"),Color("a7a4ff"),Color("dbe7ef")]
var data:PackedFloat32Array
var family=0
var families=6
var forms=2
var current_ph=7.
const LO=2.5
const HI=14.
const POINTS=257
func _ready():
	custom_minimum_size=Vector2(280,160);mouse_filter=Control.MOUSE_FILTER_PASS
	tooltip_text="Computed equilibrium fractions (not kinetic time). Vertical marker = current buffered pH."
	resized.connect(queue_redraw)
func _draw():
	if data.size()<POINTS*families*8:return
	var plot=Rect2(Vector2(30,15),Vector2(maxf(10.,size.x-42.),maxf(10.,size.y-40.)))
	draw_rect(Rect2(Vector2.ZERO,size),Color("101c29"))
	var font=get_theme_default_font()
	for i in 5:
		var y=plot.end.y-plot.size.y*float(i)/4.
		draw_line(Vector2(plot.position.x,y),Vector2(plot.end.x,y),Color("30475a"))
		draw_string(font,Vector2(2,y+4),str(i*25),HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("9fb5c8"))
	for i in 4:
		var x=plot.position.x+plot.size.x*float(i)/3.
		draw_string(font,Vector2(x-8,plot.end.y+13),"%.1f"%lerpf(LO,HI,float(i)/3.),HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("9fb5c8"))
	for j in forms:
		var points=PackedVector2Array()
		for i in POINTS:
			var f=data[(i*families+family)*8+j]
			points.append(Vector2(plot.position.x+float(i)/float(POINTS-1)*plot.size.x,plot.end.y-clampf(f,0.,1.)*plot.size.y))
		draw_polyline(points,PALETTE[j],2.,true)
	var cursor=plot.position.x+clampf((current_ph-LO)/(HI-LO),0.,1.)*plot.size.x
	draw_line(Vector2(cursor,plot.position.y),Vector2(cursor,plot.end.y),Color.WHITE,1.5)
	draw_string(font,Vector2(plot.position.x, size.y-1.),"pH   |   species %",HORIZONTAL_ALIGNMENT_LEFT,-1,10,Color("9fb5c8"))
