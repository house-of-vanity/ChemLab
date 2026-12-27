extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## Analytic lumped physics models use the same material constants as Rust.
## State lives in a storage buffer and is read only at display/input boundaries.
const CODE="""
#version 450
layout(local_size_x=1) in;
layout(set=0,binding=0,std430) buffer State { float v[]; } s;
layout(push_constant,std430) uniform Args {float kind;float dt;float p0;float p1;} p;
float relax(float x){return x<0.001?x*(1.0-x*.5+x*x/6.0):1.0-exp(-x);}
void main(){
 int kind=int(p.kind);
 int residual=kind==2?7:12;
 float increment=p.dt-s.v[residual], next=s.v[0]+increment;
 s.v[residual]=(next-s.v[0])-increment;
 s.v[0]=next;
 if(kind==0){
   float t=s.v[5]+s.v[4];
   float dy=s.v[7]*(1.0/t-1.0/s.v[5])-s.v[8]*log(t/s.v[5])+s.v[9]*(t-s.v[5]);
   float y=s.v[6]/(1.0+s.v[6])*exp(.5*dy),x=y/(1.0-y);
   float sol=x*s.v[10]/(1.0-x);
   float eq=min(s.v[2],s.v[1]*sol);
   s.v[3]=clamp(s.v[3]+relax(p.dt/s.v[11])*(eq-s.v[3]),0.0,s.v[2]);
 }else if(kind==1){
   float t=273.15+s.v[4];
   float h=s.v[5]*1e-5*exp(s.v[6]*(1.0/t-1.0/s.v[7]));
   float f=s.v[8]*h*s.v[10]*t/s.v[9];
   float eq=s.v[3]*f/(1.0+f);
   s.v[2]=clamp(s.v[2]+(eq-s.v[2])*relax(s.v[11]*(1.0+f)*p.dt),0.0,s.v[3]);
   s.v[1]=s.v[3]-s.v[2];
 }else if(kind==2){
   if(s.v[0]>=s.v[6]){s.v[0]=s.v[6];s.v[residual]=0.0;}
   s.v[1]=max(0.0,min(min(min(s.v[5]*s.v[0]/s.v[6],s.v[2]),s.v[3]/.75),s.v[4]/.5));
 }
}
"""
var core
var kind:int
var rd
var shader:RID
var pipeline:RID
var buffer:RID
var uniform_set:RID
var enabled=false
var requested=false
var pending_dt=0.
var tick_ms=0.
var backend_reason=""
var uploads=0
var snapshots=0
var report_time=-1.
var report_wall=0
func configure(model,mode:int,want_gpu:bool):
	core=model;kind=mode
	select_backend(want_gpu)
func select_backend(want:bool):
	requested=want
	if enabled:flush()
	if not want:cleanup();backend_reason="CPU reference";return
	if enabled:return
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":backend_reason="CPU (GPU unavailable)";return
	rd=COMPUTE_ACCESS.device()
	if rd==null:backend_reason="CPU (GPU unavailable)";return
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:cleanup();backend_reason="CPU (shader unavailable)";return
	var err=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not err.is_empty():print("SMALL_GPU_COMPILE ",err);cleanup();backend_reason="CPU (shader failed)";return
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():cleanup();backend_reason="CPU (shader failed)";return
	pipeline=rd.compute_pipeline_create(shader)
	var initial:PackedFloat32Array=core.gpu_state()
	buffer=rd.storage_buffer_create(initial.size()*4,initial.to_byte_array())
	var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=0;u.add_id(buffer)
	uniform_set=rd.uniform_set_create(COMPUTE_ACCESS.uniforms([u]),shader,0)
	enabled=pipeline.is_valid() and uniform_set.is_valid()
	if not enabled:cleanup();backend_reason="CPU (compute unavailable)";return
	uploads+=1;backend_reason="GPU ready | checkpoint pending"
func cleanup():
	enabled=false
	if rd!=null:
		for rid in [uniform_set,pipeline,shader,buffer]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
	uniform_set=RID();pipeline=RID();shader=RID();buffer=RID()
func advance(dt:float):
	if not is_finite(dt) or dt<=0.:return
	if enabled:
		# Exact autonomous ODE/extent evolution permits combining all intervals
		# with unchanged controls. A UI event closes the interval first.
		pending_dt+=dt
		if pending_dt>1e30:flush()
	else:
		var start=Time.get_ticks_usec()
		core.advance(dt)
		tick_ms=(Time.get_ticks_usec()-start)/1000.
func flush():
	if not enabled or pending_dt<=0.:return
	var dt=pending_dt
	pending_dt=0.
	var start=Time.get_ticks_usec()
	var pc=PackedFloat32Array([float(kind),minf(dt,1e30),0.,0.]).to_byte_array()
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniform_set,0)
	rd.compute_list_set_push_constant(cl,pc,pc.size());rd.compute_list_dispatch(cl,1,1,1)
	rd.compute_list_end();rd.submit();rd.sync()
	var state=rd.buffer_get_data(buffer).to_float32_array()
	snapshots+=1;tick_ms=(Time.get_ticks_usec()-start)/1000.
	if not core.accept_gpu_state(state):
		# Reference replay from the last accepted snapshot; no partial backend.
		cleanup();backend_reason="CPU (checkpoint fallback)"
		core.advance(dt)
	else:backend_reason="GPU resident"
func upload():
	if not enabled:return
	var bytes:PackedFloat32Array=core.gpu_state()
	var data=bytes.to_byte_array()
	if rd.buffer_update(buffer,0,data.size(),data)!=OK:
		cleanup();backend_reason="CPU (upload failed)"
	else:uploads+=1
func stats()->PackedFloat32Array:
	flush();return core.stats()
func add_water(grams:float)->float:
	flush();var result:float=core.add_water(grams);upload();return result
func add_salt(grams:float)->float:
	flush();var result:float=core.add_salt(grams);upload();return result
func set_temperature(celsius:float):
	flush();var result=core.set_temperature(celsius);upload();return result
func reset(preset=null):
	pending_dt=0.
	if kind==0:core.reset()
	else:core.reset(preset)
	upload()
func report(owner:Node,rate:float,model_s:float):
	var now=Time.get_ticks_usec()
	var actual_rate=0.
	if rate>0. and report_time>=0. and model_s>=report_time and now>report_wall:
		actual_rate=(model_s-report_time)*1e6/(now-report_wall)
	report_wall=now;report_time=model_s
	if LabShell.has_method("report_solver"):
		LabShell.call("report_solver",owner,backend_reason,"Analytic lumped state | 1 invocation",tick_ms,actual_rate,model_s)
func parity_test()->bool:
	var cls=["CrystalWorld","ExchangeWorld","CorrosionWorld"][kind]
	var cpu=ClassDB.instantiate(cls)
	var device=get_script().new()
	device.configure(ClassDB.instantiate(cls),kind,true)
	if not device.enabled:device.cleanup();return false
	var ok=true
	var cases=[0,1,2] if kind==1 else ([0,1] if kind==2 else [0])
	for preset in cases:
		if kind==0:
			cpu.reset();device.reset()
			cpu.add_salt(30.);device.add_salt(30.)
		elif kind==1:
			cpu.reset(preset);device.reset(preset)
		else:
			cpu.reset(preset==1);device.reset(preset==1)
		for j in 3:
			if kind==0:
				cpu.set_temperature([25.,95.,5.][j]);device.set_temperature([25.,95.,5.][j])
			elif kind==1:
				cpu.set_temperature([25.,15.,35.][j]);device.set_temperature([25.,15.,35.][j])
			var dt=[.25,4.,120.][j] if kind!=2 else [86400.,2592000.,31536000.][j]
			for i in 12:
				cpu.advance(dt);device.advance(dt)
			var a:PackedFloat32Array=cpu.stats()
			var b:PackedFloat32Array=device.stats()
			if a.size()!=b.size() or not device.enabled:ok=false;break
			for i in a.size():
				if absf(a[i]-b[i])>maxf(.0003,absf(a[i])*2e-5):
					print("SMALL_GPU_DIFF kind=",kind," idx=",i," CPU=",a[i]," GPU=",b[i]);ok=false
			# Verify backend switch in both directions preserving snapshot.
			device.select_backend(false)
			var c:PackedFloat32Array=device.stats()
			if c!=b:ok=false
			device.select_backend(true)
			if not device.enabled:ok=false
	device.cleanup()
	print("SMALL_GPU_PARITY kind=",kind," ok=",ok)
	return ok
