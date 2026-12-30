extends SceneTree
const AEROSOL=preload("res://lab_aerosol_volume.gd")
const GEOM=preload("res://vessel_geometry.gd")
func _initialize():call_deferred("run")
func run():
	var weak=AEROSOL.flow_shape(.001,.2)
	var strong=AEROSOL.flow_shape(.4,.8)
	var dry=AEROSOL.flow_shape(.4,0.)
	var ok=weak.x<strong.x and weak.y<strong.y and weak.z<strong.z and dry.z==0. and strong.x<=.85
	var jet=AEROSOL.new();root.add_child(jet);jet.build(0)
	jet.jet(Vector3(1.,2.,3.),Vector3.RIGHT,strong.x,.025,strong.y,strong.z,4.)
	ok=ok and jet.proxy.visible and jet.rt_descriptor().is_empty()
	jet.set_custom_rt(true)
	var descriptor:PackedFloat32Array=jet.rt_descriptor()
	ok=ok and not jet.proxy.visible and descriptor.size()==20 and descriptor[0]==1. and descriptor[4]==1. and descriptor[11]==0.
	jet.clear();ok=ok and jet.rt_descriptor().is_empty()
	var chamber=AEROSOL.new();root.add_child(chamber);chamber.build(2)
	var profile=PackedVector2Array([Vector2(0.,.4),Vector2(.6,.4),Vector2(.8,.15),Vector2(1.,.15)])
	chamber.headspace(profile,.35,.98,.22);chamber.set_custom_rt(true)
	var internal:PackedFloat32Array=chamber.rt_descriptor()
	ok=ok and internal.size()==20 and absf(internal[1]-.35)<.00001 and absf(internal[7]-.63)<.00001 and internal[11]==2.
	for i in 8:
		var y=lerpf(.35,.98,float(i)/7.)
		ok=ok and internal[12+i]<GEOM.radius_at(profile,y)
	chamber.headspace(profile,.98,.99,.22);ok=ok and chamber.rt_descriptor().is_empty()
	# Static shader/descriptor contract: no GPU device needed for this test.
	var renderer=load("res://addons/True_Ray_Tracing/RayTracing.gd")
	var source:String=renderer.RAYGEN_SOURCE.replace("/*LAB_AEROSOL_FIELD*/",renderer.AEROSOL_DENSITY_SOURCE.code)
	ok=ok and source.contains("vec4 aerosol_fields[60]") and source.contains("local_aerosols(") and source.count("float lab_aerosol_field(")==1
	print("AEROSOL_VOLUME_SMOKE ",ok," weak=",weak," strong=",strong," dry=",dry," sample=",descriptor," headspace=",internal)
	quit(0 if ok else 2)
