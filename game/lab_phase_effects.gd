extends Node3D
## Display-only phase cues. No simulated gas or liquid is created by the effect.
## Pure vapor is transparent: mist depicts a subtle illustrative aerosol cue,
## not an independently calculated droplet field or a quantitative density map.
const GEOM=preload("res://vessel_geometry.gd")
const ASSETS=preload("res://lab_assets.gd")
const SHADER=preload("res://shaders/lab_phase_particles.gdshader")
var bubbles:MultiMeshInstance3D
var mist:MultiMeshInstance3D
var bm:ShaderMaterial
var mm:ShaderMaterial
var liquid_mat:ShaderMaterial
var glass_mat:ShaderMaterial
var clock=0.
var strength=0.
var haze=0.
var wet=0.
var wet_target=0.
var shown=false
var last_wet=-1.
var mobile=false

func build(profile:PackedVector2Array,kind:int,fluid:ShaderMaterial,glass:ShaderMaterial):
	liquid_mat=fluid;glass_mat=glass;mobile=OS.has_feature("web") or OS.has_feature("mobile")
	if kind in [4,5]:return
	var lo=profile[0].x;var hi=profile[-1].x;var r=0.
	for p in profile:r=maxf(r,p.y)
	var image=Image.create(128,1,false,Image.FORMAT_R8)
	for i in 128:image.set_pixel(i,0,Color(GEOM.radius_at(profile,lerpf(lo,hi,float(i)/127.))/maxf(.001,r),0.,0.))
	var tex=ImageTexture.create_from_image(image)
	bm=material(tex,lo,hi,r,false);mm=material(tex,lo,hi,r,true)
	bubbles=instances(ASSETS.sphere(.5,10,6),24 if mobile else 48,bm,r,lo,hi)
	var quad=QuadMesh.new();quad.size=Vector2.ONE
	mist=instances(quad,6 if mobile else 12,mm,r,lo,hi)

func material(tex:Texture2D,lo:float,hi:float,r:float,cloud:bool)->ShaderMaterial:
	var m=ShaderMaterial.new();m.shader=SHADER;m.render_priority=2
	m.set_shader_parameter("profile_tex",tex);m.set_shader_parameter("profile_bottom",lo);m.set_shader_parameter("profile_top",hi);m.set_shader_parameter("radius_scale",r);m.set_shader_parameter("mist_mode",cloud)
	return m

func instances(mesh:Mesh,count:int,mat:ShaderMaterial,r:float,lo:float,hi:float)->MultiMeshInstance3D:
	var node=MultiMeshInstance3D.new();var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.use_custom_data=true;batch.mesh=mesh;batch.instance_count=count
	for i in count:
		var k=float(i+1);batch.set_instance_transform(i,Transform3D.IDENTITY);batch.set_instance_custom_data(i,Color(fposmod(k*.618034,1.),fposmod(k*.381966,1.),fposmod(k*.754878,1.),fposmod(k*.56984,1.)))
	batch.visible_instance_count=0;node.multimesh=batch;node.material_override=mat;node.custom_aabb=AABB(Vector3(-r,lo,-r),Vector3(2.*r,hi-lo,2.*r));node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node);node.hide();return node

static func cues(d:Dictionary)->Vector3:
	var q=d.get("amounts",[]);var keys=d.get("keys",[]);var phases=d.get("phases",[])
	var water_liquid=0.;var pg_liquid=0.;var water_gas=0.
	for i in mini(keys.size(),mini(q.size(),phases.size())):
		if keys[i]=="Water":
			if phases[i]==0:water_liquid+=float(q[i])
			elif phases[i]==2:water_gas+=float(q[i])
		elif keys[i]=="Propylene glycol" and phases[i]==0:pg_liquid+=float(q[i])
	var t=clampf(float(d.get("temperature",25.)),5.,95.)
	var pressure=maxf(.01,float(d.get("pressure",0.)))
	var headspace=maxf(1.,float(d.get("capacity",1.))-float(d.get("volume",0.)))
	var vapour_pressure=water_gas*8.314462618*(t+273.15)/headspace
	# Water Antoine near-ambient visual estimate; only the modeled water/PG
	# phase transfer drives the cue. This is not a second chemistry solver.
	var saturation=.133322*pow(10.,8.07131-1730.63/(233.426+t))
	var x=water_liquid/maxf(.000001,water_liquid+pg_liquid)
	var proximity=smoothstep(.58,1.03,saturation*x/pressure)
	var exchange=float(d.get("condensing",0.));var evaporation=maxf(0.,-exchange)
	var active=1.-exp(-evaporation/.035)
	var bubbling=proximity*active if water_liquid>.001 else 0.
	var cloud=smoothstep(3.,48.,vapour_pressure)*.80
	var condensation=1.-exp(-maxf(0.,exchange)/.035)
	cloud=clampf(maxf(cloud,condensation*.6),0.,1.) if water_gas>.0001 else 0.
	return Vector3(bubbling,cloud,condensation)

func refresh(d:Dictionary,lo:float,level:float,hi:float,enabled:bool,kind:int):
	var c=cues(d);shown=enabled;strength=c.x if enabled and level-lo>.025 and bubbles!=null else 0.
	haze=c.y if enabled and hi-level>.06 and mist!=null else 0.
	wet_target=c.z if enabled else 0.
	if bubbles!=null:
		configure(bubbles,bm,lo,level,strength)
		configure(mist,mm,level,hi,haze)
	liquid_mat.set_shader_parameter("boil_strength",strength)
	if not enabled:
		wet=0.;wet_target=0.;glass_mat.set_shader_parameter("condensation",0.);last_wet=0.
	if kind==4:glass_mat.set_shader_parameter("condensation_floor",-100.)
	else:glass_mat.set_shader_parameter("condensation_floor",global_position.y+level)

func configure(node:MultiMeshInstance3D,mat:ShaderMaterial,lo:float,hi:float,value:float):
	var count=0 if value<.015 else clampi(int(ceil(value*node.multimesh.instance_count)),1,node.multimesh.instance_count)
	node.visible=count>0;node.multimesh.visible_instance_count=count
	if count==0:return
	mat.set_shader_parameter("phase_bottom",lo);mat.set_shader_parameter("phase_top",hi);mat.set_shader_parameter("activity",value)

func tick(dt:float,paused:bool,rate:float):
	if not shown:return
	if wet_target>.001 or wet>.001:
		if not paused:wet=lerpf(wet,wet_target,1.-exp(-dt*(2.5 if wet_target>wet else .8)))
		if absf(wet-last_wet)>.003 or (wet<.002 and last_wet!=0.):
			last_wet=wet if wet>=.002 else 0.;glass_mat.set_shader_parameter("condensation",last_wet)
	if paused or (strength<.015 and haze<.015 and wet<.002):return
	clock+=minf(dt*1.25,dt*maxf(.20,rate))
	if strength>=.015:bm.set_shader_parameter("effect_clock",clock);liquid_mat.set_shader_parameter("effect_clock",clock)
	if haze>=.015:mm.set_shader_parameter("effect_clock",clock)
	if wet>=.002:glass_mat.set_shader_parameter("effect_clock",clock)
