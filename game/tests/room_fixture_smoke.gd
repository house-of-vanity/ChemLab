extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	change_scene_to_file("res://sandbox.tscn")
	await scene_changed
	var lab=current_scene
	lab.set_process(false)
	var fixture=lab.platforms[lab.FIXED_PLATFORM]
	var ok=fixture!=null and lab.platform_records().is_empty()
	for idx in [33,28,30]:
		lab.load_preset(idx)
		await process_frame
		var count=lab.nodes.size()
		ok=ok and lab.platforms.size()==1 and lab.platforms[lab.FIXED_PLATFORM]==fixture and count>0
		lab.select_platform(lab.FIXED_PLATFORM)
		ok=ok and lab.selected_platform==-1
		for n in lab.nodes.values():
			var p:Vector3=n["root"].position
			var half=Vector2.ONE*float(n["radius"])
			if fixture.intersects(p,half):ok=ok and p.y>=fixture.upper_y()-.02
		var scene=lab.capture_experiment_scene()
		ok=ok and lab.validate_experiment_scene(scene).is_empty()
		print("ROOM_FIXTURE ",idx," vessels=",count," valid=",ok)
	lab.load_preset(33)
	await process_frame
	var room=lab.render_room
	ok=ok and room.right_wall!=null and room.front_wall!=null and room.ceiling!=null and room.room_environment.ambient_light_energy<=.151
	var toy=lab.bench_toy
	var textured=0
	for mesh in toy.find_children("*","MeshInstance3D",true,false):
		if mesh.material_override is StandardMaterial3D and mesh.material_override.albedo_texture!=null:textured+=1
	ok=ok and textured>=2
	print("ROOM_SMOKE ",ok," fixed=",fixture.position," texture_meshes=",textured)
	quit(0 if ok else 2)