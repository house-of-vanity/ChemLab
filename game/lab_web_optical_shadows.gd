extends Node3D
## Analytic projected transmission on the bench; never part of the physics
## world, no extra ray-traversal pass. Uses the actual material uniforms,
## source pose, fill and current light intensity. One reusable quad per vessel.
const PROJECTION=preload("res://shaders/lab_optical_projection.gdshader")
const BENCH_Y=-.043
var room:Node3D
var samples:Dictionary={}
var shadow_proxies:Dictionary={}
var shadow_materials:Dictionary={}
var shadow_elapsed=.4
var enabled=false
var elapsed=0.
var quad:PlaneMesh

func setup(owner:Node3D):
	room=owner;quad=PlaneMesh.new();quad.size=Vector2(2.,2.)

func enable(on:bool):
	enabled=on;set_process(on)
	if not on:
		for mesh:MeshInstance3D in samples.values():mesh.hide()
		for mesh:MeshInstance3D in shadow_proxies.values():
			if is_instance_valid(mesh):mesh.hide()

func _process(delta:float):
	elapsed+=delta;shadow_elapsed+=delta
	if shadow_elapsed>=.40:
		shadow_elapsed=0.;sync_transmission_casters()
	if elapsed<.125:return
	elapsed=0.;refresh()

## Raster shadow maps cannot transmit ordinary blended surfaces. Use the same
## geometry in a shadow-only pass, with alpha-hash coverage approximating
## transmitted light. Opaque caps and frames retain their normal shadows.
## This works on every receiving surface, not only the analytic bench decal.
func caster_material(opacity:float)->StandardMaterial3D:
	var bucket=clampi(roundi(opacity*32.),1,29)
	if shadow_materials.has(bucket):return shadow_materials[bucket]
	var m=StandardMaterial3D.new();m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	m.albedo_color=Color(1.,1.,1.,float(bucket)/32.);m.roughness=1.
	# One surface per shell intersection, not an opaque filled solid.
	m.cull_mode=BaseMaterial3D.CULL_BACK
	shadow_materials[bucket]=m;return m

# An unset ShaderMaterial uniform may be null rather than its shader default.
func scalar_uniform(m:ShaderMaterial,key:String,fallback:float)->float:
	var value=m.get_shader_parameter(key)
	return float(value) if value is float or value is int else fallback

func color_uniform(m:ShaderMaterial,key:String,fallback:Color)->Color:
	var value=m.get_shader_parameter(key)
	return value if value is Color else fallback

func material_opacity(source:MeshInstance3D)->float:
	var m=source.material_override
	if m==null and source.mesh!=null and source.mesh.get_surface_count()>0:m=source.get_active_material(0)
	if not m is ShaderMaterial or m.shader==null:return -1.
	if bool(m.get_meta("web_nested_core",false)):return -1.
	var shader_path=m.shader.resource_path
	if shader_path.contains("lab_glass_"):
		var ior=scalar_uniform(m,"ior",1.47);var r=(ior-1.)/maxf(ior+1.,.001)
		var tint=color_uniform(m,"optical_glass_tint",Color(.985,.995,1.,.035))
		var luminance=tint.r*.2126+tint.g*.7152+tint.b*.0722
		# Fresnel loss plus glass absorption, per surface. Alpha hash integrates
		# coverage through actual wall geometry rather than a black silhouette.
		return clampf(r*r+(1.-luminance)*.32+.045,.06,.24)
	if shader_path.contains("sandbox_liquid"):
		var ior=scalar_uniform(m,"liquid_ior",1.333);var r=(ior-1.)/maxf(ior+1.,.001)
		var tint=color_uniform(m,"optical_tint",Color(.98,.99,1.,.045))
		var depth=maxf(.01,scalar_uniform(m,"fill_top",1.)-scalar_uniform(m,"fill_bottom",.2))
		var radius=maxf(.01,scalar_uniform(m,"top_radius",.8))
		var chord=minf(depth,radius*2.)
		var sigma=maxf(0.,scalar_uniform(m,"volume_scattering",0.))
		var luminance=clampf(tint.r*.2126+tint.g*.7152+tint.b*.0722,.03,1.)
		return clampf(1.-exp(-sigma*chord)*pow(luminance,chord*.7)+r*r,.04,.68)
	return -1.

func sync_transmission_casters():
	if not enabled or not is_instance_valid(room):return
	var scene=room.get_parent();if not is_instance_valid(scene):return
	var keep:Dictionary={}
	# Scan the small scene at 2.5 Hz, reuse the exact mesh and cached material;
	# the shadow map gets the live parent transform with no per-frame copying.
	for mesh_node in scene.find_children("*","MeshInstance3D",true,false):
		var source=mesh_node as MeshInstance3D
		if source==null or source.mesh==null or source.has_meta("optical_shadow_proxy") or not source.is_visible_in_tree():continue
		var opacity=material_opacity(source)
		if opacity<0.:continue
		var id=source.get_instance_id();keep[id]=true
		var proxy=shadow_proxies.get(id)
		if not is_instance_valid(proxy):
			proxy=MeshInstance3D.new();proxy.name="Optical shadow caster";proxy.set_meta("optical_shadow_proxy",true)
			proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			proxy.gi_mode=GeometryInstance3D.GI_MODE_DISABLED;proxy.layers=source.layers
			source.add_child(proxy);shadow_proxies[id]=proxy
		if proxy.mesh!=source.mesh:proxy.mesh=source.mesh
		var material=caster_material(opacity)
		if proxy.material_override!=material:proxy.material_override=material
		proxy.show()
	for id in shadow_proxies.keys():
		var proxy=shadow_proxies[id]
		if not is_instance_valid(proxy):shadow_proxies.erase(id)
		elif not keep.has(id):proxy.hide()

func refresh():
	if not is_instance_valid(room):return
	var scene=room.get_parent();var vessels:Dictionary=scene.get("nodes")
	var window=room.get_node_or_null("Cool natural window light") as DirectionalLight3D
	if not is_instance_valid(window):return
	var keep:Dictionary={}
	for id in vessels:
		var vessel:Dictionary=vessels[id]
		var medium:MeshInstance3D=vessel["liquid"]
		var material:ShaderMaterial=vessel["fluid_mat"]
		if int(vessel["kind"])==4 or not medium.visible or not bool(material.get_shader_parameter("normal_optics")):continue
		var low=float(material.get_shader_parameter("fill_bottom"));var high=float(material.get_shader_parameter("fill_top"));var radius=float(material.get_shader_parameter("top_radius"));var thickness=high-low
		if thickness<.025 or radius<.02:continue
		var center:Vector3=vessel["root"].global_position+Vector3.UP*(low+high)*.5
		var direction=-window.global_basis.z.normalized();var strength=.16;var lamp_color=window.light_color;var blur=.10
		var lamp=room.get("desk_lamp")
		if is_instance_valid(lamp) and lamp.enabled and is_instance_valid(lamp.light):
			var light:SpotLight3D=lamp.light;var ray=center-light.global_position;var dist=ray.length()
			if dist>.1 and dist<light.spot_range:
				var to_medium=ray/dist;var cutoff=cos(deg_to_rad(light.spot_angle));var cone=pow(clampf((to_medium.dot(-light.global_basis.z)-cutoff)/(1.-cutoff),0.,1.),light.spot_angle_attenuation)
				var irradiation=cone*light.light_energy/max(1.,dist*dist)*3.
				if irradiation>.12 and to_medium.y<-.12:
					direction=to_medium;strength=clampf(.18+irradiation*.28,.18,.46);lamp_color=light.light_color;blur=.14+light.light_size*.18
		if direction.y>=-.12:continue
		var planar=Vector2(direction.x,direction.z);var path=minf(radius*2./maxf(.03,planar.length()),thickness/maxf(.10,absf(direction.y)))
		var distance=(BENCH_Y-center.y)/direction.y;var receiver=center+direction*distance
		if absf(receiver.x)>10. or absf(receiver.z)>7.:continue
		var mesh:MeshInstance3D=samples.get(id)
		if not is_instance_valid(mesh):
			mesh=MeshInstance3D.new();mesh.mesh=quad;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var m=ShaderMaterial.new();m.shader=PROJECTION;m.render_priority=-1;mesh.material_override=m;add_child(mesh);samples[id]=mesh
		mesh.show();keep[id]=true;mesh.global_position=receiver;mesh.rotation.y=atan2(planar.x,planar.y)
		mesh.scale=Vector3(radius+blur,1.,radius+thickness*.5*planar.length()/maxf(.12,absf(direction.y))+blur)
		var optical:Color=material.get_shader_parameter("optical_tint");var ior=float(material.get_shader_parameter("liquid_ior"));var f=(ior-1.)/(ior+1.)
		var m:ShaderMaterial=mesh.material_override;m.set_shader_parameter("extinction",float(material.get_shader_parameter("volume_scattering")));m.set_shader_parameter("path_length",path)
		m.set_shader_parameter("strength",strength*.52);m.set_shader_parameter("rim_reflectance",f*f);m.set_shader_parameter("optical_color",Vector3(optical.r,optical.g,optical.b));m.set_shader_parameter("light_color",Vector3(lamp_color.r,lamp_color.g,lamp_color.b))
	for id in samples.keys():
		if not vessels.has(id):samples[id].queue_free();samples.erase(id)
		elif not keep.has(id):samples[id].hide()
