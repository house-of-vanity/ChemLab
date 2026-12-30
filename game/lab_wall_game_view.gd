extends Node3D
## Symbolic wall-opening markers and bounded game-flow particles. These are
## diagnostic props, not actual mesh failures, pressure jets or a fluid solver.
const GEOM=preload("res://vessel_geometry.gd")
const MAX_OUTLETS=4
const DROPS=7
var markers:Array[Node3D]=[]
var drops:Array[Array]=[]
var profile:PackedVector2Array
var art_bottom:float
var art_top:float
var readout:Label3D
var clock:=0.
func make_mesh(parent:Node3D,shape:Mesh,m:Material)->MeshInstance3D:
	var node=MeshInstance3D.new();node.mesh=shape;node.material_override=m;parent.add_child(node);return node
func setup(n:Dictionary):
	profile=n["profile"];art_bottom=profile[0].x+.12;art_top=maxf(art_bottom+.1,float(n["level"])-.08)
	var ring_mat=StandardMaterial3D.new();ring_mat.albedo_color=Color("67c3e6");ring_mat.emission_enabled=true;ring_mat.emission=Color("55a8cf");ring_mat.emission_energy_multiplier=.7;ring_mat.roughness=.28
	var core_mat=StandardMaterial3D.new();core_mat.albedo_color=Color("263c4b");core_mat.roughness=.42
	var droplet_mat=StandardMaterial3D.new();droplet_mat.albedo_color=Color("8cd6ec");droplet_mat.emission_enabled=true;droplet_mat.emission=Color("3e85ae");droplet_mat.emission_energy_multiplier=.5;droplet_mat.roughness=.22
	if preload("res://lab_pt_atlas.gd").active():droplet_mat.emission_enabled=false;droplet_mat.metallic_specular=.36;droplet_mat.roughness=.055
	var disk=CylinderMesh.new();disk.top_radius=.09;disk.bottom_radius=.09;disk.height=.019;disk.radial_segments=16
	var rim=CylinderMesh.new();rim.top_radius=.115;rim.bottom_radius=.115;rim.height=.017;rim.radial_segments=16
	var bead=SphereMesh.new();bead.radius=.038;bead.height=.076;bead.radial_segments=8;bead.rings=4
	for i in MAX_OUTLETS:
		var mark=Node3D.new();add_child(mark);markers.append(mark)
		var a=make_mesh(mark,rim,ring_mat);a.rotation.x=PI*.5
		var b=make_mesh(mark,disk,core_mat);b.rotation.x=PI*.5;b.position.z=-.012;mark.hide()
		var bank:Array=[]
		for j in DROPS:
			var d=make_mesh(self,bead,droplet_mat);d.hide();bank.append(d)
		drops.append(bank)
	readout=Label3D.new();readout.position=Vector3(0.,float(n["height"])+.6,0.);readout.billboard=BaseMaterial3D.BILLBOARD_ENABLED;readout.font_size=26;readout.pixel_size=.0055;readout.outline_size=7;readout.modulate=Color("c4eafb");add_child(readout)
func sideways(radial:Vector3)->Vector3:return Vector3(radial.z,0.,-radial.x)
func refresh(state:Dictionary,dt:float,paused:bool,show_motion:bool):
	if not paused:clock+=dt
	var groups:Array=state.get("outlets",[])
	var flowing:bool=state.get("flowing",false) and state.get("active",false) and show_motion
	for i in MAX_OUTLETS:
		var mark=markers[i];mark.visible=i<groups.size()
		if not mark.visible:
			for d in drops[i]:d.hide()
			continue
		var outlet:Dictionary=groups[i]
		var theta=(float(outlet.column)-.5)*1.65;var radial=Vector3(sin(theta),0.,cos(theta));var y=lerpf(art_bottom,art_top,float(outlet.row))
		var origin=radial*(GEOM.radius_at(profile,y)+.035)+Vector3.UP*y
		mark.position=origin;mark.basis=Basis.looking_at(radial,Vector3.UP);mark.scale=Vector3.ONE*clampf(sqrt(float(outlet.cells)),1.,2.2)
		for j in DROPS:
			var d:MeshInstance3D=drops[i][j];var t=fposmod(clock*.65+float(j)/DROPS,1.)
			d.visible=flowing and t<.92
			if d.visible:
				d.position=origin+radial*(.06+.82*t)+Vector3(sideways(radial).x,0.,sideways(radial).z)*(.09*sin(PI*t))+Vector3.DOWN*(.72*t*t)
				d.scale=Vector3.ONE*lerpf(1.,.18,t)
	readout.text="Game outlets: %d | exterior ledger %.1f mmol"%[groups.size(),float(state.get("external_water_mmol",0.))]
