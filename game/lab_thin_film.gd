extends RefCounted
## Physical mean optical thickness from accepted liquid volume / actual area.
## The band perturbations are display-only thickness redistribution.
static func parameters(d:Dictionary,profile:PackedVector2Array,y:float,mode:int)->Vector4:
	var f:Dictionary=d.get("surface_film",{})
	if f.is_empty() or mode not in [0,5] or profile.size()<2:return Vector4.ZERO
	var unit=pow(maxf(.000001,float(d.get("capacity",0.))*1e-6)/maxf(1e-8,preload("res://vessel_geometry.gd").volume_until(profile,profile[-1].x)),1./3.)
	var radius=preload("res://vessel_geometry.gd").radius_at(profile,y)*unit
	var mean=float(f.ml)*1e3/maxf(.0000001,PI*radius*radius) # ml -> m3 -> nm
	# Too much oil gives a bulk layer without visible coherent optical bands.
	var visibility=smoothstep(5.,30.,mean)*(1.-smoothstep(1000.,2500.,mean))
	if visibility<.001:return Vector4.ZERO
	return Vector4(mean,float(f.ior),float(f.substrate_ior),clampf(float(f.get("coherence",1.)),0.,1.))
static func animate(n:Dictionary,dt:float,paused:bool):
	var target:Vector4=n.get("thin_film_target",Vector4.ZERO)
	var before:Vector4=n.get("thin_film_state",Vector4.ZERO)
	if target.x<=0. and before.w<=0.:return
	if paused:return
	var state=target
	if target.x>0.:
		# Display-only capillary front, first appears after accepted dose; no
		# chemical mass is moved here. Coverage grows continuously to the wall.
		state.w=lerpf(before.w,target.w,1.-exp(-dt*2.7))
		if before.w<.001 and target.w>.03:state.w=.025
		if state.w>.998:state.w=1.
	else:
		state=Vector4.ZERO
	var old_angle=float(n.get("thin_film_angle",0.))
	var angle=fposmod(old_angle+dt*float(n.get("thin_film_swirl",0.))*1.4,TAU)
	if state.is_equal_approx(before) and absf(angle-old_angle)<.00001:return
	n["thin_film_angle"]=angle
	n["thin_film_state"]=state
	apply(n.fluid_mat,state,angle)
	if n.has("layered_visual"):n["layered_visual"].apply_surface_film(state,angle)
static func apply(mat:ShaderMaterial,state:Vector4,angle:float=0.):
	mat.set_shader_parameter("thin_film",state)
	mat.set_shader_parameter("thin_film_angle",angle)
	if state.w>.001:mat.set_meta("rt_thin_film",state);mat.set_meta("rt_film_angle",angle)
	elif mat.has_meta("rt_thin_film"):mat.remove_meta("rt_thin_film")
