extends Node3D
## One old-style cool-daylight fluorescent fixture. Authentic T8 proportions
## are based on LUMILUX 36W/865 (1200 x 26 mm, 6500 K, 3150 lm, G13).
## The game's scene has artistic scale and lighting units, not calibrated lux.
## No electrical simulation or instructions; this is a finite visual startup.
const ASSETS=preload("res://lab_assets.gd")
const ROOM_LAYER=512
const COOL_DAYLIGHT=Color("dbeaff")
const T8_LENGTH=4.10
const T8_DIAMETER=T8_LENGTH*26./1200.
const T8_RADIUS=T8_DIAMETER*.5
# Three samples along the luminous length approximate a linear source in
# both ray tracers (neither accepts native AreaLight3D as an RT light today).
const TOTAL_LIGHT_ENERGY=16.5
const NATIVE_TUBE_EMISSION=.78
const LEGACY_TUBE_EMISSION=1.0
const HIT_BOUNDS=AABB(Vector3(-2.18,-.15,-.11),Vector3(4.36,.30,.38))
enum PowerState { OFF, STARTING, ON }
signal starter_pulse(index:int)
signal power_changed(on:bool)
var enabled=false
var state=PowerState.OFF
var startup_duration=0.
var elapsed=0.
var brightness=0.
var startup_windows:Array[Vector3]=[]
var pulse_cursor=0
var tube_material:StandardMaterial3D
var electrode_material:StandardMaterial3D
var lights:Array[SpotLight3D]=[]
var last_electrode=-1.
var native_pt=false
var rng=RandomNumberGenerator.new()
var built=false
var fixture_geometry:Node3D
func _ready():set_process(false)
func _material(color:Color,roughness:float,metallic:float=0.)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=color;m.roughness=roughness;m.metallic=metallic;return m
func _mesh(n:String,shape:Mesh,at:Vector3,mat:Material,dynamic=false)->MeshInstance3D:
	var mesh=MeshInstance3D.new();mesh.name=n;mesh.mesh=shape;mesh.position=at;mesh.material_override=mat
	mesh.layers=1 if dynamic else 1|ROOM_LAYER
	if dynamic:mesh.add_to_group(&"rt_dynamic")
	fixture_geometry.add_child(mesh);return mesh
func _box(n:String,size:Vector3,at:Vector3,mat:Material)->MeshInstance3D:
	return _mesh(n,ASSETS.rounded_box(size),at,mat)
func _cylinder(n:String,radius:float,length:float,at:Vector3,mat:Material,dynamic=false)->MeshInstance3D:
	var m=CylinderMesh.new()
	m.top_radius=radius;m.bottom_radius=radius;m.height=length;m.radial_segments=32;m.rings=1
	var node=_mesh(n,m,at,mat,dynamic);node.rotation.z=PI*.5;return node
func build(native=false):
	if built:return
	built=true;native_pt=native;rng.randomize()
	fixture_geometry=Node3D.new();fixture_geometry.name="Daylight fixture geometry";add_child(fixture_geometry)
	var enamel=_material(Color("d5d5cb"),.52)
	var socket=_material(Color("eee5d5"),.60)
	var aluminum=_material(Color("a5aaa9"),.35,1.)
	var aged=_material(Color("8b8b81"),.70)
	# A shallow channel and reflector, closed holder blocks, G13 endcaps.
	_box("Painted steel T8 fixture channel",Vector3(4.32,.195,.105),Vector3(0.,.035,0.),enamel)
	_box("Enamel reflector backing",Vector3(4.22,.16,.035),Vector3(0.,.028,.058),enamel)
	for side in [-1.,1.]:
		var lip=_box("Reflector folded lip",Vector3(4.22,.044,.13),Vector3(0,side*.098,.078),enamel)
		lip.rotation.x=side*.31
		_box("G13 ceramic lamp holder",Vector3(.15,.146,.158),Vector3(side*2.08,0.,.115),socket)
		_cylinder("Crimped aluminium tube cap",T8_RADIUS*1.08,.074,Vector3(side*2.012,0.,.186),aluminum)
		# Visible mounting screw at the edge of each bracket.
		var screw=CylinderMesh.new();screw.top_radius=.016;screw.bottom_radius=.016;screw.height=.012;screw.radial_segments=12
		var screw_mesh=_mesh("Mounting screw",screw,Vector3(side*2.125,.07,.07),aged);screw_mesh.rotation.x=PI*.5
	# Frosted phosphor glass is opaque/diffuse when unpowered, reflective,
	# dielectric, and only the actual luminophore has emission. End bands can
	# briefly show weak electrode preheat instead of making the sockets glow.
	tube_material=_material(Color("e7e9e3"),.43)
	tube_material.emission_enabled=true;tube_material.emission=COOL_DAYLIGHT;tube_material.emission_energy_multiplier=0.
	electrode_material=_material(Color("dddcd2"),.48)
	electrode_material.emission_enabled=true;electrode_material.emission=COOL_DAYLIGHT;electrode_material.emission_energy_multiplier=0.
	var tube=_cylinder("Frosted fluorescent phosphor glass",T8_RADIUS,3.87,Vector3(0.,0.,.186),tube_material,true)
	tube.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1.,1.]:
		var band=_cylinder("Visible preheat end glass",T8_RADIUS,.062,Vector3(side*1.961,0.,.186),electrode_material,true)
		band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Three soft positional samples, not an added duplicate global light.
	# Direction follows the fixture reflector outward/down toward the bench.
	for j in 3:
		var light=SpotLight3D.new();light.name="Cool daylight tube sample %d"%(j+1)
		light.position=Vector3((float(j)-1.)*1.34,-.034,.29)
		light.basis=Basis.looking_at(Vector3(0.,-.67,1.).normalized(),Vector3.UP)
		light.light_color=COOL_DAYLIGHT;light.light_energy=0.;light.spot_range=18.
		light.spot_angle=76.;light.spot_angle_attenuation=1.05;light.spot_attenuation=1.25
		light.light_size=.38;light.shadow_enabled=j==1
		# Avoid a fake point-light reflection over the actual luminous strip.
		light.light_specular=0.
		add_child(light);lights.append(light);light.hide()
	_set_output(0.,0.)
	set_process(false)
func set_native_pt(on:bool):
	native_pt=on
	# The explicit positional lights carry almost all incident illumination;
	# the real tube contributes visible/reflected radiance, not a duplicate
	# high-energy set of extra emitters. PT calibrations do not change state.
	if tube_material!=null:tube_material.emission_energy_multiplier=brightness*(NATIVE_TUBE_EMISSION if native_pt else LEGACY_TUBE_EMISSION)
	if electrode_material!=null and brightness>.0:electrode_material.emission_energy_multiplier=tube_material.emission_energy_multiplier
func is_stable()->bool:return state==PowerState.ON
func power_snapshot()->Dictionary:
	return {"enabled":enabled,"state":int(state),"starting":state==PowerState.STARTING,"stable":is_stable(),"brightness":brightness,"elapsed":elapsed,"duration":startup_duration,"pulses":startup_windows.duplicate(),"native_pt":native_pt}
func toggle(start_seed:int=-1):set_power(not enabled,start_seed)
func set_power(on:bool,start_seed:int=-1):
	if on==enabled:return
	enabled=on;elapsed=0.;pulse_cursor=0;startup_windows.clear()
	if not on:
		state=PowerState.OFF;startup_duration=0.;set_process(false);_set_output(0.,0.);power_changed.emit(false);return
	state=PowerState.STARTING
	if start_seed>=0:rng.seed=start_seed
	else:rng.randomize()
	startup_duration=rng.randf_range(1.5,2.0)
	var count=rng.randi_range(2,3)
	var interval=(startup_duration-.48)/float(count)
	for i in count:
		var start=.19+interval*float(i)+rng.randf_range(-.04,.045)
		var width=rng.randf_range(.070,.115)
		startup_windows.append(Vector3(start,width,rng.randf_range(.70,.94)))
	_set_output(0.,.12);set_process(true);power_changed.emit(true)
func _set_output(value:float,preheat:float):
	var b=clampf(value,0.,1.);var end_glow=clampf(preheat,0.,1.)
	var brightness_changed=absf(brightness-b)>.00001
	if brightness_changed:
		brightness=b
		if tube_material!=null:tube_material.emission_energy_multiplier=b*(NATIVE_TUBE_EMISSION if native_pt else LEGACY_TUBE_EMISSION)
		for light in lights:
			light.light_energy=TOTAL_LIGHT_ENERGY*b/float(lights.size());light.visible=b>.001
	if absf(last_electrode-end_glow)>.00001 or brightness_changed:
		last_electrode=end_glow
		if electrode_material!=null:
			electrode_material.emission=COOL_DAYLIGHT if b>.001 else Color("ff9c4f")
			electrode_material.emission_energy_multiplier=maxf(b*(NATIVE_TUBE_EMISSION if native_pt else LEGACY_TUBE_EMISSION),end_glow*.22)
func advance_startup(dt:float):
	if state!=PowerState.STARTING or dt<=0. or not is_finite(dt):return
	elapsed=minf(startup_duration,elapsed+dt)
	# The schedule was generated once at switch-on, so it is deterministic
	# across frame rates and benchmark seeds. The signal may be used for a
	# starter sound independently without changing the lighting schedule.
	while pulse_cursor<startup_windows.size() and elapsed>=startup_windows[pulse_cursor].x:
		starter_pulse.emit(pulse_cursor);pulse_cursor+=1
	if elapsed>=startup_duration:
		state=PowerState.ON;_set_output(1.,0.);set_process(false);return
	var light=0.
	for pulse in startup_windows:
		var t=(elapsed-pulse.x)/pulse.y
		if t>=0. and t<=1.:
			light=maxf(light,pulse.z*smoothstep(0.,.12,t)*(1.-smoothstep(.72,1.,t)))
	var preheat=.1+.22*smoothstep(0.,startup_duration,elapsed)
	_set_output(light,preheat if light<.01 else 0.)
func _process(dt:float):advance_startup(dt)
func set_fixture_visible(on:bool):
	if fixture_geometry!=null:fixture_geometry.visible=on
func hit(camera:Camera3D,point:Vector2,touch=false)->Dictionary:
	if not built or camera==null or not fixture_geometry.is_visible_in_tree():return {}
	var origin=camera.project_ray_origin(point);var direction=camera.project_ray_normal(point)
	var local_ray=global_transform.basis.inverse()*direction
	var hit_pos=HIT_BOUNDS.intersects_ray(to_local(origin),local_ray)
	if hit_pos is Vector3:
		var distance=(to_global(hit_pos)-origin).dot(direction)
		if distance>0.:return {"distance":distance}
	if not touch or camera.is_position_behind(global_position):return {}
	# A narrow finger-only screen-space margin around the real long tube;
	# the caller still compares nearest vessel/fixture occlusion.
	var a=camera.unproject_position(to_global(Vector3(-T8_LENGTH*.5,0.,.186)))
	var b=camera.unproject_position(to_global(Vector3(T8_LENGTH*.5,0.,.186)))
	var nearest=Geometry2D.get_closest_point_to_segment(point,a,b)
	if point.distance_to(nearest)>12.:return {}
	var distance=(global_position-origin).dot(direction)
	return {"distance":distance} if distance>0. else {}
