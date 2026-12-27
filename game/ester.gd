extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const REACTION_GPU=preload("res://gpu_lumped_reactions.gd")
var gpu=REACTION_GPU.new()
const CHART = preload("res://reaction_chart.gd")
const SPECIES = ["Acetic acid", "Ethanol", "Ethyl acetate", "Water"]
const FORMULAS = ["CH3COOH", "C2H5OH", "CH3COOC2H5", "H2O"]
const COLORS = [Color("#f99384"), Color("#83c9ff"), Color("#c0a3ff"), Color("#62d8b1")]
const VESSEL_CENTER = Vector3(0., 1.3, 0.)
var world
var camera: Camera3D
var liquid: MeshInstance3D
var liquid_material: StandardMaterial3D
var composition_overlay: CheckButton
var fraction_segments: Array[ColorRect] = []
var chart
var readings: Array[Label] = []
var status: Label
var heat_label: Label
var feedback: Label
var preset: OptionButton
var speed: HSlider
var amount: HSlider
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
	if not ClassDB.class_exists("EsterWorld"):
		push_error("EsterWorld missing; build the Rust extension")
		get_tree().quit(1)
		return
	world = ClassDB.instantiate("EsterWorld")
	gpu.setup(0,world)
	gpu.switch_backend(LabShell.compute_requested_gpu,world)
	LabShell.compute_backend_changed.connect(set_compute_backend)
	build_scene()
	build_ui()
	update_camera()
	update_readings()
	var args = OS.get_cmdline_user_args()
	if "--ester-gpu-smoke" in args:
		run_gpu_smoke()
	elif "--ester-smoke" in args:
		gpu.switch_backend(false,world)
		run_smoke()
	elif "--ester-preview" in args:
		paused = false
		pause_button.text = "Pause"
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
	liquid_material = LAB_VISUALS.liquid()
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
	var panels = LabShell.create_panels(self,"Esterification")
	var v = panels[0]
	var r = panels[1]
	label(v,"Acid + alcohol <-> ester + water",13,Color("dfeeff"),"Reversible reaction of acetic acid and ethanol to ethyl acetate and water.")
	label(v,"Ideal, well-mixed reference model",12,Color("91a6b9"),"The model is isothermal; temperature, heat and spatial diffusion are not solved here.")
	label(v,"Starting mixture",13)
	preset = OptionButton.new()
	preset.tooltip_text = "Choose a virtual initial composition; this resets reaction time and history."
	preset.add_item("Reactants: acid + ethanol",0)
	preset.add_item("Products: ester + water",1)
	preset.add_item("Reactants + water",2)
	preset.add_item("Empty vessel",3)
	preset.item_selected.connect(func(i):reset_experiment(i))
	v.add_child(preset)
	v.add_child(HSeparator.new())
	label(v,"Add virtual species",13)
	amount = HSlider.new()
	amount.min_value = .05
	amount.max_value = .5
	amount.step = .05
	amount.value = .25
	amount.custom_minimum_size.y = 24.
	amount.tooltip_text = "The dose is a dimensionless model amount, not a laboratory volume or mass."
	v.add_child(amount)
	var dose_label = label(v,"Dose: 0.25 model units",12,Color("91a6b9"))
	amount.value_changed.connect(func(n):dose_label.text = "Dose: %.2f model units"%n)
	for i in range(4):
		var b = button(v,"+ "+SPECIES[i],FORMULAS[i]+" | Add model amount. The reaction re-equilibrates after mixing.",add_species.bind(i))
		b.add_theme_color_override("font_color",COLORS[i])
	feedback = label(v,"",12,Color("8adeba"))
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(HSeparator.new())
	label(v,"Model clock",13)
	speed = HSlider.new()
	speed.min_value = .10
	speed.max_value = 4.
	speed.step = .10
	speed.value = .50
	speed.custom_minimum_size.y = 22.
	speed.tooltip_text = "Set speed of the dimensionless illustrative rate; 1x is not calibrated real-world time."
	v.add_child(speed)
	var speed_l = label(v,"0.50 model units / s",12,Color("91a6b9"))
	speed.value_changed.connect(func(n):speed_l.text="%.2f model units / s"%n)
	var row = HBoxContainer.new()
	v.add_child(row)
	pause_button = button(row,"Play","Start or pause the model clock.",toggle_pause)
	button(row,"Step","Advance the solver by 0.25 model time units.",func():gpu.advance(world,.25);update_readings())
	button(v,"Reset mixture","Return to the selected virtual mixture and clear chart.",func():reset_experiment(preset.selected))
	composition_overlay = CheckButton.new()
	composition_overlay.text = "Composition tint (overlay)"
	composition_overlay.button_pressed = not LAB_VISUALS.realistic()
	LAB_VISUALS.watch_mode(self,func(realistic):composition_overlay.button_pressed=not realistic;update_readings())
	composition_overlay.tooltip_text = "Blend one illustrative color from the bulk composition. This tint is not the real color of the solution."
	composition_overlay.toggled.connect(func(_enabled):update_readings())
	v.add_child(composition_overlay)
	label(v,"Clear, homogeneous solution",12,Color("91a6b9"),"The continuously filled liquid represents a well-mixed model. Its level represents normalized total amount, not calibrated volume. No particles, flow or phase boundaries are simulated.")
	label(v,"Drag: orbit | Wheel: zoom",12,Color("91a6b9"),"Hover the vessel to inspect the current bulk composition.")
	for i in range(4):
		readings.append(label(r,SPECIES[i],14,COLORS[i],FORMULAS[i]+" | Model amount and fraction of the current mixture."))
	var fractions = HBoxContainer.new()
	fractions.custom_minimum_size.y = 10.
	fractions.add_theme_constant_override("separation",0)
	fractions.tooltip_text = "Bulk mole-fraction representation (not four physical liquid layers)."
	r.add_child(fractions)
	for i in range(4):
		var segment = ColorRect.new()
		segment.color = COLORS[i]
		segment.tooltip_text = SPECIES[i] + " | Bulk composition fraction"
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fractions.add_child(segment)
		fraction_segments.append(segment)
	r.add_child(HSeparator.new())
	status = label(r,"",13,Color("c8d7e5"),"Q is the current ideal reaction quotient; K is the reference equilibrium quotient. Equal means equilibrium. Model time has no calibrated physical units.")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heat_label=label(r,"",12,Color("e7c48f"),"Standard-state enthalpy at 298.15 K from NIST formation data, net extent heat on a virtual molar basis; not calorimetry of the mixture.")
	chart = CHART.new()
	r.add_child(chart)
	label(r,"Ideal K = 3.38 | normalized time",12,Color("91a6b9"),"Reference equilibrium quotient from a teaching experiment. Does not predict activity coefficients, phase separation or physical temperature.")
	var layer = CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	hover = PanelContainer.new()
	hover.add_theme_stylebox_override("panel",LabShell.panel_style(8.))
	hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hover)
	hover_label = label(hover,"",12)
	hover.hide()

func reset_experiment(i: int):
	gpu.checkpoint(world)
	world.reset(i);gpu.after_input(world)
	paused = true
	pause_button.text = "Play"
	feedback.text = "Mixture reset. Press Play."
	chart.reset()
	update_readings()

func toggle_pause():
	paused = not paused
	pause_button.text = "Play" if paused else "Pause"

func add_species(i: int):
	gpu.checkpoint(world)
	var accepted: float = world.add_species(i,amount.value)
	gpu.after_input(world)
	feedback.text = "Added %.2f %s" % [accepted,SPECIES[i]] if accepted > 0. else "Vessel at model capacity."
	update_readings()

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

func _process(delta: float):
	if world == null:
		return
	if not paused:
		gpu.advance(world,delta*speed.value)
	display_refresh += delta
	if display_refresh >= .10:
		display_refresh = 0.
		update_readings()
	update_hover()

func update_readings():
	gpu.checkpoint(world)
	last_stats = world.stats()
	if last_stats.size() < 8:
		return
	LabShell.report_solver(self,gpu.actual(),"1 vessel | 4 species | virtual",gpu.last_ms,0. if paused else speed.value,last_stats[4])
	var total := 0.
	for i in range(4):
		total += last_stats[i]
	for i in range(4):
		var frac = last_stats[i]/total if total > 0. else 0.
		readings[i].text = "%-14s %5.3f | %4.1f%%" % [SPECIES[i],last_stats[i],frac*100.]
	var quotient = "n/a" if not is_finite(last_stats[5]) else "%.3f"%last_stats[5]
	var direction = "At equilibrium"
	if not is_finite(last_stats[5]) or last_stats[5] > last_stats[7]+.005:
		direction = "Reverse (hydrolysis)"
	elif last_stats[5] < last_stats[7]-.005:
		direction = "Forward (esterification)"
	if total <= 0.:
		direction = "Empty vessel"
	status.text = "Time: %.2f model units\nQ: %s   |   K: %.2f\nEquilibrium ester: %.3f\n%s" % [last_stats[4],quotient,last_stats[7],last_stats[6],direction]
	var thermal:PackedFloat32Array=world.thermo()
	heat_label.text="Ref. reaction heat %.2f kJ/mol\nNet heat %.3f kJ (model basis)"%[thermal[0],thermal[1]]
	chart.push_sample(last_stats)
	var height := clampf(total*.58,.05,2.6)
	liquid.visible = total>0.
	liquid.scale.y = height
	liquid.position.y = .2+height*.5
	var tint := Color(0.,0.,0.,1.)
	for i in range(4):
		var share: float = last_stats[i]/total if total > 0. else 0.
		fraction_segments[i].visible = share > 0.
		fraction_segments[i].size_flags_stretch_ratio = maxf(.0001,share)
		tint.r += COLORS[i].r*share
		tint.g += COLORS[i].g*share
		tint.b += COLORS[i].b*share
	var neutral := LAB_VISUALS.neutral_liquid(.32)
	liquid_material.albedo_color = neutral
	if composition_overlay.button_pressed and total > 0.:
		tint.a = .55
		liquid_material.albedo_color = neutral.lerp(tint,.80)

func update_hover():
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if hover == null or last_stats.size()<8:
		return
	var cursor = get_viewport().get_mouse_position()
	var area = get_viewport().get_visible_rect().size
	# Keep the 3D inspection tooltip out of both side panels and persistent navigation.
	if cursor.x<=342. or cursor.x>=area.x-318. or cursor.y<66.:
		hover.hide()
		return
	var ray_o = camera.project_ray_origin(cursor)
	var ray = camera.project_ray_normal(cursor)
	var projected = ray_o + ray*maxf(0.,(VESSEL_CENTER-ray_o).dot(ray))
	if projected.distance_to(VESSEL_CENTER)>1.65:
		hover.hide()
		return
	hover_label.text = "Virtual well-mixed vessel\nAcid %.3f | Ethanol %.3f\nEster %.3f | Water %.3f\nIsothermal reference; T not solved" % [last_stats[0],last_stats[1],last_stats[2],last_stats[3]]
	hover.position = Vector2(minf(cursor.x+16.,area.x-315.),minf(cursor.y+16.,area.y-105.))
	hover.show()

func run_smoke():
	world.reset(0)
	world.advance(25.)
	var a: PackedFloat32Array = world.stats()
	var added: float = world.add_species(3,.25)
	world.advance(25.)
	var b: PackedFloat32Array = world.stats()
	world.reset(3)
	var c: PackedFloat32Array = world.stats()
	var ok: bool = a.size()==8 and a[2]>.50 and absf(a[5]-a[7])<.02 and added>0. and b[2]<a[2] and c[0]+c[1]+c[2]+c[3]<.0001
	print("ESTER_SMOKE ",ok," first=",a," water_shift=",b," empty=",c)
	get_tree().quit(0 if ok else 2)

func capture_preview():
	await get_tree().create_timer(3.).timeout
	var path = ProjectSettings.globalize_path("user://chemlab-ester-preview.png")
	await RenderingServer.frame_post_draw
	var result = get_viewport().get_texture().get_image().save_png(path)
	print("ESTER_PREVIEW ",path," error=",result)
	get_tree().quit(0 if result==OK else 2)


func set_compute_backend(want:bool):
	gpu.switch_backend(want,world)
	update_readings()

func _exit_tree():
	gpu.cleanup()

func run_gpu_smoke():
	if not gpu.available:
		print("ESTER_GPU_SMOKE unavailable");get_tree().quit(2);return
	var cpu=ClassDB.instantiate("EsterWorld")
	var ok=true
	for i in [0,1,2,3]:
		world.reset(i);cpu.reset(i);gpu.switch_backend(true,world);gpu.after_input(world)
		for j in 240:
			gpu.advance(world,.1);cpu.advance(.1)
			if j%8==7:ok=gpu.checkpoint(world) and ok
		gpu.checkpoint(world)
		var a:PackedFloat32Array=world.gpu_state();var b:PackedFloat32Array=cpu.gpu_state()
		for q in 6:ok=ok and absf(a[q]-b[q])<.001
		gpu.switch_backend(false,world)
		world.add_species(0,.25);cpu.add_species(0,.25)
		world.advance(.5);cpu.advance(.5)
		gpu.switch_backend(true,world)
		for j in 16:gpu.advance(world,.1);cpu.advance(.1)
		ok=gpu.checkpoint(world) and ok
		a=world.gpu_state();b=cpu.gpu_state()
		for q in 6:ok=ok and absf(a[q]-b[q])<.001
		gpu.switch_backend(false,world)
	print("ESTER_GPU_SMOKE ",ok," uploads=",gpu.uploads," readbacks=",gpu.readbacks)
	get_tree().quit(0 if ok else 2)

func molecule_snapshots()->Array:
	return [{"title":"Reaction vessel","names":SPECIES,"amounts":last_stats.slice(0,4),"basis":"Model equivalents · mole fraction"}]

func molecule_slot_at(point:Vector2)->int:
	if camera==null:return -1
	var o=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point)
	return 0 if (o+ray*maxf(0.,(VESSEL_CENTER-o).dot(ray))).distance_to(VESSEL_CENTER)<=1.65 else -1
