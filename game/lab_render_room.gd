extends Node3D
## Static render-only laboratory. Its meshes never enter vessel picking,
## placement, volume or flow calculations.
const VIS=preload("res://lab_visuals.gd")
const AUTHORED=preload("res://lab_authored_materials.gd")
const PT_ATLAS=preload("res://lab_pt_atlas.gd")
const GLASS_PT=preload("res://shaders/lab_glass_pt.gdshader")
const LIQUID_PT=preload("res://shaders/sandbox_liquid_pt.gdshader")
const GLASS_DESKTOP=preload("res://shaders/lab_glass_refractive.gdshader")
const GLASS_HYBRID=preload("res://shaders/lab_glass_hybrid.gdshader")
const GLASS_MOBILE=preload("res://shaders/lab_glass_mobile.gdshader")
const TILE_SHADER=preload("res://shaders/lab_wall_tile.gdshader")
const ROOM_FINISH=preload("res://shaders/lab_room_finish.gdshader")
const OPTICAL=preload("res://lab_optical_profiles.gd")
const HYBRID_LIQUID=preload("res://shaders/sandbox_liquid_hybrid.gdshader")
const STATIC_LIQUID=preload("res://shaders/sandbox_liquid.gdshader")
const BENCH_SHADER=preload("res://shaders/lab_bench_surface.gdshader")
const ASSETS=preload("res://lab_assets.gd")
const EPOXY_ALBEDO=preload("res://assets/lab_render/epoxy_albedo.png")
const EPOXY_NORMAL=preload("res://assets/lab_render/epoxy_normal.png")
const EPOXY_ROUGH=preload("res://assets/lab_render/epoxy_roughness.png")
const RUBBER=preload("res://assets/lab_render/rubber_albedo.png")
const LABELS=[preload("res://assets/lab_render/label_stock.png"),preload("res://assets/lab_render/label_buffer.png"),preload("res://assets/lab_render/label_water.png"),preload("res://assets/lab_render/label_sample.png")]
const LABWARE=preload("res://labware_models.gd")
const GEOM=preload("res://vessel_geometry.gd")
const ROOM_LAYER=512
const WEB_TRANSMISSION=preload("res://lab_web_optical_shadows.gd")
const DESK_LAMP=preload("res://lab_desk_lamp.gd")
const NEON_SIGN=preload("res://lab_neon_sign.gd")
const DAYLIGHT=preload("res://lab_fluorescent_daylight.gd")
var desk_lamp:Node3D
var daylight_lamp:Node3D
var rear:Node3D
var side:Node3D
var right_wall:Node3D
var front_wall:Node3D
var ceiling:Node3D
var forward_quality=false
var room_environment:Environment
var optical_projection:Node3D
var native_pt_saved:Dictionary={}
static var _hybrid_preference=-1
static var _palette:Dictionary={}
static var _finish_normals:Dictionary={}

static func desktop_quality()->bool:
	return RenderingServer.get_current_rendering_method()=="forward_plus" and not OS.has_feature("web") and not OS.has_feature("mobile")

static func hybrid_optics()->bool:
	if desktop_quality():return false
	# Public web rendering always uses the enhanced optics path. The native
	# command-line benchmark may still exercise the previous path internally.
	if OS.has_feature("web"):return LabShell.web_quality>0 or LabShell.web_reflection_override>0
	if _hybrid_preference<0:_hybrid_preference=0 if "--web-optics-lite" in OS.get_cmdline_user_args() else 1
	return _hybrid_preference==1

static func change_optics_quality(scene:Node,on:bool):
	# Preserve the actual material instances and their solver-bound properties.
	# Switching does not reset chemical state or replace scene geometry.
	_hybrid_preference=1 if on else 0
	if not is_instance_valid(scene):return
	var seen:Dictionary={}
	for mesh:Node in scene.find_children("*","MeshInstance3D",true,false):
		var m=mesh.material_override
		if not m is ShaderMaterial or not is_instance_valid(m.shader) or seen.has(m.get_instance_id()):continue
		seen[m.get_instance_id()]=true
		if bool(m.get_meta("web_nested_core",false)):continue
		var source:Shader=m.shader;var destination:Shader
		if source==GLASS_MOBILE or source==GLASS_HYBRID:destination=GLASS_HYBRID if on else GLASS_MOBILE
		elif source==STATIC_LIQUID or source==HYBRID_LIQUID:destination=HYBRID_LIQUID if on else STATIC_LIQUID
		if destination==null or source==destination:continue
		var values:Dictionary={}
		for uniform in source.get_shader_uniform_list():
			var key=uniform["name"];values[key]=m.get_shader_parameter(key)
		m.shader=destination
		for uniform in destination.get_shader_uniform_list():
			var key=uniform["name"]
			if values.has(key) and values[key]!=null:m.set_shader_parameter(key,values[key])
		if destination==GLASS_HYBRID and not bool(m.get_meta("rt_tube",false)):
			m.set_shader_parameter("refraction_strength",.016 if float(m.get_shader_parameter("face_alpha"))>.07 else .045)
	var room=scene.get_node_or_null("Laboratory room")
	if is_instance_valid(room):room.apply_optics_lighting()
	print("LAB_OPTICS_QUALITY ", "enhanced" if on else "lite")

static func optical_liquid_shader()->Shader:
	if PT_ATLAS.active():return LIQUID_PT
	return HYBRID_LIQUID if hybrid_optics() else STATIC_LIQUID

static func glass(tint:Color=Color(.96,.98,1.,.04),edge:float=.46)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=GLASS_PT if PT_ATLAS.active() else (GLASS_DESKTOP if desktop_quality() else (GLASS_HYBRID if hybrid_optics() else GLASS_MOBILE))
	m.render_priority=3
	m.set_shader_parameter("glass_tint",Vector3(tint.r,tint.g,tint.b))
	m.set_shader_parameter("face_alpha",tint.a)
	m.set_shader_parameter("edge_alpha",edge)
	m.set_shader_parameter("glass_seed",float(m.get_instance_id()%997)*.017)
	m.set_shader_parameter("optical_glass_tint",Color(.985,.995,1.,.035))
	m.set_shader_parameter("ior",1.47);m.set_shader_parameter("glass_roughness",.045)
	if PT_ATLAS.active() and (PT_ATLAS.installed_desktop() or "--pt-glass-v2" in OS.get_cmdline_user_args()):m.set_shader_parameter("refined_dielectric",true);m.set_shader_parameter("ior",1.473)
	m.set_shader_parameter("refraction_strength",.016 if tint.a>.07 else .045 if hybrid_optics() else .028)
	return m

static func finish_normal(brushed:bool)->Texture2D:
	var key="brushed" if brushed else "enamel"
	if _finish_normals.has(key):return _finish_normals[key]
	var image=Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var a=TAU*float(x)/64.;var b=TAU*float(y)/64.
			var dx=.05*sin(a*7.+b*2.)+.025*sin(a*13.-b*3.)
			var dy=.09*cos(b*15.+sin(a*2.)) if brushed else .045*cos(a*8.+b*9.)
			var n=Vector3(dx,dy,1.).normalized()
			image.set_pixel(x,y,Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,1.))
	image.generate_mipmaps(true)
	var texture=ImageTexture.create_from_image(image);_finish_normals[key]=texture
	return texture

static func metal(tint:Color=Color("#b9c3c6"),roughness:float=.30)->StandardMaterial3D:
	var key="metal:"+tint.to_html()+":"+str(roughness)
	if _palette.has(key):return _palette[key]
	var m=StandardMaterial3D.new()
	m.albedo_color=tint;m.roughness=roughness;m.metallic=.86
	m.normal_enabled=true;m.normal_texture=finish_normal(true);m.normal_scale=.35;m.uv1_scale=Vector3(3.,3.,3.);m.set_meta("rt_finish","brushed");AUTHORED.apply_standard(m,"brushed_metal",2.0,.35)
	_palette[key]=m
	return m

static func solid(tint:Color,roughness:float=.62)->StandardMaterial3D:
	var key="solid:"+tint.to_html()+":"+str(roughness)
	if _palette.has(key):return _palette[key]
	var m=StandardMaterial3D.new()
	m.albedo_color=tint;m.roughness=roughness
	m.normal_enabled=true;m.normal_texture=finish_normal(false);m.normal_scale=.25;m.uv1_scale=Vector3(2.,2.,2.);m.set_meta("rt_finish","enamel")
	_palette[key]=m
	return m

static func _emit(tint:Color,energy:float=.5)->StandardMaterial3D:
	var key="emit:"+tint.to_html()+":"+str(energy)
	if _palette.has(key):return _palette[key]
	var m=StandardMaterial3D.new()
	m.albedo_color=tint;m.roughness=.32
	m.emission_enabled=true;m.emission=tint;m.emission_energy_multiplier=energy
	_palette[key]=m
	return m

static func _bench_material()->ShaderMaterial:
	if _palette.has("epoxy-procedural"):return _palette["epoxy-procedural"]
	var m=ShaderMaterial.new();m.shader=BENCH_SHADER;m.set_shader_parameter("bench_color",Vector3(.26,.32,.34));m.set_meta("rt_bench",true);AUTHORED.apply_shader(m,"bench_epoxy",.82,.28)
	_palette["epoxy-procedural"]=m
	return m

func _mesh(parent:Node3D,mesh:Mesh,pos:Vector3,material:Material)->MeshInstance3D:
	var item=MeshInstance3D.new()
	item.mesh=mesh
	item.position=pos
	item.material_override=material
	# Camera sees both layer 1 and the static-scene layer; the optional
	# one-shot reflection probe sees only the static room.
	item.layers=1|ROOM_LAYER
	parent.add_child(item)
	return item

func _box(parent:Node3D,sz:Vector3,pos:Vector3,mat:Material)->MeshInstance3D:
	return _mesh(parent,ASSETS.rounded_box(sz),pos,mat)

func _cyl(parent:Node3D,r0:float,r1:float,h:float,pos:Vector3,mat:Material)->MeshInstance3D:
	var m=LABWARE.rounded_cylinder(r0,r1,h,48 if forward_quality else 24)
	return _mesh(parent,m,pos,mat)

func _plane(parent:Node3D,sz:Vector2,pos:Vector3,rot:Vector3,mat:Material)->MeshInstance3D:
	var m=PlaneMesh.new();m.size=sz
	var o=_mesh(parent,m,pos,mat);o.rotation_degrees=rot
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o

func _label_material(i:int)->StandardMaterial3D:
	var key="stocklabel:"+str(i)
	if _palette.has(key):return _palette[key]
	var m=StandardMaterial3D.new();m.albedo_color=Color.WHITE;m.roughness=.83;m.albedo_texture=LABELS[i%LABELS.size()]
	_palette[key]=m;return m

func _stock_label(parent:Node3D,p:Vector3,r:float,h:float,mat:Material):
	# A curved paper label follows the actual bottle instead of floating as a box.
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a=lerpf(-1.05,1.05,float(i)/16.);var b=lerpf(-1.05,1.05,float(i+1)/16.)
		var n0=Vector3(sin(a),0,cos(a));var n1=Vector3(sin(b),0,cos(b))
		var va=n0*r-Vector3.UP*h*.5;var vb=n1*r-Vector3.UP*h*.5;var vc=va+Vector3.UP*h;var vd=vb+Vector3.UP*h
		for v in [[va,n0,Vector2(float(i)/16.,1.)],[vc,n0,Vector2(float(i)/16.,0.)],[vb,n1,Vector2(float(i+1)/16.,1.)],[vb,n1,Vector2(float(i+1)/16.,1.)],[vc,n0,Vector2(float(i)/16.,0.)],[vd,n1,Vector2(float(i+1)/16.,0.)]]:
			st.set_normal(v[1]);st.set_uv(v[2]);st.add_vertex(v[0])
	_mesh(parent,st.commit(),p,mat)

static func _finish(tint:Color,kind:float,rough:float)->ShaderMaterial:
	var key="room-finish:"+tint.to_html()+":"+str(kind)+":"+str(rough)
	if _palette.has(key):return _palette[key]
	var m=ShaderMaterial.new();m.shader=ROOM_FINISH;m.set_shader_parameter("finish_color",Vector3(tint.r,tint.g,tint.b));m.set_shader_parameter("finish_kind",kind);m.set_shader_parameter("finish_roughness",rough);_palette[key]=m;return m

static func _decor_liquid(c:Color)->ShaderMaterial:
	# A static dyed optical medium; decorative only, not a simulation vessel.
	var m=ShaderMaterial.new();m.shader=optical_liquid_shader();m.render_priority=1;m.set_shader_parameter("base_tint",c);m.set_shader_parameter("optical_tint",OPTICAL.transmission_tint(c,true));m.set_shader_parameter("liquid_ior",1.333);m.set_shader_parameter("volume_scattering",.035);m.set_shader_parameter("field_active",false);m.set_meta("rt_decor_liquid",true);return m

func _screw_cap(parent:Node3D,p:Vector3,r:float,h:float,mat:Material):
	var profile=PackedVector2Array([Vector2(-h*.5,r*.86),Vector2(-h*.46,r*.96),Vector2(-h*.35,r),Vector2(h*.38,r),Vector2(h*.47,r*.95),Vector2(h*.5,r*.85)])
	_mesh(parent,GEOM.lathe_static(profile,true,true),p,mat)
	# A compact silhouette of the fluted closure; thin horizontal seams are
	# real geometry and visible to both the raster and ray-traced renderer.
	for i in 12:
		var a=TAU*float(i)/12.;var n=Vector3(sin(a),0,cos(a))
		var rib=_box(parent,Vector3(r*.09,h*.67,r*.055),p+n*r*.975,mat);rib.rotation.y=a

func _beaker_prop(parent:Node3D,p:Vector3,sz:float,dyed:Color,fill:float,label:Material,cap:Material,shape:int=0):
	# A continuous two-wall glass bottle with rounded shoulder and thick foot.
	# Body, meniscus and closure are separate physical meshes, not an overlay.
	var h=sz*(1.25 if shape==1 else 1.02);var r=sz*(.28 if shape==1 else .32);var neck=r*(.52 if shape==1 else .47);var wall=maxf(.008,r*.062)
	var controls=PackedVector2Array([Vector2(h*.035,r*.83),Vector2(h*.06,r*.93),Vector2(h*.13,r),Vector2(h*.52,r),Vector2(h*.64,r*.95),Vector2(h*.77,neck*1.18),Vector2(h*.87,neck),Vector2(h*.94,neck),Vector2(h,neck*1.10)])
	var outside=LABWARE.smooth_curve(controls,.04);var inside=PackedVector2Array([Vector2(h*.080,maxf(.01,GEOM.radius_at(outside,h*.08)-wall))])
	for v in outside:
		if v.x>inside[0].x+.002 and v.x<h-.002:inside.append(Vector2(v.x,maxf(.01,v.y-wall)))
	inside.append(Vector2(h,maxf(.01,outside[-1].y-wall)))
	var shell=PackedVector2Array([Vector2(outside[0].x,.001)]);shell.append_array(outside)
	for i in range(inside.size()-1,-1,-1):shell.append(inside[i])
	shell.append(Vector2(inside[0].x,.001))
	var body=glass(Color(.95,.985,.98,.065),.60);body.set_meta("rt_decor_glass",true);body.set_shader_parameter("optical_glass_tint",Color(.95,.985,.98,.065))
	_mesh(parent,LABWARE.lathe_path(shell,32),p,body)
	var low=inside[0].x+.003;var level=lerpf(low,h*.59,clampf(fill,.15,1.));var radius=GEOM.radius_at(inside,level)-.004
	var medium=PackedVector2Array([Vector2(low,.001)])
	for v in GEOM.interval(inside,low,level):medium.append(Vector2(v.x,maxf(.001,v.y-.004)))
	medium.append(Vector2(level+.005,radius*.96));medium.append(Vector2(level-.012,radius*.82));medium.append(Vector2(level-.016,.001))
	var medium_mat=_decor_liquid(dyed);medium_mat.set_shader_parameter("fill_bottom",low);medium_mat.set_shader_parameter("fill_top",level);medium_mat.set_shader_parameter("top_radius",radius);medium_mat.set_shader_parameter("extent",sz*1.5)
	body.set_shader_parameter("liquid_level",parent.global_position.y+p.y+level)
	_mesh(parent,LABWARE.lathe_path(medium,32),p,medium_mat)
	_screw_cap(parent,p+Vector3.UP*(h+.048*sz),neck*1.16,.10*sz,cap)
	_stock_label(parent,p+Vector3.UP*(h*.36),r+.006,h*.20,label)

# Tiny geometric capitals as paths rather than SVG text (fonts not guaranteed
# in Web SVG rasterizers). Composed at the label/print scale.
static func _engraved_title(title:String,ink:String,scale:float=2.3)->String:
	var letters={"A":"M0 6L2 0L4 6M1 4H3","B":"M0 6V0H3L4 1V2L3 3H0M3 3L4 4V5L3 6H0","C":"M4 0H1L0 1V5L1 6H4","E":"M4 0H0V6H4M0 3H3","F":"M4 0H0V6M0 3H3","G":"M4 0H1L0 1V5L1 6H4V3H2","H":"M0 0V6M4 0V6M0 3H4","I":"M0 0H4M2 0V6M0 6H4","L":"M0 0V6H4","M":"M0 6V0L2 3L4 0V6","N":"M0 6V0L4 6V0","O":"M1 0H3L4 1V5L3 6H1L0 5V1Z","P":"M0 6V0H3L4 1V2L3 3H0","R":"M0 6V0H3L4 1V2L3 3H0M2 3L4 6","S":"M4 0H1L0 1V2L1 3H3L4 4V5L3 6H0","T":"M0 0H4M2 0V6","&":"M4 6L0 1L1 0H3L4 1L1 4L0 5L1 6H3L4 4"}
	var result='<g stroke="#'+ink+'" fill="none" stroke-width=".66" stroke-linecap="round" stroke-linejoin="round" transform="scale('+str(scale)+') translate('+str(-float(title.length())*2.8)+' -3)">'
	for i in title.length():
		var line=str(letters.get(title[i],""))
		if not line.is_empty():result+='<path transform="translate('+str(float(i)*5.6)+' 0)" d="'+line+'"/>'
	return result+"</g>"

func _book_spine(title:String,cloth:Color,ink:Color)->StandardMaterial3D:
	var key="book:"+title
	if _palette.has(key):return _palette[key]
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="128" height="256" viewBox="0 0 128 256"><rect width="128" height="256" fill="#'+cloth.to_html(false)+'"/><rect x="8" y="9" width="112" height="238" rx="5" fill="none" stroke="#'+ink.to_html(false)+'" stroke-width="2" opacity=".75"/><path d="M13 33h102M13 40h102M13 215h102M13 222h102" stroke="#'+ink.to_html(false)+'" stroke-width="2" opacity=".65"/><g transform="translate(64 127) rotate(-90)">'+_engraved_title(title,ink.to_html(false))+'</g></svg>'
	var im=Image.new();im.load_svg_from_string(svg);im.generate_mipmaps();var m=StandardMaterial3D.new();m.albedo_texture=ImageTexture.create_from_image(im);m.roughness=.84;m.normal_enabled=true;m.normal_texture=finish_normal(false);m.normal_scale=.17;_palette[key]=m;return m

func _book(parent:Node3D,p:Vector3,width:float,height:float,depth:float,tint:Color,title:String,tilt:float=0.):
	var group=Node3D.new();group.position=p;parent.add_child(group)
	group.rotation.z=tilt
	var cover=_finish(tint,3.,.76);var paper=_finish(Color("e7dbc1"),3.,.86)
	_box(group,Vector3(width-.018,height-.035,depth-.025),Vector3(0,height*.5,0),paper)
	for x in [-width*.5,width*.5]:_box(group,Vector3(.027,height,depth+.025),Vector3(x,height*.5,0),cover)
	_box(group,Vector3(width,height,.035),Vector3(0,height*.5,depth*.5),cover)
	var q=QuadMesh.new();q.size=Vector2(width-.010,height-.025);_mesh(group,q,Vector3(0,height*.5,depth*.5+.022),_book_spine(title,tint,Color("e8d2a3")))

func _shelf(parent:Node3D,x:float,y:float,width:float,kind:int):
	var powder=solid(Color("#4d635b"),.52)
	var board=_finish(Color("#95704a") if kind!=1 else Color("#6a4631"),1.,.47) if kind!=3 else solid(Color("#c1c8bc"),.43)
	_box(parent,Vector3(width,.13,.77),Vector3(x,y,-5.00),board)
	for px in [x-width*.42,x+width*.42]:
		_box(parent,Vector3(.075,.47,.055),Vector3(px,y-.28,-5.29),powder)
		var brace=_box(parent,Vector3(.075,.055,.54),Vector3(px,y-.11,-5.05),powder);brace.rotation.x=-.50
	var cap=solid(Color("#343c37"),.53);cap.set_meta("rt_rubber",true);AUTHORED.apply_standard(cap,"rubber_plastic",2.5,.30)
	var warm_cap=metal(Color("#b28a5d"),.46)
	var colors=[Color(.73,.31,.12,.52),Color(.16,.53,.34,.49),Color(.27,.47,.77,.48),Color(.60,.25,.54,.49),Color(.86,.65,.17,.50),Color(.81,.90,.94,.25)]
	if kind==1:
		var book_colors=[Color("#5a6c58"),Color("#924e3c"),Color("#343f55"),Color("#96734a"),Color("#405f63")]
		var names=["THE ELEMENTS","OPTICS","LAB NOTES","ATLAS","FORM & MATTER"]
		for i in 5:_book(parent,Vector3(x-1.26+i*.37,y+.075,-4.93),.30+.018*(i%2),.78+float(i%3)*.11,.43,book_colors[i],names[i])
		_beaker_prop(parent,Vector3(x+1.18,y+.066,-4.96),.66,colors[5],.65,_label_material(2),warm_cap,1)
	elif kind==2:
		# Keep the right end of this shelf free for the established bench toy.
		for i in 3:_beaker_prop(parent,Vector3(x-1.35+i*.65,y+.066,-4.97),[.64,.79,.72][i],colors[(i+3)%colors.size()],[.64,.81,.56][i],_label_material((i+1)%4),cap if i%2==0 else warm_cap,i%2)
	else:
		for i in 4:_beaker_prop(parent,Vector3(x-1.21+i*.79,y+.066,-4.97),[.73,.80,.62,.86][i],colors[(i+kind)%colors.size()],[.75,.90,.55,.76][i],_label_material(i),cap if i%2==0 else warm_cap,i%2)

func _clock(parent:Node3D,p:Vector3):
	var clock=preload("res://lab_wall_clock.gd").new()
	parent.add_child(clock);clock.position=p;clock.build();clock.bind_model_owner(get_parent())

func _wall_print(parent:Node3D,p:Vector3):
	var wood=_finish(Color("#735039"),1.,.55);var paper=solid(Color("#ece0c7"),.95)
	_box(parent,Vector3(1.58,1.14,.085),p,wood)
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="384" height="272"><rect width="384" height="272" fill="#ece0c7"/><rect x="12" y="12" width="360" height="248" rx="2" fill="none" stroke="#a8a58b" stroke-width="2"/><g transform="translate(192 33)">' + _engraved_title("LIGHT & MATTER","435951",2.0) + '</g><g fill="none" stroke-width="2" transform="translate(192 134)"><circle r="66" stroke="#b59b6f"/><ellipse rx="94" ry="32" stroke="#5f8071" transform="rotate(-30)"/><ellipse rx="94" ry="32" stroke="#8e9ba4" transform="rotate(30)"/><ellipse rx="94" ry="32" stroke="#b28b73" transform="rotate(90)"/><circle r="9" fill="#ba8f6d" stroke="#9d7553"/></g><g transform="translate(192 233)">' + _engraved_title("A SMALL LAB","6f7461",1.4) + '</g></svg>'
	var image=Image.new();image.load_svg_from_string(svg);image.generate_mipmaps();var m=StandardMaterial3D.new();m.albedo_texture=ImageTexture.create_from_image(image);m.roughness=.85
	var frame=QuadMesh.new();frame.size=Vector2(1.47,1.03);_mesh(parent,frame,p+Vector3(0,0,.047),m)

func _lab_details(parent:Node3D):
	# Only render-room props: all remain behind the active experiment area.
	var steel=metal(Color("#9ca9aa"),.33)
	var enamel=solid(Color("#d4d7cd"),.56)
	var rubber=solid(Color("#414a49"),.68);rubber.set_meta("rt_rubber",true);AUTHORED.apply_standard(rubber,"rubber_plastic",2.5,.30)
	var dark=solid(Color("#4b6162"),.55)
	var accent=solid(Color("#a37c48"),.47)
	var clear=glass(Color(.98,.99,1.,.026),.52)
	# Test tube rack on rear left, thin steel frames and graduated glass.
	var base=Vector3(-6.48,.06,-4.10)
	_box(parent,Vector3(1.47,.10,.55),base,dark)
	_box(parent,Vector3(1.47,.085,.55),base+Vector3.UP*.63,enamel)
	for end in [-.67,.67]:_box(parent,Vector3(.065,.64,.50),base+Vector3(end,.34,0),steel)
	for i in 6:
		var p=base+Vector3(-.55+i*.22,.10,0)
		var h=.82+.08*float(i%3)
		_mesh(parent,LABWARE.shell_mesh(2,.086,h),p,glass(Color(.98,.99,1.,.025),.48))
		var tube_profile=LABWARE.inner_profile(2,.086,h)
		var tube_fill=lerpf(tube_profile[0].x,h*.74,.40+float(i%3)*.20)
		var medium=GEOM.interval(tube_profile,tube_profile[0].x+.002,tube_fill)
		_mesh(parent,GEOM.lathe_static(medium,true,true),p,_decor_liquid([Color(.77,.43,.26,.36),Color(.35,.61,.58,.36),Color(.53,.66,.83,.35)][i%3]))
		_cyl(parent,.105,.105,.028,p+Vector3.UP*h,steel)
	# A shallow stainless tray and a pair of measuring cylinders on the rear right.
	var tray=Vector3(6.6,.02,-4.02)
	_box(parent,Vector3(1.5,.075,.68),tray,steel)
	for dx in [-.73,.73]:_box(parent,Vector3(.035,.13,.68),tray+Vector3(dx,.055,0),steel)
	for dz in [-.325,.325]:_box(parent,Vector3(1.5,.13,.035),tray+Vector3(0,.055,dz),steel)
	for i in 2:
		var p=tray+Vector3(-.36+i*.70,.06,0)
		var r=.18+.035*i;var h=1.05+.19*i
		_cyl(parent,r*1.35,r*1.45,.09,p+Vector3.UP*.05,rubber)
		_mesh(parent,LABWARE.shell_mesh(2,r,h),p,clear)
		for j in 9:
			var width=.12 if j%3==0 else .07
			_box(parent,Vector3(width,.015,.008),p+Vector3(.024,.27+j*.078,r+.008),dark)
	# Small wall organizer, a folded cloth and boxed spare filter papers.
	var x=-1.52
	_box(parent,Vector3(1.04,.105,.28),Vector3(x,1.68,-5.24),steel)
	for i in 4:
		var px=x-.38+i*.25
		_cyl(parent,.025,.025,.60,Vector3(px,1.34,-5.13),steel)
		_cyl(parent,.080,.072,.16,Vector3(px,1.08,-5.13),dark if i%2 else accent)
	_box(parent,Vector3(.91,.34,.46),Vector3(1.62,2.13,-5.08),enamel)
	var label=QuadMesh.new();label.size=Vector2(.86,.29);_mesh(parent,label,Vector3(1.62,2.13,-4.845),_label_material(3))
	_box(parent,Vector3(.81,.08,.42),Vector3(1.62,2.34,-5.08),dark)
	# Mounted neon artwork in the open wall bay, with its own optical geometry.
	# The clock remains visible to the right without covering the contour.
	var neon=NEON_SIGN.new();parent.add_child(neon);neon.position=Vector3(-.10,4.02,-5.35)
	var acrylic=glass(Color(.97,.99,1.,.023),.25);acrylic.set_shader_parameter("ior",1.49);acrylic.set_shader_parameter("glass_roughness",.025)
	neon.build(acrylic,forward_quality)
	# Visible fixture follows the backdrop cutaway, its actual lights do not.
	daylight_lamp=DAYLIGHT.new();daylight_lamp.name="Fluorescent cool daylight";add_child(daylight_lamp);daylight_lamp.position=Vector3(-.14,5.72,-5.36);daylight_lamp.build()
	_clock(parent,Vector3(2.53,5.05,-5.32))

func _cabinet(parent:Node3D,x:float):
	var trim=solid(Color("#3e4e48"),.62)
	var face=_finish(Color("#64796d"),2.,.48)
	var steel=metal(Color("#96a0a0"),.40)
	_box(parent,Vector3(5.18,2.14,9.78),Vector3(x,-1.30,0.),trim)
	for i in 2:
		var px=x-1.28+float(i)*2.56
		_box(parent,Vector3(2.51,1.53,.10),Vector3(px,-1.47,4.92),face)
		_box(parent,Vector3(2.51,.45,.10),Vector3(px,-.43,4.92),face)
		_box(parent,Vector3(.73,.075,.09),Vector3(px,-.43,5.02),steel)
		_box(parent,Vector3(.09,.40,.09),Vector3(px+.91,-.97,5.02),steel)

func _batch_static(parent:Node3D):
	var buckets:Dictionary={}
	for child in parent.get_children():
		if not child is MeshInstance3D:continue
		var m:MeshInstance3D=child
		if m.mesh==null or m.material_override==null:continue
		if m.material_override is ShaderMaterial and (m.material_override.shader.resource_path.contains("lab_glass") or m.material_override.shader.resource_path.contains("sandbox_liquid")):continue
		if m.material_override is BaseMaterial3D and m.material_override.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:continue
		var id=str(m.material_override.get_instance_id())+":"+str(m.cast_shadow)
		if not buckets.has(id):buckets[id]=[]
		buckets[id].append(m)
	for bucket in buckets.values():
		if bucket.size()<2:continue
		var first:MeshInstance3D=bucket[0]
		var material=first.material_override
		var shadow=first.cast_shadow
		var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for m in bucket:
			for surf in m.mesh.get_surface_count():
				st.append_from(m.mesh,surf,m.transform)
		var merged=_mesh(parent,st.commit(),Vector3.ZERO,material)
		merged.cast_shadow=shadow
		for m in bucket:m.free()

func build(environment:Environment):
	room_environment=environment
	forward_quality=desktop_quality()
	var op=RenderingServer.get_current_rendering_method()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#241e19")
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	VIS.studio(environment)
	environment.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	environment.ambient_light_color=Color("#eaf0ef")
	environment.ambient_light_energy=.10
	# Use modest SSAO only with the desktop renderer. The mobile/web path has
	# the same material colors and composed light without screen-space passes.
	if forward_quality:
		var vp=get_viewport();var prior_msaa=vp.msaa_3d
		vp.msaa_3d=Viewport.MSAA_2X
		tree_exiting.connect(func():
			if is_instance_valid(vp):vp.msaa_3d=prior_msaa,CONNECT_ONE_SHOT)
		environment.ssao_enabled=true
		environment.ssao_radius=.48
		environment.ssao_intensity=.85
		environment.ssao_power=1.35
		# Restrained optical bloom on bright real emissive tube intersections;
		# do not tint or replace the renderer's direct/specular lighting.
		environment.glow_enabled=true;environment.glow_intensity=.52;environment.glow_strength=.95;environment.glow_bloom=.008;environment.glow_hdr_threshold=1.35;environment.glow_hdr_scale=1.9
	desk_lamp=DESK_LAMP.new();desk_lamp.name="Adjustable warm desk lamp";add_child(desk_lamp);desk_lamp.position=Vector3(-7.7,.0,-2.36);desk_lamp.build()
	# Same lamp and room primitives in web and RTX; web retains its cheap light.
	if not forward_quality:
		desk_lamp.lamp_energy=1.80 if hybrid_optics() else 1.25;desk_lamp.set_power(true);desk_lamp.light.shadow_enabled=hybrid_optics();desk_lamp.uv_light.shadow_enabled=hybrid_optics()
	var fill=OmniLight3D.new();fill.name="Warm overhead fill";fill.position=Vector3(0.,10.9,18.0);fill.omni_range=34.;fill.omni_attenuation=.8;fill.light_energy=1.6 if forward_quality else 1.3;fill.light_color=Color("ffd295");fill.light_size=.82 if forward_quality else .28;add_child(fill)
	var window=DirectionalLight3D.new();window.name="Cool natural window light";window.rotation_degrees=Vector3(-56.,-36.,0.);window.light_color=Color("d9e8ff");window.light_energy=0.0;window.shadow_enabled=false;window.directional_shadow_max_distance=27.;window.shadow_opacity=.42 if hybrid_optics() else .70
	if forward_quality:window.light_angular_distance=6.0
	add_child(window)
	environment.ambient_light_color=Color("f3e9da") if hybrid_optics() else Color("dfdfd3");environment.ambient_light_energy=.08 if forward_quality else .15

	var bench=_bench_material()
	var edge=solid(Color("#536052"),.45)
	var metal_trim=metal(Color("#a3ada3"),.37)
	# Keep exactly the previous top (-.05) and footprint. All physical
	# placement/grid bounds therefore remain unchanged.
	_box(self,Vector3(17.,.22,10.2),Vector3(0.,-.16,0.),bench)
	_box(self,Vector3(17.,.085,.06),Vector3(0.,-.085,5.095),edge)
	_box(self,Vector3(.065,.085,10.2),Vector3(-8.49,-.085,0.),edge)
	_box(self,Vector3(.065,.085,10.2),Vector3(8.49,-.085,0.),edge)
	_box(self,Vector3(17.,.14,.095),Vector3(0.,-.05,-5.035),metal_trim)
	for x in [-5.64,0.,5.64]:_cabinet(self,x)
	_plane(self,Vector2(18.,30.),Vector3(0.,-2.54,7.8),Vector3.ZERO,_finish(Color("#7e857c"),2.,.76))

	rear=Node3D.new();rear.name="Rear laboratory backdrop";add_child(rear)
	side=Node3D.new();side.name="Side laboratory backdrop";add_child(side)
	var wall=_finish(Color("#a8aa97"),2.,.88)
	var tile=ShaderMaterial.new();tile.shader=TILE_SHADER;AUTHORED.apply_shader(tile,"wall_ceramic",1.,.22)
	# Enclosed room, camera orbit remains inside these extents. Two wall
	# finishes share exactly the existing painted plaster and ceramic tile.
	_plane(rear,Vector2(18.,16.),Vector3(0.,5.5,-5.47),Vector3(90.,0.,0.),wall)
	_plane(rear,Vector2(18.,3.1),Vector3(0.,1.40,-5.445),Vector3(90.,0.,0.),tile)
	_plane(side,Vector2(16.,29.),Vector3(-8.78,5.5,7.8),Vector3(0.,0.,-90.),wall)
	_plane(side,Vector2(3.1,29.),Vector3(-8.755,1.40,7.8),Vector3(0.,0.,-90.),tile)
	right_wall=Node3D.new();right_wall.name="Right laboratory wall";add_child(right_wall)
	_plane(right_wall,Vector2(16.,29.),Vector3(8.78,5.5,7.8),Vector3(0.,0.,90.),wall)
	_plane(right_wall,Vector2(3.1,29.),Vector3(8.755,1.40,7.8),Vector3(0.,0.,90.),tile)
	front_wall=Node3D.new();front_wall.name="Front laboratory wall";add_child(front_wall)
	_plane(front_wall,Vector2(18.,16.),Vector3(0.,5.5,22.18),Vector3(-90.,0.,0.),wall)
	ceiling=Node3D.new();ceiling.name="Laboratory ceiling";add_child(ceiling)
	_plane(ceiling,Vector2(18.,29.),Vector3(0.,13.5,7.8),Vector3(180.,0.,0.),_finish(Color("#8b8677"),2.,.90))
	# Warm pendant fixture behind the normal camera ray, no white skylight.
	_cyl(front_wall,.065,.065,2.54,Vector3(0.,12.23,18.),metal_trim)
	_cyl(front_wall,.59,.28,.32,Vector3(0.,11.07,18.),solid(Color("#72624a"),.55))
	_cyl(front_wall,.48,.48,.035,Vector3(0.,10.89,18.),_emit(Color("#ffd295"),1.8))
	# Quiet stationery on the upper shelf lip: papers, pencil and clips.
	var paper=solid(Color("#dfd3b8"),.87)
	var stationery=Node3D.new();rear.add_child(stationery);stationery.name="Stationery"
	for i in 3:
		var sheet=_box(stationery,Vector3(.58,.012,.34),Vector3(-3.52,3.894+i*.013,-4.87),paper);sheet.rotation.y=.05*float(i)
	var pencil=_cyl(stationery,.022,.022,.42,Vector3(-3.52,3.95,-4.91),solid(Color("#bc8c40"),.70));pencil.rotation.z=PI*.5
	for i in 2:
		var clip=_box(stationery,Vector3(.07,.014,.15),Vector3(-3.72+i*.12,3.95,-4.80),metal_trim);clip.rotation.y=.2*float(i)
	# The sparse wall-mounted shelf composition leaves the center of the
	# bench free, with recognizable lab silhouettes to refract in the glass.
	_shelf(rear,-5.0,2.05,3.8,0)
	_shelf(rear,5.0,2.05,3.8,2)
	_shelf(rear,-5.0,3.82,3.8,1)
	_shelf(rear,5.0,3.82,3.8,3)
	var outlet=solid(Color("#e1e2d9"),.52)
	var slot=solid(Color("#47555a"),.87)
	for x in [-3.02,3.02]:
		_box(rear,Vector3(.58,.29,.05),Vector3(x,.41,-5.40),outlet)
		for dx in [-.12,.12]:
			_box(rear,Vector3(.045,.13,.012),Vector3(x+dx,.41,-5.369),slot)
	_lab_details(rear)
	_batch_static(self);_batch_static(rear);_batch_static(side)
	# The old full custom RTX scans the entire lab every rendered frame. Only
	# immutable built room meshes are eligible for a material/geometry cache.
	# Apparatus, simulation, doors, and the adjustable lamp remain live.
	if PT_ATLAS.fork_available() and not PT_ATLAS.active():
		for room_mesh in find_children("*","MeshInstance3D",true,false):
			if not desk_lamp.is_ancestor_of(room_mesh) and not (is_instance_valid(daylight_lamp) and daylight_lamp.is_ancestor_of(room_mesh)):room_mesh.add_to_group(&"rt_room_static_cache")
	# Only one static-room reflection capture, never updated during the sim.
	# Dynamic vessels are excluded from the probe's cull mask.
	if forward_quality:
		var probe=ReflectionProbe.new();probe.name="Static laboratory reflection"
		probe.size=Vector3(17.,7.,10.4);probe.position=Vector3(0.,2.2,-.05)
		probe.max_distance=18.;probe.intensity=.65;probe.box_projection=true
		probe.update_mode=ReflectionProbe.UPDATE_ONCE;probe.cull_mask=ROOM_LAYER
		add_child(probe)
	if not forward_quality:
		optical_projection=WEB_TRANSMISSION.new();optical_projection.name="Optical bench transmission";add_child(optical_projection);optical_projection.setup(self);optical_projection.enable(hybrid_optics())
	if OS.has_feature("web"):apply_optics_lighting()
	print("LAB_RENDER_PROFILE ", "Desktop" if forward_quality else "Compatibility", " method=",op)

func apply_optics_lighting():
	if forward_quality or not is_instance_valid(room_environment):return
	var enhanced=hybrid_optics()
	var quality=LabShell.web_quality if OS.has_feature("web") else (2 if enhanced else 0)
	var shadows=quality>=2
	if is_instance_valid(optical_projection):optical_projection.enable(shadows)
	# Same actual light objects and poses; exposure calibration for Compatibility.
	if is_instance_valid(desk_lamp):
		desk_lamp.lamp_energy=[.45,1.55,1.80,2.0][quality] if OS.has_feature("web") else (1.80 if enhanced else 1.25)
		desk_lamp.set_power(desk_lamp.enabled)
		desk_lamp.light.shadow_enabled=shadows;desk_lamp.uv_light.shadow_enabled=shadows
	var fill=get_node_or_null("Warm overhead fill") as OmniLight3D
	if is_instance_valid(fill):fill.light_energy=[0.,1.15,1.30,1.55][quality] if OS.has_feature("web") else 1.3
	var window=get_node_or_null("Cool natural window light") as DirectionalLight3D
	if is_instance_valid(window):window.light_energy=.24 if quality==3 else 0.;window.shadow_opacity=.42 if enhanced else .70
	room_environment.ambient_light_color=Color("f3e9da") if enhanced else Color("dfdfd3")
	room_environment.ambient_light_energy=[.52,.20,.15,.18][quality] if OS.has_feature("web") else .15

func update_view(camera_position:Vector3):
	# A wall nearest an orbiting camera should not obscure the working area.
	# This is visual culling only, independent of geometry/physics.
	if rear!=null:rear.visible=camera_position.z>-5.37
	if is_instance_valid(daylight_lamp):daylight_lamp.set_fixture_visible(rear==null or rear.visible)
	if side!=null:side.visible=camera_position.x>-8.65
	if right_wall!=null:right_wall.visible=camera_position.x<8.65
	if front_wall!=null:front_wall.visible=camera_position.z<22.0
	if ceiling!=null:ceiling.visible=camera_position.y<13.35


func set_native_pt_lighting(on:bool):
	if not PT_ATLAS.active() or room_environment==null:return
	if is_instance_valid(daylight_lamp):daylight_lamp.set_native_pt(on)
	var fill=get_node_or_null("Warm overhead fill") as OmniLight3D
	var window=get_node_or_null("Cool natural window light") as DirectionalLight3D
	if on and native_pt_saved.is_empty():
		native_pt_saved={"background":room_environment.background_color,"background_energy":room_environment.background_energy_multiplier,"sky":room_environment.sky,"ambient_source":room_environment.ambient_light_source,"ambient":room_environment.ambient_light_energy,"reflected_source":room_environment.reflected_light_source,"fill_energy":fill.light_energy,"fill_position":fill.position,"fill_range":fill.omni_range,"fill_attenuation":fill.omni_attenuation,"fill_size":fill.light_size,"fill_shadow":fill.shadow_enabled,"window_energy":window.light_energy,"desk_energy":desk_lamp.lamp_energy,"desk_size":desk_lamp.light.light_size,"desk_specular":desk_lamp.light.light_specular,"fill_specular":fill.light_specular,"desk_position":desk_lamp.light.position,"desk_base":desk_lamp.position,"desk_angle":desk_lamp.light.spot_angle,"desk_attenuation":desk_lamp.light.spot_angle_attenuation,"desk_uv_scale":desk_lamp.visible_uv_scale,"bulb_glow_energy":desk_lamp.bulb_glow_energy,"glow_intensity":room_environment.glow_intensity,"glow_strength":room_environment.glow_strength,"glow_hdr_threshold":room_environment.glow_hdr_threshold,"emission":[],"neon_lights":[]}
		# Three lighting groups: adjustable desk lamp, dim neon, weak existing
		# pendant behind the viewing position. No synthetic task lights or sky.
		window.light_energy=0.
		fill.position.y=10.63;fill.light_energy=.42;fill.omni_range=24.;fill.omni_attenuation=1.25;fill.light_size=.82;fill.shadow_enabled=true;fill.light_specular=1.
		desk_lamp.bulb_glow_energy=7.0;desk_lamp.lamp_energy=6.0;desk_lamp.light.light_size=.22;desk_lamp.light.light_specular=1.;desk_lamp.light.position.z=-.49;desk_lamp.light.spot_angle=49.;desk_lamp.light.spot_angle_attenuation=1.55;desk_lamp.set_power(desk_lamp.enabled)
		# Keep UV excitation in the model, with the lamp's broad visible violet
		# leakage disabled for the low-light PT art direction.
		desk_lamp.visible_uv_scale=0.;desk_lamp.set_uv_power(desk_lamp.uv_enabled)
		desk_lamp.position=Vector3(-6.75,1.58,-2.95)
		room_environment.glow_intensity=.14;room_environment.glow_strength=.29;room_environment.glow_hdr_threshold=1.55
		var neon=find_child("ChemLab neon wall installation",true,false)
		if is_instance_valid(neon):
			for mesh in neon.find_children("*","MeshInstance3D",true,false):
				var mat=mesh.material_override
				if not mat is StandardMaterial3D or not mat.emission_enabled:continue
				native_pt_saved.emission.append([mat,mat.emission_energy_multiplier])
				mat.emission_energy_multiplier=.38 if "Magenta" in mesh.name else .27
			for node in neon.find_children("*","OmniLight3D",true,false):
				native_pt_saved.neon_lights.append([node,node.light_energy])
		# Visible face of the weak rear pendant is already modelled on the
		# front wall. Its luminous geometry must not be a fourth bright source.
		for mesh in front_wall.find_children("*","MeshInstance3D",true,false):
			var mat=mesh.material_override
			if mat is StandardMaterial3D and mat.emission_enabled:
				native_pt_saved.emission.append([mat,mat.emission_energy_multiplier]);mat.emission_energy_multiplier=.14
		# Existing six room surfaces enclose visible geometry. The camera may
		# open a wall for orbit controls; black ray miss radiance prevents any
		# opening from leaking the bright authored studio panorama into the lab.
		room_environment.background_color=Color.BLACK;room_environment.background_energy_multiplier=0.;room_environment.sky=null
		room_environment.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED;room_environment.ambient_light_energy=0.
		room_environment.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	elif not on and not native_pt_saved.is_empty():
		fill.position=native_pt_saved.fill_position;fill.light_energy=native_pt_saved.fill_energy;fill.omni_range=native_pt_saved.fill_range;fill.omni_attenuation=native_pt_saved.fill_attenuation;fill.light_size=native_pt_saved.fill_size;fill.shadow_enabled=native_pt_saved.fill_shadow;fill.light_specular=native_pt_saved.fill_specular
		window.light_energy=native_pt_saved.window_energy
		desk_lamp.bulb_glow_energy=native_pt_saved.bulb_glow_energy;desk_lamp.lamp_energy=native_pt_saved.desk_energy;desk_lamp.light.light_size=native_pt_saved.desk_size;desk_lamp.light.light_specular=native_pt_saved.desk_specular;desk_lamp.light.position=native_pt_saved.desk_position;desk_lamp.light.spot_angle=native_pt_saved.desk_angle;desk_lamp.light.spot_angle_attenuation=native_pt_saved.desk_attenuation;desk_lamp.set_power(desk_lamp.enabled)
		desk_lamp.visible_uv_scale=native_pt_saved.desk_uv_scale;desk_lamp.set_uv_power(desk_lamp.uv_enabled)
		desk_lamp.position=native_pt_saved.desk_base
		room_environment.glow_intensity=native_pt_saved.glow_intensity;room_environment.glow_strength=native_pt_saved.glow_strength;room_environment.glow_hdr_threshold=native_pt_saved.glow_hdr_threshold
		for entry in native_pt_saved.emission:entry[0].emission_energy_multiplier=entry[1]
		for entry in native_pt_saved.neon_lights:entry[0].light_energy=entry[1]
		room_environment.background_color=native_pt_saved.background;room_environment.background_energy_multiplier=native_pt_saved.background_energy;room_environment.sky=native_pt_saved.sky
		room_environment.ambient_light_source=native_pt_saved.ambient_source;room_environment.ambient_light_energy=native_pt_saved.ambient;room_environment.reflected_light_source=native_pt_saved.reflected_source
		native_pt_saved.clear()
