extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var foam=load("res://lab_foam.gd")
	var f=foam.new();root.add_child(f)
	var prof=PackedVector2Array([Vector2(0.,.55),Vector2(.08,.55),Vector2(1.7,.55),Vector2(1.9,.45)])
	f.build(prof);f.set_rt_enabled(true)
	f.refresh({"capacity":350.,"liquid_ml":90.,"temperature":100.,"pressure":101.325,"aeration_mmol_s":.2},.02,.60,1.90,.62,true,.85,.001,.063,.6,1.33)
	f.top=1.10;f.display_bottom=.60;f.coverage=.99;f.boundary_active=true
	f.update_body();f.update_body_transform()
	var arr=f.body.mesh.surface_get_arrays(0)
	var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var indices:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var low=INF;var high=-INF;var top_high=-INF;var lower_interior=0
	var top_interior=0;var lower_rim=0
	for i in pts.size():
		var v=pts[i];var r=Vector2(v.x,v.z).length()
		assert(r<.55)
		if ns[i].y<-.95 and r<.35:
			low=minf(low,v.y);high=maxf(high,v.y);lower_interior+=1
		if ns[i].y>.5 and r<.45:
			top_high=maxf(top_high,v.y);top_interior+=1
		if ns[i].y<-.7 and r>.53:
			assert(absf(v.y-f.last_mesh.x-f.last_lower_meniscus)<.000002);lower_rim+=1
	assert(lower_interior>30 and lower_rim==48 and top_interior>100)
	assert(high-low>.000001 and high-low<=.000081)
	assert(top_high-f.last_mesh.y>.001 and top_high-f.last_mesh.y<=.005001)
	assert(f.last_lower_meniscus>.009)
	assert(pts.size()<1800 and indices.size()<10000)
	# Duplicate cap/side vertices form the same contact ring and every
	# geometric edge is incident to exactly two triangles.
	var edge_counts={}
	for i in range(0,indices.size(),3):
		for j in 3:
			var a=pts[indices[i+j]].snapped(Vector3.ONE*.000001)
			var b=pts[indices[i+(j+1)%3]].snapped(Vector3.ONE*.000001)
			var sa=str(a);var sb=str(b);var key=sa+"|"+sb if sa<sb else sb+"|"+sa
			edge_counts[key]=edge_counts.get(key,0)+1
	for count in edge_counts.values():assert(count==2)
	var old_mesh=f.body.mesh
	f.clock+=.01;f.update_body()
	assert(f.body.mesh==old_mesh)
	var sh=load("res://shaders/lab_foam_pt.gdshader")
	assert(sh is Shader)
	print("FOAM_SHELL_SMOKE true vertices=",pts.size()," underside_relief=",high-low," top_relief=",top_high-f.last_mesh.y," meniscus=",f.last_lower_meniscus," sealed_edges=",edge_counts.size())
	f.queue_free();quit()
