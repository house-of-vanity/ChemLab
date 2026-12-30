@tool
extends CompositorEffect
class_name RayTracingCompositorEffect

enum DebugMode {
	FULL_RAYTRACED = 0,
	NORMALS = 1,
	ALBEDO = 2,
	DIRECT_SHADOWS_ONLY = 3,
	REFLECTIONS_ONLY = 4,
	# Hybrid mode checks (need hybrid_mode on): what Godot's own buffers say.
	HYBRID_POSITION = 5,        ## world position rebuilt from the depth buffer, as a 1 m grid
	HYBRID_NORMAL = 6,          ## Godot's normal buffer, in world space
	HYBRID_VELOCITY = 7,        ## Godot's motion vectors
	HYBRID_POSITION_ERROR = 8,  ## |depth-rebuilt position - traced hit|: 1.0 = 10 cm
	HYBRID_NORMAL_ERROR = 9,    ## angle between Godot's normal and the traced one: 1.0 = 45 degrees
	HYBRID_LIGHT_RATIO = 10,    ## hybrid mode's lighting factor (white = fully lit, dark = shadowed)
}

const TEX_ARRAY_SIZE := 512
const SCRIPT_SCHEMA_VERSION := 7

enum QualityPreset {
	CUSTOM = 0,  ## leave every setting as it is
	LOW = 1,     ## hybrid: 1 light sample, interleaved tracing, no GI
	MEDIUM = 2,  ## hybrid: 1 light sample, interleaved tracing, GI
	HIGH = 3,    ## hybrid: 2 light samples, every pixel every frame, GI
}

## True if this device can run the effect (hardware ray tracing pipelines on the
## Forward+/Vulkan renderer). In hybrid mode, check this before turning a light's
## `shadow_enabled` off: without ray tracing the effect does nothing, and that light
## would have no shadows at all.
static func hardware_supported() -> bool:
	var device := RenderingServer.get_rendering_device()
	return device != null and device.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE)

@export_group("Ray Tracing")
## Sets the hybrid-mode settings below in one go (CUSTOM: leave them as they are).
@export var quality_preset: QualityPreset = QualityPreset.CUSTOM:
	set(v):
		quality_preset = v
		match v:
			QualityPreset.LOW:
				hybrid_light_samples = 1
				hybrid_interleave = true
				hybrid_gi_strength = 0.0
				hybrid_filter_strength = 1.0
			QualityPreset.MEDIUM:
				hybrid_light_samples = 1
				hybrid_interleave = true
				hybrid_gi_strength = 1.0
				hybrid_filter_strength = 1.0
			QualityPreset.HIGH:
				hybrid_light_samples = 2
				hybrid_interleave = false
				hybrid_gi_strength = 1.0
				hybrid_filter_strength = 1.0
@export var render_in_editor: bool = true
@export var debug_mode: DebugMode = DebugMode.FULL_RAYTRACED
@export_range(0, 12) var max_reflection_bounces: int = 6
## Hybrid mode: keep Godot's own picture (any material, any shader) and add ray traced
## shadows on top. The visible surfaces come from Godot's depth and normal buffers;
## each light whose own `shadow_enabled` is OFF gets ray traced shadows (lights that
## keep their raster shadows are left to Godot). The image is scaled per pixel by
## (ambient + lit light) / (ambient + all light), so albedo and textures cancel out.
@export var hybrid_mode: bool = false:
	set(v):
		hybrid_mode = v
		needs_normal_roughness = v
		needs_motion_vectors = v
## Hybrid mode: shadow rays per pixel shared by all traced omni/spot lights, each one
## picked at random by its brightness there (the cost doesn't grow with the number of
## lamps). 0 = trace every light (exact, slower). Directional lights are always traced.
@export_range(0, 4) var hybrid_light_samples: int = 1
## Hybrid mode: at most this many lights per frame (the brightest near the camera).
@export_range(1, 256) var hybrid_max_lights: int = 64
## Hybrid mode: while the camera moves, reuse last frame's lighting where the same
## surface was (reprojection), instead of starting from one noisy sample.
@export var hybrid_temporal: bool = true
## Hybrid mode: while moving, trace each pixel only 1 frame in 4 (a rotating 2x2
## pattern) and reuse its history in between: about 4x cheaper.
@export var hybrid_interleave: bool = true
## Hybrid mode: edge-aware smoothing of the lighting factor while it's still noisy
## (fades out as a still image converges). 0 = off.
@export_range(0.0, 1.0) var hybrid_filter_strength: float = 1.0
## Hybrid mode: one bounce of ray traced indirect light instead of Godot's flat ambient
## (sky light where it's visible, colour bleeding from nearby surfaces, darker corners).
## 0 = off, 1 = full. One extra ray per pixel.
@export_range(0.0, 1.0) var hybrid_gi_strength: float = 0.0
## Hybrid GI: how far the indirect rays look for surfaces (metres); beyond, the sky.
@export_range(0.5, 200.0) var hybrid_gi_distance: float = 30.0
@export_range(0.0, 1.0) var ambient_strength: float = 0.12
@export_range(0.0, 1.0) var shadow_reflection_dampening: float = 0.35
@export var sync_world_environment: bool = true
@export var sky_color: Color = Color(0.38, 0.62, 0.92)
@export var sky_horizon_color: Color = Color(0.75, 0.85, 0.95)
@export var sky_ground_color: Color = Color(0.20, 0.18, 0.16)
@export_range(1.0, 2.5) var default_glass_ior: float = 1.5
@export_range(64, 8192) var max_multimesh_instances: int = 1024

@export_group("RT Bubble (large worlds)")
## Only ray trace what lies within this distance of the camera (or of the node in
## the `bubble_center_group`). Meshes, MultiMesh instances and lights farther away
## are left out of the acceleration structure entirely. 0 = trace the whole scene.
@export_range(0.0, 2000.0, 1.0, "or_greater", "suffix:m") var rt_radius: float = 0.0
## If a node in this group exists, the bubble follows it (e.g. the player) instead of the camera.
@export var bubble_center_group: StringName = &"rt_bubble_center"
## Walk the scene again only after the centre moves this far (or after bubble_rescan_seconds);
## in between, the last scan is reused. Moving objects belong in the `rt_dynamic` group.
@export_range(1.0, 200.0, 1.0, "suffix:m") var bubble_rescan_distance: float = 20.0
@export_range(0.1, 10.0, 0.1, "suffix:s") var bubble_rescan_seconds: float = 1.0
## A rescan runs in slices of at most this much main-thread time per frame (so walking
## through a big world doesn't hitch); the previous scan stays in use until it's done.
@export_range(0.1, 20.0, 0.1, "suffix:ms") var bubble_scan_budget_ms: float = 1.5
## Over this last stretch of the radius, ray traced results fade into Godot's own
## (hybrid: its unshadowed lighting; full mode: its raster image), so there's no seam.
@export_range(0.0, 200.0, 1.0, "suffix:m") var bubble_fade: float = 20.0

@export_group("Path Tracing, GI & Denoiser")
@export var temporal_accumulation: bool = true
@export var editor_auto_converge: bool = true
@export_range(1, 8) var samples_per_frame: int = 1
@export_range(1, 512) var max_accumulated_samples: int = 128
@export var global_illumination: bool = true
@export_range(0.0, 3.0) var gi_intensity: float = 1.4
@export_range(0.0, 1.0) var soft_shadow_radius: float = 0.15
@export var glossy_reflections: bool = true
@export var frosted_glass: bool = false
@export var denoiser_enabled: bool = true
## Interactive renderer: trace every frame with a fixed stratified pattern and
## constant denoising; never change image quality when camera/scene moves.
@export var live_stable_sampling: bool = false
@export_range(1,2) var live_shadow_samples: int = 1
@export_range(0.0, 1.0) var denoiser_strength: float = 0.9

@export_group("Fallback Light (used when the scene has no DirectionalLight3D)")
@export var fallback_light_direction: Vector3 = Vector3(0.4, -0.8, -0.4)
@export var fallback_light_color: Color = Color.WHITE
@export var fallback_light_energy: float = 1.2

const AEROSOL_DENSITY_SOURCE=preload("res://shaders/lab_aerosol_density.gdshaderinc")
const MAX_LOCAL_AEROSOLS=12
const RAYGEN_SOURCE := """
#version 460
#extension GL_EXT_ray_tracing : enable

struct HitPayload {
	vec3 position;
	float dist;
	vec3 normal;
	vec3 geometric_normal; // incident-side triangle normal (never a perturbed shading normal)
	vec3 albedo;
	vec3 emission;
	float alpha;
	float roughness;
	float metallic;
	float ior;
	bool hit;
	bool front_face;
	float haze;
	float scatter;
	bool diagnostic;
};

struct LightData {
	vec4 pos_type;     // xyz = position (omni/spot) or direction (dir), w = type (0=dir, 1=omni, 2=spot)
	vec4 dir_range;    // xyz = forward dir (spot), w = range
	vec4 color_energy; // rgb = color, w = energy
	vec4 params;       // x = attenuation, y = spot_cos, z = spot_atten, w = 1 if hybrid mode traces its shadow
};

layout(location = 0) rayPayloadEXT HitPayload payload;

layout(set = 0, binding = 0, rgba16f) uniform image2D color_image;
layout(set = 0, binding = 1) uniform accelerationStructureEXT tlas;

layout(set = 0, binding = 2, std140) uniform SceneParams {
	mat4 cam_to_world;
	vec4 proj_params;         // x = P[0][0], y = P[1][1], z = P[2][0], w = P[2][1]
	vec4 sky_top_bounces;     // xyz = sky top, w = max_bounces
	vec4 sky_horizon_ambient; // xyz = sky horizon, w = ambient_strength
	vec4 sky_ground_gi;       // xyz = sky ground, w = gi_intensity
	vec4 env_params;          // x = light_count, y = debug_mode, z = shadow_refl_damp, w = frame index (noise seed)
	vec4 accum_params;        // x = sample_count, y = max_samples, z = soft_shadow_radius, w = packed flags
	vec4 hybrid_params;       // x = P[2][2], y = P[3][2] (view projection), z = hybrid on, w = raster fallback (bubble on)
	vec4 hybrid_ambient;      // rgb = flat ambient light, w = sky ambient energy (if > 0: eval_sky(N) * w instead)
	vec4 light_grid;          // hybrid light grid: x/y = world x/z of its corner, z = cell size, w = cells per side (0 = off)
	vec4 light_grid2;         // x = number of directional lights (first in the buffer),
	                          // y = 1 if the hybrid filter pass applies the factor, z = interleave on
	mat4 prev_view_proj;      // last frame's world -> clip (hybrid reprojection)
	vec4 prev_cam;            // xyz = last frame's camera position, w = 1 if the history is usable
	mat4 view_proj;           // this frame's world -> clip (hybrid GI: find bounce hits on screen)
	vec4 gi_params;           // x = hybrid GI strength (0 = off), y = GI ray length
	vec4 bubble;              // RT bubble: xyz = centre, w = radius (0 = off)
	vec4 bubble2;             // x = width of the fade at its edge
	vec4 aerosol_params;      // x = actual active count, fixed bounded capacity
	vec4 aerosol_fields[60];  // 5 vec4 per local source; 8 radii for headspace
} params;

// Hybrid mode: Godot's own buffers for this view (1x1 placeholders when off).
layout(set = 0, binding = 10) uniform sampler2D depth_tex;
layout(set = 0, binding = 11) uniform sampler2D normal_roughness_tex;
layout(set = 0, binding = 12) uniform sampler2D velocity_tex;
// Hybrid light grid: per cell, a count then up to LIGHT_GRID_SLOTS light indices.
#define LIGHT_GRID_SLOTS 15
layout(set = 0, binding = 13, std430) readonly buffer LightGrid {
	int cells[];
} light_grid;

// World position of the surface Godot drew at `pixel`, from its (reversed-Z) depth.
// w = 0 where nothing was drawn (sky).
vec4 hybrid_world_position(ivec2 pixel, ivec2 img_size) {
	float depth = texelFetch(depth_tex, pixel, 0).r;
	if (depth <= 0.0) {
		return vec4(0.0);
	}
	vec2 ndc = (vec2(pixel) + 0.5) / vec2(img_size) * 2.0 - 1.0;
	float ndc_z = depth;  // the view projection Godot hands us already maps to this reversed 0..1 depth
	float view_z = -params.hybrid_params.y / (ndc_z + params.hybrid_params.x);
	vec3 view_pos = vec3(
		(ndc.x + params.proj_params.z) / params.proj_params.x * -view_z,
		(ndc.y + params.proj_params.w) / params.proj_params.y * -view_z,
		view_z
	);
	return vec4((params.cam_to_world * vec4(view_pos, 1.0)).xyz, 1.0);
}

// RT bubble: 0 inside, rising to 1 over the last bubble2.x metres of its radius
// (and beyond), where ray traced results fade into Godot's own.
float bubble_fade(vec3 p) {
	if (params.bubble.w <= 0.0) {
		return 0.0;
	}
	float r = params.bubble.w;
	return smoothstep(r - max(params.bubble2.x, 0.001), r, distance(p, params.bubble.xyz));
}

// World normal from Godot's normal-roughness buffer (view space, packed 0..1).
vec3 hybrid_world_normal(ivec2 pixel) {
	vec3 n_view = normalize(texelFetch(normal_roughness_tex, pixel, 0).xyz * 2.0 - 1.0);
	return normalize(mat3(params.cam_to_world) * n_view);
}

layout(set = 0, binding = 6, std430) readonly buffer LightBuffer {
	LightData items[];
} lights;

layout(set = 0, binding = 8, rgba32f) uniform image2D accum_image;
layout(set = 0, binding = 9, rgba16f) uniform writeonly image2D gbuffer_image;
// Hybrid: last frame's factor (rgb) and camera distance (a), for reprojection.
layout(set = 0, binding = 14, rgba32f) uniform readonly image2D history_image;
// Hybrid GI: Godot's colour as it was before this pass (bounce light from the screen).
layout(set = 0, binding = 15, rgba16f) uniform readonly image2D scene_color_image;

uint pcg_hash(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float rand01(inout uint seed) {
	seed = pcg_hash(seed);
	return float(seed) / 4294967295.0;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 eval_sky(vec3 dir) {
	vec3 sky_top = params.sky_top_bounces.xyz;
	vec3 sky_horizon = params.sky_horizon_ambient.xyz;
	vec3 sky_ground = params.sky_ground_gi.xyz;
	float y = dir.y;
	if (y >= 0.0) {
		return mix(sky_horizon, sky_top, pow(clamp(y, 0.0, 1.0), 0.55));
	}
	return mix(sky_horizon, sky_ground, pow(clamp(-y, 0.0, 1.0), 0.5));
}

int live_sample_index=0;
int live_sample_count=1;
int live_sample_dimension=0;
vec3 cone_from_uv(vec3 D, float cone_angle_rad, float r1, float r2) {
	if (cone_angle_rad <= 0.0001) {
		return D;
	}
	float cos_max = cos(clamp(cone_angle_rad, 0.0, 1.55));
	float cos_theta = mix(cos_max, 1.0, r1);
	float sin_theta = sqrt(max(0.0, 1.0 - cos_theta * cos_theta));
	float phi = 6.28318530718 * r2;

	vec3 up = abs(D.z) < 0.999 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(up, D));
	vec3 bitangent = cross(D, tangent);
	return normalize(tangent * (cos(phi) * sin_theta) + bitangent * (sin(phi) * sin_theta) + D * cos_theta);
}

bool live_coherent(){return (int(params.accum_params.w+.5)&2048)!=0;}
vec3 sample_cone(vec3 D, float angle, inout uint rng) {
 if(!live_coherent())return cone_from_uv(D,angle,rand01(rng),rand01(rng));
 float d=float(live_sample_dimension++);float k=float(live_sample_index);
 return cone_from_uv(D,angle,fract((k+.5)/float(live_sample_count)+d*.381966),fract(k*.618034+d*.414214));
}

vec3 sample_cosine_hemisphere(vec3 N, inout uint rng) {
	float r1 = rand01(rng);
	float r2 = rand01(rng);
	float phi = 6.28318530718 * r1;
	float cos_theta = sqrt(max(0.0, 1.0 - r2));
	float sin_theta = sqrt(max(0.0, r2));

	vec3 up = abs(N.z) < 0.999 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(up, N));
	vec3 bitangent = cross(N, tangent);
	return normalize(tangent * (cos(phi) * sin_theta) + bitangent * (sin(phi) * sin_theta) + N * cos_theta);
}

vec3 trace_shadow_transmittance_focused(vec3 origin, vec3 dir, float max_dist, bool focus_enabled) {
	vec3 transmittance = vec3(1.0);
	vec3 s_origin = origin;
	float s_rem = max_dist;
	float shadow_haze = 0.0;
	float first_boundary=10000.0;
	float focus=0.;
	float path_length=0.;
	float interface_count=0.;
	vec3 prev_normal=vec3(0.);
	float medium_ior=1.;
	for (int s_step = 0; s_step < 12; s_step++) {
		payload.hit = false;
		traceRayEXT(
			tlas,
			gl_RayFlagsOpaqueEXT,
			0xFF,
			0,
			0,
			0,
			s_origin,
			0.001,
			dir,
			s_rem,
			0
		);

		// Same extinction used by the camera ray, integrated over each
		// actual shadow-ray segment; no extra rays or per-material hack.
		float segment = payload.hit ? payload.dist : s_rem;
		if (shadow_haze > .001) {
			transmittance *= exp(-shadow_haze * min(segment, 3.0));
			if (!any(greaterThan(transmittance, vec3(.01)))) return vec3(0.0);
		}
		if (!payload.hit) {
			break;
		}

		if(abs(payload.ior-1.006)<.0002){
			s_origin=payload.position+dir*.003;s_rem-=payload.dist+.003;
			if(s_rem<=.001)break;
			continue;
		}
		if (payload.ior < -0.001) {
			float threshold = -payload.ior;
			if (payload.alpha < threshold) {
				s_origin = payload.position + dir * 0.002;
				s_rem -= (payload.dist + 0.002);
				if (s_rem <= 0.001) {
					break;
				}
				continue;
			}
			return vec3(0.0);
		}

		bool hit_glass = (payload.ior > 1.01) || (payload.alpha < 0.98);
		if (!hit_glass) {
			return vec3(0.0);
		}

		bool internal_layer=payload.scatter < -3.5;
        bool foam_surface=payload.scatter>=1.;
		bool bubble=!internal_layer && (abs(payload.ior-1.002)<.0002 || abs(payload.ior-1.003)<.0002);
		if (!bubble) shadow_haze=max(payload.haze,0.);
		float n=abs(payload.ior-1.004)<.0002?clamp(payload.albedo.b,1.01,2.5):bubble?clamp(payload.haze,1.01,2.5):(payload.ior>1.000005?payload.ior:1.5);
		float c=clamp(abs(dot(dir,payload.normal)),0.,1.);
		float eta_ratio=internal_layer?n:(payload.front_face?n/max(1.,medium_ior):max(n,medium_ior));
		// Schlick interface transmission; haze is integrated separately along
		// the actual ray segment, tint is not multiplied as an opaque shadow.
		float r0=pow((eta_ratio-1.)/max(eta_ratio+1.,.001),2.);
		float F=r0+(1.-r0)*pow(1.-c,5.);
		if(bubble) F*=.72;
		if(!bubble && !internal_layer)medium_ior=payload.front_face?n:1.;
		vec3 glass_filter=(bubble||abs(payload.ior-1.004)<.0002)?vec3(1.):mix(vec3(1.),clamp(payload.albedo,0.,1.),clamp(payload.alpha*.65+.035,0.,.55));
		float scatter_loss=1.-clamp((foam_surface?payload.scatter-1.:max(payload.scatter,0.))*.65,0.,.6);
		transmittance*=glass_filter*(1.-F)*scatter_loss;
		// Bounded caustic visibility shaping along this existing shadow
		// march. A clear, curved two-boundary path can concentrate nearby
		// light; a planar pair has no curvature term. This is not photon
		// mapping or a solved specular-diffuse path.
		path_length+=payload.dist;
		if(focus_enabled && !bubble && !internal_layer && n>1.05 && payload.roughness<.25 && payload.haze<.4){
			if(interface_count==0.)first_boundary=path_length;
			else{
				float bend=length(cross(prev_normal,payload.normal));
				float curvature=smoothstep(.025,.20,bend)*(1.-smoothstep(.48,.86,bend));
				float openness=(1.-smoothstep(.05,.25,payload.roughness))*(1.-clamp(payload.scatter,0.,.8));
				focus=max(focus,curvature*openness*(1.-smoothstep(.30,2.5,first_boundary))*smoothstep(.08,.45,1.-c));
			}
			prev_normal=payload.normal;interface_count+=1.;
		}

		if (!any(greaterThan(transmittance, vec3(0.01)))) {
			return vec3(0.0);
		}

		s_origin = payload.position + dir * 0.0009;
		s_rem -= (payload.dist + 0.0009);
		if (s_rem <= 0.001) {
			break;
		}
	}

	if(focus_enabled && interface_count>=2.)transmittance*=clamp(.975+.145*focus,.95,1.12);
	// A caustic approximation must never exceed unoccluded direct energy.
	return clamp(transmittance,0.,1.);
}
vec3 trace_shadow_transmittance(vec3 origin,vec3 dir,float max_dist){
	return trace_shadow_transmittance_focused(origin,dir,max_dist,false);
}

// One short deterministic probe for the primary horizontal diffuse surface.
// This shades ambient/fill near actual contacts without adding a full GI ray.
float near_contact_visibility(vec3 P,vec3 N){
	vec3 D=normalize(N+vec3(.26,0.,.18));
	payload.hit=false;
	traceRayEXT(tlas,gl_RayFlagsOpaqueEXT,0xFF,0,0,0,P+N*.0008,.0005,D,.55,0);
	if(!payload.hit)return 1.;
	float softness=smoothstep(.015,.55,payload.dist);
	bool dielectric=payload.ior>1.01 || (payload.ior>=-.001 && payload.alpha<.98);
	return dielectric?mix(.66,1.,softness):mix(.22,1.,softness);
}

// GGX microfacet lobe with a conservative finite emitter width and bounded
// peak energy. Direct light uses the actual dielectric F0 at glass hits.
float ggx_direct(vec3 N,vec3 V,vec3 L,float rough,float cone){
	vec3 H=normalize(L+V);
	float nv=max(dot(N,V),.002),nl=max(dot(N,L),.002),nh=max(dot(N,H),0.);
	float a=max(.035,max(rough*rough,sin(cone)*.55));float a2=a*a;
	float q=nh*nh*(a2-1.)+1.;
	float D=a2/max(3.14159265*q*q,.0001);
	float k=pow(sqrt(a)+1.,2.)*.125;
	float G=(nv/(nv*(1.-k)+k))*(nl/(nl*(1.-k)+k));
	return min(2.5,3.14159265*D*G/max(4.*nv,.008));
}

vec3 eval_direct_lighting(
	vec3 hit_pos,
	vec3 hit_normal,
	vec3 hit_albedo,
	float hit_roughness,
	float hit_metallic,
	vec3 V,
	float ambient,
	int light_count,
	float soft_radius,
	float diffuse_scale,
	bool trace_shadows,
	bool contact_shadows,
	float dielectric_f0,
	inout uint rng,
	out vec3 out_F,
	out float out_lit_ratio
) {
	float NdotV = max(dot(hit_normal, V), 0.0);
	vec3 F0 = mix(vec3(clamp(dielectric_f0,.00001,.20)), hit_albedo, hit_metallic);
	out_F = F0 + (1.0 - F0) * pow(clamp(1.0 - NdotV, 0.0, 1.0), 5.0);
	vec3 kd = (1.0 - out_F) * (1.0 - hit_metallic);

	vec3 sky_amb = eval_sky(hit_normal);
	float contact=1.;
	if(contact_shadows && trace_shadows && hit_normal.y>.48 && hit_roughness>.32 && hit_metallic<.25)
		contact=near_contact_visibility(hit_pos,hit_normal);
	vec3 direct = kd * hit_albedo * sky_amb * ambient * diffuse_scale*mix(.52,1.,contact);
	float total_weight = 0.0;
	float lit_weight = 0.0;

	for (int li = 0; li < light_count; li++) {
		LightData light = lights.items[li];
		float light_energy = light.color_energy.w;
		if (light_energy <= 0.0) {
			continue;
		}

		int l_type = int(light.pos_type.w + 0.5);
		vec3 L;
		float max_shadow_dist;
		float attenuation = 1.0;
		float shadow_cone = 0.0;

		if (l_type == 0) {
			L = normalize(-light.pos_type.xyz);
			max_shadow_dist = 10000.0;
			shadow_cone = max(soft_radius * 0.08,light.params.w>.5?max(0.,light.params.w-1.):max(0.,-light.params.w));
		} else {
			vec3 to_light = light.pos_type.xyz - hit_pos;
			float dist = length(to_light);
			float range = max(light.dir_range.w, 0.001);
			if (dist >= range) {
				continue;
			}
			L = to_light / max(dist, 0.0001);
			max_shadow_dist = max(dist - 0.005, 0.001);
			float emitter_size = light.params.w > .5 ? max(0.,light.params.w-1.) : max(0.,-light.params.w);
			shadow_cone = soft_radius > 0.0 ? atan(max(soft_radius, emitter_size) / max(dist, 0.05)) : 0.0;

			float atten_exp = max(light.params.x, 0.01);
			attenuation = pow(clamp(1.0 - dist / range, 0.0, 1.0), atten_exp);
			float ref_dist=range*.35;
			float finite_falloff=clamp((ref_dist*ref_dist+1.)/(dist*dist+1.),.25,1.65);
			attenuation*=mix(1.,finite_falloff,.48);

			if (l_type == 2) {
				float cos_theta = dot(-L, normalize(light.dir_range.xyz));
				float spot_cos = light.params.y;
				if (cos_theta <= spot_cos) {
					continue;
				}
				float spot_t = clamp((cos_theta - spot_cos) / max(1.0 - spot_cos, 0.0001), 0.0, 1.0);
				attenuation *= pow(spot_t, max(light.params.z, 0.01));
			}
		}

		float NdotL = max(dot(hit_normal, L), 0.0);
		if (NdotL <= 0.0 || attenuation <= 0.0001) {
			continue;
		}

		float w = NdotL * light_energy * attenuation;
		total_weight += w;

		vec3 shadow_dir = sample_cone(L, shadow_cone, rng);
		if (dot(shadow_dir, hit_normal) <= 0.001) {
			shadow_dir = L;
		}

		// Full frame: only the key light needs an expensive multi-interface shadow
		// march. Fill lights and secondary-specular shading use direct intensity.
		vec3 shadow_trans=vec3(1.0);
 if(trace_shadows && (l_type==0 || (l_type==2 && light.params.w<.5))){
  if(live_coherent() && shadow_cone>.0001){
   shadow_trans=vec3(0.0);
   int n=(int(params.accum_params.w+.5)&4096)!=0?2:1;
   for(int j=0;j<n;j++){
    float k=float(live_sample_index*n+j);
    vec3 sd=cone_from_uv(L,shadow_cone,(k+.5)/float(live_sample_count*n),fract(k*.618034+float(li)*.414214));
    if(dot(sd,hit_normal)<=.001)sd=L;
    shadow_trans+=trace_shadow_transmittance_focused(hit_pos+hit_normal*.0009,sd,max_shadow_dist,contact_shadows)/float(n);
   }
  }else shadow_trans=trace_shadow_transmittance_focused(hit_pos+hit_normal*.0009,shadow_dir,max_shadow_dist,contact_shadows);
 }
		if (any(greaterThan(shadow_trans, vec3(0.001)))) {
			float trans_lum = dot(shadow_trans, vec3(0.299, 0.587, 0.114));
			lit_weight += w * trans_lum;

			vec3 H=normalize(L+V);
			float vh=clamp(dot(V,H),0.,1.);
			vec3 F_l=F0+(1.-F0)*pow(1.-vh,5.);
			vec3 diffuse=(1.-F_l)*(1.-hit_metallic)*hit_albedo*NdotL*diffuse_scale;
			float spec=ggx_direct(hit_normal,V,L,hit_roughness,shadow_cone);
			float fill_contact=l_type==1?mix(.76,1.,contact):1.;
			direct+=(diffuse+F_l*spec)*light.color_energy.rgb*light_energy*attenuation*shadow_trans*fill_contact;
		}
	}

	out_lit_ratio = total_weight > 0.0001 ? clamp(lit_weight / total_weight, 0.0, 1.0) : 1.0;
	return direct;
}

// Hybrid mode: one light's diffuse irradiance at P as Godot computes it (its omni
// falloff and spot cone), plus the direction, shadow ray length and soft-shadow cone.
vec3 hybrid_light_eval(LightData light, vec3 P, vec3 N, float soft_radius,
		out vec3 L, out float max_dist, out float cone) {
	L = vec3(0.0, 1.0, 0.0);
	max_dist = 10000.0;
	cone = 0.0;
	float energy = light.color_energy.w;
	if (energy <= 0.0) {
		return vec3(0.0);
	}
	int l_type = int(light.pos_type.w + 0.5);
	// params.w: nonpositive = raster shadow flag and negative emitter size, else 1 + emitter size.
	float size = light.params.w > 0.5 ? light.params.w - 1.0 : 0.0;
	if (size <= 0.0) {
		size = soft_radius;
	}
	float atten = 1.0;
	if (l_type == 0) {
		L = normalize(-light.pos_type.xyz);
		cone = soft_radius * 0.08;
	} else {
		vec3 to_light = light.pos_type.xyz - P;
		float dist = length(to_light);
		float range = max(light.dir_range.w, 0.001);
		if (dist >= range) {
			return vec3(0.0);
		}
		L = to_light / max(dist, 0.0001);
		max_dist = max(dist - 0.01, 0.001);
		cone = size > 0.0 ? atan(size / max(dist, 0.05)) : 0.0;
		float nd = dist / range;
		nd = max(1.0 - nd * nd * nd * nd, 0.0);
		atten = nd * nd * pow(max(dist, 0.0001), -max(light.params.x, 0.0));
		if (l_type == 2) {
			float spot_cut = light.params.y;
			float scos = max(dot(-L, normalize(light.dir_range.xyz)), spot_cut);
			float rim = max(0.0001, (1.0 - scos) / max(1.0 - spot_cut, 0.0001));
			atten *= 1.0 - pow(rim, max(light.params.z, 0.0001));
		}
	}
	float NdotL = max(dot(N, L), 0.0);
	return light.color_energy.rgb * energy * atten * NdotL;
}

// Single-scattering lighting at one Beer-weighted sample per segment.
 // The strongest spot receives a real ray to the first boundary, so a nearby
 // lamp creates a coloured illuminated skin in a dense liquid. No extra ray
 // for clear media or in the absence of a spot light. Approximate, not full
 // multiple-scattering transport or a radiometric measurement.
vec3 volume_lighting(vec3 P, vec3 view_dir, float sigma, int light_count, float ambient){
    vec3 fill=vec3(.025)+eval_sky(vec3(0.,1.,0.))*ambient*.48;
    vec3 strongest=vec3(0.);vec3 lightdir=vec3(0.,1.,0.);float lightdist=0.;float weight=0.;
    for(int li=0;li<light_count;li++){
        LightData l=lights.items[li];
        if(l.color_energy.w<=0.)continue;
        int kind=int(l.pos_type.w+.5);
        vec3 L=normalize(-l.pos_type.xyz);float fall=1.;float dist=10000.;
        if(kind!=0){
            vec3 delta=l.pos_type.xyz-P;dist=length(delta);
            float range=max(l.dir_range.w,.001);if(dist>=range)continue;
            L=delta/max(dist,.001);
            fall=pow(clamp(1.-dist/range,0.,1.),max(l.params.x,.05))/(1.+.23*dist*dist);
            if(kind==2){
                float cosine=dot(-L,normalize(l.dir_range.xyz));
                float cone=clamp((cosine-l.params.y)/max(1.-l.params.y,.001),0.,1.);
                fall*=pow(cone,max(.2,l.params.z));
            }
        }
        vec3 radiance=l.color_energy.rgb*l.color_energy.w*fall;
        if(kind==2){
            float w=dot(radiance,vec3(.2126,.7152,.0722));
            if(w>weight){weight=w;strongest=radiance;lightdir=L;lightdist=dist;}
        }else fill+=radiance*.10;
    }
    if(weight>.005 && sigma>.10){
        HitPayload saved=payload;payload.hit=false;
        traceRayEXT(tlas,gl_RayFlagsOpaqueEXT,0xFF,0,0,0,P+lightdir*.001,.001,lightdir,max(.002,lightdist-.004),0);
        float visibility=1.;
        if(payload.hit){
            float depth=max(0.,payload.dist);
            if(payload.ior<=1.01 && payload.alpha>.90)visibility=0.;
            else visibility=exp(-sigma*min(depth,3.)*.52);
        }
        payload=saved;
        float phase=.78+.22*pow(dot(view_dir,lightdir),2.);
        fill+=strongest*visibility*phase*.85;
    }
    return max(vec3(0.),fill);
}

// Shared renderer-neutral envelope function. Substituted from ShaderInclude
// before creating the RT program, not a separate approximated chemistry model.
/*LAB_AEROSOL_FIELD*/
void local_aerosols(vec3 ray_o,vec3 ray_d,float segment,int light_count,float ambient,inout vec3 transmittance,inout vec3 radiance){
    int count=min(12,int(params.aerosol_params.x+.5));
    if(count<=0)return;
    float optical_depth=0.,weighted_distance=0.,scattering=0.;
    // Bounding cylinder plus axial slab: unaffected pixels pay only these
    // cheap intersections. Four deterministic density evaluations on hits;
    // one lighting query for the combined segment (not per sample or source).
    for(int index=0;index<count;index++){
        vec4 info=params.aerosol_fields[index*5];
        vec4 axis_len=params.aerosol_fields[index*5+1];
        vec4 shape=params.aerosol_fields[index*5+2];
        vec3 relative=ray_o-info.xyz;vec3 axis=normalize(axis_len.xyz);
        float ax=dot(relative,axis),ad=dot(ray_d,axis);
        float lower=0.,upper=segment;
        if(abs(ad)<.000001){if(ax<=0.||ax>=axis_len.w)continue;}
        else{
            float a=-ax/ad,b=(axis_len.w-ax)/ad;
            lower=max(lower,min(a,b));upper=min(upper,max(a,b));
        }
        vec3 r0=relative-axis*ax,rd=ray_d-axis*ad;
        float outer=shape.y*(shape.w>1.5?1.:1.35);
        float A=dot(rd,rd),B=dot(r0,rd),C=dot(r0,r0)-outer*outer;
        if(A<.000001){if(C>0.)continue;}
        else{
            float det=B*B-A*C;if(det<=0.)continue;
            float sq=sqrt(det);lower=max(lower,(-B-sq)/A);upper=min(upper,(-B+sq)/A);
        }
        if(upper<=lower)continue;
        vec3 side=normalize(cross(axis,abs(axis.z)<.9?vec3(0.,0.,1.):vec3(1.,0.,0.)));
        vec3 cross_side=cross(side,axis);
        float step_size=(upper-lower)*.25;
        for(int sample_index=0;sample_index<4;sample_index++){
            float t=lower+(float(sample_index)+.5)*step_size;
            vec3 point=relative+ray_d*t;
            vec3 local=vec3(dot(point,side),dot(point,axis)/max(.025,axis_len.w),dot(point,cross_side));
            float density;
            if(shape.w>1.5){
                vec4 r_a=params.aerosol_fields[index*5+3],r_b=params.aerosol_fields[index*5+4];
                float k=clamp(local.y,0.,1.)*7.;int i=int(floor(k)),j=min(i+1,7);
                float ra=i<4?r_a[i]:r_b[i-4],rb=j<4?r_a[j]:r_b[j-4];
                float radius=mix(ra,rb,fract(k));
                density=1.-smoothstep(max(0.,radius-.008),radius,length(local.xz));
            }else density=lab_aerosol_field(local,shape.z,shape.x,shape.y,shape.w);
            float tau=info.w*density*step_size;
            optical_depth+=tau;weighted_distance+=tau*t;scattering+=tau*(shape.w>.5 && shape.w<1.5?.72:.95);
        }
    }
    if(optical_depth>.001){
        float atten=exp(-optical_depth);
        float albedo=clamp(scattering/max(.00001,optical_depth),0.,1.);
        float distance=weighted_distance/max(.00001,optical_depth);
        vec3 lit=volume_lighting(ray_o+ray_d*distance,ray_d,optical_depth/max(.035,min(segment,.5)),light_count,ambient);
        radiance+=transmittance*(1.-atten)*lit*albedo;
        transmittance*=atten;
    }
}

vec3 hybrid_visibility(vec3 origin, vec3 N, vec3 L, float cone, float max_dist, inout uint rng) {
	vec3 dir = sample_cone(L, cone, rng);
	if (dot(dir, N) <= 0.001) {
		dir = L;
	}
	return trace_shadow_transmittance(origin, dir, max_dist);
}

// Hybrid GI: the ambient light Godot assumed, from direction `dir` (sky or flat).
vec3 hybrid_ambient_from(vec3 dir) {
	return params.hybrid_ambient.w > 0.0 ? eval_sky(dir) * params.hybrid_ambient.w : params.hybrid_ambient.rgb;
}

// Hybrid GI: light arriving at P along one cosine-distributed ray. A ray that escapes
// brings the ambient (sky) light; one that hits a surface on screen brings that
// surface's colour from Godot's image (one bounce, with its textures and lights);
// off screen, an estimate from its material and the directional lights.
vec3 hybrid_indirect(vec3 P, vec3 N, float cam_dist, ivec2 img_size, int n_dir, inout uint rng) {
	vec3 dir = sample_cosine_hemisphere(N, rng);
	vec3 origin = P + N * (0.004 + cam_dist * 0.0004);
	payload.hit = false;
	traceRayEXT(tlas, gl_RayFlagsOpaqueEXT, 0xFF, 0, 0, 0, origin, 0.001, dir, params.gi_params.y, 0);
	if (!payload.hit) {
		return hybrid_ambient_from(dir);
	}
	vec3 hp = payload.position;
	vec4 c = params.view_proj * vec4(hp, 1.0);
	if (c.w > 0.0) {
		vec2 ndc = c.xy / c.w;
		if (all(greaterThan(ndc, vec2(-1.0))) && all(lessThan(ndc, vec2(1.0)))) {
			ivec2 q = ivec2((ndc * 0.5 + 0.5) * vec2(img_size));
			vec4 seen = hybrid_world_position(q, img_size);
			float d_hit = distance(hp, params.cam_to_world[3].xyz);
			if (seen.w > 0.0 && abs(distance(seen.xyz, params.cam_to_world[3].xyz) - d_hit) < 0.05 + 0.02 * d_hit) {
				return imageLoad(scene_color_image, q).rgb;  // the surface as Godot lit it
			}
		}
	}
	vec3 hn = payload.normal;
	vec3 e = hybrid_ambient_from(hn);
	for (int li = 0; li < n_dir; li++) {
		LightData light = lights.items[li];
		e += light.color_energy.rgb * light.color_energy.w * max(dot(hn, normalize(-light.pos_type.xyz)), 0.0);
	}
	return payload.albedo * e;
}

// Hybrid mode: how much of the light Godot put on this pixel actually reaches it,
// per colour channel: (ambient + sum of V_i * L_i) / (ambient + sum of L_i), with V_i
// a light's ray traced visibility. Lights that keep raster shadows count as V = 1.
// Directional lights are always traced. Omni/spot lights come from the pixel's cell
// of the light grid (all lights if it's off or the pixel is outside it); of those
// that are traced, `light_samples` are picked in one pass in proportion to their
// brightness here (weighted reservoir sampling) and weighted by 1 / probability, so
// the result stays unbiased and the cost is one shadow ray per sample however many
// lamps reach the pixel. light_samples = 0 traces every light (exact, slower).
#define HYBRID_MAX_PICKS 4
vec3 hybrid_light_ratio(vec3 P, vec3 N, float cam_dist, int light_count, float soft_radius,
		int light_samples, ivec2 img_size, inout uint rng) {
	vec3 ambient = hybrid_ambient_from(N);
	vec3 total = ambient;
	vec3 lit = ambient;
	if (params.gi_params.x > 0.0) {
		// GI: the flat ambient Godot assumed becomes the ray traced indirect light
		// (sky where it's visible, bounce light from surfaces, dark where blocked).
		vec3 indirect = hybrid_indirect(P, N, cam_dist, img_size, int(params.light_grid2.x + 0.5), rng);
		lit = mix(ambient, indirect, params.gi_params.x);
	}
	vec3 origin = P + N * (0.004 + cam_dist * 0.0004);
	vec3 L;
	float max_dist;
	float cone;
	int n_dir = int(params.light_grid2.x + 0.5);
	for (int li = 0; li < n_dir; li++) {
		LightData light = lights.items[li];
		vec3 Li = hybrid_light_eval(light, P, N, soft_radius, L, max_dist, cone);
		if (max(Li.r, max(Li.g, Li.b)) <= 1e-6) {
			continue;
		}
		total += Li;
		lit += light.params.w > 0.5 ? Li * hybrid_visibility(origin, N, L, cone, max_dist, rng) : Li;
	}
	// Which omni/spot lights to look at: the pixel's grid cell, or all of them.
	int cell_base = -1;
	int count = light_count - n_dir;
	float dim = params.light_grid.w;
	if (dim > 0.5) {
		vec2 c = (P.xz - params.light_grid.xy) / params.light_grid.z;
		if (all(greaterThanEqual(c, vec2(0.0))) && all(lessThan(c, vec2(dim)))) {
			cell_base = (int(c.y) * int(dim) + int(c.x)) * (LIGHT_GRID_SLOTS + 1);
			count = light_grid.cells[cell_base];
		}
	}
	int picks = min(light_samples, HYBRID_MAX_PICKS);
	float w_sum = 0.0;
	vec3 pick_Li[HYBRID_MAX_PICKS];
	vec3 pick_L[HYBRID_MAX_PICKS];
	vec2 pick_cd[HYBRID_MAX_PICKS];   // cone, max distance
	float pick_w[HYBRID_MAX_PICKS];
	for (int k = 0; k < HYBRID_MAX_PICKS; k++) {
		pick_w[k] = 0.0;
	}
	for (int j = 0; j < count; j++) {
		int li = cell_base >= 0 ? light_grid.cells[cell_base + 1 + j] : n_dir + j;
		LightData light = lights.items[li];
		vec3 Li = hybrid_light_eval(light, P, N, soft_radius, L, max_dist, cone);
		if (max(Li.r, max(Li.g, Li.b)) <= 1e-6) {
			continue;
		}
		total += Li;
		if (light.params.w <= 0.5) {
			lit += Li;
		} else if (picks == 0) {
			lit += Li * hybrid_visibility(origin, N, L, cone, max_dist, rng);
		} else {
			float w = max(luma(Li), 1e-8);
			w_sum += w;
			for (int k = 0; k < picks; k++) {
				if (rand01(rng) * w_sum <= w) {
					pick_Li[k] = Li;
					pick_L[k] = L;
					pick_cd[k] = vec2(cone, max_dist);
					pick_w[k] = w;
				}
			}
		}
	}
	for (int k = 0; k < picks; k++) {
		if (pick_w[k] > 0.0) {
			vec3 V = hybrid_visibility(origin, N, pick_L[k], pick_cd[k].x, pick_cd[k].y, rng);
			lit += pick_Li[k] * V * (w_sum / pick_w[k]) / float(picks);
		}
	}
	return lit / max(total, vec3(1e-5));
}

// Unpolarized three-band Airy film. Signed interface amplitudes preserve
// the phase inversion and the zero-thickness bare-substrate limit.
vec3 lab_film_reflectance(float nv,float n1,float n2,float thickness){
 float ct=sqrt(max(.0000001,1.-(1.-nv*nv)/(n1*n1)));
 float c2=sqrt(max(.0000001,1.-(1.-nv*nv)/(n2*n2)));
 float rs01=(nv-n1*ct)/max(.0001,nv+n1*ct);
 float rs12=(n1*ct-n2*c2)/max(.0001,n1*ct+n2*c2);
 float rp01=(n1*nv-ct)/max(.0001,n1*nv+ct);
 float rp12=(n2*ct-n1*c2)/max(.0001,n2*ct+n1*c2);
 vec3 c=cos(12.5663706*n1*max(0.,thickness)*ct/vec3(650.,550.,450.));
 vec3 rs=(rs01*rs01+rs12*rs12+2.*rs01*rs12*c)/max(vec3(.0001),1.+(rs01*rs12)*(rs01*rs12)+2.*rs01*rs12*c);
 vec3 rp=(rp01*rp01+rp12*rp12+2.*rp01*rp12*c)/max(vec3(.0001),1.+(rp01*rp12)*(rp01*rp12)+2.*rp01*rp12*c);
 return clamp((rs+rp)*.5,0.,1.);
}
// Angular waves integrate to zero over the disk; the wall band has unit
// area-mean weight for the linear ramp. The bounded collected fraction is
// subtracted from the interior instead of adding optical inventory.
float lab_film_thickness(vec2 p,float mean,float coverage,float clock,float swirl,vec2 wall){
 float angle=atan(p.y,p.x)-swirl;
 float len=length(p);
 float edge=sqrt(clamp(coverage,.001,1.))*(1.+.10*sin(angle*5.+coverage*1.9)+.045*cos(angle*8.-coverage));
 if(coverage>.94)edge=mix(edge,1.08,smoothstep(.94,1.,coverage));
 if(len>edge)return -1.;
 float r=clamp(len/max(.001,edge),0.,1.);
 float pattern=1.+smoothstep(.0,.28,r)*(.49*sin(3.*angle+12.*r)+.26*cos(5.*angle-8.*r)+.14*sin(9.*angle+20.*r));
 float taper=mix(mix(.32,1.,smoothstep(0.,.16,edge-len)),1.,smoothstep(.93,1.,coverage));
 float width=max(.001,wall.x),fraction=clamp(wall.y,0.,.18);
 float band=clamp((len-1.+width)/width,0.,1.);
 float band_mean=width-width*width/3.;
 float distributed=(1.-fraction)*pattern*taper+fraction*band/max(.001,band_mean);
 return max(0.,mean/max(.08,coverage)*distributed);
}
// Bounded optical slope at a wetted rim. No extra wall liquid volume or
// fabricated 3-phase capillary rise. Actual contact-line mask gates it.
vec2 lab_film_wall_slope(vec2 p,vec2 wall){
 float len=length(p);
 float ramp=smoothstep(1.-max(.001,wall.x),1.,len);
 return p/max(.001,len)*ramp*clamp(wall.y/.18,0.,1.)*.22;
}

void main() {
	ivec2 pixel = ivec2(gl_LaunchIDEXT.xy);
	ivec2 img_size = ivec2(gl_LaunchSizeEXT.xy);
	if (pixel.x >= img_size.x || pixel.y >= img_size.y) {
		return;
	}

	int sample_count = int(params.accum_params.x + 0.5);
	int max_samples = int(params.accum_params.y + 0.5);
	bool use_accum = sample_count > 0;

	int dbg = int(params.env_params.y + 0.5);
	if (params.hybrid_params.z > 0.5 && (dbg == 0 || dbg == 10)) {
		// Hybrid: scale Godot's own pixel by the ray traced lighting factor.
		vec4 wp = hybrid_world_position(pixel, img_size);
		if (wp.w == 0.0) {
			imageStore(gbuffer_image, pixel, vec4(0.0, 0.0, 0.0, -1.0));
			return;  // sky: nothing to shade
		}
		vec3 N = hybrid_world_normal(pixel);
		float cam_dist = distance(wp.xyz, params.cam_to_world[3].xyz);
		vec3 ratio;
		// While the camera moves (sample_count == 1), reuse last frame's factor where the
		// same surface was: reproject, and reject if its distance from the last camera
		// doesn't match (newly revealed or moving surfaces).
		bool moving = use_accum && sample_count <= 1;
		bool hist_ok = false;
		vec3 hist = vec3(1.0);
		if (moving && params.prev_cam.w > 0.5) {
			vec4 c = params.prev_view_proj * vec4(wp.xyz, 1.0);
			if (c.w > 0.0) {
				ivec2 pp = ivec2(floor((c.xy / c.w * 0.5 + 0.5) * vec2(img_size)));
				if (all(greaterThanEqual(pp, ivec2(0))) && all(lessThan(pp, img_size))) {
					vec4 h = imageLoad(history_image, pp);
					float expect = distance(wp.xyz, params.prev_cam.xyz);
					if (h.a > 0.0 && abs(h.a - expect) < 0.05 + 0.02 * expect) {
						hist = h.rgb;
						hist_ok = true;
					}
				}
			}
		}
		// Interleave: while moving, a pixel with good history is traced 1 frame in 4, in
		// 8x8 tiles so whole GPU thread groups skip together (per pixel they'd still wait).
		ivec2 tile = pixel >> 3;
		bool skip_trace = hist_ok && params.light_grid2.z > 0.5
				&& ((tile.x & 1) | ((tile.y & 1) << 1)) != (int(params.env_params.w) & 3);
		float fade = bubble_fade(wp.xyz);
		if (fade >= 0.999) {
			ratio = vec3(1.0);  // beyond the bubble: Godot's own lighting
			if (use_accum) {
				imageStore(accum_image, pixel, vec4(ratio, cam_dist));
			}
		} else if (use_accum && sample_count > max_samples) {
			ratio = imageLoad(accum_image, pixel).rgb;  // converged
		} else if (skip_trace) {
			ratio = hist;
			imageStore(accum_image, pixel, vec4(ratio, cam_dist));
		} else {
			int h_spf = use_accum ? clamp((int(params.accum_params.w + 0.5) >> 3) & 15, 1, 8) : 1;
			if (moving && !hist_ok && params.prev_cam.w > 0.5) {
				h_spf = max(h_spf, 4);  // just revealed: no history, so start from more samples
			}
			ratio = vec3(0.0);
			for (int s = 0; s < h_spf; s++) {
				uint rng = pcg_hash(uint(pixel.x) * 1973u + uint(pixel.y) * 9277u
						+ uint(max(sample_count, 1) * 8 + s) * 26699u + uint(params.env_params.w) * 7919u + 911u);
				ratio += hybrid_light_ratio(wp.xyz, N, cam_dist, int(params.env_params.x + 0.5),
						use_accum ? params.accum_params.z : 0.0, (int(params.accum_params.w + 0.5) >> 7) & 15, img_size, rng);
			}
			ratio /= float(h_spf);
			ratio = mix(ratio, vec3(1.0), fade);
			if (use_accum) {
				if (sample_count > 1) {
					ratio = mix(imageLoad(accum_image, pixel).rgb, ratio, 1.0 / float(sample_count));
				} else if (hist_ok) {
					ratio = mix(hist, ratio, 0.3);
				}
				imageStore(accum_image, pixel, vec4(ratio, cam_dist));
			}
		}
		imageStore(gbuffer_image, pixel, vec4(N, cam_dist));
		if (params.light_grid2.y > 0.5) {
			return;  // the filter pass smooths the factor and applies it
		}
		vec4 raster = imageLoad(color_image, pixel);
		imageStore(color_image, pixel, dbg == 10 ? vec4(ratio, 1.0) : vec4(raster.rgb * ratio, raster.a));
		return;
	}

	if (use_accum && sample_count > max_samples) {
		vec4 converged = imageLoad(accum_image, pixel);
		imageStore(color_image, pixel, converged);
		return;
	}

	float soft_radius = use_accum ? params.accum_params.z : 0.0;
	int quality_flags = int(params.accum_params.w + 0.5);
	bool use_glossy = use_accum && ((quality_flags & 1) != 0);
	bool use_frosted = use_accum && ((quality_flags & 2) != 0);
	bool use_gi = use_accum && ((quality_flags & 4) != 0);
	int spf = use_accum ? clamp((quality_flags >> 3) & 15, 1, 8) : 1;

	int max_bounces = int(params.sky_top_bounces.w);
	float ambient = params.sky_horizon_ambient.w;
	float gi_intensity = params.sky_ground_gi.w;
	int light_count = int(params.env_params.x + 0.5);
	int debug_mode = int(params.env_params.y + 0.5);
	float shadow_refl_damp = clamp(params.env_params.z, 0.0, 1.0);

	if (debug_mode == 3) {
		max_bounces = 0;
		use_gi = false;
	}
	if (debug_mode == 1 || debug_mode == 2 || debug_mode >= 5) {
		spf = 1;
	}
	// Hybrid views that need no ray at all.
	if (debug_mode == 5 || debug_mode == 6 || debug_mode == 7) {
		vec4 wp = hybrid_world_position(pixel, img_size);
		vec3 col = vec3(0.0);
		if (wp.w > 0.0) {
			if (debug_mode == 5) {
				vec3 g = abs(fract(wp.xyz + 0.5) - 0.5);  // distance to the nearest metre line
				float line = 1.0 - smoothstep(0.0, 0.03, min(g.x, min(g.y, g.z)));
				col = mix(fract(wp.xyz * 0.25), vec3(1.0), line);
			} else if (debug_mode == 6) {
				col = hybrid_world_normal(pixel) * 0.5 + 0.5;
			} else {
				col = vec3(abs(texelFetch(velocity_tex, pixel, 0).xy) * 50.0, 0.0);
			}
		}
		imageStore(color_image, pixel, vec4(col, 1.0));
		return;
	}
	if (debug_mode == 4) {
		use_gi = false;
	}

	vec3 frame_sum = vec3(0.0);
	// Balanced live mode: two independent primary samples are sufficient in
	// locally coherent regions, including glass with stable refracted colour.
	// Keep all four for optical edges, bubbles, changing highlights, or noise;
	// High/Ultra and diagnostics still trace all configured samples.
	bool adaptive_matte=live_coherent() && spf==4 && !use_glossy && !use_gi && debug_mode==0;
	bool first_matte=false;
	bool first_optical=false;
	float first_ior=0.;
	vec3 first_normal=vec3(0.);
	float first_depth=0.;
	int actual_spf=0;
	vec4 primary_gbuf = vec4(0.0, 0.0, 0.0, -1.0);
	// RT bubble: a camera ray that misses where Godot drew something has met an
	// object outside the bubble; keep Godot's own pixel there.
	bool raster_fallback = params.hybrid_params.w > 0.5 && texelFetch(depth_tex, pixel, 0).r > 0.0;
	bool keep_raster = false;

	for (int s = 0; s < spf; s++) {
		live_sample_index=s;live_sample_count=spf;live_sample_dimension=0;
		uint rng = pcg_hash(
			uint(pixel.x) * 1973u
			+ uint(pixel.y) * 9277u
			+ uint(max(sample_count, 1) * 8 + s) * 26699u
			+ 911u // deterministic first sample when a live scene invalidates accumulation
		);

		// Deterministic rotated-grid supersampling, not a shimmering frame seed.
		vec2 aa[8] = vec2[8](vec2(-.31,-.17),vec2(.31,.17),vec2(-.17,.31),vec2(.17,-.31),vec2(-.40,.41),vec2(.40,-.41),vec2(-.42,-.40),vec2(.42,.40));
		vec2 jitter = spf > 1 ? aa[s % 8] : vec2(0.0);
		vec2 in_uv = (vec2(pixel) + vec2(0.5) + jitter) / vec2(img_size);
		vec2 ndc = in_uv * 2.0 - 1.0;

		vec3 view_dir = vec3(
			(ndc.x + params.proj_params.z) / params.proj_params.x,
			(ndc.y + params.proj_params.w) / params.proj_params.y,
			-1.0
		);

		vec3 ray_origin = params.cam_to_world[3].xyz;
		vec3 ray_dir = normalize((params.cam_to_world * vec4(view_dir, 0.0)).xyz);
		vec3 throughput = vec3(1.0);
		vec3 sample_col = vec3(0.0);
		float path_haze=0.0;
		vec3 path_fluorescence=vec3(0.);
		int cutout_skips = 0;
		bool matte_primary=false;
		bool optical_primary=false;
		float sample_ior=0.;
		vec3 sample_normal=vec3(0.);
		float sample_depth=0.;

		for (int i = 0; i <= max_bounces; i++) {
			payload.hit = false;
			payload.dist = -1.0;

			traceRayEXT(
				tlas,
				gl_RayFlagsOpaqueEXT,
				0xFF,
				0,
				0,
				0,
				ray_origin,
				0.00015,
				ray_dir,
				10000.0,
				0
			);

			// No fake hull hit or G-buffer normal. Integrate only within bounded
			// sources before the actual surface or sky along this ray segment.
			if(debug_mode==0 && i<4 && params.aerosol_params.x>0.5 && (payload.hit || !(i==0 && raster_fallback))) {
                float aerosol_segment=payload.hit?payload.dist:10000.0;
                local_aerosols(ray_origin,ray_dir,aerosol_segment,light_count,ambient,throughput,sample_col);
            }
			if (!payload.hit) {
				if (i == 0 && raster_fallback) {
					keep_raster = true;
					break;
				}
				if (debug_mode == 1 || debug_mode == 2 || debug_mode >= 5) {
					sample_col = vec3(0.0);
				} else if (debug_mode == 4 && i == 0) {
					sample_col = vec3(0.0);
				} else {
					sample_col += throughput * eval_sky(ray_dir);
				}
				break;
			}

            // Match raster near-camera dissolve on primary visibility only.
            // Secondary/reflected/shadow rays retain the physical surfaces.
            if (i == 0 && cutout_skips < 24) {
                float distance_to_camera=length(payload.position-params.cam_to_world[3].xyz);
                float coverage=smoothstep(.16,.80,distance_to_camera);
                float noise=fract(52.9829189*fract(dot(floor(vec2(pixel)),vec2(.06711056,.00583715))));
                if (noise>=coverage) {
                    cutout_skips++;ray_origin=payload.position+ray_dir*.002;i--;continue;
                }
            }
            // The registered fluorophore emits only under the UV excitation
            // field sampled from the actual solution. Integrate on segments.
            if (any(greaterThan(path_fluorescence,vec3(.0001)))) {
                float travel=min(payload.dist,3.0);
                float emit_path=path_haze>.001?(1.-exp(-path_haze*travel))/path_haze:travel;
                sample_col+=throughput*path_fluorescence*emit_path;
            }
			// Single-scattering approximation integrated along the actual refracted
			// path through moist headspace or the liquid medium.
			if (path_haze > .001) {
				float distance_in_medium=min(payload.dist,3.0);
                float tau=path_haze*distance_in_medium;
                float trans=exp(-tau);
                // Mean depth of the exponentially weighted contribution.
                float at=tau<.02?distance_in_medium*.5:1./path_haze-distance_in_medium/max(exp(min(tau,30.))-1.,.0001);
                vec3 lighting=volume_lighting(ray_origin+ray_dir*clamp(at,0.,distance_in_medium),ray_dir,path_haze,light_count,ambient);
                sample_col += throughput * (1.0-trans) * lighting;
                throughput *= trans;
			}
			if(abs(payload.ior-1.006)<.0002 && cutout_skips<12){
				if(payload.front_face){
					float opacity=clamp(payload.alpha*.64,0.,.70);
					sample_col+=throughput*payload.albedo*opacity;
					throughput*=1.-opacity;
				}
				cutout_skips++;ray_origin=payload.position+ray_dir*.003;i--;continue;
			}
			if (payload.ior < -0.001) {
				float threshold = -payload.ior;
				if (payload.alpha < threshold && cutout_skips < 12) {
					cutout_skips++;
					ray_origin = payload.position + ray_dir * 0.002;
					i--;
					continue;
				}
			}

			if (s == 0 && i == 0) {
				primary_gbuf = vec4(payload.normal, payload.dist);
			}

			if (debug_mode == 1) {
				sample_col = payload.normal * 0.5 + 0.5;
				break;
			}
			if (debug_mode == 8) {
				vec4 wp = hybrid_world_position(pixel, img_size);
				sample_col = wp.w > 0.0 ? vec3(distance(wp.xyz, payload.position) * 10.0) : vec3(1.0, 0.0, 1.0);
				break;
			}
			if (debug_mode == 9) {
				vec3 tn = dot(payload.normal, ray_dir) > 0.0 ? -payload.normal : payload.normal;  // toward the camera, like Godot's
				float a = degrees(acos(clamp(dot(hybrid_world_normal(pixel), tn), -1.0, 1.0)));
				sample_col = vec3(a / 45.0);
				break;
			}
			if (debug_mode == 2) {
				sample_col = payload.albedo;
				break;
			}

			if(payload.diagnostic){
				sample_col+=throughput*payload.albedo;
				break;
			}
			vec3 hit_pos = payload.position;
			vec3 hit_normal = payload.normal;
			vec3 boundary_normal=payload.geometric_normal;
			vec3 hit_albedo = payload.albedo;
			vec3 hit_emission = payload.emission;
			float hit_alpha = clamp(payload.alpha, 0.0, 1.0);
			float hit_roughness = clamp(payload.roughness, 0.02, 1.0);
			float hit_metallic = clamp(payload.metallic, 0.0, 1.0);
			float hit_ior = payload.ior;
			float surface_haze=payload.haze;
			float surface_scatter=payload.scatter;
            bool foam_surface=surface_scatter>=1.;
            float foam_diffuse=foam_surface?clamp(surface_scatter-1.,0.,1.):0.;
			bool front_face = payload.front_face;

			vec3 V = -ray_dir;
			bool is_glass = (hit_ior > 1.01) || (hit_ior >= -0.001 && hit_alpha < 0.98);
			if(adaptive_matte && i==0 && cutout_skips==0 && !is_glass && hit_ior>=0. && hit_alpha>=.99 && hit_roughness>=.42 && hit_metallic<.13){
				matte_primary=true;sample_normal=hit_normal;sample_depth=payload.dist;
			}
			// Thin bubbles have their special IOR markers below 1.01, and their
			// fine film colours must keep the original sampling budget. Primary
			// glass is eligible only if both rays agree on depth, normal, medium
			// and the complete final refracted/reflected colour.
			if(adaptive_matte && i==0 && cutout_skips==0 && is_glass && front_face && hit_ior>1.01 && hit_alpha<.9 && hit_roughness<.36 && surface_scatter>-.5 && !foam_surface){
				optical_primary=true;sample_normal=hit_normal;sample_depth=payload.dist;sample_ior=hit_ior;
			}

			if (is_glass && debug_mode != 3) {
				bool air_bubble=!foam_surface && surface_scatter>-3.5 && abs(hit_ior-1.002)<.0002;
				bool dome_bubble=!foam_surface && surface_scatter>-3.5 && abs(hit_ior-1.003)<.0002;
				bool film_surface=!foam_surface && abs(hit_ior-1.004)<.0002;
				float ior = film_surface?clamp(hit_albedo.b,1.01,2.5):(air_bubble||dome_bubble) ? clamp(surface_haze,1.01,2.5) : (hit_ior > 1.000005 ? hit_ior : 1.5);
				float eta = air_bubble ? (front_face ? ior : 1.0/ior) : (front_face ? 1.0/ior : ior);
				float cos_theta = clamp(dot(V, hit_normal), 0.0, 1.0);
				float r0 = (1.0 - ior) / (1.0 + ior);
				r0 = r0 * r0;
				float fresnel = r0 + (1.0 - r0) * pow(1.0 - cos_theta, 5.0);
				bool water_floor=abs(hit_ior-1.333)<.002 && hit_roughness>.095;
				if(water_floor) fresnel*=.65;
				vec3 film_reflectance=vec3(fresnel);
				if(dome_bubble){
					// Per-instance RGB payload is film age, strength and seed,
					// not pigment. Original three-band Airy approximation.
					float age=clamp(hit_albedo.r,0.,1.);
					float stability=clamp(hit_albedo.g,0.,1.);
					float ct=sqrt(max(0.,1.-(1.-cos_theta*cos_theta)/(ior*ior)));
					float thickness=max(3.,mix(490.,28.,pow(age,.72))*(.70+.30*abs(hit_normal.y))+30.*sin(hit_normal.x*5.+hit_normal.y*5.+hit_albedo.b*6.28+age*2.));
					vec3 airy=lab_film_reflectance(cos_theta,ior,1.,thickness);
					float drain=stability*(1.-smoothstep(.80,1.,age));
					film_reflectance=clamp(mix(vec3(fresnel),airy,drain),0.,1.);
					fresnel=max(film_reflectance.r,max(film_reflectance.g,film_reflectance.b));
				}

                if(film_surface){
                    float thickness=hit_albedo.r*1000.;
                    film_reflectance=mix(lab_film_reflectance(cos_theta,hit_albedo.g,ior,thickness),vec3(fresnel),smoothstep(1000.,2500.,thickness));
                    fresnel=max(film_reflectance.r,max(film_reflectance.g,film_reflectance.b));
                }
				// Direct specular from the lights + a light surface tint on the glass
				if (front_face) {
					vec3 g_F;
					float g_lit;
					float glass_rough = max(.035,hit_roughness);
                    bool thin_color=dome_bubble||film_surface;
                    vec3 direct_glass=eval_direct_lighting(
                        hit_pos, hit_normal, thin_color?vec3(1.):hit_albedo, glass_rough, 0.0,
                        V, ambient*(foam_surface?1.:.25), light_count, 0.0, foam_surface?foam_diffuse:(thin_color?0.:hit_alpha*.25), false, false, r0, rng, g_F, g_lit);
                    // Reweight only the existing specular lobe by the actual film reflection.
                    if(thin_color)direct_glass*=film_reflectance/max(vec3(.001),g_F);
                    sample_col+=throughput*((surface_scatter<-.5?vec3(0.):hit_emission)+direct_glass);
				}

				vec3 refracted=refract(ray_dir,hit_normal,eta);
				// A smooth shading normal can refract to the wrong side of a
				// bevel at grazing angles. Fall back only for that invalid path.
				if(length(refracted)>.001 && dot(refracted,boundary_normal)>=-.00001)refracted=refract(ray_dir,boundary_normal,eta);
				bool total_internal=length(refracted)<.001;
				// In Balanced alone, skip a secondary reflected ray only if its
				// maximum contribution after earlier interfaces is negligible.
				// The main transmitted ray and high-fresnel highlights are untouched.
				float reflected_weight=fresnel*max(throughput.r,max(throughput.g,throughput.b));
				if (!total_internal && fresnel > (film_surface?.003:.018) && i < max_bounces && (!adaptive_matte || reflected_weight>(film_surface?.0007:.004))) {
					vec3 refl_dir = reflect(ray_dir, hit_normal);
					if ((use_frosted && hit_roughness > 0.03) || water_floor) {
						refl_dir = sample_cone(refl_dir, hit_roughness * hit_roughness * 0.45, rng);
						if(dot(refl_dir,boundary_normal)<=0.)refl_dir=reflect(ray_dir,hit_normal);
					}
					if(dot(refl_dir,boundary_normal)<=.00001)refl_dir=reflect(ray_dir,boundary_normal);
					payload.hit = false;
					traceRayEXT(
						tlas,
						gl_RayFlagsOpaqueEXT,
						0xFF,
						0,
						0,
						0,
						hit_pos + boundary_normal * .00035,
						.00015,
						refl_dir,
						10000.0,
						0
					);
					vec3 refl_col = eval_sky(refl_dir);
					if (payload.hit) {
						vec3 r_F;
						float r_lit;
						vec3 r_pos = payload.position;
						vec3 r_norm = payload.normal;
						vec3 r_alb = payload.albedo;
						vec3 r_emi = payload.emission;
						float r_rough = clamp(payload.roughness, 0.02, 1.0);
						float r_met = clamp(payload.metallic, 0.0, 1.0);
						refl_col = r_emi + eval_direct_lighting(r_pos, r_norm, r_alb, r_rough, r_met, -refl_dir, ambient, light_count, 0.0, 1.0, false, false, .04, rng, r_F, r_lit);
					}
					sample_col += throughput * ((dome_bubble||film_surface)?film_reflectance:vec3(fresnel)) * refl_col;
				}

				if (total_internal) {
					// TIR follows the existing reflected path once, not an additional
					// reflection sample plus the full-energy main path.
					ray_dir = reflect(ray_dir, hit_normal);
					if(dot(ray_dir,boundary_normal)<=.00001)ray_dir=reflect(ray_dir,boundary_normal);
					ray_origin = hit_pos + boundary_normal * .00035;
					throughput *= film_surface?vec3(1.):mix(vec3(1.0), hit_albedo, 0.15);
				} else {
					vec3 refr_dir = normalize(refracted);
					if (use_frosted && hit_roughness > 0.03) {
						vec3 blurred=sample_cone(refr_dir, hit_roughness * hit_roughness * 0.4, rng);
						if(dot(blurred,boundary_normal)<-.00001)refr_dir=blurred;
					}
					ray_origin = hit_pos - boundary_normal * .00035;
					ray_dir = refr_dir;
					// Liquid/air segments enter or leave their medium on a transmitted hit.
					if(!air_bubble && !dome_bubble) {path_haze = surface_haze;path_fluorescence=surface_scatter<-.5 && surface_scatter>-3.5 && front_face?hit_emission:vec3(0.);}
					if(foam_surface){
                        // Diffuse return was lit above; its complement is
                        // the continuously weighted transmitted component.
                        throughput*=1.-foam_diffuse;
                    }else if (surface_scatter > .001) {
						sample_col += throughput * surface_scatter * vec3(.57,.61,.64);
						throughput *= 1.0-surface_scatter;
					}
					vec3 glass_tint = (dome_bubble||film_surface)?vec3(1.):mix(vec3(1.0), hit_albedo, clamp(hit_alpha + 0.15, 0.0, 1.0));
					throughput *= glass_tint * (vec3(1.) - ((dome_bubble||film_surface)?film_reflectance:vec3(fresnel)));
				}

				if (!any(greaterThan(throughput, vec3(0.002)))) {
					break;
				}
				continue;
			}

			vec3 F;
			float lit_ratio = 1.0;
			float local_ambient = use_gi ? (i == 0 ? ambient * 0.25 : 0.0) : ambient;
			if (debug_mode != 4 || i > 0) {
				sample_col += throughput * hit_emission;
				vec3 direct = eval_direct_lighting(hit_pos, hit_normal, hit_albedo, hit_roughness, hit_metallic, V, local_ambient, light_count, soft_radius, 1.0, true, i==0, .04, rng, F, lit_ratio);
				sample_col += throughput * direct;
			}

			float NdotV = max(dot(hit_normal, V), 0.0);
			vec3 F0 = mix(vec3(0.04), hit_albedo, hit_metallic);
			vec3 F_refl = F0 + (max(vec3(1.0 - hit_roughness), F0) - F0) * pow(clamp(1.0 - NdotV, 0.0, 1.0), 5.0);

			float reflectivity = pow(max(0.0, 1.0 - hit_roughness), 2.5);
			float shadow_damp = mix(1.0 - shadow_refl_damp * (1.0 - hit_metallic), 1.0, lit_ratio);
			vec3 spec_weight = F_refl * reflectivity * shadow_damp;
			if (!use_gi && hit_metallic < 0.16 && hit_roughness > 0.32) spec_weight = vec3(0.0);

			vec3 kd_gi = (1.0 - F_refl) * (1.0 - hit_metallic);
			vec3 diff_weight = use_gi ? (kd_gi * hit_albedo * gi_intensity) : vec3(0.0);

			float spec_lum = luma(spec_weight);
			float diff_lum = luma(diff_weight);

			bool choose_spec = false;
			if (spec_lum > 0.002 && diff_lum > 0.001) {
				float p_spec = clamp(spec_lum / (spec_lum + diff_lum), 0.2, 0.85);
				if (rand01(rng) < p_spec) {
					choose_spec = true;
					throughput *= spec_weight / p_spec;
				} else {
					choose_spec = false;
					throughput *= diff_weight / (1.0 - p_spec);
				}
			} else if (spec_lum > 0.002) {
				choose_spec = true;
				throughput *= spec_weight;
			} else if (diff_lum > 0.001) {
				choose_spec = false;
				throughput *= diff_weight;
			} else {
				break;
			}

			throughput = min(throughput, vec3(3.0));
			if (!any(greaterThan(throughput, vec3(0.003)))) {
				break;
			}

			ray_origin = hit_pos + boundary_normal * .00035;
			if (choose_spec) {
				vec3 next_dir = reflect(ray_dir, hit_normal);
				if (use_glossy && hit_roughness > 0.02) {
					next_dir = sample_cone(next_dir, hit_roughness * hit_roughness * (live_coherent() ? .34 : .65), rng);
					if (dot(next_dir, hit_normal) <= 0.0) {
						next_dir = reflect(next_dir, hit_normal);
					}
				}
				ray_dir = dot(next_dir,boundary_normal)>.00001?next_dir:reflect(ray_dir,boundary_normal);
			} else {
				ray_dir = sample_cosine_hemisphere(hit_normal, rng);
				if(dot(ray_dir,boundary_normal)<=.00001)ray_dir=sample_cosine_hemisphere(boundary_normal,rng);
			}
		}

		if (any(isnan(sample_col)) || any(isinf(sample_col))) {
			sample_col = vec3(0.0);
		}
		sample_col = min(sample_col, vec3(10.0));
		bool converged=false;
		if(adaptive_matte){
			if(s==0){first_matte=matte_primary;first_optical=optical_primary;first_ior=sample_ior;first_normal=sample_normal;first_depth=sample_depth;}
			else if(s==1){
				bool matte_match=first_matte && matte_primary && dot(first_normal,sample_normal)>.998 && abs(first_depth-sample_depth)<max(.006,first_depth*.0015);
				bool optical_match=first_optical && optical_primary && abs(first_ior-sample_ior)<.0005 && dot(first_normal,sample_normal)>.9994 && abs(first_depth-sample_depth)<max(.004,first_depth*.001);
				if(matte_match || optical_match){
					vec3 difference=abs(sample_col-frame_sum);
					float variance=max(difference.r,max(difference.g,difference.b));
					float luminance=max(luma(frame_sum),luma(sample_col));
					converged=variance<(optical_match?.006+.012*luminance:.009+.018*luminance);
				}
			}
		}
		frame_sum += sample_col;actual_spf++;
		if(converged)break;
	}

	if (keep_raster) {
		imageStore(gbuffer_image, pixel, vec4(0.0, 0.0, 0.0, -1.0));  // the denoiser leaves it alone
		return;
	}
	vec3 result = frame_sum / float(max(actual_spf,1));

	if (use_accum) {
		if (sample_count <= 1) {
			imageStore(accum_image, pixel, vec4(result, 1.0));
		} else {
			vec3 prev = imageLoad(accum_image, pixel).rgb;
			float w = 1.0 / float(sample_count);
			result = mix(prev, result, w);
			imageStore(accum_image, pixel, vec4(result, 1.0));
		}
	}

	imageStore(gbuffer_image, pixel, primary_gbuf);
	if (raster_fallback) {
		// Near the bubble's edge, fade into Godot's own pixel (no visible seam).
		vec4 seen = hybrid_world_position(pixel, img_size);
		float t = seen.w > 0.0 ? bubble_fade(seen.xyz) : 0.0;
		if (t > 0.0) {
			result = mix(result, imageLoad(color_image, pixel).rgb, t);
		}
	}
	imageStore(color_image, pixel, vec4(result, 1.0));
}
"""

const MISS_SOURCE := """
#version 460
#extension GL_EXT_ray_tracing : enable

struct HitPayload {
	vec3 position;
	float dist;
	vec3 normal;
	vec3 geometric_normal; // incident-side triangle normal (never a perturbed shading normal)
	vec3 albedo;
	vec3 emission;
	float alpha;
	float roughness;
	float metallic;
	float ior;
	bool hit;
	bool front_face;
	float haze;
	float scatter;
	bool diagnostic;
};

layout(location = 0) rayPayloadInEXT HitPayload payload;

void main() {
	payload.hit = false;
}
"""

const CLOSEST_HIT_SOURCE := """
#version 460
#extension GL_EXT_ray_tracing : enable

struct HitPayload {
	vec3 position;
	float dist;
	vec3 normal;
	vec3 geometric_normal; // incident-side triangle normal (never a perturbed shading normal)
	vec3 albedo;
	vec3 emission;
	float alpha;
	float roughness;
	float metallic;
	float ior;
	bool hit;
	bool front_face;
	float haze;
	float scatter;
	bool diagnostic;
};

struct InstanceData {
	vec4 albedo;          // rgb, alpha
	vec4 material_params; // x = roughness, y = metallic, z = emission_energy, w = tex_index (-1 = nessuna)
	vec4 emission;        // rgb, w = ior (0 = opaque, >1 = glass, <0 = alpha cutout)
	uvec4 geometry_info;  // x = first_index, y = first_vertex
	vec4 uv_transform;    // xy = uv1_scale, zw = uv1_offset
	vec4 diag0; vec4 diag1; vec4 diag2; vec4 diag3;
};

struct VertexData {
	vec4 normal; // xyz = normal
	vec4 uv;     // xy = uv
};

layout(location = 0) rayPayloadInEXT HitPayload payload;
hitAttributeEXT vec2 attribs;

layout(set = 0, binding = 3, std430) readonly buffer InstanceBuffer {
	InstanceData items[];
} instance_data;

layout(set = 0, binding = 4, std430) readonly buffer VertexBuffer {
	VertexData items[];
} mega_vertices;

layout(set = 0, binding = 5, std430) readonly buffer IndexBuffer {
	uint indices[];
} mega_indices;

layout(set = 0, binding = 7) uniform sampler2DArray albedo_textures;

float wet_hash(float x){return fract(sin(x*127.1+31.7)*43758.5453);}
float wet_cell(float words[16],ivec2 c){
 c.x=(c.x+8)%8;c.y=clamp(c.y,0,7);
 int i=c.y*8+c.x;uint word=uint(words[i/4]);
 return float((word>>uint((i%4)*6))&63u)/63.;
}
// The optical layer depicts a dense, clinging population of unresolved droplets.
// Larger beads and narrow gravity-wiped lanes are material-space, not extra meshes.
// All three scales stay coherent with the evolving physical condensate coverage.
float condensate_hash(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
vec3 condensate_beads(vec2 uv,vec2 cells,float wet,float threshold,float filter_width){
 vec2 p=uv*cells;
 p.x+=.60*sin(uv.y*61.+1.8*sin(uv.x*43.9823));
 p.y+=.49*sin(uv.x*150.7964+1.5*sin(uv.y*38.));
 p.x+=condensate_hash(vec2(floor(p.y),13.))*.86;
 vec2 c=floor(p);c.x=mod(c.x,cells.x);
 float a=condensate_hash(c+vec2(21.,7.)),b=condensate_hash(c+vec2(51.,19.));
 float rnd=condensate_hash(c+vec2(7.,23.));
 float presence=smoothstep(threshold+rnd*.42,threshold+rnd*.42+.16,wet);
 vec2 d=fract(p)-vec2(.5+(.5-a)*.42,.5+(.5-b)*.42);
 d.y*=mix(.78,1.18,b);
 float radius=mix(.11,.37,smoothstep(.04,.88,wet))*mix(.65,1.14,a);
 float dist=length(d);
 float aa=max(.022,filter_width*max(cells.x,cells.y)*.65);
 float core=presence*(1.-smoothstep(max(.0,radius-aa),radius+aa,dist));
 float ring=presence*smoothstep(radius*.64-aa,radius*.86+aa,dist)*(1.-smoothstep(radius+aa,radius*1.12+aa,dist));
 float light=clamp(.53+.45*dot(d/max(radius,.05),vec2(-.45,.89)),.1,1.);
 return vec3(core,ring*light,ring*(1.-light));
}
vec3 condensate_optics(vec2 uv,float coverage,float clock,float footprint,out vec2 slope){
 slope=vec2(0.); // Keep large-scale wall refraction independent of this microtexture.
 float wet=clamp(coverage,0.,1.);
 float fog=smoothstep(.012,.64,wet);
 // Two dissimilar populations avoid regular tiled beads. At a distance, their
 // subpixel contrast fades to the same diffuse matte instead of sparkling.
 float micro_lod=1.-smoothstep(.004,.012,footprint);
 float mid_lod=1.-smoothstep(.008,.025,footprint);
 vec3 micro=vec3(0.);if(micro_lod>.01)micro=condensate_beads(uv,vec2(268.,132.),wet,.025,footprint)*micro_lod;
 vec3 medium=vec3(0.);if(mid_lod>.01 && wet>.60)medium=condensate_beads(uv+vec2(.018,.007),vec2(108.,52.),wet,.70,footprint)*mid_lod;
 float x=uv.x*38.;float lane=mod(floor(x),38.);
 float seed=condensate_hash(vec2(lane,91.)),speed=condensate_hash(vec2(lane,17.));
 float track=.25+.50*seed+.055*sin(uv.y*13.+seed*21.)+.018*sin(uv.y*34.+speed*8.);
 float lane_dist=abs(fract(x)-track);
 float phase=fract(clock*(.055+.065*speed)+seed);
 float head=1.05-phase*1.12;
 float length_y=.19+.53*speed;
 float strength=smoothstep(.30,.78,wet)*smoothstep(.27,.75,seed);
 float history=smoothstep(head-.018,head+.02,uv.y)*(1.-smoothstep(head+length_y*.75,head+length_y,uv.y));
 float cycle=smoothstep(0.,.07,phase)*(1.-smoothstep(.86,1.,phase));
 float width=mix(.065,.19,speed)*mix(.65,1.12,wet);
 float line=1.-smoothstep(width*.45,width+max(.012,footprint*38.),lane_dist);
 float trail=strength*line*max(cycle*history,.42*smoothstep(.04,.2,uv.y)*(1.-smoothstep(.87,.99,uv.y)));
 float runhead=strength*cycle*(1.-smoothstep(.60,1.12,length(vec2(lane_dist/max(.03,width*1.45),(uv.y-head)/.026))));
 float beads=max(micro.x*.83,medium.x*.78);
 float rim=max(micro.y*.83,medium.y*.95);
 float dark=max(micro.z*.65,medium.z*.76);
 // Clear cores and wiped paths admit more stable transmission; dense tiny
 // beads scatter ambient light, while their asymmetric rim catches it.
 float matte=clamp(fog*(.88-.37*beads+.23*rim-.10*dark)*(1.-trail*.96),0.,1.);
 return vec3(matte,clamp(beads*(1.-trail)+runhead,0.,1.),clamp(rim*(1.-trail)+runhead*.65,0.,1.));
}

vec3 wet_film(vec3 p,float wet,float axis,float extent,vec3 cold,float words[16],bool mapped,float clock,float footprint,out vec2 slope){
 float h=clamp(p.y/max(extent,.1)+(axis<0.? .5:0.),0.,1.);
 float lon=(atan(p.z,p.x)+3.14159265)/6.2831853;
 float f=h<.5?mix(cold.x,cold.y,h*2.):mix(cold.y,cold.z,h*2.-1.);
 if(mapped){
  vec2 xy=vec2(lon,clamp(h,.0625,.9375))*8.-.5;
  ivec2 c=ivec2(floor(xy));vec2 b=fract(xy);
  f=mix(mix(wet_cell(words,c),wet_cell(words,c+ivec2(1,0)),b.x),mix(wet_cell(words,c+ivec2(0,1)),wet_cell(words,c+ivec2(1,1)),b.x),b.y);
 }else f*=wet;
 return condensate_optics(vec2(lon,h),clamp(f,0.,1.),clock,footprint,slope);
}
vec3 normal_atlas_raw(vec3 encoded){
	return mix(encoded*12.92,1.055*pow(max(encoded,vec3(0.)),vec3(1./2.4))-.055,step(vec3(.0031308),encoded));
}
float bench_hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float bench_noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(bench_hash(i),bench_hash(i+vec2(1.,0.)),f.x),mix(bench_hash(i+vec2(0.,1.)),bench_hash(i+vec2(1.)),f.x),f.y);}
// Two coherent advected bands: continuous geometry and changing optical normals.
float stream_pulse(float u,float t,float speed,float activity){
 float p=u*31.-t*speed*5.;
 return .77+.14*sin(p+1.5*sin(p*.43))+.09*sin(p*1.73+.8*sin(p*.67+2.3));
}
// Unpolarized three-band Airy film. Signed interface amplitudes preserve
// the phase inversion and the zero-thickness bare-substrate limit.
vec3 lab_film_reflectance(float nv,float n1,float n2,float thickness){
 float ct=sqrt(max(.0000001,1.-(1.-nv*nv)/(n1*n1)));
 float c2=sqrt(max(.0000001,1.-(1.-nv*nv)/(n2*n2)));
 float rs01=(nv-n1*ct)/max(.0001,nv+n1*ct);
 float rs12=(n1*ct-n2*c2)/max(.0001,n1*ct+n2*c2);
 float rp01=(n1*nv-ct)/max(.0001,n1*nv+ct);
 float rp12=(n2*ct-n1*c2)/max(.0001,n2*ct+n1*c2);
 vec3 c=cos(12.5663706*n1*max(0.,thickness)*ct/vec3(650.,550.,450.));
 vec3 rs=(rs01*rs01+rs12*rs12+2.*rs01*rs12*c)/max(vec3(.0001),1.+(rs01*rs12)*(rs01*rs12)+2.*rs01*rs12*c);
 vec3 rp=(rp01*rp01+rp12*rp12+2.*rp01*rp12*c)/max(vec3(.0001),1.+(rp01*rp12)*(rp01*rp12)+2.*rp01*rp12*c);
 return clamp((rs+rp)*.5,0.,1.);
}
// Angular waves integrate to zero over the disk; the wall band has unit
// area-mean weight for the linear ramp. The bounded collected fraction is
// subtracted from the interior instead of adding optical inventory.
float lab_film_thickness(vec2 p,float mean,float coverage,float clock,float swirl,vec2 wall){
 float angle=atan(p.y,p.x)-swirl;
 float len=length(p);
 float edge=sqrt(clamp(coverage,.001,1.))*(1.+.10*sin(angle*5.+coverage*1.9)+.045*cos(angle*8.-coverage));
 if(coverage>.94)edge=mix(edge,1.08,smoothstep(.94,1.,coverage));
 if(len>edge)return -1.;
 float r=clamp(len/max(.001,edge),0.,1.);
 float pattern=1.+smoothstep(.0,.28,r)*(.49*sin(3.*angle+12.*r)+.26*cos(5.*angle-8.*r)+.14*sin(9.*angle+20.*r));
 float taper=mix(mix(.32,1.,smoothstep(0.,.16,edge-len)),1.,smoothstep(.93,1.,coverage));
 float width=max(.001,wall.x),fraction=clamp(wall.y,0.,.18);
 float band=clamp((len-1.+width)/width,0.,1.);
 float band_mean=width-width*width/3.;
 float distributed=(1.-fraction)*pattern*taper+fraction*band/max(.001,band_mean);
 return max(0.,mean/max(.08,coverage)*distributed);
}
// Bounded optical slope at a wetted rim. No extra wall liquid volume or
// fabricated 3-phase capillary rise. Actual contact-line mask gates it.
vec2 lab_film_wall_slope(vec2 p,vec2 wall){
 float len=length(p);
 float ramp=smoothstep(1.-max(.001,wall.x),1.,len);
 return p/max(.001,len)*ramp*clamp(wall.y/.18,0.,1.)*.22;
}

void main() {
	InstanceData inst = instance_data.items[gl_InstanceCustomIndexEXT];
	uint base_idx = inst.geometry_info.x + uint(gl_PrimitiveID) * 3u;
	uint base_vtx = inst.geometry_info.y;

	uint i0 = mega_indices.indices[base_idx + 0u] + base_vtx;
	uint i1 = mega_indices.indices[base_idx + 1u] + base_vtx;
	uint i2 = mega_indices.indices[base_idx + 2u] + base_vtx;

	VertexData v0=mega_vertices.items[i0], v1=mega_vertices.items[i1], v2=mega_vertices.items[i2];
	vec3 n0=v0.normal.xyz,n1=v1.normal.xyz,n2=v2.normal.xyz;
	vec2 uv0=v0.uv.xy,uv1=v1.uv.xy,uv2=v2.uv.xy;
	// Reuse the three previously unused vertex attribute lanes for local
	// positions. This keeps the GPU stride intact and gives an exact faceted
	// boundary normal, independent of smooth/optical normal perturbations.
	vec3 p0=vec3(v0.normal.w,v0.uv.zw),p1=vec3(v1.normal.w,v1.uv.zw),p2=vec3(v2.normal.w,v2.uv.zw);

	vec3 bary = vec3(1.0 - attribs.x - attribs.y, attribs.x, attribs.y);
	vec3 raw_local = n0 * bary.x + n1 * bary.y + n2 * bary.z;
	vec3 local_normal = length(raw_local) > 0.0001 ? normalize(raw_local) : vec3(0.0, 1.0, 0.0);

	vec3 raw_world = transpose(mat3(gl_WorldToObjectEXT)) * local_normal;
	vec3 world_normal = length(raw_world) > 0.0001 ? normalize(raw_world) : vec3(0.0, 1.0, 0.0);

	vec3 face_local=cross(p2-p0,p1-p0); // Godot clockwise winding
	if(dot(face_local,n0+n1+n2)<0.)face_local=-face_local;
	vec3 face_world=transpose(mat3(gl_WorldToObjectEXT))*face_local;
	face_world=dot(face_world,face_world)>1e-24?normalize(face_world):world_normal;
	bool front_face=dot(face_world,gl_WorldRayDirectionEXT)<0.;
	vec3 geometric_normal=front_face?face_world:-face_world;
	world_normal=front_face?world_normal:-world_normal;
	if(dot(world_normal,gl_WorldRayDirectionEXT)>=0. || dot(world_normal,geometric_normal)<=0.)world_normal=geometric_normal;

	vec4 base_albedo = inst.albedo;
	float haze=0.0, scatter=0.0, optic_rough=inst.material_params.x;
	float optic_metal=inst.material_params.y;
	vec3 fluorescent_emission=vec3(0.);
	vec3 lp=gl_ObjectRayOriginEXT+gl_ObjectRayDirectionEXT*gl_HitTEXT;
	float ior=inst.emission.w;
	// Emission energy is nonnegative for emitting materials. A negative tag
	// explicitly identifies glass before interpreting any packed optical words.
	bool glass_material=inst.material_params.z<-.5 && inst.material_params.w<0.;
	// Only an opaque surface-temperature descriptor is diagnostic.
	// Condensation and fluorescence reuse this instance word for packed
	// optical data; its positive numerical value is NOT a mode marker.
	bool diagnostic=!glass_material && ior<=.001 && (abs(inst.diag3.w-1.)<.01 || abs(inst.diag3.w-2.)<.01);
	if(diagnostic){
		vec3 wp=gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT;
		vec2 uv=uv0*bary.x+uv1*bary.y+uv2*bary.z;
		float u=clamp((inst.diag3.w>1.5?uv.y:dot(wp-inst.diag2.xyz,inst.diag3.xyz))/max(.0001,inst.diag2.w),0.,1.);
		float v[8]=float[8](inst.diag0.x,inst.diag0.y,inst.diag0.z,inst.diag0.w,inst.diag1.x,inst.diag1.y,inst.diag1.z,inst.diag1.w);
		float f=u*7.;int i=int(floor(f));float t=mix(v[i],v[min(i+1,7)],fract(f));
		vec3 c;
		if(t<25.)c=mix(vec3(.08,.20,.88),vec3(.20,.70,.90),clamp((t-5.)/20.,0.,1.));
		else if(t<50.)c=mix(vec3(.20,.70,.90),vec3(.98,.85,.18),clamp((t-25.)/25.,0.,1.));
		else if(t<80.)c=mix(vec3(.98,.85,.18),vec3(.93,.13,.06),clamp((t-50.)/30.,0.,1.));
		else if(t<120.)c=mix(vec3(.93,.13,.06),vec3(.88,.16,.80),clamp((t-80.)/40.,0.,1.));
		else c=mix(vec3(.88,.16,.80),vec3(1.,.86,.95),clamp((t-120.)/80.,0.,1.));
		base_albedo=vec4(c*(.85+.15*abs(dot(world_normal,gl_WorldRayDirectionEXT))),1.);
		optic_rough=.95;
	} else if(!glass_material && inst.diag3.w < -3.5) {
        // One shared interface oriented toward its lower-index medium.
        // Entering from either side switches to the corresponding next haze.
        haze=front_face ? inst.diag0.x : inst.diag0.y;scatter=-4.;
    } else if(!glass_material && inst.diag3.w < -2.5) {
		// Stream geometry already follows gravity and actual visual fill; animate
		// only small travelling normal disturbances along the cached path.
		vec2 uv=uv0*bary.x+uv1*bary.y+uv2*bary.z;
		float u=clamp(uv.y/max(.001,inst.uv_transform.w),0.,1.);
		float direction=inst.uv_transform.y;
		if(direction<0.)u=1.-u;
		float pulse=stream_pulse(u,inst.uv_transform.z,1.,inst.uv_transform.x);
		if(u<inst.diag2.y || u>inst.diag2.z){ior=-.5;base_albedo.a=0.;}
		else {
			float rate=inst.uv_transform.x;float phase=uv.y*8.6-inst.uv_transform.z*9.*direction;
			vec3 wave=vec3(sin(phase+.8*sin(phase*.31)),.7*cos(phase*1.7),cos(phase+uv.x*6.283+sin(phase*.28)));
			world_normal=normalize(world_normal+wave*(.014+.046*rate)*pulse);
			optic_rough=.034+.022*rate;
		}
	} else if (!glass_material && abs(inst.diag3.z-1.)<.01 && inst.material_params.w<0.0) {
		bool fluorescent=inst.diag3.w<-.5 && inst.diag3.w>-2.5;
		float r=max(inst.uv_transform.w,.001);
		// The actual surface mesh contains the meniscus/vortex and the scene
		// contains the moving bubble geometry. A second animated normal field
		// on that dielectric interface steers rays across the critical angle
		// on a regular pattern, creating intermittent hard bright/dark cells.
		// Keep the smooth mesh normal for transmitted and reflected paths.
		// No phase-clock sine lattice, synthetic rings or exaggerated shear.
		// Geometry, material IOR, extinction and all actual bubbles are retained.
		// Reduce hard mirror contrast on the lower liquid interface without changing top highlights.
		float bottom_weight=smoothstep(.55,.95,-local_normal.y)*(1.-smoothstep(inst.diag1.y+.015,inst.diag1.y+.16,lp.y));
		optic_rough=mix(optic_rough,.14,bottom_weight);
        // A short localized injection ripple: perturb only the top interface,
        // never the broad time-varying sinusoidal lattice previously removed.
        if(!fluorescent && inst.diag3.w>-.5 && local_normal.y>.65){
            vec2 slope=vec2(0.);float wave=0.;
            for(int wi=0;wi<2;wi++){
                vec4 wake=wi==0?inst.diag0:inst.diag2;
                if(wake.z>=-.003)continue;
                vec2 d=lp.xz-wake.xy;float dist=length(d),age=max(0.,wake.w);
                float x=(dist-age*.34)/(.045+age*.028);
                float crest=x*exp(-x*x*1.7),dip=exp(-dist*dist/.009-age*9.)*min(1.,dist/.07);
                slope+=d/max(.001,dist)*(crest*1.6-dip)*(-wake.z);
                wave+=abs(crest)*(-wake.z);
            }
            // High-angle refraction is especially sensitive. Keep this
            // impulse relief shallow and confined to the accepted contact.
            if(wave>.001 || length(slope)>.001){
                vec3 normal=normalize(local_normal+vec3(slope.x,0.,slope.y)*.028);
                vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*normal);
                world_normal=front_face?wn:-wn;optic_rough=mix(optic_rough,.09,clamp(wave,0.,1.));
            }
        }
		haze=front_face ? .012+max(0.,1.0-dot(base_albedo.rgb,vec3(.333)))*.32+max(0.,inst.diag1.z) : 0.0;
        if(inst.diag3.w>4.5 && local_normal.y>.65){
            vec2 film_wall=vec2(uintBitsToFloat(inst.geometry_info.w),inst.uv_transform.x);
            vec2 film_p=lp.xz/r;
            float thickness=lab_film_thickness(film_p,inst.diag3.x,inst.diag1.x,inst.uv_transform.z,inst.uv_transform.y,film_wall);
            if(thickness>=0.){
                ior=1.004;base_albedo=vec4(thickness/1000.,inst.diag3.y,inst.diag1.w,.02);optic_rough=.045;
                vec2 rim=lab_film_wall_slope(film_p,film_wall);
                if(length(rim)>.001){
                    vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*normalize(local_normal-vec3(rim.x,0.,rim.y)));
                    world_normal=front_face?wn:-wn;
                }
            }
        }

        if(fluorescent){
            // 4^3 actual local solution cells, each 6-bit, packed as 16
            // exactly representable 24-bit float words; only UV liquid uses
            // this multiplexed instance payload. No new trace or storage.
            float packed[16]=float[16](inst.diag0.x,inst.diag0.y,inst.diag0.z,inst.diag0.w,inst.diag2.x,inst.diag2.y,inst.diag2.z,inst.diag2.w,
                inst.diag3.x,inst.diag3.y,inst.diag1.x,inst.diag1.w,inst.uv_transform.y,inst.uv_transform.z,uintBitsToFloat(inst.geometry_info.z),uintBitsToFloat(inst.geometry_info.w));
            float bottom=inst.diag1.y,top=inst.uv_transform.x;
            vec3 rd=normalize(gl_ObjectRayDirectionEXT);
            float a=max(dot(rd.xz,rd.xz),.0001);float b=dot(lp.xz,rd.xz);float c=dot(lp.xz,lp.xz)-r*r;
            float chord=max(0.,(-b+sqrt(max(0.,b*b-a*c)))/a);
            float vertical=rd.y>0.?(top-lp.y)/max(rd.y,.0001):(bottom-lp.y)/min(rd.y,-.0001);
            float travel=min(chord,max(0.,vertical));
            float intensity=0.;
            if(front_face && travel>.001){
                // A bounded straight-chord estimate of the local emission
                // integral; the raygen subsequently multiplies by its actual
                // refracted segment/attenuation. No artificial timed reveal.
                for(int k=0;k<3;k++){
                    vec3 p=lp+rd*(float(k)+.5)*travel/3.;
                    vec3 uv=vec3(p.x/(2.*r)+.5,(p.y-bottom)/max(top-bottom,.001),p.z/(2.*r)+.5);
                    vec3 grid=clamp(uv*4.-.5,vec3(0.),vec3(3.));ivec3 low=ivec3(floor(grid));vec3 blend=fract(grid);
                    float weighted=0.;
                    for(int dz=0;dz<2;dz++)for(int dy=0;dy<2;dy++)for(int dx=0;dx<2;dx++){
                        ivec3 cell=min(low+ivec3(dx,dy,dz),ivec3(3));int index=cell.x+4*cell.y+16*cell.z;
                        uint word=uint(packed[index/4]);float value=float((word>>uint(6*(index%4)))&63u)/63.;
                        float w=(dx==0?1.-blend.x:blend.x)*(dy==0?1.-blend.y:blend.y)*(dz==0?1.-blend.z:blend.z);
                        weighted+=w*value;
                    }
                    // Display contrast only: retain the bright concentration core without
                    // making the dilute background look like a solid neon surface.
                    intensity+=weighted*sqrt(max(0.,weighted))/3.;
                }
            }
            fluorescent_emission=inst.emission.rgb*inst.material_params.z*intensity*6.0;
            scatter=-1.;
        }
	} else if (glass_material) {
		float wet=clamp(inst.uv_transform.x,0.0,1.0);
		float floor_y=inst.uv_transform.y;
        float packed_haze=inst.uv_transform.w;
        float moisture=packed_haze;
        if(packed_haze>=2.){
            uint code=uint(packed_haze-2.+.5);
            moisture=float(code&31u)/31.;
            uint contour=code>>5u;
            float u=mod(atan(lp.z,lp.x)+6.2831853,6.2831853)*.95492966;
            uint a=uint(floor(u));uint b=(a+1u)%6u;
            floor_y+=mix(float((contour>>(a*3u))&7u),float((contour>>(b*3u))&7u),fract(u))*.016;
        }
		float t=inst.uv_transform.z;
		float world_y=(gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT).y;
		bool inside=dot(local_normal.xz,lp.xz)<0.0 && length(lp.xz)>.01;
        // The same analytic manufacturing error as the raster material.
        float seed=inst.diag0.z;
        float a=lp.y*5.7+seed,b=lp.y*9.1+seed*1.7,c=dot(lp,vec3(3.2,3.8,-2.7))+seed*.8;
        vec3 form=vec3(.055*cos(c),.68*cos(a)+.24*cos(b)+.035*cos(c),-.045*cos(c))*clamp(inst.diag0.y,0.,.04);
        vec3 formed=normalize(local_normal+form);
        float vertical=1.-smoothstep(.54,.94,abs(local_normal.y));
        formed=normalize(mix(local_normal,formed,vertical));
        vec3 formed_world=normalize(transpose(mat3(gl_WorldToObjectEXT))*formed);
        world_normal=front_face ? formed_world : -formed_world;
        if(dot(world_normal,gl_WorldRayDirectionEXT)>=0.) world_normal=front_face ? normalize(raw_world) : -normalize(raw_world);
		if (!inside && front_face && world_y>floor_y && wet>.005) {
			float axis=uintBitsToFloat(inst.geometry_info.w);
			float extent=max(.1,uintBitsToFloat(inst.geometry_info.z));
			float words[16]=float[16](inst.diag0.w,inst.diag1.x,inst.diag1.y,inst.diag1.z,inst.diag1.w,inst.diag2.x,inst.diag2.y,inst.diag2.z,inst.diag2.w,inst.diag3.x,inst.diag3.y,inst.diag3.z,inst.diag3.w,inst.emission.r,inst.emission.g,inst.emission.b);
			vec2 wet_slope;vec3 w=wet_film(lp,wet,axis,extent,inst.emission.rgb,words,inst.diag0.x<-.5,t,max(.001,gl_HitTEXT/(float(gl_LaunchSizeEXT.y)*max(extent,.1))*.45),wet_slope);
			float wet_zone=vertical*smoothstep(floor_y,floor_y+.10,world_y);
            w.x*=(1.-clamp(-inst.diag0.x-1.,0.,1.)*.82)*wet_zone;
            w.yz*=wet_zone;
			vec3 tangent=vec3(-lp.z,0.,lp.x)/max(.001,length(lp.xz));
			vec3 up=normalize(cross(local_normal,tangent));
			vec3 tilt=(tangent*wet_slope.x+up*wet_slope.y)*wet_zone;
			vec3 ln=normalize(formed+tilt);
			vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*ln);
			world_normal=front_face ? wn : -wn;
            if(dot(world_normal,gl_WorldRayDirectionEXT)>=0.) world_normal=front_face ? normalize(raw_world) : -normalize(raw_world);
			scatter=clamp(w.x*.74+w.z*.12-w.y*.045,0.,.70);
			optic_rough=.045+w.x*.17+w.z*.075;
		}
		// Back face of the inner wall transmits into headspace.
		if (inside && !front_face && world_y>floor_y) {
            // Uniform optical extinction of condensed droplets suspended in
            // the gas headspace. The actual refracted segment ends at the
            // next surface; no noisy patches or opaque steam particles.
            haze=clamp(moisture,0.,1.)*.54;
        }
		if(inst.uv_transform.w<-.5) {
			// Subtle handmade irregularity of the glass bore, no animated noise.
			vec3 ln=normalize(formed+vec3(sin(lp.y*9.),sin(lp.y*12.+seed),sin(lp.y*7.))*.002);
			vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*ln);
			world_normal=front_face ? wn : -wn;
		}
	} else if (abs(inst.uv_transform.z+94.)<.1) {
        // Material identity is selected by the actual solid inventory, not
        // arbitrary metal-looking granules. Fine relief is optical only.
        float kind=inst.diag0.x, wet=clamp(inst.diag0.y,0.,1.);
        vec3 ln=local_normal;
        vec3 p=lp+vec3(fract(inst.albedo.r*19.7)*1.7);
        float coarse=(bench_noise(p.xy*8.+p.z*2.)+bench_noise(p.yz*9.+p.x*3.))*.5;
        float fine=(bench_noise(p.xy*41.+p.z*11.)+bench_noise(p.zx*47.+p.y*9.))*.5;
        float scuff=sin(p.x*134.+p.z*37.+sin(p.y*44.)*.7);
        float pits=smoothstep(.64,.86,bench_noise(p.xy*53.+p.z*12.));
        vec3 bump=vec3(bench_noise(p.yz*35.)-.5,bench_noise(p.zx*37.)-.5,bench_noise(p.xy*34.)-.5);
        if(kind<1.5){
            // Chalk/precipitate: whitish mineral agglomerates and shallow
            // porosity, never metallic oxidation.
            float granularity=kind<.5?.22:.12;
            base_albedo.rgb*=1.-pits*granularity+(coarse-.5)*.11+(fine-.5)*.10;
            optic_rough=clamp(mix(.84,.49,wet)+fine*.07,.30,.96);
            optic_metal=0.;
            bump*=mix(.24,.12,wet);
        }else if(kind<3.5){
            bool iron=kind<2.5;
            // Illustrative pre-existing surface patina only, not a reaction
            // or a time-dependent corrosion amount.
            float oxide=smoothstep(iron?.53:.42,iron?.72:.69,coarse+fine*.15);
            vec3 oxide_tone=iron?vec3(.30,.105,.043):vec3(.66,.65,.59);
            base_albedo.rgb=mix(base_albedo.rgb*(.83+.24*coarse),oxide_tone*(.72+.35*fine),oxide*(iron?.82:.55));
            optic_metal=mix(inst.material_params.y,.05,oxide);
            optic_rough=clamp(mix(mix(.26,.17,wet),iron?.78:.59,oxide)+(fine-.5)*.07,.11,.9);
            bump=bump*(.07+.10*oxide)+vec3(scuff*.03,0.,-scuff*.014)*(1.-oxide);
        }else if(kind<4.5){
            base_albedo.rgb*=.78+.38*coarse;
            optic_rough=.25+.10*fine;optic_metal=0.;bump*=.035;
        }else{
            // Neutral crystalline or unresolved solid: rough fracture
            // variation without an invented spectral or refractive constant.
            base_albedo.rgb*=.91+.14*coarse-pits*.065;
            optic_rough=clamp(optic_rough+(fine-.5)*.15,.22,.85);
            optic_metal=0.;bump*=.09;
        }
        vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*normalize(ln+bump));
        world_normal=front_face?wn:-wn;
	} else if (abs(inst.uv_transform.z+93.)<.1) {
        // Dense foam is one real volume. Resolve sub-cell film curvature on
        // its envelope rather than tracing thousands of dielectric spheres.
        bool top_face=abs(local_normal.y)>.68;
        bool underside=local_normal.y<-.68;
        float size=max(.008,inst.diag0.x)*(underside?.32:1.);
        float procedural=clamp(inst.diag1.y,0.,1.);
        float stability=clamp(inst.diag1.z,0.,1.);
        float stir=clamp(inst.diag1.w,0.,1.);
        vec3 foam_p=vec3(lp.x*max(.001,inst.diag3.x),lp.y*max(.001,inst.diag3.y)+inst.diag3.z,lp.z*max(.001,inst.diag3.x));
        vec2 surface_p=top_face?foam_p.xz:vec2(atan(foam_p.z,foam_p.x)*max(.04,length(foam_p.xz)),foam_p.y);
        vec2 grid=surface_p/size+vec2((.055+.09*stir*procedural)*inst.diag0.z,-.12*inst.diag0.z)*(underside?0.:1.);
        grid=mat2(.866,-.5,.5,.866)*grid;
        grid+=vec2(sin(grid.y*.39+grid.x*.13),cos(grid.x*.32-grid.y*.19))*.24;
        vec2 bucket=floor(grid);vec2 f=fract(grid);
        float first=10.,second=10.,seed=0.,cell_life=0.;vec2 to_cell=vec2(0.);
        for(int yy=-1;yy<=1;yy++)for(int xx=-1;xx<=1;xx++){
            vec2 off=vec2(xx,yy),id=bucket+off;
            float h=bench_hash(id+vec2(13.7,31.2));
            vec2 center=vec2(bench_hash(id+7.),bench_hash(id+53.));
            // Phase-stable motion and shrinkage at rupture, no frame noise.
            float life=underside?.45:fract(inst.diag0.z*(.14+.24*h)*mix(1.,.52,procedural*stability)+h);
            center=.035+.93*center+vec2(sin(inst.diag0.z*.62+h*17.),cos(inst.diag0.z*.43+h*11.))*(underside?0.:.045);
            vec2 q=off+center-f;
            float d=dot(q,q)+.22*smoothstep(.82,1.,life)+.12*(h-.5);
            if(d<first){second=first;first=d;to_cell=q;seed=h;cell_life=life;}else if(d<second)second=d;
        }
        float wet=clamp(inst.diag0.y/.24,0.,1.);
        float clear=clamp(inst.diag0.w,0.,1.);
        float edge=sqrt(max(second,0.))-sqrt(max(first,0.));
        float pixel=max(.012,gl_HitTEXT/(float(gl_LaunchSizeEXT.y)*size)*.9);
        float rim=1.-smoothstep(.028,.075+pixel,edge);
        float detail=1.-smoothstep(.27,.75,pixel);
        float lens=1.-smoothstep(.02,.65,sqrt(max(first,0.)));
        float young=smoothstep(.02,.14,cell_life)*(1.-smoothstep(.82,1.,cell_life));
        float gleam=pow(max(0.,dot(normalize(to_cell+vec2(.0001)),vec2(-.55,.835))),14.)*rim;
        vec3 body_col=base_albedo.rgb;
        vec3 cavity=body_col*(.62+.23*seed)+vec3(.035)*lens;
        cavity=mix(cavity,body_col*(.55+.27*seed)+vec3(.055)*lens*young,procedural);
        vec3 edge_col=mix(body_col,vec3(.98,.995,1.),.30+wet*.20);
        base_albedo.rgb=mix(body_col,mix(cavity,edge_col,rim)+vec3(gleam*.085),detail);
        // One persistent dielectric foam medium. Drainage continuously
        // changes its diffuse/transmitted share and scattering, never
        // switches the entire envelope to the opaque solid shader.
        ior=max(1.018,1.+clamp(inst.diag1.x-1.,.02,1.5)*clamp(inst.diag0.y,.08,.24));
        base_albedo.rgb=mix(base_albedo.rgb,vec3(.99,.995,1.),clear*(1.-rim*.66));
        base_albedo.a=clamp(mix(.88,.12,clear)+rim*.06,.08,.96);
        haze=front_face?mix(3.2,.22,clear):0.;
        // Values >= 1 mark the dedicated foam diffuse/transmission split,
        // independent of material alpha. No stochastic branch at .06.
        scatter=1.+(front_face?clamp(mix(.88-.24*wet,.08,clear)+rim*.06*(1.-clear),0.,.98):0.);

        float spot=top_face && !underside && inst.diag2.z>.003 ? (1.-smoothstep(0.,max(.01,inst.diag2.w),length(foam_p.xz-inst.diag2.xy)))*inst.diag2.z : 0.;
        base_albedo.rgb=mix(base_albedo.rgb,body_col*.78,spot*.55);
        optic_rough=clamp(mix(.34,.115,wet)+lens*.045-rim*.075*detail-clear*.065-procedural*lens*.035*young,.035,.45);
        vec3 tu=top_face?vec3(1.,0.,0.):normalize(vec3(-lp.z,0.,lp.x)+vec3(.00001));
        vec3 tv=top_face?vec3(0.,0.,1.):vec3(0.,1.,0.);
        // Extra apparent convex curvature replaces the many tiny dome
        // instances. The same nearest-cell search drives each lens and rim.
        // The nearest-site direction changes across a Voronoi boundary.
        // Taper it continuously to zero at that boundary, and limit
        // shading-normal slope to prevent faceted spikes and TIR flips.
        float bend=underside?.045:(.32+.18*wet)+procedural*(.26+.18*wet)*young*lens;
        float contact_blend=smoothstep(.018,.19,edge);
        vec3 tangent_slope=(tu*to_cell.x+tv*to_cell.y)*bend*detail*(1.-spot)*contact_blend;
        tangent_slope*=min(1.,.28/max(.001,length(tangent_slope)));
        vec3 perturbed=normalize(local_normal-tangent_slope*(underside?-1.:1.));
        vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*perturbed);
        world_normal=front_face?wn:-wn;
        // Wet optically clear cell films retain restrained angle-dependent
        // interference at close range. No rainbow pigment on opaque foam.
        if(procedural>.001 && detail>.001 && stability>.001){
            float nv=clamp(abs(dot(wn,gl_WorldRayDirectionEXT)),0.,1.);
            float thickness=mix(430.,32.,pow(cell_life,.72))*(.82+.18*seed);
            vec3 fringe=lab_film_reflectance(nv,clamp(inst.diag1.x,1.01,2.5),1.,thickness);
            base_albedo.rgb=clamp(base_albedo.rgb+(fringe-vec3(dot(fringe,vec3(.333333))))*.20*smoothstep(.02,.18,clear)*clear*stability*detail*procedural*young*(.40+.60*rim),0.,1.);
        }
	} else if (inst.uv_transform.z < -90.0) {
		float grain=sin(lp.x*177.+sin(lp.z*183.))*sin(lp.y*192.+lp.z*167.);
		float mottle=sin(lp.x*27.+lp.y*17.)*sin(lp.z*34.-lp.x*19.);
		base_albedo.rgb*=.91+grain*.045+mottle*.055;
		optic_rough=clamp(optic_rough+grain*.045+mottle*.055,.2,.9);
		vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*normalize(local_normal+vec3(cos(lp.x*130.),cos(lp.y*119.),cos(lp.z*137.))*.012));
		world_normal=front_face ? wn : -wn;
	} else if (abs(inst.uv_transform.z+82.)<.1) {
		vec3 wp=gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT;
		vec2 plane=abs(world_normal.z)>.5?wp.xy:wp.zy;
		vec2 grid=plane/vec2(1.20,.69);grid.x+=floor(grid.y)*.5;
		vec2 q=fract(grid);
		float dist=min(min(q.x,1.-q.x)*1.20,min(q.y,1.-q.y)*.69);
		float grout=1.-smoothstep(.010,.022,dist);
		float bevel=smoothstep(.018,.040,dist);
		float tone=fract(sin(dot(floor(grid),vec2(12.9898,78.233)))*43758.5453);
		float glaze=sin(plane.x*21.3+sin(plane.y*12.2))*sin(plane.y*24.8+sin(plane.x*11.));
		float grain=sin(plane.x*155.7+sin(plane.y*74.))*sin(plane.y*143.2+sin(plane.x*82.));
		vec2 edge_dist=min(q,1.-q)*vec2(1.20,.69);
		vec2 slope=sign(q-.5)*(1.-smoothstep(.020,.043,dist))*.16;
		if(edge_dist.x<edge_dist.y) slope.y=0.; else slope.x=0.;
		vec3 face_color=base_albedo.rgb*(.91+.13*tone)*(.86+.14*bevel)*(1.+glaze*.025+grain*.009);
		float face_rough=.31+glaze*.045+grain*.018;
		if(inst.diag0.z>.5 && inst.material_params.w>=0. && inst.diag0.x>=0.){
			vec2 uv=q*inst.uv_transform.x;
			vec4 detail=textureLod(albedo_textures,vec3(uv,inst.diag0.x),0.);
			face_color=mix(face_color,textureLod(albedo_textures,vec3(uv,inst.material_params.w),0.).rgb*(.93+.10*tone),.78);
			face_rough=clamp(detail.a,.12,.9);slope+=(normal_atlas_raw(detail.rgb).rg*2.-1.)*inst.diag0.y*(1.-grout);
		}else slope+=vec2(glaze*.022,grain*.009)*(1.-grout);
		world_normal=normalize(world_normal+(abs(world_normal.z)>.5?vec3(slope,0.):vec3(0.,slope.y,slope.x)));
		base_albedo.rgb=mix(face_color,vec3(.39,.43,.41)*(.95+grain*.075),grout);
		optic_rough=mix(face_rough,.85,grout);
	} else if (abs(inst.uv_transform.z+83.)<.1 || abs(inst.uv_transform.z+84.)<.1) {
        bool brushed=abs(inst.uv_transform.z+83.)<.1;
        vec3 wp=gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT;
        float fine=bench_noise(wp.xz*73.+wp.y*vec2(18.,11.));
        float broad=bench_noise(wp.xz*8.+wp.y*vec2(4.,2.));
        float stripe=sin(wp.y*190.+wp.x*6.+sin(wp.z*22.));
        base_albedo.rgb*=.97+.05*broad+.025*fine;
        optic_rough=clamp(optic_rough+(fine-.5)*.045+(brushed?stripe*.025:0.),.12,.95);
        vec3 bump=vec3((fine-.5)*.014,brushed?stripe*.012:(broad-.5)*.012,(bench_noise(wp.zy*65.)-.5)*.012);
        world_normal=normalize(world_normal+bump);
    } else if (inst.uv_transform.z < -85.5 && inst.uv_transform.z > -88.5) {
        vec3 p=gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT;
        float kind=-inst.uv_transform.z-85.;
        float slow=sin(p.x*2.8+sin(p.z*4.+p.y*2.))*sin(p.z*3.5+p.y*4.);
        float a=p.z*47.+p.y*34.+sin(p.x*2.3)*1.9+sin(p.x*7.1+p.z*4.)*.33;
        float b=p.z*137.+p.y*93.+sin(p.x*3.2)*3.8;
        float grain=sin(a)*.65+sin(b)*.25+slow*.10;
        float pores=sin(p.x*79.1+p.y*63.7)*sin(p.z*109.5+p.y*84.1);
        float crossgrain=sin(p.x*4.7+p.z*5.3)*sin(p.z*9.2+p.y*7.4);
        vec3 slope;
        if(kind<1.5){
            base_albedo.rgb*=1.+grain*.13+slow*.12+pores*.017;
            optic_rough=clamp(optic_rough+grain*.035+pores*.022,.2,.92);
            slope=vec3(sin(p.x*12.)*.008,cos(a)*.018+pores*.002,cos(b)*.010+cos(a)*.012);
        }else if(kind<2.5){
            base_albedo.rgb*=1.+slow*.035+crossgrain*.043+pores*.015;
            optic_rough=clamp(optic_rough+pores*.04,.55,.99);
            slope=vec3(pores*.008,crossgrain*.008,grain*.008);
        }else{
            base_albedo.rgb*=1.+crossgrain*.06+pores*.033;
            optic_rough=clamp(optic_rough+pores*.04,.55,.99);
            slope=vec3(pores*.012,grain*.008,crossgrain*.008);
        }
        world_normal=normalize(world_normal+slope);
    } else if (abs(inst.uv_transform.z+81.)<.1) {
		vec3 wp=gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT;
		float broad=bench_noise(wp.xz*.83),fine=bench_noise(wp.xz*39.),grain=bench_noise(wp.xz*135.);
        float speck=smoothstep(.80,.98,bench_hash(floor(wp.xz*92.)));
        base_albedo.rgb*=.91+.14*broad+.06*fine+.035*grain-speck*.055;
        optic_rough=.44+.16*broad+.08*fine+.055*grain;
        vec3 bump=vec3(((fine-.5)*.8+(grain-.5)*.2)*.035,0.,(bench_noise(wp.xz*40.+17.)-.5)*.026);
        world_normal=normalize(world_normal+bump);
		if(inst.diag0.z>.5 && inst.material_params.w>=0. && inst.diag0.x>=0.){
			vec2 uv=wp.xz*inst.uv_transform.x;vec4 detail=textureLod(albedo_textures,vec3(uv,inst.diag0.x),0.);
			base_albedo.rgb=mix(vec3(.26,.32,.34)*.88,textureLod(albedo_textures,vec3(uv,inst.material_params.w),0.).rgb,.78);
			optic_rough=clamp(detail.a,.12,.92);
			vec2 n=normal_atlas_raw(detail.rgb).rg*2.-1.;
			world_normal=normalize(world_normal+vec3(n.x,0.,n.y)*inst.diag0.y);
		}
	}
	bool authored_room=inst.diag0.z>.5 && (abs(inst.uv_transform.z+81.)<.1 || abs(inst.uv_transform.z+82.)<.1);
	if (inst.material_params.w >= 0.0 && !authored_room) {
		vec2 uv = (uv0 * bary.x + uv1 * bary.y + uv2 * bary.z) * inst.uv_transform.xy + inst.uv_transform.zw;
		if (abs(inst.uv_transform.z+81.)<.1) {
			vec3 wp=gl_WorldRayOriginEXT+gl_WorldRayDirectionEXT*gl_HitTEXT;
			uv=wp.xz*.83;
		} else if(abs(inst.uv_transform.z+89.)<.1) {
			// Match the raster triplanar finish, including the same packed
			// normal/roughness texture. The dominant local face gives a
			// stable tangent frame without additional geometry attributes.
			vec3 ln=local_normal;vec3 t,b;
			if(abs(ln.y)>=max(abs(ln.x),abs(ln.z))){uv=lp.xz;t=vec3(1.,0.,0.);b=vec3(0.,0.,1.);}
			else if(abs(ln.x)>abs(ln.z)){uv=lp.zy;t=vec3(0.,0.,1.);b=vec3(0.,1.,0.);}
			else{uv=lp.xy;t=vec3(1.,0.,0.);b=vec3(0.,1.,0.);}
			uv=uv*inst.uv_transform.xy+vec2(.5);
			if(inst.diag0.x>=0.){
				vec4 detail=textureLod(albedo_textures,vec3(uv,inst.diag0.x),0.);
				vec3 slope=normal_atlas_raw(detail.rgb)*2.-1.;
				vec3 perturb=normalize(ln+(t*slope.x+b*slope.y)*inst.diag0.y);
				vec3 wn=normalize(transpose(mat3(gl_WorldToObjectEXT))*perturb);
				world_normal=front_face?wn:-wn;
				optic_rough=clamp(detail.a,.14,.86);
			}
		} else if(inst.uv_transform.z < -90.0) {
			uv=abs(local_normal.y)>.6?lp.xz*11.:vec2(atan(lp.z,lp.x)*1.4,lp.y*11.);
		}
		vec4 tex_col = textureLod(albedo_textures, vec3(uv, inst.material_params.w), 0.0);
		base_albedo *= tex_col;
	}

	payload.hit = true;
	payload.front_face = front_face;
	payload.dist = gl_HitTEXT;
	payload.position = gl_WorldRayOriginEXT + gl_WorldRayDirectionEXT * gl_HitTEXT;
	// Never let an authored normal throw rays through the wrong face of a seam.
	if(dot(world_normal,gl_WorldRayDirectionEXT)>=0. || dot(world_normal,geometric_normal)<=0.)world_normal=geometric_normal;
	payload.normal = world_normal;
	payload.geometric_normal=geometric_normal;
	payload.albedo = base_albedo.rgb;
	payload.alpha = base_albedo.a;
	payload.emission = glass_material?vec3(0.):(scatter<-.5?fluorescent_emission:inst.emission.rgb * inst.material_params.z);
	payload.roughness = optic_rough;
	// For bubble-tagged instances haze is unused by path/shadow haze;
	// carry actual surrounding-liquid/film IOR through this existing slot.
	if(scatter>-3.5 && (abs(ior-1.002)<.0002 || abs(ior-1.003)<.0002)) haze=clamp(inst.diag0.x,1.01,2.5);
	payload.haze=haze;
	payload.scatter=scatter;
	payload.diagnostic=diagnostic;
	payload.metallic = optic_metal;
	payload.ior = ior;
}
"""

## Hybrid GI: copies Godot's colour (which can't be texture_copy'd) to a texture of ours.
const COPY_COMPUTE_SOURCE := """
#version 460
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0, rgba16f) uniform readonly image2D src_image;
layout(set = 0, binding = 1, rgba16f) uniform writeonly image2D dst_image;
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	if (all(lessThan(p, imageSize(src_image)))) {
		imageStore(dst_image, p, imageLoad(src_image, p));
	}
}
"""

## Hybrid mode's filter: an edge-aware (depth, normal, value) separable blur of the
## lighting factor. Pass 0 (x axis): accum -> temp. Pass 1 (y axis): temp -> it
## multiplies Godot's colour by the result.
const HYBRID_FILTER_SOURCE := """
#version 460

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, rgba32f) uniform readonly image2D accum_image;
layout(set = 0, binding = 1, rgba16f) uniform readonly image2D gbuffer_image;
layout(set = 0, binding = 2, rgba16f) uniform image2D temp_image;
layout(set = 0, binding = 3, rgba16f) uniform image2D color_image;

layout(push_constant, std430) uniform FilterPush {
	ivec2 axis;
	float blend;
	int pass_index;
	int show_ratio;
	int pad0;
	int pad1;
	int pad2;
} push;

const float KERNEL[7] = float[7](0.0702, 0.1311, 0.1907, 0.2160, 0.1907, 0.1311, 0.0702);

vec3 load_src(ivec2 q) {
	return push.pass_index == 0 ? imageLoad(accum_image, q).rgb : imageLoad(temp_image, q).rgb;
}

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 img_size = imageSize(color_image);
	if (pixel.x >= img_size.x || pixel.y >= img_size.y) {
		return;
	}
	vec4 gb = imageLoad(gbuffer_image, pixel);
	if (gb.w < 0.0) {
		return;  // sky or raster-only pixel: leave it alone
	}
	vec3 center = load_src(pixel);
	vec3 sum = center * KERNEL[3];
	float sum_w = KERNEL[3];
	float inv_depth = 1.0 / max(gb.w * 0.03, 0.02);
	for (int d = -3; d <= 3; d++) {
		if (d == 0) {
			continue;
		}
		ivec2 q = clamp(pixel + push.axis * d * 2, ivec2(0), img_size - ivec2(1));
		vec4 qgb = imageLoad(gbuffer_image, q);
		if (qgb.w < 0.0) {
			continue;
		}
		float wn = max(dot(gb.xyz, qgb.xyz), 0.0);
		wn *= wn; wn *= wn; wn *= wn; wn *= wn;
		float wz = exp(-abs(gb.w - qgb.w) * inv_depth);
		vec3 v = load_src(q);
		float wv = exp(-length(v - center) * 1.5);
		float w = KERNEL[d + 3] * wn * wz * wv;
		sum += v * w;
		sum_w += w;
	}
	vec3 ratio = mix(center, sum / sum_w, push.blend);
	if (push.pass_index == 0) {
		imageStore(temp_image, pixel, vec4(ratio, 1.0));
	} else {
		vec4 raster = imageLoad(color_image, pixel);
		imageStore(color_image, pixel, push.show_ratio == 1 ? vec4(ratio, 1.0) : vec4(raster.rgb * ratio, raster.a));
	}
}
"""

const DENOISE_COMPUTE_SOURCE := """
#version 460

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, rgba16f) uniform readonly image2D src_image;
layout(set = 0, binding = 1, rgba16f) uniform readonly image2D gbuffer_image;
layout(set = 0, binding = 2, rgba16f) uniform writeonly image2D dst_image;

layout(push_constant, std430) uniform DenoisePush {
	ivec2 axis;
	float blend_amount;
	float depth_sigma;
} push;

const float KERNEL[9] = float[9](0.0285, 0.0672, 0.1240, 0.1790, 0.2026, 0.1790, 0.1240, 0.0672, 0.0285);

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	ivec2 img_size = imageSize(dst_image);
	if (pixel.x >= img_size.x || pixel.y >= img_size.y) {
		return;
	}

	vec4 center_col = imageLoad(src_image, pixel);
	vec4 center_gb = imageLoad(gbuffer_image, pixel);

	if (center_gb.w < 0.0 || push.blend_amount <= 0.001) {
		imageStore(dst_image, pixel, center_col);
		return;
	}

	float center_lum = luma(center_col.rgb);
	float color_phi = mix(2.2, 0.4, 1.0 - push.blend_amount);
	float inv_depth_sigma = 1.0 / max(center_gb.w * push.depth_sigma, 0.02);
	float inv_color_phi = 1.0 / color_phi;

	vec3 sum_col = center_col.rgb * KERNEL[4];
	float sum_w = KERNEL[4];

	for (int d = -4; d <= 4; d++) {
		if (d == 0) {
			continue;
		}
		ivec2 q = clamp(pixel + push.axis * d, ivec2(0), img_size - ivec2(1));

		vec4 s_gb = imageLoad(gbuffer_image, q);
		if (s_gb.w < 0.0) {
			continue;
		}

		float nd = max(dot(center_gb.xyz, s_gb.xyz), 0.0);
		nd *= nd; nd *= nd; nd *= nd; nd *= nd;

		float w_z = exp(-abs(center_gb.w - s_gb.w) * inv_depth_sigma);

		vec3 s_col = imageLoad(src_image, q).rgb;
		float w_c = exp(-abs(center_lum - luma(s_col)) * inv_color_phi);

		float w = KERNEL[d + 4] * nd * w_z * w_c;
		sum_col += s_col * w;
		sum_w += w;
	}

	vec3 filtered = sum_col / max(sum_w, 0.0001);
	vec3 final_col = mix(center_col.rgb, filtered, push.blend_amount);
	imageStore(dst_image, pixel, vec4(final_col, center_col.a));
}
"""

# --- Render-thread resources ---
var rd: RenderingDevice
var _init_attempted: bool = false
var _active_schema_version: int = 0
var rt_supported: bool = false

var shader: RID
var raytracing_pipeline: RID
var sbt: RID
var sbt_range: int = 0

var denoise_shader: RID
var hybrid_filter_shader: RID
var hybrid_filter_pipeline: RID
var copy_shader: RID
var copy_pipeline: RID
var denoise_pipeline: RID

var params_ubo: RID
var instances_ssbo: RID
var mega_vertices_ssbo: RID
var mega_indices_ssbo: RID
var lights_ssbo: RID
var tex_sampler: RID
## Hybrid mode: nearest sampler for Godot's buffers, and a 1x1 stand-in when they're absent.
var point_sampler: RID
var hybrid_dummy_tex: RID
const LIGHT_GRID_DIM := 32
const LIGHT_GRID_SLOTS := 15
var light_grid_ssbo: RID
var _light_grid_params := Vector4.ZERO
var _prev_grid_bytes := PackedByteArray()
var albedo_tex_array: RID
var tlas: RID
var _tlas_capacity: int = 0
var _light_capacity: int = 0

var _blas_cache: Dictionary = {}
var _cpu_mega_vertices := PackedFloat32Array()
var _cpu_mega_indices := PackedInt32Array()
var _texture_layers: Array[PackedByteArray] = []
var _tex_id_to_layer: Dictionary = {}

var _view_states: Dictionary = {}
## Counts rendered frames; fed to the shader as a noise seed (wraps, stays exact as a float).
var _frame_index: int = 0
## Last frame's costs, for profiling: main-thread scene sync (ms), render-thread
## CPU work before the trace (ms), and how many instances went into the TLAS.
var stats := {"sync_ms": 0.0, "render_cpu_ms": 0.0, "tlas_instances": 0, "gpu_ms": 0.0}
# The RT bubble's last full scan (main thread).
var _scan_valid := false
var _scan_centre := Vector3.ZERO
var _scan_msec := 0
var _scan_static: Array[Dictionary] = []
var _scan_dynamic: Array[Node] = []
var _scan_lights: Array[Node3D] = []
var _scan_env: Dictionary = {}
var _scan_job: Dictionary = {}
var _pack_job: Dictionary = {}
var _latest_bubble := Vector4.ZERO
var _hybrid_warned := false
# What the TLAS was last built from (render thread): skip the rebuild when it's unchanged.
var _tlas_source: Array = []
var _tlas_generation := 0
var _tlas_built_generation := -1
var _prev_inst_bytes := PackedByteArray()
var _prev_light_bytes := PackedByteArray()

# --- Main-thread <-> Render-thread sync ---
var _mutex := Mutex.new()
var _sync_queued: bool = false
var _editor_needs_more_samples: bool = false
var _known_surface_keys: Dictionary = {}
var _room_instance_cache:Dictionary={}
var _known_texture_ids: Dictionary = {}
var _pending_new_surfaces: Array[Dictionary] = []
var _pending_removed_keys: Array[String] = []
var _pending_new_textures: Array[Dictionary] = []
var _latest_instances: Array[Dictionary] = []
var _latest_lights: Array[Dictionary] = []
var _latest_aerosols=PackedFloat32Array()
var _latest_env_sky: Dictionary = {}


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	RenderingServer.call_on_render_thread(_initialize_rt)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if rd == null:
			return

		var uniform_sets_to_free: Array[RID] = []
		var textures_to_free: Array[RID] = []
		for entry in _view_states.values():
			for s_key in ["set", "denoise_set_0", "denoise_set_1", "filter_set", "copy_set"]:
				var u: RID = entry.get(s_key, RID())
				if u.is_valid():
					uniform_sets_to_free.append(u)
			for t_key in ["accum_rid", "gbuffer_rid", "denoise_temp_rid", "history_rid", "scene_rid"]:
				var t: RID = entry.get(t_key, RID())
				if t.is_valid():
					textures_to_free.append(t)
		_view_states.clear()

		var other_rids_to_free: Array[RID] = []
		if tlas.is_valid():
			other_rids_to_free.append(tlas)

		for b_entry in _blas_cache.values():
			for key in ["blas", "vb", "ib"]:
				var r: RID = b_entry.get(key, RID())
				if r.is_valid():
					other_rids_to_free.append(r)
		_blas_cache.clear()

		for rid in [instances_ssbo, mega_vertices_ssbo, mega_indices_ssbo, lights_ssbo, light_grid_ssbo, albedo_tex_array, hybrid_dummy_tex, tex_sampler, point_sampler, params_ubo, sbt, denoise_pipeline, denoise_shader, hybrid_filter_pipeline, hybrid_filter_shader, copy_pipeline, copy_shader, raytracing_pipeline, shader]:
			if rid.is_valid():
				other_rids_to_free.append(rid)

		if not uniform_sets_to_free.is_empty() or not textures_to_free.is_empty() or not other_rids_to_free.is_empty():
			var device := rd
			RenderingServer.call_on_render_thread(func():
				if device:
					for u in uniform_sets_to_free:
						if u.is_valid() and device.uniform_set_is_valid(u):
							device.free_rid(u)
					for t in textures_to_free:
						if t.is_valid() and device.texture_is_valid(t):
							device.free_rid(t)
					for r in other_rids_to_free:
						if r.is_valid():
							device.free_rid(r)
			)


func _free_all_rt_resources_on_render_thread() -> void:
	if rd == null:
		return

	for entry in _view_states.values():
		_free_state_resources(entry)
	_view_states.clear()

	if tlas.is_valid():
		rd.free_rid(tlas)
		tlas = RID()

	for b_entry in _blas_cache.values():
		_free_blas_entry(b_entry)
	_blas_cache.clear()

	if instances_ssbo.is_valid():
		rd.free_rid(instances_ssbo)
		instances_ssbo = RID()
	if mega_vertices_ssbo.is_valid():
		rd.free_rid(mega_vertices_ssbo)
		mega_vertices_ssbo = RID()
	if mega_indices_ssbo.is_valid():
		rd.free_rid(mega_indices_ssbo)
		mega_indices_ssbo = RID()
	if lights_ssbo.is_valid():
		rd.free_rid(lights_ssbo)
		lights_ssbo = RID()
	if albedo_tex_array.is_valid():
		if rd.texture_is_valid(albedo_tex_array):
			rd.free_rid(albedo_tex_array)
		albedo_tex_array = RID()
	if tex_sampler.is_valid():
		rd.free_rid(tex_sampler)
		tex_sampler = RID()
	if point_sampler.is_valid():
		rd.free_rid(point_sampler)
		point_sampler = RID()
	if hybrid_dummy_tex.is_valid():
		if rd.texture_is_valid(hybrid_dummy_tex):
			rd.free_rid(hybrid_dummy_tex)
		hybrid_dummy_tex = RID()
	if light_grid_ssbo.is_valid():
		rd.free_rid(light_grid_ssbo)
		light_grid_ssbo = RID()
	_prev_grid_bytes = PackedByteArray()
	if params_ubo.is_valid():
		rd.free_rid(params_ubo)
		params_ubo = RID()
	if sbt.is_valid():
		rd.free_rid(sbt)
		sbt = RID()
	if denoise_pipeline.is_valid():
		rd.free_rid(denoise_pipeline)
		denoise_pipeline = RID()
	if denoise_shader.is_valid():
		rd.free_rid(denoise_shader)
		denoise_shader = RID()
	if hybrid_filter_pipeline.is_valid():
		rd.free_rid(hybrid_filter_pipeline)
		hybrid_filter_pipeline = RID()
	if hybrid_filter_shader.is_valid():
		rd.free_rid(hybrid_filter_shader)
		hybrid_filter_shader = RID()
	if copy_pipeline.is_valid():
		rd.free_rid(copy_pipeline)
		copy_pipeline = RID()
	if copy_shader.is_valid():
		rd.free_rid(copy_shader)
		copy_shader = RID()
	if raytracing_pipeline.is_valid():
		rd.free_rid(raytracing_pipeline)
		raytracing_pipeline = RID()
	if shader.is_valid():
		rd.free_rid(shader)
		shader = RID()


func _initialize_rt() -> void:
	_init_attempted = true
	_active_schema_version = SCRIPT_SCHEMA_VERSION
	rd = RenderingServer.get_rendering_device()
	if rd == null:
		rt_supported = false
		return

	_free_all_rt_resources_on_render_thread()

	if _mutex == null:
		_mutex = Mutex.new()
	_mutex.lock()
	_pending_new_surfaces.clear()
	_pending_removed_keys.clear()
	_pending_new_textures.clear()
	_latest_instances.clear()
	_latest_lights.clear()
	_latest_aerosols.clear()
	_latest_env_sky.clear()
	_sync_queued = false
	_mutex.unlock()

	_known_surface_keys.clear()
	_room_instance_cache.clear()
	_known_texture_ids.clear()
	_prev_inst_bytes = PackedByteArray()
	_prev_light_bytes = PackedByteArray()

	if not rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE):
		push_warning("RayTracingCompositorEffect: this device does not support ray tracing pipelines (SUPPORTS_RAYTRACING_PIPELINE).")
		rt_supported = false
		return

	rt_supported = true

	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_raygen = RAYGEN_SOURCE.replace("/*LAB_AEROSOL_FIELD*/",AEROSOL_DENSITY_SOURCE.code)
	src.source_miss = MISS_SOURCE
	src.source_closest_hit = CLOSEST_HIT_SOURCE

	var spirv := rd.shader_compile_spirv_from_source(src)
	var err_rgen := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_RAYGEN)
	var err_miss := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_MISS)
	var err_chit := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_CLOSEST_HIT)
	if not err_rgen.is_empty() or not err_miss.is_empty() or not err_chit.is_empty():
		push_error("RayTracingCompositorEffect: ray tracing shader failed to compile:\nRAYGEN: %s\nMISS: %s\nCHIT: %s" % [err_rgen, err_miss, err_chit])
		rt_supported = false
		return

	shader = rd.shader_create_from_spirv(spirv)
	if not shader.is_valid():
		rt_supported = false
		return

	var pipeline_shader := RDPipelineShader.new()
	pipeline_shader.shader = shader

	var hit_group := RDHitGroup.new()
	hit_group.closest_hit_shader = pipeline_shader

	raytracing_pipeline = rd.raytracing_pipeline_create(
		[pipeline_shader],
		[pipeline_shader],
		[hit_group],
		1
	)

	if not raytracing_pipeline.is_valid():
		push_error("RayTracingCompositorEffect: custom RT pipeline creation failed; keeping raster fallback.")
		rt_supported = false
		return

	sbt = rd.hit_sbt_create(raytracing_pipeline, 1024)
	sbt_range = rd.hit_sbt_range_alloc(sbt, 1)
	if sbt_range == 0:
		push_error("RayTracingCompositorEffect: could not allocate the shader binding table range.")
		rt_supported = false
		return
	var sbt_err := rd.hit_sbt_range_update(sbt, sbt_range, 0, PackedInt32Array([0]))
	if sbt_err != OK:
		push_error("RayTracingCompositorEffect: could not fill the shader binding table (error %d)." % sbt_err)
		rt_supported = false
		return

	var d_src := RDShaderSource.new()
	d_src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	d_src.source_compute = DENOISE_COMPUTE_SOURCE
	var d_spirv := rd.shader_compile_spirv_from_source(d_src)
	var d_err := d_spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not d_err.is_empty():
		push_error("RayTracingCompositorEffect: denoise compute shader failed to compile:\n%s" % d_err)
		rt_supported = false
		return
	denoise_shader = rd.shader_create_from_spirv(d_spirv)
	denoise_pipeline = rd.compute_pipeline_create(denoise_shader)

	var f_src := RDShaderSource.new()
	f_src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	f_src.source_compute = HYBRID_FILTER_SOURCE
	var f_spirv := rd.shader_compile_spirv_from_source(f_src)
	var f_err := f_spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not f_err.is_empty():
		push_error("RayTracingCompositorEffect: hybrid filter shader failed to compile:\n%s" % f_err)
		rt_supported = false
		return
	hybrid_filter_shader = rd.shader_create_from_spirv(f_spirv)
	hybrid_filter_pipeline = rd.compute_pipeline_create(hybrid_filter_shader)

	var c_src := RDShaderSource.new()
	c_src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	c_src.source_compute = COPY_COMPUTE_SOURCE
	var c_spirv := rd.shader_compile_spirv_from_source(c_src)
	var c_err := c_spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not c_err.is_empty():
		push_error("RayTracingCompositorEffect: copy shader failed to compile:\n%s" % c_err)
		rt_supported = false
		return
	copy_shader = rd.shader_create_from_spirv(c_spirv)
	copy_pipeline = rd.compute_pipeline_create(copy_shader)

	var empty_ubo := PackedByteArray()
	empty_ubo.resize(416+16+MAX_LOCAL_AEROSOLS*80)
	params_ubo = rd.uniform_buffer_create(empty_ubo.size(), empty_ubo)

	var samp_state := RDSamplerState.new()
	samp_state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	samp_state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	samp_state.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	samp_state.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	samp_state.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	samp_state.repeat_w = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	tex_sampler = rd.sampler_create(samp_state)

	var point_state := RDSamplerState.new()
	point_state.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	point_state.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	point_sampler = rd.sampler_create(point_state)
	var dummy_fmt := RDTextureFormat.new()
	dummy_fmt.width = 1
	dummy_fmt.height = 1
	dummy_fmt.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	dummy_fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	var dummy_px := PackedByteArray()
	dummy_px.resize(8)
	hybrid_dummy_tex = rd.texture_create(dummy_fmt, RDTextureView.new(), [dummy_px])
	var grid_bytes := PackedByteArray()
	grid_bytes.resize(LIGHT_GRID_DIM * LIGHT_GRID_DIM * (LIGHT_GRID_SLOTS + 1) * 4)
	light_grid_ssbo = rd.storage_buffer_create(grid_bytes.size(), grid_bytes)

	var dummy_32 := PackedByteArray()
	dummy_32.resize(32)
	mega_vertices_ssbo = rd.storage_buffer_create(dummy_32.size(), dummy_32)
	mega_indices_ssbo = rd.storage_buffer_create(dummy_32.size(), dummy_32)

	_texture_layers.clear()
	_tex_id_to_layer.clear()
	_upload_texture_array()

	_tlas_capacity = 0
	_light_capacity = 0
	_ensure_tlas_capacity(64)
	_ensure_light_capacity(16)


func _ensure_tlas_capacity(needed: int) -> void:
	if needed <= _tlas_capacity and tlas.is_valid() and instances_ssbo.is_valid():
		return

	_tlas_capacity = maxi(needed * 2, 64)
	_tlas_generation += 1
	_invalidate_uniform_sets()

	if tlas.is_valid():
		rd.free_rid(tlas)
	if instances_ssbo.is_valid():
		rd.free_rid(instances_ssbo)

	tlas = rd.tlas_create(
		_tlas_capacity,
		RenderingDevice.ACCELERATION_STRUCTURE_ALLOW_UPDATE_BIT | RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT
	)

	var empty_inst := PackedByteArray()
	empty_inst.resize(_tlas_capacity * 144)
	instances_ssbo = rd.storage_buffer_create(empty_inst.size(), empty_inst)


func _ensure_light_capacity(needed: int) -> void:
	if needed <= _light_capacity and lights_ssbo.is_valid():
		return

	_light_capacity = maxi(needed * 2, 16)
	_invalidate_uniform_sets()

	if lights_ssbo.is_valid():
		rd.free_rid(lights_ssbo)

	var empty_lights := PackedByteArray()
	empty_lights.resize(_light_capacity * 64)
	lights_ssbo = rd.storage_buffer_create(empty_lights.size(), empty_lights)


func _invalidate_uniform_sets() -> void:
	for entry in _view_states.values():
		var set_rid: RID = entry.get("set", RID())
		if rd != null and set_rid.is_valid() and rd.uniform_set_is_valid(set_rid):
			rd.free_rid(set_rid)
		entry["set"] = RID()
		entry["sample_count"] = 0


func _reset_all_accumulations() -> void:
	for entry in _view_states.values():
		entry["sample_count"] = 0


# ==============================================================================
# MAIN THREAD: automatic scan of any scene (editor + runtime)
# ==============================================================================
func _get_active_scene_root() -> Node:
	if Engine.is_editor_hint():
		if Engine.has_singleton("EditorInterface"):
			var ei := Engine.get_singleton("EditorInterface")
			return ei.call("get_edited_scene_root") as Node
		return null

	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return ml.current_scene if ml.current_scene else ml.root
	return null


func _on_mesh_changed(mesh_id: int) -> void:
	_room_instance_cache.clear()
	var prefix := "%d:" % mesh_id
	for k in _known_surface_keys.keys():
		if str(k).begins_with(prefix):
			_known_surface_keys.erase(k)


func _on_texture_changed(tex_id: int) -> void:
	_room_instance_cache.clear()
	_known_texture_ids.erase(tex_id)


func _extract_texture_bytes(tex: Texture2D) -> PackedByteArray:
	var img := tex.get_image()
	if img == null or img.is_empty():
		return PackedByteArray()

	if img.is_compressed():
		if img.decompress() != OK:
			return PackedByteArray()

	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	# The ray-tracing atlas has one mip level; preserve raster mipmaps on the
	# source texture but upload only its copied base-level data.
	if img.has_mipmaps():img.clear_mipmaps()
	if img.get_width() != TEX_ARRAY_SIZE or img.get_height() != TEX_ARRAY_SIZE:
		img.resize(TEX_ARRAY_SIZE, TEX_ARRAY_SIZE, Image.INTERPOLATE_BILINEAR)

	return img.get_data()


func _collect_mesh_surfaces(
	mesh: Mesh,
	xform: Transform3D,
	mi: MeshInstance3D,
	override_mat: Material,
	extra_tint: Color,
	new_surfaces: Array[Dictionary],
	new_textures: Array[Dictionary],
	frame_instances: Array[Dictionary],
	seen_keys: Dictionary
) -> void:
	if mesh == null or absf(xform.basis.determinant()) < 1e-7:
		return

	var mesh_id := mesh.get_rid().get_id()
	var surf_count := mesh.get_surface_count()
	for s in range(surf_count):
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue

		var surf_key := "%d:%d" % [mesh_id, s]
		seen_keys[surf_key] = true

		if not _known_surface_keys.has(surf_key):
			var extracted := _extract_surface_arrays(mesh, s)
			if extracted.is_empty():
				continue
			extracted["key"] = surf_key
			new_surfaces.append(extracted)

			var cb := _on_mesh_changed.bind(mesh_id)
			if not mesh.changed.is_connected(cb):
				mesh.changed.connect(cb)

		_known_surface_keys[surf_key] = 0

		var albedo := Color(0.8, 0.8, 0.8, 1.0)
		var roughness := 0.5
		var metallic := 0.0
		var emission := Color.BLACK
		var emission_energy := 0.0
		var ior := 0.0
		var tex_id := -1
		var wear_id := -1
		var uv_scale := Vector2.ONE
		var uv_offset := Vector2.ZERO
		var wet_extent:=2.0
		var wet_axis:=1.0
		var diag0:=Vector4.ZERO;var diag1:=Vector4.ZERO;var diag2:=Vector4.ZERO;var diag3:=Vector4.ZERO

		var mat: Material = override_mat
		if mat == null:
			mat = mi.get_active_material(s) if mi != null else mesh.surface_get_material(s)

		if mat is BaseMaterial3D:
			var bmat := mat as BaseMaterial3D
			albedo = bmat.albedo_color
			roughness = bmat.roughness
			metallic = bmat.metallic
			uv_scale = Vector2(bmat.uv1_scale.x, bmat.uv1_scale.y)
			uv_offset = Vector2(bmat.uv1_offset.x, bmat.uv1_offset.y)
			if bmat.emission_enabled:
				emission = bmat.emission
				emission_energy = bmat.emission_energy_multiplier

			if bmat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or bmat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
				ior = -clampf(bmat.alpha_scissor_threshold, 0.05, 0.99)
			elif bmat.refraction_enabled or bmat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bmat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS or albedo.a < 0.98:
				ior = default_glass_ior

			var tex: Texture2D = bmat.albedo_texture
			if tex != null:
				var tid := tex.get_rid().get_id()
				if not _known_texture_ids.has(tid):
					var t_bytes := _extract_texture_bytes(tex)
					if not t_bytes.is_empty():
						_known_texture_ids[tid] = true
						new_textures.append({
							"tex_id": tid,
							"bytes": t_bytes,
						})
						var t_cb := _on_texture_changed.bind(tid)
						if not tex.changed.is_connected(t_cb):
							tex.changed.connect(t_cb)
						tex_id = tid
				else:
					tex_id = tid

		# ChemLab preview: material bridge for live simulation-backed surfaces.
		elif mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			var path := sm.shader.resource_path if sm.shader != null else ""
			if path.contains("lab_glass"):
				# Common optical descriptor shared with the raster/WebGL evaluation.
				var optical_glass:Variant=sm.get_shader_parameter("optical_glass_tint")
				albedo=optical_glass if optical_glass is Color else Color(.985,.995,1.,.035)
				roughness=rt_float(sm,"glass_roughness",.045)
				ior=rt_float(sm,"ior",1.47)
				emission_energy=-1.0 # explicit glass descriptor tag, never emitted light
				uv_scale = Vector2(rt_float(sm,"condensation",0.0),rt_float(sm,"condensation_floor",-100.0))
				var foam_boundary=int(sm.get_meta("rt_foam_boundary",0))
				var haze_value=clampf(float(sm.get_meta("rt_haze",0.)),0.,1.)
				var packed_haze=float((foam_boundary<<5)|roundi(haze_value*31.))+2. if foam_boundary>0 else haze_value
				uv_offset = Vector2(rt_float(sm,"effect_clock",0.0),packed_haze)
				var cold:Variant=sm.get_shader_parameter("wet_cold")
				if cold is Vector3:emission=Color(cold.x,cold.y,cold.z,1.)
				else:emission=Color(.65,.65,.65,1.)
				diag0.x=rt_float(sm,"wet_runoff",0.)
				diag0.y=rt_float(sm,"glass_irregularity",.0025)
				diag0.z=rt_float(sm,"glass_seed",0.)
				var packed_wet:Variant=sm.get_meta("rt_condensation_grid",PackedFloat32Array())
				if packed_wet is PackedFloat32Array and packed_wet.size()==16:
					diag0.x=-1.-float(sm.get_meta("rt_clear_film",0.));diag0.w=packed_wet[0]
					diag1=Vector4(packed_wet[1],packed_wet[2],packed_wet[3],packed_wet[4])
					diag2=Vector4(packed_wet[5],packed_wet[6],packed_wet[7],packed_wet[8])
					diag3=Vector4(packed_wet[9],packed_wet[10],packed_wet[11],packed_wet[12])
					emission=Color(packed_wet[13],packed_wet[14],packed_wet[15],1.)
				wet_extent=rt_float(sm,"wet_extent",2.0)
				wet_axis=rt_float(sm,"wet_axis",1.0)
				if bool(sm.get_meta("rt_tube",false)):
					uv_scale = Vector2(0.,-100.)
					uv_offset = Vector2(0.,-1.)
			elif path.ends_with("lab_tube_contents.gdshader") and not bool(sm.get_shader_parameter("is_vapor")):
				albedo=Color(.985,.995,1.,.04);roughness=.035;ior=1.333
				uv_scale=Vector2(rt_float(sm,"activity",0.),rt_float(sm,"direction",1.))
				uv_offset=Vector2(rt_float(sm,"effect_clock",0.),rt_float(sm,"path_uv_length",1.))
				diag2=Vector4(rt_float(sm,"speed",.2),rt_float(sm,"begin_fraction",0.),rt_float(sm,"end_fraction",1.),0.)
				diag3=Vector4(0.,0.,0.,-3.)
			elif path.ends_with("sandbox_liquid.gdshader"):
				var optical_medium:Variant=sm.get_shader_parameter("optical_tint")
				albedo=optical_medium if optical_medium is Color else Color(.98,.99,1.,.045)
				roughness=rt_float(sm,"liquid_roughness",.032)
				ior = rt_float(sm,"liquid_ior",1.333)
				diag3.z=1.
				uv_scale = Vector2(rt_float(sm,"boil_strength",0.0),float(sm.get_meta("rt_swirl",0.)))
				uv_offset = Vector2(rt_float(sm,"effect_clock",0.0),rt_float(sm,"top_radius",0.8))
				var wake_value:Variant=sm.get_shader_parameter("surface_wake")
				if wake_value is Vector4:diag0=wake_value
				var wake2:Variant=sm.get_shader_parameter("surface_wake_secondary")
				if wake2 is Vector4:diag2=wake2
				diag1.x=rt_float(sm,"bulk_swirl",0.)
				diag1.y=rt_float(sm,"fill_bottom",.2)
				diag1.z=rt_float(sm,"volume_scattering",0.)
				diag3.y=rt_float(sm,"surface_micro",0.)
				diag3.x=rt_float(sm,"surface_micro_frequency",2.15)
				diag1.w=rt_float(sm,"surface_micro_edge",.12)
				wet_extent=rt_float(sm,"fill_top",1.)
				if sm.has_meta("rt_thin_film"):
					var film:Vector4=sm.get_meta("rt_thin_film")
					diag3.x=film.x;diag3.y=film.y;diag3.w=5.;diag1.w=film.z;diag1.x=film.w;uv_scale.y=float(sm.get_meta("rt_film_angle",0.))
					var film_wall:Vector2=sm.get_meta("rt_film_wall",Vector2.ZERO)
					uv_scale.x=film_wall.y;wet_axis=film_wall.x
				if sm.has_meta("rt_layer_boundary"):
					var pair:Vector2=sm.get_meta("rt_layer_boundary");diag0=Vector4(pair.x,pair.y,0.,0.);diag3.w=-4.
				if sm.has_meta("rt_fluorescence"):
					var f:Dictionary=sm.get_meta("rt_fluorescence");var packed:PackedFloat32Array=f["packed"];var c:Vector3=f["color"]
					if packed.size()==16:
						diag0=Vector4(packed[0],packed[1],packed[2],packed[3]);diag2=Vector4(packed[4],packed[5],packed[6],packed[7]);diag3=Vector4(packed[8],packed[9],1.,-1.)
						diag1.x=packed[10];diag1.w=packed[11];uv_scale=Vector2(float(f["top"]),packed[12]);uv_offset.x=packed[13];wet_extent=packed[14];wet_axis=packed[15]
						emission=Color(c.x,c.y,c.z,1.);emission_energy=float(f["peak"])
			elif path.ends_with("surface_temperature.gdshader"):
				var tv:Variant=sm.get_shader_parameter("temperatures")
				if tv!=null and tv.size()==8:
					diag0=Vector4(tv[0],tv[1],tv[2],tv[3]);diag1=Vector4(tv[4],tv[5],tv[6],tv[7])
					var by_uv=bool(sm.get_shader_parameter("by_uv"))
					var origin:Vector3=sm.get_shader_parameter("origin");var axis:Vector3=sm.get_shader_parameter("axis")
					diag2=Vector4(origin.x,origin.y,origin.z,rt_float(sm,"uv_extent" if by_uv else "extent",1.))
					diag3=Vector4(axis.x,axis.y,axis.z,2. if by_uv else 1.)
				albedo=Color.WHITE;roughness=.95
			elif path.ends_with("lab_room_finish.gdshader"):
				var tint:Vector3=sm.get_shader_parameter("finish_color")
				albedo=Color(tint.x,tint.y,tint.z,1.);roughness=rt_float(sm,"finish_roughness",.65)
				uv_offset=Vector2(-85.0-rt_float(sm,"finish_kind",1.),0.)
			elif path.ends_with("lab_bench_surface.gdshader"):
				albedo=Color(.26,.32,.34,1.);roughness=.53;uv_offset=Vector2(-81.,0.)
			elif path.ends_with("lab_wall_tile.gdshader"):
				albedo = Color(0.69, 0.72, 0.70, 1.0)
				roughness = 0.28
				uv_offset=Vector2(-82.,0.)
			else:
				continue

		if mat is ShaderMaterial and mat.has_meta("rt_authored_albedo") and mat.has_meta("rt_authored_detail"):
			var at:Texture2D=mat.get_meta("rt_authored_albedo");var nt:Texture2D=mat.get_meta("rt_authored_detail")
			for texture in [at,nt]:
				var tid=texture.get_rid().get_id()
				if not _known_texture_ids.has(tid):
					var data=_extract_texture_bytes(texture)
					if not data.is_empty():_known_texture_ids[tid]=true;new_textures.append({"tex_id":tid,"bytes":data})
			if _known_texture_ids.has(at.get_rid().get_id()) and _known_texture_ids.has(nt.get_rid().get_id()):
				tex_id=at.get_rid().get_id();wear_id=nt.get_rid().get_id();diag0.z=1.;diag0.y=float(mat.get_meta("rt_authored_strength",.25))
				uv_scale=Vector2.ONE*float(mat.get_meta("rt_authored_scale",1.))
		if mat!=null and bool(mat.get_meta("rt_gas_diagnostic",false)):
			ior=1.006;roughness=1.
		if mat!=null and mat.has_meta("rt_crystal_ior"):
			ior=float(mat.get_meta("rt_crystal_ior"));roughness=maxf(.075,roughness)
		if mat!=null and (bool(mat.get_meta("rt_bubble",false)) or bool(mat.get_meta("rt_bubble_dome",false))):
			ior=1.002 if bool(mat.get_meta("rt_bubble",false)) else 1.003
			diag0.x=clampf(float(mat.get_meta("rt_bubble_ior",1.333)),1.01,2.5)
			albedo=Color(1.,1.,1.,.02) if bool(mat.get_meta("rt_bubble_dome",false)) else Color(.99,1.,1.,.02)
		if mat!=null and tex_id<0 and ior<=0. and mat.has_meta("rt_finish"):
			uv_offset=Vector2(-83. if str(mat.get_meta("rt_finish"))=="brushed" else -84.,0.)
		if mat is BaseMaterial3D and (bool(mat.get_meta("rt_worn_hotplate",false)) or bool(mat.get_meta("rt_authored_triplanar",false))) and mat.normal_texture!=null:
			var wear:Texture2D=mat.normal_texture
			var wid=wear.get_rid().get_id()
			if not _known_texture_ids.has(wid):
				var data=_extract_texture_bytes(wear)
				if not data.is_empty():
					_known_texture_ids[wid]=true;new_textures.append({"tex_id":wid,"bytes":data})
			if _known_texture_ids.has(wid):
				wear_id=wid;uv_offset=Vector2(-89.,0.);diag0.y=mat.normal_scale
		if mat!=null and bool(mat.get_meta("rt_bench",false)):
			uv_offset=Vector2(-81.,0.)
		if mat!=null and mat.has_meta("rt_solid_surface"):
			uv_offset=Vector2(-94.,0.)
			diag0=Vector4(float(mat.get_meta("rt_solid_surface",6)),float(mat.get_meta("rt_solid_wetness",0.)),0.,0.)
		if mat!=null and bool(mat.get_meta("rt_foam",false)):
			uv_offset=Vector2(-93.,0.)
			diag0=Vector4(float(mat.get_meta("rt_foam_cell",.043)),float(mat.get_meta("rt_foam_wet",.16)),float(mat.get_meta("rt_foam_clock",0.)),float(mat.get_meta("rt_foam_clear",0.)))
			diag1.x=float(mat.get_meta("rt_foam_ior",1.333))
			var procedural:Vector3=mat.get_meta("rt_foam_procedural",Vector3.ZERO)
			diag1.y=procedural.x;diag1.z=procedural.y;diag1.w=procedural.z
			diag2=mat.get_meta("rt_foam_impact",Vector4.ZERO)
			var foam_xform:Vector3=mat.get_meta("rt_foam_transform",Vector3(1.,1.,0.))
			diag3.x=foam_xform.x;diag3.y=foam_xform.y;diag3.z=foam_xform.z
		if mat!=null and bool(mat.get_meta("rt_rubber",false)) and not bool(mat.get_meta("rt_authored_triplanar",false)):
			uv_offset=Vector2(-91.,0.)
		albedo *= extra_tint

		frame_instances.append({
			"key": surf_key,
			"transform": xform,
			"albedo": albedo,
			"roughness": roughness,
			"metallic": metallic,
			"emission": emission,
			"emission_energy": emission_energy,
			"ior": ior,
			"tex_id": tex_id,"wear_id":wear_id,
			"uv_scale": uv_scale,
			"uv_offset": uv_offset,
			"wet_extent":wet_extent,
			"wet_axis":wet_axis,
			"diag0":diag0,"diag1":diag1,"diag2":diag2,"diag3":diag3,
		})


static func rt_float(sm:ShaderMaterial,key:String,fallback:float)->float:
	var value:Variant=sm.get_shader_parameter(key)
	return float(value) if value is float or value is int else fallback


func _sync_scene_from_main_thread() -> void:
	if _mutex == null:
		_mutex = Mutex.new()

	_mutex.lock()
	_sync_queued = false
	var needs_more := _editor_needs_more_samples
	_mutex.unlock()

	if Engine.is_editor_hint() and editor_auto_converge and temporal_accumulation and needs_more:
		if Engine.has_singleton("EditorInterface"):
			var ei := Engine.get_singleton("EditorInterface")
			for vp_idx in range(4):
				var vp: Variant = ei.call("get_editor_viewport_3d", vp_idx)
				if vp is SubViewport:
					var sv := vp as SubViewport
					var parent := sv.get_parent()
					if parent is Control and (parent as Control).is_visible_in_tree():
						if sv.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
							sv.render_target_update_mode = SubViewport.UPDATE_ONCE

	var root := _get_active_scene_root()
	if root == null:
		return
	var t_sync := Time.get_ticks_usec()

	var new_surfaces: Array[Dictionary] = []
	var new_textures: Array[Dictionary] = []
	var frame_instances: Array[Dictionary] = []
	var frame_lights: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	var env_sky: Dictionary = {}

	var bubble := _bubble_sphere(root)  # xyz = centre, w = radius (w <= 0: no bubble)
	var centre := Vector3(bubble.x, bubble.y, bubble.z)

	# With a bubble, the last full scan (gathered wider by bubble_rescan_distance) is
	# reused; once the centre has moved that far (or bubble_rescan_seconds passed) a
	# new scan runs in slices of at most bubble_scan_budget_ms per frame and replaces
	# it when done. Lights and `rt_dynamic` nodes are re-read every frame. Without a
	# bubble, on the first frame, or after a jump of 2x the rescan distance, the scan
	# runs in one go.
	var moved := centre.distance_to(_scan_centre)
	if bubble.w <= 0.0 or not _scan_valid or moved > bubble_rescan_distance * 2.0:
		_scan_job = _scan_begin(root, bubble)
		_scan_step(_scan_job, -1)
		_scan_commit(_scan_job)
		_scan_job = {}
	else:
		var due := (moved > bubble_rescan_distance
				or Time.get_ticks_msec() - _scan_msec >= int(bubble_rescan_seconds * 1000.0))
		if _scan_job.is_empty() and due:
			_scan_job = _scan_begin(root, bubble)
		if not _scan_job.is_empty() and _scan_step(_scan_job, int(bubble_scan_budget_ms * 1000.0)):
			_scan_commit(_scan_job)
			_scan_job = {}

	for ln in _scan_lights:
		if is_instance_valid(ln) and ln.is_visible_in_tree():
			var ld := _light_entry(ln, bubble)
			if not ld.is_empty():
				frame_lights.append(ld)
	if _scan_dynamic.is_empty():
		frame_instances = _scan_static  # the same array: the render thread skips the TLAS rebuild
	else:
		frame_instances = _scan_static.duplicate()
		for dn in _scan_dynamic:
			if is_instance_valid(dn) and dn.is_visible_in_tree():
				_gather_geometry(dn, bubble, new_surfaces, new_textures, frame_instances, seen_keys)
	# Read the tiny authoritative descriptor list on the main thread, not
	# Godot nodes from the render thread. No per-frame BVH geometry changes.
	var aerosol_candidates=[]
	if root.is_inside_tree():
		for source in root.get_tree().get_nodes_in_group("lab_aerosol_source"):
			if not is_instance_valid(source) or not source.has_method("rt_descriptor"):continue
			if source!=root and not root.is_ancestor_of(source):continue
			var descriptor:PackedFloat32Array=source.rt_descriptor()
			if descriptor.size()==20:aerosol_candidates.append(descriptor)
	aerosol_candidates.sort_custom(func(a,b):return a[3]>b[3])
	var frame_aerosols=PackedFloat32Array()
	for j in mini(MAX_LOCAL_AEROSOLS,aerosol_candidates.size()):frame_aerosols.append_array(aerosol_candidates[j])
	_mutex.lock()
	if not new_surfaces.is_empty():
		_pending_new_surfaces.append_array(new_surfaces)
	if not new_textures.is_empty():
		_pending_new_textures.append_array(new_textures)
	_latest_instances = frame_instances
	_latest_lights = frame_lights
	_latest_aerosols=frame_aerosols
	_latest_env_sky = _scan_env
	_latest_bubble = bubble
	_mutex.unlock()
	stats["sync_ms"] = float(Time.get_ticks_usec() - t_sync) / 1000.0
	stats["cached_room_meshes"]=_room_instance_cache.size()


## A scan of the scene tree that can run in slices (see _scan_step).
func _scan_begin(root: Node, bubble: Vector4) -> Dictionary:
	var scan_bubble := bubble
	if bubble.w > 0.0:
		scan_bubble.w += bubble_rescan_distance  # a little wider, so nothing pops in before the next scan
	var stack: Array[Node] = [root]
	var static_instances: Array[Dictionary] = []
	var dynamic_nodes: Array[Node] = []
	var light_nodes: Array[Node3D] = []
	var new_surfaces: Array[Dictionary] = []
	var new_textures: Array[Dictionary] = []
	return {
		"stack": stack, "bubble": bubble, "scan_bubble": scan_bubble,
		"centre": Vector3(bubble.x, bubble.y, bubble.z),
		"static": static_instances, "dynamic": dynamic_nodes, "lights": light_nodes,
		"env": {}, "seen": {}, "new_surfaces": new_surfaces, "new_textures": new_textures,
	}


## Walks the scan's nodes until done (true) or `budget_usec` is spent (< 0: no limit).
func _scan_step(job: Dictionary, budget_usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	var stack: Array[Node] = job["stack"]
	var env_sky: Dictionary = job["env"]
	var n := 0
	while not stack.is_empty():
		n += 1
		if budget_usec >= 0 and (n & 15) == 0 and Time.get_ticks_usec() - t0 > budget_usec:
			return false
		var node: Node = stack.pop_back()
		if not is_instance_valid(node) or (node is Node3D and not node.visible):
			continue
		for child in node.get_children():
			stack.append(child)

		if env_sky.is_empty() and node is WorldEnvironment:
			var we := node as WorldEnvironment
			if we.environment != null:
				var env := we.environment
				env_sky["ambient"] = _godot_ambient(env)
				if env.background_mode == Environment.BG_COLOR:
					env_sky.merge({ "top": env.background_color, "horizon": env.background_color, "ground": env.background_color }, true)
				elif env.background_mode == Environment.BG_SKY and env.sky != null:
					var sky_mat := env.sky.sky_material
					if sky_mat is ProceduralSkyMaterial:
						var psm := sky_mat as ProceduralSkyMaterial
						env_sky.merge({
							"top": psm.sky_top_color,
							"horizon": psm.sky_horizon_color,
							"ground": psm.ground_bottom_color.lerp(psm.ground_horizon_color, 0.5),
						}, true)
					elif sky_mat is PhysicalSkyMaterial:
						var phsm := sky_mat as PhysicalSkyMaterial
						env_sky.merge({
							"top": phsm.rayleigh_color,
							"horizon": phsm.rayleigh_color.lerp(Color(0.85, 0.90, 0.96), 0.65),
							"ground": phsm.ground_color,
						}, true)
		elif node is Light3D:
			job["lights"].append(node)
		elif node is MeshInstance3D or node is MultiMeshInstance3D or node is CSGShape3D:
			if node.is_in_group(&"rt_dynamic"):
				job["dynamic"].append(node)
			elif node is MeshInstance3D and node.is_in_group(&"rt_room_static_cache") and (job["scan_bubble"] as Vector4).w<=0.:
				_gather_cached_room(node,job)
			else:
				_gather_geometry(node, job["scan_bubble"], job["new_surfaces"], job["new_textures"], job["static"], job["seen"])
	return true

func _gather_cached_room(node:MeshInstance3D,job:Dictionary):
	var id=node.get_instance_id();var cached:Dictionary=_room_instance_cache.get(id,{})
	var valid=not cached.is_empty() and cached.mesh==node.mesh and cached.material==node.material_override and cached.transform==node.global_transform
	if valid:
		for key in cached.keys_seen:
			if not _known_surface_keys.has(key):valid=false;break
	if not valid:
		var instances:Array[Dictionary]=[];var keys_seen:Dictionary={}
		_gather_geometry(node,Vector4.ZERO,job["new_surfaces"],job["new_textures"],instances,keys_seen)
		cached={"mesh":node.mesh,"material":node.material_override,"transform":node.global_transform,"instances":instances,"keys_seen":keys_seen}
		_room_instance_cache[id]=cached
	job["static"].append_array(cached.instances)
	for key in cached.keys_seen:
		job["seen"][key]=true
		_known_surface_keys[key]=0


## Makes a finished scan the current one.
func _scan_commit(job: Dictionary) -> void:
	var bubble: Vector4 = job["bubble"]
	_scan_valid = bubble.w > 0.0
	_scan_centre = job["centre"]
	_scan_msec = Time.get_ticks_msec()
	_scan_static = job["static"]
	_scan_dynamic = job["dynamic"]
	_scan_lights = job["lights"]
	_scan_env = job["env"]
	var seen_keys: Dictionary = job["seen"]
	var removed_keys: Array[String] = []
	for k in _known_surface_keys.keys():
		if not seen_keys.has(k):
			var missing_count: int = int(_known_surface_keys[k]) + 1
			if missing_count > 180:
				_known_surface_keys.erase(k)
				removed_keys.append(str(k))
			else:
				_known_surface_keys[k] = missing_count
	_mutex.lock()
	var ns: Array[Dictionary] = job["new_surfaces"]
	var nt: Array[Dictionary] = job["new_textures"]
	if not ns.is_empty():
		_pending_new_surfaces.append_array(ns)
	if not nt.is_empty():
		_pending_new_textures.append_array(nt)
	if not removed_keys.is_empty():
		_pending_removed_keys.append_array(removed_keys)
	_mutex.unlock()

func _extract_surface_arrays(mesh: Mesh, surface_idx: int) -> Dictionary:
	var arrays := mesh.surface_get_arrays(surface_idx)
	if arrays.is_empty():
		return {}

	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.size() < 3:
		return {}

	var indices: PackedInt32Array
	if arrays[Mesh.ARRAY_INDEX] != null and (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() >= 3:
		indices = arrays[Mesh.ARRAY_INDEX]
	else:
		indices = PackedInt32Array()
		indices.resize(verts.size())
		for i in range(verts.size()):
			indices[i] = i

	var normals: PackedVector3Array
	if arrays[Mesh.ARRAY_NORMAL] != null and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == verts.size():
		normals = arrays[Mesh.ARRAY_NORMAL]
	else:
		normals = PackedVector3Array()
		normals.resize(verts.size())
		normals.fill(Vector3.UP)
		for t in range(0, indices.size() - 2, 3):
			var i0 := indices[t]
			var i1 := indices[t + 1]
			var i2 := indices[t + 2]
			var face_n := (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0])
			if face_n.length_squared() > 0.0:
				face_n = face_n.normalized()
				normals[i0] = face_n
				normals[i1] = face_n
				normals[i2] = face_n

	var uvs: PackedVector2Array
	if arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == verts.size():
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	else:
		uvs = PackedVector2Array()
		uvs.resize(verts.size())

	return {
		"verts": verts,
		"normals": normals,
		"uvs": uvs,
		"indices": indices,
	}


# ==============================================================================
# RENDER THREAD: build BLAS / mega-SSBO / Textures / TLAS / Lights e dispatch
# ==============================================================================
func _free_blas_entry(entry: Dictionary) -> void:
	for r_key in ["blas", "vb", "ib"]:
		var r: RID = entry.get(r_key, RID())
		if r.is_valid():
			rd.free_rid(r)


func _build_blas_for_surface(surf: Dictionary) -> void:
	var key: String = surf["key"]
	var verts: PackedVector3Array = surf["verts"]
	var normals: PackedVector3Array = surf["normals"]
	var uvs: PackedVector2Array = surf["uvs"]
	var indices: PackedInt32Array = surf["indices"]

	if _blas_cache.has(key):
		_free_blas_entry(_blas_cache[key])

	var vert_floats := PackedFloat32Array()
	vert_floats.resize(verts.size() * 3)
	for i in range(verts.size()):
		var v := verts[i]
		vert_floats[i * 3 + 0] = v.x
		vert_floats[i * 3 + 1] = v.y
		vert_floats[i * 3 + 2] = v.z

	var vert_bytes := vert_floats.to_byte_array()
	var idx_bytes := indices.to_byte_array()
	var buf_flags := (
		RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT
		| RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
	)

	var vb := rd.vertex_buffer_create(vert_bytes.size(), vert_bytes, buf_flags)
	var ib := rd.index_buffer_create(indices.size(), RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, idx_bytes, false, buf_flags)

	var geom := RDAccelerationStructureGeometry.new()
	geom.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	geom.vertex_buffer = vb
	geom.vertex_stride = 12
	geom.vertex_count = verts.size()
	geom.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	geom.index_buffer = ib
	geom.index_count = indices.size()

	var new_blas := rd.blas_create([geom], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	var err := rd.blas_build(new_blas)
	if err != OK:
		# Skip this surface (it won't be ray traced) instead of using a broken BLAS.
		push_error("RayTracingCompositorEffect: BLAS build failed (error %d); skipping a surface." % err)
		for r: RID in [new_blas, vb, ib]:
			if r.is_valid():
				rd.free_rid(r)
		return

	var vtx_attr_floats := PackedFloat32Array()
	vtx_attr_floats.resize(verts.size() * 8)
	for i in range(verts.size()):
		var n := normals[i]
		var uv := uvs[i]
		var b := i * 8
		vtx_attr_floats[b + 0] = n.x
		vtx_attr_floats[b + 1] = n.y
		vtx_attr_floats[b + 2] = n.z
		vtx_attr_floats[b + 3] = verts[i].x
		vtx_attr_floats[b + 4] = uv.x
		vtx_attr_floats[b + 5] = uv.y
		vtx_attr_floats[b + 6] = verts[i].y
		vtx_attr_floats[b + 7] = verts[i].z

	_blas_cache[key] = {
		"blas": new_blas,
		"vb": vb,
		"ib": ib,
		"vertices": vtx_attr_floats,
		"indices": indices,
		"first_vertex": 0,
		"first_index": 0,
	}


func _rebuild_mega_buffers() -> void:
	_cpu_mega_vertices.clear()
	_cpu_mega_indices.clear()

	for key in _blas_cache.keys():
		var entry: Dictionary = _blas_cache[key]
		@warning_ignore("integer_division")
		entry["first_vertex"] = _cpu_mega_vertices.size() / 8
		entry["first_index"] = _cpu_mega_indices.size()
		_cpu_mega_vertices.append_array(entry["vertices"])
		_cpu_mega_indices.append_array(entry["indices"])

	_invalidate_uniform_sets()

	if mega_vertices_ssbo.is_valid():
		rd.free_rid(mega_vertices_ssbo)
	if mega_indices_ssbo.is_valid():
		rd.free_rid(mega_indices_ssbo)

	var v_bytes := _cpu_mega_vertices.to_byte_array()
	if v_bytes.is_empty():
		v_bytes.resize(32)
	mega_vertices_ssbo = rd.storage_buffer_create(v_bytes.size(), v_bytes)

	var i_bytes := _cpu_mega_indices.to_byte_array()
	if i_bytes.is_empty():
		i_bytes.resize(16)
	mega_indices_ssbo = rd.storage_buffer_create(i_bytes.size(), i_bytes)


func _upload_texture_array() -> void:
	_invalidate_uniform_sets()

	if albedo_tex_array.is_valid() and rd.texture_is_valid(albedo_tex_array):
		rd.free_rid(albedo_tex_array)

	var fmt := RDTextureFormat.new()
	fmt.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	fmt.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT

	var layers_data: Array[PackedByteArray] = []
	if _texture_layers.is_empty():
		fmt.width = 4
		fmt.height = 4
		fmt.array_layers = 1
		var white := PackedByteArray()
		white.resize(4 * 4 * 4)
		white.fill(255)
		layers_data.append(white)
	else:
		fmt.width = TEX_ARRAY_SIZE
		fmt.height = TEX_ARRAY_SIZE
		fmt.array_layers = _texture_layers.size()
		layers_data = _texture_layers.duplicate()

	albedo_tex_array = rd.texture_create(fmt, RDTextureView.new(), layers_data)


func _create_storage_tex(size: Vector2i, format: RenderingDevice.DataFormat) -> RID:
	var fmt := RDTextureFormat.new()
	fmt.width = size.x
	fmt.height = size.y
	fmt.format = format
	fmt.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT)
	return rd.texture_create(fmt, RDTextureView.new())


func _render_callback(p_effect_callback_type: int, p_render_data: RenderData) -> void:
	if not render_in_editor and Engine.is_editor_hint():
		return
	if p_effect_callback_type != effect_callback_type:
		return

	if _active_schema_version != SCRIPT_SCHEMA_VERSION or not _init_attempted or rd == null or (rt_supported and (not shader.is_valid() or not denoise_shader.is_valid())):
		_initialize_rt()

	if not rt_supported or not raytracing_pipeline.is_valid() or not denoise_pipeline.is_valid():
		return
	_read_gpu_timestamps()

	if _mutex == null:
		_mutex = Mutex.new()

	_mutex.lock()
	if not _sync_queued:
		_sync_queued = true
		Callable(self, "_sync_scene_from_main_thread").call_deferred()
	var new_surfaces := _pending_new_surfaces.duplicate()
	_pending_new_surfaces.clear()
	var new_textures := _pending_new_textures.duplicate()
	_pending_new_textures.clear()
	var removed_keys := _pending_removed_keys.duplicate()
	_pending_removed_keys.clear()
	var frame_instances := _latest_instances
	var frame_lights := _latest_lights
	var frame_aerosols:PackedFloat32Array=_latest_aerosols
	var frame_env_sky: Dictionary = _latest_env_sky
	var frame_bubble: Vector4 = _latest_bubble
	_mutex.unlock()

	var mega_dirty := false
	for r_key in removed_keys:
		if _blas_cache.has(r_key):
			_free_blas_entry(_blas_cache[r_key])
			_blas_cache.erase(r_key)
			mega_dirty = true

	if not new_surfaces.is_empty():
		for surf in new_surfaces:
			_build_blas_for_surface(surf)
		mega_dirty = true

	if mega_dirty:
		# A BLAS RID can change without altering the packed instance bytes.
		# Invalidate TLAS reuse explicitly before tracing; otherwise a stale
		# acceleration structure can survive an equal-byte material/geometry pack.
		_tlas_built_generation = -1
		_rebuild_mega_buffers()

	if not new_textures.is_empty():
		for t_info in new_textures:
			var tid: int = t_info["tex_id"]
			var bytes: PackedByteArray = t_info["bytes"]
			if _tex_id_to_layer.has(tid):
				var layer_idx: int = _tex_id_to_layer[tid]
				_texture_layers[layer_idx] = bytes
			else:
				_tex_id_to_layer[tid] = _texture_layers.size()
				_texture_layers.append(bytes)
		_upload_texture_array()

	if frame_instances.is_empty():
		return
	var t_render := Time.get_ticks_usec()

	var render_scene_buffers: RenderSceneBuffersRD = p_render_data.get_render_scene_buffers()
	var render_scene_data: RenderSceneDataRD = p_render_data.get_render_scene_data()
	if not render_scene_buffers or not render_scene_data:
		return

	var size: Vector2i = render_scene_buffers.get_internal_size()
	if size.x <= 0 or size.y <= 0:
		return

	# The bubble hands over the very same array while its scan is reused (and nothing
	# dynamic moved): the TLAS is still valid, so skip packing and rebuilding it.
	var scene_changed := false
	var reuse_tlas: bool = (is_same(frame_instances, _tlas_source) and not mega_dirty
			and new_textures.is_empty() and _tlas_built_generation == _tlas_generation and tlas.is_valid())
	if not reuse_tlas:
		# Only the instance list changed (a bubble rescan, no moving objects): pack the
		# new list over several frames and keep tracing the old TLAS meanwhile.
		var can_slice: bool = (rt_radius > 0.0 and _scan_dynamic.is_empty() and not mega_dirty
				and new_textures.is_empty() and tlas.is_valid() and _tlas_built_generation == _tlas_generation)
		if not can_slice or _pack_job.is_empty() or not is_same(_pack_job["source"], frame_instances):
			_pack_job = _pack_begin(frame_instances, sbt_range)
		var done := _pack_step(_pack_job, int(bubble_scan_budget_ms * 1000.0) if can_slice else -1)
		if done:
			if _pack_job["entries"].is_empty():
				_pack_job = {}
				return
			if _pack_commit(_pack_job) or mega_dirty or not new_textures.is_empty():
				scene_changed = true
			_pack_job = {}
	stats["render_cpu_ms"] = float(Time.get_ticks_usec() - t_render) / 1000.0

	var active_lights := frame_lights
	if active_lights.is_empty():
		var fb_dir := fallback_light_direction.normalized() if fallback_light_direction.length_squared() > 0.0 else Vector3(0.0, -1.0, 0.0)
		active_lights = [{
			"type": 0,
			"pos_or_dir": fb_dir,
			"spot_dir": Vector3.ZERO,
			"range": 10000.0,
			"color": fallback_light_color,
			"energy": fallback_light_energy,
			"attenuation": 1.0,
			"spot_cos": 0.0,
			"spot_atten": 1.0,
		}]

	if hybrid_mode and active_lights.size() > hybrid_max_lights:
		active_lights = _strongest_lights(active_lights, cam_pos_for_lights(p_render_data), hybrid_max_lights)
	var n_directional := 0
	if hybrid_mode:
		# Directional lights first: the shader always visits them, the rest by grid cell.
		var dirs: Array[Dictionary] = []
		var others: Array[Dictionary] = []
		for l: Dictionary in active_lights:
			(dirs if int(l["type"]) == 0 else others).append(l)
		n_directional = dirs.size()
		active_lights = dirs + others
		_update_light_grid(active_lights, n_directional, cam_pos_for_lights(p_render_data))
	_ensure_light_capacity(active_lights.size())
	var light_floats := PackedFloat32Array()
	light_floats.resize(active_lights.size() * 16)
	for li in range(active_lights.size()):
		var l: Dictionary = active_lights[li]
		var p_or_d: Vector3 = l["pos_or_dir"]
		var s_dir: Vector3 = l["spot_dir"]
		var col: Color = l["color"]
		var base := li * 16
		light_floats[base + 0] = p_or_d.x
		light_floats[base + 1] = p_or_d.y
		light_floats[base + 2] = p_or_d.z
		light_floats[base + 3] = float(l["type"])

		light_floats[base + 4] = s_dir.x
		light_floats[base + 5] = s_dir.y
		light_floats[base + 6] = s_dir.z
		light_floats[base + 7] = float(l["range"])

		light_floats[base + 8] = col.r
		light_floats[base + 9] = col.g
		light_floats[base + 10] = col.b
		light_floats[base + 11] = float(l["energy"])

		light_floats[base + 12] = float(l["attenuation"])
		light_floats[base + 13] = float(l["spot_cos"])
		light_floats[base + 14] = float(l["spot_atten"])
		# 0 = Godot keeps this light's raster shadow; else ray traced, 1 + its size.
		light_floats[base + 15] = (1.0 + float(l.get("size", 0.0))) if l.get("rt_shadow", false) else -float(l.get("size", 0.0))

	var light_bytes := light_floats.to_byte_array()
	if light_bytes != _prev_light_bytes:
		scene_changed = true
		_prev_light_bytes = light_bytes

	if scene_changed:
		_reset_all_accumulations()

	rd.buffer_update(lights_ssbo, 0, light_bytes.size(), light_bytes)

	var use_env_sky := sync_world_environment and frame_env_sky.has("top")
	# Hybrid mode's ambient term: flat colour, or the sky gradient times an energy.
	var amb: Vector4 = frame_env_sky.get("ambient", Vector4(0.0, 0.0, 0.0, 1.0))
	var hybrid_amb := Color(amb.x, amb.y, amb.z)
	var hybrid_amb_sky: float = amb.w
	var active_top: Color = frame_env_sky.get("top", sky_color) if use_env_sky else sky_color
	var active_horizon: Color = frame_env_sky.get("horizon", sky_horizon_color) if use_env_sky else sky_horizon_color
	var active_ground: Color = frame_env_sky.get("ground", sky_ground_color) if use_env_sky else sky_ground_color

	var quality_flags := (
		(1 if glossy_reflections else 0)
		| (2 if frosted_glass else 0)
		| (4 if global_illumination else 0)
		| (clampi(samples_per_frame, 1, 8) << 3)
		| (clampi(hybrid_light_samples, 0, 15) << 7)
		| (2048 if live_stable_sampling else 0)
		| (4096 if live_shadow_samples>=2 else 0)
	)
	var params_sig: Array = [
		debug_mode,
		max_reflection_bounces,
		ambient_strength,
		shadow_reflection_dampening,
		active_top,
		active_horizon,
		active_ground,
		default_glass_ior,
		temporal_accumulation,
		soft_shadow_radius,
		quality_flags,
		gi_intensity,
		hash(frame_aerosols),
	]

	var cam_tr: Transform3D = render_scene_data.get_cam_transform()
	var view_count: int = render_scene_buffers.get_view_count()
	var any_needs_more := false

	@warning_ignore("integer_division")
	var wg_x := (size.x + 7) / 8
	@warning_ignore("integer_division")
	var wg_y := (size.y + 7) / 8

	for view in range(view_count):
		var color_image: RID = render_scene_buffers.get_color_layer(view)
		if not color_image.is_valid() or not rd.texture_is_valid(color_image):
			continue

		var proj: Projection = render_scene_data.get_view_projection(view)
		var hybrid_rids := _hybrid_buffers(render_scene_buffers, view)
		if hybrid_mode and (hybrid_rids[0] == hybrid_dummy_tex or hybrid_rids[1] == hybrid_dummy_tex):
			# Without Godot's depth and normal buffers hybrid mode can't work; leave the
			# frame alone rather than replacing it with the full ray traced image.
			if not _hybrid_warned:
				_hybrid_warned = true
				push_warning("RayTracingCompositorEffect: hybrid mode needs the Forward+ renderer's depth and normal buffers; skipping.")
			continue
		var hybrid_on: bool = hybrid_mode
		var raster_fallback: bool = rt_radius > 0.0 and hybrid_rids[0] != hybrid_dummy_tex
		var state := _get_or_create_view_state(color_image, size, hybrid_rids)
		var uniform_set: RID = state.get("set", RID())
		if not uniform_set.is_valid():
			continue

		var sample_count_param := 0.0
		var curr_sample := 0
		# Last frame's camera, for hybrid reprojection.
		var prev_cam: Transform3D = state.get("prev_cam", Transform3D())
		var prev_proj: Projection = state.get("prev_proj", Projection())
		var prev_vp: Projection = prev_proj * Projection(prev_cam.affine_inverse())
		var prev_cam_pos: Vector3 = prev_cam.origin
		var history_ok: bool = (hybrid_on and hybrid_temporal and state.has("prev_cam")
				and state.get("prev_params", []) == params_sig and bool(state.get("history_filled", false)))
		if temporal_accumulation:
			var cam_moved: bool = not cam_tr.is_equal_approx(prev_cam) or proj != prev_proj
			var params_changed: bool = (state.get("prev_params", []) != params_sig)
			if live_stable_sampling or cam_moved or params_changed or scene_changed:
				state["sample_count"] = 1
			else:
				state["sample_count"] = mini(int(state.get("sample_count", 0)) + 1, max_accumulated_samples + 1)
			state["prev_cam"] = cam_tr
			state["prev_proj"] = proj
			state["prev_params"] = params_sig
			curr_sample = int(state["sample_count"])
			sample_count_param = float(curr_sample)
			if curr_sample <= max_accumulated_samples:
				any_needs_more = true
		else:
			state["sample_count"] = 0

		# Hybrid filter: full while moving, fading out as a still image converges.
		var filter_blend := 0.0
		if hybrid_on and hybrid_filter_strength > 0.0 and (debug_mode == DebugMode.FULL_RAYTRACED or debug_mode == DebugMode.HYBRID_LIGHT_RATIO):
			var fade_t := clampf(float(curr_sample - 1) / 47.0, 0.0, 1.0) if temporal_accumulation else 0.0
			filter_blend = hybrid_filter_strength * (1.0 - fade_t)
			if curr_sample > max_accumulated_samples:
				filter_blend = 0.0
		var ubo_data := PackedFloat32Array([
			cam_tr.basis.x.x, cam_tr.basis.x.y, cam_tr.basis.x.z, 0.0,
			cam_tr.basis.y.x, cam_tr.basis.y.y, cam_tr.basis.y.z, 0.0,
			cam_tr.basis.z.x, cam_tr.basis.z.y, cam_tr.basis.z.z, 0.0,
			cam_tr.origin.x,  cam_tr.origin.y,  cam_tr.origin.z,  1.0,
			proj.x.x, proj.y.y, proj.z.x, proj.z.y,
			active_top.r, active_top.g, active_top.b, float(max_reflection_bounces),
			active_horizon.r, active_horizon.g, active_horizon.b, ambient_strength,
			active_ground.r, active_ground.g, active_ground.b, gi_intensity,
			float(active_lights.size()), float(debug_mode), shadow_reflection_dampening, float(_frame_index),
			sample_count_param, float(max_accumulated_samples), soft_shadow_radius, float(quality_flags),
			proj.z.z, proj.w.z, 1.0 if hybrid_on else 0.0, 1.0 if raster_fallback else 0.0,
			hybrid_amb.r, hybrid_amb.g, hybrid_amb.b, hybrid_amb_sky,
			_light_grid_params.x, _light_grid_params.y, _light_grid_params.z, _light_grid_params.w,
			float(n_directional), 1.0 if filter_blend > 0.005 else 0.0, 1.0 if hybrid_interleave else 0.0, 0.0,
		])
		for col in [prev_vp.x, prev_vp.y, prev_vp.z, prev_vp.w]:
			ubo_data.append_array([col.x, col.y, col.z, col.w])
		ubo_data.append_array([prev_cam_pos.x, prev_cam_pos.y, prev_cam_pos.z, 1.0 if history_ok else 0.0])
		var cur_vp: Projection = proj * Projection(cam_tr.affine_inverse())
		for col in [cur_vp.x, cur_vp.y, cur_vp.z, cur_vp.w]:
			ubo_data.append_array([col.x, col.y, col.z, col.w])
		ubo_data.append_array([hybrid_gi_strength if hybrid_on else 0.0, hybrid_gi_distance, 0.0, 0.0])
		ubo_data.append_array([frame_bubble.x, frame_bubble.y, frame_bubble.z, frame_bubble.w if raster_fallback else 0.0])
		ubo_data.append_array([minf(bubble_fade, frame_bubble.w), 0.0, 0.0, 0.0])
		ubo_data.append_array([float(frame_aerosols.size()/20),0.,0.,0.])
		ubo_data.append_array(frame_aerosols)
		ubo_data.resize(104+4+MAX_LOCAL_AEROSOLS*20) # 416 base bytes + count + fixed descriptors
		var ubo_bytes := ubo_data.to_byte_array()
		rd.buffer_update(params_ubo, 0, ubo_bytes.size(), ubo_bytes)
		_frame_index = (_frame_index + 1) % 65536

		if view == 0:
			rd.capture_timestamp("rt_effect_begin")
		if hybrid_on and hybrid_gi_strength > 0.0:
			_copy_color(state, color_image, wg_x, wg_y)
		var ray_list := rd.raytracing_list_begin()
		rd.raytracing_list_bind_raytracing_pipeline(ray_list, raytracing_pipeline)
		rd.raytracing_list_bind_uniform_set(ray_list, uniform_set, 0)
		rd.raytracing_list_trace_rays(ray_list, 0, sbt, size.x, size.y, 1)
		rd.raytracing_list_end()

		if hybrid_on:
			if hybrid_temporal and temporal_accumulation:
				rd.texture_copy(state["accum_rid"], state["history_rid"], Vector3.ZERO, Vector3.ZERO,
						Vector3(size.x, size.y, 1), 0, 0, 0, 0)
				state["history_filled"] = true
			if filter_blend > 0.005:
				_run_hybrid_filter(state, color_image, filter_blend, wg_x, wg_y)

		stats["accumulated_frames"] = curr_sample
		stats["internal_pixels"] = size.x * size.y
		var should_denoise := (
			denoiser_enabled
			and denoiser_strength > 0.001
			and temporal_accumulation
			and curr_sample <= max_accumulated_samples
			and debug_mode != DebugMode.NORMALS
			and debug_mode != DebugMode.ALBEDO
			and debug_mode < DebugMode.HYBRID_POSITION
			and not hybrid_on  # it filters the colour; hybrid's factor is filtered in its own pass
		)
		if should_denoise:
			var fade_samples := mini(max_accumulated_samples, 48)
			var fade_t := clampf(float(curr_sample - 1) / float(maxi(fade_samples - 1, 1)), 0.0, 1.0)
			var blend_amount := denoiser_strength if live_stable_sampling else denoiser_strength * (1.0 - fade_t)
			if blend_amount > 0.005:
				var d_set_0: RID = state.get("denoise_set_0", RID())
				var d_set_1: RID = state.get("denoise_set_1", RID())
				if d_set_0.is_valid() and d_set_1.is_valid():
					var pc := PackedByteArray()
					pc.resize(16)
					pc.encode_s32(0, 1)
					pc.encode_s32(4, 0)
					pc.encode_float(8, blend_amount)
					pc.encode_float(12, 0.06)

					var c_list := rd.compute_list_begin()
					rd.compute_list_bind_compute_pipeline(c_list, denoise_pipeline)
					rd.compute_list_bind_uniform_set(c_list, d_set_0, 0)
					rd.compute_list_set_push_constant(c_list, pc, pc.size())
					rd.compute_list_dispatch(c_list, wg_x, wg_y, 1)
					rd.compute_list_end()

					pc.encode_s32(0, 0)
					pc.encode_s32(4, 1)
					c_list = rd.compute_list_begin()
					rd.compute_list_bind_compute_pipeline(c_list, denoise_pipeline)
					rd.compute_list_bind_uniform_set(c_list, d_set_1, 0)
					rd.compute_list_set_push_constant(c_list, pc, pc.size())
					rd.compute_list_dispatch(c_list, wg_x, wg_y, 1)
					rd.compute_list_end()

	if view_count > 0:
		rd.capture_timestamp("rt_effect_end")

	_mutex.lock()
	_editor_needs_more_samples = any_needs_more
	if any_needs_more and Engine.is_editor_hint() and editor_auto_converge and not _sync_queued:
		_sync_queued = true
		Callable(self, "_sync_scene_from_main_thread").call_deferred()
	_mutex.unlock()


func _free_state_resources(entry: Dictionary) -> void:
	for s_key in ["set", "denoise_set_0", "denoise_set_1", "filter_set", "copy_set"]:
		var u: RID = entry.get(s_key, RID())
		if u.is_valid() and rd.uniform_set_is_valid(u):
			rd.free_rid(u)
		entry[s_key] = RID()
	for t_key in ["accum_rid", "gbuffer_rid", "denoise_temp_rid", "history_rid", "scene_rid"]:
		var t: RID = entry.get(t_key, RID())
		if t.is_valid() and rd.texture_is_valid(t):
			rd.free_rid(t)
		entry[t_key] = RID()


## GPU time of last frame's trace + denoise passes, from the timestamps captured
## around them (Godot exposes the previous frame's timestamps).
func _read_gpu_timestamps() -> void:
	var begin := -1
	var end := -1
	for i in rd.get_captured_timestamps_count():
		var n := rd.get_captured_timestamp_name(i)
		if n == "rt_effect_begin":
			begin = i
		elif n == "rt_effect_end":
			end = i
	if begin >= 0 and end > begin:
		stats["gpu_ms"] = float(rd.get_captured_timestamp_gpu_time(end) - rd.get_captured_timestamp_gpu_time(begin)) / 1000000.0


## Hybrid mode's light grid: LIGHT_GRID_DIM^2 cells on the XZ plane around the
## camera (covering the RT bubble, or 2x the largest light range), each listing the
## omni/spot lights whose range reaches it. If more than LIGHT_GRID_SLOTS lights reach
## a cell, the brightest ones there are kept (a warning is printed once).
var _grid_overflow_warned := false
func _update_light_grid(sorted_lights: Array, n_dir: int, cam: Vector3) -> void:
	if sorted_lights.size() - n_dir <= 0:
		_light_grid_params = Vector4.ZERO
		return
	var half := rt_radius
	if half <= 0.0:
		for i in range(n_dir, sorted_lights.size()):
			half = maxf(half, float(sorted_lights[i]["range"]) * 4.0)
		half = clampf(half, 32.0, 512.0)
	var cell := half * 2.0 / float(LIGHT_GRID_DIM)
	var ox := floorf((cam.x - half) / cell) * cell  # snapped so cells don't swim
	var oz := floorf((cam.z - half) / cell) * cell
	var per_cell: Array = []
	per_cell.resize(LIGHT_GRID_DIM * LIGHT_GRID_DIM)
	for i in range(n_dir, sorted_lights.size()):
		var l: Dictionary = sorted_lights[i]
		var p: Vector3 = l["pos_or_dir"]
		var r: float = l["range"]
		var x0 := clampi(int(floorf((p.x - r - ox) / cell)), 0, LIGHT_GRID_DIM - 1)
		var x1 := clampi(int(floorf((p.x + r - ox) / cell)), 0, LIGHT_GRID_DIM - 1)
		var z0 := clampi(int(floorf((p.z - r - oz) / cell)), 0, LIGHT_GRID_DIM - 1)
		var z1 := clampi(int(floorf((p.z + r - oz) / cell)), 0, LIGHT_GRID_DIM - 1)
		if p.x + r < ox or p.z + r < oz or p.x - r > ox + half * 2.0 or p.z - r > oz + half * 2.0:
			continue
		var bright := float(l["energy"]) * r * r
		for cz in range(z0, z1 + 1):
			for cx in range(x0, x1 + 1):
				var k := cz * LIGHT_GRID_DIM + cx
				if per_cell[k] == null:
					per_cell[k] = []
				per_cell[k].append([bright, i])
	var ints := PackedInt32Array()
	ints.resize(LIGHT_GRID_DIM * LIGHT_GRID_DIM * (LIGHT_GRID_SLOTS + 1))
	for k in per_cell.size():
		var list = per_cell[k]
		if list == null:
			continue
		if list.size() > LIGHT_GRID_SLOTS:
			list.sort_custom(func(a, b): return a[0] > b[0])
			if not _grid_overflow_warned:
				_grid_overflow_warned = true
				push_warning("RayTracing: more than %d lights reach one light-grid cell; the dimmest are skipped there." % LIGHT_GRID_SLOTS)
		var n := mini(list.size(), LIGHT_GRID_SLOTS)
		var base := k * (LIGHT_GRID_SLOTS + 1)
		ints[base] = n
		for j in n:
			ints[base + 1 + j] = list[j][1]
	var bytes := ints.to_byte_array()
	if bytes != _prev_grid_bytes:
		rd.buffer_update(light_grid_ssbo, 0, bytes.size(), bytes)
		_prev_grid_bytes = bytes
	_light_grid_params = Vector4(ox, oz, cell, float(LIGHT_GRID_DIM))


## TLAS packing that can run in slices: the GPU instance data (material, offsets) and
## the RD instance list for every frame instance whose BLAS exists.
func _pack_begin(source: Array, hit_range: int) -> Dictionary:
	var entries: Array[Dictionary] = []
	for item in source:
		if _blas_cache.has(item.get("key", "")):
			entries.append(item)
	var inst_bytes := PackedByteArray()
	inst_bytes.resize(entries.size() * 144)
	var sig := PackedFloat32Array()
	sig.resize(entries.size() * 12)
	var rd_instances: Array[RDAccelerationStructureInstance] = []
	return {"source": source, "entries": entries, "idx": 0, "bytes": inst_bytes, "sig": sig,
			"rd": rd_instances, "hit_range": hit_range}


func _pack_step(job: Dictionary, budget_usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	var entries: Array[Dictionary] = job["entries"]
	var inst_bytes: PackedByteArray = job["bytes"]
	var rd_instances: Array[RDAccelerationStructureInstance] = job["rd"]
	var sig: PackedFloat32Array = job["sig"]
	var idx: int = job["idx"]
	while idx < entries.size():
		if budget_usec >= 0 and (idx & 63) == 0 and Time.get_ticks_usec() - t0 > budget_usec:
			job["idx"] = idx
			job["bytes"] = inst_bytes
			job["sig"] = sig
			return false
		var item := entries[idx]
		var blas_info: Dictionary = _blas_cache[item["key"]]
		var rdi := RDAccelerationStructureInstance.new()
		rdi.blas = blas_info["blas"]
		rdi.hit_sbt_range = job["hit_range"]
		rdi.id = idx
		rdi.mask = 0xFF
		var xform: Transform3D = item["transform"]
		rdi.transform = xform
		rd_instances.append(rdi)
		var so := idx * 12
		sig[so] = xform.basis.x.x; sig[so + 1] = xform.basis.x.y; sig[so + 2] = xform.basis.x.z
		sig[so + 3] = xform.basis.y.x; sig[so + 4] = xform.basis.y.y; sig[so + 5] = xform.basis.y.z
		sig[so + 6] = xform.basis.z.x; sig[so + 7] = xform.basis.z.y; sig[so + 8] = xform.basis.z.z
		sig[so + 9] = xform.origin.x; sig[so + 10] = xform.origin.y; sig[so + 11] = xform.origin.z

		var off := idx * 144
		var albedo: Color = item.get("albedo", Color.WHITE)
		var emission: Color = item.get("emission", Color.BLACK)
		var uv_s: Vector2 = item.get("uv_scale", Vector2.ONE)
		var uv_o: Vector2 = item.get("uv_offset", Vector2.ZERO)
		inst_bytes.encode_float(off + 0, albedo.r)
		inst_bytes.encode_float(off + 4, albedo.g)
		inst_bytes.encode_float(off + 8, albedo.b)
		inst_bytes.encode_float(off + 12, albedo.a)
		inst_bytes.encode_float(off + 16, float(item.get("roughness", 0.5)))
		inst_bytes.encode_float(off + 20, float(item.get("metallic", 0.0)))
		inst_bytes.encode_float(off + 24, float(item.get("emission_energy", 0.0)))
		inst_bytes.encode_float(off + 28, float(_tex_id_to_layer.get(item.get("tex_id", -1), -1)))
		inst_bytes.encode_float(off + 32, emission.r)
		inst_bytes.encode_float(off + 36, emission.g)
		inst_bytes.encode_float(off + 40, emission.b)
		inst_bytes.encode_float(off + 44, float(item.get("ior", 0.0)))
		inst_bytes.encode_u32(off + 48, blas_info["first_index"])
		inst_bytes.encode_u32(off + 52, blas_info["first_vertex"])
		inst_bytes.encode_float(off + 56, float(item.get("wet_extent",2.0)))
		inst_bytes.encode_float(off + 60, float(item.get("wet_axis",1.0)))
		inst_bytes.encode_float(off + 64, uv_s.x)
		inst_bytes.encode_float(off + 68, uv_s.y)
		inst_bytes.encode_float(off + 72, uv_o.x)
		inst_bytes.encode_float(off + 76, uv_o.y)
		for j in 4:
			var diag:Vector4=item.get("diag%d"%j,Vector4.ZERO)
			if j==0 and (absf(uv_o.x+89.)<.1 or (diag.z>.5 and (absf(uv_o.x+81.)<.1 or absf(uv_o.x+82.)<.1))):diag.x=float(_tex_id_to_layer.get(item.get("wear_id",-1),-1))
			for k in 4:inst_bytes.encode_float(off+80+j*16+k*4,diag[k])
		idx += 1
	job["idx"] = idx
	job["bytes"] = inst_bytes
	job["sig"] = sig
	return true


## Uploads a finished pack and rebuilds the TLAS; false if it's identical to the last
## one (then nothing is rebuilt and accumulation goes on).
func _pack_commit(job: Dictionary) -> bool:
	var entries: Array[Dictionary] = job["entries"]
	var inst_bytes: PackedByteArray = job["bytes"]
	var combined := inst_bytes.duplicate()
	combined.append_array((job["sig"] as PackedFloat32Array).to_byte_array())
	_tlas_source = job["source"]
	if combined == _prev_inst_bytes and tlas.is_valid() and _tlas_built_generation == _tlas_generation:
		return false
	_prev_inst_bytes = combined
	_ensure_tlas_capacity(entries.size())
	rd.buffer_update(instances_ssbo, 0, inst_bytes.size(), inst_bytes)
	rd.tlas_build(tlas, job["rd"])
	stats["tlas_instances"] = entries.size()
	_tlas_built_generation = _tlas_generation
	return true


## Hybrid GI: Godot's colour -> state's scene texture, before the trace changes it.
func _copy_color(state: Dictionary, color_image: RID, wg_x: int, wg_y: int) -> void:
	var c_set: RID = state.get("copy_set", RID())
	if not c_set.is_valid() or not rd.uniform_set_is_valid(c_set) or state.get("copy_color", RID()) != color_image:
		var a := RDUniform.new()
		a.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		a.binding = 0
		a.add_id(color_image)
		var b := RDUniform.new()
		b.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		b.binding = 1
		b.add_id(state["scene_rid"])
		if c_set.is_valid() and rd.uniform_set_is_valid(c_set):
			rd.free_rid(c_set)
		c_set = rd.uniform_set_create([a, b], copy_shader, 0)
		state["copy_set"] = c_set
		state["copy_color"] = color_image
	var c_list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(c_list, copy_pipeline)
	rd.compute_list_bind_uniform_set(c_list, c_set, 0)
	rd.compute_list_dispatch(c_list, wg_x, wg_y, 1)
	rd.compute_list_end()


## Hybrid mode's two filter passes (x then y); the second multiplies the colour.
func _run_hybrid_filter(state: Dictionary, color_image: RID, blend: float, wg_x: int, wg_y: int) -> void:
	var f_set: RID = state.get("filter_set", RID())
	if not f_set.is_valid() or not rd.uniform_set_is_valid(f_set) or state.get("filter_color", RID()) != color_image:
		var us: Array[RDUniform] = []
		var rids := [state["accum_rid"], state["gbuffer_rid"], state["denoise_temp_rid"], color_image]
		for b in 4:
			var u := RDUniform.new()
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			u.binding = b
			u.add_id(rids[b])
			us.append(u)
		if f_set.is_valid() and rd.uniform_set_is_valid(f_set):
			rd.free_rid(f_set)
		f_set = rd.uniform_set_create(us, hybrid_filter_shader, 0)
		state["filter_set"] = f_set
		state["filter_color"] = color_image
	var pc := PackedByteArray()
	pc.resize(32)
	pc.encode_float(8, blend)
	pc.encode_s32(16, 1 if debug_mode == DebugMode.HYBRID_LIGHT_RATIO else 0)
	for pass_i in 2:
		pc.encode_s32(0, 1 if pass_i == 0 else 0)
		pc.encode_s32(4, 0 if pass_i == 0 else 1)
		pc.encode_s32(12, pass_i)
		var c_list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(c_list, hybrid_filter_pipeline)
		rd.compute_list_bind_uniform_set(c_list, f_set, 0)
		rd.compute_list_set_push_constant(c_list, pc, pc.size())
		rd.compute_list_dispatch(c_list, wg_x, wg_y, 1)
		rd.compute_list_end()


## The camera position for this frame (light culling).
static func cam_pos_for_lights(rd_data: RenderData) -> Vector3:
	var sd := rd_data.get_render_scene_data()
	return sd.get_cam_transform().origin if sd else Vector3.ZERO


## Keep the `count` lights that matter most near `at`: directional lights first, then
## omni/spot lights by energy over squared distance (within their range).
static func _strongest_lights(all: Array[Dictionary], at: Vector3, count: int) -> Array[Dictionary]:
	var scored: Array = []
	for l: Dictionary in all:
		var score := INF
		if int(l["type"]) != 0:
			var d := maxf((l["pos_or_dir"] as Vector3).distance_to(at) - float(l["range"]) * 0.5, 1.0)
			score = float(l["energy"]) * float(l["range"]) / (d * d)
		scored.append([score, l])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array[Dictionary] = []
	for i in mini(count, scored.size()):
		out.append(scored[i][1])
	return out


## Godot's ambient light for hybrid mode, roughly as its renderer computes it:
## xyz = a flat colour (already times energy), w = an energy for the sky gradient
## (used instead when > 0).
static func _godot_ambient(env: Environment) -> Vector4:
	var e := env.ambient_light_energy
	match env.ambient_light_source:
		Environment.AMBIENT_SOURCE_DISABLED:
			return Vector4.ZERO
		Environment.AMBIENT_SOURCE_COLOR:
			var c := env.ambient_light_color.srgb_to_linear() * e
			return Vector4(c.r, c.g, c.b, 0.0)
		Environment.AMBIENT_SOURCE_SKY:
			return Vector4(0.0, 0.0, 0.0, e)
	# Background: the clear colour, or the sky.
	if env.background_mode == Environment.BG_COLOR:
		var b := env.background_color.srgb_to_linear() * e
		return Vector4(b.r, b.g, b.b, 0.0)
	return Vector4(0.0, 0.0, 0.0, e)


## One light's entry for the GPU, or {} if it can't reach into the bubble.
func _light_entry(node: Node3D, bubble: Vector4) -> Dictionary:
	if node is DirectionalLight3D:
		var dl := node as DirectionalLight3D
		return {
			"type": 0,
			"rt_shadow": not dl.shadow_enabled,
			"size": deg_to_rad(dl.light_angular_distance*.5),
			"pos_or_dir": (-dl.global_transform.basis.z).normalized(),
			"spot_dir": Vector3.ZERO,
			"range": 10000.0,
			"color": dl.light_color,
			"energy": dl.light_energy,
			"attenuation": 1.0,
			"spot_cos": 0.0,
			"spot_atten": 1.0,
		}
	if node is OmniLight3D:
		var ol := node as OmniLight3D
		if bubble.w > 0.0 and _outside_bubble(ol.global_position, ol.omni_range, bubble):
			return {}
		return {
			"type": 1,
			"rt_shadow": not ol.shadow_enabled,
			"size": ol.light_size,
			"pos_or_dir": ol.global_transform.origin,
			"spot_dir": Vector3.ZERO,
			"range": ol.omni_range,
			"color": ol.light_color,
			"energy": ol.light_energy,
			"attenuation": ol.omni_attenuation,
			"spot_cos": 0.0,
			"spot_atten": 1.0,
		}
	if node is SpotLight3D:
		var sl := node as SpotLight3D
		if bubble.w > 0.0 and _outside_bubble(sl.global_position, sl.spot_range, bubble):
			return {}
		return {
			"type": 2,
			"rt_shadow": not sl.shadow_enabled,
			"size": sl.light_size,
			"pos_or_dir": sl.global_transform.origin,
			"spot_dir": (-sl.global_transform.basis.z).normalized(),
			"range": sl.spot_range,
			"color": sl.light_color,
			"energy": sl.light_energy,
			"attenuation": sl.spot_attenuation,
			"spot_cos": cos(deg_to_rad(sl.spot_angle)),
			"spot_atten": sl.spot_angle_attenuation,
		}
	return {}


## A mesh, MultiMesh or CSG node's surfaces that lie in the bubble (all of them if w <= 0).
func _gather_geometry(node: Node, bubble: Vector4, new_surfaces: Array[Dictionary],
		new_textures: Array[Dictionary], out: Array[Dictionary], seen_keys: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if bool(mi.get_meta("outline_proxy",false)):return
		if mi.material_override is ShaderMaterial:
			var shader_path := (mi.material_override as ShaderMaterial).shader.resource_path
			if not (shader_path.contains("lab_glass") or shader_path.ends_with("sandbox_liquid.gdshader") or shader_path.ends_with("lab_wall_tile.gdshader") or shader_path.ends_with("lab_bench_surface.gdshader") or shader_path.ends_with("lab_room_finish.gdshader") or shader_path.ends_with("surface_temperature.gdshader") or (shader_path.ends_with("lab_tube_contents.gdshader") and not bool(mi.material_override.get_shader_parameter("is_vapor")))):
				return # transparent diagnostic overlays stay in Godot's raster pass
		if bubble.w > 0.0 and not _aabb_in_bubble(mi.global_transform * mi.get_aabb(), bubble):
			return
		_collect_mesh_surfaces(mi.mesh, mi.global_transform, mi, null, Color.WHITE, new_surfaces, new_textures, out, seen_keys)
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
			return
		var inst_count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		var base_xform := mmi.global_transform
		var mat_ovr := mmi.material_override
		if mat_ovr is ShaderMaterial:return # GPU-deformed particles are not static ray geometry
		var picked: PackedInt32Array
		if bubble.w > 0.0:
			# Whole chunk out of reach: skip it. Otherwise keep the instances
			# inside (the cap then applies to those, not to the first N).
			if not _aabb_in_bubble(base_xform * mm.get_aabb(), bubble):
				return
			picked = _multimesh_in_bubble(mm, inst_count, base_xform, bubble)
		else:
			picked = PackedInt32Array(range(mini(inst_count, max_multimesh_instances)))
		# All particles in this MultiMesh have identical surface/material
		# descriptors for this frame; only transform and instance tint differ.
		# Build the descriptors once, then retain the exact per-instance data.
		# This also avoids re-reading shader parameters hundreds of times.
		if picked.is_empty():return
		var templates:Array[Dictionary]=[]
		_collect_mesh_surfaces(mm.mesh,Transform3D.IDENTITY,null,mat_ovr,Color.WHITE,new_surfaces,new_textures,templates,seen_keys)
		for idx in picked:
			var xform := base_xform * mm.get_instance_transform(idx)
			if absf(xform.basis.determinant())<1e-7:continue
			var tint := mm.get_instance_color(idx) if mm.use_colors else Color.WHITE
			for template in templates:
				var instance:Dictionary=template.duplicate()
				instance["transform"]=xform
				instance["albedo"]=Color(template["albedo"])*tint
				out.append(instance)
	elif node is CSGShape3D:
		var csg := node as CSGShape3D
		if not csg.is_root_shape():
			return
		if bubble.w > 0.0 and not _aabb_in_bubble(csg.global_transform * csg.get_aabb(), bubble):
			return
		var csg_meshes := csg.get_meshes()
		if csg_meshes.size() >= 2 and csg_meshes[1] is Mesh:
			var csg_xform := csg.global_transform * (csg_meshes[0] as Transform3D)
			_collect_mesh_surfaces(csg_meshes[1] as Mesh, csg_xform, null, csg.material_override, Color.WHITE, new_surfaces, new_textures, out, seen_keys)


## The RT bubble for this sync: xyz = centre, w = radius (0 = off). Centre: the
## first node in `bubble_center_group`, else the active camera.
func _bubble_sphere(root: Node) -> Vector4:
	if rt_radius <= 0.0:
		return Vector4.ZERO
	var at := Vector3.ZERO
	var found := false
	var tree := root.get_tree()
	if tree != null and bubble_center_group != &"":
		var marker := tree.get_first_node_in_group(bubble_center_group)
		if marker is Node3D:
			at = (marker as Node3D).global_position
			found = true
	if not found:
		var cam: Camera3D = null
		if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
			var vp: Variant = Engine.get_singleton("EditorInterface").call("get_editor_viewport_3d", 0)
			if vp is SubViewport:
				cam = (vp as SubViewport).get_camera_3d()
		elif root.get_viewport() != null:
			cam = root.get_viewport().get_camera_3d()
		if cam == null:
			return Vector4.ZERO  # nowhere to centre it: trace everything
		at = cam.global_position
	return Vector4(at.x, at.y, at.z, rt_radius)


static func _aabb_in_bubble(box: AABB, bubble: Vector4) -> bool:
	var c := Vector3(bubble.x, bubble.y, bubble.z)
	var nearest := c.clamp(box.position, box.end)
	return nearest.distance_squared_to(c) <= bubble.w * bubble.w


static func _outside_bubble(at: Vector3, reach: float, bubble: Vector4) -> bool:
	return at.distance_to(Vector3(bubble.x, bubble.y, bubble.z)) > bubble.w + reach


## Indices of the MultiMesh instances whose origin (padded by the mesh's size) lies in
## the bubble, read in bulk from the instance buffer; at most max_multimesh_instances.
func _multimesh_in_bubble(mm: MultiMesh, count: int, base: Transform3D, bubble: Vector4) -> PackedInt32Array:
	var out := PackedInt32Array()
	var buf := RenderingServer.multimesh_get_buffer(mm.get_rid())
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	if buf.size() < count * stride:
		return out
	var pad := mm.mesh.get_aabb().size.length() * 0.5
	var r := bubble.w + pad
	# Bring the centre into the MultiMesh's space once instead of moving every instance.
	var local_c := base.affine_inverse() * Vector3(bubble.x, bubble.y, bubble.z)
	var scale_k := base.basis.get_scale()
	var r_local := r / maxf(minf(scale_k.x, minf(scale_k.y, scale_k.z)), 1e-6)
	var r2 := r_local * r_local
	for i in count:
		var o := i * stride
		var dx := buf[o + 3] - local_c.x
		var dy := buf[o + 7] - local_c.y
		var dz := buf[o + 11] - local_c.z
		if dx * dx + dy * dy + dz * dz <= r2:
			out.append(i)
			if out.size() >= max_multimesh_instances:
				break
	return out


## Hybrid mode: Godot's depth, normal-roughness and motion buffers for `view`, or the
## 1x1 stand-in for each one that isn't there (hybrid off, or not provided).
func _hybrid_buffers(buffers: RenderSceneBuffersRD, view: int) -> Array[RID]:
	var out: Array[RID] = [hybrid_dummy_tex, hybrid_dummy_tex, hybrid_dummy_tex]
	if hybrid_mode or rt_radius > 0.0:
		var depth := buffers.get_depth_layer(view)  # the bubble's raster fallback needs it too
		if depth.is_valid():
			out[0] = depth
	if not hybrid_mode:
		return out
	if buffers.has_texture("forward_clustered", "normal_roughness"):
		var nr := buffers.get_texture_slice("forward_clustered", "normal_roughness", view, 0, 1, 1)
		if nr.is_valid():
			out[1] = nr
	var vel := buffers.get_velocity_layer(view)
	if vel.is_valid():
		out[2] = vel
	return out


func _get_or_create_view_state(color_image: RID, size: Vector2i, hybrid_rids: Array[RID]) -> Dictionary:
	var key := color_image.get_id()

	if _view_states.size() > 8:
		for old_key in _view_states.keys():
			if old_key == key:
				continue
			var old_entry: Dictionary = _view_states[old_key]
			var old_color: RID = old_entry.get("color_rid", RID())
			if not old_color.is_valid() or not rd.texture_is_valid(old_color):
				_free_state_resources(old_entry)
				_view_states.erase(old_key)

	var state: Dictionary
	if _view_states.has(key):
		state = _view_states[key]
		var acc_rid: RID = state.get("accum_rid", RID())
		var gb_rid: RID = state.get("gbuffer_rid", RID())
		var dt_rid: RID = state.get("denoise_temp_rid", RID())
		var schema_ok: bool = (
			int(state.get("gbuf_ver", 0)) == 4
			and state.has("history_rid")
			and state.has("scene_rid")
			and state.has("accum_rid")
			and state.has("gbuffer_rid")
			and state.has("denoise_temp_rid")
			and state.has("denoise_set_0")
			and state.has("denoise_set_1")
		)
		if (
			not schema_ok
			or state.get("size", Vector2i.ZERO) != size
			or not acc_rid.is_valid() or not rd.texture_is_valid(acc_rid)
			or not gb_rid.is_valid() or not rd.texture_is_valid(gb_rid)
			or not dt_rid.is_valid() or not rd.texture_is_valid(dt_rid)
		):
			_free_state_resources(state)
			state["accum_rid"] = _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
			state["gbuffer_rid"] = _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
			state["denoise_temp_rid"] = _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
			state["history_rid"] = _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
			state["scene_rid"] = _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
			state["filter_set"] = RID()
			state["gbuf_ver"] = 4
			state["set"] = RID()
			state["denoise_set_0"] = RID()
			state["denoise_set_1"] = RID()
			state["size"] = size
			state["sample_count"] = 0
	else:
		state = {
			"color_rid": color_image,
			"accum_rid": _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT),
			"gbuffer_rid": _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT),
			"denoise_temp_rid": _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT),
			"history_rid": _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT),
			"scene_rid": _create_storage_tex(size, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT),
			"filter_set": RID(),
			"gbuf_ver": 4,
			"set": RID(),
			"denoise_set_0": RID(),
			"denoise_set_1": RID(),
			"size": size,
			"sample_count": 0,
			"prev_cam": Transform3D(),
			"prev_proj": Projection(),
			"prev_params": [],
		}
		_view_states[key] = state

	var set_rid: RID = state.get("set", RID())
	if state.get("hybrid_rids", []) != hybrid_rids and set_rid.is_valid():
		# Godot's buffers changed (hybrid toggled, resized): rebind them.
		if rd.uniform_set_is_valid(set_rid):
			rd.free_rid(set_rid)
		set_rid = RID()
	state["hybrid_rids"] = hybrid_rids
	if not (set_rid.is_valid() and rd.uniform_set_is_valid(set_rid)):
		var u_image := RDUniform.new()
		u_image.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_image.binding = 0
		u_image.add_id(color_image)

		var u_tlas := RDUniform.new()
		u_tlas.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE
		u_tlas.binding = 1
		u_tlas.add_id(tlas)

		var u_params := RDUniform.new()
		u_params.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
		u_params.binding = 2
		u_params.add_id(params_ubo)

		var u_instances := RDUniform.new()
		u_instances.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u_instances.binding = 3
		u_instances.add_id(instances_ssbo)

		var u_vertices := RDUniform.new()
		u_vertices.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u_vertices.binding = 4
		u_vertices.add_id(mega_vertices_ssbo)

		var u_indices := RDUniform.new()
		u_indices.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u_indices.binding = 5
		u_indices.add_id(mega_indices_ssbo)

		var u_lights := RDUniform.new()
		u_lights.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u_lights.binding = 6
		u_lights.add_id(lights_ssbo)

		var u_textures := RDUniform.new()
		u_textures.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u_textures.binding = 7
		u_textures.add_id(tex_sampler)
		u_textures.add_id(albedo_tex_array)

		var u_accum := RDUniform.new()
		u_accum.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_accum.binding = 8
		u_accum.add_id(state["accum_rid"])

		var u_gbuf := RDUniform.new()
		u_gbuf.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_gbuf.binding = 9
		u_gbuf.add_id(state["gbuffer_rid"])

		var hybrid_uniforms: Array[RDUniform] = []
		for hi in 3:
			var u := RDUniform.new()
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			u.binding = 10 + hi
			u.add_id(point_sampler)
			u.add_id(hybrid_rids[hi])
			hybrid_uniforms.append(u)

		var u_grid := RDUniform.new()
		u_grid.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u_grid.binding = 13
		u_grid.add_id(light_grid_ssbo)

		var u_hist := RDUniform.new()
		u_hist.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_hist.binding = 14
		u_hist.add_id(state["history_rid"])

		var u_scene := RDUniform.new()
		u_scene.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_scene.binding = 15
		u_scene.add_id(state["scene_rid"])

		state["set"] = rd.uniform_set_create(
			[u_image, u_tlas, u_params, u_instances, u_vertices, u_indices, u_lights, u_textures, u_accum, u_gbuf, u_grid, u_hist, u_scene] + hybrid_uniforms,
			shader,
			0
		)

	var d0_rid: RID = state.get("denoise_set_0", RID())
	if not (d0_rid.is_valid() and rd.uniform_set_is_valid(d0_rid)):
		var u_src0 := RDUniform.new()
		u_src0.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_src0.binding = 0
		u_src0.add_id(color_image)

		var u_gb0 := RDUniform.new()
		u_gb0.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_gb0.binding = 1
		u_gb0.add_id(state["gbuffer_rid"])

		var u_dst0 := RDUniform.new()
		u_dst0.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_dst0.binding = 2
		u_dst0.add_id(state["denoise_temp_rid"])

		state["denoise_set_0"] = rd.uniform_set_create([u_src0, u_gb0, u_dst0], denoise_shader, 0)

	var d1_rid: RID = state.get("denoise_set_1", RID())
	if not (d1_rid.is_valid() and rd.uniform_set_is_valid(d1_rid)):
		var u_src1 := RDUniform.new()
		u_src1.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_src1.binding = 0
		u_src1.add_id(state["denoise_temp_rid"])

		var u_gb1 := RDUniform.new()
		u_gb1.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_gb1.binding = 1
		u_gb1.add_id(state["gbuffer_rid"])

		var u_dst1 := RDUniform.new()
		u_dst1.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_dst1.binding = 2
		u_dst1.add_id(color_image)

		state["denoise_set_1"] = rd.uniform_set_create([u_src1, u_gb1, u_dst1], denoise_shader, 0)

	return state
