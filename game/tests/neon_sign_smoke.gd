extends SceneTree
## Integration fixture: loads the real lab; validates geometry and local light
## placement, and captures a desktop RTX frame without changing user presets.
func _initialize():
	run.call_deferred()

func run():
	var error=change_scene_to_file("res://sandbox.tscn")
	if error!=OK:quit(2);return
	await scene_changed
	var lab=current_scene
	var sign=lab.find_child("ChemLab neon wall installation",true,false)
	if not is_instance_valid(sign):push_error("Neon sign missing");quit(2);return
	var lights=0;var meshes=0;var emissions=0
	for child in sign.get_children():
		if child is OmniLight3D:lights+=1
		elif child is MeshInstance3D:
			meshes+=1
			if child.material_override is BaseMaterial3D and child.material_override.emission_enabled:emissions+=1
	var white_light=sign.get_node("Neon cool lettering irradiance") as OmniLight3D
	var ok=white_light.light_energy<.03 and white_light.omni_range<1.5 and sign.tube_count>=8 and sign.triangle_count<24000 and lights==4 and meshes>=5 and emissions==2
	var output=""
	var hardware=false;var gpu_ms=0.
	if DisplayServer.get_name()!="headless":
		await create_timer(4.).timeout;await RenderingServer.frame_post_draw
		output=ProjectSettings.globalize_path("res://../target/neon-rtx-preview.png")
		var saved=root.get_texture().get_image().save_png(output)
		var rt=lab.get("rt_preview")
		hardware=is_instance_valid(rt) and rt.enabled and rt.effect.rt_supported
		if hardware:gpu_ms=float(rt.effect.stats.get("gpu_ms",0.))
		ok=ok and saved==OK and hardware and gpu_ms>0.
	print("LAB_NEON_SMOKE ",ok," hardware=",hardware," gpu_ms=",gpu_ms," fps=",Engine.get_frames_per_second()," triangles=",sign.triangle_count," tubes=",sign.tube_count," emitters=",lights," mesh_instances=",meshes," file=",output)
	quit(0 if ok else 2)
