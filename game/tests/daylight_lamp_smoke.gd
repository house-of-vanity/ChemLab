extends SceneTree
const DAYLIGHT=preload("res://lab_fluorescent_daylight.gd")
func _initialize():call_deferred("run")
func run():
	var lamp=DAYLIGHT.new();root.add_child(lamp);lamp.build()
	var camera=Camera3D.new();root.add_child(camera);camera.position=Vector3(0.,0.,5.);camera.look_at(Vector3.ZERO,Vector3.UP);camera.current=true
	await process_frame
	var center=camera.unproject_position(Vector3(0.,0.,.18))
	var outside=camera.unproject_position(Vector3(0.,1.8,.18))
	var ok=not lamp.enabled and lamp.brightness==0. and not lamp.hit(camera,center).is_empty() and lamp.hit(camera,outside).is_empty()
	for light in lamp.lights:ok=ok and not light.visible and light.light_energy==0.
	var count=[0]
	lamp.starter_pulse.connect(func(_number):count[0]+=1)
	# This is the same hit + toggle action used by sandbox's captured tap.
	if not lamp.hit(camera,center).is_empty():lamp.toggle(164)
	lamp.set_process(false)
	var schedule=lamp.power_snapshot().pulses;var duration=lamp.startup_duration
	ok=ok and lamp.state==DAYLIGHT.PowerState.STARTING and schedule.size() in [2,3] and duration>=1.5 and duration<=2.0
	var flashes=0;var output_was_on=false
	for i in 220:
		lamp.advance_startup(.01)
		if lamp.brightness>.2 and not output_was_on and not lamp.is_stable():flashes+=1
		output_was_on=lamp.brightness>.2
	ok=ok and flashes==schedule.size() and count[0]==schedule.size() and lamp.is_stable() and lamp.brightness==1.
	var total=0.
	for light in lamp.lights:total+=light.light_energy;ok=ok and light.visible
	ok=ok and absf(total-DAYLIGHT.TOTAL_LIGHT_ENERGY)<.001
	lamp.set_native_pt(true)
	ok=ok and lamp.is_stable() and is_equal_approx(lamp.tube_material.emission_energy_multiplier,DAYLIGHT.NATIVE_TUBE_EMISSION)
	lamp.set_fixture_visible(false)
	ok=ok and lamp.hit(camera,center).is_empty() and lamp.lights[1].visible
	lamp.set_fixture_visible(true)
	lamp.advance_startup(4.5);ok=ok and lamp.brightness==1. and lamp.is_stable() and count[0]==schedule.size()
	if not lamp.hit(camera,center).is_empty():lamp.toggle()
	ok=ok and not lamp.enabled and lamp.brightness==0. and lamp.tube_material.emission_energy_multiplier==0. and lamp.electrode_material.emission_energy_multiplier==0.
	for light in lamp.lights:ok=ok and not light.visible and light.light_energy==0.
	# Cancelled preheat has no delayed flash; identical seed yields the same schedule.
	lamp.set_power(true,164);lamp.set_process(false)
	ok=ok and schedule==lamp.power_snapshot().pulses and duration==lamp.startup_duration
	lamp.advance_startup(.02);lamp.set_power(false);lamp.advance_startup(3.)
	ok=ok and lamp.state==DAYLIGHT.PowerState.OFF and lamp.startup_windows.is_empty() and lamp.electrode_material.emission_energy_multiplier==0. and lamp.brightness==0.
	print("DAYLIGHT_LAMP_SMOKE ",ok," pulses=",flashes," duration=",duration," energy=",total," schedule=",schedule)
	quit(0 if ok else 2)
