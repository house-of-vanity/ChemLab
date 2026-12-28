extends Button
const CHEM_INFO=preload("res://lab_chemical_info.gd")
var chemical_name=""
var chemical_phases:Array=[]
var chemical_volume=0.
## Reusable compact equipment/material tile. Labels and thumbnails never take
## pointer focus; the native Button remains the only clickable surface.
func setup(title:String,mark:Texture2D,formula:String="",hint:String=""):
	text="";tooltip_text=hint if not hint.is_empty() else title;accessibility_name=title
	custom_minimum_size=Vector2(74.,52.);size_flags_horizontal=Control.SIZE_EXPAND_FILL
	focus_mode=Control.FOCUS_ALL;clip_text=true
	add_theme_stylebox_override("normal",skin(Color("172832"),Color("36505e")))
	add_theme_stylebox_override("hover",skin(Color("25404b"),Color("80c5df")))
	add_theme_stylebox_override("pressed",skin(Color("245462"),Color("9ad8dc")))
	add_theme_stylebox_override("focus",skin(Color(0.,0.,0.,0.),Color("a5e9f4")))
	var col=VBoxContainer.new();col.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(col);col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,3);col.add_theme_constant_override("separation",1)
	var row=HBoxContainer.new();row.alignment=BoxContainer.ALIGNMENT_CENTER;row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_theme_constant_override("separation",2);col.add_child(row)
	var thumb=TextureRect.new();thumb.mouse_filter=Control.MOUSE_FILTER_IGNORE;thumb.texture=mark;thumb.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;thumb.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;thumb.custom_minimum_size=Vector2(27.,25.);row.add_child(thumb)
	if not formula.is_empty():
		var small=caption(formula,10,Color("a9e1ed"));small.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(small)
	var name_label=caption(title,12,Color("e1edf1"));name_label.custom_minimum_size.y=16.;col.add_child(name_label)
func caption(value:String,n:int,tint:Color)->Label:
	var l=Label.new();l.text=value;l.mouse_filter=Control.MOUSE_FILTER_IGNORE;l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;l.clip_text=true;l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",tint);return l
func skin(bg:Color,border:Color)->StyleBoxFlat:
	var s=StyleBoxFlat.new();s.bg_color=bg;s.border_color=border;s.set_border_width_all(1);s.set_corner_radius_all(5);s.content_margin_left=3.;s.content_margin_right=3.;s.content_margin_top=2.;s.content_margin_bottom=2.;return s

func set_chemical_info(name:String,phases:Array,volume:float):
	chemical_name=name;chemical_phases=phases.duplicate();chemical_volume=volume
	tooltip_text=name
func _make_custom_tooltip(_for_text:String)->Object:
	if chemical_name.is_empty():return null
	return CHEM_INFO.card(chemical_name,chemical_phases,chemical_volume,true)
