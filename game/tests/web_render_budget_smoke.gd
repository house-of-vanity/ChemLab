extends SceneTree
const BUDGET=preload("res://lab_render_scale.gd")

func _initialize():
	assert(BUDGET.selection("Mozilla Android Chrome", "Linux armv8",5)==.90)
	assert(BUDGET.selection("Mozilla Android Chrome", "Linux armv8",5,"100")==1.)
	assert(BUDGET.selection("Mozilla Mac AppleWebKit", "MacIntel",5)==.65)
	assert(BUDGET.selection("Mozilla Windows Chrome", "Win32",0)==1.)
	var budget=BUDGET.new()
	budget.auto_scale=true;budget.auto_reflection=true
	budget.scale=.90;budget.reflection_steps=16
	assert(not budget.assess(17.))
	assert(budget.assess(17.))
	assert(budget.level==2 and budget.scale==.80 and budget.reflection_steps==12)
	for i in range(4):assert(not budget.assess(60.))
	assert(budget.assess(60.))
	assert(budget.level==1 and budget.scale==.90 and budget.reflection_steps==16)
	budget.auto_scale=false
	budget.scale=1.25
	assert(not budget.assess(20.))
	assert(budget.assess(20.))
	assert(budget.scale==1.25 and budget.reflection_steps==12)
	budget.auto_reflection=false
	budget.reflection_steps=24
	assert(not budget.assess(20.))
	assert(budget.assess(20.))
	assert(budget.scale==1.25 and budget.reflection_steps==24)
	print("WEB_RENDER_BUDGET_SMOKE PASS")
	quit()
