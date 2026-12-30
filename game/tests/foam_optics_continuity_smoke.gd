extends SceneTree
# Regression: draining neutral glycerol foam used to switch entire envelope
# from dielectric to opaque material at clear=.06; test a continuous sweep.
func _initialize():
	call_deferred("run")
func run():
	var foam=load("res://lab_foam.gd")
	var prev=foam.optical_state(0.,.16,1.42)
	for i in range(1,1001):
		var c=float(i)/1000.
		var state=foam.optical_state(c,.16,1.42)
		assert(state.x>=1.018 and state.y<.98)
		assert((state-prev).length()<.004)
		prev=state
	var f=foam.new();root.add_child(f)
	f.build(PackedVector2Array([Vector2(0.,.55),Vector2(.08,.55),Vector2(1.70,.55),Vector2(1.90,.45)]))
	f.set_rt_enabled(true)
	var d={"capacity":350.,"liquid_ml":80.,"temperature":25.,"pressure":101.325,"closure":0,"aeration_mmol_s":.2,"foam_tint":Color(.97,.98,.99)}
	f.refresh(d,.02,.50,1.90,.50,true,.93,.018,.063,.6,1.42)
	for i in 420:f.advance(1./60.,0.,0.)
	var retained=f.optical_clear
	d["aeration_mmol_s"]=0.
	f.refresh(d,.02,.50,1.90,.50,true,.93,.018,.063,.6,1.42)
	var delta=0.;var min_clear=1.
	prev=foam.optical_state(f.optical_clear,f.liquid_fraction,f.ior)
	for i in 600:
		f.advance(1./60.,0.,0.)
		var state=foam.optical_state(f.optical_clear,f.liquid_fraction,f.ior)
		delta=maxf(delta,(state-prev).length());prev=state
		min_clear=minf(min_clear,f.optical_clear)
		assert(state.x>=1.018 and state.y<.98)
		assert(absf(f.base_mat.get_meta("rt_foam_clear")-f.optical_clear)<.00001)
	assert(retained>min_clear and min_clear>.20 and delta<.03)
	# Geometry invariant: stationary microrelief on underside remains microscopic.
	var arr=f.body.mesh.surface_get_arrays(0)
	var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ns:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var bottom_count=0;var top_max=0.
	for i in pts.size():
		if ns[i].y<-.95:
			assert(pts[i].y<=f.last_mesh.x+.000001 and pts[i].y>=f.last_mesh.x-.000081)
			bottom_count+=1
		if ns[i].y>.5:top_max=maxf(top_max,absf(pts[i].y-f.last_mesh.y))
	assert(bottom_count>2 and top_max<=minf(.005,f.cell*.19)+.000001)
	print("FOAM_OPTICS_CONTINUITY true max_delta=",delta," clear=",retained,"->",min_clear," bottom=",bottom_count," top_deviation=",top_max)
	f.queue_free()
	quit()
