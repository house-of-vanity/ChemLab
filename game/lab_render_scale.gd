extends RefCounted
## Selective iPad WebKit render budget. No physics or canvas/UI scaling is
## changed. Godot 4.8 Compatibility supports a distinct internal GLES3
## framebuffer with bilinear upscale; the root render target stays full size.
const IPAD_SCALE=.65

static func is_ipad_webkit(user_agent:String,platform:String,touch_points:int)->bool:
	var ua=user_agent.to_lower();var pf=platform.to_lower()
	if not ua.contains("applewebkit"):return false
	# iPadOS defaults to desktop-site identity (Macintosh/MacIntel), but
	# unlike a desktop Mac the iPad advertises multiple touch points.
	return ua.contains("ipad") or (touch_points>1 and (ua.contains("macintosh") or pf.begins_with("mac")))

static func selection(user_agent:String,platform:String,touch_points:int,override:String="")->float:
	if not is_ipad_webkit(user_agent,platform,touch_points):return 1.
	# User-visible reversible A/B on the same build; no saved setting needed.
	match override:
		"100":return 1.
		"50":return .5
		"65":return .65
	return IPAD_SCALE

static func apply(viewport:Viewport)->void:
	if not OS.has_feature("web") or RenderingServer.get_current_rendering_method()!="gl_compatibility":return
	var ua=str(JavaScriptBridge.eval("navigator.userAgent || ''"))
	var platform=str(JavaScriptBridge.eval("navigator.platform || ''"))
	var touches=int(JavaScriptBridge.eval("navigator.maxTouchPoints || 0"))
	var override=str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('render_scale') || ''"))
	var scale=selection(ua,platform,touches,override)
	viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=scale
	print("LAB_RENDER_SCALE ",roundi(viewport.scaling_3d_scale*100),"% iPad WebKit=",is_ipad_webkit(ua,platform,touches)," output=",DisplayServer.window_get_size())

static func hud_line(viewport:Viewport)->String:
	var output=DisplayServer.window_get_size()
	# The root ViewportTexture size is the actual render target, which may
	# differ slightly from backing dimensions due to viewport aspect rules.
	var target=Vector2(output)
	var texture=viewport.get_texture()
	if texture!=null and texture.get_size().x>0 and texture.get_size().y>0:target=texture.get_size()
	var scale=viewport.scaling_3d_scale
	# 4.8 renderer computes internal_size from target_size*scale. Label the
	# derived value as approximate rather than claiming GPU readback.
	return "3D %d%% ~%dx%d / %dx%d"%[roundi(scale*100),int(target.x*scale),int(target.y*scale),output.x,output.y]
