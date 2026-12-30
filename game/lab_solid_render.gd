extends Node3D
## Appearance of representative particles only. Existing composition ledger owns
## count, volume, placement and composition; these batches do not alter it.
const COMPOSITION=preload("res://lab_composition.gd")
const OPTICAL=preload("res://lab_optical_profiles.gd")
const KIND_CHALK=0
const KIND_PRECIPITATE=1
const KIND_IRON=2
const KIND_MAGNESIUM=3
const KIND_IODINE=4
const KIND_CRYSTAL=5
const KIND_GENERIC=6
const KIND_DIAGNOSTIC=7
static var meshes:Dictionary={}
var batches:Dictionary={}
var last_key:Variant=null
var last_level=-INF
var last_diagnostic=false

static func kind_for(species:String)->int:
	match str(OPTICAL.SOLID_APPEARANCE.get(species,{}).get("class","generic")):
		"chalk":return KIND_CHALK
		"precipitate":return KIND_PRECIPITATE
		"iron":return KIND_IRON
		"magnesium":return KIND_MAGNESIUM
		"iodine":return KIND_IODINE
		"crystal":return KIND_CRYSTAL
		_:return KIND_GENERIC
static func solid_color(species:String)->Color:
	match kind_for(species):
		KIND_CHALK:return Color(.93,.90,.82)
		KIND_PRECIPITATE:return Color(.95,.94,.89)
		KIND_IRON:return Color(.66,.69,.70)
		KIND_MAGNESIUM:return Color(.83,.84,.80)
		KIND_IODINE:return Color(.20,.15,.25)
		KIND_CRYSTAL:return Color(.91,.93,.92)
		_:return Color(.86,.85,.80)

static func mesh_for(kind:int,web:bool)->ArrayMesh:
	var key=Vector2i(kind,int(web))
	if meshes.has(key):return meshes[key]
	var sides=8 if web else (10 if kind in [KIND_CRYSTAL,KIND_IODINE] else 14)
	var rings=4 if web else 6
	var vertices=PackedVector3Array()
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(-1)
	# Chamfered angular fragments for crystalline salts and chipped metals;
	# craggy rounded agglomerates for chalk and the fine formal precipitate.
	var irregular=.13 if kind in [KIND_CHALK,KIND_PRECIPITATE] else .06
	for j in rings:
		var u=float(j)/float(rings-1);var y=lerpf(-.40,.40,u)
		var contour=pow(maxf(.12,sin(PI*(.075+.85*u))),.46)
		if kind==KIND_PRECIPITATE:contour=pow(contour,.55)
		for i in sides:
			var a=TAU*(float(i)/sides+sin(float(j)*1.7)*.014)
			var jitter=sin(a*3.+j*1.1+kind)*.5+sin(a*7.+j*2.7)*.32+cos(a*11.-j*.9)*.18
			var r=.425*contour*(1.+irregular*jitter)
			vertices.append(Vector3(cos(a)*r,y+irregular*.16*cos(a*3.+j*1.5),sin(a)*r))
	for j in rings-1:
		for i in sides:
			var a=j*sides+i;var b=j*sides+(i+1)%sides
			var c=a+sides;var d=b+sides
			COMPOSITION.face(st,vertices[a],vertices[b],vertices[c])
			COMPOSITION.face(st,vertices[b],vertices[d],vertices[c])
	for i in sides:
		var j=(i+1)%sides
		COMPOSITION.face(st,Vector3(0.,-.43,0.),vertices[i],vertices[j])
		var offset=(rings-1)*sides
		COMPOSITION.face(st,Vector3(.007,.43,-.01),vertices[offset+i],vertices[offset+j])
	st.generate_normals();var mesh=st.commit();meshes[key]=mesh;return mesh

func batch_for(kind:int)->MultiMeshInstance3D:
	if batches.has(kind):return batches[kind]
	var web=OS.has_feature("web") or OS.has_feature("mobile")
	var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_colors=true
	batch.mesh=mesh_for(kind,web);batch.instance_count=COMPOSITION.MAX_GRANULES;batch.visible_instance_count=0
	var mat=StandardMaterial3D.new();mat.albedo_color=Color.WHITE;mat.vertex_color_use_as_albedo=true
	mat.roughness=.74 if kind in [KIND_CHALK,KIND_PRECIPITATE] else .48
	mat.metallic_specular=.48
	if kind==KIND_IRON:mat.metallic=.90;mat.roughness=.34
	elif kind==KIND_MAGNESIUM:mat.metallic=.87;mat.roughness=.31
	elif kind==KIND_IODINE:mat.roughness=.29;mat.metallic_specular=.66
	elif kind==KIND_CRYSTAL:mat.roughness=.40;mat.metallic_specular=.64
	if kind!=KIND_DIAGNOSTIC:mat.set_meta("rt_solid_surface",kind)
	var node=MultiMeshInstance3D.new();node.name="Solid material %d"%kind;node.multimesh=batch;node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not web else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node);node.hide();batches[kind]=node;return node

func refresh(source:MultiMesh,diagnostic:bool,enabled:bool,liquid_level:float):
	if not enabled:hide();return
	show()
	var key:Variant=source.get_meta("composition_key",[])
	if last_key==key and absf(last_level-liquid_level)<.002 and last_diagnostic==diagnostic:return
	last_key=key.duplicate(true) if key is Array else key
	last_level=liquid_level;last_diagnostic=diagnostic
	var species:Array=source.get_meta("composition_species",[])
	var counts={};var submerged={}
	for i in mini(source.visible_instance_count,species.size()):
		var name=str(species[i]);var kind=KIND_DIAGNOSTIC if diagnostic else kind_for(name)
		var node=batch_for(kind);var batch=node.multimesh
		var j=int(counts.get(kind,0));var pose=source.get_instance_transform(i)
		batch.set_instance_transform(j,pose)
		var clr=COMPOSITION.SOLID_COLOR if diagnostic else solid_color(name)
		var variation=.03*sin(float(i)*2.399963)+.02*cos(float(i)*4.7)
		batch.set_instance_color(j,Color(clampf(clr.r+variation,0.,1.),clampf(clr.g+variation,0.,1.),clampf(clr.b+variation,0.,1.)))
		var wet=1. if pose.origin.y<liquid_level else 0.
		submerged[kind]=float(submerged.get(kind,0.))+wet
		counts[kind]=j+1
	for kind in batches:
		var node:MultiMeshInstance3D=batches[kind]
		var count=int(counts.get(kind,0))
		node.multimesh.visible_instance_count=count;node.visible=count>0
		if count>0:
			var mat:StandardMaterial3D=node.material_override
			var wet=float(submerged.get(kind,0.))/float(count)
			mat.set_meta("rt_solid_wetness",wet)
			if kind in [KIND_CHALK,KIND_PRECIPITATE]:mat.roughness=lerpf(.85,.51,wet)
			elif kind in [KIND_IRON,KIND_MAGNESIUM]:mat.roughness=lerpf(.40,.27,wet)
