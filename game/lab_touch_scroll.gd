extends ScrollContainer
## Touch-only kinetic scrolling. Desktop mouse and wheel remain standard ScrollContainer.
## A row is activated only by a completed tap on the original button; a swipe never
## sends a press to the child. Suppress Godot's emulated mouse companion events.
const TAP_SLOP := 10.0
const DECAY := 7.5
const MAX_SPEED := 2800.0
var finger := -1
var origin := Vector2.ZERO
var previous := Vector2.ZERO
var dragged := false
var candidate: BaseButton
var velocity := 0.0
var offset := 0.0
var stamp := 0
var emulated_press := false

func _ready():
	set_process(false)
	visibility_changed.connect(_visibility_reset)

func _visibility_reset():
	if not is_visible_in_tree():
		finger = -1
		candidate = null
		velocity = 0.0
		emulated_press = false
		set_process(false)

func _button_at(node: Control, point: Vector2) -> BaseButton:
	if not node.is_visible_in_tree(): return null
	if node.clip_contents and not node.get_global_rect().has_point(point): return null
	for n in range(node.get_child_count()-1,-1,-1):
		var child = node.get_child(n)
		if child is Control:
			var found = _button_at(child, point)
			if found != null: return found
	if node is BaseButton and not node.disabled and node.get_global_rect().has_point(point): return node
	return null

func _input(event):
	if not is_visible_in_tree(): return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				emulated_press = get_global_rect().has_point(event.position)
				if emulated_press: get_viewport().set_input_as_handled()
			elif emulated_press or finger >= 0:
				emulated_press = false
				get_viewport().set_input_as_handled()
		elif emulated_press or finger >= 0: get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if finger >= 0:
				candidate = null
				dragged = true
				get_viewport().set_input_as_handled()
				return
			if not get_global_rect().has_point(event.position): return
			finger = event.index
			origin = event.position
			previous = origin
			dragged = false
			# First touch on a moving list stops inertia, rather than opening a row.
			candidate = null if absf(velocity) > 30.0 else _button_at(self, origin)
			velocity = 0.0
			offset = float(scroll_vertical)
			stamp = Time.get_ticks_usec()
			set_process(false)
		elif event.index == finger:
			var target = candidate
			var tap = not dragged and not event.canceled and event.position.distance_to(origin) <= TAP_SLOP and is_instance_valid(target) and target == _button_at(self,event.position)
			finger = -1
			candidate = null
			if event.canceled or not dragged or Time.get_ticks_usec()-stamp > 120000: velocity = 0.0
			set_process(absf(velocity) > 30.0)
			if tap:
				# Deferred because navigation may hide/free this list.
				target.pressed.emit.call_deferred()
		else: return
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == finger:
		var now := Time.get_ticks_usec()
		var dy: float = event.position.y-previous.y
		if not dragged and event.position.distance_to(origin) > TAP_SLOP:
			dragged = true
			candidate = null
			dy = event.position.y-origin.y
		if dragged:
			var interval := clampf((now-stamp)*0.000001,0.008,0.1)
			var instantaneous := clampf(-dy/interval,-MAX_SPEED,MAX_SPEED)
			velocity = lerpf(velocity,instantaneous,0.6)
			_move_by(-dy)
		previous = event.position
		stamp = now
		get_viewport().set_input_as_handled()

func _move_by(amount: float):
	var bar := get_v_scroll_bar()
	var limit := maxf(bar.min_value,bar.max_value-bar.page)
	offset = clampf(offset+amount,bar.min_value,limit)
	scroll_vertical = roundi(offset)
	if (offset <= bar.min_value and amount < 0.0) or (offset >= limit and amount > 0.0): velocity = 0.0

func _process(delta):
	_move_by(velocity*delta)
	velocity *= exp(-DECAY*delta)
	if absf(velocity) < 15.0:
		velocity = 0.0
		set_process(false)
