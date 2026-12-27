extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const REACTION_GPU=preload("res://gpu_lumped_reactions.gd")
var gpu=REACTION_GPU.new()
# Symbolic cross-aldol pathway with conserved virtual inventories.
const SPECIES = ["Benzaldehyde", "Acetone", "Benzalacetone", "Dibenzalacetone", "Water"]
const FORMULAS = ["C7H6O", "C3H6O", "C10H10O", "C17H14O", "H2O"]
const COLORS = [Color("#83c9ff"), Color("#62d8b1"), Color("#f1bd76"), Color("#d59bff"), Color("#89a5c3")]
const ROLE = ["electrophile; no alpha-H", "2 alpha methyl sites", "1 alpha methyl site", "track ends here", "coproduct"]
const VESSEL_CENTER = Vector3(0., 1.3, 0.)
var world
var camera: Camera3D
var liquid: MeshInstance3D
var liquid_material: StandardMaterial3D
var composition_overlay: CheckButton
var fraction_segments: Array[ColorRect] = []
var readings: Array[Label] = []
var status: Label
var feedback: Label
var preset: OptionButton
var speed: HSlider
var amount: HSlider
var base_kind: OptionButton
var compatible: CheckButton
var pause_button: Button
var hover: PanelContainer
var hover_label: Label
var last_stats: PackedFloat32Array
var yaw := 0.20
var pitch := 0.35
var distance := 9.3
var paused := true
var display_refresh := 0.

func _ready():
	if not ClassDB.class_exists("AldolWorld"):
		push_error("AldolWorld missing; build the Rust extension")
		get_tree().quit(1)
		return
	world = ClassDB.instantiate("AldolWorld")
	gpu.setup(1,world)
	gpu.switch_backend(LabShell.compute_requested_gpu,world)
	LabShell.compute_backend_changed.connect(set_compute_backend)
	build_scene()
	build_ui()
	update_camera()
	update_readings()
	var args = OS.get_cmdline_user_args()
	if "--aldol-gpu-smoke" in args:
		run_gpu_smoke()
	elif "--aldol-smoke" in args:
		gpu.switch_backend(false,world)
		run_smoke()
	elif "--aldol-preview" in args:
		gpu.advance(world,3.,2,true)
		update_readings()
		capture_preview.call_deferred()

func mat(c: Color, rough: float = .4) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func node_mesh(g: Mesh, p: Vector3, m: Material) -> MeshInstance3D:
	var node = MeshInstance3D.new()
	node.mesh = g
	node.position = p
	node.material_override = m
	add_child(node)
	return node

func box(size: Vector3, p: Vector3, m: Material) -> MeshInstance3D:
	var g=ASSETS.box(size)
	return node_mesh(g, p, m)

func cylinder(radius: float, height: float, p: Vector3, m: Material, open_top: bool = false) -> MeshInstance3D:
	var g = CylinderMesh.new()
	g.top_radius = radius
	g.bottom_radius = radius
	g.height = height
	g.radial_segments = 64
	g.cap_top = not open_top
	g.cap_bottom = not open_top
	return node_mesh(g, p, m)

func build_scene():
	var env = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("151f2d")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("c5dbed")
	e.ambient_light_energy = .9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	LAB_VISUALS.studio(e)
	env.environment = e
	add_child(env)
	var key = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55., -20., 0.)
	key.light_energy = 1.6
	key.shadow_enabled = true
	add_child(key)
	var fill = OmniLight3D.new()
	fill.position = Vector3(-3., 4., 3.)
	fill.light_energy = 1.3
	fill.omni_range = 10.
	add_child(fill)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 43.
	add_child(camera)
	box(Vector3(10., .18, 8.), Vector3(0., -.18, 0.), mat(Color("314153")))
	var base_mat = mat(Color("536679"), .28)
	base_mat.metallic = .3
	cylinder(1.70, .22, Vector3(0., .04, 0.), base_mat)
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.04))
	var vessel = cylinder(1.55, 2.85, Vector3(0., 1.60, 0.), glass, true)
	vessel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim = mat(Color("98bacc"), .25)
	rim.metallic = .25
	var ring = TorusMesh.new()
	ring.inner_radius = 1.50
	ring.outer_radius = 1.59
	node_mesh(ring, Vector3(0.,3.025,0.), rim)
	node_mesh(ring, Vector3(0., .205,0.), rim)
	for i in range(1, 6):
		box(Vector3(.32,.025,.028),Vector3(0.0,.40+i*.40,1.55),rim)
	# One continuous homogeneous liquid; no pseudo-molecules or artificial phase boundaries.
	liquid_material=LAB_VISUALS.liquid(LAB_VISUALS.neutral_liquid(.32))
	liquid = cylinder(1.46,1.,Vector3(0.,.8,0.),liquid_material)
	liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func label(parent: Control, s: String, n: int = 13, c: Color = Color("c8d7e5"), tip: String = "") -> Label:
	var l = Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", n)
	l.add_theme_color_override("font_color", c)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func button(parent: Control, s: String, tip: String, action: Callable) -> Button:
	var b = Button.new()
	b.text = s
	b.tooltip_text = tip
	b.custom_minimum_size.y = 34.
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func build_ui():
	var panels = LabShell.create_panels(self,"Cross-aldol condensation")
	var v = panels[0]
	var r = panels[1]
	label(v,"Benzaldehyde + acetone",14,Color("dfeeff"))
	label(v,"Mono / bis condensation pathways",12,Color("91a6b9"))
	label(v,"Starting virtual mixture",13)
	preset=OptionButton.new()
	preset.add_item("Both carbonyls",0)
	preset.add_item("Benzaldehyde only",1)
	preset.add_item("Acetone only",2)
	preset.add_item("Empty vessel",3)
	preset.tooltip_text="Choose an illustrative inventory, not lab amounts."
	preset.item_selected.connect(func(i):reset_experiment(i))
	v.add_child(preset)
	v.add_child(HSeparator.new())
	label(v,"Base character",13,Color("dfeeff"),"Nucleophilicity and ability to transfer a proton are distinct and depend on environment.")
	base_kind=OptionButton.new()
	base_kind.add_item("No base",0)
	base_kind.add_item("Nucleophilic base (abstract)",1)
	base_kind.add_item("Non-nucleophilic base (abstract)",2)
	base_kind.select(2)
	base_kind.tooltip_text="Abstract categories only. No real reagent or reaction conditions are specified."
	base_kind.item_selected.connect(func(_i):update_readings())
	v.add_child(base_kind)
	compatible=CheckButton.new();compatible.text="Proton transfer compatible";compatible.button_pressed=true
	compatible.tooltip_text="Model gate: ability to enolize the donor in the selected environment. Neither base type alone guarantees this."
	compatible.toggled.connect(func(_on):update_readings())
	v.add_child(compatible)
	v.add_child(HSeparator.new())
	label(v,"Add carbonyl (virtual units)",13)
	amount=HSlider.new();amount.min_value=.05;amount.max_value=.5;amount.step=.05;amount.value=.25;amount.custom_minimum_size.y=22.
	amount.tooltip_text="Normalized model amount, not a practical dose or molar quantity."
	v.add_child(amount)
	var dose_l=label(v,"Amount 0.25",12,Color("91a6b9"))
	amount.value_changed.connect(func(n):dose_l.text="Amount %.2f"%n)
	for i in range(2):
		var b=button(v,"+ "+SPECIES[i],world.species_note(i),add_species.bind(i));b.add_theme_color_override("font_color",COLORS[i])
	feedback=label(v,"",12,Color("8adeba"));feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	v.add_child(HSeparator.new())
	label(v,"Model clock",13)
	speed=HSlider.new();speed.min_value=.10;speed.max_value=5.;speed.step=.10;speed.value=1.;speed.custom_minimum_size.y=22.
	speed.tooltip_text="Dimensionless teaching time; not measured chemical kinetics."
	v.add_child(speed)
	var speed_l=label(v,"1.00 model units / s",12,Color("91a6b9"));speed.value_changed.connect(func(n):speed_l.text="%.2f model units / s"%n)
	var row=HBoxContainer.new();v.add_child(row)
	pause_button=button(row,"Play","Start or pause the model clock.",toggle_pause)
	button(row,"Step","Advance one small model step.",func():advance(.25);update_readings())
	button(v,"Reset mixture","Restore selected virtual inventory.",func():reset_experiment(preset.selected))
	composition_overlay=CheckButton.new();composition_overlay.text="Composition tint (overlay)";composition_overlay.button_pressed=not LabShell.realistic_view
	composition_overlay.tooltip_text="Color represents calculated bulk composition, not the physical color or phase of the mixture."
	composition_overlay.toggled.connect(func(_on):update_readings());v.add_child(composition_overlay)
	LAB_VISUALS.watch_mode(self,func(realistic):composition_overlay.set_pressed_no_signal(not realistic);update_readings())
	label(v,"No physical yield or reagent recipe.",12,Color("e9bb8d"))
	label(v,"Drag: orbit | Wheel: zoom",11,Color("91a6b9"))
	for i in range(5):
		var card=label(r,SPECIES[i],14,COLORS[i],FORMULAS[i]+" | "+world.species_note(i));card.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;readings.append(card)
	var strip=HBoxContainer.new();strip.custom_minimum_size.y=10.;strip.add_theme_constant_override("separation",0);r.add_child(strip)
	for i in range(5):
		var c=ColorRect.new();c.color=COLORS[i];c.size_flags_horizontal=Control.SIZE_EXPAND_FILL;c.tooltip_text=SPECIES[i]+" model composition";strip.add_child(c);fraction_segments.append(c)
	r.add_child(HSeparator.new())
	status=label(r,"",13,Color("c8d7e5"),"Base compatibility is independent of nucleophilicity. The model tracks both sequential reactions, not measured yields.")
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label(r,"Literature: mono + bis observed.",11,Color("91a6b9"))
	label(r,"Kinetics illustrative; phases omitted.",11,Color("91a6b9"))
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer);hover=PanelContainer.new();hover.mouse_filter=Control.MOUSE_FILTER_IGNORE;hover.add_theme_stylebox_override("panel",LabShell.panel_style(8.));layer.add_child(hover);hover_label=label(hover,"",12);hover.hide()

func reset_experiment(i:int):
	gpu.checkpoint(world)
	world.reset(i);gpu.after_input(world);paused=true;pause_button.text="Play";feedback.text="Mixture reset.";update_readings()
func toggle_pause():
	paused=not paused;pause_button.text="Play" if paused else "Pause"
func add_species(i:int):
	gpu.checkpoint(world)
	var accepted:float=world.add_species(i,amount.value);gpu.after_input(world);feedback.text="Added %.2f %s"%[accepted,SPECIES[i]] if accepted>0. else "Vessel at model capacity.";update_readings()
func advance(dt:float):
	gpu.advance(world,dt,base_kind.selected,compatible.button_pressed)

func update_camera():
	var pivot = Vector3(0., 1.45, 0.)
	camera.position = pivot + Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(pivot,Vector3.UP)

func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT or event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		yaw -= event.relative.x*.009
		pitch = clampf(pitch+event.relative.y*.009,.04,1.32)
		update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(6.6,distance-.5)
			update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(15.,distance+.5)
			update_camera()

func _process(delta:float):
	if world==null:return
	if not paused:advance(delta*speed.value)
	display_refresh+=delta
	if display_refresh>.10:display_refresh=0.;update_readings()
	update_hover()
func update_readings():
	gpu.checkpoint(world)
	last_stats=world.stats()
	if last_stats.size()!=8:return
	LabShell.report_solver(self,gpu.actual(),"1 vessel | 5 species | virtual",gpu.last_ms,0. if paused else speed.value,last_stats[5])
	var total=0.
	for i in 5:total+=last_stats[i]
	var tint=Color(0.,0.,0.,1.)
	for i in 5:
		var share:float=last_stats[i]/total if total>0. else 0.
		readings[i].text="%s %.3f\n%s | %s"%[SPECIES[i],last_stats[i],FORMULAS[i],ROLE[i]]
		fraction_segments[i].visible=share>.0001;fraction_segments[i].size_flags_stretch_ratio=maxf(.0001,share)
		tint.r+=COLORS[i].r*share;tint.g+=COLORS[i].g*share;tint.b+=COLORS[i].b*share
	var gate="Base compatible: pathway enabled" if base_kind.selected!=0 and compatible.button_pressed else "Pathway disabled in this model"
	status.text="%s\nMono extent %.3f | Bis extent %.3f\nModel time %.2f"%[gate,last_stats[6],last_stats[7],last_stats[5]]
	var h=clampf(total*.38,.05,2.6);liquid.visible=total>0.;liquid.scale.y=h;liquid.position.y=.2+h*.5
	var neutral=Color(.70,.84,.91,.42);tint.a=.55
	liquid_material.albedo_color=neutral.lerp(tint,.8) if composition_overlay.button_pressed else neutral
func update_hover():
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if hover==null or last_stats.size()!=8:return
	var cursor=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if cursor.x<=342. or cursor.x>=area.x-318. or cursor.y<66.:hover.hide();return
	var origin=camera.project_ray_origin(cursor);var ray=camera.project_ray_normal(cursor)
	if (origin+ray*maxf(0.,(VESSEL_CENTER-origin).dot(ray))).distance_to(VESSEL_CENTER)>1.65:hover.hide();return
	hover_label.text="Virtual bulk composition\nAldehyde %.3f | Acetone %.3f\nMono %.3f | Bis %.3f | Water %.3f\nNo phase or temperature solved"%[last_stats[0],last_stats[1],last_stats[2],last_stats[3],last_stats[4]]
	hover.position=Vector2(minf(cursor.x+16.,area.x-315.),minf(cursor.y+16.,area.y-105.));hover.show()
func run_smoke():
	world.reset(0);world.advance(5.,0,true)
	var blocked:PackedFloat32Array=world.stats()
	world.advance(5.,2,false);var incompatible:PackedFloat32Array=world.stats()
	world.advance(.05,2,true);var first:PackedFloat32Array=world.stats()
	world.advance(10.,2,true);var both:PackedFloat32Array=world.stats()
	var ok=blocked[2]==0. and incompatible[2]==0. and first[2]>0. and first[3]==0. and both[3]>0. and absf(both[4]-both[6]-both[7])<.0001
	print("ALDOL_SMOKE ",ok," blocked=",blocked," mono=",first," both=",both);get_tree().quit(0 if ok else 2)
func capture_preview():
	await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-aldol-preview.png");var result=get_viewport().get_texture().get_image().save_png(path);print("ALDOL_PREVIEW ",path," error=",result);get_tree().quit(0 if result==OK else 2)


func set_compute_backend(want:bool):
	gpu.switch_backend(want,world)
	update_readings()

func _exit_tree():
	gpu.cleanup()

func run_gpu_smoke():
	if not gpu.available:
		print("ALDOL_GPU_SMOKE unavailable");get_tree().quit(2);return
	var cpu=ClassDB.instantiate("AldolWorld")
	var ok=true
	for i in [0,1,2,3]:
		world.reset(i);cpu.reset(i);gpu.switch_backend(true,world);gpu.after_input(world)
		for j in 240:
			var kind:int=0 if j<10 else 2
			var gate:bool=j>=20
			gpu.advance(world,.1,kind,gate);cpu.advance(.1,kind,gate)
			if j%8==7:ok=gpu.checkpoint(world) and ok
		gpu.checkpoint(world)
		var a:PackedFloat32Array=world.gpu_state();var b:PackedFloat32Array=cpu.gpu_state()
		for q in 8:ok=ok and absf(a[q]-b[q])<.001
		gpu.switch_backend(false,world)
		world.add_species(0,.25);cpu.add_species(0,.25)
		world.advance(.5,2,true);cpu.advance(.5,2,true)
		gpu.switch_backend(true,world)
		for j in 16:gpu.advance(world,.1,2,true);cpu.advance(.1,2,true)
		ok=gpu.checkpoint(world) and ok
		a=world.gpu_state();b=cpu.gpu_state()
		for q in 8:ok=ok and absf(a[q]-b[q])<.001
		gpu.switch_backend(false,world)
	print("ALDOL_GPU_SMOKE ",ok," uploads=",gpu.uploads," readbacks=",gpu.readbacks)
	get_tree().quit(0 if ok else 2)

func molecule_snapshots()->Array:
	return [{"title":"Reaction vessel","names":SPECIES,"amounts":last_stats.slice(0,5),"basis":"Model equivalents · mole fraction; stereo unspecified"}]

func molecule_slot_at(point:Vector2)->int:
	if camera==null:return -1
	var o=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point)
	return 0 if (o+ray*maxf(0.,(VESSEL_CENTER-o).dot(ray))).distance_to(VESSEL_CENTER)<=1.65 else -1
