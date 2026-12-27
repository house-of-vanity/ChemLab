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
static func torus(inner:float,outer:float,rings:int=48,segments:int=12)->TorusMesh:
	var key=["torus",inner,outer,rings,segments];var cache=lookup(key)
	if cache!=null:return cache as TorusMesh
	var g=TorusMesh.new();g.inner_radius=inner;g.outer_radius=outer;g.rings=rings;g.ring_segments=segments
	return remember(key,g) as TorusMesh
static func sizes()->Vector2i:return Vector2i(_scenes.size(),_meshes.size())
