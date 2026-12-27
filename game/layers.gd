extends Node3D
const ASSETS=preload("res://lab_assets.gd")
const LAB_VISUALS=preload("res://lab_visuals.gd")
const GPU_LAYERS=preload("res://gpu_layers.gd")
var gpu=GPU_LAYERS.new()
var gpu_enabled:=false
var resident:=false
var pending_ticks:Array[Vector2]=[]
var pending_time:=0.
var tick_ms:=0.
var interval_model:=0.
var interval_wall:=0.
var achieved:=0.
var actual_backend:="CPU"
var gpu_dispatches:=0
var readbacks:=0
var rebases:=0
## A rounded flask whose color comes only from the solver's vertical composition.
const CX = Vector3(0.,2.28,0.)
const RADIUS = 1.86
const LIQUID_RADIUS = 1.77
const SIDES = 64
const NAMES = ["Water", "Glycerol", "Silicone oil"]
const COLORS = [Color("62a9d8"), Color("b69be4"), Color("e6b866")]
var world
var camera: Camera3D
var liquid: MeshInstance3D
var liquid_material: ShaderMaterial
var gradient_texture:ImageTexture
var stir_texture:ImageTexture
var agitation:=PackedFloat32Array()
var stir_strength:HSlider
var flow_overlay:CheckButton
var last_geometry_fill=-1.
var stir_button: CheckButton
var pause_button: Button
var quantity: HSlider
var temp: HSlider
var speed: HSlider
var feedback: Label
var time_label: Label
var inventory: Label
var properties: Label
var local_reading: Label
var legend: Array[ColorRect] = []
var hover: PanelContainer
var hover_text: Label
var state := PackedFloat32Array()
var field := PackedFloat32Array()
var paused := false
var refresh := 0.
var yaw := .14
var pitch := .25
var distance := 10.7
var fill_fraction := .65
var spin := 0.
var stir_visual: MeshInstance3D
var resetting := false

func _ready():
	if not ClassDB.class_exists("LayerWorld"):
		push_error("LayerWorld missing; build the Rust extension")
		get_tree().quit(1)
		return
	world=ClassDB.instantiate("LayerWorld")
	build_scene()
	build_ui()
	LAB_VISUALS.watch_mode(self,set_visual_mode);set_visual_mode(LabShell.realistic_view)
	update_camera()
	if LabShell.has_signal("compute_backend_changed"):LabShell.connect("compute_backend_changed",set_backend)
	set_backend(bool(LabShell.get("compute_requested_gpu")))
	update_readings()
	var args=OS.get_cmdline_user_args()
	if "--layers-endurance-smoke" in args:endurance_smoke()
	elif "--layers-gpu-smoke" in args:run_gpu_smoke()
	elif "--layers-smoke" in args:run_smoke()
	elif "--layers-preview" in args:capture_preview.call_deferred()
	elif "--layers-debug-preview" in args:LabShell.realistic_view=false;LabShell.visual_mode_changed.emit(false);capture_preview.call_deferred()

func mat(c:Color, rough:float=.35)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func mesh_node(g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var node=MeshInstance3D.new();node.mesh=g;node.position=p;node.material_override=m;add_child(node);return node
func box(size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var g=ASSETS.box(size);return mesh_node(g,p,m)
func cylinder(radius:float,height:float,p:Vector3,m:Material)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=radius;g.bottom_radius=radius;g.height=height;g.radial_segments=SIDES;return mesh_node(g,p,m)

# A lathe mesh with smooth explicit normals. Vertex colors interpolate between
# adjacent volume-cell samples. No separate fake particles or liquid surfaces.
func lathe(profile:Array[Vector2],colors:Array[Color],cap_top:bool)->ArrayMesh:
	var verts=PackedVector3Array();var normals=PackedVector3Array();var cols=PackedColorArray();var ids=PackedInt32Array()
	for k in profile.size():
		var p=profile[k]
		var prev=profile[maxi(k-1,0)];var next=profile[mini(k+1,profile.size()-1)]
		var dydr=Vector2(next.y-prev.y,prev.x-next.x).normalized()
		for j in SIDES+1:
			var a=TAU*float(j)/float(SIDES)
			var radial=Vector3(cos(a),0.,sin(a))
			verts.append(radial*p.x+Vector3.UP*p.y)
			normals.append((radial*dydr.x+Vector3.UP*dydr.y).normalized())
			cols.append(colors[k])
	for k in profile.size()-1:
		for j in SIDES:
			var a=k*(SIDES+1)+j;var b=a+1;var c=a+SIDES+1;var d=c+1
			ids.append_array(PackedInt32Array([a,b,c,b,d,c]))
	if cap_top:
		var top=profile.back();var color=colors.back();var start=verts.size()
		verts.append(Vector3(0.,top.y,0.));normals.append(Vector3.UP);cols.append(color)
		for j in SIDES+1:
			var a=TAU*float(j)/float(SIDES)
			verts.append(Vector3(top.x*cos(a),top.y,top.x*sin(a)));normals.append(Vector3.UP);cols.append(color)
		for j in SIDES:ids.append_array(PackedInt32Array([start,start+j+1,start+j+2]))
	var arrays=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=cols;arrays[Mesh.ARRAY_INDEX]=ids
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);return mesh

func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("152132");e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color("d3e8ff");e.ambient_light_energy=.9;e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;LAB_VISUALS.studio(e);env.environment=e;add_child(env)
	var light=DirectionalLight3D.new();light.rotation_degrees=Vector3(-50.,-28.,0.);light.light_energy=1.75;light.shadow_enabled=true;add_child(light)
	var fill=OmniLight3D.new();fill.position=Vector3(3.5,4.,4.);fill.light_energy=1.2;fill.omni_range=12.;add_child(fill)
	camera=Camera3D.new();camera.current=true;camera.fov=40.;add_child(camera)
	box(Vector3(13.,.18,8.),Vector3(0.,-.15,0.),mat(Color("354658")))
	var stand=mat(Color("576d82"),.30);stand.metallic=.30
	cylinder(1.4,.24,Vector3(0.,.10,0.),stand)
	var support=TorusMesh.new();support.inner_radius=.78;support.outer_radius=1.24;mesh_node(support,Vector3(0.,.34,0.),stand)
	# Spherical bulb rising to an open straight neck.
	var shaft:Array[Vector2]=[];var clear:Array[Color]=[]
	for i in 57:
		var y=-RADIUS+(.94*2.*RADIUS)*float(i)/56.
		shaft.append(Vector2(sqrt(maxf(.00001,RADIUS*RADIUS-y*y)),y+CX.y));clear.append(Color.WHITE)
	shaft.append(Vector2(.60,CX.y+RADIUS*.98));clear.append(Color.WHITE)
	shaft.append(Vector2(.58,CX.y+RADIUS*1.28));clear.append(Color.WHITE)
	var glass=LAB_VISUALS.glass(Color(.96,.98,1.,.035))
	var flask=mesh_node(lathe(shaft,clear,false),Vector3.ZERO,glass);flask.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim=mat(Color("9bb9cb"),.20);rim.metallic=.2
	var ring=TorusMesh.new();ring.inner_radius=.57;ring.outer_radius=.64;mesh_node(ring,Vector3(0.,CX.y+RADIUS*1.28,0.),rim)
	liquid_material=ShaderMaterial.new();liquid_material.shader=preload("res://shaders/layers_liquid.gdshader");liquid_material.render_priority=1
	var gradient=Image.create_empty(128,1,false,Image.FORMAT_RGBA8);gradient.fill(Color("62a9d8"));gradient_texture=ImageTexture.create_from_image(gradient);liquid_material.set_shader_parameter("gradient_tex",gradient_texture)
	var flow=Image.create_empty(40,1,false,Image.FORMAT_RGBAF);flow.fill(Color(0.,1.,.5,1.));stir_texture=ImageTexture.create_from_image(flow);liquid_material.set_shader_parameter("stir_tex",stir_texture)
	liquid_material.set_shader_parameter("bottom_y",CX.y-LIQUID_RADIUS);liquid_material.set_shader_parameter("height",2.*LIQUID_RADIUS)
	liquid=MeshInstance3D.new();liquid.material_override=liquid_material;liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(liquid)
	# The indicator is a visible stirring paddle, not a proxy for a velocity field.
	var paddle=mat(Color("e2edf4"),.25)
	stir_visual=box(Vector3(.8,.085,.20),Vector3(0.,CX.y-LIQUID_RADIUS+.18,0.),paddle);stir_visual.visible=false

func label(v:Control,t:String,n:int=13,c:Color=Color("cad8e5"),tip:String="")->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",c);l.tooltip_text=tip;l.mouse_filter=Control.MOUSE_FILTER_PASS if not tip.is_empty() else Control.MOUSE_FILTER_IGNORE;v.add_child(l);return l
func button(v:Control,t:String,tip:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=34.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);v.add_child(b);return b
func slider(v:Control,lo:float,hi:float,step:float,val:float,tip:String)->HSlider:
	var s=HSlider.new();s.min_value=lo;s.max_value=hi;s.step=step;s.value=val;s.tooltip_text=tip;v.add_child(s);return s
func build_ui():
	var panels=LabShell.create_panels(self,"Viscosity / stratification");var v=panels[0];var r=panels[1]
	label(v,"Three liquids, two possible phases",14);label(v,"Water and glycerol mix permanently.",12,Color("9bc7dd"));label(v,"Oil separates under gravity when stirring stops.",11,Color("91a6b9"));v.add_child(HSeparator.new())
	var dose=label(v,"Add 25 mL",13);quantity=slider(v,5.,100.,5.,25.,"Virtual addition to the liquid inventory, capped by remaining flask capacity.");quantity.value_changed.connect(func(x):dose.text="Add %.0f mL"%x)
	for i in NAMES.size():
		var b=button(v,"+ "+NAMES[i],"Add virtual "+NAMES[i]+" to the flask.",add_liquid.bind(i));b.add_theme_color_override("font_color",COLORS[i].lightened(.2))
	feedback=label(v,"",12,Color("8adeba"));v.add_child(HSeparator.new())
	var t=label(v,"Temperature: 25 C",13);temp=slider(v,20.,30.,.5,25.,"Temperature changes the liquid density and viscosity in the calibrated range.");temp.value_changed.connect(func(x):
		t.text="Temperature: %.1f C"%x
		if not resetting:
			flush_checkpoint(true);world.set_temperature(x)
			update_readings())
	stir_button=CheckButton.new();stir_button.text="Stir liquid";stir_button.tooltip_text="Drive bottom agitation. Only neighboring liquid volumes exchange; upper layers may remain inactive.";v.add_child(stir_button)
	var drive=label(v,"Drive: 100%",13);stir_strength=slider(v,0.,1.,.05,1.,"Normalized drive strength at the bottom, not calibrated motor power.");stir_strength.value_changed.connect(func(n):drive.text="Drive: %.0f%%"%(n*100.))
	flow_overlay=CheckButton.new();flow_overlay.text="Show local flow overlay";flow_overlay.button_pressed=true;flow_overlay.tooltip_text="Visualizes computed local activity, not actual molecular motion or a 3D flow field.";flow_overlay.toggled.connect(func(on):liquid_material.set_shader_parameter("show_flow",on and not LabShell.realistic_view));v.add_child(flow_overlay)
	var sl=label(v,"Model time: 1x",13);speed=slider(v,1.,30.,1.,1.,"Advance reduced-order model time. Separation rate is not calibrated to a real flask.");speed.value_changed.connect(func(n):sl.text="Model time: %.0fx"%n)
	var actions=HBoxContainer.new();v.add_child(actions);pause_button=button(actions,"Pause","Pause or resume time.",toggle_pause);button(actions,"Step","Advance one model second.",func():advance_model(1.,stir_strength.value if stir_button.button_pressed else 0.);update_readings());var reset_row=HBoxContainer.new();v.add_child(reset_row);button(reset_row,"Reset flask","Restore three starting layers.",reset_experiment);button(reset_row,"Empty","Clear virtual inventory.",empty_experiment);button(v,"Viscous oil + thin water","Test far-field stirring in a nearly full viscous flask; density still causes water to sink.",oil_preset)
	label(v,"Drag: orbit | Wheel: zoom",11,Color("91a6b9"));label(v,"Hover over flask for local composition.",11,Color("91a6b9"))
	var strip=HBoxContainer.new();strip.add_theme_constant_override("separation",1);strip.custom_minimum_size.y=13.;r.add_child(strip)
	for i in NAMES.size():var s=ColorRect.new();s.color=COLORS[i];s.size_flags_horizontal=Control.SIZE_EXPAND_FILL;s.mouse_filter=Control.MOUSE_FILTER_IGNORE;strip.add_child(s);legend.append(s)
	inventory=label(r,"",15,Color("e0ecfa"),"Conserved bulk inventory of each species. Colors represent composition, not actual liquid colors.");r.add_child(HSeparator.new());properties=label(r,"",13,Color("9ecde4"),"Temperature-dependent density and dynamic viscosity.");r.add_child(HSeparator.new());local_reading=label(r,"",13,Color("d3e3ef"),"Point sample in the currently visible volume cell.")
	time_label=label(r,"",12,Color("8adeba"));label(r,"Reduced vertical transport model.",11,Color("91a6b9"));label(r,"Mixing / settling rates illustrative.",11,Color("91a6b9"))
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer);hover=PanelContainer.new();hover.mouse_filter=Control.MOUSE_FILTER_IGNORE;hover.add_theme_stylebox_override("panel",LabShell.panel_style(8.));layer.add_child(hover);hover_text=label(hover,"",12,Color("e4effa"));hover.hide()

func set_visual_mode(realistic:bool):
	liquid_material.set_shader_parameter("show_composition",not realistic)
	liquid_material.set_shader_parameter("show_flow",not realistic and flow_overlay.button_pressed)
	flow_overlay.disabled=realistic
func add_liquid(i:int):
	flush_checkpoint(true)
	var accepted:float=world.add_liquid(i,quantity.value)
	feedback.text="Added %.1f mL %s"%[accepted,NAMES[i]] if accepted>0. else "Flask full"
	update_readings()
func toggle_pause():
	paused=not paused;pause_button.text="Resume" if paused else "Pause"
func reset_experiment():
	resident=false;pending_ticks.clear();pending_time=0.;resetting=true;world.reset();temp.value=25.;stir_button.button_pressed=false;paused=false;pause_button.text="Pause";resetting=false;feedback.text="Flask reset";update_readings()

func empty_experiment():
	reset_experiment();world.reset_empty();update_readings()
func oil_preset():
	empty_experiment();world.add_liquid(2,840.);world.add_liquid(0,35.);feedback.text="Viscous oil | thin water above";update_readings()

# Cumulative volume of a sphere below a horizontal slice, as a fraction.
func sphere_fraction(y:float)->float:
	var u=clampf((y+LIQUID_RADIUS)/(2.*LIQUID_RADIUS),0.,1.);return u*u*(3.-2.*u)
func fill_height(f:float)->float:
	var lo=-LIQUID_RADIUS;var hi=LIQUID_RADIUS
	for _i in 22:
		var mid=(lo+hi)*.5
		if sphere_fraction(mid)<f:lo=mid
		else:hi=mid
	return (lo+hi)*.5

# Data field layout is filled in from the native bridge below.
func sample_at_fraction(f:float)->PackedFloat32Array:
	if field.size()<6:return PackedFloat32Array([0.,0.,0.,0.,0.,0.])
	var n=field.size()/6
	var x=clampf(f,0.,.999999)*float(n)-.5
	var a=clampi(floori(x),0,n-1);var b=mini(a+1,n-1);var w=clampf(x-float(a),0.,1.)
	var result=PackedFloat32Array();result.resize(6)
	if field[6*b+3]<=.00001:b=a;w=0.
	for i in 6:result[i]=lerpf(field[6*a+i],field[6*b+i],w)
	return result
func sample_color(f:float)->Color:
	var s=sample_at_fraction(f);var total=s[0]+s[1]+s[2]
	if total<=0.:return Color("b6d3df")
	var c=(COLORS[0]*s[0]+COLORS[1]*s[1]+COLORS[2]*s[2])/total;c.a=s[2]/total;return c
func rebuild_liquid():
	liquid.visible=fill_fraction>.0001
	if not liquid.visible:return
	var gradient=Image.create_empty(128,1,false,Image.FORMAT_RGBA8)
	for i in 128:gradient.set_pixel(i,0,sample_color(float(i)/127.))
	gradient_texture.update(gradient)
	if agitation.size()==120:
		var flow=Image.create_empty(40,1,false,Image.FORMAT_RGBAF)
		for i in 40:flow.set_pixel(i,0,Color(agitation[3*i],.5+.5*agitation[3*i+1],.5+.5*agitation[3*i+2],1.))
		stir_texture.update(flow)
	# The shape only changes when filling/discharging. Mixing updates 128 texels.
	if absf(last_geometry_fill-fill_fraction)<.00001:return
	last_geometry_fill=fill_fraction
	var profile:Array[Vector2]=[];var colors:Array[Color]=[];var top=fill_height(fill_fraction)
	for i in 65:
		var y=lerpf(-LIQUID_RADIUS,top,float(i)/64.);var radius=sqrt(maxf(.00001,LIQUID_RADIUS*LIQUID_RADIUS-y*y))
		profile.append(Vector2(radius,CX.y+y));colors.append(Color.WHITE)
	liquid.mesh=lathe(profile,colors,true)

func update_readings():
	flush_checkpoint(false)
	state=world.stats();field=world.fields();agitation=world.stir_fields()
	if state.size()<15 or field.is_empty():return
	var total=state[0]+state[1]+state[2]
	fill_fraction=clampf(state[5]/maxf(state[6],1.),0.,1.)
	inventory.text="Water %.1f mL\nGlycerol %.1f mL\nOil %.1f mL"%[state[0],state[1],state[2]]
	for i in 3:legend[i].visible=state[i]>.001;legend[i].size_flags_stretch_ratio=maxf(.001,state[i])
	properties.text="Temperature %.1f C | %.0f%% full\nWater %.1f kg/m3 | %.2f mPa s\nGlycerol %.1f kg/m3 | %.1f mPa s\nOil %.1f kg/m3 | %.1f mPa s"%[state[3],100.*fill_fraction,state[7],state[10]*1000.,state[8],state[11]*1000.,state[9],state[12]*1000.]
	if not hover.visible:
		var top_i=clampi(int(40.*(fill_height(fill_fraction)+LIQUID_RADIUS)/(2.*LIQUID_RADIUS)),0,39)
		local_reading.text="Aqueous mixing %.0f%%\nOil separation %.0f%%\nStir activity bottom %.1f%% | top %.1f%%"%[100.*state[13],100.*state[14],100.*agitation[0],100.*agitation[3*top_i]]
	time_label.text="%s | Time %.2f s | %d FPS"%[actual_backend,state[4],Engine.get_frames_per_second()]
	if LabShell.has_method("report_solver"):LabShell.report_solver(self,actual_backend,"40 layers | 3 mm | 2 liquid phases",tick_ms,achieved,state[4])
	rebuild_liquid()

func update_camera():
	var pivot=Vector3(0.,2.50,0.);camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(pivot,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT or event.button_mask&MOUSE_BUTTON_MASK_LEFT):yaw-=event.relative.x*.008;pitch=clampf(pitch+event.relative.y*.008,.02,1.25);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(7.5,distance-.6);update_camera()
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(20.,distance+.6);update_camera()
func update_hover():
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if field.is_empty() or hover==null:return
	var cursor=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if cursor.x<=342. or cursor.x>=area.x-318. or cursor.y<66.:hover.hide();return
	var origin=camera.project_ray_origin(cursor);var ray=camera.project_ray_normal(cursor);var rel=origin-CX;var b=rel.dot(ray);var d=b*b-rel.length_squared()+LIQUID_RADIUS*LIQUID_RADIUS
	if d<0.:hover.hide();return
	var hit=origin+ray*(-b-sqrt(d));var f=(hit.y-CX.y+LIQUID_RADIUS)/(2.*LIQUID_RADIUS)
	if sphere_fraction(hit.y-CX.y)>fill_fraction:hover.hide();return
	var s=sample_at_fraction(f);var sum=s[0]+s[1]+s[2]
	if sum<=0.:hover.hide();return
	hover_text.text="Local model layer\nWater %.1f%% | Glycerol %.1f%%\nOil %.1f%%\nDensity %.1f kg/m3 | Visc. %.2f mPa s"%[100.*s[0]/sum,100.*s[1]/sum,100.*s[2]/sum,s[4],s[5]*1000.]
	var ai=clampi(int(f*40.),0,39);hover_text.text+="\nLocal stir activity %.2f%%"%(100.*agitation[3*ai]);local_reading.text=hover_text.text;hover.position=Vector2(minf(cursor.x+15.,area.x-350.),minf(cursor.y+16.,area.y-120.));hover.show()
func _process(delta:float):
	if world==null:return
	var stirring=stir_button.button_pressed
	interval_wall+=delta
	if not paused:
		var dt=delta*speed.value
		advance_model(dt,stir_strength.value if stirring else 0.)
		interval_model+=dt
	if interval_wall>=.5:
		achieved=interval_model/interval_wall;interval_model=0.;interval_wall=0.
	stir_visual.visible=stirring
	if stirring and not paused:spin=fmod(spin+delta*8.*stir_strength.value,TAU);stir_visual.rotation.y=spin
	refresh+=delta
	if refresh>.10:refresh=0.;update_readings()
	update_hover()
func run_smoke():
	var before:PackedFloat32Array=world.stats();var accepted:float=world.add_liquid(0,20.)
	for i in 10:world.advance(1.,1.)
	for i in 30:world.advance(2.,0.)
	var after:PackedFloat32Array=world.stats();var ok=before.size()>=15 and after.size()>=15 and world.fields().size()==240 and world.stir_fields().size()==120 and accepted>=0. and absf(after[0]-before[0]-accepted)<.1 and absf(after[1]-before[1])<.1 and absf(after[2]-before[2])<.1
	print("LAYERS_SMOKE ",ok," before=",before," after=",after);get_tree().quit(0 if ok else 2)
func capture_preview():
	stir_button.button_pressed=true;advance_model(4.,1.);update_readings();await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw;var path=ProjectSettings.globalize_path("user://chemlab-layers-debug-preview.png" if "--layers-debug-preview" in OS.get_cmdline_user_args() else "user://chemlab-layers-preview.png");var result=get_viewport().get_texture().get_image().save_png(path);print("LAYERS_PREVIEW ",path," error=",result);get_tree().quit(0 if result==OK else 2)

func set_backend(want_gpu:bool):
	if not want_gpu:
		flush_checkpoint(true);gpu_enabled=false;actual_backend="CPU";return
	if not gpu.available and not gpu.setup():
		gpu_enabled=false;actual_backend="CPU (GPU unavailable)";return
	gpu_enabled=true;actual_backend="CPU checkpoint (GPU pending)"
func advance_model(dt:float,stir:float):
	if dt<=0.:return
	var start=Time.get_ticks_usec()
	if gpu_enabled:
		if not resident:
			resident=gpu.upload(world.gpu_state(),world.gpu_constants())
		if resident and gpu.advance(dt,stir):
			pending_ticks.append(Vector2(dt,stir));pending_time+=dt;gpu_dispatches+=1
			tick_ms=(Time.get_ticks_usec()-start)/1000.;return
		flush_checkpoint(true);gpu_enabled=false;actual_backend="CPU fallback (GPU dispatch failed)"
	world.advance(dt,stir)
	tick_ms=(Time.get_ticks_usec()-start)/1000.
func flush_checkpoint(release:bool):
	if resident and pending_time>0.:
		var checkpoint=gpu.readback();readbacks+=1
		if not world.apply_gpu_state(checkpoint,pending_time):
			print("LAYERS_GPU_FALLBACK checkpoint rejected; replay ",pending_ticks.size()," ticks | ",checkpoint_diagnostics(world.gpu_state(),checkpoint))
			for job in pending_ticks:world.advance(job.x,job.y)
			gpu_enabled=false;actual_backend="CPU fallback (GPU checkpoint rejected)";release=true
		else:
			actual_backend="GPU resident"
			if not release and requires_rebase(checkpoint,world.gpu_state(),readbacks):
				if gpu.rebase(world.gpu_state()):rebases+=1
				else:gpu_enabled=false;actual_backend="CPU fallback (rebase upload failed)";release=true
		pending_ticks.clear();pending_time=0.
	if release:resident=false
func _exit_tree():
	gpu.cleanup()

func compare_cpu_gpu(cpu,device,segments:Array)->bool:
	if not gpu.upload(device.gpu_state(),device.gpu_constants()):return false
	var start=Time.get_ticks_usec();var elapsed=0.
	for seg in segments:
		cpu.advance(seg.x,seg.y);elapsed+=seg.x
	var cpu_us=Time.get_ticks_usec()-start
	start=Time.get_ticks_usec()
	for seg in segments:
		if not gpu.advance(seg.x,seg.y):return false
	# All ticks completed on device; a single final checkpoint.
	if not device.apply_gpu_state(gpu.readback(),elapsed):print("LAYERS_GPU_CHECKPOINT_REJECT");return false
	var gpu_us=Time.get_ticks_usec()-start
	var a:PackedFloat32Array=cpu.gpu_state();var b:PackedFloat32Array=device.gpu_state()
	var amount_error=0.;var activity_error=0.;var phase_error=0.
	for i in 40:
		for j in 3:amount_error=maxf(amount_error,absf(a[8*i+j]-b[8*i+j]))
		activity_error=maxf(activity_error,absf(a[8*i+3]-b[8*i+3]))
		phase_error=maxf(phase_error,absf(wrapf(a[8*i+4]-b[8*i+4],-PI,PI)))
	var sa:PackedFloat32Array=cpu.stats();var sb:PackedFloat32Array=device.stats()
	var mix_error=absf(sa[13]-sb[13]);var sep_error=absf(sa[14]-sb[14])
	var ok=amount_error<.025 and activity_error<.0005 and phase_error<.01 and mix_error<.001 and sep_error<.001 and absf(sa[4]-sb[4])<.001
	print("LAYERS_GPU_PARITY ",ok," duration=",elapsed," CPU_us=",cpu_us," GPU_us=",gpu_us," amount_ml_error=",amount_error," activity_error=",activity_error," phase_error=",phase_error," mix_error=",mix_error," separation_error=",sep_error)
	return ok
func run_gpu_smoke():
	if not gpu.available and not gpu.setup():print("LAYERS_GPU_UNAVAILABLE");get_tree().quit(2);return
	var ok=true
	for temperature in [20.,25.,30.]:
		var cpu=ClassDB.instantiate("LayerWorld");var device=ClassDB.instantiate("LayerWorld")
		for w in [cpu,device]:w.set_temperature(temperature)
		ok=compare_cpu_gpu(cpu,device,[Vector2(20.,1.),Vector2(60.,0.),Vector2(15.,.4)]) and ok
	# Verify backend switches, source events and preserved elapsed time.
	reset_experiment();set_backend(true);advance_model(1.,.75);advance_model(1.,.3);flush_checkpoint(true)
	ok=ok and gpu_enabled and absf(world.stats()[4]-2.)<.0001
	set_backend(false);advance_model(1.,0.);set_backend(true)
	advance_model(1.,.6);flush_checkpoint(true)
	ok=ok and gpu_enabled and absf(world.stats()[4]-4.)<.0001
	var before:PackedFloat32Array=world.stats()
	world.add_liquid(0,20.);advance_model(1.,.6);flush_checkpoint(true)
	var after:PackedFloat32Array=world.stats()
	ok=ok and gpu_enabled and absf(after[0]-before[0]-20.)<.001 and absf(after[4]-5.)<.0001
	print("LAYERS_GPU_SWITCH ",ok," dispatches=",gpu_dispatches," readbacks=",readbacks)
	get_tree().quit(0 if ok else 2)

func molecule_snapshots()->Array:
	if state.size()<3:return []
	return [{"title":"Liquid vessel","names":["Water","Glycerol","Silicone oil (polymer mixture)"],"amounts":state.slice(0,3),"basis":"mL · volume fraction; oil is not a single molecule"}]


func checkpoint_diagnostics(before:PackedFloat32Array,raw:PackedFloat32Array):
	if raw.size()!=320:return "invalid size"
	var old_total=Vector3.ZERO;var new_total=Vector3.ZERO;var max_row=0.;var min_amount=INF;var max_activity=0.;var max_phase=0.;var max_i=0
	for i in 40:
		var a=Vector3(before[i*8],before[i*8+1],before[i*8+2]);var b=Vector3(raw[i*8],raw[i*8+1],raw[i*8+2])
		old_total+=a;new_total+=b
		var v=absf(a.x+a.y+a.z-b.x-b.y-b.z)
		if v>max_row:max_row=v;max_i=i
		min_amount=minf(min_amount,minf(b.x,minf(b.y,b.z)))
		max_activity=maxf(max_activity,raw[i*8+3]);max_phase=maxf(max_phase,raw[i*8+4])
	return "row drift=%.8f at %d, species drift=%s, min=%.9f, activity=%.5f, phase=%.5f"%[max_row,max_i,str(new_total-old_total),min_amount,max_activity,max_phase]

func endurance_smoke():
	if not gpu.available and not gpu.setup():get_tree().quit(2);return
	var ok=true
	for scenario in 3:
		var m=ClassDB.instantiate("LayerWorld")
		if scenario==1:
			m.reset_empty();m.add_liquid(2,840.);m.add_liquid(0,35.)
		elif scenario==2:
			m.reset_empty();m.add_liquid(1,5.);m.add_liquid(0,100.);m.add_liquid(2,60.)
		if not gpu.upload(m.gpu_state(),m.gpu_constants()):ok=false;break
		for i in 1200:
			var dt=.006 if scenario==0 else .06
			var s=1. if (i/100)%2==0 else 0.
			var prior:PackedFloat32Array=m.gpu_state()
			for j in 17:
				if not gpu.advance(dt,s):ok=false;break
			var raw=gpu.readback()
			if not m.apply_gpu_state(raw,dt*17.):
				print("LAYERS_ENDURANCE_REJECT scenario=",scenario," index=",i," time=",m.stats()[4]," ",checkpoint_diagnostics(prior,raw));ok=false;break
			if requires_rebase(raw,m.gpu_state(),i+1):
				if not gpu.rebase(m.gpu_state()):ok=false;break
				rebases+=1
		print("LAYERS_ENDURANCE scenario=",scenario," time=",m.stats()[4]," ok=",ok," rebases=",rebases)
		if not ok:break
	get_tree().quit(0 if ok else 2)




# A persistent f32 field can drift over thousands of very short ticks. The
# Rust gate already validates and conservatively normalizes each UI snapshot.
# Feed the accepted correction back periodically, before reaching its gate.
func requires_rebase(raw:PackedFloat32Array,normalized:PackedFloat32Array,index:int)->bool:
	if index%32==0:return true
	if raw.size()!=320 or normalized.size()!=320:return false
	for i in 40:
		var b=i*8
		var row=normalized[b]+normalized[b+1]+normalized[b+2]
		for j in 3:
			if absf(raw[b+j]-normalized[b+j])>maxf(.000001,row*.000008):return true
	return false

func molecule_slot_at(point:Vector2)->int:
	if camera==null:return -1
	var o=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point)
	return 0 if (o+ray*maxf(0.,(CX-o).dot(ray))).distance_to(CX)<=1.77 else -1
