extends RefCounted
## NVIDIA fork's custom RT shaders currently use a texture2D-only bindless
## table. Preserve exact voxel data in a horizontal 2D atlas, sampled with
## XY bilinear interpolation and explicit Z interpolation in the shader.
static var native_render_active=false
static var native_detail=0
static var native_fast_optics=false
static func fork_available()->bool:
	return not OS.has_feature("web") and Engine.has_singleton("Streamline") and ClassDB.class_has_method(&"Environment",&"set_pathtracing_enabled")

static var cached_profile=""
static func installed_desktop()->bool:return OS.has_feature("chemlab_nvidia_desktop") and not OS.has_feature("web")
static func hardware_rt()->bool:
	# Stock Web templates omit RenderingDevice entirely, including at parse time.
	# Resolve the desktop-only capability dynamically so shared callers compile.
	if OS.has_feature("web") or not RenderingServer.has_method(&"get_rendering_device") or not ClassDB.class_exists(&"RenderingDevice"):
		return false
	var rd=RenderingServer.call(&"get_rendering_device")
	if rd==null or not ClassDB.class_has_integer_constant(&"RenderingDevice",&"SUPPORTS_RAYTRACING_PIPELINE"):
		return false
	var feature=ClassDB.class_get_integer_constant(&"RenderingDevice",&"SUPPORTS_RAYTRACING_PIPELINE")
	return bool(rd.call(&"has_feature",feature)) and RenderingServer.get_current_rendering_method()=="forward_plus"
static func prefer_native_supported()->bool:
	if not fork_available() or not hardware_rt():return false
	var vendor=RenderingServer.get_video_adapter_vendor().to_lower()
	if not vendor.contains("nvidia"):return false
	var stream=Engine.get_singleton("Streamline")
	var sr=ClassDB.class_get_integer_constant(&"Streamline",&"STREAMLINE_CAPABILITY_DLSS")
	return stream.has_method("get_capability") and bool(stream.call("get_capability",sr))
static func profile()->String:
	if not cached_profile.is_empty():return cached_profile
	var args=OS.get_cmdline_user_args()
	if OS.has_feature("web") or not fork_available():cached_profile="stock"
	elif "--safe-raster" in args:cached_profile="raster"
	elif "--raytrace-preview" in args:cached_profile="legacy" if hardware_rt() else "raster"
	elif "--nvidia-pt-preview" in args or "--nvidia-pt-smoke" in args:cached_profile="native" if hardware_rt() else "raster"
	elif installed_desktop():
		var cfg=ConfigFile.new();cfg.load("user://renderer-profile.cfg")
		var preference=str(cfg.get_value("renderer","mode","auto"))
		if preference=="raster":cached_profile="raster"
		elif preference=="legacy":cached_profile="legacy" if hardware_rt() else "raster"
		elif prefer_native_supported():cached_profile="native"
		else:cached_profile="legacy" if hardware_rt() else "raster"
	else:cached_profile="stock"
	return cached_profile
static func active()->bool:
	# Select one compatible material profile before the scene creates texture fields.
	return profile()=="native"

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
