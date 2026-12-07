class_name Phase1ShowcaseHud
extends Control
## Touch- and gamepad-friendly Phase 1 Showcase toolbar mounted on native HudLayer.
## Cycles all 5 venue tiers, sample Narrative Bible teams, crowd reaction states,
## 32-step posterize toggle, broadcast intro fade-up, and broadcast/orbit camera mode.

signal venue_cycle_requested(preset_id: StringName)
signal team_cycle_requested(team_label: String, primary: Color, accent: Color, use_venue_default: bool)
signal posterize_toggle_requested(enabled: bool)
signal intro_fade_button_pressed()
signal camera_orbit_toggled(enabled: bool)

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
var _collapse_btn: Button = null
var _buttons: Array[Button] = []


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

	# Bottom showcase control dock
	var dock_box: VBoxContainer = VBoxContainer.new()
	dock_box.name = "ShowcaseDock"
	dock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_box.anchor_left = 0.0
	dock_box.anchor_right = 1.0
	dock_box.anchor_top = 1.0
	dock_box.anchor_bottom = 1.0
	dock_box.offset_left = 14.0
	dock_box.offset_right = -14.0
	dock_box.offset_top = -104.0
	dock_box.offset_bottom = -12.0
	dock_box.alignment = BoxContainer.ALIGNMENT_END
	dock_box.add_theme_constant_override("separation", 6)
	add_child(dock_box)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.alignment = BoxContainer.ALIGNMENT_END
	dock_box.add_child(top_row)

	_collapse_btn = _make_button("CollapseBtn", "HIDE BAR", 92.0)
	_collapse_btn.pressed.connect(_on_collapse_pressed)
	top_row.add_child(_collapse_btn)

	_toolbar_panel = PanelContainer.new()
	_toolbar_panel.name = "ShowcasePanel"
	_toolbar_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	dock_box.add_child(_toolbar_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_toolbar_panel.add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.name = "ControlsRow"
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)

	_venue_btn = _make_button("VenueBtn", "VENUE", 168.0)
	_venue_btn.pressed.connect(cycle_venue)
	row.add_child(_venue_btn)

	_team_btn = _make_button("TeamBtn", "TEAM", 184.0)
	_team_btn.pressed.connect(cycle_team)
	row.add_child(_team_btn)

	_idle_btn = _make_button("IdleBtn", "IDLE", 68.0)
	_idle_btn.pressed.connect(_on_crowd_pressed.bind(CrowdSystem.STATE_IDLE))
	row.add_child(_idle_btn)

	_cheer_btn = _make_button("CheerBtn", "CHEER", 76.0)
	_cheer_btn.pressed.connect(_on_crowd_pressed.bind(CrowdSystem.STATE_CHEER))
	row.add_child(_cheer_btn)

	_groan_btn = _make_button("GroanBtn", "GROAN", 78.0)
	_groan_btn.pressed.connect(_on_crowd_pressed.bind(CrowdSystem.STATE_GROAN))
	row.add_child(_groan_btn)

	_posterize_btn = _make_button("PosterizeBtn", "POSTERIZE: OFF", 136.0)
	_posterize_btn.pressed.connect(_on_posterize_pressed)
	row.add_child(_posterize_btn)

	_fade_btn = _make_button("IntroFadeBtn", "INTRO 1.2s", 98.0)
	_fade_btn.pressed.connect(_on_intro_fade_pressed)
	row.add_child(_fade_btn)

	_cam_btn = _make_button("CameraBtn", "CAM: BCAST", 108.0)
	_cam_btn.pressed.connect(_on_cam_pressed)
	row.add_child(_cam_btn)

	_buttons = [
		_venue_btn,
		_team_btn,
		_idle_btn,
		_cheer_btn,
		_groan_btn,
		_posterize_btn,
		_fade_btn,
		_cam_btn,
	]
	_wire_gamepad_focus()


func _make_button(btn_name: String, label: String, min_width: float) -> Button:
	var btn: Button = Button.new()
	btn.name = btn_name
	btn.text = label
	btn.custom_minimum_size = Vector2(min_width, 38.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 12)
	return btn


func _wire_gamepad_focus() -> void:
	var count: int = _buttons.size()
	for i: int in range(count):
		var curr: Button = _buttons[i]
		var prev_btn: Button = _buttons[(i - 1 + count) % count]
		var next_btn: Button = _buttons[(i + 1) % count]
		curr.focus_neighbor_left = curr.get_path_to(prev_btn)
		curr.focus_neighbor_right = curr.get_path_to(next_btn)
		curr.focus_neighbor_top = curr.get_path_to(_collapse_btn)
	_collapse_btn.focus_neighbor_bottom = _collapse_btn.get_path_to(_venue_btn)


func _refresh_labels() -> void:
	if _venue_btn != null:
		_venue_btn.text = "VENUE: %s" % String(VENUE_ORDER[_venue_idx])
	if _team_btn != null:
		_team_btn.text = "TEAM: %s" % SAMPLE_TEAM_LABELS[_team_idx]
	if _posterize_btn != null:
		_posterize_btn.text = "POSTERIZE: ON" if _posterize_on else "POSTERIZE: OFF"
	if _cam_btn != null:
		_cam_btn.text = "CAM: ORBIT" if _orbit_on else "CAM: BCAST"


func _apply_theme() -> void:
	if _accent_strip != null:
		_accent_strip.color = _accent_color

	if _toolbar_panel != null:
		var panel_style: StyleBoxFlat = StyleBoxFlat.new()
		panel_style.bg_color = Color(0.08, 0.09, 0.11, 0.88)
		panel_style.border_color = _accent_color
		panel_style.set_border_width_all(2)
		panel_style.set_corner_radius_all(3)
		_toolbar_panel.add_theme_stylebox_override("panel", panel_style)

	for btn: Button in _buttons:
		var active: bool = false
		if btn == _idle_btn and _crowd_state == CrowdSystem.STATE_IDLE:
			active = true
		elif btn == _cheer_btn and _crowd_state == CrowdSystem.STATE_CHEER:
			active = true
		elif btn == _groan_btn and _crowd_state == CrowdSystem.STATE_GROAN:
			active = true
		elif btn == _posterize_btn and _posterize_on:
			active = true
		elif btn == _cam_btn and _orbit_on:
			active = true
		_style_button(btn, active)

	if _collapse_btn != null:
		_style_button(_collapse_btn, false)


func _style_button(btn: Button, highlighted: bool) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = _accent_color.lerp(Color(0.10, 0.11, 0.14, 1.0), 0.55) if highlighted else Color(0.12, 0.13, 0.17, 0.94)
	normal.border_color = _accent_color if highlighted else Color(0.32, 0.35, 0.42, 0.95)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(3)
	btn.add_theme_stylebox_override("normal", normal)

	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.22, 0.28, 0.98)
	hover.border_color = _accent_color
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)

	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = _accent_color.lerp(Color(0.08, 0.09, 0.12, 1.0), 0.35)
	pressed.border_color = Color.WHITE
	btn.add_theme_stylebox_override("pressed", pressed)
