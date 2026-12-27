extends "res://sandbox.gd"
func world_area(_point:Vector2)->bool:return false
func _ready():call_deferred("run_outline")
func run_outline():
	set_process(false);set_physics_process(false);build_world();LabShell.compact_layout=false
	build_vessel(0,1,Vector3.ZERO);build_vessel(1,4,Vector3(4.,0.,0.))
	camera.position=Vector3(2.,2.,12.);camera.look_at(Vector3(2.,1.4,0.))
	await get_tree().process_frame
	var a:MeshInstance3D=nodes[0]["pick_shell"];var b:MeshInstance3D=nodes[1]["pick_shell"]
	object_outline.show_target(a,camera,false)
	var a_edges:int=object_outline.edge_count;var original=object_outline.mesh;var ok=object_outline.visible and a_edges>0
	object_outline.show_target(a,camera,true)
	print("OUTLINE_CACHE ",object_outline.mesh==original," ",object_outline.line_material.albedo_color)
	ok=ok and object_outline.mesh==original and object_outline.line_material.albedo_color==OUTLINE.SELECTED
	object_outline.show_target(b,camera,false)
	var b_edges:int=object_outline.edge_count
	ok=ok and b_edges>0 and object_outline.source==b and object_outline.mesh!=original
	var before=object_outline.mesh
	nodes[1]["root"].rotation.y=.8;nodes[1]["root"].position.z=1.2
	object_outline.last_update_msec=0 # force one view-dependent rebuild in this fixture
	object_outline.show_target(b,camera,false)
	print("OUTLINE_MOVED ",object_outline.mesh!=before," ",object_outline.global_transform.is_equal_approx(b.global_transform))
	ok=ok and object_outline.mesh!=before and object_outline.global_transform.is_equal_approx(b.global_transform)
	b.hide();object_outline.show_target(b,camera,false);ok=ok and not object_outline.visible
	b.show();object_outline.show_target(null,camera,false);ok=ok and not object_outline.visible
	if "--outline-preview" in OS.get_cmdline_user_args():
		object_outline.show_target(a,camera,false)
		await get_tree().process_frame;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-outline-flask.png"))
		object_outline.show_target(b,camera,true)
		await get_tree().process_frame;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-outline-condenser.png"))
	print("OUTLINE_SMOKE ",ok," flask_edges=",a_edges," condenser_edges=",b_edges," one_pixel_lines=true")
	get_tree().quit(0 if ok else 2)
