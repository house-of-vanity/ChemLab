extends RefCounted
const COMPUTE_ACCESS=preload("res://compute_access.gd")
# Generic molecular families and finite-headspace mixture. Catalog stays on GPU.
const CODE="""
#version 450
layout(local_size_x=64) in;
layout(set=0,binding=0,std430) readonly buffer Catalog {float v[];} cat;
layout(set=0,binding=1,std430) readonly buffer Ph {float v[];} phs;
layout(set=0,binding=2,std430) writeonly buffer Result {float v[];} outbuf;
layout(push_constant,std430) uniform Params {uint families;uint rows;uint mixture;uint pad1;} p;
float inp(uint i){return phs.v[p.rows+i];}
float c(uint i){return phs.v[p.rows+9u+p.families+i];}
float spec(uint base,float ph,out float w[7]){
 uint n=uint(cat.v[base]);float high=-1e30;
 for(uint j=0u;j<n;j++){uint k=base+1u+3u*j;w[j]=ph*cat.v[k]+cat.v[k+1u];high=max(high,w[j]);}
 float sum=0.0;
 for(uint j=0u;j<n;j++){w[j]=pow(10.0,w[j]-high);sum+=w[j];}
 float charge=0.0;
 for(uint j=0u;j<7u;j++){w[j]=j<n?w[j]/sum:0.0;if(j<n)charge+=w[j]*cat.v[base+3u+3u*j];}
 return charge;
}
struct Env {float tk;float kw;float kh;float k1;float k2;float vl;float gc;float dry;float total_c;float vapor;};
Env make_env(){
 Env e;e.tk=inp(0u)+273.15;
 e.kw=c(0u)*exp(-c(1u)/c(2u)*(1.0/e.tk-1.0/c(3u)));
 e.kh=c(4u)*exp(c(5u)*(1.0/e.tk-1.0/c(3u)));
 e.k1=pow(10.0,-(c(6u)+c(7u)*(inp(0u)-25.0)));
 e.k2=pow(10.0,-(c(8u)+c(9u)*(inp(0u)-25.0)));
 e.vl=inp(5u)/1000.0;e.gc=(c(17u)-inp(5u))*1e-6/(c(2u)*e.tk);
 e.dry=inp(2u)>0.5?inp(1u)*1000.0*e.tk/c(3u):0.0;
 e.total_c=e.dry*c(13u)*e.gc;
 float tau=1.0-e.tk/c(21u);
 e.vapor=c(22u)*exp(c(21u)/e.tk*(c(23u)*tau+c(24u)*pow(tau,1.5)+c(25u)*pow(tau,3.0)+c(26u)*pow(tau,3.5)+c(27u)*pow(tau,4.0)+c(28u)*pow(tau,7.5)));
 return e;
}
vec4 carbon(Env e,float ph){
 float h=pow(10.0,-ph);float r1=e.k1/h,r2=r1*e.k2/h;
 float pc=e.total_c/(e.gc+e.kh*e.vl*(1.0+r1+r2));
 return vec4(pc,e.kh*pc,e.kh*pc*r1,e.kh*pc*r2);
}
float indicator(float ph){return 1.0/(1.0+pow(10.0,c(18u)-ph));}
float resid(Env e,float ph){
 float h=pow(10.0,-ph);vec4 co=carbon(e,ph);
 float q=h-e.kw/h+(inp(7u)-inp(6u))/inp(5u)-co.z-2.0*co.w-inp(8u)/inp(5u)*indicator(ph);
 for(uint j=0u;j<p.families;j++){float w[7];q+=inp(9u+j)/inp(5u)*spec(j*22u,ph,w);}
 return q;
}
float solve_ph(Env e,out float status){
 float lo=c(19u),hi=c(20u);status=0.0;
 if(inp(3u)>0.5)return clamp(inp(4u),lo,hi);
 if(resid(e,lo)<0.0){status=-1.0;return lo;}
 if(resid(e,hi)>0.0){status=1.0;return hi;}
 for(int i=0;i<36;i++){float mid=(lo+hi)*0.5;if(resid(e,mid)>0.0)lo=mid;else hi=mid;}
 return (lo+hi)*0.5;
}
void main(){
 uint i=gl_GlobalInvocationID.x;uint n=p.families*p.rows;
 if(i>=n+(p.mixture>0u?1u:0u))return;
 if(i==n){
   Env e=make_env();float status;float ph=solve_ph(e,status);vec4 co=carbon(e,ph);uint b=n*8u;
   outbuf.v[b]=ph;outbuf.v[b+1u]=resid(e,ph);outbuf.v[b+2u]=status;outbuf.v[b+3u]=e.kw;
   outbuf.v[b+4u]=(e.dry*(1.0-c(13u))+co.x)/1000.0+e.vapor;
   outbuf.v[b+5u]=e.vapor;outbuf.v[b+6u]=e.dry*c(10u)/1000.0;outbuf.v[b+7u]=co.x/1000.0;
   outbuf.v[b+8u]=co.y*e.vl*1000.0;outbuf.v[b+9u]=co.z*e.vl*1000.0;outbuf.v[b+10u]=co.w*e.vl*1000.0;
   outbuf.v[b+11u]=co.x*e.gc*1000.0;outbuf.v[b+12u]=e.dry*c(11u)/1000.0;outbuf.v[b+13u]=e.dry*c(12u)/1000.0;outbuf.v[b+14u]=indicator(ph);return;
 }
 uint base=(i%p.families)*22u;float ph=phs.v[i/p.families];
 if(p.mixture>0u && i/p.families==p.rows-1u){Env e=make_env();float status;ph=solve_ph(e,status);}
 float w[7];float charge=spec(base,ph,w);
 for(uint j=0u;j<7u;j++)outbuf.v[i*8u+j]=w[j];
 outbuf.v[i*8u+7u]=charge;
}
"""
var rd
var shader:RID
var pipeline:RID
var catalog:RID
var inputs:RID
var output:RID
var uniforms:RID
var available=false
var family_count=0
var capacity=258
var mix_constants:PackedFloat32Array
func setup(coefficients:PackedFloat32Array, constants:PackedFloat32Array=PackedFloat32Array())->bool:
	if RenderingServer.get_current_rendering_method()=="gl_compatibility":return false
	family_count=coefficients.size()/22;mix_constants=constants
	if family_count<1:return false
	rd=COMPUTE_ACCESS.device()
	if rd==null:return false
	var source=COMPUTE_ACCESS.source();source.source_compute=CODE
	var sp=rd.shader_compile_spirv_from_source(source)
	if sp==null:return false
	var err=sp.get_stage_compile_error(COMPUTE_ACCESS.stage_compute())
	if not err.is_empty():push_error(err);cleanup();return false
	shader=rd.shader_create_from_spirv(sp);pipeline=rd.compute_pipeline_create(shader)
	catalog=rd.storage_buffer_create(coefficients.size()*4,coefficients.to_byte_array())
	inputs=rd.storage_buffer_create((capacity+9+family_count+29)*4)
	output=rd.storage_buffer_create((capacity*family_count*8+15)*4)
	var us=COMPUTE_ACCESS.uniforms()
	for i in 3:
		var u=COMPUTE_ACCESS.uniform();u.uniform_type=COMPUTE_ACCESS.storage_buffer();u.binding=i;u.add_id([catalog,inputs,output][i]);us.append(u)
	uniforms=rd.uniform_set_create(us,shader,0)
	available=pipeline.is_valid() and uniforms.is_valid();return available
func evaluate(phs:PackedFloat32Array)->PackedFloat32Array:
	return dispatch(phs,PackedFloat32Array())
func evaluate_mixture(phs:PackedFloat32Array,env:PackedFloat32Array)->PackedFloat32Array:
	if env.size()!=9+family_count or mix_constants.size()!=29:return PackedFloat32Array()
	return dispatch(phs,env)
func dispatch(phs:PackedFloat32Array,env:PackedFloat32Array)->PackedFloat32Array:
	if not available or phs.is_empty() or phs.size()>capacity:return PackedFloat32Array()
	var packed=phs.duplicate();var has_mix=not env.is_empty()
	if has_mix:packed.append_array(env);packed.append_array(mix_constants)
	var bytes=packed.to_byte_array();rd.buffer_update(inputs,0,bytes.size(),bytes)
	var args=PackedInt32Array([family_count,phs.size(),1 if has_mix else 0,0]).to_byte_array()
	var cl=rd.compute_list_begin();rd.compute_list_bind_compute_pipeline(cl,pipeline);rd.compute_list_bind_uniform_set(cl,uniforms,0)
	rd.compute_list_set_push_constant(cl,args,args.size())
	rd.compute_list_dispatch(cl,ceili(float(phs.size()*family_count+(1 if has_mix else 0))/64.),1,1)
	rd.compute_list_end();rd.submit();rd.sync()
	return rd.buffer_get_data(output,0,(phs.size()*family_count*8+(15 if has_mix else 0))*4).to_float32_array()
func cleanup():
	available=false
	if rd!=null:
		for rid in [uniforms,pipeline,shader,catalog,inputs,output]:
			if rid.is_valid():rd.free_rid(rid)
		rd.free();rd=null
