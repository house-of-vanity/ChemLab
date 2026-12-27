extends Node3D
const VIS=preload("res://lab_visuals.gd")
const CAT=preload("res://molecule_catalog.gd")
const TYPES=["Beaker","Round flask","Test tube","Receiver"]
const LAYERS=["Real","Composition","pH","Temperature","Gas pressure","Motion","Phases"]
const GAS=Color("70c7e6")
const LIQUID=Color("e9b36b")
const GREEN=Color("78d7b0")
const CATEGORY={
 "Solvents":["Water","Ethanol","Acetone","THF","Diethyl ether","Toluene","Benzene","Glycerol","Silicone oil","Ethyl acetate"],
 "Acids / bases":["Hydrochloric acid","Sulfuric acid","Acetic acid","Sodium hydroxide","Phenol","EDTA","Glycine","Citric acid","Bromothymol blue"],
 "Solids":["Sodium chloride","Iron","Magnesium","Iodine","Aluminium chloride"],
 "Carbonyls / organics":["Acetone","Acetaldehyde","Benzaldehyde","Ethyl acetoacetate","Bromobenzene","Bromoethane","Allyl bromide","Benzalacetone","Dibenzalacetone"],
 "Gases":["Oxygen","Nitrogen","Argon","Carbon dioxide","Ammonia","Methyl chloride"]
}
var world
var camera:Camera3D
var nodes:Dictionary={}
var rows:Array=[]
var positions:Dictionary={}
var pipes:Node3D
var ghost:MeshInstance3D
var selected=-1
var placement=-1
var tool=0
var first_port=Vector2i(-1,-1)
var dragging=false
var drag_anchor=Vector2.ZERO
var zoom=10.8
var pivot=Vector3.ZERO
var paused=false
var rate=1.
var accumulator=0.
var refresh=0.
var last_tick=0.
var view_layer=0
var ui_loading=false
var tool_buttons:Array[Button]=[]
var layer_select:OptionButton
var palette_tabs:TabContainer
var categories:OptionButton
var search:LineEdit
var materials:ItemList
var material_icon:TextureRect
var material_name:Label
var amount:SpinBox
var unit:OptionButton
var phase:OptionButton
var add_button:Button
var take_button:Button
var selection_title:Label
var summary:Label
var inventory:RichTextLabel
var closure:OptionButton
var heater:CheckButton
var temperature:SpinBox
var stirrer:CheckButton
var stir_power:HSlider
var reaction:CheckButton
var destinations:OptionButton
var transfer_amount:SpinBox
var transfer_slider:HSlider
var transfer_preview:Label
var transfer_fit=0.
var transfer_all=0.
var link_select:OptionButton
var pump_rate:SpinBox
var notice:Label
var feedback:Label
var play_button:Button
var legend:Label
var selected_material="Water"

func _ready():
	if not ClassDB.class_exists("SandboxWorld"):
		push_error("SandboxWorld extension missing");get_tree().quit(2);return
	if LabShell.sandbox_world==null:
		LabShell.sandbox_world=ClassDB.instantiate("SandboxWorld")
		LabShell.sandbox_positions={}
	world=LabShell.sandbox_world
	positions=LabShell.sandbox_positions
	build_world()
	build_ui()
	rows=world.snapshots()
	if rows.is_empty():
		var a=place_vessel(0,Vector3(-1.7,0,0))
		place_vessel(1,Vector3(1.7,0,0))
		world.dose(a,"Water",0,100./world.molar_volume("Water"))
		choose_vessel(a)
	else:
		for d in rows:build_vessel(int(d["id"]),int(d["kind"]),positions.get(int(d["id"]),Vector3.ZERO))
		choose_vessel(int(rows[0]["id"]))
	refresh_world(true)
	LabShell.visual_mode_changed.connect(func(on):set_layer(0 if on else 1))
	var args=OS.get_cmdline_user_args()
	if "--sandbox-smoke" in args:smoke.call_deferred()
	elif "--sandbox-preview" in args:preview.call_deferred()

func mat(c:Color,rough=.37)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func add_mesh(parent:Node3D,g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var n=MeshInstance3D.new();n.mesh=g;n.position=p;n.material_override=m;parent.add_child(n);return n
func box(parent:Node3D,size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	var g=BoxMesh.new();g.size=size;return add_mesh(parent,g,p,m)
func cyl(parent:Node3D,r:float,h:float,p:Vector3,m:Material,open=false)->MeshInstance3D:
	var g=CylinderMesh.new();g.top_radius=r;g.bottom_radius=r;g.height=h;g.radial_segments=48;g.cap_top=not open;g.cap_bottom=not open
	return add_mesh(parent,g,p,m)
func sphere(parent:Node3D,r:float,p:Vector3,m:Material)->MeshInstance3D:
	var g=SphereMesh.new();g.radius=r;g.height=r*2.;g.radial_segments=32;g.rings=16
	return add_mesh(parent,g,p,m)
func ring(parent:Node3D,r:float,p:Vector3,m:Material)->MeshInstance3D:
	var g=TorusMesh.new();g.inner_radius=maxf(.01,r-.023);g.outer_radius=r+.027;g.rings=48;g.ring_segments=12
	return add_mesh(parent,g,p,m)
func text3(parent:Node3D,t:String,p:Vector3,px=.006)->Label3D:
	var n=Label3D.new();n.text=t;n.position=p;n.pixel_size=px;n.font_size=24;n.billboard=BaseMaterial3D.BILLBOARD_ENABLED;n.outline_size=5;parent.add_child(n);return n
func build_world():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("101924");e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;VIS.studio(e);env.environment=e;add_child(env)
	var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-55.,-25.,0.);sun.light_energy=1.4;sun.shadow_enabled=true;add_child(sun)
	var fill=OmniLight3D.new();fill.position=Vector3(1,7,5);fill.omni_range=20.;fill.light_energy=1.3;add_child(fill)
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.current=true;add_child(camera);update_camera()
	box(self,Vector3(17,.18,10.2),Vector3(0,-.13,0),mat(Color("40505d")))
	var line=mat(Color("526476"))
	for x in range(-8,9):box(self,Vector3(.014,.006,10.),Vector3(x,-.031,0),line)
	for z in range(-5,6):box(self,Vector3(16.,.006,.014),Vector3(0,-.031,z),line)
	pipes=Node3D.new();add_child(pipes)
	var g=BoxMesh.new();g.size=Vector3(1.65,.04,1.65);ghost=add_mesh(self,g,Vector3.ZERO,VIS.liquid(Color(.33,.94,.65,.45)));ghost.hide()
func update_camera():
	camera.size=zoom;camera.position=pivot+Vector3(0,10,13);camera.look_at(pivot,Vector3.UP)
func dimensions(kind:int)->Vector2:
	return [Vector2(.92,2.15),Vector2(1.02,2.55),Vector2(.40,2.35),Vector2(.75,2.15)][kind]
func build_vessel(id:int,kind:int,pos:Vector3):
	var root=Node3D.new();add_child(root);root.position=pos
	var d=dimensions(kind);var r=d.x;var h=d.y
	var glass=VIS.glass(Color(.94,.98,1.,.065),.37);var metal=mat(Color("b4c7d3"),.22)
	var base=cyl(root,r+.12,.15,Vector3(0,.075,0),mat(Color("263a46")));base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var coil=cyl(root,r+.10,.055,Vector3(0,.15,0),mat(Color("596f80")))
	var vessel:MeshInstance3D
	if kind==1:
		vessel=sphere(root,r,Vector3(0,1.12,0),glass);vessel.scale.y=1.06
		cyl(root,r*.32,.70,Vector3(0,h-.33,0),glass,true)
		ring(root,r*.32,Vector3(0,h+.02,0),metal)
	else:
		vessel=cyl(root,r,h-.18,Vector3(0,(h+.18)*.5,0),glass,true)
		ring(root,r,Vector3(0,h,0),metal);ring(root,r,Vector3(0,.18,0),metal)
	vessel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lm=VIS.liquid(VIS.neutral_liquid(.46))
	var liquid=cyl(root,r*.88,1.,Vector3(0,.55,0),lm)
	liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gas_material=VIS.liquid(Color(.29,.6,1.,.10))
	var gas_mesh=cyl(root,r*.84,1.,Vector3(0,1.,0),gas_material);gas_mesh.hide()
	var cap=cyl(root,r*(.34 if kind==1 else 1.02),.11,Vector3(0,h+.065,0),mat(Color("303e4d"),.26));cap.hide()
	var hot_material=mat(Color("b66044"));hot_material.emission_enabled=true;hot_material.emission=Color("ef6840");hot_material.emission_energy_multiplier=.4
	var heater_node=ring(root,r+.09,Vector3(0,.20,0),hot_material);heater_node.hide()
	var stir=box(root,Vector3(r*.75,.07,.14),Vector3(0,.25,0),mat(Color("edf6f5"),.21));stir.hide()
	var selection=ring(root,r+.17,Vector3(0,.025,0),mat(GREEN));selection.hide()
	var mmesh=MultiMesh.new();mmesh.transform_format=MultiMesh.TRANSFORM_3D;var gram=BoxMesh.new();gram.size=Vector3.ONE;mmesh.mesh=gram;mmesh.instance_count=160;mmesh.visible_instance_count=0
	var crystals=MultiMeshInstance3D.new();crystals.multimesh=mmesh;crystals.material_override=mat(Color("9eb5c5"),.25);root.add_child(crystals)
	var grid=MultiMesh.new();grid.transform_format=MultiMesh.TRANSFORM_3D;grid.use_colors=true;var voxel=BoxMesh.new();voxel.size=Vector3.ONE;grid.mesh=voxel;grid.instance_count=512;grid.visible_instance_count=0
	var grid_node=MultiMeshInstance3D.new();grid_node.multimesh=grid;var gm=mat(Color.WHITE);gm.vertex_color_use_as_albedo=true;gm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;gm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;grid_node.material_override=gm;grid_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(grid_node)
	var ports=[]
	var offsets=[Vector3(-r*.48,h+.10,0),Vector3(r*.48,h+.10,0),Vector3(-r-.09,.56,0),Vector3(r+.09,.56,0)]
	for i in range(4):
		var port=sphere(root,.12,offsets[i],mat(GAS if i<2 else LIQUID));port.hide();ports.append(port)
	var sm=MultiMesh.new();sm.transform_format=MultiMesh.TRANSFORM_3D;sm.use_colors=true;var sg=SphereMesh.new();sg.radius=.5;sg.height=1.;sg.radial_segments=12;sg.rings=6;sm.mesh=sg;sm.instance_count=32;sm.visible_instance_count=0;var solids=MultiMeshInstance3D.new();solids.multimesh=sm;var smat=mat(Color.WHITE,.38);smat.vertex_color_use_as_albedo=true;solids.material_override=smat;root.add_child(solids)
	var name=text3(root,TYPES[kind]+" "+str(id+1),Vector3(0,h+.46,0),.0065)
	var read=text3(root,"",Vector3(0,h+.22,0),.0052);read.modulate=Color("b8d6e0")
	nodes[id]={"root":root,"kind":kind,"radius":r,"height":h,"liquid":liquid,"fluid_mat":lm,"gas":gas_mesh,"cap":cap,"heater":heater_node,"stir":stir,"selection":selection,"ports":ports,"tag":name,"read":read,"crystals":mmesh,"grid":grid,"grid_node":grid_node,"solid_mesh":sm}
	positions[id]=pos
func place_vessel(kind:int,pos:Vector3)->int:
	var id:int=world.add_vessel(kind)
	if id<0:message("Workbench is full");return -1
	build_vessel(id,kind,pos);refresh_world(true);return id
func valid_position(p:Vector3,kind:int,ignore=-1)->bool:
	var r=dimensions(kind).x
	if absf(p.x)>8.-r or absf(p.z)>5.-r:return false
	for id in nodes:
		if id==ignore:continue
		if p.distance_to(nodes[id]["root"].position)<r+float(nodes[id]["radius"])+.30:return false
	return true
func plane_point(screen:Vector2)->Vector3:
	var o=camera.project_ray_origin(screen);var r=camera.project_ray_normal(screen)
	return o+r*(-o.y/r.y)
func snap(p:Vector3)->Vector3:
	return Vector3(snappedf(p.x,.5),0.,snappedf(p.z,.5))
func pick(screen:Vector2)->int:
	var o=camera.project_ray_origin(screen);var ray=camera.project_ray_normal(screen);var best=-1;var closest=INF
	for id in nodes:
		var n=nodes[id];var r=float(n["radius"]);var p=n["root"].position
		var hit=AABB(p+Vector3(-r,0,-r),Vector3(2*r,float(n["height"])+.5,2*r)).intersects_ray(o,ray)
		if hit is Vector3 and o.distance_to(hit)<closest:closest=o.distance_to(hit);best=id
	return best
func pick_port(screen:Vector2)->Vector2i:
	var result=Vector2i(-1,-1);var distance=25.
	for id in nodes:
		for p in range(4):
			var point=camera.unproject_position(nodes[id]["ports"][p].global_position)
			var d=point.distance_to(screen)
			if d<distance:distance=d;result=Vector2i(id,p)
	return result
func set_tool(value:int):
	tool=value;first_port=Vector2i(-1,-1);placement=-1;ghost.hide();dragging=false
	for i in tool_buttons.size():tool_buttons[i].set_pressed_no_signal(i==tool)
	for id in nodes:
		for p in nodes[id]["ports"]:p.visible=tool==1
	if tool==1:message("Select a gas (blue) or liquid (amber) port")
	else:message("Click vessel to inspect · drag to move")
func begin_place(kind:int):
	set_tool(0);placement=kind;ghost.scale=Vector3.ONE*dimensions(kind).x;ghost.show();message("Click a free grid position · Esc cancels")
func connect_port(p:Vector2i):
	if p.x<0:return
	if first_port.x<0:
		first_port=p;choose_vessel(p.x);message("Select a matching port on another vessel");return
	if not world.connect_ports(first_port.x,first_port.y,p.x,p.y):
		message("Cannot connect: same vessel, incompatible or already occupied port")
		first_port=Vector2i(-1,-1);return
	first_port=Vector2i(-1,-1);refresh_links();message("Tube connected")
func _unhandled_input(event):
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:set_tool(0);return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP and event.pressed:zoom=maxf(7.,zoom-1.);update_camera();return
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN and event.pressed:zoom=minf(23.,zoom+1.);update_camera();return
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:set_tool(0);return
		if event.button_index==MOUSE_BUTTON_LEFT:
			if not event.pressed:dragging=false;return
			if placement>=0:
				var p=snap(plane_point(event.position))
				if valid_position(p,placement):
					var id=place_vessel(placement,p);set_tool(0);choose_vessel(id);message("Vessel placed")
				else:message("Choose a clear grid position")
				return
			if tool==1:connect_port(pick_port(event.position));return
			var id=pick(event.position);choose_vessel(id)
			dragging=id>=0;drag_anchor=event.position;return
	if event is InputEventMouseMotion and dragging and selected>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(drag_anchor)<4.:return
		var p=snap(plane_point(event.position))
		if valid_position(p,int(nodes[selected]["kind"]),selected):
			nodes[selected]["root"].position=p;positions[selected]=p;refresh_links(false)
func pipe_segment(a:Vector3,b:Vector3,m:Material):
	var delta=b-a
	if delta.length()<.01:return
	var n=cyl(pipes,.045,delta.length(),(a+b)*.5,m)
	n.basis=Basis(Quaternion(Vector3.UP,delta.normalized()))
func refresh_links(update_ui=true):
	for child in pipes.get_children():pipes.remove_child(child);child.queue_free()
	var links:PackedFloat32Array=world.links()
	var old=-1
	if link_select!=null and link_select.selected>=0:old=link_select.get_item_id(link_select.selected)
	if update_ui and link_select!=null:link_select.clear()
	for i in range(0,links.size(),5):
		var a=int(links[i]);var pa=int(links[i+1]);var b=int(links[i+2]);var pb=int(links[i+3])
		if not nodes.has(a) or not nodes.has(b):continue
		var start:Vector3=nodes[a]["ports"][pa].global_position;var end:Vector3=nodes[b]["ports"][pb].global_position
		var m=mat(GAS if pa<2 else LIQUID,.26)
		var h=.45 if pa<2 else .30
		var p1=start+Vector3.UP*h;var p2=end+Vector3.UP*h
		pipe_segment(start,p1,m);pipe_segment(p1,p2,m);pipe_segment(p2,end,m)
		if update_ui and link_select!=null:link_select.add_item("%s %d-%d"%["Gas" if pa<2 else "Liquid",a+1,b+1],i/5)
	if update_ui and link_select!=null and link_select.item_count>0:link_select.select(clampi(old,0,link_select.item_count-1))
func label(parent:Control,t:String,n=13,color=Color("dae8f1"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",color);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(l);return l
func button(parent:Control,t:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size.y=30.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);parent.add_child(b);return b
func option(parent:Control,items:Array)->OptionButton:
	var o=OptionButton.new();o.fit_to_longest_item=false;o.custom_minimum_size.y=30.;o.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in items:o.add_item(str(i))
	parent.add_child(o);return o
func spin(parent:Control,lo:float,hi:float,step:float,value:float)->SpinBox:
	var b=SpinBox.new();b.min_value=lo;b.max_value=hi;b.step=step;b.value=value;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(b);return b
func panel(parent:Control,rect:Vector4,anchor_right=false)->PanelContainer:
	var p=PanelContainer.new();parent.add_child(p);p.add_theme_stylebox_override("panel",LabShell.panel_style(9.))
	if anchor_right:p.anchor_left=1.;p.anchor_right=1.
	p.anchor_bottom=1.;p.offset_left=rect.x;p.offset_top=rect.y;p.offset_right=rect.z;p.offset_bottom=rect.w
	return p
func build_ui():
	var ui=CanvasLayer.new();add_child(ui);var canvas=LabShell.full_canvas(ui)
	var left=panel(canvas,Vector4(10,66,266,-12))
	var leftcol=VBoxContainer.new();left.add_child(leftcol)
	palette_tabs=TabContainer.new();palette_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;leftcol.add_child(palette_tabs)
	var parts=VBoxContainer.new();parts.name="Parts";palette_tabs.add_child(parts)
	for i in TYPES.size():
		var b=button(parts,"+ "+TYPES[i],begin_place.bind(i));b.tooltip_text="Place on the bench grid"
	parts.add_child(HSeparator.new())
	button(parts,"Connect ports",func():set_tool(1))
	link_select=option(parts,[]);link_select.tooltip_text="Select a tube to configure or disconnect"
	var pump_row=HBoxContainer.new();parts.add_child(pump_row);pump_rate=spin(pump_row,-20.,20.,1.,5.)
	button(pump_row,"Pump",func():
		if link_select.selected>=0:message("Pump configured" if world.pump(link_select.get_selected_id(),pump_rate.value) else "Liquid tubes only"))
	button(parts,"Disconnect tube",func():
		if link_select.selected>=0:world.disconnect_link(link_select.get_selected_id());refresh_links();message("Disconnected"))
	label(parts,"Blue: gas · amber: liquid\nClick matching ports. Drag glassware to move.",12,Color("9db7c9"))
	var substances=VBoxContainer.new();substances.name="Materials";palette_tabs.add_child(substances)
	search=LineEdit.new();search.placeholder_text="Search substances";substances.add_child(search)
	categories=option(substances,["All"]+CATEGORY.keys())
	materials=ItemList.new();materials.fixed_icon_size=Vector2i(46,26);materials.custom_minimum_size=Vector2(0,135);materials.size_flags_vertical=Control.SIZE_EXPAND_FILL;substances.add_child(materials)
	material_icon=TextureRect.new();material_icon.custom_minimum_size=Vector2(0,63);material_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;material_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;substances.add_child(material_icon)
	material_name=label(substances,"Water",12)
	var dose_row=HBoxContainer.new();substances.add_child(dose_row);amount=spin(dose_row,.0001,20000.,.01,50.);unit=option(dose_row,["mmol","mL"]);unit.select(1)
	phase=option(substances,["Liquid / aqueous","Solid","Gas"])
	var actions=HBoxContainer.new();substances.add_child(actions)
	add_button=button(actions,"Add",func():dose_selected(false));take_button=button(actions,"Remove",func():dose_selected(true))
	search.text_changed.connect(func(_t):filter_materials());categories.item_selected.connect(func(_i):filter_materials())
	materials.item_selected.connect(func(i):select_material(materials.get_item_text(i)))
	categories.select(1);filter_materials();select_material("Water")
	var right=panel(canvas,Vector4(-282,66,-10,-12),true)
	var scroll=ScrollContainer.new();right.add_child(scroll);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var r=VBoxContainer.new();r.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(r)
	selection_title=label(r,"Select glassware",17,GREEN);summary=label(r,"",13);summary.tooltip_text="Usable fill is 90% of nominal glassware volume; remaining headspace is required by this reduced model."
	closure=option(r,["Open to air","Sealed","Evacuate + seal"])
	closure.item_selected.connect(func(i):
		if not ui_loading and selected>=0:world.closure(selected,i);refresh_world(false))
	var heat_row=HBoxContainer.new();r.add_child(heat_row);heater=CheckButton.new();heater.text="Thermostat";heat_row.add_child(heater);temperature=spin(heat_row,5.,95.,1.,25.)
	stirrer=CheckButton.new();stirrer.text="Magnetic stirrer";r.add_child(stirrer)
	stir_power=HSlider.new();stir_power.min_value=0.;stir_power.max_value=1.;stir_power.step=.05;stir_power.value=.6;r.add_child(stir_power)
	reaction=CheckButton.new();reaction.text="Virtual chemistry";reaction.button_pressed=true;r.add_child(reaction)
	heater.toggled.connect(func(_v):equipment_changed());temperature.value_changed.connect(func(_v):equipment_changed());stirrer.toggled.connect(func(_v):equipment_changed());stir_power.value_changed.connect(func(_v):equipment_changed());reaction.toggled.connect(func(_v):equipment_changed())
	r.add_child(HSeparator.new())
	inventory=RichTextLabel.new();inventory.bbcode_enabled=true;inventory.custom_minimum_size.y=134.;inventory.add_theme_font_size_override("normal_font_size",12);inventory.scroll_active=true;r.add_child(inventory)
	notice=label(r,"",11,Color("9db7c9"))
	button(r,"Molecular composition",func():LabShell.toggle_molecules())
	r.add_child(HSeparator.new())
	destinations=option(r,[]);destinations.tooltip_text="Destination vessel"
	transfer_preview=label(r,"",11,Color("a9c6d5"))
	transfer_amount=spin(r,0.,500.,.1,10.);transfer_amount.suffix=" mL"
	transfer_slider=HSlider.new();transfer_slider.min_value=0.;transfer_slider.max_value=500.;transfer_slider.step=.1;transfer_slider.value=10.;r.add_child(transfer_slider)
	transfer_slider.value_changed.connect(func(v):transfer_amount.set_value_no_signal(v);update_transfer_preview())
	transfer_amount.value_changed.connect(func(v):transfer_slider.set_value_no_signal(v);update_transfer_preview())
	destinations.item_selected.connect(func(_i):update_transfer_preview())
	var shortcuts=HBoxContainer.new();r.add_child(shortcuts)
	button(shortcuts,"All",func():set_transfer_amount(transfer_all));button(shortcuts,"Fit",func():set_transfer_amount(transfer_fit))
	var transfer=HBoxContainer.new();r.add_child(transfer)
	button(transfer,"Open pour",func():transfer_selected(false));button(transfer,"Sealed tube",func():transfer_selected(true))
	button(r,"Remove vessel",func():
		if selected>=0:
			var id=selected;world.remove_vessel(id);nodes[id]["root"].queue_free();nodes.erase(id);positions.erase(id);selected=-1;refresh_world(true);message("Contents recorded as removed"))
	var top=PanelContainer.new();canvas.add_child(top);top.offset_left=274.;top.anchor_right=1.;top.offset_right=-290.;top.offset_top=66.;top.offset_bottom=108.;top.add_theme_stylebox_override("panel",LabShell.panel_style(5.))
	var tools=HBoxContainer.new();top.add_child(tools)
	for i in range(2):
		var b=button(tools,["Move","Connect"][i],set_tool.bind(i));b.toggle_mode=true;tool_buttons.append(b)
	layer_select=option(tools,LAYERS);layer_select.custom_minimum_size.x=125.;layer_select.item_selected.connect(set_layer)
	play_button=button(tools,"Pause",func():paused=not paused;play_button.text="Play" if paused else "Pause")
	var rates=option(tools,["1x","4x","8x"]);rates.item_selected.connect(func(i):rate=[1.,4.,8.][i])
	var status=PanelContainer.new();canvas.add_child(status);status.anchor_left=.5;status.anchor_right=.5;status.anchor_top=1.;status.anchor_bottom=1.;status.offset_left=-300.;status.offset_right=300.;status.offset_top=-145.;status.offset_bottom=-100.;status.add_theme_stylebox_override("panel",LabShell.panel_style(6.))
	var footer=VBoxContainer.new();status.add_child(footer);feedback=label(footer,"",12,GREEN);legend=label(footer,"",11,Color("b6cada"))
	set_tool(0);set_layer(0)
func filter_materials():
	if materials==null or categories==null:return
	var list=CAT.names()
	for group in CATEGORY.values():
		for name in group:
			if not list.has(name):list.append(name)
	if categories.selected>0:list=CATEGORY[CATEGORY.keys()[categories.selected-1]].duplicate()
	if categories.selected==0:list.sort()
	materials.clear()
	for name in list:
		if search.text.is_empty() or str(name).to_lower().contains(search.text.to_lower()):materials.add_item(str(name),CAT.texture(str(name)))
	for i in materials.item_count:
		if materials.get_item_text(i)==selected_material:materials.select(i);materials.ensure_current_is_visible();break
func select_material(name:String):
	selected_material=name;material_name.text=name+"  "+str(CAT.info(name).get("formula",""));material_icon.texture=CAT.texture(name)
	var p=2 if CATEGORY["Gases"].has(name) else (1 if CATEGORY["Solids"].has(name) or name=="Sodium hydroxide" else 0)
	phase.select(p)
	var v:float=world.molar_volume(name)
	unit.select(1 if p==0 and v>0. else 0)
	amount.value=50. if name=="Water" else (10. if unit.selected==1 else .1)
func dose_selected(remove:bool):
	if selected<0:message("Select a vessel first");return
	var q=amount.value
	if unit.selected==1:
		var v:float=world.molar_volume(selected_material)
		if v<=0. or phase.selected!=0:message("mL only for registered liquids; choose mmol");return
		q/=v
	var accepted:float=world.take(selected,selected_material,phase.selected,q) if remove else world.dose(selected,selected_material,phase.selected,q)
	message(("%s %.3f mmol "%["Removed" if remove else "Added",accepted])+selected_material if accepted>0. else "No amount accepted")
	refresh_world(false)
func choose_vessel(id:int):
	selected=id if nodes.has(id) else -1
	for key in nodes:nodes[key]["selection"].visible=key==selected
	refresh_selection(true)
func equipment_changed():
	if ui_loading or selected<0:return
	world.equipment(selected,heater.button_pressed,temperature.value,stir_power.value if stirrer.button_pressed else 0.,reaction.button_pressed)
func set_transfer_amount(v:float):
	transfer_amount.set_value_no_signal(v);transfer_slider.set_value_no_signal(v);update_transfer_preview()
func update_transfer_preview():
	if transfer_slider==null or transfer_preview==null:return
	var a=row_for(selected)
	var b=row_for(destinations.get_selected_id()) if destinations.selected>=0 else {}
	transfer_all=float(a.get("liquid_ml",0.))
	transfer_fit=minf(transfer_all,maxf(0.,float(b.get("capacity",0.))*.9-float(b.get("volume",0.))))
	transfer_slider.max_value=maxf(.1,transfer_all);transfer_amount.max_value=maxf(.1,transfer_all)
	var actual=minf(transfer_amount.value,transfer_fit)
	transfer_preview.text="%.1f mL available · %.1f fits\nMove %.1f | %.1f remain"%[transfer_all,transfer_fit,actual,maxf(0.,transfer_all-actual)]
func transfer_selected(sealed:bool):
	if selected<0 or destinations.selected<0:message("Select origin and destination");return
	var to=destinations.get_selected_id()
	var accepted:float=world.pour(selected,to,transfer_amount.value,sealed)
	message("Transferred %.2f mL"%accepted if accepted>0. else ("A matching liquid tube is required" if sealed else "No liquid or receiving capacity"))
	refresh_world(true)
func message(t:String):
	if feedback!=null:feedback.text=t
func set_layer(i:int):
	view_layer=clampi(i,0,LAYERS.size()-1)
	if layer_select!=null:layer_select.select(view_layer)
	if legend!=null:legend.text=["Physical appearance","Local tracer concentration | coarse grid","Acidic red · neutral green · basic blue (local)","Cool blue · warm amber (bulk)","Low pressure dark · high pressure cyan","Circulation amplitude (bulk)","Gas blue · liquid cyan · solid white"][view_layer]
	refresh_world(false)
func row_for(id:int)->Dictionary:
	for d in rows:
		if int(d["id"])==id:return d
	return {}
func refresh_selection(reset:bool):
	if selection_title==null:return
	var d=row_for(selected)
	if d.is_empty():
		selection_title.text="Select glassware";summary.text="";inventory.text="";notice.text="";add_button.disabled=true;take_button.disabled=true;return
	add_button.disabled=false;take_button.disabled=false
	selection_title.text=d["title"]
	var ph_text="--" if float(d["ph"])<0. else ("~" if d["ph_outside"] else "")+("%.2f"%d["ph"])
	summary.text="%.1f / %.0f mL  |  %.1f C\n%.2f kPa  |  pH %s"%[d["volume"],float(d["capacity"])*.9,d["temperature"],d["pressure"],ph_text]
	var names=d["names"];var amounts=d["amounts"];var t=""
	for p in range(3):
		var total=0.;var choices=[]
		for i in names.size():
			if d["phases"][i]==p:choices.append(i);total+=amounts[i]
		if choices.is_empty():continue
		choices.sort_custom(func(a,b):return amounts[a]>amounts[b])
		var c=["9bdad4","e3e6e8","82bce8"][p]
		t+="[color=#"+c+"][b]"+["Liquid / aq.","Solid","Gas"][p]+"[/b][/color]  %.3f mmol\n"%total
		for i in choices:
			var fraction=float(amounts[i])/total
			var percent=("%.2f%%"%(fraction*100.)) if fraction>=.0001 else ("%.1f ppm"%(fraction*1e6))
			t+="  "+str(d["keys"][i])+"  "+percent+"\n"
	inventory.text=t if not t.is_empty() else "Empty (vacuum)"
	notice.text=str(d["notice"]);notice.visible=not str(d["notice"]).begins_with("Bulk equilibrium")
	if reset:
		ui_loading=true;closure.select(d["closure"]);heater.set_pressed_no_signal(d["heat"]);temperature.set_value_no_signal(d["target"]);stirrer.set_pressed_no_signal(float(d["stir"])>0.);stir_power.set_value_no_signal(maxf(.05,float(d["stir"])));reaction.set_pressed_no_signal(d["react"]);ui_loading=false
		destinations.clear()
		for v in rows:
			if int(v["id"])!=selected:destinations.add_item(v["title"],v["id"])
	update_transfer_preview()
	if reset and transfer_amount.value<=.1 and transfer_fit>0.:set_transfer_amount(minf(10.,transfer_fit))
func refresh_world(rebuild=false):
	if world==null:return
	rows=world.snapshots()
	for d in rows:
		var id=int(d["id"])
		if not nodes.has(id):continue
		var n=nodes[id];var h=float(n["height"]);var r=float(n["radius"])
		var f=clampf(float(d["volume"])/float(d["capacity"]),0.,.96)
		var height=maxf(.025,f*(h-.28))
		n["liquid"].scale.y=height;n["liquid"].position.y=.20+height*.5;n["liquid"].visible=f>.0001
		n["gas"].scale.y=maxf(.02,h-.28-height);n["gas"].position.y=.20+height+(h-.28-height)*.5
		n["gas"].visible=view_layer in [4,6] and float(d["pressure"])>.001
		n["cap"].visible=int(d["closure"])!=0
		n["heater"].visible=d["heat"];n["stir"].visible=float(d["stir"])>0. or float(d["swirl"])>.001
		var color=VIS.neutral_liquid(.46)
		var keys=d["keys"];var q=d["amounts"];var phases=d["phases"]
		if view_layer==0 and keys.has("Bromothymol blue"):color=Color(.97,.78,.19,.68).lerp(Color(.12,.32,.88,.68),d["indicator"])
		elif view_layer==1:
			var dominant="Water";var high=0.
			for i in keys.size():
				if phases[i]==0 and q[i]>high:high=q[i];dominant=keys[i]
			color=Color(.28,.67,.85,.65) if dominant=="Water" else Color.from_hsv(float(abs(dominant.hash())%360)/360.,.55,.85,.72)
		elif view_layer==2 and float(d["ph"])>=0.:
			var v=float(d["ph"])/14.;color=Color(.90,.26,.18,.74).lerp(Color(.28,.79,.38,.74),v*2.) if v<.5 else Color(.28,.79,.38,.74).lerp(Color(.14,.36,.95,.74),(v-.5)*2.)
		elif view_layer==3:color=Color(.28,.55,.95,.65).lerp(Color(1.,.27,.10,.76),clampf((float(d["temperature"])-5.)/90.,0.,1.))
		elif view_layer==5:color=Color(.27,.38,.48,.52).lerp(Color(.20,1.,.68,.72),clampf(float(d["swirl"]),0.,1.))
		elif view_layer==6:color=Color(.23,.76,.85,.65)
		n["fluid_mat"].albedo_color=color
		var show_field=(view_layer in [1,2] or (view_layer==0 and keys.has("Bromothymol blue"))) and f>.0001
		var grid:MultiMesh=n["grid"];grid.visible_instance_count=0
		if show_field:
			var samples:PackedFloat32Array=world.field(id)
			grid.visible_instance_count=mini(512,int(samples.size()/5))
			var size=Vector3(r*.22,height/8.*.98,r*.22)
			for i in grid.visible_instance_count:
				var k=i*5;var pos=Vector3(samples[k]*r*.88,.20+samples[k+1]*height,samples[k+2]*r*.88)
				var shade=Color(.29,.65,.84,.83)
				if view_layer==1:shade=Color(.20,.50,.72,.64).lerp(Color(.99,.52,.18,.88),clampf(samples[k+4]/3.,0.,1.))
				elif samples[k+3]>=0.:
					var phv=samples[k+3]
					if view_layer==0:shade=Color(.96,.78,.18,.44).lerp(Color(.12,.33,.86,.44),1./(1.+pow(10.,7.1-phv)))
					else:shade=Color(.91,.22,.18,.83).lerp(Color(.25,.80,.40,.83),phv/7.) if phv<7. else Color(.25,.80,.40,.83).lerp(Color(.12,.39,.96,.83),(phv-7.)/7.)
				grid.set_instance_transform(i,Transform3D(Basis.from_scale(size),pos));grid.set_instance_color(i,shade)
		n["liquid"].visible=f>.0001 and not show_field
		n["read"].text=("%.1f C"%d["temperature"] if view_layer==3 else ("%.1f kPa"%d["pressure"] if view_layer==4 else ("pH %.2f"%d["ph"] if view_layer==2 and float(d["ph"])>=0. else "%.0f mL"%d["volume"])))
		var solid_mesh:MultiMesh=n["solid_mesh"];var solid_index=0
		for j in keys.size():
			if phases[j]!=1 or keys[j]=="Sodium chloride" or solid_index>=32:continue
			var density_color=Color("bdc5ca")
			if keys[j]=="Iodine":density_color=Color("493652")
			elif keys[j]=="Sodium hydroxide":density_color=Color("e6edf2")
			var dia=clampf(pow(maxf(q[j],.0001),1./3.)*.14,.045,r*.75)
			var theta=solid_index*2.399963;var rad=sqrt(float(solid_index)/32.)*r*.65
			solid_mesh.set_instance_transform(solid_index,Transform3D(Basis.from_scale(Vector3.ONE*dia),Vector3(cos(theta)*rad,.2+dia*.5,sin(theta)*rad)));solid_mesh.set_instance_color(solid_index,density_color);solid_index+=1
		solid_mesh.visible_instance_count=solid_index
		var grains:PackedFloat32Array=d["grains"];var mm:MultiMesh=n["crystals"];mm.visible_instance_count=mini(160,int(grains.size()/4))
		for i in mm.visible_instance_count:
			var j=i*4;var idx=int(grains[j]);var angle=idx*2.399963;var rad=sqrt(float(idx%40)/40.)*r*.72;var size=Vector3(grains[j+1],grains[j+2],grains[j+3])*22.
			mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(size),Vector3(cos(angle)*rad,.20+size.y*.5,sin(angle)*rad)))
	refresh_selection(rebuild)
	if rebuild:refresh_links()
	LabShell.report_solver(self,"CPU graph | shared kernels","Sandbox | %d vessels | 8^3 local tracer grids"%nodes.size(),last_tick,0. if paused else rate,world.time())
func _process(delta:float):
	if world==null:return
	if placement>=0:
		var p=snap(plane_point(get_viewport().get_mouse_position()));ghost.position=p+Vector3.UP*.025
		ghost.material_override.albedo_color=Color(.33,.94,.65,.45) if valid_position(p,placement) else Color(.96,.30,.21,.55)
	if tool==1:
		var hot=pick_port(get_viewport().get_mouse_position())
		for id in nodes:
			for i in range(4):
				var p=Vector2i(id,i);nodes[id]["ports"][i].scale=Vector3.ONE*(1.55 if p==first_port else (1.25 if p==hot else 1.))
	if not paused:
		accumulator=minf(accumulator+delta*rate,1.)
		if accumulator>=.10:
			var start=Time.get_ticks_usec();world.step(accumulator);last_tick=float(Time.get_ticks_usec()-start)/1000.;accumulator=0.
	for id in nodes:
		var d=row_for(id)
		if not d.is_empty():nodes[id]["stir"].rotation.y+=delta*rate*float(d["swirl"])*12.
	refresh+=delta
	if refresh>=.12:refresh=0.;refresh_world(false)
func molecule_snapshots()->Array:
	return rows
func molecule_hover_slot()->int:
	if get_viewport().gui_get_hovered_control()!=null or placement>=0:return -1
	var id=pick(get_viewport().get_mouse_position())
	for i in rows.size():
		if rows[i]["id"]==id:return i
	return -1
func smoke():
	set_process(false)
	var ids=nodes.keys();var a=int(ids[0]);var b=int(ids[1])
	world.closure(a,1);world.closure(b,2)
	var ok=world.connect_ports(a,2,b,2)
	ok=ok and not world.connect_ports(a,2,b,3) and not world.connect_ports(a,0,b,3)
	var before:Dictionary=row_for(a)
	var moved:float=world.pour(a,b,10.,true)
	world.step(.1);refresh_world(true)
	var da=row_for(a);var db=row_for(b)
	ok=ok and moved>9.99 and float(db["volume"])>9. and float(db["pressure"])>0.
	ok=ok and world.connect_ports(a,0,b,0)
	world.step(.5);refresh_world(true)
	choose_vessel(b);select_material("Sodium chloride");phase.select(1);unit.select(0);amount.value=80.;dose_selected(false);world.step(1.);refresh_world(true)
	ok=ok and row_for(b)["keys"].has("Sodium chloride") and rows.size()==2
	print("SANDBOX_SMOKE ",ok," moved=",moved," receiver_kPa=",db["pressure"]," vessels=",rows.size()," links=",world.links().size()/5)
	get_tree().quit(0 if ok else 2)
func preview():
	choose_vessel(int(nodes.keys()[0]));palette_tabs.current_tab=1
	await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw
	var file=ProjectSettings.globalize_path("user://chemlab-sandbox-preview.png")
	print("SANDBOX_PREVIEW ",file," error=",get_viewport().get_texture().get_image().save_png(file))
	get_tree().quit(0)

