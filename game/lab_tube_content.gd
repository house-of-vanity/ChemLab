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
func build(vapor:bool):
	material=ShaderMaterial.new();material.shader=SHADER;material.render_priority=2;material.set_shader_parameter("is_vapor",vapor);material_override=material;cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;hide()
func route(points:PackedVector3Array,radius:float,down:float=0.):
	var path=PackedVector3Array()
	for i in points.size():
		var tangent=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var gravity=Vector3.DOWN-tangent*tangent.dot(Vector3.DOWN)
		path.append(points[i]+gravity*down)
	mesh=HOSE.tube(path,radius,8)
	var length=0.
	for i in range(1,path.size()):length+=path[i].distance_to(path[i-1])
	material.set_shader_parameter("path_uv_length",length/maxf(.001,radius*TAU))
func show_flow(value:float,back:bool,begin:float=0.,end:float=1.):
	var next=clampf(value,0.,1.);var was_active=active;active=next>.015 and mesh!=null and mesh.get_surface_count()>0;visible=active
	if not active:strength=0.;return
	if not was_active or absf(next-strength)>.004 or reverse!=back or absf(begin-last_begin)>.004 or absf(end-last_end)>.004:
		strength=next;reverse=back;last_begin=begin;last_end=end
		material.set_shader_parameter("activity",strength);material.set_shader_parameter("direction",-1. if back else 1.);material.set_shader_parameter("speed",lerpf(.08,.38,strength));material.set_shader_parameter("begin_fraction",clampf(begin,0.,.85));material.set_shader_parameter("end_fraction",clampf(end,.15,1.))
func tick(dt:float,paused:bool,rate:float):
	if not active or paused:return
	clock+=minf(dt*1.25,dt*maxf(.2,rate));material.set_shader_parameter("effect_clock",clock)
