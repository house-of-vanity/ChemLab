extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const GPU_LEDGER=preload("res://gpu_organic_ledger.gd")
var gpu=GPU_LEDGER.new()
var gpu_enabled=false
var pending:Array[Vector4]=[]
var tick_ms=0.
var previous_time=0.
var actual_rate=0.
var rate_wall=0.

# Symbolic chemistry and qualitative condenser transfer; no experimental recipe.
const B=Vector3(-1.85,1.37,0.)
const R=Vector3(1.95,.85,0.)
var world
var cam:Camera3D
var reactor_liquid:MeshInstance3D
var receiver_liquid:MeshInstance3D
var vapor_mesh:MeshInstance3D
var jacket_mat:StandardMaterial3D
var reactor_mat:StandardMaterial3D
var receiver_mat:StandardMaterial3D
var vapor_mat:StandardMaterial3D
var catalyst:CheckButton
var transfer:CheckButton
var condenser:CheckButton
var speed:HSlider
var pause_button:Button
var readings:Label
var gas_readings:Label
var receiver_readings:Label
var status_label:Label
var hover:PanelContainer
var hover_label:Label
var state:PackedFloat32Array
var paused=true
var refresh=0.
var yaw=.26
var pitch=.29
var distance=13.4
func _ready():
	if not ClassDB.class_exists("AlkylationWorld"):push_error("AlkylationWorld missing");get_tree().quit(1);return
	world=ClassDB.instantiate("AlkylationWorld");build_scene();build_ui();update_camera()
	if LabShell.has_signal("compute_backend_changed"):LabShell.connect("compute_backend_changed",set_backend)
	set_backend(bool(LabShell.get("compute_requested_gpu")))
	update_visuals()
	if "--alkylation-gpu-smoke" in OS.get_cmdline_user_args():run_gpu_smoke();return
	if "--alkylation-smoke" in OS.get_cmdline_user_args():
		set_backend(false)
		for i in 200:world.advance(.1,true,true,true)
		var s:PackedFloat32Array=world.stats();var ok=s.size()==10 and s[6]>0. and s[7]>0. and absf(s[3]-s[8])<.0001;print("ALKYLATION_SMOKE ",ok," stats=",s);get_tree().quit(0 if ok else 2)
	if "--alkylation-preview" in OS.get_cmdline_user_args():set_backend(false);world.advance(5.,true,true,true);update_visuals();capture_preview.call_deferred()
func mat(c:Color,rough:float=.4)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func node(g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var n=MeshInstance3D.new();n.mesh=g;n.position=p;n.material_override=m;add_child(n);return n
func box(sz:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var g=ASSETS.box(sz);return node(g,p,m)
func tube(a:Vector3,b:Vector3,r:float,m:Material)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=r;g.bottom_radius=r;g.height=a.distance_to(b);g.radial_segments=40;var n=node(g,(a+b)*.5,m);n.quaternion=Quaternion(Vector3.UP,(b-a).normalized());return n
func sphere(p:Vector3,r:float,m:Material)->MeshInstance3D:
	var g=SphereMesh.new();g.radius=r;g.height=2.*r;g.radial_segments=64;g.rings=32;return node(g,p,m)
func glass(c:Color)->StandardMaterial3D:
	return LAB_VISUALS.glass_standard(c)
func overlay(c:Color)->StandardMaterial3D:
	var m=mat(c,.2);m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.cull_mode=BaseMaterial3D.CULL_DISABLED;return m
func nameplate(p:Vector3,t:String):
	var l=Label3D.new();l.text=t;l.font_size=28;l.pixel_size=.007;l.position=p;l.billboard=BaseMaterial3D.BILLBOARD_ENABLED;l.modulate=Color("d2e8ff");add_child(l)
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("172231");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d4e6ff");e.ambient_light_energy=.75;LAB_VISUALS.studio(e);env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-47,-28,0);light.light_energy=1.5;light.shadow_enabled=true;add_child(light)
	cam=Camera3D.new();cam.current=true;cam.fov=43.;add_child(cam)
	box(Vector3(13,.16,8),Vector3(0.,-.16,0.),mat(Color("344352")))
	var steel=mat(Color("546b81"),.26);steel.metallic=.3
	box(Vector3(2.4,.15,2.1),B+Vector3(0.,-1.23,0.),steel);box(Vector3(1.8,.12,1.8),R+Vector3(0.,-.73,0.),steel)
	var g=LAB_VISUALS.glass(Color(.96,.98,1.,.035));var f=sphere(B,1.18,g);f.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;var recv=sphere(R,.77,g);recv.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var upper=B+Vector3(0.,1.78,0.);var intake=B+Vector3(0.,1.05,0.);tube(intake,upper,.22,g)
	var out=R+Vector3(0.,1.28,0.);var endpoint=Vector3(1.95,2.35,0.);tube(R+Vector3(0.,.70,0.),endpoint,.17,g)
	var elbow=Vector3(-.92,3.8,0.);var end=Vector3(1.38,2.84,0.);tube(upper,elbow,.15,g);tube(elbow,end,.15,g);tube(end,endpoint,.15,g)
	jacket_mat=glass(Color(.24,.63,.95,.20));tube(elbow,end,.37,jacket_mat);vapor_mat=overlay(Color(.95,.83,.5,.1));vapor_mesh=tube(elbow,end,.11,vapor_mat)
	reactor_mat=overlay(Color(.40,.69,.85,.68));var rg=CylinderMesh.new();rg.top_radius=.99;rg.bottom_radius=.80;rg.height=1.;rg.radial_segments=48;reactor_liquid=node(rg,B+Vector3(0.,-.45,0.),reactor_mat)
	receiver_mat=overlay(Color(.91,.70,.40,.65));var cg=CylinderMesh.new();cg.top_radius=.62;cg.bottom_radius=.45;cg.height=.65;cg.radial_segments=48;receiver_liquid=node(cg,R+Vector3(0.,-.30,0.),receiver_mat)
	nameplate(B+Vector3(0.,-.8,1.25),"REACTOR");nameplate((elbow+end)*.5+Vector3(0.,.48,0.),"CONDENSER");nameplate(R+Vector3(0.,-.52,.90),"CONDENSATE")
func label(v:Control,t:String,n:int=13,c:Color=Color("cadae5"),tip:String="")->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",c);l.tooltip_text=tip;l.mouse_filter=Control.MOUSE_FILTER_PASS if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE;v.add_child(l);return l
func button(v:Control,t:String,tip:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=34.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);v.add_child(b);return b
func toggle(v:Control,t:String,tip:String,start:bool)->CheckButton:
	var b=CheckButton.new();b.text=t;b.tooltip_text=tip;b.button_pressed=start;v.add_child(b);return b
func build_ui():
	var p=LabShell.create_panels(self,"Aromatic alkylation");var v=p[0];var r=p[1]
	label(v,"C6H6 + CH3Cl -> C7H8 + HCl",15,Color("daeafa"));label(v,"Virtual Friedel-Crafts example",12);label(v,"Qualitative chemistry and separation",12);v.add_child(HSeparator.new())
	catalyst=toggle(v,"AlCl3 catalyst enabled","Changes the illustrative reaction clock. Actual catalyst behavior and kinetic rate are not modeled.",true)
	transfer=toggle(v,"Virtual vapor transfer","Move part of each condensable component to the vapor inventory; no physical operating temperature is specified.",true)
	condenser=toggle(v,"Condenser on","Transfers mixed virtual vapor into the receiver; this is not selective purification.",true)
	v.add_child(HSeparator.new());var sl=label(v,"Model clock: 1x",13);speed=HSlider.new();speed.min_value=.25;speed.max_value=5.;speed.step=.25;speed.value=1.;speed.tooltip_text="Dimensionless teaching time, not measured laboratory seconds.";speed.value_changed.connect(func(n):sl.text="Model clock: %.2fx"%n);v.add_child(speed)
	var row=HBoxContainer.new();v.add_child(row);pause_button=button(row,"Resume","Run or pause the virtual process.",func():paused=not paused;pause_button.text="Resume" if paused else "Pause");button(row,"Step","Advance one model time unit.",func():step(1.);update_visuals());button(v,"Reset model","Restore initial virtual inventory.",func():reset_model())
	label(v,"No real reaction conditions or yield.",12,Color("e9bb8d"));label(v,"Side products not modeled.",12);label(v,"Drag: orbit | Wheel: zoom",11)
	readings=label(r,"",14,Color("dfecfa"),"Virtual reactor inventory; C/H/Cl conserved. No calibrated laboratory rate.");r.add_child(HSeparator.new());gas_readings=label(r,"",13,Color("a7d6ef"),"Condensable vapor inventory; HCl separately accounted, not physically released or pressure-modeled.");r.add_child(HSeparator.new());receiver_readings=label(r,"",13,Color("f1d29a"),"Mixed condensate. Benzene is more volatile than toluene; no real separation yield predicted.");status_label=label(r,"",12,Color("8bddb7"));label(r,"NIST normal boiling references:",11);label(r,"Benzene 353.3 K | Toluene 383.8 K",11)
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer);hover=PanelContainer.new();hover.mouse_filter=Control.MOUSE_FILTER_IGNORE;hover.add_theme_stylebox_override("panel",LabShell.panel_style(8.));layer.add_child(hover);hover_label=label(hover,"",12);hover.hide()
func set_backend(use_gpu:bool):
	if gpu_enabled:flush_compute()
	gpu.cleanup();gpu_enabled=false
	if use_gpu:gpu_enabled=gpu.setup(0,world.stats(),PackedFloat32Array())
	report_compute()
func reset_model():
	var want_gpu=gpu_enabled
	gpu.cleanup();gpu_enabled=false;pending.clear()
	world.reset();paused=true;pause_button.text="Resume";previous_time=0.;actual_rate=0.
	set_backend(want_gpu);update_visuals()
func report_compute():
	if LabShell.has_method("report_solver"):
		LabShell.call("report_solver",self,"GPU" if gpu_enabled else "CPU","10-value symbolic ledger | f32" if gpu_enabled else "10-value symbolic ledger | f64",tick_ms,actual_rate,float(world.stats()[9]))
func flush_compute():
	if not gpu_enabled or pending.is_empty():return
	var dt=0.
	for e in pending:dt+=e.x
	if not world.accept_compute_snapshot(gpu.readback(),dt):
		for e in pending:world.advance(e.x,e.y>.5,e.z>.5,e.w>.5)
		gpu.cleanup();gpu_enabled=false
		print("ALKYLATION_GPU_FALLBACK invalid checkpoint")
	pending.clear()
func step(dt:float):
	var begin=Time.get_ticks_usec()
	if gpu_enabled:
		# The state stays on the device until visual readback or a backend switch.
		gpu.step(dt,catalyst.button_pressed,transfer.button_pressed,condenser.button_pressed)
		pending.append(Vector4(dt,float(catalyst.button_pressed),float(transfer.button_pressed),float(condenser.button_pressed)))
	else:world.advance(dt,catalyst.button_pressed,transfer.button_pressed,condenser.button_pressed)
	tick_ms=float(Time.get_ticks_usec()-begin)/1000.
func run_gpu_smoke():
	set_backend(false);world.reset()
	var reference=ClassDB.instantiate("AlkylationWorld")
	set_backend(true)
	if not gpu_enabled:print("ALKYLATION_GPU_UNAVAILABLE");get_tree().quit(2);return
	var ok=true
	for i in 200:
		catalyst.button_pressed=i<100;transfer.button_pressed=i%3!=0;condenser.button_pressed=i%2==0
		step(.1);reference.advance(.1,catalyst.button_pressed,transfer.button_pressed,condenser.button_pressed)
		if i%10==9:flush_compute()
		if not gpu_enabled:ok=false;break
	var before:PackedFloat32Array=world.stats()
	var target:PackedFloat32Array=reference.stats()
	var maxerr=0.
	for j in 10:maxerr=maxf(maxerr,absf(before[j]-target[j]))
	set_backend(false)
	ok=ok and not gpu_enabled and maxerr<.0002
	step(.1);reference.advance(.1,catalyst.button_pressed,transfer.button_pressed,condenser.button_pressed)
	set_backend(true);step(.1);reference.advance(.1,catalyst.button_pressed,transfer.button_pressed,condenser.button_pressed);flush_compute()
	var after:PackedFloat32Array=world.stats()
	target=reference.stats()
	for j in 10:maxerr=maxf(maxerr,absf(after[j]-target[j]))
	ok=ok and gpu_enabled and maxerr<.0002
	print("ALKYLATION_GPU_PARITY ",ok," max_error=",maxerr)
	get_tree().quit(0 if ok else 2)
func _exit_tree():gpu.cleanup()
func update_visuals():
	flush_compute()
	state=world.stats();if state.size()!=10:return
	readings.text="REACTOR (model amounts)\nBenzene %.3f\nChloromethane %.3f\nToluene %.3f\nHCl gas (ledger) %.3f"%[state[0],state[1],state[2],state[3]]
	gas_readings.text="VAPOR\nBenzene %.3f | Toluene %.3f"%[state[4],state[5]]
	receiver_readings.text="RECEIVER\nBenzene %.3f | Toluene %.3f"%[state[6],state[7]]
	status_label.text="Reacted %.3f | Model time %.2f"%[state[8],state[9]]
	if rate_wall>0.:actual_rate=maxf(0.,(state[9]-previous_time)/rate_wall)
	previous_time=state[9];rate_wall=0.;report_compute()
	var n=state[0]+state[2];var f=clampf(n/1.5,0.,1.);reactor_liquid.visible=f>.001;reactor_liquid.scale.y=maxf(.01,f);reactor_liquid.position.y=B.y-.85+.5*f;reactor_mat.albedo_color=LAB_VISUALS.neutral_liquid(.32) if LAB_VISUALS.realistic() else Color(.4,.69,.85,.68).lerp(Color(.91,.70,.40,.68),state[2]/maxf(n,.001))
	var rec=state[6]+state[7];var a=clampf(rec/1.5,0.,1.);receiver_liquid.visible=a>.001;receiver_liquid.scale.y=maxf(.01,a);receiver_liquid.position.y=R.y-.55+.325*a;receiver_mat.albedo_color=LAB_VISUALS.neutral_liquid(.32) if LAB_VISUALS.realistic() else Color(.4,.69,.85,.68).lerp(Color(.91,.70,.40,.68),state[7]/maxf(rec,.001))
	vapor_mesh.visible=not LAB_VISUALS.realistic() and state[4]+state[5]>.001;vapor_mat.albedo_color=Color(.91,.72,.42,clampf((state[4]+state[5])*.7,.02,.4));jacket_mat.albedo_color=Color(.24,.63,.95,.23) if condenser.button_pressed else Color(.6,.7,.75,.07)
func update_camera():
	var p=Vector3(0.,2.,0.);cam.position=p+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;cam.look_at(p,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.02,1.25);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(8.,distance-.6);update_camera()
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(22.,distance+.6);update_camera()
func update_hover():
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if state.size()!=10:return
	var m=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if m.x<342. or m.x>area.x-318. or m.y<66.:hover.hide();return
	var a=cam.unproject_position(B);var b=cam.unproject_position(R);var c=cam.unproject_position(Vector3(.23,3.31,0.));var t=""
	if m.distance_to(a)<90.:t=readings.text;mol_hover_slot=0
	elif m.distance_to(b)<70.:t=receiver_readings.text;mol_hover_slot=2
	elif m.distance_to(c)<70.:t=gas_readings.text;mol_hover_slot=1
	if t.is_empty():hover.hide();return
	hover_label.text=t;hover.position=Vector2(minf(m.x+12.,area.x-310.),minf(m.y+12.,area.y-135.));hover.show()
func _process(delta:float):
	if world==null:return
	if not paused:step(delta*speed.value)
	rate_wall+=delta;refresh+=delta;if refresh>.1:refresh=0.;update_visuals()
	update_hover()
func capture_preview():
	await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-alkylation-preview.png");print("ALKYLATION_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path));get_tree().quit(0)

func molecule_snapshots()->Array:
	if state.size()!=10:return []
	return [{"title":"Reactor (symbolic)","names":["Benzene","Methyl chloride","Toluene","Hydrochloric acid"],"amounts":state.slice(0,4),"basis":"Model equivalents"},
	{"title":"Vapor (tracked ledger)","names":["Benzene","Toluene"],"amounts":state.slice(4,6),"basis":"Model equivalents"},
	{"title":"Receiver","names":["Benzene","Toluene"],"amounts":state.slice(6,8),"basis":"Model equivalents"}]

var mol_hover_slot=0

func molecule_slot_at(point:Vector2)->int:
	if cam==null:return -1
	if point.distance_to(cam.unproject_position(B))<90.:return 0
	if point.distance_to(cam.unproject_position(R))<70.:return 2
	if point.distance_to(cam.unproject_position(Vector3(.23,3.31,0.)))<70.:return 1
	return -1
