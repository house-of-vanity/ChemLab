extends Node3D
## Qualitative classroom animation only. Its progress has no chemical units,
## cannot change the real inventory, and is not a measured reaction duration.
const GEOM=preload("res://vessel_geometry.gd")
const COMPOSITION=preload("res://lab_composition.gd")
const AEROSOL=preload("res://lab_aerosol_volume.gd")
const CYCLES=12
var rock:MeshInstance3D
var rock_mat:StandardMaterial3D
var trails:Array[MeshInstance3D]=[]
var trail_age:Array[float]=[]
var bubbles:Array[MeshInstance3D]=[]
var haze:Array[MeshInstance3D]=[]
var progress=0.
var active=false
var ever_started=false
var clock=0.
var drop=0.
var trail_credit=0.
var cursor=0
var pos=Vector2.ZERO
var velocity=Vector2(.6,.4)
var profile:PackedVector2Array
var reference_ratio=.89
var last_surface=0.
var reference_size=.1
var species=""
var visual_intensity=1.
var rng=RandomNumberGenerator.new()
var steer=0.
var target_steer=0.
var next_turn=0.
var wake_strength=0.
var smoke_age:Array[float]=[]
var smoke_origin:Array[Vector3]=[]
var smoke_drift:Array[Vector2]=[]
var smoke_cursor=0
var smoke_credit=0.
var films:Array[MeshInstance3D]=[]
var flame_outer:MeshInstance3D
var flame_inner:MeshInstance3D
var glow:OmniLight3D
var reaction_confirmed=false
var fume_volume
var fume_strength=0.
var fume_clock=0.

func material(c:Color,metallic_value:float=0.)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.metallic=metallic_value;m.roughness=.38
	if c.a<1.:
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.set_meta("rt_gas_diagnostic",true)
	return m
func instance(mesh:Mesh,m:StandardMaterial3D)->MeshInstance3D:
	var n=MeshInstance3D.new();n.mesh=mesh;n.material_override=m;add_child(n);n.hide();return n
func build(p:PackedVector2Array):
	profile=p
	rock_mat=material(Color(.69,.72,.74),.85);rock_mat.emission_enabled=true;rock_mat.emission=Color(.66,.38,.16);rock_mat.emission_energy_multiplier=0.
	rock=instance(COMPOSITION.granule_mesh(),rock_mat)
	var ring=TorusMesh.new();ring.inner_radius=.90;ring.outer_radius=1.;ring.rings=24;ring.ring_segments=6
	var sphere=SphereMesh.new();sphere.radial_segments=10;sphere.rings=5;sphere.radius=.5;sphere.height=1.
	for i in CYCLES:
		var t=instance(ring,material(Color(.85,.92,.95,.20)));t.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;trails.append(t);trail_age.append(1.)
		var b=instance(sphere,material(Color(.82,.93,.97,.55)));b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;bubbles.append(b)
	if AEROSOL.desktop():
		fume_volume=AEROSOL.new();add_child(fume_volume);fume_volume.build(1)
	else:
		for i in 8:
			var h=instance(sphere,material(Color(.90,.93,.96,.08)));h.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;haze.append(h);smoke_age.append(1.);smoke_origin.append(Vector3.ZERO);smoke_drift.append(Vector2.ZERO)
	# Stylized, non-explosive reaction cue. Only an accepted symbolic ledger
	# event can enable it; it is not a flame-temperature calculation.
	var outer=material(Color(.64,.31,.96,.24));outer.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;outer.emission_enabled=true;outer.emission=Color(.72,.41,1.);outer.emission_energy_multiplier=.9
	var inner=material(Color(.99,.89,.98,.50));inner.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;inner.emission_enabled=true;inner.emission=Color(1.,.84,.99);inner.emission_energy_multiplier=1.1
	flame_outer=instance(sphere,outer);flame_inner=instance(sphere,inner)
	for f in [flame_outer,flame_inner]:f.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow=OmniLight3D.new();glow.light_color=Color(.78,.54,1.);glow.omni_range=.7;glow.light_energy=0.;glow.shadow_enabled=false;add_child(glow)
	for i in CYCLES:
		var f=instance(sphere,material(Color(.91,.95,.94,.10)));f.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;films.append(f)
func start(level:float,density_ratio:float,name:String,style:String="lively",slot:int=0,confirmed=false,visual_scale=1.)->bool:
	if active or profile.size()<2 or level<=profile[0].x+.02:return false
	var rad=GEOM.radius_at(profile,level)
	if rad<.04:return false
	last_surface=level;reference_ratio=clampf(density_ratio,.05,.99);reference_size=clampf(rad*.22,.035,.15)*clampf(visual_scale,.25,1.)
	visual_intensity=.58 if style=="subdued" else 1.
	var side=1. if slot%2==0 else -1.
	pos=Vector2(rad*-.23*side,rad*.17*side);velocity=Vector2(.73*side,.41*side).normalized()*rad*2.*visual_intensity
	species=name;reaction_confirmed=confirmed;flame_outer.hide();flame_inner.hide();glow.light_energy=0.;clock=0.;drop=.65;progress=0.;trail_credit=0.;cursor=0;active=true;ever_started=true;rock.show()
	rng.seed=12371+slot*137;steer=0.;target_steer=0.;next_turn=0.;wake_strength=0.;smoke_credit=0.;smoke_cursor=0
	for i in haze.size():smoke_age[i]=1.;haze[i].hide()
	fume_strength=0.;fume_clock=0.
	if is_instance_valid(fume_volume):fume_volume.clear()
	for i in trails.size():trail_age[i]=1.;trails[i].hide();films[i].hide()
	return true
func water_y(level:float,p:Vector2,vortex:float)->float:
	var radius=maxf(.01,GEOM.radius_at(profile,level));return level-maxf(0.,vortex)*(1.-pow(clampf(p.length()/radius,0.,1.),2.))
func tick(dt:float,paused:bool,rate:float,level:float,vortex:float):
	if not ever_started:return
	if level<=profile[0].x+.01:
		active=false;rock.hide();wake_strength=0.;for_clear();return
	var step=0. if paused else clampf(dt*rate,0.,.20)
	last_surface=level
	if active and step>0.:
		clock+=step;drop=maxf(0.,drop-step*1.7)
		if drop<=0.:
			# A fixed artistic animation curve; deliberately independent of mass,
			# temperature, pressure, or actual reactive-gas generation.
			progress=minf(1.,progress+step*.16)
			var rad=GEOM.radius_at(profile,level);var size=reference_size*pow(maxf(.0001,1.-progress),.3333)
			if clock>=next_turn:
				target_steer=rng.randf_range(-4.2,4.2);next_turn=clock+rng.randf_range(.18,.62)
			steer=lerpf(steer,target_steer,1.-exp(-step*8.))
			var limit=maxf(.003,rad-size*.65-.015)
			var near_wall=smoothstep(.70,1.,pos.length()/limit)
			var desired=velocity.rotated(steer*step).normalized() - pos.normalized()*near_wall*.22
			var speed=rad*lerpf(2.7,.74,progress)*visual_intensity*(1.+.25*sin(clock*7.4)+.12*sin(clock*13.))
			velocity=velocity.lerp(desired.normalized()*speed,1.-exp(-step*10.))
			pos+=velocity*step
			if pos.length()>limit:
				var normal=pos.normalized();pos=normal*limit
				if velocity.dot(normal)>0.:velocity-=normal*velocity.dot(normal)*1.5
			wake_strength=lerpf(wake_strength,(1.-progress)*.8*visual_intensity,1.-exp(-step*7.))
			trail_credit+=step
			if trail_credit>.10:
				trail_credit=0.;var t=trails[cursor];trail_age[cursor]=0.;t.position=Vector3(pos.x,water_y(level,pos,vortex)+.004,pos.y);t.show()
				var f=films[cursor];f.position=t.position;f.rotation.y=atan2(velocity.x,velocity.y);f.show();cursor=(cursor+1)%trails.size()
			if progress>=1.:active=false;rock.hide()
	if not active:wake_strength=lerpf(wake_strength,0.,1.-exp(-step*3.))
	if active:
		var size=reference_size*pow(maxf(.0001,1.-progress),.3333)
		var y=water_y(level,pos,vortex)+size*.46*COMPOSITION.immersion_offset(reference_ratio)+drop*drop+.006
		rock.position=Vector3(pos.x,y+.006*sin(clock*13.),pos.y);rock.rotation=Vector3(sin(clock*4.)*.18,clock*2.7,cos(clock*5.)*.18);rock.scale=Vector3(size,size*.85,size)
		rock_mat.emission_energy_multiplier=.24*visual_intensity*(.65+.35*sin(clock*11.))*sin(PI*progress) if drop<=0. else 0.
	for i in trails.size():
		var t=trails[i];trail_age[i]=minf(1.,trail_age[i]+step*.82);var age=trail_age[i]
		var rad=GEOM.radius_at(profile,level);var room=maxf(0.,rad-Vector2(t.position.x,t.position.z).length()-.012);var radius=minf(room,reference_size*lerpf(.18,1.9,age))
		t.visible=age<1. and radius>.005
		if t.visible:
			t.position.y=water_y(level,Vector2(t.position.x,t.position.z),vortex)+.005;t.scale=Vector3(radius,.008,radius)
			var m=t.material_override as StandardMaterial3D;m.albedo_color.a=.18*(1.-age)
		var f=films[i];f.visible=t.visible
		if f.visible:
			f.position.y=t.position.y+.001;f.scale=Vector3(radius*.28,.004,radius*.92);f.material_override.albedo_color.a=.10*(1.-age)*(1.-age)
	var cue=active and drop<=0. and progress<.99
	var flame_cue=cue and reaction_confirmed and species=="Potassium"
	flame_outer.visible=flame_cue;flame_inner.visible=flame_cue
	if flame_cue:
		var gain=clampf((1.-progress)*smoothstep(0.,.07,progress),0.,1.)
		var flutter=.76+.18*sin(clock*19.)+.06*cos(clock*31.)
		var width=reference_size*.72*gain
		var height=reference_size*1.8*gain*flutter
		var p=Vector3(pos.x,water_y(level,pos,vortex)+reference_size*.12,pos.y)
		flame_outer.position=p+Vector3.UP*height*.47;flame_outer.scale=Vector3(width,height,width)
		flame_inner.position=p+Vector3.UP*height*.27;flame_inner.scale=Vector3(width*.49,height*.53,width*.49)
		glow.position=p+Vector3.UP*height*.25;glow.light_energy=.22*gain*flutter
	else:glow.light_energy=0.
	for i in bubbles.size():
		var b=bubbles[i];b.visible=cue
		if not cue:continue
		var t=fposmod(clock*2.4+float(i)/bubbles.size(),1.);var theta=float(i)*2.399963
		var p=pos+Vector2(cos(theta),sin(theta))*reference_size*lerpf(.2,1.05,t);var limit=maxf(.001,GEOM.radius_at(profile,level)-.022)
		if p.length()>limit:p=p.normalized()*limit
		var size=.013+reference_size*.24*sin(PI*t)*(1.-progress*.75)
		b.position=Vector3(p.x,water_y(level,p,vortex)+size*.13,p.y);b.scale=Vector3(size,size*.64,size)
		var m=b.material_override as StandardMaterial3D;m.albedo_color.a=.65*sin(PI*t)*visual_intensity
	if is_instance_valid(fume_volume):
		# Existing formal classroom event only. Neither the released hydrogen
		# nor an unconfirmed animation manufactures real particulate matter.
		var want=(1.-progress)*visual_intensity*.54 if cue and reaction_confirmed else 0.
		fume_strength=lerpf(fume_strength,want,1.-exp(-step*4.))
		fume_clock+=step
		if fume_strength>.002:
			var outlet=Vector3(pos.x,water_y(level,pos,vortex)+reference_size*.15,pos.y)
			var axis=Vector3(velocity.x*.13,1.,velocity.y*.13).normalized()
			var head=maxf(0.,profile[-1].x-outlet.y)
			var bore=maxf(.005,GEOM.radius_at(profile,outlet.y)-pos.length())
			var max_radius=minf(reference_size*.76,bore*.76)
			if head>.045 and max_radius>.015:fume_volume.jet(outlet,axis,minf(head*.75,reference_size*3.8),.012,max_radius,fume_strength,fume_clock)
			else:fume_volume.clear()
		else:fume_volume.clear()
		for h in haze:h.hide()
		return
	if cue and step>0.:
		smoke_credit+=step
		if smoke_credit>.13:
			smoke_credit=0.;smoke_age[smoke_cursor]=0.
			smoke_origin[smoke_cursor]=Vector3(pos.x,water_y(level,pos,vortex)+reference_size*.12,pos.y)
			smoke_drift[smoke_cursor]=velocity.normalized()*.07+Vector2(rng.randf_range(-.04,.04),rng.randf_range(-.04,.04))
			smoke_cursor=(smoke_cursor+1)%haze.size()
	for i in haze.size():
		smoke_age[i]=minf(1.,smoke_age[i]+step*.95);var t=smoke_age[i];var h=haze[i];h.visible=t<1.
		if not h.visible:continue
		var drift=smoke_drift[i]*t;var origin=smoke_origin[i]
		var size=reference_size*lerpf(.28,.92,t)
		h.position=origin+Vector3(drift.x,reference_size*2.7*t,drift.y)
		h.scale=Vector3(size,size*1.7,size)
		var m=h.material_override as StandardMaterial3D;m.albedo_color.a=.13*sin(PI*t)*(1.-t)*visual_intensity
func optical_wake()->Vector4:
	return Vector4(pos.x,pos.y,wake_strength,clock)
func set_aerosol_custom_rt(on:bool):
	if is_instance_valid(fume_volume):fume_volume.set_custom_rt(on)
func for_clear():
	if is_instance_valid(fume_volume):fume_volume.clear()
	for n in trails:n.hide()
	for n in bubbles:n.hide()
	for n in haze:n.hide()
	for n in films:n.hide()
	if flame_outer!=null:flame_outer.hide();flame_inner.hide();glow.light_energy=0.
