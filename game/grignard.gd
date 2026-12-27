extends Node3D
const ASSETS=preload("res://lab_assets.gd")
## Virtual molecular diagrams: no process parameters or lab workflow.
const VIS=preload("res://lab_visuals.gd")
const GPU_LEDGER=preload("res://gpu_organic_ledger.gd")
var gpu=GPU_LEDGER.new()
var gpu_enabled=false
var gpu_values=PackedFloat32Array()
var pending_dt=0.
var tick_ms=0.
var actual_rate=0.
var previous_time=0.
var refresh=0.
var rate_wall=0.

const BROMIDES=["Bromobenzene | C6H5Br","Bromoethane | C2H5Br","Allyl bromide | C3H5Br"]
const CARBONYLS=["Acetone | C3H6O","Acetaldehyde | C2H4O","Benzaldehyde | C7H6O"]
const SOLVENTS=["THF | C4H8O","Diethyl ether | C4H10O","Toluene | C7H8 (catalog)"]
const STAGES=["Reserve to vessel A","Formal organomagnesium conversion","Conserved transfer A → B","Formal carbonyl addition","Formal protonation","Byproduct ledger B → C","Finished"]
const EXPLANATIONS=["Inventory enters the first closed compartment from the reserve.",
	"Magnesium and halide equivalents decrease; the intermediate increases. Iodine is a tracked spectator, not a validated activation model.",
	"Intermediate and carrier leave A and enter B. No physical purification or selective recovery is predicted.",
	"The carbonyl and intermediate form a formal alkoxide. The rate is a visualization parameter.",
	"The formal protonation changes the alkoxide inventory into alcohol and a balanced salt ledger.",
	"Byproduct inventory moves to C. This is not a calculated phase partition.",
	"All initial elements remain in the three compartments or the reserve."]
const SPECIES=["Mg","Halide","Carrier","Iodine","Organomagnesium","Carbonyl","Alkoxide","Formal donor","Alcohol","Salt ledger"]
var playing=false
var playback_rate=0.25
var progress:ProgressBar
var detail:Label
var iodine_chip:MeshInstance3D
var transfer_link:MeshInstance3D
var world
var camera:Camera3D
var bromide:OptionButton
var carbonyl:OptionButton
var solvent:OptionButton
var board:Label
var board_mobile:Label
var status:Label
var explanation:Label
var product:Label
var atoms:Label
var next_button:Button
var marker_labels:Array[Label3D]=[]
var fluids:Array[MeshInstance3D]=[]
var fluid_materials:Array[StandardMaterial3D]=[]
var chips:Array[MeshInstance3D]=[]
var yaw:=0.
var pitch:=.25
var distance:=11.8

func _ready():
	if not ClassDB.class_exists("GrignardWorld"):
		push_error("Missing GrignardWorld extension")
		get_tree().quit(1)
		return
	world=ClassDB.instantiate("GrignardWorld")
	build_scene()
	build_ui()
	update_camera()
	if LabShell.has_signal("compute_backend_changed"):LabShell.connect("compute_backend_changed",set_backend)
	set_backend(bool(LabShell.get("compute_requested_gpu")))
	update_state()
	if "--grignard-gpu-smoke" in OS.get_cmdline_user_args():run_gpu_smoke();return
	VIS.watch_mode(self,func(_realistic):update_state())
	if "--grignard-smoke" in OS.get_cmdline_user_args():set_backend(false);run_smoke()
	if "--grignard-preview" in OS.get_cmdline_user_args():
		set_backend(false);world.runtime_step(6.)
		update_state()
		capture_preview.call_deferred()

func _process(delta):
	if playing:advance_runtime(delta*playback_rate)
	rate_wall+=delta;refresh+=delta
	if refresh>.05:
		refresh=0.;update_state()
		if world.runtime_time()>=6.:playing=false
func state_values()->PackedFloat32Array:
	var values:PackedFloat32Array=world.runtime_inventory()
	values.append(world.runtime_time());values.append_array(world.runtime_atoms())
	return values
func set_backend(use_gpu:bool):
	if gpu_enabled:flush_compute()
	gpu.cleanup();gpu_enabled=false;gpu_values=PackedFloat32Array()
	if use_gpu:
		gpu_values=state_values()
		gpu_enabled=gpu.setup(1,gpu_values,world.compute_catalog())
	report_compute()
func flush_compute():
	if not gpu_enabled or pending_dt<=0.:return
	var result=gpu.readback()
	if world.accept_compute_snapshot(result,pending_dt):
		gpu_values=result
	else:
		world.runtime_step(pending_dt);gpu.cleanup();gpu_enabled=false;gpu_values=PackedFloat32Array()
		print("GRIGNARD_GPU_FALLBACK invalid checkpoint")
	pending_dt=0.
func advance_runtime(dt:float):
	var begin=Time.get_ticks_usec()
	if gpu_enabled:gpu.step(dt);pending_dt+=dt
	else:world.runtime_step(dt)
	tick_ms=float(Time.get_ticks_usec()-begin)/1000.
func report_compute():
	if LabShell.has_method("report_solver"):
		LabShell.call("report_solver",self,"GPU" if gpu_enabled else "CPU","40 amounts / 7 formal endpoints | f32" if gpu_enabled else "40 amounts / 7 formal endpoints | f64",tick_ms,actual_rate,float(world.runtime_time()))
func run_gpu_smoke():
	set_backend(false);world.reset()
	var reference=ClassDB.instantiate("GrignardWorld")
	set_backend(true)
	if not gpu_enabled:print("GRIGNARD_GPU_UNAVAILABLE");get_tree().quit(2);return
	var maxerr=0.
	for i in 180:
		advance_runtime(.037);reference.runtime_step(.037)
		if i%10==9:flush_compute()
		if not gpu_enabled:break
	var expected:PackedFloat32Array=reference.runtime_inventory()
	var actual:PackedFloat32Array=gpu_values.slice(0,40)
	for i in mini(expected.size(),actual.size()):maxerr=maxf(maxerr,absf(expected[i]-actual[i]))
	var ok=gpu_enabled and maxerr<.0002 and absf(world.runtime_time()-reference.runtime_time())<.00002
	# Switch from a nonterminal state, not just at the final endpoint.
	set_backend(false);world.reset();reference.reset();set_backend(true)
	advance_runtime(1.37);reference.runtime_step(1.37);set_backend(false)
	advance_runtime(.31);reference.runtime_step(.31);set_backend(true)
	advance_runtime(.29);reference.runtime_step(.29);flush_compute()
	expected=reference.runtime_inventory();actual=gpu_values.slice(0,40)
	for i in mini(expected.size(),actual.size()):maxerr=maxf(maxerr,absf(expected[i]-actual[i]))
	ok=ok and gpu_enabled and actual.size()==40 and maxerr<.0002 and absf(world.runtime_time()-reference.runtime_time())<.00002
	print("GRIGNARD_GPU_PARITY ",ok," max_error=",maxerr)
	get_tree().quit(0 if ok else 2)
func _exit_tree():gpu.cleanup()

func mat(color:Color,roughness:float=.4)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=color;m.roughness=roughness;return m
func mesh(g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var node=MeshInstance3D.new();node.mesh=g;node.position=p;node.material_override=m;add_child(node);return node
func box(size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var g=ASSETS.box(size);return mesh(g,p,m)
func cylinder(r:float,h:float,p:Vector3,m:Material,open_top:bool=false)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=r;g.bottom_radius=r;g.height=h;g.radial_segments=64;g.cap_top=not open_top
	return mesh(g,p,m)
func text3d(t:String,p:Vector3)->Label3D:
	var l=Label3D.new();l.text=t;l.position=p;l.font_size=36;l.pixel_size=.005;l.billboard=BaseMaterial3D.BILLBOARD_ENABLED;l.modulate=Color("dfecf8");l.outline_modulate=Color("162333");l.outline_size=8
	add_child(l);return l

func build_scene():
	var environment=WorldEnvironment.new()
	var env=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("152230");VIS.studio(env);environment.environment=env;add_child(environment)
	var key=DirectionalLight3D.new();key.rotation_degrees=Vector3(-50.,-22.,0.);key.light_energy=1.6;key.shadow_enabled=true;add_child(key)
	var fill=OmniLight3D.new();fill.position=Vector3(-3.,4.,5.);fill.light_energy=1.3;fill.omni_range=14.;add_child(fill)
	camera=Camera3D.new();camera.current=true;camera.fov=43.;add_child(camera)
	box(Vector3(8.5,.18,4.5),Vector3(0.,-.18,0.),mat(Color("314153")))
	var glass=VIS.glass()
	var rim=mat(Color("9eacba"),.2);rim.metallic=.25
	for i in 3:
		var x:float=(float(i)-1.)*2.35
		cylinder(.94,.15,Vector3(x,.045,0.),mat(Color("4a5b70"),.26))
		var vessel=cylinder(.85,1.9,Vector3(x,1.1,0.),glass,false);vessel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ring=TorusMesh.new();ring.inner_radius=.82;ring.outer_radius=.89
		mesh(ring,Vector3(x,2.05,0.),rim)
		mesh(ring,Vector3(x,.18,0.),rim)
		for j in 3:
			box(Vector3(.23,.018,.02),Vector3(x,.65+float(j)*.42,.84),rim)
		var liquid_mat=VIS.liquid()
		var liquid=cylinder(.79,1.05,Vector3(x,.72,0.),liquid_mat);liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fluids.append(liquid);fluid_materials.append(liquid_mat)
		marker_labels.append(text3d(["A · reagent","B · addition","C · formal byproduct"][i],Vector3(x,2.25,0.)))
	for i in 3:
		var chip=box(Vector3(.22,.08,.15),Vector3(-2.35+float(i-1)*.26,.24,.25*float(i-1)),rim);chip.rotation.y=float(i)*.7;chips.append(chip)
	iodine_chip=box(Vector3(.18,.09,.18),Vector3(-2.1,.24,-.35),mat(Color("40324c")))
	transfer_link=box(Vector3(2.35,.055,.055),Vector3(-1.175,1.9,0.),mat(Color("63d9a9")));transfer_link.visible=false

func label(parent:Control,t:String,size:int=13,color:Color=Color("d9e8f4"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",size);l.add_theme_color_override("font_color",color);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(l);return l
func option(parent:Control,items:Array,tip:String)->OptionButton:
	var o=OptionButton.new();o.tooltip_text=tip
	for item in items:o.add_item(item)
	o.item_selected.connect(func(_i):update_selection())
	parent.add_child(o);return o
func button(parent:Control,t:String,tip:String,action:Callable)->Button:
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=34.;b.pressed.connect(action);parent.add_child(b);return b
func build_ui():
	var panels=LabShell.create_panels(self,"Grignard | runtime")
	var controls=panels[0];var readings=panels[1]
	label(controls,"Catalog selection",15)
	label(controls,"Carbon-bearing halide")
	bromide=option(controls,BROMIDES,"Molecular identities, not experimental doses.")
	label(controls,"Carbonyl partner")
	carbonyl=option(controls,CARBONYLS,"Ketone vs aldehyde changes the alcohol class.")
	label(controls,"Carrier identity")
	solvent=option(controls,SOLVENTS,"Catalog reference only; solvent interactions and process conditions are not modeled.")
	label(controls,"Mg · elemental metal | I₂ · iodine (catalog only)",12,Color("98b4bf"))
	controls.add_child(HSeparator.new())
	next_button=button(controls,"Play","Play the normalized simulation timeline; not physical reaction time.",func():playing=not playing;update_state())
	button(controls,"Reset","Return all modeled inventory to the reserve.",reset_diagram)
	progress=ProgressBar.new();progress.max_value=6.;progress.show_percentage=true;controls.add_child(progress)
	label(controls,"Normalized reaction extent; no calibrated kinetics, solvent compatibility, atmosphere chemistry or purification. Debug colors are diagnostics.",12,Color("91a6b9"))
	status=label(readings,"",17,Color("83c9ff"))
	explanation=label(readings,"",13)
	readings.add_child(HSeparator.new());label(readings,"Predicted ideal product",12,Color("86cde9"))
	product=label(readings,"",15,Color("a8e7c1"))
	atoms=label(readings,"",13,Color("f1d5a5"))
	detail=label(readings,"",12,Color("a7c7df"))
	label(readings,"Stoichiometry only • atoms conserved.
No calibrated phase equilibrium, density or kinetic model.",12,Color("91a6b9"))
	# Fixed whiteboard sits above the 3D diagram and remains legible while orbiting.
	var layer=CanvasLayer.new();add_child(layer);layer.layer=10
	var panel=PanelContainer.new();layer.add_child(panel);panel.anchor_left=.5;panel.anchor_right=.5;panel.offset_left=-283.;panel.offset_right=283.;panel.offset_top=70.;panel.offset_bottom=195.;panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=StyleBoxFlat.new();style.bg_color=Color("f1f5ef");style.border_color=Color("8da5a2");style.set_border_width_all(3);style.set_corner_radius_all(7)
	style.content_margin_left=12.;style.content_margin_right=12.;style.content_margin_top=8.;style.content_margin_bottom=8.;panel.add_theme_stylebox_override("panel",style)
	board=label(panel,"",14,Color("243d40"));board.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;board.mouse_filter=Control.MOUSE_FILTER_IGNORE
	board_mobile=label(readings,"",12,Color("d4eef5"));board_mobile.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var apply_board=func(on):panel.visible=not on;board_mobile.visible=on
	LabShell.compact_layout_changed.connect(apply_board);apply_board.call(LabShell.compact_layout)

func update_selection():
	if world==null or bromide==null or carbonyl==null or solvent==null:return
	flush_compute()
	if world.select(bromide.selected,carbonyl.selected,solvent.selected) and gpu_enabled:set_backend(true)
	update_state()
func reset_diagram():
	var bs=bromide.selected;var cs=carbonyl.selected;var ss=solvent.selected
	var want_gpu=gpu_enabled
	playing=false;gpu.cleanup();gpu_enabled=false;pending_dt=0.;gpu_values=PackedFloat32Array()
	world.reset();world.select(bs,cs,ss);previous_time=0.;actual_rate=0.
	set_backend(want_gpu);update_state()
func update_state():
	flush_compute()
	var t:float=world.runtime_time()
	if rate_wall>0.:actual_rate=maxf(0.,(t-previous_time)/rate_wall)
	previous_time=t;rate_wall=0.;report_compute()
	var stage:int=mini(6,floori(t))
	board.text=world.board()
	if board_mobile!=null:board_mobile.text=board.text
	status.text="%s  |  %.0f%%"%[STAGES[stage],t/6.*100.]
	explanation.text=EXPLANATIONS[stage]
	product.text=world.product()
	var ledger:PackedFloat32Array=gpu_values.slice(41,47) if gpu_enabled else world.runtime_atoms()
	atoms.text="Conserved atom equivalents\nC %.2f  H %.2f  O %.2f\nMg %.2f  Br %.2f  I %.2f"%[ledger[0],ledger[1],ledger[2],ledger[3],ledger[4],ledger[5]]
	bromide.disabled=t>0. or playing;carbonyl.disabled=bromide.disabled;solvent.disabled=bromide.disabled
	progress.value=t
	next_button.disabled=stage==6
	next_button.text="Finished" if stage==6 else ("Pause" if playing else "Play")
	var q:PackedFloat32Array=gpu_values.slice(0,40) if gpu_enabled else world.runtime_inventory()
	var lines:Array[String]=[]
	for i in 3:
		var displayed:float=0.
		var parts:Array[String]=[]
		for j in 10:
			if q[i*10+j]>.001:
				parts.append("%s %.2f"%[SPECIES[j],q[i*10+j]])
				if j!=0 and j!=3:displayed+=q[i*10+j]
		var height:float=clampf(displayed*.40,0.,1.45)
		fluids[i].visible=height>.001
		fluids[i].scale.y=maxf(.001,height/1.05)
		fluids[i].position.y=.19+height*.5
		var fraction:float=q[i*10+4]+q[i*10+6]+q[i*10+8]
		var tint:Color=Color("82bcff88").lerp(Color("b581e688"),clampf(fraction,0.,1.))
		fluid_materials[i].albedo_color=VIS.neutral_liquid(.43) if VIS.realistic() else tint
		marker_labels[i].text=["A | Reagent","B | Product","C | Ledger"][i]
		lines.append(["A","B","C"][i]+": "+(", ".join(parts) if not parts.is_empty() else "empty"))
	detail.text="\n".join(lines)+"\nHeadspace chemistry and physical volume not solved."
	for chip in chips:
		chip.visible=q[0]>.001
		chip.scale=Vector3.ONE*maxf(.001,pow(q[0],1./3.))
	iodine_chip.visible=q[3]>.001
	iodine_chip.scale=Vector3.ONE*maxf(.001,pow(q[3],1./3.))
	transfer_link.visible=stage==2 and q[4]>.001 and q[14]>.001

func update_camera():
	var pivot=Vector3(0.,1.5,0.)
	camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):
		yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.06,1.2);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(8.,distance-.5);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(22.,distance+.5);update_camera()
func run_smoke():
	var ledger:PackedFloat32Array=world.runtime_atoms()
	var ok:bool=world.product().contains("2-Phenylpropan-2-ol")
	for i in 60:
		world.runtime_step(.1)
		update_state()
		var actual:PackedFloat32Array=world.runtime_atoms()
		for j in actual.size():ok=ok and absf(actual[j]-ledger[j])<.0001
	world.runtime_step(1.)
	var q:PackedFloat32Array=world.runtime_inventory()
	ok=ok and world.runtime_time()==6. and q[18]>.99 and q[29]>.99
	print("GRIGNARD_RUNTIME_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)
func capture_preview():
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result=get_viewport().get_texture().get_image().save_png("user://chemlab-grignard-preview.png")
	print("GRIGNARD_PREVIEW ",result)
	get_tree().quit(result)

func molecule_snapshots()->Array:
	if world==null:return []
	var q:PackedFloat32Array=gpu_values.slice(0,40) if gpu_enabled else world.runtime_inventory()
	if q.size()<30:return []
	var names=["Magnesium",["Bromobenzene","Bromoethane","Allyl bromide"][bromide.selected],["THF","Diethyl ether","Toluene"][solvent.selected],"Iodine","Organomagnesium (formal)",["Acetone","Acetaldehyde","Benzaldehyde"][carbonyl.selected],"Alkoxide (formal)","Formal donor","Alcohol (formal)","Salt ledger"]
	var out=[]
	for i in 3:out.append({"title":["Vessel A","Vessel B","Vessel C"][i],"names":names,"amounts":q.slice(i*10,i*10+10),"basis":"Symbolic model equivalents; unresolved formal species indicated"})
	return out

func molecule_hover_slot()->int:
	if camera==null:return -1
	var cursor=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if cursor.x<342. or cursor.x>area.x-318. or cursor.y<66.:return -1
	return molecule_slot_at(cursor)
func molecule_slot_at(cursor:Vector2)->int:
	if camera==null:return -1
	var origin=camera.project_ray_origin(cursor);var ray=camera.project_ray_normal(cursor)
	var pick=-1;var nearest=INF
	for i in 3:
		var box_bounds=AABB(Vector3((i-1)*2.35-.85,.15,-.85),Vector3(1.7,1.9,1.7))
		var hit=box_bounds.intersects_ray(origin,ray)
		if hit is Vector3:
			var d=origin.distance_to(hit)
			if d<nearest:nearest=d;pick=i
	return pick
