extends SceneTree
const ATLAS=preload("res://lab_pt_atlas.gd")
func _initialize():
	var slices:Array[Image]=[]
	for z in 8:
		var image=Image.create(8,8,false,Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:image.set_pixel(x,y,Color(float(x)/7.,float(y)/7.,float(z)/7.,1.))
		slices.append(image)
	var result=ATLAS.image_from_slices(slices)
	var ok=result.get_width()==64 and result.get_height()==8
	for z in 8:
		for y in 8:
			for x in 8:ok=ok and result.get_pixel(x+z*8,y).is_equal_approx(slices[z].get_pixel(x,y))
	print("PT_ATLAS_SMOKE ",ok," bytes=",result.get_data().size())
	quit(0 if ok else 1)
