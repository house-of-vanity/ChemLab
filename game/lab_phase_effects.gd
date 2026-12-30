extends Node3D
## Display-only phase cues. No simulated gas or liquid is created by the effect.
## Pure vapor is transparent: mist depicts a subtle illustrative aerosol cue,
## not an independently calculated droplet field or a quantitative density map.
const TUBE_CONTENT=preload("res://lab_tube_content.gd")
const GEOM=preload("res://vessel_geometry.gd")
const ASSETS=preload("res://lab_assets.gd")
const BULK=preload("res://lab_optical_profiles.gd")
const COND_FIELD=preload("res://lab_condensation_field.gd")
const AEROSOL=preload("res://lab_aerosol_volume.gd")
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
var haze_target=0.
var steam_density=0.
var wet=0.
var wall_field=COND_FIELD.new()
var drop_mesh:MultiMeshInstance3D
var condensation_bands=PackedFloat32Array()
var condensation_flux=0.
var condensation_available=0.
const FILM_STEP=.12
var condensation_tick=0.
var condensation_extent=1.
var condensation_release=.022
var condensation_radius=.5
var wall_feed_flux=0.
var drop_mobility=1.
var drop_contact_angle=34.
var drop_mu=.001
var drop_sigma=.072
var drop_name=""
var condensation_kind=0
var last_vapor_floor=-100.
var last_foam_offsets=PackedFloat32Array()
var steam_pulse=0.
var steam_plumes:Array[Dictionary]=[]
var plume_mesh:MultiMeshInstance3D
var steam_hot_active=false
var dose_impacts:Array[Dictionary]=[]
var dose_was_active=false
var dose_impact_count=0
var dose_burst_count=0
var vent_mist:MultiMeshInstance3D
var vent_mist_target=0.
var vent_mist_density=0.
var vent_mist_clock=0.
var vent_mouth=0.
var vent_mist_tick=0.
var vent_volume
var headspace_volume
var vent_out_flow=0.
var vent_flow_smooth=0.
var headspace_tick=0.
var desktop_aerosol=false
var bulk_thermal_source:PackedByteArray
var wet_target=0.
var runoff_target=0.
var runoff=0.
var shown=false
var last_wet=-1.
var mobile=false
var rt_enabled=false
var rt_bubbles:MultiMeshInstance3D
var rt_domes:MultiMeshInstance3D
var web_domes:MultiMeshInstance3D
var pop_rings:MultiMeshInstance3D
const CAP_SHADER=preload("res://shaders/lab_bubble_cap.gdshader")
const FOAM=preload("res://lab_foam.gd")
const CAPILLARY=preload("res://lab_capillary_contacts.gd")
var surface_contacts=CAPILLARY.new()
var surface_merges=0
var surface_pops=0
var foam_fx:Node3D
var surface_pos:PackedVector2Array
var surface_age:PackedFloat32Array
var surface_life:PackedFloat32Array
var surface_diam:PackedFloat32Array
var surface_film:PackedFloat32Array
var contact_axis:PackedVector2Array
var contact_count:PackedFloat32Array
var wall_attraction=0.
var bulk_pos:PackedVector3Array
var bulk_diam:PackedFloat32Array
var bulk_departure:PackedFloat32Array
var bulk_dwell:PackedFloat32Array
var bulk_pinned:PackedByteArray
# An ordinary rising bubble hands off to the foam at the liquid interface.
# Age -1 denotes a normal bulk bubble; the short terminal contraction is
# display-only (the actual gas production already drives the foam ledger).
const ABSORB_DURATION=.14
var bulk_absorb_age=PackedFloat32Array()
var foam_absorbed=0
var foam_surface_retired=0
var bulk_sigma=.072
var bulk_density=997.
var bulk_length_scene=.035
var bulk_scene_to_m=.077
var bulk_contact_angle=34.
var boil_target=0.
var pump_target=0.
var nucleations=0
var departures=0
var bulk_merges=0
var bubble_serial:PackedFloat32Array
var film_strength=0.
var soaplike_bubbles=false
var surface_sigma=.072
var surface_ior=1.333
var bubble_rng=RandomNumberGenerator.new()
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

func diameter_for(i:int,t:float)->float:
	var variation=fposmod(float(i+1)*.56984,1.)
	return minf(minf(GEOM.radius_at(profile,fill_level)*.39,(fill_level-fill_lo)*.23),lerpf(.032,.125,bubble_birth_strength[i])*bubble_size)*lerpf(.7,1.25,variation)*lerpf(.64,1.14,minf(t/.78,1.))
func surface_height(rad:float)->float:
	return vortex_rim-vortex_depth+vortex_depth*pow(clampf(rad/maxf(.001,vortex_radius),0.,1.),2.) if vortex_depth>.0001 else fill_level
func foam_cover_at(pos:Vector2,diameter:float=0.)->float:
	if not is_instance_valid(foam_fx):return 0.
	return foam_fx.liquid_footprint_at(pos,surface_height(pos.length()),diameter*.5)
func foam_covers(pos:Vector2,diameter:float=0.)->bool:
	return foam_cover_at(pos,diameter)>=.64
func begin_foam_absorption(i:int,center:Vector2,diameter:float):
	# Reuse the existing bulk slot; do not allocate a cap or popup ring.
	# A compact submerged sphere shrinks into the foam boundary.
	bulk_diam[i]=maxf(.002,diameter)
	bulk_absorb_age[i]=0.;bulk_pinned[i]=0
	bulk_pos[i]=Vector3(center.x,surface_height(center.length())-diameter*.52,center.y)
	bubble_cycles[i]=.75
	surface_contacts.reset(i)
	foam_absorbed+=1
func bulk_absorb_scale(i:int)->float:
	return 1. if bulk_absorb_age[i]<0. else 1.-smoothstep(0.,ABSORB_DURATION,bulk_absorb_age[i])
func bulk_render_pose(i:int)->Transform3D:
	var shape=bulk_shape(i).scaled(Vector3.ONE*maxf(.001,bulk_absorb_scale(i)))
	var p=bulk_pos[i]
	# Conservative ellipsoidal support, including the tilted long axis.
	# The vortex can lower the surface inside the bubble footprint.
	var horizontal=.5*maxf(shape.x.length(),maxf(shape.y.length(),shape.z.length()))
	var vertical=.5*Vector3(shape.x.y,shape.y.y,shape.z.y).length()
	var surface=surface_height(maxf(0.,Vector2(p.x,p.z).length()-horizontal))
	p.y=minf(p.y,surface-vertical-.001)
	if bulk_absorb_age[i]>=0.:p.y=surface-vertical-.001
	# Surface falls can transiently leave very little liquid; don't drive
	# geometry below the actual bottom just to maintain a marker.
	if p.y-vertical<fill_lo:
		var room=maxf(.001,surface-fill_lo-.002)
		shape=shape.scaled(Vector3.ONE*minf(1.,room/maxf(.002,2.*vertical)))
		p.y=clampf(p.y,fill_lo+room*.5,surface-room*.5)
	return Transform3D(shape,p)
func start_cap(i:int):
	var d=maxf(.012,bulk_diam[i])
	var room=maxf(0.,GEOM.radius_at(profile,fill_level)-d*.9-.02)
	var contact=Vector2(bulk_pos[i].x,bulk_pos[i].z)
	if foam_covers(contact,d):
		begin_foam_absorption(i,contact,d);return
	surface_pos[i]=contact.limit_length(room)
	if foam_covers(surface_pos[i],d):
		begin_foam_absorption(i,surface_pos[i],d);return
	surface_diam[i]=minf(d*(1.9 if soaplike_bubbles else 1.12),maxf(.015,GEOM.radius_at(profile,fill_level)*.55))
	surface_age[i]=0.
	surface_contacts.reset(i)
	surface_film[i]=film_strength
	# Illustrative drainage lifetime; viscosity and capillary properties
	# affect rate, but a surfactant/film strength is an explicit independent
	# parameter, never inferred from low surface tension alone.
	var viscosity=pow(maxf(.0001,liquid_viscosity)/.001,.18)
	var capillary=pow(.072/maxf(.005,surface_sigma),.18)
	surface_life[i]=clampf(lerpf(.32,6.2,film_strength)*viscosity*capillary*pow(maxf(.2,d/.08),.65)*bubble_rng.randf_range(.65,1.4),.22,10.)
	bubble_cycles[i]=.78125
# Fritz-style capillary length/contact-angle departure scale, deliberately
# bounded in display units. No separate gas mass or boiling threshold is
# inferred: actual solver boiling activity governs pinned growth.
# https://www.sciencedirect.com/science/article/pii/S0894177708000484
func departure_diameter(seed:float)->float:
	return clampf(bulk_length_scene*(.85+.016*bulk_contact_angle)*lerpf(.75,1.24,seed),.012,maxf(.012,minf(.15,(fill_level-fill_lo)*.40)))
func birth_bulk(i:int):
	bulk_absorb_age[i]=-1.
	var seed=fposmod(float(i+1)*.618034,1.)
	bulk_departure[i]=departure_diameter(seed)
	var pinned=boil_target>0.015 and bubble_rng.randf()<boil_target/maxf(.001,boil_target+pump_target)
	bulk_pinned[i]=1 if pinned else 0;bulk_thermal_source[i]=1 if pinned else 0
	bulk_dwell[i]=0.;bulk_diam[i]=bulk_departure[i]*.28 if pinned else bulk_departure[i]*.86
	# Fixed seeded bottom sites while nucleating, a small central sparger
	# footprint for the pumped-gas source. The mesh never starts in glass.
	var angle=float(i%12)*2.399963
	var y=fill_lo+bulk_diam[i]*.5+.003
	var rad=maxf(0.,GEOM.radius_at(profile,y)-bulk_departure[i])*(lerpf(.27,.82,seed) if pinned else .12)
	bulk_pos[i]=Vector3(cos(angle)*rad,y,sin(angle)*rad)
	if pinned:nucleations+=1
func bulk_shape(i:int)->Basis:
	var d_m=maxf(.0002,bulk_diam[i]*bulk_scene_to_m)
	var mu=maxf(.0001,liquid_viscosity) if liquid_viscosity>0. else .001
	# Eötvös/Reynolds/Morton regime-inspired visual deformation. Their
	# dimensions are consistent; the continuous fit is illustrative, not
	# a calibrated reproduction of Grace's regime map.
	# https://www.sciencedirect.com/science/article/pii/S0301932215002256
	var eo=maxf(0.,(bulk_density-1.2)*9.80665*d_m*d_m/maxf(.005,bulk_sigma))
	var re=bulk_density*maxf(0.,bubble_rise_speed[i]*bulk_scene_to_m)*d_m/mu
	var mo=9.80665*pow(mu,4.)/(maxf(1.,bulk_density)*pow(maxf(.005,bulk_sigma),3.))
	var flat=clampf(1.-.13*sqrt(eo)*smoothstep(2.,80.,re)/(1.+pow(mo*1e8,.18)),.60,1.)
	if bulk_pinned[i]>0:flat=.78
	var diam=bulk_diam[i]
	var rock=sin(bubble_clock*3.7+bubble_serial[i])*minf(.20,(1.-flat)*.7) if bulk_pinned[i]==0 else 0.
	return Basis(Vector3(cos(bubble_angles[i]),0.,sin(bubble_angles[i])),rock)*Basis.from_scale(Vector3(diam/sqrt(flat),diam*flat,diam/sqrt(flat)))
func advance_bulk(i:int,step:float,cells:Dictionary,cell_size:float)->int:
	if bulk_absorb_age[i]>=0.:
		bulk_absorb_age[i]+=step
		if bulk_absorb_age[i]>=ABSORB_DURATION:
			bubble_cycles[i]=1.;bulk_absorb_age[i]=-1.
		return 0
	var p=bulk_pos[i];var d=bulk_diam[i]
	bulk_dwell[i]+=step
	if bulk_pinned[i]>0:
		# Volume-proxy growth is proportional to actual phase activity.
		var supply=maxf(0.,boil_target)
		if supply>.015:
			d=pow(pow(d,3.)+pow(bulk_departure[i],3.)*step*supply*2.8,1./3.)
		elif bulk_dwell[i]>.6:
			# No perpetual pinned bubbles if heating stops.
			if d<bulk_departure[i]*.60:bubble_cycles[i]=1.;return 0
		p.y=fill_lo+d*.5+.002
		if d>=bulk_departure[i] or (supply<=.015 and bulk_dwell[i]>.6):
			bulk_pinned[i]=0;departures+=1;bulk_dwell[i]=0.
	else:
		var depth=maxf(.03,fill_level-fill_lo)
		var v=depth*lerpf(.32,.88,bubble_birth_strength[i])*rise_factor(liquid_viscosity,d/maxf(.02,bulk_departure[i]))
		v*=clampf(sqrt(maxf(1.,bulk_density)/997.),.78,1.22)
		bubble_rise_speed[i]=lerpf(bubble_rise_speed[i],v,1.-exp(-step/.18))
		p.y+=step*bubble_rise_speed[i]
		var frac=clampf((p.y-fill_lo)/depth,0.,1.)
		var center=Vector2(p.x,p.z);var radius=GEOM.radius_at(profile,p.y)
		var ang=angular_velocity(center.length()/maxf(.01,radius),bubble_spin(frac))
		center=center.rotated(ang*step)+Vector2(cos(bubble_serial[i]+bubble_clock*1.5),sin(bubble_serial[i]+bubble_clock*1.3))*.018*step
		p.x=center.x;p.z=center.y;bubble_angles[i]=fposmod(bubble_angles[i]+ang*step,TAU)
		var target=surface_height(center.length())
		if p.y+d*.48>=target:
			bulk_pos[i]=p;bulk_diam[i]=d;start_cap(i);return 1
		bubble_cycles[i]=clampf(frac*.75,.03,.75)
	# Containment uses adjoining profile heights to avoid wall penetration.
	var room=maxf(0.,minf(GEOM.radius_at(profile,p.y-d*.55),GEOM.radius_at(profile,p.y+d*.55))-d*.68-.008)
	var lateral=Vector2(p.x,p.z).limit_length(room);p.x=lateral.x;p.z=lateral.y
	bulk_pos[i]=p;bulk_diam[i]=d
	var key=Vector3i(floori(p.x/cell_size),floori(p.y/cell_size),floori(p.z/cell_size))
	var checks=0;var removed=0
	# bounded 3D neighborhood; only actual touching particles may combine
	for x in range(-1,2):
		if checks>=6 or removed>0:break
		for y in range(-1,2):
			if checks>=6 or removed>0:break
			for z in range(-1,2):
				for j in cells.get(key+Vector3i(x,y,z),[]):
					checks+=1
					if checks>6:break
					if bubble_cycles[j]>=.78125 or bulk_absorb_age[j]>=0. or p.distance_to(bulk_pos[j])>(d+bulk_diam[j])*.44:continue
					if bubble_rng.randf()>step*2.:continue
					var v1=pow(d,3.);var v2=pow(bulk_diam[j],3.);var merged=pow(v1+v2,1./3.)
					if merged>maxf(.13,bulk_departure[i]*1.8):continue
					bulk_diam[i]=merged
					if bulk_pinned[i]==0:bulk_pos[i]=(p*v1+bulk_pos[j]*v2)/(v1+v2)
					bubble_cycles[j]=1.;bulk_merges+=1;removed=1;break
				if checks>=6 or removed>0:break
	if not cells.has(key):cells[key]=[]
	cells[key].append(i)
	return -removed
func advance_bubble_flow(step:float):
	if bubbles==null:return
	var count=bubble_angles.size();var cap=mini(count,24) if rt_enabled else count
	var desired=clampi(ceili(bubble_target*cap),0,cap) if bubble_target>.015 else 0
	var bulk_cells:Dictionary={};var active=0
	# Sparse bounded contact grid. A cap only compares nearby cells, at
	# most one merge in a tick; no all-bubble pair sweep.
	var top_r=GEOM.radius_at(profile,fill_level)
	contact_count.fill(0.);contact_axis.fill(Vector2.ZERO)
	for i in count:
		var t=bubble_cycles[i]
		if t>=1.:continue
		if t<.78125:
			var result=advance_bulk(i,step,bulk_cells,maxf(.06,bulk_length_scene*2.8))
			if result<0:active+=result
		elif t<.9375:
			if foam_covers(surface_pos[i],surface_diam[i]):
				begin_foam_absorption(i,surface_pos[i],surface_diam[i]*.66);foam_surface_retired+=1;active+=1;continue
			surface_age[i]+=step
			var f=surface_age[i]/maxf(.001,surface_life[i])
			var drift=Vector2(cos(bubble_serial[i]+bubble_clock*.72),sin(bubble_serial[i]+bubble_clock*.57))*.018*viscosity_slip
			var p=surface_pos[i].rotated(angular_velocity(surface_pos[i].length()/maxf(.01,top_r),spin_surface)*step*.30)+drift*step
			# Approximate capillary attraction on wetting-compatible walls only;
			# meniscus sign is a visual proxy, not a universal interaction law.
			var radial=p.normalized()
			var wall_near=smoothstep(.15,.95,p.length()/maxf(.01,top_r))
			p+=radial*wall_attraction*(.018+.060*wall_near)*step
			surface_pos[i]=p.limit_length(maxf(0.,top_r-surface_diam[i]*.65-.01))
			if foam_covers(surface_pos[i],surface_diam[i]):
				begin_foam_absorption(i,surface_pos[i],surface_diam[i]*.66);foam_surface_retired+=1;active+=1;continue
			bubble_cycles[i]=.78125+.15625*minf(f,1.)
			if f>=1. and bulk_thermal_source[i]>0 and steam_hot_active:
				steam_pulse=minf(1.,steam_pulse+.22)
				if not desktop_aerosol and not rt_enabled and steam_plumes.size()<4:
					var plume_pos=surface_pos[i];steam_plumes.append({"pos":Vector3(plume_pos.x,maxf(surface_height(plume_pos.length()),foam_wall_floor(atan2(plume_pos.y,plume_pos.x)))+.02,plume_pos.y),"age":0.,"seed":bubble_rng.randf()})
			if f>=1.:surface_pops+=1
		else:
			# A newly covered ripple cannot persist above the liquid.
			if foam_covers(surface_pos[i],surface_diam[i]):bubble_cycles[i]=1.;surface_contacts.reset(i)
			else:bubble_cycles[i]=minf(1.,t+step*.0625/.30)
		if bubble_cycles[i]<1.:active+=1
	# Contact resolution after all independent advection, one shared
	# bounded grid for ordinary boiling and foam surface representatives.
	var free_caps=0
	for i in count:
		if bubble_cycles[i]>=.78125 and bubble_cycles[i]<.9375:free_caps+=1
	if free_caps>1:
		var eligible=PackedByteArray();eligible.resize(count)
		for i in count:
			if bubble_cycles[i]>=.78125 and bubble_cycles[i]<.9375:eligible[i]=1
		var before=surface_contacts.merge_count
		var solved=surface_contacts.step(surface_pos,surface_diam,eligible,surface_film,step,top_r,bulk_length_scene,viscosity_slip)
		surface_pos=solved.pos;surface_diam=solved.diam;contact_count=solved.contacts;contact_axis=solved.axes
		for i in solved.consumed:
			bubble_cycles[i]=1.;active-=1
		for i in solved.grown:
			# A large merged cap depletes its wet film and ruptures naturally.
			if surface_diam[i]>top_r*.24:
				surface_life[i]=minf(surface_life[i],surface_age[i]+lerpf(1.35,.20,smoothstep(top_r*.24,top_r*.60,surface_diam[i])))
		surface_merges+=surface_contacts.merge_count-before
	else:
		# No surface-pair grid/allocation in dense foam. Stale pairs cannot
		# remain attached to a future newly born ordinary cap.
		for i in count:surface_contacts.reset(i)
		surface_contacts.checks=0

	spawn_credit=minf(5.,spawn_credit+step*float(desired)*maxf(.14,bubble_rate)*1.7) if desired>active else 0.
	for i in cap:
		if desired<=active or spawn_credit<1.:break
		if bubble_cycles[i]<1.:continue
		bubble_cycles[i]=0.;bubble_birth_strength[i]=maxf(.03,bubble_target);bubble_angles[i]=bubble_rng.randf_range(0.,TAU)
		bubble_serial[i]=bubble_rng.randf_range(0.,TAU);bubble_angular_speed[i]=0.;bubble_rise_speed[i]=0.;surface_age[i]=0.
		birth_bulk(i)
		spawn_credit-=1.;active+=1
	bubble_alive=active
	update_particle_visibility()

func update_particle_visibility():
	if bubbles==null:return
	var alive_count=bubble_angles.size() if bubble_alive>0 else 0
	if alive_count==0:bubbles.multimesh.visible_instance_count=0;bubbles.hide()
	ripples.multimesh.visible_instance_count=0;ripples.hide()


func build(profile:PackedVector2Array,kind:int,fluid:ShaderMaterial,glass:ShaderMaterial):
	self.profile=profile;liquid_mat=fluid;glass_mat=glass;mobile=OS.has_feature("web") or OS.has_feature("mobile")
	desktop_aerosol=AEROSOL.desktop()
	condensation_kind=kind;wall_field.rng.seed=127+get_instance_id()%8192
	condensation_bands.resize(8);condensation_bands.fill(-1.)
	glass_mat.set_shader_parameter("wet_field",wall_field.texture);glass_mat.set_shader_parameter("wet_field_ready",true)
	glass_mat.set_meta("rt_condensation_grid",wall_field.packed)
	if kind!=4 and kind!=5:
		var m=StandardMaterial3D.new();m.albedo_color=Color(.98,.98,.98,.17);m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.roughness=.055;m.metallic_specular=.75;m.set_meta("rt_crystal_ior",1.333)
		var shape=ASSETS.sphere(.5,12 if mobile else 20,8 if mobile else 12)
		drop_mesh=MultiMeshInstance3D.new();drop_mesh.name="Interpolated condensation drops";drop_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=shape;batch.instance_count=COND_FIELD.DROP_LIMIT;batch.visible_instance_count=0
		drop_mesh.multimesh=batch;drop_mesh.material_override=m;add_child(drop_mesh);drop_mesh.hide()
	if kind==4:return
	if kind not in [5]:
		foam_fx=FOAM.new();add_child(foam_fx);foam_fx.build(profile)
	var lo=profile[0].x;var hi=profile[-1].x;var r=0.
	for p in profile:r=maxf(r,p.y)
	var image=Image.create(128,1,false,Image.FORMAT_R8)
	for i in 128:image.set_pixel(i,0,Color(GEOM.radius_at(profile,lerpf(lo,hi,float(i)/127.))/maxf(.001,r),0.,0.))
	var tex=ImageTexture.create_from_image(image)
	bm=material(tex,lo,hi,r,false);bm.set_shader_parameter("stateful_bulk",true);mm=material(tex,lo,hi,r,true)
	bubbles=instances(ASSETS.sphere(.5,16 if not mobile else 10,10 if not mobile else 6),24 if mobile else 48,bm,r,lo,hi)
	rm=material(tex,lo,hi,r,false);rm.set_shader_parameter("ring_mode",true)
	var ring_mesh=QuadMesh.new();ring_mesh.size=Vector2.ONE;ring_mesh.orientation=PlaneMesh.FACE_Y
	ripples=instances(ring_mesh,24 if mobile else 48,rm,r,lo,hi)
	bubble_angular_speed.resize(bubbles.multimesh.instance_count);bubble_rise_speed.resize(bubbles.multimesh.instance_count)
	bubble_angles.resize(bubbles.multimesh.instance_count);bubble_cycles.resize(bubbles.multimesh.instance_count);bubble_birth_strength.resize(bubbles.multimesh.instance_count)
	bulk_absorb_age.resize(bubble_angles.size());bulk_absorb_age.fill(-1.);bulk_pos.resize(bubble_angles.size());bulk_diam.resize(bubble_angles.size());bulk_departure.resize(bubble_angles.size());bulk_dwell.resize(bubble_angles.size());bulk_pinned.resize(bubble_angles.size());bulk_thermal_source.resize(bubble_angles.size());contact_axis.resize(bubble_angles.size());contact_count.resize(bubble_angles.size());surface_contacts.configure(bubble_angles.size());surface_pos.resize(bubble_angles.size());surface_age.resize(bubble_angles.size());surface_life.resize(bubble_angles.size());surface_diam.resize(bubble_angles.size());surface_film.resize(bubble_angles.size());bubble_serial.resize(bubble_angles.size())
	bubble_rng.seed=12317+get_instance_id()%1024
	var dome=ASSETS.open_cap(16 if mobile else 24,8)
	var cap_mat=ShaderMaterial.new();cap_mat.shader=preload("res://shaders/lab_bubble_cap_pt.gdshader") if preload("res://lab_pt_atlas.gd").active() else CAP_SHADER;cap_mat.render_priority=3
	web_domes=instances(dome,bubble_angles.size(),cap_mat,r,lo,hi)
	var ring_mat=ShaderMaterial.new();ring_mat.shader=preload("res://shaders/lab_bubble_cap_pt.gdshader") if preload("res://lab_pt_atlas.gd").active() else CAP_SHADER;ring_mat.set_shader_parameter("ring_mode",true);ring_mat.render_priority=4
	pop_rings=instances(ring_mesh,bubble_angles.size(),ring_mat,r,lo,hi)
	for i in bubble_angles.size():
		bubble_angles[i]=fposmod(float(i+1)*.381966,1.)*TAU;bubble_cycles[i]=1.;bubble_birth_strength[i]=0.
	if not mobile:
		var air=StandardMaterial3D.new();air.albedo_color=Color(.99,1.,1.,.04);air.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;air.roughness=.035;air.set_meta("rt_bubble",true)
		var cap=air.duplicate() as StandardMaterial3D;cap.set_meta("rt_bubble",false);cap.set_meta("rt_bubble_dome",true)
		rt_bubbles=ray_batch(ASSETS.sphere(.5,16,8),air,24)
		rt_domes=ray_batch(dome,cap,24)
	var quad=QuadMesh.new();quad.size=Vector2.ONE
	mist=instances(quad,6 if mobile else 12,mm,r,lo,hi)
	var plume_mat=material(tex,lo,hi,r,true);plume_mat.set_shader_parameter("stateful_plume",true);plume_mat.set_shader_parameter("activity",.20)
	plume_mesh=instances(quad,4,plume_mat,r,lo,hi)
	if kind not in [4,5]:
		var vm=material(tex,lo,hi,r,true);vm.set_shader_parameter("stateful_plume",true)
		vent_mist=instances(quad,4 if mobile else 8,vm,r,lo,hi)
		vent_mist.name="Moisture aerosol at open vent"
		vent_mist.custom_aabb=AABB(Vector3(-.8,hi,-.8),Vector3(1.6,1.8,1.6))
	if desktop_aerosol:
		headspace_volume=AEROSOL.new();add_child(headspace_volume);headspace_volume.build(2)
		if kind not in [4,5]:
			vent_volume=AEROSOL.new();add_child(vent_volume);vent_volume.build(0)


func ray_batch(mesh:Mesh,m:Material,count:int)->MultiMeshInstance3D:
	var node=MultiMeshInstance3D.new();var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=mesh;batch.use_colors=true;batch.instance_count=count;batch.visible_instance_count=0
	node.multimesh=batch;node.material_override=m;node.layers=0;add_child(node);node.hide();return node

func set_rt_enabled(on:bool):
	if rt_enabled==on:return
	rt_enabled=on
	if is_instance_valid(vent_volume):vent_volume.set_custom_rt(on)
	if is_instance_valid(headspace_volume):headspace_volume.set_custom_rt(on)
	if foam_fx!=null:foam_fx.set_rt_enabled(on)
	# The existing RTX volume integrator already traces headspace extinction.
	# Raster mist cards would be composited on top of that volume, without
	# the dielectric path or proper glass depth. Use one representation only.
	if on:
		steam_plumes.clear()
		if mist!=null:mist.hide();mist.multimesh.visible_instance_count=0
		if plume_mesh!=null:plume_mesh.hide();plume_mesh.multimesh.visible_instance_count=0
	if drop_mesh!=null:drop_mesh.layers=0 if on else 1
	if bubbles!=null:update_particle_visibility()
	update_ray_bubbles()
	if rt_bubbles!=null:
		if on:update_ray_bubbles()
		else:rt_bubbles.hide();rt_domes.hide();rt_bubbles.multimesh.visible_instance_count=0;rt_domes.multimesh.visible_instance_count=0

func update_ray_bubbles():
	if web_domes==null:return
	var web=web_domes.multimesh;var ring=pop_rings.multimesh;var bulk_web=bubbles.multimesh
	var a=rt_bubbles.multimesh if rt_bubbles!=null else null
	var b=rt_domes.multimesh if rt_domes!=null else null
	var ca=0;var cb=0;var cr=0
	if bubble_alive>0 and fill_level-fill_lo>=.025:
		var count=mini(24,bubble_cycles.size()) if rt_enabled else bubble_cycles.size()
		for i in count:
			var t=bubble_cycles[i]
			if t>=1.:continue
			if t<.78125:
				if bulk_absorb_scale(i)<.025:continue
				if surface_height(Vector2(bulk_pos[i].x,bulk_pos[i].z).length())<=fill_lo+.003:continue
				var pose=bulk_render_pose(i)
				# Final conservative guard shared by all actual instance lists; no
				# stale snapshot can place an ellipsoid in foam or above water.
				var extent_y=.5*Vector3(pose.basis.x.y,pose.basis.y.y,pose.basis.z.y).length()
				var extent_r=.5*maxf(pose.basis.x.length(),maxf(pose.basis.y.length(),pose.basis.z.length()))
				var lower_surface=surface_height(maxf(0.,Vector2(pose.origin.x,pose.origin.z).length()-extent_r))
				if pose.origin.y+extent_y>lower_surface+.00001 or pose.origin.y-extent_y<fill_lo-.00001:continue
				if rt_enabled and a!=null:a.set_instance_transform(ca,pose)
				else:
					bulk_web.set_instance_transform(ca,pose)
					bulk_web.set_instance_custom_data(ca,Color(fposmod(float(i+1)*.618034,1.),bubble_angles[i]/TAU,maxf(.08,t),bubble_birth_strength[i]))
				ca+=1
			else:
				var center=surface_pos[i]
				# Guard even paused/edited snapshots against showing a cap or
				# ripple inside the current foam footprint.
				if foam_covers(center,surface_diam[i]):continue
				var contact_height=surface_height(center.length())
				var curvature=maxf(0.,vortex_depth)/maxf(.001,vortex_radius*vortex_radius)
				var normal=Vector3(-2.*curvature*center.x,1.,-2.*curvature*center.y).normalized()
				var tilt=Basis(Quaternion(Vector3.UP,normal))
				var contact_lift=curvature*pow(surface_diam[i]*.62,2.)
				var pos=Vector3(center.x,contact_height+.001+contact_lift,center.y)
				var life=clampf(surface_age[i]/maxf(.001,surface_life[i]),0.,1.)
				var pop=clampf((t-.9375)/.0625,0.,1.)
				var diam=surface_diam[i];var seed=fposmod(bubble_serial[i]/TAU,1.)
				if t<.9375 or pop<.45:
					var size=diam*(1.-smoothstep(.05,.45,pop));var squeeze=clampf(1.-contact_count[i]*.09,.73,1.)
					var axis=contact_axis[i]
					var orientation=atan2(-axis.y,axis.x) if axis.length_squared()>.001 else seed*TAU
					var shape=tilt*Basis(Vector3.UP,orientation)*Basis.from_scale(Vector3(size*squeeze,size*.92,size/squeeze))
					var pose=Transform3D(shape,pos)
					var optical_strength=maxf(.08,surface_film[i])*lerpf(.45,1.,smoothstep(.035,.12,diam)) # a brief pure-liquid film may also interfere
					var data=Color(life,seed,optical_strength,pop)
					if rt_enabled and b!=null:
						b.set_instance_transform(cb,pose);b.set_instance_color(cb,Color(life,optical_strength,seed,1.))
					else:
						web.set_instance_transform(cb,pose);web.set_instance_custom_data(cb,data)
					cb+=1
				if pop>0.:
					ring.set_instance_transform(cr,Transform3D(tilt*Basis.from_scale(Vector3.ONE*diam*lerpf(1.,2.1,pop)),pos));ring.set_instance_custom_data(cr,Color(life,seed,surface_film[i],pop));cr+=1
	web.visible_instance_count=0 if rt_enabled else cb;web_domes.visible=not rt_enabled and cb>0
	ring.visible_instance_count=cr;pop_rings.visible=cr>0
	bulk_web.visible_instance_count=0 if rt_enabled else ca;bubbles.visible=not rt_enabled and ca>0
	if a!=null:a.visible_instance_count=ca if rt_enabled else 0;rt_bubbles.visible=rt_enabled and ca>0
	if b!=null:b.visible_instance_count=cb if rt_enabled else 0;rt_domes.visible=rt_enabled and cb>0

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
	var exchange=float(d.get("condensing",0.))
	var bubbling=clampf(float(d.get("boiling_visual",0.)),0.,1.)
	var condensation=1.-exp(-maxf(0.,exchange)/.035)
	var physical:Dictionary=d.get("phase_visual",{})
	return Vector3(bubbling,clampf(float(physical.get("headspace_water_mist",0.)),0.,1.),condensation)

# The normal scene shows only cooling moisture, not dry gases, pressure
# values or schematic arrows. Geometry stays outside the vent and is fixed
# capacity, with cheaper populations in the Web presets.
func update_vent_mist(dt:float):
	if is_instance_valid(vent_volume):
		if vent_mist!=null and vent_mist.visible:vent_mist.hide();vent_mist.multimesh.visible_instance_count=0
		# A continuous envelope, rather than separately spawned sprites.
		# Flow is the actual outward sum supplied by the common projection.
		vent_mist_density=lerpf(vent_mist_density,vent_mist_target,1.-exp(-dt*3.8))
		vent_flow_smooth=lerpf(vent_flow_smooth,vent_out_flow,1.-exp(-dt*4.5))
		var shape=AEROSOL.flow_shape(vent_flow_smooth,vent_mist_density)
		vent_mist_clock+=dt*lerpf(.65,2.10,1.-exp(-vent_flow_smooth/.12))
		if shape.z<.002:
			vent_volume.clear();return
		# The vent geometry/nearfield solver owns its outward +Y direction.
		# No native m/s value exists for this aggregate boundary; use actual
		# throughput to scale the optical length and advected shape.
		vent_volume.jet(Vector3(0.,vent_mouth,0.),Vector3.UP,shape.x,.025,shape.y,shape.z,vent_mist_clock)
		return
	if vent_mist==null:return
	if vent_mist_target<.001 and vent_mist_density<.001:
		if vent_mist.visible:vent_mist.hide();vent_mist.multimesh.visible_instance_count=0
		return
	vent_mist_density=lerpf(vent_mist_density,vent_mist_target,1.-exp(-dt*3.))
	vent_mist_clock+=dt*lerpf(.18,.48,vent_mist_density)
	vent_mist_tick+=dt
	if vent_mist_tick<.05:return
	vent_mist_tick=0.
	var batch=vent_mist.multimesh
	var count=batch.instance_count
	if OS.has_feature("web"):count=[0,2,3,4][LabShell.web_quality]
	if count==0:vent_mist.hide();batch.visible_instance_count=0;return
	var camera=get_viewport().get_camera_3d()
	var face=global_basis.inverse()*camera.global_basis if camera!=null else Basis.IDENTITY
	for i in count:
		var seed=fposmod(float(i+1)*.618034,1.)
		var age=fposmod(float(i)/count+vent_mist_clock,1.)
		var angle=seed*TAU+age*.9
		var lateral=age*age*lerpf(.14,.46,vent_mist_density)
		var pos=Vector3(cos(angle)*lateral,vent_mouth+.10+age*lerpf(.37,.95,vent_mist_density),sin(angle)*lateral)
		var size=lerpf(.11,.49,age)
		batch.set_instance_transform(i,Transform3D(face*Basis.from_scale(Vector3(size,size*1.35,size)),pos))
		batch.set_instance_custom_data(i,Color(seed,0.,age,1.))
	vent_mist.material_override.set_shader_parameter("activity",vent_mist_density*.8)
	vent_mist.material_override.set_shader_parameter("effect_clock",vent_mist_clock)
	batch.visible_instance_count=count;vent_mist.show()

func update_steam_plumes(dt:float):
	if plume_mesh==null:return
	var batch=plume_mesh.multimesh;var count=0
	var camera=get_viewport().get_camera_3d()
	var face=global_basis.inverse()*camera.global_basis if camera!=null else Basis.IDENTITY
	for p in steam_plumes:
		p["age"]=float(p["age"])+dt
		var age=float(p["age"])/1.15
		var pos:Vector3=p["pos"]
		pos.y+=dt*.16;pos.x+=sin(float(p["seed"])*TAU+age*3.)*.018*dt;p["pos"]=pos
		if age>=1. or pos.y>profile[-1].x-.03 or pos.y<foam_wall_floor(atan2(pos.z,pos.x)):continue
		var size=lerpf(.10,.24,age)
		batch.set_instance_transform(count,Transform3D(face*Basis.from_scale(Vector3(size,size*1.28,size)),pos))
		batch.set_instance_custom_data(count,Color(float(p["seed"]),0.,age,1.))
		count+=1
	steam_plumes=steam_plumes.filter(func(p):return float(p["age"])<1.15 and Vector3(p["pos"]).y<profile[-1].x-.03)
	batch.visible_instance_count=count;plume_mesh.visible=count>0
func update_wall_drops(alpha:float):
	if drop_mesh==null:return
	# Vapor condensate is a microfilm; geometry is reserved for a real wall inlet.
	if wall_field.drops.is_empty():
		drop_mesh.hide();drop_mesh.multimesh.visible_instance_count=0;return
	var batch=drop_mesh.multimesh;var count=0
	for d in wall_field.drops:
		if OS.has_feature("web") and count>=[0 if wall_feed_flux<=0. else 2,5,8,10][LabShell.web_quality]:break
		var sample=wall_field.render_drop(d,alpha);var uv=Vector2(sample.x,sample.y);var y=uv.y*condensation_extent
		var volume=sample.z
		if volume<=.00000005:continue
		var r=clampf(wall_field.radius(volume),.003,.065)
		var angle=uv.x*TAU-PI;var radial=Vector3(cos(angle),0.,sin(angle))
		var wall_r=GEOM.radius_at(profile,y)
		if y<=foam_wall_floor(angle) or wall_r<r:continue
		# Volume-equivalent spherical-cap footprint from the registered
		# contact angle: wetting oil spreads thin, nonwetting water beads.
		var theta=tan(deg_to_rad(clampf(drop_contact_angle,8.,155.))*.5)
		var base=clampf(pow(6.*volume/(PI*theta*(3.+theta*theta)),1./3.),r*.65,r*2.45)
		var height=clampf(base*theta,r*.22,r*1.85)
		var center=radial*maxf(0.,wall_r-height*.22)+Vector3.UP*y
		var velocity=lerpf(float(d.get("prior_velocity",d["velocity"])),float(d["velocity"]),alpha)
		var ca=drop_mu*velocity*bulk_scene_to_m/maxf(.005,drop_sigma)
		var stretch=1.+clampf(sqrt(maxf(0.,ca))*.8,0.,.24)
		var shape=Basis(Vector3.UP,PI*.5-angle)*Basis.from_scale(Vector3(base*2./sqrt(stretch),base*2.*stretch,height*1.5))
		batch.set_instance_transform(count,Transform3D(shape,center));count+=1
	if batch.visible_instance_count!=count:batch.visible_instance_count=count
	if drop_mesh.visible!=(count>0):drop_mesh.visible=count>0
func foam_wall_floor(angle:float)->float:
	return foam_fx.boundary_at(angle) if is_instance_valid(foam_fx) and foam_fx.boundary_active else fill_level
func update_foam_vapor_boundary():
	if condensation_kind==4:return
	var floor_y=fill_level
	var offsets=PackedFloat32Array([0.,0.,0.,0.,0.,0.])
	if is_instance_valid(foam_fx) and foam_fx.boundary_active:
		floor_y=foam_fx.vapor_floor();offsets=foam_fx.boundary_offsets
	var world_floor=global_position.y+floor_y
	if absf(world_floor-last_vapor_floor)>.001 or offsets!=last_foam_offsets:
		last_vapor_floor=world_floor;last_foam_offsets=offsets.duplicate()
		glass_mat.set_shader_parameter("condensation_floor",world_floor)
		glass_mat.set_shader_parameter("foam_boundary_a",Vector3(offsets[0],offsets[1],offsets[2]))
		glass_mat.set_shader_parameter("foam_boundary_b",Vector3(offsets[3],offsets[4],offsets[5]))
		# Six 3-bit contour bins plus a five-bit haze value fit the RT
		# descriptor's existing float. No new ray queries or geometry.
		var packed=0
		for i in 6:packed|=clampi(roundi(offsets[i]/.016),0,7)<<(i*3)
		glass_mat.set_meta("rt_foam_boundary",packed)
		if mist!=null:
			mm.set_shader_parameter("foam_boundary_a",Vector3(offsets[0],offsets[1],offsets[2]))
			mm.set_shader_parameter("foam_boundary_b",Vector3(offsets[3],offsets[4],offsets[5]))
	if mist!=null:configure(mist,mm,floor_y,profile[-1].x,steam_density)

func advance_wall_film(dt:float):
	if condensation_bands.size()!=8:return
	wall_field.tick(dt,condensation_bands,condensation_flux,condensation_available,0. if condensation_kind==4 else (foam_fx.vapor_floor() if is_instance_valid(foam_fx) and foam_fx.boundary_active else fill_level),condensation_extent,condensation_radius,condensation_release,condensation_kind not in [4,5],drop_mobility,wall_feed_flux,.22,1. if drop_name=="Water" else .08)
	# Condenser jacket coordinates use the same map but no vertical bead geometry.
	glass_mat.set_shader_parameter("wet_film_clear",.82 if drop_name!="Water" and not drop_name.is_empty() else 0.)
	glass_mat.set_meta("rt_clear_film",.82 if drop_name!="Water" and not drop_name.is_empty() else 0.)

func render_wall_film(alpha:float):
	if wall_field.render_map(alpha):glass_mat.set_meta("rt_condensation_grid",wall_field.packed.duplicate())
	wet=wall_field.render_peak
	if absf(wet-last_wet)>.003 or (wet<.002 and last_wet!=0.):
		last_wet=wet if wet>=.002 else 0.;glass_mat.set_shader_parameter("condensation",last_wet)
	update_wall_drops(alpha)
func refresh(d:Dictionary,lo:float,level:float,hi:float,enabled:bool,kind:int,wall:PackedFloat32Array=PackedFloat32Array(),wall_only=false,wetting:Dictionary={}):
	var c=cues(d);shown=enabled;fill_lo=lo;fill_level=level;var previous_target=bubble_target
	glass_mat.set_shader_parameter("bulk_floor",lo)
	boil_target=c.x;pump_target=maxf(float(d.get("aeration_activity",0.)),clampf(float(d.get("reaction_gas_mmol_s",0.))*6.,0.,1.))
	bubble_target=maxf(boil_target,pump_target) if enabled and not wall_only and level-lo>.025 and bubbles!=null else 0.
	if bubble_target>.65 and previous_target<.20:spawn_credit=maxf(spawn_credit,5.)
	haze_target=c.y if enabled and not wall_only and hi-level>.06 else 0.
	var vapor=COND_FIELD.vapor_bands(d,wall)
	vent_mist_target=clampf(float(vapor.get("vent_water_mist",0.)),0.,1.) if enabled and bool(d.get("normal_phase_visual",false)) and int(d.get("closure",1))==0 else 0.
	vent_out_flow=maxf(0.,float(vapor.get("vent_out_mmol_s",0.))) if vent_mist_target>0. else 0.
	vent_mouth=float(d.get("vent_mouth_y",hi))
	condensation_bands=vapor["bands"]
	var maximum=0.
	for x in condensation_bands:maximum=maxf(maximum,x)
	steam_hot_active=bool(enabled and c.x>.015 and c.y>.005 and float(d.get("temperature",25.))>55.)
	wet_target=maximum if enabled else 0.
	runoff_target=TUBE_CONTENT.flow_activity(maxf(0.,float(d.get("condensing_ml_s",0.)))) if enabled else 0.
	glass_mat.set_shader_parameter("wet_cold",Vector3(maxf(0.,condensation_bands[0]),maxf(0.,condensation_bands[4]),maxf(0.,condensation_bands[7])))
	condensation_extent=2.75 if kind==4 else maxf(.1,hi)
	glass_mat.set_shader_parameter("wet_extent",condensation_extent)
	spin_target=clampf(float(d.get("swirl",0.)),0.,1.) if enabled else 0.
	# Strict solver properties have priority. A sourced pure-liquid reference
	# supplies a fixed visual proxy when no temperature model applies.
	var bulk=BULK.bulk_reference(d)
	liquid_viscosity=float(d.get("liquid_viscosity_pa_s",-1.))
	if liquid_viscosity<=0.:liquid_viscosity=float(bulk.get("dynamic_viscosity_pa_s",-1.))
	var optics=BULK.pure_reference(d)
	surface_ior=clampf(float(optics.get("ior",1.333)),1.01,2.5)
	if web_domes!=null:web_domes.material_override.set_shader_parameter("film_ior",surface_ior)
	if rt_bubbles!=null:rt_bubbles.material_override.set_meta("rt_bubble_ior",surface_ior)
	if rt_domes!=null:rt_domes.material_override.set_meta("rt_bubble_ior",surface_ior)
	viscosity_target=rise_factor(liquid_viscosity)
	# Illustrative capillary ripple driven by the existing liquid viscosity.
	# Tiny normal movement (ambient vibration), not circulation or new mass.
	var mobility=clampf(pow(.001/maxf(.0001,liquid_viscosity),.2),.12,1.25) if liquid_viscosity>0. else .45
	var surface_radius=maxf(.01,GEOM.radius_at(profile,level)) if not profile.is_empty() else .5
	# Pair-specific wetting wins over bulk references. Unknown contact angles
	# remain neutral, not inferred from viscosity or a hydrocarbon label.
	var sigma=maxf(.001,float(wetting.get("surface_tension_n_m",bulk.get("surface_tension_n_m",.05))))
	surface_sigma=sigma;wall_attraction=clampf(cos(deg_to_rad(float(wetting.get("angle",90.)))),0.,1.)
	# Persistent/stabilized foam is independent of bulk viscosity, tension and
	# IOR. A future explicit pure-material film coefficient can opt in; an
	# unknown mixture is not a linear blending rule. Demo proxy is explicit.
	soaplike_bubbles=bool(d.get("soaplike_bubbles",false))
	film_strength=clampf(float(d.get("film_stability",0.)),0.,1.)
	if film_strength<=0.:film_strength=clampf(float(bulk.get("film_stability",0.)),0.,1.)
	var density=maxf(1.,float(wetting.get("density_kg_m3",bulk.get("density_kg_m3",997.))))
	var physical_scale=pow(maxf(.001,float(d.get("capacity",350.)))*.000001/maxf(.0001,GEOM.volume_until(profile,profile[-1].x)),1./3.) if not profile.is_empty() else .095
	var lc_m=sqrt(sigma/maxf(1.,density-1.2)/9.80665)
	var lc_scene=maxf(.0001,float(wetting.get("length_scene",lc_m/physical_scale)))
	var scene_to_m=float(wetting.get("capillary_length_m",lc_m))/lc_scene
	bulk_sigma=sigma;bulk_density=density;bulk_length_scene=lc_scene;bulk_scene_to_m=scene_to_m;bulk_contact_angle=float(wetting.get("angle",34.))
	if foam_fx!=null:
		foam_fx.refresh(d,lo,level,hi,vortex_rim if vortex_depth>.0001 else level,enabled and not wall_only and kind not in [4,5],0. if soaplike_bubbles else film_strength,liquid_viscosity,sigma,wall_attraction,surface_ior)
	condensation_radius=maxf(.08,GEOM.radius_at(profile,lerpf(level,hi,.5))) if not profile.is_empty() else .5
	var ml_to_scene=.000001/maxf(.000000001,pow(scene_to_m,3.))
	var actual_cond=maxf(0.,float(d.get("condensing_ml_s",0.)))
	var vapor_ml=maxf(0.,float(vapor.get("gas_ml",0.)))
	# Local supersaturated vapor may wet a cooler glass even during net
	# evaporation. The available solver gas inventory bounds the allocation.
	condensation_available=(vapor_ml+actual_cond*.5)*ml_to_scene if enabled else 0.
	condensation_flux=(actual_cond+vapor_ml*maximum*.13)*ml_to_scene if enabled else 0.
	wall_feed_flux=maxf(0.,float(d.get("wall_feed_ml_s",0.)))*ml_to_scene
	var feed_name=str(d.get("wall_feed_material",""))
	var candidate=feed_name if wall_feed_flux>0. and not feed_name.is_empty() else str(vapor.get("condensing_material",""))
	if candidate.is_empty():candidate=str(vapor.get("dominant",""))
	if not candidate.is_empty():drop_name=candidate
	var pure={"keys":[drop_name],"phases":[0],"amounts":[1.]}
	var ref=BULK.bulk_reference(pure)
	var wet_ref=preload("res://lab_wetting.gd").profile(pure,str(d.get("wall_surface","clean-borosilicate-glass")),GEOM.volume_until(profile,profile[-1].x)) if not profile.is_empty() else {}
	drop_contact_angle=float(wet_ref.get("angle",90.))
	drop_mu=maxf(.0001,float(ref.get("dynamic_viscosity_pa_s",.001)))
	drop_sigma=maxf(.005,float(wet_ref.get("surface_tension_n_m",ref.get("surface_tension_n_m",.05))))
	var rho=maxf(1.,float(wet_ref.get("density_kg_m3",ref.get("density_kg_m3",997.))))
	var drop_lc=sqrt(drop_sigma/maxf(1.,rho-1.2)/9.80665)/maxf(.001,scene_to_m)
	var hysteresis=clampf(.12+.004*drop_contact_angle,.12,.72)
	condensation_release=clampf(drop_lc*sqrt(hysteresis)*.48,.012,.022)
	drop_mobility=clampf(pow(.001/drop_mu,.35)*sqrt(rho/997.)*(1.15-.003*drop_contact_angle),.045,1.7)
	if drop_mesh!=null:drop_mesh.material_override.set_meta("rt_crystal_ior",clampf(float(ref.get("refractive_index",1.333)),1.01,2.5))
	# Capillary-gravity dispersion: omega²=(g*k+sigma/rho*k³)*tanh(k*h).
	# The visual clock is deliberately slowed/capped to avoid aliased flicker.
	# Pinned-contact-line, low-amplitude approximation; not a new CFD field.
	var wavelength=clampf(surface_radius*scene_to_m*.45,.004,.025)
	var k=TAU/wavelength
	var depth_m=maxf(.00001,(level-lo)*scene_to_m)
	var omega=sqrt((9.80665*k+sigma/density*k*k*k)*tanh(k*depth_m))
	var frequency=clampf(omega*.018,.8,3.8)
	var edge=clampf(2.*lc_scene/surface_radius,.09,.38)
	surface_micro=.010*mobility*clampf(sqrt(.072/sigma),.55,1.35) if enabled and not wall_only and kind not in [4,5] and level-lo>.00005 else 0.
	liquid_mat.set_shader_parameter("surface_micro",surface_micro)
	liquid_mat.set_shader_parameter("surface_micro_frequency",frequency)
	liquid_mat.set_shader_parameter("surface_micro_edge",edge)
	if bubbles!=null:
		configure(bubbles,bm,lo,level,strength)
		configure(ripples,rm,lo,level,strength)
		update_particle_visibility()
		configure(mist,mm,level,hi,steam_density)
	liquid_mat.set_shader_parameter("boil_strength",strength)
	if not enabled:
		wet=0.;wet_target=0.;runoff=0.;runoff_target=0.;haze=0.;haze_target=0.;steam_density=0.;glass_mat.set_shader_parameter("condensation",0.);glass_mat.set_shader_parameter("wet_runoff",0.);glass_mat.set_meta("rt_haze",0.);last_wet=0.
	if kind==4:glass_mat.set_shader_parameter("condensation_floor",-100.)
	else:update_foam_vapor_boundary()

func configure(node:MultiMeshInstance3D,mat:ShaderMaterial,lo:float,hi:float,value:float):
	# Fixed population for the soft mist envelope; avoid popping cards as a
	# snapshot crosses a ceil(activity*N) boundary. Shader alpha fades the lot.
	var count=0 if value<.002 or (node==mist and (rt_enabled or desktop_aerosol)) else node.multimesh.instance_count
	if node==bubbles or node==ripples:
		mat.set_shader_parameter("phase_bottom",lo);mat.set_shader_parameter("phase_top",hi);mat.set_shader_parameter("activity",value)
		return
	if node.visible!=(count>0):node.visible=count>0
	if node.multimesh.visible_instance_count!=count:node.multimesh.visible_instance_count=count
	if count==0:return
	mat.set_shader_parameter("phase_bottom",lo);mat.set_shader_parameter("phase_top",hi);mat.set_shader_parameter("activity",value)

# Surface events only accompany an accepted condensed-phase delivery into
# an existing liquid. Two bounded wakes share the existing optical payload.
func dose_impact(center:Vector2,intensity:float,solid:bool):
	if fill_level-fill_lo<=.00005:return
	var radius=GEOM.radius_at(profile,fill_level)
	if radius<=.002:return
	var position=center.limit_length(radius*.75)
	var strength=clampf(intensity,.02,1.)
	var reach=minf(radius*.82,lerpf(.085,.24,strength))
	if dose_impacts.size()>=2:dose_impacts.pop_front()
	dose_impacts.append({"center":position,"strength":strength,"age":0.,"reach":reach,"life":1.8 if solid else 1.25})
	dose_was_active=true;dose_impact_count+=1
	# Only the closest existing surface bubbles are burst or displaced.
	# The solver-produced gas source and normal birth population are unchanged.
	if bubbles!=null and bubble_alive>0:
		var popped=0
		for i in bubble_cycles.size():
			if bubble_cycles[i]<.78125 or bubble_cycles[i]>=.9375:continue
			var d=surface_pos[i]-position;var distance=d.length()
			if distance<reach*.48 and popped<4:
				bubble_cycles[i]=.9375;popped+=1
			elif distance<reach:
				var axis=d.normalized() if distance>.001 else Vector2.RIGHT
				surface_pos[i]=(surface_pos[i]+axis*(reach-distance)*.55).limit_length(maxf(0.,radius-surface_diam[i]*.65-.01))
		dose_burst_count+=popped
	if foam_fx!=null:foam_fx.set_dose_spot(position,strength,reach)

func has_dose_wake()->bool:return dose_was_active or not dose_impacts.is_empty()
func dose_wakes()->Array:
	var values=[]
	for d in dose_impacts:
		var age=float(d.age);var life=float(d.life);var center:Vector2=d.center
		var amplitude=float(d.strength)*exp(-age*1.9)*(1.-smoothstep(life*.65,life,age))
		# Negative amplitude encodes an impulse, rather than a continuously
		# travelling skater wake, in the shared four-float material payload.
		values.append(Vector4(center.x,center.y,-amplitude,age))
	dose_was_active=not dose_impacts.is_empty()
	return values
func age_dose_wakes(dt:float):
	if dose_impacts.is_empty():return
	for d in dose_impacts:d.age=float(d.age)+dt
	dose_impacts=dose_impacts.filter(func(d):return float(d.age)<float(d.life))
	if foam_fx!=null and dose_impacts.is_empty():foam_fx.clear_dose_spot()

func tick(dt:float,paused:bool,rate:float):
	if not shown:return
	if not paused:
		age_dose_wakes(dt)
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
	if not paused and foam_fx!=null:
		foam_fx.advance(minf(dt*1.25,dt*maxf(.20,rate)),boil_target,spin_surface)
	rt_tick+=dt
	if rt_tick>=.0167:
		rt_tick=0.
		if not paused and (bubble_target>.015 or bubble_alive>0):advance_bubble_flow(flow_dt)
		flow_dt=0.;update_ray_bubbles()
	if not paused:
		var visual_step=minf(dt*1.25,dt*maxf(.20,rate))
		steam_pulse=maxf(0.,steam_pulse-visual_step*.48)
		update_vent_mist(visual_step)
		haze=lerpf(haze,haze_target,1.-exp(-visual_step/0.55))
		steam_density=lerpf(steam_density,minf(.85,haze+(0. if desktop_aerosol else steam_pulse*.085)),1.-exp(-visual_step/.32))
		# The RTX pass integrates this continuous density through the actual
		# refracted headspace. No independent quads over the ray-traced glass.
		glass_mat.set_meta("rt_haze",0. if is_instance_valid(headspace_volume) else steam_density)
		update_foam_vapor_boundary()
		if is_instance_valid(headspace_volume):
			if steam_density<.002:headspace_volume.clear()
			else:
				headspace_tick+=dt
				if headspace_tick>=.06:
					headspace_tick=0.
					var floor_y=fill_level
					if is_instance_valid(foam_fx) and foam_fx.boundary_active:
						floor_y=foam_fx.vapor_floor()
						for offset in foam_fx.boundary_offsets:floor_y=maxf(floor_y,foam_fx.vapor_floor()+offset)
					headspace_volume.headspace(profile,floor_y+.012,profile[-1].x-.015,steam_density*.54)
		if not desktop_aerosol and not rt_enabled and (not steam_plumes.is_empty() or (plume_mesh!=null and plume_mesh.visible)):update_steam_plumes(visual_step)
		if wet_target>.001 or wall_feed_flux>0. or wall_field.visual_volume>.0000001 or wet>.001:
			condensation_tick=minf(FILM_STEP*2.,condensation_tick+visual_step)
			while condensation_tick>=FILM_STEP:
				advance_wall_film(FILM_STEP);condensation_tick-=FILM_STEP
			render_wall_film(clampf(condensation_tick/FILM_STEP,0.,1.))
	if wet_target>.001 or wet>.001 or runoff>.001:
		if not paused:
			runoff=lerpf(runoff,runoff_target,1.-exp(-dt*(1.9 if runoff_target>runoff else .55)))
			glass_mat.set_shader_parameter("wet_runoff",runoff)

	if paused or (surface_micro<.001 and bubble_alive==0 and strength<.015 and steam_density<.002 and wet<.002 and float(liquid_mat.get_meta("rt_swirl",0.))<.015):return
	clock+=minf(dt*1.25,dt*maxf(.20,rate))
	if bubble_alive>0 and bm!=null:bm.set_shader_parameter("effect_clock",clock)
	liquid_mat.set_shader_parameter("effect_clock",clock)
	glass_mat.set_shader_parameter("bulk_clock",clock)
	if steam_density>=.002 and mm!=null:mm.set_shader_parameter("effect_clock",clock);plume_mesh.material_override.set_shader_parameter("effect_clock",clock)
	if wet>=.002 or steam_density>=.002:glass_mat.set_shader_parameter("effect_clock",clock)
