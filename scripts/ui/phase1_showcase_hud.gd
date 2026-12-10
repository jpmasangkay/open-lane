class_name Phase1ShowcaseHud
extends Control
## Touch- and gamepad-friendly Phase 1 + Phase 2A Showcase toolbar mounted on native HudLayer.
## Row 1: Venues, Narrative Bible Teams, Crowd states, Posterize, Intro Fade, Camera Orbit.
## Row 2: 1P Hero vs 6P 3v3 mode, Canonical Roster Presets, -6"/+6" Wingspan, 12 Hair Styles,
## Accessories, 16+ Procedural Clips, Front/Back Flip, and Hero Turntable Spin.

signal venue_cycle_requested(preset_id: StringName)
signal team_cycle_requested(team_label: String, primary: Color, accent: Color, use_venue_default: bool)
signal posterize_toggle_requested(enabled: bool)
signal intro_fade_button_pressed()
signal camera_orbit_toggled(enabled: bool)

signal rig_view_mode_toggled()
signal rig_preset_cycled()
signal rig_wingspan_cycled()
signal rig_hair_cycled()
signal rig_accessories_cycled()
signal rig_clip_cycled()
signal rig_flip_pressed()
signal rig_turntable_toggled()
signal builder_mode_requested()
signal anim_lab_clip_stepped(delta_idx: int)
signal anim_lab_speed_toggled()
signal anim_lab_pause_toggled()
signal anim_lab_scrub_frames(frame_delta: int)
signal anim_lab_angle_cycled()

const VENUE_ORDER: Array[StringName] = [
	VenuePaletteData.PRESET_DRIVEWAY,
	VenuePaletteData.PRESET_PARK,
	VenuePaletteData.PRESET_SCHOOL_GYM,
	VenuePaletteData.PRESET_COLLEGE_ARENA,
	VenuePaletteData.PRESET_PRO_ARENA,
]

# Verbatim team colors from docs/open_lane_narrative_bible.pdf Section 2
const SAMPLE_TEAM_LABELS: PackedStringArray = [
	"Venue Default",
	"Dunbar HS (Dayton)",
	"St. Vincent-St. Mary",
	"Univ. of Dayton",
	"UCLA Bruins",
	"Cleveland Cavaliers",
	"Boston Celtics",
	"Los Angeles Lakers",
]
const SAMPLE_TEAM_PRIMARIES: PackedColorArray = [
	Color(-1.0, -1.0, -1.0, 1.0), # Sentinel: reset to venue neutral default primary
	Color("#1D4ED8"),
	Color("#166534"),
	Color("#CE1141"),
	Color("#2D68C4"),
	Color("#860038"),
	Color("#007A33"),
	Color("#552583"),
]
const SAMPLE_TEAM_ACCENTS: PackedColorArray = [
	Color(-1.0, -1.0, -1.0, 1.0), # Sentinel: use VenuePaletteData slot [4] default
	Color("#F8FAFC"),
	Color("#EAB308"),
	Color("#004B8D"),
	Color("#F2A900"),
	Color("#FDBB30"),
	Color("#BA9653"),
	Color("#FDB927"),
]

var _venue_idx: int = 0
var _team_idx: int = 0
var _crowd_state: StringName = CrowdSystem.STATE_IDLE
var _posterize_on: bool = false
var _orbit_on: bool = false
var _bar_visible: bool = true
var _accent_color: Color = Color("#e4572e")

var _rig_view_mode: StringName = RigShowcaseController.VIEW_MODE_1P
var _rig_hero_label: String = "Key #7"
var _rig_wingspan_label: String = "SPAN: +0\""
var _rig_hair_label: String = "short_fade"
var _rig_gear_label: String = "Default"
var _rig_clip_label: String = "idle"
var _rig_facing_back: bool = false
var _rig_turntable_on: bool = false
var _lab_slow_mo: bool = false
var _lab_paused: bool = false
var _lab_angle_label: String = "FRONT"
var _lab_time_label: String = "0.00s"

var _accent_strip: ColorRect = null
var _toolbar_panel: PanelContainer = null
var _venue_btn: Button = null
var _team_btn: Button = null
var _idle_btn: Button = null
var _cheer_btn: Button = null
var _groan_btn: Button = null
var _posterize_btn: Button = null
var _fade_btn: Button = null
var _cam_btn: Button = null
var _builder_btn: Button = null
var _collapse_btn: Button = null

var _view_mode_btn: Button = null
var _hero_btn: Button = null
var _span_btn: Button = null
var _hair_btn: Button = null
var _gear_btn: Button = null
var _clip_btn: Button = null
var _flip_btn: Button = null
var _spin_btn: Button = null

var _lab_row: HBoxContainer = null
var _lab_prev_clip_btn: Button = null
var _lab_next_clip_btn: Button = null
var _lab_speed_btn: Button = null
var _lab_pause_btn: Button = null
var _lab_prev_frame_btn: Button = null
var _lab_next_frame_btn: Button = null
var _lab_angle_btn: Button = null

var _row1_buttons: Array[Button] = []
var _row2_buttons: Array[Button] = []
var _row3_buttons: Array[Button] = []


func _ready() -> void:
	_build_ui()
	_refresh_labels()
	_apply_theme()


func set_accent_color(color: Color) -> void:
	_accent_color = color
	_apply_theme()


func sync_state(
	preset_id: StringName,
	crowd_state: StringName,
	posterize_enabled: bool,
	orbit_enabled: bool
) -> void:
	var found_idx: int = VENUE_ORDER.find(preset_id)
	if found_idx >= 0:
		_venue_idx = found_idx
	_crowd_state = crowd_state
	_posterize_on = posterize_enabled
	_orbit_on = orbit_enabled
	_refresh_labels()
	_apply_theme()


func sync_rig_state(showcase: RigShowcaseController) -> void:
	if showcase == null:
		return
	_rig_view_mode = showcase.get_view_mode()
	_rig_hero_label = showcase.get_hero_label()
	_rig_wingspan_label = showcase.get_wingspan_label()
	_rig_hair_label = String(showcase.get_current_hair_id())
	_rig_gear_label = showcase.get_current_accessory_label()
	_rig_clip_label = String(showcase.get_current_clip_id())
	_rig_facing_back = showcase.is_hero_facing_back()
	_rig_turntable_on = showcase.is_turntable_enabled()
	_lab_slow_mo = showcase.is_anim_slow_mo()
	_lab_paused = showcase.is_anim_paused()
	_lab_angle_label = showcase.get_camera_angle_label()
	_lab_time_label = showcase.get_current_clip_time_label()
	if _lab_row != null:
		# Hide Animation Lab row in 6P 3v3 broadcast mode so 6P draw-call budget stays 100% unchanged!
		_lab_row.visible = (_rig_view_mode == RigShowcaseController.VIEW_MODE_1P)
	_refresh_labels()
	_apply_theme()


func get_current_team_label() -> String:
	return SAMPLE_TEAM_LABELS[_team_idx]


func cycle_venue() -> void:
	_venue_idx = (_venue_idx + 1) % VENUE_ORDER.size()
	_refresh_labels()
	venue_cycle_requested.emit(VENUE_ORDER[_venue_idx])


func cycle_team() -> void:
	_team_idx = (_team_idx + 1) % SAMPLE_TEAM_LABELS.size()
	_refresh_labels()
	var use_default: bool = _team_idx == 0
	team_cycle_requested.emit(
		SAMPLE_TEAM_LABELS[_team_idx],
		SAMPLE_TEAM_PRIMARIES[_team_idx],
		SAMPLE_TEAM_ACCENTS[_team_idx],
		use_default
	)


func _on_crowd_pressed(state: StringName) -> void:
	_crowd_state = state
	_refresh_labels()
	_apply_theme()
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("crowd_reaction_requested"):
		bus.emit_signal("crowd_reaction_requested", state)


func _on_posterize_pressed() -> void:
	_posterize_on = not _posterize_on
	_refresh_labels()
	_apply_theme()
	posterize_toggle_requested.emit(_posterize_on)


func _on_intro_fade_pressed() -> void:
	intro_fade_button_pressed.emit()


func _on_cam_pressed() -> void:
	_orbit_on = not _orbit_on
	_refresh_labels()
	_apply_theme()
	camera_orbit_toggled.emit(_orbit_on)


func _on_collapse_pressed() -> void:
	_bar_visible = not _bar_visible
	if _toolbar_panel != null:
		_toolbar_panel.visible = _bar_visible
	if _collapse_btn != null:
		_collapse_btn.text = "HIDE BAR" if _bar_visible else "SHOW BAR"


func _on_builder_mode_pressed() -> void:
	builder_mode_requested.emit()


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Crisp 4px native-res team accent strip along the very top edge
	_accent_strip = ColorRect.new()
	_accent_strip.name = "TeamAccentStrip"
	_accent_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_accent_strip.anchor_left = 0.0
	_accent_strip.anchor_right = 1.0
	_accent_strip.anchor_top = 0.0
	_accent_strip.anchor_bottom = 0.0
	_accent_strip.offset_bottom = 4.0
	add_child(_accent_strip)

	# Bottom showcase control dock (2 compact rows: Phase 1 Venue + Phase 2A Rigs/Anims)
	var dock_box: VBoxContainer = VBoxContainer.new()
	dock_box.name = "ShowcaseDock"
	dock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_box.anchor_left = 0.0
	dock_box.anchor_right = 1.0
	dock_box.anchor_top = 1.0
	dock_box.anchor_bottom = 1.0
	dock_box.offset_left = 12.0
	dock_box.offset_right = -12.0
	dock_box.offset_top = -182.0
	dock_box.offset_bottom = -10.0
	dock_box.alignment = BoxContainer.ALIGNMENT_END
	dock_box.add_theme_constant_override("separation", 4)
	add_child(dock_box)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.alignment = BoxContainer.ALIGNMENT_END
	top_row.add_theme_constant_override("separation", 6)
	dock_box.add_child(top_row)

	_builder_btn = _make_button("BuilderModeBtn", "MYPLAYER BUILDER", 142.0, 32.0)
	_builder_btn.pressed.connect(_on_builder_mode_pressed)
	top_row.add_child(_builder_btn)

	_collapse_btn = _make_button("CollapseBtn", "HIDE BAR", 88.0, 32.0)
	_collapse_btn.pressed.connect(_on_collapse_pressed)
	top_row.add_child(_collapse_btn)

	_toolbar_panel = PanelContainer.new()
	_toolbar_panel.name = "ShowcasePanel"
	_toolbar_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	dock_box.add_child(_toolbar_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	_toolbar_panel.add_child(margin)

	var rows_vbox: VBoxContainer = VBoxContainer.new()
	rows_vbox.add_theme_constant_override("separation", 5)
	margin.add_child(rows_vbox)

	# Row 1: Venues, Teams, Crowd, Posterize, Intro Fade, Camera
	var row1: HBoxContainer = HBoxContainer.new()
	row1.name = "VenueControlsRow"
	row1.add_theme_constant_override("separation", 5)
	rows_vbox.add_child(row1)

	_venue_btn = _make_button("VenueBtn", "VENUE", 156.0, 34.0)
	_venue_btn.pressed.connect(cycle_venue)
	row1.add_child(_venue_btn)

	_team_btn = _make_button("TeamBtn", "TEAM", 174.0, 34.0)
	_team_btn.pressed.connect(cycle_team)
	row1.add_child(_team_btn)

	_idle_btn = _make_button("IdleBtn", "IDLE", 60.0, 34.0)
	_idle_btn.pressed.connect(_on_crowd_pressed.bind(CrowdSystem.STATE_IDLE))
	row1.add_child(_idle_btn)

	_cheer_btn = _make_button("CheerBtn", "CHEER", 68.0, 34.0)
	_cheer_btn.pressed.connect(_on_crowd_pressed.bind(CrowdSystem.STATE_CHEER))
	row1.add_child(_cheer_btn)

	_groan_btn = _make_button("GroanBtn", "GROAN", 70.0, 34.0)
	_groan_btn.pressed.connect(_on_crowd_pressed.bind(CrowdSystem.STATE_GROAN))
	row1.add_child(_groan_btn)

	_posterize_btn = _make_button("PosterizeBtn", "POSTERIZE: OFF", 124.0, 34.0)
	_posterize_btn.pressed.connect(_on_posterize_pressed)
	row1.add_child(_posterize_btn)

	_fade_btn = _make_button("IntroFadeBtn", "INTRO 1.2s", 90.0, 34.0)
	_fade_btn.pressed.connect(_on_intro_fade_pressed)
	row1.add_child(_fade_btn)

	_cam_btn = _make_button("CameraBtn", "CAM: BCAST", 102.0, 34.0)
	_cam_btn.pressed.connect(_on_cam_pressed)
	row1.add_child(_cam_btn)

	# Row 2: Phase 2A Rigs, Wingspan, 12 Hair Styles, Accessories, 16 Clips, Flip & Spin
	var row2: HBoxContainer = HBoxContainer.new()
	row2.name = "RigControlsRow"
	row2.add_theme_constant_override("separation", 5)
	rows_vbox.add_child(row2)

	_view_mode_btn = _make_button("ViewModeBtn", "VIEW: 1P HERO", 122.0, 34.0)
	_view_mode_btn.pressed.connect(func() -> void: rig_view_mode_toggled.emit())
	row2.add_child(_view_mode_btn)

	_hero_btn = _make_button("HeroPresetBtn", "PLAYER: Key #7", 142.0, 34.0)
	_hero_btn.pressed.connect(func() -> void: rig_preset_cycled.emit())
	row2.add_child(_hero_btn)

	_span_btn = _make_button("WingspanBtn", "SPAN: +0\"", 112.0, 34.0)
	_span_btn.pressed.connect(func() -> void: rig_wingspan_cycled.emit())
	row2.add_child(_span_btn)

	_hair_btn = _make_button("HairBtn", "HAIR: short_fade", 148.0, 34.0)
	_hair_btn.pressed.connect(func() -> void: rig_hair_cycled.emit())
	row2.add_child(_hair_btn)

	_gear_btn = _make_button("GearBtn", "GEAR: Default", 146.0, 34.0)
	_gear_btn.pressed.connect(func() -> void: rig_accessories_cycled.emit())
	row2.add_child(_gear_btn)

	_clip_btn = _make_button("ClipBtn", "ANIM: idle", 146.0, 34.0)
	_clip_btn.pressed.connect(func() -> void: rig_clip_cycled.emit())
	row2.add_child(_clip_btn)

	_flip_btn = _make_button("FlipBtn", "FLIP: FRONT", 96.0, 34.0)
	_flip_btn.pressed.connect(func() -> void: rig_flip_pressed.emit())
	row2.add_child(_flip_btn)

	_spin_btn = _make_button("SpinBtn", "SPIN: OFF", 84.0, 34.0)
	_spin_btn.pressed.connect(func() -> void: rig_turntable_toggled.emit())
	row2.add_child(_spin_btn)

	# Row 3 (1P Hero Inspection Only): Compact Animation Lab controls
	_lab_row = HBoxContainer.new()
	_lab_row.name = "AnimLabRow"
	_lab_row.add_theme_constant_override("separation", 5)
	rows_vbox.add_child(_lab_row)

	_lab_prev_clip_btn = _make_button("LabPrevClipBtn", "< CLIP", 86.0, 32.0)
	_lab_prev_clip_btn.pressed.connect(func() -> void: anim_lab_clip_stepped.emit(-1))
	_lab_row.add_child(_lab_prev_clip_btn)

	_lab_next_clip_btn = _make_button("LabNextClipBtn", "CLIP >", 86.0, 32.0)
	_lab_next_clip_btn.pressed.connect(func() -> void: anim_lab_clip_stepped.emit(1))
	_lab_row.add_child(_lab_next_clip_btn)

	_lab_speed_btn = _make_button("LabSpeedBtn", "SPD: 1.0X", 108.0, 32.0)
	_lab_speed_btn.pressed.connect(func() -> void: anim_lab_speed_toggled.emit())
	_lab_row.add_child(_lab_speed_btn)

	_lab_pause_btn = _make_button("LabPauseBtn", "PAUSE", 148.0, 32.0)
	_lab_pause_btn.pressed.connect(func() -> void: anim_lab_pause_toggled.emit())
	_lab_row.add_child(_lab_pause_btn)

	_lab_prev_frame_btn = _make_button("LabPrevFrameBtn", "-1F", 66.0, 32.0)
	_lab_prev_frame_btn.pressed.connect(func() -> void: anim_lab_scrub_frames.emit(-1))
	_lab_row.add_child(_lab_prev_frame_btn)

	_lab_next_frame_btn = _make_button("LabNextFrameBtn", "+1F", 66.0, 32.0)
	_lab_next_frame_btn.pressed.connect(func() -> void: anim_lab_scrub_frames.emit(1))
	_lab_row.add_child(_lab_next_frame_btn)

	_lab_angle_btn = _make_button("LabAngleBtn", "VIEW: FRONT", 122.0, 32.0)
	_lab_angle_btn.pressed.connect(func() -> void: anim_lab_angle_cycled.emit())
	_lab_row.add_child(_lab_angle_btn)

	_row1_buttons = [_venue_btn, _team_btn, _idle_btn, _cheer_btn, _groan_btn, _posterize_btn, _fade_btn, _cam_btn]
	_row2_buttons = [_view_mode_btn, _hero_btn, _span_btn, _hair_btn, _gear_btn, _clip_btn, _flip_btn, _spin_btn]
	_row3_buttons = [_lab_prev_clip_btn, _lab_next_clip_btn, _lab_speed_btn, _lab_pause_btn, _lab_prev_frame_btn, _lab_next_frame_btn, _lab_angle_btn]
	_wire_gamepad_focus()


func _make_button(btn_name: String, label: String, min_width: float, min_height: float) -> Button:
	var btn: Button = Button.new()
	btn.name = btn_name
	btn.text = label
	btn.custom_minimum_size = Vector2(min_width, min_height)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 11)
	return btn


func _wire_gamepad_focus() -> void:
	var count: int = _row1_buttons.size()
	for i: int in range(count):
		var b1: Button = _row1_buttons[i]
		var b2: Button = _row2_buttons[i]
		b1.focus_neighbor_left = b1.get_path_to(_row1_buttons[(i - 1 + count) % count])
		b1.focus_neighbor_right = b1.get_path_to(_row1_buttons[(i + 1) % count])
		b1.focus_neighbor_top = b1.get_path_to(_collapse_btn)
		b1.focus_neighbor_bottom = b1.get_path_to(b2)

		b2.focus_neighbor_left = b2.get_path_to(_row2_buttons[(i - 1 + count) % count])
		b2.focus_neighbor_right = b2.get_path_to(_row2_buttons[(i + 1) % count])
		b2.focus_neighbor_top = b2.get_path_to(b1)
		if not _row3_buttons.is_empty():
			b2.focus_neighbor_bottom = b2.get_path_to(_row3_buttons[mini(i, _row3_buttons.size() - 1)])
	var r3_count: int = _row3_buttons.size()
	for j: int in range(r3_count):
		var b3: Button = _row3_buttons[j]
		b3.focus_neighbor_left = b3.get_path_to(_row3_buttons[(j - 1 + r3_count) % r3_count])
		b3.focus_neighbor_right = b3.get_path_to(_row3_buttons[(j + 1) % r3_count])
		b3.focus_neighbor_top = b3.get_path_to(_row2_buttons[mini(j, count - 1)])
	_collapse_btn.focus_neighbor_bottom = _collapse_btn.get_path_to(_venue_btn)
	if _builder_btn != null:
		_builder_btn.focus_neighbor_right = _builder_btn.get_path_to(_collapse_btn)
		_builder_btn.focus_neighbor_left = _builder_btn.get_path_to(_collapse_btn)
		_builder_btn.focus_neighbor_bottom = _builder_btn.get_path_to(_venue_btn)
		_collapse_btn.focus_neighbor_left = _collapse_btn.get_path_to(_builder_btn)
		_collapse_btn.focus_neighbor_right = _collapse_btn.get_path_to(_builder_btn)


func _refresh_labels() -> void:
	if _venue_btn != null:
		_venue_btn.text = "VENUE: %s" % String(VENUE_ORDER[_venue_idx])
	if _team_btn != null:
		_team_btn.text = "TEAM: %s" % SAMPLE_TEAM_LABELS[_team_idx]
	if _posterize_btn != null:
		_posterize_btn.text = "POSTERIZE: ON" if _posterize_on else "POSTERIZE: OFF"
	if _cam_btn != null:
		_cam_btn.text = "CAM: ORBIT" if _orbit_on else "CAM: FIXED"

	if _view_mode_btn != null:
		_view_mode_btn.text = "VIEW: 6P 3V3" if _rig_view_mode == RigShowcaseController.VIEW_MODE_6P else "VIEW: 1P HERO"
	if _hero_btn != null:
		_hero_btn.text = "PLAYER: %s" % _rig_hero_label
	if _span_btn != null:
		_span_btn.text = _rig_wingspan_label
	if _hair_btn != null:
		_hair_btn.text = "HAIR: %s" % _rig_hair_label
	if _gear_btn != null:
		_gear_btn.text = "GEAR: %s" % _rig_gear_label
	if _clip_btn != null:
		_clip_btn.text = "ANIM: %s" % _rig_clip_label
	if _flip_btn != null:
		_flip_btn.text = "FLIP: BACK" if _rig_facing_back else "FLIP: FRONT"
	if _spin_btn != null:
		_spin_btn.text = "SPIN: ON" if _rig_turntable_on else "SPIN: OFF"
	if _lab_speed_btn != null:
		_lab_speed_btn.text = "SPD: 0.25X" if _lab_slow_mo else "SPD: 1.0X"
	if _lab_pause_btn != null:
		_lab_pause_btn.text = ("PLAY %s" % _lab_time_label) if _lab_paused else "PAUSE"
	if _lab_angle_btn != null:
		_lab_angle_btn.text = "ANGLE: %s" % _lab_angle_label


func _apply_theme() -> void:
	if _accent_strip != null:
		_accent_strip.color = _accent_color

	if _toolbar_panel != null:
		_toolbar_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))

	for btn: Button in _row1_buttons:
		var active: bool = (
			(btn == _idle_btn and _crowd_state == CrowdSystem.STATE_IDLE)
			or (btn == _cheer_btn and _crowd_state == CrowdSystem.STATE_CHEER)
			or (btn == _groan_btn and _crowd_state == CrowdSystem.STATE_GROAN)
			or (btn == _posterize_btn and _posterize_on)
			or (btn == _cam_btn and _orbit_on)
		)
		BroadcastTheme.style_button_dark(btn, active, _accent_color, 6)

	for btn: Button in _row2_buttons:
		var active: bool = (
			(btn == _view_mode_btn and _rig_view_mode == RigShowcaseController.VIEW_MODE_6P)
			or (btn == _flip_btn and _rig_facing_back)
			or (btn == _spin_btn and _rig_turntable_on)
		)
		BroadcastTheme.style_button_dark(btn, active, _accent_color, 6)

	for btn: Button in _row3_buttons:
		var active_lab: bool = (
			(btn == _lab_speed_btn and _lab_slow_mo)
			or (btn == _lab_pause_btn and _lab_paused)
			or (btn == _lab_angle_btn and _lab_angle_label != "FRONT")
		)
		BroadcastTheme.style_button_dark(btn, active_lab, _accent_color, 6)

	if _builder_btn != null:
		BroadcastTheme.style_button_cta(_builder_btn, _accent_color, 10)
	if _collapse_btn != null:
		BroadcastTheme.style_button_dark(_collapse_btn, false, _accent_color, 8)
