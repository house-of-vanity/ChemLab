extends Node3D
## Static render-only laboratory. Its meshes never enter vessel picking,
## placement, volume or flow calculations.
const VIS=preload("res://lab_visuals.gd")
const GLASS_DESKTOP=preload("res://shaders/lab_glass_refractive.gdshader")
const GLASS_MOBILE=preload("res://shaders/lab_glass_mobile.gdshader")
const TILE_SHADER=preload("res://shaders/lab_wall_tile.gdshader")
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
const DESK_LAMP=preload("res://lab_desk_lamp.gd")
var desk_lamp:Node3D
var rear:Node3D
var side:Node3D
var forward_quality=false
static var _palette:Dictionary={}
static var _finish_normals:Dictionary={}

static func desktop_quality()->bool:
	return RenderingServer.get_current_rendering_method()=="forward_plus" and not OS.has_feature("web") and not OS.has_feature("mobile")

static func glass(tint:Color=Color(.96,.98,1.,.04),edge:float=.46)->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=GLASS_DESKTOP if desktop_quality() else GLASS_MOBILE
	m.render_priority=3
	m.set_shader_parameter("glass_tint",Vector3(tint.r,tint.g,tint.b))
	m.set_shader_parameter("face_alpha",tint.a)
	m.set_shader_parameter("edge_alpha",edge)
	m.set_shader_parameter("glass_seed",float(m.get_instance_id()%997)*.017)
	if desktop_quality():m.set_shader_parameter("refraction_strength",.016 if tint.a>.07 else .028)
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
	m.normal_enabled=true;m.normal_texture=finish_normal(true);m.normal_scale=.35;m.uv1_scale=Vector3(3.,3.,3.);m.set_meta("rt_finish","brushed")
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
	var m=ShaderMaterial.new();m.shader=BENCH_SHADER;m.set_shader_parameter("bench_color",Vector3(.26,.32,.34));m.set_meta("rt_bench",true)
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

func _screw_cap(parent:Node3D,p:Vector3,r:float,h:float,mat:Material):
	var profile=PackedVector2Array([Vector2(-h*.5,r*.86),Vector2(-h*.46,r*.96),Vector2(-h*.35,r),Vector2(h*.38,r),Vector2(h*.47,r*.95),Vector2(h*.5,r*.85)])
	_mesh(parent,GEOM.lathe_static(profile,true,true),p,mat)
	# Knurled ribs cut real shadows/reflections at the edges of the molded cap.
	for i in 24:
		var a=TAU*float(i)/24.;var n=Vector3(sin(a),0,cos(a))
		var rib=_box(parent,Vector3(r*.065,h*.72,r*.06),p+n*r*.97,mat);rib.rotation.y=a

func _beaker_prop(parent:Node3D,p:Vector3,sz:float,body:Material,label:Material,cap:Material):
	# A softly shouldered stock bottle silhouette, empty of sim data.
	_cyl(parent,.29*sz,.32*sz,.72*sz,p+Vector3.UP*.36*sz,body)
	_cyl(parent,.15*sz,.29*sz,.19*sz,p+Vector3.UP*.815*sz,body)
	_cyl(parent,.15*sz,.15*sz,.12*sz,p+Vector3.UP*.97*sz,body)
	_screw_cap(parent,p+Vector3.UP*1.07*sz,.174*sz,.13*sz,cap)
	# A small neutral paper band; no reagent name or hazard symbol.
	_stock_label(parent,p+Vector3.UP*.40*sz,.314*sz,.29*sz,label)

func _shelf(parent:Node3D,x:float,y:float,width:float):
	var powder=solid(Color("#5b6d70"),.51)
	var sheet=solid(Color("#c5cac2"),.60)
	_box(parent,Vector3(width,.085,.68),Vector3(x,y,-5.04),sheet)
	_box(parent,Vector3(width,.065,.09),Vector3(x,y+.10,-4.73),powder)
	for px in [x-width*.44,x+width*.44]:
		_box(parent,Vector3(.055,.54,.055),Vector3(px,y-.24,-5.24),powder)
		_box(parent,Vector3(.055,.06,.47),Vector3(px,y-.25,-5.03),powder)
	var amber=solid(Color("#784c25"),.26);amber.metallic=.07
	var porcelain=solid(Color("#c3c8bd"),.36)
	var label=solid(Color("#d8d5c6"),.85)
	var cap=solid(Color("#323b3f"),.57);cap.set_meta("rt_rubber",true)
	var dark_cap=solid(Color("#485459"),.47);dark_cap.set_meta("rt_rubber",true)
	var sizes=[.56,.80,.65,.90]
	for i in (4 if forward_quality else 3):
		_beaker_prop(parent,Vector3(x-width*.34+float(i)*.67,y+.043,-4.99),sizes[i],
			amber if i!=2 else porcelain,_label_material(i),cap if i%2==0 else dark_cap)

func _lab_details(parent:Node3D):
	# Only render-room props: all remain behind the active experiment area.
	var steel=metal(Color("#9ca9aa"),.33)
	var enamel=solid(Color("#d4d7cd"),.56)
	var rubber=solid(Color("#414a49"),.68);rubber.set_meta("rt_rubber",true)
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
		_mesh(parent,LABWARE.shell_mesh(2,.086,h),p,clear)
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
	# Extra compact supply shelf in the upper empty center, not across the worktop.
	_box(parent,Vector3(2.28,.075,.57),Vector3(0.,4.68,-5.07),enamel)
	_beaker_prop(parent,Vector3(-.63,4.72,-5.04),.62,solid(Color("#79633f"),.35),_label_material(1),rubber)
	_beaker_prop(parent,Vector3(.03,4.72,-5.04),.73,solid(Color("#c6d0cc"),.32),_label_material(2),rubber)
	_beaker_prop(parent,Vector3(.67,4.72,-5.04),.51,solid(Color("#8d5933"),.30),_label_material(0),rubber)

func _cabinet(parent:Node3D,x:float):
	var trim=solid(Color("#344247"),.65)
	var face=solid(Color("#a9b5b4"),.50)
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
	forward_quality=desktop_quality()
	var op=RenderingServer.get_current_rendering_method()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#82938e")
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	VIS.studio(environment)
	environment.ambient_light_color=Color("#eaf0ef")
	environment.ambient_light_energy=.42 if forward_quality else .26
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
	if forward_quality:
		desk_lamp=DESK_LAMP.new();desk_lamp.name="Adjustable warm desk lamp";add_child(desk_lamp);desk_lamp.position=Vector3(-6.75,.0,-2.36);desk_lamp.build()
		var fill=OmniLight3D.new();fill.name="Warm overhead fill";fill.position=Vector3(0.,7.4,7.0);fill.omni_range=22.;fill.omni_attenuation=.9;fill.light_energy=1.05;fill.light_color=Color("ffe6c8");fill.light_size=.28;add_child(fill)
		environment.ambient_light_color=Color("eee3d7");environment.ambient_light_energy=.27
	else:
		var key=DirectionalLight3D.new();key.name="Large window key"
		key.rotation_degrees=Vector3(-56.,-32.,0.)
		key.light_color=Color("#fff6e6")
		key.light_energy=.94 if forward_quality else .54
		key.shadow_enabled=true
		key.directional_shadow_max_distance=27.
		key.shadow_opacity=.76
		if forward_quality:key.light_angular_distance=1.2
		add_child(key)
		var fill=OmniLight3D.new();fill.name="Cool fill";fill.position=Vector3(4.,6.,3.)
		fill.omni_range=19.;fill.light_energy=.72 if forward_quality else .30;fill.light_color=Color("#e0efff")
		add_child(fill)
		var rim=OmniLight3D.new();rim.name="Rear strip";rim.position=Vector3(-4.,5.,-4.)
		rim.omni_range=15.;rim.light_energy=.62 if forward_quality else .25;rim.light_color=Color("#f5fbff")
		add_child(rim)

	var bench=_bench_material()
	var edge=solid(Color("#34464c"),.45)
	var metal_trim=metal(Color("#a1b5b7"),.37)
	# Keep exactly the previous top (-.05) and footprint. All physical
	# placement/grid bounds therefore remain unchanged.
	_box(self,Vector3(17.,.22,10.2),Vector3(0.,-.16,0.),bench)
	_box(self,Vector3(17.,.085,.06),Vector3(0.,-.085,5.095),edge)
	_box(self,Vector3(.065,.085,10.2),Vector3(-8.49,-.085,0.),edge)
	_box(self,Vector3(.065,.085,10.2),Vector3(8.49,-.085,0.),edge)
	_box(self,Vector3(17.,.14,.095),Vector3(0.,-.05,-5.035),metal_trim)
	for x in [-5.64,0.,5.64]:_cabinet(self,x)
	_plane(self,Vector2(45.,45.),Vector3(0.,-2.54,0.),Vector3.ZERO,solid(Color("#838f8d"),.75))

	rear=Node3D.new();rear.name="Rear laboratory backdrop";add_child(rear)
	side=Node3D.new();side.name="Side laboratory backdrop";add_child(side)
	var wall=solid(Color("#9ba7a0"),.74)
	var tile=ShaderMaterial.new();tile.shader=TILE_SHADER
	_plane(rear,Vector2(20.,7.5),Vector3(0.,2.55,-5.47),Vector3(90.,0.,0.),wall)
	_plane(rear,Vector2(20.,3.1),Vector3(0.,1.40,-5.445),Vector3(90.,0.,0.),tile)
	_plane(side,Vector2(7.5,12.),Vector3(-8.78,2.55,0.),Vector3(0.,0.,-90.),wall)
	_plane(side,Vector2(3.1,12.),Vector3(-8.755,1.40,0.),Vector3(0.,0.,-90.),tile)
	# The sparse wall-mounted shelf composition leaves the center of the
	# bench free, with recognizable lab silhouettes to refract in the glass.
	_shelf(rear,-5.0,2.05,3.8)
	_shelf(rear,5.0,2.05,3.8)
	if forward_quality:
		_shelf(rear,-5.0,3.82,3.8)
		_shelf(rear,5.0,3.82,3.8)
	var outlet=solid(Color("#e1e2d9"),.52)
	var slot=solid(Color("#47555a"),.87)
	for x in [-3.02,3.02]:
		_box(rear,Vector3(.58,.29,.05),Vector3(x,.41,-5.40),outlet)
		for dx in [-.12,.12]:
			_box(rear,Vector3(.045,.13,.012),Vector3(x+dx,.41,-5.369),slot)
	var chrome=metal(Color("#a1b3b6"),.33)
	if not forward_quality:
		_box(rear,Vector3(3.35,.075,.08),Vector3(0.,1.92,-5.37),chrome)
		_box(rear,Vector3(3.55,.14,.12),Vector3(0.,3.16,-5.25),solid(Color("#6d7978"),.5))
		_box(rear,Vector3(3.43,.045,.095),Vector3(0.,3.075,-5.19),_emit(Color("#fafaf1"),.65))

	if forward_quality:_lab_details(rear)
	_batch_static(self);_batch_static(rear);_batch_static(side)
	# Only one static-room reflection capture, never updated during the sim.
	# Dynamic vessels are excluded from the probe's cull mask.
	if forward_quality:
		var probe=ReflectionProbe.new();probe.name="Static laboratory reflection"
		probe.size=Vector3(17.,7.,10.4);probe.position=Vector3(0.,2.2,-.05)
		probe.max_distance=18.;probe.intensity=.65;probe.box_projection=true
		probe.update_mode=ReflectionProbe.UPDATE_ONCE;probe.cull_mask=ROOM_LAYER
		add_child(probe)
	print("LAB_RENDER_PROFILE ", "Desktop" if forward_quality else "Compatibility", " method=",op)

func update_view(camera_position:Vector3):
	# A wall nearest an orbiting camera should not obscure the working area.
	# This is visual culling only, independent of geometry/physics.
	if rear!=null:rear.visible=camera_position.z>-5.37
	if side!=null:side.visible=camera_position.x>-8.65
