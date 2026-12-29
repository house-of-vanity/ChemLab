extends RefCounted
## Shared local excitation field; exact 8^3 raster cells, compact 4^3 RTX cells.
const GEOM=preload("res://vessel_geometry.gd")
const CAT=preload("res://molecule_catalog.gd")
static func clear(fm:ShaderMaterial):
	fm.set_shader_parameter("fluorescence_active",false)
	if fm.has_meta("rt_fluorescence"):fm.remove_meta("rt_fluorescence")
static func refresh(world:Object,id:int,n:Dictionary,d:Dictionary,lamp):
	var fm:ShaderMaterial=n["fluid_mat"]
	var candidate=false
	for name in d.get("keys",[]):
		if CAT.registry_info(name).get("properties",{}).has("fluorescence_emission_nm"):candidate=true;break
	if not candidate or not is_instance_valid(lamp) or not lamp.uv_enabled or not n["liquid"].visible:
		clear(fm);return
	var samples:PackedFloat32Array=world.fluorescence_field(id,lamp.UV_WAVELENGTH_NM)
	if samples.is_empty():clear(fm);return
	var bottom=float(fm.get_shader_parameter("fill_bottom"));var top=float(fm.get_shader_parameter("fill_top"))
	var profile:PackedVector2Array=n["profile"];var slices:Array[Image]=[]
	for z in 8:slices.append(Image.create(8,8,false,Image.FORMAT_RGBA8))
	var coarse_sum=PackedFloat32Array();coarse_sum.resize(64)
	var coarse_peak=PackedFloat32Array();coarse_peak.resize(64)
	var coarse_n=PackedFloat32Array();coarse_n.resize(64)
	var color_sum=Vector3.ZERO;var peak=0.
	for k in range(0,samples.size(),6):
		var fy=float(samples[k+1]);var h=lerpf(bottom,top,fy);var radius=GEOM.radius_at(profile,h)
		var local=Vector3(samples[k]*radius,h,samples[k+2]*radius)
		var illumination=float(lamp.uv_irradiance(n["root"].to_global(local)))
		var rgb=Vector3(samples[k+3],samples[k+4],samples[k+5])*illumination
		var x=clampi(int((samples[k]+1.)*4.),0,7);var y=clampi(int(fy*8.),0,7);var z=clampi(int((samples[k+2]+1.)*4.),0,7)
		slices[z].set_pixel(x,y,Color(rgb.x,rgb.y,rgb.z,1.))
		var strength=maxf(rgb.x,maxf(rgb.y,rgb.z));var coarse=(x/2)+4*(y/2)+16*(z/2)
		coarse_sum[coarse]+=strength;coarse_peak[coarse]=maxf(coarse_peak[coarse],strength);coarse_n[coarse]+=1.
		color_sum+=rgb;peak=maxf(peak,strength)
	if peak<.00001:clear(fm);return
	var tex:ImageTexture3D=n.get("fluorescence_tex")
	if tex==null:tex=ImageTexture3D.new();tex.create(Image.FORMAT_RGBA8,8,8,8,false,slices);n["fluorescence_tex"]=tex
	else:tex.update(slices)
	var radius_img=Image.create(64,1,false,Image.FORMAT_RF)
	for x in 64:radius_img.set_pixel(x,0,Color(GEOM.radius_at(profile,lerpf(bottom,top,float(x)/63.)),0.,0.))
	var radius_tex:ImageTexture=n["radius_tex"]
	if radius_tex==null:radius_tex=ImageTexture.create_from_image(radius_img);n["radius_tex"]=radius_tex
	else:radius_tex.update(radius_img)
	fm.set_shader_parameter("radius_tex",radius_tex);fm.set_shader_parameter("fluorescence_tex",tex);fm.set_shader_parameter("fluorescence_active",true)
	# Pack four unsigned 6-bit samples into each exactly representable 24-bit
	# float word. This costs no extra instance storage or texture upload in RT.
	var packed=PackedFloat32Array();packed.resize(16)
	for i in 64:
		var intensity=lerpf(coarse_sum[i]/maxf(1.,coarse_n[i]),coarse_peak[i],.40)
		var q=clampi(roundi(63.*intensity/maxf(peak,1e-9)),0,63)
		packed[i/4]+=float(q << (6*(i%4)))
	var color=color_sum/maxf(1e-9,maxf(color_sum.x,maxf(color_sum.y,color_sum.z)))
	fm.set_meta("rt_fluorescence",{"packed":packed,"color":color,"top":top,"peak":peak})
