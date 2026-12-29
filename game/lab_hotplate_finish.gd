extends RefCounted
## Compact deterministic material maps, original artwork. Shared by raster and
## RT: RGB normal, alpha roughness in one 128x128 texture (plus albedo).
const SIZE=128
const AUTHORED=preload("res://lab_authored_materials.gd")
static var cache:Dictionary={}
static func maps(kind:String)->Array:
	if cache.has(kind):return cache[kind]
	var authored=AUTHORED.maps("heater_ceramic" if kind=="ceramic" else "brushed_metal")
	if not authored.is_empty():cache[kind]=authored;return authored
	var ceramic=kind=="ceramic"
	var rng=RandomNumberGenerator.new();rng.seed=2477 if ceramic else 9171
	var scratches:Array=[]
	for i in 23:
		var a=Vector2(rng.randf(),rng.randf());var b=a+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.04,.31)
		scratches.append([a,b,rng.randf_range(.002,.006),rng.randf_range(.3,1.)])
	var noise=FastNoiseLite.new();noise.seed=419 if ceramic else 118;noise.frequency=.055
	var fine=FastNoiseLite.new();fine.seed=812;fine.frequency=.46
	var albedo=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	var packed=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	var height=PackedFloat32Array();height.resize(SIZE*SIZE)
	var rough=PackedFloat32Array();rough.resize(SIZE*SIZE)
	for y in SIZE:
		for x in SIZE:
			var p=Vector2(float(x),float(y))/float(SIZE-1)
			var n=noise.get_noise_2d(x,y);var grain=fine.get_noise_2d(x,y)
			var line=0.
			for s in scratches:
				var a:Vector2=s[0];var ab=Vector2(s[1])-a
				var distance=(p-a-ab*clampf((p-a).dot(ab)/maxf(1e-8,ab.length_squared()),0.,1.)).length()
				line=maxf(line,(1.-smoothstep(float(s[2])*.27,float(s[2]),distance))*float(s[3]))
			var radius=(p-Vector2(.51,.48)).length()
			var rings=exp(-pow((radius-.29-.012*n)*52.,2.))*.65+exp(-pow((radius-.19-.018*n)*37.,2.))*.32 if ceramic else 0.
			var stain=clampf(rings*(.65+.30*n)+maxf(0.,n-.12)*.38,0.,.85)
			var clean=Color(.96,.96,.96).lerp(Color(.72,.58,.43),stain*.37 if ceramic else stain*.16)
			var value=clean*(.97+.026*grain+.04*n)
			value=value.lerp(Color(.82,.83,.80) if ceramic else Color(.87,.86,.81),line*(.10 if ceramic else .27))
			value.a=1.;albedo.set_pixel(x,y,value)
			height[y*SIZE+x]=grain*.009+n*.014-line*.026
			rough[y*SIZE+x]=clampf((.32 if ceramic else .48)+stain*.34+grain*.07-line*.17,.14,.86)
	for y in SIZE:
		for x in SIZE:
			var dx=height[y*SIZE+mini(x+1,SIZE-1)]-height[y*SIZE+maxi(x-1,0)]
			var dy=height[mini(y+1,SIZE-1)*SIZE+x]-height[maxi(y-1,0)*SIZE+x]
			var n=Vector3(-dx*11.,-dy*11.,1.).normalized()
			packed.set_pixel(x,y,Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,rough[y*SIZE+x]))
	albedo.generate_mipmaps();packed.generate_mipmaps()
	var result=[ImageTexture.create_from_image(albedo),ImageTexture.create_from_image(packed)]
	cache[kind]=result;return result
static func material(kind:String,color:Color,scale:float,metallic:float=0.)->StandardMaterial3D:
	var textures=maps(kind);var m=StandardMaterial3D.new()
	m.albedo_color=color;m.albedo_texture=textures[0];m.metallic=metallic
	m.normal_enabled=true;m.normal_texture=textures[1];m.normal_scale=.70
	m.roughness=1.;m.roughness_texture=textures[1];m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	m.uv1_triplanar=true;m.uv1_scale=Vector3.ONE*scale;m.uv1_offset=Vector3.ONE*.5
	m.set_meta("rt_worn_hotplate",true)
	return m
