extends RefCounted
const SHADER=preload("res://shaders/surface_temperature.gdshader")
const GEOM=preload("res://vessel_geometry.gd")
const LABWARE=preload("res://labware_models.gd")
const HOSE=preload("res://lab_hose.gd")
const PORT_GEOMETRY=preload("res://lab_ports.gd")
const LAYER=7
const BANDS=8
# Model units approximate lab scale: 45 mm per scene unit. The calculated
# volume remains independently specified by the vessel capacity.
const METRES_PER_UNIT=.045
const MONOTONIC_TOLERANCE=.025
static func material()->ShaderMaterial:
	var m=ShaderMaterial.new();m.shader=SHADER;return m
static func is_glass(m:Material)->bool:
	return m is ShaderMaterial and m.shader!=null and "lab_glass" in m.shader.resource_path
static func constant_profile(t:float)->PackedFloat32Array:
	var values=PackedFloat32Array();values.resize(BANDS);values.fill(t);return values
static func prepare_wall(n:Dictionary,world,id:int):
	if n.has("surface_prepared"):return
	n["surface_prepared"]=true
	var profile:PackedVector2Array=n["profile"]
	var total=maxf(.000001,GEOM.volume_until(profile,profile[-1].x));var fractions=PackedFloat32Array()
	for i in BANDS:
		var y=float(n["height"])*float(i)/(BANDS-1)
		fractions.append(clampf(GEOM.volume_until(profile,y)/total,0.,1.))
	world.set_wall_geometry(id,fractions)
static func save_part(parts:Array,node:MeshInstance3D,which:int,original:Material):
	parts.append({"node":node,"slot":which,"original":original})
static func assign(part:Dictionary,which:Material):
	var o:MeshInstance3D=part["node"]
	if not is_instance_valid(o):return
	var slot=int(part["slot"])
	if slot<0:o.material_override=which
	else:o.set_surface_override_material(slot,which)
static func configure(m:ShaderMaterial,values:PackedFloat32Array,origin:Vector3,axis:Vector3,extent:float,uv=false):
	m.set_shader_parameter("temperatures",values)
	m.set_shader_parameter("origin",origin);m.set_shader_parameter("axis",axis.normalized());m.set_shader_parameter("extent",extent)
	m.set_shader_parameter("by_uv",uv)
static func vessel_parts(n:Dictionary)->Array:
	var parts=[]
	# Caps/plug are in contact with headspace. Keep their original material
	# recorded; diagnostic colors never replace controls after leaving the layer.
	if int(n["kind"])!=4:
		for key in ["cap","vent_base","vent"]:
			var mesh:MeshInstance3D=n[key];save_part(parts,mesh,-1,mesh.material_override)
	return parts
static func apply_vessel(n:Dictionary,world,id:int,on:bool):
	prepare_wall(n,world,id)
	if not on:
		if n.get("surface_active",false):
			for p in n["surface_parts"]:assign(p,p["original"])
			if n.has("surface_plate_part"):var p:Dictionary=n["surface_plate_part"];assign(p,p["original"])
			n["surface_active"]=false
			if n.has("surface_inner"):n["surface_inner"].hide()
		return
	if not n.has("surface_parts"):
		n["surface_parts"]=vessel_parts(n);n["surface_material"]=material()
		# Thermal pigment sits just behind the inner wall. The physical glass
		# is never replaced, so every ray traverses its wet/refraction material.
		var overlay=MeshInstance3D.new();overlay.material_override=n["surface_material"];overlay.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if int(n["kind"])==4:
			var inner=PackedVector2Array([Vector2(-1.12,.10),Vector2(-1.06,.16),Vector2(-.92,.246),Vector2(.92,.246),Vector2(1.06,.16),Vector2(1.12,.10)])
			overlay.mesh=LABWARE.lathe_path(inner,48);overlay.transform=n["pick_shell"].transform
		else:
			var inner=PackedVector2Array()
			for q in n["profile"]:inner.append(Vector2(q.x,maxf(.0005,q.y*.97-.003)))
			overlay.mesh=GEOM.lathe_static(inner,true,false)
			# Raise the bottom pigment slightly off the inner glass to avoid overlap.
			overlay.position.y=.006
		n["root"].add_child(overlay);overlay.set_meta("thermal_inner",true);n["surface_inner"]=overlay
		var board=n["heater"]
		if is_instance_valid(board.surface_plate):
			n["surface_plate_part"]={"node":board.surface_plate,"slot":-1,"original":board.surface_plate.material_override}
			n["surface_plate_material"]=material()
	var m:ShaderMaterial=n["surface_material"];var r:Node3D=n["root"]
	var condenser=int(n["kind"])==4
	var origin=r.global_position;var axis=r.global_basis.y;var extent=float(n["height"])
	if condenser:origin=r.to_global(Vector3(-1.375,0.,0.));axis=r.global_basis.x;extent=2.75*r.global_basis.x.length()
	var values:PackedFloat32Array=world.surface_wall(id)
	configure(m,values,origin,axis,extent)
	n["surface_inner"].show()
	if n.has("surface_plate_part"):
		configure(n["surface_plate_material"],constant_profile(world.surface_plate(id)),origin,axis,extent)
		n["surface_plate_part"]["node"].material_override=n["surface_plate_material"]
	if not n.get("surface_active",false):
		for p in n["surface_parts"]:assign(p,m)
		n["surface_active"]=true
static func apply_hose(n:Dictionary,world,index:int,on:bool):
	var tube:MeshInstance3D=n["tube"]
	if not on:
		if n.get("surface_active",false):
			for p in n["surface_parts"]:assign(p,p["original"])
			n["surface_inner"].hide();n["surface_active"]=false
		return
	if not n.has("surface_parts"):
		var parts=[]
		for k in ["a","b"]:var o:MeshInstance3D=n[k];save_part(parts,o,-1,o.material_override)
		for o in n["valve"]["root"].get_children():
			if o is MeshInstance3D:save_part(parts,o,-1,o.material_override)
		n["surface_parts"]=parts;n["surface_materials"]=[]
		for p in parts:n["surface_materials"].append(material())
		var overlay=MeshInstance3D.new();overlay.material_override=material();overlay.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tube.add_child(overlay);overlay.set_meta("thermal_inner",true);n["surface_inner"]=overlay
	var overlay:MeshInstance3D=n["surface_inner"]
	if n.get("surface_uv_mesh")!=tube.mesh:
		var pts:PackedVector3Array=tube.get_meta("hose_spine",PackedVector3Array())
		overlay.mesh=HOSE.tube(pts,PORT_GEOMETRY.HOSE_RADIUS*.70,20)
		var length_uv=1.
		if overlay.mesh.get_surface_count()>0:
			for uv in overlay.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:length_uv=maxf(length_uv,uv.y)
		n["surface_uv_mesh"]=tube.mesh;n["surface_uv_length"]=length_uv
	var values:PackedFloat32Array=world.surface_hose(index)
	var m:ShaderMaterial=overlay.material_override
	configure(m,values,Vector3.ZERO,Vector3.UP,1.,true);m.set_shader_parameter("uv_extent",float(n.get("surface_uv_length",1.)))
	overlay.visible=not tube.get_meta("hose_blocked",false)
	for i in n["surface_parts"].size():
		var pm:ShaderMaterial=n["surface_materials"][i]
		var t=constant_profile(values[0] if i==0 else (values[-1] if i==1 else (values[3]+values[4])*.5))
		configure(pm,t,Vector3.ZERO,Vector3.UP,1.)
		if not n.get("surface_active",false):assign(n["surface_parts"][i],pm)
	n["surface_active"]=true
# Use the interior lathe volume, not the external hose endpoint, for the
# level at which a normal side opening is wetted. The local area provides
# a reduced head gradient in the solver (fraction of capacity per metre).
static func contact(n:Dictionary,port:int)->Vector2:
	var profile:PackedVector2Array=n["profile"]
	var seat:Vector3=n["port_mounts"][port].seat
	var total=maxf(.000001,GEOM.volume_until(profile,profile[-1].x))
	var fraction=clampf(GEOM.volume_until(profile,seat.y)/total,0.,1.)
	var area=PI*pow(GEOM.radius_at(profile,seat.y),2.)
	return Vector2(fraction,maxf(.000001,area/total/METRES_PER_UNIT))
static func geometry(world,n:Dictionary,index:int,a:Dictionary,pa:int,b:Dictionary,pb:int):
	if pa>=2 and pb>=2 and int(a["kind"]) not in [4,5] and int(b["kind"]) not in [4,5]:
		var ca=contact(a,pa);var cb=contact(b,pb)
		world.set_link_port_geometry(index,ca.x,ca.y,cb.x,cb.y)
	var tube:MeshInstance3D=n["tube"]
	var pts:PackedVector3Array=tube.get_meta("hose_spine",PackedVector3Array())
	if pts.size()<2 or tube.get_meta("hose_blocked",false):world.set_link_geometry(index,0.,0.,false);return
	var length=0.
	for i in range(1,pts.size()):length+=pts[i].distance_to(pts[i-1])
	var head=pts[0].y-pts[-1].y;var ok=true
	var forward=int(a["kind"]) in [4,5] and pa==3
	var reverse=int(b["kind"]) in [4,5] and pb==3
	if forward or reverse:
		# Unprimed drain: no siphon assumption, no rising trap. Traverse in flow direction.
		var low=pts[0].y if forward else pts[-1].y
		for q in pts.size():
			var y=pts[q if forward else pts.size()-1-q].y
			if y>low+MONOTONIC_TOLERANCE:ok=false
			low=minf(low,y)
		var receiver=b if forward else a
		var liquid_surface:float=receiver["root"].to_global(Vector3(0.,float(receiver["level"]),0.)).y
		var src_y=pts[0].y if forward else pts[-1].y
		var dst_y=pts[-1].y if forward else pts[0].y
		var available=src_y-maxf(dst_y,liquid_surface)
		head=available if forward else -available
		ok=ok and available>0.
	world.set_link_geometry(index,length*METRES_PER_UNIT,head*METRES_PER_UNIT,ok)
