extends Node3D
## Render-only adjustable gooseneck lamp. Its pose never affects chemistry.
const HOSE=preload("res://lab_hose.gd")
const LABWARE=preload("res://labware_models.gd")
var head:Node3D
var neck:MeshInstance3D
var switch:MeshInstance3D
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
var lamp_energy=3.0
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
	var enamel=material(Color("354641"),.29,.35);var nickel=material(Color("8c9892"),.29,.78);var rubber=material(Color("242824"),.73)
	cylinder(self,.46,.51,.08,Vector3(0,.01,0),rubber)
	cylinder(self,.44,.49,.13,Vector3(0,.102,0),enamel)
	cylinder(self,.12,.19,.16,Vector3(0,.216,0),nickel)
	button_mat=material(Color("c38a46"),.25);button_mat.emission_enabled=true;button_mat.emission=Color("f9ba6a");button_mat.emission_energy_multiplier=.25
	switch=cylinder(self,.08,.08,.055,Vector3(.27,.192,.12),button_mat)
	head=Node3D.new();head.name="Lamp head";add_child(head);head.position=Vector3(1.43,3.54,.48)
	var shade=Node3D.new();head.add_child(shade);shade.rotation.x=-PI/2.
	var profile=PackedVector2Array([Vector2(-.29,.11),Vector2(-.25,.18),Vector2(-.12,.28),Vector2(.13,.36),Vector2(.26,.39),Vector2(.28,.38),Vector2(.27,.35),Vector2(.12,.33),Vector2(-.12,.25),Vector2(-.23,.15),Vector2(-.27,.10)])
	mesh(shade,LABWARE.lathe_path(profile,48),Vector3.ZERO,enamel)
	var collar=cylinder(shade,.13,.14,.12,Vector3(0,-.31,0),nickel)
	var interior=material(Color("dbc6aa"),.38,.22)
	var inside=PackedVector2Array([Vector2(-.22,.14),Vector2(-.12,.25),Vector2(.12,.329),Vector2(.268,.349)])
	mesh(shade,LABWARE.lathe_path(inside,40),Vector3.ZERO,interior)
	bulb_mat=material(Color("fce4c5"),.31);bulb_mat.emission_enabled=true;bulb_mat.emission=Color("ffc17b")
	var sphere=SphereMesh.new();sphere.radius=.13;sphere.height=.26
	bulb=mesh(head,sphere,Vector3(0,0,-.12),bulb_mat);bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light=SpotLight3D.new();light.name="Warm adjustable desk lamp";head.add_child(light);light.position=Vector3(0.,0.,-.32);light.light_color=Color("ffb663");light.spot_range=17.;light.spot_angle=61.;light.spot_angle_attenuation=1.2;light.spot_attenuation=.75;light.shadow_enabled=true;light.light_size=.22
	neck=MeshInstance3D.new();neck.material_override=nickel;add_child(neck)
	set_pose();set_power(true)
func set_power(on:bool):
	enabled=on;light.light_energy=lamp_energy if on else 0.
	bulb_mat.emission_energy_multiplier=2.15 if on else 0.
	bulb_mat.albedo_color=Color("fce4c5") if on else Color("8a8275")
	button_mat.emission_energy_multiplier=.42 if on else 0.
	button_mat.albedo_color=Color("c38a46") if on else Color("514535")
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
	if is_finite(b) and b<h:return {"part":1,"distance":b}
	if is_finite(h):return {"part":2,"distance":h}
	return {}
func handle_mouse(event:InputEvent,camera:Camera3D,allowed:bool,occlusion:float)->bool:
	if event is InputEventMouseButton:
		if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:return false
		if not event.pressed:
			if drag!=0:drag=0;set_pose();return true
			return false
		if not allowed:return false
		var pick=hit(camera,event.position)
		if pick.is_empty() or float(pick["distance"])>occlusion:return false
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
	# A 50 Hz incandescent lamp has 100 Hz optical ripple; the filament
	# integrates that. Never sample 100 Hz at display FPS (alias/flicker).
	# Render only a slow, subtle voltage-envelope approximation, bounded
	# to +/- 1.8%; no high contrast or rapid flashes.
	if enabled and subtle_lamp_variation:
		filament_clock+=dt;filament_update+=dt
		var envelope=1.+.010*sin(TAU*.29*filament_clock)+.008*sin(TAU*.47*filament_clock+1.1)
		filament_flux=lerpf(filament_flux,envelope,1.-exp(-dt/.24))
		if filament_update>=.12:
			filament_update=0.;light.light_energy=lamp_energy*filament_flux;bulb_mat.emission_energy_multiplier=2.15*filament_flux
	if aim.distance_to(desired_aim)<.001:return
	aim=aim.slerp(desired_aim,1.-exp(-dt*9.)).normalized()
	set_pose()
