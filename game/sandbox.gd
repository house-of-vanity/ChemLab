extends Node3D
const VIS=preload("res://lab_visuals.gd")
const GEOM=preload("res://vessel_geometry.gd")
const ICON=preload("res://sandbox_icons.gd")
const GESTURES=preload("res://lab_gestures.gd")
const CAT=preload("res://molecule_catalog.gd")
const TYPES=["Beaker","Round flask","Test tube","Receiver","Condenser"]
const PART_ICONS=["beaker","flask","tube","receiver","condenser"]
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
var drag_offset=Vector3.ZERO
var pour_source=-1
var atmosphere_badge:Label
var gestures=GESTURES.new()
var touch_move_id=-1
var left_panel:PanelContainer
var right_panel:PanelContainer
var toolbar_panel:PanelContainer
var footer_panel:PanelContainer
var mobile_dock:PanelContainer
var mobile_drawer=-1
var reset_button:Button
var rate_box:OptionButton
var open_fit=0.
var zoom=12.0
var yaw=.05
var pitch=.34
var grid_lines:Node3D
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
var link_controls:VBoxContainer
var gesture_help:Label
var pump_rate:SpinBox
var notice:Label
var feedback:Label
var play_button:Button
var legend:Label
var selected_material="Water"
var reset_dialog:ConfirmationDialog
var pump_button:Button
var inspector_tabs:TabContainer
var selected_badge:Label
var add_target:Label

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
	LabShell.compact_layout_changed.connect(apply_compact)
	apply_compact(LabShell.compact_layout)
	Input.use_accumulated_input=false
	rows=world.snapshots()
	var args=OS.get_cmdline_user_args()
	var fixture="--sandbox-smoke" in args or "--sandbox-preview" in args or "--sandbox-shape-smoke" in args or "--sandbox-condenser-preview" in args
	if rows.is_empty() and not LabShell.sandbox_initialized and fixture:
		LabShell.sandbox_initialized=true
		var a=place_vessel(0,Vector3(-1.7,0,0))
		place_vessel(1,Vector3(1.7,0,0))
		world.dose(a,"Water",0,100./world.molar_volume("Water"))
		choose_vessel(a)
	else:
		for d in rows:build_vessel(int(d["id"]),int(d["kind"]),positions.get(int(d["id"]),Vector3.ZERO))
		if not rows.is_empty():choose_vessel(int(rows[0]["id"]))
	refresh_world(true)
	LabShell.visual_mode_changed.connect(func(on):set_layer(0 if on else 1))
	LabShell.sandbox_initialized=true
	if nodes.is_empty():message("Choose glassware from Parts to begin.")
	if "--sandbox-smoke" in args:smoke.call_deferred()
	elif "--sandbox-preview" in args:preview.call_deferred()
	elif "--sandbox-shape-smoke" in args:shape_smoke.call_deferred()
	elif "--sandbox-condenser-preview" in args:condenser_preview.call_deferred()
	elif "--sandbox-touch-smoke" in args:touch_smoke.call_deferred()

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
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_PERSPECTIVE;camera.fov=44.;camera.current=true;add_child(camera);update_camera()
	box(self,Vector3(17,.22,10.2),Vector3(0,-.16,0),mat(Color("46545a"),.72))
	box(self,Vector3(17,.38,.12),Vector3(0,-.39,5.06),mat(Color("273b46"),.55))
	box(self,Vector3(17,.13,.15),Vector3(0,.01,-5.0),mat(Color("a5b1b5"),.55))
	# Fine placement guide only when constructing; normal view is a lab bench.
	grid_lines=Node3D.new();add_child(grid_lines)
	var line=mat(Color("5b6b70"))
	for x in range(-8,9):box(grid_lines,Vector3(.009,.006,10.),Vector3(x,-.043,0),line)
	for z in range(-5,6):box(grid_lines,Vector3(16.,.006,.009),Vector3(0,-.043,z),line)
	grid_lines.hide()
	pipes=Node3D.new();add_child(pipes)
	var g=BoxMesh.new();g.size=Vector3(1.65,.04,1.65);ghost=add_mesh(self,g,Vector3.ZERO,VIS.liquid(Color(.33,.94,.65,.45)));ghost.hide()
func update_camera():
	camera.position=pivot+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*zoom+Vector3.UP*.85;camera.look_at(pivot+Vector3.UP*.85,Vector3.UP)
func dimensions(kind:int)->Vector2:
	return [Vector2(.92,2.15),Vector2(1.02,2.55),Vector2(.40,2.35),Vector2(.75,2.15),Vector2(1.42,1.25)][kind]
func build_vessel(id:int,kind:int,pos:Vector3):
	var root=Node3D.new();add_child(root);root.position=pos
	var d=dimensions(kind);var r=d.x;var h=d.y
	var glass=VIS.glass(Color(.91,.97,1.,.030),.27);var metal=mat(Color("a9bdc8"),.28)
	var profile=GEOM.shape(kind,r,h,true)
	var outer=GEOM.shape(kind,r,h,false)
	var vessel:MeshInstance3D
	var condensate:MeshInstance3D=null
	if kind==4:
		var direction=Vector3(1.,-.13,0.).normalized()
		var jacket=VIS.glass(Color(.42,.76,.88,.12),.33)
		vessel=cyl(root,.30,2.35,Vector3(0,.91,0),jacket);vessel.basis=Basis(Quaternion(Vector3.UP,direction))
		var core=cyl(root,.115,2.75,Vector3(0,.91,0),glass);core.basis=Basis(Quaternion(Vector3.UP,direction))
		for x in [-1.,1.]:
			var end=cyl(root,.315,.08,Vector3(x*1.13,.91-x*.145,0),metal);end.basis=Basis(Quaternion(Vector3.UP,direction))
			var water_port=cyl(root,.065,.36,Vector3(x*.72,.91-x*.09+.31,.04),jacket);water_port.rotation.z=.30*x
		# Two stand feet with a slim support.
		box(root,Vector3(.55,.08,.66),Vector3(-.84,.04,0),mat(Color("47555b")))
		box(root,Vector3(.55,.08,.66),Vector3(.84,.04,0),mat(Color("47555b")))
		for x in [-.84,.84]:cyl(root,.055,.82-x*.13,Vector3(x,(.82-x*.13)*.5,0),metal)
		condensate=cyl(root,.085,1.,Vector3(.40,.86,0),VIS.liquid(Color(.48,.82,.93,.46)));condensate.basis=Basis(Quaternion(Vector3.UP,direction));condensate.hide()
	else:
		vessel=add_mesh(root,GEOM.lathe(outer,true,false),Vector3.ZERO,glass)
		ring(root,outer[outer.size()-1].y,Vector3(0,h,0),metal)
	vessel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Ring support for round-bottom flasks, rather than a full flashing disc.
	if kind==1:ring(root,r*.43,Vector3(0,.22,0),mat(Color("52616a"),.45))
	var lm=VIS.liquid(Color(.55,.75,.82,.24))
	var liquid=add_mesh(root,GEOM.lathe(profile,true,true),Vector3.ZERO,lm);liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gas_material=VIS.liquid(Color(.29,.6,1.,.10))
	var gas_mesh=add_mesh(root,GEOM.lathe(profile,true,true),Vector3.ZERO,gas_material);gas_mesh.hide()
	var cap=cyl(root,outer[outer.size()-1].y*1.03,.09,Vector3(0,h+.045,0),mat(Color("303e4d"),.26));cap.hide()
	var heater_node=Node3D.new();root.add_child(heater_node)
	box(heater_node,Vector3(r*2.30,.18,r*2.25),Vector3(0,.04,0),mat(Color("27333b"),.5))
	cyl(heater_node,r*.96,.07,Vector3(0,.15,0),mat(Color("aba9a1"),.42))
	var hot_material=mat(Color("b66044"));hot_material.emission_enabled=true;hot_material.emission=Color("ef6840");hot_material.emission_energy_multiplier=.55
	var lamp=cyl(heater_node,.055,.04,Vector3(r*.78,.16,r*.94),hot_material)
	var knob=cyl(heater_node,.13,.07,Vector3(-r*.73,.16,r*.90),mat(Color("171b21")))
	var heat_status=text3(heater_node,"25 C",Vector3(0,.23,r*1.13),.0032)
	heater_node.hide()
	var stir=box(root,Vector3(r*.62,.065,.115),Vector3(0,profile[0].x+.15,0),mat(Color("dfeff3"),.21));stir.hide()
	var selection=ring(root,r+.19,Vector3(0,.008,0),mat(GREEN));selection.hide()
	var mmesh=MultiMesh.new();mmesh.transform_format=MultiMesh.TRANSFORM_3D;var gram=BoxMesh.new();gram.size=Vector3.ONE;mmesh.mesh=gram;mmesh.instance_count=160;mmesh.visible_instance_count=0
	var crystals=MultiMeshInstance3D.new();crystals.multimesh=mmesh;crystals.material_override=mat(Color("9eb5c5"),.25);root.add_child(crystals)
	var grid=MultiMesh.new();grid.transform_format=MultiMesh.TRANSFORM_3D;grid.use_colors=true;var voxel=BoxMesh.new();voxel.size=Vector3.ONE;grid.mesh=voxel;grid.instance_count=512;grid.visible_instance_count=0
	var grid_node=MultiMeshInstance3D.new();grid_node.multimesh=grid;var gm=mat(Color.WHITE);gm.vertex_color_use_as_albedo=true;gm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;gm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;grid_node.material_override=gm;grid_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(grid_node)
	var ports=[]
	var neck=float(outer[outer.size()-1].y);var offsets=[Vector3(-neck*.70,h+.10,0),Vector3(neck*.70,h+.10,0),Vector3(-r-.09,.70,0),Vector3(r+.09,.70,0)]
	if kind==4:offsets=[Vector3(-1.39,1.09,0),Vector3(1.39,.73,0),Vector3(-1.35,.55,0),Vector3(1.39,.44,0)]
	for i in range(4):
		var port=sphere(root,.115,offsets[i],mat(GAS if i<2 else LIQUID));text3(port,["G1","G2","L1","L2"][i],Vector3(0,.18,0),.0038);port.hide();ports.append(port)
	var sm=MultiMesh.new();sm.transform_format=MultiMesh.TRANSFORM_3D;sm.use_colors=true;var sg=SphereMesh.new();sg.radius=.5;sg.height=1.;sg.radial_segments=12;sg.rings=6;sm.mesh=sg;sm.instance_count=32;sm.visible_instance_count=0;var solids=MultiMeshInstance3D.new();solids.multimesh=sm;var smat=mat(Color.WHITE,.38);smat.vertex_color_use_as_albedo=true;solids.material_override=smat;root.add_child(solids)
	var name=text3(root,TYPES[kind]+" "+str(id+1),Vector3(0,h+.46,0),.0065)
	var read=text3(root,"",Vector3(0,h+.22,0),.0052);read.modulate=Color("b8d6e0")
	nodes[id]={"root":root,"kind":kind,"radius":r,"height":h,"profile":profile,"level":profile[0].x,"last_fill":-1.,"heat_status":heat_status,"lamp":lamp,"condensate":condensate,"liquid":liquid,"fluid_mat":lm,"gas":gas_mesh,"cap":cap,"heater":heater_node,"stir":stir,"selection":selection,"ports":ports,"tag":name,"read":read,"crystals":mmesh,"grid":grid,"grid_node":grid_node,"solid_mesh":sm}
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
	if r.y>=-.0001:return Vector3(1000,0,1000)
	var t=-o.y/r.y
	if t<0. or t>100.:return Vector3(1000,0,1000)
	return o+r*t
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
	tool=value;first_port=Vector2i(-1,-1);pour_source=-1;placement=-1;ghost.hide()
	if LabShell.compact_layout and value!=0:show_drawer(-1)
	if grid_lines!=null:grid_lines.hide()
	dragging=false
	for i in tool_buttons.size():tool_buttons[i].set_pressed_no_signal(i==tool)
	for id in nodes:
		for p in nodes[id]["ports"]:p.visible=tool==1
	if tool==1:message("G = gas · L = liquid. Click two matching ports.")
	elif tool==2:message("Click the source vessel, then the destination.")
	else:message("Click vessel to inspect · drag to move")
func begin_place(kind:int):
	if LabShell.compact_layout:show_drawer(-1)
	set_tool(0);placement=kind;ghost.scale=Vector3.ONE*dimensions(kind).x;ghost.show();grid_lines.show();message("Click a free bench position · Esc cancels")
func connect_port(p:Vector2i):
	if p.x<0:return
	if first_port.x<0:
		first_port=p;choose_vessel(p.x);message("Select a matching port on another vessel");return
	if not world.connect_ports(first_port.x,first_port.y,p.x,p.y):
		message("Cannot connect: same vessel, incompatible or already occupied port")
		first_port=Vector2i(-1,-1);return
	first_port=Vector2i(-1,-1);refresh_links();set_tool(0);choose_vessel(p.x);message("Gas tube connected" if p.y<2 else "Liquid tube connected")
func _unhandled_input(event):
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:return
	if event is InputEventMagnifyGesture and gestures.touches.is_empty():zoom_at(event.position,event.factor);return
	if event is InputEventPanGesture and gestures.touches.is_empty():pan_at(event.position,event.delta*18.);return
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:set_tool(0);return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP and event.pressed:zoom_at(event.position,exp(.09*maxf(.01,event.factor)));return
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN and event.pressed:zoom_at(event.position,exp(-.09*maxf(.01,event.factor)));return
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
			if placement>=0 or tool==1:set_tool(0)
			return
		if event.button_index==MOUSE_BUTTON_LEFT:
			if not event.pressed:dragging=false;return
			world_tap(event.position,true);return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT and tool==0:
		orbit_delta(event.relative);return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
		pivot-=camera.global_transform.basis.x*event.relative.x*.014*zoom/12.
		var forward=camera.global_transform.basis.z;forward.y=0.;pivot+=forward.normalized()*event.relative.y*.014*zoom/12.;update_camera();return
	if event is InputEventMouseMotion and dragging and selected>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(drag_anchor)<4.:return
		var p=plane_point(event.position)+drag_offset
		if valid_position(p,int(nodes[selected]["kind"]),selected):
			nodes[selected]["root"].position=p;positions[selected]=p;refresh_links(false)
func world_tap(pos:Vector2,from_mouse=false):
	if placement>=0:
		var p=snap(plane_point(pos))
		if valid_position(p,placement):
			var id=place_vessel(placement,p);set_tool(0);choose_vessel(id);message("Vessel placed")
		else:message("Choose a clear grid position")
		return
	if tool==1:connect_port(pick_port(pos));return
	var id=pick(pos)
	if tool==2:
		if id<0:return
		if pour_source<0:pour_source=id;choose_vessel(id);message("Click destination vessel.");return
		if pour_source==id:message("Choose a different vessel.");return
		var origin=pour_source;set_tool(0);choose_vessel(origin);inspector_tabs.current_tab=2
		for j in destinations.item_count:
			if destinations.get_item_id(j)==id:destinations.select(j);break
		update_transfer_preview();message("Choose transfer amount and confirm.")
		if LabShell.compact_layout:show_drawer(2)
		return
	choose_vessel(id)
	if from_mouse:
		dragging=id>=0;drag_anchor=pos
		if dragging:drag_offset=nodes[id]["root"].position-plane_point(pos)
	return

func pipe_segment(a:Vector3,b:Vector3,m:Material):
	var delta=b-a
	if delta.length()<.01:return
	var n=cyl(pipes,.065,delta.length(),(a+b)*.5,m)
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
		var tint=GAS if pa<2 else LIQUID;tint.a=.20;var m=VIS.glass(tint,.36)
		var h=.45 if pa<2 else .30
		var p1=start+Vector3.UP*h;var p2=end+Vector3.UP*h
		pipe_segment(start,p1,m);pipe_segment(p1,p2,m);pipe_segment(p2,end,m)
		if update_ui and link_select!=null:link_select.add_item("%s %d-%d"%["Gas" if pa<2 else "Liquid",a+1,b+1],i/5)
	if update_ui and link_select!=null and link_select.item_count>0:link_select.select(clampi(old,0,link_select.item_count-1))
	if update_ui:update_link_controls()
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
	var left=panel(canvas,Vector4(10,66,266,-12));left_panel=left
	var left_scroll=ScrollContainer.new();left_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;left.add_child(left_scroll)
	var leftcol=VBoxContainer.new();leftcol.size_flags_horizontal=Control.SIZE_EXPAND_FILL;leftcol.size_flags_vertical=Control.SIZE_EXPAND_FILL;left_scroll.add_child(leftcol)
	palette_tabs=TabContainer.new();palette_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;leftcol.add_child(palette_tabs)
	var parts=VBoxContainer.new();parts.name="Parts";palette_tabs.add_child(parts)
	var part_grid=GridContainer.new();part_grid.columns=2;parts.add_child(part_grid)
	for i in TYPES.size():
		var b=button(part_grid,TYPES[i],begin_place.bind(i));b.icon=ICON.icon(PART_ICONS[i]);b.custom_minimum_size=Vector2(0,42.);b.tooltip_text="Place "+TYPES[i]+" on the bench"
	parts.add_child(HSeparator.new())
	button(parts,"Connect",func():set_tool(1)).icon=ICON.icon("connect")
	link_controls=VBoxContainer.new();parts.add_child(link_controls)
	link_select=option(link_controls,[]);link_select.tooltip_text="Select a tube to configure or disconnect";link_select.item_selected.connect(func(_i):update_link_controls())
	var pump_row=HBoxContainer.new();link_controls.add_child(pump_row);pump_rate=spin(pump_row,-20.,20.,1.,5.)
	pump_button=button(pump_row,"Set flow",func():
		if link_select.selected>=0:message("Pump configured" if world.pump(link_select.get_selected_id(),pump_rate.value) else "Liquid tubes only"))
	button(link_controls,"Disconnect tube",func():
		if link_select.selected>=0:world.disconnect_link(link_select.get_selected_id());refresh_links();message("Disconnected"))
	gesture_help=label(parts,"Right drag: orbit · middle drag: pan",12,Color("9db7c9"))
	var substances=VBoxContainer.new();substances.name="Materials";palette_tabs.add_child(substances)
	search=LineEdit.new();search.placeholder_text="Search substances";substances.add_child(search)
	categories=option(substances,["All"]+CATEGORY.keys())
	materials=ItemList.new();materials.fixed_icon_size=Vector2i(46,26);materials.custom_minimum_size=Vector2(0,135);materials.size_flags_vertical=Control.SIZE_EXPAND_FILL;substances.add_child(materials)
	material_icon=TextureRect.new();material_icon.custom_minimum_size=Vector2(0,63);material_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;material_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;substances.add_child(material_icon)
	material_name=label(substances,"Water",12);add_target=label(substances,"Select a vessel",12,GREEN)
	var dose_row=HBoxContainer.new();substances.add_child(dose_row);amount=spin(dose_row,.0001,20000.,.01,50.);unit=option(dose_row,["mmol","mL"]);unit.select(1)
	phase=option(substances,["Liquid / aqueous","Solid","Gas"])
	var actions=HBoxContainer.new();substances.add_child(actions)
	add_button=button(actions,"Add",func():dose_selected(false));take_button=button(actions,"Remove",func():dose_selected(true))
	search.text_changed.connect(func(_t):filter_materials());categories.item_selected.connect(func(_i):filter_materials())
	materials.item_selected.connect(func(i):select_material(materials.get_item_text(i)))
	categories.select(1);filter_materials();select_material("Water")
	var right=panel(canvas,Vector4(-282,66,-10,-12),true);right_panel=right
	var scroll=ScrollContainer.new();right.add_child(scroll);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var r=VBoxContainer.new();r.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(r)
	selection_title=label(r,"Select glassware",18,GREEN);summary=label(r,"",13);summary.tooltip_text="Usable fill is 90% of nominal glassware volume; remaining headspace is required by this reduced model."
	inspector_tabs=TabContainer.new();inspector_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;r.add_child(inspector_tabs)
	var vessel_tab=VBoxContainer.new();vessel_tab.name="Vessel";inspector_tabs.add_child(vessel_tab)
	var contents_tab=VBoxContainer.new();contents_tab.name="Contents";inspector_tabs.add_child(contents_tab)
	var transfer_tab=VBoxContainer.new();transfer_tab.name="Transfer";inspector_tabs.add_child(transfer_tab)
	r=vessel_tab
	atmosphere_badge=label(r,"Sealed / evacuated",12,Color("a9c6d5"))
	var air_row=HBoxContainer.new();r.add_child(air_row)
	for i in range(3):
		var b=button(air_row,["Open","Seal","Vacuum"][i],set_atmosphere.bind(i));b.icon=ICON.icon(["open","seal","vacuum"][i]);b.tooltip_text=["Admit external air","Seal without removing trapped gas","Evacuate gas and seal"][i]
	closure=option(r,["Open to air","Sealed","Evacuated"]);closure.hide()
	closure.item_selected.connect(func(i):
		if not ui_loading and selected>=0:world.closure(selected,i);refresh_world(false))
	var heat_row=HBoxContainer.new();r.add_child(heat_row);heater=CheckButton.new();heater.text="Heat";heater.icon=ICON.icon("heat");heater.tooltip_text="Enable temperature regulation for the selected vessel";heat_row.add_child(heater);temperature=spin(heat_row,5.,95.,1.,25.);temperature.suffix=" C";temperature.tooltip_text="Target temperature of selected vessel"
	stirrer=CheckButton.new();stirrer.text="Stir";stirrer.icon=ICON.icon("stir");r.add_child(stirrer)
	stir_power=HSlider.new();stir_power.min_value=0.;stir_power.max_value=1.;stir_power.step=.05;stir_power.value=.6;r.add_child(stir_power)
	reaction=CheckButton.new();reaction.text="Allow modeled reactions";reaction.button_pressed=true;r.add_child(reaction)
	heater.toggled.connect(func(_v):equipment_changed());temperature.value_changed.connect(func(_v):equipment_changed());stirrer.toggled.connect(func(_v):equipment_changed());stir_power.value_changed.connect(func(_v):equipment_changed());reaction.toggled.connect(func(_v):equipment_changed())
	button(r,"Composition",func():inspector_tabs.current_tab=1).icon=ICON.icon("molecule")
	button(r,"Transfer",func():inspector_tabs.current_tab=2).icon=ICON.icon("transfer")
	button(r,"Remove",remove_selected).icon=ICON.icon("trash")
	r=contents_tab
	inventory=RichTextLabel.new();inventory.bbcode_enabled=true;inventory.custom_minimum_size.y=270.;inventory.add_theme_font_size_override("normal_font_size",12);inventory.scroll_active=true;r.add_child(inventory)
	notice=label(r,"",11,Color("9db7c9"))
	button(r,"Structural formulas",func():LabShell.toggle_molecules())
	r=transfer_tab
	label(r,"To vessel",12,Color("a9c6d5"))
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
	
	var top=PanelContainer.new();toolbar_panel=top;canvas.add_child(top);top.offset_left=274.;top.anchor_right=1.;top.offset_right=-290.;top.offset_top=66.;top.offset_bottom=108.;top.add_theme_stylebox_override("panel",LabShell.panel_style(5.))
	var tools=HBoxContainer.new();top.add_child(tools)
	for i in range(3):
		var b=button(tools,["Move","Connect","Pour"][i],set_tool.bind(i));b.icon=ICON.icon(["move","connect","transfer"][i]);b.toggle_mode=true;tool_buttons.append(b)
	layer_select=option(tools,LAYERS);layer_select.custom_minimum_size.x=98.;layer_select.item_selected.connect(set_layer)
	play_button=button(tools,"",func():paused=not paused;play_button.icon=ICON.icon("play" if paused else "pause"));play_button.icon=ICON.icon("pause");play_button.tooltip_text="Pause / resume simulation"
	var rates=option(tools,["1x","4x","8x"]);rate_box=rates;rates.item_selected.connect(func(i):rate=[1.,4.,8.][i])
	var reset=button(tools,"Reset",func():reset_dialog.popup_centered());reset_button=reset;reset.icon=ICON.icon("reset")
	reset.tooltip_text="Clear the whole workbench"
	reset_dialog=ConfirmationDialog.new();reset_dialog.title="Reset laboratory?";reset_dialog.dialog_text="Remove all vessels, connections and material from this sandbox?";reset_dialog.confirmed.connect(reset_lab);add_child(reset_dialog)
	var status=PanelContainer.new();footer_panel=status;canvas.add_child(status);status.anchor_left=.5;status.anchor_right=.5;status.anchor_top=1.;status.anchor_bottom=1.;status.offset_left=-300.;status.offset_right=300.;status.offset_top=-145.;status.offset_bottom=-100.;status.add_theme_stylebox_override("panel",LabShell.panel_style(6.))
	var footer=VBoxContainer.new();status.add_child(footer);feedback=label(footer,"",12,GREEN);legend=label(footer,"",11,Color("b6cada"))
	mobile_dock=PanelContainer.new();canvas.add_child(mobile_dock);mobile_dock.anchor_right=1.;mobile_dock.anchor_top=1.;mobile_dock.anchor_bottom=1.;mobile_dock.offset_left=8.;mobile_dock.offset_right=-8.;mobile_dock.offset_top=-55.;mobile_dock.offset_bottom=-7.;mobile_dock.add_theme_stylebox_override("panel",LabShell.panel_style(4.))
	var dock=HBoxContainer.new();mobile_dock.add_child(dock)
	for i in range(3):
		var b=button(dock,["Parts","Materials","Vessel"][i],toggle_drawer.bind(i));b.icon=ICON.icon(["flask","molecule","beaker"][i]);b.custom_minimum_size.y=38.
	button(dock,"View",reset_view).icon=ICON.icon("reset")
	mobile_dock.hide()
	set_tool(0);set_layer(0);update_link_controls()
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
	for key in nodes:
		nodes[key]["selection"].visible=key==selected
		nodes[key]["tag"].modulate=GREEN if key==selected else Color.WHITE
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
	transfer_fit=world.transfer_limit(selected,int(b.get("id",-1)),true) if not b.is_empty() else 0.
	open_fit=world.transfer_limit(selected,int(b.get("id",-1)),false) if not b.is_empty() else 0.
	transfer_slider.max_value=maxf(.1,transfer_all);transfer_amount.max_value=maxf(.1,transfer_all)
	var actual=minf(transfer_amount.value,transfer_fit)
	transfer_preview.text="%.1f mL available · %.1f fits\nMove %.1f | %.1f remain"%[transfer_all,transfer_fit,actual,maxf(0.,transfer_all-actual)]
	if absf(open_fit-transfer_fit)>.1:transfer_preview.text+="\nOpen fit %.1f mL"%open_fit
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
	if inspector_tabs!=null:inspector_tabs.visible=not d.is_empty()
	if d.is_empty():
		selection_title.text="Select glassware";summary.text="";inventory.text="";notice.text="";add_button.disabled=true;take_button.disabled=true;add_target.text="Select a vessel";return
	add_button.disabled=false;take_button.disabled=false;add_target.text="To: "+str(d["title"])
	selection_title.text="SELECTED · "+str(d["title"])
	atmosphere_badge.text="OPEN · room air" if int(d["closure"])==0 else ("SEALED · evacuated" if float(d["pressure"])<.01 else "SEALED · internal gas")
	heater.text="Cool" if int(d["kind"])==4 else "Heat"
	var ph_text="--" if float(d["ph"])<0. else ("~" if d["ph_outside"] else "")+("%.2f"%d["ph"])
	summary.text="Liquid %.1f / %.0f mL\nActual %.1f C   |   %.2f kPa\npH %s"%[d["volume"],float(d["capacity"])*.9,d["temperature"],d["pressure"],ph_text]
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
		var profile:PackedVector2Array=n["profile"]
		var bottom=profile[0].x;var top=profile[profile.size()-1].x
		var f=clampf(float(d["volume"])/float(d["capacity"]),0.,.90)
		var y=GEOM.level(profile,f);var height=maxf(.001,y-bottom)
		n["level"]=y
		if absf(float(n["last_fill"])-f)>.0005:
			n["last_fill"]=f
			if f>.0001:n["liquid"].mesh=GEOM.lathe(GEOM.interval(profile,bottom,y),true,true)
			n["gas"].mesh=GEOM.lathe(GEOM.interval(profile,y,top),true,true)
		n["liquid"].visible=f>.0001
		n["gas"].visible=view_layer in [4,6] and float(d["pressure"])>.001
		n["cap"].visible=int(d["closure"])!=0
		n["heater"].visible=d["heat"] or float(d["stir"])>0.
		n["lamp"].visible=d["heat"]
		n["heat_status"].text=("%.1f / %.0f C"%[d["temperature"],d["target"]]) if d["heat"] else ("STIR %.0f%%"%(float(d["stir"])*100.))
		n["stir"].visible=float(d["stir"])>0. or float(d["swirl"])>.001
		var color=Color(.59,.82,.89,.24)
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
			for i in grid.visible_instance_count:
				var k=i*5;var cy=bottom+samples[k+1]*height;var rr=minf(GEOM.radius_at(profile,maxf(bottom,cy-height/16.)),GEOM.radius_at(profile,minf(y,cy+height/16.)))
				var size=Vector3(rr*.18,height/8.*.96,rr*.18);var pos=Vector3(samples[k]*rr*.82,cy,samples[k+2]*rr*.82)
				var shade=Color(.29,.65,.84,.83)
				if view_layer==1:shade=Color(.20,.50,.72,.64).lerp(Color(.99,.52,.18,.88),clampf(samples[k+4]/3.,0.,1.))
				elif samples[k+3]>=0.:
					var phv=samples[k+3]
					if view_layer==0:shade=Color(.96,.78,.18,.44).lerp(Color(.12,.33,.86,.44),1./(1.+pow(10.,7.1-phv)))
					else:shade=Color(.91,.22,.18,.83).lerp(Color(.25,.80,.40,.83),phv/7.) if phv<7. else Color(.25,.80,.40,.83).lerp(Color(.12,.39,.96,.83),(phv-7.)/7.)
				grid.set_instance_transform(i,Transform3D(Basis.from_scale(size),pos));grid.set_instance_color(i,shade)
		n["liquid"].visible=f>.0001 and not show_field
		if int(n["kind"])==4:
			n["liquid"].hide();n["gas"].hide();n["cap"].hide();n["heater"].hide();n["stir"].hide();n["grid"].visible_instance_count=0
			var c:MeshInstance3D=n["condensate"];c.visible=f>.00001
			c.scale.y=clampf(f*2.5,.02,2.3)
		n["read"].text=("%.1f C"%d["temperature"] if view_layer==3 or d["heat"] else ("%.1f kPa"%d["pressure"] if view_layer==4 else ("pH %.2f"%d["ph"] if view_layer==2 and float(d["ph"])>=0. else ("%.2f mL"%d["volume"] if float(d["volume"])<1. else "%.1f mL"%d["volume"]))))
		var solid_mesh:MultiMesh=n["solid_mesh"];var solid_index=0
		for j in keys.size():
			if phases[j]!=1 or keys[j]=="Sodium chloride" or solid_index>=32:continue
			var density_color=Color("bdc5ca")
			if keys[j]=="Iodine":density_color=Color("493652")
			elif keys[j]=="Sodium hydroxide":density_color=Color("e6edf2")
			var dia=clampf(pow(maxf(q[j],.0001),1./3.)*.14,.045,r*.75)
			var theta=solid_index*2.399963;var rad=sqrt(float(solid_index)/32.)*GEOM.radius_at(profile,minf(top,bottom+dia*.5))*.65
			solid_mesh.set_instance_transform(solid_index,Transform3D(Basis.from_scale(Vector3.ONE*dia),Vector3(cos(theta)*rad,bottom+dia*.5,sin(theta)*rad)));solid_mesh.set_instance_color(solid_index,density_color);solid_index+=1
		solid_mesh.visible_instance_count=solid_index
		var grains:PackedFloat32Array=d["grains"];var mm:MultiMesh=n["crystals"];mm.visible_instance_count=mini(160,int(grains.size()/4))
		for i in mm.visible_instance_count:
			var j=i*4;var idx=int(grains[j]);var angle=idx*2.399963;var size=Vector3(grains[j+1],grains[j+2],grains[j+3])*22.;var rad=sqrt(float(idx%40)/40.)*GEOM.radius_at(profile,minf(top,bottom+size.y*.5))*.65
			mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(size),Vector3(cos(angle)*rad,bottom+size.y*.5,sin(angle)*rad)))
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
	if LabShell.compact_layout:return -1
	if get_viewport().gui_get_hovered_control()!=null or placement>=0:return -1
	var id=pick(get_viewport().get_mouse_position())
	for i in rows.size():
		if rows[i]["id"]==id:return i
	return -1
func smoke():
	set_process(false)
	var ids=nodes.keys();var a=int(ids[0]);var b=int(ids[1])
	world.closure(a,0);world.step(.1);world.closure(a,1);world.closure(b,2)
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


func update_link_controls():
	if link_select==null or pump_button==null:return
	var links:PackedFloat32Array=world.links()
	var idx=link_select.get_selected_id() if link_select.selected>=0 else -1
	var liquid=idx>=0 and idx*5+4<links.size() and links[idx*5+1]>=2.
	link_controls.visible=links.size()>0
	pump_button.disabled=not liquid;pump_rate.editable=liquid
	pump_button.tooltip_text="Set signed mL/s through liquid tube" if liquid else "Gas flows by pressure automatically; choose a liquid connection"
func remove_selected():
	if selected<0:return
	var id=selected;world.remove_vessel(id);nodes[id]["root"].queue_free();nodes.erase(id);positions.erase(id);selected=-1;refresh_world(true);message("Vessel removed")
func reset_lab():
	for id in nodes:nodes[id]["root"].queue_free()
	nodes.clear();positions.clear();rows.clear();selected=-1
	world=ClassDB.instantiate("SandboxWorld");LabShell.sandbox_world=world;LabShell.sandbox_initialized=true
	paused=false;play_button.icon=ICON.icon("pause");accumulator=0.;rate=1.;set_tool(0)
	refresh_world(true);show_drawer(-1);message("Workbench cleared. Choose an item under Parts.")

func shape_smoke():
	set_process(false)
	var pass_ok=true
	for kind in range(5):
		var d=dimensions(kind);var p=GEOM.shape(kind,d.x,d.y,true)
		var total=GEOM.volume_until(p,p[p.size()-1].x)
		for f in [.1,.4,.9]:
			var y=GEOM.level(p,f);var ratio=GEOM.volume_until(p,y)/total
			pass_ok=pass_ok and absf(ratio-f)<.00001 and y<p[p.size()-1].x
	var old_count=nodes.size()
	reset_lab()
	pass_ok=pass_ok and old_count>0 and nodes.is_empty() and world.snapshots().is_empty() and world.links().is_empty()
	print("SANDBOX_SHAPE_RESET ",pass_ok," old=",old_count," new=",nodes.size())
	get_tree().quit(0 if pass_ok else 2)

func set_atmosphere(mode:int):
	if selected<0:return
	world.closure(selected,mode);refresh_world(false);message(["Opened to room air","Sealed with current contents","Evacuated headspace and sealed"][mode])
func condenser_preview():
	reset_lab()
	var a=place_vessel(1,Vector3(-3,0,0))
	var b=place_vessel(4,Vector3(0,0,0))
	var c=place_vessel(3,Vector3(3,0,0))
	world.dose(a,"Water",0,100./world.molar_volume("Water"))
	world.equipment(a,true,80.,.6,true)
	world.connect_ports(a,1,b,0);world.connect_ports(b,3,c,2)
	for i in 80:world.step(.5)
	refresh_world(true);choose_vessel(a)
	await get_tree().create_timer(.5).timeout;await RenderingServer.frame_post_draw
	var file=ProjectSettings.globalize_path("user://chemlab-condenser-preview.png")
	print("CONDENSER_PREVIEW ",file," receiver_mL=",row_for(c).get("volume",0.)," error=",get_viewport().get_texture().get_image().save_png(file))
	get_tree().quit(0)

func orbit_delta(delta:Vector2):
	var scale=3.3/maxf(160.,get_viewport().get_visible_rect().size.y)
	yaw-=delta.x*scale;pitch=clampf(pitch+delta.y*scale,.12,1.15);update_camera()
func zoom_at(pos:Vector2,factor:float):
	if not is_finite(factor) or factor<=0.:return
	var anchor=plane_point(pos);zoom=clampf(zoom/factor,5.5,25.);update_camera()
	var next=plane_point(pos)
	if anchor.length()<100. and next.length()<100.:pivot+=anchor-next;update_camera()
func pan_at(pos:Vector2,delta:Vector2):
	var a=plane_point(pos-delta);var b=plane_point(pos)
	if a.length()<100. and b.length()<100.:pivot+=a-b
	else:
		var horizontal=camera.global_transform.basis.x;var depth=camera.global_transform.basis.z;depth.y=0.;pivot+=(-horizontal*delta.x+depth.normalized()*delta.y)*zoom/maxf(100.,get_viewport().get_visible_rect().size.y)
	update_camera()
func world_area(pos:Vector2)->bool:
	if LabShell.pointer_over_shell(pos):return false
	for p in [left_panel,right_panel,toolbar_panel,footer_panel,mobile_dock,reset_dialog]:
		if p is Control and p.visible and p.get_global_rect().has_point(pos):return false
	return not reset_dialog.visible
func _input(event):
	if camera==null or world==null or event.device==InputEvent.DEVICE_ID_EMULATION:return
	var action:Dictionary={}
	if event is InputEventScreenTouch:
		if event.pressed:
			if not world_area(event.position):return
			action=gestures.press(event.index,event.position)
		else:
			if not gestures.touches.has(event.index):return
			action=gestures.release(event.index,event.position,event.canceled)
	elif event is InputEventScreenDrag:
		if not gestures.touches.has(event.index):return
		action=gestures.drag(event.index,event.position)
	else:return
	get_viewport().set_input_as_handled()
	handle_gesture(action)
func handle_gesture(action:Dictionary):
	match action.get("kind",""):
		"begin":
			touch_move_id=pick(action["position"])
			if touch_move_id!=selected or tool!=0 or placement>=0:touch_move_id=-1
			if touch_move_id>=0:drag_offset=nodes[touch_move_id]["root"].position-plane_point(action["position"])
		"multi_begin","multi_end":
			touch_move_id=-1;dragging=false
		"drag":
			if touch_move_id>=0 and not action.get("from_multi",false):
				var p=plane_point(action["position"])+drag_offset
				if valid_position(p,int(nodes[touch_move_id]["kind"]),touch_move_id):
					nodes[touch_move_id]["root"].position=p;positions[touch_move_id]=p;refresh_links(false)
			else:orbit_delta(action["delta"])
		"pinch":
			pan_at(action["position"],action["delta"]);zoom_at(action["position"],action["factor"])
		"tap":
			world_tap(action["position"],false);touch_move_id=-1
			if selected>=0 and LabShell.compact_layout and tool==0:message(str(row_for(selected).get("title","Vessel"))+" selected · tap Vessel for controls")
		"end":touch_move_id=-1
func toggle_drawer(which:int):
	show_drawer(-1 if mobile_drawer==which else which)
func show_drawer(which:int):
	mobile_drawer=which
	if not LabShell.compact_layout:return
	left_panel.visible=which in [0,1]
	right_panel.visible=which==2
	footer_panel.visible=which<0
	if which in [0,1]:palette_tabs.current_tab=which
func apply_compact(on:bool):
	if left_panel==null:return
	mobile_dock.visible=on;mobile_drawer=-1;footer_panel.show()
	gesture_help.text="1 finger: orbit · 2 fingers: pan / pinch" if on else "Right drag: orbit · middle drag: pan"
	if on:
		left_panel.anchor_left=0.;left_panel.anchor_right=1.;left_panel.offset_left=8.;left_panel.offset_right=-8.;left_panel.offset_top=115.;left_panel.offset_bottom=-60.
		right_panel.anchor_left=0.;right_panel.anchor_right=1.;right_panel.offset_left=8.;right_panel.offset_right=-8.;right_panel.offset_top=115.;right_panel.offset_bottom=-60.
		if get_viewport().get_visible_rect().size.x>=650.:
			left_panel.anchor_right=0.;left_panel.offset_right=298.
			right_panel.anchor_left=1.;right_panel.offset_left=-304.
		toolbar_panel.offset_left=8.;toolbar_panel.offset_right=-8.;toolbar_panel.offset_top=66.;toolbar_panel.offset_bottom=109.
		footer_panel.anchor_left=0.;footer_panel.anchor_right=1.;footer_panel.offset_left=8.;footer_panel.offset_right=-8.;footer_panel.offset_top=-101.;footer_panel.offset_bottom=-60.
		legend.hide()
		for i in tool_buttons.size():
			var b=tool_buttons[i];b.text=["Move","Connect","Pour"][i] if get_viewport().get_visible_rect().size.x>=650. else "";b.custom_minimum_size=Vector2(36,35)
		for i in tool_buttons.size():tool_buttons[i].tooltip_text=["Move / select","Connect ports","Pour between vessels"][i]
		reset_button.text="";reset_button.custom_minimum_size=Vector2(36,35)
		layer_select.custom_minimum_size.x=75.
		show_drawer(-1)
	else:
		left_panel.anchor_left=0.;left_panel.anchor_right=0.;left_panel.offset_left=10.;left_panel.offset_right=266.;left_panel.offset_top=66.;left_panel.offset_bottom=-12.
		right_panel.anchor_left=1.;right_panel.anchor_right=1.;right_panel.offset_left=-282.;right_panel.offset_right=-10.;right_panel.offset_top=66.;right_panel.offset_bottom=-12.
		toolbar_panel.offset_left=274.;toolbar_panel.offset_right=-290.;toolbar_panel.offset_top=66.;toolbar_panel.offset_bottom=108.
		footer_panel.anchor_left=.5;footer_panel.anchor_right=.5;footer_panel.offset_left=-300.;footer_panel.offset_right=300.;footer_panel.offset_top=-145.;footer_panel.offset_bottom=-100.
		legend.show()
		for i in tool_buttons.size():tool_buttons[i].text=["Move","Connect","Pour"][i]
		reset_button.text="Reset";layer_select.custom_minimum_size.x=98.
		left_panel.show();right_panel.show()

func reset_view():
	yaw=.05;pitch=.34;zoom=12.;pivot=Vector3.ZERO;update_camera()
func touch_smoke():
	set_process(false)
	var g=GESTURES.new();var ok=true
	ok=ok and g.press(0,Vector2(100,100))["kind"]=="begin"
	ok=ok and g.drag(0,Vector2(101,100))["kind"]=="hold"
	var d=g.drag(0,Vector2(104.25,100))
	ok=ok and d["kind"]=="drag" and absf(d["delta"].x-4.25)<.001
	g.press(1,Vector2(200,100))
	var pinch=g.drag(1,Vector2(220.25,102.5))
	ok=ok and pinch["kind"]=="pinch" and float(pinch["factor"])>1.2
	var old_zoom=zoom
	handle_gesture(pinch)
	ok=ok and zoom<old_zoom
	g.release(1,Vector2(220.25,102.5));ok=ok and g.release(0,Vector2(104.25,100))["kind"]=="end"
	g.press(2,Vector2(80,80));ok=ok and g.release(2,Vector2(80.5,80))["kind"]=="tap"
	var old_yaw=yaw;orbit_delta(Vector2(.5,0.));ok=ok and yaw!=old_yaw
	print("TOUCH_GESTURE_SMOKE ",ok," factor=",pinch["factor"]," zoom=",old_zoom," -> ",zoom)
	get_tree().quit(0 if ok else 2)
