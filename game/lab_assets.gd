extends RefCounted
## Application-wide cache for immutable presentation assets. Simulation state
## and mutable materials are deliberately never shared between experiments.
## Bounded geometries prevent an arbitrarily large cache on mobile.
static var _scenes:Dictionary={}
static var _meshes:Dictionary={}
static var _queue:Array=[]
const MAX_MESHES=96
static func scene(path:String)->PackedScene:
	if _scenes.has(path):return _scenes[path]
	var packed=load(path) as PackedScene
	if packed!=null:_scenes[path]=packed
	return packed
static func lookup(key:Variant)->Mesh:
	var m:Mesh=_meshes.get(key)
	if m!=null:
		_queue.erase(key);_queue.append(key)
	return m
static func remember(key:Variant,mesh:Mesh)->Mesh:
	if _meshes.has(key):_queue.erase(key)
	_meshes[key]=mesh;_queue.append(key)
	while _queue.size()>MAX_MESHES:
		_meshes.erase(_queue.pop_front())
	return mesh
static func box(size:Vector3)->BoxMesh:
	var key=["box",size];var cached=lookup(key)
	if cached!=null:return cached as BoxMesh
	var m=BoxMesh.new();m.size=size
	return remember(key,m) as BoxMesh
static func rounded_box(size:Vector3)->Mesh:
	var bevel=minf(.045,minf(size.x,minf(size.y,size.z))*.20)
	if bevel<.002:return box(size)
	var key=["fillet-box",size,bevel];var cached=lookup(key)
	if cached!=null:return cached
	var half=size*.5;var core=half-Vector3.ONE*bevel
	var vertices=PackedVector3Array();var normals=PackedVector3Array();var uv=PackedVector2Array();var indices=PackedInt32Array()
	for normal in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]:
		var u=Vector3.UP.cross(normal).normalized() if absf(normal.y)<.9 else Vector3.RIGHT
		var v=normal.cross(u).normalized()
		var hn=half.dot(normal.abs());var hu=half.dot(u.abs());var hv=half.dot(v.abs())
		var us=[-hu,-hu+bevel*.40,-hu+bevel,hu-bevel,hu-bevel*.40,hu]
		var vs=[-hv,-hv+bevel*.40,-hv+bevel,hv-bevel,hv-bevel*.40,hv]
		var base=vertices.size()
		for j in vs.size():
			for i in us.size():
				var raw:Vector3=normal*hn+u*us[i]+v*vs[j]
				var inside=raw.clamp(-core,core);var direction=(raw-inside).normalized()
				vertices.append(inside+direction*bevel);normals.append(direction);uv.append(Vector2(float(i)/5.,float(j)/5.))
		for j in 5:
			for i in 5:
				var a=base+j*6+i
				indices.append_array(PackedInt32Array([a,a+6,a+1,a+1,a+6,a+7]))
	var arr=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return remember(key,mesh)

static func cylinder(r:float,h:float,segments:int=48,open:bool=false)->CylinderMesh:
	var key=["cylinder",r,h,segments,open];var cache=lookup(key)
	if cache!=null:return cache as CylinderMesh
	var m=CylinderMesh.new();m.top_radius=r;m.bottom_radius=r;m.height=h;m.radial_segments=segments;m.cap_bottom=not open;m.cap_top=not open
	return remember(key,m) as CylinderMesh
static func sphere(radius:float,segments:int=32,rings:int=16)->SphereMesh:
	var key=["sphere",radius,segments,rings];var cache=lookup(key)
	if cache!=null:return cache as SphereMesh
	var g=SphereMesh.new();g.radius=radius;g.height=radius*2.;g.radial_segments=segments;g.rings=rings
	return remember(key,g) as SphereMesh
# Open liquid/foam cap: Godot's hemisphere includes a triangulated base
# disk (192 of 432 triangles at 24x8). A gas film spans the free interface,
# not a second opaque disk. Reuse shared indexed curved surface only.
static func open_cap(segments:int=24,rings:int=8)->ArrayMesh:
	var key=["open_cap",segments,rings];var cached=lookup(key)
	if cached!=null:return cached as ArrayMesh
	var dome=SphereMesh.new();dome.radius=.5;dome.height=.5;dome.radial_segments=segments;dome.rings=rings;dome.is_hemisphere=true
	var arrays=dome.get_mesh_arrays();var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var src:PackedInt32Array=arrays[Mesh.ARRAY_INDEX];var indices=PackedInt32Array()
	for i in range(0,src.size(),3):
		var a=src[i];var b=src[i+1];var c=src[i+2]
		if absf(vertices[a].y)<.00001 and absf(vertices[b].y)<.00001 and absf(vertices[c].y)<.00001:continue
		indices.append(a);indices.append(b);indices.append(c)
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return remember(key,mesh) as ArrayMesh
static func torus(inner:float,outer:float,rings:int=48,segments:int=12)->TorusMesh:
	var key=["torus",inner,outer,rings,segments];var cache=lookup(key)
	if cache!=null:return cache as TorusMesh
	var g=TorusMesh.new();g.inner_radius=inner;g.outer_radius=outer;g.rings=rings;g.ring_segments=segments
	return remember(key,g) as TorusMesh
static func sizes()->Vector2i:return Vector2i(_scenes.size(),_meshes.size())
