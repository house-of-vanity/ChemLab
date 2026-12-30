extends SceneTree
# The fixture executes the same display state on both RTX geometry policies
# without requiring a graphics device; actual GPU timing is separate.
func _initialize():
	call_deferred("run")
func sample(foam:Script,enabled:bool,gas:float,mu:float,retention:float,tint:Color):
	var f=foam.new();root.add_child(f)
	f.build(PackedVector2Array([Vector2(0.,.55),Vector2(.08,.55),Vector2(1.70,.55),Vector2(1.90,.45)]))
	f.set_rt_enabled(true);f.procedural_enabled=enabled
	f.refresh({"capacity":350.,"liquid_ml":80.,"temperature":25.,"pressure":101.325,"closure":0,"aeration_mmol_s":gas,"foam_tint":tint},.02,.50,1.90,.50,true,retention,mu,.063,.6,1.42)
	return f
func run():
	var foam=load("res://lab_foam.gd")
	var total_base=0.;var total_gpu=0.
	var baseline_time=0.;var optimized_time=0.
	for style in [[.4,.001,.83,Color(.93,.73,.02)],[.8,.001,.65,Color(.18,.48,.09)],[.12,.001,.37,Color(.02,.07,.45)],[.35,.025,.93,Color(.97,.98,.99)]]:
		var a=sample(foam,false,style[0],style[1],style[2],style[3])
		var b=sample(foam,true,style[0],style[1],style[2],style[3])
		var base=0.;var gpu=0.;var cpu0=0.;var cpu1=0.;var contour=0.
		for i in 900:
			a.advance(1./60.,0.,.12);b.advance(1./60.,0.,.12)
			assert(absf(a.held_ml-b.held_ml)<.000001)
			assert(absf(a.top-b.top)<.000001)
			assert(absf(a.coverage-b.coverage)<.000001)
			assert(b.explicit_caps<=a.explicit_caps)
			assert(b.vapor_floor()>=.50)
			if i==780:
				a.set_dose_spot(Vector2(.10,.10),.85,.12)
				b.set_dose_spot(Vector2(.10,.10),.85,.12)
			if i>=780:assert(absf(a.dose_intensity-b.dose_intensity)<.000001)
			if i>=600:
				base+=a.explicit_caps+a.explicit_rims
				gpu+=b.explicit_caps+b.explicit_rims
				cpu0+=a.cap_sync_usec;cpu1+=b.cap_sync_usec
				contour=maxf(contour,Array(b.boundary_offsets).max()-Array(b.boundary_offsets).min())
		base/=300.;gpu/=300.;cpu0/=300.;cpu1/=300.
		if a.body.visible and b.procedural_mix>.85:
			assert(gpu<base*.6)
			assert(contour>.001)
		if b.procedural_mix<.001:assert(absf(base-gpu)<.00001)
		print("FOAM_GPU_CASE gas=",style[0]," mu=",style[1]," legacy_instances=",base," procedural_instances=",gpu," cap_us=",cpu0,"/",cpu1," mix=",b.procedural_mix," contour=",contour," held=",b.held_ml)
		total_base+=base;total_gpu+=gpu;baseline_time+=cpu0;optimized_time+=cpu1
		a.queue_free();b.queue_free()
	assert(total_gpu<total_base*.65)
	print("FOAM_GPU_BUDGET_SMOKE true geometry=",total_base,"/",total_gpu," CPU_cap_usec=",baseline_time,"/",optimized_time)
	quit()
