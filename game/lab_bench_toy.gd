extends Node3D
## A tiny, hand-painted spring toy. Decorative only: no chemical state,
## no rigid bodies, no simulation-step work and no photographic textures.
const ASSETS=preload("res://lab_assets.gd")
const HOSE=preload("res://lab_hose.gd")
const OMEGA=9.6
const DAMP=2.15
const TOP=.31
var angle=Vector2.ZERO
var velocity=Vector2.ZERO
var spring:MeshInstance3D
var ride:Node3D
var spring_mat:ShaderMaterial
var verts=PackedVector3Array()
var normals=PackedVector3Array()
var colors=PackedColorArray()
var paint_uv=PackedVector2Array()
var swatches:Array[Color]=[]
var indices=PackedInt32Array()
var clicks=0

func _add(mesh:Mesh,xform:Transform3D,c:Color):
	var a=mesh.surface_get_arrays(0);var start=verts.size()
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var normal_matrix=xform.basis.inverse().transposed()
	var slot=swatches.find(c)
	if slot<0:slot=swatches.size();swatches.append(c)
	var uv=Vector2((float(slot%16)+.5)/16.,(floorf(float(slot)/16.)+.5)/16.)
	for i in v.size():
		var p=xform*v[i];verts.append(p);normals.append((normal_matrix*n[i]).normalized())
		# Tiny baked-in pigment variation gives matte sculpted material a little life.
		var shade=1.+.025*sin(p.x*45.+p.y*37.+p.z*61.)
		colors.append(Color(c.r*shade,c.g*shade,c.b*shade,c.a));paint_uv.append(uv)
	var input:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	if input.is_empty():
		for i in v.size():indices.append(start+i)
	else:
		for i in input:indices.append(start+i)

func _oval(p:Vector3,s:Vector3,c:Color,rot=Basis.IDENTITY):
	_add(ASSETS.sphere(1.,12,8),Transform3D(rot*Basis.from_scale(s),p),c)
func _box(p:Vector3,s:Vector3,c:Color,rot=Basis.IDENTITY):
	_add(ASSETS.box(Vector3.ONE),Transform3D(rot*Basis.from_scale(s),p),c)
func _cyl(p:Vector3,r:float,h:float,c:Color):
	_add(ASSETS.cylinder(r,h,18),Transform3D(Basis.IDENTITY,p),c)
func _limb(a:Vector3,b:Vector3,r:float,c:Color,depth:float=1.):
	var axis=b-a
	_oval((a+b)*.5,Vector3(r,axis.length()*.5+r*.4,r*depth),c,Basis(Quaternion(Vector3.UP,axis.normalized())))
func _line(a:Vector3,b:Vector3,thickness:float,c:Color):
	var axis=b-a
	_box((a+b)*.5,Vector3(thickness,axis.length(),thickness),c,Basis(Quaternion(Vector3.UP,axis.normalized())))
func _finish(parent:Node3D)->MeshInstance3D:
	var a=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=verts;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_TEX_UV]=paint_uv;a[Mesh.ARRAY_INDEX]=indices
	var m=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	var mi=MeshInstance3D.new();mi.mesh=m
	var im=Image.create(128,128,false,Image.FORMAT_RGBA8);im.fill(Color.WHITE)
	for i in swatches.size():im.fill_rect(Rect2i((i%16)*8,floori(float(i)/16.)*8,8,8),swatches[i])
	im.generate_mipmaps();var mat=StandardMaterial3D.new();mat.albedo_texture=ImageTexture.create_from_image(im);mat.roughness=.91;mat.metallic=0.;mi.material_override=mat;parent.add_child(mi)
	verts=PackedVector3Array();normals=PackedVector3Array();colors=PackedColorArray();indices=PackedInt32Array();paint_uv=PackedVector2Array();swatches.clear()
	return mi

func _person(x:float,suited:bool):
	var skin=Color("b98a73") if suited else Color("c59b83")
	var dark=Color("222a32");var suit=Color("242934");var shirt=Color("283239");var trousers=Color("353e46") if not suited else dark
	var shoes=Color("252d30");var hair=Color("523c2f") if suited else Color("806441")
	var y=.15;var z=.015
	var hip=Vector3(x,y+.010,z);var broad=1.04 if suited else .90
	# Seated posture: thighs extend forward; feet hang from the miniature bench.
	_oval(hip,Vector3(.11,.065,.076),trousers)
	for side in [-1.,1.]:
		var h=hip+Vector3(side*.059,0.,0.);var knee=h+Vector3(side*.012,-.014,.133);var ankle=knee+Vector3(0.,-.154,.018)
		_limb(h,knee,.047* broad,trousers,.95);_limb(knee,ankle,.038* broad,trousers,.95)
		_oval(ankle+Vector3(0.,-.014,.045),Vector3(.044,.029,.075),shoes)
	# Tapered torso: discreet stylization, not a bobble head.
	var torso=Vector3(x,y+.166,z-.026)
	_oval(torso,Vector3(.120*broad,.145,.081),suit if suited else shirt)
	_oval(Vector3(x,y+.300,z-.022),Vector3(.039,.054,.039),skin)
	var head=Vector3(x,y+.399,z-.017)
	_oval(head,Vector3(.079,.103,.078),skin)
	for side in [-1.,1.]:
		_oval(head+Vector3(side*.079,-.009,0.),Vector3(.014,.025,.014),skin)
	# Generic simplified features. Shape and wardrobe carry the resemblance.
	_oval(head+Vector3(0.,-.010,.078),Vector3(.013,.019,.016),skin.darkened(.035))
	for side in [-1.,1.]:
		_oval(head+Vector3(side*.030,.019,.073),Vector3(.008,.005,.006),Color("453a37"))
		_line(head+Vector3(side*.016,.032,.072),head+Vector3(side*.042,.034,.069),.006,hair.darkened(.19))
	var beard_tint=hair.darkened(.13) if suited else Color("a48169")
	_oval(head+Vector3(0.,-.061,.036),Vector3(.058,.025,.035) if suited else Vector3(.052,.019,.027),beard_tint)
	for side in [-1.,1.]:
		_limb(head+Vector3(side*.061,-.026,.036),head+Vector3(side*.049,-.062,.047),.013,beard_tint)
		_line(head+Vector3(side*.005,-.032,.084),head+Vector3(side*.023,-.036,.078),.008,beard_tint)
	_line(head+Vector3(-.016,-.046,.077),head+Vector3(.016,-.046,.077),.004,Color("684c41"))
	if suited:
		# Shirt front, lapels, bow tie and small boutonniere.
		_box(torso+Vector3(0.,.042,.078),Vector3(.075,.143,.014),Color("eae5da"))
		for side in [-1.,1.]:
			_box(torso+Vector3(side*.047,.057,.086),Vector3(.032,.122,.017),Color("353e49"),Basis(Vector3.FORWARD,side*.39))
			_box(torso+Vector3(side*.024,.093,.107),Vector3(.040,.022,.014),dark,Basis(Vector3.FORWARD,side*.23))
		_oval(torso+Vector3(0.,.093,.116),Vector3(.012,.012,.008),dark)
		for i in 4:
			var theta=float(i)*TAU/4.;_oval(torso+Vector3(.072+cos(theta)*.009,.087+sin(theta)*.009,.085),Vector3(.011,.011,.008),Color("9bbfcb"))
	else:
		# A short textured-looking sculpted quiff and rectangular spectacle frames.
		_oval(head+Vector3(0.,.058,-.017),Vector3(.082,.055,.073),hair)
		for i in 4:
			_oval(head+Vector3(-.048+float(i)*.025,.083+.005*sin(float(i)*2.),.006),Vector3(.035,.019,.050),hair.lightened(.08+.03*sin(float(i))),Basis(Vector3.UP,-.25))
		var frame=Color("414348")
		for side in [-1.,1.]:
			var center=head+Vector3(side*.034,.017,.082)
			for sy in [-1.,1.]:_box(center+Vector3(0.,sy*.017,0.),Vector3(.058,.005,.006),frame)
			for sx in [-1.,1.]:_box(center+Vector3(sx*.029,0.,0.),Vector3(.005,.037,.006),frame)
			_line(center+Vector3(side*.029,0.,0.),head+Vector3(side*.080,.019,-.002),.005,frame)
		_line(head+Vector3(-.008,.020,.085),head+Vector3(.008,.020,.085),.005,frame)
	for side in [-1.,1.]:
		var shoulder=Vector3(x+side*.111*broad,y+.230,z-.022);var elbow=Vector3(x+side*.130*broad,y+.085,z+.048);var hand=Vector3(x+side*.069,y+.020,z+.145)
		_limb(shoulder,elbow,.039*broad,suit if suited else skin);_limb(elbow,hand,.031*broad,suit if suited else skin)
		_oval(hand,Vector3(.028,.023,.039),skin)

func build():
	# 3 renderer objects: painted base, deforming spring, merged bench/people.
	name="Brothers on a spring";scale=Vector3.ONE*.92
	_cyl(Vector3(0.,.035,0.),.43,.07,Color("35555e"));_cyl(Vector3(0.,.076,0.),.385,.016,Color("8c7953"));_cyl(Vector3(0.,.089,0.),.115,.025,Color("76858a"));_finish(self)
	var pts=PackedVector3Array()
	for i in 57:
		var t=float(i)/56.;var theta=4.5*TAU*t
		pts.append(Vector3(cos(theta)*.092,.101+(TOP-.101)*t,sin(theta)*.092))
	spring=MeshInstance3D.new();spring.mesh=HOSE.tube(pts,.012,8);spring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(spring)
	var shader=Shader.new();shader.code="""shader_type spatial;
uniform vec2 bend=vec2(0.);
void vertex(){ float t=clamp((VERTEX.y-.10)/.21,0.,1.);VERTEX.xz+=bend*t*t; }
void fragment(){ ALBEDO=vec3(.44,.49,.50);METALLIC=.63;ROUGHNESS=.50; }"""
	spring_mat=ShaderMaterial.new();spring_mat.shader=shader
	var steel=StandardMaterial3D.new();steel.albedo_color=Color("#737d80");steel.metallic=.65;steel.roughness=.48;spring.material_override=steel
	ride=Node3D.new();ride.position=Vector3(0,TOP,0);add_child(ride)
	var wood=Color("9b704d");var frame=Color("536b66")
	# A metal deck links the four bench feet to the visible coil spring.
	_cyl(Vector3(0.,-.023,0.),.415,.046,Color("#667b79"));_cyl(Vector3(0.,-.060,0.),.12,.028,Color("#8e9796"))
	for i in 3:_box(Vector3(0.,.105,-.095+float(i)*.095),Vector3(.83,.035,.086),wood.lightened(i*.035))
	for i in 3:_box(Vector3(0.,.19+float(i)*.052,-.143),Vector3(.83,.044,.032),wood.lightened(i*.028),Basis(Vector3.RIGHT,-.08))
	for side in [-1.,1.]:
		_box(Vector3(side*.34,.052,0.),Vector3(.035,.104,.25),frame)
		_line(Vector3(side*.34,.04,-.10),Vector3(side*.34,.30,-.143),.032,frame)
		_line(Vector3(side*.40,.12,.08),Vector3(side*.40,.20,.08),.025,frame)
		_line(Vector3(side*.40,.20,.08),Vector3(side*.40,.20,-.13),.025,frame)
	_person(-.188,true);_person(.188,false);_finish(ride)
	set_process(false)

func hit(camera:Camera3D,screen:Vector2)->float:
	if not is_visible_in_tree() or camera==null:return INF
	var inv=global_transform.affine_inverse();var ray_origin=inv*camera.project_ray_origin(screen);var ray=inv.basis*camera.project_ray_normal(screen)
	var intersection=AABB(Vector3(-.47,0.,-.34),Vector3(.94,1.02,.68)).intersects_ray(ray_origin,ray)
	return INF if intersection==null else camera.project_ray_origin(screen).distance_to(global_transform*Vector3(intersection))
func kick():
	clicks+=1
	velocity+=Vector2(.33,-1.05 if clicks%2 else 1.05)
	velocity=velocity.limit_length(1.8);set_process(true)
func _process(delta:float):
	# Exact underdamped oscillator: stable even when the browser drops frames.
	var dt=minf(delta,.25);var w=sqrt(OMEGA*OMEGA-DAMP*DAMP);var co=cos(w*dt);var si=sin(w*dt);var e=exp(-DAMP*dt)
	var previous=angle
	angle=e*(previous*co+(velocity+DAMP*previous)*si/w)
	velocity=e*(velocity*co-(DAMP*velocity+OMEGA*OMEGA*previous)*si/w)
	var bend=Vector2(-angle.y,angle.x)*.22
	ride.position=Vector3(bend.x,TOP,bend.y);ride.rotation=Vector3(angle.x,0.,angle.y);spring_mat.set_shader_parameter("bend",bend);_update_spring(bend)
	if angle.length()<.001 and velocity.length()<.012:
		angle=Vector2.ZERO;velocity=Vector2.ZERO;ride.position=Vector3(0,TOP,0);ride.rotation=Vector3.ZERO;spring_mat.set_shader_parameter("bend",Vector2.ZERO);_update_spring(Vector2.ZERO);set_process(false)

func _update_spring(bend:Vector2):
	# An affine spring deformation keeps a single stable GPU geometry buffer;
	# the visible top moves with the bench while the bottom remains attached.
	var slope=bend/(TOP-.101)
	spring.transform=Transform3D(Basis(Vector3.RIGHT,Vector3(slope.x,1.,slope.y),Vector3.BACK),Vector3(-.101*slope.x,0.,-.101*slope.y))