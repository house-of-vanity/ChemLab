extends CompositorEffect
## Native PT transparent peels do not bend rays. When the observer enters an
## actual liquid, model the intervening measured-medium segment using bounded
## Beer-Lambert extinction/scatter, before RR/SR and tone mapping. This is a
## camera-medium approximation, not a claim of full dielectric ray transport.
const COMPUTE="""
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(rgba16f,set=0,binding=0) uniform image2D color_tex;
layout(set=0,binding=1) uniform sampler2D depth_tex;
layout(push_constant,std430) uniform Params {
 vec4 origin_bottom; vec4 center_top; vec4 bx_radius; vec4 by_scatter;
 vec4 bz_proj_x; vec4 extinction_proj_y; vec4 tint_pz; vec4 pw;
} pc;
void main(){
 ivec2 pix=ivec2(gl_GlobalInvocationID.xy),sz=imageSize(color_tex);
 if(any(greaterThanEqual(pix,sz)))return;
 vec2 uv=(vec2(pix)+.5)/vec2(sz);
 vec3 local_dir=normalize(vec3((uv.x*2.-1.)/pc.bz_proj_x.w,(1.-uv.y*2.)/pc.extinction_proj_y.w,-1.));
 vec3 dir=normalize(pc.bx_radius.xyz*local_dir.x+pc.by_scatter.xyz*local_dir.y+pc.bz_proj_x.xyz*local_dir.z);
 vec2 radial=pc.origin_bottom.xz-pc.center_top.xz;
 float a=dot(dir.xz,dir.xz),b=dot(radial,dir.xz),c=dot(radial,radial)-pc.bx_radius.w*pc.bx_radius.w;
 float side=a>1e-6?max(0.,(-b+sqrt(max(0.,b*b-a*c)))/a):10000.;
 float vertical=dir.y>1e-5?(pc.center_top.w-pc.origin_bottom.y)/dir.y:(dir.y< -1e-5?(pc.origin_bottom.w-pc.origin_bottom.y)/dir.y:10000.);
 float distance=max(0.,min(side,vertical));
 float depth=texelFetch(depth_tex,pix,0).r;
 if(depth>0.){
  float z=abs(pc.pw.x/max(1e-5,abs(depth+pc.tint_pz.w)));
  distance=min(distance,z/max(.001,abs(local_dir.z)));
 }
 vec3 extinction=max(vec3(0.),pc.extinction_proj_y.rgb+vec3(pc.by_scatter.w));
 vec3 transmission=exp(-extinction*distance);
 vec4 hdr=imageLoad(color_tex,pix);
 vec3 scatter_tint=pc.tint_pz.rgb*vec3(.11,.085,.055)*clamp(pc.by_scatter.w,0.,1.);
 imageStore(color_tex,pix,vec4(hdr.rgb*transmission+scatter_tint*(1.-transmission),hdr.a));
}
"""
var rd:RenderingDevice
var shader:RID
var pipeline:RID
var sampler:RID
var mutex=Mutex.new()
var params:Dictionary={}
var logged=false
func _init():
 effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
 access_resolved_color=true;access_resolved_depth=true;enabled=false
 RenderingServer.call_on_render_thread(_setup)
func _setup():
 rd=RenderingServer.get_rendering_device()
 if rd==null:return
 var src=RDShaderSource.new();src.source_compute=COMPUTE
 var spirv=rd.shader_compile_spirv_from_source(src)
 var err=spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
 if not err.is_empty():push_error("LAB_PT_IMMERSION shader: "+err);return
 shader=rd.shader_create_from_spirv(spirv);pipeline=rd.compute_pipeline_create(shader)
 var state=RDSamplerState.new();state.mag_filter=RenderingDevice.SAMPLER_FILTER_NEAREST;state.min_filter=RenderingDevice.SAMPLER_FILTER_NEAREST;sampler=rd.sampler_create(state)
func set_medium(data:Dictionary):
 mutex.lock();params=data;mutex.unlock()
 enabled=not data.is_empty()
func _render_callback(_kind:int,render_data:RenderData):
 if not pipeline.is_valid():return
 mutex.lock();var data=params.duplicate();mutex.unlock()
 if data.is_empty():return
 var buffers=render_data.get_render_scene_buffers() as RenderSceneBuffersRD
 var scene=render_data.get_render_scene_data()
 if buffers==null or scene==null or buffers.get_view_count()!=1:return
 var color=buffers.get_color_layer(0);var depth=buffers.get_depth_layer(0)
 if not color.is_valid() or not depth.is_valid() or rd.texture_get_format(color).format!=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:return
 var cam:Transform3D=scene.get_cam_transform();var proj:Projection=scene.get_cam_projection()
 var center:Vector3=data.center;var ext:Vector3=data.extinction;var tint:Vector3=data.tint
 var pc=PackedFloat32Array([cam.origin.x,cam.origin.y,cam.origin.z,data.bottom,center.x,center.y,center.z,data.top,cam.basis.x.x,cam.basis.x.y,cam.basis.x.z,data.radius,cam.basis.y.x,cam.basis.y.y,cam.basis.y.z,data.scatter,cam.basis.z.x,cam.basis.z.y,cam.basis.z.z,proj.x.x,ext.x,ext.y,ext.z,proj.y.y,tint.x,tint.y,tint.z,proj.z.z,proj.w.z,0.,0.,0.]).to_byte_array()
 var u=RDUniform.new();u.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE;u.binding=0;u.add_id(color)
 var d=RDUniform.new();d.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE;d.binding=1;d.add_id(sampler);d.add_id(depth)
 var uniforms:Array[RDUniform]=[u,d];var set=UniformSetCacheRD.get_cache(shader,0,uniforms)
 if not set.is_valid():return
 var size=buffers.get_internal_size();var list=rd.compute_list_begin();rd.compute_list_bind_compute_pipeline(list,pipeline);rd.compute_list_bind_uniform_set(list,set,0);rd.compute_list_set_push_constant(list,pc,pc.size());rd.compute_list_dispatch(list,ceili(size.x/8.),ceili(size.y/8.),1);rd.compute_list_end()
 if not logged:print("LAB_PT_IMMERSION_DISPATCH ",size);logged=true
func _notification(what):
 if what==NOTIFICATION_PREDELETE and rd!=null:
  for rid in [pipeline,shader,sampler]:
   if rid.is_valid():rd.free_rid(rid)
