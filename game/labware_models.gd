extends RefCounted
## CC0 Tevy models with their authored liquid removed. The inner profile is
## normalized from actual inner-wall vertices, not an unrelated cylinder.
const ASSETS=preload("res://lab_assets.gd")
const PATHS=["res://assets/labware/beaker.glb","res://assets/labware/flask.glb","res://assets/labware/tube.glb","res://assets/labware/receiver.glb"]
static func has_asset(kind:int)->bool:
	return kind>=0 and kind<PATHS.size()
static func rim_radius(kind:int,r:float)->float:
	return r*[.98,.342,.999,.425][kind]
static func inner_profile(kind:int,r:float,h:float)->PackedVector2Array:
	var curves=[
		[[.0162,.860],[.0203,.910],[.0426,.933],[.9634,.933]],
		[[.0834,.0005],[.0898,.227],[.1096,.442],[.1405,.631],[.1813,.786],[.2303,.896],[.2840,.956],[.3400,.964],[.3942,.918],[.4449,.820],[.4880,.676],[.5224,.497],[.5487,.268],[.5883,.263],[.9880,.263]],
		[[.0068,.0005],[.0092,.254],[.0159,.483],[.0265,.665],[.0399,.782],[.0551,.823],[.9932,.823]],
		[[.0150,.838],[.0197,.934],[.0469,.950],[.0901,.919],[.6463,.453],[.7036,.353],[.7636,.325],[.9850,.325]]
	]
	var out=PackedVector2Array()
	if not has_asset(kind):return out
	for p in curves[kind]:out.append(Vector2(float(p[0])*h,float(p[1])*r*.97))
	return out
static func build_shell(parent:Node3D,kind:int,r:float,h:float,glass:Material)->MeshInstance3D:
	if not has_asset(kind):return null
	var res=ASSETS.scene(PATHS[kind])
	if res==null:return null
	var model=res.instantiate() as Node3D
	if model==null:return null
	parent.add_child(model)
	model.scale=Vector3(r,h,r)
	var mesh:MeshInstance3D=model if model is MeshInstance3D else null
	if mesh==null:
		var list=model.find_children("*","MeshInstance3D",true,false)
		if not list.is_empty():mesh=list[0]
	if mesh==null:
		model.queue_free();return null
	for i in mesh.mesh.get_surface_count():
		var material=mesh.mesh.surface_get_material(i)
		if material!=null and "glass" in material.resource_name.to_lower():mesh.set_surface_override_material(i,glass)
		elif kind==1:
			# Imported static cork is replaced by the interactive cap and vent.
			var hidden=StandardMaterial3D.new();hidden.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;hidden.albedo_color=Color(1.,1.,1.,0.);hidden.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
			mesh.set_surface_override_material(i,hidden)
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh
