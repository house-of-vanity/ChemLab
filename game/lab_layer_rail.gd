extends PanelContainer
## Fixed icon-only selector. The native buttons still own click/accessibility
## activation; a real touch that begins here instead owns a scrub gesture.
## Labels are non-interactive sibling controls, so animation never resizes the
## rail, steals camera gestures, or changes the selected simulation layer.

const REVEAL_HEIGHT=26.
const LABEL_SIZE=15
const FLASH_HOLD=.24
const FLASH_FADE=.82
const FLASH_TIME=FLASH_HOLD+FLASH_FADE
const MAX_REACH=34.
const ORDER=[0,1,2,3,7,4,5,6]
var buttons:Array[Button]=[]
var clips:Array[Control]=[]
var panels:Array[PanelContainer]=[]
var reveal:PackedFloat32Array=PackedFloat32Array()
var widths:PackedFloat32Array=PackedFloat32Array()
var normal_styles:Array[StyleBox]=[]
var bright:StyleBoxFlat
var touch_index=-1
var candidate=-1
var shown_candidate=-1
var hover_candidate=-1
var hover_suppressed=-1
var flash_candidate=-1
var flash_left=0.
var ignore_emulation_until=0
var selector:Callable
var overlay:Control
var selection_count=0

func _ready():
	set_process(false)

func configure(rows:Array[Button],names:Array,select_cb:Callable):
	buttons=rows;selector=select_cb
	bright=LabShell.tab_style(Color(.35,.235,.09,.96),Color.TRANSPARENT)
	overlay=Control.new();overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE;get_parent().add_child(overlay);overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reveal.resize(buttons.size());widths.resize(buttons.size())
	for i in buttons.size():
		var b=buttons[i]
		normal_styles.append(b.get_theme_stylebox("normal"))
		# Accessible name + descriptive tooltip survive the visual icon-only state.
		b.tooltip_text=str(names[i]);b.accessibility_name=str(names[i])
		var clip=Control.new();clip.mouse_filter=Control.MOUSE_FILTER_IGNORE;clip.clip_contents=false;overlay.add_child(clip);clip.hide();clips.append(clip)
		var panel=PanelContainer.new();panel.mouse_filter=Control.MOUSE_FILTER_IGNORE;clip.add_child(panel);panels.append(panel)
		var style=StyleBoxEmpty.new();style.content_margin_top=0.;style.content_margin_bottom=0.;style.content_margin_left=6.;style.content_margin_right=6.
		panel.add_theme_stylebox_override("panel",style)
		var label=Label.new();label.text=str(names[i]);label.add_theme_font_override("font",preload("res://lab_scientific_display.gd").font());label.add_theme_font_size_override("font_size",LABEL_SIZE);label.add_theme_color_override("font_color",Color("e3eef1"));label.add_theme_color_override("font_outline_color",Color("101b22"));label.add_theme_constant_override("outline_size",5);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;label.mouse_filter=Control.MOUSE_FILTER_IGNORE;panel.add_child(label)
		var font=label.get_theme_font("font")
		widths[i]=ceilf(font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,LABEL_SIZE).x+14.)
	visibility_changed.connect(_visibility_changed)

func _visibility_changed():
	if is_visible_in_tree():return
	cancel_scrub();hover_candidate=-1;flash_candidate=-1;flash_left=0.
	for clip in clips:clip.hide()
	reveal.fill(0.);paint_candidate(-1);set_process(false)

func nearest(point:Vector2,reach:float=0.)->int:
	if buttons.is_empty() or not get_global_rect().grow(reach).has_point(point):return -1
	var closest=INF;var result=-1
	for i in buttons.size():
		var rect=buttons[i].get_global_rect()
		if rect.has_point(point):return i
		var distance=rect.get_center().distance_squared_to(point)
		if distance<closest:closest=distance;result=i
	return result

func begin_scrub(index:int,point:Vector2)->bool:
	if touch_index>=0:return false
	var next=nearest(point)
	if next<0:return false
	touch_index=index;candidate=next;hover_candidate=-1;hover_suppressed=-1
	flash_candidate=-1;flash_left=0.;set_process(true)
	# Materialize the first fan-out frame even if release arrives this frame.
	_process(.025)
	return true

func drag_scrub(index:int,point:Vector2)->bool:
	if index!=touch_index:return false
	candidate=nearest(point,MAX_REACH);set_process(true)
	return true

func end_scrub(index:int,point:Vector2,canceled=false)->bool:
	if index!=touch_index:return false
	var next=-1 if canceled else nearest(point,MAX_REACH)
	touch_index=-1;candidate=-1;ignore_emulation_until=Time.get_ticks_msec()+300
	if next>=0 and selector.is_valid():selection_count+=1;selector.call(next)
	else:flash_candidate=-1;flash_left=0.
	set_process(true)
	return true

func cancel_scrub():
	if touch_index>=0:ignore_emulation_until=Time.get_ticks_msec()+300
	touch_index=-1;candidate=-1;set_process(true)

func flash(i:int):
	flash_candidate=i;flash_left=FLASH_TIME
	# A fast tap can press and release before the next rendered frame.
	# Seed the selected label immediately, then let it ease in, hold, and fade.
	if i>=0 and i<reveal.size():reveal[i]=maxf(.42,reveal[i])
	hover_suppressed=hover_candidate;set_process(true);_process(0.)

func hover_at(point:Vector2):
	if touch_index>=0:return
	var next=nearest(point)
	if next!=hover_candidate:
		hover_candidate=next;hover_suppressed=-1
		if next>=0:flash_candidate=-1;flash_left=0.
		set_process(true)

func _input(event):
	if not is_visible_in_tree():return
	if event is InputEventScreenTouch:
		var handled=begin_scrub(event.index,event.position) if event.pressed else end_scrub(event.index,event.position,event.canceled)
		if handled:get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		if drag_scrub(event.index,event.position):get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		if event.device==InputEvent.DEVICE_ID_EMULATION:
			# Consume only the desktop click synthesized from our captured touch.
			# Other model/touch inputs remain owned by the existing gesture router.
			if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and (touch_index>=0 or Time.get_ticks_msec()<ignore_emulation_until or nearest(event.position)>=0):
				get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion:hover_at(event.position)

func _notification(what:int):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_scrub();hover_candidate=-1;hover_suppressed=-1;flash_candidate=-1;flash_left=0.

func paint_candidate(next:int):
	if shown_candidate==next:return
	if shown_candidate>=0 and shown_candidate<buttons.size():buttons[shown_candidate].add_theme_stylebox_override("normal",normal_styles[shown_candidate])
	shown_candidate=next
	if next>=0 and next<buttons.size():buttons[next].add_theme_stylebox_override("normal",bright)

func _process(delta:float):
	if buttons.is_empty() or not is_visible_in_tree():set_process(false);return
	flash_left=maxf(0.,flash_left-delta)
	var flashing=flash_left>0.
	var flash_strength=smoothstep(0.,FLASH_FADE,flash_left)
	var scrub=touch_index>=0
	var hover=hover_candidate if hover_candidate!=hover_suppressed else -1
	var active=candidate if scrub else (hover if hover>=0 else (flash_candidate if flashing else -1))
	paint_candidate(active)
	var mode_order=ORDER.find(active)
	var grid=buttons[0].get_parent() as GridContainer
	var cols=grid.columns if grid!=null else 1
	var still_animating=flashing or flash_left>0.
	for i in buttons.size():
		var distance=absi(ORDER.find(i)-mode_order)
		var want=0.
		if active>=0:
			# A press fans out neighboring labels; the released selection stays
			# visible briefly and fades smoothly over roughly one second.
			want=1. if scrub or hover>=0 else (flash_strength if i==active else 0.)
		var blend=1.-exp(-delta*(32. if want<reveal[i] else 24.))
		reveal[i]=lerpf(reveal[i],want,blend)
		if absf(reveal[i]-want)<.012:reveal[i]=want
		else:still_animating=true
		var amount=reveal[i]
		var clip=clips[i];var panel=panels[i]
		clip.visible=amount>.01
		if not clip.visible:continue
		var center=buttons[i].get_global_rect().get_center()
		# When landscape uses two columns, each column has its own half-row
		# label position; labels stay to the left of the *whole* rail.
		var label_h=REVEAL_HEIGHT if cols==1 else 20.
		if cols>1:center.y+=(-1. if ORDER.find(i)%cols==0 else 1.)*10.
		var w=widths[i]
		clip.position=Vector2(maxf(2.,get_global_rect().position.x-w-4.),center.y-label_h*.5)
		clip.size=Vector2(w,label_h);panel.size=Vector2(w,label_h)
		# Animate by a few pixels only; do not crop neighboring option names.
		panel.position=Vector2((1.-amount)*6.,0.)
		var proximity=1./(1.+float(distance)*.55)
		var tint=Color("bacbd2").lerp(Color("e4edf0"),proximity)
		if i==active:tint=Color("ffd065")
		var label:Label=panel.get_child(0)
		if label.get_theme_color("font_color")!=tint:label.add_theme_color_override("font_color",tint)
		panel.modulate.a=amount*(.84+.16*proximity)
	if not still_animating and not scrub and hover<0:set_process(false)
