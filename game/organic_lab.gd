extends Node3D
const GPU=preload("res://gpu_organic_equilibrium.gd")
const VIS=preload("res://lab_visuals.gd")
const CATALOG=preload("res://molecule_catalog.gd")
const CURVE=preload("res://organic_curve.gd")
const MOLECULE_HOVER=preload("res://molecule_hover.gd")
const COLORS=CURVE.PALETTE
const ROWS=258
const FAMILIES=6
var world
var gpu=GPU.new()
var gpu_enabled=false
var family=0
var infos:Array[PackedStringArray]=[]
var totals=PackedFloat32Array() # mmol of each dissolved molecular family
var result=PackedFloat32Array()
var state=PackedFloat32Array() # common environment readback
var phs=PackedFloat32Array()
var acid_mmol=0.
var base_mmol=0.
var btb_mmol=0.
var ph:HSlider
var water:SpinBox
var dose:SpinBox
var temperature:SpinBox
var pressure:SpinBox
var buffered:CheckButton
var air:CheckButton
var choose:OptionButton
var ph_text:Label
var inventory:Label
var group_text:Label
var form_text:RichTextLabel
var note:Label
var charge_text:Label
var env_readout:Label
var chart
var picture:TextureRect
var molecule_title:Label
var liquid_mat:StandardMaterial3D
var liquid_mesh:MeshInstance3D
var camera:Camera3D
var hover:PanelContainer
var yaw=.20
var pitch=.35
var distance=9.4
var resetting=false

func _ready():
	if not ClassDB.class_exists("OrganicEquilibrium"):push_error("OrganicEquilibrium missing; build Rust extension");get_tree().quit(2);return
	world=ClassDB.instantiate("OrganicEquilibrium")
	for i in world.family_count():infos.append(world.family_info(i))
	totals.resize(infos.size()) # pure water, no implicit phenol
	phs.resize(ROWS)
	for i in ROWS-1:phs[i]=lerpf(2.5,14.,float(i)/256.)
	gpu.setup(world.coefficients(),world.mixture_constants())
	gpu_enabled=LabShell.compute_requested_gpu and gpu.available
	LabShell.compute_backend_changed.connect(func(on):gpu_enabled=on and gpu.available;recalculate())
	build_scene();build_ui();update_camera();recalculate()
	VIS.watch_mode(self,func(_on):update_readout())
	var args=OS.get_cmdline_user_args()
	if "--organic-gpu-smoke" in args:gpu_smoke.call_deferred()
	elif "--organic-preview" in args:preview.call_deferred()
	elif "--molecule-layout-smoke" in args:layout_smoke.call_deferred()
	elif "--organic-mix-smoke" in args:mix_smoke.call_deferred()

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
	liquid_mat=VIS.liquid(VIS.neutral_liquid(.35));liquid_mesh=cylinder(1.46,1.,Vector3(0.,1.12,0.),liquid_mat);liquid_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plate=Label3D.new();plate.text="ORGANIC LAB";plate.font_size=29;plate.pixel_size=.008;plate.position=Vector3(0.,3.45,0.);plate.billboard=BaseMaterial3D.BILLBOARD_ENABLED;add_child(plate)

func label(parent:Control,t:String,n:int=13)->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(l);return l
func button(parent:Control,t:String,tip:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.tooltip_text=tip;b.custom_minimum_size.y=30.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);parent.add_child(b);return b
func spin(parent:Control,title:String,minv:float,maxv:float,stepv:float,val:float,tip:String)->SpinBox:
	var row=HBoxContainer.new();parent.add_child(row)
	var l=label(row,title,12);l.custom_minimum_size.x=145.;l.tooltip_text=tip
	var s=SpinBox.new();s.min_value=minv;s.max_value=maxv;s.step=stepv;s.value=val;s.size_flags_horizontal=Control.SIZE_EXPAND_FILL;s.tooltip_text=tip;row.add_child(s);return s
func build_ui():
	var panels=LabShell.create_panels(self,"Organic Lab | Mix");var left=panels[0];var right_outer=panels[1]
	label(left,"1 · SELECT AND ADD",12)
	choose=OptionButton.new();left.add_child(choose)
	for f in infos:choose.add_item(f[0])
	choose.item_selected.connect(func(i):family=i;update_readout())
	picture=TextureRect.new();picture.custom_minimum_size=Vector2(280,82);picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;left.add_child(picture)
	molecule_title=label(left,"",13);group_text=label(left,"",11)
	dose=spin(left,"Amount (mmol)",0.001,0.5,0.001,0.05,"Virtual dissolved aliquot. Dilute-model limit: 0.5 mmol per family. Not laboratory preparation.")
	var dose_row=HBoxContainer.new();left.add_child(dose_row)
	button(dose_row,"Add to vessel","Add the specified virtual amount; selected reagent stays separate until added.",func():change_solute(1.))
	button(dose_row,"Remove","Remove up to the selected amount from its molecular family.",func():change_solute(-1.))
	var ab=HBoxContainer.new();left.add_child(ab)
	button(ab,"+ Acid","Add virtual strong-acid equivalents (chloride counterion); no stock preparation.",func():acid_mmol=minf(2.,acid_mmol+dose.value);recalculate();drop_marker())
	button(ab,"+ Base","Add virtual strong-base equivalents (sodium counterion).",func():base_mmol=minf(2.,base_mmol+dose.value);recalculate();drop_marker())
	var actions=HBoxContainer.new();left.add_child(actions)
	button(actions,"Toggle indicator","Add/remove a trace virtual bromothymol blue indicator. Hue is qualitative.",func():btb_mmol=0.001 if btb_mmol==0. else 0.;recalculate())
	button(actions,"Clear vessel","Reset all solutes, acid, base, and indicator to zero.",clear_vessel)
	left.add_child(HSeparator.new());label(left,"2 · CONDITIONS",12)
	water=spin(left,"Liquid volume (mL)",50.,250.,10.,200.,"Control the nominal aqueous volume; solute inventories in mmol are preserved.")
	temperature=spin(left,"Temperature (°C)",20.,35.,1.,25.,"Valid reference range for gas-water model. Organic pKa retained at 25 C.")
	air=CheckButton.new();air.text="Air present";air.button_pressed=true;air.tooltip_text="Remove dry air and its carbon inventory, retaining equilibrium water vapor.";left.add_child(air)
	pressure=spin(left,"Dry-air charge (kPa)",0.,200.,1.,101.,"Set dry-air pressure at 25 C before equilibrium, total pressure is computed.")
	buffered=CheckButton.new();buffered.text="Fix pH (external buffer)";left.add_child(buffered)
	ph_text=label(left,"",15)
	ph=HSlider.new();ph.min_value=2.5;ph.max_value=14.;ph.step=.01;ph.value=7.;ph.custom_minimum_size.y=22.;ph.editable=false;ph.tooltip_text="When fixed pH is enabled, external buffer supplies charge. Otherwise pH follows the full mixture charge balance.";left.add_child(ph)
	for s in [water,temperature,pressure,ph]:s.value_changed.connect(func(_v):recalculate())
	air.toggled.connect(func(_v):pressure.editable=air.button_pressed;recalculate())
	buffered.toggled.connect(func(on):
		ph.editable=on
		if on and state.size()==15:ph.set_value_no_signal(state[0])
		recalculate())
	label(left,"Hover the vessel for actual contents. M: all molecular forms.",11)
	# Compact fixed viewport with scroll; large mixtures never extend off-screen.
	var right=VBoxContainer.new();right.size_flags_horizontal=Control.SIZE_EXPAND_FILL;right.add_theme_constant_override("separation",5);right_outer.add_child(right)
	inventory=label(right,"",13)
	env_readout=label(right,"",12)
	right.add_child(HSeparator.new())
	form_text=RichTextLabel.new();form_text.bbcode_enabled=true;form_text.fit_content=true;form_text.scroll_active=false;form_text.add_theme_font_size_override("normal_font_size",13);right.add_child(form_text)
	charge_text=label(right,"",12)
	chart=CURVE.new();right.add_child(chart)
	note=label(right,"",11)
	label(right,"Well-mixed equilibrium only. Organic constants at 25 C; no precipitation, kinetics or other gas reactions. Indicator hue is qualitative.",11)
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer)
	hover=MOLECULE_HOVER.new();layer.add_child(hover)

func clear_vessel():
	totals.fill(0.);acid_mmol=0.;base_mmol=0.;btb_mmol=0.;recalculate()
func change_solute(direction:float):
	totals[family]=clampf(totals[family]+direction*dose.value,0.,0.5)
	recalculate()
	if direction>0.:drop_marker()
func drop_marker():
	# Small visual acknowledgment of virtual addition, not a dissolution simulation.
	var s=SphereMesh.new();s.radius=.065;s.height=.13
	var droplet=mesh(s,Vector3(0.,3.1,0.),mat(Color("98c8ec")))
	droplet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tween=create_tween();tween.tween_property(droplet,"position",Vector3(0.,.22+2.65*water.value/350.,0.),.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN);tween.tween_callback(droplet.queue_free)
func params()->PackedFloat32Array:
	var p=PackedFloat32Array([temperature.value,pressure.value,1. if air.button_pressed else 0.,1. if buffered.button_pressed else 0.,ph.value,water.value,acid_mmol,base_mmol,btb_mmol])
	p.append_array(totals)
	return p
func recalculate():
	if ph==null or resetting:return
	phs[257]=ph.value
	var t=Time.get_ticks_usec();var all:PackedFloat32Array
	var p=params()
	if gpu_enabled:
		all=gpu.evaluate_mixture(phs,p)
		if all.size()!=ROWS*infos.size()*8+15:gpu_enabled=false;all=world.evaluate_mixture(phs,p)
	else:all=world.evaluate_mixture(phs,p)
	if all.size()!=ROWS*infos.size()*8+15:return
	state=all.slice(ROWS*infos.size()*8);result=all.slice(0,ROWS*infos.size()*8)
	if not buffered.button_pressed:ph.set_value_no_signal(state[0])
	var elapsed=float(Time.get_ticks_usec()-t)/1000.
	LabShell.report_solver(self,"GPU mixture equilibrium" if gpu_enabled else "CPU mixture equilibrium","6 families + CO2 | charge balance + ideal gas",elapsed,0.,0.)
	update_readout()

func update_readout():
	if result.is_empty() or state.size()!=15 or picture==null:return
	var info=infos[family];var entry=CATALOG.info(info[0]);picture.texture=CATALOG.texture(info[0]);picture.tooltip_text="SMILES: "+str(entry.get("smiles",info[1]))
	molecule_title.text="Selected: "+info[0]+(" | %.3f mmol in vessel"%totals[family] if totals[family]>0. else " | not added")
	group_text.text=info[2];group_text.tooltip_text="SMILES: "+str(entry.get("smiles",info[1]))+" | cLogP: "+str(entry.get("logp_estimate","n/a"))
	ph_text.text=("%s pH: %.3f"%["Fixed" if buffered.button_pressed else "Computed",state[0]])+(" (out of range)" if absf(state[2])>.5 else "")
	var offset=(257*infos.size()+family)*8
	var lines=PackedStringArray()
	for j in info.size()-4:
		var f=result[offset+j];var amount=totals[family]*f
		lines.append("[color=#%s]%s[/color]: %s %% · %s mmol"%[COLORS[j].to_html(false),info[4+j],compact_number(f*100.),compact_number(amount)])
	form_text.text="FORMS · "+info[0]+(" (preview; not added)" if totals[family]<=0. else "")+"\n"+"\n".join(lines)
	charge_text.text="Mean charge %.4f e | %.3f mM"%[result[offset+7],1000.*totals[family]/water.value]
	note.text=info[3]
	chart.data=result;chart.family=family;chart.families=infos.size();chart.forms=info.size()-4;chart.current_ph=state[0];chart.queue_redraw()
	var inv=PackedStringArray()
	for i in infos.size():
		if totals[i]>0.:inv.append("%s  %.3f mmol"%[infos[i][0],totals[i]])
	if acid_mmol>0.:inv.append("Chloride  %.3f mmol"%acid_mmol)
	if base_mmol>0.:inv.append("Sodium  %.3f mmol"%base_mmol)
	if btb_mmol>0.:inv.append("BTB  %.3f mmol"%btb_mmol)
	inventory.text="VESSEL CONTENTS · %.0f mL\n"%water.value+("\n".join(inv) if not inv.is_empty() else "Water only (plus dissolved air if enabled)")
	var pco2=state[7]*1000.
	env_readout.text="PH %.3f  |  T %.0f °C\nPressure %.2f kPa  |  O₂ %.2f kPa\nCO₂ %.2f Pa  |  H₂O vapor %.2f kPa\nDissolved carbon %.3f µmol\n%s"%[state[0],temperature.value,state[4],state[6],pco2,state[5],1000.*(state[8]+state[9]+state[10]),"External buffer supplies charge" if buffered.button_pressed else ("Outside pH model range" if absf(state[2])>.5 else "Charge residual "+compact_number(state[1])+" M")]
	# Only the indicator provides a qualitative physical color. Debug tint uses the sample, not dropdown selection.
	var shade=VIS.neutral_liquid(.35)
	if btb_mmol>0.:
		var b=state[14];shade=(Color(.98,.82,.12,.55).lerp(Color(.2,.76,.25,.55),b*2.) if b<.5 else Color(.2,.76,.25,.55).lerp(Color(.12,.38,.95,.55),(b-.5)*2.))
	if not LabShell.realistic_view:
		var sum=0.;var charged=0.
		for i in infos.size():sum+=totals[i];charged+=totals[i]*absf(result[(257*infos.size()+i)*8+7])
		shade=Color(.28,.65,.95,.65).lerp(Color(.94,.42,.64,.65),clampf(charged/maxf(sum,.00001),0.,1.)) if sum>0. else VIS.neutral_liquid(.35)
	liquid_mat.albedo_color=shade
	var height=2.65*water.value/350.;liquid_mesh.scale.y=height;liquid_mesh.position.y=.22+height*.5
	if hover!=null and hover.visible:refresh_hover()

func refresh_hover():
	var sample=molecule_snapshot();sample["title"]="pH %.2f | Vessel"%state[0];sample["basis"]="solute mol %"
	hover.set_sample(sample)
func compact_number(v:float)->String:
	if v==0.:return "0"
	if absf(v)>=.001:return "%.3f"%v
	var e=floori(log(absf(v))/log(10.));return "%.2f e%d"%[v/pow(10.,e),e]
func molecule_snapshot()->Dictionary:
	var names=[];var amounts=[]
	for i in infos.size():
		names.append(infos[i][0]);amounts.append(totals[i])
	names.append_array(["Sodium","Chloride","BTB (indicator)","Carbon dioxide","Bicarbonate","Carbonate"])
	amounts.append_array([base_mmol,acid_mmol,btb_mmol,state[8] if state.size()==15 else 0.,state[9] if state.size()==15 else 0.,state[10] if state.size()==15 else 0.])
	return {"title":"Dissolved solutes in vessel","names":names,"amounts":amounts,"basis":"mmol · solute mole % (water excluded)"}
func molecule_snapshots()->Array:
	var records=[molecule_snapshot()]
	if state.size()==15:records.append({"title":"Headspace · partial pressures","names":["Oxygen","Nitrogen","Argon (atomic gas)","Carbon dioxide","Water vapor"],"keys":["Oxygen","Nitrogen","Argon (atomic gas)","Carbon dioxide","Water"],"amounts":[state[6],state[12],state[13],state[7],state[5]],"basis":"kPa · ideal-gas mole share"})
	var form_keys=[
		["Phenol","Phenolate"],["EDTA","EDTA","EDTA","EDTA","EDTA","EDTA"],
		["Acetone","Acetone enol","Acetone enolate"],["Ethyl acetoacetate","Ethyl acetoacetate enol","Ethyl acetoacetate enolate"],
		["Benzaldehyde"],["Glycine cation","Glycine zwitterion","Glycine anion"]]
	if result.is_empty():return records
	for i in infos.size():
		var names=[];var amounts=[]
		for j in infos[i].size()-4:
			names.append(infos[i][4+j]+(" (parent skeleton)" if i==1 else ""))
			amounts.append(totals[i]*result[(257*infos.size()+i)*8+j])
		records.append({"title":infos[i][0]+" · forms","names":names,"keys":form_keys[i],"amounts":amounts,"basis":"mmol · fraction within family"+("; EDTA macrostate: parent skeleton" if i==1 else "")})
	return records

func update_camera():
	var center=Vector3(0.,1.45,0.);camera.position=center+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*distance;camera.look_at(center,Vector3.UP)
func _unhandled_input(event):
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		yaw-=event.relative.x*.009;pitch=clampf(pitch+event.relative.y*.009,.04,1.32);update_camera()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(6.6,distance-.5);update_camera()
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(15.,distance+.5);update_camera()
func _process(_delta):
	if LabShell.compact_layout:
		if hover!=null:hover.hide()
		return
	if hover==null or state.is_empty():return
	if LabShell.molecule_inspector.visible or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):hover.hide();return
	var pos=get_viewport().get_mouse_position();var area=get_viewport().get_visible_rect().size
	if pos.x<342. or pos.x>area.x-318. or pos.y<66.:hover.hide();return
	var origin=camera.project_ray_origin(pos);var ray=camera.project_ray_normal(pos)
	if not (AABB(Vector3(-1.55,.2,-1.55),Vector3(3.1,2.85,3.1)).intersects_ray(origin,ray) is Vector3):hover.hide();return
	if not hover.visible:refresh_hover()
	hover.position_near(pos,area)

func gpu_smoke():
	if not gpu.available:get_tree().quit(2);return
	var sample=PackedFloat32Array()
	for i in ROWS:sample.append(lerpf(2.5,14.,float(i)/257.))
	var cpu:PackedFloat32Array=world.evaluate(sample);var out:PackedFloat32Array=gpu.evaluate(sample)
	var err=0.;var ok=cpu.size()==out.size() and not out.is_empty()
	if ok:
		for i in cpu.size():err=maxf(err,absf(cpu[i]-out[i]))
	LabShell.set_compute_backend(false);var cpu_view=not gpu_enabled
	LabShell.set_compute_backend(true);var gpu_view=gpu_enabled
	buffered.button_pressed=true;ph.value=9.99;family=0;totals[0]=.1;recalculate()
	ok=ok and err<.00002 and cpu_view and gpu_view and absf(result[257*infos.size()*8+1]-.5)<.00001
	print("ORGANIC_GPU_PARITY ",ok," max_error=",err," evaluations=",sample.size()*infos.size())
	get_tree().quit(0 if ok else 2)
func mix_smoke():
	if not gpu.available:get_tree().quit(2);return
	var ok=true;var max_ph=0.;var max_fraction=0.;var max_kpa=0.
	for i in 12:
		var p=PackedFloat32Array([20.+float(i%4)*5.,101. if i%2==0 else 150.,float(i%2),1. if i%4==0 else 0.,7.5,100.+float(i%3)*50.,.02*float(i%3),.03*float(i%4),.001])
		for j in FAMILIES:p.append(.01*float((i+j)%5))
		var a:PackedFloat32Array=world.evaluate_mixture(phs,p);var b:PackedFloat32Array=gpu.evaluate_mixture(phs,p)
		if a.size()!=b.size() or a.is_empty():ok=false;break
		var start=ROWS*infos.size()*8
		max_ph=maxf(max_ph,absf(a[start]-b[start]));max_kpa=maxf(max_kpa,absf(a[start+4]-b[start+4]))
		for j in start:max_fraction=maxf(max_fraction,absf(a[j]-b[j]))
		ok=ok and absf(a[start+2]-b[start+2])<.01
	clear_vessel();family=1;change_solute(1.);family=2;change_solute(1.)
	ok=ok and totals[0]==0. and totals[1]>0. and totals[2]>0.
	refresh_hover();ok=ok and hover.captions.size()>=2
	air.button_pressed=false;recalculate();ok=ok and state[6]==0. and state[7]==0. and absf(state[4]-state[5])<.0001
	var before=state[0];base_mmol+=.05;recalculate();ok=ok and state[0]>before
	ok=ok and max_ph<.0002 and max_fraction<.001 and max_kpa<.002
	print("MIX_PARITY ",ok," ph=",max_ph," fractions=",max_fraction," kPa=",max_kpa," selected=",family," inventory=",totals)
	get_tree().quit(0 if ok else 2)

func preview():
	choose.select(1);family=1;totals[1]=.1;totals[2]=.05;btb_mmol=.001;recalculate()
	await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw
	var p=ProjectSettings.globalize_path("user://chemlab-organic-preview.png");print("ORGANIC_PREVIEW ",p," error=",get_viewport().get_texture().get_image().save_png(p));get_tree().quit(0)
func layout_smoke():
	set_process(false);var ok=true
	for n in [0,1,3,6]:
		totals.fill(0.)
		for i in n:totals[i]=.01
		recalculate();refresh_hover()
		await get_tree().process_frame;await get_tree().process_frame
		hover.position_near(Vector2(1270.,780.),get_viewport().get_visible_rect().size)
		var r=hover.get_rect();ok=ok and r.size.x<=360. and r.size.y<=155. and r.size.y>0.
		print("HOVER_LAYOUT n=",n," rect=",r)
	get_tree().quit(0 if ok else 2)
func _exit_tree():gpu.cleanup()




func molecule_slot_at(point:Vector2)->int:
	if camera==null:return -1
	var hit=AABB(Vector3(-1.55,.2,-1.55),Vector3(3.1,2.85,3.1)).intersects_ray(camera.project_ray_origin(point),camera.project_ray_normal(point))
	return 0 if hit is Vector3 else -1
