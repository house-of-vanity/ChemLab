extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	change_scene_to_file("res://sandbox.tscn")
	await scene_changed
	var lab=current_scene
	lab.set_process(false)
	var sign=lab.find_child("ChemLab neon wall installation",true,false)
	if not is_instance_valid(sign):quit(2);return
	lab.camera.look_at_from_position(sign.global_position+Vector3(0.,.12,6.7),sign.global_position)
	await create_timer(2.).timeout
	await RenderingServer.frame_post_draw
	var label="compatibility" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../target"))
	var file="res://../target/neon-"+label+".png"
	var result=root.get_texture().get_image().save_png(ProjectSettings.globalize_path(file))
	var lights=0
	for child in sign.get_children():
		if child is OmniLight3D:lights+=1
	print("WEB_NEON_CAPTURE lights=",lights," fps=",Engine.get_frames_per_second()," saved=",result," file=",file)
	var halo=sign.get_node_or_null("Soft neon wall irradiance") as MeshInstance3D
	var ok=result==OK and lights==0 and halo!=null and halo.material_override is StandardMaterial3D and halo.material_override.albedo_texture!=null
	quit(0 if ok else 2)
