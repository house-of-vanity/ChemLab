extends RefCounted
## One shared quad/material per style, two small Label3D glyph meshes at most.
## The readable world-size is independent of any hose length. The optional
## close cap only runs on camera/geometry changes, never a screen layout pass.
const SCI=preload("res://lab_scientific_display.gd")
const FONT_SIZE=24
const WORLD_PIXEL=.0067
const MAX_CLOSE_PX=16.
const PAD_X=.052
const PAD_Y=.035
static var quad:QuadMesh
static var flat:Material
static var billboard_flat:StandardMaterial3D
static var valve_plates:Dictionary={}

static func style_label(label:Label3D,billboard=false):
	label.font=SCI.font();label.font_size=FONT_SIZE;label.pixel_size=WORLD_PIXEL;label.shaded=false
	label.outline_size=2;label.outline_modulate=Color("19242d");label.no_depth_test=false;label.double_sided=false
	label.render_priority=2;label.billboard=BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func make_plate(parent:Node3D,billboard=false)->MeshInstance3D:
	if quad==null:quad=QuadMesh.new();quad.size=Vector2.ONE
	var material= billboard_flat if billboard else flat
	if material==null:
		if billboard:
			var fallback=StandardMaterial3D.new();fallback.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			fallback.albedo_color=Color(.045,.085,.11,.84);fallback.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			fallback.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED;fallback.cull_mode=BaseMaterial3D.CULL_DISABLED;fallback.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
			material=fallback;billboard_flat=material
		else:
			var rounded=Shader.new()
			rounded.code="""shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
void fragment(){
 vec2 p=abs(UV-vec2(.5));
 vec2 q=p-vec2(.425,.365);
 float d=length(max(q,vec2(0.)) / vec2(.075,.135));
 ALBEDO=vec3(.045,.085,.11);
 ALPHA=.84*(1.-smoothstep(.88,1.,d));
}"""
			var panel=ShaderMaterial.new();panel.shader=rounded;material=panel;flat=material
		material.render_priority=-2
	var plate=MeshInstance3D.new();plate.mesh=quad;plate.material_override=material;plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(plate);plate.position.z=-.012
	return plate

static func text_extent(text:String,font:Font)->Vector2:
	var lines=text.split("\n");var width=0.
	for line in lines:width=maxf(width,font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE).x)
	return Vector2(width,font.get_height(FONT_SIZE)*lines.size())*WORLD_PIXEL

static func fit_plate(plate:MeshInstance3D,width:float,height:float):
	plate.scale=Vector3(width+PAD_X*2.,height+PAD_Y*2.,1.)

static func scale_to_camera(group:Node3D,camera:Camera3D):
	if camera==null:return
	var depth=-(camera.global_transform.affine_inverse()*group.global_position).z
	if depth<=.05:return
	var height=camera.get_viewport().get_visible_rect().size.y
	var projected=FONT_SIZE*WORLD_PIXEL*height/maxf(.001,depth*2.*tan(deg_to_rad(camera.fov)*.5))
	var factor=minf(1.,MAX_CLOSE_PX/maxf(.001,projected))
	group.scale=Vector3.ONE*factor

static func valve_material(status:String)->StandardMaterial3D:
	var state="open" if status=="OPEN" else ("held" if status.contains("HELD") else "closed")
	if not valve_plates.has(state):
		var m=StandardMaterial3D.new();m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color=Color(.15,.31,.23,.78) if state=="open" else (Color(.35,.25,.12,.78) if state=="held" else Color(.36,.15,.17,.78))
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED;m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.render_priority=-2
		valve_plates[state]=m
	return valve_plates[state]
