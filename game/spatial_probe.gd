extends Node3D
# Shared sampling geometry for any passive, non-invasive virtual strip.
# All samples use solver coordinates; the display is deliberately not a calibrated instrument.
var CELL=.2
var NX=24
var NY=20
var NZ=24
const COUNT=16
const LENGTH=1.56
const SEG=LENGTH/COUNT
var camera:Camera3D
var sampler:Callable
var kind="pH"
var origin=Vector3.ZERO
var home=Vector3.ZERO
var tip=Vector3.ZERO
var circular=true
var radius=2.0
var dragging=false
var drag_vertical=false
var drag_offset=Vector3.ZERO
var last_mouse=Vector2.ZERO
var segments:Array[MeshInstance3D]=[]
var materials:Array[StandardMaterial3D]=[]
var readings:Array[PackedFloat32Array]=[]
var exposure:PackedFloat32Array
var tooltip:PanelContainer
var tooltip_text:Label
var selected_index=-1
func configure(cam:Camera3D,source:Callable,mode:String,base:Vector3,initial:Vector3,round_container:bool=true,r:float=2.,dims:Vector3i=Vector3i(24,20,24),cell_size:float=.2):
	NX=dims.x;NY=dims.y;NZ=dims.z;CELL=cell_size;camera=cam;sampler=source;kind=mode;origin=base;home=initial;circular=round_container;radius=r
	exposure.resize(COUNT);exposure.fill(0.)
	for i in COUNT:
		var m=StandardMaterial3D.new();m.albedo_color=Color("f1e4d4" if kind=="pH" else "ef8e98");m.roughness=.55;m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.render_priority=5
		var mesh=BoxMesh.new();mesh.size=Vector3(.16,SEG+.003,.032)
		var mi=MeshInstance3D.new();mi.mesh=mesh;mi.material_override=m;mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mi);segments.append(mi);materials.append(m);readings.append(PackedFloat32Array())
	var handle=MeshInstance3D.new();var h=BoxMesh.new();h.size=Vector3(.23,.26,.07);handle.mesh=h;var handle_m=StandardMaterial3D.new();handle_m.albedo_color=Color("f0c36c");handle_m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;handle_m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;handle_m.render_priority=5;handle.material_override=handle_m;handle.name="DragHandle";add_child(handle)
	var layer=CanvasLayer.new();layer.layer=12;add_child(layer)
	tooltip=PanelContainer.new();tooltip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style=StyleBoxFlat.new();style.bg_color=Color(.025,.05,.085,.95);style.border_color=Color("5f8298");style.set_border_width_all(1);style.corner_radius_top_left=7;style.corner_radius_top_right=7;style.corner_radius_bottom_left=7;style.corner_radius_bottom_right=7;style.content_margin_left=10;style.content_margin_right=10;style.content_margin_top=8;style.content_margin_bottom=8;tooltip.add_theme_stylebox_override("panel",style)
	layer.add_child(tooltip);tooltip_text=Label.new();tooltip_text.mouse_filter=Control.MOUSE_FILTER_IGNORE;tooltip_text.add_theme_font_size_override("font_size",13);tooltip.add_child(tooltip_text);tooltip.visible=false
	reset()
func reset():
	tip=home;exposure.fill(0.);dragging=false;selected_index=-1
	for i in COUNT:readings[i]=PackedFloat32Array()
	place_geometry()
func place_geometry():
	var p=tip-origin
	if circular:
		var v=Vector2(p.x,p.z);var cap=maxf(.1,radius-.14)
		if v.length()>cap:v=v.normalized()*cap;p.x=v.x;p.z=v.y
	else:p.x=clampf(p.x,-NX*CELL*.5+.15,NX*CELL*.5-.15);p.z=clampf(p.z,-NZ*CELL*.5+.15,NZ*CELL*.5-.15)
	p.y=clampf(p.y,.06,NY*CELL-LENGTH-.22 if kind!="pH" else NY*CELL+.35)
	tip=origin+p
	for i in COUNT:segments[i].position=tip+Vector3.UP*(float(i)+.5)*SEG
	get_node("DragHandle").position=tip+Vector3.UP*(LENGTH+.12)
func sample_index(i:int)->PackedFloat32Array:
	var p=segments[i].position-origin
	var x=floori(p.x/CELL+NX*.5);var y=floori(p.y/CELL);var z=floori(p.z/CELL+NZ*.5)
	if x<0 or x>=NX or y<0 or y>=NY or z<0 or z>=NZ:return PackedFloat32Array()
	return sampler.call(x,y,z)
func ph_color(ph:float)->Color:
	if ph<2.:return Color(.82,.06,.08).lerp(Color(1.,.36,.07),clampf(ph/2.,0.,1.))
	if ph<4.:return Color(1.,.36,.07).lerp(Color(.96,.89,.13),(ph-2.)/2.)
	if ph<7.:return Color(.96,.89,.13).lerp(Color(.13,.74,.42),(ph-4.)/3.)
	return Color(.13,.74,.42).lerp(Color(.22,.36,.95),clampf((ph-7.)/7.,0.,1.))
func refresh_samples(sim_dt:float):
	if not sampler.is_valid():return
	for i in COUNT:
		var reading=sample_index(i);readings[i]=reading
		if kind=="pH":
			materials[i].albedo_color=ph_color(reading[0]) if reading.size()>=3 else Color("f1e4d4")
		else:
			# Qualitative wet litmus response only; arbitrary display time,
			# not a quantitative ammonia sensor or exposure calibration.
			if reading.size()>=2 and reading[0]>0.:exposure[i]=clampf(exposure[i]+maxf(0.,sim_dt)*clampf(reading[0]/5.,0.,1.)*.65,0.,1.)
			materials[i].albedo_color=Color("e96573").lerp(Color("475fe6"),exposure[i])
	update_hover(get_viewport().get_mouse_position())
func best_index(pos:Vector2)->int:
	if camera==null:return -1
	var idx=-1;var dist=22.
	for i in COUNT:
		if camera.is_position_behind(segments[i].position):continue
		var delta=camera.unproject_position(segments[i].position).distance_to(pos)
		if delta<dist:idx=i;dist=delta
	return idx
func near_handle(pos:Vector2)->bool:
	return not camera.is_position_behind(get_node("DragHandle").position) and camera.unproject_position(get_node("DragHandle").position).distance_to(pos)<27.
func reading_text(i:int)->String:
	if i<0 or i>=COUNT:return "Drag the strip or yellow handle to position it."
	var r=readings[i]
	if r.is_empty():return "Point %d  |  %s"%[i+1,"not in liquid" if kind=="pH" else "outside chamber"]
	if kind=="pH":
		var result="Point %d\nStrip ~pH %.0f  |  model %.3f\nTemperature %.3f C\nConcentration %.5f M"%[i+1,roundf(r[0]),r[0],r[1],r[2]]
		if r.size()>=4:result+="\nBTB base form %.1f%%"%(100.*r[3])
		return result
	return "Point %d\nNH3: %.4f ppm (virtual)\nTemperature %.1f C\nLitmus: %s"%[i+1,r[0],r[1],"blue response" if exposure[i]>.5 else "red / developing"]
func summary()->String:
	var i=selected_index
	if i<0:
		for j in COUNT:
			if not readings[j].is_empty():i=j;break
	return reading_text(i)
func update_hover(pos:Vector2):
	var index=best_index(pos);selected_index=index
	if index<0 and not near_handle(pos):tooltip.visible=false;return
	tooltip_text.text=reading_text(index);tooltip.visible=true
	var viewport_size=get_viewport().get_visible_rect().size
	tooltip.position=Vector2(clampf(pos.x+14.,0.,viewport_size.x-250.),clampf(pos.y+12.,0.,viewport_size.y-108.))
func plane_hit(pos:Vector2,height:float):
	return Plane(Vector3.UP,height).intersects_ray(camera.project_ray_origin(pos),camera.project_ray_normal(pos))
func consume_input(event:InputEvent)->bool:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and dragging:dragging=false;return true
		var hit=best_index(event.position)>=0 or near_handle(event.position)
		if event.pressed and hit:
			if event.button_index==MOUSE_BUTTON_WHEEL_UP or event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
				tip.y+=.15 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -.15;place_geometry();return true
			if event.button_index==MOUSE_BUTTON_LEFT:
				dragging=true;drag_vertical=event.shift_pressed;last_mouse=event.position
				var p=plane_hit(event.position,tip.y);drag_offset=tip-p if p is Vector3 else Vector3.ZERO
				return true
	if event is InputEventMouseMotion and dragging:
		if drag_vertical or event.shift_pressed:tip.y-=event.relative.y*.018
		else:
			var p=plane_hit(event.position,tip.y)
			if p is Vector3:tip=Vector3(p.x+drag_offset.x,tip.y,p.z+drag_offset.z)
		last_mouse=event.position;place_geometry();return true
	return false

func _input(event):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:dragging=false
