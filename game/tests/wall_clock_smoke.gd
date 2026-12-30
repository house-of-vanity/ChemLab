extends SceneTree
## Tests the real SandboxWorld time contract and clock model in the actual
## scene. Headless safe; no extra desktop or RTX process is started.
func _initialize():
	run.call_deferred()

func run():
	if change_scene_to_file("res://sandbox.tscn")!=OK:quit(2);return
	await scene_changed
	var lab=current_scene
	lab.set_process(false)
	lab.load_preset(0)
	await process_frame
	var clock=lab.find_child("Laboratory analogue clock",true,false)
	if not is_instance_valid(clock):push_error("Clock is missing");quit(2);return
	clock.sync_from_model()
	var ok=is_equal_approx(clock.model_seconds,0.)
	var dynamic_count=0
	var static_count=0
	var triangles=0
	for mesh in clock.find_children("*","MeshInstance3D",true,false):
		var n=0
		for surface in mesh.mesh.get_surface_count():
			var ar=mesh.mesh.surface_get_arrays(surface)
			if ar[Mesh.ARRAY_INDEX] is PackedInt32Array and ar[Mesh.ARRAY_INDEX].size()>0:n+=ar[Mesh.ARRAY_INDEX].size()/3
			elif ar[Mesh.ARRAY_VERTEX] is PackedVector3Array:n+=ar[Mesh.ARRAY_VERTEX].size()/3
		triangles+=n
		ok=ok and n>0 and mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mesh.is_in_group("rt_dynamic"):dynamic_count+=1
		else:static_count+=1
	ok=ok and dynamic_count==3 and static_count>=8 and triangles<30000
	var mark_faces=clock.minute_marks.mesh.get_faces().size()/3
	var hour_faces=clock.hour_marks.mesh.get_faces().size()/3
	var number_faces=clock.face_numbers.mesh.get_faces().size()/3
	ok=ok and mark_faces==48*12 and hour_faces==12*12 and number_faces>24
	# Exactly 1x model seconds: clock updates from Rust, not the frame delta.
	lab.paused=false;lab.set_rate(1.)
	var t0:float=lab.world.time()
	for i in 60:lab.advance_model(1./60.,1000000)
	clock.sync_from_model()
	var one:float=lab.world.time()-t0
	ok=ok and absf(one-1.)<.00001 and absf(clock.model_seconds-lab.world.time())<.00001 and absf(clock.second_hand.rotation.z+TAU/60.)<.00001
	var t1:float=lab.world.time()
	lab.set_rate(60.)
	for i in 60:lab.advance_model(1./60.,1000000)
	clock.sync_from_model()
	var fast:float=lab.world.time()-t1
	var fast_angle:float=clock.minute_hand.rotation.z
	ok=ok and absf(fast-60.)<.00001 and absf(clock.model_seconds-lab.world.time())<.00001 and absf(fast_angle+TAU*61./3600.)<.00001
	# No advance despite the requested speed (e.g. a stalled solver).
	clock._process(2.)
	ok=ok and absf(clock.model_seconds-lab.world.time())<.00001 and is_equal_approx(fast_angle,clock.minute_hand.rotation.z)
	lab.paused=true
	var t2:float=lab.world.time()
	lab.advance_model(1.,1000000)
	clock.sync_from_model()
	ok=ok and lab.world.time()==t2 and is_equal_approx(fast_angle,clock.minute_hand.rotation.z)
	# Preset reset replaces SandboxWorld. The physical dial still follows the
	# new authoritative object and returns to zero without reconstructing it.
	lab.load_preset(0)
	await process_frame
	clock.sync_from_model()
	ok=ok and clock.model_seconds==0. and clock.displayed_tick==0 and is_equal_approx(clock.hour_hand.rotation.z,0.)
	print("LAB_CLOCK_SMOKE ",ok," step_1x=",one," step_60x=",fast," paused=",t2," reset=",clock.model_seconds," dynamic=",dynamic_count," static=",static_count," triangles=",triangles," ticks=",mark_faces,"/",hour_faces," numerals=",number_faces)
	quit(0 if ok else 2)
