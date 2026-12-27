extends RefCounted
## Shared low-cost optical styling. Scene quantities remain in the solver.
const GLASS_SHADER = preload("res://shaders/lab_glass.gdshader")
static var _studio: ImageTexture
static var _sky: Sky

static func realistic() -> bool:
	# Runtime owner toggles this property; default is neutral presentation.
	return LabShell.get("realistic_view") != false

static func watch_mode(owner:Node,callback:Callable)->void:
	if not LabShell.has_signal("visual_mode_changed"):return
	LabShell.connect("visual_mode_changed",callback)
	owner.tree_exiting.connect(func():
		if LabShell.is_connected("visual_mode_changed",callback):LabShell.disconnect("visual_mode_changed",callback),CONNECT_ONE_SHOT)

static func glass(tint: Color = Color(.96,.98,1.,.04), edge: float = .46) -> ShaderMaterial:
	var m=ShaderMaterial.new();m.shader=GLASS_SHADER;m.render_priority=3
	m.set_shader_parameter("glass_tint",Vector3(tint.r,tint.g,tint.b));m.set_shader_parameter("face_alpha",tint.a);m.set_shader_parameter("edge_alpha",edge)
	return m

## Standard-material fallback for dynamic tint controls. Never uses screen refraction.
static func glass_standard(tint: Color) -> StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=tint;m.roughness=.08;m.metallic=0.;m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.disable_receive_shadows=true;m.render_priority=3
	m.rim_enabled=true;m.rim=.6;m.rim_tint=0.
	return m

static func liquid(color: Color = Color(.9,.95,.98,.28)) -> StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=color;m.roughness=.10;m.metallic=0.;m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.render_priority=1;m.rim_enabled=true;m.rim=.17;m.rim_tint=0.
	return m

static func neutral_liquid(alpha:float=.32)->Color:
	return Color(.88,.94,.96,alpha)

## Procedural studio radiance: broad, neutral softboxes rather than external HDRI.
## Generated only once, then reused. Static sky reflections, no per-frame probes.
static func studio_texture()->ImageTexture:
	if _studio != null:return _studio
	var im=Image.create_empty(128,64,false,Image.FORMAT_RGBAF)
	for y in 64:
		var v=(float(y)+.5)/64.
		for x in 128:
			var u=(float(x)+.5)/128.
			var c=Color(.13,.16,.20,1.).lerp(Color(.38,.39,.39,1.),smoothstep(.2,.8,v))
			var dx=abs(u-.20);dx=minf(dx,1.-dx)
			var soft=exp(-pow(dx/.055,4.)-pow((v-.39)/.22,4.))
			var dx2=abs(u-.66);dx2=minf(dx2,1.-dx2)
			var rim=exp(-pow(dx2/.028,4.)-pow((v-.44)/.28,4.))
			c+=Color(.96,.98,1.,0.)*(soft*3.0+rim*2.0)
			im.set_pixel(x,y,c)
	_studio=ImageTexture.create_from_image(im)
	return _studio

static func studio_sky()->Sky:
	if _sky!=null:return _sky
	var p=PanoramaSkyMaterial.new();p.panorama=studio_texture()
	_sky=Sky.new();_sky.sky_material=p;_sky.radiance_size=Sky.RADIANCE_SIZE_128
	return _sky
static func studio(environment:Environment)->void:
	# Immutable radiance is shared by all scenes instead of regenerating the cubemap.
	environment.sky=studio_sky();environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color(.91,.94,.98);environment.ambient_light_energy=.55
