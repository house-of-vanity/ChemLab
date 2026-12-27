extends Node3D
const ASSETS=preload("res://lab_assets.gd")
# Plot the calculated transient velocity profile between two no-slip plates.
var world
var cam:Camera3D
var bands:Array[MeshInstance3D]=[]
var band_mats:Array[StandardMaterial3D]=[]
var temp:HSlider
var mixture:HSlider
var speed:HSlider
var pause_button:Button
var readings:Label
var time_label:Label
var profile_label:Label
var paused=true
var refresh=0.
var yaw=.28
var pitch=.24
var distance=10.8
func _ready():
	if not ClassDB.class_exists("MaterialWorld"):push_error("MaterialWorld missing");get_tree().quit(1);return
	world=ClassDB.instantiate("MaterialWorld");build_scene();build_ui();update_camera();update_visuals()
	if "--materials-smoke" in OS.get_cmdline_user_args():
		world.set_material(25.,0.);world.advance(.5);var a:PackedFloat32Array=world.stats();var u:PackedFloat32Array=world.profile();world.set_material(25.,.95);world.advance(.5);var b:PackedFloat32Array=world.stats();var v:PackedFloat32Array=world.profile();var ok=a[3]>990. and b[3]>a[3] and b[4]>a[4]*100. and v[10]>u[10] and v[20]>.019;print("MATERIALS_SMOKE ",ok," water=",a," mixed=",b);get_tree().quit(0 if ok else 2)
	if "--materials-preview" in OS.get_cmdline_user_args():mixture.value=.8;world.advance(2.);update_visuals();capture_preview.call_deferred()
func mat(c:Color,rough:float=.45)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func box(sz:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var g=ASSETS.box(sz);var n=MeshInstance3D.new();n.mesh=g;n.position=p;n.material_override=m;add_child(n);return n
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("162130");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d9e9ff");e.ambient_light_energy=.8;env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-48,-25,0);light.light_energy=1.8;light.shadow_enabled=true;add_child(light)
	cam=Camera3D.new();cam.current=true;cam.fov=43.;add_child(cam)
	box(Vector3(13.,.2,8.),Vector3(0.,-.16,0.),mat(Color("344452")))
	var steel=mat(Color("637d93"),.25);steel.metallic=.25
	box(Vector3(4.9,.16,2.5),Vector3(0.,.5,0.),steel);box(Vector3(4.9,.16,2.5),Vector3(0.,3.5,0.),steel)
	for x in [-2.3,2.3]:box(Vector3(.10,3.,.1),Vector3(x,2.,-1.2),steel)
	var glass=mat(Color(.35,.65,.80,.065),.1);glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	var liquid=box(Vector3(4.7,2.84,2.3),Vector3(0.,2.,0.),glass);liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 21:
		var m=mat(Color("5a91b2"));m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;var bar=box(Vector3(1.,.041,.055),Vector3(-1.8,.59+2.82*float(i)/20.,.35),m);bar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;bands.append(bar);band_mats.append(m)
	var top=Label3D.new();top.text="MOVING PLATE";top.font_size=32;top.pixel_size=.009;top.position=Vector3(0.,3.76,.3);top.billboard=BaseMaterial3D.BILLBOARD_ENABLED;add_child(top)
	var bottom=Label3D.new();bottom.text="FIXED PLATE";bottom.font_size=32;bottom.pixel_size=.009;bottom.position=Vector3(0.,.24,.3);bottom.billboard=BaseMaterial3D.BILLBOARD_ENABLED;add_child(bottom)
func label(v:Control,t:String,n:int=13,c:Color=Color("cad8e5"),tip:String="")->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",c);l.tooltip_text=tip;l.mouse_filter=Control.MOUSE_FILTER_PASS if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE;v.add_child(l);return l
func button(v:Control,t:String,tip:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=34.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);v.add_child(b);return b
func slider(v:Control,lo:float,hi:float,step:float,val:float,tip:String)->HSlider:
	var s=HSlider.new();s.min_value=lo;s.max_value=hi;s.step=step;s.value=val;s.tooltip_text=tip;v.add_child(s);return s
func build_ui():
	var panels=LabShell.create_panels(self,"Viscosity / density");var v=panels[0];var r=panels[1]
	label(v,"Transient Newtonian Couette flow",14);label(v,"Water + glycerol | 1 cm plate separation",12);label(v,"Color / length = calculated velocity",12,Color("83c9ff"));v.add_child(HSeparator.new())
	var mix=label(v,"Glycerol mass fraction: 0%",13);mixture=slider(v,0.,1.,.01,0.,"Mass fraction of glycerol in a liquid binary mixture. Density and dynamic viscosity come from published correlations.");mixture.value_changed.connect(func(x):mix.text="Glycerol mass fraction: %.0f%%"%(100.*x);reset_material())
	var t=label(v,"Temperature: 25 C",13);temp=slider(v,20.,30.,.5,25.,"Temperature influences viscosity and density within their shared validated range.");temp.value_changed.connect(func(x):t.text="Temperature: %.1f C"%x;reset_material())
	var row=HBoxContainer.new();v.add_child(row);button(row,"Water","Select pure water.",func():mixture.value=0.);button(row,"80% glycerol","Select aqueous glycerol mixture.",func():mixture.value=.8)
	v.add_child(HSeparator.new());var sl=label(v,"Model time: 1x",13);speed=slider(v,1.,100.,1.,1.,"Advance the analytical physical time without unstable explicit stepping.");speed.value_changed.connect(func(n):sl.text="Model time: %.0fx"%n)
	var actions=HBoxContainer.new();v.add_child(actions);pause_button=button(actions,"Resume","Start or pause the transient momentum diffusion.",func():paused=not paused;pause_button.text="Resume" if paused else "Pause");button(actions,"Step","Advance one model second.",func():world.advance(1.);update_visuals());button(v,"Reset time","Return to motionless interior at t=0.",reset_material)
	label(v,"Rigid solids use a separate rheology.",12);label(v,"Not a general 3D flow solver.",12);label(v,"Drag: orbit | Wheel: zoom",11)
	readings=label(r,"",15,Color("e4eef9"),"SI density and viscosity from material data; kinematic viscosity is mu/rho.");r.add_child(HSeparator.new());profile_label=label(r,"",13,Color("86d4be"),"Velocity profile solves isothermal momentum diffusion with no-slip boundary conditions.");time_label=label(r,"",12,Color("a8bdce"));label(r,"IAPWS | Cheng | Volk & Kahler",11)
func reset_material():
	world.set_material(temp.value,mixture.value);paused=true;pause_button.text="Resume";update_visuals()
func update_visuals():
	var s:PackedFloat32Array=world.stats();var u:PackedFloat32Array=world.profile();if s.size()<9 or u.size()<21:return
	readings.text="T %.1f C | Glycerol %.0f%%
Density %.2f kg/m3
Dynamic viscosity %.3f mPa s
Kinematic %.4f mm2/s"%[s[0],s[1]*100.,s[3],s[4]*1000.,s[5]*1e6]
	profile_label.text="Mid-layer %.4f m/s
Wall speed 0.0200 m/s
Steady shear %.5f Pa
Diffusion scale %.3f s
Hydrostatic head %.2f Pa"%[u[10],s[7],s[6],s[8]]
	time_label.text="Time %.2f s | %d FPS"%[s[2],Engine.get_frames_per_second()]
	for i in 21:
		var f=clampf(u[i]/.02,0.,1.);var n=bands[i];n.scale.x=maxf(.02,3.65*f);n.position.x=-1.83+n.scale.x*.5;band_mats[i].albedo_color=Color("4c7793").lerp(Color("6ceac4"),f)
func update_camera():
	var p=Vector3(0.,1.9,0.);cam.position=p+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;cam.look_at(p,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.02,1.25);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.,distance-.6);update_camera()
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(20.,distance+.6);update_camera()
func _process(delta:float):
	if world==null:return
	if not paused:world.advance(delta*speed.value)
	refresh+=delta;if refresh>.06:refresh=0.;update_visuals()
func capture_preview():
	await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-materials-preview.png");print("MATERIALS_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path));get_tree().quit(0)
