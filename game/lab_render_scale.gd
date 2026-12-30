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

static func is_android_mobile(user_agent:String,touch_points:int)->bool:
	return touch_points>0 and user_agent.to_lower().contains("android")

# A coupled 3D-only budget. Keep the canvas/UI, textures, simulation, full
# desktop RTX renderer and direct user overrides unchanged. SSR still works
# at the lowest level; we lower the expensive step count rather than swap
# glass to an unlit/opaque material.
const MOBILE_SCALES=[1.,.90,.80,.72,.65]
const MOBILE_REFLECTIONS=[24,16,12,8,8]
const SAMPLE_WINDOW=2.
const LOWER_FPS=28.
const RAISE_FPS=43.
var mobile=false
var ipad=false
var active=false
var auto_scale=false
var auto_reflection=false
var level=1
var scale=1.
var reflection_steps=24
var sample_time=0.
var sample_frames=0
var slow_windows=0
var fast_windows=0
var settle=2.

static func parse_scale(override:String)->float:
	if not override.is_valid_int():return 0.
	var pct=int(override)
	return float(pct)*.01 if pct in [40,50,65,72,80,90,100,125,150] else 0.

static func selection(user_agent:String,platform:String,touch_points:int,override:String="")->float:
	var explicit=parse_scale(override)
	if explicit>0.:return explicit
	if is_ipad_webkit(user_agent,platform,touch_points):return IPAD_SCALE
	if is_android_mobile(user_agent,touch_points):return MOBILE_SCALES[1]
	return 1.

func configure(viewport:Viewport):
	if not OS.has_feature("web") or RenderingServer.get_current_rendering_method()!="gl_compatibility":return
	active=true
	var ua=str(JavaScriptBridge.eval("navigator.userAgent || ''"))
	var platform=str(JavaScriptBridge.eval("navigator.platform || ''"))
	var touches=int(JavaScriptBridge.eval("navigator.maxTouchPoints || 0"))
	var override=str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('render_scale') || ''"))
	var reflect_override=str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('reflection_steps') || ''"))
	mobile=is_android_mobile(ua,touches)
	ipad=is_ipad_webkit(ua,platform,touches)
	auto_scale=mobile and parse_scale(override)<=0.
	auto_reflection=mobile and not (reflect_override.is_valid_int() and int(reflect_override) in [0,8,12,16,24,32,48])
	scale=selection(ua,platform,touches,override)
	reflection_steps=MOBILE_REFLECTIONS[level] if mobile else 24
	if reflect_override.is_valid_int() and int(reflect_override) in [0,8,12,16,24,32,48]:reflection_steps=int(reflect_override)
	apply_current(viewport)
	print("LAB_RENDER_SCALE ",roundi(scale*100),"% iPad WebKit=",is_ipad_webkit(ua,platform,touches)," Android adaptive=",mobile," output=",DisplayServer.window_get_size())

func apply_current(viewport:Viewport):
	viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	if not is_equal_approx(viewport.scaling_3d_scale,scale):viewport.scaling_3d_scale=scale
	RenderingServer.global_shader_parameter_set("lab_reflection_steps",reflection_steps)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.chemlabRenderBudget="+JSON.stringify({"scale":scale,"reflection_steps":reflection_steps,"level":level,"automatic":auto_scale or auto_reflection}))

func apply_preset(viewport:Viewport,quality:int):
	if quality==1:
		configure(viewport)
		if ipad:select_reflections(viewport,12)
		return
	var scales=[50,100,100,125] if not (mobile or ipad) else [40,65,80,100]
	var steps=[0,24,24,48]
	select_scale(viewport,scales[quality])
	select_reflections(viewport,steps[quality])
func select_scale(viewport:Viewport,pct:int):
	auto_scale=mobile and pct==0
	scale=MOBILE_SCALES[level] if auto_scale else float(pct)*.01
	reset_sample(2.)
	apply_current(viewport)

func select_reflections(viewport:Viewport,steps:int):
	auto_reflection=mobile and steps<0
	reflection_steps=MOBILE_REFLECTIONS[level] if auto_reflection else steps
	reset_sample(2.)
	apply_current(viewport)

func reset_sample(wait:float=0.):
	sample_time=0.;sample_frames=0;slow_windows=0;fast_windows=0;settle=wait

# Two consistently slow windows before dropping; five fast windows before
# recovery. This prevents quality flicker or allocations every frame.
func assess(fps:float)->bool:
	if fps<LOWER_FPS:
		slow_windows+=1;fast_windows=0
	elif fps>RAISE_FPS:
		fast_windows+=1;slow_windows=0
	else:
		slow_windows=0;fast_windows=0
	var new_level=level
	if slow_windows>=2:new_level=mini(level+1,MOBILE_SCALES.size()-1)
	elif fast_windows>=5:new_level=maxi(0,level-1)
	if new_level==level:return false
	level=new_level
	if auto_scale:scale=MOBILE_SCALES[level]
	if auto_reflection:reflection_steps=MOBILE_REFLECTIONS[level]
	reset_sample(2.)
	return true

func update(viewport:Viewport,delta:float):
	if not active or not mobile or not (auto_scale or auto_reflection):return
	# Inactive tabs deliver huge deltas. Never lower quality because the
	# browser deliberately suspended rendering.
	if delta>.3 or delta<=0.:
		reset_sample(1.)
		return
	if settle>0.:
		settle=maxf(0.,settle-delta)
		return
	sample_time+=delta;sample_frames+=1
	if sample_time<SAMPLE_WINDOW:return
	var fps=float(sample_frames)/sample_time
	sample_time=0.;sample_frames=0
	if bool(JavaScriptBridge.eval("document.hidden")):
		reset_sample(1.)
		return
	if assess(fps):
		apply_current(viewport)
		print("LAB_WEB_ADAPTIVE ",roundi(fps)," FPS -> ",roundi(scale*100),"% / ",reflection_steps," reflection steps")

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
