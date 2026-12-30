extends Node3D
## A small, reusable magnetic hotplate. The model tracks UI setpoints only;
## all heating/mixing is still calculated by SandboxWorld. The physical knobs
## and buttons are mesh objects. A single tiny panel texture is redrawn only
## when the state changes, rather than a live screen-space widget.
const ASSETS=preload("res://lab_assets.gd")
const PAPER=preload("res://lab_bench_paper.gd")
const FINISH=preload("res://lab_hotplate_finish.gd")
const PT_RENDER_STATE=preload("res://lab_pt_atlas.gd")
const PT_PANEL=preload("res://shaders/lab_bench_panel_pt.gdshader")
const HEAT_BUTTON=0
const TEMP_SLIDER=1
const STIR_BUTTON=2
const STIR_SLIDER=3
const FACE_BLANK=4
const FACE_Y=.184
# The glass floor is y=.160 in the vessel profile. Do not bury it in
# the opaque heater; even a tiny real seating gap is optically unambiguous.
const PLATE_TOP=.1575
const PLATE_HEIGHT=.045
const RIM_TOP=.153
const RIM_HEIGHT=.058
const W=360.
const H=126.
var face_width=2.18
var face_depth=.68
var face_z=1.30
var radius=.92
var heat_on=false
var stir_on=false
var setpoint=25.
var temp_max=200.
var stir_setting=.60
var surface_plate:MeshInstance3D
var control_face:MeshInstance3D
var base_mesh:MeshInstance3D
var heat_button:MeshInstance3D
var stir_button:MeshInstance3D
var heat_knob:MeshInstance3D
var stir_knob:MeshInstance3D
var heat_light:StandardMaterial3D
var stir_light:StandardMaterial3D
var display:SubViewport
var artwork:Control
var face:Sprite3D
var built=false

class FaceArtwork extends Control:
	const DIGITS=[63,6,91,79,102,109,125,7,127,111]
	var value=25.
	var active=false
	var stirring=false
	func _draw():
		draw_rect(Rect2(0,0,360,126),Color("63777d"))
		draw_rect(Rect2(3,3,354,120),Color("4e646c"),false,2.)
		for i in 23:
			var x=float((i*71+13)%350)+5.;var y=float((i*43+29)%118)+4.
			draw_line(Vector2(x,y),Vector2(minf(x+3.+float(i%7),356.),y+.8),Color(.82,.86,.80,.17),1.)
		draw_rect(Rect2(1,1,358,124),Color("a7a89d"),false,1.)
		var font=PAPER.handwriting()
		sticker(Rect2(5,2,70,23),"HEAT",font)
		sticker(Rect2(89,2,92,23),"SET C",font)
		sticker(Rect2(188,2,65,23),"STIR",font)
		sticker(Rect2(261,2,93,23),"SPEED",font)
		# A deliberately simple old-style segmented display: setpoint, not a
		# measured temperature. Dim digits remain readable while power is off.
		draw_rect(Rect2(85,30,92,47),Color("101c1b"))
		draw_rect(Rect2(85,30,92,47),Color("83949a"),false,2.)
		var text=display_text(value)
		var scale_digit=.70
		var width=(text.length()-1)*21.+6.
		var digit_x=131.-width*.5
		for ch in text:
			if ch==".":
				draw_rect(Rect2(digit_x+1.,62.,4.,4.),Color("82efbc") if active else Color("6caa91"));digit_x+=6.
			else:
				digit(Vector2(digit_x,39.),int(ch),active,scale_digit);digit_x+=21.

		for i in 2:
			var x=12+i*184
			draw_rect(Rect2(x,96,60,21),Color("253139"))
			draw_string(ThemeDB.fallback_font,Vector2(x+8,111),"ON" if (active if i==0 else stirring) else "OFF",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("acdfb6") if (active if i==0 else stirring) else Color("b0b8b9"))
		for x in [88,264]:
			draw_line(Vector2(x,118),Vector2(x,122),Color("a5adb0"),2.)
			draw_line(Vector2(x+82,118),Vector2(x+82,122),Color("a5adb0"),2.)
			for k in range(1,5):draw_line(Vector2(x+k*16,119),Vector2(x+k*16,122),Color("a5adb0"),1.)
	func sticker(r:Rect2,title:String,font:Font):
		var l=r.position;var rr=r.end
		draw_colored_polygon(PackedVector2Array([l+Vector2(1,2),Vector2(rr.x-1,l.y),rr-Vector2(2,2),Vector2(l.x+2,rr.y-1),Vector2(l.x+5,rr.y-5)]),Color("eee5ce"))
		draw_rect(Rect2(l+Vector2(0,5),Vector2(7,r.size.y-7)),Color(.80,.73,.53,.78))
		draw_rect(Rect2(Vector2(rr.x-8,l.y+3),Vector2(9,r.size.y-7)),Color(.80,.73,.53,.78))
		draw_string(font,l+Vector2(13,17),title,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("2d3f48"))
	static func display_text(v:float)->String:
		var tenths=roundi(v*10.)
		return "%d.%d"%[tenths/10,tenths%10]
	func digit(origin:Vector2,n:int,on:bool,s:float=1.):
		var segs=[Rect2(4,0,18,4),Rect2(21,4,4,13),Rect2(21,21,4,13),Rect2(4,34,18,4),Rect2(0,21,4,13),Rect2(0,4,4,13),Rect2(4,17,18,4)]
		for i in 7:
			var r:Rect2=segs[i];r.position=r.position*s+origin;r.size*=s
			var c=Color("82efbc") if on else Color("6caa91")
			if not DIGITS[n]&(1<<i):c=Color("203a34")
			draw_rect(r,c)

func build(r:float):
	if built:return
	built=true;radius=r
	face_width=maxf(1.92,r*2.35)
	face_z=r+.38
	var body=FINISH.material("enamel",Color("748a92"),.55,.10)
	if PT_RENDER_STATE.active():body=material(Color("748a92"),.48)
	var steel=FINISH.material("enamel",Color("b8b9b2"),1.1,.55)
	var rubber=material(Color("172027"),.66)
	var knob=FINISH.material("enamel",Color("c4ccca"),2.,.30)
	if PT_RENDER_STATE.active():knob=material(Color("c4ccca"),.42)
	base_mesh=box(Vector3(face_width,.18,r*2.+face_depth+.16),Vector3(0,.04,.5*(face_z+face_depth*.5-r)),body)
	# Cast metal rim, ceramic top, inset side panels and rubber anti-slip feet.
	var edge=FINISH.material("enamel",Color("a4aaab"),1.,.62)
	var ceramic=FINISH.material("ceramic",Color("eee5ce"),.5/maxf(r,.1),.01)
	var vent=material(Color("20272a"),.72)
	var depth=r*2.+face_depth+.16;var center=.5*(face_z+face_depth*.5-r)
	box(Vector3(face_width*.985,.025,depth*.988),Vector3(0,.129,center),edge)
	mesh(ASSETS.cylinder(r*.99,RIM_HEIGHT,48),Vector3(0,RIM_TOP-RIM_HEIGHT*.5,0),edge)
	surface_plate=mesh(ASSETS.cylinder(r*.95,PLATE_HEIGHT,48),Vector3(0,PLATE_TOP-PLATE_HEIGHT*.5,0),ceramic)
	for sx in [-1.,1.]:
		for zz in [-r*.69,face_z+.19]:
			mesh(ASSETS.cylinder(.105,.048,16),Vector3(sx*face_width*.40,-.054,zz),rubber)
		for k in 6:
			box(Vector3(.010,.033,.075),Vector3(sx*(face_width*.5+.002),.044,-r*.55+k*.12),vent)
		for zz in [-r*.78,face_z+.27]:
			mesh(ASSETS.cylinder(.023,.011,12),Vector3(sx*face_width*.44,.149,zz),edge)
	control_face=box(Vector3(face_width,.052,face_depth),Vector3(0,FACE_Y-.028,face_z),body)
	# Top surface front ledge, with a genuine panel face oriented along the bench.
	display=SubViewport.new();display.size=Vector2i(int(W),int(H));display.transparent_bg=false;display.render_target_update_mode=SubViewport.UPDATE_ONCE;add_child(display)
	artwork=FaceArtwork.new();artwork.size=Vector2(W,H);display.add_child(artwork)
	# A physical chamfered bezel around the printed control panel.
	for x in [-1.,1.]:
		box(Vector3(.026,.015,face_depth*.99),Vector3(x*(face_width*.5-.013),FACE_Y+.003,face_z),steel)
	face=Sprite3D.new();face.texture=display.get_texture();face.billboard=BaseMaterial3D.BILLBOARD_DISABLED;face.pixel_size=face_width/W;face.scale.y=face_depth/(H*face.pixel_size);face.rotation.x=-PI*.5;face.position=Vector3(0,FACE_Y,face_z);face.alpha_cut=SpriteBase3D.ALPHA_CUT_DISCARD
	if PT_RENDER_STATE.active():
		var panel=ShaderMaterial.new();panel.shader=PT_PANEL;panel.set_shader_parameter("face_tex",display.get_texture());face.material_override=panel
	add_child(face)
	heat_light=material(Color("79383a"),.27);heat_light.emission_enabled=true;heat_light.emission=Color("ff241a");heat_light.emission_energy_multiplier=0.
	stir_light=material(Color("7bab83"),.34);stir_light.emission_enabled=true;stir_light.emission=Color("80efa9");stir_light.emission_energy_multiplier=0.
	for pt in [Vector2(42,65),Vector2(222,65)]:
		mesh(ASSETS.cylinder(.151,.020,32),pixel_to_local(pt,.013),steel)
		mesh(ASSETS.cylinder(.137,.031,24),pixel_to_local(pt,.020),rubber)
	heat_button=mesh(ASSETS.cylinder(.12,.06,24),pixel_to_local(Vector2(42,65),.044),heat_light)
	stir_button=mesh(ASSETS.cylinder(.12,.06,18),pixel_to_local(Vector2(222,65),.044),stir_light)
	for left in [88.,264.]:
		box(Vector3(82.*face_width/W,.020,.034),pixel_to_local(Vector2(left+41.,103.),.014),rubber)
	heat_knob=box(Vector3(.11,.055,.10),pixel_to_local(Vector2(110,103),.042),knob)
	stir_knob=box(Vector3(.11,.055,.10),pixel_to_local(Vector2(310,103),.042),knob)
	update_visuals()

func material(c:Color,rough:float)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func mesh(g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var o=MeshInstance3D.new();o.mesh=g;o.position=p;o.material_override=m;add_child(o);return o
func box(sz:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	return mesh(ASSETS.rounded_box(sz),p,m)
func pixel_to_local(pt:Vector2,up:float=0.)->Vector3:
	return Vector3((pt.x/W-.5)*face_width,FACE_Y+up,face_z+(pt.y/H-.5)*face_depth)
func ray_point(camera:Camera3D,screen:Vector2)->Vector3:
	var o=to_local(camera.project_ray_origin(screen))
	var d=global_basis.inverse()*camera.project_ray_normal(screen)
	if absf(d.y)<.00001:return Vector3(INF,INF,INF)
	var dist=(FACE_Y-o.y)/d.y
	if dist<=0.:return Vector3(INF,INF,INF)
	var p=o+d*dist
	return Vector3((p.x/face_width+.5)*W,(p.z-face_z)/face_depth*H+H*.5,dist)
# Exact hit regions are disjoint, including the labels for buttons and
# the whole slider tracks. Touch gets additional projected padding only
# within the top face, so the lower body is still a movable grab surface.
func hit(camera:Camera3D,screen:Vector2,touch=false)->Vector2:
	if not is_visible_in_tree() or not built:return Vector2(-1,INF)
	var p=ray_point(camera,screen)
	if not is_finite(p.z):return Vector2(-1,INF)
	var pt=Vector2(p.x,p.y)
	if not Rect2(0,0,W,H).has_point(pt):return Vector2(-1,INF)
	if pt.y<20.:return Vector2(FACE_BLANK,p.z)
	var regions=[Rect2(0,20,78,106),Rect2(78,72,108,54),Rect2(186,20,74,106),Rect2(260,72,100,54)]
	for i in regions.size():
		if regions[i].has_point(pt):return Vector2(i,p.z)
	# Only accept the nearest region, with a small ambiguity dead zone.
	var best=INF;var second=INF;var candidate=-1
	for i in regions.size():
		var r:Rect2=regions[i]
		var nearest=pt.clamp(r.position,r.end)
		var projected=camera.unproject_position(to_global(pixel_to_local(nearest)))
		var distance=screen.distance_to(projected)
		if distance<best:second=best;best=distance;candidate=i
		elif distance<second:second=distance
	if best<=(10. if touch else 3.) and second-best>2.:return Vector2(candidate,p.z)
	return Vector2(FACE_BLANK,p.z)
func slider_value(kind:int,camera:Camera3D,screen:Vector2)->float:
	var p=ray_point(camera,screen)
	if not is_finite(p.x):return setpoint if kind==TEMP_SLIDER else stir_setting
	var t=clampf((p.x-(88. if kind==TEMP_SLIDER else 264.))/82.,0.,1.)
	return snappedf(temp_max*t,.1) if kind==TEMP_SLIDER else maxf(.05,snappedf(t,.05))
func sync_state(heat:bool,target:float,stir:float):
	var old=[heat_on,stir_on,setpoint,stir_setting]
	heat_on=heat;stir_on=stir>0.
	setpoint=clampf(target,0.,temp_max)
	if stir_on:stir_setting=clampf(stir,.05,1.)
	if old!=[heat_on,stir_on,setpoint,stir_setting]:update_visuals()
func update_visuals():
	if not built:return
	heat_button.position.y=FACE_Y+(.027 if heat_on else .044)
	stir_button.position.y=FACE_Y+(.027 if stir_on else .044)
	heat_light.albedo_color=Color("f13d2e") if heat_on else Color("79383a")
	heat_light.emission_energy_multiplier=(.40 if PT_RENDER_STATE.active() else 1.65) if heat_on else 0.
	stir_light.emission_energy_multiplier=(.28 if PT_RENDER_STATE.active() else .7) if stir_on else 0.
	heat_knob.position=pixel_to_local(Vector2(88.+82.*setpoint/temp_max,103.),.042)
	stir_knob.position=pixel_to_local(Vector2(264.+82.*stir_setting,103.),.042)
	artwork.value=setpoint;artwork.active=heat_on;artwork.stirring=stir_on;artwork.queue_redraw()
	display.render_target_update_mode=SubViewport.UPDATE_ONCE
	if is_instance_valid(face):face.set_meta("rt_revision",int(face.get_meta("rt_revision",0))+1)
