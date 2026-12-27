extends Node3D
const GPU=preload("res://gpu_organic_equilibrium.gd")
const VIS=preload("res://lab_visuals.gd")
const CATALOG=preload("res://molecule_catalog.gd")
const CURVE=preload("res://organic_curve.gd")
const MOLECULE_HOVER=preload("res://molecule_hover.gd")
const COLORS=CURVE.PALETTE
var world
var gpu=GPU.new()
var gpu_enabled=false
var family=0
var infos:Array[PackedStringArray]=[]
var totals=PackedFloat32Array()
var result=PackedFloat32Array()
var phs=PackedFloat32Array()
var ph:HSlider
var choose:OptionButton
var ph_text:Label
var inventory:Label
var group_text:Label
var form_text:RichTextLabel
var note:Label
var charge_text:Label
var chart
var picture:TextureRect
var molecule_title:Label
var liquid_mat:StandardMaterial3D
var camera:Camera3D
var hover:PanelContainer
var yaw=.20
var pitch=.35
var distance=9.4

func _ready():
	if not ClassDB.class_exists("OrganicEquilibrium"):push_error("OrganicEquilibrium missing; build Rust extension");get_tree().quit(2);return
	world=ClassDB.instantiate("OrganicEquilibrium")
	for i in world.family_count():infos.append(world.family_info(i))
	totals.resize(infos.size());totals[0]=1.
	phs.resize(258)
	for i in 257:phs[i]=lerpf(2.5,14.,float(i)/256.)
	gpu.setup(world.coefficients())
	gpu_enabled=LabShell.compute_requested_gpu and gpu.available
	LabShell.compute_backend_changed.connect(func(on):gpu_enabled=on and gpu.available;recalculate())
	build_scene();build_ui();update_camera();recalculate()
	VIS.watch_mode(self,func(_on):update_readout())
	var args=OS.get_cmdline_user_args()
	if "--organic-gpu-smoke" in args:gpu_smoke.call_deferred()
	elif "--organic-preview" in args:preview.call_deferred()
	elif "--molecule-layout-smoke" in args:layout_smoke.call_deferred()

func mat(c:Color)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=.38;return m
func mesh(g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var n=MeshInstance3D.new();n.mesh=g;n.position=p;n.material_override=m;add_child(n);return n
func cylinder(rad:float,h:float,p:Vector3,m:Material,open:bool=false):
	var g=CylinderMesh.new();g.top_radius=rad;g.bottom_radius=rad;g.height=h;g.radial_segments=64;g.cap_top=not open;g.cap_bottom=not open
	return mesh(g,p,m)
func build_scene():
	var env=WorldEnvironment.new();var e=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color("151f2d");e.tonemap_mode=Environment.TONE_MAPPER_FILMIC;VIS.studio(e);env.environment=e;add_child(env)
	var key=DirectionalLight3D.new();key.rotation_degrees=Vector3(-55.,-20.,0.);key.light_energy=1.5;key.shadow_enabled=true;add_child(key)
	camera=Camera3D.new();camera.current=true;camera.fov=43.;add_child(camera)
	var table=BoxMesh.new();table.size=Vector3(10.,.15,8.);mesh(table,Vector3(0.,-.18,0.),mat(Color("314153")))
	cylinder(1.7,.22,Vector3(0.,.04,0.),mat(Color("536679")))
	var vessel=cylinder(1.55,2.85,Vector3(0.,1.60,0.),VIS.glass(),true);vessel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring=TorusMesh.new();ring.inner_radius=1.50;ring.outer_radius=1.59;mesh(ring,Vector3(0.,3.025,0.),mat(Color("b5c8d2")));mesh(ring,Vector3(0.,.205,0.),mat(Color("b5c8d2")))
	liquid_mat=VIS.liquid(VIS.neutral_liquid(.35));var liq=cylinder(1.46,1.75,Vector3(0.,1.12,0.),liquid_mat);liq.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plate=Label3D.new();plate.text="ORGANIC LAB\nAQUEOUS EQUILIBRIUM";plate.font_size=32;plate.pixel_size=.008;plate.position=Vector3(0.,3.45,0.);plate.billboard=BaseMaterial3D.BILLBOARD_ENABLED;add_child(plate)
func label(parent:Control,t:String,n:int=13)->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(l);return l
func button(parent:Control,t:String,tip:String,cb:Callable):
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=30.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);parent.add_child(b)
func build_ui():
	var panels=LabShell.create_panels(self,"Organic Lab");var left=panels[0];var right=panels[1]
	label(left,"Buffered aqueous equilibrium · 25 °C",13).tooltip_text="pH is an externally imposed equilibrium control, not a reagent dosing protocol; equilibrium model only."
	choose=OptionButton.new();left.add_child(choose)
	for f in infos:choose.add_item(f[0])
	choose.item_selected.connect(func(i):family=i;update_readout())
	picture=TextureRect.new();picture.custom_minimum_size=Vector2(280,120);picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;left.add_child(picture)
	molecule_title=label(left,"",14);group_text=label(left,"",12)
	ph_text=label(left,"",15)
	ph=HSlider.new();ph.min_value=2.5;ph.max_value=14.;ph.step=.01;ph.value=7.;ph.custom_minimum_size.y=24.;ph.tooltip_text="Imposed pH. At high pH ideal activity approximation is less accurate.";left.add_child(ph)
	ph.value_changed.connect(func(_v):recalculate())
	var row=HBoxContainer.new();left.add_child(row);button(row,"Acidic","Virtual buffered pH preset",func():ph.value=3.);button(row,"Neutral","Virtual buffered pH preset",func():ph.value=7.);button(row,"Basic","Virtual buffered pH preset",func():ph.value=12.)
	var dose=HBoxContainer.new();left.add_child(dose);button(dose,"+ Solute","Add virtual 1 mM to the selected family; no physical dosing.",func():totals[family]=minf(10.,totals[family]+1.);update_readout());button(dose,"− Solute","Remove virtual 1 mM from the selected family.",func():totals[family]=maxf(0.,totals[family]-1.);update_readout())
	button(left,"Reset sample","Clear the dissolved inventory and return to pH 7.",func():totals.fill(0.);totals[0]=1.;family=0;choose.select(0);ph.value=7.;recalculate())
	inventory=label(left,"",12)
	label(left,"Hover over the beaker to inspect structural composition. Drag to orbit.",11)
	form_text=RichTextLabel.new();form_text.bbcode_enabled=true;form_text.fit_content=true;form_text.scroll_active=false;form_text.add_theme_font_size_override("normal_font_size",13);right.add_child(form_text);charge_text=label(right,"",13)
	chart=CURVE.new();right.add_child(chart)
	note=label(right,"",11)
	label(right,"Equilibrium only · no kinetics, precipitation, phase split or optical prediction. No inferred reagent dose.",11)
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer)
	hover=MOLECULE_HOVER.new();layer.add_child(hover)
func recalculate():
	if ph==null:return
	phs[257]=ph.value
	var t=Time.get_ticks_usec()
	if gpu_enabled:
		result=gpu.evaluate(phs)
		if result.size()!=phs.size()*infos.size()*8:gpu_enabled=false;result=world.evaluate(phs)
	else:result=world.evaluate(phs)
	var elapsed=float(Time.get_ticks_usec()-t)/1000.
	LabShell.report_solver(self,"GPU molecular equilibrium" if gpu_enabled else "CPU molecular equilibrium","258 pH points × %d families | equilibrium"%infos.size(),elapsed,0.,0.)
	update_readout()
func update_readout():
	if result.is_empty() or picture==null:return
	var info=infos[family];var entry=CATALOG.info(info[0]);picture.texture=CATALOG.texture(info[0]);molecule_title.text=info[0];picture.tooltip_text="SMILES: "+str(entry.get("smiles",info[1]))
	group_text.text=info[2]+"\nSMILES: "+str(entry.get("smiles",info[1]))
	if entry.get("logp_estimate")!=null:group_text.text+="\nCalculated cLogP: %.2f (not solubility)"%float(entry["logp_estimate"])
	ph_text.text="Buffered pH: %.2f"%ph.value
	var offset=(257*infos.size()+family)*8
	var lines=PackedStringArray()
	for j in info.size()-4:
		var percent=result[offset+j]*100.
		var amount=totals[family]*result[offset+j]
		lines.append("[color=#%s]%s[/color]: %s %% · %s mM"%[COLORS[j].to_html(false),info[4+j],compact_number(percent),compact_number(amount)])
	form_text.text="FORMS · "+info[0]+"\n"+"\n".join(lines)
	charge_text.text="Mean charge: %.4f e    |    %.2f mM total"%[result[offset+7],totals[family]]
	note.text=info[3]
	chart.data=result;chart.family=family;chart.families=infos.size();chart.forms=info.size()-4;chart.current_ph=ph.value;chart.queue_redraw()
	var inv=PackedStringArray()
	for i in infos.size():
		if totals[i]>0.:inv.append("%s %.1f mM"%[infos[i][0],totals[i]])
	inventory.text="DISSOLVED INVENTORY\n"+("\n".join(inv) if not inv.is_empty() else "No solute")
	var shade=VIS.neutral_liquid(.35)
	if not LabShell.realistic_view:
		var ionic=clampf(absf(result[offset+7]),0.,1.);shade=Color(.28,.65,.95,.65).lerp(Color(.94,.42,.64,.65),ionic)
	liquid_mat.albedo_color=shade
	if hover!=null and hover.visible:refresh_hover()
func refresh_hover():
	var sample=molecule_snapshot();sample["title"]="pH %.2f | Solutes"%ph.value;sample["basis"]="mol %"
	hover.set_sample(sample)
func compact_number(v:float)->String:
	if v==0.:return "0"
	if v>=.001:return "%.3f"%v
	var e=floori(log(v)/log(10.));return "%.2f e%d"%[v/pow(10.,e),e]

func molecule_snapshot()->Dictionary:
	var names=[];var amounts=[]
	for i in infos.size():
		names.append(infos[i][0]);amounts.append(totals[i])
	return {"title":"Dissolved solute families","names":names,"amounts":amounts,"basis":"mM · solute mole % (water/buffer excluded)"}
func update_camera():
	var center=Vector3(0.,1.45,0.);camera.position=center+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(center,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		yaw-=event.relative.x*.009;pitch=clampf(pitch+event.relative.y*.009,.04,1.32);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.6,distance-.5);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(15.,distance+.5);update_camera()
func _process(_delta):
	if hover==null:return
	if LabShell.molecule_inspector.visible or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):hover.hide();return
	var pos=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if pos.x<342. or pos.x>area.x-318. or pos.y<66.:hover.hide();return
	var origin=camera.project_ray_origin(pos);var ray=camera.project_ray_normal(pos);var center=Vector3(0.,1.3,0.)
	var hit=origin+ray*maxf(0.,(center-origin).dot(ray))
	if hit.distance_to(center)>1.65:hover.hide();return
	if not hover.visible:refresh_hover()
	hover.position_near(pos,area)
func gpu_smoke():
	if not gpu.available:get_tree().quit(2);return
	var sample=PackedFloat32Array()
	for i in 258:sample.append(lerpf(2.5,14.,float(i)/257.))
	var cpu:PackedFloat32Array=world.evaluate(sample);var out:PackedFloat32Array=gpu.evaluate(sample)
	var err=0.;var ok=cpu.size()==out.size() and not out.is_empty()
	if ok:
		for i in cpu.size():err=maxf(err,absf(cpu[i]-out[i]))
		for i in range(0,out.size(),8):
			var sum=0.
			for j in 7:sum+=out[i+j]
			ok=ok and absf(sum-1.)<.00001
	LabShell.set_compute_backend(false);var cpu_view=not gpu_enabled
	LabShell.set_compute_backend(true);var gpu_view=gpu_enabled
	ph.value=9.99;family=0;totals[0]=3.;update_readout()
	ok=ok and err<.00002 and cpu_view and gpu_view and absf(result[257*infos.size()*8+1]-.5)<.00001 and totals[0]==3.
	print("ORGANIC_GPU_PARITY ",ok," max_error=",err," evaluations=",sample.size()*infos.size())
	get_tree().quit(0 if ok else 2)
func preview():
	choose.select(1);family=1;totals[1]=2.;ph.value=7.;recalculate()
	await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw
	var p=ProjectSettings.globalize_path("user://chemlab-organic-preview.png");print("ORGANIC_PREVIEW ",p," error=",get_viewport().get_texture().get_image().save_png(p));get_tree().quit(0)
func _exit_tree():gpu.cleanup()


func molecule_snapshots()->Array:
	var records=[molecule_snapshot()]
	var form_keys=[
		["Phenol","Phenolate"],
		["EDTA","EDTA","EDTA","EDTA","EDTA","EDTA"],
		["Acetone","Acetone enol","Acetone enolate"],
		["Ethyl acetoacetate","Ethyl acetoacetate enol","Ethyl acetoacetate enolate"],
		["Benzaldehyde"],
		["Glycine cation","Glycine zwitterion","Glycine anion"]
	]
	if result.is_empty():return records
	for i in infos.size():
		var names=[];var amounts=[]
		for j in infos[i].size()-4:
			names.append(infos[i][4+j]+(" (parent skeleton)" if i==1 else ""))
			amounts.append(totals[i]*result[(257*infos.size()+i)*8+j])
		records.append({"title":infos[i][0]+" · molecular forms","names":names,"keys":form_keys[i],"amounts":amounts,"basis":"mM · species fraction within selected family"+("; EDTA macrostate has no unique proton placement" if i==1 else "")})
	return records




func layout_smoke():
	set_process(false)
	var ok=true
	for n in [0,1,3,6]:
		totals.fill(0.)
		for i in n:totals[i]=i+1.
		refresh_hover()
		await get_tree().process_frame;await get_tree().process_frame
		hover.position_near(Vector2(1270.,780.),get_viewport().get_visible_rect().size)
		var r=hover.get_rect()
		var pass_size=r.size.x<=360. and r.size.y<=155. and r.size.y>0. and r.end.x<=get_viewport().get_visible_rect().size.x and r.end.y<=get_viewport().get_visible_rect().size.y
		ok=ok and pass_size
		print("HOVER_LAYOUT n=",n," rect=",r," pass=",pass_size)
	totals.fill(0.);totals[0]=1.;refresh_hover()
	await get_tree().process_frame;await get_tree().process_frame
	hover.position_near(Vector2(680.,330.),get_viewport().get_visible_rect().size)
	await RenderingServer.frame_post_draw
	var p=ProjectSettings.globalize_path("user://chemlab-hover-fixed.png")
	print("HOVER_PREVIEW ",p," error=",get_viewport().get_texture().get_image().save_png(p))
	hover.hide();LabShell.toggle_molecules()
	await get_tree().process_frame;await get_tree().process_frame
	var r=LabShell.molecule_inspector.get_rect()
	ok=ok and r.size.x<=560. and r.size.y<=460. and r.position.y>=60.
	print("INSPECTOR_LAYOUT rect=",r," pass=",ok)
	await RenderingServer.frame_post_draw
	p=ProjectSettings.globalize_path("user://chemlab-inspector-fixed.png")
	print("INSPECTOR_PREVIEW ",p," error=",get_viewport().get_texture().get_image().save_png(p))
	get_tree().quit(0 if ok else 2)

