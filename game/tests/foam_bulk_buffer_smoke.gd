extends SceneTree
func _initialize():
 call_deferred("run")
func run():
 var foam=load("res://lab_foam.gd").new()
 var values=PackedFloat32Array();values.resize(12)
 var pose=Transform3D(Basis(Vector3(1.,2.,3.),Vector3(4.,5.,6.),Vector3(7.,8.,9.)),Vector3(10.,11.,12.))
 foam.write_transform_buffer(values,0,pose)
 var expected=PackedFloat32Array([1.,4.,7.,10.,2.,5.,8.,11.,3.,6.,9.,12.])
 var ok=values==expected
 print("FOAM_BULK_BUFFER_SMOKE ",ok," values=",values)
 foam.free();quit(0 if ok else 1)
