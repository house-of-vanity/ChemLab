extends MeshInstance3D
## One native screen-space ribbon silhouette pass per active logical object, not a framebuffer
## postprocess or an inflated hull (which would fill transparent glass).
## The edge topology is welded/cached from the very same visible triangles
## used for picking. Only the view-dependent front/back edge set changes.
const PICKING=preload("res://lab_picking.gd")
const HOVER=Color(.73,.88,1.,.94)
const SELECTED=Color(.40,.97,.72,.98)
const HOLD_AMBER=Color(1.,.61,.045,.94)
const HOLD_ARMED=Color(.05,1.,.78,1.)
const DEFAULT_WIDTH=2.5
var source:MeshInstance3D
var geometry_signature=[]
var eye_last=Vector3(INF,INF,INF)
var topology:Dictionary={}
var line_material:StandardMaterial3D
var edge_count=0
var last_update_msec=0
var sources:Array=[]
var group_root:Node3D
var ribbon_material:ShaderMaterial
var line_width=DEFAULT_WIDTH
var mask_view:SubViewport
var mask_camera:Camera3D
var mask_layer:CanvasLayer
var mask_rect:ColorRect
var mask_mat:ShaderMaterial
var mask_white:StandardMaterial3D
var mask_proxies:Array[MeshInstance3D]=[]
var mask_pose=Transform3D.IDENTITY
var mask_projection=[]
var mask_has_frame=false
var last_depth_ribbon=false


func _ready():
	name="Object silhouette"
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line_material=StandardMaterial3D.new()
	line_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	line_material.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	line_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	line_material.render_priority=5
	line_material.albedo_color=HOVER
	# Expand each cached contour segment to a constant configurable screen-pixel ribbon in
	# clip space. One draw call, no fullscreen buffers or extra geometry passes.
	var shader=Shader.new()
	shader.code="""shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float width_px = 2.5;
uniform vec4 tint : source_color = vec4(0.73,0.88,1.0,0.94);
void vertex() {
	vec4 here = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX,1.0);
	vec4 there = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(CUSTOM0.xyz,1.0);
	vec2 difference = (there.xy/max(abs(there.w),0.0001) - here.xy/max(abs(here.w),0.0001))*VIEWPORT_SIZE;
	vec2 offset = vec2(-difference.y,difference.x)/max(length(difference),0.0001);
	here.xy += (width_px/VIEWPORT_SIZE)*offset*UV.x*here.w;
	POSITION = here;
}
void fragment() { ALBEDO=tint.rgb; ALPHA=tint.a; }
"""
	ribbon_material=ShaderMaterial.new();ribbon_material.shader=shader;ribbon_material.render_priority=5
	material_override=ribbon_material
	if not OS.has_feature("web"):build_union_mask()
	hide()

func build_union_mask():
	# One depth-consistent, opaque mask of ALL selected visible meshes.
	# Dilation happens only outside the union, not around each component.
	mask_view=SubViewport.new();mask_view.name="Selection union mask"
	mask_view.own_world_3d=true;mask_view.transparent_bg=true;mask_view.gui_disable_input=true
	mask_view.size=Vector2i(16,16);mask_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	mask_view.msaa_3d=Viewport.MSAA_DISABLED;add_child(mask_view)
	mask_camera=Camera3D.new();mask_view.add_child(mask_camera);mask_camera.make_current()
	mask_white=StandardMaterial3D.new();mask_white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mask_white.albedo_color=Color.WHITE;mask_white.cull_mode=BaseMaterial3D.CULL_DISABLED
	mask_layer=CanvasLayer.new();mask_layer.layer=1;add_child(mask_layer)
	mask_rect=ColorRect.new();mask_rect.mouse_filter=Control.MOUSE_FILTER_IGNORE;mask_layer.add_child(mask_rect);mask_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform sampler2D union_mask : filter_linear, repeat_disable;
uniform vec4 tint : source_color=vec4(1.,.61,.045,.94);
uniform float width_px=4.;
void fragment(){
	vec2 d=SCREEN_PIXEL_SIZE*width_px;
	float center=texture(union_mask,UV).a;
	float outer=center;
	for(int i=0;i<8;i++){
		float a=float(i)*.7853981634;
		vec2 delta=vec2(cos(a),sin(a))*d;
		outer=max(outer,texture(union_mask,clamp(UV+delta,vec2(.001),vec2(.999))).a);
	}
	float edge=clamp(outer-center,0.,1.);
	COLOR=vec4(tint.rgb,tint.a*smoothstep(.04,.75,edge));
}
"""
	mask_mat=ShaderMaterial.new();mask_mat.shader=shader;mask_mat.set_shader_parameter("union_mask",mask_view.get_texture());mask_rect.material=mask_mat
	mask_rect.hide()
	visibility_changed.connect(func():
		if mask_rect!=null:
			mask_rect.visible=visible
			if not visible:mask_view.render_target_update_mode=SubViewport.UPDATE_DISABLED)

func sync_union_mask(members:Array,camera:Camera3D,changed:bool):
	var size=Vector2i(camera.get_viewport().get_visible_rect().size*.75)
	size.x=maxi(16,size.x);size.y=maxi(16,size.y)
	var proj=[camera.projection,camera.fov,camera.size,camera.near,camera.far,camera.keep_aspect,camera.h_offset,camera.v_offset,camera.frustum_offset]
	var moved=not mask_pose.is_equal_approx(camera.global_transform) or mask_projection!=proj
	var resized=mask_view.size!=size
	if changed or mask_proxies.size()!=members.size():
		for proxy in mask_proxies:proxy.queue_free()
		mask_proxies.clear()
		for member in members:
			var proxy=MeshInstance3D.new();proxy.mesh=member.mesh;proxy.material_override=mask_white;proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;proxy.set_meta("outline_proxy",true);mask_view.add_child(proxy);proxy.global_transform=member.global_transform;mask_proxies.append(proxy)
		changed=true
	for i in members.size():
		var proxy=mask_proxies[i]
		if not proxy.global_transform.is_equal_approx(members[i].global_transform):proxy.global_transform=members[i].global_transform;changed=true
	if resized:mask_view.size=size
	if moved or resized or changed or not mask_has_frame:
		mask_camera.projection=camera.projection;mask_camera.fov=camera.fov;mask_camera.size=camera.size;mask_camera.near=camera.near;mask_camera.far=camera.far;mask_camera.keep_aspect=camera.keep_aspect;mask_camera.h_offset=camera.h_offset;mask_camera.v_offset=camera.v_offset;mask_camera.frustum_offset=camera.frustum_offset
		mask_camera.global_transform=camera.global_transform;mask_pose=camera.global_transform;mask_projection=proj
		mask_view.render_target_update_mode=SubViewport.UPDATE_ONCE;mask_has_frame=true
	mask_rect.show()


static func edge_topology(instance:MeshInstance3D)->Dictionary:
	var faces=PICKING.triangles(instance)
	var signature:Variant=instance.get_meta("pick_signature",[])
	if instance.get_meta("outline_signature",[])==signature and instance.has_meta("outline_topology"):
		return instance.get_meta("outline_topology")
	var ids:Dictionary={};var verts=PackedVector3Array();var normals=PackedVector3Array();var centers=PackedVector3Array();var edges:Dictionary={}
	for i in range(0,faces.size()-2,3):
		var a=faces[i];var b=faces[i+1];var c=faces[i+2]
		# Godot uses clockwise front faces. The sign matters for open rims.
		var normal=(c-a).cross(b-a)
		if normal.length_squared()<1e-14:continue
		var face=normals.size();normals.append(normal.normalized());centers.append((a+b+c)/3.)
		var corners=PackedInt32Array()
		for p in [a,b,c]:
			# Imported meshes duplicate UV seams and normal splits. Weld just
			# those coordinates, not nearby inner/outer glass surfaces.
			var key=Vector3i(roundi(p.x*100000.),roundi(p.y*100000.),roundi(p.z*100000.))
			if not ids.has(key):ids[key]=verts.size();verts.append(p)
			corners.append(ids[key])
		for j in 3:
			var v=corners[j];var w=corners[(j+1)%3]
			if v==w:continue
			var key=Vector2i(mini(v,w),maxi(v,w))
			if not edges.has(key):edges[key]=[]
			edges[key].append(face)
	var result={"verts":verts,"normals":normals,"centers":centers,"edges":edges}
	instance.set_meta("outline_signature",signature);instance.set_meta("outline_topology",result)
	return result

static func silhouette_lines(data:Dictionary,eye:Vector3)->PackedVector3Array:
	var verts:PackedVector3Array=data["verts"];var normals:PackedVector3Array=data["normals"];var centers:PackedVector3Array=data["centers"]
	var edges:Dictionary=data["edges"]
	var front=PackedByteArray();front.resize(normals.size())
	for i in normals.size():front[i]=1 if normals[i].dot(eye-centers[i])>=0. else 0
	var lines=PackedVector3Array()
	for e in edges:
		var faces:Array=edges[e];var has_front=false;var has_back=false
		for f in faces:
			if front[f]!=0:has_front=true
			else:has_back=true
		# Open glass has legitimate rim boundaries. Welded shared coplanar
		# triangles are not drawn, so there is no wireframe or internal grid.
		if not (has_front and (has_back or faces.size()==1)):continue
		for index in [e.x,e.y]:
			var v=verts[index]
			# Tiny shift toward camera avoids depth fighting with the surface
			# itself, whilst preserving occlusion by nearer real geometry.
			lines.append(v+(eye-v)*.00008)
	return lines

func set_tint(tint:Color):
	# Keep the old public color field for inspector diagnostics/tests.
	if line_material.albedo_color!=tint:line_material.albedo_color=tint
	if ribbon_material.get_shader_parameter("tint")!=tint:ribbon_material.set_shader_parameter("tint",tint)
	if mask_mat!=null:mask_mat.set_shader_parameter("tint",tint)
func set_width(value:float):
	if not is_equal_approx(line_width,value):
		line_width=value;ribbon_material.set_shader_parameter("width_px",value);
		if mask_mat!=null:mask_mat.set_shader_parameter("width_px",value)
func clear_group():
	hide();source=null;sources.clear();group_root=null;geometry_signature=[];eye_last=Vector3(INF,INF,INF)
	if mask_rect!=null:mask_rect.hide();mask_has_frame=false
func show_target(target:MeshInstance3D,camera:Camera3D,selected:bool=false):
	if not is_instance_valid(target):clear_group();return
	show_group([target],target,camera,selected)
func show_group(parts:Array,root:Node3D,camera:Camera3D,selected:bool=false,width:float=DEFAULT_WIDTH,tint_override:Variant=null,force_depth_ribbon=false):
	if not is_instance_valid(root) or not is_instance_valid(camera):clear_group();return
	var members:Array=[];var transforms:Array=[];var signature:Array=[]
	var inv=root.global_transform.affine_inverse()
	# Only cached members of the active object; never traverse the scene.
	for candidate in parts:
		if not is_instance_valid(candidate) or not candidate.is_visible_in_tree() or candidate.mesh==null:continue
		# Direct children retain an exact local transform even while their
		# apparatus moves. Avoid float-noise invalidation of the edge cache.
		var relative:Transform3D=Transform3D.IDENTITY
		if candidate!=root:
			relative=candidate.transform if candidate.get_parent()==root else inv*candidate.global_transform
		members.append(candidate);transforms.append(relative)
		signature.append([candidate.get_instance_id(),candidate.mesh.get_instance_id(),relative])
	if members.is_empty():clear_group();return
	var changed=group_root!=root or signature.size()!=geometry_signature.size() or force_depth_ribbon!=last_depth_ribbon
	last_depth_ribbon=force_depth_ribbon
	if not changed:
		for i in signature.size():
			if signature[i][0]!=geometry_signature[i][0] or signature[i][1]!=geometry_signature[i][1] or not signature[i][2].is_equal_approx(geometry_signature[i][2]):
				changed=true;break
	if changed:
		group_root=root;sources=members;source=members[0];geometry_signature=signature;eye_last=Vector3(INF,INF,INF)
		last_update_msec=0
	if mask_view!=null and not force_depth_ribbon:
		set_width(width);mask_mat.set_shader_parameter("width_px",width)
		set_tint(tint_override if tint_override is Color else (SELECTED if selected else HOVER))
		visible=true;edge_count=members.size();sync_union_mask(members,camera,changed);return
	global_transform=root.global_transform
	var eye=root.to_local(camera.global_position);var now=Time.get_ticks_msec()
	if not eye_last.is_finite() or (now-last_update_msec>=33 and eye.distance_squared_to(eye_last)>maxf(.000004,eye.length_squared()*.000001)):
		last_update_msec=now;eye_last=eye
		var vertices=PackedVector3Array();var uv=PackedVector2Array();var other=PackedFloat32Array()
		edge_count=0
		for i in members.size():
			var instance:MeshInstance3D=members[i];var transform:Transform3D=transforms[i]
			var lines=silhouette_lines(edge_topology(instance),transform.affine_inverse()*eye)
			edge_count+=int(lines.size()/2)
			for k in range(0,lines.size(),2):
				var a:Vector3=transform*lines[k];var b:Vector3=transform*lines[k+1]
				# Endpoint-relative side changes sign at the other end.
				for item in [[a,b,-1.],[a,b,1.],[b,a,-1.],[a,b,-1.],[b,a,-1.],[b,a,1.]]:
					var opposite:Vector3=item[1];vertices.append(item[0]);uv.append(Vector2(item[2],0.));other.append_array(PackedFloat32Array([opposite.x,opposite.y,opposite.z,0.]))
		var ribbons=ArrayMesh.new()
		if not vertices.is_empty():
			var arrays=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_CUSTOM0]=other
			var flags=Mesh.ARRAY_FORMAT_CUSTOM0 | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			ribbons.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},flags)
		mesh=ribbons
	set_width(width)
	set_tint(tint_override if tint_override is Color else (SELECTED if selected else HOVER))
	visible=edge_count>0
	# Large support equipment uses the actual depth-tested ribbon, not a
	# fullscreen mask that could silhouette through every foreground vessel.
	if force_depth_ribbon and mask_rect!=null:
		mask_rect.hide();mask_view.render_target_update_mode=SubViewport.UPDATE_DISABLED;mask_has_frame=false
