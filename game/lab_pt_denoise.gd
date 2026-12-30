extends CompositorEffect
## Lightweight native PT fallback for RR off. Runs after native raytrace and
## before DLSS SR/TAA; uses accepted HDR color, native depth and motion vectors.
## No old RTX pipeline, no change to simulation. Transparent peel depth may
## represent the dominant surface rather than every optical interface.
const CTX=&"chemlab_pt_denoise"
const TEMPORAL="""
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D color_tex;
layout(set=0,binding=1) uniform sampler2D depth_tex;
layout(set=0,binding=2) uniform sampler2D motion_tex;
layout(set=0,binding=3) uniform sampler2D history_tex;
layout(set=0,binding=4) uniform sampler2D history_depth_tex;
layout(rgba16f,set=0,binding=5) uniform restrict writeonly image2D result_tex;
layout(r32f,set=0,binding=6) uniform restrict writeonly image2D result_depth;
layout(push_constant,std430) uniform Params { int width; int height; int use_history; int pad; } pc;
vec3 safe_color(vec3 c){return clamp(c,vec3(0.),vec3(64.));}
float luma(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
float depth_match(float a,float b){return exp(-abs(a-b)/max(.00012,.025*max(a,b)));}
void main(){
 ivec2 sz=ivec2(pc.width,pc.height),p=ivec2(gl_GlobalInvocationID.xy);
 if(any(greaterThanEqual(p,sz)))return;
 vec3 center=safe_color(texelFetch(color_tex,p,0).rgb);
 float depth=texelFetch(depth_tex,p,0).r;
 vec3 sum=vec3(0.),sum2=vec3(0.); float total=0.;
 // Nine-tap edge-aware spatial estimate with a wider footprint on large
 // buffers. Temporal accumulation supplies the remaining samples.
 int stride=pc.width>=1800?2:1;
 for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
  ivec2 q=clamp(p+ivec2(x,y)*stride,ivec2(0),sz-1);
  vec3 c=safe_color(texelFetch(color_tex,q,0).rgb);
  float d=texelFetch(depth_tex,q,0).r;
  float w=exp(-float(x*x+y*y)*.14)*depth_match(depth,d);
  // In Monte Carlo noisy input, luminance alone is not a reliable edge.
  w*=1./(1.+.17*abs(log2(1.+luma(c))-log2(1.+luma(center))));
  sum+=c*w;sum2+=c*c*w;total+=w;
 }
 vec3 mean=sum/max(total,.001),sigma=sqrt(max(sum2/max(total,.001)-mean*mean,vec3(.00004)));
 vec3 current=mix(mean,clamp(center,max(vec3(0.),mean-sigma*2.7),mean+sigma*2.7),.30);
 vec2 uv=(vec2(p)+.5)/vec2(sz),mv=texelFetch(motion_tex,p,0).xy;
 vec2 prev=uv+mv;
 float age=1.;vec3 result=current;
 if(pc.use_history!=0 && all(lessThan(abs(mv),vec2(.5))) && all(greaterThan(prev,vec2(0.))) && all(lessThan(prev,vec2(1.)))){
  vec4 h=texture(history_tex,prev);
  float pd=texture(history_depth_tex,prev).r;
  float valid=depth_match(depth,pd);
  if(valid>.4 && h.a>=1.){
   vec3 hist=clamp(h.rgb,max(vec3(0.),mean-sigma*2.2-vec3(.025)),mean+sigma*2.2+vec3(.025));
   float motion_px=length(mv*vec2(sz));
   float weight=min(.92,h.a/(1.+h.a))*valid*exp(-motion_px*.025);
   result=mix(current,hist,weight);age=min(16.,1.+h.a*valid);
  }
 }
 imageStore(result_tex,p,vec4(result,age));imageStore(result_depth,p,vec4(depth));
}
"""
const COPY="""
#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform sampler2D result_tex;
layout(rgba16f,set=0,binding=1) uniform restrict writeonly image2D color_tex;
void main(){ivec2 p=ivec2(gl_GlobalInvocationID.xy);if(any(greaterThanEqual(p,imageSize(color_tex))))return;imageStore(color_tex,p,vec4(texelFetch(result_tex,p,0).rgb,1.));}
"""
var rd:RenderingDevice
var temporal_shader:RID
var copy_shader:RID
var temporal_pipeline:RID
var copy_pipeline:RID
var nearest:RID
var linear_filter:RID
var history_epoch=0
var rendered_epoch=-1
var history_index=0
var last_size=Vector2i.ZERO
var last_buffer_id=0
var ready_logged=false
var dispatched=false
var failed=false
func _init():
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color=true;access_resolved_depth=true;needs_motion_vectors=true
	RenderingServer.call_on_render_thread(_setup)

func reset_history():history_epoch+=1;dispatched=false

func _make_shader(source:String)->RID:
	var shader_source=RDShaderSource.new();shader_source.source_compute=source
	var spirv=rd.shader_compile_spirv_from_source(shader_source)
	var err=spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not err.is_empty():push_error("LAB_PT_DENOISE shader: "+err);return RID()
	return rd.shader_create_from_spirv(spirv)

func _setup():
	rd=RenderingServer.get_rendering_device()
	if rd==null:failed=true;return
	temporal_shader=_make_shader(TEMPORAL);copy_shader=_make_shader(COPY)
	if not temporal_shader.is_valid() or not copy_shader.is_valid():failed=true;return
	temporal_pipeline=rd.compute_pipeline_create(temporal_shader);copy_pipeline=rd.compute_pipeline_create(copy_shader)
	var state=RDSamplerState.new();state.mag_filter=RenderingDevice.SAMPLER_FILTER_NEAREST;state.min_filter=RenderingDevice.SAMPLER_FILTER_NEAREST
	state.repeat_u=RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE;state.repeat_v=RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	nearest=rd.sampler_create(state)
	state.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR;state.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
	linear_filter=rd.sampler_create(state)
	failed=not temporal_pipeline.is_valid() or not copy_pipeline.is_valid()

func _notification(what):
	if what==NOTIFICATION_PREDELETE and rd!=null:
		for rid in [temporal_pipeline,copy_pipeline,temporal_shader,copy_shader,nearest,linear_filter]:
			if rid.is_valid():rd.free_rid(rid)

func _sample(binding:int,sampler:RID,texture:RID)->RDUniform:
	var uniform=RDUniform.new();uniform.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE;uniform.binding=binding
	uniform.add_id(sampler);uniform.add_id(texture);return uniform

func _image(binding:int,texture:RID)->RDUniform:
	var uniform=RDUniform.new();uniform.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE;uniform.binding=binding;uniform.add_id(texture);return uniform

func _render_callback(_kind:int,render_data:RenderData):
	if failed or not temporal_pipeline.is_valid():return
	var buffers=render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers==null or buffers.get_view_count()!=1:return
	var size=buffers.get_internal_size()
	if size.x<1 or size.y<1:return
	var color=buffers.get_color_layer(0);var depth=buffers.get_depth_layer(0);var motion=buffers.get_velocity_layer(0)
	if not color.is_valid() or not depth.is_valid() or not motion.is_valid():return
	if rd.texture_get_format(color).format!=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
		if not ready_logged:print("LAB_PT_DENOISE unsupported HDR format");ready_logged=true
		return
	if buffers.get_instance_id()!=last_buffer_id or size!=last_size or not buffers.has_texture(CTX,&"history0"):
		buffers.clear_context(CTX)
		var usage=RenderingDevice.TEXTURE_USAGE_STORAGE_BIT|RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		for i in 2:
			buffers.create_texture(CTX,StringName("history%d"%i),RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
			buffers.create_texture(CTX,StringName("depth%d"%i),RenderingDevice.DATA_FORMAT_R32_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
		last_buffer_id=buffers.get_instance_id();last_size=size;rendered_epoch=-1;history_index=0
	var out_index=1-history_index
	var old_color=buffers.get_texture(CTX,StringName("history%d"%history_index));var old_depth=buffers.get_texture(CTX,StringName("depth%d"%history_index))
	var out_color=buffers.get_texture(CTX,StringName("history%d"%out_index));var out_depth=buffers.get_texture(CTX,StringName("depth%d"%out_index))
	var uniforms:Array[RDUniform]=[_sample(0,nearest,color),_sample(1,nearest,depth),_sample(2,nearest,motion),_sample(3,linear_filter,old_color),_sample(4,nearest,old_depth),_image(5,out_color),_image(6,out_depth)]
	var set=UniformSetCacheRD.get_cache(temporal_shader,0,uniforms)
	var copy_set=UniformSetCacheRD.get_cache(copy_shader,0,[_sample(0,nearest,out_color),_image(1,color)])
	if not set.is_valid() or not copy_set.is_valid():return
	var pc=PackedInt32Array([size.x,size.y,int(rendered_epoch==history_epoch),0]).to_byte_array()
	var list=rd.compute_list_begin();rd.compute_list_bind_compute_pipeline(list,temporal_pipeline);rd.compute_list_bind_uniform_set(list,set,0)
	rd.compute_list_set_push_constant(list,pc,pc.size());rd.compute_list_dispatch(list,ceili(size.x/8.),ceili(size.y/8.),1);rd.compute_list_add_barrier(list)
	rd.compute_list_bind_compute_pipeline(list,copy_pipeline);rd.compute_list_bind_uniform_set(list,copy_set,0);rd.compute_list_dispatch(list,ceili(size.x/8.),ceili(size.y/8.),1);rd.compute_list_end()
	history_index=out_index;rendered_epoch=history_epoch;dispatched=true
	if not ready_logged:print("LAB_PT_DENOISE dispatched temporal/depth-aware spatial ",size);ready_logged=true

