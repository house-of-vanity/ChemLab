extends SceneTree
const ASSETS=preload("res://lab_assets.gd")
func _initialize():
 var dome=SphereMesh.new();dome.radius=.5;dome.height=.5;dome.radial_segments=24;dome.rings=8;dome.is_hemisphere=true
 var original=dome.get_mesh_arrays();var cap=ASSETS.open_cap(24,8);var arrays=cap.surface_get_arrays(0);var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var index:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
 var lo=INF;var hi=-INF;var disk=0
 for q in v:lo=minf(lo,q.y);hi=maxf(hi,q.y)
 for i in range(0,index.size(),3):
  if absf(v[index[i]].y)<.00001 and absf(v[index[i+1]].y)<.00001 and absf(v[index[i+2]].y)<.00001:disk+=1
 var old_triangles=original[Mesh.ARRAY_INDEX].size()/3
 var ok=lo>=-.000001 and hi>.49 and disk==0 and index.size()/3<old_triangles and ASSETS.open_cap(24,8)==cap
 print("OPEN_CAP_MESH ",ok," triangles before=",old_triangles," after=",index.size()/3," bottom_disk=",disk," min_y=",lo," max_y=",hi)
 quit(0 if ok else 1)
