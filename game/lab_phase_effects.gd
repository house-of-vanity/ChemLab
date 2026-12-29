extends Node3D
## Display-only phase cues. No simulated gas or liquid is created by the effect.
## Pure vapor is transparent: mist depicts a subtle illustrative aerosol cue,
## not an independently calculated droplet field or a quantitative density map.
const TUBE_CONTENT=preload("res://lab_tube_content.gd")
const GEOM=preload("res://vessel_geometry.gd")
const ASSETS=preload("res://lab_assets.gd")
const SHADER=preload("res://shaders/lab_phase_particles.gdshader")
var bubbles:MultiMeshInstance3D
var mist:MultiMeshInstance3D
var bm:ShaderMaterial
var mm:ShaderMaterial
var liquid_mat:ShaderMaterial
var glass_mat:ShaderMaterial
var clock=0.
var surface_micro=0.
var strength=0.
var haze=0.
var wet=0.
var wet_target=0.
var runoff_target=0.
var runoff=0.
var shown=false
var last_wet=-1.
var mobile=false
var rt_enabled=false
var rt_bubbles:MultiMeshInstance3D
var rt_domes:MultiMeshInstance3D
var ripples:MultiMeshInstance3D
var rm:ShaderMaterial
var profile:PackedVector2Array
var fill_lo=0.
var fill_level=0.
var vortex_rim=0.
var vortex_depth=0.
var vortex_radius=1.
var spin_target=0.
var spin_mid=0.
var spin_surface=0.
var rt_tick=0.
var bubble_target=0.
var bubble_clock=0.
var bubble_rate=.24
var bubble_count=0
var bubble_angles=PackedFloat32Array()
var bubble_angular_speed=PackedFloat32Array()
var bubble_rise_speed=PackedFloat32Array()
var bubble_cycles=PackedFloat32Array() # independent per-particle age
var bubble_birth_strength=PackedFloat32Array()
var bubble_alive=0
var spawn_credit=0.
var flow_dt=0.
var liquid_viscosity=-1.
var viscosity_target=1.
var viscosity_slip=1.
var bubble_size=1.
# Reduced terminal-rise approximation: inertial + viscous drag balance,
# normalized against 1 mPa s for a nominal 1 mm bubble. Display dimensions
# are not calibrated and the actual chemistry/phase amounts are unchanged.
static func rise_factor(mu:float, relative_size:float=1.)->float:
	if mu<=0.:return 1.
	var diameter=.001*clampf(relative_size,.55,1.45)
	var b=24.*mu/(1000.*diameter);var c=4.*9.81*diameter/3.
	var v=2.*c/(b+sqrt(b*b+4.*.44*c))
	var ref=2.*c/(.024+sqrt(.024*.024+4.*.44*c))
	return clampf(v/ref,.055,1.30)

# Visual advection, not a second chemistry solver. Rankine-like angular
# profile: solid-body rotation in the core, declining angular speed outside.
# The upward slip remains the existing buoyancy-driven bubble lifetime.
static func angular_velocity(relative_radius:float,local_spin:float)->float:
	var rc=.42
	return 5.2*clampf(local_spin,0.,1.)*minf(1.,rc*rc/maxf(.001,relative_radius*relative_radius))

func bubble_spin(height:float)->float:
	return lerpf(spin_target,spin_mid,height*2.) if height<.5 else lerpf(spin_mid,spin_surface*.82,(height-.5)*2.)

func advance_bubble_flow(step:float):
	if bubbles==null:return
	var count=bubble_angles.size()
	var cap=mini(count,24) if rt_enabled else count
	var desired=clampi(ceili(bubble_target*cap),0,cap) if bubble_target>.015 else 0
	var active=0
	# Finish all existing lifetimes, even if the physical source has stopped.
	for i in count:
		if bubble_cycles[i]>=1.:continue
		var variation=fposmod(float(i+1)*.56984,1.)
		var size=lerpf(.70,1.25,variation)
		var rise=lerpf(.19,.62,bubble_birth_strength[i])*rise_factor(liquid_viscosity,size)
		bubble_rise_speed[i]=lerpf(bubble_rise_speed[i],rise,1.-exp(-step/.18))
		bubble_cycles[i]=minf(1.,bubble_cycles[i]+step*bubble_rise_speed[i])
		if bubble_cycles[i]<1.:active+=1
	# Bounded spawn credit keeps starts asynchronous and avoids a whole batch
	# appearing at once when heating begins. No births while below threshold.
	spawn_credit=minf(5.,spawn_credit+step*float(desired)*maxf(.14,bubble_rate)*1.7) if desired>active else 0.
	for i in cap:
		if desired<=active or spawn_credit<1.:break
		if bubble_cycles[i]<1.:continue
		bubble_cycles[i]=0.;bubble_birth_strength[i]=maxf(.03,bubble_target);bubble_angles[i]=fposmod(float(i+1)*.381966,1.)*TAU
		bubble_angular_speed[i]=0.;bubble_rise_speed[i]=0.
		spawn_credit-=1.;active+=1
	bubble_alive=active
	for i in count:
		var k=float(i+1);var seed=fposmod(k*.618034,1.);var age=bubble_cycles[i]
		if age<1.:
			var h=smoothstep(0.,.78,minf(age,.78))
			var target=angular_velocity(lerpf(.15,.80,seed),bubble_spin(h))
			bubble_angular_speed[i]=lerpf(bubble_angular_speed[i],target,1.-exp(-step/.24))
			bubble_angles[i]=fposmod(bubble_angles[i]+step*bubble_angular_speed[i],TAU)
		var custom=Color(seed,bubble_angles[i]/TAU,age,bubble_birth_strength[i])
		bubbles.multimesh.set_instance_custom_data(i,custom);ripples.multimesh.set_instance_custom_data(i,custom)
	update_particle_visibility()

func update_particle_visibility():
	if bubbles==null:return
	var alive_count=bubble_angles.size() if bubble_alive>0 else 0
	bubbles.multimesh.visible_instance_count=alive_count;bubbles.visible=not rt_enabled and alive_count>0
	ripples.multimesh.visible_instance_count=mini(alive_count,24) if rt_enabled else alive_count;ripples.visible=alive_count>0


func build(profile:PackedVector2Array,kind:int,fluid:ShaderMaterial,glass:ShaderMaterial):
	self.profile=profile;liquid_mat=fluid;glass_mat=glass;mobile=OS.has_feature("web") or OS.has_feature("mobile")
	if kind==4:return
	var lo=profile[0].x;var hi=profile[-1].x;var r=0.
	for p in profile:r=maxf(r,p.y)
	var image=Image.create(128,1,false,Image.FORMAT_R8)
	for i in 128:image.set_pixel(i,0,Color(GEOM.radius_at(profile,lerpf(lo,hi,float(i)/127.))/maxf(.001,r),0.,0.))
	var tex=ImageTexture.create_from_image(image)
	bm=material(tex,lo,hi,r,false);mm=material(tex,lo,hi,r,true)
	bubbles=instances(ASSETS.sphere(.5,16 if not mobile else 10,10 if not mobile else 6),24 if mobile else 48,bm,r,lo,hi)
	rm=material(tex,lo,hi,r,false);rm.set_shader_parameter("ring_mode",true)
	var ring_mesh=QuadMesh.new();ring_mesh.size=Vector2.ONE;ring_mesh.orientation=PlaneMesh.FACE_Y
	ripples=instances(ring_mesh,24 if mobile else 48,rm,r,lo,hi)
	bubble_angular_speed.resize(bubbles.multimesh.instance_count);bubble_rise_speed.resize(bubbles.multimesh.instance_count)
	bubble_angles.resize(bubbles.multimesh.instance_count);bubble_cycles.resize(bubbles.multimesh.instance_count);bubble_birth_strength.resize(bubbles.multimesh.instance_count)
	for i in bubble_angles.size():
		bubble_angles[i]=fposmod(float(i+1)*.381966,1.)*TAU;bubble_cycles[i]=1.;bubble_birth_strength[i]=0.
	if not mobile:
		var air=StandardMaterial3D.new();air.albedo_color=Color(.99,1.,1.,.04);air.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;air.roughness=.035;air.set_meta("rt_bubble",true)
		var cap=air.duplicate() as StandardMaterial3D;cap.set_meta("rt_bubble_dome",true)
		var dome=SphereMesh.new();dome.radius=.5;dome.height=.5;dome.radial_segments=16;dome.rings=8;dome.is_hemisphere=true
		rt_bubbles=ray_batch(ASSETS.sphere(.5,16,8),air,24)
		rt_domes=ray_batch(dome,cap,24)
	var quad=QuadMesh.new();quad.size=Vector2.ONE
	mist=instances(quad,6 if mobile else 12,mm,r,lo,hi)

func ray_batch(mesh:Mesh,m:Material,count:int)->MultiMeshInstance3D:
	var node=MultiMeshInstance3D.new();var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=mesh;batch.instance_count=count;batch.visible_instance_count=0
	node.multimesh=batch;node.material_override=m;node.layers=0;add_child(node);node.hide();return node

func set_rt_enabled(on:bool):
	if rt_enabled==on:return
	rt_enabled=on
	if bubbles!=null:update_particle_visibility()
	if rt_bubbles!=null:
		if on:update_ray_bubbles()
		else:rt_bubbles.hide();rt_domes.hide();rt_bubbles.multimesh.visible_instance_count=0;rt_domes.multimesh.visible_instance_count=0

func update_ray_bubbles():
	if rt_bubbles==null:return
	var a=rt_bubbles.multimesh;var b=rt_domes.multimesh;var ca=0;var cb=0
	if not rt_enabled or bubble_alive==0 or fill_level-fill_lo<.025:
		a.visible_instance_count=0;b.visible_instance_count=0;rt_bubbles.hide();rt_domes.hide();return
	var count=mini(24,bubble_cycles.size())
	var depth=fill_level-fill_lo;var top_r=GEOM.radius_at(profile,fill_level)
	for i in count:
		var k=float(i+1);var seed=fposmod(k*.618034,1.);var angle=bubble_angles[i]
		var variation=fposmod(k*.56984,1.)
		var t=bubble_cycles[i]
		if t>=.94:continue
		var diam=minf(minf(top_r*.39,depth*.23),lerpf(.032,.125,bubble_birth_strength[i])*bubble_size)*lerpf(.7,1.25,variation)*lerpf(.64,1.14,minf(t/.78,1.))
		if diam<.005:continue
		var y=lerpf(fill_lo+diam*.6,fill_level-diam*.52,smoothstep(0.,.78,t))
		var space=maxf(0.,minf(GEOM.radius_at(profile,y-diam*.55),GEOM.radius_at(profile,y+diam*.55))-diam*.65-.015)
		var surface_space=maxf(0.,top_r-diam*.9-.02)
		var rad=lerpf(space,surface_space,smoothstep(.62,.80,t))*lerpf(.15,.80,seed)
		var p=Vector3(cos(angle)*rad,y,sin(angle)*rad)
		var local_surface=vortex_rim-vortex_depth+vortex_depth*pow(clampf(rad/maxf(.001,vortex_radius),0.,1.),2.) if vortex_depth>.0001 else fill_level
		p.y+=smoothstep(.35,.78,t)*(local_surface-fill_level)
		if t<.78:
			var sz=diam*smoothstep(0.,.08,t);var flat=lerpf(1.,.76,smoothstep(.55,1.,variation)*clampf(viscosity_slip,0.,1.))
			a.set_instance_transform(ca,Transform3D(Basis.from_scale(Vector3(sz/sqrt(flat),sz*flat,sz/sqrt(flat))),p));ca+=1
		elif t<.94:
			var age=(t-.78)/.16;var sz=diam*lerpf(1.,1.22,age)*(1.-smoothstep(.82,1.,age))
			p.y=local_surface-.001
			b.set_instance_transform(cb,Transform3D(Basis.from_scale(Vector3(sz,sz*.72,sz)),p));cb+=1
	a.visible_instance_count=ca;b.visible_instance_count=cb;rt_bubbles.visible=ca>0;rt_domes.visible=cb>0

func material(tex:Texture2D,lo:float,hi:float,r:float,cloud:bool)->ShaderMaterial:
	var m=ShaderMaterial.new();m.shader=SHADER;m.render_priority=2
	m.set_shader_parameter("profile_tex",tex);m.set_shader_parameter("profile_bottom",lo);m.set_shader_parameter("profile_top",hi);m.set_shader_parameter("radius_scale",r);m.set_shader_parameter("mist_mode",cloud)
	return m

func instances(mesh:Mesh,count:int,mat:ShaderMaterial,r:float,lo:float,hi:float)->MultiMeshInstance3D:
	var node=MultiMeshInstance3D.new();var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_custom_data=true;batch.mesh=mesh;batch.instance_count=count
	for i in count:
		var k=float(i+1);batch.set_instance_transform(i,Transform3D.IDENTITY);batch.set_instance_custom_data(i,Color(fposmod(k*.618034,1.),fposmod(k*.381966,1.),fposmod(k*.754878,1.),fposmod(k*.56984,1.)))
	batch.visible_instance_count=0;node.multimesh=batch;node.material_override=mat;node.custom_aabb=AABB(Vector3(-r,lo,-r),Vector3(2.*r,hi-lo,2.*r));node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node);node.hide();return node

static func cues(d:Dictionary)->Vector3:
	var q=d.get("amounts",[]);var keys=d.get("keys",[]);var phases=d.get("phases",[])
	var water_gas=0.
	for i in mini(keys.size(),mini(q.size(),phases.size())):
		if keys[i]=="Water" and phases[i]==2:water_gas+=float(q[i])
	var t=clampf(float(d.get("temperature",25.)),5.,95.)
	var headspace=maxf(1.,float(d.get("capacity",1.))-float(d.get("volume",0.)))
	var vapour_pressure=water_gas*8.314462618*(t+273.15)/headspace
	# Vapor generation and the nucleate-boiling gate come from the Rust solver.
	var exchange=float(d.get("condensing",0.))
	var bubbling=clampf(float(d.get("boiling_visual",0.)),0.,1.)
	var cloud=smoothstep(3.,48.,vapour_pressure)*.80
	var condensation=1.-exp(-maxf(0.,exchange)/.035)
	cloud=clampf(maxf(cloud,condensation*.6),0.,1.) if water_gas>.0001 else 0.
	return Vector3(bubbling,cloud,condensation)

# Dew-point vs measured eight-band wall temperatures, reduced to three
# control points for rendering. The chemistry solver owns phase exchange.
func cold_profile(d:Dictionary,wall:PackedFloat32Array)->Vector3:
	if wall.size()<3:return Vector3(.65,.65,.65)
	var water_gas=0.
	var keys=d.get("keys",[]);var amounts=d.get("amounts",[]);var phases=d.get("phases",[])
	for i in mini(keys.size(),mini(amounts.size(),phases.size())):
		if keys[i]=="Water" and phases[i]==2:water_gas+=float(amounts[i])
	var pressure=water_gas*8.314462618*(clampf(float(d.get("temperature",25.)),5.,95.)+273.15)/maxf(1.,float(d.get("capacity",1.))-float(d.get("volume",0.)))
	var dew=1730.63/maxf(.1,8.07131-log(maxf(.00001,pressure)/.133322)/log(10.))-233.426
	var floor_strength=.43 if float(d.get("condensing",0.))>.00001 else .05
	return Vector3(lerpf(floor_strength,1.,smoothstep(-2.,18.,dew-wall[0])),lerpf(floor_strength,1.,smoothstep(-2.,18.,dew-wall[wall.size()/2])),lerpf(floor_strength,1.,smoothstep(-2.,18.,dew-wall[-1])))

func refresh(d:Dictionary,lo:float,level:float,hi:float,enabled:bool,kind:int,wall:PackedFloat32Array=PackedFloat32Array(),wall_only=false,wetting:Dictionary={}):
	var c=cues(d);shown=enabled;fill_lo=lo;fill_level=level;var previous_target=bubble_target
	glass_mat.set_shader_parameter("bulk_floor",lo)
	bubble_target=c.x if enabled and not wall_only and level-lo>.025 and bubbles!=null else 0.
	if bubble_target>.65 and previous_target<.20:spawn_credit=maxf(spawn_credit,5.)
	haze=c.y if enabled and hi-level>.06 else 0.
	# Warm moist headspace can leave a film before net bulk condensation turns positive.
	wet_target=maxf(c.z,c.y*.66) if enabled else 0.
	runoff_target=TUBE_CONTENT.flow_activity(float(d.get("condensing_ml_s",0.))) if enabled else 0.
	glass_mat.set_meta("rt_haze",haze)
	var cold=cold_profile(d,wall)
	# At equilibrium, existing deposited moisture continues to drain. The
	# cold-wall cue is only a visual film model, not an extra phase exchange.
	runoff_target=maxf(runoff_target,c.y*maxf(cold.x,maxf(cold.y,cold.z))*.64) if enabled else 0.
	glass_mat.set_shader_parameter("wet_cold",cold)
	glass_mat.set_shader_parameter("wet_extent",2.75 if kind==4 else maxf(.1,hi))
	spin_target=clampf(float(d.get("swirl",0.)),0.,1.) if enabled else 0.
	liquid_viscosity=float(d.get("liquid_viscosity_pa_s",-1.))
	viscosity_target=rise_factor(liquid_viscosity)
	# Illustrative capillary ripple driven by the existing liquid viscosity.
	# Tiny normal movement (ambient vibration), not circulation or new mass.
	var mobility=clampf(pow(.001/maxf(.0001,liquid_viscosity),.2),.12,1.25) if liquid_viscosity>0. else .45
	var surface_radius=maxf(.01,GEOM.radius_at(profile,level)) if not profile.is_empty() else .5
	var sigma=maxf(.001,float(wetting.get("surface_tension_n_m",.072)))
	var density=maxf(1.,float(wetting.get("density_kg_m3",997.)))
	var lc_scene=maxf(.0001,float(wetting.get("length_scene",.028)))
	var scene_to_m=float(wetting.get("capillary_length_m",.0027))/lc_scene
	# Capillary-gravity dispersion: omega²=(g*k+sigma/rho*k³)*tanh(k*h).
	# The visual clock is deliberately slowed/capped to avoid aliased flicker.
	# Pinned-contact-line, low-amplitude approximation; not a new CFD field.
	var wavelength=clampf(surface_radius*scene_to_m*.45,.004,.025)
	var k=TAU/wavelength
	var depth_m=maxf(.00001,(level-lo)*scene_to_m)
	var omega=sqrt((9.80665*k+sigma/density*k*k*k)*tanh(k*depth_m))
	var frequency=clampf(omega*.018,.8,3.8)
	var edge=clampf(2.*lc_scene/surface_radius,.09,.38)
	surface_micro=.024*mobility*clampf(sqrt(.072/sigma),.55,1.35) if enabled and not wall_only and kind not in [4,5] and level-lo>.00005 else 0.
	liquid_mat.set_shader_parameter("surface_micro",surface_micro)
	liquid_mat.set_shader_parameter("surface_micro_frequency",frequency)
	liquid_mat.set_shader_parameter("surface_micro_edge",edge)
	if bubbles!=null:
		configure(bubbles,bm,lo,level,strength)
		configure(ripples,rm,lo,level,strength)
		update_particle_visibility()
		configure(mist,mm,level,hi,haze)
	liquid_mat.set_shader_parameter("boil_strength",strength)
	if not enabled:
		wet=0.;wet_target=0.;runoff=0.;runoff_target=0.;glass_mat.set_shader_parameter("condensation",0.);glass_mat.set_shader_parameter("wet_runoff",0.);last_wet=0.
	if kind==4:glass_mat.set_shader_parameter("condensation_floor",-100.)
	else:glass_mat.set_shader_parameter("condensation_floor",global_position.y+level)

func configure(node:MultiMeshInstance3D,mat:ShaderMaterial,lo:float,hi:float,value:float):
	var count=0 if value<.015 else clampi(int(ceil(value*node.multimesh.instance_count)),1,node.multimesh.instance_count)
	if node==bubbles or node==ripples:
		mat.set_shader_parameter("phase_bottom",lo);mat.set_shader_parameter("phase_top",hi);mat.set_shader_parameter("activity",value)
		return
	node.visible=count>0;node.multimesh.visible_instance_count=count
	if count==0:return
	mat.set_shader_parameter("phase_bottom",lo);mat.set_shader_parameter("phase_top",hi);mat.set_shader_parameter("activity",value)

func tick(dt:float,paused:bool,rate:float):
	if not shown:return
	if not paused:
		# Two cascaded relaxation stages transmit rotor momentum upward.
		var step=minf(dt*1.25,dt*maxf(.20,rate))
		spin_mid=lerpf(spin_mid,spin_target,1.-exp(-step/0.55))
		spin_surface=lerpf(spin_surface,spin_mid,1.-exp(-step/1.35))
		liquid_mat.set_meta("rt_swirl",spin_surface*.78)
		liquid_mat.set_shader_parameter("surface_swirl",spin_surface*.78)
		liquid_mat.set_shader_parameter("bulk_swirl",spin_mid)
		glass_mat.set_shader_parameter("bulk_swirl",spin_mid)
		strength=lerpf(strength,bubble_target,1.-exp(-step/0.70))
		viscosity_slip=lerpf(viscosity_slip,viscosity_target,1.-exp(-step/.55))
		bubble_size=lerpf(bubble_size,1.+.32*(1.-clampf(viscosity_slip,0.,1.)),1.-exp(-step/.6))
		bubble_rate=lerpf(bubble_rate,lerpf(.19,.62,strength)*viscosity_slip,1.-exp(-step/.7))
		bubble_clock+=step*bubble_rate
		flow_dt+=step
		liquid_mat.set_shader_parameter("boil_strength",strength)
		glass_mat.set_shader_parameter("bulk_boil",strength)
		if bubbles!=null:
			configure(bubbles,bm,fill_lo,fill_level,strength)
			configure(ripples,rm,fill_lo,fill_level,strength)
			bm.set_shader_parameter("cycle_clock",bubble_clock);rm.set_shader_parameter("cycle_clock",bubble_clock)
			bm.set_shader_parameter("bubble_size_factor",bubble_size);rm.set_shader_parameter("bubble_size_factor",bubble_size)
			bm.set_shader_parameter("deform_factor",clampf(viscosity_slip,0.,1.))
			for mat in [bm,rm]:
				mat.set_shader_parameter("vortex_depth",vortex_depth);mat.set_shader_parameter("vortex_rim",vortex_rim);mat.set_shader_parameter("vortex_radius",vortex_radius)
	rt_tick+=dt
	if rt_tick>=.0167:
		rt_tick=0.
		if not paused and (bubble_target>.015 or bubble_alive>0):advance_bubble_flow(flow_dt)
		flow_dt=0.;update_ray_bubbles()
	if wet_target>.001 or wet>.001 or runoff>.001:
		if not paused:
			runoff=lerpf(runoff,runoff_target,1.-exp(-dt*(1.9 if runoff_target>runoff else .55)))
			glass_mat.set_shader_parameter("wet_runoff",runoff)
		if not paused:wet=lerpf(wet,wet_target,1.-exp(-dt*(2.5 if wet_target>wet else .8)))
		if absf(wet-last_wet)>.003 or (wet<.002 and last_wet!=0.):
			last_wet=wet if wet>=.002 else 0.;glass_mat.set_shader_parameter("condensation",last_wet)
	if paused or (surface_micro<.001 and bubble_alive==0 and strength<.015 and haze<.015 and wet<.002 and float(liquid_mat.get_meta("rt_swirl",0.))<.015):return
	clock+=minf(dt*1.25,dt*maxf(.20,rate))
	if bubble_alive>0 and bm!=null:bm.set_shader_parameter("effect_clock",clock)
	liquid_mat.set_shader_parameter("effect_clock",clock)
	glass_mat.set_shader_parameter("bulk_clock",clock)
	if haze>=.015 and mm!=null:mm.set_shader_parameter("effect_clock",clock)
	if wet>=.002:glass_mat.set_shader_parameter("effect_clock",clock)
