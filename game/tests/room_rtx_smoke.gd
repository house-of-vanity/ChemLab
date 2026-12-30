extends SceneTree
func _initialize():
	run.call_deferred()
func frame(path:String):
	await create_timer(4.).timeout
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/"+path))
func run():
	change_scene_to_file("res://sandbox.tscn")
	await scene_changed
	var lab=current_scene
	lab.set_process(false);lab.set_process_input(false);lab.set_process_unhandled_input(false);lab.reset_view()
	var rt=lab.rt_preview
	var ok=rt!=null and rt.effect.rt_supported
	ok=ok and await frame("room-rtx.png")==OK
	var toy=lab.bench_toy
	var camera=lab.camera
	var center=toy.to_global(Vector3(0.,.47,0.))
	camera.position=center+Vector3(.07,.20,1.75)
	camera.look_at(center)
	ok=ok and await frame("toy-rtx.png")==OK
	rt.toggle()
	ok=ok and await frame("toy-raster.png")==OK and not rt.enabled
	rt.toggle();ok=ok and await frame("toy-rtx-reenabled.png")==OK and rt.enabled and rt.effect.rt_supported
	rt.toggle();await create_timer(.8).timeout;rt.toggle();await create_timer(2.).timeout
	ok=ok and rt.enabled and rt.effect.rt_supported
	print("ROOM_RTX ",ok," gpu_ms=",rt.effect.stats.get("gpu_ms",0.))
	quit(0 if ok else 2)