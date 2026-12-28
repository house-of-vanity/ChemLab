extends Range
## Compact numeric control: tap/click edits text; horizontal press-drag
## changes the validated Range value. GUI-started touches never reach camera.
const SCI=preload("res://lab_scientific_display.gd")
const DRAG_MOUSE=5.
const DRAG_TOUCH=8.
var suffix=""
var editable=true:
	set(v):
		editable=v
		if is_instance_valid(display):
			display.modulate.a=1. if v else .45
		if not v:cancel_drag()
var display:Label
var entry:LineEdit
var panel:Panel
var captured=false
var moved=false
var from_touch=false
var touch_index=-1
var start_x=0.
var start_value=0.
var ignore_mouse_until=0
var editing=false
var validating=false
var drag_increment=0.

func _ready():
	focus_mode=Control.FOCUS_ALL
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape=Control.CURSOR_HSIZE
	custom_minimum_size=Vector2(maxf(70.,custom_minimum_size.x),maxf(32.,custom_minimum_size.y))
	panel=Panel.new();panel.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style=StyleBoxFlat.new();style.bg_color=Color(.035,.065,.09,.90);style.border_color=Color(.32,.49,.55,.68);style.set_border_width_all(1);style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel",style)
	display=Label.new();display.add_theme_font_override("font",SCI.font());display.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;display.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;display.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(display);display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	entry=LineEdit.new();entry.add_theme_font_override("font",SCI.font());entry.alignment=HORIZONTAL_ALIGNMENT_CENTER;entry.select_all_on_focus=true;entry.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL;entry.max_length=24
	add_child(entry);entry.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);entry.hide()
	entry.text_submitted.connect(func(_text):finish_edit(true))
	entry.focus_exited.connect(func():finish_edit(true))
	entry.gui_input.connect(func(event):
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:entry.accept_event();finish_edit(false))
	value_changed.connect(func(_value):refresh_text())
	visibility_changed.connect(func():
		if not is_visible_in_tree():cancel_drag();finish_edit(false))
	refresh_text()

func _process(_delta):
	if is_instance_valid(display) and is_visible_in_tree() and not editing:refresh_text()

func formatted()->String:
	var number=String.num(value,8)
	if absf(step-roundf(step))<.0000001:number=SCI.fixed(value,0)
	return number+suffix

func refresh_text():
	if not is_instance_valid(display):return
	var next=formatted()
	if display.text!=next:display.text=next;accessibility_name="Numeric value "+next

func effective_increment()->float:
	# One drag pixel advances 1/4 of the configured precision or a modest
	# value-relative increment for large quantity ranges. The Range snaps it.
	if drag_increment>0.:return drag_increment
	return maxf(step*.25,absf(start_value)*.005)

func capture(x:float,touch:bool,index:int)->bool:
	if not editable or editing or captured or not is_visible_in_tree():return false
	captured=true;moved=false;start_x=x;start_value=value;from_touch=touch;touch_index=index
	return true

func move_capture(x:float):
	if not captured:return
	var d=x-start_x
	if absf(d)>=(DRAG_TOUCH if from_touch else DRAG_MOUSE):moved=true
	if moved:value=clampf(start_value+d*effective_increment(),min_value,max_value)

func end_capture(x:float,canceled=false):
	if not captured:return
	if not canceled:move_capture(x)
	var tap=not moved and not canceled
	var was_touch=from_touch
	cancel_drag()
	if was_touch:ignore_mouse_until=Time.get_ticks_msec()+300
	if tap:begin_edit()

func cancel_drag():
	captured=false;from_touch=false;touch_index=-1;moved=false

func begin_edit():
	if not editable or not is_instance_valid(entry) or editing:return
	editing=true;entry.text=str(value);display.hide();entry.show();entry.grab_focus();entry.select_all()

func finish_edit(commit:bool):
	if not editing or validating or not is_instance_valid(entry):return
	validating=true
	if commit:
		var text=entry.text.strip_edges().replace(",",".")
		if text.is_valid_float():
			var parsed=float(text)
			if is_finite(parsed):value=clampf(parsed,min_value,max_value)
	editing=false;entry.hide();display.show();refresh_text();validating=false

func _gui_input(event):
	if editing or not editable:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.device==InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec()<ignore_mouse_until:
			accept_event();return
		if event.pressed and capture(get_global_mouse_position().x,false,-1):accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ENTER or event.keycode==KEY_KP_ENTER:begin_edit();accept_event()
		elif event.keycode==KEY_LEFT or event.keycode==KEY_RIGHT:value=clampf(value+step*(1. if event.keycode==KEY_RIGHT else -1.),min_value,max_value);accept_event()

func _input(event):
	if not is_visible_in_tree() or editing or not editable:return
	if event is InputEventScreenTouch:
		if event.pressed and get_global_rect().has_point(event.position):
			if capture(event.position.x,true,event.index):get_viewport().set_input_as_handled()
		elif not event.pressed and captured and from_touch and event.index==touch_index:
			end_capture(event.position.x,event.canceled);get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and captured and from_touch and event.index==touch_index:
		move_capture(event.position.x);get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and captured and not from_touch:
		move_capture(event.position.x);get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and captured and not from_touch:
		end_capture(event.position.x);get_viewport().set_input_as_handled()
