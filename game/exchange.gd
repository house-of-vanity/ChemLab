extends Node3D
const LAB_VISUALS=preload("res://lab_visuals.gd")
const SMALL_GPU=preload("res://gpu_small_physics.gd")
## Well-mixed, finite CO2 inventory in an educational reference chamber.
## Phase tints visualize inventory only; the actual gas and dissolved CO2 are colorless.
const GAS_COLOR = Color("#e4af72")
const WATER_COLOR = Color("#65d4d2")
const CENTRE = Vector3(0., 2.1, 0.)
var world
var camera: Camera3D
var liquid_tint: StandardMaterial3D
var gas_tint: StandardMaterial3D
var preset: OptionButton
var temperature: HSlider
var speed: HSlider
var pause_button: Button
var temperature_label: Label
var status_label: Label
var gas_label: Label
var water_label: Label
var balance_label: Label
var equilibrium_label: Label
var hover: PanelContainer
var hover_label: Label
var state: PackedFloat32Array
var paused := true
var elapsed := 0.
var initial_inventory := 0.
var yaw := .40
var pitch := .32
var distance := 10.5
var refresh := 0.

func _ready():
	if not ClassDB.class_exists("ExchangeWorld"):
		push_error("ExchangeWorld missing; rebuild Rust extension")
		get_tree().quit(1)
		return
	world=SMALL_GPU.new()
	world.configure(ClassDB.instantiate("ExchangeWorld"),1,bool(LabShell.get("compute_requested_gpu")))
	if LabShell.has_signal("compute_backend_changed"):LabShell.connect("compute_backend_changed",func(want):world.select_backend(want);update_visuals())
	build_scene()
	build_ui()
	build_inspector()
	update_camera()
	reset_model()
	var args = OS.get_cmdline_user_args()
	if "--small-gpu-smoke" in OS.get_cmdline_user_args():
		get_tree().quit(0 if world.parity_test() else 2)
		return
	if "--exchange-smoke" in args:
		run_smoke()
	elif "--exchange-preview" in args:
		paused = false
		pause_button.text = "Pause"
		capture_preview.call_deferred()

func material(c: Color, rough: float = .5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func node_mesh(g: Mesh, pos: Vector3, m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = g
	n.position = pos
	n.material_override = m
	add_child(n)
	return n

func box(sz: Vector3, p: Vector3, m: Material) -> MeshInstance3D:
	var g := BoxMesh.new()
	g.size = sz
	return node_mesh(g,p,m)

func build_scene():
	var environment := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("151e2a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("d2e5f8")
	e.ambient_light_energy = .85
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	LAB_VISUALS.studio(e)
	environment.environment = e
	add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52,-35,0)
	light.light_energy = 2.0
	light.shadow_enabled = true
	add_child(light)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 44.
	add_child(camera)
	box(Vector3(13.,.14,9.),Vector3(0.,-.14,0.),material(Color("344452")))
	var frame := material(Color("526b81"),.26)
	frame.metallic = .25
	box(Vector3(3.6,.2,3.),Vector3(0.,.1,0.),frame)
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.04))
	var water := LAB_VISUALS.liquid()
	liquid_tint=water
	var liquid := box(Vector3(3.32,1.65,2.72),Vector3(0.,1.03,0.),water)
	liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [-1.7,1.7]:
		for z in [-1.4,1.4]:
			box(Vector3(.065,3.8,.065),Vector3(x,2.1,z),frame)
	for y in [.21,3.99]:
		for x in [-1.7,1.7]:
			box(Vector3(.065,.065,2.85),Vector3(x,y,0.),frame)
		for z in [-1.4,1.4]:
			box(Vector3(3.45,.065,.065),Vector3(0.,y,z),frame)
	for x in [-1.7,1.7]:
		var n := box(Vector3(.012,3.75,2.8),Vector3(x,2.1,0.),glass)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z in [-1.4,1.4]:
		var n := box(Vector3(3.4,3.75,.012),Vector3(0.,2.1,z),glass)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lid := box(Vector3(3.4,.025,2.8),Vector3(0.,4.02,0.),glass)
	lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gas_tint=material(Color(.8,.6,.3,.04),.5)
	gas_tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;gas_tint.cull_mode=BaseMaterial3D.CULL_DISABLED;gas_tint.render_priority=1
	var gas_overlay=box(Vector3(3.32,2.05,2.72),Vector3(0.,2.91,0.),gas_tint);gas_overlay.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func label(parent: Control, t: String, n: int = 13, c: Color = Color("c8d7e5"), tip := "") -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size",n)
	l.add_theme_color_override("font_color",c)
	l.mouse_filter = Control.MOUSE_FILTER_PASS if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE
	l.tooltip_text = tip
	parent.add_child(l)
	return l

func button(parent: Control, t: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(0.,34.)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func build_ui():
	var panels := LabShell.create_panels(self,"CO2 / water exchange")
	var controls := panels[0]
	var readings := panels[1]
	label(controls,"Closed virtual reference chamber",14)
	label(controls,"Finite gas and dissolved inventory",12)
	label(controls,"STARTING STATE",11)
	preset = OptionButton.new()
	preset.add_item("Air + initially CO2-free water")
	preset.add_item("Water with excess dissolved CO2")
	preset.add_item("Pre-equilibrated reference")
	preset.tooltip_text = "Select a reference initial inventory. No gas is externally supplied during the run."
	preset.item_selected.connect(func(_i):reset_model())
	controls.add_child(preset)
	controls.add_child(HSeparator.new())
	temperature_label = label(controls,"Temperature: 25 C",13)
	temperature = HSlider.new()
	temperature.min_value = 15.
	temperature.max_value = 35.
	temperature.step = 1.
	temperature.value = 25.
	temperature.tooltip_text = "Reference water temperature changes the modeled equilibrium, not chamber geometry."
	controls.add_child(temperature)
	temperature.value_changed.connect(set_temperature)
	controls.add_child(HSeparator.new())
	var speed_label := label(controls,"Model clock: 1x",13)
	speed = HSlider.new()
	speed.min_value = 1.
	speed.max_value = 64.
	speed.step = 1.
	speed.value = 1.
	speed.tooltip_text = "Time multiplier. Transfer rate is an illustrative assumption, not a calibrated real apparatus."
	speed.value_changed.connect(func(n):speed_label.text = "Model clock: %.0fx"%n)
	controls.add_child(speed)
	var actions := HBoxContainer.new()
	controls.add_child(actions)
	pause_button = button(actions,"Resume","Pause or resume the transfer model.",func():
		paused = not paused
		pause_button.text = "Resume" if paused else "Pause")
	button(actions,"Step","Advance one model second.",func():advance_model(1.);update_visuals())
	button(controls,"Reset","Restore the selected finite reference inventory.",reset_model)
	label(controls,"Tint illustrates inventory fractions.",12)
	label(controls,"Actual CO2 is colorless; no bubbles modeled.",11)
	label(controls,"Drag: orbit | Wheel: zoom",11)
	gas_label = label(readings,"",14,GAS_COLOR,"Whole headspace average; tint represents the relative gas inventory.")
	water_label = label(readings,"",14,WATER_COLOR,"Uniform dissolved CO2 inventory; not a point measurement.")
	readings.add_child(HSeparator.new())
	equilibrium_label = label(readings,"",13,Color("c8d7e5"),"Henry equilibrium uses the current CO2 partial pressure and temperature.")
	balance_label = label(readings,"",13,Color("79cbb0"),"Conservation check compares gas plus dissolved CO2 against the initial finite inventory.")
	status_label = label(readings,"",12,Color("91a6b9"))
	label(readings,"Physical CO2 only; carbonate chemistry omitted.",11)
	label(readings,"Transfer timescale illustrative.",11)

func reset_model():
	if world == null:
		return
	world.reset(preset.selected)
	elapsed = 0.
	paused = true
	pause_button.text = "Resume"
	world.set_temperature(temperature.value)
	state = world.stats()
	if state.size() >= 12:
		initial_inventory = state[9]
	update_visuals()

func set_temperature(value: float):
	temperature_label.text = "Temperature: %.0f C"%value
	if world != null:
		world.set_temperature(value)
		update_visuals()

func advance_model(dt: float):
	world.advance(dt)
	elapsed += dt

func update_visuals():
	if world == null:
		return
	state = world.stats()
	if state.size() < 12:
		return
	world.report(self,0. if paused else speed.value,state[0])
	var gas_mol: float = state[2]
	var water_mol: float = state[3]
	var total := gas_mol + water_mol
	var fraction := gas_mol / total if total>0. else 0.
	liquid_tint.albedo_color=LAB_VISUALS.neutral_liquid(.28) if LAB_VISUALS.realistic() else Color(.20,.65,.77,.12+.28*(1.-fraction))
	gas_tint.albedo_color=Color(1.,1.,1.,0.) if LAB_VISUALS.realistic() else Color(.8,.6,.3,.11*fraction)

	gas_label.text = "Headspace | CO2\n%.4f umol | %.3f Pa CO2\n%.2f ppm | %.2f kPa dry total"%[gas_mol,state[4],state[8],state[5]/1000.]
	water_label.text = "Dissolved | CO2(aq)\n%.4f umol | %.4f umol/kg"%[water_mol,state[6]]
	equilibrium_label.text = "Temperature %.2f C\nFinal equilibrium %.4f umol\nHenry target %.4f umol/kg\nHenry coefficient %.5f mol/kg/bar"%[state[1],state[10],state[7],state[11]]
	balance_label.text = "Total %.4f umol\nBalance error %.3f nmol"%[state[9],(state[9]-initial_inventory)*1000.]
	status_label.text = "Model time %.1f s | %d FPS"%[state[0],Engine.get_frames_per_second()]

func update_camera():
	camera.position = CENTRE+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(CENTRE,Vector3.UP)

func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):
		yaw -= event.relative.x*.008
		pitch = clampf(pitch+event.relative.y*.008,.05,1.25)
		update_camera()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(6.,distance-.6)
			update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(20.,distance+.6)
			update_camera()

func _process(delta: float):
	if world == null:
		return
	if not paused:
		advance_model(delta*speed.value)
	refresh += delta
	if refresh >= .1:
		refresh = 0.
		update_visuals()
	update_inspector()

func build_inspector():
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	hover = PanelContainer.new()
	hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover.add_theme_stylebox_override("panel",LabShell.panel_style(9.))
	layer.add_child(hover)
	hover_label = Label.new()
	hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_label.add_theme_font_size_override("font_size",13)
	hover.add_child(hover_label)
	hover.hide()

func update_inspector():
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if state.size()<12 or hover == null:
		return
	var v := get_viewport()
	if v.gui_get_hovered_control()!=null or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		hover.hide()
		return
	var p := v.get_mouse_position()
	var hit = AABB(Vector3(-1.7,.2,-1.4),Vector3(3.4,3.8,2.8)).intersects_ray(camera.project_ray_origin(p),camera.project_ray_normal(p))
	if not hit is Vector3:
		hover.hide()
		return
	if hit.y>1.88:
		hover_label.text = "Headspace | CO2\n%.4f umol | %.3f Pa\n%.2f ppm | uniform phase\n%.2f C"%[state[2],state[4],state[8],state[1]]
	else:
		hover_label.text = "Water | dissolved CO2\n%.4f umol | %.4f umol/kg\nUniform phase | %.2f C"%[state[3],state[6],state[1]]
	hover.reset_size()
	hover.show()
	var dims := v.get_visible_rect().size
	hover.position = Vector2(clampf(p.x+14.,0.,maxf(0.,dims.x-hover.size.x-6.)),clampf(p.y+14.,0.,maxf(0.,dims.y-hover.size.y-6.)))

func run_smoke():
	world.reset(0)
	var a: PackedFloat32Array = world.stats()
	world.advance(1000.)
	var b: PackedFloat32Array = world.stats()
	world.reset(1)
	var c: PackedFloat32Array = world.stats()
	world.advance(1000.)
	var d: PackedFloat32Array = world.stats()
	world.reset(2)
	var e: PackedFloat32Array = world.stats()
	world.advance(1000.)
	var f: PackedFloat32Array = world.stats()
	var ok := a.size() == 12 and b.size() == 12 and b[3] > a[3] and absf(a[9]-b[9]) < 1e-4 and absf(b[3]-b[10]) < 1e-4 and d[3] < c[3] and absf(c[9]-d[9]) < 1e-4 and absf(e[3]-f[3]) < 1e-4
	print("EXCHANGE_SMOKE ",ok," absorption=",b," desorption=",d," equilibrium=",f)
	get_tree().quit(0 if ok else 2)

func capture_preview():
	await get_tree().create_timer(2.).timeout
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("user://chemlab-exchange-preview.png")
	var result := get_viewport().get_texture().get_image().save_png(path)
	print("EXCHANGE_PREVIEW ",path," error=",result)
	get_tree().quit(0 if result == OK else 2)

func _exit_tree():
	if world!=null:world.cleanup()

func molecule_snapshots()->Array:
	if state.size()<12:return []
	return [{"title":"CO2 inventory across phases","names":["CO2 in headspace","CO2 dissolved"],"keys":["Carbon dioxide","Carbon dioxide"],"amounts":[state[2],state[3]],"phases":[2,0],"basis":"µmol · share of tracked CO2, not solution composition"}]

func molecule_slot_at(point:Vector2)->int:
	if camera==null:return -1
	var hit=AABB(Vector3(-1.7,.2,-1.4),Vector3(3.4,3.8,2.8)).intersects_ray(camera.project_ray_origin(point),camera.project_ray_normal(point))
	return 0 if hit is Vector3 else -1
