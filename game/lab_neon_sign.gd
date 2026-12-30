extends Node3D
## A handmade wall-mounted neon installation. Lettering is real swept tube
## geometry; the clear acrylic is a closed optical solid, not a decal.
## Emission is visible in the existing RTX reflection/refraction rays. Four
## bounded lights approximate aggregate direct irradiance from long tubes.
const ROOM_LAYER=512
const SIGN_SCALE=.0050
const TUBE_Z=.080
const SIDES=10
var tube_count=0
var triangle_count=0

func _point(x:float,y:float)->Vector2:
	return Vector2((x-480.)*SIGN_SCALE,(205.-y)*SIGN_SCALE)

# A small hand-authored vector font. Each run after the start is one cubic
# Bezier segment. Adaptive spacing avoids jagged bends or giant static meshes.
func _curve(data:Array,closed=false)->PackedVector2Array:
	var out=PackedVector2Array()
	var p=_point(data[0],data[1]);out.append(p)
	for i in range(2,data.size(),6):
		var a=_point(data[i],data[i+1]);var b=_point(data[i+2],data[i+3]);var c=_point(data[i+4],data[i+5])
		var count=clampi(ceili((p.distance_to(a)+a.distance_to(b)+b.distance_to(c))/.034),4,30)
		for j in range(1,count+1):
			var t=float(j)/count;var u=1.-t
			out.append(p*(u*u*u)+a*(3.*u*u*t)+b*(3.*u*t*t)+c*(t*t*t))
		p=c
	if closed and out.size()>2 and out[0].distance_to(out[-1])<.001:out.remove_at(out.size()-1)
	return out

func _mesh(name_text:String,mesh:Mesh,mat:Material)->MeshInstance3D:
	var n=MeshInstance3D.new();n.name=name_text;n.mesh=mesh;n.material_override=mat;n.layers=1|ROOM_LAYER
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(n);return n

func _material(color:Color,roughness:float,metallic:float=0.,energy:float=0.)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=color;m.roughness=roughness;m.metallic=metallic
	if energy>0.:m.emission_enabled=true;m.emission=color;m.emission_energy_multiplier=energy
	return m

func _arr_mesh(v:PackedVector3Array,n:PackedVector3Array,ix:PackedInt32Array)->ArrayMesh:
	var a=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_INDEX]=ix
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);triangle_count+=ix.size()/3;return mesh

# Match the existing Godot clockwise winding with explicit outward normals.
func _tri(ix:PackedInt32Array,v:PackedVector3Array,a:int,b:int,c:int,normal:Vector3):
	if (v[b]-v[a]).cross(v[c]-v[a]).dot(normal)>0.:ix.append_array(PackedInt32Array([a,c,b]))
	else:ix.append_array(PackedInt32Array([a,b,c]))

func _tubes(paths:Array,radius:float,closed:bool=false)->ArrayMesh:
	var v=PackedVector3Array();var normals=PackedVector3Array();var ix=PackedInt32Array()
	for path:PackedVector2Array in paths:
		if path.size()<2:continue
		var start=v.size();var length=path.size();tube_count+=1
		for i in length:
			var p=path[i];var before=path[posmod(i-1,length)] if closed else path[maxi(0,i-1)];var after=path[(i+1)%length] if closed else path[mini(length-1,i+1)]
			var tangent=(after-before).normalized();var in_plane=Vector3(-tangent.y,tangent.x,0.)
			if tangent.length_squared()<.0001:in_plane=Vector3.UP
			for j in SIDES:
				var theta=TAU*float(j)/SIDES;var radial=in_plane*cos(theta)+Vector3.BACK*sin(theta)
				v.append(Vector3(p.x,p.y,TUBE_Z)+radial*radius);normals.append(radial)
		var segments=length if closed else length-1
		for i in segments:
			for j in SIDES:
				var a=start+i*SIDES+j;var b=start+i*SIDES+(j+1)%SIDES;var c=start+((i+1)%length)*SIDES+j;var d=start+((i+1)%length)*SIDES+(j+1)%SIDES
				_tri(ix,v,a,b,c,(normals[a]+normals[b]+normals[c]).normalized());_tri(ix,v,b,d,c,(normals[b]+normals[d]+normals[c]).normalized())
		if not closed:
			for side in 2:
				var p=path[0] if side==0 else path[-1];var other=path[1] if side==0 else path[-2];var tangent=(p-other).normalized();var center=v.size();var ring=start if side==0 else start+(length-1)*SIDES
				var normal=Vector3(tangent.x,tangent.y,0.);v.append(Vector3(p.x,p.y,TUBE_Z));normals.append(normal)
				for j in SIDES:_tri(ix,v,center,ring+j,ring+(j+1)%SIDES,normal)
	return _arr_mesh(v,normals,ix)

# Closed transparent contour-cut backing, with real front/back interfaces
# and polished edges for the dielectric rays. No screen-space emission decal.
func _backplate(contour:PackedVector2Array)->ArrayMesh:
	var poly=PackedVector2Array();for p in contour:poly.append(p*1.048)
	var tess=Geometry2D.triangulate_polygon(poly)
	var v=PackedVector3Array();var n=PackedVector3Array();var ix=PackedInt32Array()
	if tess.is_empty():return ArrayMesh.new()
	var count=poly.size();var area=0.
	for i in count:area+=poly[i].cross(poly[(i+1)%count])
	for z in [-.023,.018]:
		for p in poly:v.append(Vector3(p.x,p.y,z));n.append(Vector3.FORWARD if z<0. else Vector3.BACK)
	for i in range(0,tess.size(),3):
		var a=tess[i];var b=tess[i+1];var c=tess[i+2]
		_tri(ix,v,a,b,c,Vector3.FORWARD);_tri(ix,v,a+count,b+count,c+count,Vector3.BACK)
	for i in count:
		var a=poly[i];var b=poly[(i+1)%count];var d=(b-a).normalized();var normal=Vector3(d.y,-d.x,0.) if area>0. else Vector3(-d.y,d.x,0.)
		var base=v.size();v.append_array(PackedVector3Array([Vector3(a.x,a.y,-.023),Vector3(b.x,b.y,-.023),Vector3(a.x,a.y,.018),Vector3(b.x,b.y,.018)]))
		for k in 4:n.append(normal)
		_tri(ix,v,base,base+1,base+2,normal);_tri(ix,v,base+1,base+3,base+2,normal)
	return _arr_mesh(v,n,ix)

func _ferrule(builder:SurfaceTool,p:Vector2,tangent:Vector2,radius:float,length:float):
	var mesh=CylinderMesh.new();mesh.top_radius=radius;mesh.bottom_radius=radius;mesh.height=length;mesh.radial_segments=12;mesh.rings=1
	var direction=Vector3(tangent.x,tangent.y,0.).normalized()
	var q=Quaternion(Vector3.UP,direction)
	builder.append_from(mesh,0,Transform3D(Basis(q),Vector3(p.x,p.y,TUBE_Z)))

func _mount(builder:SurfaceTool,p:Vector2,center_z:float,radius:float,length:float):
	var m=CylinderMesh.new();m.top_radius=radius;m.bottom_radius=radius;m.height=length;m.radial_segments=14;m.rings=1
	builder.append_from(m,0,Transform3D(Basis(Vector3.RIGHT,PI*.5),Vector3(p.x,p.y,center_z)))

func _omni(n:String,p:Vector3,color:Color,energy:float,r:float,size:float):
	var light=OmniLight3D.new();light.name=n;light.position=p;light.light_color=color;light.light_energy=energy;light.omni_range=r;light.omni_attenuation=1.35;light.light_size=size;light.shadow_enabled=false;add_child(light)
	# Native fork raster area-light specular highlights are visible as solid
	# disks on the sign acrylic. Use tube material for specular, not proxies.
	if preload("res://lab_pt_atlas.gd").fork_available():light.light_specular=0.;light.light_energy*=.24

# Compatibility has no reliable diffuse emissive GI. One static, soft
# additive irradiance field follows the actual tube strokes.
# Placed just above the acrylic and behind the luminous tubes, it avoids
# the refractive screen-copy erasing the interior glow; no RTX light changes.
func _web_wall_halo():
	var quad=QuadMesh.new();quad.size=Vector2(6.4,3.2)
	var material=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	material.render_priority=2
	material.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.albedo_texture=preload("res://assets/lab_render/neon_wall_halo.png")
	material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var halo=_mesh("Soft neon wall irradiance",quad,material)
	halo.position.z=.021
	halo.layers=1

func build(acrylic:Material,desktop:bool):
	name="ChemLab neon wall installation"
	# The contour follows the asymmetrical handwriting and its underline,
	# rather than a rectangular lightbox.
	var outline=_curve([90,78, 152,36,228,35,276,73, 323,112,373,107,421,92, 458,43,518,36,557,70, 599,105,640,88,685,73, 731,54,796,57,841,85, 895,119,915,162,889,215, 858,266,813,297,745,326, 628,364,429,351,238,340, 131,333,76,303,65,230, 53,162,63,111,90,78],true)
	var plate=_backplate(outline);_mesh("Polished acrylic cutout",plate,acrylic)
	var pink=_material(Color(1.,.035,.32),.24,0.,4.5)
	var white=_material(Color(.73,.91,1.),.21,0.,3.85)
	if preload("res://lab_pt_atlas.gd").fork_available():pink.emission_energy_multiplier=.38;white.emission_energy_multiplier=.27
	_mesh("Magenta outline - emissive glass tube",_tubes([outline],.028,true),pink)
	# Handwritten 'ChemLab': each stroke is a physical glass tube.
	var paths:Array=[]
	paths.append(_curve([230,120, 250,84,181,76,144,119, 107,162,99,217,142,237, 175,250,210,225,239,205]))
	paths.append(_curve([232,237, 250,206,269,144,280,111, 291,76,314,91,300,127, 281,171,266,196,253,226, 283,179,316,166,315,193, 312,217,303,237,333,216]))
	paths.append(_curve([329,213, 349,201,381,193,377,179, 371,157,340,182,334,208, 330,242,374,242,402,205]))
	paths.append(_curve([398,232, 409,211,417,180,421,174, 426,168,422,204,417,220, 441,173,459,166,455,194, 453,210,447,225,446,230, 465,185,486,168,492,187, 492,208,478,233,509,215]))
	paths.append(_curve([548,190, 567,151,631,86,600,90, 574,88,557,150,541,198, 532,219,521,237,514,241, 551,215,582,244,622,217]))
	paths.append(_curve([683,184, 660,160,635,174,626,204, 615,239,651,245,674,214, 683,201,689,180,692,177, 686,204,676,244,710,216]))
	paths.append(_curve([709,231, 723,201,744,137,760,108, 774,84,794,99,780,125, 763,154,738,185,727,207, 749,171,783,162,787,187, 792,216,761,246,729,226, 744,235,788,224,815,205]))
	paths.append(_curve([160,284, 267,319,389,332,515,321, 624,312,746,277,823,256, 854,245,869,253,837,268]))
	_mesh("Ice-white handwritten ChemLab tubes",_tubes(paths,.024),white)
	var metal=_material(Color("#a7b0b9"),.28,.86)
	var dark=_material(Color("#25232a"),.45)
	var mounts=SurfaceTool.new();mounts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var caps=SurfaceTool.new();caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four discrete brushed-steel wall standoffs through the acrylic plate.
	for p in [_point(112,102),_point(838,111),_point(146,301),_point(813,280)]:
		_mount(mounts,p,-.064,.041,.115);_mount(mounts,p,.036,.047,.032)
	# Small chrome retaining collars and insulating end sleeves. Only visible
	# major strokes carry ferrules, without obstructing the luminous lettering.
	for i in range(paths.size()):
		var path:PackedVector2Array=paths[i]
		for end in [0,1]:
			var p=path[0] if end==0 else path[-1];var q=path[1] if end==0 else path[-2];var v=(p-q).normalized()
			_ferrule(caps,p+v*.019,v,.031,.044);_ferrule(mounts,p-v*.008,v,.028,.019)
	_mesh("Brushed steel standoffs and collars",mounts.commit(),metal)
	_mesh("Insulated neon tube ends",caps.commit(),dark)
	# Emissive mesh is directly traced by RTX. These few area-light samples
	# supply near-wall and table irradiance because the fast RTX path leaves
	# expensive stochastic emissive GI disabled. No global fake pink ambient.
	if desktop:
		var magenta=Color(1.,.035,.28)
		_omni("Neon left irradiance",Vector3(-1.27,.20,.16),magenta,.52,3.2,.42)
		_omni("Neon right irradiance",Vector3(1.54,.15,.16),magenta,.49,3.2,.42)
		_omni("Neon underline wash",Vector3(.26,-.68,.19),magenta,.37,4.8,.58)
		_omni("Neon cool lettering irradiance",Vector3(-.03,.19,.19),Color(.63,.83,1.),.015,1.2,.22)
	else:
		_web_wall_halo()
	print("LAB_NEON_READY tubes=",tube_count," triangles=",triangle_count," emitters=",4 if desktop else 0)
