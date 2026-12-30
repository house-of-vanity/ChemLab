extends RefCounted
## NVIDIA fork's custom RT shaders currently use a texture2D-only bindless
## table. Preserve exact voxel data in a horizontal 2D atlas, sampled with
## XY bilinear interpolation and explicit Z interpolation in the shader.
static var native_render_active=false
static var native_detail=0
static var native_fast_optics=false
static func fork_available()->bool:
	return not OS.has_feature("web") and Engine.has_singleton("Streamline") and ClassDB.class_has_method(&"Environment",&"set_pathtracing_enabled")

static func active()->bool:
	# PT bindless and legacy custom optics use different texture types.
	# Select a material profile before the scene creates its texture fields.
	return fork_available() and ("--nvidia-pt-preview" in OS.get_cmdline_user_args() or "--nvidia-pt-smoke" in OS.get_cmdline_user_args())

static func image_from_slices(slices:Array[Image])->Image:
	assert(not slices.is_empty())
	var w=slices[0].get_width();var h=slices[0].get_height()
	var atlas=Image.create(w*slices.size(),h,false,slices[0].get_format())
	for z in slices.size():atlas.blit_rect(slices[z],Rect2i(0,0,w,h),Vector2i(z*w,0))
	return atlas

static func upload(existing:Texture,slices:Array[Image])->Texture:
	if active():
		var image=image_from_slices(slices)
		if existing is ImageTexture:
			existing.update(image);return existing
		return ImageTexture.create_from_image(image)
	var w=slices[0].get_width();var h=slices[0].get_height()
	if existing is ImageTexture3D:
		existing.update(slices);return existing
	var tex=ImageTexture3D.new();tex.create(slices[0].get_format(),w,h,slices.size(),false,slices)
	return tex
