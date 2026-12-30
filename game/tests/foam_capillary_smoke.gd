extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var capillary=load("res://lab_capillary_contacts.gd")
	var c=capillary.new();c.configure(2)
	var pos=PackedVector2Array([Vector2(-.047,0.),Vector2(.047,0.)])
	var d=PackedFloat32Array([.045,.090])
	var eligible=PackedByteArray([1,1]);var film=PackedFloat32Array([.75,.75])
	var volume=pow(d[0],3.)+pow(d[1],3.)
	var joined=false;var touched=false
	for i in 180:
		var result=c.step(pos,d,eligible,film,1./60.,.55,.05,1.)
		pos=result.pos;d=result.diam
		assert(c.checks<=16)
		assert(absf(pow(d[0],3.)+pow(d[1],3.)-volume)<.00000001)
		touched=touched or result.contacts[0]>0.
		for index in result.consumed:
			assert(index==0)
			eligible[index]=0;joined=true
		if joined:break
	assert(touched and joined and c.merge_count==1 and d[0]<.000001)
	assert(absf(d[1]-pow(volume,1./3.))<.000001)
	var foam=load("res://lab_foam.gd")
	var f=foam.new();root.add_child(f)
	f.build(PackedVector2Array([Vector2(0.,.55),Vector2(.08,.55),Vector2(1.70,.55),Vector2(1.90,.45)]))
	f.set_rt_enabled(true)
	f.refresh({"capacity":350.,"liquid_ml":80.,"temperature":25.,"pressure":101.325,"closure":0,"aeration_mmol_s":.4,"foam_tint":Color(.93,.73,.02)},.02,.50,1.90,.50,true,.83,.001,.063,.6,1.42)
	for i in 960:
		f.advance(1./60.,0.,.11)
		assert(f.top_contacts.checks<=f.top_states.size()*8)
	assert(f.top_births>TOP_MIN() and f.top_merges>0 and f.top_pops>0)
	print("FOAM_CAPILLARY_SMOKE true receiver_d=",d[1]," error=",c.max_volume_error," births=",f.top_births," merges=",f.top_merges," pops=",f.top_pops," transfer_error=",f.top_contacts.max_volume_error)
	f.queue_free()
	quit()
func TOP_MIN()->int:return 20
