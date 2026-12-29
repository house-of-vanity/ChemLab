extends RefCounted
## Optional authored texture sets; the material pipeline keeps its original
## procedural fallback unless a complete actual source set is installed.
static var cache:Dictionary={}
const ROOT="res://assets/lab_render/authored/"
static func maps(kind:String)->Array:
	if cache.has(kind):return cache[kind]
	var files=[ROOT+kind+"_albedo.png",ROOT+kind+"_normal.png",ROOT+kind+"_roughness.png"]
	for f in files:
		if not ResourceLoader.exists(f):return []
	var color_tex=load(files[0]) as Texture2D
	var normal_tex=load(files[1]) as Texture2D
	var rough_tex=load(files[2]) as Texture2D
	if color_tex==null or normal_tex==null or rough_tex==null:return []
	var normal=normal_tex.get_image();var rough=rough_tex.get_image()
	if normal==null or rough==null or normal.is_empty() or rough.is_empty():return []
	if normal.is_compressed():normal.decompress()
	if rough.is_compressed():rough.decompress()
	normal.resize(512,512,Image.INTERPOLATE_BILINEAR);rough.resize(512,512,Image.INTERPOLATE_BILINEAR)
	var packed=Image.create(512,512,false,Image.FORMAT_RGBA8)
	for y in 512:
		for x in 512:
			var n=normal.get_pixel(x,y);var r=rough.get_pixel(x,y).r
			packed.set_pixel(x,y,Color(n.r,n.g,n.b,clampf(r,.08,.98)))
	packed.generate_mipmaps(true)
	var result=[color_tex,ImageTexture.create_from_image(packed)]
	cache[kind]=result;return result
static func apply_standard(m:StandardMaterial3D,kind:String,scale:float,strength=.42)->bool:
	var t=maps(kind)
	if t.is_empty():return false
	m.albedo_texture=t[0];m.normal_enabled=true;m.normal_texture=t[1];m.normal_scale=strength
	m.roughness=1.;m.roughness_texture=t[1];m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	m.uv1_triplanar=true;m.uv1_scale=Vector3.ONE*scale;m.uv1_offset=Vector3.ONE*.5
	m.set_meta("rt_authored_triplanar",true)
	return true
static func apply_shader(m:ShaderMaterial,kind:String,scale:float,strength:float)->bool:
	var t=maps(kind)
	if t.is_empty():return false
	m.set_shader_parameter("authored_ready",true);m.set_shader_parameter("authored_albedo",t[0]);m.set_shader_parameter("authored_detail",t[1]);m.set_shader_parameter("authored_scale",scale);m.set_shader_parameter("authored_normal_strength",strength)
	m.set_meta("rt_authored_albedo",t[0]);m.set_meta("rt_authored_detail",t[1]);m.set_meta("rt_authored_scale",scale);m.set_meta("rt_authored_strength",strength)
	return true
