extends Node3D
const VIS=preload("res://lab_visuals.gd")
const BENCH_CONTROLS=preload("res://lab_bench_controls.gd")
const BENCH_PAPER=preload("res://lab_bench_paper.gd")
const NOTE_BINDINGS=preload("res://lab_note_bindings.gd")
const NOTE_INK=preload("res://lab_note_ink.gd")
const GEOM=preload("res://vessel_geometry.gd")
const WETTING=preload("res://lab_wetting.gd")
const PUDDLE=preload("res://lab_puddle.gd")
const ICON=preload("res://sandbox_icons.gd")
const CATALOG_TILE=preload("res://lab_catalog_tile.gd")
const CHEM_INFO=preload("res://lab_chemical_info.gd")
const NUMBER_FIELD=preload("res://lab_number_field.gd")
const GESTURES=preload("res://lab_gestures.gd")
const CAT=preload("res://molecule_catalog.gd")
const FLOW_INSPECT=preload("res://molecule_flow.gd")
const HISTORY=preload("res://lab_history.gd")
var lab_history=HISTORY.new()
const THROUGHPUT=preload("res://lab_throughput.gd")
var throughput_overlay
# Keep passive world labels available for future experiments, but off by default.
const WORLD_LABELS_ENABLED=false
const PRESETS=preload("res://sandbox_presets.gd")
const SCENARIO_UI=preload("res://lab_scenario_ui.gd")
const SCENARIO_STORE=preload("res://lab_scenario_store.gd")
var scenario_ui
const HOSE=preload("res://lab_hose.gd")
const PORT_GEOMETRY=preload("res://lab_ports.gd")
const PICKING=preload("res://lab_picking.gd")
const OUTLINE=preload("res://lab_outline.gd")
const LABWARE=preload("res://labware_models.gd")
const MOTION=preload("res://lab_motion.gd")
const HOSE_FLOW=preload("res://shaders/hose_flow.gdshader")
const PT_ATLAS=preload("res://lab_pt_atlas.gd")
const LIQUID_SHADER=preload("res://shaders/sandbox_liquid.gdshader")
const PHASE_FX=preload("res://lab_phase_effects.gd")
const OPTICAL=preload("res://lab_optical_profiles.gd")
const TUBE_CONTENT=preload("res://lab_tube_content.gd")
const COMPOSITION=preload("res://lab_composition.gd")
const SOLID_RENDER=preload("res://lab_solid_render.gd")
const PARTICLE_SUSPENSION=preload("res://lab_particle_suspension.gd")
const FLUORESCENCE=preload("res://lab_fluorescence_view.gd")
const SURFACE_ACTIVITY_FX=preload("res://lab_surface_activity.gd")
const WALL_GAME_VIEW=preload("res://lab_wall_game_view.gd")
var wall_game_visible=false
const SURFACE=preload("res://lab_surface_temperature.gd")
const JET_FOIL=preload("res://lab_jet_foil.gd")
const LAYER_RAIL=preload("res://lab_layer_rail.gd")
const PLATFORM=preload("res://lab_platform.gd")
const LAYERED_VISUAL=preload("res://lab_layered_liquid.gd")
const PLATFORM_PART=6
const FIXED_PLATFORM=1000000
const FIXED_PLATFORM_POS=Vector3(0.,0.,-2.95)
const FIXED_PLATFORM_SIZE=Vector2(14.8,3.9)
const FIXED_PLATFORM_HEIGHT=1.55
const TYPES=["Beaker","Round flask","Test tube","Receiver","Condenser","Staged column","Platform","Tall mixer","Open tray"]
const PART_ICONS=["beaker","flask","tube","receiver","condenser","condenser","platform","tube","beaker"]
const LAYERS=["NORMAL","Composition","pH","Temperature","Gas pressure","Motion","Phases","Surface Temperature"]
const LAYER_SHORT=["NORMAL","COMP.","pH","TEMP.","GAS P.","MOTION","PHASES","SURF. °C"]
const LAYER_ICONS=["normal","composition","ph","temperature","pressure","motion","phases","surface_temperature"]
const GAS=Color("70c7e6")
const LIQUID=Color("e9b36b")
const GREEN=Color("78d7b0")
const CATEGORY={
 "Solvents":["Water","Ethanol","Acetone","THF","Diethyl ether","Toluene","Benzene","Glycerol","Silicone oil","Ethyl acetate"],
 "Acids / bases":["Hydrochloric acid","Sulfuric acid","Acetic acid","Sodium hydroxide","Phenol","EDTA","Glycine","Citric acid","Bromothymol blue"],
 "Solids":["Sodium chloride","Iron","Magnesium","Iodine","Aluminium chloride"],
 "Carbonyls / organics":["Acetone","Acetaldehyde","Benzaldehyde","Ethyl acetoacetate","Bromobenzene","Bromoethane","Allyl bromide","Benzalacetone","Dibenzalacetone"],
 "Gases":["Oxygen","Nitrogen","Argon","Carbon dioxide","Ammonia","Methyl chloride"]
}
var world
var jet_foil:Node3D
var jet_drag=false
var jet_power_drag=false
var jet_control=0
var jet_control_anchor=Vector2.ZERO
var jet_touch=false
var camera:Camera3D
var object_outline:MeshInstance3D
var equipment_outline:MeshInstance3D
var equipment_outline_tick=1.
var outline_hit:Dictionary={}
var nodes:Dictionary={}
var rows:Array=[]
var positions:Dictionary={}
var pipes:Node3D
var hose_nodes:Dictionary={}
var ghost:MeshInstance3D
var selected=-1
var placement=-1
var platforms:Dictionary={}
var next_platform_id=0
var selected_platform=-1
var platform_drag=-1
var platform_remove_button:Button
var visual_variant_button:Button
var dose_target_picker:OptionButton
var dose_conversion:Label
var dose_feedback:Label
var dose_target_ids:Array=[]
var tool=0
var first_port=Vector2i(-1,-1)
var port_hover_tick=0.
var port_hover_id=Vector2i(-1,-1)
var dragging=false
var drag_anchor=Vector2.ZERO
var drag_offset=Vector3.ZERO
var pour_source=-1
var atmosphere_badge:Label
var air_controls:HBoxContainer
var gestures=GESTURES.new()
var touch_move_id=-1 # Armed vessel only, not a candidate.
const TOUCH_OUTLINE_DELAY_MS=150
const TOUCH_MOVE_HOLD_MS=780
const MOUSE_MOVE_HOLD_MS=350
const MOUSE_POINTER_ID=-100
var mouse_world_gesture=false
var world_touch_mouse_until=0
var diagnostic_world_press=false
var touch_hold_kind=""
var touch_hold_id=-1
var touch_hold_started=0
var touch_hold_mesh:Node3D
var touch_hold_armed=false
var touch_valve=-1
var flow_hold_target:Dictionary={}
var flow_hold_point=Vector2.ZERO
var flow_hold_since=0
var flow_hold_consumed=false
# A control owns its original pointer until release; camera cannot steal it.
var control_capture=""
var control_part=-1
var control_note=Vector2i(-1,-1)
var control_press=Vector2.ZERO
var suppress_camera_until_release=false
var left_panel:PanelContainer
var right_panel:PanelContainer
var toolbar_panel:PanelContainer
var footer_panel:PanelContainer
var mobile_dock:PanelContainer
var mobile_drawer=-1
var drawer_buttons:Array[Button]=[]
var workbench_toggle:Button
var workbench_header_close:Button
var left_scroll:ScrollContainer
var catalog_shell:VBoxContainer
var catalog_sticky:VBoxContainer
var catalog_filter_row:HBoxContainer
var catalog_inline_filters:HBoxContainer
var catalog_header:Label
var catalog_utilities:HBoxContainer
var catalog_chem_title:Control
var catalog_chem_separator:Control
var catalog_part_title:Label
var dose_close:Button
var dose_open=false
var chem_info_dialog:AcceptDialog
var chem_info_content:VBoxContainer
var catalog_touch_index=-1
var catalog_touch_start=Vector2.ZERO
var catalog_touch_last=Vector2.ZERO
var catalog_touch_time=0
var catalog_touch_tile:Button
var catalog_touch_moved=false
var catalog_ignore_emulation_until=0
var parts_panel:VBoxContainer
var chem_panel:VBoxContainer
var desktop_sections:VBoxContainer
var drawer_tween:Tween
var workspace_open=false
var right_press=Vector2.ZERO
var right_armed=false
var right_dragged=false
var right_orbit_anchor=Vector3.ZERO
var mouse_pan_depth=8.
var camera_focus_tween:Tween
var home_view_button:Button
var uv_toggle_button:Button
var visible_lamp_button:Button
var fluorescence_refresh_clock=0.
var last_touch_focus_id=-1
var last_touch_focus_time=-10000
var last_touch_focus_pos=Vector2.ZERO
var tool_cancel:Button
var reset_button:Button
var rate_box
var open_fit=0.
var zoom=12.0
var yaw=.05
var pitch=.55
var grid_lines:Node3D
var pivot=Vector3.ZERO
var paused=false
var render_warmup_hold=false
var render_cpu_profile:Dictionary={}
var pending_visual_rows:Array=[]
var cinematic_active=false
var outline_last_point=Vector2.INF
var outline_last_camera=Transform3D.IDENTITY
var outline_last_ms=0
var outline_last_nodes=-1
var outline_last_tool=-1
const MAX_RATE=60.
const MODEL_STEP=.10
const MAX_MODEL_BACKLOG=6.
const MAX_MODEL_STEPS=60
const STEP_BUDGET_US=6000
var rate=1.
var accumulator=0.
var animation_rate=1.
var animation_credit=0.
var budget_limited=false
var refresh=0.
var last_tick=0.
var view_layer=0
var vessel_view_pins:Dictionary={} # String vessel IDs for JSON round trips.
var link_view_pins:Dictionary={}
var ui_loading=false
var layer_rail:PanelContainer
var layer_grid:GridContainer
var layer_rows:Array[Button]=[]
var palette_tabs:TabContainer
var categories:OptionButton
var search:LineEdit
var materials:GridContainer
var part_grid:GridContainer
var material_tiles:Dictionary={}
var material_group=ButtonGroup.new()
var dose_card:PanelContainer
var catalog_count:Label
var note_add_button:Button
var material_icon:TextureRect
var material_name:Label
var amount
var unit:OptionButton
var phase:OptionButton
var add_button:Button
var take_button:Button
var selection_title:Label
var summary:Label
var inventory:RichTextLabel
var closure:OptionButton
var heater:CheckButton
var heat_row:HBoxContainer
var equipment_drag=Vector2i(-1,-1)
var equipment_anchor=Vector2.ZERO
var equipment_touch=false
var temperature
var stirrer:CheckButton
var stir_power:HSlider
var reaction:CheckButton
var destinations:OptionButton
var transfer_amount
var transfer_preview:Label
var transfer_fit=0.
var transfer_all=0.
var link_select:OptionButton
var link_controls:VBoxContainer
var gesture_help:Label
var pump_rate
var notice:Label
var feedback:Label
var feedback_until_ms:int=0
var play_button:Button
var legend:Label
var selected_material="Water"
var pump_button:Button
var inspector_tabs:TabContainer
var selected_badge:Label
var add_target:Label
var presets:Array=PRESETS.all()
var preset_select:OptionButton
var preset_label:Label
# Persistence supplies the connection; the layout owns the save control.
signal save_requested
var save_button:Button
var save_pulse:Tween
var save_dirty=false
var save_ready=false
func set_save_state(dirty:bool):
	if not is_instance_valid(save_button) or (save_ready and dirty==save_dirty):return
	save_ready=true;save_dirty=dirty;save_button.show();save_button.disabled=false
	if is_instance_valid(save_pulse):save_pulse.kill()
	save_button.modulate=Color.WHITE
	if dirty:
		save_pulse=create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		save_pulse.tween_property(save_button,"modulate",Color("83e5a5"),.55)
		save_pulse.tween_property(save_button,"modulate",Color.WHITE,.55)
	position_mode_rail.call_deferred()
var sticky_layer:Control
var notes:Array=[]
var note_cards:Array=[]
var note_visuals:Array=[]
var note_viewports:Array=[]
var note_edits:Array=[]
var note_templates:Array=[]
var note_live_labels:Array=[]
var note_live_tick:int=0
var note_ink_tick:int=0
var note_bind_vessel:OptionButton
var note_bind_field:OptionButton
var note_bind_material:OptionButton
var note_actions:Array=[]
var note_placement=-1
var note_edit=-1
var note_dialog:ConfirmationDialog
var note_text:TextEdit
var note_button_text:LineEdit
var note_kind:OptionButton
var note_target:OptionButton
var note_material:OptionButton
var note_phase:OptionButton
var note_amount
var note_units:OptionButton
var note_controls:VBoxContainer
var note_dose_row:HBoxContainer
var note_equipment_row:VBoxContainer
var note_heat:CheckButton
var note_temperature
var note_stir:CheckButton
var note_stir_power
var note_air:OptionButton
var note_jet:CheckButton
var note_error:Label
var note_target_label:Label
var flow_jobs:Array=[]
var flow_visuals:Array=[]
var transfer_dialog:ConfirmationDialog
var transfer_mode:OptionButton
var transfer_mode_hint:Label
var pan_drag=false
var popup_target=-1
var note_drag=-1
var vent_drag=-1
var vent_anchor=Vector2.ZERO
var vent_plane=Plane()
var vent_grab_offset=Vector3.ZERO
var vent_dragged=false
var vent_began_open=false
const VENT_PULL_PIXELS=12.
const VENT_SNAP_PIXELS=27.
const VENT_SETTLE_SPEED=20.
var local_probe=Vector2i(-1,-1)
const NEAR_SIZE=5
const NEAR_EXTENT=1.4
var active_preset=0
var batch_preset=false
const ASSETS=preload("res://lab_assets.gd")

func _ready():
	if not ClassDB.class_exists("SandboxWorld"):
		push_error("SandboxWorld extension missing");get_tree().quit(2);return
	if LabShell.sandbox_world==null:
		LabShell.sandbox_world=ClassDB.instantiate("SandboxWorld")
		LabShell.sandbox_positions={}
	world=LabShell.sandbox_world
	vessel_view_pins=LabShell.sandbox_vessel_pins;link_view_pins=LabShell.sandbox_link_pins
	positions=LabShell.sandbox_positions
	notes=LabShell.sandbox_notes
	active_preset=LabShell.sandbox_preset
	build_world()
	for p in LabShell.sandbox_platforms.duplicate(true):make_platform(experiment_vector3(p["pos"]),Vector2(p["size"][0],p["size"][1]),float(p["height"]),int(p["id"]))
	build_ui()
	LabShell.compact_layout_changed.connect(apply_compact)
	apply_compact(LabShell.compact_layout)
	Input.use_accumulated_input=false
	rows=world.snapshots()
	var args=OS.get_cmdline_user_args()
	var fixture="--sandbox-smoke" in args or "--sandbox-preview" in args or "--sandbox-shape-smoke" in args or "--sandbox-condenser-preview" in args
	if rows.is_empty() and not LabShell.sandbox_initialized and fixture:
		LabShell.sandbox_initialized=true
		var a=place_vessel(0,Vector3(-1.7,0,0))
		place_vessel(1,Vector3(1.7,0,0))
		world.dose(a,"Water",0,100./world.molar_volume("Water"))
		choose_vessel(a)
	else:
		for d in rows:build_vessel(int(d["id"]),int(d["kind"]),positions.get(int(d["id"]),Vector3.ZERO))
		if not rows.is_empty():choose_vessel(int(rows[0]["id"]))
		elif not LabShell.sandbox_initialized and not fixture and not "--sandbox-touch-smoke" in args and not "--sandbox-preset-smoke" in args:
			load_preset(PRESETS.THIN_FILM_SHOWCASE if "--thin-film-preview" in args else PRESETS.SOAP_BUBBLES if "--soap-preview" in args else PRESETS.FOAM_SHOWCASE if "--foam-preview" in args else PRESETS.POTASSIUM_SHOWCASE if "--potassium-preview" in args else PRESETS.LAYERED_SHOWCASE if "--layered-showcase-preview" in args else PRESETS.CONDENSATION_SHOWCASE if "--condensation-preview" in args else PRESETS.BUBBLE_SHOWCASE if "--bubble-showcase-preview" in args else PRESETS.SURFACE_ACTIVITY if ("--surface-activity-preview" in args or OS.has_feature("web")) else PRESETS.PROVENANCE if "--provenance-preview" in args else PRESETS.ACYL_REFERENCE if "--acyl-preview" in args else PRESETS.REACTION_CONTACT if "--reaction-contact-preview" in args else PRESETS.CONNECTED) # Fresh session.
			set_layer(0 if "--thin-film-preview" in args or "--soap-preview" in args or OS.has_feature("web") or "--foam-preview" in args or "--potassium-preview" in args or "--layered-showcase-preview" in args or "--condensation-preview" in args or "--bubble-showcase-preview" in args or "--surface-activity-preview" in args or "--provenance-preview" in args or "--acyl-preview" in args else 2 if "--reaction-contact-preview" in args else 5) # Initial diagnostic view.
			print("LAB_LAYER ",view_layer," ",LAYERS[view_layer])
	preset_select.select(preset_select.get_item_index(active_preset))
	rebuild_notes()
	refresh_world(true)
	LabShell.visual_mode_changed.connect(func(on):set_layer(0 if on else 1))
	LabShell.sandbox_initialized=true
	scenario_ui=SCENARIO_UI.new();scenario_ui.setup(self,preset_select);scenario_ui.mark_clean()
	if PT_ATLAS.installed_desktop() and "--renderer-resume" in args and FileAccess.file_exists("user://renderer-resume.json"):
		var resume=JSON.parse_string(FileAccess.get_file_as_string("user://renderer-resume.json"))
		if resume is Dictionary:
			var error=restore_experiment_scene(resume)
			if error.is_empty():
				var handoff:Variant=resume.get("renderer_handoff",{})
				if handoff is Dictionary:
					if handoff.get("paused") is bool:paused=handoff["paused"];play_button.icon=ICON.icon("play" if paused else "pause")
					if experiment_number(handoff.get("rate"),.05,MAX_RATE):set_rate(float(handoff["rate"]))
					if experiment_vector(handoff.get("pivot"),32.) and experiment_number(handoff.get("zoom"),.1,100.) and experiment_number(handoff.get("yaw"),-10000.,10000.) and experiment_number(handoff.get("pitch"),-PI,PI):
						pivot=experiment_vector3(handoff["pivot"]);zoom=float(handoff["zoom"]);yaw=float(handoff["yaw"]);pitch=float(handoff["pitch"]);update_camera()
				print("LAB_RENDERER_HANDOFF_RESTORED vessels=",nodes.size()," paused=",paused," rate=",rate)
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://renderer-resume.json"));message("Renderer changed; your experiment was restored.")
			else:message("Could not restore renderer handoff; saved copy remains: "+error)
	if OS.has_feature("web"):LabShell.notify_lab_playable.call_deferred(self)
	elif not OS.has_feature("web") and (PT_ATLAS.installed_desktop() or "--raytrace-preview" in args or "--nvidia-pt-preview" in args):
		rt_preview=load("res://lab_rt_preview.gd").new();add_child(rt_preview);rt_preview.build(self,rt_environment)
		if "--rt-crystal-check" in args:rt_crystal_check.call_deferred()
		if "--azeotrope-preview" in args:rt_azeotrope_preview.call_deferred()
		if "--rt-settings-check" in args:rt_settings_check.call_deferred()
		if "--rt-vortex-check" in args:rt_vortex_check.call_deferred()
		if "--rt-runoff-check" in args:rt_runoff_check.call_deferred()
		if "--rt-surface-activity-check" in args:rt_surface_activity_check.call_deferred()
		if "--rt-optical-medium-check" in args:rt_optical_medium_check.call_deferred()
	if nodes.is_empty():message("Choose glassware from Parts to begin.")
	if "--foam-check" in args:foam_showcase_check.call_deferred()
	if "--thin-film-smoke" in args:thin_film_smoke.call_deferred()
	if "--solid-material-check" in args:solid_material_check.call_deferred()
	if "--condensate-material-check" in args:condensate_material_check.call_deferred()
	if "--condensate-boiloff-check" in args:condensate_boiloff_check.call_deferred()
	if "--reaction-card-smoke" in args:reaction_card_smoke.call_deferred()
	if "--provenance-smoke" in args:provenance_smoke.call_deferred()
	if "--surface-activity-smoke" in args:surface_activity_smoke.call_deferred()
	if "--sandbox-meniscus-smoke" in args:meniscus_smoke.call_deferred()
	if "--sandbox-curated-smoke" in args:curated_showcase_smoke.call_deferred()
	if "--sandbox-curated-visual" in args:curated_showcase_visual.call_deferred()
	if "--sandbox-wall-game-smoke" in args:wall_game_smoke.call_deferred(false)
	if "--sandbox-wall-game-visual" in args:wall_game_smoke.call_deferred(true)
	if "--sandbox-meniscus-visual" in args:meniscus_visual.call_deferred()
	if "--fluorescence-smoke" in args:fluorescence_smoke.call_deferred(false)
	if "--fluorescence-visual" in args:fluorescence_smoke.call_deferred(true)
	if "--optical-medium-smoke" in args:optical_medium_smoke.call_deferred()
	if "--dose-units-smoke" in args:dose_units_smoke.call_deferred()
	if "--dose-impact-smoke" in args:dose_impact_smoke.call_deferred()
	if "--sandbox-smoke" in args:smoke.call_deferred()
	elif "--sandbox-preview" in args:preview.call_deferred()
	elif "--sandbox-shape-smoke" in args:shape_smoke.call_deferred()
	elif "--sandbox-condenser-preview" in args:condenser_preview.call_deferred()
	elif "--sandbox-touch-smoke" in args:touch_smoke.call_deferred()
	elif "--sandbox-camera-smoke" in args:camera_navigation_smoke.call_deferred()
	elif "--sandbox-history-smoke" in args:history_smoke.call_deferred()
	elif "--sandbox-platform-smoke" in args:platform_smoke.call_deferred()
	elif "--sandbox-condensation-field-smoke" in args:condensation_field_smoke.call_deferred()
	elif "--sandbox-physical-visual-smoke" in args:physical_visual_smoke.call_deferred()
	elif "--open-tray-smoke" in args:open_tray_smoke.call_deferred()
	elif "--sandbox-bubble-registry-smoke" in args:bubble_registry_smoke.call_deferred()
	elif "--sandbox-bubble-showcase-smoke" in args:bubble_showcase_smoke.call_deferred()
	elif "--sandbox-bubble-cap-smoke" in args:bubble_cap_smoke.call_deferred()
	elif "--sandbox-lamp-hold-smoke" in args:lamp_hold_smoke.call_deferred()
	elif "--sandbox-touch-hold-smoke" in args:touch_hold_smoke.call_deferred()
	elif "--sandbox-group-outline-smoke" in args:group_outline_smoke.call_deferred()
	elif "--sandbox-potassium-showcase-smoke" in args:potassium_showcase_smoke.call_deferred()
	elif "--sandbox-control-capture-smoke" in args:control_capture_smoke.call_deferred()
	elif "--sandbox-stopper-smoke" in args:stopper_smoke.call_deferred()
	elif "--sandbox-preset-smoke" in args:preset_smoke.call_deferred()
	elif "--sandbox-connected-smoke" in args:connected_smoke.call_deferred()
	elif "--sandbox-live-note-smoke" in args:live_note_smoke.call_deferred()
	elif "--sandbox-throughput-smoke" in args:throughput_smoke.call_deferred()
	elif "--sandbox-throughput-preview" in args:throughput_preview.call_deferred()
	elif "--sandbox-startup-smoke" in args:startup_smoke.call_deferred()
	elif "--sandbox-source-setting-smoke" in args:source_setting_smoke.call_deferred()
	elif "--sandbox-solid-smoke" in args:solid_smoke.call_deferred()
	elif "--sandbox-review-smoke" in args:review_smoke.call_deferred()
	elif "--sandbox-review-preview" in args:review_preview.call_deferred()
	elif "--sandbox-composition-smoke" in args:composition_smoke.call_deferred()
	elif "--sandbox-composition-preview" in args:composition_preview.call_deferred()
	elif "--sandbox-toy-preview" in args:toy_preview.call_deferred()
	elif "--sandbox-toy-smoke" in args:toy_smoke.call_deferred()
	elif "--sandbox-motion-smoke" in args:motion_smoke.call_deferred()
	elif "--sandbox-motion-preview" in args:motion_preview.call_deferred()
	elif "--sandbox-flow-readability-smoke" in args:flow_readability_smoke.call_deferred()
	elif "--sandbox-valve-smoke" in args:valve_smoke.call_deferred()
	elif "--sandbox-passive-connection-smoke" in args:passive_connection_smoke.call_deferred()
	elif "--sandbox-valve-preview" in args:valve_preview.call_deferred()
	elif "--sandbox-transit-smoke" in args:transit_smoke.call_deferred()
	elif "--sandbox-inspector-v3-smoke" in args:inspector_v3_smoke.call_deferred()
	elif "--sandbox-flow-inspector-smoke" in args:flow_inspector_smoke.call_deferred()
	elif "--sandbox-layered-liquid-smoke" in args:layered_liquid_smoke.call_deferred()
	elif "--sandbox-layer-smoke" in args:layer_smoke.call_deferred()
	elif "--sandbox-layer-dashboard-smoke" in args:layer_dashboard_smoke.call_deferred()
	elif "--sandbox-registry-smoke" in args:registry_smoke.call_deferred()
	elif "--sandbox-view-pin-smoke" in args:view_pin_smoke.call_deferred()
	elif "--sandbox-catalog-smoke" in args:catalog_smoke.call_deferred()
	elif "--sandbox-mobile-catalog-smoke" in args:mobile_catalog_smoke.call_deferred()
	elif "--sandbox-layer-scrub-smoke" in args:layer_scrub_smoke.call_deferred()
	elif "--sandbox-card-actions-smoke" in args:card_actions_smoke.call_deferred()
	elif "--sandbox-workspace-smoke" in args:workspace_smoke.call_deferred()
	elif "--sandbox-speed-smoke" in args:speed_smoke.call_deferred()
	elif "--sandbox-transit-preview" in args:transit_preview.call_deferred()
	elif "--sandbox-bench-smoke" in args:bench_smoke.call_deferred()
	elif "--sandbox-equipment-hit-smoke" in args:equipment_hit_smoke.call_deferred()
	elif "--sandbox-field-smoke" in args:field_smoke.call_deferred()
	elif "--sandbox-surface-smoke" in args:surface_smoke.call_deferred()
	elif "--sandbox-port-smoke" in args:port_smoke.call_deferred()
	elif "--sandbox-jet-smoke" in args:jet_smoke.call_deferred()
	elif "--sandbox-pick-smoke" in args:pick_smoke.call_deferred()
	elif "--scenario-save-write" in args:scenario_save_smoke.call_deferred(true)
	elif "--scenario-save-read" in args:scenario_save_smoke.call_deferred(false)

func mat(c:Color,rough=.37)->StandardMaterial3D:
	var m=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;return m
func add_mesh(parent:Node3D,g:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var n=MeshInstance3D.new();n.mesh=g;n.position=p;n.material_override=m;parent.add_child(n);return n
func box(parent:Node3D,size:Vector3,p:Vector3,m:Material)->MeshInstance3D:
	return add_mesh(parent,ASSETS.box(size),p,m)
# Rounded, tapered molded stopper; stem extends below the mouth.
func crystal_material(substance:String)->StandardMaterial3D:
	var m=mat(Color(.91,.96,1.,.24),.12)
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.refraction_enabled=true;m.refraction_scale=.045
	m.set_meta("rt_crystal_ior",1.544 if substance=="Sodium chloride" else 1.56 if substance=="Sucrose" else 1.495)
	if substance=="Sucrose":m.albedo_color=Color(.99,.97,.88,.31);m.roughness=.15
	elif substance=="Potassium sulfate":m.albedo_color=Color(.94,.99,.97,.19);m.roughness=.095
	return m
func rubber_stop(parent:Node3D,r:float,h:float,insert:float,p:Vector3,c:Color,bore:PackedVector2Array=PackedVector2Array())->MeshInstance3D:
	var shape=PackedVector2Array([Vector2(-insert,r*.68),Vector2(-insert+.012,r*.76),Vector2(-.012,r*.86),Vector2(0.,r*.91),Vector2(h*.18,r),Vector2(h*.76,r),Vector2(h*.95,r*.93),Vector2(h,r*.80)])
	if not bore.is_empty():shape=LABWARE.sealed_cap_profile(bore,p.y,r,h,insert)
	var rubber=mat(c,.63);rubber.set_meta("rt_rubber",true);rubber.albedo_texture=RENDER_ROOM.RUBBER;rubber.uv1_triplanar=true;rubber.uv1_scale=Vector3(11.,11.,11.);RENDER_ROOM.AUTHORED.apply_standard(rubber,"rubber_plastic",5.,.26)
	return add_mesh(parent,GEOM.lathe_static(shape,true,true),p,rubber)
func cyl(parent:Node3D,r:float,h:float,p:Vector3,m:Material,open=false)->MeshInstance3D:
	return add_mesh(parent,ASSETS.cylinder(r,h,48,open),p,m)
func sphere(parent:Node3D,r:float,p:Vector3,m:Material)->MeshInstance3D:
	return add_mesh(parent,ASSETS.sphere(r),p,m)
func ring(parent:Node3D,r:float,p:Vector3,m:Material)->MeshInstance3D:
	return add_mesh(parent,ASSETS.torus(maxf(.01,r-.023),r+.027),p,m)
func text3(parent:Node3D,t:String,p:Vector3,px=.006)->Label3D:
	var n=Label3D.new();n.text=t;n.position=p;n.pixel_size=px;n.font_size=24;n.billboard=BaseMaterial3D.BILLBOARD_ENABLED;n.outline_size=8;n.outline_modulate=Color("#101c25");parent.add_child(n);return n
const RENDER_ROOM=preload("res://lab_render_room.gd")
var rt_preview:Node
var rt_environment:WorldEnvironment
const BENCH_TOY=preload("res://lab_bench_toy.gd")
var bench_toy:Node3D
var render_room:Node3D
func build_world():
	var env=WorldEnvironment.new();var e=Environment.new();env.environment=e;add_child(env);rt_environment=env
	render_room=RENDER_ROOM.new();render_room.name="Laboratory room";add_child(render_room);render_room.build(e)
	var fixed=PLATFORM.new();add_child(fixed);fixed.position=FIXED_PLATFORM_POS;fixed.build(FIXED_PLATFORM,FIXED_PLATFORM_SIZE,FIXED_PLATFORM_HEIGHT);fixed.name="Immutable laboratory riser";platforms[FIXED_PLATFORM]=fixed;sync_platform_layout()
	bench_toy=BENCH_TOY.new();render_room.rear.add_child(bench_toy)
	# The right lower shelf has a free end beyond the reagent bottles.
	bench_toy.position=Vector3(6.43,2.093,-5.04);bench_toy.scale=Vector3.ONE*.72;bench_toy.build()
	camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_PERSPECTIVE;camera.fov=44.;camera.current=true;add_child(camera);update_camera()
	object_outline=OUTLINE.new();add_child(object_outline)
	equipment_outline=OUTLINE.new();add_child(equipment_outline)
	# Fine placement guide only when constructing; normal view is a lab bench.
	grid_lines=Node3D.new();add_child(grid_lines)
	var line=mat(Color("5b6b70"))
	for x in range(-8,9):box(grid_lines,Vector3(.009,.006,10.),Vector3(x,-.043,0),line)
	for z in range(-5,6):box(grid_lines,Vector3(16.,.006,.009),Vector3(0,-.043,z),line)
	grid_lines.hide()
	pipes=Node3D.new();add_child(pipes)
	var g=BoxMesh.new();g.size=Vector3(1.65,.04,1.65);ghost=add_mesh(self,g,Vector3.ZERO,VIS.liquid(Color(.33,.94,.65,.45)));ghost.hide()
func configure_camera_fade(root_node:Node):
	for mesh_node in root_node.find_children("*","MeshInstance3D",true,false):
		var mesh=mesh_node as MeshInstance3D
		if mesh==null:continue
		var mat=mesh.material_override
		if mat is BaseMaterial3D:
			if mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
				mat.distance_fade_mode=BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER;mat.distance_fade_min_distance=.16;mat.distance_fade_max_distance=.80
		elif mat==null and mesh.mesh!=null:
			for i in mesh.mesh.get_surface_count():
				var sm=mesh.get_active_material(i)
				if sm is BaseMaterial3D and sm.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
					sm.distance_fade_mode=BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER;sm.distance_fade_min_distance=.16;sm.distance_fade_max_distance=.80

const CAMERA_MIN=Vector3(-7.48,-1.2,-5.04)
const CAMERA_MAX=Vector3(8.1,3.0,5.8)
const CAMERA_MIN_ZOOM=1.12
const CAMERA_EYE_MIN_X=-8.58
const CAMERA_EYE_MIN_Z=-5.24
func rear_camera_offset()->float:
	return render_room.rear.position.z if is_instance_valid(render_room) and is_instance_valid(render_room.rear) else 0.
func camera_lower_bound()->Vector3:
	return CAMERA_MIN+Vector3(0.,0.,rear_camera_offset())
func constrain_camera():
	pivot=pivot.clamp(camera_lower_bound(),CAMERA_MAX)
	zoom=clampf(zoom,CAMERA_MIN_ZOOM,26.)
func update_camera():
	constrain_camera()
	var facing=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	# Keep the camera on the orbit ray, but stop it before the solid rear/left
	# walls. Preserve desired radius while turning so the full orbit stays usable.
	var radius=zoom
	if facing.x<-.0001:radius=minf(radius,(CAMERA_EYE_MIN_X-pivot.x)/facing.x)
	if facing.z<-.0001:radius=minf(radius,(CAMERA_EYE_MIN_Z+rear_camera_offset()-pivot.z)/facing.z)
	if facing.x>.0001:radius=minf(radius,(8.58-pivot.x)/facing.x)
	if facing.z>.0001:radius=minf(radius,(21.9-pivot.z)/facing.z)
	if facing.y>.0001:radius=minf(radius,(12.9-pivot.y-.85)/facing.y)
	camera.position=pivot+facing*maxf(.20,radius)+Vector3.UP*.85;camera.look_at(pivot+Vector3.UP*.85,Vector3.UP)
	if render_room!=null:render_room.update_view(camera.global_position)
	if WORLD_LABELS_ENABLED and is_instance_valid(throughput_overlay):throughput_overlay.orient(camera)
func dimensions(kind:int)->Vector2:
	return [Vector2(.92,2.15),Vector2(1.02,2.55),Vector2(.40,2.35),Vector2(.75,2.15),Vector2(1.42,2.38),Vector2(.42,4.0),Vector2(2.4,1.3),Vector2(.38,5.25),Vector2(2.0,1.90)][kind]
func stand_foot(root:Node3D,p:Vector3,size:Vector2,metal:Material):
	var coating=RENDER_ROOM.solid(Color("#46575a"),.48)
	box(root,Vector3(size.x,.075,size.y),p+Vector3.UP*.045,coating)
	box(root,Vector3(size.x*.94,.022,size.y*.94),p+Vector3.UP*.087,metal)
	for sx in [-1.,1.]:
		for sz in [-1.,1.]:
			cyl(root,.026,.008,p+Vector3(sx*size.x*.39,.103,sz*size.y*.39),metal)

func build_vessel(id:int,kind:int,pos:Vector3):
	var root=Node3D.new();add_child(root);root.position=pos
	var d=dimensions(kind);var r=d.x;var h=d.y
	var glass=RENDER_ROOM.glass(Color(.91,.97,1.,.040),.54 if kind==5 else .48);root.set_meta("render_glass_material",glass);var metal=RENDER_ROOM.metal(Color("b5c3c6"),.18)
	if PT_ATLAS.active():glass.set_shader_parameter("glass_wall_thickness",LABWARE.thickness(kind,r));glass.set_shader_parameter("glass_wall_radius",r);glass.set_shader_parameter("glass_seed",float((id*167+kind*31+13)%997)*.017)
	var profile=LABWARE.inner_profile(kind,r,h)
	var outer=LABWARE.outer_profile(kind,r,h)
	var rim_radius=float(outer[outer.size()-1].y);var imported=false
	var vessel:MeshInstance3D
	var condensate:MeshInstance3D=null
	var outline_internal:Array=[]
	var condenser_vapor:MeshInstance3D=null;var condenser_liquid:MeshInstance3D=null
	if kind==5:
		vessel=LABWARE.build_shell(root,kind,r,h,glass)
		# Open ring packing (not impervious decorative plates) and stand.
		for i in 8:outline_internal.append(ring(root,.34,Vector3(0,1.20+i*.35,0),metal))
		stand_foot(root,Vector3.ZERO,Vector2(1.2,.75),metal)
		cyl(root,.055,3.6,Vector3(.66,1.8,.29),metal)
		for y in [1.25,3.5]:box(root,Vector3(.60,.065,.09),Vector3(.40,y,.29),metal)
	elif kind==4:
		var direction=PORT_GEOMETRY.condenser_axis()
		var jacket=RENDER_ROOM.glass(Color(.77,.90,.96,.08),.56)
		if PT_ATLAS.active():jacket.set_shader_parameter("glass_wall_thickness",.029);jacket.set_shader_parameter("glass_wall_radius",.30);glass.set_shader_parameter("glass_wall_thickness",.017);glass.set_shader_parameter("glass_wall_radius",PORT_GEOMETRY.CONDENSER_CORE_RADIUS)
		vessel=add_mesh(root,LABWARE.straight_glass(2.35,.30,.029,true),PORT_GEOMETRY.CONDENSER_CENTER,jacket);vessel.basis=Basis(Quaternion(Vector3.UP,direction))
		# Both optical shells share a center, so transparent distance sorting
		# is ambiguous on WebGL. Draw the refractive jacket before its contents;
		# the actual central glass tube uses analytic Fresnel, never repainting
		# the opaque scene over the moving flow. RTX interfaces are unchanged.
		if not RENDER_ROOM.desktop_quality():
			jacket.render_priority=0
			glass.shader=RENDER_ROOM.GLASS_MOBILE
			glass.render_priority=3
			glass.set_meta("web_nested_core",true)
			glass.set_shader_parameter("face_alpha",.065)
			glass.set_shader_parameter("edge_alpha",.58)
		glass.set_shader_parameter("wet_axis",-1.)
		var core=add_mesh(root,LABWARE.straight_glass(PORT_GEOMETRY.CONDENSER_CORE_LENGTH,PORT_GEOMETRY.CONDENSER_CORE_RADIUS,.017),PORT_GEOMETRY.CONDENSER_CENTER,glass);core.basis=Basis(Quaternion(Vector3.UP,direction));outline_internal.append(core)
		# Two stand feet with a slim support.
		stand_foot(root,Vector3(-.84,0,0),Vector2(.55,.66),metal)
		stand_foot(root,Vector3(.84,0,0),Vector2(.55,.66),metal)
		for x in [-.84,.84]:
			var support_h=PORT_GEOMETRY.CONDENSER_CENTER.y-.09-x*.13
			cyl(root,.055,support_h,Vector3(x,support_h*.5,0),metal)
			cyl(root,.087,.10,Vector3(x,.13,0),metal)
			cyl(root,.091,.11,Vector3(x,support_h-.13,0),metal)
			var screw=cyl(root,.062,.105,Vector3(x+.09,support_h-.13,0),RENDER_ROOM.metal(Color("69757c"),.25));screw.rotation.z=PI*.5
		condensate=cyl(root,.085,1.,PORT_GEOMETRY.condenser_point(.40),VIS.liquid(Color(.48,.82,.93,.46)));condensate.basis=Basis(Quaternion(Vector3.UP,direction));condensate.hide()
	else:
		vessel=LABWARE.build_shell(root,kind,r,h,glass)
		if vessel!=null:
			var candidate=LABWARE.inner_profile(kind,r,h)
			if candidate.size()>=2:profile=candidate;rim_radius=LABWARE.rim_radius(kind,r);imported=true
		else:
			vessel=add_mesh(root,GEOM.lathe_static(outer,true,false),Vector3.ZERO,glass)
			ring(root,rim_radius,Vector3(0,h,0),metal)
	vessel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Ring support for round-bottom flasks, rather than a full flashing disc.
	if kind==1:
		var support_radius=GEOM.radius_at(outer,.275)+.065+.006
		var support=add_mesh(root,LABWARE.straight_glass(.11,support_radius,.065),Vector3(0,.22,0),mat(Color("52616a"),.45));support.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	elif kind==2:box(root,Vector3(.68,.16,.68),Vector3(0,.07,0),mat(Color("52616a"),.52))
	elif kind==3:add_mesh(root,LABWARE.straight_glass(.155,r*.86,.062),Vector3(0,.0775,0),mat(Color("52616a"),.52))
	# Only physical parts are hose blockers. Never include liquid, labels,
	# selection rings, diagnostic grids, or hidden editor port markers.
	var hose_obstacles:Array=root.find_children("*","MeshInstance3D",true,false)
	var outline_parts:Array=hose_obstacles.filter(func(m):return m!=condensate and m not in outline_internal)
	var lm=ShaderMaterial.new();lm.shader=RENDER_ROOM.optical_liquid_shader();lm.render_priority=1
	var liquid=add_mesh(root,ArrayMesh.new(),Vector3.ZERO,lm);liquid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;liquid.hide()
	var phase_fx=PHASE_FX.new();root.add_child(phase_fx);phase_fx.build(profile,kind,lm,glass);phase_fx.bubble_rng.seed=12317+id*7919
	if kind==4:
		# Architectural coolant jacket remains separate: no fictional coolant inventory.
		var pts=PackedVector3Array()
		for i in 25:pts.append(PORT_GEOMETRY.condenser_point(lerpf(-1.32,1.32,float(i)/24.)))
		condenser_vapor=TUBE_CONTENT.new();root.add_child(condenser_vapor);condenser_vapor.build(true);condenser_vapor.route(pts,.083)
		condenser_liquid=TUBE_CONTENT.new();root.add_child(condenser_liquid);condenser_liquid.build(false);condenser_liquid.route(pts,.026,.057)
	var gas_material=VIS.liquid(Color(.29,.6,1.,.10))
	gas_material.set_meta("rt_gas_diagnostic",true);gas_material.cull_mode=BaseMaterial3D.CULL_BACK;gas_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var gas_mesh=add_mesh(root,GEOM.lathe_static(gas_display_profile(profile,profile[0].x,profile[-1].x),true,true),Vector3.ZERO,gas_material)
	gas_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind==4:
		var core_gas=CylinderMesh.new();core_gas.top_radius=.072;core_gas.bottom_radius=.072;core_gas.height=PORT_GEOMETRY.CONDENSER_CORE_LENGTH-.01
		gas_mesh.mesh=core_gas;gas_mesh.position=PORT_GEOMETRY.CONDENSER_CENTER;gas_mesh.basis=Basis(Quaternion(Vector3.UP,PORT_GEOMETRY.condenser_axis()))
	gas_mesh.hide()
	var seat_y=LABWARE.rim_seat(kind,h) if imported else h
	var cap_height=h+.09-seat_y
	var cap=rubber_stop(root,rim_radius*1.03,cap_height,minf(.18,rim_radius*.36),Vector3(0,seat_y,0),Color("373b3a"),profile);cap.hide()
	var vent_base=cyl(root,.10,.03,Vector3(0,h+.098,0),mat(Color("141a23"),.5))
	var plug=rubber_stop(root,.082,.10,.060,Vector3(0,h+.18,0),Color("5e5147"))
	var plug_knob=sphere(plug,.10,Vector3(0,.085,0),mat(Color("deab65"),.33))
	var ambient_hint=text3(root,"OPEN · ambient",Vector3(0,h+.13,0),.0038);ambient_hint.modulate=Color("9cebc2");ambient_hint.hide()
	if kind not in [4,5,8]:hose_obstacles.append_array([cap,vent_base,plug,plug_knob])
	var entry_arrow=make_flow_arrow(root);entry_arrow.hide()
	var plume=Node3D.new();root.add_child(plume)
	if kind not in [4,5]:
		for i in 5:
			var az=float(i)*TAU/4.;var spread=Vector3(cos(az),0.,sin(az)) if i<4 else Vector3.ZERO
			var lane=make_flow_sleeve(plume,Color("f52238"),1.)
			var mouth=Vector3(0,h+.23,0.)
			var pts=PackedVector3Array([mouth+spread*.035,mouth+Vector3.UP*.24+spread*.07,mouth+Vector3.UP*.63+spread*.27,mouth+Vector3.UP*(1.15 if i<4 else 1.33)+spread*.54])
			set_flow_path(lane,pts,.035,.08,.28)
			lane.set_meta("head_phase",float(i)*.19);lane.set_meta("line_phase",float(i)*.13)
	plume.hide()
	var field_arrows=Node3D.new();root.add_child(field_arrows)
	for _i in 3:make_flow_arrow(field_arrows).hide()
	field_arrows.hide()
	var field_read=text3(root,"",Vector3(0,h+1.12,0),.0052);field_read.modulate=Color("f1e0f9");field_read.hide()
	var condense_arrow=make_flow_sleeve(root,Color("3aa8ff"),2.);condense_arrow.hide()
	var condense_drip=sphere(root,.035,Vector3.ZERO,VIS.liquid(Color(.58,.8,.93,.6)));condense_drip.scale=Vector3(.65,1.3,.65);condense_drip.hide()
	var motion_lines=MOTION.create_lanes(root);motion_lines.hide()
	var motion_label=text3(root,"",Vector3(0,h+1.0,0),.0052);motion_label.modulate=Color("fdd3d0");motion_label.hide()
	var heater_node=BENCH_CONTROLS.new();root.add_child(heater_node)
	if kind not in [4,5,8]:heater_node.build(r)
	heater_node.visible=kind in [0,1,7]
	if kind not in [4,5,8]:
		hose_obstacles.append_array(heater_node.find_children("*","MeshInstance3D",true,false))
		outline_parts.append(heater_node.base_mesh)
	var stir_radius=minf(.057,r*.075)
	var stir=MeshInstance3D.new();stir.name="PTFE magnetic stir anchor";stir.mesh=LABWARE.stir_bar_mesh(r*(1.35 if kind==7 else .62),stir_radius)
	var stir_surface=mat(Color("efece2"),.31);stir_surface.metallic=0.;stir_surface.metallic_specular=.48;stir.material_override=stir_surface
	stir.position=Vector3(0,profile[0].x+maxf(.10,stir_radius*1.13+.012),0);root.add_child(stir);stir.hide()
	var selection=Node3D.new();root.add_child(selection);selection.hide() # legacy selection slot, replaced by exact silhouette
	var mmesh=MultiMesh.new();mmesh.transform_format=MultiMesh.TRANSFORM_3D;mmesh.mesh=COMPOSITION.faceted_crystal("Sodium chloride");mmesh.instance_count=160;mmesh.visible_instance_count=0
	var crystals=MultiMeshInstance3D.new();crystals.multimesh=mmesh;crystals.material_override=crystal_material("Sodium chloride");crystals.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(crystals)
	var extra_crystals={}
	for substance in ["Sucrose","Potassium sulfate"]:
		var batch=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=COMPOSITION.faceted_crystal(substance);batch.instance_count=160;batch.visible_instance_count=0
		var m=MultiMeshInstance3D.new();m.multimesh=batch;m.material_override=crystal_material(substance);root.add_child(m);extra_crystals[substance]=m
	var grid=MultiMesh.new();grid.transform_format=MultiMesh.TRANSFORM_3D;grid.use_colors=true;var voxel=BoxMesh.new();voxel.size=Vector3.ONE;grid.mesh=voxel;grid.instance_count=512;grid.visible_instance_count=0
	var grid_node=MultiMeshInstance3D.new();grid_node.multimesh=grid;var gm=mat(Color.WHITE);gm.vertex_color_use_as_albedo=true;gm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;gm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;grid_node.material_override=gm;grid_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(grid_node)
	var near_mesh=MultiMesh.new();near_mesh.transform_format=MultiMesh.TRANSFORM_3D;near_mesh.use_colors=true
	var near_box=BoxMesh.new();near_box.size=Vector3.ONE;near_mesh.mesh=near_box;near_mesh.instance_count=NEAR_SIZE*NEAR_SIZE*NEAR_SIZE;near_mesh.visible_instance_count=0
	var near_grid=MultiMeshInstance3D.new();near_grid.multimesh=near_mesh;root.add_child(near_grid)
	var nm=mat(Color.WHITE,.5);nm.vertex_color_use_as_albedo=true;nm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;nm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;near_grid.material_override=nm;near_grid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ports=[];var fittings=[];var stoppers=[]
	# The receiver inlet sits on the upper shoulder, above expected
	# collection level. The raised sloping condenser can drain downward.
	var side_y=.29 if kind==8 else (1.40 if kind==3 else .70)
	var wall=LABWARE.outer_radius_at_side(kind,r,h,side_y) if imported else GEOM.radius_at(outer,side_y)
	var mounts=PORT_GEOMETRY.column_mounts() if kind==5 else PORT_GEOMETRY.condenser_mounts() if kind==4 else PORT_GEOMETRY.vessel_mounts(rim_radius,h,wall,GEOM.radius_at(profile,side_y),side_y)
	# Fail closed even in release builds: malformed mounts cannot be picked
	# or produce disconnected hoses. The validation smoke covers all kinds.
	if not PORT_GEOMETRY.validate(mounts):
		push_error("Invalid/incomplete labware mounting geometry: %d"%kind)
		mounts.clear()
	# The optical apertures are cut through both glass walls at the exact
	# connector seat. Picking remains based on the separate logical ports.
	for i in mounts.size():
		if (kind in [0,1,2,3,7,8] and i<2) or (kind==4 and i<2):continue
		var m=mounts[i];var c=m.seat-m.axis*.016
		if kind==4:c=Basis(Quaternion(Vector3.UP,PORT_GEOMETRY.condenser_axis())).inverse()*(c-PORT_GEOMETRY.CONDENSER_CENTER)
		glass.set_shader_parameter("aperture_%d"%i,Vector4(c.x,c.y,c.z,m.radius*.86))
	for i in mounts.size():
		var mount=mounts[i]
		if kind==8 and i<2:
			# Keep stable logical port indices without any physical gas socket.
			var dummy=sphere(root,.001,mount.origin,mat(GAS));dummy.hide();ports.append(dummy)
			var stopper=sphere(root,.001,mount.origin,mat(GAS));stopper.hide();stoppers.append(stopper);fittings.append(null);continue
		# Gas sockets on the condenser ARE the already-built core ends.
		# Other ports get a tube whose exact endpoint is the mounting plane.
		if kind!=4 or i>=2:
			# Side junction roots use the very same inner and outer meridians;
			# the flare conforms to the curved wall instead of floating above it.
			var conform=(kind in [0,1,2,3,7,8] and i>=2) or kind==5
			var nozzle=LABWARE.nozzle_mesh(mount,outer if conform else PackedVector2Array(),profile if conform else PackedVector2Array())
			var nozzle_mat=glass.duplicate() as ShaderMaterial
			nozzle_mat.set_shader_parameter("reflection_scale",.54)
			for cut in 4:nozzle_mat.set_shader_parameter("aperture_%d"%cut,Vector4.ZERO)
			var stem=add_mesh(root,nozzle,Vector3.ZERO,nozzle_mat);stem.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;stem.set_meta("mount_tip",mount.origin);stem.set_meta("mount_axis",mount.axis);stem.set_meta("mount_radius",mount.radius)
			fittings.append(stem);hose_obstacles.append(stem);outline_parts.append(stem)
		else:fittings.append(null)
		# A flame-polished glass lip, with an actual open bore and no metal cap
		# across the unoccupied connector's end.
		var lip_mat=glass.duplicate() as ShaderMaterial
		lip_mat.set_shader_parameter("reflection_scale",.42)
		for cut in 4:lip_mat.set_shader_parameter("aperture_%d"%cut,Vector4.ZERO)
		var lip=add_mesh(root,ASSETS.torus(maxf(.005,mount.radius*.72),mount.radius*1.12,32,12),mount.origin-mount.axis*.010,lip_mat)
		lip.basis=mount.local_transform().basis;hose_obstacles.append(lip);outline_parts.append(lip)
		var port=sphere(root,.115,mount.origin,mat(GAS if i<2 else LIQUID));text3(port,["G1","G2","L1","L2"][i],Vector3(0,.18,0),.0038);port.hide();ports.append(port)
		# Unlinked process sockets are closed, even if the separate central vent is open.
		var stopper=rubber_stop(root,mount.radius*1.08,maxf(.035,mount.radius*.68),mount.radius*.52,mount.origin+mount.axis*.016,Color("3c494b") if i<2 else Color("51483b"))
		stopper.basis=mount.local_transform().basis;stoppers.append(stopper);outline_parts.append(stopper)
	var sm=MultiMesh.new();sm.transform_format=MultiMesh.TRANSFORM_3D;sm.use_colors=true;sm.mesh=COMPOSITION.granule_mesh();sm.instance_count=COMPOSITION.MAX_GRANULES;sm.visible_instance_count=0
	var solid_draw=SOLID_RENDER.new();solid_draw.name="Composition solids";root.add_child(solid_draw)
	var stage_overlay:MeshInstance3D=null
	var stage_up:MeshInstance3D=null
	var stage_out:MeshInstance3D=null
	var stage_down:Array=[]
	if kind==5:
		stage_overlay=cyl(root,.35,2.72,Vector3(0,2.48,0),SURFACE.material());stage_overlay.hide()
		stage_up=make_flow_sleeve(root,Color("f52238"),3.)
		set_flow_path(stage_up,PackedVector3Array([Vector3(-.12,1.27,0),Vector3(-.12,1.90,0)]),.034)
		stage_out=make_flow_sleeve(root,Color("f52238"),2.)
		set_flow_path(stage_out,PackedVector3Array([Vector3(-.12,3.22,0),Vector3(-.12,3.85,0)]),.034);stage_out.hide()
		for i in 8:
			var flow=make_flow_sleeve(root,Color("3aa8ff"),1.)
			var sy=1.08+i*.35
			set_flow_path(flow,PackedVector3Array([Vector3(.20,sy+.35,.12),Vector3(.20,sy,.12)]),.024)
			flow.hide();stage_down.append(flow)
		stage_up.hide()
	var name=text3(root,TYPES[kind]+" "+str(id+1),Vector3(0,h+.72,0),.0062);name.no_depth_test=true;name.visible=WORLD_LABELS_ENABLED
	var read=text3(root,"",Vector3(0,h+.48,0),.0052);read.modulate=Color("b8d6e0");read.no_depth_test=true;read.visible=WORLD_LABELS_ENABLED
	var ph_badge=text3(root,"",Vector3(0,h+.95,0),.0048);ph_badge.hide()
	var ph_strip=Sprite3D.new();ph_strip.pixel_size=.007;ph_strip.billboard=BaseMaterial3D.BILLBOARD_ENABLED;ph_strip.position=Vector3(0,h+1.12,0);root.add_child(ph_strip);ph_strip.hide()
	var forms_label=text3(root,"",Vector3(0,h+1.34,0),.004);forms_label.hide()
	nodes[id]={"root":root,"kind":kind,"imported":imported,"radius":r,"height":h,"rim_radius":rim_radius,"profile":profile,"level":profile[0].x,"last_fill":-1.,"gas_fill":-1.,"drawn_fill":0.,"ph_badge":ph_badge,"ph_strip":ph_strip,"ph_mark":-1,"forms_label":forms_label,"condensate":condensate,"condenser_vapor":condenser_vapor,"condenser_liquid":condenser_liquid,"steam_in":0.,"steam_reverse":false,"stage_overlay":stage_overlay,"stage_up":stage_up,"stage_out":stage_out,"stage_down":stage_down,"liquid":liquid,"phase_fx":phase_fx,"fluid_mat":lm,"field_tex":null,"radius_tex":null,"gas":gas_mesh,"cap":cap,"vent":plug,"vent_base":vent_base,"ambient_hint":ambient_hint,"motion_lines":motion_lines,"near_mesh":near_mesh,"near_grid":near_grid,"motion_label":motion_label,"motion_height":-1.,"entry_arrow":entry_arrow,"vent_plume":plume,"vent_out_rate":0.,"entry_phase":0.,"field_arrows":field_arrows,"field_read":field_read,"field_phase":0.,"transport":{},"condense_arrow":condense_arrow,"condense_drip":condense_drip,"condense_phase":0.,"condense_path_y":-1.,"condense_path":PackedVector3Array(),"heater":heater_node,"stir":stir,"selection":selection,"pick_shell":vessel,"ports":ports,"port_mounts":mounts,"port_fittings":fittings,"port_stoppers":stoppers,"hose_obstacles":hose_obstacles,"outline_parts":outline_parts,"outline_vent":[vent_base,plug,plug_knob],"tag":name,"read":read,"crystals":mmesh,"crystal_node":crystals,"extra_crystals":extra_crystals,"grid":grid,"grid_node":grid_node,"solid_mesh":sm,"solid_draw":solid_draw}
	positions[id]=pos
func fit_fixed_platform(pos:Vector3,kind:int)->Vector3:
	var fixed=platforms.get(FIXED_PLATFORM);var half=Vector2.ONE*dimensions(kind).x
	if is_instance_valid(fixed) and pos.y<fixed.upper_y() and fixed.intersects(pos,half):
		if fixed.contains(pos,half):pos.y=fixed.upper_y()
		else:pos.z=maxf(pos.z,fixed.position.z+fixed.footprint.y*.5+half.y+.01)
	return pos
func place_vessel(kind:int,pos:Vector3)->int:
	var id:int=world.add_vessel(kind)
	if id<0:message("Workbench is full");return -1
	build_vessel(id,kind,pos);refresh_world(true);return id
func platform_records()->Array:
	var result:Array=[]
	for id in platforms:
		if id==FIXED_PLATFORM:continue
		var p=platforms[id];result.append({"id":id,"pos":experiment_vec(p.position),"size":[p.footprint.x,p.footprint.y],"height":p.rise})
	return result
func sync_platform_layout():
	LabShell.sandbox_platforms=platform_records()
	var depth=0.
	for p in platforms.values():
		if p.footprint.x>7. and p.position.z-p.footprint.y*.5<-4.:
			depth=-.85
	if is_instance_valid(render_room) and is_instance_valid(render_room.rear):render_room.rear.position.z=depth
func make_platform(pos:Vector3,size:Vector2=PLATFORM.DEFAULT_SIZE,height:float=PLATFORM.DEFAULT_HEIGHT,forced_id=-1)->int:
	if (pos-FIXED_PLATFORM_POS).length()<.01 and size.distance_to(FIXED_PLATFORM_SIZE)<.01 and absf(height-FIXED_PLATFORM_HEIGHT)<.01:return FIXED_PLATFORM
	if forced_id==FIXED_PLATFORM:return -1
	var id=next_platform_id if forced_id<0 else forced_id
	next_platform_id=maxi(next_platform_id,id+1)
	var p=PLATFORM.new();add_child(p);p.position=pos;p.build(id,size,height);platforms[id]=p
	sync_platform_layout();configure_camera_fade(p);return id
func support_owner(pos:Vector3,half:Vector2=Vector2.ZERO,ignore=-1)->int:
	for id in platforms:
		if id==ignore:continue
		var p=platforms[id]
		if absf(pos.y-p.upper_y())<.025 and p.contains(pos,half):return id
	return -1
func support_height(pos:Vector3,ignore=-1)->float:
	var h=0.
	for id in platforms:
		if id==ignore:continue
		var p=platforms[id]
		if p.contains(pos):h=maxf(h,p.upper_y())
	return h
func valid_platform_position(pos:Vector3,extent:Vector2,height:float,ignore=-1,excluded_ids:Array=[],excluded_vessels:Array=[])->bool:
	if absf(pos.x)+extent.x>8.0 or absf(pos.z)+extent.y>5.0 or pos.y<-.01 or pos.y+height>3.2:return false
	var parent=support_owner(pos,extent,ignore)
	if pos.y>.02 and parent<0:return false
	for id in platforms:
		if id==ignore or id==parent or id in excluded_ids:continue
		var p=platforms[id]
		if pos.y<p.upper_y()-.01 and pos.y+height>p.position.y+.01 and p.intersects(pos,extent):return false
	for id in nodes:
		if id in excluded_vessels:continue
		var n=nodes[id];var q:Vector3=n["root"].position;var r=float(n["radius"])
		if absf(q.y-pos.y)<.05 and absf(q.x-pos.x)<extent.x+r and absf(q.z-pos.z)<extent.y+r:return false
	return true
func valid_position(p:Vector3,kind:int,ignore=-1)->bool:
	if kind==PLATFORM_PART:return valid_platform_position(p,PLATFORM.DEFAULT_SIZE*.5,PLATFORM.DEFAULT_HEIGHT)
	var r=dimensions(kind).x
	if absf(p.x)>8.-r or absf(p.z)>5.-r:return false
	var support=support_owner(p,Vector2.ONE*r)
	if p.y>.02 and support<0:return false
	for id in platforms:
		if id==support:continue
		var plate=platforms[id]
		if p.y<plate.upper_y()-.02 and p.y+dimensions(kind).y>plate.position.y+.02 and plate.intersects(p,Vector2.ONE*r):return false
	for id in nodes:
		if id==ignore:continue
		var q:Vector3=nodes[id]["root"].position
		if p.y<q.y+float(nodes[id]["height"]) and q.y<p.y+dimensions(kind).y and Vector2(p.x-q.x,p.z-q.z).length()<r+float(nodes[id]["radius"])+.30:return false
	return true
func plane_height_point(screen:Vector2,height:float)->Vector3:
	var o=camera.project_ray_origin(screen);var r=camera.project_ray_normal(screen)
	if absf(r.y)<.0001:return Vector3(1000,height,1000)
	var t=(height-o.y)/r.y
	if t<0. or t>100.:return Vector3(1000,height,1000)
	return o+r*t
func plane_point(screen:Vector2)->Vector3:
	var result=plane_height_point(screen,0.)
	var o=camera.project_ray_origin(screen);var best=result.distance_to(o)
	for p in platforms.values():
		var q=plane_height_point(screen,p.upper_y())
		if p.contains(q) and q.distance_to(o)<best:best=q.distance_to(o);result=q
	return result
func drag_anchor_offset(pos:Vector3,screen:Vector2)->Vector3:
	var delta=pos-plane_height_point(screen,pos.y);delta.y=0.;return delta
func object_drag_point(screen:Vector2)->Vector3:
	var p=plane_point(screen)+drag_offset;p.y=support_height(p);return p
func snap(p:Vector3)->Vector3:
	var q=Vector3(snappedf(p.x,.5),p.y,snappedf(p.z,.5));q.y=support_height(q);return q
func select_platform(id:int):
	choose_vessel(-1);selected_platform=id if id!=FIXED_PLATFORM and platforms.has(id) else -1
	LabShell.hide_touch_summary()
	if is_instance_valid(platform_remove_button):platform_remove_button.visible=selected_platform>=0
	if selected_platform>=0:message("Platform: hold to move; remove when empty.")
func platform_dependents(id:int)->Dictionary:
	var stack=[id];var objects:Array=[];var notes_on:Array=[]
	for k in range(platforms.size()):
		var expanded=false
		for child in platforms:
			if child in stack:continue
			var p=platforms[child]
			if support_owner(p.position,p.footprint*.5,child) in stack:stack.append(child);expanded=true
		if not expanded:break
	for vessel in nodes:
		var root=nodes[vessel]["root"];var r=float(nodes[vessel]["radius"])
		if support_owner(root.position,Vector2.ONE*r) in stack:objects.append(vessel)
	for i in notes.size():
		var note=notes[i]
		if int(note.get("attachment",{}).get("platform",-1)) in stack or support_owner(note["pos"]) in stack:notes_on.append(i)
	return {"platforms":stack,"vessels":objects,"notes":notes_on}
func move_platform(screen:Vector2):
	if platform_drag==FIXED_PLATFORM or not platforms.has(platform_drag):return
	var p=platforms[platform_drag];var dest=plane_height_point(screen,p.position.y)+drag_offset
	dest.y=p.position.y
	var depend=platform_dependents(platform_drag)
	if not valid_platform_position(dest,p.footprint*.5,p.rise,platform_drag,depend["platforms"],depend["vessels"]):return
	var delta=dest-p.position
	for id in depend["platforms"]:platforms[id].position+=delta
	for id in depend["vessels"]:nodes[id]["root"].position+=delta;positions[id]=nodes[id]["root"].position
	for i in depend["notes"]:notes[i]["pos"]+=delta
	sync_platform_layout();position_notes();refresh_links(false)
func remove_platform():
	if selected_platform==FIXED_PLATFORM or not platforms.has(selected_platform):return
	var depend=platform_dependents(selected_platform)
	if depend["platforms"].size()>1 or not depend["vessels"].is_empty() or not depend["notes"].is_empty():message("Clear the platform before removing it.");return
	platforms[selected_platform].queue_free();platforms.erase(selected_platform);selected_platform=-1;platform_remove_button.hide();sync_platform_layout()
func sticker_side(screen:Vector2)->Dictionary:
	var o=camera.project_ray_origin(screen);var r=camera.project_ray_normal(screen);var best=INF;var side={}
	for p in platforms.values():
		var hit=p.side_hit(o,r)
		if not hit.is_empty() and float(hit["distance"])<best:side=hit;best=float(hit["distance"])
	if not side.is_empty():
		var hit=physical_ray_pick(screen)
		if not hit.is_empty() and str(hit.get("kind"))!="platform" and float(hit.get("distance",INF))<best:return {}
		side.erase("distance")
	return side
# All physical hits use a common depth order, rather than a fixed priority
# for screen-space rectangles. The AABBs in PICKING only reject rays.
func consider_pick(candidate:Dictionary,mesh:MeshInstance3D,origin:Vector3,ray:Vector3,target:Dictionary)->Dictionary:
	var distance=PICKING.distance(mesh,origin,ray,float(candidate.get("distance",INF)))
	if not is_finite(distance):return candidate
	target["distance"]=distance;target["mesh"]=mesh
	return target
func physical_ray_pick(screen:Vector2)->Dictionary:
	if camera==null:return {}
	var origin=camera.project_ray_origin(screen);var ray=camera.project_ray_normal(screen)
	var result={}
	for id in platforms:
		if id==FIXED_PLATFORM:continue
		for mesh in platforms[id].parts():
			result=consider_pick(result,mesh,origin,ray,{"kind":"platform","id":id})
	for id in nodes:
		var n:Dictionary=nodes[id]
		for mesh in n["hose_obstacles"]:
			var kind="vent" if mesh==n["vent"] or n["vent"].is_ancestor_of(mesh) else ("vent_base" if mesh==n["vent_base"] else "vessel")
			result=consider_pick(result,mesh,origin,ray,{"kind":kind,"id":id})
		for i in n["ports"].size():
			result=consider_pick(result,n["ports"][i],origin,ray,{"kind":"port","id":id,"port":i})
			result=consider_pick(result,n["port_stoppers"][i],origin,ray,{"kind":"port" if tool==1 else "vessel","id":id,"port":i})
		if n["entry_arrow"].visible:
			for mesh in n["entry_arrow"].get_children():
				if mesh is MeshInstance3D:result=consider_pick(result,mesh,origin,ray,{"kind":"vent_flow","id":id})
	for key in hose_nodes:
		var n:Dictionary=hose_nodes[key];var idx=int(n["idx"])
		for mesh in [n["tube"],n["a"],n["b"]]:
			result=consider_pick(result,mesh,origin,ray,{"kind":"link","id":idx,"link":key})
		for mesh in n["valve"]["meshes"]:
			result=consider_pick(result,mesh,origin,ray,{"kind":"valve","id":idx,"link":key})
	if is_instance_valid(jet_foil):
		result=consider_pick(result,jet_foil.foil,origin,ray,{"kind":"jetfoil","id":jet_foil.source_id})
		for mesh in jet_foil.source.get_children():
			if mesh is MeshInstance3D:result=consider_pick(result,mesh,origin,ray,{"kind":"jetpump","id":jet_foil.source_id})
		result=consider_pick(result,jet_foil.hose,origin,ray,{"kind":"jetpump","id":jet_foil.source_id})
	return result
func physical_pick(screen:Vector2,touch=false)->Dictionary:
	var hit=physical_ray_pick(screen)
	if not touch or not hit.is_empty():return hit
	# A small touch-only halo, and only after an exact ray misses everything.
	# Reject ambiguous adjacent targets instead of selecting the wrong item.
	for offset in [Vector2(4,0),Vector2(-4,0),Vector2(0,4),Vector2(0,-4)]:
		var nearby=physical_ray_pick(screen+offset)
		if nearby.is_empty():continue
		if not hit.is_empty() and (hit["kind"]!=nearby["kind"] or hit["id"]!=nearby["id"] or hit.get("port",-1)!=nearby.get("port",-1)):return {}
		if hit.is_empty() or nearby["distance"]<hit["distance"]:hit=nearby
	return hit
func pick(screen:Vector2,touch=false)->int:
	var hit=physical_pick(screen,touch)
	return int(hit["id"]) if str(hit.get("kind","")) in ["vessel","vent","vent_base","port"] else -1
func pick_vent(screen:Vector2,touch=false)->int:
	var hit=physical_pick(screen,touch)
	var id=int(hit.get("id",-1));var kind=str(hit.get("kind",""))
	# The visible cap and vent-seat are legitimate stopper targets too.
	if nodes.has(id) and kind in ["vent","vent_base"]:return id
	if nodes.has(id) and hit.get("mesh")==nodes[id]["cap"] and int(nodes[id]["kind"]) not in [4,5,8]:return id
	# A small stopper can be only a handful of pixels in the overview.
	# Give it a deterministic projected catch area, but never pick through
	# a nearer unrelated vessel, shelf or control.
	var best=INF;var result=-1
	var origin=camera.project_ray_origin(screen)
	for key in nodes:
		var n:Dictionary=nodes[key]
		if int(n["kind"]) in [4,5,8] or not n["vent"].is_visible_in_tree():continue
		var plug:Node3D=n["vent"]
		var center=plug.to_global(Vector3(0.,.085,0.))
		if camera.is_position_behind(center):continue
		var point=camera.unproject_position(center)
		var px_radius=point.distance_to(camera.unproject_position(center+camera.global_basis.x*.13))
		var radius=maxf(17. if touch else 11.,px_radius*1.55)
		var d=point.distance_to(screen)
		if d>radius or d>=best:continue
		if not hit.is_empty() and (id!=key or kind not in ["vessel","vent","vent_base"]) and float(hit.get("distance",INF))+.12<origin.distance_to(center):continue
		best=d;result=key
	return result
# Main atmosphere stopper has no hose attached to it. Work in a stable
# camera-plane drag anchored to the clicked surface; all directions are valid.
func vent_seat(n:Dictionary)->Vector3:
	return Vector3(0.,float(n["height"])+.18,0.)
func vent_park_basis(at:Vector3)->Basis:
	var normal=Vector3(at.x,0.,at.z).normalized()
	if normal.length_squared()<.01:normal=Vector3.FORWARD
	var tangent=Vector3(normal.z,0.,-normal.x)
	if tangent.z*normal.z<0.:tangent=-tangent
	return Basis(Quaternion(Vector3.UP,tangent))
func vent_parking_clear(id:int,point:Vector3)->bool:
	var n:Dictionary=nodes[id];var root:Node3D=n["root"];var plug:MeshInstance3D=n["vent"]
	var local=root.to_local(point);var pose=Transform3D(vent_park_basis(local),local)
	var world_pose=root.global_transform*pose;var box=world_pose*plug.get_aabb()
	for child in plug.get_children():
		if child is MeshInstance3D:box=box.merge(world_pose*child.transform*child.get_aabb())
	# The cap is the support plane; do not treat contact with it as obstruction.
	for other in nodes.values():
		for physical in other["hose_obstacles"]:
			if not is_instance_valid(physical) or not physical.is_visible_in_tree() or physical==plug or plug.is_ancestor_of(physical) or physical==n["cap"]:continue
			if box.intersects(physical.global_transform*physical.get_aabb()):return false
	for hose in hose_nodes.values():
		var tube:MeshInstance3D=hose["tube"]
		if not tube.visible:continue
		var pts:PackedVector3Array=tube.get_meta("hose_spine",PackedVector3Array())
		for i in range(1,pts.size()):
			if box.grow(.035).intersects_segment(pts[i-1],pts[i])!=null:return false
	return true
func vent_parking(id:int)->Vector3:
	var n:Dictionary=nodes[id];var root:Node3D=n["root"]
	var dirs=[Vector3(.34,0,-.9404),Vector3(.66,0,-.75),Vector3.FORWARD,Vector3(-.34,0,-.9404),Vector3(-.66,0,-.75)]
	var cap_y=float(n["height"])+.09
	# Actual horizontal plug radius is .10 (knob). Its lowest point rests on
	# the existing cap. Small necks prefer the front/right quadrant.
	var radius=clampf(float(n.get("rim_radius",.35))*.61,.19,.30)
	for rr in [radius,radius*.92]:
		for direction in dirs:
			var at=direction.normalized()*rr+Vector3.UP*(cap_y+.10)
			if vent_parking_clear(id,root.to_global(at)):return at
	# Tight layouts retain a cap-supported local pose, never an airborne or floor fallback.
	return Vector3(radius*.32,cap_y+.10,-radius*.947)
func begin_vent(id:int,point:Vector2):
	if not nodes.has(id) or int(nodes[id]["kind"]) in [4,5,8]:return
	vent_drag=id;vent_anchor=point;vent_dragged=false;vent_began_open=int(row_for(id).get("closure",1))==0
	var plug:Node3D=nodes[id]["vent"]
	vent_plane=Plane(camera.global_basis.z,plug.global_position)
	var hit=vent_plane.intersects_ray(camera.project_ray_origin(point),camera.project_ray_normal(point))
	vent_grab_offset=Vector3.ZERO if hit==null else plug.global_position-Vector3(hit)
	choose_vessel(id)
	message("Drag stopper away to open; release near the mouth to seal.")
func move_vent(point:Vector2):
	if vent_drag<0 or not nodes.has(vent_drag):return
	if not vent_dragged and point.distance_to(vent_anchor)<(1.25 if vent_began_open else VENT_PULL_PIXELS):return
	var n:Dictionary=nodes[vent_drag];var plug:Node3D=n["vent"]
	if not vent_dragged:
		vent_dragged=true
		if int(row_for(vent_drag).get("closure",1))!=0:
			# Pulling the independent stopper opens the actual ambient boundary;
			# connected side ports remain in the graph and are never disconnected.
			if not world.closure(vent_drag,0):return
			n.erase("vent_park");refresh_world(false);message("Air admitted through vent")
	var hit=vent_plane.intersects_ray(camera.project_ray_origin(point),camera.project_ray_normal(point))
	if hit!=null:
		var position=Vector3(hit)+vent_grab_offset
		plug.global_position=position
func finish_vent(cancelled=false):
	var id=vent_drag;vent_drag=-1
	if not nodes.has(id):vent_dragged=false;return
	var n:Dictionary=nodes[id];var plug:Node3D=n["vent"]
	var mouth=n["root"].to_global(vent_seat(n))
	if not cancelled and vent_dragged and vent_began_open and int(row_for(id).get("closure",1))==0:
		# A camera-plane drag of a parked stopper can differ in depth from the
		# mouth. A generous projected snap applies only to a deliberate drag.
		var near=not camera.is_position_behind(mouth) and not camera.is_position_behind(plug.global_position) and camera.unproject_position(mouth).distance_to(camera.unproject_position(plug.global_position))<=VENT_SNAP_PIXELS
		if near or plug.global_position.distance_to(mouth)<=.45:
			if world.closure(id,1):refresh_world(false);message("Vent sealed")
		else:message("Stopper parked; drag it to the mouth to seal")
	if int(row_for(id).get("closure",1))==0:
		n["vent_park"]=vent_parking(id)
	vent_dragged=false
func tick_vent_pose(id:int,closure:int,delta:float):
	if id==vent_drag or not nodes.has(id):return
	var n:Dictionary=nodes[id]
	if int(n["kind"]) in [4,5,8]:return
	if closure==0 and not n.has("vent_park"):n["vent_park"]=vent_parking(id)
	if closure!=0:n.erase("vent_park")
	var target:Vector3=n.get("vent_park",vent_seat(n)) if closure==0 else vent_seat(n)
	var pos:Vector3=n["vent"].position
	var plug:Node3D=n["vent"];var blend=1.-exp(-delta*VENT_SETTLE_SPEED)
	var target_rotation=vent_park_basis(target).get_rotation_quaternion() if closure==0 else Quaternion.IDENTITY
	if pos.distance_squared_to(target)<.000025:plug.position=target
	else:plug.position=pos.lerp(target,blend)
	if plug.quaternion.angle_to(target_rotation)<.005:plug.quaternion=target_rotation
	else:plug.quaternion=plug.quaternion.slerp(target_rotation,blend)
func equipment_hit(screen:Vector2,physical:Variant=null,touch=false)->Vector2i:
	var result=Vector2i(-1,-1);var best=INF
	if physical==null:physical=physical_ray_pick(screen)
	for id in nodes:
		var board=nodes[id]["heater"]
		if not board.built or not board.visible:continue
		var candidate:Vector2=board.hit(camera,screen,touch)
		# The upper steel plate and ledge are controls, not grab handles.
		if not physical.is_empty() and physical.get("mesh") in [board.surface_plate,board.control_face] and candidate.x<0:
			candidate=Vector2(BENCH_CONTROLS.FACE_BLANK,float(physical["distance"]))
		if candidate.x>=0 and candidate.y<best:
			if not physical.is_empty() and float(physical["distance"])+.12<candidate.y and not board.is_ancestor_of(physical["mesh"]):continue
			result=Vector2i(id,int(candidate.x));best=candidate.y
	return result
func begin_equipment(screen:Vector2,touch=false)->bool:
	var hit=equipment_hit(screen,null,touch)
	if hit.x<0:return false
	equipment_drag=hit;equipment_anchor=screen;equipment_touch=touch
	if hit.y!=BENCH_CONTROLS.FACE_BLANK:choose_vessel(hit.x)
	if hit.y in [BENCH_CONTROLS.TEMP_SLIDER,BENCH_CONTROLS.STIR_SLIDER]:move_equipment(screen)
	return true
func move_equipment(screen:Vector2):
	if equipment_drag.x<0 or not nodes.has(equipment_drag.x):return
	var id=equipment_drag.x;var board=nodes[id]["heater"];var kind=equipment_drag.y
	if kind not in [BENCH_CONTROLS.TEMP_SLIDER,BENCH_CONTROLS.STIR_SLIDER]:return
	var v:float=board.slider_value(kind,camera,screen)
	if kind==BENCH_CONTROLS.TEMP_SLIDER:
		if is_equal_approx(board.setpoint,v):return
		board.setpoint=v
		if v==0.:board.heat_on=false
	else:
		if is_equal_approx(board.stir_setting,v):return
		board.stir_setting=v
	apply_bench_equipment(id)
func finish_equipment(screen:Vector2):
	var hit=equipment_drag
	if hit.x<0:return
	if hit.y in [BENCH_CONTROLS.TEMP_SLIDER,BENCH_CONTROLS.STIR_SLIDER]:move_equipment(screen)
	elif hit.y in [BENCH_CONTROLS.HEAT_BUTTON,BENCH_CONTROLS.STIR_BUTTON] and screen.distance_to(equipment_anchor)<12. and equipment_hit(screen,null,equipment_touch)==hit and nodes.has(hit.x):
		var board=nodes[hit.x]["heater"]
		if hit.y==BENCH_CONTROLS.HEAT_BUTTON:board.heat_on=not board.heat_on and board.setpoint>0.
		else:board.stir_on=not board.stir_on
		apply_bench_equipment(hit.x)
	equipment_drag=Vector2i(-1,-1)
	refresh_world(true)
func apply_bench_equipment(id:int):
	var board=nodes[id]["heater"];var d=row_for(id)
	if d.is_empty():return
	if world.equipment(id,board.heat_on,board.setpoint,board.stir_setting if board.stir_on else 0.,bool(d["react"])):
		board.update_visuals()
		# UI-only state updates while dragging; the normal 8 Hz simulation refresh
		# updates the full vessel view. No new mesh/material build per pointer event.
		if selected==id:
			ui_loading=true
			heater.set_pressed_no_signal(board.heat_on);temperature.set_value_no_signal(board.setpoint)
			stirrer.set_pressed_no_signal(board.stir_on);stir_power.set_value_no_signal(board.stir_setting)
			ui_loading=false
func pick_port(screen:Vector2,touch=false)->Vector2i:
	var hit=physical_pick(screen,touch)
	return Vector2i(hit["id"],hit["port"]) if hit.get("kind","")=="port" else Vector2i(-1,-1)
func set_tool(value:int):
	if mouse_world_gesture:gestures.reset();mouse_world_gesture=false
	reset_touch_hold()
	port_hover_tick=1.;port_hover_id=Vector2i(-1,-1)
	if vent_drag>=0:finish_vent(true)
	pan_drag=false;note_drag=-1;equipment_drag=Vector2i(-1,-1);jet_control=0;jet_drag=false;jet_power_drag=false;jet_touch=false;note_placement=-1;tool=value;first_port=Vector2i(-1,-1);pour_source=-1;placement=-1;ghost.hide()
	if value!=0:show_drawer(-1)
	if grid_lines!=null:grid_lines.hide()
	dragging=false
	if is_instance_valid(tool_cancel):tool_cancel.visible=tool!=0
	sync_port_stoppers()
	if tool==1:message("G = gas · L = liquid. Click two matching ports.")
	elif tool==2:message("Click the source vessel, then the destination.")
	else:message("Click vessel to inspect · drag to move")
func begin_place(kind:int):
	show_drawer(-1)
	set_tool(0);placement=kind;tool_cancel.show();ghost.scale=Vector3(PLATFORM.DEFAULT_SIZE.x/1.65,1.,PLATFORM.DEFAULT_SIZE.y/1.65) if kind==PLATFORM_PART else Vector3.ONE*dimensions(kind).x;ghost.show();grid_lines.show();message("Click a free bench position · Esc cancels")
func connect_port(p:Vector2i):
	if p.x<0:return
	if first_port.x<0:
		first_port=p;choose_vessel(p.x);message("Select a matching port on another vessel");return
	if not world.connect_ports(first_port.x,first_port.y,p.x,p.y):
		message("Cannot connect: same vessel, incompatible or already occupied port")
		first_port=Vector2i(-1,-1);return
	var old_port=first_port
	first_port=Vector2i(-1,-1);refresh_links();set_tool(0);choose_vessel(p.x)
	var forward="%d:%d-%d:%d"%[old_port.x,old_port.y,p.x,p.y];var reverse="%d:%d-%d:%d"%[p.x,p.y,old_port.x,old_port.y]
	var link=hose_nodes.get(forward,hose_nodes.get(reverse,{}))
	if not link.is_empty() and link["tube"].get_meta("hose_blocked",false):
		message("Connection retained; hose route blocked. Move equipment apart.")
	else:message("Gas tube connected" if p.y<2 else "Liquid tube connected")
# Aim directly at the closest clicked lab object, bench, floor or backdrop.
func lamp_target_at(screen:Vector2)->Vector3:
	var o=camera.project_ray_origin(screen);var direction=camera.project_ray_normal(screen)
	var hit=physical_ray_pick(screen);var best=float(hit.get("distance",INF));var target=o+direction*minf(16.,best)
	if is_finite(best):target=o+direction*best
	for plane in [Plane(Vector3.UP,-.05),Plane(Vector3.UP,-2.54),Plane(Vector3.BACK,-5.445),Plane(Vector3.RIGHT,-8.755)]:
		var point=plane.intersects_ray(o,direction)
		if not point is Vector3:continue
		if absf(point.y+.05)<.002 and (absf(point.x)>8.5 or absf(point.z)>5.1):continue
		if absf(point.z+5.445)<.002 and (point.y<-.05 or point.y>7.):continue
		if absf(point.x+8.755)<.002 and (point.y<-.05 or point.y>7.):continue
		var distance=o.distance_to(point)
		if distance<best:best=distance;target=point
	return target

func _unhandled_input(event):
	if render_warmup_hold:return
	if not control_capture.is_empty() or suppress_camera_until_release:
		if event is InputEventMagnifyGesture or event is InputEventPanGesture or (event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT) or (event is InputEventMouseMotion and event.button_mask&(MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE)):
			get_viewport().set_input_as_handled();return
	# At a scroll boundary Godot may bubble an unconsumed wheel to the scene.
	# Never let a catalog gesture become a camera zoom.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT] and catalog_at(event.position):return
	if event is InputEventPanGesture and catalog_at(event.position):return
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:return
	if event is InputEventMouse and not mouse_world_gesture and Time.get_ticks_msec()<world_touch_mouse_until:return
	if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp) and event is InputEventMouse:
		var lamp=render_room.desk_lamp
		var allowed=tool==0 and placement<0 and note_placement<0 and world_area(event.position)
		var obstruction=INF
		if event is InputEventMouseButton and event.pressed and allowed and not lamp.hit(camera,event.position).is_empty():
			var pick_data=physical_ray_pick(event.position);obstruction=float(pick_data.get("distance",INF))
		if lamp.drag==2 and event is InputEventMouseMotion:lamp.set_aim_target(lamp_target_at(event.position))
		var deferred_head=event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and allowed and not lamp.hit(camera,event.position).is_empty()
		if not deferred_head and not (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and LabShell.diagnostic_hold_pending()) and lamp.handle_mouse(event,camera,allowed,obstruction):
			get_viewport().set_input_as_handled();return
	if event is InputEventMagnifyGesture and gestures.touches.is_empty():
		if world_area(event.position):zoom_at(event.position,event.factor,true)
		return
	if event is InputEventPanGesture and gestures.touches.is_empty():
		if world_area(event.position):pan_at(event.position,event.delta*18.)
		return
	if event is InputEventKey and event.pressed and event.keycode==KEY_DELETE and selected_platform>=0:remove_platform();return
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:set_tool(0);return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if world_area(event.position):zoom_at(event.position,exp(.12*maxf(.01,event.factor)),true)
			return
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if world_area(event.position):zoom_at(event.position,exp(-.12*maxf(.01,event.factor)),true)
			return
		if event.button_index==MOUSE_BUTTON_RIGHT:
			if event.pressed:
				right_armed=false;right_dragged=false
				if placement>=0 or tool!=0 or note_placement>=0:set_tool(0);return
				right_press=event.position;right_armed=world_area(event.position)
				if right_armed:
					cancel_camera_focus();right_orbit_anchor=camera_anchor_at(event.position)
			elif right_armed:
				if not right_dragged and event.position.distance_to(right_press)<=5. and world_area(event.position):LabShell.context_at(self,event.position)
				right_armed=false
			return
		if event.button_index==MOUSE_BUTTON_LEFT:
			if not event.pressed:
				if jet_drag or jet_power_drag or jet_control>0:jet_finish(event.position);return
				if equipment_drag.x>=0:finish_equipment(event.position);return
				if vent_drag>=0:move_vent(event.position);finish_vent()
				dragging=false;pan_drag=false;note_drag=-1;return
			if not world_area(event.position):return
			if tool==0 and placement<0 and note_placement<0:
				if not gestures.touches.is_empty():return
				if event.double_click and not LabShell.diagnostic_hold_pending() and focus_at(event.position):
					dragging=false;pan_drag=false;return
				cancel_camera_focus()
				# Mouse and touch use the very same press/hold/drag arbitration.
				mouse_world_gesture=true
				handle_gesture(gestures.press(MOUSE_POINTER_ID,event.position))
				return
			world_tap(event.position,true);return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT and tool==0:
		if right_armed and (right_dragged or event.position.distance_to(right_press)>5.):
			orbit_about(event.position-right_press if not right_dragged else event.relative,right_orbit_anchor);right_dragged=true
		return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
		pan_at(event.position,event.relative);return
	if event is InputEventMouseMotion and (jet_drag or jet_power_drag or jet_control>0) and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if jet_drag:jet_foil.move_to(world,camera,event.position)
		elif jet_power_drag:jet_foil.change_power(world,camera,event.position)
		return
	if event is InputEventMouseMotion and vent_drag>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		move_vent(event.position);return
	if event is InputEventMouseMotion and equipment_drag.x>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		move_equipment(event.position);return
	if event is InputEventMouseMotion and note_drag>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		move_note(event.position);return
	if event is InputEventMouseMotion and pan_drag and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		pan_screen_at(event.position,event.relative,mouse_pan_depth);return
	if event is InputEventMouseMotion and dragging and selected>=0 and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(drag_anchor)<4.:return
		var p=object_drag_point(event.position)
		if valid_position(p,int(nodes[selected]["kind"]),selected):
			nodes[selected]["root"].position=p;positions[selected]=p;refresh_links(false)
func world_tap(pos:Vector2,from_mouse=false,precise_mouse=false):
	if note_placement>=0:
		var point=snap(plane_point(pos))
		var idx=note_placement;note_placement=-1;tool_cancel.hide()
		if idx==notes.size():
			notes.append(PRESETS.note("Your note",point.x,point.z));notes[-1]["pos"]=point
			var side=sticker_side(pos)
			if not side.is_empty():notes[-1]["attachment"]=side
			rebuild_notes();edit_note(idx)
		elif idx<notes.size():
			notes[idx]["pos"]=point;notes[idx].erase("attachment");var side=sticker_side(pos)
			if not side.is_empty():notes[idx]["attachment"]=side
			rebuild_notes()
		return
	if placement>=0:
		var p=snap(plane_point(pos))
		if valid_position(p,placement):
			var is_platform=placement==PLATFORM_PART
			var id=make_platform(p) if is_platform else place_vessel(placement,p)
			set_tool(0)
			if is_platform:select_platform(id)
			else:choose_vessel(id);message("Vessel placed")
		else:message("Choose a clear grid position")
		return
	if tool==1:connect_port(pick_port(pos,not from_mouse and not precise_mouse));return
	if tool==0:
		var valve=pick_valve(pos,not from_mouse and not precise_mouse)
		if valve>=0:
			toggle_valve(valve)
			return
		if begin_equipment(pos,not from_mouse and not precise_mouse):finish_equipment(pos);return
		var nh=note_hit(pos)
		if nh.x>=0:
			if nh.y==1:edit_note(nh.x)
			elif nh.y==2:run_note(nh.x)
			elif from_mouse:note_drag=nh.x;drag_offset=drag_anchor_offset(notes[nh.x]["pos"],pos)
			return
	if tool==0 and is_instance_valid(bench_toy):
		var distance:float=bench_toy.hit(camera,pos)
		if is_finite(distance):
			var obstruction=physical_ray_pick(pos)
			if obstruction.is_empty() or distance<float(obstruction.get("distance",INF)):
				bench_toy.kick();return
	var id=pick(pos,not from_mouse and not precise_mouse)
	if tool==2:
		if id<0:return
		if pour_source<0:pour_source=id;choose_vessel(id);message("Click destination vessel.");return
		if pour_source==id:message("Choose a different vessel.");return
		var origin=pour_source;open_transfer(origin,id)
		return
	var physical=physical_ray_pick(pos)
	if tool==0 and str(physical.get("kind",""))=="platform":select_platform(int(physical["id"]));return
	var probe=molecule_target_at(pos)
	if not probe.is_empty() and str(probe.get("kind","")) not in ["vessel","condenser"]:
		if not from_mouse:LabShell.inspect_target(self,probe,pos,false,not precise_mouse)
		return
	choose_vessel(id)
	if not from_mouse:LabShell.inspect_target(self,probe,pos,false,not precise_mouse)
	if from_mouse:
		pan_drag=id<0;dragging=id>=0;drag_anchor=pos
		if pan_drag:mouse_pan_depth=maxf(.5,(camera_anchor_at(pos)-camera.global_position).dot(-camera.global_basis.z))
		if dragging:drag_offset=drag_anchor_offset(nodes[id]["root"].position,pos)
	return

func make_flow_arrow(parent:Node3D,color:Color=Color("f52238"))->Node3D:
	var root=Node3D.new();parent.add_child(root)
	var sleeve=make_flow_sleeve(root,color,1.)
	set_flow_path(sleeve,PackedVector3Array([Vector3(0,-.22,0),Vector3(0,.22,0)]),.034)
	root.set_meta("flow_sleeve",sleeve)
	return root
func make_flow_sleeve(parent:Node3D,color:Color,count:float=1.)->MeshInstance3D:
	var sleeve=MeshInstance3D.new();parent.add_child(sleeve)
	var m=ShaderMaterial.new();m.shader=HOSE_FLOW;m.set_shader_parameter("flow_color",color);m.set_shader_parameter("pattern_count",count);m.render_priority=4
	sleeve.material_override=m;sleeve.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;sleeve.hide()
	return sleeve
func set_flow_path(sleeve:MeshInstance3D,pts:PackedVector3Array,radius:float,fade_a:float=.12,fade_b:float=.12):
	sleeve.mesh=HOSE.tube(pts,radius,8)
	var length=0.
	for i in range(1,pts.size()):length+=pts[i].distance_to(pts[i-1])
	sleeve.material_override.set_shader_parameter("path_uv_length",length/maxf(.0001,radius*TAU))
	sleeve.material_override.set_shader_parameter("fade_start",fade_a)
	sleeve.material_override.set_shader_parameter("fade_end",fade_b)
func make_valve(parent:Node3D)->Dictionary:
	var root=Node3D.new();parent.add_child(root)
	# Small opaque borosilicate/PTFE-style stopcock. The central hose is
	# concealed by the body; the two spigots sleeve its real curved path.
	var body=RENDER_ROOM.metal(Color("c4d2d3"),.21);var collar=RENDER_ROOM.metal(Color("77858a"),.23)
	var body_mesh=add_mesh(root,ASSETS.cylinder(.118,.31,32),Vector3.ZERO,body)
	var stem=add_mesh(root,ASSETS.cylinder(.082,.19,24),Vector3(0,0,.115),collar);stem.rotation.x=PI*.5
	var pivot=Node3D.new();pivot.position=Vector3(0,0,.22);root.add_child(pivot)
	var grip_mat=mat(Color("528ea9"),.32)
	var hub=add_mesh(pivot,ASSETS.cylinder(.083,.065,24),Vector3.ZERO,grip_mat);hub.rotation.x=PI*.5
	# Rounded wing lever, parallel to the line when open, across it when shut.
	var handle=add_mesh(pivot,ASSETS.sphere(.12,24,12),Vector3.ZERO,grip_mat);handle.scale=Vector3(.53,1.62,.34)
	var spigots:Array=[]
	var details:Array=[]
	var seal=RENDER_ROOM.solid(Color("#e1ddc7"),.40)
	for dy in [-.135,.135]:
		details.append(add_mesh(root,ASSETS.cylinder(.124,.032,32),Vector3(0,dy,0),seal))
	var nut=add_mesh(root,ASSETS.cylinder(.092,.044,6),Vector3(0,0,.184),collar);nut.rotation.x=PI*.5;details.append(nut)
	for sign in [-1.,1.]:
		var fitting=add_mesh(root,ASSETS.cylinder(.088,.17,24),Vector3(0,sign*.19,0),collar)
		spigots.append(fitting)
	var label3=text3(root,"OPEN",Vector3.ZERO,.0052);label3.no_depth_test=true;label3.visible=WORLD_LABELS_ENABLED
	var badge=Node3D.new();badge.position=Vector3(0,0,.26);root.add_child(badge)
	return {"root":root,"pivot":pivot,"handle":handle,"label":label3,"meshes":[body_mesh,stem,hub,handle]+spigots+details,"spigots":spigots,"badge_anchor":badge}
func place_valve(valve:Dictionary,points:PackedVector3Array)->void:
	var seat=HOSE.valve_seat(points)
	if seat.is_empty():return
	var root:Node3D=valve["root"];var y:Vector3=seat["axis"]
	# Keep the stem facing the normal front of the workbench, avoiding
	# arbitrary Quaternion roll on sloped/vertical hose routes.
	var reference=Vector3.BACK if absf(y.dot(Vector3.BACK))<.92 else Vector3.UP
	var z=(reference-y*y.dot(reference)).normalized();var x=y.cross(z).normalized();z=x.cross(y).normalized()
	root.position=seat["center"];root.basis=Basis(x,y,z).scaled(Vector3.ONE*float(seat["scale"]))
	for i in 2:
		var spigot:MeshInstance3D=valve["spigots"][i]
		var p:Vector3=seat["first"] if i==0 else seat["last"]
		var t:Vector3=seat["first_tangent"] if i==0 else seat["last_tangent"]
		# Existing hose points are in shared pipes-local coordinates.
		spigot.position=root.transform.affine_inverse()*p
		spigot.basis=Basis(Quaternion(Vector3.UP,(root.basis.inverse()*t).normalized()))
func update_valve(n:Dictionary,opened:bool):
	var data:Dictionary=n["valve"];data["pivot"].rotation.z=0. if opened else PI*.5
	data["handle"].material_override.albedo_color=Color("528ea9") if opened else Color("bf7959")
	data["label"].text="OPEN" if opened else "CLOSED";data["label"].modulate=Color("9cebc2") if opened else Color("ffc0c4")
	data["label"].global_position=data["root"].global_position+Vector3.UP*.29
func pick_valve(screen:Vector2,touch=false)->int:
	var hit=physical_pick(screen,touch)
	if hit.get("kind","")=="valve":return int(hit["id"])
	if not touch or not hit.is_empty() and hit.get("kind","")!="link":return -1
	# Small touch halo only if the actual ray missed or touched the same hose.
	# Never capture through a vessel or another physical component.
	var best=-1
	for n in hose_nodes.values():
		if not hit.is_empty() and int(hit["id"])!=int(n["idx"]):continue
		var root:Node3D=n["valve"]["root"]
		if not root.is_visible_in_tree() or camera.is_position_behind(root.global_position):continue
		if camera.unproject_position(root.global_position).distance_to(screen)>10.:continue
		if best>=0:return -1
		best=int(n["idx"])
	return best
func toggle_valve(idx:int):
	var values:PackedInt32Array=world.link_valves()
	if idx<0 or idx>=values.size():return
	var opened=values[idx]==0
	if world.set_valve(idx,opened):
		refresh_links(true);refresh_throughput();update_hose_motion(0.);update_transfer_preview()
		message("Valve opened" if opened else "Valve closed - link retained")
func liquid_tube_exists(a:int,b:int)->bool:
	var links:PackedFloat32Array=world.links()
	for i in range(0,links.size(),5):
		if links[i+1]>=2. and ((int(links[i])==a and int(links[i+2])==b) or (int(links[i])==b and int(links[i+2])==a)):return true
	return false
func update_hose_motion(delta:float):
	for v in nodes.values():
		if int(v["kind"])==4:v["drain_flow"]=0.
	if hose_nodes.is_empty():return
	var links:PackedFloat32Array=world.links();var rates:PackedFloat32Array=world.link_flows();var valves:PackedInt32Array=world.link_valves();var phases:PackedInt32Array=world.link_transport_phases()
	for i in range(0,links.size(),5):
		var a=int(links[i]);var pa=int(links[i+1]);var b=int(links[i+2]);var pb=int(links[i+3]);var key="%d:%d-%d:%d"%[a,pa,b,pb]
		if not hose_nodes.has(key):continue
		var n=hose_nodes[key];var idx=int(i/5)*2;var opened=valves[int(i/5)]!=0
		var gas=phases[int(i/5)]==2;var flow=float(rates[idx if gas else idx+1])
		if pa>=2 and opened:
			var manual=0.
			for j in flow_jobs:
				if j.get("sealed",false) and int(j["source"])==a and int(j["target"])==b:manual+=float(j.get("accepted_rate",0.))
				if j.get("sealed",false) and int(j["source"])==b and int(j["target"])==a:manual-=float(j.get("accepted_rate",0.))
			if absf(manual)>1e-12:
				gas=false;flow=float(rates[idx+1])+manual
		n["content"].set_phase(gas)
		var sleeve:MeshInstance3D=n["sleeve"];var mode=link_layer(key)
		var contents=n["content"];var can_show=opened and not n["tube"].get_meta("hose_blocked",false) and mode!=SURFACE.LAYER
		if not gas and opened:
			if flow>0. and int(nodes[a]["kind"])==4:nodes[a]["drain_flow"]+=flow
			if flow<0. and int(nodes[b]["kind"])==4:nodes[b]["drain_flow"]-=flow
		var physical_strength=float(n.get("steam_activity",0.)) if gas else TUBE_CONTENT.flow_activity(flow)
		contents.show_flow(physical_strength if can_show else 0.,bool(n.get("steam_reverse",false)) if gas else flow<0.);contents.tick(delta,paused,animation_rate)
		if not gas:update_wall_inflow(n,b if flow>=0. else a,pb if flow>=0. else pa,physical_strength if can_show else 0.,delta)
		var show=(mode==5 or (mode==4 and gas)) and opened and not n["tube"].get_meta("hose_blocked",false)
		if not show:MOTION.clear(sleeve);continue
		var sm:ShaderMaterial=sleeve.material_override
		if mode==4:sm.set_shader_parameter("flow_color",Color("f52238"))
		else:sm.set_shader_parameter("flow_color",Color("3aa8ff") if not gas and (int(nodes[a]["kind"]) in [4,5] or int(nodes[b]["kind"]) in [4,5]) else Color("f52238"))
		sm.set_shader_parameter("pressure_mode",mode==4)
		MOTION.animate(sleeve,flow,MOTION.GAS_FLOOR if gas else MOTION.LIQUID_FLOOR,10.,delta,0. if paused else delta*animation_rate)
func port_transform(id:int,port:int)->Transform3D:
	return nodes[id]["port_mounts"][port].world_transform(nodes[id]["root"])
func port_axis(id:int,port:int)->Vector3:
	return port_transform(id,port).basis.y.normalized()
func physical_hose_obstacles()->Array:
	var result=[]
	for id in platforms:
		for mesh in platforms[id].parts():
			result.append({"owner":-1000-int(id),"box":mesh.global_transform*mesh.get_aabb()})
	for id in nodes:
		for physical in nodes[id]["hose_obstacles"]:
			if not is_instance_valid(physical) or not physical.is_visible_in_tree():continue
			# A detached stopper is an independent movable plug, not a fitting
			# or obstacle that must reroute an existing connected hose.
			var plug:Node3D=nodes[id]["vent"]
			if (id==vent_drag or int(row_for(id).get("closure",1))==0) and (physical==plug or plug.is_ancestor_of(physical)):continue
			var bounds:AABB=physical.global_transform*physical.get_aabb()
			if bounds.size.length_squared()>.000001:result.append({"owner":id,"box":bounds})
	return result
func sync_port_stoppers()->void:
	if world==null:return
	var occupied:Dictionary={};var links:PackedFloat32Array=world.links()
	for i in range(0,links.size(),5):
		occupied[Vector2i(int(links[i]),int(links[i+1]))]=true;occupied[Vector2i(int(links[i+2]),int(links[i+3]))]=true
	for id in nodes:
		var n:Dictionary=nodes[id]
		for p in n["port_stoppers"].size():
			var free=not occupied.has(Vector2i(id,p)) and (int(n["kind"])!=8 or p>=2);n["port_stoppers"][p].visible=free;n["ports"][p].visible=free and tool==1
func refresh_links(update_ui=true):
	sync_port_stoppers()
	var obstacles=physical_hose_obstacles()
	var links:PackedFloat32Array=world.links();var valves:PackedInt32Array=world.link_valves()
	var old=-1;var keep={}
	if link_select!=null and link_select.selected>=0:old=link_select.get_item_id(link_select.selected)
	if update_ui and link_select!=null:link_select.clear()
	for i in range(0,links.size(),5):
		var a=int(links[i]);var pa=int(links[i+1]);var b=int(links[i+2]);var pb=int(links[i+3])
		if not nodes.has(a) or not nodes.has(b):continue
		if pa<0 or pb<0 or pa>=nodes[a]["port_mounts"].size() or pb>=nodes[b]["port_mounts"].size():continue
		var key="%d:%d-%d:%d"%[a,pa,b,pb];keep[key]=true
		var ta=port_transform(a,pa);var tb=port_transform(b,pb)
		var start=ta.origin;var end=tb.origin
		var da=ta.basis.y.normalized();var db=tb.basis.y.normalized()
		var ra:float=nodes[a]["port_mounts"][pa].radius;var rb:float=nodes[b]["port_mounts"][pb].radius
		if not hose_nodes.has(key):
			var root=Node3D.new();pipes.add_child(root)
			var tube=MeshInstance3D.new();root.add_child(tube)
			# A clear glass jacket with the same specular/edge optics as vessels.
			var tube_glass=RENDER_ROOM.glass(Color(.94,.98,1.,.025),.62);tube_glass.set_shader_parameter("reflection_scale",.72)
			tube_glass.set_shader_parameter("refraction_strength",.006)
			tube_glass.set_meta("rt_tube",true);tube.material_override=tube_glass;tube.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var content=TUBE_CONTENT.new();root.add_child(content);content.build(pa<2)
			var fittings=mat(Color("779199"),.28)
			var ca=HOSE.collar(root,start,da,fittings,PORT_GEOMETRY.HOSE_RADIUS,ra);var cb=HOSE.collar(root,end,db,fittings,PORT_GEOMETRY.HOSE_RADIUS,rb)
			var drain=pa>=2 and (int(nodes[a]["kind"]) in [4,5] or int(nodes[b]["kind"]) in [4,5])
			var sleeve=make_flow_sleeve(root,Color("3aa8ff") if drain else Color("f52238"))
			var valve=make_valve(root)
			hose_nodes[key]={"root":root,"tube":tube,"content":content,"steam_activity":0.,"steam_reverse":false,"a":ca,"b":cb,"sleeve":sleeve,"valve":valve,"phase":0.,"idx":int(i/5)}
		var n=hose_nodes[key];n["idx"]=int(i/5)
		var was_blocked=bool(n["tube"].get_meta("hose_blocked",false))
		var gravity=pa>=2 and (int(nodes[a]["kind"]) in [4,5] or int(nodes[b]["kind"]) in [4,5])
		if HOSE.update_hose(n["tube"],start,end,da,db,PORT_GEOMETRY.HOSE_RADIUS,.08,32 if RENDER_ROOM.desktop_quality() else 16,obstacles,a,b,gravity):
			HOSE.place_collar(n["a"],start,da)
			HOSE.place_collar(n["b"],end,db)
			var pts:PackedVector3Array=n["tube"].get_meta("hose_spine")
			var blocked=bool(n["tube"].get_meta("hose_blocked",false))
			n["content"].route(pts,.042 if n["content"].vapor else .022,0. if n["content"].vapor else .029)
			n["valve"]["root"].visible=not blocked
			n["tube"].visible=not blocked
			# Extend only the visual spine through the glass nozzles, not the physical hose.
			var visual_pts=PackedVector3Array()
			var ma=nodes[a]["port_mounts"][pa];var mb=nodes[b]["port_mounts"][pb]
			var ea=clampf(ma.origin.distance_to(ma.seat)-.006,.025,.25);var eb=clampf(mb.origin.distance_to(mb.seat)-.006,.025,.25)
			if pts.size()>=2:
				visual_pts.append(start-da*ea);visual_pts.append_array(pts);visual_pts.append(end-db*eb)
			var visual_length=0.
			for k in range(1,visual_pts.size()):visual_length+=visual_pts[k].distance_to(visual_pts[k-1])
			set_flow_path(n["sleeve"],visual_pts,minf(.047,minf(ra,rb)*.72),clampf(ea/maxf(visual_length,.01),.025,.22),clampf(eb/maxf(visual_length,.01),.025,.22))
			if blocked:n["sleeve"].hide()
			if blocked and not was_blocked:message("Hose route blocked: move equipment apart. Connection retained in simulation.")
			if pts.size()>2:place_valve(n["valve"],pts)
		var opened=valves[int(i/5)]!=0;update_valve(n,opened)
		if update_ui and link_select!=null:
			var status="Open" if opened else "Closed"
			if n["tube"].get_meta("hose_blocked",false):status+=" - route blocked"
			link_select.add_item("%s %d-%d | %s"%["Gas" if pa<2 else "Drain" if gravity else "Side",a+1,b+1,status],int(i/5))
	for key in hose_nodes.keys():
		if not keep.has(key):hose_nodes[key]["root"].queue_free();hose_nodes.erase(key);link_view_pins.erase(key)
	if update_ui and link_select!=null and link_select.item_count>0:link_select.select(clampi(old,0,link_select.item_count-1))
	if update_ui:update_link_controls()
	sync_surface_geometry()
	if WORLD_LABELS_ENABLED and is_instance_valid(throughput_overlay):throughput_overlay.sync_geometry(camera,nodes,hose_nodes)
func sync_surface_geometry():
	var links:PackedFloat32Array=world.links();var valves:PackedInt32Array=world.link_valves()
	for i in range(0,links.size(),5):
		var a=int(links[i]);var pa=int(links[i+1]);var b=int(links[i+2]);var pb=int(links[i+3]);var key="%d:%d-%d:%d"%[a,pa,b,pb]
		if not nodes.has(a) or not nodes.has(b) or not hose_nodes.has(key):continue
		SURFACE.geometry(world,hose_nodes[key],int(i/5),nodes[a],pa,nodes[b],pb)
		var n:Dictionary=hose_nodes[key];var state:int=world.gravity_drain_state(int(i/5))
		if state<0 and valves[int(i/5)]!=0:
			n["valve"]["label"].text="DRAIN HELD";n["valve"]["label"].modulate=Color("f7c77b")
		elif n["valve"]["label"].text=="DRAIN HELD":update_valve(n,valves[int(i/5)]!=0)
func label(parent:Control,t:String,n=13,color=Color("dae8f1"))->Label:
	var l=Label.new();l.text=t;l.add_theme_font_size_override("font_size",n);l.add_theme_color_override("font_color",color);l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(l);return l
func button(parent:Control,t:String,cb:Callable)->Button:
	var b=Button.new();b.text=t;b.custom_minimum_size.y=30.;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(cb);parent.add_child(b);return b
func option(parent:Control,items:Array)->OptionButton:
	var o=OptionButton.new();o.fit_to_longest_item=false;o.custom_minimum_size.y=30.;o.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in items:o.add_item(str(i))
	parent.add_child(o);return o
func spin(parent:Control,lo:float,hi:float,step:float,value:float):
	var b=NUMBER_FIELD.new();b.min_value=lo;b.max_value=hi;b.step=step;b.value=value;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(b);return b
func panel(parent:Control,rect:Vector4,anchor_right=false)->PanelContainer:
	var p=PanelContainer.new();parent.add_child(p);p.add_theme_stylebox_override("panel",LabShell.panel_style(9.))
	if anchor_right:p.anchor_left=1.;p.anchor_right=1.
	p.anchor_bottom=1.;p.offset_left=rect.x;p.offset_top=rect.y;p.offset_right=rect.z;p.offset_bottom=rect.w
	return p
func build_ui():
	var ui=CanvasLayer.new();add_child(ui);var canvas=LabShell.full_canvas(ui)
	sticky_layer=Control.new();sticky_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);sticky_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(sticky_layer)
	throughput_overlay=THROUGHPUT.new();add_child(throughput_overlay);throughput_overlay.visible=WORLD_LABELS_ENABLED
	var left=panel(canvas,Vector4(10,66,266,-LabShell.DEBUG_DESKTOP_RESERVE));left_panel=left
	catalog_shell=VBoxContainer.new();catalog_shell.add_theme_constant_override("separation",3);left.add_child(catalog_shell)
	var workbench_header=HBoxContainer.new();catalog_shell.add_child(workbench_header)
	catalog_header=label(workbench_header,"WORKBENCH",13,Color("92d3da"));catalog_header.size_flags_horizontal=Control.SIZE_EXPAND_FILL;catalog_header.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	catalog_sticky=VBoxContainer.new();catalog_sticky.add_theme_constant_override("separation",3);catalog_shell.add_child(catalog_sticky);catalog_sticky.hide()
	catalog_inline_filters=HBoxContainer.new();catalog_inline_filters.add_theme_constant_override("separation",4);catalog_sticky.add_child(catalog_inline_filters);catalog_inline_filters.hide()
	left_scroll=ScrollContainer.new();left_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;left_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO;left_scroll.scroll_deadzone=8;left_scroll.mouse_force_pass_scroll_events=false;left_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;catalog_shell.add_child(left_scroll)
	var leftcol=VBoxContainer.new();leftcol.size_flags_horizontal=Control.SIZE_EXPAND_FILL;left_scroll.add_child(leftcol)
	workbench_header_close=button(workbench_header,"×",func():show_drawer(-1));workbench_header_close.custom_minimum_size=Vector2(48.,48.);workbench_header_close.size_flags_horizontal=Control.SIZE_SHRINK_END;workbench_header_close.tooltip_text="Close workbench";workbench_header_close.accessibility_name="Close catalog"
	workbench_toggle=button(canvas,"›",func():show_drawer(-1 if workspace_open else 0));workbench_toggle.custom_minimum_size=Vector2(34.,34.);workbench_toggle.size=workbench_toggle.custom_minimum_size;workbench_toggle.tooltip_text="Expand workbench";workbench_toggle.z_index=1
	preset_select=option(leftcol,[])
	for i in PRESETS.VISIBLE:preset_select.add_item(PRESETS.visible_name(i,str(presets[i]["name"])),i)
	preset_select.tooltip_text="Load an editable prepared experiment"
	preset_select.item_selected.connect(func(i):
		if scenario_ui!=null:scenario_ui.choose(i)
		else:load_preset(preset_select.get_item_id(i)))
	preset_select.select(preset_select.get_item_index(active_preset))
	palette_tabs=TabContainer.new();palette_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;leftcol.add_child(palette_tabs)
	var parts=VBoxContainer.new();parts.name="Parts";palette_tabs.add_child(parts);parts_panel=parts
	catalog_part_title=label(parts,"EQUIPMENT",11,Color("92d3da"))
	part_grid=GridContainer.new();part_grid.columns=3;part_grid.add_theme_constant_override("h_separation",4);part_grid.add_theme_constant_override("v_separation",4);parts.add_child(part_grid)
	var compact_names=["Beaker","Round flask","Test tube","Receiver","Condenser","Staged column","Platform","Tall mixer","Open tray"]
	for i in TYPES.size():
		var b=CATALOG_TILE.new();part_grid.add_child(b);b.setup(compact_names[i],ICON.icon(PART_ICONS[i]),"","Place "+TYPES[i]+" on the bench");b.pressed.connect(begin_place.bind(i))
	var utility=HBoxContainer.new();parts.add_child(utility);catalog_utilities=utility
	var reset_view_btn=button(utility,"View",reset_view);reset_view_btn.icon=ICON.icon("reset");reset_view_btn.tooltip_text="Reset camera view";reset_view_btn.add_theme_font_size_override("font_size",10);reset_view_btn.custom_minimum_size.y=27.
	var connect_btn=button(utility,"Link",func():set_tool(1));connect_btn.icon=ICON.icon("connect");connect_btn.tooltip_text="Connect two compatible ports";connect_btn.add_theme_font_size_override("font_size",10);connect_btn.custom_minimum_size.y=27.
	# Notes are independent of the equipment catalog and stay close to its toggle.
	note_add_button=button(canvas,"",begin_new_note);note_add_button.custom_minimum_size=Vector2(34.,34.);note_add_button.size=note_add_button.custom_minimum_size;note_add_button.tooltip_text="Place an editable lab note";note_add_button.accessibility_name="Add notebook sticker";note_add_button.z_index=1
	var sticker=Image.new();sticker.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path fill="#e4d9ac" stroke="#fcf1ce" stroke-width="1.4" d="M4 3h16v13l-5 5H4zM15 21v-5h5"/><path fill="none" stroke="#52616a" stroke-width="1.2" d="M7 8h9M7 11h9M7 14h5"/></svg>');note_add_button.icon=ImageTexture.create_from_image(sticker)
	home_view_button=button(canvas,"",reset_view);home_view_button.icon=ICON.icon("reset");home_view_button.custom_minimum_size=Vector2(34.,34.);home_view_button.size=home_view_button.custom_minimum_size;home_view_button.tooltip_text="Overview";home_view_button.accessibility_name="Reset camera to lab overview";home_view_button.z_index=1
	visible_lamp_button=button(canvas,"Light",func():
		if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp):render_room.desk_lamp.set_power(not render_room.desk_lamp.enabled);refresh_fluorescence())
	uv_toggle_button=button(canvas,"UV",func():
		if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp):render_room.desk_lamp.set_uv_power(not render_room.desk_lamp.uv_enabled);refresh_fluorescence())
	for lamp_button in [visible_lamp_button,uv_toggle_button]:
		lamp_button.custom_minimum_size=Vector2(48.,34.);lamp_button.size=lamp_button.custom_minimum_size;lamp_button.toggle_mode=true;lamp_button.z_index=1
	visible_lamp_button.tooltip_text="Warm visible lamp";uv_toggle_button.tooltip_text="UV excitation (violet indicator)"
	platform_remove_button=button(canvas,"",remove_platform);platform_remove_button.icon=ICON.icon("trash");platform_remove_button.custom_minimum_size=Vector2(34.,34.);platform_remove_button.size=platform_remove_button.custom_minimum_size;platform_remove_button.tooltip_text="Remove selected empty platform";platform_remove_button.z_index=1;platform_remove_button.hide()
	visual_variant_button=button(canvas,"K demo",func():show_optical_variant(PRESETS.BUBBLE_SHOWCASE if active_preset==PRESETS.POTASSIUM_SHOWCASE else PRESETS.POTASSIUM_SHOWCASE));visual_variant_button.custom_minimum_size=Vector2(74.,34.);visual_variant_button.size=visual_variant_button.custom_minimum_size;visual_variant_button.tooltip_text="Virtual potassium comparison";visual_variant_button.z_index=1;visual_variant_button.hide()
	workbench_toggle.item_rect_changed.connect(position_catalog_note);get_viewport().size_changed.connect(position_catalog_note);LabShell.compact_layout_changed.connect(func(_on):position_catalog_note.call_deferred())
	link_controls=VBoxContainer.new();parts.add_child(link_controls)
	link_select=option(link_controls,[]);link_select.tooltip_text="Select a tube to configure or disconnect";link_select.item_selected.connect(func(_i):update_link_controls())
	var pump_row=HBoxContainer.new();link_controls.add_child(pump_row);pump_rate=spin(pump_row,-20.,20.,1.,5.)
	pump_button=button(pump_row,"Set flow",func():
		if link_select.selected>=0:message("Pump configured" if world.pump(link_select.get_selected_id(),pump_rate.value) else "Liquid tubes only"))
	button(link_controls,"Open / close valve",func():
		if link_select.selected>=0:toggle_valve(link_select.get_selected_id()))
	button(link_controls,"Disconnect tube",func():
		if link_select.selected>=0:world.disconnect_link(link_select.get_selected_id());refresh_links();message("Disconnected"))
	gesture_help=label(parts,"Right drag: orbit · middle drag: pan",12,Color("9db7c9"))
	var substances=VBoxContainer.new();substances.name="Materials";palette_tabs.add_child(substances);chem_panel=substances
	desktop_sections=VBoxContainer.new();desktop_sections.add_theme_constant_override("separation",7);leftcol.add_child(desktop_sections);desktop_sections.hide()
	catalog_chem_separator=HSeparator.new();substances.add_child(catalog_chem_separator);catalog_chem_title=label(substances,"CHEMICALS",11,Color("92d3da"))
	search=LineEdit.new();search.placeholder_text="Find chemical / formula";search.add_theme_font_size_override("font_size",13);search.custom_minimum_size.y=48.;substances.add_child(search)
	var filters=HBoxContainer.new();filters.add_theme_constant_override("separation",4);substances.add_child(filters);catalog_filter_row=filters
	categories=option(filters,["All"]+CATEGORY.keys());categories.add_theme_font_size_override("font_size",12);categories.custom_minimum_size.y=48.
	catalog_count=label(filters,"",10,Color("94abb7"));catalog_count.autowrap_mode=TextServer.AUTOWRAP_OFF;catalog_count.custom_minimum_size.x=43.;catalog_count.size_flags_horizontal=Control.SIZE_SHRINK_END;catalog_count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	# Compact dose controls precede the grid; choosing a tile brings them into view.
	dose_card=PanelContainer.new();dose_card.add_theme_stylebox_override("panel",LabShell.panel_style(4.));substances.add_child(dose_card)
	var dose_col=VBoxContainer.new();dose_col.add_theme_constant_override("separation",3);dose_card.add_child(dose_col)
	var selected_row=HBoxContainer.new();dose_col.add_child(selected_row)
	material_icon=TextureRect.new();material_icon.custom_minimum_size=Vector2(27,25);material_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;material_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;selected_row.add_child(material_icon)
	material_name=label(selected_row,"Water",12);material_name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var info_btn=button(selected_row,"Info",func():open_chemical_info(selected_material));info_btn.custom_minimum_size=Vector2(48.,48.);info_btn.size_flags_horizontal=Control.SIZE_SHRINK_END;info_btn.tooltip_text="Chemical reference information"
	dose_close=button(selected_row,"x",func():dose_open=false;dose_card.visible=not LabShell.compact_layout);dose_close.custom_minimum_size=Vector2(48.,48.);dose_close.size_flags_horizontal=Control.SIZE_SHRINK_END;dose_close.tooltip_text="Close dose controls";dose_close.hide()
	add_target=label(dose_col,"Select a vessel",10,GREEN)
	dose_target_picker=option(dose_col,[]);dose_target_picker.add_theme_font_size_override("font_size",11);dose_target_picker.custom_minimum_size.y=28.
	dose_target_picker.item_selected.connect(func(i):choose_vessel(dose_target_picker.get_item_id(i)))
	var dose_row=HBoxContainer.new();dose_col.add_child(dose_row);amount=spin(dose_row,0.,20000.,.0001,50.);unit=option(dose_row,["mmol","mL","g","mol"]);unit.select(1);unit.custom_minimum_size.x=58.;unit.add_theme_font_size_override("font_size",11)
	phase=option(dose_col,["Liquid / aqueous","Solid","Gas"]);phase.add_theme_font_size_override("font_size",11);phase.custom_minimum_size.y=25.
	phase.item_selected.connect(func(_i):update_catalog_phase_display())
	dose_conversion=label(dose_col,"",10,Color("9cc0c9"));dose_conversion.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dose_feedback=label(dose_col,"",10,GREEN);dose_feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	unit.item_selected.connect(func(_i):update_dose_conversion());amount.value_changed.connect(func(_v):update_dose_conversion())
	var actions=HBoxContainer.new();dose_col.add_child(actions)
	add_button=button(actions,"+ Add",func():dose_selected(false));take_button=button(actions,"- Remove",func():dose_selected(true))
	for b in [add_button,take_button]:b.add_theme_font_size_override("font_size",12);b.custom_minimum_size.y=48. if LabShell.compact_layout else 30.
	materials=GridContainer.new();materials.columns=3;materials.add_theme_constant_override("h_separation",3);materials.add_theme_constant_override("v_separation",3);substances.add_child(materials)
	search.text_changed.connect(func(_t):filter_materials());categories.item_selected.connect(func(_i):filter_materials())
	left_scroll.resized.connect(update_catalog_columns);categories.select(0);filter_materials();select_material("Water");update_catalog_columns.call_deferred();position_catalog_note.call_deferred();build_chemical_info()
	var right=panel(canvas,Vector4(-282,66,-10,-12),true);right_panel=right
	var scroll=ScrollContainer.new();right.add_child(scroll);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var r=VBoxContainer.new();r.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(r)
	var settings_header=HBoxContainer.new();r.add_child(settings_header)
	selection_title=label(settings_header,"Select glassware",16,GREEN);selection_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var close_settings=button(settings_header,"×",func():show_drawer(-1));close_settings.size_flags_horizontal=Control.SIZE_SHRINK_END;close_settings.tooltip_text="Close vessel controls"
	summary=label(r,"",13);summary.tooltip_text="Usable fill is 90% of nominal glassware volume; remaining headspace is required by this reduced model."
	inspector_tabs=TabContainer.new();inspector_tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL;r.add_child(inspector_tabs)
	var vessel_tab=VBoxContainer.new();vessel_tab.name="Vessel";inspector_tabs.add_child(vessel_tab)
	var contents_tab=VBoxContainer.new();contents_tab.name="Contents";inspector_tabs.add_child(contents_tab)
	var transfer_tab=VBoxContainer.new();transfer_tab.name="Transfer";inspector_tabs.add_child(transfer_tab)
	r=vessel_tab
	atmosphere_badge=label(r,"Sealed / evacuated",12,Color("a9c6d5"))
	var air_row=HBoxContainer.new();r.add_child(air_row);air_controls=air_row
	for i in range(3):
		var b=button(air_row,["Open","Seal","Vacuum"][i],set_atmosphere.bind(i));b.icon=ICON.icon(["open","seal","vacuum"][i]);b.tooltip_text=["Admit external air","Seal without removing trapped gas","Evacuate gas and seal"][i]
	closure=option(r,["Open to air","Sealed","Evacuated"]);closure.hide()
	closure.item_selected.connect(func(i):
		if not ui_loading and selected>=0:world.closure(selected,i);refresh_world(false))
	heat_row=HBoxContainer.new();r.add_child(heat_row);heater=CheckButton.new();heater.text="Heat";heater.icon=ICON.icon("heat");heater.tooltip_text="Enable temperature regulation for the selected vessel";heat_row.add_child(heater);temperature=spin(heat_row,0.,200.,.1,25.);temperature.suffix=" C";temperature.tooltip_text="Source setpoint (0 = off); medium temperature is model limited"
	stirrer=CheckButton.new();stirrer.text="Stir";stirrer.icon=ICON.icon("stir");r.add_child(stirrer)
	stir_power=HSlider.new();stir_power.min_value=0.;stir_power.max_value=1.;stir_power.step=.05;stir_power.value=.6;r.add_child(stir_power)
	reaction=CheckButton.new();reaction.text="Allow modeled reactions";reaction.button_pressed=true;r.add_child(reaction)
	heater.toggled.connect(func(_v):equipment_changed());temperature.value_changed.connect(func(_v):equipment_changed());stirrer.toggled.connect(func(_v):equipment_changed());stir_power.value_changed.connect(func(_v):equipment_changed());reaction.toggled.connect(func(_v):equipment_changed())
	button(r,"Composition",func():inspector_tabs.current_tab=1).icon=ICON.icon("molecule")
	button(r,"Transfer",begin_pour).icon=ICON.icon("transfer")
	button(r,"Remove",remove_selected).icon=ICON.icon("trash")
	r=contents_tab
	inventory=RichTextLabel.new();inventory.bbcode_enabled=true;inventory.custom_minimum_size.y=270.;inventory.add_theme_font_size_override("normal_font_size",12);inventory.scroll_active=true;r.add_child(inventory)
	notice=label(r,"",11,Color("9db7c9"))
	button(r,"Structural formulas",func():LabShell.toggle_molecules())
	r=transfer_tab
	button(r,"Choose destination",begin_pour).icon=ICON.icon("transfer")
	transfer_dialog=ConfirmationDialog.new();transfer_dialog.title="Pour liquid";transfer_dialog.ok_button_text="Pour";transfer_dialog.max_size=Vector2i(420,420);add_child(transfer_dialog)
	transfer_dialog.confirmed.connect(func():transfer_selected(transfer_mode.selected==1))
	r=VBoxContainer.new();r.custom_minimum_size.x=285.;transfer_dialog.add_child(r)
	label(r,"Destination",12,Color("a9c6d5"))
	destinations=option(r,[]);destinations.tooltip_text="Destination vessel"
	transfer_mode=option(r,["Open pour","Sealed tube"])
	transfer_mode_hint=label(r,"",11,Color("a9c6d5"))
	transfer_mode.item_selected.connect(func(_i):update_transfer_preview())
	transfer_preview=label(r,"",11,Color("a9c6d5"))
	transfer_amount=spin(r,0.,500.,.1,10.);transfer_amount.suffix=" mL"
	transfer_amount.tooltip_text="Click to type a volume; drag horizontally to adjust"
	transfer_amount.value_changed.connect(func(_v):update_transfer_preview())
	destinations.item_selected.connect(func(_i):update_transfer_preview())
	var shortcuts=HBoxContainer.new();r.add_child(shortcuts)
	button(shortcuts,"All",func():set_transfer_amount(transfer_all));button(shortcuts,"Fit",func():set_transfer_amount(transfer_fit))
	
	var top=PanelContainer.new();toolbar_panel=top;canvas.add_child(top);top.offset_left=274.;top.anchor_right=1.;top.offset_right=-290.;top.offset_top=66.;top.offset_bottom=108.;top.add_theme_stylebox_override("panel",LabShell.panel_style(5.))
	var tools=HBoxContainer.new();top.add_child(tools)
	play_button=button(tools,"",func():paused=not paused;accumulator=0.;animation_credit=0.;play_button.icon=ICON.icon("play" if paused else "pause"));play_button.icon=ICON.icon("pause");play_button.tooltip_text="Pause / resume simulation";play_button.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;play_button.custom_minimum_size=Vector2(38.,35.)
	rate_box=spin(tools,1.,MAX_RATE,.25,1.);rate_box.suffix="×";rate_box.drag_increment=.5;rate_box.custom_minimum_size.x=84.;rate_box.tooltip_text="Simulation speed 1×–60×. Click to type; drag horizontally. Actual speed may be CPU limited."
	rate_box.value_changed.connect(set_rate);set_rate(1.)
	reset_button=button(tools,"",reset_lab);reset_button.icon=ICON.icon("reset");reset_button.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;reset_button.custom_minimum_size=Vector2(38.,35.);reset_button.tooltip_text="Restore this experiment to its starting state"
	tool_cancel=button(tools,"×",func():set_tool(0));tool_cancel.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;tool_cancel.custom_minimum_size=Vector2(32.,35.);tool_cancel.tooltip_text="Cancel current tool";tool_cancel.hide()
	build_layer_rail(canvas)
	# Brief, non-interactive action feedback; no permanent bottom-right HUD.
	var status=PanelContainer.new();footer_panel=status;canvas.add_child(status);status.anchor_left=.5;status.anchor_right=.5;status.anchor_top=0.;status.anchor_bottom=0.;status.offset_left=-160.;status.offset_right=160.;status.offset_top=57.;status.offset_bottom=87.;status.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var toast_style=LabShell.panel_style(4.);toast_style.bg_color=Color(.035,.06,.095,.85);status.add_theme_stylebox_override("panel",toast_style)
	var footer=VBoxContainer.new();footer.mouse_filter=Control.MOUSE_FILTER_IGNORE;status.add_child(footer);feedback=label(footer,"",11,GREEN);feedback.mouse_filter=Control.MOUSE_FILTER_IGNORE;legend=label(footer,"",10,Color("b6cada"));legend.hide();status.hide()
	mobile_dock=PanelContainer.new();canvas.add_child(mobile_dock);mobile_dock.anchor_right=1.;mobile_dock.anchor_top=1.;mobile_dock.anchor_bottom=1.;mobile_dock.offset_left=8.;mobile_dock.offset_right=-8.;mobile_dock.offset_top=-55.;mobile_dock.offset_bottom=-7.;mobile_dock.add_theme_stylebox_override("panel",LabShell.panel_style(4.))
	var dock=HBoxContainer.new();mobile_dock.add_child(dock)
	for i in range(2):
		var b=button(dock,["Parts","Chem"][i],toggle_drawer.bind(i));b.icon=ICON.icon(["flask","molecule"][i]);b.custom_minimum_size.y=48.
		b.toggle_mode=true;drawer_buttons.append(b)
	mobile_dock.hide()
	set_tool(0);set_layer(0);update_link_controls();build_note_dialog()
## Existing material categories and dosing behavior remain backward compatible.
## New registry entries automatically enter the appropriate nominal-phase filter.
func category_names(category:String)->Array:
	var result:Array=CATEGORY.get(category,[]).duplicate()
	for name in CAT.names():
		if CAT.has_structure_entry(name):continue
		var nominal=str(CAT.registry_info(name).get("phase","unknown"))
		if (category=="Solvents" and nominal=="liquid") or (category=="Solids" and nominal=="solid") or (category=="Gases" and nominal=="gas"):
			if not result.has(name):result.append(name)
	return result
func catalog_phases(name:String)->Array:
	if name=="Water":return [0,2]
	if name in ["Sodium chloride","Sodium hydroxide"]:return [1,0]
	if name in ["Carbon dioxide","Oxygen","Nitrogen","Argon"]:return [2,0]
	if CATEGORY["Gases"].has(name):return [2]
	if CATEGORY["Solids"].has(name):return [1]
	if not CAT.has_structure_entry(name):
		var nominal=str(CAT.registry_info(name).get("phase","unknown"))
		if nominal=="solid":return [1]
		if nominal=="gas":return [2]
	return [0]
# One conversion for the catalogue and sticker actions. A missing reference
# stays unavailable rather than treating mass and volume as interchangeable.
func dose_mass(name:String)->float:
	var value=CAT.info(name).get("molar_mass_g_mol",CAT.registry_info(name).get("molar_mass_g_mol"))
	return float(value) if (value is float or value is int) and is_finite(float(value)) and float(value)>0. else 0.
func dose_volume_reference(name:String,p:int)->Dictionary:
	if p==1:return {} # Solid doses use mass/moles, not bulk mL.
	if p==2:
		return {"factor":101.325/(8.314462618*298.15),"label":"ideal gas @ 25°C, 101.325 kPa"}
	if p==0:
		var v=float(world.molar_volume(name))
		if v>0.:return {"factor":1./v,"label":"solver liquid volume"}
	var record=CAT.registry_info(name);var phase_name="liquid"
	if str(record.get("phase",""))!=phase_name:return {}
	var density:Dictionary=record.get("properties",{}).get("density_kg_m3",{});var rho=float(density.get("value",0.));var mw=dose_mass(name)
	if rho<=0. or mw<=0. or not is_finite(rho):return {}
	var temp=density.get("temperature_k");var pressure=density.get("pressure_pa")
	var condition=(" @ %.0f K"%float(temp)) if temp!=null else ""
	if pressure!=null:condition+=" / %.1f kPa"%(float(pressure)/1000.)
	return {"factor":rho/mw,"label":phase_name+" density reference"+condition}
func dose_factor(name:String,p:int,u:int)->float:
	match u:
		0:return 1.
		1:return float(dose_volume_reference(name,p).get("factor",0.))
		2:
			var mw=dose_mass(name);return 1000./mw if mw>0. else 0.
		3:return 1000.
	return 0.
func update_dose_unit_options(control:OptionButton,name:String,p:int):
	if not is_instance_valid(control):return
	for u in control.item_count:control.set_item_disabled(u,dose_factor(name,p,u)<=0.)
	if control.selected<0 or control.is_item_disabled(control.selected):control.select(0)
	control.tooltip_text="mL: phase-specific reference volume; g: registered molar mass. Unsupported conversions stay disabled."
func update_dose_conversion():
	if not is_instance_valid(dose_conversion) or not is_instance_valid(unit) or not is_instance_valid(phase):return
	var factor=dose_factor(selected_material,phase.selected,unit.selected)
	var q=amount.value*factor
	if unit.selected==1:
		dose_conversion.text=str(dose_volume_reference(selected_material,phase.selected).get("label","Volume reference unavailable"))
	elif unit.selected==2:dose_conversion.text="Mass → amount using registered molar mass." if factor>0. else "Molar mass unavailable."
	else:dose_conversion.text="Amount in solver units: %.6f mmol"%q if is_finite(q) and q>0. else "Enter a positive amount."
	if unit.selected in [1,2] and factor>0. and is_finite(q):dose_conversion.text+=" · %.6f mmol"%q
	if CAT.visual_profile(selected_material)=="surface-skater":dose_conversion.text+=" | Virtual sample limit applies."
func update_dose_target_picker():
	if not is_instance_valid(dose_target_picker):return
	var ids:Array=[]
	for d in rows:ids.append(int(d["id"]))
	if ids!=dose_target_ids:
		dose_target_ids=ids;dose_target_picker.clear()
		for d in rows:dose_target_picker.add_item(str(d.get("title","Vessel")),int(d["id"]))
	var index=dose_target_picker.get_item_index(selected)
	dose_target_picker.select(index)
func update_catalog_phase_display():
	if not is_instance_valid(phase):return
	var available=catalog_phases(selected_material)
	for i in phase.item_count:phase.set_item_disabled(i,not available.has(i))
	if not available.has(phase.selected):phase.select(int(available[0]))
	phase.visible=true
	update_dose_unit_options(unit,selected_material,phase.selected);update_dose_conversion()
func build_chemical_info():
	chem_info_dialog=AcceptDialog.new();chem_info_dialog.title="Chemical reference";chem_info_dialog.ok_button_text="Close";add_child(chem_info_dialog)
	var scroll=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.scroll_deadzone=8;scroll.mouse_force_pass_scroll_events=false;scroll.custom_minimum_size=Vector2(265.,230.);chem_info_dialog.add_child(scroll)
	chem_info_content=VBoxContainer.new();chem_info_content.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(chem_info_content)
func open_chemical_info(name:String):
	if not is_instance_valid(chem_info_dialog):return
	for child in chem_info_content.get_children():chem_info_content.remove_child(child);child.queue_free()
	var card=CHEM_INFO.card(name,catalog_phases(name),float(world.molar_volume(name)));chem_info_content.add_child(card)
	chem_info_dialog.title="Chemical reference"
	var dims=get_viewport().get_visible_rect().size
	chem_info_dialog.popup_centered(Vector2i(int(minf(350.,dims.x-16.)),int(minf(430.,dims.y-30.))))
func update_catalog_columns():
	if not is_instance_valid(left_scroll) or not is_instance_valid(part_grid) or not is_instance_valid(materials):return
	var columns=clampi(floori((left_scroll.size.x-13.)/78.),2,5)
	part_grid.columns=columns;materials.columns=columns
func filter_materials():
	if materials==null or categories==null:return
	var list=CAT.names()
	for group in CATEGORY.values():
		for name in group:
			if not list.has(name):list.append(name)
	if categories.selected>0:list=category_names(CATEGORY.keys()[categories.selected-1])
	list.sort()
	var query=search.text.strip_edges().to_lower();var shown=0
	for tile in material_tiles.values():tile.hide()
	for name in list:
		var key=str(name);var formula=str(CAT.info(key).get("formula",""))
		if not query.is_empty() and not key.to_lower().contains(query) and not formula.to_lower().contains(query):continue
		if not material_tiles.has(key):
			var tile=CATALOG_TILE.new();materials.add_child(tile)
			var mark:Texture2D=CAT.texture(key)
			tile.setup(key,mark if mark!=null else ICON.icon("molecule"),formula,key+" · "+formula);tile.set_chemical_info(key,catalog_phases(key),float(world.molar_volume(key)))
			tile.toggle_mode=true;tile.button_group=material_group;tile.pressed.connect(select_material.bind(key,true));material_tiles[key]=tile
		var tile:Button=material_tiles[key];tile.show();materials.move_child(tile,shown);tile.set_pressed_no_signal(key==selected_material);shown+=1
	catalog_count.text=str(shown)+" items"
func select_material(name:String,from_tile=false):
	selected_material=name;material_name.text=name+"  "+str(CAT.info(name).get("formula",""));material_icon.texture=CAT.texture(name)
	for key in material_tiles:material_tiles[key].set_pressed_no_signal(key==name)
	var p=int(catalog_phases(name)[0])
	phase.select(p);update_catalog_phase_display()
	var v:float=world.molar_volume(name)
	unit.select(1 if p==0 and v>0. else 0)
	amount.value=50. if name=="Water" else (10. if unit.selected==1 else .1)
	var virtual_sample=CAT.visual_profile(name)=="surface-skater"
	amount.visible=true;unit.visible=true;phase.visible=true;take_button.visible=not virtual_sample
	add_button.text="+ Add"
	add_button.tooltip_text="Virtual sample; registered formal products where supported." if virtual_sample else "Add selected amount"
	if virtual_sample:material_name.text=name+" | virtual sample"
	update_dose_conversion();dose_feedback.text=""
	if from_tile:
		dose_open=true;dose_card.show();update_catalog_phase_display();left_scroll.ensure_control_visible.call_deferred(dose_card)
func position_catalog_note():
	if not is_instance_valid(note_add_button) or not is_instance_valid(workbench_toggle):return
	note_add_button.position=Vector2(8.,103.) if LabShell.compact_layout else workbench_toggle.position+Vector2(38.,0.)
	if is_instance_valid(home_view_button):home_view_button.position=note_add_button.position+Vector2(38.,0.)
	if is_instance_valid(visible_lamp_button):visible_lamp_button.position=note_add_button.position+Vector2(76.,0.)
	if is_instance_valid(uv_toggle_button):uv_toggle_button.position=note_add_button.position+Vector2(128.,0.)
	if is_instance_valid(platform_remove_button):platform_remove_button.position=note_add_button.position+Vector2(180.,0.)
	if is_instance_valid(visual_variant_button):visual_variant_button.position=note_add_button.position+Vector2(218.,0.)
func begin_new_note():
	if notes.size()>=64:message("Notebook sticker limit reached");return
	set_tool(0);note_placement=notes.size();tool_cancel.show();show_drawer(-1);message("Tap a free bench position for the notebook sticker")
func dose_selected(remove:bool):
	if selected<0:message("Select a vessel first");return
	var factor=dose_factor(selected_material,phase.selected,unit.selected)
	if factor<=0.:message("This conversion has no supported reference");dose_feedback.text="Conversion unavailable.";return
	var q=amount.value*factor
	if not is_finite(q) or q<=0. or q>20000.:message("Amount is outside the supported range");dose_feedback.text="Choose a positive supported amount.";return
	if not remove:
		var before=flow_jobs.size()
		if start_dose(selected,selected_material,phase.selected,q) and flow_jobs.size()>before:
			flow_jobs[-1]["editor_dose"]=true;dose_feedback.text="Adding…"
		return
	if CAT.visual_profile(selected_material)=="surface-skater":return
	var accepted:float=world.take(selected,selected_material,phase.selected,q)
	message(("%s %.3f mmol "%["Removed" if remove else "Added",accepted])+selected_material if accepted>0. else "No amount accepted")
	if is_instance_valid(dose_feedback):dose_feedback.text="Removed %.6f / %.6f mmol"%[accepted,q]
	refresh_world(false)
func choose_vessel(id:int):
	selected_platform=-1
	if is_instance_valid(platform_remove_button):platform_remove_button.hide()
	selected=id if nodes.has(id) else -1
	for key in nodes:
		nodes[key]["selection"].hide()
		nodes[key]["tag"].modulate=GREEN if key==selected else Color.WHITE
	refresh_selection(true)
func equipment_changed():
	if ui_loading or selected<0:return
	var board=nodes[selected]["heater"]
	if board.built:
		board.setpoint=temperature.value;board.stir_setting=stir_power.value;board.update_visuals()
	if temperature.value==0.:heater.set_pressed_no_signal(false)
	world.equipment(selected,heater.button_pressed,temperature.value,stir_power.value if stirrer.button_pressed else 0.,reaction.button_pressed)
	refresh_world(false)
func action_spec(id:String,caption:String,icon:String,hint:String="")->Dictionary:
	return {"id":id,"label":caption,"icon":icon,"hint":hint if not hint.is_empty() else caption}
func molecule_actions_for(target:Dictionary)->Array:
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1));var actions=[]
	if kind=="link":
		var key=str(target.get("link",""))
		if not hose_nodes.has(key):return actions
		var opened=world.link_valves()[int(hose_nodes[key]["idx"]) ]!=0
		actions.append(action_spec("valve","Close valve" if opened else "Open valve","seal" if opened else "open"))
		var link_idx=int(hose_nodes[key]["idx"]);var links:PackedFloat32Array=world.links()
		if link_idx>=0 and link_idx*5+4<links.size() and links[link_idx*5+1]>=2.:actions.append(action_spec("flow","Set flow","motion","Control the signed liquid pump rate"))
		actions.append(action_spec("disconnect","Disconnect","connect","Remove this connection"));return actions
	if kind not in ["vessel","condenser","vent"] or not nodes.has(id):return actions
	var d=row_for(id)
	if d.is_empty():return actions
	if kind=="vent":return [action_spec("air","Seal" if int(d["closure"])==0 else "Admit air","seal" if int(d["closure"])==0 else "open")]
	if kind=="vessel":
		actions.append(action_spec("add","Add","molecule","Choose a substance and quantity"))
		if float(d["liquid_ml"])>.000001 and nodes.size()>1:actions.append(action_spec("pour","Pour","transfer","Choose a destination vessel"))
	if nodes.size()>1:actions.append(action_spec("connect","Connect","connect","Choose compatible mounting ports"))
	if kind=="vessel" and int(d["kind"])!=8:actions.append(action_spec("air","Seal" if int(d["closure"])==0 else "Admit air","seal" if int(d["closure"])==0 else "open"))
	# Less frequent settings are available from the model, not an always-open side panel.
	actions.append(action_spec("controls","Controls","beaker","Temperature, agitation, reactions, atmosphere and removal"))
	var board=nodes[id]["heater"]
	var heat_label="Cool" if kind=="condenser" else "Heat"
	var max_temp=float(d.get("temp_limit",95.))
	var target_temp=float(d.get("source_target",board.setpoint))
	actions.append({"id":"heat","label":heat_label,"icon":"heat","hint":"Source 0-200 C; medium model limit %d C"%max_temp,"control":true,"enabled":bool(d["heat"]),"min":0.,"max":200.,"effective_limit":max_temp,"step":.1,"value":clampf(target_temp,0.,200.)})
	if kind!="condenser":
		var stir=float(d["stir"]) if float(d["stir"])>0. else float(board.stir_setting)
		actions.append({"id":"stir","label":"Stir","icon":"stir","hint":"Toggle stirring; relative power","control":true,"enabled":float(d["stir"])>0.,"min":.05,"max":1.,"step":.01,"value":clampf(stir,.05,1.)})
	return actions
func molecule_control(target:Dictionary,action:String,value:float=-1.):
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1))
	if kind not in ["vessel","condenser"] or not nodes.has(id) or action not in ["heat","stir"] or (kind=="condenser" and action=="stir"):return
	var d=row_for(id)
	if d.is_empty():return
	var board=nodes[id]["heater"];var toggle=value<0.;var heat=bool(d["heat"]);var stirring=float(d["stir"])>0.
	var max_temp=200.;board.temp_max=max_temp
	if not board.built and heat and toggle:board.setpoint=clampf(float(d.get("source_target",board.setpoint)),0.,max_temp)
	if toggle:
		if action=="heat":heat=not heat and board.setpoint>0.
		else:stirring=not stirring
	else:
		if not is_finite(value):return
		if action=="heat":board.setpoint=clampf(value,0.,max_temp);heat=heat and board.setpoint>0.
		else:board.stir_setting=clampf(value,.05,1.)
	board.heat_on=heat;board.stir_on=stirring
	if world.equipment(id,heat,clampf(board.setpoint,0.,max_temp),board.stir_setting if stirring else 0.,bool(d["react"])):
		board.update_visuals()
		if toggle:refresh_world(true)
func molecule_action(target:Dictionary,action:String):
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1))
	if kind=="link":
		var key=str(target.get("link",""))
		if not hose_nodes.has(key):return
		var idx=int(hose_nodes[key]["idx"])
		if action=="valve":toggle_valve(idx)
		elif action=="flow":
			LabShell.hide_touch_summary();show_drawer(0)
			for j in link_select.item_count:
				if link_select.get_item_id(j)==idx:link_select.select(j);break
			update_link_controls()
		elif action=="disconnect":world.disconnect_link(idx);LabShell.hide_touch_summary();refresh_links();message("Disconnected")
		return
	if kind not in ["vessel","condenser","vent"] or not nodes.has(id):return
	choose_vessel(id);var d=row_for(id)
	match action:
		"pour":LabShell.hide_touch_summary();begin_pour()
		"add":LabShell.hide_touch_summary();show_drawer(1);message("Select a material and quantity")
		"connect":LabShell.hide_touch_summary();set_tool(1)
		"controls":LabShell.hide_touch_summary();inspector_tabs.current_tab=0;show_drawer(2)
		"air":set_atmosphere(1 if int(d["closure"])==0 else 0)
		"heat","stir":molecule_control(target,action)
func begin_pour():
	if selected<0:message("Select a source vessel");return
	if float(row_for(selected).get("liquid_ml",0.))<=.000001:message("Source has no liquid");return
	var id=selected;set_tool(2);pour_source=id;message("Choose the destination vessel")
func open_transfer(origin:int,destination:int):
	set_tool(0);choose_vessel(origin)
	for j in destinations.item_count:
		if destinations.get_item_id(j)==destination:destinations.select(j);break
	transfer_mode.select(0)
	update_transfer_preview()
	set_transfer_amount(minf(10.,transfer_fit))
	transfer_dialog.title="Pour from "+str(row_for(origin).get("title","source"))
	transfer_dialog.popup_centered(Vector2i(316,310))
func set_transfer_amount(v:float):
	transfer_amount.set_value_no_signal(v);update_transfer_preview()
func update_transfer_preview():
	if transfer_amount==null or transfer_preview==null or transfer_mode==null:return
	var a=row_for(selected)
	var b=row_for(destinations.get_selected_id()) if destinations.selected>=0 else {}
	var connected=not b.is_empty() and world.liquid_connected(selected,int(b.get("id",-1)))
	transfer_mode.set_item_disabled(1,not connected)
	if transfer_mode.selected==1 and not connected:transfer_mode.select(0)
	var sealed=transfer_mode.selected==1
	transfer_all=float(a.get("liquid_ml",0.))
	open_fit=world.transfer_limit(selected,int(b.get("id",-1)),false) if not b.is_empty() else 0.
	transfer_fit=world.transfer_limit(selected,int(b.get("id",-1)),true) if sealed and connected else open_fit
	transfer_mode_hint.text="Sealed tube available" if connected else ("Tube valve closed: open it first" if not b.is_empty() and liquid_tube_exists(selected,int(b.get("id",-1))) else "No liquid tube: open pour only")
	if not sealed:transfer_mode_hint.text+=". Admits room air."
	transfer_amount.max_value=maxf(.1,transfer_all)
	var actual=minf(transfer_amount.value,transfer_fit)
	transfer_preview.text="Available %.1f mL | Fits %.1f mL\nPour %.1f mL | %.1f mL stays behind"%[transfer_all,transfer_fit,actual,maxf(0.,transfer_all-actual)]
	transfer_dialog.get_ok_button().disabled=actual<=.000001
func transfer_selected(sealed:bool):
	if selected<0 or destinations.selected<0:message("Select origin and destination");return
	var to=destinations.get_selected_id()
	if sealed and not world.liquid_connected(selected,to):message("Connect an open liquid tube first");return
	start_pour(selected,to,minf(transfer_amount.value,transfer_fit),sealed)
func set_rate(value:float):
	if not is_finite(value):return
	var next=clampf(value,1.,MAX_RATE)
	# Do not continue repaying high-speed debt after the player slows down.
	if next<rate:accumulator=fmod(accumulator,MODEL_STEP)
	rate=next
	animation_rate=minf(animation_rate,rate)
	if is_instance_valid(rate_box):rate_box.set_value_no_signal(rate)
func position_feedback():
	if not is_instance_valid(footer_panel):return
	var dims=get_viewport().get_visible_rect().size;var half=minf(165.,maxf(100.,(dims.x-110.)*.5))
	footer_panel.offset_left=-half;footer_panel.offset_right=half
	footer_panel.offset_top=148. if LabShell.compact_layout else 57.;footer_panel.offset_bottom=footer_panel.offset_top+30.

func message(t:String):
	if feedback!=null:
		feedback.text=t;feedback_until_ms=Time.get_ticks_msec()+2600
		position_feedback();footer_panel.visible=not t.is_empty()
func build_layer_rail(_canvas:Control):
	var hud=CanvasLayer.new();hud.layer=21;add_child(hud)
	# The old left-panel selector is now the sole direct experiment dropdown.
	preset_select.reparent(hud);preset_select.clip_text=true;preset_select.add_theme_font_size_override("font_size",13)
	preset_label=LabShell.heading("Experiment",11,Color("9db7c9"));hud.add_child(preset_label)
	save_button=Button.new();hud.add_child(save_button);save_button.focus_mode=Control.FOCUS_NONE;save_button.custom_minimum_size=Vector2(36.,36.);save_button.tooltip_text="Save experiment";save_button.pressed.connect(func():save_requested.emit())
	var save_svg=Image.new();save_svg.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="#a9e1ed" stroke-width="1.7" stroke-linejoin="round"><path d="M4 3h13l4 4v14H3V3zm3 0v7h10V3M7 21v-7h10v7"/></g></svg>');save_button.icon=ImageTexture.create_from_image(save_svg);save_button.hide()
	preset_select.get_popup().add_theme_constant_override("v_separation",10)
	preset_select.get_popup().add_theme_font_size_override("font_size",14)
	preset_select.get_popup().add_theme_stylebox_override("panel",LabShell.panel_style(4.))
	preset_select.get_popup().add_theme_stylebox_override("hover",LabShell.tab_style(Color("214758"),Color("80c5df")))
	layer_rail=LAYER_RAIL.new();hud.add_child(layer_rail)
	var style=LabShell.panel_style(3.);style.bg_color=Color(.035,.06,.095,.46);style.border_color=Color(.40,.56,.64,.48);style.set_corner_radius_all(8);layer_rail.add_theme_stylebox_override("panel",style)
	layer_grid=GridContainer.new();layer_grid.columns=1;layer_grid.add_theme_constant_override("h_separation",2);layer_grid.add_theme_constant_override("v_separation",2);layer_rail.add_child(layer_grid)
	var group=ButtonGroup.new();layer_rows.resize(LAYERS.size())
	for i in [0,1,2,3,7,4,5,6]:
		var b=button(layer_grid,"",choose_layer.bind(i));b.icon=ICON.icon(LAYER_ICONS[i]);b.toggle_mode=true;b.button_group=group;b.focus_mode=Control.FOCUS_NONE;b.add_theme_constant_override("icon_max_width",17);b.add_theme_font_size_override("font_size",12);b.tooltip_text=LAYERS[i];b.clip_text=true;b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_stylebox_override("normal",LabShell.tab_style(Color.TRANSPARENT,Color.TRANSPARENT))
		b.add_theme_stylebox_override("hover",LabShell.tab_style(Color(.12,.25,.32,.88),Color.TRANSPARENT))
		b.add_theme_stylebox_override("pressed",LabShell.tab_style(Color(.15,.43,.53,.92),Color.TRANSPARENT))
		layer_rows[i]=b
	layer_rail.configure(layer_rows,LAYERS,choose_layer)
	get_viewport().size_changed.connect(position_mode_rail);toolbar_panel.item_rect_changed.connect(position_mode_rail)
	if is_instance_valid(LabShell.molecule_hover):
		LabShell.molecule_hover.item_rect_changed.connect(func():position_mode_rail.call_deferred())
		LabShell.molecule_hover.visibility_changed.connect(func():position_mode_rail.call_deferred())
	position_mode_rail.call_deferred()
func position_mode_rail():
	if layer_rail==null or preset_select==null:return
	var dims=get_viewport().get_visible_rect().size;var compact=LabShell.compact_layout
	var save_space=40. if is_instance_valid(save_button) and save_button.visible else 0.
	var header_space=180. if OS.has_feature("web") else 135.
	var width=minf(232.,maxf(84.,dims.x-header_space-save_space)) if compact else 250.
	preset_select.custom_minimum_size=Vector2(width,36.);preset_select.size=Vector2(width,36.);preset_select.position=Vector2(dims.x-width-12.-save_space,11.)
	if is_instance_valid(save_button):save_button.position=Vector2(dims.x-48.,11.);save_button.size=Vector2(36.,36.)
	if is_instance_valid(preset_label):preset_label.visible=not compact;preset_label.position=Vector2(preset_select.position.x-70.,22.)
	preset_select.get_popup().max_size=Vector2i(320,roundi(maxf(120.,dims.y-72.)))
	var top=maxf(108. if compact else 60.,toolbar_panel.get_global_rect().end.y+6.);var bottom=dims.y-108. if compact else dims.y-150.
	# The pinned inspector owns the bottom of the scene. Move this one
	# shared outlined rail above it, reflowing instead of covering content.
	if is_instance_valid(LabShell.molecule_hover) and LabShell.molecule_hover.is_visible_in_tree():
		bottom=minf(bottom,LabShell.molecule_hover.get_global_rect().position.y-6.)
	var hit=29. if compact else 28.;var item_width=hit
	var columns=1
	for candidate in [1,2,4,8]:
		columns=candidate
		if bottom-top>=ceilf(8./float(candidate))*(hit+2.)+6.:break
	# If a short landscape inspector fills the whole vertical band, place
	# a single horizontal row just above the inspector, below the toolbar.
	var row_height=ceilf(8./float(columns))*(hit+2.)+6.
	if bottom-top<row_height:top=maxf(0.,bottom-row_height)
	layer_grid.columns=columns
	for i in layer_rows.size():
		var b=layer_rows[i];b.text="";b.alignment=HORIZONTAL_ALIGNMENT_CENTER;b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER;b.custom_minimum_size=Vector2(item_width,hit)
	var rail_width=item_width*columns+2.*(columns-1)+6.;var rail_height=ceilf(float(layer_rows.size())/float(columns))*(hit+2.)+4.
	var right=dims.x-12. if not compact else toolbar_panel.get_global_rect().end.x-5.
	if not compact and mobile_drawer==2:right=right_panel.get_global_rect().position.x-8.
	layer_rail.size=Vector2(rail_width,rail_height);layer_rail.position=Vector2(maxf(8.,right-rail_width),top)
func inspector_exclusion_rect()->Rect2:
	return layer_rail.get_global_rect() if is_instance_valid(layer_rail) and layer_rail.visible else Rect2()
func choose_layer(i:int):
	set_layer(i);layer_rail.flash(i);print("LAB_LAYER ",view_layer," ",LAYERS[view_layer])
func vessel_layer(id:int)->int:
	return int(vessel_view_pins.get(str(id),view_layer))
func link_layer(key:String)->int:
	return int(link_view_pins.get(key,view_layer))
func view_pin_state(target:Dictionary)->Dictionary:
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1));var key=str(target.get("link",""))
	if kind=="link" and hose_nodes.has(key):
		return {"pinned":link_view_pins.has(key),"layer":LAYERS[link_layer(key)]}
	if kind in ["vessel","condenser","vent"] and nodes.has(id):
		return {"pinned":vessel_view_pins.has(str(id)),"layer":LAYERS[vessel_layer(id)]}
	return {}
func toggle_view_pin(target:Dictionary):
	if view_pin_state(target).is_empty():return
	var is_link=str(target.get("kind",""))=="link"
	var pins:Dictionary=link_view_pins if is_link else vessel_view_pins
	var key=str(target.get("link","")) if is_link else str(target.get("id",-1))
	if pins.has(key):pins.erase(key)
	else:pins[key]=view_layer
	refresh_world(false)
	update_hose_motion(0.)
func set_layer(i:int):
	view_layer=clampi(i,0,LAYERS.size()-1)
	for j in layer_rows.size():layer_rows[j].set_pressed_no_signal(j==view_layer)
	if legend!=null:
		legend.hide()
		legend.text=["Physical appearance","Main liquid tracer: 0x blue / 1x teal / 3x+ amber (vs mean)","pH: red acid, green neutral, blue base | purple reagent flux","Temperature: blue cold, red hot | amber heat flux (water-equivalent)","Gas pressure log kPa | red inlet / blue outlet","Red motion estimate, blue condensate, amber near-port excess (diagnostic)","Gas amber · liquid cyan · solid ivory (representative grains)","Surface estimates: blue 5°C · cyan 25°C · yellow 50°C · red 80°C · magenta 120°C · pale 200°C"][view_layer]
	refresh_world(false)
	if not batch_preset:update_hose_motion(0.)
func row_for(id:int)->Dictionary:
	for d in rows:
		if int(d["id"])==id:return d
	return {}
func refresh_selection(reset:bool):
	if selection_title==null:return
	var d=row_for(selected)
	if inspector_tabs!=null:inspector_tabs.visible=not d.is_empty()
	if d.is_empty():
		selection_title.text="Select glassware";summary.text="";inventory.text="";notice.text="";add_button.disabled=true;take_button.disabled=true;add_target.text="Select a vessel";update_dose_target_picker();return
	add_button.disabled=false;take_button.disabled=false;add_target.text="To: "+str(d["title"])+" | %.1f mL free"%maxf(0.,float(d["capacity"])*.90-float(d["volume"]));update_dose_target_picker()
	selection_title.text=str(d["title"])+" · Controls"
	atmosphere_badge.text="OPEN · room air" if int(d["closure"])==0 else ("SEALED · evacuated" if float(d["pressure"])<.01 else "SEALED · internal gas")
	if is_instance_valid(air_controls):air_controls.visible=int(d["kind"])!=8
	heater.text="Cool" if int(d["kind"]) in [4,5] else "Heat"
	var physical=active_preset!=0 and nodes[selected]["heater"].visible
	heat_row.visible=not physical;stirrer.visible=not physical;stir_power.visible=not physical
	var ph_text="--" if float(d["ph"])<0. else ("~" if d["ph_outside"] else "")+("%.2f"%d["ph"])
	summary.text="Liquid %.1f / %.0f mL\nActual %.1f C   |   %.2f kPa\npH %s"%[d["liquid_ml"],float(d["capacity"])*.9,d["temperature"],d["pressure"],ph_text]
	var names=d["names"];var amounts=d["amounts"];var t=""
	for p in range(3):
		var total=0.;var choices=[]
		for i in names.size():
			if d["phases"][i]==p:choices.append(i);total+=amounts[i]
		if choices.is_empty():continue
		choices.sort_custom(func(a,b):return amounts[a]>amounts[b])
		var c=["9bdad4","e3e6e8","82bce8"][p]
		t+="[color=#"+c+"][b]"+["Liquid / aq.","Solid","Gas"][p]+"[/b][/color]  %.3f mmol\n"%total
		for i in choices:
			var fraction=float(amounts[i])/total
			var percent=("%.2f%%"%(fraction*100.)) if fraction>=.0001 else ("%.1f ppm"%(fraction*1e6))
			t+="  "+("Water vapor" if p==2 and d["keys"][i]=="Water" else str(d["keys"][i]))+"  "+percent+"\n"
	inventory.text=t if not t.is_empty() else "Empty (vacuum)"
	if d.has("inspection_composition"):
		var m=inspection_sample(d)
		var composition="[b]Tracked composition[/b]\n"
		for i in m["names"].size():
			if float(m["amounts"][i])>0.:composition+=str(m["names"][i])+"  %.1f%%\n"%(100.*float(m["amounts"][i]))
		inventory.text=composition
		summary.text=str(m.get("summary",""))
		add_button.disabled=true;take_button.disabled=true
	notice.text=str(d["notice"]);notice.visible=not str(d["notice"]).begins_with("Bulk equilibrium")
	if float(d.get("source_target",25.))>float(d.get("temp_limit",95.)):
		notice.text="Source %.0f C / medium limit %.0f C"%[d["source_target"],d["temp_limit"]];notice.show()
	if reset:
		ui_loading=true;closure.select(d["closure"]);heater.set_pressed_no_signal(d["heat"]);temperature.max_value=200.;temperature.set_value_no_signal(float(d.get("source_target",25.)));temperature.tooltip_text="Source setpoint; medium model limit %.0f C"%float(d.get("temp_limit",95.));stirrer.set_pressed_no_signal(float(d["stir"])>0.);stir_power.set_value_no_signal(nodes[selected]["heater"].stir_setting if nodes[selected]["heater"].built else maxf(.05,float(d["stir"])));reaction.set_pressed_no_signal(d["react"]);ui_loading=false
		destinations.clear()
		for v in rows:
			if int(v["id"])!=selected:destinations.add_item(v["title"],v["id"])
	update_transfer_preview()
	if reset and transfer_amount.value<=.1 and transfer_fit>0.:set_transfer_amount(minf(10.,transfer_fit))
func gas_display_profile(profile:PackedVector2Array,y:float,top:float)->PackedVector2Array:
	var p=GEOM.interval(profile,minf(top-.015,y+.010),top-.008)
	for j in p.size():p[j].y=maxf(.0001,p[j].y-.014)
	return p

func refresh_world(rebuild=false,spread_visuals=false):
	if world==null or batch_preset:return
	rows=world.snapshots()
	refresh_note_bindings(rebuild)
	if is_instance_valid(jet_foil):jet_foil.refresh(world,view_layer)
	pending_visual_rows.clear()
	if spread_visuals:
		pending_visual_rows=rows.duplicate()
	else:
		for d in rows:refresh_visual_vessel(d)
	refresh_selection(rebuild)
	if rebuild:
		refresh_links()
		if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	sample_lab_history(rebuild)
	refresh_throughput(rebuild)
	for key in hose_nodes:
		var hose=hose_nodes[key];SURFACE.apply_hose(hose,world,int(hose["idx"]),link_layer(key)==SURFACE.LAYER)
	LabShell.report_solver(self,"CPU graph | shared kernels","Sandbox | %d vessels | %.2f s physics step | requested %.2f×%s"%[nodes.size(),MODEL_STEP,rate," | CPU budget limited" if budget_limited else ""],last_tick,rate,world.time(),MODEL_STEP,accumulator,budget_limited,paused)
	if is_instance_valid(rate_box):
		rate_box.tooltip_text="Requested %.2f× | Measured %.2f×%s\nClick to type; drag horizontally."%[rate,LabShell.solver_measured_rate," (CPU budget limited)" if budget_limited else ""]
		rate_box.modulate=Color("ffd69f") if budget_limited and not paused else Color.WHITE
func refresh_visual_vessel(d:Dictionary):
	var id=int(d["id"])
	if not nodes.has(id):return
	var mode=vessel_layer(id)
	var n=nodes[id];n["effective_layer"]=mode;var h=float(n["height"]);var r=float(n["radius"])
	var profile:PackedVector2Array=n["profile"]
	var bottom=profile[0].x;var top=profile[profile.size()-1].x
	var f=clampf(float(d.get("model_fill",float(d["liquid_ml"])/float(d["capacity"]))),0.,.90)
	n["acyl_model"]=bool(d.get("acyl_model",false))
	var y=GEOM.level(profile,f);var height=maxf(.001,y-bottom)
	n["level"]=y
	# Cull sub-microlitre remnants visually only; the Rust inventory and
	# phase calculations retain their full precision.
	var visible_fill=f>1e-8 and (n["acyl_model"] or int(n["kind"]) in [4,5] or float(d["liquid_ml"])>=.0005) and (y>bottom+.000001 or (int(n["kind"]) not in [4,5] and not n["acyl_model"]))
	var previous_visible=float(n["drawn_fill"])>0.
	var wet=WETTING.profile(d,str(n.get("wall_wetting",WETTING.CLEAN)),GEOM.volume_until(profile,top)) if visible_fill and int(n["kind"]) not in [4,5] and not n["acyl_model"] else {}
	# Quantize only the geometric edge length to avoid remeshing for tiny
	# temperature changes; the authoritative property value stays intact.
	var wet_key=[str(wet.get("id","")),snappedf(float(wet.get("length_scene",0.)),.001),float(wet.get("angle",90.))]
	var wet_changed=n.get("wetting_key",[])!=wet_key
	n["wetting_profile"]=wet;n["wetting_key"]=wet_key

	# Only a shallow, incompletely wetted floor uses the reduced puddle
	# geometry. Both renderers use the exact same mesh and liquid material.
	var was_puddle=bool(n.get("puddle_active",false))
	var puddle_mesh:ArrayMesh=null
	if int(n["kind"]) not in [4,5] and not n["acyl_model"]:
		if not n.has("puddle"):n["puddle"]=PUDDLE.new()
		var pool=n["puddle"]
		var floor_radius=maxf(.001,profile[0].y-.004)
		var bulk_volume=f*GEOM.volume_until(profile,top)
		var sources=puddle_inlets(id,n,d) if not pool.bulk and visible_fill else []
		puddle_mesh=pool.build(bulk_volume if visible_fill else 0.,floor_radius,bottom+.001,wet,maxf(.0001,float(d.get("liquid_viscosity_pa_s",.001))),sources,.12 if not paused else 0.)
	n["puddle_active"]=puddle_mesh!=null
	if puddle_mesh!=null:
		n["drawn_fill"]=f;n["liquid"].mesh=puddle_mesh;n["vortex_mesh_depth"]=0.
		n["fluid_mat"].set_shader_parameter("geometric_meniscus",true)
		n["fluid_mat"].set_shader_parameter("vortex_depth",0.)
		n["fluid_mat"].set_meta("rt_vortex_geometry",0.)
	elif was_puddle or visible_fill!=previous_visible or (visible_fill and (absf(float(n["drawn_fill"])-f)>.00015 or wet_changed)):
		n["drawn_fill"]=f if visible_fill else 0.
		if visible_fill:rebuild_liquid_surface(n,y,surface_spin_depth(n,y))
		else:
			n["liquid"].mesh=ArrayMesh.new();n["vortex_mesh_depth"]=-1.

	var jet_gas=mode==3 and bool(d.get("jet_source",false))
	if (mode in [2,4,6] or jet_gas) and int(n["kind"])!=4 and absf(float(n["gas_fill"])-f)>.00015:
		n["gas_fill"]=f;n["gas"].mesh=GEOM.lathe(gas_display_profile(profile,y,top),true,true)
	n["liquid"].visible=visible_fill
	var pc=log(1.+maxf(0.,float(d["pressure"]))/3.2)/log(1.+1000./3.2)
	pc=clampf(pc,0.,1.)
	var gc=Color(.42,.73,.96).lerp(Color(.035,.12,.58),pc)
	gc.a=.84*pow(pc,.85)
	n["gas"].material_override.albedo_color=COMPOSITION.GAS_COLOR if mode==6 else gc
	if mode==2:
		var probe=float(d.get("gas_wet_ph",-1.));var direction=int(d.get("gas_wet_direction",0))
		var gas_color=ph_color(probe) if probe>=0. else (Color(.89,.34,.23) if direction<0 else (Color(.29,.50,.92) if direction>0 else Color(.58,.64,.65)))
		gas_color.a=clampf(.23+pc*.68,.23,.69);n["gas"].material_override.albedo_color=gas_color
	if jet_gas:gc=JET_FOIL.gradient(float(d["temperature"]));gc.a=.4;n["gas"].material_override.albedo_color=gc
	n["gas"].visible=(mode in [2,4,6] or jet_gas) and float(d["pressure"])>.001
	n["cap"].visible=int(n["kind"]) not in [4,5,8]
	n["vent_base"].visible=int(n["kind"]) not in [4,5,8]
	n["vent"].visible=int(n["kind"]) not in [4,5,8]
	n["ambient_hint"].visible=WORLD_LABELS_ENABLED and int(n["kind"]) in [4,5] and int(d["closure"])==0
	refresh_nearfield(n,d)
	var active_motion=maxf(float(d["swirl"]),float(d["turnover"]))
	if mode==5 and visible_fill and active_motion>0. and int(n["kind"]) not in [4,5] and absf(float(n["motion_height"])-y)>.006:
		n["motion_height"]=y;build_motion_lines(n,profile,bottom,y)
	update_motion_appearance(n,d,0.)
	var board=n["heater"]
	if board.built:
		# Once fitted, the hotplate stays under the vessel after both
		# devices are switched off. Beakers/flasks have one by default.
		board.visible=board.visible or bool(d["heat"]) or float(d["stir"])>0.
		board.temp_max=200.;board.sync_state(bool(d["heat"]),float(d.get("source_target",25.)),float(d["stir"]))
	n["stir"].visible=int(n["kind"])==7 or float(d["stir"])>0. or float(d["swirl"])>.001
	var color=Color(.64,.85,.91,.37)
	var keys=d["keys"];var q=d["amounts"];var phases=d["phases"]
	var tracer=COMPOSITION.tracer_name(d) if mode==1 else ""
	if mode in [0,5] and keys.has("Bromothymol blue") and float(d["ph"])>=0.:color=indicator_color(float(d["ph"]));color.a=.72
	elif mode==1:color=Color(.24,.65,.78,.70)
	elif mode==2 and float(d["ph"])>=0.:
		var v=float(d["ph"])/14.;color=Color(.90,.26,.18,.74).lerp(Color(.28,.79,.38,.74),v*2.) if v<.5 else Color(.28,.79,.38,.74).lerp(Color(.14,.36,.95,.74),(v-.5)*2.)
	elif mode==3:color=Color(.28,.55,.95,.65).lerp(Color(1.,.27,.10,.76),clampf((float(d["temperature"])-5.)/90.,0.,1.))
	elif mode==5:color=Color(.64,.85,.91,.37)
	elif mode==6:color=COMPOSITION.LIQUID_COLOR
	if mode in [0,5] and keys.has("Quinine"):color=Color(.94,.96,1.,.16) # dilute colorless reference; fluorescence is separate
	if n["acyl_model"]:
		color=acid_balance_color(float(d.get("model_acid_balance",0.))) if mode==2 else Color(.35,.68,.84,.65).lerp(Color(.27,.75,.49,.65),float(d.get("model_progress",0.))/100.)
	var fm:ShaderMaterial=n["fluid_mat"]
	fm.set_shader_parameter("base_tint",color)
	fm.set_shader_parameter("optical_tint",OPTICAL.transmission_tint(color))
	fm.set_shader_parameter("normal_optics",mode in [0,5])
	var optical:Dictionary=OPTICAL.pure_reference(d) if mode in [0,5] else {}
	fm.set_shader_parameter("liquid_ior",float(optical.get("ior",1.333)))
	# No per-frame particle work in vessels without a registered particulate.
	var physical_time=float(world.time())
	var particulate_present=false
	for particle_name in OPTICAL.PARTICULATE:
		if keys.has(particle_name):particulate_present=true;break
	if particulate_present:
		if not n.has("particle_suspension"):
			n["particle_suspension"]=PARTICLE_SUSPENSION.new()
			n["particle_suspension"].last_time=float(n.get("particle_previous_time",physical_time))
		var particle_bulk=OPTICAL.bulk_reference(d)
		var metres_per_unit=pow(float(d["capacity"])*1e-6/maxf(.00000001,GEOM.volume_until(profile,top)),1./3.)
		var particle_mu=float(d.get("liquid_viscosity_pa_s",-1.))
		if particle_mu<=0.:particle_mu=float(particle_bulk.get("dynamic_viscosity_pa_s",0.))
		d["particle_suspended"]=n["particle_suspension"].advance(d,physical_time,height*metres_per_unit if visible_fill else 0.,float(particle_bulk.get("density_kg_m3",0.)),particle_mu)
	elif n.has("particle_suspension"):n.erase("particle_suspension")
	n["particle_previous_time"]=physical_time
	var turbidity=OPTICAL.scene_scattering(d,GEOM.volume_until(profile,y)) if mode in [0,5] and visible_fill else 0.
	fm.set_shader_parameter("volume_scattering",turbidity)
	fm.set_shader_parameter("puddle_mode",bool(n.get("puddle_active",false)))
	fm.set_shader_parameter("fill_bottom",bottom);fm.set_shader_parameter("fill_top",float(n["puddle"].visual_height) if n.get("puddle_active",false) else y)
	fm.set_shader_parameter("top_radius",GEOM.radius_at(profile,y))
	if int(n["kind"])!=4 and n["root"].has_meta("render_glass_material"):
		n["root"].get_meta("render_glass_material").set_shader_parameter("liquid_level",n["root"].global_position.y+y)
	fm.set_shader_parameter("extent",sqrt(4.*r*r+height*height)*1.05)
	d["soaplike_bubbles"]=bool(n.get("soaplike_bubbles",false));d["aeration_activity"]=float(n.get("aeration_activity",0.));d["aeration_mmol_s"]=float(n.get("aeration_mmol_s",0.));d["film_stability"]=float(n.get("film_stability",0.));d["foam_tint"]=color if mode in [0,5] and keys.has("Bromothymol blue") and float(d["ph"])>=0. else Color(.96,.97,.94)
	d["wall_feed_ml_s"]=float(n.get("wall_feed_ml_s",0.));d["wall_feed_material"]=str(n.get("wall_feed_material",""));d["wall_surface"]=str(n.get("wall_wetting",WETTING.CLEAN))
	d["normal_phase_visual"]=mode in [0,5];d["vent_mouth_y"]=h+.17
	n["phase_fx"].refresh(d,bottom,y,top,true,int(n["kind"]),world.surface_wall(id),mode in [1,6,SURFACE.LAYER],wet)
	var real_field=(mode in [2,3] or (mode in [0,5] and keys.has("Bromothymol blue") and float(d["ph"])>=0.)) and visible_fill and int(n["kind"]) not in [4,5]
	var composition_field=mode==1 and not tracer.is_empty() and visible_fill and int(n["kind"]) not in [4,5]
	if mode in [2,3]:n["transport"]=world.spatial_transport(id)
	fm.set_shader_parameter("field_active",real_field or composition_field or n["acyl_model"])
	if OS.has_feature("web"):fm.set_shader_parameter("volume_samples",LabShell.web_volume_samples)
	if real_field or composition_field or n["acyl_model"]:update_liquid_field(id,n,profile,bottom,y)
	update_field_arrows(n,0.)
	n["grid"].visible_instance_count=0
	n["liquid"].visible=visible_fill
	if d.has("liquid_layers") or n.has("layered_visual"):
		if not n.has("layered_visual"):n["layered_visual"]=LAYERED_VISUAL.new()
		var layer_renderer=n["layered_visual"]
		if visible_fill and layer_renderer.refresh(n,d,profile,y,mode):n["liquid"].hide()
		else:layer_renderer.clear()
	var thin_film=preload("res://lab_thin_film.gd").parameters(d,profile,y,mode)
	n["thin_film_target"]=thin_film
	n["thin_film_wall_target"]=preload("res://lab_thin_film.gd").wall_reference(d,profile,y) if thin_film.x>0. else Vector2.ZERO
	n["thin_film_swirl"]=float(d.get("swirl",0.))
	var actual_film:Vector4=n.get("thin_film_state",Vector4.ZERO)
	if thin_film.x<=0.:actual_film=Vector4.ZERO;n["thin_film_state"]=actual_film;n["thin_film_wall_state"]=Vector2.ZERO
	preload("res://lab_thin_film.gd").apply(fm,actual_film,float(n.get("thin_film_angle",0.)),n.get("thin_film_wall_state",Vector2.ZERO))
	if n.has("layered_visual"):n["layered_visual"].apply_surface_film(actual_film,float(n.get("thin_film_angle",0.)),n.get("thin_film_wall_state",Vector2.ZERO))
	update_ph_badge(n,d,keys)
	if int(n["kind"])==4:
		n["liquid"].hide();n["cap"].hide();n["heater"].hide();n["stir"].hide();n["grid"].visible_instance_count=0
		var c:MeshInstance3D=n["condensate"];c.hide()
		# Incoming species rates are cached by the existing history sampler.
		var steam=float(n.get("steam_in",0.));var deposition=maxf(0.,float(d.get("condensing",0.)))
		var conversion=clampf(deposition/maxf(.00001,steam),0.,1.) if steam>.000001 else 0.
		var front=lerpf(1.,.34,conversion);var enabled=mode!=SURFACE.LAYER
		n["condenser_vapor"].show_flow((1.-exp(-steam/.025)) if enabled else 0.,bool(n.get("steam_reverse",false)),0.,front)
		# Core local +X (positive routed distance) is always the lower end;
		# even a reversed vapor inlet does not reverse gravity drainage.
		var drain_start=clampf((1.-front if bool(n.get("steam_reverse",false)) else front)-.12,.15,.78) if steam>.000001 else .4
		n["condenser_liquid"].show_flow(TUBE_CONTENT.flow_activity(maxf(float(d.get("condensing_ml_s",0.)),float(n.get("drain_flow",0.)))) if enabled else 0.,false,drain_start,1.)
	n["read"].text=("%.1f C"%d["temperature"] if mode==3 or d["heat"] else ("%.1f kPa"%d["pressure"] if mode==4 else ("pH %.2f"%d["ph"] if mode==2 and float(d["ph"])>=0. else ("%.2f mL"%d["volume"] if float(d["volume"])<1. else "%.1f mL"%d["volume"]))))
	if mode==1 and int(n["kind"]) not in [4,5]:
		n["read"].text=tracer+" | rel. concentration" if not tracer.is_empty() else COMPOSITION.EMPTY_TRACER
		if f<=.000001:n["read"].text="No liquid tracer"
	if mode==6:
		var phase_names=PackedStringArray()
		for j in [0,1,2]:
			if phases.has(j):phase_names.append(["Liquid","Solid","Gas"][j])
		n["read"].text=" / ".join(phase_names) if not phase_names.is_empty() else "Empty"
	if n["acyl_model"]:n["read"].text="Formal acid/base balance" if mode==2 else "Model product %.1f%%"%float(d.get("model_progress",0.))
	var solid_mesh:MultiMesh=n["solid_mesh"]
	COMPOSITION.fill_solids(solid_mesh,d,profile,mode==6)
	if int(n["kind"])==4:solid_mesh.visible_instance_count=0
	n["solid_draw"].refresh(solid_mesh,mode==6,int(n["kind"])!=4,y)
	n["crystal_node"].material_override.albedo_color=COMPOSITION.SOLID_COLOR if mode==6 else Color(.91,.96,1.,.24)
	var grains:PackedFloat32Array=d["grains"];var mm:MultiMesh=n["crystals"]
	COMPOSITION.fill_crystals(mm,grains,profile)
	var extra:Dictionary=d.get("extra_grains",{})
	for substance in n["extra_crystals"]:
		var crystal_node:MultiMeshInstance3D=n["extra_crystals"][substance]
		COMPOSITION.fill_crystals(crystal_node.multimesh,extra.get(substance,PackedFloat32Array()),profile)
	if int(n["kind"])==4:mm.visible_instance_count=0
	if int(n["kind"])==5:
		var bands:PackedFloat32Array=d["column_bands"]
		var overlay:MeshInstance3D=n["stage_overlay"]
		overlay.visible=mode==3 and float(d["pressure"])>.001
		if overlay.visible:SURFACE.configure(overlay.material_override,bands,n["root"].to_global(Vector3(0,1.12,0)),n["root"].global_basis.y,2.72)
		n["gas"].visible=mode in [2,4,6] and float(d["pressure"])>.001
		if mode==3:n["read"].text="Stages %.1f-%.1f C"%[Array(bands).min(),Array(bands).max()]
		if mode==1:n["read"].text="Vapor / condensate (aggregate)"
	SURFACE.apply_vessel(n,world,id,mode==SURFACE.LAYER)
	if mode==SURFACE.LAYER:
		var surface:PackedFloat32Array=world.surface_wall(id)
		n["liquid"].hide();n["gas"].hide();n["read"].text="Wall %.1f–%.1f °C"%[Array(surface).min(),Array(surface).max()]
func indicator_color(ph:float)->Color:
	var v=1./(1.+pow(10.,7.1-ph))
	return Color(.94,.72,.035,1.).lerp(Color(.04,.44,.10,1.),2.*v) if v<.5 else Color(.04,.44,.10,1.).lerp(Color(.018,.065,.50,1.),2.*v-1.)
func ph_color(value:float)->Color:
	return Color(.9,.22,.11).lerp(Color(.12,.72,.35),value/7.) if value<7. else Color(.12,.72,.35).lerp(Color(.1,.3,.92),clampf((value-7.)/7.,0.,1.))
func refresh_nearfield(n:Dictionary,d:Dictionary):
	# Diagnostic cell values/picking stay intact; no floating voxel markers.
	n["near_mesh"].visible_instance_count=0
	n["near_grid"].hide()
	if not d.get("nearfield_active",false):n["near_pick_values"]=PackedFloat32Array();return
	n["near_pick_values"]=world.nearfield_preview(int(d["id"]))
func build_motion_lines(n:Dictionary,profile:PackedVector2Array,bottom:float,top:float):
	var lanes=n["motion_lines"].get_children()
	for i in lanes.size():
		var y=lerpf(bottom,top,float(MOTION.HEIGHTS[i]))
		var radius=GEOM.radius_at(profile,y)*(.55+.08*float(i))
		MOTION.build_arc(lanes[i],y,radius,i,GEOM.radius_at(profile,y)*.96)
func update_motion_appearance(n:Dictionary,d:Dictionary,dt:float):
	var levels=MOTION.profile(float(d["swirl"]),float(d["turnover"]))
	var active=int(n.get("effective_layer",view_layer))==5 and float(n["drawn_fill"])>0. and int(n["kind"]) not in [4,5]
	var lanes=n["motion_lines"].get_children()
	var any=false
	for i in lanes.size():
		var lane:MeshInstance3D=lanes[i];var activity=float(levels[i])
		if not active or lane.mesh.get_surface_count()==0:MOTION.clear(lane);continue
		var shown=MOTION.animate(lane,activity,MOTION.SWIRL_FLOOR,1.,dt,0. if paused else dt*animation_rate)
		any=any or shown
		if not paused and dt>0. and activity>MOTION.SWIRL_FLOOR:
			lane.rotation.y-=MOTION.line_rate(MOTION.log_strength(activity,MOTION.SWIRL_FLOOR,1.))*MOTION.visual_dt_for(dt,dt*animation_rate)
	n["motion_lines"].visible=any
	var readout:Label3D=n["motion_label"]
	# The old giant floating diagnostic overlapped the hose. Keep the
	# same relative information in the compact selected equipment badge.
	readout.hide()
	n["motion_summary"]="L%.0f M%.0f T%.0f%%"%[levels[0]*100.,levels[1]*100.,levels[2]*100.] if active and int(d["id"])==selected else ""
	if not paused and dt>0.:n["stir"].rotation.y+=MOTION.angle_step(float(d["swirl"]),MOTION.visual_dt_for(dt,dt*animation_rate),4.)
func build_condense_path(n:Dictionary)->PackedVector3Array:
	var pts=PackedVector3Array()
	if int(n["kind"])==4:
		for i in 17:
			var t=float(i)/16.
			pts.append(PORT_GEOMETRY.condenser_point(lerpf(-1.1,1.1,t))+Vector3.DOWN*.06)
	else:
		var profile:PackedVector2Array=n["profile"]
		var hi=profile[-1].x-.035;var lo=maxf(float(n["level"]),profile[0].x)+.035
		if hi-lo<.03:return pts
		for i in 25:
			var y=lerpf(hi,lo,float(i)/24.)
			var r=maxf(0.,GEOM.radius_at(profile,y)-.036)
			pts.append(Vector3(r*.65,y,r*.76))
	return pts
func update_condensing(n:Dictionary,d:Dictionary,dt:float):
	# A wall-following visual proxy for the actual bulk net deposition.
	# No wall/CFD solver is implied by these paths.
	var amount=maxf(0.,float(d.get("condensing",0.)))
	var sleeve:MeshInstance3D=n["condense_arrow"];var drop:Node3D=n["condense_drip"]
	var show=int(n.get("effective_layer",view_layer)) in [4,5]
	drop.visible=false # Physical-looking wall streaks are handled by phase_fx.
	if not show:MOTION.clear(sleeve)
	if not show and not drop.visible:return
	if absf(float(n["condense_path_y"])-float(n["level"]))>.008 or n["condense_path"].is_empty():
		n["condense_path_y"]=n["level"];n["condense_path"]=build_condense_path(n)
		set_flow_path(sleeve,n["condense_path"],.030)
	var pts:PackedVector3Array=n["condense_path"]
	if pts.size()<2:MOTION.clear(sleeve);drop.hide();return
	if show:MOTION.animate(sleeve,amount,MOTION.GAS_FLOOR,10.,dt,0. if paused else dt*animation_rate)
	if not paused and amount>MOTION.GAS_FLOOR:
		n["condense_phase"]=fposmod(float(n["condense_phase"])+MOTION.visual_dt_for(dt,dt*animation_rate)*MOTION.line_rate(MOTION.log_strength(amount,MOTION.GAS_FLOOR,10.)),1.)
	var t=float(n["condense_phase"]);var kf=clampf(t,.05,.95)*float(pts.size()-1);var k=clampi(int(kf),0,pts.size()-2)
	drop.position=pts[k].lerp(pts[k+1],kf-float(k))
func update_ph_badge(n:Dictionary,d:Dictionary,keys)->void:
	var ph=float(d.get("ph",-1.))
	var show=ph>=0. and (keys.has("Bromothymol blue") or keys.has("Glycine") or int(n.get("effective_layer",view_layer))==2)
	n["ph_badge"].visible=show;n["ph_strip"].visible=show
	n["forms_label"].hide()
	if int(n.get("effective_layer",view_layer))==2 and float(d.get("pressure",0.))>.001:
		var probe=float(d.get("gas_wet_ph",-1.));var direction=int(d.get("gas_wet_direction",0))
		n["forms_label"].text=("Wet gas pH %.2f"%probe) if probe>=0. else ("Wet gas: acidic" if direction<0 else ("Wet gas: basic" if direction>0 else "Wet gas: unknown"))
		n["forms_label"].show()
	if not show:return
	n["ph_badge"].text=("pH ~%.2f" if d.get("ph_outside",false) else "pH %.2f")%ph
	n["ph_badge"].modulate=Color("e5f4ff")
	var mark=clampi(int(roundf(ph*127./14.)),0,127)
	if int(n["ph_mark"])!=mark:
		n["ph_mark"]=mark
		var im=Image.create(128,12,false,Image.FORMAT_RGBA8)
		for x in 128:
			for y in 12:
				im.set_pixel(x,y,Color.WHITE if abs(x-mark)<=1 else (Color("172638") if y==0 or y==11 else ph_color(float(x)*14./127.)))
		n["ph_strip"].texture=ImageTexture.create_from_image(im)
	var forms:Dictionary=d.get("forms",{})
	if forms.has("Glycine"):
		var g:Dictionary=forms["Glycine"]
		n["forms_label"].text="Glycine + %.0f%% | +/- %.0f%% | - %.0f%%"%[100.*g.get("Cation",0.),100.*g.get("Zwitterion",0.),100.*g.get("Anion",0.)]
		n["forms_label"].visible=WORLD_LABELS_ENABLED
func update_liquid_field(id:int,n:Dictionary,profile:PackedVector2Array,bottom:float,top:float):
	var slices:Array[Image]=[]
	for z in 8:slices.append(Image.create(8,8,false,Image.FORMAT_RGBA8))
	var current_mode=int(n.get("effective_layer",view_layer))
	var indicator_normal=current_mode in [0,5] and not n.get("acyl_model",false)
	var samples:PackedFloat32Array=world.indicator_field(id) if indicator_normal else (world.field(id) if current_mode!=3 or n.get("acyl_model",false) else PackedFloat32Array())
	if n.get("acyl_model",false) and int(n.get("effective_layer",view_layer))==2:samples=world.acid_balance_field(id)
	if int(n.get("effective_layer",view_layer))==3:
		var temperatures:PackedFloat32Array=n["transport"].get("temperatures",PackedFloat32Array())
		var total=GEOM.volume_until(profile,top)
		if temperatures.size()==8 and total>0.:
			for y in 8:
				var fraction=GEOM.volume_until(profile,lerpf(bottom,top,(float(y)+.5)/8.))/total
				var layer=clampf(fraction*8.-.5,0.,7.)
				var lo=int(layer);var hi=mini(7,lo+1)
				var c=temperature_color(lerpf(temperatures[lo],temperatures[hi],layer-float(lo)))
				for z in 8:
					for x in 8:
						var xz=Vector2((float(x)+.5)/4.-1.,(float(z)+.5)/4.-1.)
						if xz.length_squared()<.9:slices[z].set_pixel(x,y,c)
	for i in range(0,samples.size(),5):
		var x=clampi(int((samples[i]+1.)*4.),0,7)
		var y=clampi(int(samples[i+1]*8.),0,7)
		var z=clampi(int((samples[i+2]+1.)*4.),0,7)
		var ph=float(samples[i+3])
		var c=COMPOSITION.concentration(float(samples[i+4])) if int(n.get("effective_layer",view_layer))==1 else indicator_color(ph)
		if indicator_normal:
			# Clear solvent where no chromophore exists, rather than painting
			# all parcels indicator-yellow, including undefined pH.
			var clear=Color(.98,.99,1.,1.)
			c=clear.lerp(indicator_color(ph),clampf(float(samples[i+4]),0.,1.)) if ph>=0. else clear

		if int(n.get("effective_layer",view_layer))==2:c=ph_color(ph) if ph>=0. else Color(.45,.5,.53)
		if n.get("acyl_model",false):
			c=acid_balance_color(ph) if int(n.get("effective_layer",view_layer))==2 else Color(.91,.59,.22).lerp(Color(.24,.56,.94),clampf(ph,0.,1.)).lerp(Color(.20,.80,.43),clampf(float(samples[i+4]),0.,1.))
		c.a=1.
		slices[z].set_pixel(x,y,c)
	# Defer texture uploads for unchanged fields, e.g. uniform solution at rest.
	var field_key=PackedByteArray()
	for image in slices:field_key.append_array(image.get_data())
	var shape_key=[snappedf(bottom,.001),snappedf(top,.001)]
	if n.get("last_field_bytes",PackedByteArray())==field_key and n.get("last_field_shape",[])==shape_key:return
	n["last_field_bytes"]=field_key;n["last_field_shape"]=shape_key
	var tex:Texture=PT_ATLAS.upload(n["field_tex"],slices)
	n["field_tex"]=tex
	var profile_img=Image.create(64,1,false,Image.FORMAT_RF)
	for x in 64:profile_img.set_pixel(x,0,Color(GEOM.radius_at(profile,lerpf(bottom,top,float(x)/63.)),0.,0.))
	var radius:ImageTexture=n["radius_tex"]
	if radius==null:radius=ImageTexture.create_from_image(profile_img);n["radius_tex"]=radius
	else:radius.update(profile_img)
	n["fluid_mat"].set_shader_parameter("field_tex",tex);n["fluid_mat"].set_shader_parameter("radius_tex",radius)
func acid_balance_color(balance:float)->Color:
	# Diverging diagnostic colors for formal equivalents, not pH units.
	var neutral=Color(.58,.68,.66,.68)
	return neutral.lerp(Color(.14,.36,.95,.73),-clampf(balance,-1.,0.)) if balance<0. else neutral.lerp(Color(.90,.26,.18,.73),clampf(balance,0.,1.))
func temperature_color(t:float)->Color:
	var q=clampf((t-5.)/90.,0.,1.)
	if q<.55:return Color(.10,.30,.96).lerp(Color(.95,.83,.16),q/.55)
	return Color(.95,.83,.16).lerp(Color(1.,.15,.06),(q-.55)/.45)
func update_field_arrows(n:Dictionary,dt:float):
	var group:Node3D=n["field_arrows"]
	group.visible=int(n.get("effective_layer",view_layer)) in [2,3] and float(n["drawn_fill"])>.000001 and int(n["kind"]) not in [4,5]
	n["field_read"].hide();n["field_summary"]=""
	if not group.visible:return
	var data:Dictionary=n["transport"]
	var flux:PackedFloat32Array=data.get("heat_flux" if int(n.get("effective_layer",view_layer))==3 else "species_flux",PackedFloat32Array())
	var profile:PackedVector2Array=n["profile"]
	var bottom=profile[0].x;var top=float(n["level"]);var height=top-bottom
	var any=false
	var best=0.
	for q in flux:best=maxf(best,absf(q))
	var floor=MOTION.HEAT_FLOOR if int(n.get("effective_layer",view_layer))==3 else MOTION.SPECIES_FLOOR
	var reference=100. if int(n.get("effective_layer",view_layer))==3 else 1.
	for i in 3:
		var arrow:Node3D=group.get_child(i)
		var sleeve:MeshInstance3D=arrow.get_meta("flow_sleeve")
		var k=i*3
		var amount=float(flux[k]) if flux.size()>k else 0.
		var sm:ShaderMaterial=sleeve.material_override
		sm.set_shader_parameter("flow_color",Color("ffb02e") if int(n.get("effective_layer",view_layer))==3 else Color("bd6bff"))
		arrow.visible=MOTION.animate(sleeve,amount,floor,reference,dt,0. if paused else dt*animation_rate)
		if not arrow.visible:continue
		any=true
		var center=(float(k)+1.)/8.
		var y=lerpf(bottom,top,center)
		if int(n.get("effective_layer",view_layer))==3:
			var boundaries:PackedFloat32Array=n.get("heat_boundaries",PackedFloat32Array())
			var fill=float(n["drawn_fill"])
			if boundaries.size()!=9 or absf(float(n.get("heat_boundary_fill",-1.))-fill)>.00015:
				boundaries=PackedFloat32Array()
				for q in 9:boundaries.append(GEOM.level(profile,fill*float(q)/8.))
				n["heat_boundaries"]=boundaries;n["heat_boundary_fill"]=fill
			var u=clampf(center*8.,0.,8.);var a=int(u)
			y=lerpf(boundaries[a],boundaries[mini(8,a+1)],u-float(a))
		var r=GEOM.radius_at(profile,y)
		arrow.position=Vector3(r*.20,y,-r*.10)
		var size=clampf(minf(height*.32,r*2.),.001,.85)
		arrow.basis=Basis.from_scale(Vector3.ONE*size)
	group.visible=any
	if any and int(n["kind"]) not in [4,5]:
		n["field_summary"]=("Heat %.1f W"%best) if int(n.get("effective_layer",view_layer))==3 else ("Flux %.3f"%best)
# Requested model time is queued, but only complete, fixed .10s world steps
# advance physics. Limit per-frame work and cap queued debt, not the timestep.
# An overloaded device runs slower than requested and reports measured speed.
# Virtual gas pump: accepted air component inventories enter the normal
# solver, which handles the open vessel/ambient boundary. The cap renderer
# is a bounded visual proxy for the gas passing through liquid, not extra mass.
func build_aerator(id:int):
	var n:Dictionary=nodes[id]
	if is_instance_valid(n.get("aerator_visual")):return
	var assembly=Node3D.new();n["root"].add_child(assembly);n["aerator_visual"]=assembly
	var r=float(n["radius"]);var h=float(n["height"]);var x=r+.42
	var dark=mat(Color("435d62"),.44);var steel=mat(Color("999f9d"),.25)
	box(assembly,Vector3(.50,.30,.51),Vector3(x,.24,.11),dark)
	box(assembly,Vector3(.32,.045,.28),Vector3(x,.40,.11),steel)
	var led=mat(Color("567763"),.30);led.emission_enabled=true;led.emission=Color("62e9a2");led.emission_energy_multiplier=0.
	sphere(assembly,.045,Vector3(x,.42,.26),led);n["aerator_led"]=led
	var pts=PackedVector3Array([Vector3(x,.40,.05),Vector3(x,.82,-.10),Vector3(x,h+.15,-.13),Vector3(x*.55,h+.25,-.13),Vector3(0.,h+.20,0.),Vector3(0.,h*.50,0.),Vector3(0.,maxf(.21,h*.16),0.)])
	add_mesh(assembly,HOSE.tube(pts,.027,10),Vector3.ZERO,steel)
func advance_aerators(dt:float):
	for id in nodes:
		var n:Dictionary=nodes[id]
		if not n.has("aerator_remaining"):continue
		var remaining=float(n["aerator_remaining"])
		var accepted=0.;var wanted=.085*minf(dt,remaining)
		var actual=row_for(id)
		# A low-head virtual pump loses flow against back-pressure. Sealing
		# never forces an open boundary or bypasses the saturation solver.
		if int(actual.get("closure",0))!=0:
			wanted*=clampf(1.-maxf(0.,float(actual.get("pressure",101.325))-101.325)/30.,0.,1.)
		if wanted>0. and id>=0:
			for component in [["Nitrogen",.7808],["Oxygen",.2095],["Argon",.0093],["Carbon dioxide",.0004]]:
				accepted+=world.dose(id,component[0],2,wanted*float(component[1]))
		n["aerator_remaining"]=maxf(0.,remaining-dt)
		n["aeration_activity"]=clampf(accepted/maxf(.000001,.085*dt),0.,1.)*.62
		n["aeration_mmol_s"]=accepted/maxf(.000001,dt)
		if n.has("aerator_led"):n["aerator_led"].emission_energy_multiplier=1.4 if accepted>0. else 0.
func advance_wall_feeds(dt:float):
	for id in nodes:
		var n:Dictionary=nodes[id]
		if not n.has("wall_feed_remaining"):continue
		var remaining=float(n["wall_feed_remaining"]);var wanted=minf(remaining,.035*dt);var accepted=0.
		var material=str(n.get("wall_feed_material",""));var molar=float(world.molar_volume(material))
		if wanted>0. and molar>0.:accepted=float(world.dose(id,material,0,wanted/molar))*molar
		n["wall_feed_remaining"]=maxf(0.,remaining-wanted);n["wall_feed_ml_s"]=accepted/maxf(.001,dt)
func advance_model(delta:float,budget_us:int=STEP_BUDGET_US)->float:
	if paused or not is_finite(delta) or delta<=0.:return 0.
	var requested=accumulator+delta*rate
	accumulator=minf(requested,MAX_MODEL_BACKLOG)
	budget_limited=requested>MAX_MODEL_BACKLOG
	if accumulator+1e-9<MODEL_STEP:return 0.
	var start=Time.get_ticks_usec()
	sync_surface_geometry()
	var steps=0
	while accumulator+1e-9>=MODEL_STEP and steps<MAX_MODEL_STEPS:
		if steps>0 and Time.get_ticks_usec()-start>=budget_us:
			budget_limited=true;break
		advance_flow(MODEL_STEP/rate)
		advance_aerators(MODEL_STEP)
		advance_wall_feeds(MODEL_STEP)
		world.step(MODEL_STEP)
		accumulator=maxf(0.,accumulator-MODEL_STEP);steps+=1
	if accumulator>=MODEL_STEP:budget_limited=true
	last_tick=float(Time.get_ticks_usec()-start)/1000./maxf(1.,float(steps))
	return float(steps)*MODEL_STEP

func tick_flow_hold():
	if flow_hold_target.is_empty() or flow_hold_consumed:return
	if gestures.touches.size()!=1 or gestures.moved or gestures.was_multi:
		flow_hold_target.clear();return
	if Time.get_ticks_msec()-flow_hold_since<420:return
	# The target is captured once, no extra picking on stationary frames.
	LabShell.inspect_target(self,flow_hold_target,flow_hold_point,true)
	flow_hold_consumed=true;touch_move_id=-1;flow_hold_target.clear()
func refresh_wall_game(delta:float):
	if world==null or not world.has_method("wall_game_snapshot"):return
	if not wall_game_visible:return
	var state:Dictionary=world.wall_game_snapshot()
	if state.is_empty():return
	var id=int(state.get("id",-1))
	if not nodes.has(id):return
	var n:Dictionary=nodes[id]
	if not n.has("wall_game_view"):
		var view=WALL_GAME_VIEW.new();n["root"].add_child(view);view.setup(n);n["wall_game_view"]=view
	n["wall_game_view"].refresh(state,delta,paused,view_layer==5)

func wall_game_smoke(capture=false):
	load_preset(PRESETS.WALL_GAME);await get_tree().process_frame;set_process(false)
	var ok=world.has_method("vessel_wall_contacts") and world.has_method("wall_game_snapshot")
	var contact:Dictionary=world.vessel_wall_contacts(0) if ok else {}
	ok=ok and contact.get("material_id","")=="borosilicate-glass-3.3" and contact.get("contacts",[]).size()>0
	ok=ok and perform_action({"kind":11,"target":0}) and view_layer==5
	for i in 6:world.step(.1)
	var s:Dictionary=world.wall_game_snapshot();ok=ok and s.get("outlets",[]).size()==2
	for i in 14:world.step(.1)
	s=world.wall_game_snapshot();ok=ok and s.get("outlets",[]).size()==1 and float(s.get("external_water_mmol",0.))>0.
	refresh_world(true);refresh_wall_game(.1)
	ok=ok and nodes[0].has("wall_game_view")
	var registry=JSON.parse_string(str(world.wall_material_registry_json()))
	ok=ok and registry is Dictionary and registry.get("contacts",[]).size()>=83
	var explorer=load("res://lab_registry_index.gd").new()
	var read_ok=explorer.load_data();ok=ok and read_ok
	var material_key="material:borosilicate-glass-3.3";var contact_key="wall-contact:borosilicate-glass-3.3:water"
	ok=ok and explorer.records.has(material_key) and explorer.records.has(contact_key) and explorer.records.has("substance:water")
	if read_ok and explorer.records.has(material_key) and explorer.records.has(contact_key):
		ok=ok and explorer.records[material_key].data.get("contact_evidence",[]).size()>=83 and explorer.resolve(explorer.records["substance:water"].data.get("wall_contact_reference"))==contact_key and explorer.resolve(explorer.records[contact_key].data.get("material_id"))==material_key

	if capture:
		pivot=Vector3(0.,.75,0.);zoom=6.6;yaw=.03;pitch=.25;update_camera()
		await get_tree().create_timer(.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/wall-game-visual.png"))
	for i in 48:world.step(.1)
	refresh_world(true);refresh_wall_game(.1)
	var final:Dictionary=world.wall_game_snapshot()
	ok=ok and not bool(final.get("active",true)) and not bool(final.get("flowing",true))
	if nodes[0].has("wall_game_view"):
		for bank in nodes[0]["wall_game_view"].drops:
			for drop in bank:ok=ok and not drop.visible
	if capture:
		await get_tree().create_timer(.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/wall-game-ended.png"))
	print("WALL_GAME_SMOKE ",ok," stage=",s.get("stage")," external=",s.get("external_water_mmol"))
	get_tree().quit(0 if ok else 2)

func refresh_fluorescence():
	if world==null or not world.has_method("fluorescence_field"):return
	var lamp=render_room.desk_lamp if is_instance_valid(render_room) else null
	if is_instance_valid(visible_lamp_button):
		visible_lamp_button.visible=is_instance_valid(lamp);uv_toggle_button.visible=is_instance_valid(lamp)
		if is_instance_valid(lamp):
			visible_lamp_button.set_pressed_no_signal(lamp.enabled);uv_toggle_button.set_pressed_no_signal(lamp.uv_enabled)
			visible_lamp_button.modulate=Color(1.,.84,.56) if lamp.enabled else Color(.82,.83,.85)
			uv_toggle_button.modulate=Color(.75,.60,1.) if lamp.uv_enabled else Color(.82,.83,.85)
	for id in nodes:FLUORESCENCE.refresh(world,id,nodes[id],row_for(id),lamp)
func _process(delta:float):
	var cpu_start=Time.get_ticks_usec()
	fluorescence_refresh_clock+=delta
	if fluorescence_refresh_clock>.12:fluorescence_refresh_clock=0.;refresh_fluorescence()
	if is_instance_valid(footer_panel) and footer_panel.visible and Time.get_ticks_msec()>feedback_until_ms:footer_panel.hide()
	if world==null:return
	tick_flow_hold()
	if gestures.touches.size()>=2:handle_gesture(gestures.flush_multi())
	advance_touch_hold(Time.get_ticks_msec())
	if scenario_ui!=null:scenario_ui.tick(delta)
	equipment_outline_tick+=delta
	if not render_warmup_hold and (equipment_outline_tick>=.06 or equipment_drag.x>=0 or jet_control>0 or jet_power_drag):
		equipment_outline_tick=0.;update_equipment_outline(get_viewport().get_mouse_position(),LabShell.compact_layout)
	if not render_warmup_hold:update_object_outline()
	if is_instance_valid(jet_foil):jet_foil.sync_geometry(world)
	var cpu_before_model=Time.get_ticks_usec()
	var advanced=advance_model(delta) if not paused else 0.
	var cpu_after_model=Time.get_ticks_usec()
	update_flow_visuals(delta)
	refresh_wall_game(delta)
	animation_credit=minf(MAX_MODEL_BACKLOG,animation_credit+advanced)
	var visual_delta=minf(animation_credit,delta*rate) if not paused else 0.
	animation_credit-=visual_delta
	animation_rate=visual_delta/maxf(delta,1e-9)
	if is_instance_valid(jet_foil):jet_foil.tick(delta,paused,animation_rate)
	position_notes()
	update_hose_motion(delta)
	if placement>=0:
		var p=snap(plane_point(get_viewport().get_mouse_position()));ghost.position=p+Vector3.UP*.025
		ghost.material_override.albedo_color=Color(.33,.94,.65,.45) if valid_position(p,placement) else Color(.96,.30,.21,.55)
	if tool==1:
		port_hover_tick+=delta
		if port_hover_tick>=.07:
			port_hover_tick=0.;port_hover_id=pick_port(get_viewport().get_mouse_position())
		var hot=port_hover_id
		for id in nodes:
			for i in nodes[id]["ports"].size():
				var p=Vector2i(id,i);nodes[id]["ports"][i].scale=Vector3.ONE*(1.55 if p==first_port else (1.25 if p==hot else 1.))
	var cpu_before_vessels=Time.get_ticks_usec()
	var cpu_phase_us=0;var cpu_caps_us=0
	for id in nodes:
		var d=row_for(id)
		if not d.is_empty():
			var n=nodes[id];var mode=vessel_layer(id)
			update_motion_appearance(n,d,delta)
			var phase_begin=Time.get_ticks_usec();n["phase_fx"].tick(delta,paused,animation_rate);cpu_phase_us+=Time.get_ticks_usec()-phase_begin
			if n["phase_fx"].foam_fx!=null:cpu_caps_us+=n["phase_fx"].foam_fx.cap_sync_usec
			preload("res://lab_thin_film.gd").animate(n,delta,paused)
			update_vortex_surface(n)
			if n.has("surface_activity") or n["phase_fx"].has_dose_wake():
				var wakes:Array=n["phase_fx"].dose_wakes()
				var wake=Vector4.ZERO;var wake_secondary=Vector4.ZERO
				var labels=PackedStringArray()
				for surface_fx in n.get("surface_activity",{}).values():
					surface_fx.set_aerosol_custom_rt(is_instance_valid(rt_preview) and rt_preview.enabled)
					surface_fx.tick(delta,paused,animation_rate,float(n["level"]),maxf(0.,float(n.get("vortex_mesh_depth",0.))))
					if surface_fx.ever_started:labels.append(str(CAT.registry_info(surface_fx.species).get("formula",surface_fx.species)))
					var current:Vector4=surface_fx.optical_wake()
					wakes.append(current)
				if not labels.is_empty():n["read"].text=" + ".join(labels)
				wakes.sort_custom(func(a,b):return absf(a.z)>absf(b.z))
				if wakes.size()>0:wake=wakes[0]
				if wakes.size()>1:wake_secondary=wakes[1]
				n["fluid_mat"].set_shader_parameter("surface_wake",wake)
				n["fluid_mat"].set_shader_parameter("surface_wake_secondary",wake_secondary)
				if n.has("layered_visual"):
					var layered=n["layered_visual"]
					if layered.last_count>0 and layered.last_count<=layered.sides.size():
						var cap_mat=layered.sides[layered.last_count-1].material_override
						cap_mat.set_shader_parameter("surface_wake",wake);cap_mat.set_shader_parameter("surface_wake_secondary",wake_secondary)
				n["phase_fx"].glass_mat.set_shader_parameter("surface_wake",wake)
			if int(n["kind"])==4:
				n["condenser_vapor"].tick(delta,paused,animation_rate);n["condenser_liquid"].tick(delta,paused,animation_rate)
			update_field_arrows(n,delta)
			tick_vent_pose(id,int(d["closure"]),delta)
			var flow=float(d.get("ambient_flow",0.))
			for j in flow_jobs:
				if mode==5 and int(j["target"])==id and not j.get("sealed",false):flow+=float(j.get("accepted_rate",0.))
			var arrow:Node3D=n["entry_arrow"]
			var sleeve:MeshInstance3D=arrow.get_meta("flow_sleeve")
			var plume:Node3D=n["vent_plume"]
			var mouth_open=int(d["closure"])==0 and int(n["kind"]) not in [4,5]
			var outward=maxf(0.,float(d.get("phase_visual",{}).get("vent_out_mmol_s",0.))) if mouth_open else 0.
			var plume_enabled=mode==5 and mouth_open
			var any_plume=false
			for lane in plume.get_children():
				if plume_enabled:any_plume=MOTION.animate(lane,outward*.2,MOTION.GAS_FLOOR,10.,delta,0. if paused else delta*animation_rate) or any_plume
				else:MOTION.clear(lane)
			plume.visible=any_plume
			# Keep a single incoming/pressure probe when relevant; outward Motion
			# is the visual cone, not both a cone and a redundant straight jet.
			var show=mode in [4,5] and mouth_open and not (mode==5 and outward>MOTION.GAS_FLOOR and flow<=0.)
			if not show:MOTION.clear(sleeve);arrow.hide()
			else:
				var tint=Color("3aa8ff") if mode==4 and flow<0. else Color("f52238")
				if absf(flow)>MOTION.GAS_FLOOR:sleeve.material_override.set_shader_parameter("flow_color",tint)
				arrow.position=Vector3(0,float(n["height"])+.53,0.)
				arrow.basis=Basis.IDENTITY
				arrow.visible=MOTION.animate(sleeve,flow,MOTION.GAS_FLOOR,10.,delta,0. if paused else delta*animation_rate,-1.)
			if int(n["kind"])==5:
				# Gas arrows represent measured boundary traffic, not assumed flow
				# through all stages. Condensate downflow accumulates actual net deposition.
				var stage_up:MeshInstance3D=n["stage_up"]
				var stage_out:MeshInstance3D=n["stage_out"]
				var deposition:PackedFloat32Array=d.get("column_deposition",PackedFloat32Array())
				if mode==5:
					MOTION.animate(stage_up,float(d.get("column_bottom_flow",0.)),MOTION.GAS_FLOOR,10.,delta,0. if paused else delta*animation_rate)
					MOTION.animate(stage_out,float(d.get("column_top_flow",0.)),MOTION.GAS_FLOOR,10.,delta,0. if paused else delta*animation_rate)
				else:MOTION.clear(stage_up);MOTION.clear(stage_out)
				var falling=0.
				for i in range(7,-1,-1):
					if i<deposition.size():falling+=maxf(0.,deposition[i])
					if mode in [4,5]:MOTION.animate(n["stage_down"][i],falling,MOTION.GAS_FLOOR,10.,delta,0. if paused else delta*animation_rate)
					else:MOTION.clear(n["stage_down"][i])
			else:update_condensing(n,d,delta)
	var cpu_before_refresh=Time.get_ticks_usec()
	refresh+=delta
	if refresh>=.12:
		refresh=0.;refresh_world(false,PT_ATLAS.native_render_active and PT_ATLAS.native_fast_optics)
	if not pending_visual_rows.is_empty():refresh_visual_vessel(pending_visual_rows.pop_front())
	var cpu_end=Time.get_ticks_usec()
	if PT_ATLAS.native_render_active:render_cpu_profile={"total":float(cpu_end-cpu_start)/1000.,"before_model":float(cpu_before_model-cpu_start)/1000.,"model":float(cpu_after_model-cpu_before_model)/1000.,"other":float(cpu_before_vessels-cpu_after_model)/1000.,"vessels":float(cpu_before_refresh-cpu_before_vessels)/1000.,"phase_fx":float(cpu_phase_us)/1000.,"foam_caps_last":float(cpu_caps_us)/1000.,"refresh":float(cpu_end-cpu_before_refresh)/1000.}
func merge_manual_flux(sample:Dictionary,job:Dictionary,a:int,b:int)->void:
	var flux:Dictionary=job.get("flux",{})
	if flux.is_empty():return
	var sums:Dictionary={}
	var positive="%d->%d"%[a+1,b+1];var negative="%d->%d"%[b+1,a+1]
	for part in [sample,flux]:
		var keys=part.get("keys",[]);var phases=part.get("phases",[]);var amounts=part.get("amounts",[]);var directions=part.get("directions",[])
		for i in keys.size():
			# Keep opposite-direction events distinct; combining into one signed
			# number would cancel genuine counterflow between manual and solver jobs.
			var direction=str(directions[i]);var key=str(keys[i])+"|"+str(phases[i])+"|"+direction
			if direction not in [positive,negative]:continue
			sums[key]=float(sums.get(key,0.))+float(amounts[i])
	var names=[];var keys=[];var phases=[];var amounts=[];var directions=[]
	for key in sums:
		var q=float(sums[key])
		if absf(q)<1e-12:continue
		var parts=str(key).rsplit("|",true,2)
		names.append(parts[0]);keys.append(parts[0]);phases.append(int(parts[1]));amounts.append(q);directions.append(parts[2])
	sample["names"]=names;sample["keys"]=keys;sample["phases"]=phases;sample["amounts"]=amounts;sample["directions"]=directions
	var signed=float(job.get("accepted_rate",0.))*(1. if int(job["source"])==a else -1.)
	sample["summary"]+=" | manual %+.2f mL/s"%signed
func transit_views()->Array:
	var result:Array=world.transit_snapshots();var links:PackedFloat32Array=world.links();var valves:PackedInt32Array=world.link_valves()
	for j in flow_jobs:
		if not j.get("sealed",false) or not j.has("flux"):continue
		for i in range(0,links.size(),5):
			var a=int(links[i]);var b=int(links[i+2]);var idx=int(i/5)
			if valves[idx]==0 or links[i+1]<2.:continue
			if (a==int(j["source"]) and b==int(j["target"])) or (b==int(j["source"]) and a==int(j["target"])):merge_manual_flux(result[idx],j,a,b);break
	return result
func sample_lab_history(force:bool=false):
	if not lab_history.begin(float(world.time()),Time.get_ticks_msec(),force):return
	var active={};var views=transit_views();var links:PackedFloat32Array=world.links();var valves:PackedInt32Array=world.link_valves();var net:PackedFloat32Array=world.link_flows()
	for node in nodes.values():
		if int(node["kind"])==4:node["steam_in"]=0.;node["steam_reverse"]=false
	# Index once, then accumulate each accepted link at its two endpoints.
	# No vessel x link matrix, no per-cell diagnostic reads.
	var index={};var boundary={};var complete={}
	for sample in views:index[str(sample.get("probe_kind",""))+"/"+str(sample.get("probe_id",-1))]=sample
	for row in rows:
		var id=int(row["id"]);var group="v/"+str(id);active[group]=true
		lab_history.record(group,HISTORY.inventory(row),true)
		boundary[id]=[];complete[id]=true
		var vent=vent_flow(views,id,"Vent exchange")
		var vent_rows=FLOW_INSPECT.rows_from(vent,id);boundary[id].append_array(vent_rows)
		var out_rate=0.
		for e in vent_rows:
			if e["direction"]=="OUT":out_rate+=float(e["q"])
		if nodes.has(id):nodes[id]["vent_out_rate"]=out_rate
		if str(vent.get("flow_status","unknown"))=="unknown":complete[id]=false
		if int(row.get("kind",0)) in [4,5]:
			var conversion=index.get("condenser/"+str(id),{})
			if conversion.is_empty():complete[id]=false
			for e in FLOW_INSPECT.rows_from(conversion,id):
				if e["direction"] in ["G->L","L->G"]:boundary[id].append(e)
	for key in hose_nodes:
		var idx=int(hose_nodes[key]["idx"])
		if idx<0 or idx*5+4>=links.size():continue
		var raw=index.get("link/"+str(idx),{})
		var a=int(links[idx*5]);var b=int(links[idx*5+2]);var closed=idx<valves.size() and valves[idx]==0
		# Only actual water-vapor flux is shown as wisps. Dry gas remains invisible.
		var h:Dictionary=hose_nodes[key];var water_forward=0.;var water_reverse=0.
		if not closed:
			var gases=raw.get("keys",[]);var phases=raw.get("phases",[]);var quantities=raw.get("amounts",[]);var ways=raw.get("directions",[])
			for k in mini(mini(gases.size(),phases.size()),mini(quantities.size(),ways.size())):
				if gases[k]!="Water" or int(phases[k])!=2:continue
				if str(ways[k])=="%d->%d"%[a+1,b+1]:water_forward+=float(quantities[k])
				elif str(ways[k])=="%d->%d"%[b+1,a+1]:water_reverse+=float(quantities[k])
		var reverse=water_reverse>water_forward;var source=b if reverse else a;var q=maxf(water_forward,water_reverse)
		var source_row=row_for(source);var cue=PHASE_FX.cues(source_row).y if not source_row.is_empty() else 0.
		h["steam_activity"]=(1.-exp(-q/.020))*cue;h["steam_reverse"]=reverse
		if nodes.has(a) and int(nodes[a]["kind"])==4 and water_reverse>0.:
			if water_reverse>float(nodes[a]["steam_in"]):nodes[a]["steam_reverse"]=int(links[idx*5+1])==1
			nodes[a]["steam_in"]+=water_reverse
		if nodes.has(b) and int(nodes[b]["kind"])==4 and water_forward>0.:
			if water_forward>float(nodes[b]["steam_in"]):nodes[b]["steam_reverse"]=int(links[idx*5+3])==1
			nodes[b]["steam_in"]+=water_forward
		var known=closed or (not raw.is_empty() and (not raw.get("amounts",[]).is_empty() or (idx*2+1<net.size() and absf(net[idx*2])+absf(net[idx*2+1])<=1e-12)))
		for ref in [a,b]:
			var entries=[] if closed else FLOW_INSPECT.rows_from(raw,ref)
			var group="l/"+str(key)+"/"+str(ref);active[group]=true
			lab_history.record(group,HISTORY.rates(entries),known)
			if boundary.has(ref):
				boundary[ref].append_array(entries)
				complete[ref]=bool(complete[ref]) and known
	for job in flow_jobs:
		if job.get("sealed",false):continue
		var source=int(job["source"]);var target=int(job["target"])
		if source>=0:
			var flux:Dictionary=job.get("flux",{})
			for id in [source,target]:
				if not boundary.has(id):continue
				if flux.is_empty():
					if float(job.get("accepted_rate",0.))>0.:complete[id]=false
				else:boundary[id].append_array(FLOW_INSPECT.rows_from(flux,id))
		elif boundary.has(target) and float(job.get("accepted_rate",0.))>0.:
			boundary[target].append({"key":str(job["name"]),"phase":int(job["phase"]),"q":float(job["accepted_rate"]),"direction":"IN"})
	for id in boundary:
		var group="f/"+str(id);active[group]=true
		lab_history.record(group,HISTORY.rates(boundary[id]),bool(complete[id]))
	lab_history.prune(active)

func refresh_throughput(force:bool=false)->void:
	if WORLD_LABELS_ENABLED and is_instance_valid(throughput_overlay) and world!=null and throughput_overlay.should_sync(paused,selected,force):
		throughput_overlay.sync(camera,nodes,hose_nodes,world.links(),world.link_valves(),[],paused,selected,LabShell.compact_layout)
# Keep symbolic model readouts presentation-only; never add them to the
# physical inventory or use them in transfers, heating or kinetic inference.
func inspection_sample(row:Dictionary)->Dictionary:
	# Presentation-only metadata produced by any solver, not a second UI.
	var sample=row.duplicate()
	var composition:Dictionary=row.get("inspection_composition",{})
	if not composition.is_empty():
		for key in composition:sample[key]=composition[key]
	var n:Dictionary=nodes.get(int(row.get("id",-1)),{})
	if n.has("surface_activity"):
		var captions=PackedStringArray()
		for fx in n["surface_activity"].values():
			if not fx.ever_started or fx.progress<=0.:continue
			for rule in CAT.registry_interactions(fx.species):
				if rule.has("visual_result") and rule.get("participants",[]).has("water"):captions.append(str(rule["visual_result"]))
		if not captions.is_empty():sample["qualitative_result"]=" / ".join(captions)
	var qforms:Dictionary=row.get("forms",{}).get("Quinine",{})
	if not qforms.is_empty():sample["qualitative_result"]="Quinine equilibrium: QH2++ %.0f%% | UV-active fraction (approx.)"%(100.*float(qforms.get("QH2++",0.)))
	var released:Dictionary=row.get("formal_released",{})
	if not released.is_empty():
		var names=PackedStringArray()
		for key in released:names.append(str(key)+" (released)")
		sample["qualitative_result"]=str(sample.get("qualitative_result","Formal products"))+" / "+", ".join(names)+"; pressure and rate not modeled"
	return sample
func molecule_snapshots()->Array:
	var result:Array=[]
	for row in rows:result.append(inspection_sample(row))
	result.append_array(transit_views())
	if is_instance_valid(jet_foil):result.append(jet_foil.foil_sample())
	for d in rows:
		var forms:Dictionary=d.get("forms",{})
		if not forms.has("Glycine"):continue
		var amount=0.
		for i in d["keys"].size():
			if d["keys"][i]=="Glycine" and int(d["phases"][i])==0:amount+=float(d["amounts"][i])
		var g:Dictionary=forms["Glycine"]
		result.append({"title":str(d["title"])+" - Glycine forms","names":["Glycine cation","Glycine zwitterion","Glycine anion"],"amounts":[amount*g.get("Cation",0.),amount*g.get("Zwitterion",0.),amount*g.get("Anion",0.)],"basis":"mmol (computed fractions of glycine; not additional matter)"})
	if local_probe.x>=0 and nodes.has(local_probe.x):
		var local:Dictionary=world.nearfield_sample(local_probe.x,local_probe.y)
		if not local.is_empty():result.append(local)
	return result
func pick_hose(screen:Vector2)->int:
	var hit=physical_pick(screen)
	return int(hit["id"]) if str(hit.get("kind","")) in ["link","valve"] else -1
func pick_atmosphere(point:Vector2)->Vector3i:
	var o=camera.project_ray_origin(point);var ray=camera.project_ray_normal(point);var best=INF;var result=Vector3i(-1,-1,-1)
	for d in rows:
		var id=int(d["id"])
		if not nodes.has(id) or (int(d["closure"])!=0 and not d.get("nearfield_active",false)):continue
		var n=nodes[id];var mode=vessel_layer(id)
		var base:Vector3=n["root"].position+Vector3.UP*(float(n["height"])+.22)
		if camera.is_position_behind(base):continue
		if int(d["closure"])==0 and mode in [4,5] and (n["entry_arrow"].visible or d.get("nearfield_active",false)):
			var start=camera.unproject_position(base);var stop=camera.unproject_position(base+Vector3.UP*.70)
			if Geometry2D.get_closest_point_to_segment(point,start,stop).distance_to(point)<5.:return Vector3i(id,-1,0)
		# Prefer a visible diagnostic cell's projected center, so cells inside
		# the small cube can be inspected rather than only its outer face.
		if mode==5 and d.get("nearfield_active",false):
			var values:PackedFloat32Array=n.get("near_pick_values",PackedFloat32Array());var cell=-1;var pixel_distance=10.
			for i in values.size():
				if float(values[i])<.0005:continue
				var x=i%NEAR_SIZE;var y=int(i/NEAR_SIZE)%NEAR_SIZE;var z=int(i/(NEAR_SIZE*NEAR_SIZE))
				var step=NEAR_EXTENT/float(NEAR_SIZE)
				var center=base+Vector3((x+.5)*step-NEAR_EXTENT*.5,(y+.5)*step,(z+.5)*step-NEAR_EXTENT*.5)
				var px=camera.unproject_position(center).distance_to(point)
				if px<pixel_distance:pixel_distance=px;cell=i
			if cell>=0:return Vector3i(id,cell,1)
		if mode!=5 or not d.get("nearfield_active",false):continue
		var lower=base+Vector3(-NEAR_EXTENT*.5,0.,-NEAR_EXTENT*.5)
		var box3=AABB(lower,Vector3.ONE*NEAR_EXTENT);var hit=box3.intersects_ray(o,ray)
		if hit==null:continue
		var dist=o.distance_to(hit)
		if dist>=best:continue
		var rel:Vector3=(hit-lower)/NEAR_EXTENT*float(NEAR_SIZE)
		var x=clampi(int(rel.x),0,NEAR_SIZE-1);var y=clampi(int(rel.y),0,NEAR_SIZE-1);var z=clampi(int(rel.z),0,NEAR_SIZE-1)
		best=dist;result=Vector3i(id,x+NEAR_SIZE*(y+NEAR_SIZE*z),1)
	return result
func find_probe_slot(kind:String,id:int)->int:
	var items=molecule_snapshots()
	for i in items.size():
		if str(items[i].get("probe_kind",""))==kind and int(items[i].get("probe_id",-2))==id:return i
	return -1
func render_diagnostics()->Dictionary:
	if is_instance_valid(rt_preview) and rt_preview.has_method("diagnostics"):return rt_preview.diagnostics()
	return {}
func set_web_quality(quality:int,samples:int):
	if not OS.has_feature("web"):return
	RENDER_ROOM.change_optics_quality(self,quality>0 or LabShell.web_reflection_override>0)
	set_web_volume_samples(samples)
	for n in nodes.values():
		var fx=n.get("phase_fx")
		if is_instance_valid(fx) and is_instance_valid(fx.foam_fx):fx.foam_fx.apply_web_quality()
func set_web_volume_samples(samples:int):
	for n in nodes.values():
		n["fluid_mat"].set_shader_parameter("volume_samples",clampi(samples,12,64))
		if n.has("layered_visual"):n["layered_visual"].set_volume_samples(samples)
func can_inspect()->bool:
	return not render_warmup_hold and tool==0 and placement<0 and note_placement<0 and vent_drag<0 and note_drag<0 and equipment_drag.x<0 and not jet_drag and not jet_power_drag and jet_control==0
func flow_tag_target(point:Vector2,touch=false)->Dictionary:
	if not WORLD_LABELS_ENABLED or not is_instance_valid(throughput_overlay):return {}
	var key:String=throughput_overlay.pick_mini(camera,point,touch)
	if key.begins_with("h:"):
		var link=key.substr(2)
		if hose_nodes.has(link):return {"kind":"link","link":link,"ref":link_endpoints(link).x,"valve":false}
	elif key.begins_with("p:"):
		var id=int(key.substr(2))
		if nodes.has(id):return {"kind":"condenser","id":id}
	return {}
func molecule_target_at(point:Vector2)->Dictionary:
	outline_hit.clear()
	if not can_inspect():return {}
	var mini=flow_tag_target(point,LabShell.compact_layout)
	if not mini.is_empty():return mini
	var hit=physical_pick(point,LabShell.compact_layout)
	outline_hit=hit.duplicate()
	var kind=str(hit.get("kind",""))
	if kind=="jetfoil":return {"kind":"jetfoil","id":hit["id"]}
	if kind in ["jetpump","platform"]:return {}
	if kind in ["valve","link"]:
		var key=hit["link"];var endpoints=link_endpoints(key)
		var points:PackedVector3Array=hose_nodes[key]["tube"].get_meta("hose_spine",PackedVector3Array())
		var ref=endpoints.x
		if points.size()>1 and not camera.is_position_behind(points[-1]):
			if camera.is_position_behind(points[0]) or camera.unproject_position(points[-1]).distance_to(point)<camera.unproject_position(points[0]).distance_to(point):ref=endpoints.z
		return {"kind":"link","link":key,"ref":ref,"valve":kind=="valve"}
	if not hit.is_empty():
		var id=int(hit["id"])
		if kind in ["vent","vent_base","vent_flow"] and int(row_for(id).get("closure",1))==0:return {"kind":"vent","id":id,"cell":-1}
		if equipment_hit(point,hit,LabShell.compact_layout).x>=0:return {}
		return {"kind":"condenser" if int(nodes[id]["kind"]) in [4,5] else "vessel","id":id}
	if equipment_hit(point,hit,LabShell.compact_layout).x>=0 or note_hit(point).x>=0:return {}
	var gas=pick_atmosphere(point)
	if gas.x>=0:return {"kind":"vent" if gas.y<0 else "nearfield","id":gas.x,"cell":gas.y}
	return {}
# The exact hit carries the actual MeshInstance, but the inspector identity
# remains the same stable vessel/link dictionary. Pins follow moved objects.
func outline_for_target(target:Dictionary)->Dictionary:
	if target.is_empty():return {}
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1));var key=str(target.get("link",""))
	if kind=="jetfoil" and is_instance_valid(jet_foil):return {"root":jet_foil.plate,"parts":[jet_foil.foil]}
	if kind=="jetpump" and is_instance_valid(jet_foil):
		if target.get("mesh")==jet_foil.hose:return {"root":jet_foil,"parts":[jet_foil.hose]}
		return {}
	if kind in ["link","valve"] and hose_nodes.has(key):
		var n:Dictionary=hose_nodes[key]
		if kind=="valve" or target.get("valve",false):return {"root":n["valve"]["root"],"parts":n["valve"]["meshes"]}
		return {"root":n["root"],"parts":[n["tube"],n["a"],n["b"]]}
	if not nodes.has(id):return {}
	var n:Dictionary=nodes[id]
	if kind in ["vent","vent_base"]:return {"root":n["root"],"parts":n["outline_vent"]}
	if kind in ["vessel","condenser","port"]:return {"root":n["root"],"parts":n["outline_parts"]}
	return {}
func show_logical_outline(target:Dictionary,active:bool,width:float=OUTLINE.DEFAULT_WIDTH,tint:Variant=null):
	var group=outline_for_target(target)
	object_outline.show_group(group.get("parts",[]),group.get("root"),camera,active,width,tint)
func update_equipment_outline(point:Vector2,touch=false):
	if not is_instance_valid(equipment_outline):return
	if PT_ATLAS.native_render_active and not touch and equipment_drag.x<0 and not dragging and not pan_drag and jet_control==0 and not jet_power_drag and camera!=null:
		var now=Time.get_ticks_msec()
		if point.distance_to(outline_last_point)<.25 and camera.global_transform.is_equal_approx(outline_last_camera) and nodes.size()==outline_last_nodes and tool==outline_last_tool and now-outline_last_ms<240:return
		outline_last_point=point;outline_last_camera=camera.global_transform;outline_last_nodes=nodes.size();outline_last_tool=tool;outline_last_ms=now
	var source:MeshInstance3D=null
	var active=equipment_drag.x>=0 or jet_control>0 or jet_power_drag
	if equipment_drag.x>=0 and nodes.has(equipment_drag.x):
		source=nodes[equipment_drag.x]["heater"].control_face
	elif is_instance_valid(jet_foil) and (jet_control>0 or jet_power_drag):
		source=jet_foil.control_face
	elif not touch and tool==0 and placement<0 and note_placement<0 and world_area(point) and not dragging and not pan_drag and gestures.touches.is_empty():
		var physical=physical_ray_pick(point)
		var hit=equipment_hit(point,physical,false)
		if hit.x>=0:
			var board=nodes[hit.x]["heater"]
			source=board.surface_plate if physical.get("mesh")==board.surface_plate else board.control_face
		elif is_instance_valid(jet_foil) and jet_hit(point,false,physical) in [1,3,4,5]:
			source=jet_foil.control_face
	if not touch and is_instance_valid(source):equipment_outline.show_group([source],source,camera,active,4.,OUTLINE.HOLD_ARMED if active else OUTLINE.HOLD_AMBER)
	else:equipment_outline.show_target(source,camera,active)
func update_object_outline():
	if not is_instance_valid(object_outline):return
	if not touch_hold_kind.is_empty():
		var elapsed=Time.get_ticks_msec()-touch_hold_started
		if elapsed>=TOUCH_OUTLINE_DELAY_MS and is_instance_valid(touch_hold_mesh):
			var t=clampf(float(elapsed-TOUCH_OUTLINE_DELAY_MS)/float(pointer_hold_ms()-TOUCH_OUTLINE_DELAY_MS),0.,1.)
			# Visible from the first 150 ms, amber clearly means pending;
			# only the actual armed gesture changes the hue to turquoise.
			var fade=smoothstep(0.,1.,t)
			var tint=OUTLINE.HOLD_AMBER.lerp(Color(1.,.82,.12,.98),fade)
			var width=lerpf(4.,4.8,fade)
			if touch_hold_armed:
				tint=OUTLINE.HOLD_ARMED;width=5.
			if touch_hold_kind=="note" and touch_hold_mesh is Sprite3D:
				object_outline.hide()
				touch_hold_mesh.modulate=Color.WHITE.lerp(Color(1.,.85,.54),.25+.35*fade) if not touch_hold_armed else Color(.65,1.,.92)
				return
			if touch_hold_kind in ["lamp","platform"]:
				var parts:Array=touch_hold_mesh.find_children("*","MeshInstance3D",true,false)
				object_outline.show_group(parts,touch_hold_mesh,camera,touch_hold_armed,width,tint,touch_hold_kind=="platform");return
			var kind="jetfoil" if touch_hold_kind=="foil" else ("vent" if touch_hold_kind=="stopper" else "vessel")
			show_logical_outline({"kind":kind,"id":touch_hold_id},touch_hold_armed,width,tint)
			return
		# No animation for the first part of a quick tap.
		object_outline.hide()
		return
	if control_capture=="valve" and touch_valve>=0:
		for key in hose_nodes:
			if int(hose_nodes[key]["idx"])==touch_valve:
				show_logical_outline({"kind":"valve","link":key,"valve":true},true,3.,OUTLINE.HOLD_ARMED);return
	if control_capture=="lamp_switch" and is_instance_valid(render_room.desk_lamp):
		var switch=render_room.desk_lamp.switch if control_part==1 else render_room.desk_lamp.uv_switch
		object_outline.show_target(switch,camera,true);return
	if not gestures.touches.is_empty():object_outline.hide();return
	if platforms.has(selected_platform):
		var p=platforms[selected_platform];object_outline.show_group(p.parts(),p,camera,true,3.,OUTLINE.HOLD_ARMED,true);return
	var active=LabShell.inspector_mode>0
	if active:
		if LabShell.compact_layout:show_logical_outline(LabShell.inspector_target,true)
		else:show_logical_outline(LabShell.inspector_target,true,4.,OUTLINE.HOLD_ARMED)
		return
	if tool==1 and port_hover_id.x>=0 and nodes.has(port_hover_id.x):
		var p=nodes[port_hover_id.x]["ports"]
		if port_hover_id.y>=0 and port_hover_id.y<p.size():
			if LabShell.compact_layout:object_outline.show_target(p[port_hover_id.y],camera,false)
			else:object_outline.show_group([p[port_hover_id.y]],p[port_hover_id.y],camera,false,4.,OUTLINE.HOLD_AMBER)
			return
	if not LabShell.compact_layout and can_inspect() and world_area(get_viewport().get_mouse_position()) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) and not equipment_outline.visible:
		show_logical_outline(outline_hit,false,4.,OUTLINE.HOLD_AMBER)
	else:object_outline.clear_group()
func link_endpoints(key:String)->Vector4i:
	var ends=key.split("-");var a=ends[0].split(":");var b=ends[1].split(":")
	return Vector4i(int(a[0]),int(a[1]),int(b[0]),int(b[1]))
func find_transit(views:Array,kind:String,id:int)->Dictionary:
	for d in views:
		if str(d.get("probe_kind",""))==kind and int(d.get("probe_id",-2))==id:return d
	return {}
func reference_name(id:int)->String:
	return str(row_for(id).get("title","Vessel %d"%(id+1)))
func vent_flow(views:Array,id:int,label:String)->Dictionary:
	var sample=find_transit(views,"vent",id);var v=row_for(id)
	var status="closed" if int(v.get("closure",1))!=0 else "idle"
	if sample.is_empty():return FLOW_INSPECT.empty_rate("Vent exchange",label,"closed" if status=="closed" else "unknown")
	if status!="closed" and sample.get("amounts",[]).is_empty() and absf(float(v.get("ambient_flow",0.)))>1e-12:status="unknown"
	return FLOW_INSPECT.normalized(sample,id,label,status)
func vessel_boundary_flow(views:Array,id:int,condenser:bool=false)->Dictionary:
	var entries=[];var links:PackedFloat32Array=world.links();var valves:PackedInt32Array=world.link_valves()
	var unknown=false
	for i in range(0,links.size(),5):
		if id not in [int(links[i]),int(links[i+2])] or valves[int(i/5)]==0:continue
		var sample=find_transit(views,"link",int(i/5))
		if sample.is_empty():unknown=true;continue
		entries.append_array(FLOW_INSPECT.rows_from(sample,id))
	var vent=vent_flow(views,id,"Vent exchange")
	entries.append_array(FLOW_INSPECT.rows_from(vent,id))
	unknown=unknown or vent.get("flow_status","")=="unknown"
	# Accepted open pours and doses are measured by the same ledger. Sealed
	# manual jobs already belong to a real link in transit_views(), never twice.
	for j in flow_jobs:
		if j.get("sealed",false):continue
		var source=int(j.get("source",-1));var target=int(j.get("target",-1))
		if id not in [source,target]:continue
		if source>=0:
			var flux:Dictionary=j.get("flux",{})
			if flux.is_empty():continue
			entries.append_array(FLOW_INSPECT.rows_from(flux,id))
		elif target==id and float(j.get("accepted_rate",0.))>0.:
			entries.append({"key":str(j["name"]),"phase":int(j["phase"]),"q":float(j["accepted_rate"]),"direction":"IN"})
	if condenser:
		# Conversion is internal phase change, not boundary transport: separate
		# group, never added to IN or OUT.
		var conversion=find_transit(views,"condenser",id)
		for e in FLOW_INSPECT.rows_from(conversion,id):
			if e["direction"] in ["G->L","L->G"]:entries.append(e)
	var sample=FLOW_INSPECT.aggregate(entries,reference_name(id)+" transit","Relative to "+reference_name(id)+(" (partial rates)" if unknown and not entries.is_empty() else ""),"unknown" if unknown else "idle")
	if condenser:
		var original=find_transit(views,"condenser",id);sample["summary"]=str(original.get("summary","Actual measured port flow"));sample["probe_kind"]="condenser";sample["probe_id"]=id
	return sample
# The inspector requests only small existing summaries, at its own bounded
# refresh cadence. It never samples a full nearfield or liquid grid for UI.
func molecule_dashboard_for(target:Dictionary,sample:Dictionary)->Dictionary:
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1));var layer=view_layer
	var row:Dictionary=row_for(id);var extra:Dictionary={}
	if kind=="link":
		var key=str(target.get("link",""))
		if not hose_nodes.has(key):return {}
		layer=link_layer(key);var idx=int(hose_nodes[key]["idx"]);var ends=link_endpoints(key);var a=row_for(ends.x);var b=row_for(ends.z)
		extra={"pinned":link_view_pins.has(key),"connection":reference_name(ends.x)+" → "+reference_name(ends.z),"medium":"Gas tube" if ends.y<2 else "Liquid tube","valve":"Open" if world.link_valves()[idx]!=0 else "Closed","start_pressure":a.get("pressure"),"end_pressure":b.get("pressure")}
		var rates:PackedFloat32Array=world.link_flows()
		if rates.size()>idx*2+1:extra["gas_flow"]=rates[idx*2];extra["liquid_flow"]=rates[idx*2+1]
		var wall=world.surface_hose(idx);extra["wall"]=wall
		if not wall.is_empty():extra["start_temp"]=wall[0];extra["end_temp"]=wall[-1]
	elif kind=="jetfoil":
		if is_instance_valid(jet_foil):extra["jet"]=jet_foil.snapshot
	elif not row.is_empty():
		layer=vessel_layer(id);extra["pinned"]=vessel_view_pins.has(str(id))
		if kind=="vent":
			extra["connection"]=reference_name(id)+" / ambient";extra["medium"]="Gas";extra["valve"]="Open" if int(row.get("closure",1))==0 else "Closed";extra["start_pressure"]=row.get("pressure")
		elif kind=="nearfield":
			extra["connection"]=reference_name(id)+" / local cell";extra["medium"]="Gas diagnostic"
		else:
			var n:Dictionary=nodes[id]
			var now=Time.get_ticks_msec()
			if now-int(n.get("dashboard_transport_ms",-1000))>=500:
				n["dashboard_transport"]=world.spatial_transport(id);n["dashboard_transport_ms"]=now
			extra["transport"]=n.get("dashboard_transport",{})
			extra["wall"]=world.surface_wall(id)
	var dashboard=preload("res://lab_layer_dashboard.gd").build(layer,kind,sample,row,extra)
	if kind=="condenser" and not row.is_empty():dashboard["inventory_snapshot"]=row
	dashboard["history_revision"]=lab_history.revision
	if kind=="link":
		var key=str(target.get("link",""));var ends=link_endpoints(key);var ref=int(target.get("ref",ends.x))
		dashboard["history"]=lab_history.view("l/"+key+"/"+str(ref))
	elif kind in ["vessel","condenser"]:
		var tracks=lab_history.view("v/"+str(id)).duplicate();tracks.merge(lab_history.view("f/"+str(id)))
		dashboard["history"]=tracks
	return dashboard
func molecule_sample_for(target:Dictionary)->Dictionary:
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1))
	if kind=="jetfoil":return jet_foil.foil_sample() if is_instance_valid(jet_foil) else {}
	if kind=="vessel":
		var row=row_for(id)
		if row.is_empty():return {}
		if row.has("inspection_composition"):return inspection_sample(row)
		# Always report measured flow with inventory, independent of view.
		row=inspection_sample(row);row["flow_samples"]=[vessel_boundary_flow(transit_views(),id)]
		return row
	if kind=="nearfield":
		if not nodes.has(id):return {}
		var local:Dictionary=world.nearfield_sample(id,int(target.get("cell",-1)))
		if not local.is_empty():local["flow_samples"]=[vent_flow(transit_views(),id,"Vent flow only (not cell-local)")]
		return local
	var views=transit_views()
	if kind=="link":
		var link=str(target.get("link",""))
		if not hose_nodes.has(link):return {}
		id=int(hose_nodes[link]["idx"]);var raw=find_transit(views,"link",id)
		if raw.is_empty():return {}
		var endpoints=link_endpoints(link);var ref=int(target.get("ref",endpoints.x));var port=endpoints.y if ref==endpoints.x else endpoints.w
		var label="At "+reference_name(ref)+" / "+["G1","G2","L1","L2"][port]
		var closed=world.link_valves()[id]==0;var status="closed" if closed else "idle"
		var rate:PackedFloat32Array=world.link_flows()
		if not closed and raw.get("amounts",[]).is_empty() and (absf(rate[id*2])+absf(rate[id*2+1]))>1e-12:status="unknown"
		var sample=FLOW_INSPECT.normalized(raw,ref,label,status)
		if bool(target.get("valve",false)):sample["title"]="Valve | "+str(sample["title"])
		return sample
	if kind=="vent":return vent_flow(views,id,"Relative to "+reference_name(id)) if nodes.has(id) else {}
	if kind=="condenser":return vessel_boundary_flow(views,id,true) if nodes.has(id) else {}
	return find_transit(views,kind,id)
func molecule_anchor_for(target:Dictionary)->Variant:
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1))
	if kind=="jetfoil":return jet_foil.plate.global_position+Vector3.UP*.15 if is_instance_valid(jet_foil) else null
	if kind=="link":
		var link=str(target.get("link",""))
		if not hose_nodes.has(link):return null
		return hose_nodes[link]["valve"]["root"].global_position+Vector3.UP*.15
	if not nodes.has(id):return null
	var n=nodes[id];var p:Vector3=n["root"].global_position
	if kind=="nearfield":
		var cell=int(target.get("cell",-1));var step=NEAR_EXTENT/float(NEAR_SIZE)
		if cell<0:return null
		return p+Vector3((cell%NEAR_SIZE+.5)*step-NEAR_EXTENT*.5,float(n["height"])+.22+(int(cell/NEAR_SIZE)%NEAR_SIZE+.5)*step,(int(cell/(NEAR_SIZE*NEAR_SIZE))+.5)*step-NEAR_EXTENT*.5)
	if kind=="vent":return p+Vector3.UP*(float(n["height"])+.55)
	return p+Vector3.UP*(float(n["height"])*.72)+Vector3.RIGHT*(float(n["radius"])*.85)
func molecule_slot_for_target(target:Dictionary)->int:
	var kind=str(target.get("kind",""));var id=int(target.get("id",-1))
	if kind=="vessel":
		for i in rows.size():
			if int(rows[i]["id"])==id:return i
		return -1
	if kind=="link":
		var key=str(target.get("link",""))
		if not hose_nodes.has(key):return -1
		id=int(hose_nodes[key]["idx"])
	if kind=="nearfield":local_probe=Vector2i(id,int(target.get("cell",-1)))
	return find_probe_slot(kind,id)
func molecule_target_for_slot(slot:int)->Dictionary:
	if slot>=0 and slot<rows.size():return {"kind":"vessel","id":int(rows[slot]["id"])}
	var items=molecule_snapshots()
	if slot<0 or slot>=items.size():return {}
	var d=items[slot];var kind=str(d.get("probe_kind",""));var id=int(d.get("probe_id",-1))
	if kind=="link":
		for key in hose_nodes:
			if int(hose_nodes[key]["idx"])==id:return {"kind":"link","link":key}
	return {"kind":kind,"id":id,"cell":local_probe.y if kind=="nearfield" else -1}
func show_probe_touch(point:Vector2):
	LabShell.inspect_at(self,point)
func molecule_slot_at(point:Vector2)->int:
	local_probe=Vector2i(-1,-1)
	var target=molecule_target_at(point)
	return molecule_slot_for_target(target) if not target.is_empty() else -1
func molecule_hover_slot()->int:
	if LabShell.compact_layout:return -1
	if get_viewport().gui_get_hovered_control()!=null or placement>=0:return -1
	return molecule_slot_at(get_viewport().get_mouse_position())

func smoke():
	set_process(false)
	var ids=nodes.keys();var a=int(ids[0]);var b=int(ids[1])
	world.closure(a,0);world.step(.1);world.closure(a,1);world.closure(b,2)
	var ok=world.connect_ports(a,2,b,2)
	ok=ok and not world.connect_ports(a,2,b,3) and not world.connect_ports(a,0,b,3)
	var before:Dictionary=row_for(a)
	var moved:float=world.pour(a,b,10.,true)
	world.step(.1);refresh_world(true)
	var da=row_for(a);var db=row_for(b)
	ok=ok and moved>9.99 and float(db["volume"])>9. and float(db["pressure"])>0.
	ok=ok and world.connect_ports(a,0,b,0)
	world.step(.5);refresh_world(true)
	choose_vessel(b);select_material("Sodium chloride");phase.select(1);unit.select(0);amount.value=80.;dose_selected(false)
	for j in 20:advance_flow(.05)
	world.step(1.);refresh_world(true)
	ok=ok and row_for(b)["keys"].has("Sodium chloride") and rows.size()==2
	print("SANDBOX_SMOKE ",ok," moved=",moved," receiver_kPa=",db["pressure"]," vessels=",rows.size()," links=",world.links().size()/5)
	get_tree().quit(0 if ok else 2)
func preview():
	choose_vessel(int(nodes.keys()[0]));show_drawer(1)
	await get_tree().create_timer(1.).timeout;await RenderingServer.frame_post_draw
	var file=ProjectSettings.globalize_path("user://chemlab-sandbox-preview.png")
	print("SANDBOX_PREVIEW ",file," error=",get_viewport().get_texture().get_image().save_png(file))
	get_tree().quit(0)


func update_link_controls():
	if link_select==null or pump_button==null:return
	var links:PackedFloat32Array=world.links()
	var idx=link_select.get_selected_id() if link_select.selected>=0 else -1
	var liquid=idx>=0 and idx*5+4<links.size() and links[idx*5+1]>=2.
	link_controls.visible=not LabShell.compact_layout and links.size()>0
	pump_button.disabled=not liquid;pump_rate.editable=liquid
	pump_button.tooltip_text="Set signed mL/s through liquid tube" if liquid else "Gas flows by pressure automatically; choose a liquid connection"
func remove_selected():
	if selected<0:return
	if vent_drag>=0:finish_vent(true)
	var id=selected;world.remove_vessel(id);nodes[id]["root"].queue_free();nodes.erase(id);positions.erase(id);vessel_view_pins.erase(str(id));selected=-1;refresh_world(true);show_drawer(-1);message("Vessel removed")
func reset_lab():
	if scenario_ui!=null:scenario_ui.reset()
	else:load_preset(active_preset)
func clear_lab():
	wall_game_visible=false
	lab_history.reset()
	vent_drag=-1;vent_dragged=false;reset_touch_hold()
	if is_instance_valid(jet_foil):jet_foil.queue_free();jet_foil=null
	jet_drag=false;jet_touch=false;jet_power_drag=false;jet_control=0;equipment_drag=Vector2i(-1,-1)
	LabShell.hide_touch_summary()
	for job in flow_visuals:
		if is_instance_valid(job.get("visual")):job["visual"].queue_free()
	flow_visuals.clear();flow_jobs.clear()
	local_probe=Vector2i(-1,-1)
	notes.clear()
	if not batch_preset:rebuild_notes()
	for id in nodes:nodes[id]["root"].queue_free()
	for hose in hose_nodes.values():hose["root"].queue_free()
	hose_nodes.clear()
	nodes.clear();positions.clear();rows.clear();selected=-1
	for id in platforms.keys():
		if id!=FIXED_PLATFORM:platforms[id].queue_free();platforms.erase(id)
	next_platform_id=0;selected_platform=-1;platform_remove_button.hide();sync_platform_layout()
	vessel_view_pins.clear();link_view_pins.clear()
	world=ClassDB.instantiate("SandboxWorld");LabShell.sandbox_world=world;LabShell.sandbox_initialized=true
	paused=false;play_button.icon=ICON.icon("pause");accumulator=0.;animation_credit=0.;animation_rate=1.;budget_limited=false;set_rate(1.);set_tool(0)
	refresh_world(true);show_drawer(-1);message("Workbench cleared. Choose an item under Parts.")

func load_preset(index:int):
	configure_camera_fade(self)
	LabShell.hide_touch_summary()
	if index<0 or index>=presets.size():return
	var started=Time.get_ticks_usec()
	batch_preset=true
	active_preset=index;LabShell.sandbox_preset=index
	if is_instance_valid(visual_variant_button):
		visual_variant_button.visible=index in [PRESETS.BUBBLE_SHOWCASE,PRESETS.LAYERED_SHOWCASE,PRESETS.POTASSIUM_SHOWCASE];visual_variant_button.text="Bubbles" if index==PRESETS.POTASSIUM_SHOWCASE else "K demo"
	clear_lab()
	if scenario_ui==null:preset_select.select(preset_select.get_item_index(index))
	var spec:Dictionary=presets[index]
	for p in spec.get("platforms",[]):make_platform(p["pos"],p["size"],float(p["height"]))
	var ids:Array=[]
	for v in spec["vessels"]:
		var pos:Vector3=v["pos"];pos=fit_fixed_platform(pos,int(v["kind"]));var id=place_vessel(v["kind"],pos)
		ids.append(id)
		if id>=0 and bool(v.get("wall_game_sample",false)):nodes[id]["wall_game_sample"]=true
		if id>=0 and bool(v.get("aerator",false)):build_aerator(id)
		if id>=0 and v.get("soaplike_bubbles",false):nodes[id]["soaplike_bubbles"]=true
		if id>=0 and v.has("foam_film_proxy"):nodes[id]["film_stability"]=clampf(float(v["foam_film_proxy"]),0.,1.)
		if id>=0 and WETTING.valid_surface(str(v.get("wall_wetting",""))):nodes[id]["wall_wetting"]=str(v["wall_wetting"])
		if id>=0 and experiment_integer(v.get("view_pin",-1),0,LAYERS.size()-1):vessel_view_pins[str(id)]=int(v["view_pin"])
		if id>=0 and v.get("water",0.)>0.:
			world.dose(id,"Water",0,float(v["water"])/world.molar_volume("Water"))
	for i in ids.size():
		if ids[i]>=0 and (spec.get("acyl_reference",false) or spec["vessels"][i].get("acyl_reference",false)):world.init_acyl_lesson(ids[i])
	for a in spec.get("setup",[]):
		perform_action(a,ids,false)
	if spec.get("jet_foil",false) and not ids.is_empty():
		var jet_index=int(spec.get("jet_source",0));var source_id:int=ids[jet_index]
		jet_foil=JET_FOIL.new();add_child(jet_foil);jet_foil.setup(world,source_id,nodes[source_id])
	# A declarative hot initial state goes through the existing graph validator.
	# No boiling visual flag, vapor or pressure is fabricated here.
	var thermal_initial=false
	for v in spec["vessels"]:
		thermal_initial=thermal_initial or v.has("initial_temperature")
	if thermal_initial:
		var graph:Dictionary=world.scenario_snapshot()
		for v in graph["vessels"]:
			var local=ids.find(int(v["id"]))
			if local<0 or not spec["vessels"][local].has("initial_temperature"):continue
			var init:Dictionary=spec["vessels"][local];var t=clampf(float(init["initial_temperature"]),5.,120.)
			v["temperature"]=t;v["slabs"]=[clampf(float(init.get("initial_bottom",t)),5.,120.),t,t,t,t,t,t,t]
		var err:String=world.restore_scenario(graph,-1)
		if not err.is_empty():push_warning("Initial thermal graph rejected: "+err)
	for id in ids:
		if id>=0:world.prepare_uniform(id)
	for link in spec.get("links",[]):
		if world.connect_ports(ids[link[0]],link[1],ids[link[2]],link[3]) and link.size()>4 and experiment_integer(link[4],0,LAYERS.size()-1):
			var connected:PackedFloat32Array=world.links();var last=connected.size()-5
			link_view_pins["%d:%d-%d:%d"%[int(connected[last]),int(connected[last+1]),int(connected[last+2]),int(connected[last+3])]]=int(link[4])
	for n in spec.get("notes",[]):
		var data:Dictionary=n.duplicate(true)
		var point:Vector3=data["pos"];point.z=minf(4.1,point.z+1.05) if not data.has("attachment") else point.z;point.y=support_height(point);data["pos"]=point
		var a:Dictionary=data["action"]
		if a.has("target"):a["target"]=ids[int(a["target"])]
		notes.append(data)
	rebuild_notes()
	set_layer(0 if spec.get("acyl_reference",false) else 2 if spec.get("reaction_contact",false) else 5 if spec.get("showcase",false) or spec.get("connected_demo",false) else (7 if spec.get("jet_foil",false) else (5 if index==12 else (4 if index in [7,8,PRESETS.AMBIENT_SHOWCASE] else 0))))
	for a in spec.get("autostart",[]):perform_action(a,ids,false)
	batch_preset=false
	if index==PRESETS.SURFACE_ACTIVITY and not ids.is_empty() and nodes.has(ids[0]) and is_instance_valid(render_room.desk_lamp):
		var lamp=render_room.desk_lamp;lamp.set_power(true);lamp.set_uv_power(true);lamp.set_aim_target(nodes[ids[0]]["root"].global_position+Vector3.UP*.65);lamp.aim=lamp.desired_aim;lamp.set_pose()
	refresh_world(true);refresh_fluorescence()
	if thermal_initial:
		# Start the already-primed pumps and advance the actual solver a few
		# fixed steps so the selectable experiment has live activity on entry.
		for i in ids.size():
			if bool(spec["vessels"][i].get("aerator_start",false)):
				perform_action({"kind":12,"target":ids[i],"film_proxy":bool(spec["vessels"][i].get("film_proxy",false)),"foam_film_proxy":float(spec["vessels"][i].get("foam_film_proxy",.94 if bool(spec["vessels"][i].get("film_proxy",false)) else 0.))},[],true)
			if spec["vessels"][i].has("wall_feed_start"):
				perform_action({"kind":13,"target":ids[i],"material":spec["vessels"][i]["wall_feed_start"],"amount_ml":.28},[],true)
		for i in clampi(int(spec.get("warmup_steps",12)),0,60):
			advance_aerators(.1);advance_wall_feeds(.1);world.step(.1);refresh_world(false)
			for n in nodes.values():n["phase_fx"].tick(.1,false,1.)
	if index==PRESETS.LAYERED_SHOWCASE:paused=true;play_button.icon=ICON.icon("play")
	if not ids.is_empty():choose_vessel(ids[0])
	if index!=0:message(spec["name"]+" • follow the note on the bench")
	reset_view()
	# A narrower field of view on phone still fits the assembled apparatus.
	if ids.size()>=3:zoom=maxf(15.,zoom);update_camera()
	# The portrait entry point should offer a reachable first experiment, not
	# a microscopic full-bench row. The common Overview button still resets
	# to the unzoomed showcase and all stations remain available by pan/zoom.
	var display_size=get_viewport().get_visible_rect().size
	if index in PRESETS.VISIBLE and ids.size()>=3 and display_size.x<display_size.y and nodes.has(ids[0]):
		var first_position:Vector3=nodes[ids[0]]["root"].position
		camera.keep_aspect=Camera3D.KEEP_WIDTH;pivot=Vector3(first_position.x+.7,-.15,1.25);pitch=.62;zoom=7.7;update_camera()
	show_drawer(-1)
	if scenario_ui!=null:scenario_ui.builtin_loaded()
	print("LAB_PRESET ",index," build_ms=",(Time.get_ticks_usec()-started)/1000.)
# Local experiment snapshots use a JSON-safe, versioned scene around the
# exact Rust graph state. All validation happens before the live scene changes.
func experiment_vec(v:Vector3)->Array:
	return [v.x,v.y,v.z]
func experiment_poses()->Array:
	var out:Array=[]
	for id in nodes:
		var root:Node3D=nodes[id]["root"]
		var board=nodes[id]["heater"]
		out.append({"id":int(id),"pos":experiment_vec(root.position),"rot":experiment_vec(root.rotation),"heat_setpoint":float(board.setpoint),"stir_setting":float(board.stir_setting),"acyl_model":bool(nodes[id].get("acyl_model",false)),"wall_wetting":str(nodes[id].get("wall_wetting",WETTING.CLEAN))})
	return out
func experiment_notes()->Array:
	var out:Array=[]
	for n in notes:
		var record={"pos":experiment_vec(n["pos"]),"text":str(n["text"]),"button":str(n.get("button","")),"action":n.get("action",{}).duplicate(true),"done":bool(n.get("done",false))}
		if n.has("attachment"):record["attachment"]=n["attachment"].duplicate(true)
		out.append(record)
	return out
func experiment_jet()->Dictionary:
	if not is_instance_valid(jet_foil) or not nodes.has(jet_foil.source_id):return {}
	var j:Dictionary=world.jet_snapshot()
	return {"id":jet_foil.source_id,"plate":experiment_vec(jet_foil.plate.position),"station":experiment_vec(jet_foil.station_origin),"on":bool(j.get("on",false)),"direction":float(j.get("direction",1.)),"power":float(j.get("power",1.))}
func experiment_view_pins()->Dictionary:
	return {"vessels":vessel_view_pins.duplicate(),"links":link_view_pins.duplicate()}
func experiment_edit_signature()->String:
	return JSON.stringify([experiment_poses(),experiment_notes(),experiment_jet(),false,view_layer,experiment_view_pins(),platform_records()],"",true,true)
func capture_experiment_scene()->Dictionary:
	return {"graph":world.scenario_snapshot(),"poses":experiment_poses(),"notes":experiment_notes(),"jet":experiment_jet(),"story":false,"layer":view_layer,"view_pins":experiment_view_pins(),"platforms":platform_records()}
func empty_experiment_scene()->Dictionary:
	return {"graph":{"time":0.,"vessels":[],"links":[]},"poses":[],"notes":[],"jet":{},"story":false,"layer":0}
func experiment_number(value:Variant,lo:float,hi:float)->bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value)>=lo and float(value)<=hi
func experiment_integer(value:Variant,lo:int,hi:int)->bool:
	return experiment_number(value,lo,hi) and float(value)==floorf(float(value))
func experiment_vector(value:Variant,bound:float)->bool:
	if not value is Array or value.size()!=3:return false
	for c in value:
		if not experiment_number(c,-bound,bound):return false
	return true
func experiment_vector3(value:Array)->Vector3:
	return Vector3(float(value[0]),float(value[1]),float(value[2]))
func experiment_note_valid(n:Variant)->bool:
	if not n is Dictionary or not experiment_vector(n.get("pos"),10.) or not n.get("text") is String or n["text"].length()>180 or not n.get("button") is String or n["button"].length()>28 or not n.get("done") is bool or not n.get("action") is Dictionary:return false
	var a:Dictionary=n["action"];var kind=a.get("kind",0)
	if not experiment_integer(kind,0,14):return false
	if int(kind) in [1,2,3,9,10,11,12,13] and not experiment_integer(a.get("target"),0,1000000):return false
	match int(kind):
		0,4:return true
		1:return a.get("material") is String and not a["material"].is_empty() and a["material"].length()<=128 and experiment_integer(a.get("phase"),0,2) and experiment_number(a.get("amount"),0.,20000.)
		2:return a.get("heat",false) is bool and experiment_number(a.get("temperature",25.),0.,200.) and experiment_number(a.get("stir",0.),0.,1.)
		3:return experiment_integer(a.get("mode",0),0,2)
		8:return a.get("enabled",true) is bool and experiment_number(a.get("temperature",110.),0.,200.)
		9:return a.get("all",false) is bool and (not a.has("component") or experiment_integer(a["component"],0,1))
		11:return true
		12:return a.get("film_proxy",false) is bool
		14:return a.get("preset",-1) in [PRESETS.BUBBLE_SHOWCASE,PRESETS.LAYERED_SHOWCASE,PRESETS.POTASSIUM_SHOWCASE]
		13:return a.get("material") is String and a.get("material") in ["Water","Silicone oil","Glycerol"] and experiment_number(a.get("amount_ml"),0.,10.)
		10:
			var names:Variant=a.get("samples")
			return names is Array and names.size() in [1,2] and names.all(func(s):return s is String and CAT.visual_profile(s)=="surface-skater") and (names.size()==1 or names[0]!=names[1])
	return false
func prepare_experiment_scene(scene:Dictionary)->Dictionary:
	if not scene.get("graph") is Dictionary or not scene.get("poses") is Array or not scene.get("notes") is Array or not scene.get("jet") is Dictionary or not scene.get("story") is bool or not experiment_integer(scene.get("layer"),0,LAYERS.size()-1):return {"error":"Invalid experiment layout"}
	var poses:Array=scene["poses"];var saved_notes:Array=scene["notes"];var jet:Dictionary=scene["jet"]
	var saved_platforms:Variant=scene.get("platforms",[])
	if not saved_platforms is Array or saved_platforms.size()>12:return {"error":"Invalid platforms"}
	var platform_ids={FIXED_PLATFORM:true}
	for p in saved_platforms:
		if not p is Dictionary or not experiment_integer(p.get("id"),0,1000000) or not experiment_vector(p.get("pos"),10.) or not p.get("size") is Array or p["size"].size()!=2 or not experiment_number(p["size"][0],1.,15.) or not experiment_number(p["size"][1],1.,5.) or not experiment_number(p.get("height"),.5,2.):return {"error":"Invalid platform"}
		if platform_ids.has(int(p["id"])):return {"error":"Repeated platform"}
		platform_ids[int(p["id"])]=true
	if poses.size()>12 or saved_notes.size()>64:return {"error":"Experiment is too large"}
	var pose_by_id:Dictionary={}
	for p in poses:
		if not p is Dictionary or not experiment_integer(p.get("id"),0,1000000) or not experiment_vector(p.get("pos"),10.) or not experiment_vector(p.get("rot"),10000.):return {"error":"Invalid vessel transform"}
		if p.has("heat_setpoint") and not experiment_number(p["heat_setpoint"],0.,200.):return {"error":"Invalid heater setpoint"}
		if p.has("stir_setting") and not experiment_number(p["stir_setting"],.05,1.):return {"error":"Invalid stir setting"}
		if p.has("acyl_model") and not p["acyl_model"] is bool:return {"error":"Invalid model flag"}
		if p.has("wall_wetting") and (not p["wall_wetting"] is String or not WETTING.valid_surface(str(p["wall_wetting"]))):return {"error":"Invalid wetting surface"}
		var id=int(p["id"])
		if pose_by_id.has(id):return {"error":"Repeated vessel transform"}
		pose_by_id[id]=p
	for n in saved_notes:
		if not experiment_note_valid(n):return {"error":"Invalid saved note"}
		if n.has("attachment"):
			var a=n["attachment"]
			if not a is Dictionary or not experiment_integer(a.get("platform"),0,1000000) or not platform_ids.has(int(a["platform"])) or not experiment_integer(a.get("face"),0,3) or not experiment_number(a.get("u"),-15.,15.) or not experiment_number(a.get("v"),0.,3.):return {"error":"Invalid sticker attachment"}
	var jet_id=-1
	if not jet.is_empty():
		if not experiment_integer(jet.get("id"),0,1000000) or not experiment_vector(jet.get("plate"),10.) or not jet.get("on") is bool or not experiment_number(jet.get("power"),0.,1.) or jet.get("direction") not in [-1.,1.]:return {"error":"Invalid air-jet apparatus"}
		if jet.has("station") and not experiment_vector(jet["station"],10.):return {"error":"Invalid warm-air station"}
		jet_id=int(jet["id"])
	var candidate=ClassDB.instantiate("SandboxWorld")
	var error:String=candidate.restore_scenario(scene["graph"],jet_id)
	if not error.is_empty():return {"error":error}
	var saved_rows:Array=candidate.snapshots()
	if pose_by_id.size()!=saved_rows.size():return {"error":"Vessel layout does not match the inventory"}
	for d in saved_rows:
		if not pose_by_id.has(int(d["id"])):return {"error":"Missing vessel transform"}
		if pose_by_id[int(d["id"])].get("acyl_model",false) and not candidate.init_acyl_lesson(int(d["id"])):return {"error":"Invalid symbolic model vessel"}
	# Validate optional pins before replacing the live graph. Older scenes omit them.
	var pins:Variant=scene.get("view_pins",{"vessels":{},"links":{}})
	if not pins is Dictionary or not pins.get("vessels") is Dictionary or not pins.get("links") is Dictionary:return {"error":"Invalid view pins"}
	var valid_links:Dictionary={}
	var candidate_links:PackedFloat32Array=candidate.links()
	for i in range(0,candidate_links.size(),5):
		valid_links["%d:%d-%d:%d"%[int(candidate_links[i]),int(candidate_links[i+1]),int(candidate_links[i+2]),int(candidate_links[i+3])]]=true
	for key in pins["vessels"]:
		if not key is String or not key.is_valid_int() or str(int(key))!=key or not pose_by_id.has(int(key)) or not experiment_integer(pins["vessels"][key],0,LAYERS.size()-1):return {"error":"Invalid vessel view pin"}
	for key in pins["links"]:
		if not key is String or not valid_links.has(key) or not experiment_integer(pins["links"][key],0,LAYERS.size()-1):return {"error":"Invalid hose view pin"}
	return {"candidate":candidate,"rows":saved_rows,"poses":pose_by_id,"notes":saved_notes,"jet":jet,"jet_id":jet_id,"pins":pins,"platforms":saved_platforms}
func validate_experiment_scene(scene:Dictionary)->String:
	return str(prepare_experiment_scene(scene).get("error",""))
func restore_experiment_scene(scene:Dictionary)->String:
	var prepared=prepare_experiment_scene(scene)
	if prepared.has("error"):return str(prepared["error"])
	var candidate=prepared["candidate"]
	var saved_rows:Array=prepared["rows"]
	var pose_by_id:Dictionary=prepared["poses"]
	var saved_notes:Array=prepared["notes"]
	var jet:Dictionary=prepared["jet"]
	var jet_id:int=prepared["jet_id"]
	var pins:Dictionary=prepared["pins"]
	# Only now replace the live graph. No replay of user actions or dose caps.
	batch_preset=true;clear_lab();world=candidate;LabShell.sandbox_world=world
	vessel_view_pins.merge(pins["vessels"]);link_view_pins.merge(pins["links"])
	active_preset=0;LabShell.sandbox_preset=0
	if is_instance_valid(visual_variant_button):visual_variant_button.hide()
	for p in prepared["platforms"]:make_platform(experiment_vector3(p["pos"]),Vector2(p["size"][0],p["size"][1]),float(p["height"]),int(p["id"]))
	for d in saved_rows:
		var id=int(d["id"]);var p:Dictionary=pose_by_id[id]
		build_vessel(id,int(d["kind"]),fit_fixed_platform(experiment_vector3(p["pos"]),int(d["kind"])))
		nodes[id]["wall_wetting"]=str(p.get("wall_wetting",WETTING.CLEAN))
		nodes[id]["root"].rotation=experiment_vector3(p["rot"])
		var board=nodes[id]["heater"];board.setpoint=clampf(float(p.get("heat_setpoint",d["target"])),0.,200.);world.restore_source_setting(id,board.setpoint);board.stir_setting=clampf(float(p.get("stir_setting",maxf(.05,float(d["stir"])))),.05,1.)
	if jet_id>=0:
		jet_foil=JET_FOIL.new();add_child(jet_foil);jet_foil.setup(world,jet_id,nodes[jet_id])
		if jet.has("station"):
			jet_foil.station_origin=experiment_vector3(jet["station"]);jet_foil.source.position=jet_foil.station_origin+Vector3(-3.1,0.,0.)
		jet_foil.plate.position=experiment_vector3(jet["plate"]);jet_foil.sync_geometry(world);world.jet_pump(jet["on"],jet["direction"],jet["power"])
	for n in saved_notes:
		var restored:Dictionary=n.duplicate(true);restored["pos"]=experiment_vector3(n["pos"]);restored["running"]=false
		if restored.has("attachment") and not platforms.has(int(restored["attachment"].get("platform",-1))):restored["attachment"]["platform"]=FIXED_PLATFORM
		# Legacy illustration notes remain readable but their retired action is inert.
		if int(restored["action"].get("kind",0))==4:restored["action"]={};restored["button"]="";restored["done"]=false
		if int(restored["action"].get("kind",0)) in [9,10]:restored["done"]=false
		notes.append(restored)
	rebuild_notes();batch_preset=false;refresh_world(true);set_layer(int(scene["layer"]));reset_view();show_drawer(-1)
	if not saved_rows.is_empty():choose_vessel(int(saved_rows[0]["id"]))
	return ""

func show_optical_variant(index:int):
	if index not in [PRESETS.BUBBLE_SHOWCASE,PRESETS.LAYERED_SHOWCASE,PRESETS.POTASSIUM_SHOWCASE]:return
	if scenario_ui!=null:scenario_ui.request_switch(func():load_preset(index))
	else:load_preset(index)
func perform_action(a:Dictionary,ids:Array=[],animate=true)->bool:
	if int(a.get("kind",0))==14:
		var index=int(a.get("preset",-1))
		if not animate or index not in [PRESETS.BUBBLE_SHOWCASE,PRESETS.LAYERED_SHOWCASE,PRESETS.POTASSIUM_SHOWCASE]:return false
		show_optical_variant.call_deferred(index);return true
	if int(a.get("kind",0))==8 and is_instance_valid(jet_foil):
		var on=bool(a.get("enabled",true));world.equipment(jet_foil.source_id,on,float(a.get("temperature",110.)),0.,false);world.jet_pump(on,1.,1.);jet_foil.refresh(world,view_layer);print("LAB_JET_NOTE ",on);return true
	var target=int(a.get("target",-1))
	if not ids.is_empty():
		if target<0 or target>=ids.size():return false
		target=ids[target]
	if not nodes.has(target):message("Choose an existing vessel");return false
	match int(a.get("kind",0)):
		13:
			if not animate:return false
			var material=str(a.get("material",""))
			if material not in ["Water","Silicone oil","Glycerol"]:return false
			var n:Dictionary=nodes[target];n["wall_feed_material"]=material;n["wall_feed_remaining"]=clampf(float(a.get("amount_ml",1.6)),0.,10.)
			message("Liquid inlet started.");return true
		12:
			if not animate:return false
			var n:Dictionary=nodes[target]
			if n["kind"] in [4,5] or float(row_for(target).get("liquid_ml",0.))<1.:return false
			build_aerator(target);n["aerator_id"]=target;n["aerator_remaining"]=14.
			n["film_stability"]=clampf(float(a.get("foam_film_proxy",.94 if bool(a.get("film_proxy",false)) else 0.)),0.,1.)
			message("Air pump started.");refresh_world(true);return true
		11:
			if not animate or not bool(nodes[target].get("wall_game_sample",false)) or not world.has_method("start_wall_game_demo"):return false
			if not world.start_wall_game_demo(target):message("Game stress requires open, isolated water-only showcase.");return false
			wall_game_visible=true;set_layer(5);message("Fictional game openings; no material failure or chemical damage model.");refresh_wall_game(0.);return true
		10:
			if not animate:return false
			var all_started=true
			for sample in a.get("samples",[]):all_started=start_surface_activity(target,str(sample)) and all_started
			return all_started
		9:
			var ok:bool=false
			if a.has("component"):ok=world.dose_acyl_lesson(target,int(a["component"]))
			elif bool(a.get("all",false)):
				for d in world.snapshots():
					if d.get("acyl_model",false):ok=world.start_acyl_lesson(int(d["id"])) or ok
			else:ok=world.start_acyl_lesson(target)
			refresh_world(true);return ok
		1:
			if animate:
				var before=flow_jobs.size();var ok=start_dose(target,a["material"],int(a["phase"]),float(a["amount"]))
				if ok and a.get("single_delivery",false) and flow_jobs.size()>before:flow_jobs[-1]["single_delivery"]=true
				return ok
			return world.dose(target,a["material"],int(a["phase"]),float(a["amount"]))>0.
		2:
			var d=row_for(target)
			var ok:bool=world.equipment(target,a.get("heat",false),a.get("temperature",25.),a.get("stir",0.),d.get("react",true))
			if animate and ok and active_preset==PRESETS.LAYERED_SHOWCASE and float(a.get("stir",0.))>0.:paused=false;play_button.icon=ICON.icon("pause")
			refresh_world(true);message("Equipment updated");return ok
		3:
			var ok:bool=world.closure(target,int(a.get("mode",0)))
			refresh_world(true);message("Atmosphere updated");return ok
	return false
func build_note_dialog():
	note_dialog=ConfirmationDialog.new();note_dialog.title="Edit notebook sticker";note_dialog.ok_button_text="Save";note_dialog.dialog_hide_on_ok=false;add_child(note_dialog)
	var content=VBoxContainer.new();content.custom_minimum_size=Vector2(285,0);content.add_theme_constant_override("separation",4);note_dialog.add_child(content)
	note_text=TextEdit.new();note_text.custom_minimum_size.y=65;note_text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY;content.add_child(note_text)
	var live=HBoxContainer.new();content.add_child(live)
	note_bind_vessel=option(live,[]);note_bind_vessel.tooltip_text="Vessel number in the scene"
	note_bind_field=option(live,NOTE_BINDINGS.OPTIONS);note_bind_field.tooltip_text="Insert a read-only live value; edit :1 for 0–3 decimals"
	var insert=button(live,"+ Live",insert_note_binding);insert.size_flags_horizontal=Control.SIZE_SHRINK_END
	note_bind_material=option(content,world_material_names());note_bind_material.hide()
	note_bind_field.item_selected.connect(func(i):note_bind_material.visible=i in [8,9])
	note_button_text=LineEdit.new();note_button_text.placeholder_text="Action button label (optional)";note_button_text.max_length=28;content.add_child(note_button_text)
	label(content,"ACTION",10,Color("92d3da"))
	note_kind=option(content,["No action","Add substance","Set heat / stir","Atmosphere"])
	note_kind.add_item("Warm air source",8)
	note_controls=VBoxContainer.new();note_controls.add_theme_constant_override("separation",4);content.add_child(note_controls)
	note_target_label=label(note_controls,"Target vessel",11,Color("a9c6d5"));note_target=option(note_controls,[])
	note_material=option(note_controls,world_material_names())
	note_dose_row=HBoxContainer.new();note_controls.add_child(note_dose_row)
	note_phase=option(note_dose_row,["Liquid","Solid","Gas"])
	note_amount=spin(note_dose_row,0.,20000.,.0001,1.)
	note_units=option(note_dose_row,["mmol","mL","g","mol"])
	note_material.item_selected.connect(func(_i):update_note_dose_units())
	note_phase.item_selected.connect(func(_i):update_note_dose_units())
	note_equipment_row=VBoxContainer.new();note_controls.add_child(note_equipment_row)
	var thermal_row=HBoxContainer.new();note_equipment_row.add_child(thermal_row)
	note_heat=CheckButton.new();note_heat.text="Heat / cool";thermal_row.add_child(note_heat);note_temperature=spin(thermal_row,0.,200.,.1,25.);note_temperature.suffix=" C"
	var stir_row=HBoxContainer.new();note_equipment_row.add_child(stir_row)
	note_stir=CheckButton.new();note_stir.text="Stir";stir_row.add_child(note_stir);note_stir_power=spin(stir_row,.05,1.,.05,.6);note_stir_power.tooltip_text="Stir fraction, 0 to 1"
	note_heat.toggled.connect(func(on):note_temperature.editable=on)
	note_stir.toggled.connect(func(on):note_stir_power.editable=on)
	note_air=option(note_controls,["Open to room air","Seal current contents","Evacuate and seal"])
	note_jet=CheckButton.new();note_jet.text="Warm air enabled";note_controls.add_child(note_jet)
	note_error=label(content,"",11,Color("ef9999"));note_error.hide()
	note_kind.item_selected.connect(func(_i):update_note_options())
	var row=HBoxContainer.new();content.add_child(row)
	button(row,"Move",func():note_dialog.hide();set_tool(0);note_placement=note_edit;tool_cancel.show();show_drawer(-1);message("Tap a new note position"))
	button(row,"Delete",func():
		if note_edit>=0 and note_edit<notes.size():notes.remove_at(note_edit);rebuild_notes()
		note_dialog.hide())
	note_dialog.confirmed.connect(save_note)
func world_material_names()->Array:
	var names:Array=CAT.names()
	for cat in CATEGORY.values():
		for n in cat:
			if not names.has(n):names.append(n)
	names.sort()
	return names
func update_note_dose_units():
	if is_instance_valid(note_units) and note_material.selected>=0:update_dose_unit_options(note_units,note_material.get_item_text(note_material.selected),note_phase.selected)
func update_note_options():
	var kind=note_kind.get_selected_id()
	note_controls.visible=kind in [1,2,3,8]
	note_target_label.visible=kind in [1,2,3];note_target.visible=kind in [1,2,3]
	note_dose_row.visible=kind==1;note_material.visible=kind==1
	note_equipment_row.visible=kind==2;note_air.visible=kind==3;note_jet.visible=kind==8
	note_temperature.editable=note_heat.button_pressed;note_stir_power.editable=note_stir.button_pressed
	note_error.hide();update_note_dose_units()
func edit_note(idx:int):
	if idx<0 or idx>=notes.size():return
	note_edit=idx
	var n:Dictionary=notes[idx];var a:Dictionary=n["action"]
	note_text.text=n["text"];note_button_text.text=n["button"]
	note_bind_vessel.clear()
	for d in rows:
		note_bind_vessel.add_item(str(d["title"]),int(d["id"]))
		if int(d["id"])==selected:note_bind_vessel.select(note_bind_vessel.item_count-1)
	note_bind_field.select(0);note_bind_material.hide()
	note_kind.set_item_disabled(4,not is_instance_valid(jet_foil))
	for i in note_kind.item_count:
		if note_kind.get_item_id(i)==int(a.get("kind",0)):note_kind.select(i);break
	note_target.clear()
	for d in rows:
		note_target.add_item(d["title"],int(d["id"]))
		if int(d["id"])==int(a.get("target",selected)):note_target.select(note_target.item_count-1)
	var wanted=str(a.get("material",selected_material))
	for i in note_material.item_count:
		if note_material.get_item_text(i)==wanted:note_material.select(i);break
	note_amount.value=float(a.get("amount",amount.value));note_phase.select(int(a.get("phase",phase.selected)));note_units.select(0 if a.has("amount") else unit.selected)
	var d=row_for(note_target.get_selected_id()) if note_target.selected>=0 else {}
	note_heat.set_pressed_no_signal(bool(a.get("heat",d.get("heat",false))))
	note_temperature.value=float(a.get("temperature",d.get("source_target",25.)))
	var stir=float(a.get("stir",d.get("stir",0.)));note_stir.set_pressed_no_signal(stir>0.);note_stir_power.value=maxf(.05,stir if stir>0. else .6)
	note_air.select(int(a.get("mode",0)));note_jet.set_pressed_no_signal(bool(a.get("enabled",true)))
	update_note_options();note_dialog.popup_centered(Vector2i(320,365))
func insert_note_binding()->void:
	var display_id=note_bind_vessel.get_selected_id()+1 if note_bind_vessel.selected>=0 else 0
	var material=note_bind_material.get_item_text(note_bind_material.selected) if note_bind_material.selected>=0 else ""
	var token=NOTE_BINDINGS.insertion(display_id,note_bind_field.selected,material)
	if token.is_empty():note_validation_error("Choose a live value and vessel");return
	if note_text.text.length()+token.length()>NOTE_BINDINGS.MAX_CHARS:note_validation_error("Sticker text is limited to 180 characters");return
	note_text.insert_text_at_caret(token);note_text.grab_focus();note_error.hide()
func default_note_caption(a:Dictionary)->String:
	match int(a.get("kind",0)):
		1:return ("Add "+str(a.get("material","substance"))).left(28)
		2:return "Apply heat / stir"
		3:return ["Admit air","Seal","Evacuate"][clampi(int(a.get("mode",0)),0,2)]
		8:return "Warm air on" if a.get("enabled",true) else "Warm air off"
	return ""
func note_validation_error(t:String):
	note_error.text=t;note_error.show()
func save_note():
	if note_edit<0 or note_edit>=notes.size():return
	var kind=note_kind.get_selected_id();var a:Dictionary={}
	if kind in [1,2,3]:
		if note_target.selected<0 or not nodes.has(note_target.get_selected_id()):note_validation_error("Choose a vessel for the action");return
		a={"kind":kind,"target":note_target.get_selected_id()}
		match kind:
			1:
				if note_material.selected<0:note_validation_error("Choose a substance");return
				a["material"]=note_material.get_item_text(note_material.selected);a["phase"]=note_phase.selected;a["amount"]=note_amount.value
				var factor=dose_factor(a["material"],int(a["phase"]),note_units.selected)
				if factor<=0.:note_validation_error("This unit requires a registered mass or liquid volume");return
				a["amount"]=note_amount.value*factor
				if not experiment_number(a["amount"],.000001,20000.):note_validation_error("Amount must fit the supported mmol range");return
			2:
				a["heat"]=note_heat.button_pressed;a["temperature"]=note_temperature.value;a["stir"]=note_stir_power.value if note_stir.button_pressed else 0.
				if a["temperature"]==0.:a["heat"]=false
			3:a["mode"]=note_air.selected
	elif kind==8:
		if not is_instance_valid(jet_foil):note_validation_error("Warm air source is not available");return
		a={"kind":8,"enabled":note_jet.button_pressed,"temperature":float(notes[note_edit].get("action",{}).get("temperature",200.))}

	var caption=note_button_text.text.strip_edges()
	var previous:Dictionary=notes[note_edit].get("action",{})
	if caption.is_empty() or caption==default_note_caption(previous):caption=default_note_caption(a)
	var n:Dictionary=notes[note_edit];n["text"]=note_text.text.strip_edges().left(180);n["button"]=caption.left(28) if not a.is_empty() else "";n["action"]=a;n["done"]=false
	note_dialog.hide();rebuild_notes()
func rebuild_notes():
	for v in note_visuals:
		if is_instance_valid(v):v.queue_free()
	for v in note_viewports:
		if is_instance_valid(v):v.queue_free()
	note_cards.clear();note_visuals.clear();note_viewports.clear();note_edits.clear();note_actions.clear();note_templates.clear();note_live_labels.clear()
	if sticky_layer==null:return
	for i in notes.size():
		var n:Dictionary=notes[i]
		var sub=SubViewport.new();sub.transparent_bg=true;sub.size=Vector2i(220,140);sub.render_target_update_mode=SubViewport.UPDATE_ONCE;add_child(sub)
		var paper=BENCH_PAPER.new();paper.size=Vector2(236,140);sub.add_child(paper)
		var c=PanelContainer.new();c.custom_minimum_size=Vector2(236,0);sub.add_child(c)
		var style=StyleBoxFlat.new();style.bg_color=Color.TRANSPARENT;style.content_margin_left=22.;style.content_margin_right=13.;style.content_margin_top=20.;style.content_margin_bottom=13.
		c.add_theme_stylebox_override("panel",style)
		var col=VBoxContainer.new();c.add_child(col)
		var row=HBoxContainer.new();col.add_child(row)
		var title=label(row,"Note "+str(i+1),13,Color("605a48"));title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.add_theme_font_override("font",BENCH_PAPER.handwriting())
		var edit=button(row,"...",edit_note.bind(i));edit.size_flags_horizontal=0;edit.custom_minimum_size=Vector2(30,25);paper_button(edit,14)
		var template=NOTE_BINDINGS.compile(str(n["text"]))
		var t=NOTE_INK.new();col.add_child(t);t.setup()
		t.set_parts(NOTE_BINDINGS.render_parts(template,NOTE_BINDINGS.index_rows(rows),world.time(),world.molar_volume("Water")),Time.get_ticks_msec())
		note_templates.append(template);note_live_labels.append(t)
		var action:Button=null
		if not n["action"].is_empty():
			action=button(col,"Done" if n["done"] else ("Adding..." if n.get("running",false) else (n["button"] if not n["button"].is_empty() else "Run action")),run_note.bind(i))
			action.disabled=bool(n["done"] or n.get("running",false));action.custom_minimum_size.y=34.;paper_button(action,18)
		var sprite=Sprite3D.new();sprite.texture=sub.get_texture();sprite.pixel_size=.011; sprite.billboard=BaseMaterial3D.BILLBOARD_DISABLED;sprite.rotation.x=-PI*.5;sprite.alpha_cut=SpriteBase3D.ALPHA_CUT_DISCARD
		if PT_ATLAS.active():
			# Physical paper is matte, not an unshaded luminous quad. It still
			# receives desk light and appears in genuine reflections.
			sprite.shaded=true
			var paper_mat=StandardMaterial3D.new();paper_mat.albedo_texture=sub.get_texture();paper_mat.albedo_color=Color(.94,.93,.91);paper_mat.roughness=1.;paper_mat.metallic=0.;paper_mat.metallic_specular=.18;paper_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR;paper_mat.alpha_scissor_threshold=.45;paper_mat.cull_mode=BaseMaterial3D.CULL_DISABLED;sprite.material_override=paper_mat
		add_child(sprite)
		note_cards.append(c);note_visuals.append(sprite);note_viewports.append(sub);note_edits.append(edit);note_actions.append(action)
		refresh_note_layout.call_deferred(i)
	position_notes()
func refresh_note_bindings(force:bool=false)->void:
	if note_templates.is_empty() or world==null:return
	var now=Time.get_ticks_msec()
	var sample=force or now-note_live_tick>=250
	var fade=now-note_ink_tick>=120
	if not sample and not fade:return
	if fade:note_ink_tick=now
	var indexed:Dictionary={};var time=0.;var water=0.
	if sample:
		note_live_tick=now;indexed=NOTE_BINDINGS.index_rows(rows);time=float(world.time());water=float(world.molar_volume("Water"))
	for i in mini(note_templates.size(),note_live_labels.size()):
		var t=note_live_labels[i]
		if not is_instance_valid(t):continue
		var changed=false
		if sample and note_templates[i].any(func(part):return part is Dictionary):
			changed=t.set_parts(NOTE_BINDINGS.render_parts(note_templates[i],indexed,time,water),now)
		if changed:refresh_note_layout.call_deferred(i)
		elif fade and t.fade(now):
			note_viewports[i].render_target_update_mode=SubViewport.UPDATE_ONCE
			var sprite:Sprite3D=note_visuals[i];sprite.set_meta("rt_revision",int(sprite.get_meta("rt_revision",0))+1)
func paper_button(b:Button,font_size:int):
	b.add_theme_font_override("font",BENCH_PAPER.handwriting())
	b.add_theme_font_size_override("font_size",font_size)
	b.add_theme_color_override("font_color",Color("31536a"))
	b.add_theme_color_override("font_hover_color",Color("132d43"))
	b.add_theme_color_override("font_pressed_color",Color("31536a"))
	b.add_theme_color_override("font_disabled_color",Color("85816e"))
	for state in ["normal","hover","pressed","disabled","focus"]:
		var ink=StyleBoxFlat.new();ink.bg_color=Color(.44,.67,.67,.10) if state=="normal" else Color(.44,.67,.67,.20)
		ink.border_color=Color(.24,.38,.48,.58);ink.border_width_bottom=1
		if state=="disabled":ink.bg_color=Color.TRANSPARENT;ink.border_color=Color.TRANSPARENT
		b.add_theme_stylebox_override(state,ink)
func refresh_note_layout(idx:int):
	if idx<0 or idx>=note_cards.size():return
	var c:Control=note_cards[idx];var sub:SubViewport=note_viewports[idx]
	if not is_instance_valid(c) or not is_instance_valid(sub):return
	var h=maxi(85,int(ceil(c.get_combined_minimum_size().y)))
	if sub.size!=Vector2i(236,h):
		sub.size=Vector2i(236,h);c.size=Vector2(236,h);var paper:Control=sub.get_child(0);paper.size=Vector2(236,h)
	sub.render_target_update_mode=SubViewport.UPDATE_ONCE
	var sprite:Sprite3D=note_visuals[idx];sprite.set_meta("rt_revision",int(sprite.get_meta("rt_revision",0))+1)
	position_notes()
func position_notes():
	for i in mini(notes.size(),note_visuals.size()):
		var sprite:Sprite3D=note_visuals[i]
		if not is_instance_valid(sprite):continue
		var p:Vector3=notes[i]["pos"]
		var half_h=float(note_viewports[i].size.y)*sprite.pixel_size*.5
		p.z=clampf(p.z,-5.+half_h,5.-half_h)
		var attachment:Dictionary=notes[i].get("attachment",{})
		if platforms.has(int(attachment.get("platform",-1))):
			var plate=platforms[int(attachment["platform"])]
			var pose=plate.note_pose(attachment,Vector2(note_viewports[i].size)*sprite.pixel_size*.5)
			if sprite.position!=pose["position"]:sprite.position=pose["position"]
			if sprite.rotation!=pose["rotation"]:sprite.rotation=pose["rotation"]
			var scale=Vector3.ONE*float(pose["scale"])
			if sprite.scale!=scale:sprite.scale=scale
			notes[i]["pos"]=sprite.position
		else:
			p.y=support_height(p);notes[i]["pos"]=p;p.y+=.012
			if sprite.rotation!=Vector3(-PI*.5,0.,0.):sprite.rotation=Vector3(-PI*.5,0.,0.)
			if sprite.scale!=Vector3.ONE:sprite.scale=Vector3.ONE
			if sprite.position!=p:sprite.position=p
		var note_visible=not LabShell.compact_layout or mobile_drawer<0
		if sprite.visible!=note_visible:sprite.visible=note_visible
func note_hit(screen:Vector2)->Vector2i:
	if camera==null:return Vector2i(-1,-1)
	var origin=camera.project_ray_origin(screen);var ray=camera.project_ray_normal(screen)
	var best=INF;var result=Vector2i(-1,-1)
	for i in note_visuals.size():
		var sprite:Sprite3D=note_visuals[i]
		if not is_instance_valid(sprite) or not sprite.visible:continue
		var bx=sprite.global_basis.x.normalized();var by=sprite.global_basis.y.normalized();var normal=sprite.global_basis.z.normalized()
		var center=sprite.global_position;var denom=normal.dot(ray)
		if absf(denom)<.00001:continue
		var dist=normal.dot(center-origin)/denom
		if dist<=0. or dist>=best:continue
		var rel=origin+ray*dist-center
		var size=Vector2(note_viewports[i].size);var pt=Vector2(rel.dot(bx),-rel.dot(by))/(sprite.pixel_size*sprite.scale.x)+size*.5
		if not Rect2(Vector2.ZERO,size).has_point(pt):continue
		var region=0
		if note_edits[i].get_global_rect().has_point(pt):region=1
		elif is_instance_valid(note_actions[i]) and note_actions[i].get_global_rect().has_point(pt):region=2
		best=dist;result=Vector2i(i,region)
	if result.x>=0:
		var nearer=physical_ray_pick(screen)
		if not nearer.is_empty() and float(nearer["distance"])<best:return Vector2i(-1,-1)
	return result
func move_note(pos:Vector2):
	if note_drag<0 or note_drag>=notes.size():return
	var side=sticker_side(pos)
	if not side.is_empty():
		notes[note_drag]["attachment"]=side;position_notes();return
	notes[note_drag].erase("attachment")
	var p=object_drag_point(pos)
	p.x=clampf(p.x,-7.5,7.5);p.z=clampf(p.z,-4.7,4.7);p.y=support_height(p)
	notes[note_drag]["pos"]=p;position_notes()
func run_note(idx:int):
	if idx<0 or idx>=notes.size() or notes[idx]["done"]:return
	if notes[idx].get("running",false):return
	if int(notes[idx]["action"].get("kind",0))==14:
		perform_action(notes[idx]["action"]);return
	var before=flow_jobs.size()
	if perform_action(notes[idx]["action"]):
		if flow_jobs.size()>before:
			flow_jobs[-1]["note"]=idx;notes[idx]["running"]=true
		else:notes[idx]["done"]=true
		rebuild_notes()
func start_dose(id:int,name:String,p:int,q:float)->bool:
	if not nodes.has(id) or q<=0. or not is_finite(q):return false
	if CAT.visual_profile(name)=="surface-skater":return start_surface_activity(id,name,q) if p==1 else false
	var visual:MeshInstance3D=null
	if p!=2:
		visual=make_dose_visual(name,p,.075)
	var job={"target":id,"name":name,"phase":p,"requested":q,"accepted":0.,"time":0.,"visual":visual,"source":-1,"sealed":false}
	flow_jobs.append(job);register_flow_visual(job)
	message("Adding "+name+"…")
	return true
# One virtual sample, routed through the common registered formal ledger where applicable.
func start_surface_activity(id:int,name:String,requested=1.)->bool:
	if not nodes.has(id) or CAT.visual_profile(name)!="surface-skater":return false
	var n:Dictionary=nodes[id];var d=row_for(id)
	if n["kind"] in [4,5] or d.get("acyl_model",false):return false
	var water=false
	for i in d.get("keys",[]).size():
		if d["keys"][i]=="Water" and int(d["phases"][i])==0 and float(d["amounts"][i])>0.:water=true
	if not water:message("The virtual surface animation requires a water surface.");return false
	var density=COMPOSITION.density_reference(d);var solid=COMPOSITION.solid_density(name)
	if density<=0. or solid<=0. or solid>=density:return false
	var ratio=solid/density
	if not n.has("surface_activity"):n["surface_activity"]={}
	var group:Dictionary=n["surface_activity"]
	if not group.has(name):
		if group.size()>=2:return false
		var fx=SURFACE_ACTIVITY_FX.new();n["root"].add_child(fx);fx.build(n["profile"]);group[name]=fx
	var fx=group[name]
	var style=str(CAT.registry_info(name).get("visual_style","lively"))
	if fx.active:return false
	var formal=CAT.registry_interactions(name).any(func(rule):return rule.get("model_kind","")=="formal-stoichiometry")
	var accepted=0.;var confirmed=false
	if formal:
		var before=float(d.get("formal_released",{}).get("Hydrogen",0.))
		if not is_finite(requested) or requested<=0.:return false
		accepted=float(world.dose(id,name,1,minf(requested,1.)))
		if accepted<=0.:
			message("Formal water interaction unavailable for this vessel or mixture.")
			if is_instance_valid(dose_feedback):dose_feedback.text="No amount accepted for this vessel."
			return false
		refresh_world(false)
		confirmed=float(row_for(id).get("formal_released",{}).get("Hydrogen",0.))>before
		if is_instance_valid(dose_feedback):dose_feedback.text="Virtual sample accepted %.6f / %.6f mmol"%[accepted,requested]
	if not fx.start(float(n["level"]),ratio,name,style,group.keys().find(name),confirmed,pow(maxf(.01,accepted),1./3.) if formal else 1.):return false
	if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	message("Formal products recorded; animation is illustrative." if formal else "Surface activity illustration started.");return true
func start_pour(from:int,to:int,ml:float,sealed:bool):
	if sealed and not world.liquid_connected(from,to):message("Connect an open liquid tube first");return
	var limit:float=world.transfer_limit(from,to,sealed)
	var q=minf(ml,limit)
	if q<=0.:message("No transfer available — check capacity or connection");return
	var visual:MeshInstance3D=null
	if not sealed:visual=make_dose_visual("Water",0,.095)
	var job={"target":to,"name":"liquid","phase":0,"requested":q,"accepted":0.,"time":0.,"visual":visual,"source":from,"sealed":sealed}
	flow_jobs.append(job);register_flow_visual(job)
	message("Transferring liquid…")
# Accepted batches remain on the fixed solver clock. A separate bounded
# render playback follows completed model intervals, without predicting a
# delivery or altering its amount. It can finish after the job is booked.
func make_dose_visual(name:String,p:int,radius:float)->MeshInstance3D:
	var m:StandardMaterial3D
	var node:MeshInstance3D
	if p==0:
		m=mat(Color(.91,.97,.99,.20),.045)
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.set_meta("rt_crystal_ior",float(OPTICAL.pure_reference({"keys":[name],"phases":[0],"amounts":[1.]}).get("ior",1.333)))
		node=sphere(self,radius,Vector3.ZERO,m)
	else:
		var shape=SOLID_RENDER.kind_for(name)
		m=mat(SOLID_RENDER.solid_color(name),.40);m.set_meta("rt_solid_surface",shape)
		node=add_mesh(self,SOLID_RENDER.mesh_for(shape,OS.has_feature("web")),Vector3.ZERO,m);node.scale=Vector3.ONE*radius*2.
	node.hide();node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
func register_flow_visual(job:Dictionary):
	var v:MeshInstance3D=job.get("visual")
	if not is_instance_valid(v):return
	if flow_visuals.size()>=16:v.queue_free();job["visual"]=null;return
	# Four previous representative parcels maximum, one for single delivery.
	# Accepted amounts are apportioned into the same clock windows as the
	# existing twelve inventory deliveries, without extra solver calls.
	job["visual_time"]=0.;job["visual_cycle"]=0;job["accepted_cycles"]=[0.,0.,0.,0.]
	job["wet_cycles"]=[false,false,false,false]
	job["solver_finished"]=false;job["visual_base_scale"]=v.scale
	flow_visuals.append(job)
func record_flow_visual(job:Dictionary,prior:float,desired:float,accepted:float,one:bool,wet:bool):
	if not job.has("accepted_cycles") or accepted<=0.:return
	var amounts:Array=job["accepted_cycles"];var wet_cycles:Array=job["wet_cycles"]
	if one:
		amounts[0]+=accepted;wet_cycles[0]=wet;return
	var span=maxf(.000001,desired-prior)
	for k in 4:
		var overlap=maxf(0.,minf(desired,float(k+1)/4.)-maxf(prior,float(k)/4.))
		if overlap<=0.:continue
		# Snapshot wetness is captured before booking, not a fictional surface
		# generated by a first dose into a previously empty vessel.
		if amounts[k]<=0.:wet_cycles[k]=wet
		amounts[k]+=accepted*overlap/span
func flow_impact(job:Dictionary,cycle:int,position:Vector2):
	var id=int(job["target"])
	if not nodes.has(id) or cycle<0 or cycle>=4:return
	var n:Dictionary=nodes[id]
	if n["kind"] in [4,5] or not bool(job["wet_cycles"][cycle]) or float(job["accepted_cycles"][cycle])<=0.:return
	if float(n["drawn_fill"])<=0.:return
	var amount=float(job["accepted_cycles"][cycle]);var requested=maxf(.000001,float(job["requested"]))
	var p=int(job["phase"]);var count=1 if bool(job.get("single_delivery",false)) else 4
	var ml=amount if int(job["source"])>=0 else amount*(COMPOSITION.reference_solid_ml(str(job["name"])) if p==1 else float(world.molar_volume(str(job["name"]))))
	var actual_strength=clampf(pow(maxf(.000001,ml)/maxf(.001,float(row_for(id).get("capacity",350.)))*90.,.33),.045,1.)
	var intensity=clampf(sqrt(amount*count/requested),.08,1.)*actual_strength*(1. if p==1 else .62)
	n["phase_fx"].dose_impact(position,intensity,p==1)
func update_flow_visuals(delta:float):
	for i in range(flow_visuals.size()-1,-1,-1):
		var job:Dictionary=flow_visuals[i];var v:MeshInstance3D=job.get("visual");var id=int(job["target"]);var source=int(job["source"])
		if not is_instance_valid(v) or not nodes.has(id) or (source>=0 and not nodes.has(source)):
			if is_instance_valid(v):v.queue_free()
			flow_visuals.remove_at(i);continue
		var old=float(job["visual_time"])
		var now=minf(float(job["time"]),old+maxf(0.,delta)/.85) if not paused else old
		job["visual_time"]=now
		var cycles=1 if bool(job.get("single_delivery",false)) and source<0 else 4
		var n:Dictionary=nodes[id];var target:Node3D=n["root"]
		var fx=n["phase_fx"]
		var finish_cycle=mini(cycles,floori(now*cycles+.000001))
		while int(job["visual_cycle"])<finish_cycle:
			flow_impact(job,int(job["visual_cycle"]),Vector2.ZERO)
			job["visual_cycle"]=int(job["visual_cycle"])+1
		if now>=1.-.000001 and bool(job["solver_finished"]):
			v.queue_free();flow_visuals.remove_at(i);continue
		# Freefall acceleration and a mild arc for the vessel-to-vessel path.
		# The current modeled liquid/foam plane is the contact height.
		var t=clampf(now*cycles-float(finish_cycle),0.,1.)
		var y=maxf(float(n["profile"][0].x)+.065,fx.surface_height(0.)) if float(n["drawn_fill"])>0. else float(n["profile"][0].x)+.065
		if fx.foam_fx!=null and fx.foam_fx.coverage>.94:y=maxf(y,fx.foam_fx.top)
		var end=target.to_global(Vector3(0.,y+.035,0.))
		var start=target.to_global(Vector3(0.,float(n["height"])+.38,0.))
		if source>=0:
			start=nodes[source]["root"].to_global(Vector3(0.,float(nodes[source]["height"])+.35,0.))
			v.global_position=start.lerp(end,t)+Vector3.UP*(.30*4.*t*(1.-t))
		else:v.global_position=start.lerp(end,t*t)
		var base:Vector3=job["visual_base_scale"]
		if int(job["phase"])==0:
			var stretch=lerpf(1.,1.5,t);v.scale=base*Vector3(1./sqrt(stretch),stretch,1./sqrt(stretch))
		else:v.scale=base;v.rotation=Vector3(.8*t,1.3*t,.55*t)
		v.visible=(now>0. or paused and v.visible) and now<1.

func advance_flow(delta:float):
	for i in range(flow_jobs.size()-1,-1,-1):
		var j:Dictionary=flow_jobs[i];var id=int(j["target"]);var source=int(j["source"])
		if not nodes.has(id) or (source>=0 and not nodes.has(source)):
			j["solver_finished"]=true
			flow_jobs.remove_at(i);continue
		var old=float(j["time"]);var now=minf(1.,old+delta/.85)
		j["time"]=now
		var delivered=float(j.get("delivered",0.))
		var one=bool(j.get("single_delivery",false)) and source<0
		var desired=(1. if now>=1. else 0.) if one else floorf(now*12.)/12.
		if desired>delivered:
			var q=float(j["requested"])*(desired-delivered)
			var dt_model=maxf((desired-delivered)*.85*rate,.001)
			var accepted=0.
			var wet=float(nodes[id].get("drawn_fill",0.))>0.
			if source>=0:
				var result:Dictionary=world.pour_with_flux(source,id,q,j["sealed"],dt_model);accepted=float(result["accepted"]);j["flux"]=result["flux"]
			else:accepted=world.dose(id,j["name"],j["phase"],q)
			j["accepted"]+=accepted;j["delivered"]=desired;j["accepted_rate"]=accepted/dt_model
			record_flow_visual(j,delivered,desired,accepted,one,wet)
		if now>=1.:
			j["solver_finished"]=true
			var acc=float(j["accepted"])
			message(("Transferred %.2f mL" if source>=0 else "Added %.3f mmol "+str(j["name"]))%acc if acc>0. else "Nothing transferred - check capacity or connection")
			if bool(j.get("editor_dose",false)) and is_instance_valid(dose_feedback):dose_feedback.text="Accepted %.6f / %.6f mmol"%[acc,float(j["requested"])]
			var note_idx=int(j.get("note",-1))
			if note_idx>=0 and note_idx<notes.size():notes[note_idx]["running"]=false;notes[note_idx]["done"]=acc>0.;rebuild_notes()
			flow_jobs.remove_at(i)
func preset_smoke():
	set_process(false)
	var ok=true
	for i in presets.size():
		load_preset(i)
		ok=ok and world.snapshots().size()==presets[i]["vessels"].size() and notes.size()==presets[i].get("notes",[]).size()
		for j in notes.size():
			if not notes[j]["action"].is_empty():run_note(j)
		for step_idx in 20:advance_flow(.05);world.step(.05)
		ok=ok and flow_jobs.is_empty()
		var after=world.snapshots()
		if i==1:ok=ok and float(after[0]["ph"])<6.
		if i==2:ok=ok and float(after[0]["ph"])>7.
		if i==6:ok=ok and float(after[0]["pressure"])>0.
		if i==7:ok=ok and float(after[1]["pressure"])>0.
		if i==12:ok=ok and float(after[0]["swirl"])>0.
		reset_lab()
		ok=ok and world.time()==0. and not paused
		for n in notes:ok=ok and not n["done"]
	print("SANDBOX_PRESETS ",ok," count=",presets.size())
	get_tree().quit(0 if ok else 2)
func solid_smoke():
	# Legacy scenario compatibility only: illustration is no longer selectable.
	set_process(false)
	var old=empty_experiment_scene();old["story"]=true;old["notes"]=[{"pos":[0.,0.,2.],"text":"Retired illustration","button":"Play","action":{"kind":4},"done":false}]
	var ok=restore_experiment_scene(old).is_empty() and not capture_experiment_scene()["story"] and notes.size()==1 and notes[0]["action"].is_empty()
	print("SANDBOX_SOLID_RETIRED ",ok)
	get_tree().quit(0 if ok else 2)
func composition_smoke():
	set_process(false)
	var ok=true
	load_preset(3);world.dose(0,"Acetic acid",0,.1);set_layer(1);refresh_world(true)
	var field:PackedFloat32Array=world.field(0);var high=0.;var low=INF
	for i in range(0,field.size(),5):high=maxf(high,field[i+4]);low=minf(low,field[i+4])
	ok=ok and high>1. and low<1. and nodes[0]["grid"].visible_instance_count==0
	ok=ok and nodes[0]["fluid_mat"].get_shader_parameter("field_active")==true
	ok=ok and nodes[0]["read"].text.contains("Acetic acid") and nodes[0]["solid_mesh"].visible_instance_count==0
	print("COMPOSITION_FIELD ",ok," active=",nodes[0]["fluid_mat"].get_shader_parameter("field_active")," label=",nodes[0]["read"].text)
	for kind in 4:
		load_preset(0);var id=place_vessel(kind,Vector3.ZERO)
		world.dose(id,"Water",0,10./world.molar_volume("Water"));world.dose(id,"Iron",1,5.)
		set_layer(6);refresh_world(true)
		var n=nodes[id];var mm:MultiMesh=n["solid_mesh"];var count=mm.visible_instance_count
		world.dose(id,"Iron",1,50.);refresh_world(true)
		ok=ok and count>0 and mm.visible_instance_count>=count and n["read"].text.contains("Solid")
		var profile:PackedVector2Array=n["profile"]
		for i in mm.visible_instance_count:
			var t:Transform3D=mm.get_meta("composition_transforms")[i]
			var bound=t.basis.get_scale().length()*.5
			var clearance=COMPOSITION.inner_clearance(profile,t.origin.y,bound)
			var contained=Vector2(t.origin.x,t.origin.z).length()<=clearance+.0001 and t.origin.y-bound>=profile[0].x-.0001
			if not contained:print("OUTSIDE ",t," bound=",bound," clearance=",clearance," bottom=",profile[0].x)
			ok=ok and contained
		var first:Transform3D=mm.get_meta("composition_transforms")[0];refresh_world(true);ok=ok and first.is_equal_approx(mm.get_meta("composition_transforms")[0])
		print("COMPOSITION_GRAINS kind=",kind," before=",count," after=",mm.visible_instance_count," containment=",ok)
		world.take(id,"Iron",1,1000.);refresh_world(true);ok=ok and mm.visible_instance_count==0
	load_preset(4);set_layer(6);refresh_world(true)
	ok=ok and nodes[0]["crystals"].visible_instance_count>0
	for t:Transform3D in nodes[0]["crystals"].get_meta("crystal_transforms"):
		var bound=t.basis.get_scale().length()*.5
		var profile:PackedVector2Array=nodes[0]["profile"]
		ok=ok and Vector2(t.origin.x,t.origin.z).length()<=COMPOSITION.inner_clearance(profile,t.origin.y,bound)+.0001 and t.origin.y-bound>=profile[0].x-.0001
	print("SANDBOX_COMPOSITION ",ok," tracer range=",low,"..",high," crystals=",nodes[0]["crystals"].visible_instance_count)
	get_tree().quit(0 if ok else 2)
func composition_preview():
	set_process(false);load_preset(3)
	world.dose(0,"Acetic acid",0,.1);world.dose(1,"Acetic acid",0,.1)
	for _i in 8:world.step(.05)
	set_layer(1);refresh_world(true)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-composition-test.png"))
	load_preset(0);var id=place_vessel(0,Vector3.ZERO);world.dose(id,"Water",0,90./world.molar_volume("Water"))
	world.dose(id,"Iron",1,32.);world.dose(id,"Iodine",1,12.);world.closure(id,0);world.step(.3);set_layer(6);refresh_world(true)
	zoom=9.;update_camera()
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-phases-test.png"))
	get_tree().quit(0)
func transit_smoke():
	set_process(false);load_preset(5);run_note(0)
	for _i in 60:world.step(.25)
	refresh_world(true)
	var n:Dictionary=hose_nodes["0:1-1:0"];var point=camera.unproject_position(n["valve"]["root"].global_position)
	var slot=molecule_slot_at(point);var views=molecule_snapshots()
	var s:Dictionary=views[slot];var ok=slot>=0 and s.get("probe_kind","")=="link" and s["basis"]=="mmol/s"
	ok=ok and not s["amounts"].is_empty() and s["directions"].has("1->2")
	print("TRANSIT_LINK ",slot," ",s.get("probe_kind")," ",s.get("directions")," ok=",ok)
	toggle_valve(0);slot=molecule_slot_at(point);s=molecule_snapshots()[slot]
	ok=ok and s["amounts"].is_empty() and s["summary"].contains("Closed")
	print("TRANSIT_CLOSED ",s.get("summary")," ok=",ok)
	load_preset(11);world.connect_ports(0,2,1,2);refresh_world(true);start_pour(0,1,10.,true);advance_flow(.2)
	var transfer_view=transit_views()[0]
	ok=ok and transfer_view["keys"].has("Water") and transfer_view["directions"].has("1->2")
	print("TRANSIT_MANUAL ",transfer_view.get("keys")," ",transfer_view.get("directions")," ok=",ok)
	load_preset(0);var id=place_vessel(0,Vector3.ZERO)
	world.dose(id,"Carbon dioxide",2,5.);world.closure(id,0);world.step(.2);set_layer(5);refresh_world(true)
	var d=row_for(id);var near=nodes[id]
	var vent=camera.unproject_position(near["root"].position+Vector3.UP*(float(near["height"])+.22))
	slot=molecule_slot_at(vent);s=molecule_snapshots()[slot]
	ok=ok and s["probe_kind"]=="vent" and s["directions"].has("OUT") and s["directions"].has("IN")
	print("TRANSIT_VENT ",slot," ",s.get("probe_kind")," ",s.get("directions")," ok=",ok)
	var corner:Vector3=near["root"].position+Vector3(NEAR_EXTENT*.44,float(near["height"])+.22+NEAR_EXTENT*.88,NEAR_EXTENT*.44)
	slot=molecule_slot_at(camera.unproject_position(corner));s=molecule_snapshots()[slot]
	ok=ok and s["probe_kind"]=="nearfield" and s["keys"].has("Carbon dioxide")
	print("TRANSIT_LOCAL ",slot," ",s.get("probe_kind")," ",s.get("keys")," ok=",ok)
	var probe:PackedFloat32Array=world.nearfield_preview(id)
	ok=ok and probe.size()==125 and probe[52]>0.
	var sample:Dictionary=world.nearfield_sample(id,52);var sum=0.
	for q in sample["amounts"]:sum+=float(q)
	ok=ok and absf(sum-.327)<.005 and near["near_mesh"].visible_instance_count==0 and near["near_pick_values"].size()==125
	print("NEARFIELD cell52 excess share=",probe[52]," reference amount=",sum)
	print("SANDBOX_TRANSIT ",ok," manual=",transfer_view.get("summary",""))
	get_tree().quit(0 if ok else 2)
func transit_preview():
	set_process(false);load_preset(0);var id=place_vessel(0,Vector3.ZERO)
	world.dose(id,"Carbon dioxide",2,5.);world.closure(id,0)
	for _i in 6:world.step(.1)
	set_layer(5);refresh_world(true);zoom=10.;update_camera()
	var scene_canvas=CanvasLayer.new();add_child(scene_canvas)
	var hover=preload("res://molecule_hover.gd").new();scene_canvas.add_child(hover)
	var s=world.nearfield_sample(id,52);hover.set_sample(s)
	await get_tree().process_frame
	hover.position_near(Vector2(685,240),get_viewport().get_visible_rect().size)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-nearfield.png"))
	load_preset(5);run_note(0)
	for _i in 60:world.step(.25)
	set_layer(5);refresh_world(true);update_hose_motion(.1)
	var link_sample=world.transit_snapshots()[0];hover.set_sample(link_sample)
	await get_tree().process_frame;hover.position_near(Vector2(430,300),get_viewport().get_visible_rect().size)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-transit.png"))
	get_tree().quit(0)
# Integration regression uses the same mounted geometry, world.step API, and
# hose rendering/diagnostic path as a player's hand-connected beakers.
func passive_connection_smoke():
	set_process(false);clear_lab()
	var a=place_vessel(0,Vector3(-3.,0.,0.));var b=place_vessel(0,Vector3(3.,0.,0.))
	world.dose(a,"Nitrogen",2,12.);world.dose(b,"Oxygen",2,12.)
	var ok=world.connect_ports(a,3,b,2);refresh_world(true)
	var key="%d:3-%d:2"%[a,b];var hose= hose_nodes[key]
	ok=ok and not hose["tube"].get_meta("hose_blocked",false)
	world.step(.1);refresh_world(true);update_hose_motion(.1)
	var rates:PackedFloat32Array=world.link_flows();var raw:Dictionary=world.transit_snapshots()[0]
	ok=ok and world.link_transport_phases()[0]==2 and absf(rates[0])<1e-6 and rates[1]==0. and raw["keys"].has("Nitrogen") and raw["keys"].has("Oxygen") and hose["content"].vapor
	print("PASSIVE_DRY phase=",world.link_transport_phases()[0]," net=",rates[0]," species=",raw["keys"]," ok=",ok)
	toggle_valve(0);world.step(.2);ok=ok and world.link_flows()[0]==0. and world.transit_snapshots()[0]["keys"].is_empty()
	world.dose(a,"Nitrogen",2,5.);toggle_valve(0);world.step(.1);ok=ok and world.link_flows()[0]>0.
	# Recreate as the screenshot: 120 mL warm water and a cooler receiver.
	clear_lab();a=place_vessel(0,Vector3(-3.,0.,0.));b=place_vessel(0,Vector3(3.,0.,0.))
	world.dose(a,"Water",0,120./world.molar_volume("Water"));world.equipment(a,true,110.,0.,false)
	world.dose(a,"Nitrogen",2,10.);world.dose(b,"Nitrogen",2,2.)
	ok=ok and world.connect_ports(a,3,b,2);refresh_world(true)
	key="%d:3-%d:2"%[a,b];hose=hose_nodes[key];var c=SURFACE.contact(nodes[a],3)
	var ran_gas=false;var ran_liquid=false
	for i in 60:
		world.step(.1);rates=world.link_flows();ran_gas=ran_gas or rates[0]>0.000001;ran_liquid=ran_liquid or rates[1]>0.000001
	refresh_world(true);update_hose_motion(.1)
	# Depending on authored side seat, the water may initially cover it; a
	# geometrically exposed port must use gas. A covered seat must move liquid.
	var port_ml=c.x*float(row_for(a)["capacity"])
	ok=ok and (ran_liquid if 120.>port_ml else ran_gas)
	print("PASSIVE_WARM port_mL=",port_ml," gas=",ran_gas," liquid=",ran_liquid," receiver_mL=",row_for(b)["liquid_ml"]," ok=",ok)
	get_tree().quit(0 if ok else 2)

func valve_smoke():
	set_process(false);load_preset(5);set_layer(5)
	var key="0:1-1:0";var n:Dictionary=hose_nodes[key];var vals:PackedInt32Array=world.link_valves()
	var ok=vals.size()==2 and vals[0]==1
	var click=camera.unproject_position(n["valve"]["root"].global_position)
	ok=ok and pick_valve(click)==0
	world_tap(click,false);vals=world.link_valves();ok=ok and vals[0]==0 and world.links().size()==10
	var tip=n["valve"]["pivot"].rotation.z
	ok=ok and absf(tip-PI*.5)<.00001
	for _i in 10:world.step(.1)
	update_hose_motion(.1);ok=ok and not n["sleeve"].visible and world.link_flows()[0]==0.
	world_tap(click,false);vals=world.link_valves();ok=ok and vals[0]==1 and absf(n["valve"]["pivot"].rotation.z)<.00001
	var seat=HOSE.valve_seat(n["tube"].get_meta("hose_spine"))
	var valve:Dictionary=n["valve"]
	for i in 2:
		var spigot:MeshInstance3D=valve["spigots"][i]
		var target:Vector3=seat["first"] if i==0 else seat["last"]
		var tangent:Vector3=seat["first_tangent"] if i==0 else seat["last_tangent"]
		ok=ok and (valve["root"].transform*spigot.position).distance_to(target)<.0001 and (valve["root"].basis*spigot.basis.y).normalized().dot(tangent)>.999
	var old_pivot=pivot
	handle_gesture({"kind":"begin","position":click});handle_gesture({"kind":"drag","position":click+Vector2(15,0),"delta":Vector2(15,0)});handle_gesture({"kind":"end"})
	ok=ok and pivot==old_pivot and world.link_valves()[0]==1
	handle_gesture({"kind":"begin","position":click});handle_gesture({"kind":"tap","position":click})
	ok=ok and world.link_valves()[0]==0;toggle_valve(0)
	# Sleeves use the identical spine and a strictly smaller radius.
	ok=ok and n["sleeve"].mesh.get_surface_count()==1
	for kind in [0,1,2,3,4]:
		load_preset(0);var id=place_vessel(kind,Vector3.ZERO)
		world.dose(id,"Water",0,10./world.molar_volume("Water"));refresh_world(true)
		var v=nodes[id];var pts=build_condense_path(v)
		if kind!=4:
			for pt in pts:
				var rp=Vector2(pt.x,pt.z).length();ok=ok and rp<=GEOM.radius_at(v["profile"],pt.y)
		ok=ok and pts.size()>1
	print("SANDBOX_VALVE ",ok)
	get_tree().quit(0 if ok else 2)
func valve_preview():
	set_process(false);load_preset(5);run_note(0);set_layer(5)
	for _i in 80:world.step(.25)
	refresh_world(true);update_hose_motion(.25)
	for d in rows:update_condensing(nodes[int(d["id"])],d,.25)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-valve-open.png"))
	toggle_valve(0);refresh_world(true)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-valve-closed.png"))
	get_tree().quit(0)
func motion_smoke():
	set_process(false);load_preset(12);run_note(0)
	for _i in 40:world.step(.1)
	refresh_world(true)
	var n=nodes[0];var d=row_for(0);var lanes=n["motion_lines"].get_children()
	var before=MOTION.profile(d["swirl"],d["turnover"])
	var ok=before[0]>before[1] and before[1]>before[2] and before[2]>0.
	var start_rot=lanes[0].rotation.y;var bar_start=n["stir"].rotation.y
	update_motion_appearance(n,d,.5)
	ok=ok and lanes[0].rotation.y<start_rot and n["stir"].rotation.y<bar_start and absf(lanes[0].rotation.y)>absf(lanes[2].rotation.y)
	var full_alpha=float(lanes[0].material_override.get_shader_parameter("visibility"))
	var full_speed=MOTION.angle_step(before[0],.5)
	world.equipment(0,false,25.,0.,true)
	for _i in 40:world.step(.1)
	refresh_world(true);d=row_for(0)
	var slowing=MOTION.profile(d["swirl"],d["turnover"])
	var slow_alpha=float(lanes[0].material_override.get_shader_parameter("visibility"))
	var slow_speed=MOTION.angle_step(slowing[0],.5)
	ok=ok and slowing[0]>0. and slowing[0]<before[0] and absf(slow_speed)<absf(full_speed) and slow_alpha<full_alpha
	# Near-rest opacity approaches zero even before numeric inactivity.
	for _i in 80:world.step(.2)
	refresh_world(true)
	update_motion_appearance(n,row_for(0),.5)
	var faint_alpha=float(lanes[0].material_override.get_shader_parameter("visibility"))
	ok=ok and faint_alpha<full_alpha
	for _i in 40:world.step(2.)
	refresh_world(true)
	update_motion_appearance(n,row_for(0),.5)
	for line in lanes:ok=ok and not line.visible and float(line.get_meta("flow_alpha",0.))==0.
	ok=ok and not n["motion_lines"].visible and not n["motion_label"].visible and not str(n["motion_summary"]).is_empty()
	print("MOTION_PROFILE ",before," -> ",slowing," Full/slow rotation ",full_speed,"/",slow_speed," alpha ",full_alpha,"/",slow_alpha,"/",faint_alpha)
	print("SANDBOX_MOTION ",ok)
	get_tree().quit(0 if ok else 2)
func motion_preview():
	set_process(false);load_preset(12);run_note(0)
	for _i in 40:world.step(.1)
	refresh_world(true)
	zoom=9.;update_camera()
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-motion-on.png"))
	world.equipment(0,false,25.,0.,true)
	for _i in 40:world.step(.1);refresh_world(false);update_motion_appearance(nodes[0],row_for(0),.1)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-motion-slow.png"))
	for _i in 40:world.step(2.)
	refresh_world(true)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-motion-stop.png"))
	get_tree().quit(0)
func review_smoke():
	set_process(false)
	var ok=true
	for i in [1,2,3,6,9]:
		load_preset(i)
		var init=world.snapshots();var start=float(init[0]["ph"])
		for j in notes.size():
			if not notes[j]["action"].is_empty():run_note(j)
		for j in 20:advance_flow(.05);world.step(.05)
		for j in 80:world.step(.5)
		refresh_world(true)
		var after=float(rows[0]["ph"])
		print("REVIEW_PH preset=",i," before=",start," after=",after)
		if i in [1,3,6,9]:ok=ok and start>7.5 and after<6.
		if i==2:ok=ok and start<6. and after>7.5
		if i==3:ok=ok and absf(float(init[1]["ph"])-start)<.00001
		ok=ok and nodes[0]["ph_badge"].visible
	# All non-condenser glassware have correct tiny liquid geometry; condenser
	# has its own horizontal collector without stale full-scale visibility.
	for kind in 5:
		load_preset(0);var id=place_vessel(kind,Vector3.ZERO)
		var n=nodes[id]
		if kind<4:ok=ok and bool(n["imported"])
		ok=ok and not n["liquid"].visible
		world.dose(id,"Water",0,.03/world.molar_volume("Water"));refresh_world(true)
		if kind!=4:
			var aabb:AABB=n["liquid"].mesh.get_aabb()
			ok=ok and n["liquid"].visible and aabb.size.y<float(n["height"])*.20
		world.take(id,"Water",0,20000.);refresh_world(true)
		ok=ok and not n["liquid"].visible and n["liquid"].mesh.get_surface_count()==0
	# Exact requested capacity transfer through the actual UI actions.
	load_preset(11);choose_vessel(0);begin_pour()
	world_tap(camera.unproject_position(nodes[1]["root"].position+Vector3.UP*.8),false)
	ok=ok and transfer_dialog.visible and transfer_mode.selected==0 and transfer_mode.is_item_disabled(1)
	set_transfer_amount(transfer_fit);var requested=transfer_fit
	transfer_dialog.hide();transfer_selected(false)
	for j in 20:advance_flow(.05)
	refresh_world(true)
	var received=float(row_for(1)["liquid_ml"]);var remains=float(row_for(0)["liquid_ml"])
	print("REVIEW_TRANSFER ",requested," accepted=",received," remaining=",remains)
	ok=ok and received>44.9 and received<=45.01 and absf(received+remains-180.)<.0001
	# Motion reflects the scalar activity and remains visible after switch-off.
	load_preset(12);run_note(0)
	for j in 10:world.step(.1)
	set_layer(5);refresh_world(true);ok=ok and nodes[0]["motion_lines"].visible
	var before=float(row_for(0)["swirl"]);world.equipment(0,false,25.,0.,true);world.step(.5);refresh_world(false)
	ok=ok and float(row_for(0)["swirl"])>0. and float(row_for(0)["swirl"])<before
	print("SANDBOX_REVIEW ",ok)
	get_tree().quit(0 if ok else 2)
func review_preview():
	set_process(false)
	load_preset(1)
	await get_tree().process_frame;await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img=get_viewport().get_texture().get_image();img.save_png(ProjectSettings.globalize_path("user://chemlab-review-before.png"))
	var sprite:Sprite3D=note_visuals[0]
	var r:Rect2=note_actions[0].get_global_rect()
	var pt=r.get_center()-Vector2(note_viewports[0].size)*.5
	var w=sprite.global_position+sprite.global_basis.x*pt.x*sprite.pixel_size-sprite.global_basis.y*pt.y*sprite.pixel_size
	var pos=camera.unproject_position(w);var hit=note_hit(pos)
	world_tap(pos,false)
	for j in 20:advance_flow(.05);world.step(.05)
	for j in 80:world.step(.25)
	refresh_world(true)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-review-after.png"))
	print("REVIEW_NOTE_HIT ",hit," done=",notes[0]["done"]," pH=",row_for(0)["ph"])
	load_preset(11);choose_vessel(0);LabShell.inspect_target(self,{"kind":"vessel","id":0},camera.unproject_position(nodes[0]["root"].position+Vector3.UP))
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-review-context.png"))
	begin_pour();world_tap(camera.unproject_position(nodes[1]["root"].position+Vector3.UP*.8),false)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://chemlab-review-transfer.png"))
	get_tree().quit(0 if hit==Vector2i(0,2) else 2)
func shape_smoke():
	set_process(false)
	var pass_ok=true
	for kind in range(5):
		var d=dimensions(kind);var p=GEOM.shape(kind,d.x,d.y,true)
		var total=GEOM.volume_until(p,p[p.size()-1].x)
		for f in [.1,.4,.9]:
			var y=GEOM.level(p,f);var ratio=GEOM.volume_until(p,y)/total
			pass_ok=pass_ok and absf(ratio-f)<.00001 and y<p[p.size()-1].x
	var old_count=nodes.size()
	load_preset(0)
	pass_ok=pass_ok and old_count>0 and nodes.is_empty() and world.snapshots().is_empty() and world.links().is_empty()
	print("SANDBOX_SHAPE_RESET ",pass_ok," old=",old_count," new=",nodes.size())
	get_tree().quit(0 if pass_ok else 2)

func set_atmosphere(mode:int):
	if selected<0:return
	if not world.closure(selected,mode):message("This vessel is permanently open");return
	refresh_world(false);message(["Opened to room air","Sealed with current contents","Evacuated headspace and sealed"][mode])
func condenser_preview():
	reset_lab()
	var a=place_vessel(1,Vector3(-3,0,0))
	var b=place_vessel(4,Vector3(0,0,0))
	var c=place_vessel(3,Vector3(3,0,0))
	world.dose(a,"Water",0,100./world.molar_volume("Water"))
	world.equipment(a,true,80.,.6,true)
	world.connect_ports(a,1,b,0);world.connect_ports(b,3,c,2)
	for i in 80:world.step(.5)
	refresh_world(true);choose_vessel(a)
	await get_tree().create_timer(.5).timeout;await RenderingServer.frame_post_draw
	var file=ProjectSettings.globalize_path("user://chemlab-condenser-preview.png")
	print("CONDENSER_PREVIEW ",file," receiver_mL=",row_for(c).get("volume",0.)," error=",get_viewport().get_texture().get_image().save_png(file))
	get_tree().quit(0)

func cancel_camera_focus():
	if camera_focus_tween!=null and camera_focus_tween.is_valid():camera_focus_tween.kill()
func camera_anchor_at(pos:Vector2,through_close=false)->Vector3:
	var hit=physical_ray_pick(pos)
	var distance=float(hit.get("distance",INF))
	if is_finite(distance):
		if through_close and distance<.85:
			return camera.project_ray_origin(pos)+camera.project_ray_normal(pos)*maxf(1.35,camera.position.distance_to(pivot+Vector3.UP*.85))
		return camera.project_ray_origin(pos)+camera.project_ray_normal(pos)*distance
	var ground=plane_point(pos)
	if ground.length()<100. and absf(ground.x)<12. and absf(ground.z)<8.:return ground
	var center=pivot+Vector3.UP*.85
	var hit_plane=Plane(camera.global_basis.z,center).intersects_ray(camera.project_ray_origin(pos),camera.project_ray_normal(pos))
	return hit_plane if hit_plane is Vector3 else center
func orbit_about(delta:Vector2,anchor:Vector3):
	cancel_camera_focus()
	var previous=camera.global_basis;var center=pivot+Vector3.UP*.85
	orbit_delta(delta)
	var rotation=camera.global_basis*previous.inverse()
	pivot=anchor+rotation*(center-anchor)-Vector3.UP*.85
	update_camera()
func focus_at(pos:Vector2,touch=false)->bool:
	var id=pick(pos,touch)
	if not nodes.has(id):return false
	cancel_camera_focus();choose_vessel(id)
	var n:Dictionary=nodes[id]
	var to_pivot:Vector3=n["root"].position+Vector3.UP*(float(n["height"])*.52-.85)
	var to_zoom=maxf(4.0 if LabShell.compact_layout else 5.5,float(n["height"])*2.25)
	var from_pivot=pivot;var from_zoom=zoom
	camera_focus_tween=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	camera_focus_tween.tween_method(func(t:float):
		pivot=from_pivot.lerp(to_pivot,t);zoom=lerpf(from_zoom,to_zoom,t);update_camera(),0.,1.,.32)
	return true
func orbit_delta(delta:Vector2):
	var scale=3.3/maxf(160.,get_viewport().get_visible_rect().size.y)
	yaw-=delta.x*scale;pitch=clampf(pitch+delta.y*scale,.055 if LabShell.compact_layout else .12,1.15);update_camera()
func zoom_at(pos:Vector2,factor:float,object_anchor=false):
	if not is_finite(factor) or factor<=0.:return
	cancel_camera_focus()
	if object_anchor:
		var anchor=camera_anchor_at(pos,true);var old_zoom=camera.position.distance_to(pivot+Vector3.UP*.85)
		zoom=clampf(old_zoom/factor,CAMERA_MIN_ZOOM,26.)
		pivot+=(anchor-(pivot+Vector3.UP*.85))*(1.-zoom/old_zoom)
		update_camera();return
	var anchor=plane_point(pos);zoom=clampf(camera.position.distance_to(pivot+Vector3.UP*.85)/factor,CAMERA_MIN_ZOOM,26.);update_camera()
	var next=plane_point(pos)
	if absf(anchor.x)<10. and absf(anchor.z)<7. and absf(next.x)<10. and absf(next.z)<7.:
		pivot+=(anchor-next).limit_length(maxf(.5,zoom*.5));update_camera()
# Pan on a stable screen-depth plane, never intersect a grazing floor ray.
# Movement eases at the workbench limits; all other camera paths are hard-clamped
# as a backstop, including focus, orbit, pinch and scroll.
func bounded_pan(delta:Vector3):
	var lower=camera_lower_bound()
	for i in 3:
		var distance=CAMERA_MAX[i]-pivot[i] if delta[i]>0. else pivot[i]-lower[i]
		delta[i]*=lerpf(.18,1.,smoothstep(0.,1.4,distance))
	pivot+=delta
	update_camera()
func pan_screen_at(pos:Vector2,delta:Vector2,_depth:float):
	pan_at(pos,Vector2(delta.x,-delta.y*1.8))
func pan_at(_pos:Vector2,delta:Vector2):
	cancel_camera_focus()
	var basis=camera.global_transform.basis
	var horizontal=Vector3(basis.x.x,0.,basis.x.z).normalized()
	var depth=Vector3(basis.z.x,0.,basis.z.z).normalized()
	# Drag in the horizontal table plane, not the camera-facing plane.
	# A close-up never reduces travel below an equivalent 7.5-unit orbit.
	# The full tabletop remains traversable without first zooming out.
	var travel_radius=maxf(7.5,camera.position.distance_to(pivot+Vector3.UP*.85))
	var scale=2.*travel_radius*tan(deg_to_rad(camera.fov)*.5)/maxf(180.,get_viewport().get_visible_rect().size.y)
	bounded_pan((-horizontal*delta.x+depth*delta.y)*scale)
func world_area(pos:Vector2)->bool:
	if LabShell.pointer_over_shell(pos):return false
	if note_dialog!=null and note_dialog.visible:return false
	if is_instance_valid(chem_info_dialog) and chem_info_dialog.visible:return false
	if transfer_dialog!=null and transfer_dialog.visible:return false
	if is_instance_valid(preset_select) and preset_select.get_popup().visible:return false
	for p in [left_panel,right_panel,toolbar_panel,layer_rail,mobile_dock,workbench_toggle,note_add_button,home_view_button,visible_lamp_button,uv_toggle_button,platform_remove_button,visual_variant_button,preset_select,save_button]:
		if p is Control and p.visible and p.get_global_rect().has_point(pos):return false
	return true
func catalog_at(pos:Vector2)->bool:
	if is_instance_valid(chem_info_dialog) and chem_info_dialog.visible:return false
	return is_instance_valid(left_scroll) and is_instance_valid(left_panel) and left_panel.visible and left_panel.get_global_rect().has_point(pos)
func catalog_scroll(event)->bool:
	if not (event is InputEventMouseButton or event is InputEventPanGesture) or not catalog_at(event.position):return false
	if event is InputEventMouseButton:
		if not event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:return false
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			left_scroll.scroll_vertical+=roundi(52.*maxf(.25,event.factor)*(1. if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1.))
	else:left_scroll.scroll_vertical+=roundi(event.delta.y*18.)
	return true
func catalog_tile_at(point:Vector2)->Button:
	if not left_scroll.get_global_rect().has_point(point):return null
	var candidates:Array=part_grid.get_children() if mobile_drawer==0 else materials.get_children()
	for tile in candidates:
		if tile is Button and tile.is_visible_in_tree() and tile.get_global_rect().has_point(point):return tile
	return null
func catalog_touch(event)->bool:
	if event is InputEventMouseButton and event.device==InputEvent.DEVICE_ID_EMULATION and event.button_index==MOUSE_BUTTON_LEFT and (catalog_touch_index>=0 or Time.get_ticks_msec()<catalog_ignore_emulation_until):return true
	if not LabShell.compact_layout or not is_instance_valid(left_scroll):return false
	if event is InputEventScreenTouch:
		if event.pressed:
			if catalog_touch_index>=0 or not catalog_at(event.position) or not left_scroll.get_global_rect().has_point(event.position):return false
			# The native drag field, option buttons and action buttons retain GUI
			# touch events. Every catalog tile / empty scroll area is scroll-owned.
			if dose_card.is_visible_in_tree() and dose_card.get_global_rect().has_point(event.position):return false
			catalog_touch_tile=catalog_tile_at(event.position);catalog_touch_index=event.index;catalog_touch_start=event.position;catalog_touch_last=event.position;catalog_touch_time=Time.get_ticks_msec();catalog_touch_moved=false;return true
		if event.index==catalog_touch_index:
			var tile=catalog_touch_tile;var moved=catalog_touch_moved;var elapsed=Time.get_ticks_msec()-catalog_touch_time
			catalog_touch_index=-1;catalog_touch_tile=null;catalog_ignore_emulation_until=Time.get_ticks_msec()+300
			if not event.canceled and not moved and is_instance_valid(tile) and tile.is_visible_in_tree() and tile.get_global_rect().has_point(event.position):
				if elapsed>=450 and not str(tile.chemical_name).is_empty():open_chemical_info(tile.chemical_name)
				else:tile.pressed.emit()
			return true
	elif event is InputEventScreenDrag and event.index==catalog_touch_index:
		if event.position.distance_to(catalog_touch_start)>7.:catalog_touch_moved=true
		if catalog_touch_moved:left_scroll.scroll_vertical+=roundi(catalog_touch_last.y-event.position.y)
		catalog_touch_last=event.position;return true
	return false
func _input(event):
	if render_warmup_hold:return
	# Safari may deliver a compatibility mouse press before/alongside the
	# native touch. A real finger in the world wins ownership, never the
	# compatibility mouse. UI-only touches retain normal GUI routing.
	if event is InputEventScreenTouch and event.pressed and mouse_world_gesture and event.device!=InputEvent.DEVICE_ID_EMULATION and world_area(event.position):
		gestures.reset();handle_gesture({"kind":"cancel"});mouse_world_gesture=false
	if event is InputEventMouse and not mouse_world_gesture and (not gestures.touches.is_empty() or Time.get_ticks_msec()<world_touch_mouse_until):
		if event.device==InputEvent.DEVICE_ID_EMULATION or LabShell.mobile_inspector_device():
			get_viewport().set_input_as_handled();return
	var diagnostic_can_start=false
	if event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		diagnostic_can_start=uses_world_mouse_gesture() and gestures.touches.is_empty() and world_area(event.position)
		if diagnostic_can_start and LabShell.compute_panel.visible and LabShell.compute_panel.get_global_rect().has_point(event.position):
			# A passive HUD must not steal the head's deliberate hold.
			diagnostic_can_start=lamp_hit_at(event.position,event is InputEventScreenTouch).is_empty()
	# Observe before the world gesture recognizer. Until an unmoving hold
	# actually releases, the HUD never owns, intercepts, or stops the pointer.
	if LabShell.observe_diagnostic_pointer(event,diagnostic_can_start):
		diagnostic_world_press=false
		gestures.reset();handle_gesture({"kind":"cancel"});mouse_world_gesture=false
		get_viewport().set_input_as_handled();return
	if mouse_world_gesture and event is InputEventMouse and event.device!=InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			handle_gesture(gestures.drag(MOUSE_POINTER_ID,event.position))
			get_viewport().set_input_as_handled();return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			handle_gesture(gestures.release(MOUSE_POINTER_ID,event.position,event.canceled))
			mouse_world_gesture=false
			get_viewport().set_input_as_handled();return
	if mouse_world_gesture and event is InputEventScreenTouch:return
	# A second finger on a HUD control must also abandon a world hold, but
	# leave the new touch available for that HUD control's usual behavior.
	if event is InputEventScreenTouch and event.pressed and camera!=null and not gestures.touches.is_empty() and not gestures.touches.has(event.index) and not world_area(event.position):
		gestures.reset();handle_gesture({"kind":"cancel"})
	if event is InputEventMouse and event.device!=InputEvent.DEVICE_ID_EMULATION and (equipment_drag.x>=0 or jet_drag or jet_power_drag or jet_control>0):
		if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			_unhandled_input(event);get_viewport().set_input_as_handled();return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			_unhandled_input(event);get_viewport().set_input_as_handled();return
	# Once a camera drag begins in the world, keep its release/motion together
	# even when the pointer crosses a HUD panel.
	if event is InputEventMouse and event.device!=InputEvent.DEVICE_ID_EMULATION and (right_armed or pan_drag):
		var right_active=right_armed and ((event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT) or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and not event.pressed))
		var left_active=pan_drag and ((event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT) or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed))
		if right_active or left_active:_unhandled_input(event);get_viewport().set_input_as_handled();return
	if not ((event is InputEventScreenTouch or event is InputEventScreenDrag) and gestures.touches.has(event.index)) and (catalog_scroll(event) or catalog_touch(event)):get_viewport().set_input_as_handled();return
	if camera==null or world==null:return
	if event.device==InputEvent.DEVICE_ID_EMULATION and not (event is InputEventScreenTouch or event is InputEventScreenDrag):return
	if event.device==InputEvent.DEVICE_ID_EMULATION and not LabShell.mobile_inspector_device():return
	var action:Dictionary={}
	if event is InputEventScreenTouch:
		if event.pressed:
			if not world_area(event.position):return
			world_touch_mouse_until=Time.get_ticks_msec()+300
			action=gestures.press(event.index,event.position)
		else:
			if not gestures.touches.has(event.index):return
			world_touch_mouse_until=Time.get_ticks_msec()+300
			if not event.canceled and gestures.touches.size()>=2:handle_gesture(gestures.flush_multi(true))
			action=gestures.release(event.index,event.position,event.canceled)
	elif event is InputEventScreenDrag:
		if not gestures.touches.has(event.index):return
		world_touch_mouse_until=Time.get_ticks_msec()+300
		action=gestures.drag(event.index,event.position)
	else:return
	get_viewport().set_input_as_handled()
	handle_gesture(action)
func reset_touch_hold():
	if touch_hold_kind=="note":
		if is_instance_valid(touch_hold_mesh) and touch_hold_mesh is Sprite3D:touch_hold_mesh.modulate=Color.WHITE
		note_drag=-1
	if not touch_hold_kind.is_empty() and is_instance_valid(object_outline):object_outline.hide()
	platform_drag=-1;touch_hold_kind="";touch_hold_id=-1;touch_hold_started=0;touch_hold_mesh=null;touch_hold_armed=false;touch_move_id=-1
func begin_touch_hold(kind:String,id:int,source:Node3D):
	reset_touch_hold()
	if not is_instance_valid(source):return
	touch_hold_kind=kind;touch_hold_id=id;touch_hold_started=Time.get_ticks_msec();touch_hold_mesh=source
func pointer_hold_ms()->int:return MOUSE_MOVE_HOLD_MS if mouse_world_gesture else TOUCH_MOVE_HOLD_MS
func uses_world_mouse_gesture()->bool:return tool==0 and placement<0 and note_placement<0
func advance_touch_hold(now:int):
	if touch_hold_kind.is_empty() or touch_hold_armed:return
	if gestures.touches.size()!=1 or not is_instance_valid(touch_hold_mesh) or tool!=0 or placement>=0 or note_placement>=0:
		reset_touch_hold();return
	if now-touch_hold_started<pointer_hold_ms():return
	# Anchor to the current finger rather than original press, allowing small
	# jitter without teleporting the apparatus when the hold completes.
	var point:Vector2=gestures.touches.values()[0]
	arm_touch_hold(point)
func arm_touch_hold(point:Vector2):
	if touch_hold_armed or touch_hold_kind.is_empty():return
	if touch_hold_kind=="vessel" and nodes.has(touch_hold_id):
		touch_move_id=touch_hold_id;drag_offset=drag_anchor_offset(nodes[touch_move_id]["root"].position,point);choose_vessel(touch_move_id)
	elif touch_hold_kind=="stopper" and nodes.has(touch_hold_id):
		begin_vent(touch_hold_id,point)
	elif touch_hold_kind=="foil" and is_instance_valid(jet_foil):
		jet_touch=true;jet_drag=true;jet_foil.begin_drag(camera,point)
	elif touch_hold_kind=="platform" and platforms.has(touch_hold_id):
		platform_drag=touch_hold_id;drag_offset=drag_anchor_offset(platforms[platform_drag].position,point);select_platform(platform_drag)
	elif touch_hold_kind=="lamp" and is_instance_valid(render_room.desk_lamp):
		render_room.desk_lamp.begin_head_drag(camera,point)
	elif touch_hold_kind=="note" and touch_hold_id>=0 and touch_hold_id<notes.size():
		note_drag=touch_hold_id;drag_offset=drag_anchor_offset(notes[note_drag]["pos"],point)
	else:reset_touch_hold();return
	touch_hold_armed=true
func clear_control_capture():
	control_capture="";control_part=-1;control_note=Vector2i(-1,-1)
func capture_control(kind:String,point:Vector2,part=-1):
	control_capture=kind;control_press=point;control_part=part
func captured_drag(point:Vector2)->bool:
	if control_capture.is_empty():return false
	# A stopper is a pull control, not an apparatus grab. Its existing pull
	# distance threshold distinguishes a click from opening.
	if control_capture=="stopper":
		if not touch_hold_armed:arm_touch_hold(control_press)
		if vent_drag>=0:move_vent(point)
	elif control_capture=="lamp_head":
		if not touch_hold_armed and Time.get_ticks_msec()-touch_hold_started>=pointer_hold_ms():arm_touch_hold(control_press)
		if touch_hold_armed:render_room.desk_lamp.move_head_drag(camera,point)
	elif control_capture=="equipment":move_equipment(point)
	elif control_capture=="jet":
		if jet_drag:jet_foil.move_to(world,camera,point)
		elif jet_power_drag:jet_foil.change_power(world,camera,point)
	# Buttons/valves/note actions reserve the drag but only act on a valid
	# release; moving off them cancels, never becomes a camera swipe.
	return true
func daylight_hit_at(point:Vector2,touch:bool)->Dictionary:
	if not is_instance_valid(render_room) or not is_instance_valid(render_room.daylight_lamp) or camera==null:return {}
	var hit:Dictionary=render_room.daylight_lamp.hit(camera,point,touch)
	if hit.is_empty():return {}
	var obstruction=float(physical_ray_pick(point).get("distance",INF))
	return hit if float(hit["distance"])<=obstruction else {}
func lamp_hit_at(point:Vector2,touch:bool)->Dictionary:
	if not is_instance_valid(render_room) or not is_instance_valid(render_room.desk_lamp) or camera==null:return {}
	var lamp=render_room.desk_lamp
	var hit:Dictionary=lamp.hit(camera,point,touch)
	if hit.is_empty():return {}
	var obstruction=float(physical_ray_pick(point).get("distance",INF))
	return hit if float(hit["distance"])<=obstruction else {}
func _notification(what:int):
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		right_armed=false;right_dragged=false;pan_drag=false;dragging=false;cancel_camera_focus();last_touch_focus_id=-1
		if vent_drag>=0:finish_vent(true)
		if not gestures.touches.is_empty():gestures.reset();handle_gesture({"kind":"cancel"})
		mouse_world_gesture=false;diagnostic_world_press=false;clear_control_capture();suppress_camera_until_release=false;LabShell.cancel_diagnostic_pointer()
func handle_gesture(action:Dictionary):
	var touch=not mouse_world_gesture
	match action.get("kind",""):
		"begin":
			clear_control_capture();suppress_camera_until_release=false
			flow_hold_target.clear();flow_hold_consumed=false
			reset_touch_hold()
			var point:Vector2=action["position"]
			diagnostic_world_press=LabShell.diagnostic_hold_pending()
			# Defer only the candidate's object selection. A quick swipe still
			# pans immediately, and a quick tap replays normal selection below.
			if diagnostic_world_press:return
			if tool==0 and placement<0 and note_placement<0:
				if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp):
					var lamp=render_room.desk_lamp;var lamp_hit:Dictionary=lamp_hit_at(point,touch)
					if not lamp_hit.is_empty():
						if int(lamp_hit["part"])==2:
							begin_touch_hold("lamp",-1,lamp.head);capture_control("lamp_head",point,2)
						else:capture_control("lamp_switch",point,int(lamp_hit["part"]))
						return
				if not daylight_hit_at(point,touch).is_empty():
					capture_control("daylight_switch",point);return
				if jet_hit(point,touch)==2:
					begin_touch_hold("foil",jet_foil.source_id,jet_foil.foil);return
				if jet_begin(point,touch):jet_touch=true;touch_move_id=-1;capture_control("jet",point);return
				if begin_equipment(point,touch):touch_move_id=-1;capture_control("equipment",point);return
				touch_valve=pick_valve(point,touch)
				if touch_valve>=0:touch_move_id=-1;capture_control("valve",point,touch_valve);return
				var v=pick_vent(point,touch)
				if v>=0:begin_touch_hold("stopper",v,nodes[v]["vent"]);capture_control("stopper",point,v);return
				var nh=note_hit(point)
				if nh.x>=0:
					if nh.y==0:begin_touch_hold("note",nh.x,note_visuals[nh.x])
					else:capture_control("note_button",point);control_note=nh
					touch_move_id=-1;return
			if tool==0 and placement<0 and note_placement<0:
				var pending=flow_tag_target(point,touch)
				if pending.is_empty():
					var probe=molecule_target_at(point)
					if str(probe.get("kind",""))=="link":pending=probe
				if not pending.is_empty():
					flow_hold_target=pending;flow_hold_point=point;flow_hold_since=Time.get_ticks_msec();return
				var hit=physical_pick(point,touch);var id=int(hit.get("id",-1))
				if str(hit.get("kind",""))=="platform" and platforms.has(id):begin_touch_hold("platform",id,platforms[id]);return
				if str(hit.get("kind","")) in ["vessel","vent","vent_base","port"] and nodes.has(id):
					begin_touch_hold("vessel",id,hit.get("mesh",nodes[id]["pick_shell"]))
		"multi_begin","multi_end","cancel":
			if action.get("kind")=="multi_begin" and (not control_capture.is_empty() or flow_hold_consumed):suppress_camera_until_release=true
			if action.get("kind")=="cancel" and gestures.touches.is_empty():suppress_camera_until_release=false
			clear_control_capture()
			diagnostic_world_press=false
			if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp):render_room.desk_lamp.end_head_drag()
			last_touch_focus_id=-1;cancel_camera_focus()
			if vent_drag>=0:finish_vent(true)
			flow_hold_target.clear();flow_hold_consumed=false;reset_touch_hold()
			jet_drag=false;jet_touch=false;jet_power_drag=false;jet_control=0
			touch_move_id=-1;touch_valve=-1;dragging=false;note_drag=-1;vent_drag=-1;equipment_drag=Vector2i(-1,-1)
		"drag":
			diagnostic_world_press=false
			last_touch_focus_id=-1;cancel_camera_focus()
			if suppress_camera_until_release:return
			if captured_drag(action["position"]):return
			# When the process frame was delayed, honor elapsed real hold
			# time before discarding the candidate on the first motion.
			if not flow_hold_target.is_empty() and Time.get_ticks_msec()-flow_hold_since>=420:
				LabShell.inspect_target(self,flow_hold_target,flow_hold_point,true);flow_hold_consumed=true
			flow_hold_target.clear()
			if flow_hold_consumed:return
			if not touch_hold_kind.is_empty() and not touch_hold_armed:
				if Time.get_ticks_msec()-touch_hold_started>=pointer_hold_ms():arm_touch_hold(gestures.origin)
				else:reset_touch_hold()
			if touch_hold_armed and touch_hold_kind=="platform":move_platform(action["position"]);return
			if touch_hold_armed and touch_hold_kind=="lamp":
				render_room.desk_lamp.move_head_drag(camera,action["position"]);return
			if jet_touch:
				if jet_drag:jet_foil.move_to(world,camera,action["position"])
				elif jet_power_drag:jet_foil.change_power(world,camera,action["position"])
				return
			if equipment_drag.x>=0:move_equipment(action["position"]);return
			if vent_drag>=0:move_vent(action["position"]);return
			if note_drag>=0:move_note(action["position"]);return
			if touch_move_id>=0 and not action.get("from_multi",false):
				if selected!=touch_move_id:choose_vessel(touch_move_id)
				var p=object_drag_point(action["position"])
				if valid_position(p,int(nodes[touch_move_id]["kind"]),touch_move_id):
					nodes[touch_move_id]["root"].position=p;positions[touch_move_id]=p;refresh_links(false)
			else:
				var pan_delta:Vector2=action["delta"]
				# Single-finger vertical travel has the requested direction:
				# swipe up away from the table, swipe down toward it. This
				# translates along the table plane, never changes orbit zoom.
				if touch:pan_delta=Vector2(pan_delta.x,-pan_delta.y)*1.3
				else:pan_delta.y=-pan_delta.y*1.8
				pan_at(action["position"],pan_delta)
		"multi_pan":
			if suppress_camera_until_release:return
			pan_at(action["position"],action["delta"]*1.3)
			if action.get("changed",false):print("LAB_TOUCH_MODE pan")
		"multi_pinch":
			if suppress_camera_until_release:return
			zoom_at(action["position"],pow(float(action["factor"]),1.3))
			if action.get("changed",false):print("LAB_TOUCH_MODE pinch")
		"multi_twist":
			if suppress_camera_until_release:return
			var twist=float(action.get("twist",0.))
			if absf(twist)>.0001:yaw-=twist*1.3;update_camera()
			if action.get("changed",false):print("LAB_TOUCH_MODE twist")
		"multi_tilt":
			if suppress_camera_until_release:return
			var scale=3.3/maxf(160.,get_viewport().get_visible_rect().size.y)
			pitch=clampf(pitch+float(action.get("tilt",0.))*scale*1.3,.055,1.48)
			update_camera()
			if action.get("changed",false):print("LAB_TOUCH_MODE tilt")
		"tap":
			if diagnostic_world_press:
				diagnostic_world_press=false
				# A tap through the HUD is the same as a tap on the tabletop.
				handle_gesture({"kind":"begin","position":action["position"]})
			if suppress_camera_until_release:
				suppress_camera_until_release=false;clear_control_capture();reset_touch_hold();return
			var captured=control_capture;var captured_part=control_part;var captured_note=control_note
			clear_control_capture()
			if captured=="daylight_switch":
				if not daylight_hit_at(action["position"],touch).is_empty():
					render_room.daylight_lamp.toggle();message("Daylight lamp on" if render_room.daylight_lamp.enabled else "Daylight lamp off")
				reset_touch_hold();return
			if captured=="lamp_switch":
				var lamp=render_room.desk_lamp;var hit=lamp.hit(camera,action["position"])
				if int(hit.get("part",0))==captured_part:
					if captured_part==1:lamp.set_power(not lamp.enabled)
					elif captured_part==3:lamp.set_uv_power(not lamp.uv_enabled)
				reset_touch_hold();return
			if captured=="note_button":
				if note_hit(action["position"])==captured_note:
					if captured_note.y==1:edit_note(captured_note.x)
					elif captured_note.y==2:run_note(captured_note.x)
				reset_touch_hold();return
			if captured=="stopper" and not vent_dragged:
				if vent_drag>=0:finish_vent()
				LabShell.inspect_target(self,{"kind":"vent","id":captured_part,"cell":-1},action["position"],true)
				reset_touch_hold();return
			if captured=="lamp_head" and not touch_hold_armed:reset_touch_hold();return
			flow_hold_target.clear()
			if flow_hold_consumed:flow_hold_consumed=false;reset_touch_hold();touch_move_id=-1;return
			var was_armed=touch_hold_armed
			reset_touch_hold()
			if was_armed:
				if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp):render_room.desk_lamp.end_head_drag()
				if vent_drag>=0:finish_vent()
				if jet_touch:jet_finish(action["position"]);jet_touch=false
				return
			if touch_valve>=0:
				var valve=touch_valve;touch_valve=-1;touch_move_id=-1;toggle_valve(valve);return
			if jet_touch:
				var foil_tap=jet_drag;jet_finish(action["position"]);jet_touch=false
				if foil_tap:LabShell.inspect_at(self,action["position"])
				return
			if equipment_drag.x>=0:finish_equipment(action["position"]);return
			if vent_drag>=0:
				finish_vent()
				if LabShell.compact_layout:show_probe_touch(action["position"])
				return
			note_drag=-1
			world_tap(action["position"],false,mouse_world_gesture);touch_move_id=-1
			if selected>=0 and LabShell.compact_layout and tool==0:message(str(row_for(selected).get("title","Vessel"))+" selected · tap its card for controls")
		"end":
			diagnostic_world_press=false;suppress_camera_until_release=false;clear_control_capture()
			if is_instance_valid(render_room) and is_instance_valid(render_room.desk_lamp):render_room.desk_lamp.end_head_drag()
			flow_hold_target.clear();flow_hold_consumed=false
			reset_touch_hold()
			if touch_valve>=0:touch_valve=-1;touch_move_id=-1;return
			if jet_touch:jet_finish(action["position"]);jet_touch=false;return
			if equipment_drag.x>=0:finish_equipment(action["position"]);return
			if vent_drag>=0:move_vent(action["position"]);finish_vent()
			note_drag=-1;touch_move_id=-1
func toggle_drawer(which:int):
	show_drawer(-1 if mobile_drawer==which else which)
func catalog_mobile_layout(which:int):
	var dims=get_viewport().get_visible_rect().size;var landscape=dims.x>=650.
	left_panel.anchor_left=0.;left_panel.anchor_right=0. if landscape else 1.;left_panel.anchor_top=0. if landscape else 1.;left_panel.anchor_bottom=0. if landscape else 1.
	left_panel.offset_left=8.;left_panel.offset_right=minf(330.,dims.x*.43) if landscape else -64.
	var sheet_height=minf(170.,dims.y-116.-66.) if which==0 else minf(dims.y*.63,dims.y-110.-66.)
	sheet_height=maxf(130.,sheet_height)
	if not landscape and dims.y<400.:sheet_height=maxf(130.,dims.y-72.)
	left_panel.offset_top=106. if landscape else -66.-sheet_height
	left_panel.offset_bottom=106.+sheet_height if landscape else -66.
func catalog_section_visibility(which:int):
	var mobile=LabShell.compact_layout
	catalog_header.text=("Equipment" if which==0 else "Chemicals") if mobile else "WORKBENCH"
	parts_panel.visible=not mobile or which==0;chem_panel.visible=not mobile or which==1
	catalog_part_title.visible=not mobile;catalog_utilities.visible=not mobile;gesture_help.visible=not mobile
	catalog_chem_title.visible=not mobile;catalog_chem_separator.visible=not mobile
	if mobile:
		var inline=get_viewport().get_visible_rect().size.y<520.
		var parent:Control=catalog_inline_filters if inline else catalog_sticky
		if search.get_parent()!=parent:
			search.reparent(parent);catalog_filter_row.reparent(parent)
		catalog_inline_filters.visible=inline
		search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;catalog_count.visible=not inline
		if inline:catalog_filter_row.custom_minimum_size.x=120.
		else:catalog_filter_row.custom_minimum_size.x=0.
		catalog_sticky.visible=which==1
	else:
		if search.get_parent()!=chem_panel:
			search.reparent(chem_panel);chem_panel.move_child(search,2)
			catalog_filter_row.reparent(chem_panel);chem_panel.move_child(catalog_filter_row,3)
		catalog_inline_filters.hide();catalog_count.show();catalog_filter_row.custom_minimum_size.x=0.;catalog_sticky.hide()
	dose_close.visible=mobile;dose_card.visible=not mobile or (which==1 and dose_open)
	update_catalog_phase_display()
	# Flow controls are reached from the linked hose; never a permanent phone
	# equipment catalog footer. Desktop retains the existing utility section.
	link_controls.visible=not mobile and world.links().size()>0
	for b in [add_button,take_button]:b.custom_minimum_size.y=48. if mobile else 30.
func show_drawer(which:int):
	var previous=mobile_drawer;mobile_drawer=which
	if which>=0 and LabShell.inspector_mode!=2:LabShell.hide_touch_summary()
	if is_instance_valid(drawer_tween):drawer_tween.kill()
	var compact=LabShell.compact_layout
	var opening=which in [0,1]
	if compact:
		var was_open=workspace_open;workspace_open=opening
		if previous!=which:dose_open=false;left_scroll.scroll_vertical=0
		catalog_section_visibility(which)
		if opening or was_open:
			var dims=get_viewport().get_visible_rect().size;var landscape=dims.x>=650.
			if opening:
				catalog_mobile_layout(which);left_panel.show()
				if not was_open:
					var shift=left_panel.size.x+12. if landscape else (left_panel.offset_bottom-left_panel.offset_top)+12.
					if landscape:left_panel.offset_left-=shift;left_panel.offset_right-=shift
					else:left_panel.offset_top+=shift;left_panel.offset_bottom+=shift
			var target_a=8. if landscape else (-66.-maxf(130.,dims.y-72.) if dims.y<400. else -66.-maxf(130.,minf(170.,dims.y-182.) if which==0 else minf(dims.y*.63,dims.y-176.)))
			var target_b=minf(330.,dims.x*.43) if landscape else -66.
			if not opening:
				var shift=left_panel.size.x+12. if landscape else left_panel.size.y+12.
				target_a=(left_panel.offset_left-shift) if landscape else (left_panel.offset_top+shift)
				target_b=(left_panel.offset_right-shift) if landscape else (left_panel.offset_bottom+shift)
			drawer_tween=create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			drawer_tween.tween_property(left_panel,"offset_left" if landscape else "offset_top",target_a,.16)
			drawer_tween.tween_property(left_panel,"offset_right" if landscape else "offset_bottom",target_b,.16)
			drawer_tween.finished.connect(func():
				if not workspace_open:left_panel.hide()
				else:update_catalog_columns())
		else:left_panel.hide()
	else:
		var was_open=workspace_open;workspace_open=opening;catalog_section_visibility(which)
		workbench_toggle.text="<" if opening else ">";workbench_toggle.tooltip_text="Collapse workbench" if opening else "Expand workbench"
		if opening or was_open:
			left_panel.show();drawer_tween=create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			drawer_tween.tween_property(left_panel,"offset_left",0. if opening else -254.,.16)
			drawer_tween.tween_property(left_panel,"offset_right",254. if opening else 0.,.16)
			drawer_tween.tween_property(workbench_toggle,"position:x",220. if opening else 0.,.16)
			drawer_tween.finished.connect(func():
				if not workspace_open:left_panel.hide()
				elif mobile_drawer==1:left_scroll.ensure_control_visible(chem_panel))
		elif not opening:left_panel.hide()
		if opening and which==1:left_scroll.ensure_control_visible.call_deferred(chem_panel)
	right_panel.visible=which==2
	if which==2:refresh_selection(true)
	if which>=0:footer_panel.hide()
	LabShell.set_debug_suspended(compact and opening)
	for i in drawer_buttons.size():drawer_buttons[i].set_pressed_no_signal(i==which)
	position_mode_rail.call_deferred()
func apply_compact(on:bool):
	if left_panel==null:return
	if is_instance_valid(drawer_tween):drawer_tween.kill()
	mobile_dock.visible=on;workbench_toggle.visible=not on;workbench_header_close.visible=on;position_feedback()
	if parts_panel.get_parent()!=desktop_sections:
		parts_panel.reparent(desktop_sections);chem_panel.reparent(desktop_sections)
	desktop_sections.show();palette_tabs.hide()
	gesture_help.text="1 finger: pan · 2: tilt / pinch / twist" if on else "Right drag: orbit · right click: actions"
	if on:
		mobile_dock.anchor_left=0.;mobile_dock.anchor_right=1.;mobile_dock.anchor_top=1.;mobile_dock.anchor_bottom=1.
		mobile_dock.offset_left=8.;mobile_dock.offset_right=-8.;mobile_dock.offset_top=-59.;mobile_dock.offset_bottom=-7.
		catalog_mobile_layout(mobile_drawer if mobile_drawer in [0,1] else 0)
		right_panel.anchor_left=0.;right_panel.anchor_right=1.;right_panel.anchor_top=.52;right_panel.anchor_bottom=1.;right_panel.offset_left=8.;right_panel.offset_right=-64.;right_panel.offset_top=0.;right_panel.offset_bottom=-66.
		if get_viewport().get_visible_rect().size.x>=650.:
			right_panel.anchor_left=1.;right_panel.offset_left=-304.;right_panel.anchor_top=0.;right_panel.offset_top=115.
		toolbar_panel.anchor_left=0.;toolbar_panel.anchor_right=1.;toolbar_panel.offset_left=8.;toolbar_panel.offset_right=-8.;toolbar_panel.offset_top=55.;toolbar_panel.offset_bottom=98.
		legend.hide()
		show_drawer(mobile_drawer)
	else:
		workspace_open=false;left_panel.hide()
		left_panel.anchor_left=0.;left_panel.anchor_right=0.;left_panel.anchor_top=0.;left_panel.anchor_bottom=1.;left_panel.offset_left=-254.;left_panel.offset_right=0.;left_panel.offset_top=66.;left_panel.offset_bottom=-LabShell.DEBUG_DESKTOP_RESERVE
		workbench_toggle.position=Vector2(0.,66.);workbench_toggle.text=">"
		right_panel.anchor_left=1.;right_panel.anchor_right=1.;right_panel.anchor_top=0.;right_panel.anchor_bottom=0.;right_panel.offset_left=-282.;right_panel.offset_right=-10.;right_panel.offset_top=118.;right_panel.offset_bottom=540.
		toolbar_panel.anchor_left=.5;toolbar_panel.anchor_right=.5;toolbar_panel.offset_left=-114.;toolbar_panel.offset_right=114.;toolbar_panel.offset_top=9.;toolbar_panel.offset_bottom=51.
		legend.hide();show_drawer(-1)


func reset_view():
	configure_camera_fade.call_deferred(self)
	cancel_camera_focus();last_touch_focus_id=-1
	yaw=.05;pitch=.55;zoom=12.8; pivot=Vector3(0,-.32,1.35)
	# In a short landscape touch viewport the two HUD bars leave a narrower
	# vertical band; fit the apparatus and the front paper in that band.
	var vp=get_viewport().get_visible_rect().size
	if LabShell.compact_layout and vp.x>vp.y:zoom=16.5;
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	if active_preset==PRESETS.ACYL_REFERENCE:
		yaw=0.;pitch=.68;zoom=15.4;pivot=Vector3(0.,-.16,1.65)
		if vp.x<vp.y:camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=17.4
		elif LabShell.compact_layout:zoom=18.2
	elif active_preset==PRESETS.CONNECTED and vp.x<vp.y:
		pivot=Vector3(-.4,.6,0.);pitch=.74;camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=21.5
	elif active_preset==PRESETS.CONNECTED and LabShell.compact_layout:
		pivot=Vector3(-.4,.6,0.);pitch=.74;zoom=19.5
	elif active_preset==PRESETS.SURFACE_ACTIVITY:
		pivot=Vector3(0.,-.12,1.1);pitch=.60;zoom=17.8
		if vp.x<vp.y:camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=20.8
		elif LabShell.compact_layout:zoom=20.
	elif active_preset==PRESETS.POTASSIUM_SHOWCASE:
		pivot=Vector3(0.,.15,1.1);pitch=.65;zoom=10.5 if vp.x>=vp.y else 13.
	elif active_preset==PRESETS.LAYERED_SHOWCASE:
		pivot=Vector3(-.7,1.1,.3);pitch=.34;zoom=13.5
		if vp.x<vp.y:camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=15.8
	elif active_preset==PRESETS.BUBBLE_SHOWCASE or platforms.size()>1:
		pivot=Vector3(0.,.55,.1);pitch=.54;zoom=18.5
		if vp.x<vp.y:camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=21.5
	elif active_preset in [PRESETS.FLUID_SHOWCASE,PRESETS.THERMAL_SHOWCASE,PRESETS.AMBIENT_SHOWCASE,PRESETS.ACID_SHOWCASE,PRESETS.ORGANIC_SHOWCASE,PRESETS.TRANSFER_SHOWCASE,PRESETS.BUBBLE_SHOWCASE,PRESETS.CONDENSATION_SHOWCASE,4]:
		pivot=Vector3(0.,-.12,1.1);pitch=.60;zoom=17.8 if nodes.size()>=4 else 15.4
		if vp.x<vp.y:camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=20.8 if nodes.size()>=4 else 17.8
		elif LabShell.compact_layout:zoom=20. if nodes.size()>=4 else 18.2
	elif nodes.size()>=6:
		pivot=Vector3(0.,.6,0.);pitch=.74;zoom=21.5
		if vp.x<vp.y:camera.keep_aspect=Camera3D.KEEP_WIDTH;zoom=27.4;pivot.x=1.3 if active_preset!=PRESETS.CONNECTED else -.4
		elif LabShell.compact_layout:zoom=24.
	elif is_instance_valid(jet_foil):
		pivot=Vector3(-.5,1.27,.85);zoom=18.0 if LabShell.compact_layout else 15.8
	update_camera()
func camera_navigation_smoke():
	set_process(false);load_preset(1);await get_tree().process_frame
	var point=camera.unproject_position(nodes[0]["root"].position+Vector3.UP*.8)
	var anchor=camera_anchor_at(point);var before=camera.unproject_position(anchor);var old_zoom=zoom
	zoom_at(point,1.3,true)
	var ok=zoom<old_zoom and camera.unproject_position(anchor).distance_to(before)<.05
	var before_turn=camera.unproject_position(anchor);var y=yaw
	orbit_about(Vector2(50.,20.),anchor)
	ok=ok and yaw!=y and camera.unproject_position(anchor).distance_to(before_turn)<.1
	reset_view();var old_center=pivot;pan_screen_at(Vector2(620,380),Vector2(35,25),zoom);ok=ok and pivot.distance_to(old_center)>.01
	# Touch-only vertical direction: upward moves toward the camera-back
	# axis (away from the viewed object), downward reverses, with zoom fixed.
	reset_view();var depth=Vector3(camera.global_basis.z.x,0.,camera.global_basis.z.z).normalized()
	old_center=pivot;var initial_zoom=zoom
	handle_gesture({"kind":"drag","position":Vector2(620,380),"delta":Vector2(0,-20)})
	ok=ok and (pivot-old_center).dot(depth)>.01 and zoom==initial_zoom
	var touch_travel=(pivot-old_center).dot(depth)
	var upper_center=pivot
	handle_gesture({"kind":"drag","position":Vector2(620,400),"delta":Vector2(0,20)})
	ok=ok and (pivot-upper_center).dot(depth)<-.01 and zoom==initial_zoom
	reset_view();old_center=pivot;mouse_world_gesture=true
	handle_gesture({"kind":"drag","position":Vector2(620,380),"delta":Vector2(0,-20)})
	ok=ok and (pivot-old_center).dot(depth)>touch_travel*1.25 and zoom==initial_zoom
	mouse_world_gesture=false
	# The pivot reaches the rear shelf plane without crossing the backdrop;
	# continued diagonal drag can still slide along the lateral axis.
	pivot=Vector3(0.,.2,camera_lower_bound().z+.03);update_camera()
	bounded_pan(Vector3(.4,0.,-2.));ok=ok and absf(pivot.z-camera_lower_bound().z)<.001 and pivot.x>.15
	yaw=PI;update_camera();ok=ok and camera.position.z>=CAMERA_EYE_MIN_Z+rear_camera_offset()-.001
	reset_view()
	reset_view();point=camera.unproject_position(nodes[0]["root"].position+Vector3.UP*.8)
	ok=ok and focus_at(point)
	await get_tree().create_timer(.4).timeout
	ok=ok and zoom<old_zoom and selected==0
	reset_view();ok=ok and is_equal_approx(zoom,old_zoom) and home_view_button.visible
	print("CAMERA_NAVIGATION_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func touch_pair(g,aa:Vector2,bb:Vector2)->Dictionary:
	g.drag(0,aa)
	return g.drag(1,bb)
func touch_smoke():
	set_process(false);load_preset(1);await get_tree().process_frame
	# Test the pinch anchor inside the workbench, not in the clamped exterior.
	zoom=7.;update_camera()
	var g=GESTURES.new();var ok=true
	ok=ok and g.press(0,Vector2(100,100))["kind"]=="begin"
	ok=ok and g.drag(0,Vector2(101,100))["kind"]=="hold"
	var d=g.drag(0,Vector2(112.25,100))
	ok=ok and d["kind"]=="drag" and absf(d["delta"].x-12.25)<.001
	g.release(0,Vector2(112.25,100));g.press(0,Vector2(400,370));g.press(1,Vector2(500,370))
	# Equal parallel motion has no scale or rotation action, even with slight jitter.
	var first=g.drag(0,Vector2(412,370));ok=ok and first["kind"]=="hold"
	var move=g.drag(1,Vector2(512,370));var p0=pivot;var z0=zoom;var y0=yaw
	ok=ok and move["kind"]=="multi_pan" and not move.has("factor") and not move.has("twist")
	handle_gesture(move);ok=ok and pivot.distance_to(p0)>.001 and zoom==z0 and yaw==y0
	move=touch_pair(g,Vector2(424,371),Vector2(525,370));handle_gesture(move)
	ok=ok and move["kind"]=="multi_pan" and zoom==z0 and yaw==y0
	# Without lifting, spread symmetrically; transition must wait for evidence.
	var gate=touch_pair(g,Vector2(414,371),Vector2(535,370));ok=ok and gate["kind"]=="hold"
	var pinch=touch_pair(g,Vector2(404,371),Vector2(545,370));ok=ok and pinch["kind"]=="multi_pinch" and not pinch.has("delta") and not pinch.has("twist")
	var anchor=plane_point(pinch["position"]);handle_gesture(pinch)
	ok=ok and zoom<z0 and yaw==y0 and plane_point(pinch["position"]).distance_to(anchor)<.002
	# Centroid jitter while expanding doesn't steer the view or patch the anchor.
	var next=touch_pair(g,Vector2(399,372),Vector2(551,370));ok=ok and next["kind"]=="multi_pinch" and next["position"]==pinch["position"]
	handle_gesture(next);var z1=zoom;var y1=yaw
	# Switch back to parallel movement without lifting either finger.
	gate=touch_pair(g,Vector2(409,372),Vector2(561,370));ok=ok and gate["kind"]=="hold"
	move=touch_pair(g,Vector2(419,372),Vector2(571,370));p0=pivot;handle_gesture(move)
	ok=ok and move["kind"]=="multi_pan" and pivot.distance_to(p0)>.001 and zoom==z1 and yaw==y1
	# An intentional pure twist remains possible, but cannot mix with pan/zoom.
	var c=Vector2(495,371);var axis=Vector2(76,-1)
	gate=touch_pair(g,c-axis.rotated(.16),c+axis.rotated(.16));ok=ok and gate["kind"]=="hold"
	var turn=touch_pair(g,c-axis.rotated(.32),c+axis.rotated(.32));p0=pivot;handle_gesture(turn)
	ok=ok and turn["kind"]=="multi_twist" and yaw!=y1 and zoom==z1 and pivot==p0
	g.release(1,c+axis.rotated(.32));ok=ok and g.release(0,c-axis.rotated(.32))["kind"]=="end"
	g.press(2,Vector2(80,80));ok=ok and g.release(2,Vector2(80.5,80))["kind"]=="tap"
	# A stationary second finger still permits a true pinch after pair timeout.
	g.press(0,Vector2(400,370));g.press(1,Vector2(500,370));g.drag(1,Vector2(520,370));var stationary=g.flush_multi(true)
	ok=ok and stationary["kind"]=="multi_pinch" and not stationary.has("delta")
	g.reset();g.press(0,Vector2(400,370));g.press(1,Vector2(500,370))
	var old_pitch=pitch;var old_yaw=yaw;var old_pivot=pivot;var old_zoom=zoom
	var tilt=touch_pair(g,Vector2(400,350),Vector2(500,350))
	ok=ok and tilt["kind"]=="multi_tilt" and not tilt.has("factor") and not tilt.has("delta")
	handle_gesture(tilt)
	ok=ok and pitch<old_pitch and yaw==old_yaw and pivot==old_pivot and zoom==old_zoom
	var down=touch_pair(g,Vector2(400,370),Vector2(500,370));handle_gesture(down)
	ok=ok and down["kind"]=="multi_tilt" and absf(pitch-old_pitch)<.001
	print("TOUCH_GESTURE_SMOKE ",ok," pan/pinch/twist/tilt isolated")
	get_tree().quit(0 if ok else 2)



func inspector_v3_smoke():
	set_process(false);LabShell.set_process(false);load_preset(1);await get_tree().process_frame
	LabShell.molecule_hover.set_touch_mode(false)
	get_window().content_scale_size=Vector2i(1280,800);await get_tree().process_frame
	var card=LabShell.molecule_hover;var target={"kind":"vessel","id":0};var sample=molecule_sample_for(target)
	var ok=not sample.is_empty()
	var names=["Water","Acetone","Glycerol","Ethanol","Phenol","Acetic acid","Sodium","Chloride","Carbonate","Nitrogen"]
	var fixture={"title":"Ten species","names":names,"amounts":[100.,8.,7.,6.,5.,4.,3.,2.,1.,.1],"phases":[0,0,0,0,0,0,0,0,0,2],"basis":"mmol"}
	card.set_sample(fixture);var before=card.builds
	var all_rows=card.row_count==10 and card.entries.size()==10
	print("INSPECTOR_ROWS ",card.row_count,"/",card.entries.size()," viewport ",get_viewport().get_visible_rect().size)
	fixture["amounts"][0]=99.;card.set_sample(fixture)
	ok=ok and all_rows and card.builds==before
	var formula=card.formula_for("Carbonate");ok=ok and formula=="CO"+char(8323)+char(178)+char(8315)
	var anchor=molecule_anchor_for(target);var click=camera.unproject_position(anchor)
	LabShell.inspect_target(self,target,click);await get_tree().process_frame
	ok=ok and LabShell.inspector_mode==1 and card.visible
	var p=card.position;LabShell.update_inspector(.01);ok=ok and p.distance_to(card.position)<1.
	LabShell.toggle_world_inspector();LabShell.update_inspector(.01);var initial=card.position;var initial_scale=card.scale.x
	zoom=zoom*.5;update_camera();LabShell.update_inspector(.01)
	var zoomed_scale=card.scale.x
	ok=ok and LabShell.inspector_mode==2 and card.position.distance_to(initial)<1. and card.scale.x==initial_scale
	LabShell.inspect_target(self,{},Vector2.ZERO);ok=ok and LabShell.inspector_mode==2
	LabShell.toggle_world_inspector();LabShell.inspect_target(self,target,click);ok=ok and LabShell.inspector_mode==0
	# Bounded snapshot update independent of frame rate. Each synthetic frame is
	# less than the polling interval; no pick/snapshot per pointer position.
	LabShell.inspect_target(self,target,click);var q=LabShell.sample_queries
	for _i in 120:LabShell.update_inspector(1./120.)
	var queried=LabShell.sample_queries-q;ok=ok and queried<=9 and queried>=5
	card.close_button.pressed.emit();ok=ok and LabShell.inspector_mode==0 and not card.visible
	# Fixed mobile sheet: passive selection does not consume scene gestures.
	card.set_touch_mode(true)
	var desktop_ok=ok;ok=true
	for dims in [Vector2i(390,844),Vector2i(844,390),Vector2i(320,480)]:
		get_window().content_scale_size=dims
		await get_tree().process_frame
		LabShell.hide_touch_summary();LabShell.inspect_target(self,target,click,false,true)
		for i in 3:
			await get_tree().process_frame;card.position_pinned(Vector2(dims))
		ok=ok and LabShell.inspector_mode==3 and not card.is_interactive() and card.mouse_filter==Control.MOUSE_FILTER_IGNORE and card.scroll.mouse_filter==Control.MOUSE_FILTER_IGNORE
		ok=ok and not LabShell.pointer_over_shell(card.get_global_rect().get_center()) and not card.close_button.visible and card.action_buttons.is_empty() and card.position.x>=7. and card.position.x+card.size.x<=dims.x and card.position.y>0. and card.position.y+card.size.y<=dims.y
		LabShell.inspect_target(self,target,click,false,true)
		for i in 3:
			await get_tree().process_frame;card.position_pinned(Vector2(dims))
		ok=ok and LabShell.inspector_mode==1 and card.is_interactive() and card.close_button.visible and card.action_buttons.has("heat") and LabShell.pointer_over_shell(card.get_global_rect().get_center())
		ok=ok and card.position.x>=7. and card.position.x+card.size.x<=dims.x and card.position.y>=8. and card.position.y+card.size.y<=dims.y and card.scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_AUTO
		print("INSPECTOR_LAYOUT ",dims," rect=",card.get_global_rect()," ok=",ok)
		LabShell.hide_touch_summary()
	ok=ok and desktop_ok
	print("INSPECTOR_V3 ",ok," rows=",all_rows," reused=",before," formula=",formula," queries_per_second=",queried," scale=",initial_scale,"->",zoomed_scale)
	get_tree().quit(0 if ok else 2)


func bench_smoke():
	set_process(false)
	load_preset(12)
	await get_tree().process_frame;await get_tree().process_frame
	var board=nodes[0]["heater"];var ok=board.visible and not board.heat_on and not board.stir_on
	var mouse_point=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(42,65))))
	ok=ok and equipment_hit(mouse_point)==Vector2i(0,BENCH_CONTROLS.HEAT_BUTTON)
	var ev=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.position=mouse_point;ev.pressed=true
	_unhandled_input(ev);ev.pressed=false;_unhandled_input(ev)
	ok=ok and row_for(0)["heat"] and is_equal_approx(float(row_for(0)["target"]),25.)
	var slider_a=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(90,103))))
	var slider_b=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(152,103))))
	handle_gesture({"kind":"begin","position":slider_a})
	handle_gesture({"kind":"drag","position":slider_b,"delta":slider_b-slider_a})
	handle_gesture({"kind":"end","position":slider_b})
	ok=ok and absf(float(row_for(0)["source_target"])-156.)<=1. and absf(float(row_for(0)["target"])-float(row_for(0)["temp_limit"]))<=1.
	var stir_pt=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(222,65))))
	handle_gesture({"kind":"begin","position":stir_pt});handle_gesture({"kind":"tap","position":stir_pt})
	ok=ok and float(row_for(0)["stir"])>.0
	var stir_slider=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(340,103))))
	handle_gesture({"kind":"begin","position":stir_slider});handle_gesture({"kind":"tap","position":stir_slider})
	ok=ok and float(row_for(0)["stir"])>=.9
	handle_gesture({"kind":"begin","position":stir_pt});handle_gesture({"kind":"tap","position":stir_pt})
	ok=ok and is_zero_approx(float(row_for(0)["stir"])) and board.visible
	handle_gesture({"kind":"begin","position":stir_pt});handle_gesture({"kind":"tap","position":stir_pt})
	ok=ok and float(row_for(0)["stir"])>=.9
	ev.pressed=true;_unhandled_input(ev);ev.pressed=false;_unhandled_input(ev)
	ok=ok and not row_for(0)["heat"] and board.setpoint>=74. and board.visible
	var old_pos:Vector3=board.global_position
	nodes[0]["root"].position.x+=1.2;positions[0]=nodes[0]["root"].position
	ok=ok and is_equal_approx(board.global_position.x-old_pos.x,1.2)
	mouse_point=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(42,65))))
	ok=ok and equipment_hit(mouse_point)==Vector2i(0,BENCH_CONTROLS.HEAT_BUTTON)
	ev.position=mouse_point;ev.pressed=true;_unhandled_input(ev);ev.pressed=false;_unhandled_input(ev)
	ok=ok and row_for(0)["heat"] and float(row_for(0)["target"])>=74.
	load_preset(1)
	await get_tree().process_frame;await get_tree().process_frame
	var sprite:Sprite3D=note_visuals[0]
	ok=ok and sprite.billboard==BaseMaterial3D.BILLBOARD_DISABLED and sprite.global_basis.z.dot(Vector3.UP)>.999 and sprite.position.y<.03
	var rect:Rect2=note_actions[0].get_global_rect()
	var pt=rect.get_center()-Vector2(note_viewports[0].size)*.5
	var point=camera.unproject_position(sprite.to_global(Vector3(pt.x*sprite.pixel_size,-pt.y*sprite.pixel_size,0.)))
	ok=ok and note_hit(point)==Vector2i(0,2)
	world_tap(point,false)
	for i in 20:advance_flow(.05);world.step(.05)
	for i in 80:world.step(.25)
	refresh_world(true)
	ok=ok and notes[0]["done"] and float(row_for(0)["ph"])<5.
	print("BENCH_SMOKE ",ok," target/stir move checks; note pH=",row_for(0)["ph"])
	get_tree().quit(0 if ok else 2)


func layered_liquid_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.LAYERED_SHOWCASE);await get_tree().process_frame
	var ok=active_preset==PRESETS.LAYERED_SHOWCASE and nodes.size()==2
	ok=ok and int(row_for(0).get("kind",-1))==7 and nodes[0]["layered_visual"].last_count>2
	ok=ok and not nodes[0]["liquid"].visible and nodes[0]["height"]>5.
	var m0=float(row_for(1).get("dispersed_pct",-1.))
	var start_a=world.equipment(0,false,25.,1.,true);var start_b=world.equipment(1,false,25.,1.,true)
	ok=ok and m0>=0. and start_a and start_b
	for i in 600:world.step(.2)
	refresh_world(true)
	var d=row_for(1);var stirred=float(d.get("dispersed_pct",-1.));ok=ok and stirred>m0+10.
	var stop_a=world.equipment(0,false,25.,0.,true);var stop_b=world.equipment(1,false,25.,0.,true)
	ok=ok and stop_a and stop_b
	for i in 300:world.step(2.)
	refresh_world(true)
	ok=ok and float(row_for(1).get("dispersed_pct",100.))<stirred
	var snap:Dictionary=world.scenario_snapshot();ok=ok and snap["vessels"][0].has("layered")
	var topology=capture_experiment_scene();var restore=prepare_experiment_scene(topology)
	ok=ok and not restore.has("error")
	print("LAYERED_LIQUID_SMOKE ",ok," stirred=",stirred," settled=",row_for(1).get("dispersed_pct",-1.)," layers=",nodes[0]["layered_visual"].last_count)
	get_tree().quit(0 if ok else 1)
func layer_smoke():
	set_process(false);await get_tree().process_frame
	var ok=layer_rows.size()==LAYERS.size() and layer_rail.visible
	for i in LAYERS.size():
		layer_rows[i].pressed.emit();ok=ok and layer_rail.visible and view_layer==i and layer_rows[i].button_pressed and layer_rows[i].icon==ICON.icon(LAYER_ICONS[i])
	print("LAYER_SELECTOR_SMOKE ",ok," modes=",layer_rows.size())
	get_tree().quit(0 if ok else 2)

func field_smoke():
	set_process(false);load_preset(12);world.equipment(0,true,80.,0.,true);set_layer(3)
	for _i in 20:world.step(.1)
	refresh_world(true)
	var n=nodes[0];var transport:Dictionary=n["transport"]
	var ts:PackedFloat32Array=transport.get("temperatures",PackedFloat32Array())
	var flux:PackedFloat32Array=transport.get("heat_flux",PackedFloat32Array())
	var ok=ts.size()==8 and flux.size()==7 and ts[0]>ts[7]+1. and flux[0]>0.
	ok=ok and n["fluid_mat"].get_shader_parameter("field_active")==true and n["field_arrows"].visible
	print("FIELD_HEAT ",ts," flux W ",flux)
	load_preset(3);world.dose(0,"Acetic acid",0,.1);world.step(.1);set_layer(2);refresh_world(true)
	transport=nodes[0]["transport"];flux=transport.get("species_flux",PackedFloat32Array())
	ok=ok and flux.size()==7 and flux[6]<0. and str(transport.get("species",""))=="Acetic acid"
	ok=ok and nodes[0]["fluid_mat"].get_shader_parameter("field_active")==true
	print("FIELD_PH ",transport)
	load_preset(7);set_layer(4);world.closure(0,0);world.step(.1);refresh_world(true);update_hose_motion(.1)
	var hose=hose_nodes["0:1-1:0"];var d=row_for(0)
	ok=ok and float(d["ambient_flow"])>0. and float(d["pressure"])>0. and nodes[0]["gas"].visible
	world.step(.1);refresh_world(true);update_hose_motion(.1)
	ok=ok and hose["sleeve"].visible and hose["sleeve"].material_override.get_shader_parameter("pressure_mode")==true
	print("SANDBOX_FIELD ",ok)
	get_tree().quit(0 if ok else 2)

func open_tray_smoke():
	set_process(false);LabShell.set_process(false);clear_lab()
	var a=place_vessel(8,Vector3.ZERO);var b=place_vessel(0,Vector3(3.9,0,0));var c=place_vessel(0,Vector3(-3.9,0,0))
	world.dose(a,"Water",0,300./world.molar_volume("Water"));world.closure(b,0);world.closure(c,0);refresh_world(true)
	var n=nodes[a];var ok=int(row_for(a)["closure"])==0 and not world.closure(a,1) and not world.closure(a,2) and not world.connect_ports(a,0,b,0)
	ok=ok and not n["cap"].visible and not n["vent"].visible and not n["port_stoppers"][0].visible and not n["port_stoppers"][1].visible and n["port_stoppers"][2].visible and n["port_stoppers"][3].visible
	ok=ok and PORT_GEOMETRY.validate(n["port_mounts"]) and n["port_mounts"][2].seat.y<n["level"] and n["port_mounts"][3].seat.y<n["level"]
	ok=ok and world.connect_ports(a,2,c,3) and world.connect_ports(a,3,b,2);refresh_world(true)
	var state=capture_experiment_scene();var prepared=prepare_experiment_scene(state);ok=ok and not prepared.has("error")
	ok=ok and hose_nodes.size()==2
	for hose in hose_nodes.values():ok=ok and not hose["tube"].get_meta("hose_blocked",false)
	world.pump(0,10.);world.pump(1,10.)
	for i in 12:world.step(.12)
	refresh_world(true);var flows:PackedFloat32Array=world.link_flows();ok=ok and flows.size()==4 and flows[1]>0. and flows[3]>0. and float(row_for(b)["liquid_ml"])>1. and float(row_for(c)["liquid_ml"])>1.
	print("OPEN_TRAY_SMOKE ",ok," mounts=",n["port_mounts"].size()," level=",n["level"]," cap=",n["cap"].visible," flows=",flows)
	get_tree().quit(0 if ok else 1)

func port_smoke():
	clear_lab()
	var ids:Array[int]=[]
	for k in range(5):ids.append(place_vessel(k,Vector3((k-2)*3.1,0.,0.)))
	var ok=true;var err=0.
	for id in ids:
		var n=nodes[id];var mounts=n["port_mounts"]
		ok=ok and PORT_GEOMETRY.validate(mounts)
		for i in mounts.size():
			var m=mounts[i];var t=port_transform(id,i)
			err=maxf(err,t.origin.distance_to(n["ports"][i].global_position))
			if n["port_fittings"][i]!=null:
				var fitting:MeshInstance3D=n["port_fittings"][i]
				err=maxf(err,Vector3(fitting.get_meta("mount_tip")).distance_to(m.origin))
				ok=ok and Vector3(fitting.get_meta("mount_axis")).dot(m.axis)>.9999 and absf(float(fitting.get_meta("mount_radius"))-m.radius)<.0001 and fitting.mesh.get_surface_count()==1
			else:
				var sign=-1. if i==0 else 1.
				err=maxf(err,m.origin.distance_to(PORT_GEOMETRY.condenser_point(sign*PORT_GEOMETRY.CONDENSER_CORE_LENGTH*.5)))
				ok=ok and m.axis.dot(PORT_GEOMETRY.condenser_axis()*sign)>.9999
	# Connect a real in/out scenario and all additional vessel kinds.
	ok=ok and world.connect_ports(ids[1],1,ids[4],0)
	ok=ok and world.connect_ports(ids[4],3,ids[3],2)
	ok=ok and world.connect_ports(ids[0],0,ids[2],0)
	refresh_world(true)
	for attempt in range(2):
		if attempt==1:
			# Model local port axes must follow rotations and translations.
			for k in ids.size():
				nodes[ids[k]]["root"].rotation.y=float(k)*.47
				nodes[ids[k]]["root"].position+=Vector3(.34,0.,.20*float(k))
			refresh_links()
		for key in hose_nodes:
			var fields=key.split("-");var ap=fields[0].split(":");var bp=fields[1].split(":")
			var a=port_transform(int(ap[0]),int(ap[1]));var b=port_transform(int(bp[0]),int(bp[1]));var n=hose_nodes[key]
			var pts:PackedVector3Array=n["tube"].get_meta("hose_spine")
			ok=ok and pts.size()>3
			if pts.size()<4:continue
			err=maxf(err,maxf(pts[0].distance_to(a.origin),pts[-1].distance_to(b.origin)))
			ok=ok and (pts[1]-pts[0]).normalized().dot(a.basis.y)>.9999 and (pts[-2]-pts[-1]).normalized().dot(b.basis.y)>.9999
			ok=ok and n["a"].basis.y.dot(a.basis.y)>.9999 and n["b"].basis.y.dot(b.basis.y)>.9999
			var cached:Mesh=n["tube"].mesh
			refresh_links();ok=ok and n["tube"].mesh==cached
	# A non-endpoint obstacle entering the route invalidates the geometry
	# cache; both new curved paths and matching flow sleeve are checked.
	clear_lab()
	var a_id=place_vessel(0,Vector3(-3.,0.,0.));var b_id=place_vessel(0,Vector3(3.,0.,0.))
	var obstacle_id=place_vessel(0,Vector3(0.,0.,3.))
	ok=ok and world.connect_ports(a_id,3,b_id,2);refresh_world(true)
	var hose= hose_nodes.values()[0];var cached:Mesh=hose["tube"].mesh
	var direct:PackedVector3Array=hose["tube"].get_meta("hose_spine")
	nodes[obstacle_id]["root"].position=Vector3.ZERO;refresh_links()
	var routed:PackedVector3Array=hose["tube"].get_meta("hose_spine")
	var ta=port_transform(a_id,3);var tb=port_transform(b_id,2)
	var obs=HOSE.ROUTER.expanded(physical_hose_obstacles(),PORT_GEOMETRY.HOSE_RADIUS)
	var ca=HOSE.ROUTER.escape(ta.origin,ta.basis.y,a_id,obs,PORT_GEOMETRY.HOSE_RADIUS)
	var cb=HOSE.ROUTER.escape(tb.origin,tb.basis.y,b_id,obs,PORT_GEOMETRY.HOSE_RADIUS)
	ok=ok and not HOSE.ROUTER.clear_path(direct,obs,[ca,cb],.08+PORT_GEOMETRY.HOSE_RADIUS)
	ok=ok and routed.size()>3 and HOSE.ROUTER.clear_path(routed,obs,[ca,cb],.08+PORT_GEOMETRY.HOSE_RADIUS) and hose["tube"].mesh!=cached
	print("PORT_ROUTE direct=",HOSE.ROUTER.length(direct)," bent=",HOSE.ROUTER.length(routed)," points=",routed.size()," ok=",ok)
	cached=hose["tube"].mesh;refresh_links();ok=ok and hose["tube"].mesh==cached
	nodes[obstacle_id]["root"].position=Vector3(0.,0.,3.);refresh_links()
	ok=ok and hose["tube"].mesh!=cached and not hose["tube"].get_meta("hose_blocked",false)
	# An overlapping separate obstacle can cover the socket completely. The
	# simulation link remains, but no hose is drawn through that obstruction.
	nodes[obstacle_id]["root"].position=ta.origin-Vector3.UP*.70;refresh_links()
	ok=ok and hose["tube"].get_meta("hose_blocked",false) and not hose["valve"]["root"].visible and world.links().size()==5
	nodes[obstacle_id]["root"].position=Vector3(0.,0.,3.);refresh_links();ok=ok and not hose["tube"].get_meta("hose_blocked",false)
	# Restore the normal distillation preset, including source and receiver.
	load_preset(5);ok=ok and hose_nodes.size()==2
	for link in hose_nodes.values():ok=ok and not link["tube"].get_meta("hose_blocked",false)
	var drain:PackedVector3Array=hose_nodes["1:3-2:2"]["tube"].get_meta("hose_spine")
	var highest_rise=0.
	for i in range(1,drain.size()):highest_rise=maxf(highest_rise,drain[i].y-drain[i-1].y)
	var expected_level=GEOM.level(nodes[2]["profile"],100./250.)
	ok=ok and drain.size()>3 and highest_rise<.0001 and drain[-1].y>expected_level+.05
	print("PORT_GRAVITY_DRAIN upward step=",highest_rise," head=",drain[0].y-drain[-1].y," receiver inlet=",drain[-1].y," expected fill=",expected_level)
	ok=ok and err<.0001
	# Actual graph link membership controls individual seals, independently
	# of the open atmosphere vent. Every supported kind has four sockets.
	load_preset(PRESETS.CONNECTED)
	var occupied:Dictionary={};var actual:PackedFloat32Array=world.links()
	for j in range(0,actual.size(),5):occupied[Vector2i(int(actual[j]),int(actual[j+1]))]=true;occupied[Vector2i(int(actual[j+2]),int(actual[j+3]))]=true
	for id in nodes:
		ok=ok and nodes[id]["port_stoppers"].size()==4
		for p in 4:ok=ok and nodes[id]["port_stoppers"][p].visible==(not occupied.has(Vector2i(id,p)))
	var a=int(actual[0]);var pa=int(actual[1]);var b=int(actual[2]);var pb=int(actual[3])
	world.disconnect_link(0);refresh_links();ok=ok and nodes[a]["port_stoppers"][pa].visible and nodes[b]["port_stoppers"][pb].visible
	ok=ok and world.connect_ports(a,pa,b,pb);refresh_links();ok=ok and not nodes[a]["port_stoppers"][pa].visible and not nodes[b]["port_stoppers"][pb].visible
	var scene=capture_experiment_scene();ok=ok and restore_experiment_scene(scene).is_empty() and not nodes[a]["port_stoppers"][pa].visible
	choose_vessel(b);remove_selected();ok=ok and nodes[a]["port_stoppers"][pa].visible
	load_preset(PRESETS.CONNECTED);ok=ok and not nodes[0]["port_stoppers"][1].visible and int(row_for(4)["closure"])==0 and nodes[4]["port_stoppers"][1].visible
	print("SANDBOX_PORTS ",ok," max_error=",err," all five models, rotation, exact axes, cached sleeves/fittings")
	get_tree().quit(0 if ok else 1)

func surface_smoke():
	set_process(false);load_preset(5);set_layer(SURFACE.LAYER)
	var ok=world.gravity_drain_state(1)==1 and layer_rows.size()==8
	world.equipment(0,true,80.,.3,true)
	for i in 320:world.step(.5)
	refresh_world(true)
	var hot:PackedFloat32Array=world.surface_wall(0);var condenser:PackedFloat32Array=world.surface_wall(1);var cold:PackedFloat32Array=world.surface_wall(2)
	var hose:PackedFloat32Array=world.surface_hose(0)
	ok=ok and Array(hot).max()>40. and Array(hot).max()>Array(cold).max() and condenser[0]>condenser[7] and world.snapshots()[2]["liquid_ml"]>0.
	ok=ok and nodes[0].get("surface_active",false) and nodes[1].get("surface_active",false)
	for h in hose_nodes.values():ok=ok and h.get("surface_active",false)
	print("SURFACE_WALL ",hot," condenser=",condenser," receiver=",cold," hose=",hose," drain=",world.gravity_drain_state(1)," receiver_mL=",world.snapshots()[2]["liquid_ml"])
	set_layer(0);ok=ok and not nodes[0].get("surface_active",true)
	print("SANDBOX_SURFACE ",ok)
	get_tree().quit(0 if ok else 2)


func flow_inspector_smoke():
	set_process(false);load_preset(0);var id=place_vessel(0,Vector3.ZERO)
	world.dose(id,"Carbon dioxide",2,5.);world.closure(id,0);world.step(.2);set_layer(5);refresh_world(true)
	var vent=molecule_sample_for({"kind":"vent","id":id})
	var groups=FLOW_INSPECT.rate_groups(vent);var ok=groups.size()==2 and groups[0]["direction"]=="IN" and groups[1]["direction"]=="OUT"
	var co2_out=false;var nitrogen_in=false
	for e in FLOW_INSPECT.rows_from(vent):
		if e["key"]=="Carbon dioxide" and e["direction"]=="OUT":co2_out=true
		if e["key"]=="Nitrogen" and e["direction"]=="IN":nitrogen_in=true
	ok=ok and co2_out and nitrogen_in
	var card=LabShell.molecule_hover;card.set_sample(vent);ok=ok and card.row_count==vent["amounts"].size()
	var builds=card.builds;card.set_sample(vent);ok=ok and card.builds==builds
	var near=molecule_sample_for({"kind":"nearfield","id":id,"cell":52})
	ok=ok and near["basis"].begins_with("mmol,") and near["flow_samples"][0]["basis"]=="mmol/s" and near["flow_samples"][0]["flow_label"].contains("not cell-local")
	card.set_sample(near);ok=ok and card.row_count==near["amounts"].size()+near["flow_samples"][0]["amounts"].size()
	var vessel=molecule_sample_for({"kind":"vessel","id":id});ok=ok and vessel["flow_samples"][0]["amounts"].size()==vent["amounts"].size()
	print("FLOW_CO2 ",ok," IN/OUT ",vent["directions"]," names=",vent["names"]," rates=",vent["amounts"])
	world.closure(id,1);refresh_world(true);var shut=molecule_sample_for({"kind":"vent","id":id});ok=ok and shut["amounts"].is_empty() and shut["flow_status"]=="closed"
	load_preset(5);run_note(0);set_layer(5)
	for _i in 80:world.step(.25)
	refresh_world(true)
	var left=molecule_sample_for({"kind":"link","link":"0:1-1:0","ref":0});var right=molecule_sample_for({"kind":"link","link":"0:1-1:0","ref":1})
	ok=ok and left["amounts"].size()>0 and left["amounts"].size()==right["amounts"].size() and left["flow_label"]!=right["flow_label"]
	for i in left["keys"].size():
		var reversed="OUT" if left["directions"][i]=="IN" else "IN"
		var found=false
		for j in right["keys"].size():
			if left["keys"][i]==right["keys"][j] and left["phases"][i]==right["phases"][j] and right["directions"][j]==reversed and is_equal_approx(float(left["amounts"][i]),float(right["amounts"][j])):found=true
		ok=ok and found
	var condenser=molecule_sample_for({"kind":"condenser","id":1});ok=ok and condenser["directions"].has("IN") and condenser["directions"].has("G->L")
	print("FLOW_CONDENSER ",ok," ",condenser["directions"]," ",condenser["names"]," ",condenser["amounts"])
	toggle_valve(0);var closed=molecule_sample_for({"kind":"link","link":"0:1-1:0","ref":0,"valve":true})
	card.set_sample(closed);ok=ok and closed["flow_status"]=="closed" and card.row_count==0 and card.phase_headers.has("flow/0/status")
	var entries=[]
	for i in 12:entries.append({"key":"Synthetic %d"%i,"phase":i%3,"direction":"IN" if i%2==0 else "OUT","q":float(i+1)})
	entries.append({"key":"Water","phase":2,"direction":"IN","q":3.});entries.append({"key":"Water","phase":2,"direction":"OUT","q":3.})
	var fixture=FLOW_INSPECT.aggregate(entries,"All flows","Fixture")
	card.set_sample(fixture);ok=ok and card.row_count<=14 and fixture["directions"].size()==14
	# Oversized synthetic mixture is bounded; every omitted species is accessible through the full inspector.
	ok=ok and (card.row_count==14 or (card.overflow_button.visible and card.overflow_button.text.begins_with("+%d "%(14-card.row_count))))
	ok=ok and card.section_columns["IN"]!=card.section_columns["OUT"] and card.phase_headers.has("flow/IN/2") and card.phase_headers.has("flow/OUT/2")
	for g in FLOW_INSPECT.rate_groups(fixture):
		for i in range(1,g["ids"].size()):ok=ok and fixture["amounts"][g["ids"][i-1]]>=fixture["amounts"][g["ids"][i]]
	print("SANDBOX_FLOW_INSPECTOR ",ok," rows=",card.row_count," directions=",FLOW_INSPECT.rate_groups(fixture).size()," closed=",closed["flow_status"])
	get_tree().quit(0 if ok else 2)


func card_actions_smoke():
	set_process(false);load_preset(1);await get_tree().process_frame
	var card=LabShell.molecule_hover;var target={"kind":"vessel","id":0};var pt=camera.unproject_position(nodes[0]["root"].position+Vector3.UP)
	LabShell.inspect_target(self,target,pt,true)
	var ok=LabShell.inspector_mode==1 and card.action_buttons.has("add") and card.action_buttons.has("air") and card.action_buttons.has("heat") and card.action_buttons.has("stir")
	world.equipment(0,false,25.,0.,true);refresh_world(true);LabShell.refresh_card(self,target)
	card.change_equipment_value("heat",sqrt(86./200.));card.change_equipment_value("stir",.25)
	card.action_buttons["heat"].pressed.emit();card.action_buttons["stir"].pressed.emit()
	refresh_world(false);var control=row_for(0)
	ok=ok and bool(control["heat"]) and float(control["target"])>80. and float(control["target"])<=95. and float(control["stir"])>.05 and float(control["stir"])<.2
	card.action_buttons["heat"].pressed.emit();card.action_buttons["stir"].pressed.emit()
	var pose=capture_experiment_scene()["poses"][0];ok=ok and float(pose["heat_setpoint"])>80. and float(pose["stir_setting"])<.2 and not bool(row_for(0)["heat"])
	var stored=JSON.parse_string(JSON.stringify(capture_experiment_scene(),"",true,true));var saved_pose=stored["poses"][0]
	# Check the same schema restores off settings without turning equipment on.
	ok=ok and restore_experiment_scene(stored).is_empty()
	var restored_board=nodes[0]["heater"];ok=ok and is_equal_approx(restored_board.setpoint,float(saved_pose["heat_setpoint"])) and is_equal_approx(restored_board.stir_setting,float(saved_pose["stir_setting"])) and not bool(row_for(0)["heat"]) and float(row_for(0)["stir"])==0.
	LabShell.inspect_target(self,target,pt,true)
	print("CARD_EQUIPMENT ",ok," target=",control["target"]," stir=",control["stir"]," saved=",pose["heat_setpoint"])
	var old=int(row_for(0)["closure"]);card.action_buttons["air"].pressed.emit();refresh_world(true)
	ok=ok and int(row_for(0)["closure"])!=old and LabShell.inspector_mode==1
	card.action_buttons["add"].pressed.emit();ok=ok and LabShell.inspector_mode==0 and mobile_drawer==1 and left_panel.visible
	load_preset(11);LabShell.inspect_target(self,target,pt,true)
	ok=ok and card.action_buttons.has("pour") and card.action_buttons.has("connect")
	card.action_buttons["pour"].pressed.emit();ok=ok and tool==2 and pour_source==0 and LabShell.inspector_mode==0
	set_tool(0);LabShell.inspect_target(self,target,pt,true);card.action_buttons["connect"].pressed.emit();ok=ok and tool==1 and LabShell.inspector_mode==0
	load_preset(5);var link={"kind":"link","link":"0:1-1:0","ref":0,"valve":true}
	LabShell.inspect_target(self,link,pt,true);var open=world.link_valves()[0]
	ok=ok and card.action_buttons.has("valve") and card.action_buttons.has("disconnect")
	card.action_buttons["valve"].pressed.emit();ok=ok and world.link_valves()[0]!=open and LabShell.inspector_mode==1
	card.action_buttons["disconnect"].pressed.emit();ok=ok and not hose_nodes.has("0:1-1:0") and LabShell.inspector_mode==0
	# The preset control has one entry for every editable experiment, no copied
	# Labs panel; the persistent mode rail owns exactly one button per layer.
	ok=ok and scenario_ui!=null and scenario_ui.entries.filter(func(e):return e["type"]=="preset").size()==PRESETS.VISIBLE.size() and layer_rows.size()==LAYERS.size() and layer_rail.visible
	print("SANDBOX_CARD_ACTIONS ",ok," presets=",preset_select.item_count," modes=",layer_rows.size())
	get_tree().quit(0 if ok else 2)

func jet_hit(point:Vector2,touch=false,surface:Variant=null)->int:
	if not is_instance_valid(jet_foil):return 0
	if surface==null:surface=physical_ray_pick(point)
	var hit=jet_foil.hit_info(camera,point,touch)
	if hit.x==0.:return 0
	if not surface.is_empty() and str(surface.get("kind","")) not in ["jetfoil","jetpump"] and float(surface["distance"])+.05<hit.y:return 0
	return int(hit.x)
func jet_begin(point:Vector2,touch=false)->bool:
	var hit=jet_hit(point,touch)
	if hit in [1,3,5]:jet_control=hit;jet_control_anchor=point;return true
	if hit==2:jet_drag=true;jet_foil.begin_drag(camera,point);return true
	if hit==4:jet_power_drag=true;jet_foil.change_power(world,camera,point);return true
	return false
func jet_finish(point:Vector2):
	if is_instance_valid(jet_foil):
		if jet_power_drag:jet_foil.change_power(world,camera,point)
		elif jet_control in [1,3] and point.distance_to(jet_control_anchor)<12. and jet_hit(point,jet_touch)==jet_control:
			if jet_control==1:jet_foil.toggle(world)
			else:jet_foil.reverse(world)
			jet_foil.refresh(world,view_layer)
	jet_drag=false;jet_power_drag=false;jet_control=0
func jet_smoke():
	set_process(false)
	var idx=-1
	for i in presets.size():
		if presets[i].get("jet_foil",false) and not presets[i].get("showcase",false):idx=i;break
	var ok=idx>=0
	if ok:
		load_preset(idx);ok=is_instance_valid(jet_foil)
		run_note(0)
		for i in 150:world.step(.1)
		refresh_world(false)
		var hot:Dictionary=world.jet_snapshot()
		var t:PackedFloat32Array=hot["foil"];var center=t[40];var edge=t[0]
		ok=ok and center>edge+.1 and center>26. and absf(hot["balance_j"])<.000001 and jet_foil.foil.material_override==jet_foil.thermal_mat
		world.jet_move(.2,.07,0.);world.step(.1);var outside:Dictionary=world.jet_snapshot()
		ok=ok and absf(outside["plate_power"])<.000001
		run_note(1)
		for i in 300:world.step(.1)
		var cold:Dictionary=world.jet_snapshot()
		ok=ok and cold["foil"][40]<center and absf(cold["balance_j"])<.000001
		print("SANDBOX_JET ",ok," center=",center," edge=",edge," cooled=",cold["foil"][40]," energy_err=",hot["balance_j"])
	get_tree().quit(0 if ok else 2)

func pick_smoke():
	set_process(false);load_preset(5);await get_tree().process_frame;LabShell.compact_layout=false
	var ok=true;var negatives=0;var positives=0
	# The old tall condenser AABB includes large empty space above the glass
	# and between the stand legs. Verify real misses inside those old bounds.
	for id in nodes:
		var n:Dictionary=nodes[id];var r=float(n["radius"]);var p:Vector3=n["root"].position
		var old=AABB(p+Vector3(-r,0,-r),Vector3(2*r,float(n["height"])+.5,2*r))
		for y in [0.35,0.65,0.9]:
			for x in [-.94,.94]:
				var point=camera.unproject_position(p+Vector3(x*r,y*float(n["height"]),0.))
				if old.intersects_ray(camera.project_ray_origin(point),camera.project_ray_normal(point))!=null and physical_ray_pick(point).is_empty():
					negatives+=1;ok=ok and molecule_target_at(point).is_empty()
		# Physical mesh centers projected through a visible surface yield hits.
		for m in n["hose_obstacles"]:
			if not m.is_visible_in_tree():continue
			var point=camera.unproject_position(m.global_transform*m.mesh.get_aabb().get_center())
			if not physical_ray_pick(point).is_empty():positives+=1
	var condenser=nodes[1]["root"];var before:Vector3=condenser.position
	condenser.position+=Vector3(0.,0.,1.5);condenser.rotation.y=.35
	var center=camera.unproject_position(condenser.to_global(PORT_GEOMETRY.CONDENSER_CENTER))
	var moved=physical_ray_pick(center)
	ok=ok and not moved.is_empty() and moved.get("id",-1)==1 and negatives>0 and positives>0
	condenser.position=before;condenser.rotation.y=0.;refresh_links(true)
	print("SANDBOX_PICK ",ok," empty_old_bounds=",negatives," visible_hits=",positives," transformed=",moved.get("id",-1))
	get_tree().quit(0 if ok else 2)


func workspace_smoke():
	set_process(false);LabShell.set_process(false);load_preset(1);LabShell.compact_layout=false;apply_compact(false);await get_tree().process_frame
	var ok=not left_panel.visible and not right_panel.visible and workbench_toggle.visible and not mobile_dock.visible
	var target={"kind":"vessel","id":0};var pt=camera.unproject_position(nodes[0]["root"].position+Vector3.UP)
	LabShell.inspect_target(self,target,pt)
	var card=LabShell.molecule_hover
	ok=ok and card.action_grid.visible and not card.action_buttons.is_empty()
	LabShell.toggle_inspector_actions();ok=ok and card.action_buttons.has("controls") and card.action_buttons.has("add")
	LabShell.hide_touch_summary()
	var right=InputEventMouseButton.new();right.button_index=MOUSE_BUTTON_RIGHT;right.position=pt;right.pressed=true;_unhandled_input(right)
	right.pressed=false;_unhandled_input(right)
	ok=ok and LabShell.inspector_actions_open and card.action_grid.visible and not right_dragged
	LabShell.hide_touch_summary();right.pressed=true;_unhandled_input(right)
	var old_yaw=yaw;var motion=InputEventMouseMotion.new();motion.button_mask=MOUSE_BUTTON_MASK_RIGHT;motion.position=pt+Vector2(20.,0.);motion.relative=Vector2(20.,0.);_unhandled_input(motion)
	right.pressed=false;right.position=motion.position;_unhandled_input(right)
	ok=ok and right_dragged and yaw!=old_yaw and LabShell.inspector_mode==0
	LabShell.inspect_target(self,target,pt,true)
	card.action_buttons["controls"].pressed.emit();ok=ok and right_panel.visible and not left_panel.visible and inspector_tabs.current_tab==0
	var original=bool(row_for(0)["react"]);reaction.set_pressed(not original);ok=ok and bool(row_for(0)["react"])!=original
	show_drawer(-1);ok=ok and not right_panel.visible
	LabShell.inspect_target(self,target,pt,true);card.action_buttons["add"].pressed.emit();ok=ok and left_panel.visible and not right_panel.visible and mobile_drawer==1
	workbench_toggle.pressed.emit()
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	ok=ok and not left_panel.visible
	workbench_toggle.pressed.emit()
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	ok=ok and left_panel.visible and workspace_open
	begin_place(0)
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	ok=ok and not left_panel.visible and placement==0 and tool_cancel.visible
	tool_cancel.pressed.emit();ok=ok and placement<0 and not tool_cancel.visible
	set_rate(3.25);ok=ok and is_equal_approx(rate,3.25) and is_equal_approx(rate_box.value,3.25)
	set_rate(99.);ok=ok and rate==MAX_RATE;reset_button.pressed.emit();ok=ok and rate==1.
	load_preset(11);LabShell.inspect_target(self,target,pt,true);ok=ok and card.action_buttons.has("pour") and card.action_buttons.has("connect")
	card.action_buttons["pour"].pressed.emit();ok=ok and tool==2 and not right_panel.visible and not left_panel.visible
	set_tool(0);LabShell.inspect_target(self,target,pt,true);card.action_buttons["controls"].pressed.emit();remove_selected();ok=ok and not nodes.has(0)
	load_preset(1);LabShell.compact_layout=true;apply_compact(true);await get_tree().process_frame
	ok=ok and drawer_buttons.size()==2 and mobile_dock.visible and not workbench_toggle.visible and not left_panel.visible and not right_panel.visible
	print("SANDBOX_WORKSPACE ",ok)
	get_tree().quit(0 if ok else 2)

func layer_scrub_smoke():
	set_process(false);LabShell.set_process(false);await get_tree().process_frame
	var initial=view_layer;var rail=layer_rail
	var a=layer_rows[1].get_global_rect().get_center();var b=layer_rows[5].get_global_rect().get_center()
	var ok=not world_area(a) and not world_area(b) and layer_rows[1].text.is_empty() and layer_rows[5].text.is_empty()
	rail.hover_at(a);rail._process(.12);ok=ok and view_layer==initial and rail.shown_candidate==1 and rail.reveal[1]>.8 and rail.reveal[0]>.8 and rail.reveal[4]>.8 and rail.panels[1].get_child(0).get_theme_color("font_color")==Color("ffd065")
	rail.hover_at(Vector2.ZERO);rail._process(.3);ok=ok and view_layer==initial
	ok=ok and rail.begin_scrub(11,a) and rail.candidate==1
	ok=ok and rail.drag_scrub(11,b) and rail.candidate==5 and view_layer==initial
	rail._process(.12);ok=ok and rail.shown_candidate==5 and rail.reveal[5]>.8
	ok=ok and rail.end_scrub(11,b) and view_layer==5 and rail.selection_count==1 and rail.touch_index==-1
	var selected=view_layer
	ok=ok and rail.begin_scrub(12,a) and rail.end_scrub(12,a,true) and view_layer==selected and rail.selection_count==1
	ok=ok and rail.begin_scrub(13,a) and rail.end_scrub(13,a) and view_layer==1 and rail.selection_count==2
	ok=ok and rail.reveal[1]>=.42 and rail.clips[1].visible # no hold needed
	rail._process(.2);ok=ok and rail.reveal[1]>.8 and rail.clips[1].visible
	rail._process(.45);ok=ok and rail.reveal[1]>.15 and rail.clips[1].visible
	rail._process(.6);ok=ok and rail.reveal[1]==0. and not rail.clips[1].visible
	var touch=InputEventScreenTouch.new();touch.index=14;touch.position=a;touch.pressed=true;rail._input(touch);_input(touch)
	var drag=InputEventScreenDrag.new();drag.index=14;drag.position=b;rail._input(drag);_input(drag)
	ok=ok and rail.candidate==5 and gestures.touches.is_empty() and view_layer==1
	touch.pressed=false;touch.position=b;rail._input(touch);_input(touch)
	ok=ok and view_layer==5 and rail.selection_count==3 and gestures.touches.is_empty()
	var emulated=InputEventMouseButton.new();emulated.device=InputEvent.DEVICE_ID_EMULATION;emulated.button_index=MOUSE_BUTTON_LEFT;emulated.position=a;emulated.pressed=true;rail._input(emulated)
	ok=ok and rail.selection_count==3 and gestures.touches.is_empty()
	ok=ok and rail.begin_scrub(15,a);rail.cancel_scrub();ok=ok and rail.touch_index==-1 and rail.selection_count==3 and view_layer==5
	layer_grid.columns=2;await get_tree().process_frame
	for i in LAYERS.size():
		var point=layer_rows[i].get_global_rect().get_center()
		ok=ok and rail.nearest(point)==i and layer_rows[i].get_global_rect().size.x>=36.
	print("LAYER_SCRUB_SMOKE ",ok," selections=",rail.selection_count," modes=",layer_rows.size())
	get_tree().quit(0 if ok else 2)

# Run with isolated user data in automation. The second invocation verifies a
# real disk/process restart, not an in-memory object round trip.
func scenario_save_smoke(write:bool):
	paused=true
	var id="0123456789abcdef01234567"
	var ok=true
	if write:
		load_preset(5);paused=true
		world.dose(0,"Acetic acid",0,.000000123456789);world.set_valve(1,false);world.pump(1,-2.25);world.equipment(0,true,74.,.33,false)
		var pos=Vector3(-3.2,0.,-.35);nodes[0]["root"].position=pos;positions[0]=pos;nodes[0]["root"].rotation.y=.25;notes[0]["done"]=true;set_layer(3)
		scenario_ui.check_dirty();ok=ok and scenario_ui.dirty
		var error=SCENARIO_STORE.write_save(id,"First experiment",capture_experiment_scene(),false);ok=ok and error.is_empty()
		if not error.is_empty():print(error)
		scenario_ui.open_saved(id);ok=ok and scenario_ui.active_id==id and not scenario_ui.dirty
		var unchanged=world.scenario_snapshot();world.step(.001);scenario_ui.check_dirty();ok=ok and not scenario_ui.dirty
		# Restore the saved exact state before renaming.
		scenario_ui.open_saved(id);scenario_ui.write_current(id,"Renamed experiment",true);ok=ok and scenario_ui.active_name=="Renamed experiment"
		# Reject an invalid pose before touching the world.
		var damaged=capture_experiment_scene();damaged["poses"].pop_back();var before=world.scenario_snapshot();ok=ok and not restore_experiment_scene(damaged).is_empty() and world.scenario_snapshot()==before
	else:
		var found=false
		for entry in scenario_ui.entries:
			if entry.get("id","")==id:found=true
		ok=ok and found
		scenario_ui.open_saved(id);paused=true
		ok=ok and scenario_ui.active_name=="Renamed experiment" and nodes.size()==3 and notes.size()==2 and bool(notes[0]["done"]) and view_layer==3
		ok=ok and nodes[0]["root"].position.is_equal_approx(Vector3(-3.2,0.,-.35)) and is_equal_approx(nodes[0]["root"].rotation.y,.25)
		var graph:Dictionary=world.scenario_snapshot();var v:Dictionary=graph["vessels"][0]
		ok=ok and absf(float(v["inventory"]["Acetic acid"][0])-.000000123456789)<1e-16 and float(v["heat"])==74. and is_equal_approx(float(v["stir"]),.33) and not bool(v["react"])
		ok=ok and not graph["links"][1]["open"] and float(graph["links"][1]["pump"])==-2.25
		ok=ok and scenario_ui.entries.filter(func(e):return e["type"]=="preset").size()==PRESETS.VISIBLE.size()
	print("SANDBOX_SCENARIO ",ok," write=",write," id=",scenario_ui.active_id," saved=",SCENARIO_STORE.list_saves().size())
	get_tree().quit(0 if ok else 1)


func speed_smoke():
	set_process(false)
	var ok=true
	var reference={}
	for ratio in [1.,8.,60.]:
		load_preset(3);paused=false;set_rate(ratio)
		world.dose(0,"Acetic acid",0,.1)
		var start:float=world.time()
		var advanced=0.
		# All rates execute identical 60 × .1 s model steps, with the same
		# initial state and no CPU deadline for the deterministic comparison.
		for frame in roundi(360./ratio):advanced+=advance_model(1./60.,1000000)
		var scene:Dictionary=world.scenario_snapshot()
		ok=ok and absf(world.time()-start-6.)<.000001 and absf(advanced-6.)<.000001
		if reference.is_empty():reference=scene
		else:ok=ok and scene==reference
		print("SPEED_FIXED ",ratio,"x model_s=",world.time()-start," advanced=",advanced," equal=",scene==reference)
	load_preset(5);set_rate(60.);paused=false
	var start:float=world.time()
	var real_start=Time.get_ticks_usec()
	for frame in 60:advance_model(1./60.)
	var actual_model:float=world.time()-start
	print("SPEED_BUDGET requested=60 model_s=",actual_model," simulated_wall_s=1 cpu_ms=",(Time.get_ticks_usec()-real_start)/1000.," debt_s=",accumulator," last_tick_ms=",last_tick)
	ok=ok and actual_model>0. and actual_model<=60.000001 and accumulator<=MAX_MODEL_BACKLOG
	load_preset(1);set_rate(60.)
	var before:float=world.time()
	var limited=advance_model(1.,0)
	ok=ok and is_equal_approx(limited,MODEL_STEP) and absf(world.time()-before-MODEL_STEP)<.000001 and budget_limited
	# Numeric control clamps and drag/text edit both write the actual Range.
	set_rate(3.25)
	rate_box.capture(0.,false,-1);rate_box.move_capture(20.);rate_box.end_capture(20.)
	ok=ok and rate>3.25 and rate_box.value==rate
	rate_box.begin_edit();rate_box.entry.text="60";rate_box.finish_edit(true)
	ok=ok and rate==60.
	rate_box.begin_edit();rate_box.entry.text="999";rate_box.finish_edit(true)
	ok=ok and rate==MAX_RATE
	rate_box.begin_edit();rate_box.entry.text="not a number";rate_box.finish_edit(true)
	ok=ok and rate==MAX_RATE
	print("SANDBOX_SPEED ",ok," rate=",rate," fixed_dt=",MODEL_STEP," overload_step=",limited)
	get_tree().quit(0 if ok else 1)

func catalog_smoke():
	set_process(false);LabShell.set_process(false);load_preset(1);LabShell.compact_layout=false;apply_compact(false)
	show_drawer(0);await get_tree().process_frame
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	var ok=part_grid.get_child_count()==TYPES.size() and left_panel.visible and note_add_button.visible and part_grid.columns>=2
	categories.select(0);search.text="water";filter_materials();ok=ok and material_tiles.has("Water") and material_tiles["Water"].visible
	search.text="h2o";filter_materials();ok=ok and material_tiles["Water"].visible
	search.text="";filter_materials();await get_tree().process_frame
	var initial=zoom;var point=left_panel.get_global_rect().get_center();var wheel=InputEventMouseButton.new();wheel.position=point;wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=true;wheel.factor=1.
	ok=ok and catalog_scroll(wheel);_unhandled_input(wheel);ok=ok and zoom==initial
	left_scroll.scroll_vertical=100000;ok=ok and catalog_scroll(wheel);_unhandled_input(wheel);ok=ok and zoom==initial
	begin_new_note();var fresh=notes.size();ok=ok and note_placement==fresh
	world_tap(camera.unproject_position(Vector3(2.,0.,2.)),false);ok=ok and notes.size()==fresh+1 and note_dialog.visible
	note_dialog.hide();edit_note(fresh);note_kind.select(2);update_note_options();note_heat.button_pressed=true;note_temperature.value=65.;note_stir.button_pressed=true;note_stir_power.value=.35;note_button_text.text="";save_note()
	var a:Dictionary=notes[fresh]["action"];ok=ok and a.get("kind")==2 and bool(a.get("heat")) and is_equal_approx(float(a.get("temperature")),65.) and is_equal_approx(float(a.get("stir")),.35) and notes[fresh]["button"]=="Apply heat / stir"
	var snapshot:Dictionary=JSON.parse_string(JSON.stringify(capture_experiment_scene(),"",true,true));var restored=restore_experiment_scene(snapshot)
	ok=ok and restored.is_empty() and int(notes[fresh]["action"].get("kind"))==2 and is_equal_approx(float(notes[fresh]["action"].get("temperature")),65.) and is_equal_approx(float(notes[fresh]["action"].get("stir")),.35)
	run_note(fresh);var d=row_for(int(a["target"]));ok=ok and bool(d.get("heat")) and is_equal_approx(float(d.get("target")),65.) and is_equal_approx(float(d.get("stir")),.35)
	edit_note(fresh);note_kind.select(1);update_note_options()
	for i in note_material.item_count:
		if note_material.get_item_text(i)=="Sodium chloride":note_material.select(i);break
	note_phase.select(1);note_units.select(0);note_amount.value=.5;note_button_text.text="";save_note()
	var dose:Dictionary=notes[fresh]["action"];ok=ok and dose.get("material")=="Sodium chloride" and int(dose.get("phase"))==1 and is_equal_approx(float(dose.get("amount")),.5)
	var disk:Dictionary=JSON.parse_string(JSON.stringify(capture_experiment_scene(),"",true,true));ok=ok and restore_experiment_scene(disk).is_empty() and notes[fresh]["action"].get("material")=="Sodium chloride"
	edit_note(fresh);note_kind.select(3);update_note_options();note_air.select(1);save_note();ok=ok and int(notes[fresh]["action"].get("mode"))==1
	run_note(fresh);ok=ok and int(row_for(0).get("closure"))==1
	print("CATALOG_SMOKE ",ok," tiles=",material_tiles.size()," notes=",notes.size()," JSON roundtrip=checked")
	get_tree().quit(0 if ok else 2)

func flow_readability_smoke():
	set_process(false);load_preset(5);set_layer(5)
	var key="0:1-1:0";var sleeve:MeshInstance3D=hose_nodes[key]["sleeve"]
	MOTION.clear(sleeve)
	var floor=MOTION.GAS_FLOOR
	var weak=floor*1.1;var strong=1.
	var s1=MOTION.log_strength(weak,floor,10.);var s2=MOTION.log_strength(strong,floor,10.)
	var ok=MOTION.animate(sleeve,weak,floor,10.,.1,.1)
	ok=ok and float(sleeve.get_meta("flow_alpha"))>=.74 and sleeve.visible
	var l1=float(sleeve.get_meta("line_phase"));var h1=float(sleeve.get_meta("head_phase"))
	ok=ok and h1>l1 and h1>0.
	MOTION.animate(sleeve,strong,floor,10.,.1,.1)
	ok=ok and float(sleeve.get_meta("head_phase"))-h1>MOTION.head_rate(s1)*.1 and s2>s1
	MOTION.animate(sleeve,-weak,floor,10.,.1,.1)
	ok=ok and float(sleeve.get_meta("flow_direction"))==-1.
	var alpha=float(sleeve.get_meta("flow_alpha"))
	MOTION.animate(sleeve,0.,floor,10.,.03,.03)
	ok=ok and float(sleeve.get_meta("flow_alpha"))<alpha and sleeve.visible
	MOTION.animate(sleeve,0.,floor,10.,.5,.5)
	ok=ok and not sleeve.visible
	ok=ok and not MOTION.animate(sleeve,floor*.9,floor,10.,.1,.1)
	print("FLOW_READABILITY ",ok," weak shaft/head: ",l1," / ",h1," strong log: ",s2)
	get_tree().quit(0 if ok else 2)

func mobile_catalog_smoke():
	set_process(false);LabShell.set_process(false);get_window().content_scale_size=Vector2i(390,844);get_window().size=Vector2i(390,844);await get_tree().process_frame;load_preset(1);LabShell.compact_layout=true;apply_compact(true);await get_tree().process_frame
	var rail_before=layer_rail.get_global_rect();var old_zoom=zoom;var old_pivot=pivot
	show_drawer(0)
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	var ok=drawer_buttons.size()==2 and parts_panel.visible and not chem_panel.visible and not palette_tabs.visible and not gesture_help.visible and not catalog_utilities.visible and not link_controls.visible
	show_drawer(1)
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	categories.select(0);search.text="";filter_materials();await get_tree().process_frame
	ok=ok and not parts_panel.visible and chem_panel.visible and catalog_sticky.visible and search.get_parent()==catalog_sticky and not dose_card.visible and layer_rail.get_global_rect()==rail_before
	var max_scroll=left_scroll.get_v_scroll_bar().max_value-left_scroll.get_v_scroll_bar().page
	var start=left_scroll.get_global_rect().get_center()
	var touch=InputEventScreenTouch.new();touch.index=31;touch.position=start;touch.pressed=true;ok=ok and catalog_touch(touch)
	var drag=InputEventScreenDrag.new();drag.index=31;drag.position=start-Vector2(0.,max_scroll+100.);ok=ok and catalog_touch(drag)
	touch.pressed=false;touch.position=drag.position;ok=ok and catalog_touch(touch) and left_scroll.scroll_vertical>=max_scroll-2 and is_equal_approx(zoom,old_zoom) and pivot.is_equal_approx(old_pivot)
	await get_tree().process_frame
	var last:Button=materials.get_child(materials.get_child_count()-1)
	var point=last.get_global_rect().get_center();ok=ok and left_scroll.get_global_rect().has_point(point)
	touch.index=32;touch.pressed=true;touch.position=point;ok=ok and catalog_touch(touch);touch.pressed=false;ok=ok and catalog_touch(touch) and selected_material==last.chemical_name and dose_card.visible
	open_chemical_info(selected_material);ok=ok and chem_info_dialog.visible and chem_info_content.get_child_count()==1;chem_info_dialog.hide()
	select_material("Ethanol");ok=ok and not phase.visible
	select_material("Water");ok=ok and phase.visible
	show_drawer(-1)
	if is_instance_valid(drawer_tween) and drawer_tween.is_running():await drawer_tween.finished
	ok=ok and not left_panel.visible and layer_rail.get_global_rect()==rail_before and gestures.touches.is_empty()
	print("MOBILE_CATALOG_SMOKE ",ok," max_scroll=",max_scroll," last=",last.chemical_name," modes=",layer_rows.size())
	get_tree().quit(0 if ok else 2)

func startup_smoke():
	set_process(false)
	var ok=active_preset==PRESETS.CONNECTED and view_layer==5 and layer_rows[5].button_pressed and nodes.size()==5 and world.scenario_snapshot()["links"].size()==5
	ok=ok and not paused and rate==1. and bool(row_for(0).get("heat",false)) and is_equal_approx(float(row_for(0)["target"]),80.) and bool(row_for(1).get("heat",false)) and is_equal_approx(float(row_for(1)["target"]),40.)
	var entry:Dictionary=scenario_ui.entries[preset_select.selected]
	ok=ok and entry.get("type")=="preset" and int(entry.get("index",-1))==PRESETS.CONNECTED
	for id in nodes:ok=ok and valid_position(nodes[id]["root"].position,int(row_for(id)["kind"]),id)
	print("STARTUP_INITIAL ",ok," boiler=",row_for(0)["target"]," column=",row_for(1)["target"]," column_heat=",row_for(1)["heat"]," pressure=",row_for(1)["pressure"]," pin=",vessel_layer(1))
	for i in 200:world.step(.25)
	refresh_world(true)
	ok=ok and vessel_layer(1)==3 and nodes[1]["stage_overlay"].visible
	set_layer(0);ok=ok and nodes[1]["stage_overlay"].visible and vessel_layer(1)==3
	toggle_view_pin({"kind":"vessel","id":1});ok=ok and vessel_layer(1)==0 and not nodes[1]["stage_overlay"].visible
	set_layer(3);toggle_view_pin({"kind":"vessel","id":1});set_layer(5)
	var payload:Dictionary=JSON.parse_string(JSON.stringify(capture_experiment_scene(),"",true,true))
	ok=ok and restore_experiment_scene(payload).is_empty() and nodes.size()==5 and vessel_layer(1)==3 and view_layer==5
	load_preset(PRESETS.SHOWCASE)
	ok=ok and nodes.size()==6 and bool(row_for(0).get("heat",false)) and is_instance_valid(jet_foil) and jet_foil.source_id==5
	print("SANDBOX_STARTUP ",ok," connected 1x and old showcase selectable; column pin and save checked")
	get_tree().quit(0 if ok else 2)

func source_setting_smoke():
	set_process(false);load_preset(1);var target={"kind":"vessel","id":0}
	molecule_control(target,"heat",200.);refresh_world(true);molecule_control(target,"heat");refresh_world(true)
	var d=row_for(0);var ok=bool(d["heat"]) and float(d["target"])==95. and float(d["source_target"])==200. and float(nodes[0]["heater"].setpoint)==200.
	var payload:Dictionary=JSON.parse_string(JSON.stringify(capture_experiment_scene(),"",true,true))
	ok=ok and restore_experiment_scene(payload).is_empty() and float(row_for(0)["source_target"])==200. and float(row_for(0)["target"])==95.
	molecule_control(target,"heat",0.);refresh_world(true)
	ok=ok and not bool(row_for(0)["heat"]) and float(row_for(0)["source_target"])==0.
	load_preset(PRESETS.SHOWCASE);ok=ok and float(row_for(5)["target"])==200.
	world.closure(5,1);world.step(.1);refresh_world(true)
	ok=ok and float(row_for(5)["target"])<=95. and float(row_for(5)["source_target"])==200. and not bool(world.jet_snapshot()["valid"])
	print("SOURCE_SETTING_SMOKE ",ok," requested=200 medium=95 zero=off dry_air_gate=checked")
	get_tree().quit(0 if ok else 2)

func registry_smoke():
	set_process(false);LabShell.set_process(false);load_preset(1)
	var ok=true
	var fresh=["Propylene glycol","Triacetin","Sucrose","Calcium carbonate","Helium","Neon"]
	var phase_expected=[0,0,1,1,2,2]
	for i in fresh.size():
		var name=str(fresh[i]);var p:int=phase_expected[i]
		var record=CAT.registry_info(name)
		ok=ok and not record.is_empty() and CAT.names().has(name) and catalog_phases(name)[0]==p
		ok=ok and category_names(["Solvents","Solids","Gases"][p]).has(name)
		categories.select(0);search.text=name;filter_materials()
		ok=ok and material_tiles.has(name) and material_tiles[name].visible
		if not record.is_empty():
			var card=CHEM_INFO.card(name,catalog_phases(name),float(world.molar_volume(name)));add_child(card);card.queue_free()
		if p==0:ok=ok and float(world.molar_volume(name))>0.
		# Virtual single-material dose, then restore the prepared starting state.
		load_preset(1)
		var accepted=float(world.dose(0,name,p,0.01))
		ok=ok and accepted>0.
	print("REGISTRY_SMOKE ",ok," entries=",CAT.names().size()," new=",fresh.size())
	get_tree().quit(0 if ok else 2)

func connected_smoke():
	set_process(false);load_preset(PRESETS.CONNECTED)
	var ok=nodes.size()==5 and world.scenario_snapshot()["links"].size()==5 and view_layer==5
	for id in nodes:ok=ok and valid_position(nodes[id]["root"].position,int(row_for(id)["kind"]),id)
	run_note(0)
	var moved=false;var gas=false;var reflux=false;var low_ph=14.;var selective=false
	for i in 800:
		world.step(.25)
		var flows:PackedFloat32Array=world.link_flows()
		moved=moved or absf(flows[2*2+1])>0.000001
		reflux=reflux or absf(flows[4*2+1])>0.000001
		var sample:Array=world.transit_snapshots()
		if sample.size()>3:gas=gas or sample[3].get("keys",[]).has("Carbon dioxide")
		if i%10==0:
			refresh_world(false);low_ph=minf(low_ph,float(row_for(4)["ph"]))
			var col=row_for(1)
			if col.has("column_pg_in") and col.has("column_pg_top") and col.has("column_pg_reflux"):
				selective=selective or (float(col["column_pg_top"])<float(col["column_pg_in"]) and float(col["column_pg_reflux"])>float(col["column_pg_in"]))
	refresh_world(true);update_hose_motion(.2)
	var d=row_for(3);var product=false
	for i in d["keys"].size():
		if d["keys"][i]=="Calcium citrate (formal ledger)":product=product or float(d["amounts"][i])>0.
	var receiver_pg=NOTE_BINDINGS.amount(d,"Propylene glycol",false)
	ok=ok and receiver_pg!=null and float(receiver_pg)>0. and selective and moved and gas and reflux and product and low_ph<7. and int(row_for(3)["closure"])==0 and int(row_for(4)["closure"])==0
	print("SANDBOX_CONNECTED ",ok," drain=",moved," gas=",gas," reflux=",reflux," product=",product," pH min=",low_ph," PG product mmol=",receiver_pg," column selective=",selective)
	get_tree().quit(0 if ok else 2)

func view_pin_smoke():
	set_process(false)
	load_preset(5)
	var key="0:1-1:0"
	var target={"kind":"vessel","id":0}
	var link={"kind":"link","link":key}
	var ok=nodes.has(0) and hose_nodes.has(key)
	# Exercise the exact selected-card button with desktop and touch sizing.
	set_layer(3)
	LabShell.inspect_target(self,target,Vector2(350,160),true)
	var card=LabShell.molecule_hover
	ok=ok and card.view_pin_button.visible and not card.view_pin_button.disabled
	card.view_pin_button.pressed.emit()
	ok=ok and vessel_layer(0)==3 and bool(view_pin_state(target)["pinned"])
	set_layer(5)
	card.set_touch_mode(true)
	ok=ok and card.view_pin_button.custom_minimum_size==Vector2(36,36)
	LabShell.inspect_target(self,link,Vector2(350,160),true)
	card.view_pin_button.pressed.emit()
	ok=ok and link_layer(key)==5 and bool(view_pin_state(link)["pinned"])
	for layer in LAYERS.size():
		set_layer(layer)
		ok=ok and vessel_layer(0)==3 and link_layer(key)==5 and vessel_layer(1)==layer
		ok=ok and int(nodes[0]["effective_layer"])==3 and int(nodes[1]["effective_layer"])==layer
		ok=ok and str(nodes[0]["read"].text).ends_with(" C")
	# The pipe layer changes independently and survives a JSON round trip.
	var saved:Dictionary=JSON.parse_string(JSON.stringify(capture_experiment_scene()))
	ok=ok and restore_experiment_scene(saved).is_empty()
	ok=ok and vessel_layer(0)==3 and link_layer(key)==5
	# Malformed pin state must not replace the live scene.
	var malformed=saved.duplicate(true);malformed["view_pins"]["vessels"]["999"]=3
	ok=ok and not restore_experiment_scene(malformed).is_empty() and vessel_layer(0)==3
	set_layer(2)
	LabShell.inspect_target(self,target,Vector2(350,160),true)
	card.view_pin_button.pressed.emit()
	ok=ok and vessel_layer(0)==2 and not bool(view_pin_state(target)["pinned"])
	LabShell.inspect_target(self,link,Vector2(350,160),true)
	card.view_pin_button.pressed.emit()
	ok=ok and link_layer(key)==2 and not bool(view_pin_state(link)["pinned"])
	# Legacy scene without pin fields still loads cleanly.
	saved.erase("view_pins")
	ok=ok and restore_experiment_scene(saved).is_empty()
	ok=ok and vessel_view_pins.is_empty() and link_view_pins.is_empty()
	# Declarative presets accept optional local defaults without altering graph indices.
	var original:Dictionary=presets[5].duplicate(true)
	presets[5]["vessels"][0]["view_pin"]=7;presets[5]["links"][0].append(5)
	load_preset(5);presets[5]=original
	ok=ok and vessel_layer(0)==7 and link_layer(key)==5 and bool(nodes[0].get("surface_active",false))
	set_layer(0);ok=ok and bool(nodes[0].get("surface_active",false)) and vessel_layer(1)==0
	toggle_view_pin(target);ok=ok and not bool(nodes[0].get("surface_active",true))
	print("VIEW_PIN_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func throughput_smoke():
	set_process(false);LabShell.set_process(false);load_preset(0)
	var a=place_vessel(1,Vector3(-2,0,0));var b=place_vessel(1,Vector3(2,0,0))
	world.dose(a,"Nitrogen",2,3.);world.dose(a,"Oxygen",2,1.);world.connect_ports(a,1,b,0);refresh_world(true)
	world.step(.1);refresh_world(false);refresh_throughput(true)
	var key="%d:1-%d:0"%[a,b];var target={"kind":"link","id":0,"link":key}
	var full=molecule_sample_for(target);var parts=THROUGHPUT.breakdown(world.transit_snapshots()[0],"1->2","2->1")
	var ok=full.get("amounts",[]).size()==2 and absf(float(parts["all"]["Nitrogen"])/THROUGHPUT.total(parts["all"])-.75)<.00001
	ok=ok and not throughput_overlay.cards.has("h:"+key) and (throughput_overlay.cards.has("q:"+key) if WORLD_LABELS_ENABLED else throughput_overlay.cards.is_empty())
	toggle_valve(0);refresh_world(false);refresh_throughput(true)
	ok=ok and molecule_sample_for(target).get("amounts",[]).is_empty() and (throughput_overlay.card_text("q:"+key).contains("CLOSED") if WORLD_LABELS_ENABLED else not throughput_overlay.visible)
	load_preset(PRESETS.CONNECTED);refresh_world(true)
	for badge in throughput_overlay.cards.keys():ok=ok and not str(badge).begins_with("h:") and not str(badge).begins_with("p:")
	ok=ok and (throughput_overlay.cards.size()>=9 if WORLD_LABELS_ENABLED else throughput_overlay.cards.is_empty())
	print("SANDBOX_THROUGHPUT ",ok," unobstructed scene, inventory in inspector, equipment/valve labels=",throughput_overlay.cards.size())
	get_tree().quit(0 if ok else 2)

func equipment_hit_smoke():
	set_process(false);LabShell.set_process(false);get_window().content_scale_size=Vector2i(1280,800);LabShell.compact_layout=false;apply_compact(false);load_preset(12)
	await get_tree().process_frame
	var board=nodes[0]["heater"];var ok=true
	var heat_edge=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(8,28))))
	var stir_edge=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(250,28))))
	var blank=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(180,2))))
	var moved=blank+Vector2(45,0);var start:Vector3=nodes[0]["root"].position;var center=pivot
	ok=ok and equipment_hit(heat_edge,null,true)==Vector2i(0,BENCH_CONTROLS.HEAT_BUTTON)
	ok=ok and equipment_hit(stir_edge,null,true)==Vector2i(0,BENCH_CONTROLS.STIR_BUTTON)
	update_equipment_outline(blank,false)
	ok=ok and equipment_outline.visible and equipment_outline.source==board.control_face
	handle_gesture({"kind":"begin","position":blank})
	ok=ok and equipment_drag==Vector2i(0,BENCH_CONTROLS.FACE_BLANK)
	handle_gesture({"kind":"drag","position":moved,"delta":moved-blank});handle_gesture({"kind":"end","position":moved})
	ok=ok and nodes[0]["root"].position==start and pivot==center
	# Lower front side still grabs the vessel assembly. Use surface depth,
	# not an artificial bounding box around all of the equipment.
	var base=camera.unproject_position(board.base_mesh.to_global(Vector3(0,0,board.base_mesh.get_aabb().size.z*.5-.001)))
	ok=ok and pick(base,true)==0 and equipment_hit(base,null,true).x<0
	handle_gesture({"kind":"begin","position":base})
	ok=ok and touch_hold_id==0 and touch_move_id<0
	handle_gesture({"kind":"cancel","position":base})
	handle_gesture({"kind":"begin","position":heat_edge});handle_gesture({"kind":"cancel","position":heat_edge})
	ok=ok and not board.heat_on
	handle_gesture({"kind":"begin","position":heat_edge});handle_gesture({"kind":"tap","position":heat_edge})
	ok=ok and board.heat_on
	handle_gesture({"kind":"begin","position":stir_edge});handle_gesture({"kind":"tap","position":stir_edge})
	ok=ok and board.stir_on
	var slider_a=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(265,78))))
	var slider_b=camera.unproject_position(board.to_global(board.pixel_to_local(Vector2(345,103))))
	handle_gesture({"kind":"begin","position":slider_a});handle_gesture({"kind":"drag","position":slider_b,"delta":slider_b-slider_a});handle_gesture({"kind":"end","position":slider_b})
	ok=ok and board.stir_setting>.9 and nodes[0]["root"].position==start and pivot==center
	var jet_index=-1
	for i in presets.size():
		if presets[i].get("jet_foil",false) and not presets[i].get("showcase",false):jet_index=i;break
	ok=ok and jet_index>=0
	load_preset(jet_index);await get_tree().process_frame
	var pump=jet_foil
	var pump_on=bool(world.jet_snapshot()["on"])
	var pump_edge=camera.unproject_position(pump.source.to_global(Vector3(-.72,.57,.53)))
	ok=ok and jet_hit(pump_edge,true)==1
	handle_gesture({"kind":"begin","position":pump_edge});handle_gesture({"kind":"cancel","position":pump_edge})
	ok=ok and bool(world.jet_snapshot()["on"])==pump_on
	handle_gesture({"kind":"begin","position":pump_edge});handle_gesture({"kind":"tap","position":pump_edge})
	ok=ok and bool(world.jet_snapshot()["on"])!=pump_on
	var reverse=camera.unproject_position(pump.source.to_global(Vector3(.23,.57,.53)))
	var direction=float(world.jet_snapshot()["direction"])
	handle_gesture({"kind":"begin","position":reverse});handle_gesture({"kind":"tap","position":reverse})
	ok=ok and float(world.jet_snapshot()["direction"])==-direction
	var power_a=camera.unproject_position(pump.source.to_global(Vector3(-.34,.57,-.09)))
	var power_b=camera.unproject_position(pump.source.to_global(Vector3(.55,.57,-.22)))
	center=pivot
	handle_gesture({"kind":"begin","position":power_a});handle_gesture({"kind":"drag","position":power_b,"delta":power_b-power_a});handle_gesture({"kind":"end","position":power_b})
	ok=ok and float(world.jet_snapshot()["power"])>.95 and pivot==center
	print("EQUIPMENT_HIT_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func throughput_preview():
	set_process(false);LabShell.set_process(false)
	var portrait="--throughput-portrait" in OS.get_cmdline_user_args()
	LabShell.compact_layout=portrait
	get_tree().root.content_scale_size=Vector2i(430,850) if portrait else Vector2i(1280,720)
	await get_tree().process_frame
	load_preset(PRESETS.CONNECTED)
	for i in 550:world.step(.25)
	refresh_world(true);update_hose_motion(.2);throughput_overlay.orient(camera)
	await get_tree().process_frame;await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("res://../throughput-portrait.png" if portrait else "res://../throughput-desktop.png")
	print("THROUGHPUT_PREVIEW ",path," error=",get_viewport().get_texture().get_image().save_png(path))
	get_tree().quit(0)

func layer_dashboard_smoke():
	set_process(false);LabShell.set_process(false);load_preset(5)
	get_window().content_scale_size=Vector2i(1280,800)
	await get_tree().process_frame
	var card=LabShell.molecule_hover
	var target={"kind":"vessel","id":0};var link={"kind":"link","link":"0:1-1:0"}
	var ok=true;var stable=Vector2.ZERO
	# Both hover and selected use the real shared builder, not a mock widget.
	for layer in LAYERS.size():
		set_layer(layer);card.set_mode(0);LabShell.refresh_card(self,target)
		await get_tree().process_frame
		ok=ok and card.dashboard.visible and card.rows.visible and card.row_count>0 and int(card.current_dashboard.get("layer",-1))==layer
		if layer==0:stable=card.size
		else:ok=ok and card.size.x==stable.x
		ok=ok and not card.current_dashboard["groups"].is_empty() and card.action_buttons.is_empty()
		ok=ok and card.contents_header.visible and card.throughput_header.visible and card.metric_icons[0].texture==ICON.icon("temperature") and card.metric_icons[1].texture==ICON.icon("pressure")
		ok=ok and card.phase_headers["inventory/0"]["phase_icon"].texture==ICON.icon("phase_liquid")
	# Effective pinned mode must override the global mode in the same card.
	set_layer(3);toggle_view_pin(target);set_layer(5)
	LabShell.inspect_target(self,target,Vector2(350,160),true)
	await get_tree().process_frame
	ok=ok and int(card.current_dashboard["layer"])==3 and card.dashboard_mode.text.contains("Locked") and card.action_buttons.has("heat") and card.action_buttons.has("stir")
	var chosen_size=card.size
	set_layer(0);LabShell.refresh_card(self,target);await get_tree().process_frame
	ok=ok and card.size.x==chosen_size.x and int(card.current_dashboard["layer"])==3
	toggle_view_pin(target)
	for layer in LAYERS.size():
		set_layer(layer);LabShell.refresh_card(self,target);await get_tree().process_frame
		ok=ok and int(card.current_dashboard["layer"])==layer and card.size.x==chosen_size.x
	# Phone-sized viewport constraints: same metric cells, same editing controls.
	card.set_touch_mode(true)
	get_window().content_scale_size=Vector2i(390,700);await get_tree().process_frame
	card.fit_card(Vector2(390,700));card.position_pinned(Vector2(390,700));await get_tree().process_frame
	ok=ok and card.rows.visible and card.row_count>0 and card.action_buttons.has("heat") and card.position.x>=8. and card.position.y>=114. and card.position.x+card.size.x<=390.
	# Links are transit ledgers, not imaginary inventories, and honor their pin.
	set_layer(5);toggle_view_pin(link);set_layer(2)
	LabShell.inspect_target(self,link,Vector2(350,160),true);await get_tree().process_frame
	ok=ok and int(card.current_dashboard["layer"])==5 and card.current_dashboard["basis"].contains("mmol/s") and card.action_buttons.has("valve")
	ok=ok and card.throughput_header.visible and not card.contents_header.visible and card.metric_icons[0].texture==ICON.icon("pressure") and card.phase_headers["flow/head/IN"]["icon"].texture==ICON.icon("flow_in")
	ok=ok and card.percentage(.0000001,1.)=="<0.001%" and card.percentage(.12345,1.)=="12.345%"
	world.equipment(0,true,74.5,.3,true);refresh_world(true)
	var board=nodes[0]["heater"]
	var displayed:String=board.artwork.display_text(board.artwork.value)
	ok=ok and is_equal_approx(float(board.artwork.value),74.5) and displayed=="74.5" and card.control_caption("heat",74.5)=="74.5 C"
	var science=preload("res://lab_scientific_display.gd")
	for glyph in [".","°","ρ","η","µ"]:ok=ok and science.font().has_char(glyph.unicode_at(0))
	print("HEATER_FRACTION ",displayed," target=",board.setpoint," glyphs=",ok)
	print("LAYER_DASHBOARD_SMOKE ",ok," hover_size=",stable," selected_size=",chosen_size," touch_size=",card.size," viewport=",get_viewport().get_visible_rect().size)
	get_tree().quit(0 if ok else 2)

func live_note_smoke():
	set_process(false);load_preset(PRESETS.CONNECTED)
	await get_tree().process_frame
	var before_text:String=note_live_labels[0].plain_text
	var before_water:String=note_live_labels[1].plain_text
	var raw:String=notes[1]["text"]
	var ok=before_text.contains("25") and before_water.contains("0.000 mmol") and raw.contains("{{4.amount.Propylene glycol:3}}")
	var paper_id=note_visuals[0].get_instance_id();var view_id=note_viewports[0].get_instance_id()
	for i in 700:world.step(.25)
	refresh_world(true);await get_tree().process_frame
	var after_text:String=note_live_labels[0].plain_text;var after_water:String=note_live_labels[1].plain_text
	ok=ok and after_text!=before_text and after_water!=before_water and not after_water.contains("0.000 mmol") and notes[1]["text"]==raw
	ok=ok and paper_id==note_visuals[0].get_instance_id() and view_id==note_viewports[0].get_instance_id()
	var indexed=NOTE_BINDINGS.index_rows(rows);var time_before=float(world.time());var water=float(world.molar_volume("Water"))
	var invalid=NOTE_BINDINGS.render(NOTE_BINDINGS.compile("{{99.temp:2}} {{1.exec:1}} {{1.temp:9}} {{1.amount.No such substance:1}}"),indexed,time_before,water)
	ok=ok and invalid=="— — — —" and world.time()==time_before
	# UI insertion is ordinary text and preserves existing action.
	edit_note(0);note_text.text="Heat now: ";note_text.set_caret_column(note_text.text.length());note_bind_vessel.select(0);note_bind_field.select(0);insert_note_binding()
	ok=ok and note_text.text.contains("{{1.temp:1}}")
	save_note();ok=ok and int(notes[0]["action"].get("kind",0))==2
	run_note(0);ok=ok and bool(notes[0]["done"])
	var scene=capture_experiment_scene();var codec=preload("res://lab_scenario_share.gd")
	var enc=codec.encode("Live note fixture",scene);var dec=codec.decode(enc.get("code",""))
	ok=ok and dec.has("data") and str(dec["data"]["scene"]["notes"][1]["text"])==raw
	if dec.has("data"):ok=ok and restore_experiment_scene(dec["data"]["scene"]).is_empty()
	refresh_world(true);ok=ok and note_live_labels[1].plain_text==after_water
	var old=capture_experiment_scene();old["notes"][0]["text"]="Old plain paper note"
	ok=ok and restore_experiment_scene(old).is_empty() and note_live_labels[0].plain_text=="Old plain paper note"
	var started=Time.get_ticks_usec()
	for i in 2000:NOTE_BINDINGS.render(NOTE_BINDINGS.compile(raw),indexed,time_before,water)
	print("SANDBOX_LIVE_NOTE ",ok," before=",before_text," after=",after_text," receiver=",after_water," invalid=",invalid," parser/render 2000 iterations us=",Time.get_ticks_usec()-started)
	get_tree().quit(0 if ok else 2)

func platform_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.BUBBLE_SHOWCASE);await get_tree().process_frame
	var ok=platforms.size()==1 and nodes.size()==9
	for id in range(5,9):
		var pos:Vector3=nodes[id]["root"].position
		ok=ok and absf(pos.y-1.55)<.01 and valid_position(pos,int(nodes[id]["kind"]),id) and support_owner(pos,Vector2.ONE*float(nodes[id]["radius"]))>=0
		var attached=-1
		for i in notes.size():
			if notes[i].has("attachment") and int(notes[i].get("action",{}).get("target",-1))==id:attached=i;break
		ok=ok and attached>=0
		if attached>=0:ok=ok and absf(note_visuals[attached].global_basis.z.normalized().dot(Vector3.BACK))>.99
	print("PLATFORM_DEMO ",ok," rear_y=",nodes[5]["root"].position.y," note=",note_visuals[5].position)
	load_preset(0);await get_tree().process_frame
	begin_place(PLATFORM_PART);world_tap(camera.unproject_position(Vector3(0.,0.,2.3)))
	ok=ok and platforms.size()==2 and selected_platform>=0 and platform_remove_button.visible
	update_object_outline();ok=ok and object_outline.visible and object_outline.edge_count>0 and (object_outline.mask_rect==null or not object_outline.mask_rect.visible)
	remove_platform();ok=ok and platform_records().is_empty()
	var base=Vector3(-1.,0.,2.8)
	ok=ok and valid_platform_position(base,Vector2(3.4,1.75),1.3)
	var pid=make_platform(base,Vector2(6.8,3.5),1.3)
	var a_pos=Vector3(-2.7,1.3,2.8);var b_pos=Vector3(.7,1.3,2.8)
	ok=ok and valid_position(a_pos,1) and valid_position(b_pos,4) and not valid_position(Vector3(-1.,0.,2.8),0)
	var a=place_vessel(1,a_pos);var b=place_vessel(4,b_pos)
	ok=ok and world.connect_ports(a,1,b,0)
	refresh_links(false)
	var port_before=port_transform(a,1).origin
	notes.append(PRESETS.note("Platform sticker",-1.,2.));rebuild_notes();await get_tree().process_frame
	note_drag=0;drag_offset=Vector3.ZERO
	move_note(camera.unproject_position(base+Vector3(0.,.65,1.75)));note_drag=-1
	ok=ok and notes[0].has("attachment") and int(notes[0].get("attachment",{}).get("platform",-1))==pid
	await get_tree().process_frame
	var note_before=note_visuals[0].position
	platform_drag=pid;drag_offset=Vector3.ZERO
	var dest=base+Vector3(.4,0.,0.);move_platform(camera.unproject_position(dest))
	ok=ok and platforms[pid].position.distance_to(dest)<.03 and nodes[a]["root"].position.distance_to(a_pos+Vector3(.4,0.,0.))<.03
	ok=ok and port_transform(a,1).origin.distance_to(port_before+Vector3(.4,0.,0.))<.03 and note_visuals[0].position.distance_to(note_before+Vector3(.4,0.,0.))<.03
	var saved=JSON.parse_string(JSON.stringify(capture_experiment_scene()))
	var err=restore_experiment_scene(saved);await get_tree().process_frame
	ok=ok and err.is_empty() and platforms.size()==2 and nodes.size()==2 and world.links().size()==5 and notes[0].has("attachment")
	ok=ok and absf(nodes[a]["root"].position.y-1.3)<.01 and absf(note_visuals[0].global_basis.z.normalized().dot(Vector3.BACK))>.99
	print("PLATFORM_SMOKE ",ok," saved=",err," elevated_port=",port_transform(a,1).origin," sticker=",note_visuals[0].position)
	get_tree().quit(0 if ok else 2)

func condensate_boiloff_check():
	set_process(false);LabShell.set_process(false);paused=true
	load_preset(PRESETS.BUBBLE_SHOWCASE);set_layer(0);await get_tree().process_frame
	var id=1;var fx=nodes[id]["phase_fx"]
	world.closure(id,1);world.equipment(id,true,200.,0.,true)
	var volume=float(row_for(id).get("volume",0.))
	world.take(id,"Water",0,maxf(0.,volume-29.27)/world.molar_volume("Water"))
	refresh_world(true)
	for i in 100:
		world.step(.15);refresh_world(false);fx.tick(.15,false,1.)
	fx.render_wall_film(1.)
	pivot=nodes[id]["root"].position+Vector3(0.,.9,0.);zoom=3.0;yaw=.10;pitch=.12;update_camera()
	if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	await get_tree().create_timer(2.).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/condensate-low-water.png"))
	print("CONDENSATE_LOW_WATER ",row_for(id).get("volume")," pressure=",row_for(id).get("pressure")," wet=",fx.wall_field.peak)
	var remaining=float(row_for(id).get("volume",0.));var ok=remaining>0. and remaining<50. and fx.wall_field.peak>.5
	# Force the optically dry end state without altering the chemical model.
	# This exercises the zero-wet descriptor even after dense six-bit words.
	fx.wall_field.coverage.fill(0.);fx.wall_field.prior_coverage.fill(0.);fx.render_wall_film(1.)
	if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/condensate-low-water-dry.png"))
	print("CONDENSATE_LOW_WATER_DRY ",fx.glass_mat.get_shader_parameter("condensation"))
	get_tree().quit(0 if ok and float(fx.glass_mat.get_shader_parameter("condensation"))<.002 else 2)


func condensate_material_check():
	set_process(false);LabShell.set_process(false);paused=true
	load_preset(PRESETS.CONDENSATION_SHOWCASE);set_layer(0);await get_tree().process_frame
	var warm=nodes[0]["phase_fx"];var cool=nodes[1]["phase_fx"]
	for i in 130:
		world.step(.1);refresh_world(false)
		warm.tick(.1,false,1.);cool.tick(.1,false,1.)
	warm.render_wall_film(1.);cool.render_wall_film(1.)
	print("CONDENSATE_MATERIAL_INPUT ",warm.glass_mat.get_shader_parameter("condensation")," floor=",warm.glass_mat.get_shader_parameter("condensation_floor")," extent=",warm.glass_mat.get_shader_parameter("wet_extent"))
	if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	pivot=nodes[0]["root"].position+Vector3(.6,.9,0.);zoom=4.8;yaw=.10;pitch=.21;update_camera()
	await get_tree().create_timer(1.8).timeout
	await RenderingServer.frame_post_draw
	var hardware=rt_preview!=null and rt_preview.enabled
	var mode="rtx" if hardware else "raster"
	var output=ProjectSettings.globalize_path("res://../target/condensate-material-"+mode+".png")
	get_viewport().get_texture().get_image().save_png(output)
	var ok=warm.wall_field.peak>.15 and warm.wall_field.peak>cool.wall_field.peak
	print("CONDENSATE_MATERIAL_CHECK ",ok," hardware=",hardware," warm=",warm.wall_field.peak," cool=",cool.wall_field.peak)
	get_tree().quit(0 if ok else 2)


func condensation_field_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.CONDENSATION_SHOWCASE);await get_tree().process_frame
	var warm=nodes[0]["phase_fx"];var cool=nodes[1]["phase_fx"]
	var peak=warm.wall_field.peak;var max_drops=warm.wall_field.drops.size();var rendered_drops=0;var moving=0;var max_cool=cool.wall_field.peak
	var ok=nodes.size()==2 and int(row_for(0).get("closure",-1))==1 and float(row_for(0).get("pressure",0.))>0.
	for i in 130:
		world.step(.1);refresh_world(false)
		warm.tick(.1,false,1.);cool.tick(.1,false,1.)
		peak=maxf(peak,warm.wall_field.peak);max_drops=maxi(max_drops,warm.wall_field.drops.size());moving=maxi(moving,warm.wall_field.moving_count);max_cool=maxf(max_cool,cool.wall_field.peak)
		if warm.drop_mesh!=null:rendered_drops=maxi(rendered_drops,warm.drop_mesh.multimesh.visible_instance_count)
	var ledger=warm.wall_field.deposited-warm.wall_field.drained-warm.wall_field.evaporated
	ok=ok and peak>.15 and peak>max_cool and max_drops>0 and rendered_drops>0 and moving>0 and warm.wall_field.packed.size()==16 and absf(ledger-warm.wall_field.visual_volume)<.000001
	# Independent deterministic state test: two contact drops merge preserving
	# proxy volume; gravity and finite map clearing are both observable.
	var f=preload("res://lab_condensation_field.gd").new();f.rng.seed=42
	var bands=PackedFloat32Array();bands.resize(8);bands.fill(.8)
	f.drops.append({"uv":Vector2(.25,.85),"volume":.00004,"moving":false,"velocity":0.});f.drops.append({"uv":Vector2(.251,.85),"volume":.00004,"moving":false,"velocity":0.})
	f.visual_volume=.00008;f.deposited=.00008
	for i in 80:f.tick(.1,bands,.00001,.001,.10,2.,.5,.014)
	ok=ok and f.merged>0 and f.drained>0. and absf(f.deposited-f.drained-f.evaporated-f.visual_volume)<.000001
	# Render interpolation: two intermediate subframes must not snap to the
	# 120 ms film tick or take the long way around a longitude seam.
	var sample={"prior_uv":Vector2(.99,.80),"uv":Vector2(.01,.68),"prior_volume":.00002,"volume":.00006}
	var pos_a=f.render_drop(sample,.25);var pos_b=f.render_drop(sample,.75)
	ok=ok and absf(pos_a.y-.77)<.00001 and absf(pos_b.y-.71)<.00001 and absf(pos_a.x-.995)<.00001 and absf(pos_b.x-.005)<.00001 and pos_a.z<pos_b.z
	# The optical texture is a separate quantized blend of prior/current
	# coverage; it cannot change the finite-film inventory.
	f.prior_coverage.fill(0.);f.coverage.fill(1.)
	var conserved=f.visual_volume;f.render_map(.25);var low=f.render_peak;f.render_map(.75);var high=f.render_peak
	ok=ok and low>.22 and low<.27 and high>.72 and high<.77 and not f.render_map(.75) and f.visual_volume==conserved
	# Verify every stopper skirt ring under the glass lip stays in the bore.
	for kind in [0,1,2,3,7]:
		var dim=dimensions(kind);var inner=LABWARE.inner_profile(kind,dim.x,dim.y);var rim=LABWARE.rim_radius(kind,dim.x)*1.03
		var stop=LABWARE.sealed_cap_profile(inner,dim.y,rim,.09,minf(.18,rim*.36))
		for i in 9:ok=ok and stop[i].x<=.011 and stop[i].y>0. and stop[i].y<=GEOM.radius_at(inner,dim.y+stop[i].x)-.0039
	print("CONDENSATION_FIELD_SMOKE ",ok," peak=",peak," cool=",max_cool," drops=",max_drops," moving=",moving," ledger=",ledger," merged=",f.merged," drained=",f.drained," wall=",warm.condensation_bands)
	get_tree().quit(0 if ok else 2)

func physical_visual_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.CONDENSATION_SHOWCASE);set_layer(0)
	await get_tree().process_frame
	var warm=nodes[0]["phase_fx"]
	var ok=warm.vent_mist!=null and warm.vent_mist_target==0.
	world.closure(0,0)
	var peak=0.;var rendered=0
	for i in 100:
		world.step(.12);refresh_world(false);warm.tick(.12,false,1.)
		peak=maxf(peak,float(row_for(0).get("phase_visual",{}).get("vent_water_mist",0.)))
		rendered=maxi(rendered,warm.vent_mist.multimesh.visible_instance_count)
	ok=ok and peak>.01 and rendered>0
	world.closure(0,1);refresh_world(false)
	ok=ok and warm.vent_mist_target==0.
	# Read-only display partition: generated material starts dispersed, dry
	# media cannot have a suspended fraction, and removed material vanishes.
	var particle=PARTICLE_SUSPENSION.new()
	var sample={"keys":["Calcium carbonate"],"amounts":[1.],"phases":[1],"generated_fraction":[1.],"swirl":0.,"turnover":0.}
	var born=float(particle.advance(sample,0.,.04,997.,.001).get("Calcium carbonate",0.))
	var settled=float(particle.advance(sample,1600.,.04,997.,.001).get("Calcium carbonate",0.))
	sample["swirl"]=1.
	var mixed=float(particle.advance(sample,1605.,.04,997.,.001).get("Calcium carbonate",0.))
	var dry=float(particle.advance(sample,1606.,0.,997.,.001).get("Calcium carbonate",0.))
	ok=ok and born==1. and settled<born and mixed>settled and dry==0. and sample.amounts[0]==1.
	print("PHYSICAL_VISUAL_SMOKE ",ok," moisture=",peak," rendered=",rendered," born=",born," settled=",settled," restirred=",mixed," dry=",dry)
	get_tree().quit(0 if ok else 2)

func bubble_registry_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.BUBBLE_SHOWCASE);await get_tree().process_frame
	var oil=OPTICAL.bulk_reference({"keys":["Silicone oil"],"phases":[0],"amounts":[10.]})
	var gas=OPTICAL.bulk_reference({"keys":["Oxygen"],"phases":[2],"amounts":[10.]})
	var solid=OPTICAL.bulk_reference({"keys":["Iron"],"phases":[1],"amounts":[10.]})
	var mixture=OPTICAL.bulk_reference({"keys":["Silicone oil","Water"],"phases":[0,0],"amounts":[10.,10.]})
	var fx=nodes[3]["phase_fx"]
	var ok=is_equal_approx(float(oil.get("dynamic_viscosity_pa_s",-1.)),.019) and gas.is_empty() and solid.is_empty() and mixture.is_empty()
	ok=ok and absf(fx.liquid_viscosity-.019)<.00001 and absf(fx.surface_ior-1.4009)<.005
	var ethanol=nodes[2]["phase_fx"];ok=ok and absf(ethanol.liquid_viscosity-.001084)<.00001 and absf(ethanol.surface_ior-1.35924)<.002
	print("BUBBLE_REGISTRY_SMOKE ",ok," oil=",oil," actual_mu=",fx.liquid_viscosity," actual_ior=",fx.surface_ior)
	get_tree().quit(0 if ok else 2)

func bubble_showcase_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.BUBBLE_SHOWCASE);await get_tree().process_frame
	var ok=nodes.size()==9 and PRESETS.VISIBLE.has(PRESETS.BUBBLE_SHOWCASE)
	var peaks=[0.,0.,0.,0.,0.];var initial=[]
	for j in 5:initial.append(float(row_for(j).get("boiling_visual",0.)));print("BUBBLE_PRESET_INITIAL ",j," T=",row_for(j).get("temperature")," boil=",initial[j]," viscosity=",nodes[j]["phase_fx"].liquid_viscosity)
	ok=ok and initial[0]>.015 and initial[1]>.015 and initial[2]>.015 and initial[3]==0. and initial[4]==0.
	for i in 35:
		advance_aerators(.1);world.step(.1);refresh_world(false)
		for j in 5:
			var fx=nodes[j]["phase_fx"];fx.tick(.1,false,1.);peaks[j]=maxf(peaks[j],fx.bubble_alive)
	var water=nodes[0]["phase_fx"];var oil=nodes[3]["phase_fx"]
	var water_wall=nodes[6]["phase_fx"];var glycerol_wall=nodes[7]["phase_fx"];var oil_wall=nodes[8]["phase_fx"]
	ok=ok and water_wall.wall_field.deposited>0. and glycerol_wall.wall_field.deposited>0. and oil_wall.wall_field.deposited>0.
	ok=ok and water_wall.drop_mobility>oil_wall.drop_mobility and oil_wall.drop_mobility>glycerol_wall.drop_mobility
	print("WALL_FEED_REFERENCES ",water_wall.drop_mobility," ",oil_wall.drop_mobility," ",glycerol_wall.drop_mobility," volumes ",water_wall.wall_field.deposited," ",oil_wall.wall_field.deposited," ",glycerol_wall.wall_field.deposited)
	ok=ok and peaks.all(func(x):return x>0.) and water.nucleations>0 and water.departures>0 and oil.nucleations==0 and oil.pump_target>0.
	# A closed, pressurized virtual pump cannot silently open a boundary.
	world.closure(3,1);world.dose(3,"Nitrogen",2,10.);refresh_world(true)
	perform_action({"kind":12,"target":3,"film_proxy":false});advance_aerators(.1);refresh_world(false)
	var pressure=float(row_for(3).get("pressure",0.))
	ok=ok and int(row_for(3).get("closure",-1))==1 and pressure>131.325 and float(nodes[3].get("aeration_activity",1.))==0.
	print("BUBBLE_SHOWCASE_SMOKE ",ok," peaks=",peaks," nucleations=",water.nucleations," departures=",water.departures," oil_viscosity=",oil.liquid_viscosity)
	get_tree().quit(0 if ok else 2)

func bubble_cap_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.BUBBLE_SHOWCASE);await get_tree().process_frame
	var ok=nodes.has(4) and nodes.has(3)
	ok=ok and perform_action({"kind":12,"target":4,"film_proxy":true})
	var n:Dictionary=nodes[4];var fx=n["phase_fx"];var caps=0;var popped=false;var accepted=0.
	for i in 150:
		advance_aerators(.1);world.step(.1);refresh_world(false);fx.tick(.1,false,1.)
		accepted+=float(n.get("aeration_activity",0.))
		caps=maxi(caps,fx.web_domes.multimesh.visible_instance_count)
		popped=popped or fx.pop_rings.visible
	ok=ok and accepted>1. and caps>0 and float(n["aerator_remaining"])<=.0001
	fx.bubble_target=0.
	for i in 1200:
		fx.advance_bubble_flow(.05);fx.update_ray_bubbles();popped=popped or fx.pop_rings.visible
		if fx.bubble_alive==0:break
	fx.update_ray_bubbles()
	ok=ok and popped and fx.bubble_alive==0 and not fx.web_domes.visible and not fx.pop_rings.visible
	# Coalescence conserves the chosen cubic-volume proxy. Force a nearby
	# pair and a deterministic acceptance by stepping bounded contacts.
	fx.bubble_target=0.;fx.bubble_cycles[0]=.78125;fx.bubble_cycles[1]=.78125
	fx.surface_pos[0]=Vector2(.10,0.);fx.surface_pos[1]=Vector2(.101,0.)
	fx.bubble_serial[0]=1.;fx.bubble_serial[1]=1.;fx.bubble_rng.seed=12345
	fx.surface_diam[0]=.05;fx.surface_diam[1]=.05
	fx.surface_age[0]=0.;fx.surface_age[1]=0.;fx.surface_life[0]=10.;fx.surface_life[1]=10.;fx.surface_film[0]=1.;fx.surface_film[1]=1.
	for i in 100:
		fx.advance_bubble_flow(.05)
		if fx.bubble_alive==1:break
	ok=ok and fx.bubble_alive==1 and absf(pow(fx.surface_diam[1],3.)-2.*pow(.05,3.))<.000001
	print("BUBBLE_CAP_SMOKE ",ok," accepted=",accepted," peak_caps=",caps," pop=",popped," merged=",fx.surface_diam[1])
	get_tree().quit(0 if ok else 2)

func lamp_hold_smoke():
	set_process(false);LabShell.set_process(false)
	await get_tree().process_frame
	var lamp=render_room.desk_lamp
	var ok=true
	for mouse in [false,true]:
		mouse_world_gesture=mouse
		var pointer=MOUSE_POINTER_ID if mouse else 0
		var point=camera.unproject_position(lamp.head.global_position)
		var before=lamp.head.position;var cam=pivot
		handle_gesture(gestures.press(pointer,point))
		ok=ok and touch_hold_kind=="lamp" and not touch_hold_armed
		advance_touch_hold(touch_hold_started+pointer_hold_ms()-1)
		ok=ok and lamp.drag==0
		touch_hold_started=Time.get_ticks_msec()-pointer_hold_ms()
		advance_touch_hold(Time.get_ticks_msec())
		update_object_outline()
		ok=ok and touch_hold_armed and lamp.drag==1 and object_outline.visible
		lamp.hold_last_ms=Time.get_ticks_msec()-20
		handle_gesture(gestures.drag(pointer,point+Vector2(0,30)))
		var down=lamp.head.position
		ok=ok and lamp.hold_mode==1 and down.y<before.y and absf(down.x-before.x)<.0001 and absf(down.z-before.z)<.0001
		var aim_before=lamp.desired_aim
		lamp.hold_last_ms=Time.get_ticks_msec()-230
		handle_gesture(gestures.drag(pointer,point+Vector2(30,30)))
		ok=ok and lamp.hold_mode==2 and lamp.desired_aim.distance_to(aim_before)>.01 and lamp.head.position==down
		lamp.hold_last_ms=Time.get_ticks_msec()-20
		handle_gesture(gestures.drag(pointer,point+Vector2(30,-15)))
		ok=ok and lamp.hold_mode==1 and lamp.head.position.y>down.y and pivot==cam
		handle_gesture(gestures.release(pointer,point+Vector2(30,-15)))
		ok=ok and lamp.drag==0 and touch_hold_kind.is_empty()
		mouse_world_gesture=false
	print("LAMP_HOLD_SMOKE ",ok)
	if ok:await lamp_touch_viewport_smoke()
	else:get_tree().quit(2)
func lamp_touch_viewport_smoke():
	var root=get_window()
	var lamp=render_room.desk_lamp
	var ok=true
	for dims in [Vector2i(390,844),Vector2i(844,390)]:
		root.content_scale_size=dims;root.size=dims;LabShell.compact_layout=true;apply_compact(true);await get_tree().process_frame
		show_drawer(-1);LabShell.hide_touch_summary();await get_tree().process_frame
		lamp.head.position.y=3.54;lamp.set_pose()
		pivot=lamp.head.global_position-Vector3.UP*.85;zoom=7.;pitch=.28;yaw=.35;update_camera()
		await get_tree().process_frame
		var point=camera.unproject_position(lamp.head.global_position)
		var center=pivot;var before=lamp.head.position.y;var old_aim=lamp.desired_aim
		gestures.reset();mouse_world_gesture=false;reset_touch_hold()
		var press=InputEventScreenTouch.new();press.index=21;press.position=point;press.pressed=true
		root.push_input(press,true)
		ok=ok and world_area(point) and control_capture=="lamp_head" and touch_hold_kind=="lamp"
		# Native touch plus a compatibility mouse click is still one hold.
		var mouse=InputEventMouseButton.new();mouse.device=InputEvent.DEVICE_ID_EMULATION;mouse.button_index=MOUSE_BUTTON_LEFT;mouse.position=point;mouse.pressed=true;root.push_input(mouse,true)
		touch_hold_started=Time.get_ticks_msec()-pointer_hold_ms()
		advance_touch_hold(Time.get_ticks_msec())
		ok=ok and touch_hold_armed and lamp.drag==1
		var drag=InputEventScreenDrag.new();drag.index=21;drag.position=point+Vector2(0.,30.);drag.relative=Vector2(0.,30.);root.push_input(drag,true)
		var down=lamp.head.position.y
		ok=ok and down<before and lamp.hold_mode==1 and pivot==center
		drag.position=point+Vector2(30.,30.);drag.relative=Vector2(30.,0.);root.push_input(drag,true)
		ok=ok and lamp.desired_aim.distance_to(old_aim)>.01 and lamp.hold_mode==2 and lamp.head.position.y==down
		drag.position=point+Vector2(30.,-10.);drag.relative=Vector2(0.,-40.);root.push_input(drag,true)
		ok=ok and lamp.hold_mode==1 and lamp.head.position.y>down and pivot==center
		press.pressed=false;press.position=drag.position;root.push_input(press,true)
		ok=ok and lamp.drag==0 and control_capture.is_empty() and gestures.touches.is_empty()
		print("LAMP_VIEWPORT_TOUCH ",dims," head=",point," ok=",ok)
	print("LAMP_TOUCH_VIEWPORT_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func touch_hold_smoke():
	set_process(false);LabShell.set_process(false);load_preset(12)
	await get_tree().process_frame
	var apparatus:Node3D=nodes[0]["root"]
	var point=camera.unproject_position(apparatus.position+Vector3.UP*.8)
	var old=apparatus.position;var center=pivot;var ok=pick(point,true)==0
	handle_gesture(gestures.press(0,point))
	ok=ok and touch_hold_id==0 and touch_move_id<0
	update_object_outline()
	ok=ok and not object_outline.visible
	handle_gesture(gestures.release(0,point))
	ok=ok and selected==0 and LabShell.inspector_mode>0 and touch_hold_kind.is_empty() and apparatus.position==old
	LabShell.hide_touch_summary()
	# Early swipe pans; later time passage cannot arm the abandoned hold.
	handle_gesture(gestures.press(0,point))
	handle_gesture(gestures.drag(0,point+Vector2(30,0)))
	advance_touch_hold(Time.get_ticks_msec()+1000)
	ok=ok and apparatus.position==old and pivot.distance_to(center)>.001 and touch_hold_kind.is_empty()
	handle_gesture(gestures.release(0,point+Vector2(30,0)))
	reset_view();point=camera.unproject_position(apparatus.position+Vector3.UP*.8);center=pivot
	handle_gesture(gestures.press(0,point))
	# A 3-pixel jitter stays within the existing 9-pixel tap slop.
	handle_gesture(gestures.drag(0,point+Vector2(3,0)))
	var start=touch_hold_started
	advance_touch_hold(start+TOUCH_MOVE_HOLD_MS-1)
	ok=ok and touch_move_id<0
	touch_hold_started=Time.get_ticks_msec()-400;update_object_outline()
	ok=ok and object_outline.visible and object_outline.line_width>=4. and object_outline.line_material.albedo_color.r>.9 and object_outline.line_material.albedo_color.b<.2
	advance_touch_hold(touch_hold_started+TOUCH_MOVE_HOLD_MS)
	update_object_outline()
	ok=ok and touch_hold_armed and touch_move_id==0 and apparatus.position==old and object_outline.line_width==5. and object_outline.line_material.albedo_color==OUTLINE.HOLD_ARMED
	handle_gesture(gestures.drag(0,point+Vector2(30,0)))
	ok=ok and apparatus.position.distance_to(old)>.01 and pivot==center
	var moved=apparatus.position
	handle_gesture(gestures.release(0,point+Vector2(30,0)))
	ok=ok and touch_hold_kind.is_empty() and touch_move_id<0
	point=camera.unproject_position(apparatus.position+Vector3.UP*.8)
	handle_gesture(gestures.press(0,point));handle_gesture(gestures.press(1,point+Vector2(80,0)))
	advance_touch_hold(Time.get_ticks_msec()+1000)
	ok=ok and touch_hold_kind.is_empty() and touch_move_id<0 and apparatus.position==moved
	var previous_zoom=zoom
	handle_gesture(gestures.drag(0,point-Vector2(30,0)));handle_gesture(gestures.drag(1,point+Vector2(110,0)))
	ok=ok and zoom!=previous_zoom and apparatus.position==moved
	handle_gesture(gestures.release(0,point));handle_gesture(gestures.release(1,point))
	point=camera.unproject_position(apparatus.position+Vector3.UP*.8)
	handle_gesture(gestures.press(0,point));_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok=ok and gestures.touches.is_empty() and touch_hold_kind.is_empty()
	print("TOUCH_HOLD_SMOKE ",ok," moved=",old.distance_to(moved))
	get_tree().quit(0 if ok else 2)

func group_outline_smoke():
	set_process(false);LabShell.set_process(false);load_preset(5)
	await get_tree().process_frame
	var ok=true
	var condenser:Dictionary=nodes[1];var leg:MeshInstance3D=null
	for m in condenser["outline_parts"]:
		if m!=condenser["pick_shell"] and m.position.y<.1:leg=m;break
	ok=ok and is_instance_valid(leg)
	# Hovering any stand part resolves the whole group, including glass and feet.
	var point=camera.unproject_position(leg.global_position+Vector3.UP*.035)
	var hit=physical_ray_pick(point)
	ok=ok and int(hit.get("id",-1))==1
	show_logical_outline(hit,false)
	ok=ok and object_outline.visible and object_outline.sources.has(condenser["pick_shell"]) and object_outline.sources.has(leg) and object_outline.sources.size()>3
	var old_mesh=object_outline.mesh
	show_logical_outline({"kind":"vessel","id":1},true)
	ok=ok and object_outline.mesh==old_mesh and object_outline.line_material.albedo_color==OUTLINE.SELECTED
	var key="0:1-1:0";var hose:Dictionary=hose_nodes[key]
	show_logical_outline({"kind":"link","link":key,"mesh":hose["a"]},false)
	ok=ok and object_outline.sources.size()==3 and object_outline.sources.has(hose["tube"]) and object_outline.sources.has(hose["b"])
	show_logical_outline({"kind":"link","link":key,"valve":true},true)
	ok=ok and not object_outline.sources.has(hose["tube"]) and object_outline.sources.has(hose["valve"]["handle"])
	begin_touch_hold("vessel",1,leg);touch_hold_started=Time.get_ticks_msec()-400;update_object_outline()
	ok=ok and object_outline.sources.has(condenser["pick_shell"]) and object_outline.sources.has(leg) and object_outline.line_material.albedo_color.a<1.
	reset_touch_hold();object_outline.clear_group()
	ok=ok and not object_outline.visible and object_outline.sources.is_empty()
	print("GROUP_OUTLINE_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func potassium_showcase_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.POTASSIUM_SHOWCASE);await get_tree().process_frame
	var ok=nodes.size()==2 and visual_variant_button.visible and not PRESETS.VISIBLE.has(PRESETS.POTASSIUM_SHOWCASE)
	run_note(0);run_note(1)
	for id in [0,1]:
		var fx=nodes[id].get("surface_activity",{}).get("Potassium")
		if fx==null:ok=false;continue
		var start=fx.pos;var light=false;var vapor=false;var moved=false
		for i in 160:
			fx.tick(.05,false,1.,float(nodes[id]["level"]),0.)
			light=light or fx.flame_outer.visible;vapor=vapor or fx.haze.any(func(x):return x.visible);moved=moved or fx.pos.distance_to(start)>.01
		var row=row_for(id)
		ok=ok and fx.reaction_confirmed and light and vapor and moved and row["keys"].has("Potassium hydroxide") and row.get("formal_released",{}).has("Hydrogen") and not fx.active
	print("POTASSIUM_SHOWCASE_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func control_capture_smoke():
	set_process(false);LabShell.set_process(false);get_window().content_scale_size=Vector2i(1280,800);LabShell.compact_layout=false;apply_compact(false);load_preset(5);await get_tree().process_frame
	zoom=8.;update_camera()
	var ok=true;var link:Dictionary=hose_nodes.values()[0]
	var valve:Node3D=link["valve"]["handle"]
	var point=camera.unproject_position(valve.global_position)
	for mouse in [false,true]:
		mouse_world_gesture=mouse;var pointer=MOUSE_POINTER_ID if mouse else 0
		var center=pivot;var was=int(world.link_valves()[int(link["idx"])])
		handle_gesture(gestures.press(pointer,point))
		ok=ok and control_capture=="valve"
		handle_gesture(gestures.drag(pointer,point+Vector2(40,20)))
		ok=ok and pivot==center and int(world.link_valves()[int(link["idx"])])==was
		handle_gesture(gestures.release(pointer,point+Vector2(40,20)))
		ok=ok and control_capture.is_empty()
		handle_gesture(gestures.press(pointer,point));handle_gesture(gestures.release(pointer,point))
		ok=ok and int(world.link_valves()[int(link["idx"])])!=was and control_capture.is_empty() and pivot==center
		mouse_world_gesture=false
	load_preset(0);await get_tree().process_frame
	var lamp=render_room.desk_lamp
	var switch_point=camera.unproject_position(lamp.switch.global_position)
	var center=pivot;var on=lamp.enabled
	handle_gesture(gestures.press(0,switch_point));ok=ok and control_capture=="lamp_switch"
	handle_gesture(gestures.drag(0,switch_point+Vector2(50,0)));ok=ok and pivot==center and lamp.enabled==on
	handle_gesture(gestures.release(0,switch_point+Vector2(50,0)));ok=ok and control_capture.is_empty()
	handle_gesture(gestures.press(0,switch_point));handle_gesture(gestures.release(0,switch_point));ok=ok and lamp.enabled!=on and control_capture.is_empty()
	load_preset(PRESETS.SURFACE_ACTIVITY);await get_tree().process_frame
	center=pivot
	var idx=0;var sprite:Sprite3D=note_visuals[idx];var pixel=note_actions[idx].get_global_rect().get_center()-Vector2(note_viewports[idx].size)*.5
	var action_point=camera.unproject_position(sprite.global_position+sprite.global_basis.x*pixel.x*sprite.pixel_size-sprite.global_basis.y*pixel.y*sprite.pixel_size)
	handle_gesture(gestures.press(0,action_point));ok=ok and control_capture=="note_button"
	handle_gesture(gestures.drag(0,action_point+Vector2(40,0)));ok=ok and pivot==center and not notes[idx]["done"]
	handle_gesture(gestures.release(0,action_point+Vector2(40,0)));ok=ok and control_capture.is_empty()
	print("CONTROL_CAPTURE_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)

func stopper_smoke():
	set_process(false);LabShell.set_process(false);load_preset(0)
	var a=place_vessel(1,Vector3(-1.8,0,0));var b=place_vessel(3,Vector3(1.8,0,0))
	world.closure(a,1);world.connect_ports(a,1,b,0);refresh_world(true)
	zoom=8.;update_camera();await get_tree().process_frame
	var n:Dictionary=nodes[a];var plug:Node3D=n["vent"]
	var origin=camera.unproject_position(plug.global_position)
	begin_vent(a,origin);move_vent(origin+Vector2(5.,0.));var ok=int(row_for(a)["closure"])==1
	move_vent(origin+Vector2(18.,0.));ok=ok and int(row_for(a)["closure"])==0 and world.links().size()==5
	ok=ok and camera.unproject_position(plug.global_position).distance_to(origin+Vector2(18.,0.))<1.
	finish_vent();var park:Vector3=n["vent_park"]
	var offset=park-vent_seat(n);ok=ok and absf(park.y-(float(n["height"])+.19))<.001 and Vector2(offset.x,offset.z).length()>=.17 and Vector2(offset.x,offset.z).length()<=.31
	ok=ok and plug.position.distance_to(park)>.01
	for i in 20:tick_vent_pose(a,0,.03)
	ok=ok and plug.position.is_equal_approx(park) and absf(plug.basis.y.dot(Vector3.UP))<.02
	var parked=camera.unproject_position(plug.global_position);var mouth=camera.unproject_position(n["root"].to_global(vent_seat(n)))
	begin_vent(a,parked);move_vent(mouth);finish_vent()
	ok=ok and int(row_for(a)["closure"])==1 and world.links().size()==5
	for i in 20:tick_vent_pose(a,1,.03)
	ok=ok and plug.position.is_equal_approx(vent_seat(n)) and plug.basis.y.dot(Vector3.UP)>.99
	var tp=camera.unproject_position(plug.to_global(Vector3(0.,.085,0.)))
	# In a packed bench the exact tiny knob can have nearby pick candidates;
	# this fixture exercises the actual shared stationary-hold recognizer.
	var pressed=gestures.press(91,tp);handle_gesture(pressed)
	ok=ok and touch_hold_kind=="stopper" and control_capture=="stopper" and vent_drag<0
	advance_touch_hold(touch_hold_started+TOUCH_MOVE_HOLD_MS-1);ok=ok and vent_drag<0
	advance_touch_hold(touch_hold_started+TOUCH_MOVE_HOLD_MS);ok=ok and vent_drag==a and touch_hold_armed
	handle_gesture(gestures.drag(91,tp+Vector2(-48.,34.)));ok=ok and int(row_for(a)["closure"])==0
	handle_gesture(gestures.press(92,tp+Vector2(10.,10.)));ok=ok and vent_drag<0 and int(row_for(a)["closure"])==0
	gestures.reset();handle_gesture({"kind":"cancel"})
	for i in 20:tick_vent_pose(a,0,.03)
	parked=camera.unproject_position(plug.global_position);begin_vent(a,parked);move_vent(mouth);finish_vent(true)
	ok=ok and int(row_for(a)["closure"])==0 and world.links().size()==5
	var scene:Dictionary=JSON.parse_string(JSON.stringify(capture_experiment_scene(),"",true,true))
	ok=ok and restore_experiment_scene(scene).is_empty() and int(row_for(a)["closure"])==0 and world.links().size()==5
	for i in 20:tick_vent_pose(a,0,.03)
	ok=ok and nodes[a]["vent"].position.is_equal_approx(nodes[a]["vent_park"])
	for mouse in [false,true]:
		world.closure(a,1);refresh_world(true)
		for i in 20:tick_vent_pose(a,1,.03)
		var p=camera.unproject_position(nodes[a]["vent"].to_global(Vector3(0.,.085,0.)))
		var center=pivot;mouse_world_gesture=mouse;var pointer=MOUSE_POINTER_ID if mouse else 0
		handle_gesture(gestures.press(pointer,p));ok=ok and control_capture=="stopper"
		handle_gesture(gestures.drag(pointer,p+Vector2(-35.,-25.)))
		ok=ok and int(row_for(a)["closure"])==0 and pivot==center and vent_drag==a
		handle_gesture(gestures.release(pointer,p+Vector2(-35.,-25.)));mouse_world_gesture=false
		ok=ok and control_capture.is_empty() and vent_drag<0
	print("SANDBOX_STOPPER ",ok," parking=",park," closure=",row_for(a)["closure"]," links=",world.links().size()/5)
	get_tree().quit(0 if ok else 2)

func history_smoke():
	set_process(false);LabShell.set_process(false);load_preset(0);var id=place_vessel(0,Vector3.ZERO)
	world.dose(id,"Water",0,10.);world.dose(id,"Sucrose",0,1.);refresh_world(true)
	var group="v/"+str(id);var water=HISTORY.key("I",0,"Water");var sugar=HISTORY.key("I",0,"Sucrose")
	var ok=lab_history.view(group).has(water) and lab_history.view(group).has(sugar)
	var before=float(lab_history.view(group)[sugar][-1].y)
	world.step(1.);world.dose(id,"Water",0,10.);refresh_world(true)
	var points:PackedVector2Array=lab_history.view(group)[water]
	ok=ok and points.size()>=2 and points[-1].y>points[0].y and is_equal_approx(float(lab_history.view(group)[sugar][-1].y),before)
	var fixture=HISTORY.new()
	for i in 200:
		fixture.begin(float(i),i*250,true);fixture.record("test",{"x":float(i)},true)
	ok=ok and fixture.view("test")["x"].size()==HISTORY.MAX_POINTS
	fixture.begin(200.,50000,true);fixture.record("test",{},false);ok=ok and not is_finite(fixture.view("test")["x"][-1].y)
	fixture.begin(201.,50250,true);fixture.record("test",{},true);ok=ok and fixture.view("test")["x"][-1].y==0.
	var card=LabShell.molecule_hover;var target={"kind":"vessel","id":id}
	LabShell.refresh_card(self,target);await get_tree().process_frame
	ok=ok and card.entries.size()>0 and card.current_dashboard["history"].has(water)
	var size_before=card.size
	LabShell.refresh_card(self,target);await get_tree().process_frame
	ok=ok and card.size==size_before
	load_preset(0);ok=ok and lab_history.view(group).is_empty()
	print("SANDBOX_HISTORY ",ok," points=",points.size()," water=",points[0].y," -> ",points[-1].y," sucrose=",before)
	get_tree().quit(0 if ok else 2)

func toy_smoke():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.CONNECTED)
	var old_time=world.time();var old_links=world.links().size();var ok=is_instance_valid(bench_toy) and bench_toy.get_child_count()==3 and not bench_toy.is_processing()
	pivot=bench_toy.position+Vector3(0.,-.36,0.);zoom=2.2;yaw=.10;pitch=.21;update_camera()
	var point=camera.unproject_position(bench_toy.to_global(Vector3(0.,.65,0.)))
	ok=ok and is_finite(bench_toy.hit(camera,point))
	world_tap(point,true);bench_toy._process(.1);ok=ok and bench_toy.angle.length()>.01
	for i in 240:bench_toy._process(.016)
	ok=ok and bench_toy.angle.length()<.002 and not bench_toy.is_processing() and world.time()==old_time and world.links().size()==old_links
	print("SANDBOX_TOY ",ok," meshes=",bench_toy.get_child_count()," age=",world.time())
	get_tree().quit(0 if ok else 2)

func toy_preview():
	set_process(false);LabShell.set_process(false);load_preset(PRESETS.CONNECTED)
	pivot=bench_toy.position+Vector3(0.,-.36,0.);zoom=2.2;yaw=.10;pitch=.21;update_camera()
	await get_tree().create_timer(.7).timeout;await RenderingServer.frame_post_draw
	var path=ProjectSettings.globalize_path("res://../target/bench-toy-preview.png")
	get_viewport().get_texture().get_image().save_png(path);print("TOY_PREVIEW ",path);get_tree().quit(0)

# Local visual acceptance fixture: exercises RTX diagnostic material and
# restores normal crystal view. It never runs in normal or web startup.
func rt_crystal_check():
	load_preset(4);set_layer(SURFACE.LAYER);refresh_world(true)
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-surface-check.png"))
	print("RTX_SURFACE_FIXTURE ",nodes.size()," layer=",view_layer)
	set_layer(0);refresh_world(true)
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-crystal-check.png"))
	print("RTX_CRYSTAL_FIXTURE ",nodes.size()," layer=",view_layer)

func rt_azeotrope_preview():
	load_preset(16);set_layer(0);refresh_world(true)
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-azeotrope-preview.png"))
	print("RTX_AZEOTROPE_FIXTURE ",nodes.size()," layer=",view_layer)

func rt_settings_check():
	set_layer(SURFACE.LAYER);refresh_world(true)
	await get_tree().create_timer(1.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-inner-temperature.png"))
	print("RTX_INNER_TEMPERATURE_FIXTURE ",nodes.size()," optical=",SURFACE.is_glass(nodes[0]["pick_shell"].material_override)," pigment=",nodes[0]["surface_inner"].visible)
	set_layer(0);refresh_world(true)
	rt_preview.settings_panel.show();rt_preview.settings_panel.position=(get_viewport().get_visible_rect().size-rt_preview.settings_panel.size)*.5
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-graphics-settings.png"))
	rt_preview.settings_panel.hide()

# Geometry updates only when the quantized shape changes, not on every frame.
func surface_spin_depth(n:Dictionary,y:float)->float:
	if int(n["kind"]) in [4,5]:return 0.
	var radius=GEOM.radius_at(n["profile"],y)
	var spin=clampf(float(n["phase_fx"].spin_surface),0.,1.)
	return snappedf(minf(.18,radius*.23*spin*spin),.006)
func rebuild_liquid_surface(n:Dictionary,y:float,depth:float):
	var p:PackedVector2Array=n["profile"]
	var wet:Dictionary=n.get("wetting_profile",{})
	var shape=GEOM.wet_surface(p,y,depth,float(wet.get("length_scene",0.)),float(wet.get("angle",90.)))
	var rim=float(shape["rim"]);var fluid=GEOM.interval(p,p[0].x,rim)
	for j in fluid.size():fluid[j].y=maxf(.0001,fluid[j].y-.003)
	if fluid.size()<2:return
	fluid[0].x=minf(rim-.00001,p[0].x+.001)
	var cap:PackedVector2Array=shape["cap"]
	n["liquid"].mesh=GEOM.lathe(fluid,true,true,float(shape["depth"]),cap)
	n["vortex_mesh_depth"]=depth;n["wetting_shape"]=shape
	var mat:ShaderMaterial=n["fluid_mat"];mat.set_shader_parameter("vortex_depth",float(shape["depth"]));mat.set_shader_parameter("vortex_rim",rim);mat.set_shader_parameter("vortex_radius",fluid[-1].y);mat.set_meta("rt_vortex_geometry",float(shape["depth"]))
	mat.set_shader_parameter("geometric_meniscus",not cap.is_empty())
	var fx=n["phase_fx"];fx.vortex_rim=rim;fx.vortex_depth=float(shape["depth"]);fx.vortex_radius=fluid[-1].y
func update_vortex_surface(n:Dictionary):
	if n.get("puddle_active",false) or int(n["kind"]) in [4,5] or float(n["drawn_fill"])<=.000001:return
	var y=float(n["level"]);var depth=surface_spin_depth(n,y)
	if absf(float(n.get("vortex_mesh_depth",-1.))-depth)<.0001:return
	rebuild_liquid_surface(n,y,depth)

# Source locations are projection of accepted solver fluxes, not extra mass.
# Condensation currently has wall bands but no azimuth field: distribute
# those arrivals over deterministic sectors rather than inventing measurements.
func puddle_inlets(id:int,n:Dictionary,d:Dictionary)->Array:
	var result:Array=[]
	var links:PackedFloat32Array=world.links();var rates:PackedFloat32Array=world.link_flows();var valves:PackedInt32Array=world.link_valves()
	for i in range(0,links.size(),5):
		if int(links[i+1])<2 or valves[int(i/5)]==0:continue
		var flow=float(rates[int(i/5)*2+1]);var dest=int(links[i+2]) if flow>0. else int(links[i])
		if dest!=id or absf(flow)<=1e-12:continue
		var port=int(links[i+3]) if flow>0. else int(links[i+1])
		if port<0 or port>=n["port_mounts"].size():continue
		var seat:Vector3=n["port_mounts"][port].seat
		result.append({"point":Vector2(seat.x,seat.z).normalized()*.78,"weight":absf(flow)})
	var condensed=maxf(0.,float(d.get("condensing_ml_s",0.)))
	if condensed>1e-12:
		for j in 4:result.append({"point":Vector2.from_angle(float(j)*TAU/4.+float(id)*.39)*.73,"weight":condensed*.25})
	for job in flow_jobs:
		if int(job.get("target",-1))==id and int(job.get("phase",-1))==0 and not job.get("sealed",false):
			var q=maxf(0.,float(job.get("accepted_rate",0.)))
			if q>0.:result.append({"point":Vector2.ZERO,"weight":q})
	return result

# Local wall runoff from an actual incoming liquid-port flux. The thin film
# is visual only, never a new chemical reservoir or a transfer path.
func update_wall_inflow(link:Dictionary,id:int,port:int,amount:float,dt:float):
	if not nodes.has(id) or int(nodes[id]["kind"]) in [4,5] or port<2 or amount<.006:
		if link.has("wall_stream"):link["wall_stream"].show_flow(0.,false)
		return
	var n=nodes[id];var mount=n["port_mounts"][port];var profile:PackedVector2Array=n["profile"]
	var start:Vector3=mount.seat;var bottom=maxf(profile[0].x+.015,float(n["level"])+.004)
	if bottom>start.y-.028:
		if link.has("wall_stream"):link["wall_stream"].show_flow(0.,false)
		return
	var parent:Node3D=link["root"]
	if not link.has("wall_stream"):
		var stream=TUBE_CONTENT.new();parent.add_child(stream);stream.build(false);link["wall_stream"]=stream
	var key=[id,port,snappedf(bottom,.015),n["root"].global_transform,parent.global_transform]
	var stream=link["wall_stream"]
	if link.get("wall_path_key",[])!=key:
		link["wall_path_key"]=key;var pts=PackedVector3Array();var directions=PackedVector3Array();var radial=Vector3(start.x,0.,start.z).normalized()
		for i in 28:
			var t=float(i)/27.;var y=lerpf(start.y-.009,bottom,t);var r=maxf(.001,GEOM.radius_at(profile,y)-.010)
			var bend=(.035*sin(t*9.+float(id))+.018*sin(t*19.+float(port)))*smoothstep(0.,.20,t)
			var normal=radial.rotated(Vector3.UP,bend)
			var point=normal*r+Vector3.UP*y;pts.append(parent.to_local(n["root"].to_global(point)))
			directions.append((parent.global_basis.inverse()*n["root"].global_basis*normal).normalized())
		stream.route(pts,.060,0.,directions)
	stream.show_flow(amount,false);stream.tick(dt,paused,animation_rate)

func rt_vortex_check():
	load_preset(12);set_layer(0);world.equipment(0,false,25.,1.,true);refresh_world(true)
	for i in 30:world.step(.15)
	refresh_world(true)
	await get_tree().create_timer(4.0).timeout
	var n=nodes[0];var fx=n["phase_fx"]
	var wet_shape:Dictionary=n.get("wetting_shape",{});var cap:PackedVector2Array=wet_shape.get("cap",PackedVector2Array())
	var loss=absf((GEOM.volume_until(n["profile"],fx.vortex_rim)+GEOM.cap_volume_delta(cap,fx.vortex_rim) if not cap.is_empty() else GEOM.vortex_volume(n["profile"],fx.vortex_rim,fx.vortex_depth))-GEOM.volume_until(n["profile"],n["level"]))
	print("RTX_VORTEX_FIXTURE depth=",fx.vortex_depth," rim=",fx.vortex_rim," level=",n["level"]," volume_error=",loss)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-vortex-check.png"))
	set_layer(2);refresh_world(true)
	await get_tree().create_timer(.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-wet-ph-check.png"))
	load_preset(PRESETS.CONNECTED);set_layer(0);refresh_world(true)


# Explicit rendering-only regression fixture: no artificial chemistry state
# is saved, and the ordinary interactive experiment is restored at the end.
func rt_runoff_check():
	await get_tree().create_timer(1.).timeout
	var old=[pivot,zoom,yaw,pitch,view_layer,paused]
	paused=true
	set_layer(4);refresh_world(true);batch_preset=true
	for n in nodes.values():
		if int(n["kind"]) in [1,5]:
			var fx=n["phase_fx"];fx.wet=.76;fx.wet_target=.76;fx.last_wet=.76;fx.runoff=.57;fx.runoff_target=.57
			fx.glass_mat.set_shader_parameter("condensation",.76)
			fx.glass_mat.set_shader_parameter("wet_runoff",.57)
			fx.glass_mat.set_shader_parameter("wet_cold",Vector3(.92,.9,.95))
			fx.glass_mat.set_shader_parameter("effect_clock",3.7)
	if nodes.has(0):
		pivot=nodes[0]["root"].position+Vector3(.9,.65,0.);zoom=5.5;yaw=.10;pitch=.21;update_camera()
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-runoff-check.png"))
	print("RTX_RUNOFF_FIXTURE captured")
	batch_preset=false;pivot=old[0];zoom=old[1];yaw=old[2];pitch=old[3];paused=old[5];update_camera()
	load_preset(PRESETS.CONNECTED);set_layer(0);refresh_world(true)


func reaction_card_smoke():
	set_process(false)
	var target={"kind":"vessel","id":0}
	var card=LabShell.molecule_hover
	var ok=true
	var results:Array=[]
	for order in [[0,1],[1,0]]:
		load_preset(PRESETS.ACYL_REFERENCE)
		var sample=molecule_sample_for(target)
		var stats=molecule_dashboard_for(target,sample)
		card.set_sample(sample,stats)
		ok=ok and rows.size()==1 and card.row_count==0
		run_note(order[0])
		refresh_world(true)
		sample=molecule_sample_for(target);stats=molecule_dashboard_for(target,sample)
		card.set_sample(sample,stats)
		ok=ok and card.row_count==1 and float(sample["reaction_metrics"]["conversion"])==0.
		var metrics:Dictionary={}
		for m in stats["slots"]:metrics[m["label"]]=m["value"]
		ok=ok and str(metrics.get("T","--"))!="--" and str(metrics.get("p","--"))!="--" and str(metrics.get("Fill","--"))!="--"
		ok=ok and not metrics.has("pH") and metrics.has("A/B")
		print("SHARED_CARD_FIELDS ",metrics)
		run_note(order[1])
		for i in 30:world.step(.1)
		refresh_world(true)
		sample=molecule_sample_for(target);stats=molecule_dashboard_for(target,sample)
		card.set_sample(sample,stats)
		ok=ok and card.row_count==4 and float(sample["reaction_metrics"]["conversion"])>0.
		ok=ok and sample["generated_species"].has("N,N-Diethylacetamide")
		var marked=0
		for entry in card.entries.values():
			var style=entry["row"].get_theme_stylebox("panel") as StyleBoxFlat
			if style!=null and style.get_border_width(SIDE_LEFT)==2:marked+=1
		ok=ok and marked==2
		results.append(float(sample["reaction_metrics"]["conversion"]))
	ok=ok and is_equal_approx(results[0],results[1])
	load_preset(10)
	world.step(.1)
	refresh_world(true)
	var old=molecule_sample_for(target)
	ok=ok and old.get("generated_species",[]).has("Acetic acid")
	print("REACTION_CARD_SMOKE ",ok," orders=",results," old_preset=",old.get("generated_species",[]))
	get_tree().quit(0 if ok else 2)

func provenance_fraction(sample:Dictionary,key:String,phase:int)->float:
	for i in sample.get("keys",[]).size():
		if str(sample["keys"][i])==key and int(sample["phases"][i])==phase:return float(sample["generated_fraction"][i])
	return -1.
func provenance_smoke():
	set_process(false);load_preset(PRESETS.PROVENANCE)
	var a={"kind":"vessel","id":0};var b={"kind":"vessel","id":1}
	for i in 100:world.step(.1)
	refresh_world(true)
	var first=molecule_sample_for(a);var ok=provenance_fraction(first,"Water",0)==0. and provenance_fraction(first,"Acetic acid",0)>.99
	run_note(1);run_note(2)
	for i in 100:
		advance_flow(.1);world.step(.1)
	refresh_world(true)
	var second=molecule_sample_for(a);var fraction=provenance_fraction(second,"Water",0)
	ok=ok and fraction>0.01 and fraction<1.
	var card=LabShell.molecule_hover;card.set_sample(second,molecule_dashboard_for(a,second))
	var badge=""
	for key in card.entries:
		if str(key).contains("Water") and card.entries[key]["provenance"].visible:badge=card.entries[key]["provenance"].text
	ok=ok and not badge.is_empty()
	var moved=world.pour(0,1,1.,false);refresh_world(true)
	var mixed=provenance_fraction(molecule_sample_for(b),"Water",0)
	ok=ok and moved>0. and mixed>0. and mixed<fraction
	print("PROVENANCE_SMOKE ",ok," source=",fraction," receiver=",mixed," badge=",badge)
	get_tree().quit(0 if ok else 2)

func rt_optical_medium_check():
	await get_tree().create_timer(.7).timeout
	load_preset(PRESETS.TURBIDITY);set_layer(0);refresh_world(true)
	world.dose(0,"Calcium carbonate",1,1.);world.equipment(0,false,25.,.85,true)
	for i in 45:world.step(.15)
	refresh_world(true)
	pivot=Vector3(0.,.75,0.);zoom=7.;yaw=.12;pitch=.47;update_camera()
	await get_tree().create_timer(2.).timeout
	await RenderingServer.frame_post_draw
	var coefficient=float(nodes[0]["fluid_mat"].get_shader_parameter("volume_scattering"))
	var other=float(nodes[1]["fluid_mat"].get_shader_parameter("volume_scattering"))
	print("RTX_OPTICAL_MEDIUM ",rt_preview.enabled," scatter=",coefficient," clear=",other," fps=",Engine.get_frames_per_second())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-optical-medium.png"))
	var lamp=render_room.desk_lamp
	var target=nodes[0]["root"].global_position+Vector3(0.,float(nodes[0]["level"])*.65,0.)
	lamp.global_position=Vector3(-4.2,0.,-.5)
	lamp.head.position=Vector3(1.,1.62,.45)
	lamp.aim=(target-lamp.head.global_position).normalized();lamp.desired_aim=lamp.aim;lamp.set_pose();lamp.set_power(true)
	pivot=target;zoom=4.4;yaw=.15;pitch=.21;update_camera()
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var lit=get_viewport().get_texture().get_image()
	lit.save_png(ProjectSettings.globalize_path("res://../target/rt-optical-lamp-on.png"))
	lamp.set_power(false)
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var dark=get_viewport().get_texture().get_image()
	dark.save_png(ProjectSettings.globalize_path("res://../target/rt-optical-lamp-off.png"))
	var proxies=rt_preview.sprite_changes.size()
	print("RTX_LAMP_AND_PAPER proxies=",proxies," light off=",lamp.light.light_energy)
	get_tree().quit(0 if coefficient>.05 and other==0. and rt_preview.enabled and proxies>=2 else 2)

func optical_medium_smoke():
	set_process(false);load_preset(PRESETS.TURBIDITY);set_layer(0);refresh_world(true)
	var start=row_for(0)
	var clear=OPTICAL.scattering_per_m(start)
	var ok=clear==0.
	world.dose(0,"Calcium carbonate",1,1.);world.equipment(0,false,25.,.85,true)
	for i in 45:world.step(.15)
	refresh_world(true)
	var mixed=row_for(0);var cloudy=OPTICAL.scattering_per_m(mixed)
	var plotted=float(nodes[0]["fluid_mat"].get_shader_parameter("volume_scattering"))
	var diluted=mixed.duplicate();diluted["liquid_ml"]=float(mixed["liquid_ml"])*2.
	ok=ok and cloudy>clear and plotted>.05 and is_equal_approx(OPTICAL.scattering_per_m(diluted),cloudy*.5)
	print("OPTICAL_MEDIUM_SMOKE ",ok," clear=",clear," cloudy=",cloudy," shader=",plotted)
	get_tree().quit(0 if ok else 2)

func fluorescence_smoke(visual:bool):
	set_process(false)
	if active_preset!=PRESETS.SURFACE_ACTIVITY:load_preset(PRESETS.SURFACE_ACTIVITY)
	set_layer(0);refresh_world(true)
	var lamp=render_room.desk_lamp;var fm:ShaderMaterial=nodes[0]["fluid_mat"]
	refresh_fluorescence();var before=float(fm.get_meta("rt_fluorescence",{}).get("peak",0.))
	run_note(0)
	for i in 20:advance_flow(.05);world.step(.05)
	refresh_world(true);refresh_fluorescence()
	var after=float(fm.get_meta("rt_fluorescence",{}).get("peak",0.))
	var field:PackedFloat32Array=world.fluorescence_field(0,365.)
	var peak=0.;var min_cell=1.
	for k in range(0,field.size(),6):peak=maxf(peak,field[k+5]);min_cell=minf(min_cell,field[k+5])
	var ok=after>before*2. and peak>min_cell*2. and notes[0]["done"] and row_for(0)["keys"].has("Acetic acid")
	lamp.set_power(false);refresh_fluorescence();ok=ok and not lamp.enabled and lamp.uv_enabled and fm.get_shader_parameter("fluorescence_active")
	if visual:
		paused=true;set_process(true)
		pivot=nodes[0]["root"].position+Vector3(0.,.35,.3);zoom=5.6;yaw=.22;pitch=.24;update_camera()
		if is_instance_valid(rt_preview):rt_preview.sync_meshes()
		await get_tree().create_timer(2.0).timeout;await RenderingServer.frame_post_draw
		var label="rt" if is_instance_valid(rt_preview) and rt_preview.enabled else "web-fallback"
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/fluorescence-"+label+"-on.png"))
		for i in 200:world.step(.15)
		refresh_world(true);refresh_fluorescence()
		var mixed:PackedFloat32Array=world.fluorescence_field(0,365.);var mixed_peak=0.;var mixed_min=1.
		for k in range(0,mixed.size(),6):mixed_peak=maxf(mixed_peak,mixed[k+5]);mixed_min=minf(mixed_min,mixed[k+5])
		print("UV_MIXED ",mixed_peak," min=",mixed_min)
		if is_instance_valid(rt_preview):rt_preview.sync_meshes()
		await get_tree().create_timer(1.5).timeout;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/fluorescence-"+label+"-mixed.png"))
	lamp.set_uv_power(false);refresh_fluorescence();ok=ok and not fm.get_shader_parameter("fluorescence_active") and not fm.has_meta("rt_fluorescence")
	if visual:
		if is_instance_valid(rt_preview):rt_preview.sync_meshes()
		await get_tree().create_timer(1.0).timeout;await RenderingServer.frame_post_draw
		var label="rt" if is_instance_valid(rt_preview) and rt_preview.enabled else "web-fallback"
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/fluorescence-"+label+"-off.png"))
	print("FLUORESCENCE_SMOKE ",ok," before=",before," after=",after," field_peak=",peak," field_min=",min_cell," released=",notes[0]["done"])
	get_tree().quit(0 if ok else 2)

func surface_activity_smoke():
	assert(PHASE_FX.rise_factor(.1,.7)<PHASE_FX.rise_factor(.001,.7))
	assert(PHASE_FX.rise_factor(.001,.7)<PHASE_FX.rise_factor(.001,1.3))
	assert(OPTICAL.pure_reference({"keys":["Glycerol"],"phases":[0],"amounts":[10.]}).get("ior",0.)>1.45)
	assert(OPTICAL.pure_reference({"keys":["Water","Glycerol"],"phases":[0,0],"amounts":[10.,10.]}).is_empty())
	set_process(false);load_preset(PRESETS.SURFACE_ACTIVITY);refresh_world(true)
	for i in 12:world.step(.15)
	refresh_world(true)
	var n=nodes[2];var d=row_for(2);var before=float(d["liquid_ml"])
	var ok=COMPOSITION.solid_density("Iron")>COMPOSITION.density_reference(d) and COMPOSITION.solid_density("Potassium")<COMPOSITION.density_reference(d)
	ok=ok and category_names("Solids").has("Potassium") and catalog_phases("Potassium")==[1]
	run_note(2)
	ok=ok and n.has("surface_activity")
	if not ok:print("SURFACE_ACTIVITY_SMOKE false: init");get_tree().quit(2);return
	var fx=n["surface_activity"]["Potassium"]
	run_note(3);run_note(4)
	ok=ok and nodes[3].has("surface_activity") and nodes[4].has("surface_activity")
	if not ok:print("SURFACE_ACTIVITY_SMOKE false: comparison init");get_tree().quit(2);return
	var na=nodes[3]["surface_activity"]["Sodium metal"]
	var pair:Dictionary=nodes[4]["surface_activity"]
	ok=ok and pair.size()==2 and pair.has("Potassium") and pair.has("Sodium metal") and na.visual_intensity<fx.visual_intensity
	ok=ok and CAT.visual_profile("Sodium metal")==CAT.visual_profile("Potassium") and CAT.visual_profile("Sodium")=="" and row_for(3)["keys"].has("Sodium hydroxide") and row_for(4)["keys"].has("Sodium hydroxide")
	for other in [na,pair["Potassium"],pair["Sodium metal"]]:
		for i in 200:other.tick(.05,false,1.,float(n["level"]),0.)
		ok=ok and not other.active and not other.rock.visible
	var result=str(inspection_sample(row_for(4)).get("qualitative_result",""))
	ok=ok and result.contains("KOH") and result.contains("NaOH")
	var start=fx.pos;var moved=false;var on_surface=false;var woke=false;var smoke=false;var film=false
	for i in 200:
		fx.tick(.05,false,1.,float(n["level"]),0.)
		if i==40: moved=fx.pos.distance_to(start)>.01;on_surface=absf(fx.rock.position.y-float(n["level"]))<.1
		if fx.optical_wake().z>.05:woke=true
		if fx.haze.any(func(h):return h.visible):smoke=true
		if fx.films.any(func(f):return f.visible):film=true
		ok=ok and fx.pos.length()<=GEOM.radius_at(n["profile"],float(n["level"]))+.001
	ok=ok and CAT.visual_profile("Potassium")=="surface-skater" and CAT.visual_profile("Iron")=="" and woke and smoke and film and fx.optical_wake().z<.01
	ok=ok and moved and on_surface and not fx.active and not fx.rock.visible and is_equal_approx(fx.progress,1.)
	refresh_world(true)
	var finished=row_for(2)
	ok=ok and finished["keys"].has("Potassium hydroxide") and finished.get("formal_released",{}).has("Hydrogen")
	print("SURFACE_ACTIVITY_SMOKE ",ok," moved=",moved," on_surface=",on_surface," progress=",fx.progress," wake=",woke," smoke=",smoke," film=",film)
	get_tree().quit(0 if ok else 2)

func rt_surface_activity_check():
	await get_tree().create_timer(.8).timeout
	load_preset(PRESETS.SURFACE_ACTIVITY);set_layer(0);refresh_world(true)
	run_note(2);run_note(3);run_note(4)
	await get_tree().create_timer(.9).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-alkali-comparison.png"))
	print("RTX_ALKALI_COMPARISON ",nodes[3]["surface_activity"]["Sodium metal"].active," pair=",nodes[4]["surface_activity"].size())
	pivot=nodes[2]["root"].position+Vector3(0.,.65,0.);zoom=3.9;yaw=.22;pitch=.47;update_camera()
	await get_tree().create_timer(1.7).timeout
	await RenderingServer.frame_post_draw
	var n=nodes[2];var fx=n["surface_activity"]["Potassium"]
	print("RTX_SURFACE_ACTIVITY ",rt_preview.enabled," active=",fx.active," progress=",fx.progress," rock=",fx.rock.visible," trails=",fx.trails.filter(func(t):return t.visible).size())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-surface-activity.png"))
	world.equipment(2,false,25.,1.,true);refresh_world(true)
	for i in 30:world.step(.15)
	refresh_world(true)
	await get_tree().create_timer(2.).timeout
	var spin=float(n["fluid_mat"].get_shader_parameter("bulk_swirl"))
	print("RTX_BULK_SWIRL ",spin," awake=",spin>.05)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/rt-surface-swirl.png"))
	get_tree().quit(0 if spin>.05 else 2)

func dose_impact_smoke():
	set_process(false);LabShell.set_process(false);load_preset(0);set_layer(0);paused=false
	var wet_id=place_vessel(0,Vector3.ZERO);var dry_id=place_vessel(0,Vector3(2.,0.,0.))
	world.closure(wet_id,0);world.closure(dry_id,0);world.dose(wet_id,"Water",0,80./world.molar_volume("Water"));refresh_world(true)
	var fx=nodes[wet_id]["phase_fx"];var dry_fx=nodes[dry_id]["phase_fx"]
	var ok=start_dose(wet_id,"Water",0,300.)
	var job:Dictionary=flow_jobs[-1];job["single_delivery"]=true
	advance_flow(.20);refresh_world(false)
	var v:MeshInstance3D=job.visual;var samples=[]
	for i in 8:update_flow_visuals(.016);samples.append(v.global_position.y)
	ok=ok and samples[0]>samples[-1] and fx.dose_impact_count==0 and float(job.accepted)==0.
	var y=v.global_position.y;paused=true;update_flow_visuals(.3)
	ok=ok and v.global_position.y==y and float(job.accepted)==0.;paused=false
	var previous_model=float(world.time())
	# Model and visual advances are independent: rendering cannot dose or step.
	advance_flow(.65);refresh_world(false)
	var accepted=float(job.accepted)
	for i in 65:update_flow_visuals(.016)
	ok=ok and accepted>299.999 and float(job.accepted)==accepted and float(world.time())==previous_model and flow_jobs.is_empty() and flow_visuals.is_empty()
	ok=ok and fx.dose_impact_count==1 and fx.has_dose_wake() and fx.dose_wakes()[0].z<0.
	var age=float(fx.dose_impacts[0].age);fx.tick(.12,true,1.)
	ok=ok and float(fx.dose_impacts[0].age)==age
	for i in 150:fx.tick(.016,false,1.)
	fx.dose_wakes();ok=ok and fx.dose_impacts.is_empty() and not fx.has_dose_wake()
	# First solid dose into a dry flask never emits a liquid ripple.
	start_dose(dry_id,"Sodium chloride",1,1.);flow_jobs[-1]["single_delivery"]=true
	advance_flow(.85);refresh_world(false)
	for i in 65:update_flow_visuals(.016)
	ok=ok and dry_fx.dose_impact_count==0
	# Refused material/zero accepted and gas are never impact events.
	start_dose(wet_id,"",1,1.);flow_jobs[-1]["single_delivery"]=true
	advance_flow(.85);refresh_world(false)
	for i in 65:update_flow_visuals(.016)
	ok=ok and fx.dose_impact_count==1
	start_dose(wet_id,"Nitrogen",2,1.);advance_flow(.85)
	ok=ok and flow_visuals.is_empty() and fx.dose_impact_count==1
	# Different model speed still advances the same .85 s delivery clock.
	rate=4.;start_dose(wet_id,"Water",0,60.)
	var multi_job:Dictionary=flow_jobs[-1]
	for i in 34:advance_flow(.1/rate);update_flow_visuals(.025)
	refresh_world(false)
	for i in 10:update_flow_visuals(.016)
	ok=ok and absf(float(multi_job.accepted)-60.)<.00001 and fx.dose_impact_count==5 and flow_visuals.is_empty()
	rate=1.
	# Controlled surface population: positive accepted impact pops only nearby
	# existing caps; the rest of the boiling population remains untouched.
	fx.bubble_alive=2;fx.bubble_cycles[0]=.80;fx.bubble_cycles[1]=.80
	fx.surface_pos[0]=Vector2.ZERO;fx.surface_pos[1]=Vector2(GEOM.radius_at(fx.profile,fx.fill_level)*.8,0.)
	var old_cycles=fx.bubble_cycles[1];fx.dose_impact(Vector2.ZERO,1.,true)
	ok=ok and fx.bubble_cycles[0]>=.9375 and fx.bubble_cycles[1]==old_cycles and fx.dose_burst_count==1
	ok=ok and fx.foam_fx.dose_intensity>.9
	print("DOSE_IMPACT_SMOKE ",ok," smooth=",samples," accepted=",accepted," impacts=",fx.dose_impact_count," dry=",dry_fx.dose_impact_count," burst=",fx.dose_burst_count)
	get_tree().quit(0 if ok else 2)

func dose_units_smoke():
	set_process(false);load_preset(0);apply_compact(false)
	var id=place_vessel(0,Vector3.ZERO);world.dose(id,"Water",0,300.);world.closure(id,0);refresh_world(true);choose_vessel(id)
	var ok=is_equal_approx(dose_factor("Water",0,1)*world.molar_volume("Water"),1.)
	ok=ok and is_equal_approx(dose_factor("Water",0,2)*18.015,1000.) and is_equal_approx(dose_factor("Iron",1,2)*float(CAT.info("Iron")["molar_mass_g_mol"]),1000.)
	ok=ok and dose_factor("Iron",1,1)==0. and dose_factor("Potassium",1,0)==1. and dose_factor("Sodium metal",1,2)>0.
	ok=ok and absf(dose_factor("Oxygen",2,1)-101.325/(8.314462618*298.15))<.000001
	select_material("Water");unit.select(2);amount.value=1.;dose_selected(false)
	ok=ok and not flow_jobs.is_empty() and is_equal_approx(float(flow_jobs[-1]["requested"]),dose_factor("Water",0,2))
	for i in 20:advance_flow(.05)
	ok=ok and dose_feedback.text.contains("Accepted") and dose_target_picker.get_item_index(selected)>=0
	select_material("Oxygen");phase.select(2);update_catalog_phase_display();unit.select(1);update_dose_conversion()
	ok=ok and not unit.is_item_disabled(1) and dose_conversion.text.contains("25°C") and dose_conversion.text.contains("101.325")
	select_material("Potassium");ok=ok and amount.visible and unit.visible and phase.visible and unit.is_item_disabled(1) and not unit.is_item_disabled(2)
	# The same Add action accepts only the existing bounded virtual sample,
	# and reports requested vs accepted instead of hiding the amount.
	unit.select(0);amount.value=.5;dose_selected(false)
	ok=ok and dose_feedback.text.contains("accepted") and row_for(selected)["keys"].has("Potassium hydroxide")
	select_material("Iron");ok=ok and unit.is_item_disabled(1) and not unit.is_item_disabled(2) and not unit.is_item_disabled(3)
	ok=ok and left_panel.offset_bottom<=-LabShell.DEBUG_DESKTOP_RESERVE and LabShell.compute_panel.mouse_filter==Control.MOUSE_FILTER_IGNORE
	print("DOSE_UNITS_SMOKE ",ok," water_mass=",dose_factor("Water",0,2)," iron_mass=",dose_factor("Iron",1,2)," jobs=",flow_jobs.size()," requested=",flow_jobs[-1].get("requested",-1.) if not flow_jobs.is_empty() else -1.," volume_locked=",unit.is_item_disabled(1)," mass_locked=",unit.is_item_disabled(2)," bottom=",left_panel.offset_bottom," HUD=",LabShell.compute_panel.mouse_filter)
	get_tree().quit(0 if ok else 2)

func meniscus_smoke():
	set_process(false);load_preset(PRESETS.MENISCUS);refresh_world(true)
	var ok=nodes.size()==3 and absf(WETTING.water_tension(298.15)-.07197)<.00008
	for id in nodes:
		var n:Dictionary=nodes[id];var wet:Dictionary=n.get("wetting_profile",{});var shape:Dictionary=n.get("wetting_shape",{});var cap:PackedVector2Array=shape.get("cap",PackedVector2Array())
		if cap.is_empty():print("MENISCUS fixture missing cap ",id,wet,shape);ok=false;continue
		var rise=cap[-1].y-cap[0].y
		ok=ok and (rise<0. if id==2 else rise>0.) and float(shape["volume_error"])<.001 and n["liquid"].mesh.get_surface_count()==1
		print("MENISCUS_CAP id=",id," rise=",rise," lc_m=",wet.get("capillary_length_m")," error=",shape["volume_error"]," radius=",cap[-1].x)
	var state=capture_experiment_scene();ok=ok and restore_experiment_scene(state).is_empty() and nodes[2].get("wall_wetting")==WETTING.COATED
	var n=nodes[0];rebuild_liquid_surface(n,float(n["level"]),.10);var shape:Dictionary=n["wetting_shape"];ok=ok and not shape["cap"].is_empty() and float(shape["volume_error"])<.001 and float(shape["depth"])>.0
	print("MENISCUS_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)
func meniscus_visual():
	load_preset(PRESETS.MENISCUS);set_layer(0);paused=true;refresh_world(true)
	await get_tree().create_timer(1.5).timeout
	var rt=is_instance_valid(rt_preview) and rt_preview.enabled
	var prefix="meniscus-rt" if rt else "meniscus-webgl"
	for id in [0,1,2]:
		var n:Dictionary=nodes[id];var root:Node3D=n["root"];pivot=root.position+Vector3.UP*(float(n["level"])-.2);yaw=.06;pitch=.22;zoom=3.9;update_camera()
		await get_tree().create_timer(.8).timeout;await RenderingServer.frame_post_draw
		var path=ProjectSettings.globalize_path("res://../target/"+prefix+"-"+str(id)+".png")
		get_viewport().get_texture().get_image().save_png(path)
		print("MENISCUS_VISUAL ",prefix," id=",id," fps=",Engine.get_frames_per_second()," file=",path)
	get_tree().quit(0)

func curated_menu_index(id:int)->int:
	for i in scenario_ui.entries.size():
		var e:Dictionary=scenario_ui.entries[i]
		if e.get("type")=="preset" and int(e.get("index",-1))==id:return i
	return -1
func curated_showcase_smoke():
	set_process(false);LabShell.set_process(false)
	var ok=PRESETS.VISIBLE.size()==12 and presets.size()>=40
	var root=get_window()
	for dims in [Vector2i(1280,800),Vector2i(390,844)]:
		root.content_scale_size=dims;root.size=dims;LabShell.compact_layout=dims.x<940;LabShell.compact_layout_changed.emit(LabShell.compact_layout)
		await get_tree().process_frame
		var seen:Array=[]
		for id in PRESETS.VISIBLE:
			var i=curated_menu_index(id);ok=ok and i>=0
			if i<0:continue
			ok=ok and preset_select.get_item_id(i)==1000+id
			seen.append(id);scenario_ui.mark_clean();scenario_ui.choose(i)
			await get_tree().process_frame
			var d=presets[id];var count_ok=nodes.size()==d["vessels"].size() and notes.size()==d.get("notes",[]).size()
			var layout_ok=true
			for a in notes.size():
				for b in range(a+1,notes.size()):
					var p:Vector3=notes[a]["pos"];var q:Vector3=notes[b]["pos"]
					if absf(p.x-q.x)<2.43 and absf(p.z-q.z)<1.58:layout_ok=false
			for a in nodes:
				for b in nodes:
					if a>=b:continue
					var r:Vector3=nodes[a]["root"].position;var t:Vector3=nodes[b]["root"].position
					if r.distance_to(t)<float(nodes[a]["radius"])+float(nodes[b]["radius"])+.20:layout_ok=false
			var before_ph=float(row_for(4).get("ph",-1.)) if id==PRESETS.AMBIENT_SHOWCASE else -1.
			var action_ok=true
			if dims.x==1280:
				for j in notes.size():
					if not notes[j]["action"].is_empty():run_note(j)
				for step in 30:advance_flow(.05);world.step(.05)
				refresh_world(true)
				for note in notes:
					if not note["action"].is_empty() and not note.get("done",false):action_ok=false;print("CURATED_ACTION_PENDING ",id," ",note["action"])
				if id==PRESETS.AMBIENT_SHOWCASE:
					for step in 100:world.step(.2)
					refresh_world(true);var air=row_for(4);var dissolved=float(NOTE_BINDINGS.amount(air,"Carbon dioxide",true));var oxygen=float(NOTE_BINDINGS.amount(row_for(2),"Oxygen",true));var after_ph=float(air.get("ph",-1.))
					action_ok=action_ok and dissolved>0. and oxygen>0. and after_ph<before_ph and float(row_for(1).get("pressure",0.))>0.
					print("AMBIENT_SHOWCASE dissolved_CO2=",dissolved," dissolved_O2=",oxygen," ph=",before_ph," -> ",after_ph," connected_pressure=",row_for(1).get("pressure"))
				if id==PRESETS.ORGANIC_SHOWCASE:
					action_ok=action_ok and bool(row_for(3).get("acyl_model",false)) and not bool(row_for(0).get("acyl_model",false))
			ok=ok and count_ok and layout_ok and action_ok
			print("CURATED_PRESET ",id," viewport=",dims," count=",count_ok," layout=",layout_ok," buttons=",action_ok)
		ok=ok and seen==PRESETS.VISIBLE and scenario_ui.entries.filter(func(e):return e.get("type")=="preset").size()==PRESETS.VISIBLE.size()
	# Loading an old internal preset remains legal and does not repopulate the chooser.
	load_preset(PRESETS.CONNECTED);ok=ok and nodes.size()==presets[PRESETS.CONNECTED]["vessels"].size() and curated_menu_index(PRESETS.CONNECTED)<0
	print("CURATED_SHOWCASE_SMOKE ",ok)
	get_tree().quit(0 if ok else 2)
func curated_showcase_visual():
	LabShell.set_process(false);var root=get_window();var dims=Vector2i(390,844)
	root.content_scale_size=dims;root.size=dims;LabShell.compact_layout=true;LabShell.compact_layout_changed.emit(true)
	await get_tree().process_frame
	load_preset(PRESETS.SURFACE_ACTIVITY);paused=true;await get_tree().create_timer(.8).timeout;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/curated-portrait.png"))
	preset_select.show_popup();await get_tree().create_timer(.45).timeout;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/curated-portrait-menu.png"))
	preset_select.get_popup().hide();load_preset(PRESETS.AMBIENT_SHOWCASE);paused=true;await get_tree().create_timer(.8).timeout;await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/curated-air-portrait.png"))
	root.content_scale_size=Vector2i(1280,800);root.size=Vector2i(1280,800);LabShell.compact_layout=false;LabShell.compact_layout_changed.emit(false);await get_tree().process_frame
	for id in PRESETS.VISIBLE:
		if id==0:continue
		load_preset(id);paused=true;await get_tree().create_timer(.4).timeout;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/curated-desktop-"+str(id)+".png"))
	print("CURATED_VISUAL_DONE")
	get_tree().quit(0)

# Deterministic cinematic camera path. World and vessel transforms stay
# authoritative; only the observer moves. The final close pass crosses the
# side of the last vessel (never its opaque lid or heater).
func cinematic_set_optics(active:bool):
	cinematic_active=active
	if active:
		if is_instance_valid(equipment_outline):equipment_outline.hide()
		if is_instance_valid(object_outline):object_outline.hide()
		if is_instance_valid(LabShell.molecule_hover):LabShell.molecule_hover.hide()
	for n in nodes.values():
		n["fluid_mat"].set_shader_parameter("cinematic_camera",active)
		var glass=n["root"].get_meta("render_glass_material",null)
		if glass is ShaderMaterial:glass.set_shader_parameter("cinematic_camera",active)

func cinematic_pose(t:float):
	var ids=nodes.keys();ids.sort()
	var target_node:Dictionary=nodes[ids[-1]] if not ids.is_empty() else {}
	var anchor:Vector3=target_node.get("root",self).global_position if not target_node.is_empty() else Vector3(3.5,.4,0.)
	var rad=maxf(.2,float(target_node.get("radius",.9)))
	var shape:PackedVector2Array=target_node.get("profile",PackedVector2Array())
	var bottom=float(shape[0].x) if shape.size()>1 else .08
	var level=clampf(float(target_node.get("level",.7)),bottom+.09,float(target_node.get("height",2.1))-.3)
	var below=anchor.y+lerpf(bottom,level,.45)
	var above=anchor.y+minf(float(target_node.get("height",2.1))-.17,level+.20)
	var inside_x=anchor.x+rad*.28
	# Establishing wide, drifting left flank, over foam, tracking across
	# the table, deliberate shallow immersion, rise, then closing wide.
	var times=[0.,.11,.25,.38,.48,.56,.63,.70,.78,.88,1.]
	var eyes=[Vector3(.48,3.44,11.90),Vector3(-4.9,3.0,6.1),Vector3(-3.1,2.08,3.65),Vector3(-.6,3.36,3.4),Vector3(anchor.x-.8,2.65,4.2),Vector3(inside_x,below,anchor.z+rad+.32),Vector3(inside_x,below,anchor.z+rad*.08),Vector3(inside_x,above,anchor.z+rad*.12),Vector3(anchor.x+.65,above+.26,anchor.z+rad+1.6),Vector3(5.4,3.15,5.5),Vector3(.48,3.44,11.90)]
	var looks=[Vector3(0.,2.,0.),Vector3(-3.3,1.65,0.),Vector3(-1.3,1.65,0.),Vector3(-.8,1.25,0.),Vector3(anchor.x,anchor.y+level,anchor.z),Vector3(inside_x,below,anchor.z-.35),Vector3(inside_x-.22,below+.18,anchor.z-.60),Vector3(anchor.x,anchor.y+level-.02,anchor.z-.48),Vector3(anchor.x,anchor.y+level,anchor.z),Vector3(2.6,1.7,0.),Vector3(0.,2.,0.)]
	var index=0
	while index<times.size()-2 and t>times[index+1]:index+=1
	var u=clampf((t-times[index])/maxf(.001,times[index+1]-times[index]),0.,1.)
	# Cubic interpolation maintains continuous movement between the shot
	# anchors. Ease the endpoints; no sudden cut or teleport.
	if index==0:u=smoothstep(0.,1.,u)
	elif index==times.size()-2:u=smoothstep(0.,1.,u)
	var p:Vector3=eyes[index].cubic_interpolate(eyes[index+1],eyes[maxi(0,index-1)],eyes[mini(eyes.size()-1,index+2)],u)
	var k:Vector3=looks[index].cubic_interpolate(looks[index+1],looks[maxi(0,index-1)],looks[mini(looks.size()-1,index+2)],u)
	p=p.clamp(Vector3(-8.3,.22,-4.95),Vector3(8.3,10.,21.5))
	camera.global_position=p;camera.look_at(k,Vector3.UP)
	camera.rotate_object_local(Vector3(0.,0.,1.),deg_to_rad(4.)*sin(TAU*t)*sin(PI*t))
	if render_room!=null:render_room.update_view(camera.global_position)
	if WORLD_LABELS_ENABLED and is_instance_valid(throughput_overlay):throughput_overlay.orient(camera)

func prepare_native_pt_benchmark(reset:bool=false):
	if reset or active_preset!=PRESETS.FOAM_SHOWCASE:load_preset(PRESETS.FOAM_SHOWCASE)
	set_layer(0);paused=true
	var ids=nodes.keys();ids.sort()
	for i in 120:
		advance_aerators(.10);world.step(.10);refresh_world(false)
		for id in ids:nodes[id]["phase_fx"].tick(.10,false,1.)
	pivot=Vector3(0.,1.15,0.);zoom=12.;yaw=.04;pitch=.12;update_camera()
	for id in ids:
		var fx=nodes[id]["phase_fx"].foam_fx
		print("LAB_PT_BENCH_FOAM vessel=",id," ml=",fx.held_ml," visible=",fx.body.visible," coverage=",fx.coverage)

func foam_showcase_check():
	set_process(false);LabShell.set_process(false);paused=true
	if active_preset!=PRESETS.FOAM_SHOWCASE:load_preset(PRESETS.FOAM_SHOWCASE)
	set_layer(0);await get_tree().process_frame
	var peak=[0.,0.,0.,0.];var cap_peak=[0,0,0,0];var gas_peak=[0.,0.,0.,0.]
	var ids=nodes.keys();ids.sort()
	for i in 120:
		advance_aerators(.10);world.step(.10);refresh_world(false)
		for j in ids.size():
			var fx=nodes[ids[j]]["phase_fx"];fx.tick(.10,false,1.)
			var f=fx.foam_fx
			peak[j]=maxf(peak[j],f.held_ml);cap_peak[j]=maxi(cap_peak[j],f.domes.multimesh.visible_instance_count)
			gas_peak[j]=maxf(gas_peak[j],f.gas_rate)
		if i in [9,49,119]:
			print("FOAM_STEP ",i," gas=",gas_peak," holdup=",peak," caps=",cap_peak)
	var hardware=rt_preview!=null and rt_preview.enabled
	for j in ids.size():
		var f=nodes[ids[j]]["phase_fx"].foam_fx
		print("FOAM_STATE ",j," gas=",f.gas_rate," ml=",f.held_ml," cover=",f.coverage," level=",f.level," top=",f.top," colour=",f.tint," visible=",f.body.visible)
	var ok=ids.size()==4 and cap_peak[0]>0 and cap_peak[1]>0 and cap_peak[2]>0 and cap_peak[3]>0 and peak[3]>peak[2]
	if DisplayServer.get_name()!="headless":
		if is_instance_valid(rt_preview):rt_preview.sync_meshes()
		pivot=Vector3(0.,1.15,0.);zoom=12.;yaw=.04;pitch=.12;update_camera()
		await get_tree().create_timer(2.).timeout;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/foam-overview-"+("rtx" if hardware else "raster")+".png"))
		for j in [0,3]:
			pivot=nodes[ids[j]]["root"].position+Vector3(0.,.70,0.);zoom=3.5;yaw=.12;pitch=.04;update_camera()
			await get_tree().create_timer(1.4).timeout;await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/foam-close-"+str(j)+"-"+("rtx" if hardware else "raster")+".png"))
	print("FOAM_CHECK ",ok," hardware=",hardware," caps=",cap_peak," peak=",peak)
	get_tree().quit(0 if ok else 2)

func solid_material_check():
	set_process(false);LabShell.set_process(false);paused=true
	load_preset(PRESETS.FOAM_SHOWCASE);set_layer(0)
	for i in 80:
		world.step(.10);refresh_world(false)
	var a=nodes[0]["solid_draw"]
	var species:Array=nodes[0]["solid_mesh"].get_meta("composition_species",[])
	var ok=not species.is_empty()
	print("SOLID_MATERIAL_SAMPLE ",species," groups=",a.batches.keys())
	if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	if DisplayServer.get_name()!="headless":
		pivot=nodes[0]["root"].position+Vector3(0.,.32,0.);zoom=3.0;yaw=.15;pitch=.12;update_camera()
		await get_tree().create_timer(1.7).timeout;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/solids-mineral-rtx.png"))
	load_preset(0);set_layer(0);var id=place_vessel(0,Vector3.ZERO)
	world.dose(id,"Water",0,90./world.molar_volume("Water"));world.dose(id,"Iron",1,30.);world.dose(id,"Magnesium",1,15.);world.dose(id,"Iodine",1,7.)
	refresh_world(true)
	var compared=nodes[id]["solid_draw"]
	ok=ok and compared.batches.size()>=3
	print("SOLID_MATERIAL_METALS ",compared.batches.keys()," active=",compared.batches.values().map(func(n):return n.multimesh.visible_instance_count)," ok=",ok)
	if is_instance_valid(rt_preview):rt_preview.sync_meshes()
	if DisplayServer.get_name()!="headless":
		pivot=Vector3(0.,.42,0.);zoom=3.1;yaw=.18;pitch=.18;update_camera()
		await get_tree().create_timer(1.7).timeout;await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../target/solids-metals-rtx.png"))
	get_tree().quit(0 if ok else 2)

func thin_film_smoke():
	set_process(false);LabShell.set_process(false)
	load_preset(PRESETS.THIN_FILM_SHOWCASE)
	var id=int(nodes.keys()[0]);var n:Dictionary=nodes[id]
	var ok=not row_for(id).has("surface_film")
	world.dose(id,"Silicone oil",0,.055);refresh_world(true)
	ok=ok and row_for(id).has("surface_film") and n.thin_film_target.x>20.
	var wall_ref:Vector2=n.thin_film_wall_target
	ok=ok and wall_ref.x>.03 and wall_ref.y>.1
	for i in 12:preload("res://lab_thin_film.gd").animate(n,.05,false)
	ok=ok and n.thin_film_wall_state.y<.03
	for i in 80:preload("res://lab_thin_film.gd").animate(n,.05,false)
	ok=ok and n.thin_film_wall_state.y>.12 and n.thin_film_wall_state.y<wall_ref.y+.001
	# Unknown coating does not inherit the clean-wall optical assumption.
	var film_row:Dictionary=row_for(id).duplicate(true);film_row["wall_surface"]="hydrophobic-coated-glass"
	ok=ok and preload("res://lab_thin_film.gd").wall_reference(film_row,n.profile,float(n.level))==Vector2.ZERO
	ok=ok and n.thin_film_state.w>.9 and n.fluid_mat.has_meta("rt_thin_film")
	var saved:Vector4=n.thin_film_state
	preload("res://lab_thin_film.gd").animate(n,1.,true)
	ok=ok and n.thin_film_state==saved
	world.take(id,"Silicone oil",0,10.);refresh_world(true)
	ok=ok and not n.fluid_mat.has_meta("rt_thin_film")
	load_preset(PRESETS.SOAP_BUBBLES);ok=ok and nodes.size()==2
	print("THIN_FILM_SMOKE ",ok)
	get_tree().quit(0 if ok else 1)
