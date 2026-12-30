extends SceneTree

func _initialize():
	call_deferred("run")
func run():
	var foam=load("res://lab_foam.gd");var f=foam.new();root.add_child(f)
	f.build(PackedVector2Array([Vector2(0.,.55),Vector2(.08,.55),Vector2(1.70,.55),Vector2(1.90,.45)]))
	var d={"capacity":350.,"liquid_ml":80.,"temperature":25.,"pressure":101.325,"closure":0,"aeration_mmol_s":.2,"foam_tint":Color(.97,.98,.99)}
	f.refresh(d,.02,.50,1.90,.50,true,.93,.03,.063,.6,1.42)
	var delta_peak=0.
	var contour_peak=0.
	var nonplanar=false
	var prior=f.top
	for i in 360:
		f.advance(1./60.,0.,0.)
		delta_peak=maxf(delta_peak,absf(f.top-prior));prior=f.top
		if f.boundary_active:
			contour_peak=maxf(contour_peak,Array(f.boundary_offsets).max())
			nonplanar=nonplanar or Array(f.boundary_offsets).max()-Array(f.boundary_offsets).min()>.001
			if f.body.visible:
				assert(absf(f.body.position.y+f.last_mesh.y*f.body.scale.y-f.top)<.00001)
	assert(f.body.visible and f.top>.53)
	assert(delta_peak<.05)
	assert(contour_peak>.001 and nonplanar)
	assert(f.base_mat.get_meta("rt_foam_clear",0.)>.3)
	assert(foam.clear_film(.001,Color.WHITE,.23,.95)<.001)
	assert(foam.clear_film(.04,Color(.02,.07,.45),.23,.95)<.001)
	var retained=f.held_ml
	var meshes=f.mesh_updates
	d["aeration_mmol_s"]=0.
	f.refresh(d,.02,.50,1.90,.50,true,.93,.03,.063,.6,1.42)
	prior=f.top
	for i in 120:
		f.advance(1./60.,0.,0.)
		assert(absf(f.top-prior)<.05);prior=f.top
	assert(f.held_ml<retained and f.top>=.50)
	assert(meshes<60)
	print("FOAM_POLISH_SMOKE true max_step=",delta_peak," contour=",contour_peak," mesh_updates=",meshes," clear=",f.base_mat.get_meta("rt_foam_clear",0.))
	f.queue_free()
	quit()


