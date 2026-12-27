extends Node
const GPU=preload("res://gpu_diffusion.gd")
func _ready():
	run.call_deferred()
func run():
	var cpu=ClassDB.instantiate("ScalarGridCompute")
	var ok=true
	for d in [Vector3i(24,20,24),Vector3i(36,30,36),Vector3i(48,40,48),Vector3i(72,60,72)]:
		var n:int=d.x*d.y*d.z
		var field=PackedFloat32Array();field.resize(n);field.fill(0.)
		var mask=PackedInt32Array();mask.resize(n);mask.fill(1)
		# Same initial spatial pattern at every resolution; fixed closed box.
		for z in d.z:
			for y in d.y:
				for x in d.x:
					var i:int=x+d.x*(y+d.y*z)
					if x>=d.x/2 and y>=d.y/2:field[i]=1.
					if x==d.x/2 and y<d.y/3:mask[i]=0
		var solver=GPU.new()
		if not solver.setup(d,mask):push_error("GPU setup failed");get_tree().quit(2);return
		var warm=solver.solve(field,.08,4)
		var reference:PackedFloat32Array=cpu.solve_cpu(d,mask,field,.08,4)
		var a:PackedFloat32Array
		var b:PackedFloat32Array
		var cpu_ms=0.
		var gpu_ms=0.
		# 5 independent 256-step batches: 1,280 measured steps per backend.
		for rep in 5:
			var start=Time.get_ticks_usec()
			a=cpu.solve_cpu(d,mask,field,.08,256)
			cpu_ms+=float(Time.get_ticks_usec()-start)/1000.
			start=Time.get_ticks_usec()
			b=solver.solve(field,.08,256)
			gpu_ms+=float(Time.get_ticks_usec()-start)/1000.
		solver.cleanup()
		if a.size()!=n or b.size()!=n:push_error("Invalid result");get_tree().quit(2);return
		var error=0.;var mass_a=0.;var mass_b=0.;var original=0.
		for i in n:
			error=maxf(error,absf(a[i]-b[i]));mass_a+=a[i];mass_b+=b[i];original+=field[i]
		var mass_error=absf(mass_b-original)/maxf(1.,original)
		ok=ok and error<.00005 and mass_error<.00001
		print("GRID_BENCH ",d," cells=",n," steps=1280 cpu_ms=",cpu_ms," gpu_ms=",gpu_ms," speedup=",cpu_ms/gpu_ms," max_error=",error," rel_mass_error=",mass_error)
	print("GRID_BENCH_OK ",ok)
	get_tree().quit(0 if ok else 2)
