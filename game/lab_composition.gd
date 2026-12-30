extends RefCounted
## Pure presentation helpers. Relative tracer colour uses the same diagnostic
## field as Vessel::field_preview, not a second chemistry or particle solver.
const GEOM=preload("res://vessel_geometry.gd")
const CATALOG=preload("res://molecule_catalog.gd")
const GAS_COLOR=Color(.97,.64,.24,.34)
const LIQUID_COLOR=Color(.10,.74,.84,.68)
const SOLID_COLOR=Color("f1e5c4")
const EMPTY_TRACER="No non-background tracer"
const MAX_GRANULES=128
# The known solid volumes mirror sandbox.rs's rounded reference mL/mmol.
# Other explicitly recorded solids are schematic, not density predictions.
const SOLID_ML={"Sodium hydroxide":.040/2.1,"Iron":.055845/7.85,"Magnesium":.024305/1.74,"Iodine":.25381/4.93}
static var _granule:ArrayMesh

static func tracer_name(d:Dictionary)->String:
	var names:PackedStringArray=d["keys"]
	var phases:PackedInt32Array=d["phases"]
	var amounts:PackedFloat32Array=d["amounts"]
	var best=""
	var max_amount=0.
	var second=0.
	for i in names.size():
		var name=names[i]
		if phases[i]!=0 or name in ["Water","Oxygen","Nitrogen","Argon"]:continue
		if amounts[i]>max_amount or (amounts[i]==max_amount and name>best):
			second=maxf(second,max_amount);best=name;max_amount=amounts[i]
		else:second=maxf(second,amounts[i])
	# Snapshot rounding and f32 field summation can reverse extremely close
	# rankings; avoid asserting which tracer the bridge picked in that case.
	return "Dominant tracer (near tie)" if max_amount>0. and second>=max_amount*.99999 else best

static func concentration(relative:float)->Color:
	# 0 = depleted, 1 = vessel mean, 3+ = enriched.
	var low=Color(.09,.26,.68,1.)
	var mean=Color(.07,.70,.65,1.)
	var rich=Color(1.,.53,.10,1.)
	return low.lerp(mean,clampf(relative,0.,1.)) if relative<=1. else mean.lerp(rich,clampf((relative-1.)*.5,0.,1.))

static func granule_mesh()->ArrayMesh:
	if _granule!=null:return _granule
	# Irregular low-poly pebble; 24 flat-shaded facets, shared by every vessel.
	var vs=PackedVector3Array()
	for ring in 2:
		for i in 6:
			var a=TAU*(float(i)/6.+.025*float(ring))
			var r=.40+.06*sin(float(i)*2.399963+float(ring)*1.6)
			vs.append(Vector3(cos(a)*r,-.24+.48*float(ring)+.035*sin(float(i)*2.7),sin(a)*r))
	vs.append(Vector3(-.045,-.44,.02));vs.append(Vector3(.03,.46,-.05))
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(-1)
	for i in 6:
		var j=(i+1)%6
		face(st,vs[i],vs[j],vs[12]);face(st,vs[i+6],vs[13],vs[j+6])
		face(st,vs[i],vs[i+6],vs[j]);face(st,vs[j],vs[i+6],vs[j+6])
	st.generate_normals();_granule=st.commit();return _granule

static func face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3):
	# Godot's front face is clockwise.
	if (b-a).cross(c-a).dot(a+b+c)>0.:
		var t=b;b=c;c=t
	st.add_vertex(a);st.add_vertex(b);st.add_vertex(c)

static func tint(species:String)->Color:
	if species=="Iodine":return Color("493652")
	if species=="Iron":return Color("98a5ac")
	if species=="Magnesium":return Color("c3c4ba")
	if species=="Sodium hydroxide":return Color("e6edf2")
	return Color("c9c3aa")

static func inner_clearance(profile:PackedVector2Array,y:float,bound:float)->float:
	var clear=minf(GEOM.radius_at(profile,y-bound),GEOM.radius_at(profile,y+bound))
	for point in profile:
		if point.x>y-bound and point.x<y+bound:clear=minf(clear,point.y)
	return clear-bound

static func settled(profile:PackedVector2Array,bound:float,angle:float,fraction:float,bed_top:float,stack_fraction:float=0.)->Vector3:
	# A conservative bounding sphere fits entirely inside the actual inner
	# lathe profile, including the curved bottom of flask and test tube.
	var lo=profile[0].x+bound+.001
	var hi=profile[profile.size()-1].x-bound-.001
	var best_y=lo
	var best_radius=-1.
	var desired=maxf(lo,minf(hi,bed_top+bound))
	for i in 36:
		var cy=lerpf(lo,hi,float(i)/35.)
		var capacity=inner_clearance(profile,cy,bound)
		if capacity>best_radius:
			best_radius=capacity;best_y=cy
		if cy>=desired and capacity>bound*.08:break
	var radial=sqrt(clampf(fraction,0.,1.))*maxf(0.,best_radius)*.84
	# Find the lowest position that can contain this grain at its radius.
	var floor_y=minf(best_y,lo+maxf(0.,bed_top-lo-bound)*clampf(stack_fraction,0.,1.))
	for i in 36:
		var cy=lerpf(floor_y,best_y,float(i)/35.)
		if inner_clearance(profile,cy,bound)>=radial and GEOM.radius_at(profile,cy)>bound:
			best_y=cy;break
	return Vector3(cos(angle)*radial,best_y,sin(angle)*radial)

# Reference mixture density for rendering: use only known condensed volume and
# registered molar mass. Unknown matrices do not acquire a made-up buoyancy.
static func density_reference(d:Dictionary)->float:
	var v=float(d.get("liquid_ml",0.))
	if v<=0.00001:return -1.
	var mass=0.;var known=false
	for i in d["keys"].size():
		if int(d["phases"][i])!=0:continue
		var record=CATALOG.registry_info(str(d["keys"][i]));var props:Dictionary=record.get("properties",{})
		if str(record.get("phase","unknown")) in ["solid","gas"]:continue
		if record.get("molar_mass_g_mol")==null or not props.has("density_kg_m3"):return -1.
		mass+=float(record["molar_mass_g_mol"])*float(d["amounts"][i]);known=true
	return mass/v if known else -1.
static func solid_density(name:String)->float:
	return float(CATALOG.registry_info(name).get("properties",{}).get("density_kg_m3",{}).get("value",-1.))
# Approximate submerged fraction for a sphere using the spherical-cap volume.
static func immersion_offset(ratio:float)->float:
	var lo=-1.;var hi=1.
	for _i in 12:
		var mid=(lo+hi)*.5;var h=1.-mid;var fraction=h*h*(3.-h)*.25
		if fraction>ratio:lo=mid
		else:hi=mid
	return (lo+hi)*.5
static func floating_center(profile:PackedVector2Array,level:float,bound:float,ratio:float,angle:float,fraction:float)->Vector3:
	var y=level+bound*immersion_offset(clampf(ratio,0.,1.));var clear=inner_clearance(profile,y,bound)
	if clear<=0.:return settled(profile,bound,angle,fraction,profile[0].x)
	var radial=sqrt(clampf(fraction,0.,1.))*clear*.80
	return Vector3(cos(angle)*radial,y,sin(angle)*radial)

# Registered mass/density for visual size where present; an unresolved formal
# ledger or material family retains the existing schematic estimate.
static func reference_solid_ml(name:String)->float:
	if SOLID_ML.has(name):return float(SOLID_ML[name])
	var record=CATALOG.registry_info(name)
	var density=float(record.get("properties",{}).get("density_kg_m3",{}).get("value",-1.))
	var molar:Variant=record.get("molar_mass_g_mol")
	if density>0. and molar!=null and float(molar)>0.:return float(molar)/density
	return .02

static func fill_solids(mm:MultiMesh,d:Dictionary,profile:PackedVector2Array,phase_layer:bool):
	var names:PackedStringArray=d["keys"]
	var phases:PackedInt32Array=d["phases"]
	var amounts:PackedFloat32Array=d["amounts"].duplicate()
	var total_ml=0.
	var indexes:Array[int]=[]
	var liquid_density=density_reference(d);var liquid_level=GEOM.level(profile,clampf(float(d.get("liquid_ml",0.))/maxf(.001,float(d["capacity"])),0.,.9))
	var key:Array=[phase_layer,snappedf(liquid_level,.005),snappedf(liquid_density,1.)]
	for i in names.size():
		if phases[i]!=1 or names[i] in ["Sodium chloride","Sucrose","Potassium sulfate"] or amounts[i]<=0.:continue
		# The Normal/Motion scene divides representative solid inventory
		# between haze and bed. The Composition diagnostic still shows all.
		var suspended:Dictionary=d.get("particle_suspended",{})
		if not phase_layer and suspended.has(names[i]):
			var fraction=clampf(float(suspended[names[i]])/amounts[i],0.,1.)
			amounts[i]*=1.-snappedf(fraction,.02)
		if amounts[i]<=.000001:continue
		indexes.append(i)
		key.append(names[i]);key.append(amounts[i])
		total_ml+=amounts[i]*reference_solid_ml(names[i])
	if mm.has_meta("composition_key") and mm.get_meta("composition_key")==key:return
	mm.set_meta("composition_key",key)
	var total_units=GEOM.volume_until(profile,profile[-1].x)
	var capacity=float(d["capacity"])
	var max_r=0.
	for point in profile:max_r=maxf(max_r,point.y)
	var bed_top=GEOM.level(profile,clampf(total_ml/maxf(capacity,.001)/.55,0.,.85))
	var out=0
	var transforms:Array[Transform3D]=[]
	var visible_species:Array[String]=[]
	for i in indexes:
		var species=names[i]
		var volume=amounts[i]*reference_solid_ml(species)
		var units=total_units*volume/maxf(capacity,.001)
		# Representative grains: as inventory rises, both number and total
		# visible grain volume rise; capped count keeps rendering inexpensive.
		var count=clampi(int(ceil(units/maxf(.00001,pow(max_r*.10,3.)))),1,48)
		# Fine mineral agglomerates display multiple grains rather than a single
		# metal-looking lump, still sharing the same total representative volume.
		if species in ["Calcium carbonate","Calcium citrate (formal ledger)"] and units>.000015:
			count=clampi(maxi(count,5),1,48)
		count=mini(count,maxi(1,int(MAX_GRANULES/maxi(indexes.size(),1))))
		var diameter=clampf(pow(maxf(units,.000001)/(float(count)*.40),1./3.),.008,max_r*.28)
		var seed=absi(species.hash())%997
		for k in count:
			if out>=mm.instance_count:break
			var u=float(seed+k)
			var theta=u*2.399963
			var aspect=Vector3(.78+.36*fposmod(u*.618034,1.),.66+.48*fposmod(u*.414214,1.),.81+.27*fposmod(u*.732051,1.))
			var size=aspect*diameter
			var bound=size.length()*.5
			var density=solid_density(species)
			var floats=liquid_density>0. and density>0. and density<liquid_density and liquid_level-profile[0].x>bound*2.
			var position=floating_center(profile,liquid_level,bound,density/liquid_density,theta,fposmod(u*.75487766,1.)) if floats else settled(profile,bound,theta,fposmod(u*.75487766,1.),bed_top,fposmod(u*.5698403,1.))
			var rotation=Basis(Vector3.UP,theta)*Basis(Vector3.RIGHT,sin(u*1.3)*.65)
			var transform=Transform3D(rotation*Basis.from_scale(size),position)
			transforms.append(transform)
			visible_species.append(species)
			mm.set_instance_transform(out,transform)
			var clr=SOLID_COLOR if phase_layer else tint(species)
			mm.set_instance_color(out,clr.lightened(.10*fposmod(u*.414214,1.)))
			out+=1
	mm.visible_instance_count=out
	mm.set_meta("composition_transforms",transforms)
	mm.set_meta("composition_species",visible_species)
static var crystal_meshes:Dictionary={}
static func faceted_crystal(kind:String)->ArrayMesh:
	if crystal_meshes.has(kind):return crystal_meshes[kind]
	# Four chamfered square/octagonal rings. Different materials use the
	# dimensions returned by the solver, never fictitious solid quantities.
	var st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(-1)
	var rings=[[-.5,.75],[-.39,1.],[.39,1.],[.5,.75]]
	var xy=[Vector2(-.34,-.5),Vector2(.34,-.5),Vector2(.5,-.34),Vector2(.5,.34),Vector2(.34,.5),Vector2(-.34,.5),Vector2(-.5,.34),Vector2(-.5,-.34)]
	var vs=[]
	for ring in rings:
		for v in xy:vs.append(Vector3(v.x*ring[1]+(ring[0]*.12 if kind=="Sucrose" else 0.),ring[0],v.y*ring[1]))
	for layer in 3:
		for j in 8:
			var a=layer*8+j;var b=layer*8+(j+1)%8
			face(st,vs[a],vs[b],vs[a+8]);face(st,vs[b],vs[b+8],vs[a+8])
	for j in 8:
		face(st,Vector3(0,-.5,0),vs[j],vs[(j+1)%8]);face(st,Vector3(0,.5,0),vs[24+j],vs[24+(j+1)%8])
	st.generate_normals();var mesh=st.commit();crystal_meshes[kind]=mesh;return mesh
static func fill_crystals(mm:MultiMesh,grains:PackedFloat32Array,profile:PackedVector2Array):
	# NaCl retains every solver crystal's ID and dimension. Only its visual
	# placement is clipped to the actual inner profile, not to the nominal cup.
	if mm.has_meta("crystal_key") and mm.get_meta("crystal_key")==grains:return
	mm.set_meta("crystal_key",grains.duplicate())
	var count=mini(mm.instance_count,int(grains.size()/4))
	var max_r=0.
	for point in profile:max_r=maxf(max_r,point.y)
	var sizes:Array[Vector3]=[]
	var units=0.
	for i in count:
		var j=i*4
		var size=Vector3(grains[j+1],grains[j+2],grains[j+3])*22.
		size*=minf(1.,max_r*.6/maxf(size.length(),.00001))
		sizes.append(size);units+=size.x*size.y*size.z
	var bed_top=GEOM.level(profile,clampf(units/maxf(.00001,GEOM.volume_until(profile,profile[-1].x))/.55,0.,.85))
	var transforms:Array[Transform3D]=[]
	for i in count:
		var idx=int(grains[i*4]);var size=sizes[i]
		var angle=idx*2.399963;var bound=size.length()*.5
		var pos=settled(profile,bound,angle,fposmod(float(idx)*.75487766,1.),bed_top,fposmod(float(idx)*.5698403,1.))
		var t=Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(size),pos)
		transforms.append(t)
		mm.set_instance_transform(i,t)
	mm.visible_instance_count=count
	mm.set_meta("crystal_transforms",transforms)
