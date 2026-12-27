extends RefCounted
## Reduced visualization of the solver's dimensionless swirl/turnover modes.
## It is not a resolved velocity profile and deliberately reports no m/s.
const HEIGHTS=[.20,.50,.80]
const NAMES=["Low","Mid","Top"]
## Bottom-driven swirl weakens upward. A transfer-driven turnover-only impulse
## instead appears stronger toward its surface source. This is a declared
## visualization heuristic, not a local fluid velocity measurement.
static func activity(swirl:float,turnover:float,height:float)->float:
	var spin=clampf(swirl,0.,1.);var turn=clampf(turnover,0.,1.);var h=clampf(height,0.,1.)
	return maxf(spin*lerpf(1.,.28,h),turn*lerpf(.26,.80,h)*(1.-spin))
static func profile(swirl:float,turnover:float)->PackedFloat32Array:
	var out=PackedFloat32Array()
	for h in HEIGHTS:out.append(activity(swirl,turnover,h))
	return out
## Arc points run +X toward +Z, corresponding to NEGATIVE Godot Y rotation.
## Both the rotor and liquid arrows use this same convention.
static func angle_step(relative:float,dt:float,scale:float=3.0)->float:
	return -clampf(relative,0.,1.)*maxf(0.,dt)*scale
## Smooth fade to exactly zero; no cutoff while arrows are visibly opaque.
static func opacity(relative:float)->float:
	var x=clampf(relative,0.,1.);var u=clampf(x/.025,0.,1.)
	return .95*pow(x,.38)*u*u*(3.-2.*u)
static func create_lanes(parent:Node3D)->Node3D:
	var root=Node3D.new();parent.add_child(root)
	for i in HEIGHTS.size():
		var lane=MeshInstance3D.new();lane.mesh=ImmediateMesh.new()
		var m=StandardMaterial3D.new();m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.cull_mode=BaseMaterial3D.CULL_DISABLED
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.albedo_color=Color(1.,.13,.16,0.);m.disable_receive_shadows=true;m.render_priority=2
		lane.material_override=m;lane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(lane)
	return root
static func build_arc(lane:MeshInstance3D,y:float,radius:float,index:int,outer_limit:float):
	var mesh:ImmediateMesh=lane.mesh;mesh.clear_surfaces()
	if radius<.006:return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0=float(index)*TAU/3.;var span=1.30
	var width=minf(.025,minf(radius*.10,maxf(.001,(outer_limit-radius)*.22)))
	for j in 18:
		var a=a0+span*float(j)/18.;var b=a0+span*float(j+1)/18.
		var inner=radius-width;var outer=radius+width
		var a1=Vector3(cos(a)*inner,y,sin(a)*inner);var a2=Vector3(cos(a)*outer,y,sin(a)*outer)
		var b1=Vector3(cos(b)*inner,y,sin(b)*inner);var b2=Vector3(cos(b)*outer,y,sin(b)*outer)
		for v in [a1,a2,b1,b1,a2,b2]:mesh.surface_add_vertex(v)
	var at=a0+span;var tip=at+.26
	mesh.surface_add_vertex(Vector3(cos(at)*(radius-width*3.4),y,sin(at)*(radius-width*3.4)))
	mesh.surface_add_vertex(Vector3(cos(at)*(radius+width*3.4),y,sin(at)*(radius+width*3.4)))
	mesh.surface_add_vertex(Vector3(cos(tip)*radius,y,sin(tip)*radius))
	mesh.surface_end()
