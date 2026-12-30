extends RefCounted
## One bounded stack of optical media. The layer volume, phase fractions, IOR
## and emulsion transport coefficient come from the Rust sandbox ledger.
const GEOM=preload("res://vessel_geometry.gd")
const RENDER=preload("res://lab_render_room.gd")
const STRIDE=8
const MAX_BANDS=16
var group:Node3D
var sides:Array[MeshInstance3D]=[]
var faces:Array[MeshInstance3D]=[]
var last_count=0
var layer_boundary_cache:Dictionary={}

func clear():
	if is_instance_valid(group):group.hide()

static func bands(values:PackedFloat32Array,geometric:float)->Array:
	var result:Array=[]
	var total=0.
	for i in range(0,values.size(),STRIDE):total+=values[i]
	if total<.000001:return result
	var unit_m=pow(total*1e-6/maxf(geometric,1e-9),1./3.)
	for i in range(0,mini(values.size(),MAX_BANDS*STRIDE),STRIDE):
		var vol=float(values[i])
		if vol<.000001:continue
		var ior=clampf(float(values[i+4]),1.01,2.5)
		var haze=clampf(float(values[i+5])*unit_m,0.,20.)
		var activity=clampf(float(values[i+6]),0.,1.)
		# Mostly identical adjacent bins share one optical shell. Bands remain
		# separate when composition/IOR or droplet scattering differ.
		if not result.is_empty():
			var prior:Dictionary=result[-1]
			if absf(ior-float(prior.ior))<.002 and absf(haze-float(prior.haze))<.1:
				var sum=float(prior.ml)+vol
				prior.ior=(float(prior.ior)*float(prior.ml)+ior*vol)/sum
				prior.haze=(float(prior.haze)*float(prior.ml)+haze*vol)/sum
				prior.activity=(float(prior.activity)*float(prior.ml)+activity*vol)/sum
				prior.ml=sum
				continue
		result.append({"ml":vol,"ior":ior,"haze":haze,"activity":activity})
	return result

func get_mesh(items:Array[MeshInstance3D],index:int)->MeshInstance3D:
	while items.size()<=index:
		var node=MeshInstance3D.new()
		var mat=ShaderMaterial.new();mat.shader=RENDER.optical_liquid_shader();mat.render_priority=1
		mat.set_shader_parameter("base_tint",Color(.89,.94,.96,.22))
		mat.set_shader_parameter("optical_tint",Color(.985,.995,1.,.008))
		mat.set_shader_parameter("normal_optics",true)
		mat.set_shader_parameter("field_active",false)
		mat.set_shader_parameter("geometric_meniscus",true)
		mat.set_shader_parameter("liquid_roughness",.032)
		if OS.has_feature("web"):mat.set_shader_parameter("volume_samples",LabShell.web_volume_samples)
		node.material_override=mat
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(node);items.append(node)
	return items[index]

static func disk(y:float,r:float,up:bool)->ArrayMesh:
	var mesh=ArrayMesh.new();var a=[];a.resize(Mesh.ARRAY_MAX)
	var v=PackedVector3Array([Vector3(0.,y,0.)])
	var normals=PackedVector3Array([Vector3.UP if up else Vector3.DOWN])
	var indices=PackedInt32Array()
	for j in 48:
		var t=TAU*j/48.
		v.append(Vector3(cos(t)*r,y,sin(t)*r));normals.append(Vector3.UP if up else Vector3.DOWN)
	for j in 48:
		var next=(j+1)%48+1;var here=j+1
		indices.append_array(PackedInt32Array([0,here,next] if up else [0,next,here]))
	a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_INDEX]=indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);return mesh

func refresh(n:Dictionary,d:Dictionary,profile:PackedVector2Array,top:float,mode:int)->bool:
	var values:PackedFloat32Array=d.get("liquid_layers",PackedFloat32Array())
	if mode not in [0,5] or values.size()<STRIDE*2 or values.size()%STRIDE!=0:
		clear();return false
	var volume=GEOM.volume_until(profile,top)
	var full_volume=maxf(GEOM.volume_until(profile,profile[-1].x),.000001)
	var stack=bands(values,volume)
	if stack.is_empty() or (stack.size()==1 and float(stack[0].haze)<.001 and int(n.kind)!=7):
		clear();return false
	# Existing solid-particle scattering remains an independent contribution.
	var solid_haze=maxf(0.,float(n.fluid_mat.get_shader_parameter("volume_scattering")))
	for b in stack:b.haze=clampf(float(b.haze)+solid_haze,0.,20.)
	if not is_instance_valid(group):
		group=Node3D.new();group.name="Layered optical liquids";n.root.add_child(group)
	group.show()
	var total=0.
	for b in stack:total+=float(b.ml)
	var cumulative=0.
	var bottom:float=profile[0].x
	var y=bottom
	var extent=maxf(.1,float(n.radius)*2.)
	var clock=float(d.get("mixing_time",0.))
	for i in stack.size():
		var b:Dictionary=stack[i];cumulative+=float(b.ml)
		var target=volume*cumulative/total
		var fraction=target/full_volume
		# Geometry has the same .004 height quantization below. Store a
		# bounded inverse-volume lookup per renderer, not repeated 24 iterations.
		var bucket=fraction
		if layer_boundary_cache.size()>128:layer_boundary_cache.clear()
		if not layer_boundary_cache.has(bucket):layer_boundary_cache[bucket]=GEOM.level(profile,bucket)
		var h=top if i==stack.size()-1 else minf(top,float(layer_boundary_cache[bucket]))
		if h<=y+.00001:
			if i<sides.size():sides[i].hide()
			if i<faces.size():faces[i].hide()
			continue
		var q0=snappedf(y,.004);var q1=snappedf(h,.004)
		# Never produce coincident internal caps: the side surfaces stop at
		# shared boundaries, and one explicit liquid/liquid interface covers each.
		var node=get_mesh(sides,i);var key=[q0,q1,i==0,i==stack.size()-1]
		if node.get_meta("layer_key",[])!=key:
			var p=GEOM.interval(profile,y,h)
			node.mesh=GEOM.lathe(p,i==0,i==stack.size()-1)
			node.set_meta("layer_key",key)
		var mat:ShaderMaterial=node.material_override
		mat.set_shader_parameter("liquid_ior",float(b.ior))
		mat.set_shader_parameter("volume_scattering",float(b.haze))
		mat.set_shader_parameter("fill_bottom",y);mat.set_shader_parameter("fill_top",h)
		mat.set_shader_parameter("extent",extent);mat.set_shader_parameter("top_radius",GEOM.radius_at(profile,h))
		mat.set_shader_parameter("bulk_swirl",float(b.activity));mat.set_shader_parameter("surface_swirl",float(b.activity))
		mat.set_shader_parameter("effect_clock",clock)
		node.show()
		if i+1<stack.size():
			var other:Dictionary=stack[i+1];var ni=float(b.ior);var nj=float(other.ior)
			var up=ni>=nj;var ratio=maxf(ni,nj)/minf(ni,nj)
			var inter=get_mesh(faces,i);var radius=GEOM.radius_at(profile,h);var f_key=[q1,up,snappedf(radius,.001)]
			if inter.get_meta("layer_key",[])!=f_key:
				inter.mesh=disk(h,radius,up);inter.set_meta("layer_key",f_key)
			var im:ShaderMaterial=inter.material_override
			im.set_shader_parameter("liquid_ior",maxf(1.00001,ratio))
			im.set_shader_parameter("volume_scattering",0.)
			im.set_shader_parameter("fill_bottom",h-.001);im.set_shader_parameter("fill_top",h)
			im.set_shader_parameter("extent",extent);im.set_shader_parameter("top_radius",radius)
			im.set_shader_parameter("base_tint",Color(.96,.98,1.,.12))
			im.set_meta("rt_layer_boundary",Vector2(float(b.haze),float(other.haze)) if up else Vector2(float(other.haze),float(b.haze)))
			inter.show()
		y=h
	for i in range(stack.size(),sides.size()):sides[i].hide()
	for i in range(maxi(0,stack.size()-1),faces.size()):faces[i].hide()
	last_count=stack.size()
	return true

func set_volume_samples(samples:int):
	for node in sides+faces:
		if is_instance_valid(node):node.material_override.set_shader_parameter("volume_samples",clampi(samples,12,64))

func apply_surface_film(state:Vector4,angle:float=0.,wall:Vector2=Vector2.ZERO):
	for i in sides.size():
		if is_instance_valid(sides[i]):
			preload("res://lab_thin_film.gd").apply(sides[i].material_override,state if i==last_count-1 and sides[i].visible else Vector4.ZERO,angle,wall)
