extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
## Device-resident spherical-column reference model. Settling follows the
## reference's ordered face sweep; a single invocation owns the 40-layer
## column, preserving dependencies instead of replacing its physics.
const CODE="""
#version 450
layout(local_size_x=1) in;
struct Cell {vec4 a;vec4 b;};
layout(set=0,binding=0,std430) buffer Column {Cell cells[];} field;
layout(set=0,binding=1,std430) readonly buffer Constants {float c[];} params;
layout(push_constant,std430) uniform Args {float h; float stir; float steps; float unused;} p;
const int N=40;
const float TAU=6.283185307179586;
float total(Cell a){return a.a.x+a.a.y+a.a.z;}
float aqueous(Cell a){return a.a.x+a.a.y;}
float glycerol_w(Cell a){
 float m0=a.a.x*params.c[0],m1=a.a.y*params.c[1];
 return m0+m1>params.c[16]?m1/(m0+m1):0.0;
}
vec2 aq_props(Cell a){
 float w=clamp(glycerol_w(a),0.0,1.0);
 if(w==0.0)return vec2(params.c[2],params.c[3]);
 float rw=params.c[7],rg=params.c[8],coef=params.c[9];
 float contraction=(w==1.0)?1.0:1.0+coef*pow(max(0.0,sin(pow(w,1.31)*3.141592653589793)),.81);
 float rho=contraction/(w/rg+(1.0-w)/rw);
 float a0=params.c[12],b0=params.c[13];
 float alpha=1.0-w+a0*b0*w*(1.0-w)/(a0*w+b0*(1.0-w));
 float mu=exp(alpha*params.c[10]+(1.0-alpha)*params.c[11])*.001;
 return vec2(rho,mu);
}
float effective_viscosity(Cell a){
 float n=total(a);float x=aqueous(a)/n;
 return exp(x*log(aq_props(a).y)+(1.0-x)*log(params.c[5]));
}
// Numerically stable -(exp(-x)-1) when f32 exp(-x) rounds to 1.
float decay_fraction(float x){
 if(x<.01)return x*(1.0+x*(-.5+x*(1.0/6.0+x*(-1.0/24.0+x/120.0))));
 return 1.0-exp(-x);
}
float stokes_scale(float dr,float mu,float rho){
 const float R=.00015;
 return max(0.0,min((2.0/9.0)*params.c[15]*max(dr,0.0)*R*R/mu,.5*mu/(2.0*R*rho)));
}
void stir_field(int parity){
 float old[N];for(int i=0;i<N;i++)old[i]=field.cells[i].a.w;
 for(int i=0;i<N;i++){
  Cell a=field.cells[i];
  if(total(a)<=params.c[16]){a.a.w=0.0;a.b.x=0.0;field.cells[i]=a;continue;}
  float mobility=1.0/(1.0+effective_viscosity(a)/.04);
  float transmit=.06/params.c[14]*mobility,loss=.12+.40*(1.0-mobility);
  float source=i<4?p.stir*mobility:old[i-1];
  float target=source*transmit/(transmit+loss);
  a.a.w=clamp(old[i]+(target-old[i])*decay_fraction((transmit+loss)*p.h),0.0,1.0);
  a.b.x=mod(a.b.x+a.a.w*6.0*p.h,TAU);field.cells[i]=a;
 }
 memoryBarrierBuffer();
 for(int pass=0;pass<2;pass++){
  int color=pass==0?parity:1-parity;
  for(int i=color;i<N-1;i+=2){
    Cell a=field.cells[i],b=field.cells[i+1];float strength=min(a.a.w,b.a.w),va=total(a),vb=total(b);
    if(strength<=params.c[16]||va<=params.c[16]||vb<=params.c[16])continue;
    float f=.5*decay_fraction(2.0*p.h*.06/params.c[14]*strength);
    float volume=min(va,vb)*f,qa=volume/va,qb=volume/vb;
    vec3 aa=a.a.xyz,bb=b.a.xyz;
    vec3 flux=bb*qb-aa*qa; a.a.xyz=aa+flux; b.a.xyz=bb-flux;
    field.cells[i]=a;field.cells[i+1]=b;
  }
  memoryBarrierBuffer();
 }
}
void settle_sweep(int parity){
 for(int q=0;q<N-1;q++){
  int i=parity==0?q:N-2-q;
  Cell a=field.cells[i],b=field.cells[i+1];
  if(total(a)<=params.c[16]||total(b)<=params.c[16])continue;
  vec2 bp=aq_props(b);
  float settle=1.0-.5*(a.a.w+b.a.w);settle*=settle;
  float v=stokes_scale(bp.x-params.c[4],bp.y,bp.x);
  float f=decay_fraction(p.h*settle*v/params.c[14]);
  float moved=f*min(a.a.z,aqueous(b));
  if(moved>params.c[16]){
   float x=b.a.x/aqueous(b);
   float wx=min(b.a.x,moved*x),gx=min(b.a.y,moved*(1.0-x));
   float sum=wx+gx;
   a.a.z-=sum;b.a.z+=sum;
   a.a.x+=wx;b.a.x-=wx;a.a.y+=gx;b.a.y-=gx;
  }
  vec2 ap=aq_props(a);bp=aq_props(b);
  v=stokes_scale(bp.x-ap.x,.5*(ap.y+bp.y),bp.x);
  f=decay_fraction(p.h*settle*v/params.c[14]);
  float n=min(aqueous(a),aqueous(b));
  if(n>params.c[16]){
   float x=a.a.y/aqueous(a),y=b.a.y/aqueous(b),conv=n*f*(x-y);
   float w=.5*(glycerol_w(a)+glycerol_w(b));
   float fraction=clamp((w-.02)/.78,0.0,1.0);
   float diff=exp(log(9.28e-10)*(1.0-fraction)+log(1.63e-10)*fraction)*params.c[6];
   float fd=.5*decay_fraction(2.0*p.h*diff/(params.c[14]*params.c[14]));
   float change=clamp(conv+n*fd*(x-y),-min(a.a.x,b.a.y),min(a.a.y,b.a.x));
   a.a.y-=change;b.a.y+=change;a.a.x+=change;b.a.x-=change;
  }
  field.cells[i]=a;field.cells[i+1]=b;memoryBarrierBuffer();
 }
}
void main(){
 int parity=int(field.cells[0].b.y);
 for(int k=0;k<int(p.steps);k++){
  stir_field(parity);settle_sweep(parity);parity=1-parity;
 }
 field.cells[0].b.y=float(parity);
}
"""
var rd
var shader:RID
var pipeline:RID
var state_buffer:RID
var constants_buffer:RID
var uniform_set:RID
var available:=false
func setup()->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:cleanup();return false
	var error=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not error.is_empty():print("LAYERS_GPU_COMPILE ",error);cleanup();return false
	shader=rd.shader_create_from_spirv(sp)
	if not shader.is_valid():cleanup();return false
	pipeline=rd.compute_pipeline_create(shader)
	state_buffer=rd.storage_buffer_create(40*8*4)
	constants_buffer=rd.storage_buffer_create(18*4)
	var uniforms=COMPUTE_ACCESS.uniforms()
	for i in 2:
		var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=i;u.add_id([state_buffer,constants_buffer][i]);uniforms.append(u)
	uniform_set=rd.uniform_set_create(uniforms,shader,0)
	available=pipeline.is_valid() and uniform_set.is_valid()
	return available
func upload(columns:PackedFloat32Array,constants:PackedFloat32Array)->bool:
	if not available or columns.size()!=320 or constants.size()!=18:return false
	var a=columns.to_byte_array();var b=constants.to_byte_array()
	return rd.buffer_update(state_buffer,0,a.size(),a)==OK and rd.buffer_update(constants_buffer,0,b.size(),b)==OK
func advance(dt:float,stir:float)->bool:
	if not available or not is_finite(dt) or dt<=0. or not is_finite(stir):return false
	var steps:int=clampi(ceili(dt/.25),1,512)
	var data=PackedFloat32Array([dt/steps,clampf(stir,0.,1.),steps,0.]).to_byte_array()
	var cl=rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniform_set,0)
	rd.compute_list_set_push_constant(cl,data,data.size())
	rd.compute_list_dispatch(cl,1,1,1)
	rd.compute_list_end();rd.submit();rd.sync()
	return true
func readback()->PackedFloat32Array:
	return rd.buffer_get_data(state_buffer).to_float32_array() if available else PackedFloat32Array()
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniform_set,pipeline,shader,state_buffer,constants_buffer]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null



# Rebase from an already validated, host-normalized UI checkpoint only.
# No extra GPU readback and no CPU physics; a 1280-byte state upload.
func rebase(columns:PackedFloat32Array)->bool:
	if not available or columns.size()!=320:return false
	var bytes=columns.to_byte_array()
	return rd.buffer_update(state_buffer,0,bytes.size(),bytes)==OK
