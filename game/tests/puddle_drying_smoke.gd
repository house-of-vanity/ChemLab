extends SceneTree
const P=preload("res://lab_puddle.gd")
func _initialize():
	var pool=P.new();var wet={"angle":106.5,"length_scene":.08,"surface_tension_n_m":.072}
	var floor_radius=.7;var bottom=.2;var geometry=PI*floor_radius*floor_radius*2.
	var initial=pool.build(.6,floor_radius,bottom,wet,.001,[],.12)
	var ok=initial==null and pool.bulk
	var volume=.33/350.*geometry
	var mesh=pool.build(volume,floor_radius,bottom,wet,.001,[],.12)
	var h=pool.visual_height-bottom
	ok=ok and mesh!=null and pool.drying and h<.02 and pool.volume_error<1e-8
	var size=mesh.get_aabb().size if mesh!=null else Vector3.ZERO
	var smaller=pool.build(volume*.01,floor_radius,bottom,wet,.001,[],.12)
	var small_h=pool.visual_height-bottom
	ok=ok and smaller!=null and small_h<h and smaller.get_aabb().size.x<size.x and pool.volume_error<1e-8
	ok=ok and pool.build(0.,floor_radius,bottom,wet,.001,[],.12)==null and not pool.active and not pool.drying
	var fresh=P.new();ok=ok and fresh.build(.001,floor_radius,bottom,wet,.001,[{"point":Vector2(.6,0.),"weight":1.}],.12)!=null and not fresh.drying
	print("PUDDLE_DRYING_SMOKE ",ok," initial height=",h," small height=",small_h," footprint=",size.x)
	quit(0 if ok else 1)
