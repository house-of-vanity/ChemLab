extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const SMALL_GPU=preload("res://gpu_small_physics.gd")
## Shared mass-derived crystal population; representative sites, not microscopic kinetics.
const CRYSTALS = 160
const CENTER = Vector3(0.,1.4,0.)
const BASE_Y = .18
const VESSEL_RADIUS = 1.5
const VESSEL_HEIGHT = 3.15
var world
var camera: Camera3D
var fluid: MeshInstance3D
var liquid_material: StandardMaterial3D
var crystal_mesh: MultiMesh
var sites: Array[Vector2] = []
var crystal_count:=0
var crystal_buffer:=PackedFloat32Array()
var water_label: Label
var dissolved_label: Label
var solid_label: Label
var temperature_label: Label
var solubility_label: Label
var saturation_label: Label
var extra_label: Label
var status_label: Label
var feedback: Label
var temp_slider: HSlider
var temp_value: Label
var speed_slider: HSlider
var pause_button: Button
var hover: PanelContainer
var hover_label: Label
var last_stats := PackedFloat32Array()
var paused := false
var refresh_time := 0.
var yaw := .16
var pitch := .39
var distance := 9.5
var resetting := false

func _ready():
	if not ClassDB.class_exists("CrystalWorld"):
		push_error("CrystalWorld missing; build Rust extension")
		get_tree().quit(1)
		return
	world=SMALL_GPU.new()
	world.configure(ClassDB.instantiate("CrystalWorld"),0,bool(LabShell.get("compute_requested_gpu")))
	if LabShell.has_signal("compute_backend_changed"):LabShell.connect("compute_backend_changed",func(want):world.select_backend(want);update_readings())
	build_scene()
	build_ui()
	update_camera()
	reset_experiment()
	var args = OS.get_cmdline_user_args()
	if "--small-gpu-smoke" in OS.get_cmdline_user_args():
		get_tree().quit(0 if world.parity_test() else 2)
		return
	if "--crystal-smoke" in args:
		run_smoke()
	elif "--crystal-population-smoke" in args:population_smoke()
	elif "--crystal-preview" in args:
		capture_preview.call_deferred()
	elif "--crystal-hover-layout-smoke" in args:crystal_hover_layout_smoke.call_deferred()

func mat(c: Color, roughness: float = .4) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = roughness
	return m

func mesh_instance(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	add_child(node)
	return node

func box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var g=ASSETS.box(size)
	return mesh_instance(g,at,material)

func cylinder(radius: float, height: float, at: Vector3, material: Material, open: bool = false) -> MeshInstance3D:
	var g = CylinderMesh.new()
	g.top_radius = radius
	g.bottom_radius = radius
	g.height = height
	g.radial_segments = 64
	g.cap_bottom = not open
	g.cap_top = not open
	return mesh_instance(g,at,material)

func build_scene():
	var env = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("151f2d")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("c6d8ec")
	e.ambient_light_energy = .9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	LAB_VISUALS.studio(e)
	env.environment = e
	add_child(env)
	var key = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48.,-28.,0.)
	key.light_energy = 1.7
	key.shadow_enabled = true
	add_child(key)
	var fill = OmniLight3D.new()
	fill.position = Vector3(-3.,5.,3.)
	fill.light_energy = 1.1
	fill.omni_range = 10.
	add_child(fill)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 43.
	add_child(camera)
	box(Vector3(10.,.16,8.),Vector3(0.,-.20,0.),mat(Color("314153")))
	var base = mat(Color("526579"),.26)
	base.metallic = .26
	cylinder(1.72,.22,Vector3(0.,.02,0.),base)
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.04))
	var vessel = cylinder(VESSEL_RADIUS,VESSEL_HEIGHT,Vector3(0.,BASE_Y+VESSEL_HEIGHT/2.,0.),glass,true)
	vessel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim = mat(Color("a4c4d6"),.19)
	var ring = TorusMesh.new()
	ring.inner_radius = VESSEL_RADIUS-.045
	ring.outer_radius = VESSEL_RADIUS+.045
	mesh_instance(ring,Vector3(0.,BASE_Y+VESSEL_HEIGHT,0.),rim)
	mesh_instance(ring,Vector3(0.,BASE_Y,0.),rim)
	for i in range(6):
		box(Vector3(.27,.018,.028),Vector3(0.,.52+i*.42,VESSEL_RADIUS),rim)
	liquid_material = LAB_VISUALS.liquid()
	fluid = cylinder(VESSEL_RADIUS-.065,1.,Vector3(0.,.65,0.),liquid_material)
	fluid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grain = crystal_shape(world.core.crystal_habit())
	crystal_mesh = MultiMesh.new()
	crystal_mesh.transform_format = MultiMesh.TRANSFORM_3D
	crystal_mesh.use_colors = true
	crystal_mesh.mesh = grain
	crystal_mesh.instance_count = CRYSTALS
	var model = MultiMeshInstance3D.new()
	model.multimesh = crystal_mesh
	var grain_material = mat(Color(.48,.57,.65),.23)
	grain_material.vertex_color_use_as_albedo = true
	grain_material.metallic = .04
	grain_material.metallic_specular = .65
	model.material_override = grain_material
	add_child(model)
	# Stable hexagonal bed sites, not random new locations each update.
	for z in range(-4,5):
		for x in range(-4,5):
			var at=Vector2((float(x)+.5*float(posmod(z,2)))*.32,float(z)*.277)
			if at.length()<1.16:sites.append(at)
	sites.sort_custom(func(a,b):return a.length_squared()<b.length_squared())
	crystal_buffer.resize(CRYSTALS*16)
	crystal_mesh.visible_instance_count = 0

func facet(st:SurfaceTool, vertices:Array, normal:Vector3):
	# Godot uses clockwise front-face winding; the normals are deliberately flat.
	var v=vertices.duplicate()
	if (v[1]-v[0]).cross(v[2]-v[0]).dot(normal)>0.:v.reverse()
	for i in range(1,v.size()-1):
		for k in [0,i,i+1]:
			st.set_normal(normal);st.add_vertex(v[k])

func crystal_shape(habit:int)->Mesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if habit==3:
		for sx in [-1.,1.]:
			for sy in [-1.,1.]:
				for sz in [-1.,1.]:
					facet(st,[Vector3(sx*.5,0,0),Vector3(0,sy*.5,0),Vector3(0,0,sz*.5)],Vector3(sx,sy,sz).normalized())
		return st.commit()
	# Six broad cleavage faces, twelve narrow edge facets, eight corner facets.
	# Prisms and plates use the same topology with material-defined aspect ratios.
	const outer=.5
	const inner=.455
	for a in range(3):
		var b=(a+1)%3;var c=(a+2)%3
		for sign in [-1.,1.]:
			var v:Array=[]
			for pair in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var q=Vector3.ZERO;q[a]=outer*sign;q[b]=inner*pair.x;q[c]=inner*pair.y;v.append(q)
			var n=Vector3.ZERO;n[a]=sign;facet(st,v,n)
		for sa in [-1.,1.]:
			for sb in [-1.,1.]:
				var v:Array=[]
				for pair in [Vector2(0,-1),Vector2(1,-1),Vector2(1,1),Vector2(0,1)]:
					var q=Vector3.ZERO;q[a]=sa*(outer if pair.x==0. else inner);q[b]=sb*(inner if pair.x==0. else outer);q[c]=inner*pair.y;v.append(q)
				var n=Vector3.ZERO;n[a]=sa;n[b]=sb;facet(st,v,n.normalized())
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			for sz in [-1.,1.]:
				facet(st,[Vector3(sx*outer,sy*inner,sz*inner),Vector3(sx*inner,sy*outer,sz*inner),Vector3(sx*inner,sy*inner,sz*outer)],Vector3(sx,sy,sz).normalized())
	return st.commit()

func label(parent: Control, s: String, n: int = 13, c: Color = Color("c8d7e5"), tip: String = "") -> Label:
	var l = Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", n)
	l.add_theme_color_override("font_color", c)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

func slider(parent: Control, lower: float, upper: float, step_size: float, value: float, tip: String) -> HSlider:
	var s = HSlider.new()
	s.min_value = lower
	s.max_value = upper
	s.step = step_size
	s.value = value
	s.custom_minimum_size.y = 26.
	s.tooltip_text = tip
	parent.add_child(s)
	return s

func build_ui():
	var panels = LabShell.create_panels(self,"Salt crystallization")
	var v = panels[0]
	var r = panels[1]
	label(v,"NaCl(s) <-> NaCl(aq)",15,Color("e2f0ff"),"Conservative partition of common salt into a solid phase and a dissolved aqueous phase.")
	label(v,"Solubility-limited equilibrium",12,Color("91a6b9"),"Bulk thermodynamics controls solid mass; stable representative crystals grow or dissolve. Nucleation is approximate.")
	v.add_child(HSeparator.new())
	label(v,"Add virtual materials",13)
	button(v,"+ 10 g water","Add water to the virtual well-mixed vessel.",add_water)
	button(v,"+ 10 g salt","Add solid sodium chloride to the virtual inventory.",add_salt)
	feedback = label(v,"",12,Color("8adeba"))
	v.add_child(HSeparator.new())
	label(v,"Temperature setting",13)
	temp_slider = slider(v,5.,95.,1.,25.,"Prescribe a model temperature; this represents an external thermal reservoir.")
	temp_value = label(v,"25 C",12,Color("91a6b9"))
	temp_slider.value_changed.connect(on_temperature)
	label(v,"Model clock rate",13)
	speed_slider = slider(v,.1,10.,.1,1.,"Change model clock speed; phase relaxation is illustrative, not measured kinetics.")
	var speed_value = label(v,"1.0x",12,Color("91a6b9"))
	speed_slider.value_changed.connect(func(n):speed_value.text="%.1fx"%n)
	var row = HBoxContainer.new()
	v.add_child(row)
	pause_button = button(row,"Pause","Pause or resume evolution of the phase inventory.",toggle_pause)
	button(row,"Step","Advance one model second.",func():world.advance(1.);update_readings())
	button(v,"Reset vessel","Restore the initial virtual vessel and thermal setting.",reset_experiment)
	label(v,"Drag: orbit | Wheel: zoom",12,Color("91a6b9"),"Hover over the vessel for live bulk readings. The faceted crystals are representative solid NaCl; sizes follow calculated mass and density.")
	temperature_label = label(r,"",14,Color("ffcf9a"),"Prescribed model temperature.")
	water_label = label(r,"",14,Color("83c9ff"),"Mass of water available in the model.")
	dissolved_label = label(r,"",14,Color("68d5bd"),"Salt dissolved in water; not separate solid particles.")
	solid_label = label(r,"",14,Color("e6edf5"),"Solid salt inventory, including undissolved material and any precipitate.")
	r.add_child(HSeparator.new())
	solubility_label = label(r,"",13,Color("c8d7e5"),"Equilibrium solubility expressed relative to water mass at the current temperature.")
	saturation_label = label(r,"",13,Color("c8d7e5"),"Ratio of dissolved salt to its equilibrium capacity.")
	extra_label = label(r,"",13,Color("b8cbd8"))
	status_label = label(r,"",12,Color("8adeba"),"The phase and representative crystal populations conserve mass; nucleation kinetics are approximate.")
	label(r,"Faceted crystals: solid NaCl\nLiquid tint: relative dissolved saturation",12,Color("91a6b9"),"Crystal mass/density determine dimensions; placement and nucleation are a reduced population model, not measured morphology.")
	var layer = CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	hover = PanelContainer.new()
	hover.add_theme_stylebox_override("panel",LabShell.panel_style(8.))
	hover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hover)
	hover_label = label(hover,"",12)
	hover_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	hover.hide()

func toggle_pause():
	paused = not paused
	pause_button.text = "Play" if paused else "Pause"

func update_camera():
	camera.position = CENTER + Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance
	camera.look_at(CENTER,Vector3.UP)

func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT or event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		yaw -= event.relative.x*.009
		pitch = clampf(pitch+event.relative.y*.009,.04,1.32)
		update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(6.7,distance-.5)
			update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(15.,distance+.5)
			update_camera()

func _process(delta: float):
	if world == null:
		return
	if not paused:
		world.advance(delta*speed_slider.value)
	refresh_time += delta
	if refresh_time >= .10:
		refresh_time = 0.
		update_readings()
	update_hover()

func reset_experiment():
	world.reset()
	resetting = true
	paused = false
	pause_button.text = "Pause"
	temp_slider.value = 25.
	temp_value.text = "25 C"
	feedback.text = "Virtual vessel reset."
	resetting = false
	update_readings()

func add_water():
	var accepted: float = world.add_water(10.)
	feedback.text = "Added %.2f g virtual water."%accepted if accepted > 0. else "Vessel at model capacity."
	update_readings()

func add_salt():
	var accepted: float = world.add_salt(10.)
	feedback.text = "Added %.2f g virtual salt."%accepted if accepted > 0. else "Vessel at model capacity."
	update_readings()

func on_temperature(value: float):
	temp_value.text = "%.0f C"%value
	if resetting:
		return
	world.set_temperature(value)
	update_readings()

# The live solver stats are mapped here; the graphics never evolve inventories.
func update_readings():
	last_stats = world.stats()
	if last_stats.size() < 10:
		return
	world.report(self,0. if paused else speed_slider.value,last_stats[6])
	var water_g = last_stats[0]
	var dissolved_g = last_stats[1]
	var solids_g = last_stats[2]
	var temperature = last_stats[3]
	var solubility = last_stats[4]
	var saturation = last_stats[5]
	water_label.text = "Water: %.2f g"%water_g
	dissolved_label.text = "Dissolved NaCl: %.2f g"%dissolved_g
	solid_label.text = "Solid NaCl: %.2f g"%solids_g
	temperature_label.text = "Temperature: %.1f C"%temperature
	solubility_label.text = "Solubility: %.2f g / 100 g water"%solubility
	saturation_label.text = "Saturation: %.1f%%"%(100.*saturation)
	extra_label.text = "Total salt: %.2f g\nEquilibrium dissolved: %.2f g\nSolution: %.2f wt%%"%[last_stats[9],last_stats[7],last_stats[8]]
	var state = "At equilibrium" if absf(dissolved_g-last_stats[7])<.01 else ("Dissolving" if dissolved_g<last_stats[7] else "Crystallizing")
	update_visual(water_g,dissolved_g,solids_g,saturation)
	status_label.text = "%s | model t %.2f s\n%d representative crystals | approximate growth rate"%[state,last_stats[6],crystal_count]

func update_visual(water_g: float, dissolved_g: float, solids_g: float, saturation: float):
	# Fill/fragments schematic but scaled only by computed inventories.
	var height := clampf((water_g+dissolved_g)*.006,.015,VESSEL_HEIGHT-.12)
	fluid.visible = water_g > 0.
	fluid.scale.y = height
	fluid.position.y = BASE_Y+height*.5
	var tint := clampf(saturation,0.,1.)
	liquid_material.albedo_color = LAB_VISUALS.neutral_liquid(.30) if LAB_VISUALS.realistic() else Color(.35,.71,.95,.24).lerp(Color(.24,.55,.79,.37),tint)
	var fields:PackedFloat32Array=world.core.crystal_fields()
	crystal_count=mini(CRYSTALS,int(fields.size()/5))
	var heights=PackedFloat32Array();heights.resize(sites.size());heights.fill(BASE_Y)
	# Derive world units from the same vessel volume conversion as liquid.
	var units_per_m=pow(PI*pow(VESSEL_RADIUS-.065,2)*.006*1e6,1./3.)
	for i in range(crystal_count):
		var j=i*5;var id=int(fields[j]);var column=id%sites.size()
		var size=Vector3(fields[j+1],fields[j+2],fields[j+3])*units_per_m
		var offset=sites[column]+Vector2(float((id*17)%19-9),float((id*29)%23-11))*.004
		var fit=maxf(0.,VESSEL_RADIUS-.07-Vector2(size.x,size.z).length()*.5)
		if offset.length()>fit:offset=offset.normalized()*fit
		var pos=Vector3(offset.x,heights[column]+size.y*.5,offset.y)
		heights[column]+=size.y
		var angle=(float((id*37)%101)/100.-.5)*1.05
		var basis=Basis(Vector3.UP,angle)*Basis.from_scale(size)
		var color=Color(.84+float((id*17)%29)/200.,.93+float((id*13)%13)/240.,1.,1.)
		var k=i*16
		var row=PackedFloat32Array([basis.x.x,basis.y.x,basis.z.x,pos.x,basis.x.y,basis.y.y,basis.z.y,pos.y,basis.x.z,basis.y.z,basis.z.z,pos.z,color.r,color.g,color.b,color.a])
		for q in range(16):crystal_buffer[k+q]=row[q]
	crystal_mesh.buffer=crystal_buffer
	crystal_mesh.visible_instance_count=crystal_count

func update_hover():
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if hover == null or last_stats.size() < 10:
		return
	var cursor = get_viewport().get_mouse_position()
	var area = get_viewport().get_visible_rect().size
	if cursor.x <= 342. or cursor.x >= area.x-318. or cursor.y < 66.:
		hover.hide()
		return
	var ray_origin = camera.project_ray_origin(cursor)
	var ray = camera.project_ray_normal(cursor)
	var projected = ray_origin+ray*maxf(0.,(CENTER-ray_origin).dot(ray))
	if projected.distance_to(CENTER) > 1.80:
		hover.hide()
		return
	hover_label.text = "Virtual bulk vessel\nWater %.2f g | Dissolved NaCl %.2f g\nSolid NaCl %.2f g | T %.1f C\nSaturation %.1f%%" % [last_stats[0],last_stats[1],last_stats[2],last_stats[3],100.*last_stats[5]]
	LabShell.place_text_tip(hover, cursor)

func run_smoke():
	var before: PackedFloat32Array = world.stats()
	var added: float = world.add_salt(30.)
	world.advance(120.)
	var after: PackedFloat32Array = world.stats()
	var ok := before.size()>=10 and after.size()>=10 and absf(after[9]-before[9]-added)<.001 and absf(after[1]+after[2]-after[9])<.001 and after[1]>=0. and after[2]>0. and absf(after[5]-1.)<.001
	world.set_temperature(95.)
	world.advance(120.)
	var hot: PackedFloat32Array = world.stats()
	world.set_temperature(5.)
	world.advance(120.)
	var cold: PackedFloat32Array = world.stats()
	ok = ok and hot[1]>cold[1] and hot[2]<cold[2] and absf(hot[9]-cold[9])<.001
	print("CRYSTAL_SMOKE ",ok," before=",before," after=",after," hot=",hot," cold=",cold)
	get_tree().quit(0 if ok else 2)

func capture_preview():
	world.add_salt(10.)
	world.advance(120.)
	update_readings()
	await get_tree().create_timer(1.).timeout
	await RenderingServer.frame_post_draw
	var path = ProjectSettings.globalize_path("user://chemlab-crystal-preview.png")
	var result = get_viewport().get_texture().get_image().save_png(path)
	print("CRYSTAL_PREVIEW ",path," error=",result)
	get_tree().quit(0 if result == OK else 2)

func _exit_tree():
	if world!=null:world.cleanup()

func molecule_snapshots()->Array:
	if last_stats.size()<3:return []
	return [{"title":"Vessel inventory (all phases)","names":["Water","Dissolved NaCl","Solid NaCl"],"keys":["Water","Sodium chloride","Sodium chloride"],"amounts":last_stats.slice(0,3),"phases":[0,0,1],"basis":"g · mass %; ionic/solid forms not discrete molecules"}]


func crystal_hover_layout_smoke():
	set_process(false)
	hover_label.text="Virtual bulk vessel\nWater 100.00 g | Dissolved NaCl 35.12 g\nSolid NaCl 20.00 g | T 25.0 C\nSaturation 100.0%"
	LabShell.place_text_tip(hover,Vector2(1270,780))
	await get_tree().process_frame;await get_tree().process_frame
	LabShell.place_text_tip(hover,Vector2(1270,780))
	var r=hover.get_rect()
	var ok=r.size.x>200. and r.size.x<380. and r.size.y<125. and r.end.x<=1280. and r.end.y<=800.
	print("CRYSTAL_HOVER_LAYOUT ",r," ok=",ok)
	get_tree().quit(0 if ok else 2)


func population_smoke():
	world.set_temperature(95.);world.advance(120.);update_readings()
	var before=world.core.crystal_fields()
	world.set_temperature(5.);world.advance(120.);update_readings()
	var after=world.core.crystal_fields()
	var masses=0.
	for i in range(4,after.size(),5):masses+=after[i]
	var ok=after.size()>0 and absf(masses-last_stats[2])<.0001 and crystal_mesh.visible_instance_count==int(after.size()/5)
	print("CRYSTAL_POPULATION ",ok," before=",before.size()/5," after=",after.size()/5," masses=",masses," ledger=",last_stats[2])
	get_tree().quit(0 if ok else 2)

func molecule_slot_at(point:Vector2)->int:
	if camera==null:return -1
	var o=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point)
	return 0 if (o+ray*maxf(0.,(CENTER-o).dot(ray))).distance_to(CENTER)<=1.8 else -1
