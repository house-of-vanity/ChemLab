extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var profile=PackedVector2Array([Vector2(0.,.55),Vector2(.08,.55),Vector2(1.70,.55),Vector2(1.90,.45)])
	var phase=load("res://lab_phase_effects.gd")
	var fx=phase.new();root.add_child(fx)
	var lm=ShaderMaterial.new();lm.shader=load("res://shaders/sandbox_liquid.gdshader")
	var gm=ShaderMaterial.new();gm.shader=load("res://shaders/lab_glass_refractive.gdshader")
	fx.build(profile,0,lm,gm)
	fx.fill_lo=.02;fx.fill_level=.60;fx.vortex_rim=.60;fx.vortex_depth=.10;fx.vortex_radius=.55
	var f=fx.foam_fx
	f.refresh({"capacity":350.,"liquid_ml":90.,"temperature":100.,"pressure":101.325,"closure":0,"aeration_mmol_s":.20},.02,.60,1.90,.60,true,.85,.001,.063,.6,1.33)
	f.coverage=.99;f.top=1.10;f.display_bottom=.60;f.boundary_active=true
	assert(fx.foam_covers(Vector2.ZERO,.07))
	assert(fx.foam_covers(Vector2(.45,0.),.07))
	fx.bulk_diam[0]=.07;fx.bulk_pos[0]=Vector3(.10,.53,0.);fx.bubble_cycles[0]=.75
	fx.start_cap(0)
	assert(fx.bulk_absorb_age[0]==0. and fx.bubble_cycles[0]<.78125 and fx.foam_absorbed==1)
	fx.bubble_alive=1
	fx.update_ray_bubbles()
	assert(fx.web_domes.multimesh.visible_instance_count==0 and fx.pop_rings.multimesh.visible_instance_count==0)
	assert(fx.bubbles.multimesh.visible_instance_count==1)
	var pose=fx.bulk_render_pose(0)
	var vertical=.5*Vector3(pose.basis.x.y,pose.basis.y.y,pose.basis.z.y).length()
	var horizontal=.5*maxf(pose.basis.x.length(),maxf(pose.basis.y.length(),pose.basis.z.length()))
	var surface=fx.surface_height(maxf(0.,Vector2(pose.origin.x,pose.origin.z).length()-horizontal))
	assert(pose.origin.y+vertical<=surface+.000001)
	fx.advance_bulk(0,.07,{},.10)
	assert(fx.bulk_absorb_scale(0)>.2 and fx.bulk_absorb_scale(0)<.8)
	fx.set_rt_enabled(true)
	fx.update_ray_bubbles()
	assert(fx.rt_domes.multimesh.visible_instance_count==0 and fx.rt_bubbles.multimesh.visible_instance_count==1)
	fx.advance_bulk(0,.08,{},.10)
	assert(fx.bubble_cycles[0]>=1.)
	# Sparse foam still leaves the center exposed: a real liquid cap is
	# born there, not in the ring near the wet wall.
	f.coverage=.22;f.top=.603;f.display_bottom=.60;f.boundary_active=false
	assert(not fx.foam_covers(Vector2.ZERO,.07))
	assert(fx.foam_covers(Vector2(.54,0.),.04))
	fx.bulk_diam[1]=.07;fx.bulk_pos[1]=Vector3(0.,.50,0.);fx.bubble_cycles[1]=.75
	fx.start_cap(1)
	assert(fx.bubble_cycles[1]==.78125 and fx.bulk_absorb_age[1]<0.)
	fx.bubble_alive=1
	fx.update_ray_bubbles()
	assert(fx.rt_domes.multimesh.visible_instance_count==1)
	# A growing foam footprint retires a preexisting cap (no pop ring).
	f.coverage=.99;f.top=1.10;f.boundary_active=true
	fx.bubble_target=0.
	fx.advance_bubble_flow(.017)
	assert(fx.foam_surface_retired==1 and fx.bulk_absorb_age[1]>=0. and fx.bubble_cycles[1]<.78125)
	fx.update_ray_bubbles()
	assert(fx.rt_domes.multimesh.visible_instance_count==0 and fx.pop_rings.multimesh.visible_instance_count==0)
	assert(fx.surface_contacts.checks==0)
	print("FOAM_BOUNDARY_SMOKE true handoffs=",fx.foam_absorbed," retired=",fx.foam_surface_retired," cap_solver_checks=",fx.surface_contacts.checks," liquid_surface=",surface," sphere_top=",pose.origin.y+vertical)
	fx.queue_free();quit()
