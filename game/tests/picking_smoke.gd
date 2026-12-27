extends "res://sandbox.gd"
## Run from the actual Godot project rather than using a fake 2D hitbox.
## This fixture uses the same scene builders and imported laboratory meshes
## but does not require the Rust extension, so geometry can be tested alone.
func world_area(_point:Vector2)->bool:return false
func _ready():
	call_deferred("run_geometry")
func run_geometry():
	set_process(false);set_physics_process(false);build_world();LabShell.compact_layout=false
	var ok=true;var misses=0;var hits=0
	# Actual imported round flask and the exact procedural condenser.
	build_vessel(0,1,Vector3.ZERO);build_vessel(1,4,Vector3(4.,0.,0.))
	camera.position=Vector3(2.,2.,12.);camera.look_at(Vector3(2.,1.4,0.))
	await get_tree().process_frame
	for id in nodes:
		var n:Dictionary=nodes[id];var r=float(n["radius"]);var p:Vector3=n["root"].position
		var broad=AABB(p+Vector3(-r,0,-r),Vector3(2*r,float(n["height"])+.5,2*r))
		for y in [.3,.7,.9,1.05]:
			for x in [-.94,.94]:
				var screen=camera.unproject_position(p+Vector3(x*r,y*float(n["height"]),0.))
				if broad.intersects_ray(camera.project_ray_origin(screen),camera.project_ray_normal(screen))!=null and physical_ray_pick(screen).is_empty():
					misses+=1
					var empty_target=molecule_target_at(screen)
					if not empty_target.is_empty():print("FALSE_HOVER ",id," ",empty_target)
					ok=ok and empty_target.is_empty()
		var local_center=PORT_GEOMETRY.CONDENSER_CENTER if int(n["kind"])==4 else Vector3(0.,.9,0.)
		var positive=camera.unproject_position(p+local_center)
		var hit=physical_ray_pick(positive)
		ok=ok and hit.get("id",-1)==id and molecule_target_at(positive).get("id",-1)==id
		if not hit.is_empty():hits+=1
		print("PICK_MODEL ",id," ",hit.get("kind")," distance=",hit.get("distance")," inspect=",molecule_target_at(positive)," ok=",ok)
	var condenser=nodes[1]["root"]
	condenser.position+=Vector3(0.,0.,1.4);condenser.rotation.y=.72
	var point=camera.unproject_position(condenser.to_global(PORT_GEOMETRY.CONDENSER_CENTER))
	ok=ok and physical_ray_pick(point).get("id",-1)==1
	print("PICK_MOVED ",physical_ray_pick(point)," ok=",ok)
	# Hidden meshes don't receive picks, including the imported static cork.
	var test=MeshInstance3D.new();test.mesh=BoxMesh.new();test.position=Vector3(0,5,0);add_child(test)
	var origin=Vector3(0,5,5);var ray=Vector3.FORWARD
	print("PICK_BOX ",PICKING.distance(test,origin,ray))
	ok=ok and is_finite(PICKING.distance(test,origin,ray))
	var hidden=StandardMaterial3D.new();hidden.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;hidden.albedo_color=Color(1,1,1,0);test.material_override=hidden
	ok=ok and not is_finite(PICKING.distance(test,origin,ray));test.material_override=null;test.hide()
	ok=ok and not is_finite(PICKING.distance(test,origin,ray));test.queue_free()
	# Visible tube and valve exact hits, with empty regions around each.
	var link=Node3D.new();add_child(link)
	var tube=MeshInstance3D.new();link.add_child(tube)
	tube.mesh=HOSE.tube(PackedVector3Array([Vector3(-1.,4.,0.),Vector3(1.,4.,0.)]),.065)
	var a=MeshInstance3D.new();link.add_child(a);var b=MeshInstance3D.new();link.add_child(b)
	var valve=make_valve(link);valve["root"].position=Vector3(0.,4.,0.)
	hose_nodes["0:0-1:0"]={"tube":tube,"a":a,"b":b,"valve":valve,"idx":0}
	var valve_point=camera.unproject_position(Vector3(0.,4.,0.));var tube_point=camera.unproject_position(Vector3(.7,4.,0.));var gap=camera.unproject_position(Vector3(.7,4.27,0.))
	print("PICK_LINK ",pick_valve(valve_point)," ",pick_hose(tube_point)," gap=",physical_ray_pick(gap)," ok=",ok)
	ok=ok and pick_valve(valve_point)==0 and pick_hose(tube_point)==0 and physical_ray_pick(gap).is_empty()
	# A touch halo does not swallow empty gaps or override an exact valve hit.
	ok=ok and physical_pick(gap,true).is_empty() and physical_pick(valve_point,true).get("kind","")=="valve"
	# The old first-match approach picked farther equipment through a nearer one.
	var near=MeshInstance3D.new();near.mesh=BoxMesh.new();near.position=Vector3(0.,4.,3.);add_child(near)
	var far=MeshInstance3D.new();far.mesh=BoxMesh.new();far.position=Vector3(0.,4.,0.);add_child(far)
	var first=consider_pick({},far,Vector3(0.,4.,8.),Vector3.FORWARD,{"id":99})
	var winner=consider_pick(first,near,Vector3(0.,4.,8.),Vector3.FORWARD,{"id":100})
	print("PICK_DEPTH ",winner," ok=",ok)
	ok=ok and winner.get("id",-1)==100
	var start=Time.get_ticks_usec()
	for i in 200:physical_ray_pick(tube_point if i%2==0 else gap)
	var usec=float(Time.get_ticks_usec()-start)/200.
	ok=ok and misses>0 and hits==2
	print("PRECISE_PICK_GEOMETRY ",ok," old_bounds_misses=",misses," actual_models=",hits," average_usec=",usec)
	get_tree().quit(0 if ok else 2)
