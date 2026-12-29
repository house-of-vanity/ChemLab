extends Node3D
## Render-only adjustable gooseneck lamp. Its pose never affects chemistry.
const HOSE=preload("res://lab_hose.gd")
const LABWARE=preload("res://labware_models.gd")
var head:Node3D
var neck:MeshInstance3D
var switch:MeshInstance3D
var uv_switch:MeshInstance3D
var uv_switch_mat:StandardMaterial3D
var uv_bulb:MeshInstance3D
var uv_bulb_mat:StandardMaterial3D
var uv_light:SpotLight3D
var uv_enabled=true
const UV_WAVELENGTH_NM=365.
var bulb:MeshInstance3D
var light:SpotLight3D
var bulb_mat:StandardMaterial3D
var button_mat:StandardMaterial3D
var enabled=true
var drag=0
var drag_plane:Plane
var grab_offset=Vector3.ZERO
var aim=Vector3(.63,-.69,.34).normalized()
var desired_aim=aim
var last_neck=Vector3.INF
var last_aim=Vector3.INF
var lamp_energy=3.4
const LAMP_WARM=Color("ff9f4b")
const LAMP_DIM=Color("ff873a")
var filament_rng=RandomNumberGenerator.new()
var next_dip=18.
var dip_started=-100.
var dip_duration=2.2
var dip_depth=.20
var filament_clock=0.
var filament_flux=1.
var filament_update=0.
var subtle_lamp_variation=true
const BASE_TOP=Vector3(0.,.20,0.)

func material(color:Color,rough:float,metallic=0.)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=color;m.roughness=rough;m.metallic=metallic;return m
func mesh(parent:Node3D,shape:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var node=MeshInstance3D.new();node.mesh=shape;node.material_override=m;node.position=p;parent.add_child(node);return node
func cylinder(parent:Node3D,r0:float,r1:float,h:float,p:Vector3,m:Material)->MeshInstance3D:
	var c=CylinderMesh.new();c.top_radius=r0;c.bottom_radius=r1;c.height=h;c.radial_segments=32;c.rings=2;return mesh(parent,c,p,m)
func build():
	filament_rng.randomize();next_dip=filament_rng.randf_range(12.,24.)
	var enamel=material(Color("354641"),.29,.35);var nickel=material(Color("8c9892"),.29,.78);var rubber=material(Color("242824"),.73)
	cylinder(self,.46,.51,.08,Vector3(0,.01,0),rubber)
	cylinder(self,.44,.49,.13,Vector3(0,.102,0),enamel)
	cylinder(self,.12,.19,.16,Vector3(0,.216,0),nickel)
	button_mat=material(Color("c38a46"),.25);button_mat.emission_enabled=true;button_mat.emission=Color("f9ba6a");button_mat.emission_energy_multiplier=.25
	switch=cylinder(self,.08,.08,.055,Vector3(.27,.192,.12),button_mat)
	uv_switch_mat=material(Color("6950a6"),.25);uv_switch_mat.emission_enabled=true;uv_switch_mat.emission=Color("a58cf9")
	uv_switch=cylinder(self,.08,.08,.055,Vector3(-.27,.192,.12),uv_switch_mat)
	head=Node3D.new();head.name="Lamp head";add_child(head);head.position=Vector3(1.43,3.54,.48)
	var shade=Node3D.new();head.add_child(shade);shade.rotation.x=-PI/2.
	var profile=PackedVector2Array([Vector2(-.29,.11),Vector2(-.25,.18),Vector2(-.12,.28),Vector2(.13,.36),Vector2(.26,.39),Vector2(.28,.38),Vector2(.27,.35),Vector2(.12,.33),Vector2(-.12,.25),Vector2(-.23,.15),Vector2(-.27,.10)])
	mesh(shade,LABWARE.lathe_path(profile,48),Vector3.ZERO,enamel)
	var collar=cylinder(shade,.13,.14,.12,Vector3(0,-.31,0),nickel)
	var interior=material(Color("dbc6aa"),.38,.22)
	var inside=PackedVector2Array([Vector2(-.22,.14),Vector2(-.12,.25),Vector2(.12,.329),Vector2(.268,.349)])
	mesh(shade,LABWARE.lathe_path(inside,40),Vector3.ZERO,interior)
	bulb_mat=material(Color("fce4c5"),.31);bulb_mat.emission_enabled=true;bulb_mat.emission=Color("ffb369")
	var sphere=SphereMesh.new();sphere.radius=.13;sphere.height=.26
	bulb=mesh(head,sphere,Vector3(0,0,-.12),bulb_mat);bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light=SpotLight3D.new();light.name="Warm adjustable desk lamp";head.add_child(light);light.position=Vector3(0.,0.,-.32);light.light_color=LAMP_WARM;light.spot_range=17.;light.spot_angle=65.;light.spot_angle_attenuation=1.2;light.spot_attenuation=.75;light.shadow_enabled=true;light.light_size=.36
	# Visible violet leakage is only a proxy for invisible UV excitation.
	uv_light=SpotLight3D.new();uv_light.name="UV violet leakage";head.add_child(uv_light);uv_light.position=light.position;uv_light.light_color=Color(.48,.20,1.);uv_light.spot_range=9.;uv_light.spot_angle=58.;uv_light.spot_angle_attenuation=1.4;uv_light.spot_attenuation=1.2;uv_light.shadow_enabled=true;uv_light.light_size=.20
	uv_bulb_mat=material(Color("5225a4"),.32);uv_bulb_mat.emission_enabled=true;uv_bulb_mat.emission=Color("a67aff")
	var led=SphereMesh.new();led.radius=.069;led.height=.138;uv_bulb=mesh(head,led,Vector3(.17,0.,-.27),uv_bulb_mat);uv_bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	neck=MeshInstance3D.new();neck.material_override=nickel;add_child(neck)
	set_pose();set_power(true);set_uv_power(true)
func set_power(on:bool):
	enabled=on;light.light_energy=lamp_energy if on else 0.
	filament_flux=1.;light.light_color=LAMP_WARM
	bulb_mat.emission_energy_multiplier=2.15 if on else 0.
	bulb_mat.albedo_color=Color("fce4c5") if on else Color("8a8275")
	button_mat.emission_energy_multiplier=.42 if on else 0.
	button_mat.albedo_color=Color("c38a46") if on else Color("514535")
func set_uv_power(on:bool):
	uv_enabled=on
	if is_instance_valid(uv_light):uv_light.light_energy=.30 if on else 0.
	if uv_switch_mat!=null:uv_switch_mat.emission_energy_multiplier=.70 if on else 0.
	if uv_bulb_mat!=null:uv_bulb_mat.emission_energy_multiplier=1.5 if on else 0.
func uv_irradiance(point:Vector3)->float:
	if not uv_enabled or not is_instance_valid(uv_light):return 0.
	var offset=point-uv_light.global_position;var distance=offset.length()
	if distance<.08 or distance>=uv_light.spot_range:return 0.
	var cosine=offset.normalized().dot(-uv_light.global_basis.z)
	var cutoff=cos(deg_to_rad(uv_light.spot_angle))
	var cone=pow(clampf((cosine-cutoff)/(1.-cutoff),0.,1.),uv_light.spot_angle_attenuation)
	# Dimensionless excitation field: inverse square with finite source size,
	# normalized for gameplay; independent of violet visible leakage energy.
	return clampf(cone*12./(1.+distance*distance),0.,1.)
func set_pose():
	head.look_at(head.global_position+aim,Vector3.UP)
	if last_neck.distance_to(head.position)<.022 and last_aim.distance_to(aim)<.035:return
	last_neck=head.position;last_aim=aim
	var finish=head.position+head.basis.z*.36
	var control_a=BASE_TOP+Vector3.UP*minf(2.4,head.position.y*.86)
	var control_b=finish+head.basis.z*.75
	var points=PackedVector3Array()
	for i in 25:
		var t=float(i)/24.;var u=1.-t
		points.append(BASE_TOP*u*u*u+control_a*3.*u*u*t+control_b*3.*u*t*t+finish*t*t*t)
	neck.mesh=HOSE.tube(points,.062,16)
func hit_sphere(camera:Camera3D,pos:Vector2,center:Vector3,r:float)->float:
	var o=camera.project_ray_origin(pos);var d=camera.project_ray_normal(pos)
	var v=center-o;var t=v.dot(d)
	if t<=0.:return INF
	var q=v.length_squared()-t*t
	if q>r*r:return INF
	return t-sqrt(maxf(0.,r*r-q))
func hit(camera:Camera3D,pos:Vector2)->Dictionary:
	var h=hit_sphere(camera,pos,head.global_position,.46)
	var b=hit_sphere(camera,pos,switch.global_position,.14)
	var u=hit_sphere(camera,pos,uv_switch.global_position,.14)
	if is_finite(u) and u<minf(h,b):return {"part":3,"distance":u}
	if is_finite(b) and b<h:return {"part":1,"distance":b}
	if is_finite(h):return {"part":2,"distance":h}
	return {}
func begin_head_drag(camera:Camera3D,pos:Vector2):
	drag=1;drag_plane=Plane(camera.global_basis.z,head.global_position)
	var point=drag_plane.intersects_ray(camera.project_ray_origin(pos),camera.project_ray_normal(pos))
	grab_offset=head.global_position-point if point is Vector3 else Vector3.ZERO
func move_head_drag(camera:Camera3D,pos:Vector2):
	var point=drag_plane.intersects_ray(camera.project_ray_origin(pos),camera.project_ray_normal(pos))
	if point is Vector3:
		var p=to_local(point+grab_offset);p.y=clampf(p.y,1.55,4.7);p.x=clampf(p.x,-.75,3.6);p.z=clampf(p.z,-1.7,2.1)
		head.position=BASE_TOP+(p-BASE_TOP).limit_length(4.55)
	set_pose()
func end_head_drag():
	if drag==1:drag=0;set_pose()
func handle_mouse(event:InputEvent,camera:Camera3D,allowed:bool,occlusion:float)->bool:
	if event is InputEventMouseButton:
		if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:return false
		if not event.pressed:
			if drag!=0:drag=0;set_pose();return true
			return false
		if not allowed:return false
		var pick=hit(camera,event.position)
		if pick.is_empty() or float(pick["distance"])>occlusion:return false
		if pick["part"]==3:
			if event.button_index==MOUSE_BUTTON_LEFT:set_uv_power(not uv_enabled);return true
			return false
		if pick["part"]==1:
			if event.button_index==MOUSE_BUTTON_LEFT:set_power(not enabled);return true
			return false
		drag=1 if event.button_index==MOUSE_BUTTON_LEFT else 2
		drag_plane=Plane(camera.global_basis.z,head.global_position)
		var point=drag_plane.intersects_ray(camera.project_ray_origin(event.position),camera.project_ray_normal(event.position))
		grab_offset=head.global_position-point if point is Vector3 else Vector3.ZERO
		return true
	if event is InputEventMouseMotion and drag!=0:
		if drag==1:
			var point=drag_plane.intersects_ray(camera.project_ray_origin(event.position),camera.project_ray_normal(event.position))
			if point is Vector3:
				var p=to_local(point+grab_offset);p.y=clampf(p.y,1.55,4.7);p.x=clampf(p.x,-.75,3.6);p.z=clampf(p.z,-1.7,2.1)
				head.position=BASE_TOP+(p-BASE_TOP).limit_length(4.55)
		else:
			pass # The sandbox supplies the actual point under the cursor.
		set_pose();return true
	return false

func set_aim_target(point:Vector3):
	var v=point-head.global_position
	if v.length()<.48:return
	var target=v.normalized()
	if absf(target.y)>.995:
		var xz=Vector3(aim.x,0.,aim.z).normalized()
		if xz.length_squared()<.01:xz=Vector3.RIGHT
		target=(xz*.10+Vector3.UP*signf(target.y)).normalized()
	desired_aim=target

func _process(dt:float):
	if head==null:return
	# The fast mains ripple is averaged by the hot filament and the render
	# frame. Model only a small, irregular, slow voltage envelope and rare
	# single smooth brownouts, never a repeated high-contrast flash.
	if enabled and subtle_lamp_variation:
		filament_clock+=dt;filament_update+=dt
		if filament_clock>=next_dip:
			dip_started=filament_clock;dip_depth=filament_rng.randf_range(.15,.24);dip_duration=filament_rng.randf_range(1.7,2.7)
			next_dip=filament_clock+filament_rng.randf_range(22.,58.)
		var phase=clampf((filament_clock-dip_started)/dip_duration,0.,1.)
		var dip=dip_depth*pow(sin(PI*phase),2.)
		var envelope=1.+.017*sin(TAU*.78*filament_clock)+.008*sin(TAU*.41*filament_clock+1.1)+.004*sin(TAU*.19*filament_clock+2.)-dip
		filament_flux=lerpf(filament_flux,envelope,1.-exp(-dt/.16))
		if filament_update>=.12:
			filament_update=0.;light.light_energy=lamp_energy*filament_flux;bulb_mat.emission_energy_multiplier=2.15*filament_flux
			light.light_color=LAMP_WARM.lerp(LAMP_DIM,clampf((1.-filament_flux)*1.6,0.,.42))
	if aim.distance_to(desired_aim)<.001:return
	aim=aim.slerp(desired_aim,1.-exp(-dt*9.)).normalized()
	set_pose()
