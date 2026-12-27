extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const GPU_OPTICS=preload("res://gpu_optics.gd")
var gpu=GPU_OPTICS.new()
var gpu_enabled=false
const LAB_VISUALS=preload("res://lab_visuals.gd")
## Native acid/base fractions and Beer-Lambert reference readings; appearance is illustrative.
const CENTER=Vector3(0.,1.3,0.)
const ACID=Color("f1db26")
const MID=Color("3ea94a")
const BASE=Color("2566c8")
const DEBUG_ACID=Color("dc6bb8")
const DEBUG_BASE=Color("4fd9f8")
var world
var camera:Camera3D
var liquid_mat:StandardMaterial3D
var ph:HSlider
var concentration:HSlider
var path:HSlider
var debug_overlay:CheckButton
var composition_label:Label
var reference_label:Label
var appearance_label:Label
var acid_segment:ColorRect
var base_segment:ColorRect
var swatch:ColorRect
var hover:PanelContainer
var hover_label:Label
var state:PackedFloat32Array
var yaw=.20
var pitch=.35
var distance=9.4

func _ready():
	if not ClassDB.class_exists("OpticalWorld"):
		push_error("OpticalWorld missing; build the Rust extension")
		get_tree().quit(1);return
	world=ClassDB.instantiate("OpticalWorld");state=world.stats()
	if not "--navigation-smoke" in OS.get_cmdline_user_args():gpu.setup()
	gpu_enabled=LabShell.compute_requested_gpu and gpu.available
	LabShell.compute_backend_changed.connect(func(on):gpu_enabled=on and gpu.available;update_readings())
	build_scene();build_ui();update_camera();update_readings()
	var args=OS.get_cmdline_user_args()
	if "--optics-gpu-smoke" in args:run_gpu_smoke()
	elif "--optics-smoke" in args:run_smoke()
	elif "--optics-preview" in args:capture_preview.call_deferred()

func mat(c:Color,rough:float=.4)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func node_mesh(g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var n=MeshInstance3D.new();n.mesh=g;n.position=p;n.material_override=m;add_child(n);return n
func box(size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var g=ASSETS.box(size);return node_mesh(g,p,m)
func cylinder(radius:float,height:float,p:Vector3,m:Material,open_top:bool=false)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=radius;g.bottom_radius=radius;g.height=height;g.radial_segments=64;g.cap_top=not open_top;g.cap_bottom=not open_top
	return node_mesh(g,p,m)
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("151f2d");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("e3edf7");e.ambient_light_energy=.9;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;LAB_VISUALS.studio(e);env.environment=e;add_child(env)
	var key=DirectionalLight3D.new();key.rotation_degrees=Vector3(-55.,-20.,0.);key.light_energy=1.5;key.shadow_enabled=true;add_child(key)
	var fill=OmniLight3D.new();fill.position=Vector3(-3.,4.,3.);fill.light_energy=1.1;fill.omni_range=10.;add_child(fill)
	camera=Camera3D.new();camera.current=true;camera.fov=43.;add_child(camera)
	box(Vector3(10.,.18,8.),Vector3(0.,-.18,0.),mat(Color("314153")))
	var steel=mat(Color("536679"),.28);steel.metallic=.3;cylinder(1.70,.22,Vector3(0.,.04,0.),steel)
	# White reference pad under the virtual sample makes tint visible even at low absorption.
	cylinder(1.46,.08,Vector3(0.,.2,0.),mat(Color("ebf0f3"),.75))
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.04))
	var vessel=cylinder(1.55,2.85,Vector3(0.,1.60,0.),glass,true);vessel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim=mat(Color("b5c8d2"),.2);rim.metallic=.25
	var ring=TorusMesh.new();ring.inner_radius=1.50;ring.outer_radius=1.59;node_mesh(ring,Vector3(0.,3.025,0.),rim);node_mesh(ring,Vector3(0.,.205,0.),rim)
	for i in range(1,6):box(Vector3(.32,.025,.028),Vector3(0.,.40+i*.40,1.55),rim)
	liquid_mat=LAB_VISUALS.liquid(Color(.95,.97,.99,.32))
	var liquid=cylinder(1.46,1.75,Vector3(0.,1.12,0.),liquid_mat);liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func label(v:Control,t:String,n:int=13,c:Color=Color("c8d7e5"),tip:String="")->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",c);l.tooltip_text=tip;l.mouse_filter=Control.MOUSE_FILTER_PASS if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE;v.add_child(l);return l
func button(v:Control,t:String,tip:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=34.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);v.add_child(b);return b
func slider(v:Control,lo:float,hi:float,step:float,value:float,tip:String)->HSlider:
	var h=HSlider.new();h.min_value=lo;h.max_value=hi;h.step=step;h.value=value;h.custom_minimum_size.y=22.;h.tooltip_text=tip;v.add_child(h);return h
func build_ui():
	var panels=LabShell.create_panels(self,"Indicator color / optics");var v=panels[0];var r=panels[1]
	button(v,"Local reaction / diffusion","Open the spatial indicator experiment.",func():get_tree().change_scene_to_file("res://local_color.tscn"))
	label(v,"Bromothymol blue (BTB)",15,Color("dcecf9"),"A virtual acid-base indicator; not a laboratory preparation procedure.")
	label(v,"HIn <-> H+ + In-",13)
	label(v,"Acid and base forms absorb different wavelengths.",12,Color("92b8ce")).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	v.add_child(HSeparator.new())
	var ph_label=label(v,"Virtual pH: %.2f"%state[0],14)
	ph=slider(v,4.5,11.,.05,state[0],"Set model pH directly; no titration volume or physical dose is inferred.")
	ph.value_changed.connect(func(x):ph_label.text="Virtual pH: %.2f"%x;world.set_ph(x);update_readings())
	var presets=HBoxContainer.new();v.add_child(presets);button(presets,"Acidic","Select acidic model pH.",func():ph.value=4.5);button(presets,"Transition","Select reference pKa region.",func():ph.value=7.5);button(presets,"Basic","Select basic model pH.",func():ph.value=10.5)
	var concentration_label=label(v,"Indicator: %.2f umol/L"%state[1],13)
	concentration=slider(v,0.,16.,.25,state[1],"Virtual concentration used by the Beer-Lambert reference readings.")
	concentration.value_changed.connect(func(x):concentration_label.text="Indicator: %.2f umol/L"%x;world.set_concentration_umol_l(x);update_readings())
	var path_label=label(v,"Optical path: %.2f cm"%state[2],13)
	path=slider(v,.1,2.,.05,state[2],"Optical path affects measured-band reference transmittance. This is not the physical scale of the 3D beaker.")
	path.value_changed.connect(func(x):path_label.text="Optical path: %.2f cm"%x;world.set_path_cm(x);update_readings())
	v.add_child(HSeparator.new())
	debug_overlay=CheckButton.new();debug_overlay.text="Debug species colors";debug_overlay.tooltip_text="Turn on diagnostic colors (magenta acid / cyan base). Off shows the approximate observed indicator hue.";debug_overlay.set_pressed_no_signal(not LabShell.realistic_view);v.add_child(debug_overlay);debug_overlay.toggled.connect(func(_value):update_readings());LAB_VISUALS.watch_mode(self,func(realistic:bool):debug_overlay.set_pressed_no_signal(not realistic);update_readings())
	button(v,"Reset sample","Return to the native reference optical sample.",reset_sample)
	label(v,"Drag: orbit | Wheel: zoom",11,Color("91a6b9"));label(v,"Hover over solution to inspect species.",11,Color("91a6b9"))
	composition_label=label(r,"",14,Color("e2edf7"),"Calculated acid/basic indicator fractions from native equilibrium.")
	var bar=HBoxContainer.new();bar.custom_minimum_size.y=14.;bar.add_theme_constant_override("separation",0);r.add_child(bar)
	acid_segment=ColorRect.new();base_segment=ColorRect.new()
	for s in [acid_segment,base_segment]:s.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.add_child(s)
	acid_segment.color=ACID;base_segment.color=BASE
	r.add_child(HSeparator.new())
	reference_label=label(r,"",13,Color("c9e8f1"),"Spectral reference values use their own measured pH. They are NOT the full spectrum at the slider pH.");reference_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	r.add_child(HSeparator.new());appearance_label=label(r,"",12,Color("e3c88a"));appearance_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	swatch=ColorRect.new();swatch.custom_minimum_size.y=32.;r.add_child(swatch)
	label(r,"Appearance: qualitative RGB only",11,Color("91a6b9"),"Full spectra are not available. The hue follows native fractions; opacity is an illustrative concentration/path mapping.")
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer);hover=PanelContainer.new();hover.mouse_filter=Control.MOUSE_FILTER_IGNORE;hover.add_theme_stylebox_override("panel",LabShell.panel_style(8.));layer.add_child(hover);hover_label=label(hover,"",12);hover.hide()

func reset_sample():
	world.reset();var s:PackedFloat32Array=world.stats()
	ph.value=s[0];concentration.value=s[1];path.value=s[2];debug_overlay.set_pressed_no_signal(not LabShell.realistic_view);update_readings()
func update_readings():
	var started=Time.get_ticks_usec()
	if gpu_enabled:
		state=gpu.evaluate(world.gpu_inputs())
		if state.size()!=11:gpu_enabled=false;state=world.stats()
	else:state=world.stats()
	if state.size()<11:return
	LabShell.report_solver(self,"GPU optical reference" if gpu_enabled else "CPU optical reference","uniform sample | on change",float(Time.get_ticks_usec()-started)/1000.,0.,0.)
	var a=clampf(state[3],0.,1.);var b=clampf(state[4],0.,1.)
	composition_label.text="pH %.2f | BTB %.2f umol/L\nAcid form %.1f%%\nBase form %.1f%%"%[state[0],state[1],a*100.,b*100.]
	acid_segment.visible=a>.0001;base_segment.visible=b>.0001;acid_segment.size_flags_stretch_ratio=maxf(.0001,a);base_segment.size_flags_stretch_ratio=maxf(.0001,b)
	reference_label.text="MEASURED-BAND REFERENCES\n%.0f nm at pH %.1f: %.1f%% T\n%.0f nm at pH %.1f: %.1f%% T\nScaled to current sample/path.\nNot a spectrum at current pH."%[state[9],state[7],100.*state[5],state[10],state[8],100.*state[6]]
	# Qualitative observed hue; no fabricated per-state extinction spectrum.
	var tint=ACID.lerp(MID,b*2.) if b<.5 else MID.lerp(BASE,(b-.5)*2.)
	var density=clampf(1.-exp(-.15*state[1]*state[2]),0.,1.)
	var actual=Color(.93,.97,.99).lerp(tint,density)
	if debug_overlay.button_pressed:
		actual=DEBUG_ACID.lerp(DEBUG_BASE,b);appearance_label.text="DEBUG: magenta = acid, cyan = base. Not actual color.";acid_segment.color=DEBUG_ACID;base_segment.color=DEBUG_BASE
	else:
		appearance_label.text="MODEL APPEARANCE: yellow to green to blue. Color intensity illustrative.";acid_segment.color=ACID;base_segment.color=BASE
	swatch.color=actual;actual.a=.23+.60*density if not debug_overlay.button_pressed else .72;liquid_mat.albedo_color=actual
func update_camera():
	var pivot=Vector3(0.,1.45,0.);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.009;pitch=clampf(pitch+event.relative.y*.009,.04,1.32);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.6,distance-.5);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(15.,distance+.5);update_camera()
func _process(_delta):
	if state.size()<11 or hover==null:return
	var cursor=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if cursor.x<=342. or cursor.x>=area.x-318. or cursor.y<66.:hover.hide();return
	var origin=camera.project_ray_origin(cursor);var ray=camera.project_ray_normal(cursor);var hit=origin+ray*maxf(0.,(CENTER-origin).dot(ray))
	if hit.distance_to(CENTER)>1.65:hover.hide();return
	hover_label.text="Uniform BTB sample\npH %.2f | %.2f umol/L\nAcid %.1f%% | Base %.1f%%"%[state[0],state[1],state[3]*100.,state[4]*100.];hover.position=Vector2(minf(cursor.x+16.,area.x-300.),minf(cursor.y+16.,area.y-95.));hover.show()
func run_smoke():
	world.set_ph(4.5);var a:PackedFloat32Array=world.stats();world.set_ph(10.5);var b:PackedFloat32Array=world.stats();world.set_ph(7.5);var m:PackedFloat32Array=world.stats();world.set_concentration_umol_l(0.);var clear:PackedFloat32Array=world.stats();world.set_concentration_umol_l(8.);world.set_path_cm(1.);var t:PackedFloat32Array=world.stats();world.set_path_cm(2.);var t2:PackedFloat32Array=world.stats()
	var ok=a.size()>=11 and a[3]>.99 and b[4]>.99 and absf(m[3]-.5)<.01 and absf(clear[5]-1.)<.0001 and absf(clear[6]-1.)<.0001 and t2[5]<t[5] and t2[6]<t[6]
	print("OPTICS_SMOKE ",ok," acid=",a," base=",b," mid=",m," transmission=",t," double_path=",t2);get_tree().quit(0 if ok else 2)
func capture_preview():
	ph.value=7.5;concentration.value=12.;path.value=1.5;await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw;var p=ProjectSettings.globalize_path("user://chemlab-optics-preview.png");var result=get_viewport().get_texture().get_image().save_png(p);print("OPTICS_PREVIEW ",p," error=",result);get_tree().quit(0 if result==OK else 2)

func run_gpu_smoke():
	if not gpu.available:get_tree().quit(2);return
	var err=0.
	for value in [4.5,6.0,7.5,9.0,10.5,11.0]:
		world.set_ph(value)
		for c in [0.,8.,16.]:
			world.set_concentration_umol_l(c)
			var a:PackedFloat32Array=world.stats();var b:PackedFloat32Array=gpu.evaluate(world.gpu_inputs())
			if a.size()!=b.size():get_tree().quit(2);return
			for i in a.size():err=maxf(err,absf(a[i]-b[i]))
	print("OPTICS_GPU_PARITY max_error=",err)
	get_tree().quit(0 if err<.00001 else 2)
func _exit_tree():gpu.cleanup()

func molecule_snapshots()->Array:
	if state.size()<11:return []
	return [{"title":"Indicator equilibrium","names":["BTB acid form","BTB base form"],"amounts":[state[3]*state[1],state[4]*state[1]],"basis":"µmol/L · indicator fractions; exact structural forms not registered"}]
