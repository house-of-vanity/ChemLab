extends Control
## Canvas drawn once into the note's own texture. Real paper edges and ruling,
## independent of camera or mouse. A shared font uses the bundled fallback, so
## handwriting-style text is available on desktop and web without system fonts.
const SCI=preload("res://lab_scientific_display.gd")
static var _hand:FontVariation
static func handwriting()->FontVariation:
	if _hand==null:
		_hand=FontVariation.new()
		_hand.base_font=SCI.font()
		_hand.variation_transform=Transform2D(Vector2(1.,0.),Vector2(-.14,1.),Vector2.ZERO)
	return _hand

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw():
	var w=size.x;var h=size.y
	if w<30. or h<30.:return
	var paper=PackedVector2Array([Vector2(4,5),Vector2(w*.33,3),Vector2(w*.73,5),Vector2(w-5,3),Vector2(w-4,h-7)])
	for x in range(int(w)-5,3,-7):
		paper.append(Vector2(x,h-5-(x%4)*1.5))
	paper.append(Vector2(5,h-7))
	for y in range(int(h)-10,6,-9):
		paper.append(Vector2(5+(y%3)*1.2,y))
	draw_colored_polygon(paper,Color("f3eedc"))
	for y in range(25,int(h)-8,17):
		draw_line(Vector2(10,y),Vector2(w-10,y),Color(.45,.58,.67,.23),1.)
	draw_line(Vector2(16,12),Vector2(16,h-9),Color(.76,.38,.35,.30),1.)
	# Two short uneven translucent strips of yellowed stationery tape.
	draw_colored_polygon(PackedVector2Array([Vector2(0,7),Vector2(49,2),Vector2(51,17),Vector2(1,21)]),Color(.85,.76,.53,.78))
	draw_colored_polygon(PackedVector2Array([Vector2(w-47,0),Vector2(w-1,4),Vector2(w-2,19),Vector2(w-48,15)]),Color(.85,.76,.53,.78))
