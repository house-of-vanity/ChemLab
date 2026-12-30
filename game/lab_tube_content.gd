extends MeshInstance3D
## One cached inner tube per phase; animation is shader-only and does not add
## any geometry/volume to the physical routing graph.
const HOSE=preload("res://lab_hose.gd")
const SHADER=preload("res://shaders/lab_tube_contents.gdshader")
var clock=0.
var strength=0.
var active=false
var reverse=false
var last_begin=-1.
var last_end=-1.
var material:ShaderMaterial
var vapor=false
var spine=PackedVector3Array()
var bore=.05
var wall_film=false
var fill_bucket=-1.
var wall_normals=PackedVector3Array()

# Visual dynamic range of actual accepted mL/s (not moles or inventory).
# Microscopic residuals disappear; ordinary trickles and strong flows differ.
static func flow_activity(ml_s:float)->float:
	return clampf(log(1.+maxf(0.,absf(ml_s)-.00002)/.0002)/log(1.+1.5/.0002),0.,1.)

func build(is_vapor:bool):
	vapor=is_vapor
	material=ShaderMaterial.new();material.shader=SHADER;material.render_priority=2;material.set_shader_parameter("is_vapor",vapor);material_override=material;cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;hide()
func route(points:PackedVector3Array,radius:float,down:float=0.,surface_normals:PackedVector3Array=PackedVector3Array()):
	spine=points.duplicate();wall_normals=surface_normals;wall_film=not vapor and surface_normals.size()==points.size();bore=radius+down;fill_bucket=-1.
	material.set_shader_parameter("wall_film",wall_film)
	if vapor:
		mesh=HOSE.tube(spine,radius,8);set_path_length(radius)
	else:refresh_stream(strength)

# An ordinary side line can become a gas path when its openings emerge.
# Switch only on a real model phase transition, preserving the cached route.
func set_phase(is_vapor:bool):
	if vapor==is_vapor:return
	vapor=is_vapor
	material.set_shader_parameter("is_vapor",vapor)
	active=false;strength=0.;hide()
	route(spine,.042 if vapor else .022,0. if vapor else .029)

func set_path_length(radius:float):
	var length=0.
	for i in range(1,spine.size()):length+=spine[i].distance_to(spine[i-1])
	material.set_shader_parameter("path_uv_length",length/maxf(.001,radius*TAU))

func refresh_stream(value:float):
	if vapor:return
	var fill=clampf(snappedf(.015+.985*pow(value,1.25),.04),.025,1.)
	if fill>=.96:fill=1.
	if absf(fill-fill_bucket)<.001:return
	fill_bucket=fill
	if wall_film:
		var w=lerpf(bore*.055,bore,pow(fill,.72))
		mesh=HOSE.wall_rivulet(spine,wall_normals,w,lerpf(.002,.011,fill))
		set_path_length(w)
	else:
		mesh=HOSE.stream(spine,bore*.96,fill)
		set_path_length(bore*.96)
func show_flow(value:float,back:bool,begin:float=0.,end:float=1.):
	var next=clampf(value,0.,1.);var was_active=active;active=next>(.015 if vapor else .006) and mesh!=null and mesh.get_surface_count()>0;visible=active
	if not active:strength=0.;return
	if not was_active or absf(next-strength)>.004 or reverse!=back or absf(begin-last_begin)>.004 or absf(end-last_end)>.004:
		strength=next;reverse=back;last_begin=begin;last_end=end
		refresh_stream(strength)
		material.set_shader_parameter("activity",strength);material.set_shader_parameter("direction",-1. if back else 1.);material.set_shader_parameter("speed",lerpf(.055,.90,strength));material.set_shader_parameter("begin_fraction",clampf(begin,0.,.85));material.set_shader_parameter("end_fraction",clampf(end,.15,1.))
func tick(dt:float,paused:bool,rate:float):
	if not active or paused:return
	clock+=minf(dt*1.25,dt*maxf(.2,rate))*(1. if vapor else lerpf(.055,.90,strength));material.set_shader_parameter("effect_clock",clock)
