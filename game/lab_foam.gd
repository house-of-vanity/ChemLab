extends Node3D
## Reduced optical foam phase, driven by accepted solver gas transfers.
## No new chemical matter, heat, pressure, or actual flow is manufactured.
const PT_RENDER_STATE=preload("res://lab_pt_atlas.gd")
const GEOM=preload("res://vessel_geometry.gd")
const CAP=preload("res://shaders/lab_bubble_cap.gdshader")
const BODY_SHADER=preload("res://shaders/lab_foam.gdshader")
const WALL_COUNT=128
const TOP_COUNT=64
const CAPILLARY=preload("res://lab_capillary_contacts.gd")
var top_contacts=CAPILLARY.new()
var top_positions=PackedVector2Array()
var top_diameters=PackedFloat32Array()
var top_targets=PackedFloat32Array()
var top_ages=PackedFloat32Array()
var top_lifetimes=PackedFloat32Array()
var top_cooldown=PackedFloat32Array()
var top_states=PackedByteArray()
var top_generations=PackedInt32Array()
var top_last_clock=0.
var top_births=0
var top_pops=0
var top_merges=0
var profile:PackedVector2Array
var profile_prefix:PackedFloat32Array
var body:MeshInstance3D
var domes:MultiMeshInstance3D
var contact_rims:MultiMeshInstance3D
var rim_mat:StandardMaterial3D
var base_mat:StandardMaterial3D
var raster_body_mat:ShaderMaterial
var native_body_mat:ShaderMaterial
var native_dense_mat:ShaderMaterial
var native_clear_body=false
var ray_mat:StandardMaterial3D
var raster_mat:ShaderMaterial
var capacity=350.
var liquid_ml=0.
var bottom=0.
var level=0.
var rim=0.
var hi=0.
var clock=0.
var gas_rate=0.
var film=0.
var mu=.001
var sigma=.072
var wetting=.5
var tint=Color(.96,.97,.94)
var ior=1.333
var held_ml=0.
var liquid_fraction=.16
var optical_clear=0.
var optical_initialized=false
var coverage=0.
var top=0.
var cell=.045
var last_mesh=Vector2(-1.,-1.)
var last_cell=-1.
var last_lower_meniscus=0.
var timer=0.
var active=false
var rt=false
var mobile=false
var web_dt=0.
var last_ior=-1.
var full_profile=0.
var target_top=0.
var display_bottom=0.
var display_initialized=false
var mesh_updates=0
var boundary_offsets=PackedFloat32Array([0.,0.,0.,0.,0.,0.])
var boundary_target=PackedFloat32Array([0.,0.,0.,0.,0.,0.])
var boundary_active=false
var solve_timer=.16
var dose_center=Vector2.ZERO
var dose_intensity=0.
var dose_radius=.1
# RTX alone replaces fine dense-cell geometry with the existing analytic
# shell. The sparse collar and actual liquid-surface bubble state stay real.
var procedural_enabled=true
var procedural_mix=0.
var previous_proc_mesh=false
var explicit_caps=0
var explicit_rims=0
var cap_sync_usec=0
var fast_cap_bucket=-1
var fast_cap_offset=0.
var cap_bulk=PackedFloat32Array()
var rim_bulk=PackedFloat32Array()

# The cap boundary uses six evolving optical samples; the underlying gas
# holdup and liquid inventory are not changed by display interpolation.
static func approach(value:float,target:float,dt:float,tau:float)->float:
	return lerpf(value,target,1.-exp(-maxf(0.,dt)/maxf(.001,tau)))
static func clear_film(mu:float,tint:Color,wet:float,film:float)->float:
	var chroma=maxf(tint.r,maxf(tint.g,tint.b))-minf(tint.r,minf(tint.g,tint.b))
	var clear_retention=smoothstep(.0018,.018,mu)*(1.-smoothstep(.08,.32,chroma))*film
	# A drained stable, neutral viscous film remains a dielectric film, not
	# an opaque solid. Wetness modulates rather than gates its transmission.
	return clear_retention*(.30+.70*smoothstep(.04,.18,wet))
static func optical_state(clear:float,wet:float,liquid_ior:float)->Vector4:
	# Mirrors the optical envelope mapping in RT closest-hit. All channels
	# vary continuously and IOR never crosses a shader/material category.
	var c=clampf(clear,0.,1.)
	return Vector4(maxf(1.018,1.+clampf(liquid_ior-1.,.02,1.5)*clampf(wet,.08,.24)),lerpf(.88,.12,c),lerpf(3.2,.22,c),lerpf(.88-.24*clampf(wet/.24,0.,1.),.08,c))
func vapor_floor()->float:
	return maxf(level,top) if boundary_active else level
func liquid_footprint_at(pos:Vector2,surface_y:float,bubble_radius:float=0.)->float:
	# Same annular filling relation as the foam top pool (r/R squared).
	# Dense raised foam is continuous across its shell; sparse foam only
	# occupies its advancing wet rim. A dose indentation is not a hole.
	if not active or coverage<.015 or profile.size()<2:return 0.
	# Dense raised foam masks every ordinary liquid cap, fast path.
	if body!=null and body.visible and coverage>.96 and top>surface_y+.004:return 1.
	var radius=maxf(.012,GEOM.radius_at_cached(profile,profile_prefix,maxf(rim,surface_y)))
	var radial=pos.length()
	var inner=sqrt(maxf(0.,1.-coverage))*radius
	var band=clampf(cell*.45+maxf(0.,bubble_radius)*.4,.008,.07)
	var collar=smoothstep(inner-band,inner+band,radial)*smoothstep(.025,.18,coverage)
	var dense=smoothstep(.72,.96,coverage)*smoothstep(.003,maxf(.012,cell*.65),top-surface_y)
	# The interior of a generated full-height foam column is never a
	# second free liquid surface, even when its visual optical shell is
	# partly translucent.
	return clampf(maxf(collar,dense),0.,1.)

func boundary_at(angle:float)->float:
	var u=fposmod(angle,TAU)*6./TAU
	var i=floori(u)
	return vapor_floor()+lerpf(boundary_offsets[i],boundary_offsets[(i+1)%6],fposmod(u,1.))
func mark_boundary(angle:float,y:float):
	if not boundary_active:return
	var i=posmod(roundi(fposmod(angle,TAU)*6./TAU),6)
	boundary_target[i]=maxf(boundary_target[i],clampf(y-vapor_floor(),0.,.112))

static func hash01(i:int,salt:int)->float:
	return fposmod(sin(float(i)*127.1+float(salt)*311.7)*43758.5453,1.)
static func relaxation(value:float,source:float,tau:float,dt:float)->float:
	var e=exp(-maxf(0.,dt)/maxf(.001,tau))
	return value*e+source*tau*(1.-e)
static func foam_tint(source:Color,wet:float)->Color:
	# Bubble films transmit the parent liquid colour; repeated gas-liquid
	# interfaces desaturate it. White/neutral is the unknown optical fallback.
	var white=Color(.96,.97,.94)
	var saturation=lerpf(.18,.62,clampf(wet/.24,0.,1.))
	return white.lerp(Color(source.r,source.g,source.b),saturation)
static func keep_procedural_cap(i:int,salt:int,clear:float,meniscus:bool)->bool:
	# Stable IDs preferentially preserve visually larger caps and contact
	# footprints, independent of clock, camera and the current population.
	var large=hash01(i,salt)>lerpf(.82,.70,clear)
	return large or i%(5 if meniscus else 8)==0
func procedural_weight()->float:
	if not rt or mobile or not procedural_enabled:return 0.
	return smoothstep(.78,.97,coverage)*smoothstep(cell*.7,cell*2.0,maxf(0.,top-display_bottom))
func build(shape:PackedVector2Array):
	profile=shape;profile_prefix=GEOM.radius_prefix(profile)
	fast_cap_offset=fposmod(float(get_instance_id()%997)*.61803398875,1.)
	full_profile=GEOM.volume_until(profile,profile[-1].x) if profile.size()>1 else 0.
	mobile=OS.has_feature("web") or OS.has_feature("mobile")
	procedural_enabled=not "--foam-legacy-geometry" in OS.get_cmdline_user_args()
	body=MeshInstance3D.new();body.name="Continuous foam volume"
	base_mat=StandardMaterial3D.new();base_mat.albedo_color=Color(.93,.95,.90)
	base_mat.roughness=.28;base_mat.metallic_specular=.60;base_mat.set_meta("rt_foam",true)
	raster_body_mat=ShaderMaterial.new();raster_body_mat.shader=BODY_SHADER
	if PT_RENDER_STATE.active():
		native_body_mat=ShaderMaterial.new();native_body_mat.shader=preload("res://shaders/lab_foam_pt.gdshader")
		native_dense_mat=ShaderMaterial.new();native_dense_mat.shader=preload("res://shaders/lab_foam_pt_dense.gdshader")
	body.material_override=native_dense_mat if native_dense_mat!=null else raster_body_mat;body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(body);body.hide()
	var dome=preload("res://lab_assets.gd").open_cap(12 if mobile else 20,5 if mobile else 9)
	var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true;batch.use_custom_data=true;batch.mesh=dome
	batch.instance_count=72 if mobile else WALL_COUNT+TOP_COUNT;batch.visible_instance_count=0
	domes=MultiMeshInstance3D.new();domes.name="Meniscus and wall film caps"
	domes.multimesh=batch;domes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raster_mat=ShaderMaterial.new();raster_mat.shader=preload("res://shaders/lab_bubble_cap_pt.gdshader") if PT_RENDER_STATE.active() else CAP;raster_mat.render_priority=3
	ray_mat=StandardMaterial3D.new();ray_mat.albedo_color=Color(.99,1.,1.,.04)
	ray_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;ray_mat.roughness=.025
	ray_mat.set_meta("rt_bubble_dome",true);ray_mat.set_meta("rt_bubble_ior",ior)
	domes.material_override=raster_mat;add_child(domes);domes.hide()
	# Narrow Plateau-border rims make the actual glass-contact footprints
	# readable even when the film is almost transparent.
	if not mobile:
		var ring=TorusMesh.new();ring.inner_radius=.465;ring.outer_radius=.501;ring.rings=18;ring.ring_segments=5
		var rings=MultiMesh.new();rings.transform_format=MultiMesh.TRANSFORM_3D;rings.mesh=ring
		rings.instance_count=WALL_COUNT;rings.visible_instance_count=0
		contact_rims=MultiMeshInstance3D.new();contact_rims.name="Wet wall contact borders"
		contact_rims.multimesh=rings;contact_rims.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim_mat=StandardMaterial3D.new();rim_mat.roughness=.16;rim_mat.metallic_specular=.85
		contact_rims.material_override=rim_mat;add_child(contact_rims);contact_rims.hide()
	var top_count=24 if mobile else TOP_COUNT
	top_positions.resize(top_count);top_diameters.resize(top_count);top_targets.resize(top_count)
	top_ages.resize(top_count);top_lifetimes.resize(top_count);top_cooldown.resize(top_count)
	top_states.resize(top_count);top_generations.resize(top_count);top_contacts.configure(top_count)
	apply_web_quality()

func apply_web_quality():
	if OS.has_feature("web") and body!=null:
		body.material_override=base_mat if LabShell.web_quality<=1 else raster_body_mat
		body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if LabShell.web_quality>=2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_rt_enabled(on:bool):
	rt=on
	if not on:procedural_mix=0.
	if domes!=null:
		domes.layers=0 if on else 1
		domes.material_override=ray_mat if on else raster_mat
	if contact_rims!=null:contact_rims.layers=0 if on else 1
	if body!=null:
		body.layers=0 if on else 1
		body.material_override=base_mat if on else ((native_body_mat if native_clear_body else native_dense_mat) if native_body_mat!=null else raster_body_mat)
		apply_web_quality()

func refresh(d:Dictionary,lo:float,y:float,head:float,meniscus_rim:float,enabled:bool,film_strength:float,viscosity:float,surface_tension:float,contact:float,liquid_ior:float):
	active=enabled and profile.size()>1 and y-lo>.018 and head-y>.008
	capacity=maxf(.01,float(d.get("capacity",350.)))
	liquid_ml=maxf(0.,float(d.get("liquid_ml",0.)))
	bottom=lo;level=y;rim=maxf(y,meniscus_rim);hi=head
	if not display_initialized:
		top=level;target_top=level;display_bottom=level;display_initialized=true
	film=clampf(film_strength,0.,1.)
	mu=clampf(viscosity,.00008,4.) if viscosity>0. else .001
	sigma=clampf(surface_tension,.008,.12);wetting=clampf(contact,0.,1.)
	ior=clampf(liquid_ior,1.01,2.5)
	var c:Variant=d.get("foam_tint",Color(.96,.97,.94));tint=c if c is Color else Color(.96,.97,.94)
	# R [kPa mL/(mmol K)], pressure in kPa. The actual accepted reaction
	# and air-inlet rates and evaporation are already in the solver's ledger.
	var k=maxf(5.,float(d.get("temperature",25.)))+273.15
	var pressure=maxf(1.,float(d.get("pressure",101.325)))
	if int(d.get("closure",0))==0:pressure=101.325
	var mmol=maxf(0.,float(d.get("reaction_gas_mmol_s",0.)))+maxf(0.,float(d.get("aeration_mmol_s",0.)))+maxf(0.,float(d.get("evaporation_mmol_s",0.)))
	gas_rate=clampf(mmol*8.314462618*k/pressure,0.,capacity*2.) if active else 0.
	# Thermal gross-nucleation cue is only a transient surface-film seed;
	# it cannot create a foam column without a mass-ledger gas source.
	if not is_equal_approx(last_ior,ior):
		last_ior=ior
		if ray_mat!=null:ray_mat.set_meta("rt_bubble_ior",ior)
		if raster_mat!=null:raster_mat.set_shader_parameter("film_ior",ior)
	if not active:
		optical_initialized=false;optical_clear=0.
		top_states.fill(0);top_cooldown.fill(0.);top_contacts.configure(top_states.size());top_last_clock=clock
		held_ml=0.;coverage=0.;top=level;target_top=level;display_bottom=level;boundary_active=false;boundary_offsets.fill(0.);boundary_target.fill(0.);procedural_mix=0.;explicit_caps=0;explicit_rims=0
		body.hide();domes.hide();domes.multimesh.visible_instance_count=0
		if contact_rims!=null:contact_rims.hide();contact_rims.multimesh.visible_instance_count=0

func set_dose_spot(center:Vector2,intensity:float,reach:float):
	dose_center=center;dose_intensity=clampf(intensity,0.,1.);dose_radius=maxf(.025,reach)
func clear_dose_spot():
	dose_intensity=0.
	if base_mat!=null:base_mat.set_meta("rt_foam_impact",Vector4.ZERO)
	if raster_body_mat!=null:raster_body_mat.set_shader_parameter("dose_spot",Vector4.ZERO)
func update_dose_spot(dt:float):
	if dose_intensity<=.001:return
	dose_intensity*=exp(-dt*2.15)
	if dose_intensity<.003:clear_dose_spot();return
	var state=Vector4(dose_center.x,dose_center.y,dose_intensity,dose_radius)
	base_mat.set_meta("rt_foam_impact",state)
	raster_body_mat.set_shader_parameter("dose_spot",state)

func advance(dt:float,boil:float,spin:float):
	if not active:return
	# Idle vessels must not execute a geometry solve or write a MultiMesh.
	if gas_rate<.0001 and boil<.0001 and held_ml<.0001 and coverage<.0001 and absf(top-display_bottom)<.004:
		top=level;target_top=level;display_bottom=level;boundary_active=false;boundary_offsets.fill(0.);boundary_target.fill(0.);held_ml=0.;coverage=0.;procedural_mix=0.;explicit_caps=0;explicit_rims=0
		if body.visible or domes.visible:update_body();render_caps(spin)
		return
	# Integrate the inexpensive scalar envelope every display frame. The
	# Web geometry population remains rate-limited independently.
	clock+=dt
	update_dose_spot(dt)
	# Five continuously varying optical controls: gas source, film retention,
	# liquid viscosity, capillary scale/wetting and parent-liquid colour.
	# These coefficients are bounded qualitative approximations of formation,
	# drainage and coarsening, not calibrated kinetics or chemical properties.
	var visc=clampf(pow(mu/.001,.20),.55,3.8)
	var tau=lerpf(.14,28.,pow(film,1.6))*visc
	var capture=lerpf(.003,.83,pow(film,1.15))
	var source=gas_rate*capture
	held_ml=relaxation(held_ml,source,tau,dt)
	var target_wet=lerpf(.085,.24,clampf(source/(source+2.),0.,1.))
	liquid_fraction=lerpf(liquid_fraction,target_wet,1.-exp(-dt/maxf(.25,visc*2.6)))
	var wanted_clear=clear_film(mu,tint,liquid_fraction,film)
	if not optical_initialized:optical_clear=wanted_clear;optical_initialized=true
	else:optical_clear=approach(optical_clear,wanted_clear,dt,.75)
	var max_foam=maxf(0.,capacity*0.94-liquid_ml)
	held_ml=clampf(held_ml,0.,max_foam*(1.-liquid_fraction))
	var foam_ml=held_ml/maxf(.1,1.-liquid_fraction)
	# At first the available gas occupies only a single film/collar. The
	# ring advances inward before surplus volume forms the higher cap.

	var scene_per_ml=full_profile/maxf(.01,capacity)
	var radius=maxf(.025,GEOM.radius_at_cached(profile,profile_prefix,rim))
	var sigma_ratio=sqrt(sigma/.072)
	var want_cell=clampf(.063*sigma_ratio*lerpf(1.40,.59,film)*pow(visc,.15),.018,.095)
	cell=lerpf(cell,want_cell,1.-exp(-dt/.7))
	var monolayer_ml=PI*radius*radius*maxf(.012,cell*.45)/maxf(.000001,scene_per_ml)
	var cover_target=clampf(foam_ml/maxf(.03,monolayer_ml),0.,1.)
	# Brief collar even for clean water; no persistent foam without retention.
	var transient=clampf(boil*.22+gas_rate*.035,0.,.24)*(1.-film*.7)
	coverage=lerpf(coverage,maxf(cover_target,transient),1.-exp(-dt*.95))
	var raised_ml=maxf(0.,foam_ml-monolayer_ml*.72)
	var fraction=clampf((GEOM.volume_until(profile,level)+raised_ml*scene_per_ml)/maxf(.000001,full_profile),0.,1.)
	# A quantized mesh is only a reusable reference shape. Its affine
	# height transform tracks the continuously eased envelope every frame.
	solve_timer+=dt
	var solve_interval=.10 if OS.has_feature("web") else .035
	if solve_timer>=solve_interval:
		solve_timer=0.
		target_top=clampf(GEOM.level(profile,fraction),level,maxf(level,hi-.012))
	var prior_height=maxf(0.,top-display_bottom)
	display_bottom=approach(display_bottom,level,dt,.13)
	var wanted_height=maxf(0.,target_top-level)*smoothstep(.70,.97,coverage)
	var height=approach(prior_height,wanted_height,dt,.24 if wanted_height>prior_height else .38)
	top=clampf(display_bottom+height,display_bottom,maxf(display_bottom,hi-.012))
	boundary_active=coverage>.50 and height>.004
	# The mesh and low-amplitude boundary geometry continue using scalar
	# solver-driven state; only the fine optical cell population changes.
	var mix_target=procedural_weight()
	procedural_mix=approach(procedural_mix,mix_target,dt,.23)
	if procedural_mix>.996 and mix_target>.999:procedural_mix=1.
	if procedural_mix<.003 and mix_target<.001:procedural_mix=0.
	if rt and body.visible:base_mat.set_meta("rt_foam_clock",clock)
	for i in 6:boundary_offsets[i]=approach(boundary_offsets[i],boundary_target[i] if boundary_active else 0.,dt,.16)
	timer+=dt
	if timer>=.085 or (height>.004 and not body.visible):
		timer=0.;update_body()
	update_body_transform()
	if rt and body.visible:
		base_mat.set_meta("rt_foam_procedural",Vector3(procedural_mix,film,spin))
		base_mat.set_meta("rt_foam_clear",optical_clear)
		base_mat.set_meta("rt_foam_wet",liquid_fraction)
		base_mat.set_meta("rt_foam_cell",cell)
		base_mat.set_meta("rt_foam_transform",Vector3(body.scale.x,body.scale.y,body.position.y))
	if OS.has_feature("web"):
		web_dt+=dt
		var interval=[.15,.10,.066,.033][LabShell.web_quality]
		if web_dt<interval:return
		web_dt=0.
	# Ultra Performance only: detailed cap instance motion has a staggered
	# 60Hz visual upload. Envelope, clock, solver and interaction continue on
	# their original cadence, and cap advancement uses elapsed physical time.
	# Every other graphics mode retains per-frame cap motion.
	if PT_RENDER_STATE.native_render_active and PT_RENDER_STATE.native_fast_optics:
		var bucket=floori(clock*60.+fast_cap_offset)
		if bucket==fast_cap_bucket and domes.visible:
			cap_sync_usec=0;return
		fast_cap_bucket=bucket
	render_caps(spin)

func update_body():
	# One bounded analytic envelope, quantised to avoid a new RT BLAS each
	# frame. Individual liquid volume is not inflated in the solver.
	var height=top-display_bottom
	if not active or height<.004:
		body.hide();return
	var quant=maxf(.022,cell*.65)
	# Keep a full-height minimum reference to prevent a degenerate BLAS;
	# the transform handles thin growing/receding sheets.
	var now=Vector2(snappedf(display_bottom,quant),snappedf(maxf(top,display_bottom+quant),quant))
	now.x=clampf(now.x,bottom+.001,hi-.015)
	now.y=clampf(now.y,now.x+.002,hi-.012)
	var proc_mesh=false # One stable reference inset.
	var lower_meniscus=0. if mobile else minf(.018,minf(maxf(0.,rim-level),(now.y-now.x)*.20))
	if not body.visible or now.distance_to(last_mesh)>.001 or absf(last_cell-cell)>.007 or absf(last_lower_meniscus-lower_meniscus)>.004:
		var shape=GEOM.interval(profile,now.x,now.y)
		for i in shape.size():
			shape[i].y=maxf(.002,shape[i].y-shell_inset())
		if mobile:
			var cap=PackedVector2Array()
			for j in 17:
				var u=float(j)/16.
				cap.append(Vector2(shape[-1].y*u,now.y+cell*.065*sin(u*7.)*sin(u*PI)))
			var mesh=GEOM.lathe(shape,true,true,0.,cap)
			var arr=mesh.surface_get_arrays(0)
			var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
			var radius=maxf(.002,shape[-1].y)
			var amplitude=minf(cell*.065,maxf(.001,(now.y-now.x)*.14))
			for j in pts.size():
				var v=pts[j]
				if normals[j].y<=.50 or v.y<now.y-cell*.20:continue
				var u=Vector2(v.x,v.z).length()/radius
				var w=1.-smoothstep(.76,1.,u)
				var a=v.x*16.+v.z*11.;var b=v.z*18.-v.x*9.
				v.y=clampf(v.y+(sin(a)*.56+sin(b)*.44)*amplitude*w,now.x+.002,hi-.008);pts[j]=v
				var slope=Vector3(cos(a)*16.*.56-cos(b)*9.*.44,0.,cos(a)*11.*.56+cos(b)*18.*.44)*amplitude*w
				normals[j]=(normals[j]-slope).normalized()
			arr[Mesh.ARRAY_VERTEX]=pts;arr[Mesh.ARRAY_NORMAL]=normals
			var envelope=ArrayMesh.new();envelope.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
			body.mesh=envelope
		else:
			# Match the liquid meniscus at the wetted rim, not a free
			# plane through it. It remains one watertight optical shell.
			lower_meniscus=minf(lower_meniscus,(shape[1].x-shape[0].x)*.45)
			shape[0].x+=lower_meniscus
			shape[0].y=minf(shape[0].y,maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,shape[0].x)-shell_inset()))
			body.mesh=desktop_envelope(shape,now,lower_meniscus)
		last_mesh=now;last_cell=cell;last_lower_meniscus=lower_meniscus;mesh_updates+=1;previous_proc_mesh=proc_mesh
	base_mat.albedo_color=foam_tint(tint,liquid_fraction)
	base_mat.roughness=lerpf(.43,.19,clampf(liquid_fraction/.24,0.,1.))
	base_mat.set_meta("rt_foam_cell",cell)
	base_mat.set_meta("rt_foam_wet",liquid_fraction)
	base_mat.set_meta("rt_foam_clock",clock)
	base_mat.set_meta("rt_foam_clear",optical_clear)
	base_mat.set_meta("rt_foam_ior",ior)

	raster_body_mat.set_shader_parameter("tint",base_mat.albedo_color)
	raster_body_mat.set_shader_parameter("cell_size",cell)
	raster_body_mat.set_shader_parameter("liquid_fraction",liquid_fraction)
	raster_body_mat.set_shader_parameter("clock",clock)
	if native_body_mat!=null:
		# Hysteresis changes optical category only where the transparent shader
		# is essentially opaque. This preserves dense cell contrast and avoids
		# additional peel work when the foam extinguishes light almost entirely.
		if optical_clear>.35:native_clear_body=true
		elif optical_clear<.25:native_clear_body=false
		var mat:ShaderMaterial=native_body_mat if native_clear_body else native_dense_mat
		if not rt and body.material_override!=mat:body.material_override=mat
		mat.set_shader_parameter("tint",base_mat.albedo_color)
		mat.set_shader_parameter("cell_size",cell)
		mat.set_shader_parameter("liquid_fraction",liquid_fraction)
		mat.set_shader_parameter("optical_clear",optical_clear)
		mat.set_shader_parameter("clock",clock)
		mat.set_shader_parameter("film_ior",ior)
	body.show()

# A real closed shell follows the bore. A small optical clearance prevents
# coincident glass triangles and leaves room for attached wet cell films.
func shell_inset()->float:
	return cell*.68+.006 if mobile else .006+cell*.10

# Smooth stationary rounded lobes, far coarser than the shader's sub-cell
# field. Near-wall amplitude tapers to a shared sealed contact edge.
static func cap_relief(p:Vector2,r:float,cell_d:float,thickness:float,upper:bool)->float:
	var u=clampf(p.length()/maxf(.002,r),0.,1.)
	var edge=1.-smoothstep(.76,1.,u)
	var pitch=maxf(cell_d*1.9,r*.22)
	var q=p.rotated(.37)/pitch
	var a=.5+.5*cos(q.x*TAU+.34*sin(q.y*3.))
	var b=.5+.5*cos(q.y*TAU+.31*sin(q.x*3.))
	var lobe=pow(a*b,.72)
	if not upper:
		# Microscopic relief is bounded independently of bubble diameter.
		return -minf(.00008,thickness*.008)*edge*lobe
	var amp=minf(.005,minf(cell_d*.19,thickness*.12))
	return amp*(lobe*edge+.48*smoothstep(.76,.95,u)*(1.-smoothstep(.95,1.,u)))

func boundary_relief(p:Vector2,r:float,thickness:float,upper:bool,meniscus:float)->float:
	return cap_relief(p,r,cell,thickness,upper)+(0. if upper else meniscus*smoothstep(.72,1.,p.length()/maxf(.002,r)))

func desktop_envelope(shape:PackedVector2Array,span:Vector2,meniscus:float)->ArrayMesh:
	var arr=GEOM.lathe(shape,false,false).surface_get_arrays(0)
	var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	const sides=48
	for k in 2:
		var upper=k==1
		var r=shape[-1].y if upper else shape[0].y
		var y=span.y if upper else span.x
		var rings=16 if upper else 8
		var sign_y=1. if upper else -1.
		var center=pts.size()
		pts.append(Vector3(0.,y+boundary_relief(Vector2.ZERO,r,span.y-span.x,upper,meniscus),0.));ns.append(Vector3.UP*sign_y)
		for ring in range(1,rings+1):
			var base=pts.size()
			for j in sides:
				var a=float(j)*TAU/sides
				var p=Vector2(cos(a),sin(a))*r*float(ring)/rings
				var h=boundary_relief(p,r,span.y-span.x,upper,meniscus)
				# Shared cap perimeter has precisely the same coordinates as
				# the lathe. Finite differences only at coarse mesh rebuild.
				if ring==rings:h=0. if upper else meniscus
				var e=.0008
				var dx=(boundary_relief(p+Vector2(e,0.),r,span.y-span.x,upper,meniscus)-boundary_relief(p-Vector2(e,0.),r,span.y-span.x,upper,meniscus))/(2.*e)
				var dz=(boundary_relief(p+Vector2(0.,e),r,span.y-span.x,upper,meniscus)-boundary_relief(p-Vector2(0.,e),r,span.y-span.x,upper,meniscus))/(2.*e)
				pts.append(Vector3(p.x,y+h,p.y));ns.append(Vector3(-dx,1.,-dz).normalized()*sign_y)
			for j in sides:
				var v=base+j;var w=base+(j+1)%sides
				if ring==1:idx.append_array(PackedInt32Array([center,v,w] if upper else [center,w,v]))
				else:
					var iv=v-sides;var iw=w-sides
					idx.append_array(PackedInt32Array([iv,v,w,iv,w,iw] if upper else [iv,w,v,iv,iw,w]))
	arr=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=pts;arr[Mesh.ARRAY_NORMAL]=ns;arr[Mesh.ARRAY_INDEX]=idx
	var result=ArrayMesh.new();result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);return result

func envelope_top_at(pos:Vector2)->float:
	if body==null or not body.visible or last_mesh.x<0.:return maxf(level,top)
	var scale=maxf(.002,body.scale.x)
	var local=pos/scale
	var r=maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,last_mesh.y)-shell_inset())
	if not mobile:return top+cap_relief(local,r,cell,last_mesh.y-last_mesh.x,true)*body.scale.y
	var u=clampf(local.length()/r,0.,1.)
	var amp=minf(cell*.065,maxf(.001,(last_mesh.y-last_mesh.x)*.14))
	var wave=cell*.065*sin(u*7.)*sin(u*PI)
	wave+=(sin(local.x*16.+local.y*11.)*.56+sin(local.y*18.-local.x*9.)*.44)*amp*(1.-smoothstep(.76,1.,u))
	return top+wave*body.scale.y

func update_body_transform():
	if body==null or body.mesh==null or last_mesh.x<0.:return
	var height=maxf(.002,top-display_bottom)
	var ref_height=maxf(.002,last_mesh.y-last_mesh.x)
	# Mesh radius is rebuilt in coarse increments; shrink only if the
	# new destination intersects a narrower bore (never protrude glass).
	var scale_y=height/ref_height
	var sx=1.
	if not mobile:
		var relief=minf(.005,minf(cell*.19,ref_height*.12))*scale_y
		var allowed_top=GEOM.radius_at_cached(profile,profile_prefix,minf(hi,top+relief))
		sx=minf(sx,allowed_top/maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,last_mesh.y)))
	if not mobile or GEOM.radius_at_cached(profile,profile_prefix,last_mesh.x)>GEOM.radius_at_cached(profile,profile_prefix,display_bottom)+.006 or GEOM.radius_at_cached(profile,profile_prefix,last_mesh.y)>GEOM.radius_at_cached(profile,profile_prefix,top)+.006:
		for i in 5:
			var u=float(i)/4.
			sx=minf(sx,GEOM.radius_at_cached(profile,profile_prefix,lerpf(display_bottom,top,u))/maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,lerpf(last_mesh.x,last_mesh.y,u))))
	if rt and mobile and procedural_mix>.001:
		var min_ref=maxf(.01,minf(GEOM.radius_at_cached(profile,profile_prefix,last_mesh.x),GEOM.radius_at_cached(profile,profile_prefix,last_mesh.y))-cell*.68-.006)
		var gain=1.+cell*.30*procedural_mix/min_ref
		var safe=10.
		for i in 5:
			var u=float(i)/4.
			var old_r=maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,lerpf(last_mesh.x,last_mesh.y,u))-cell*.68-.006)
			var allowed=maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,lerpf(display_bottom,top,u))-cell*.33-.006)
			safe=minf(safe,allowed/old_r)
		sx=minf(sx*gain,safe)
	body.scale=Vector3(maxf(.04,sx),scale_y,maxf(.04,sx))
	body.position.y=display_bottom-last_mesh.x*scale_y
	if height<=.004:body.hide()
	else:body.show()

func advance_top_cells(spin:float,across:float,max_count:int):
	var step=clampf(clock-top_last_clock,0.,.20);top_last_clock=clock
	if step<=0. or top_states.is_empty():return
	var n=mini(max_count,top_states.size())
	var radius=maxf(.012,GEOM.radius_at_cached(profile,profile_prefix,maxf(level,top)))
	var eligible=PackedByteArray();eligible.resize(top_states.size())
	var films=PackedFloat32Array();films.resize(top_states.size());films.fill(film)
	for i in top_states.size():
		if i>=n:top_states[i]=0;top_contacts.reset(i);continue
		var amount=clampf(across-float(i),0.,1.)
		var state=top_states[i]
		if state==0:
			top_cooldown[i]=maxf(0.,top_cooldown[i]-step)
			if amount<.13 or top_cooldown[i]>.001:continue
			top_generations[i]+=1
			var id=i+top_generations[i]*101
			var seed=hash01(id,51);var phase=hash01(id,53)
			var a=float(i)*2.39996323+seed*.5+clock*(.04+spin*.22)
			var room=maxf(.01,radius-cell*.8-.007)
			var rad=room*sqrt(lerpf(1.-coverage,1.,hash01(id,54)))
			top_positions[i]=Vector2(cos(a),sin(a))*rad
			top_targets[i]=cell*lerpf(.65,1.55,phase)*(1.24 if rt else 1.)
			top_diameters[i]=.002;top_ages[i]=0.
			top_lifetimes[i]=lerpf(.75,4.8,film)*lerpf(.65,1.45,phase)
			top_states[i]=1;top_contacts.reset(i);top_births+=1
			continue
		top_ages[i]+=step
		if state==2:
			if top_ages[i]>=.20:
				top_states[i]=0;top_cooldown[i]=.12+.20*hash01(i+top_generations[i]*101,55);top_diameters[i]=0.
			continue
		if top_ages[i]<.18:
			top_diameters[i]=lerpf(.002,top_targets[i],smoothstep(0.,.18,top_ages[i]))
		else:
			if amount>.15:eligible[i]=1
		var p=top_positions[i].rotated(step*spin*.30)
		var drift=Vector2(cos(float(i)*2.4+clock*.82),sin(float(i)*2.4+clock*.69))*.016
		p+=drift*step
		top_positions[i]=CAPILLARY.radius_limit(p,radius,top_diameters[i])
		if top_ages[i]>=top_lifetimes[i] or (amount<.03 and top_ages[i]>.18):
			eligible[i]=0;top_states[i]=2;top_ages[i]=0.;top_pops+=1
	var before=top_contacts.merge_count
	var solved=top_contacts.step(top_positions,top_diameters,eligible,films,step,radius,cell*.85,clampf(pow(.001/maxf(.001,mu),.12),.3,1.))
	top_positions=solved.pos;top_diameters=solved.diam
	for i in solved.consumed:
		top_states[i]=0;top_cooldown[i]=.10+.18*hash01(i+top_generations[i]*101,59)
	for i in solved.grown:
		if top_diameters[i]>cell*1.65:
			top_lifetimes[i]=minf(top_lifetimes[i],top_ages[i]+lerpf(1.1,.20,smoothstep(cell*1.65,cell*3.1,top_diameters[i])))
	top_merges+=top_contacts.merge_count-before

func write_transform_buffer(buffer:PackedFloat32Array,offset:int,pose:Transform3D):
	var b=pose.basis;var o=pose.origin
	buffer[offset]=b.x.x;buffer[offset+1]=b.y.x;buffer[offset+2]=b.z.x;buffer[offset+3]=o.x
	buffer[offset+4]=b.x.y;buffer[offset+5]=b.y.y;buffer[offset+6]=b.z.y;buffer[offset+7]=o.y
	buffer[offset+8]=b.x.z;buffer[offset+9]=b.y.z;buffer[offset+10]=b.z.z;buffer[offset+11]=o.z

func write_cap_buffer(index:int,pose:Transform3D,color:Color,custom:Color):
	var offset=index*20;write_transform_buffer(cap_bulk,offset,pose)
	cap_bulk[offset+12]=color.r;cap_bulk[offset+13]=color.g;cap_bulk[offset+14]=color.b;cap_bulk[offset+15]=color.a
	cap_bulk[offset+16]=custom.r;cap_bulk[offset+17]=custom.g;cap_bulk[offset+18]=custom.b;cap_bulk[offset+19]=custom.a

func render_caps(spin:float):
	var start_usec=Time.get_ticks_usec()
	var batch=domes.multimesh;var count=0;var rim_count=0
	var grouped_upload=PT_RENDER_STATE.native_render_active
	if grouped_upload:
		if cap_bulk.size()!=batch.instance_count*20:cap_bulk.resize(batch.instance_count*20)
		if contact_rims!=null and rim_bulk.size()!=contact_rims.multimesh.instance_count*12:rim_bulk.resize(contact_rims.multimesh.instance_count*12)
	boundary_target.fill(0.)
	if procedural_mix>.01 and boundary_active and body.visible:
		# Sample the exact sealed envelope; retained real caps add their
		# visible nonplanar footprints below.
		var r=maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,last_mesh.y)-shell_inset())*body.scale.x
		for j in 6:
			var a=float(j)*TAU/6.
			boundary_target[j]=clampf(envelope_top_at(Vector2(cos(a),sin(a))*r*.92)-top,0.,.112)
	if coverage<.007:
		top_states.fill(0);top_cooldown.fill(0.);top_last_clock=clock
		domes.hide();batch.visible_instance_count=0;explicit_caps=0;explicit_rims=0;cap_sync_usec=0
		if contact_rims!=null:contact_rims.hide();contact_rims.multimesh.visible_instance_count=0
		return
	var wall_max=48 if mobile else WALL_COUNT
	if OS.has_feature("web"):wall_max=[12,24,36,48][LabShell.web_quality]
	var top_max=24 if mobile else TOP_COUNT
	if OS.has_feature("web"):top_max=[6,12,18,24][LabShell.web_quality]
	if PT_RENDER_STATE.native_render_active:
		wall_max=[64,80,104,WALL_COUNT][PT_RENDER_STATE.native_detail]
		top_max=[32,40,52,TOP_COUNT][PT_RENDER_STATE.native_detail]
	var wall_height=maxf(0.,top-rim)
	var body_visible=body.visible;var body_scale=body.scale;var body_y=body.position.y
	var lifetime_base=lerpf(.65,5.5,film)*clampf(pow(mu/.001,.10),.65,2.2)
	var wall_scroll=clock*lerpf(.053,.020,wetting)/maxf(.5,mu/.005+1.)
	var top_height=maxf(level,top);var top_radius=GEOM.radius_at_cached(profile,profile_prefix,top_height)
	var clear=clear_film(mu,tint,.24,film) if procedural_mix>.001 else 0.
	# Stable IDs for meniscus vs higher wall cells. Fractional population
	# changes grow/shrink the last cell, never reassign all its neighbours.
	var near_ring=clampi(roundi(float(wall_max)*lerpf(.20,.38,wetting)),1,wall_max)
	var near_amount=float(near_ring)*sqrt(coverage)
	var upper_amount=float(wall_max-near_ring)*smoothstep(.004,.45,wall_height)
	for i in wall_max:
		var occupancy=clampf(near_amount-float(i),0.,1.) if i<near_ring else clampf(upper_amount-float(i-near_ring),0.,1.)
		# Fade omitted identities rather than swapping meshes on the mode
		# boundary. Sparse collars and the liquid bubble solver are untouched.
		if procedural_mix>.001 and not keep_procedural_cap(i,4,clear,i<near_ring):occupancy*=1.-procedural_mix
		if occupancy<.002:continue
		var seed=hash01(i,1);var phase=hash01(i,2)
		var lifetime=lifetime_base*lerpf(.70,1.50,seed)
		var t=fposmod(clock/maxf(.20,lifetime)+phase,1.)
		var envelope=smoothstep(.00,.09,t)*(1.-smoothstep(.85,1.,t))
		if envelope<.025:continue
		var diam=cell*lerpf(.55,1.7,hash01(i,4))*lerpf(.55,1.15,smoothstep(.0,.75,t))*envelope*sqrt(occupancy)
		if i<near_ring:diam*=lerpf(.55,.88,coverage)
		var quantile=fposmod(float(i)*.618034+seed*.035,1.)
		var a=TAU*quantile+clock*(.035+.16*spin)+.055*sin(clock*.9+seed*TAU)
		var y=rim+diam*.12+sin(phase*TAU+clock*.33)*diam*.28
		if i>=near_ring:
			# Dense foam-wall cells remain attached to their own stable vertical
			# strata and only deform/drift slightly; no liquid-like upward transit
			# through the foam. During initial sparse growth allow rim motion.
			var u=clampf(hash01(i,3)+.012*sin(clock*.36+phase*TAU),0.,1.) if boundary_active and coverage>.95 else fposmod(hash01(i,3)+wall_scroll,1.)
			diam*=smoothstep(0.,.08,u)*(1.-smoothstep(.92,1.,u))
			y=lerpf(minf(rim+diam*.3,top),top,u)+sin(clock*.65+seed*8.)*diam*.2
		y=clampf(y,bottom+diam*.55,hi-diam*.55)
		var rr=GEOM.radius_at_cached(profile,profile_prefix,y)
		diam=minf(diam,rr*.26)
		if diam<.002:continue
		var ca=cos(a);var sa=sin(a)
		var radial=Vector3(ca,0.,sa)
		var tangent=Vector3(-sa,0.,ca)
		var slope=(GEOM.radius_at_cached(profile,profile_prefix,minf(hi,y+.009))-GEOM.radius_at_cached(profile,profile_prefix,maxf(bottom,y-.009)))/.018
		var inward=(-radial+Vector3.UP*clampf(slope,-3.,3.)).normalized()
		var z=tangent.cross(inward).normalized()
		var stretch=lerpf(.83,1.18,seed)
		# Limit the inward hemisphere thickness to the real gap between
		# glass and envelope. Overlapping dielectric surfaces can exceed
		# the finite ray depth and turn into dark triangular artifacts.
		var inward_depth=diam*.67
		if body_visible and y>display_bottom and y<top:
			var ref_y=clampf((y-body_y)/maxf(.001,body_scale.y),last_mesh.x,last_mesh.y)
			var envelope_r=maxf(.002,GEOM.radius_at_cached(profile,profile_prefix,ref_y)-shell_inset())*body_scale.x
			inward_depth=minf(inward_depth,maxf(.004,(rr-envelope_r-.008)*1.75))
		var pose=Transform3D(Basis(tangent,inward,z)*Basis.from_scale(Vector3(diam*stretch,inward_depth,diam/stretch)),radial*maxf(.002,rr-.004)+Vector3.UP*y)
		mark_boundary(a,y+diam*.35)
		var tint_data=Color(t,film,seed,1.);var custom=Color(t,seed,film,smoothstep(.88,1.,t))
		if grouped_upload:write_cap_buffer(count,pose,tint_data,custom)
		else:
			batch.set_instance_transform(count,pose)
			batch.set_instance_color(count,tint_data)
			if not rt:batch.set_instance_custom_data(count,custom)
		if contact_rims!=null and (not PT_RENDER_STATE.native_render_active or PT_RENDER_STATE.native_detail>=2 or i%2==0):
			var border=Transform3D(pose.basis,pose.origin+inward*.004)
			if grouped_upload:write_transform_buffer(rim_bulk,rim_count*12,border)
			else:contact_rims.multimesh.set_instance_transform(rim_count,border)
			rim_count+=1
		count+=1
	# Surface film fills inward from the rim. Only the largest visible cells
	# get optical geometry; the dense component is shaded analytically.
	var across=float(top_max)*smoothstep(.13,1.,coverage)
	advance_top_cells(spin,across,top_max)
	for i in mini(top_max,top_states.size()):
		if top_states[i]==0:continue
		var occupancy=clampf(across-float(i),0.,1.)
		if procedural_mix>.001 and not keep_procedural_cap(i,53,clear,false):occupancy*=1.-procedural_mix
		if occupancy<.002:continue
		var id=i+top_generations[i]*101
		var seed=hash01(id,51)
		var pop=clampf(top_ages[i]/.20,0.,1.) if top_states[i]==2 else 0.
		var t=lerpf(.82,1.,pop) if top_states[i]==2 else clampf(top_ages[i]/maxf(.001,top_lifetimes[i]),0.,.82)
		var diam=top_diameters[i]*sqrt(occupancy)*(1.-smoothstep(.04,1.,pop))
		if diam<.002:continue
		var a=atan2(top_positions[i].y,top_positions[i].x)
		var height=top_height
		var rr=maxf(.01,top_radius-diam*.75-.006)
		var rad=minf(rr,top_positions[i].length())
		var ca=cos(a);var sa=sin(a)
		if body_visible:
			height=envelope_top_at(Vector2(ca,sa)*rad)+.001
		else:height+=sin(clock*.85+seed*TAU)*diam*.045
		height=minf(hi-diam*.56,height)
		var pos=Vector3(ca*rad,height,sa*rad)
		if dose_intensity>.003:
			var displacement=Vector2(pos.x,pos.z)-dose_center
			var distance=displacement.length()
			var disturbance=(1.-smoothstep(0.,dose_radius,distance))*dose_intensity
			if disturbance>.65:continue
			var offset=displacement.normalized()*(dose_radius-distance)*disturbance*.33
			var pushed=(Vector2(pos.x,pos.z)+offset).limit_length(rr)
			pos.x=pushed.x;pos.z=pushed.y;pos.y-=minf(diam*.4,disturbance*cell*.6)
			diam*=1.-disturbance*.65
		var pose=Transform3D(Basis(Vector3.UP,a)*Basis.from_scale(Vector3(diam,diam*.76,diam)),pos)
		if rad>rr*.60:mark_boundary(a,pos.y+diam*.38)
		var tint_data=Color(t,film,seed,1.);var custom=Color(t,seed,film,smoothstep(.88,1.,t))
		if grouped_upload:write_cap_buffer(count,pose,tint_data,custom)
		else:
			batch.set_instance_transform(count,pose)
			batch.set_instance_color(count,tint_data)
			if not rt:batch.set_instance_custom_data(count,custom)
		count+=1
	if grouped_upload:
		if count>0:batch.buffer=cap_bulk
		if rim_count>0:contact_rims.multimesh.buffer=rim_bulk
	if batch.visible_instance_count!=count:batch.visible_instance_count=count
	if domes.visible!=(count>0):domes.visible=count>0
	explicit_caps=count;explicit_rims=rim_count
	if contact_rims!=null:
		rim_mat.albedo_color=foam_tint(tint,.21).darkened(.18)
		if contact_rims.multimesh.visible_instance_count!=rim_count:contact_rims.multimesh.visible_instance_count=rim_count
		if contact_rims.visible!=(rim_count>0):contact_rims.visible=rim_count>0
	cap_sync_usec=Time.get_ticks_usec()-start_usec
