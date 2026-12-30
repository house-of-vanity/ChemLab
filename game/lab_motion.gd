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
## Fixed logarithmic scales by measured quantity. Never normalize by
## the fastest vessel: equal flux and units map to equal animation speeds.
## Swirl/turnover is a dimensionless estimate, not comparable to mmol/s.
const GAS_FLOOR=.00001
const LIQUID_FLOOR=.00003
const HEAT_FLOOR=.00001
const SPECIES_FLOOR=.000001
const SWIRL_FLOOR=.00001
static func log_strength(amount:float,floor:float,reference:float)->float:
	var x=absf(amount)
	if x<=floor:return 0.
	return clampf(log(x/floor)/log(reference/floor),0.,1.)
static func line_rate(strength:float)->float:
	return lerpf(.028,.24,pow(clampf(strength,0.,1.),1.30))
static func head_rate(strength:float)->float:
	return lerpf(.075,.57,pow(clampf(strength,0.,1.),1.35))
static func visual_dt_for(wall_dt:float,model_dt:float)->float:
	return clampf(model_dt,0.,maxf(wall_dt*1.25,0.))
static func opacity(relative:float)->float:
	return lerpf(.74,1.,clampf(relative,0.,1.))
## Shared cheap pattern phases and bounded fade. Keep a last direction
## for a vanishing marker. Only genuinely active transport creates it.
static func animate(sleeve:MeshInstance3D,amount:float,floor:float,reference:float,wall_dt:float,model_dt:float,axis:float=1.)->bool:
	var m:ShaderMaterial=sleeve.material_override
	var active=absf(amount)>floor
	var alpha=float(sleeve.get_meta("flow_alpha",0.))
	var strength=float(sleeve.get_meta("flow_strength",0.))
	var direction=float(sleeve.get_meta("flow_direction",1.))
	if active:
		strength=log_strength(amount,floor,reference)
		direction=signf(amount)*axis
		alpha=opacity(strength)
	elif wall_dt>0.:
		alpha*=exp(-wall_dt*15.)
	if alpha<.035:alpha=0.
	if alpha==0.:
		sleeve.set_meta("flow_alpha",0.)
		sleeve.hide()
		return false
	var line=float(sleeve.get_meta("line_phase",0.))
	var head=float(sleeve.get_meta("head_phase",0.))
	if active and model_dt>0.:
		# A visual rate cap prevents 60x playback from aliasing into a
		# stationary/reversed pattern; numerical transport is unchanged.
		var visible_dt=visual_dt_for(wall_dt,model_dt)
		line=fposmod(line+line_rate(strength)*visible_dt*direction,1.)
		head=fposmod(head+head_rate(strength)*visible_dt*direction,1.)
	sleeve.set_meta("line_phase",line);sleeve.set_meta("head_phase",head)
	sleeve.set_meta("flow_alpha",alpha);sleeve.set_meta("flow_strength",strength);sleeve.set_meta("flow_direction",direction)
	m.set_shader_parameter("phase",line);m.set_shader_parameter("head_phase",head)
	m.set_shader_parameter("direction",direction);m.set_shader_parameter("visibility",alpha)
	sleeve.show()
	return true
static func clear(sleeve:MeshInstance3D)->void:
	if not sleeve.visible and float(sleeve.get_meta("flow_alpha",-1.))==0.:return
	sleeve.set_meta("flow_alpha",0.)
	sleeve.material_override.set_shader_parameter("visibility",0.)
	sleeve.hide()
const HOSE=preload("res://lab_hose.gd")
const FLOW=preload("res://shaders/hose_flow.gdshader")
static func create_lanes(parent:Node3D)->Node3D:
	var root=Node3D.new();parent.add_child(root)
	for i in HEIGHTS.size():
		var lane=MeshInstance3D.new();lane.mesh=ArrayMesh.new()
		var m=ShaderMaterial.new();m.shader=FLOW;m.set_shader_parameter("flow_color",Color("f52238"));m.set_shader_parameter("pattern_count",1.);m.render_priority=4
		lane.material_override=m;lane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(lane)
	return root
static func build_arc(lane:MeshInstance3D,y:float,radius:float,index:int,outer_limit:float):
	if radius<.006:lane.mesh=ArrayMesh.new();return
	var a0=float(index)*TAU/3.;var span=1.55
	var width=minf(.048,minf(radius*.16,maxf(.001,(outer_limit-radius)*.38)))
	var points=PackedVector3Array()
	for j in 17:
		var a=a0+span*float(j)/16.
		points.append(Vector3(cos(a)*radius,y,sin(a)*radius))
	lane.mesh=HOSE.tube(points,width,8)
	lane.material_override.set_shader_parameter("path_uv_length",radius*span/(width*TAU))
