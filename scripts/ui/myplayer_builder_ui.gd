class_name MyPlayerBuilderUi
extends Control
## 4-Step NBA 2K / BallSZN Sports-Broadcast MyPLAYER Builder UI (1280x720 landscape native CanvasLayer).
## Left ~43%: unobstructed live 3D rotating MyPLAYER stage + build pill + touch/RS orbit & Y flip.
## Right ~55%: crisp chalk-white / broadcast-ink 4-step builder card with >=44px touch targets
## and complete gamepad D-pad/stick/LB/RB/A/B/Y navigation.

signal player_preview_updated(player: PlayerData)
signal orbit_drag_delta(delta_rad: float)
signal flip_view_requested()
signal spin_toggle_requested()
signal reaction_requested(clip_id: StringName)
signal dev_sandbox_requested()
signal myplayer_locked_in(player: PlayerData)

const STEP_IDENTITY: int = 0
const STEP_VITALS: int = 1
const STEP_BUILD: int = 2
const STEP_APPEARANCE: int = 3
const STEP_COUNT: int = 4

const SAVE_DRAFT_PATH: String = "user://myplayer_active.tres"
const DEFAULT_FIRST_NAME: String = "Jordan"
const DEFAULT_LAST_NAME: String = "Vance"
const MAX_NAME_CHARS: int = 14
const RIGHT_STICK_DEADZONE: float = 0.18
const RIGHT_STICK_ORBIT_SPEED: float = 2.6
const DRAG_ORBIT_SENSITIVITY: float = 0.012

const STEP_TITLES: PackedStringArray = [
	"1 IDENTITY",
	"2 VITALS",
	"3 BUILD",
	"4 APPEARANCE",
]
const STEP_HEADINGS: PackedStringArray = [
	"STEP 1 // PLAYER IDENTITY",
	"STEP 2 // VITALS & PHYSICALS",
	"STEP 3 // BUILD & ATTRIBUTE CAPS",
	"STEP 4 // APPEARANCE & GEAR",
]
const STEP_SUBTITLES: PackedStringArray = [
	"Set name, shooting hand & jersey number (live 5x7 jersey preview).",
	"Height, weight & wingspan directly shift your 0-99 potential caps.",
	"Pick an archetype or fine-tune all 8 ratings inside your computed caps.",
	"Customize skin tone, 12 procedural hair styles, sleeves, leg gear & kicks.",
]

const QUICK_JERSEY_NUMBERS: PackedStringArray = ["00", "0", "1", "3", "7", "11", "23", "34"]

const RANDOM_FIRST_NAMES: PackedStringArray = [
	"Jordan", "Marcus", "Devon", "Isaiah", "Miles", "Caleb", "Xavier", "Noah", "Eli", "Cam",
]
const RANDOM_LAST_NAMES: PackedStringArray = [
	"Vance", "Carter", "Hayes", "Mercer", "Walker", "Cole", "Reed", "Porter", "Cross", "Miller",
]

const VITALS_CAP_SHORT_LABELS: Dictionary[String, String] = {
	"shooting": "SHOOT",
	"finishing": "FINISH",
	"handles": "HANDLE",
	"passing": "PASS",
	"defense": "DEF",
	"rebounding": "REB",
	"speed": "SPEED",
	"stamina": "STAM",
}

const HAIR_SHORT_LABELS: PackedStringArray = [
	"SHORT FADE",
	"HIGH TOP",
	"CORNROWS",
	"DREADS",
	"BUZZ CUT",
	"AFRO PICK",
	"SHAGGY",
	"SLICK BACK",
	"FRO BAND",
	"BEANIE",
	"SNAPBACK",
	"BALD",
]

const SLEEVE_LABELS: PackedStringArray = ["NONE", "LEFT", "RIGHT", "BOTH"]
const SLEEVE_TOKENS: PackedStringArray = ["", "left_sleeve", "right_sleeve", "double_sleeve"]

const LEG_GEAR_LABELS: PackedStringArray = ["NONE", "KNEE PADS", "CALF SLV"]
const LEG_GEAR_TOKENS: PackedStringArray = ["", "black_knee_pads", "white_calf_sleeves"]

const SHOE_LABELS: PackedStringArray = ["TEAM", "CHALK/INK", "CRIMSON", "VOLT GOLD", "NEON", "MIDNIGHT"]
const SHOE_TOKENS: PackedStringArray = [
	"",
	"kicks_chalk_ink",
	"kicks_crimson",
	"yellow_kicks",
	"mismatched_neon_kicks",
	"kicks_midnight_volt",
]
const SHOE_SWATCH_COLORS: PackedColorArray = [
	Color("#1D4ED8"),
	Color("#F4F1EA"),
	Color("#CE1141"),
	Color("#FACC15"),
	Color("#22D3EE"),
	Color("#1C2230"),
]

# Builder state
var _accent_color: Color = Color("#e4572e")
var _current_step: int = STEP_IDENTITY
var _showing_confirm_card: bool = false
var _facing_back: bool = false
var _spin_enabled: bool = false
var _dragging_stage: bool = false
var _random_name_cursor: int = 0

var _first_name: String = DEFAULT_FIRST_NAME
var _last_name: String = DEFAULT_LAST_NAME
var _handedness: PlayerData.Handedness = PlayerData.Handedness.RIGHT
var _jersey_index: int = 8 # 0="00", 1="0", 2="1", ..., 8="7", ..., 100="99"

var _position: PlayerData.Position = PlayerData.Position.PG
var _height_in: int = 75 # 6'3" (1.91m)
var _weight_lbs: int = 195
var _wingspan_delta_in: int = 0
var _body_type: PlayerData.BodyBuild = PlayerData.BodyBuild.AVG

var _rating_caps: Dictionary[String, int] = {}
var _rating_floors: Dictionary[String, int] = {}
var _ratings: Dictionary[String, int] = {}
var _selected_archetype: StringName = MyPlayerBuildCalc.ARCHETYPE_PLAYMAKER
var _build_identity: MyPlayerBuildCalc.BuildIdentity = null
var _overall_rating: int = 66

var _skin_swatch_idx: int = 6 # S7
var _hair_idx: int = 0 # short_fade
var _headband_on: bool = false
var _sleeve_mode: int = 0 # 0=None, 1=Left, 2=Right, 3=Both
var _leg_gear_mode: int = 0 # 0=None, 1=Knee Pads, 2=Calf Sleeves
var _mismatched_socks_on: bool = false
var _shoe_preset_idx: int = 0
var _stat_step_size: int = 1 # Toggles cleanly between +/-1 and +/-5 to keep Step 3 lean (<=150 dc)

var _last_saved_ok: bool = false

# UI Node references
var _header_panel: PanelContainer = null
var _step_buttons: Array[Button] = []
var _sandbox_btn: Button = null

var _stage_drag_area: Control = null
var _hero_pill_panel: PanelContainer = null
var _hero_build_label: Label = null
var _hero_vitals_label: Label = null
var _hero_ovr_panel: PanelContainer = null
var _hero_ovr_label: Label = null
var _flip_btn: Button = null
var _spin_btn: Button = null

var _right_card: PanelContainer = null
var _card_accent_strip: ColorRect = null
var _step_heading_label: Label = null
var _step_subtitle_label: Label = null
var _step_badge_label: Label = null

var _step_containers: Array[Control] = []
var _confirm_container: Control = null
var _footer_bar: Control = null
var _back_btn: Button = null
var _footer_hint_label: Label = null
var _next_btn: Button = null

# Step 1 controls
var _first_name_edit: LineEdit = null
var _last_name_edit: LineEdit = null
var _randomize_btn: Button = null
var _hand_buttons: Array[Button] = []
var _jersey_minus10_btn: Button = null
var _jersey_minus1_btn: Button = null
var _jersey_value_label: Label = null
var _jersey_plus1_btn: Button = null
var _jersey_plus10_btn: Button = null
var _quick_jersey_buttons: Array[Button] = []

# Step 2 controls
var _pos_buttons: Array[Button] = []
var _height_minus_btn: Button = null
var _height_value_label: Label = null
var _height_plus_btn: Button = null
var _height_range_label: Label = null
var _weight_minus5_btn: Button = null
var _weight_minus1_btn: Button = null
var _weight_value_label: Label = null
var _weight_plus1_btn: Button = null
var _weight_plus5_btn: Button = null
var _weight_range_label: Label = null
var _wingspan_minus_btn: Button = null
var _wingspan_value_label: Label = null
var _wingspan_plus_btn: Button = null
var _body_buttons: Array[Button] = []
var _vitals_cap_labels: Dictionary[String, Label] = {}

# Step 3 controls
var _archetype_buttons: Array[Button] = []
var _step_size_btn: Button = null
var _reset_build_btn: Button = null
var _build_summary_panel: PanelContainer = null
var _build_name_label: Label = null
var _build_tag_label: Label = null
var _build_ovr_pts_label: Label = null
var _stat_bars: Dictionary[String, AttributeCapBar] = {}
var _stat_value_labels: Dictionary[String, Label] = {}
var _stat_minus_btns: Dictionary[String, Button] = {}
var _stat_plus_btns: Dictionary[String, Button] = {}

# Step 4 controls
var _skin_buttons: Array[Button] = []
var _hair_buttons: Array[Button] = []
var _headband_btn: Button = null
var _socks_btn: Button = null
var _sleeve_buttons: Array[Button] = []
var _leg_gear_buttons: Array[Button] = []
var _shoe_buttons: Array[Button] = []

# Confirm card controls
var _confirm_header_panel: PanelContainer = null
var _confirm_name_label: Label = null
var _confirm_build_label: Label = null
var _confirm_vitals_label: Label = null
var _confirm_tokens_label: Label = null
var _confirm_save_label: Label = null
var _confirm_stat_bars: Dictionary[String, AttributeCapBar] = {}
var _confirm_stat_labels: Dictionary[String, Label] = {}
var _confirm_edit_btn: Button = null
var _confirm_sandbox_btn: Button = null

# Focus tracking per step (rows of focusable controls for clean D-pad / stick traversal)
var _step_focus_rows: Array[Array] = [[], [], [], []]
var _confirm_focus_rows: Array[Array] = []
var _ui_built: bool = false


func _ready() -> void:
	_init_default_build()
	_build_ui()
	_wire_all_focus_chains()
	_refresh_all_ui()
	_set_step_internal(STEP_IDENTITY, false)
	_emit_preview_update()


func _process(delta: float) -> void:
	if not visible:
		return
	var dt: float = minf(delta, 0.05)
	var rs_x: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(rs_x) > RIGHT_STICK_DEADZONE:
		var scaled: float = (absf(rs_x) - RIGHT_STICK_DEADZONE) / (1.0 - RIGHT_STICK_DEADZONE)
		orbit_drag_delta.emit(signf(rs_x) * scaled * RIGHT_STICK_ORBIT_SPEED * dt)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var editing_text: bool = _is_line_edit_focused()

	if event is InputEventJoypadButton and event.pressed:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				if not _showing_confirm_card:
					set_step(maxi(0, _current_step - 1))
					get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_SHOULDER:
				if not _showing_confirm_card:
					set_step(mini(STEP_COUNT - 1, _current_step + 1))
					get_viewport().set_input_as_handled()
			JOY_BUTTON_Y:
				_on_flip_pressed()
				get_viewport().set_input_as_handled()
			JOY_BUTTON_B:
				_on_back_action()
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: InputEventKey = event as InputEventKey
		if key.keycode == KEY_ESCAPE:
			_on_back_action()
			get_viewport().set_input_as_handled()
		elif not editing_text:
			if key.keycode == KEY_BRACKETLEFT or key.keycode == KEY_Q:
				if not _showing_confirm_card:
					set_step(maxi(0, _current_step - 1))
					get_viewport().set_input_as_handled()
			elif key.keycode == KEY_BRACKETRIGHT or key.keycode == KEY_E:
				if not _showing_confirm_card:
					set_step(mini(STEP_COUNT - 1, _current_step + 1))
					get_viewport().set_input_as_handled()
			elif key.keycode == KEY_F:
				_on_flip_pressed()
				get_viewport().set_input_as_handled()


func set_accent_color(accent: Color) -> void:
	_accent_color = accent
	if _ui_built:
		_apply_broadcast_styles()
		_refresh_all_ui()


func set_stage_state(facing_back: bool, spin_enabled: bool) -> void:
	_facing_back = facing_back
	_spin_enabled = spin_enabled
	if _flip_btn != null:
		_flip_btn.text = "[Y] VIEW: BACK" if _facing_back else "[Y] VIEW: FRONT"
		BroadcastTheme.style_button_dark(_flip_btn, _facing_back, _accent_color, 10)
	if _spin_btn != null:
		_spin_btn.text = "SPIN: ON" if _spin_enabled else "SPIN: OFF"
		BroadcastTheme.style_button_dark(_spin_btn, _spin_enabled, _accent_color, 10)


func set_step(step_idx: int) -> void:
	_set_step_internal(clampi(step_idx, 0, STEP_COUNT - 1), true)


func get_current_step() -> int:
	return _current_step


func is_showing_confirmation() -> bool:
	return _showing_confirm_card


func focus_default_control() -> void:
	if not _ui_built:
		return
	if _showing_confirm_card:
		if _confirm_edit_btn != null:
			_confirm_edit_btn.grab_focus()
		return
	var rows: Array = _step_focus_rows[_current_step]
	if not rows.is_empty():
		var first_row: Array = rows[0] as Array
		if not first_row.is_empty():
			var first_ctrl: Control = first_row[0] as Control
			if first_ctrl != null and first_ctrl.focus_mode == Control.FOCUS_ALL:
				first_ctrl.grab_focus()


func set_identity_values(first_name: String, last_name: String, jersey_num: String, handed: PlayerData.Handedness) -> void:
	_first_name = first_name.strip_edges().substr(0, MAX_NAME_CHARS)
	_last_name = last_name.strip_edges().substr(0, MAX_NAME_CHARS)
	_handedness = handed
	_jersey_index = _jersey_string_to_index(jersey_num)
	if _first_name_edit != null and _first_name_edit.text != _first_name:
		_first_name_edit.text = _first_name
	if _last_name_edit != null and _last_name_edit.text != _last_name:
		_last_name_edit.text = _last_name
	_refresh_all_ui()
	_emit_preview_update()


func set_vitals_values(
	pos: PlayerData.Position,
	height_in: int,
	weight_lbs: int,
	wingspan_delta_in: int,
	body_type: PlayerData.BodyBuild
) -> void:
	_position = pos
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(pos)
	_height_in = clampi(height_in, h_bounds.x, h_bounds.y)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(pos, _height_in)
	_weight_lbs = clampi(weight_lbs, w_bounds.x, w_bounds.y)
	_wingspan_delta_in = clampi(wingspan_delta_in, PlayerData.MIN_WINGSPAN_DELTA_IN, PlayerData.MAX_WINGSPAN_DELTA_IN)
	_body_type = body_type
	_recompute_caps_and_clamp()
	_refresh_all_ui()
	_emit_preview_update()


func select_archetype(archetype_id: StringName) -> void:
	_selected_archetype = archetype_id
	_ratings = MyPlayerBuildCalc.apply_archetype_template(
		archetype_id,
		_rating_floors,
		_rating_caps,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)
	_recompute_identity_and_ovr()
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"gesture_nod")


func adjust_stat(stat_key: String, delta: int) -> void:
	_ratings = MyPlayerBuildCalc.adjust_rating(
		_ratings,
		stat_key,
		delta,
		_rating_floors,
		_rating_caps,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)
	_recompute_identity_and_ovr()
	_refresh_all_ui()
	_emit_preview_update()


func set_appearance_values(
	skin_idx: int,
	hair_style_id: StringName,
	headband: bool,
	sleeve_mode: int,
	leg_gear_mode: int,
	mismatched_socks: bool,
	shoe_preset_idx: int
) -> void:
	_skin_swatch_idx = clampi(skin_idx, PlayerData.MIN_SKIN_SWATCH_IDX, PlayerData.MAX_SKIN_SWATCH_IDX)
	var found_hair: int = PlayerData.VALID_HAIR_STYLES.find(String(hair_style_id))
	if found_hair >= 0:
		_hair_idx = found_hair
	_headband_on = headband
	_sleeve_mode = clampi(sleeve_mode, 0, SLEEVE_LABELS.size() - 1)
	_leg_gear_mode = clampi(leg_gear_mode, 0, LEG_GEAR_LABELS.size() - 1)
	_mismatched_socks_on = mismatched_socks
	_shoe_preset_idx = clampi(shoe_preset_idx, 0, SHOE_LABELS.size() - 1)
	_refresh_all_ui()
	_emit_preview_update()


func build_player_data() -> PlayerData:
	var p: PlayerData = PlayerData.new()
	p.player_id = PlayerData.PROTAGONIST_ID
	var clean_first: String = _first_name.strip_edges()
	var clean_last: String = _last_name.strip_edges()
	if clean_first.is_empty():
		clean_first = DEFAULT_FIRST_NAME
	if clean_last.is_empty():
		clean_last = DEFAULT_LAST_NAME
	p.display_name = "%s %s" % [clean_first, clean_last]
	p.nickname = PlayerData.PROTAGONIST_NICKNAME
	p.jersey_number = _get_jersey_string()
	p.handedness = _handedness
	p.body_type = _body_type
	p.skin_swatch_idx = _skin_swatch_idx
	p.hair_style_id = StringName(PlayerData.VALID_HAIR_STYLES[_hair_idx])
	p.accessories = _build_accessories_array()
	p.verbal_tic = "Lane's open."
	p.blip_pitch_hz = 240.0
	p.head_scale = BodyTypeData.DEFAULT_HEAD_SCALE

	MyPlayerBuildCalc.apply_build_to_player(
		p,
		_position,
		_height_in,
		_weight_lbs,
		_wingspan_delta_in,
		_ratings
	)
	return p


func lock_in_myplayer() -> PlayerData:
	var player: PlayerData = build_player_data()
	var errors: PackedStringArray = player.validate(true)
	assert(errors.is_empty(), "Locked-in MyPLAYER failed validation: %s" % ", ".join(errors))

	var save_err: Error = ResourceSaver.save(player, SAVE_DRAFT_PATH)
	_last_saved_ok = (save_err == OK)

	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("myplayer_created"):
		bus.emit_signal("myplayer_created", player)
	myplayer_locked_in.emit(player)
	reaction_requested.emit(&"celebrate")

	_showing_confirm_card = true
	_refresh_confirmation_card(player)
	_update_step_visibility()
	_refresh_all_ui()
	_rewire_active_step_bridges()
	focus_default_control()
	return player


func get_step_focus_controls(step_idx: int) -> Array[Control]:
	var result: Array[Control] = []
	var clamped: int = clampi(step_idx, 0, STEP_COUNT - 1)
	var rows: Array = _step_focus_rows[clamped]
	for row_variant: Variant in rows:
		var row: Array = row_variant as Array
		for item: Variant in row:
			var ctrl: Control = item as Control
			if ctrl != null:
				result.append(ctrl)
	return result


func verify_focus_chains() -> bool:
	# Verifies every interactive control across all 4 steps + confirmation card has FOCUS_ALL,
	# >= 44px touch target height (for buttons), and wired focus neighbors with zero broken paths.
	for step_i: int in range(STEP_COUNT):
		var ctrls: Array[Control] = get_step_focus_controls(step_i)
		if ctrls.is_empty():
			return false
		for c: Control in ctrls:
			if c.focus_mode != Control.FOCUS_ALL:
				return false
			if c is Button and c.custom_minimum_size.y < BroadcastTheme.MIN_TOUCH_HEIGHT:
				return false
			if c.focus_neighbor_left.is_empty() or c.focus_neighbor_right.is_empty():
				return false
			if c.focus_neighbor_top.is_empty() or c.focus_neighbor_bottom.is_empty():
				return false
			if c.get_node_or_null(c.focus_neighbor_left) == null:
				return false
			if c.get_node_or_null(c.focus_neighbor_right) == null:
				return false
			if c.get_node_or_null(c.focus_neighbor_top) == null:
				return false
			if c.get_node_or_null(c.focus_neighbor_bottom) == null:
				return false
	for btn: Button in _step_buttons:
		if btn.focus_mode != Control.FOCUS_ALL or btn.custom_minimum_size.y < BroadcastTheme.MIN_TOUCH_HEIGHT:
			return false
	if _back_btn == null or _next_btn == null:
		return false
	if _back_btn.custom_minimum_size.y < BroadcastTheme.MIN_TOUCH_HEIGHT or _next_btn.custom_minimum_size.y < BroadcastTheme.MIN_TOUCH_HEIGHT:
		return false
	return true


func _init_default_build() -> void:
	_position = PlayerData.Position.PG
	_height_in = MyPlayerBuildCalc.get_default_height_in(_position)
	_weight_lbs = MyPlayerBuildCalc.get_default_weight_lbs(_position, _height_in)
	_wingspan_delta_in = 0
	_body_type = PlayerData.BodyBuild.AVG
	_rating_caps = MyPlayerBuildCalc.compute_rating_caps(_position, _height_in, _weight_lbs, _wingspan_delta_in)
	_rating_floors = MyPlayerBuildCalc.compute_starting_floors(_rating_caps)
	_ratings = MyPlayerBuildCalc.apply_archetype_template(
		_selected_archetype,
		_rating_floors,
		_rating_caps,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)
	_recompute_identity_and_ovr()


func _recompute_caps_and_clamp() -> void:
	_rating_caps = MyPlayerBuildCalc.compute_rating_caps(_position, _height_in, _weight_lbs, _wingspan_delta_in)
	_rating_floors = MyPlayerBuildCalc.compute_starting_floors(_rating_caps)
	_ratings = MyPlayerBuildCalc.clamp_ratings_to_caps(
		_ratings,
		_rating_floors,
		_rating_caps,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)
	_recompute_identity_and_ovr()


func _recompute_identity_and_ovr() -> void:
	_build_identity = MyPlayerBuildCalc.generate_build_identity(_position, _ratings, _rating_caps)
	_overall_rating = MyPlayerBuildCalc.compute_overall(_ratings, _position)


func _build_accessories_array() -> PackedStringArray:
	var acc: PackedStringArray = PackedStringArray()
	if _headband_on:
		acc.append("white_headband")
	var sleeve_tok: String = SLEEVE_TOKENS[_sleeve_mode]
	if not sleeve_tok.is_empty():
		acc.append(sleeve_tok)
	var leg_tok: String = LEG_GEAR_TOKENS[_leg_gear_mode]
	if not leg_tok.is_empty():
		acc.append(leg_tok)
	if _mismatched_socks_on:
		acc.append("mismatched_socks")
	var shoe_tok: String = SHOE_TOKENS[_shoe_preset_idx]
	if not shoe_tok.is_empty():
		acc.append(shoe_tok)
	return acc


func _get_jersey_string() -> String:
	if _jersey_index <= 0:
		return "00"
	return str(clampi(_jersey_index - 1, 0, 99))


func _jersey_string_to_index(jersey: String) -> int:
	var clean: String = jersey.strip_edges()
	if clean == "00":
		return 0
	if clean.is_valid_int():
		return clampi(clean.to_int(), 0, 99) + 1
	return 8


func _emit_preview_update() -> void:
	player_preview_updated.emit(build_player_data())


func _is_line_edit_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var owner: Control = vp.gui_get_focus_owner()
	return owner is LineEdit


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = BroadcastTheme.build_theme(_accent_color)

	_build_top_header()
	_build_left_stage_overlay()
	_build_right_builder_card()
	_apply_broadcast_styles()


func _build_top_header() -> void:
	_header_panel = PanelContainer.new()
	_header_panel.name = "BroadcastHeaderBar"
	_header_panel.anchor_left = 0.0
	_header_panel.anchor_right = 1.0
	_header_panel.anchor_top = 0.0
	_header_panel.anchor_bottom = 0.0
	_header_panel.offset_top = 0.0
	_header_panel.offset_bottom = 58.0
	_header_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_header_panel)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.name = "HeaderRow"
	hbox.add_theme_constant_override("separation", 8)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_panel.add_child(hbox)

	var brand: Label = Label.new()
	brand.name = "BrandLabel"
	brand.text = "OPEN LANE // MYPLAYER"
	brand.add_theme_font_size_override("font_size", 15)
	brand.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	brand.custom_minimum_size = Vector2(210.0, 0.0)
	hbox.add_child(brand)

	var lb_hint: Label = Label.new()
	lb_hint.text = "[LB]"
	lb_hint.add_theme_font_size_override("font_size", 11)
	lb_hint.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	hbox.add_child(lb_hint)

	_step_buttons.clear()
	for i: int in range(STEP_COUNT):
		var sbtn: Button = _make_touch_button("StepTab_%d" % i, STEP_TITLES[i], 132.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
		sbtn.pressed.connect(_on_step_tab_pressed.bind(i))
		hbox.add_child(sbtn)
		_step_buttons.append(sbtn)

	var rb_hint: Label = Label.new()
	rb_hint.text = "[RB]"
	rb_hint.add_theme_font_size_override("font_size", 11)
	rb_hint.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	hbox.add_child(rb_hint)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(spacer)

	_sandbox_btn = _make_touch_button("DevSandboxBtn", "DEV SANDBOX", 128.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	hbox.add_child(_sandbox_btn)


func _build_left_stage_overlay() -> void:
	# Transparent drag surface covering the open left ~43% 3D viewport area
	_stage_drag_area = Control.new()
	_stage_drag_area.name = "StageDragArea"
	_stage_drag_area.anchor_left = 0.0
	_stage_drag_area.anchor_right = 0.435
	_stage_drag_area.anchor_top = 0.0
	_stage_drag_area.anchor_bottom = 1.0
	_stage_drag_area.offset_top = 58.0
	_stage_drag_area.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage_drag_area.gui_input.connect(_on_stage_drag_gui_input)
	add_child(_stage_drag_area)

	# Top-left live generated Build Name / Vitals / OVR broadcast pill
	_hero_pill_panel = PanelContainer.new()
	_hero_pill_panel.name = "HeroBuildPill"
	_hero_pill_panel.anchor_left = 0.0
	_hero_pill_panel.anchor_right = 1.0
	_hero_pill_panel.anchor_top = 0.0
	_hero_pill_panel.anchor_bottom = 0.0
	_hero_pill_panel.offset_left = 14.0
	_hero_pill_panel.offset_right = -14.0
	_hero_pill_panel.offset_top = 12.0
	_hero_pill_panel.offset_bottom = 80.0
	_hero_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_drag_area.add_child(_hero_pill_panel)

	var pill_row: HBoxContainer = HBoxContainer.new()
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_theme_constant_override("separation", 10)
	_hero_pill_panel.add_child(pill_row)

	var pill_text_col: VBoxContainer = VBoxContainer.new()
	pill_text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill_text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_text_col.add_theme_constant_override("separation", 2)
	pill_row.add_child(pill_text_col)

	_hero_build_label = Label.new()
	_hero_build_label.name = "HeroBuildNameLabel"
	_hero_build_label.text = "FLOOR-SPACING PLAYMAKER"
	_hero_build_label.add_theme_font_size_override("font_size", 16)
	_hero_build_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_hero_build_label.clip_text = true
	pill_text_col.add_child(_hero_build_label)

	_hero_vitals_label = Label.new()
	_hero_vitals_label.name = "HeroVitalsSummaryLabel"
	_hero_vitals_label.text = "PG  ·  6'3\" (1.91m)  ·  195 LB  ·  +0\" SPAN  ·  #7"
	_hero_vitals_label.add_theme_font_size_override("font_size", 12)
	_hero_vitals_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	_hero_vitals_label.clip_text = true
	pill_text_col.add_child(_hero_vitals_label)

	_hero_ovr_panel = PanelContainer.new()
	_hero_ovr_panel.name = "HeroOvrBadge"
	_hero_ovr_panel.custom_minimum_size = Vector2(68.0, 48.0)
	_hero_ovr_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(_hero_ovr_panel)

	_hero_ovr_label = Label.new()
	_hero_ovr_label.name = "HeroOvrLabel"
	_hero_ovr_label.text = "66\nOVR"
	_hero_ovr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_ovr_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hero_ovr_label.add_theme_font_size_override("font_size", 13)
	_hero_ovr_panel.add_child(_hero_ovr_label)

	# Bottom-left 3D stage orbit / front-back flip controls (sits cleanly above bottom-left PerfDebugHud!)
	var cam_row: HBoxContainer = HBoxContainer.new()
	cam_row.name = "StageControlsRow"
	cam_row.anchor_left = 0.0
	cam_row.anchor_right = 1.0
	cam_row.anchor_top = 1.0
	cam_row.anchor_bottom = 1.0
	cam_row.offset_left = 14.0
	cam_row.offset_right = -14.0
	cam_row.offset_top = -90.0
	cam_row.offset_bottom = -44.0
	cam_row.add_theme_constant_override("separation", 8)
	cam_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_drag_area.add_child(cam_row)

	_flip_btn = _make_touch_button("FlipViewBtn", "[Y] VIEW: FRONT", 142.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_flip_btn.focus_mode = Control.FOCUS_NONE
	_flip_btn.pressed.connect(_on_flip_pressed)
	cam_row.add_child(_flip_btn)

	_spin_btn = _make_touch_button("SpinToggleBtn", "SPIN: OFF", 96.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_spin_btn.focus_mode = Control.FOCUS_NONE
	_spin_btn.pressed.connect(_on_spin_pressed)
	cam_row.add_child(_spin_btn)

	var orbit_pill: PanelContainer = PanelContainer.new()
	orbit_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orbit_pill.add_theme_stylebox_override("panel", BroadcastTheme.make_box(Color(0.075, 0.09, 0.125, 0.80), BroadcastTheme.COLOR_BORDER_INK, 2, 0, 10, 4))
	cam_row.add_child(orbit_pill)

	var orbit_lbl: Label = Label.new()
	orbit_lbl.text = "DRAG / RS TO ORBIT"
	orbit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	orbit_lbl.add_theme_font_size_override("font_size", 11)
	orbit_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	orbit_pill.add_child(orbit_lbl)


func _build_right_builder_card() -> void:
	_right_card = PanelContainer.new()
	_right_card.name = "BuilderCardPanel"
	_right_card.anchor_left = 0.44
	_right_card.anchor_right = 1.0
	_right_card.anchor_top = 0.0
	_right_card.anchor_bottom = 1.0
	_right_card.offset_left = 0.0
	_right_card.offset_right = -14.0
	_right_card.offset_top = 68.0
	_right_card.offset_bottom = -12.0
	_right_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_right_card)

	var card_root: VBoxContainer = VBoxContainer.new()
	card_root.name = "CardRoot"
	card_root.add_theme_constant_override("separation", 0)
	_right_card.add_child(card_root)

	_card_accent_strip = ColorRect.new()
	_card_accent_strip.name = "CardAccentStrip"
	_card_accent_strip.custom_minimum_size = Vector2(0.0, 5.0)
	_card_accent_strip.color = _accent_color
	card_root.add_child(_card_accent_strip)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "CardMargin"
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card_root.add_child(margin)

	var body_vbox: VBoxContainer = VBoxContainer.new()
	body_vbox.name = "CardBodyVBox"
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(body_vbox)

	# Step Title Strip
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.name = "StepTitleRow"
	body_vbox.add_child(title_row)

	var title_col: VBoxContainer = VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 1)
	title_row.add_child(title_col)

	_step_heading_label = Label.new()
	_step_heading_label.name = "StepHeadingLabel"
	_step_heading_label.add_theme_font_size_override("font_size", 16)
	_step_heading_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	title_col.add_child(_step_heading_label)

	_step_subtitle_label = Label.new()
	_step_subtitle_label.name = "StepSubtitleLabel"
	_step_subtitle_label.add_theme_font_size_override("font_size", 11)
	_step_subtitle_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	title_col.add_child(_step_subtitle_label)

	_step_badge_label = Label.new()
	_step_badge_label.name = "StepRightBadge"
	_step_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_step_badge_label.add_theme_font_size_override("font_size", 13)
	_step_badge_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	title_row.add_child(_step_badge_label)

	var top_rule: ColorRect = ColorRect.new()
	top_rule.custom_minimum_size = Vector2(0.0, 2.0)
	top_rule.color = BroadcastTheme.COLOR_INK
	body_vbox.add_child(top_rule)

	# Step Content Stack
	var stack_host: Control = Control.new()
	stack_host.name = "StepContentStack"
	stack_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_child(stack_host)

	_step_containers.clear()
	_step_containers.append(_build_step1_identity(stack_host))
	_step_containers.append(_build_step2_vitals(stack_host))
	_step_containers.append(_build_step3_build(stack_host))
	_step_containers.append(_build_step4_appearance(stack_host))
	_confirm_container = _build_confirmation_card(stack_host)

	# Bottom Navigation Footer
	var bot_rule: ColorRect = ColorRect.new()
	bot_rule.custom_minimum_size = Vector2(0.0, 2.0)
	bot_rule.color = BroadcastTheme.COLOR_INK
	body_vbox.add_child(bot_rule)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.name = "BuilderFooter"
	footer.add_theme_constant_override("separation", 10)
	body_vbox.add_child(footer)
	_footer_bar = footer

	_back_btn = _make_touch_button("BackStepBtn", "BACK [B]", 128.0, 46.0, 13)
	_back_btn.pressed.connect(_on_back_action)
	footer.add_child(_back_btn)

	_footer_hint_label = Label.new()
	_footer_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_hint_label.add_theme_font_size_override("font_size", 11)
	_footer_hint_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	footer.add_child(_footer_hint_label)

	_next_btn = _make_touch_button("NextStepBtn", "NEXT STEP", 196.0, 46.0, 14)
	_next_btn.pressed.connect(_on_next_or_lock_in_pressed)
	footer.add_child(_next_btn)


func _build_step1_identity(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step1Identity"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 12)
	parent.add_child(vbox)

	# Narrative Bible Callout Badge (read-only)
	var bible_card: PanelContainer = PanelContainer.new()
	bible_card.name = "NicknameCalloutBadge"
	bible_card.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))
	vbox.add_child(bible_card)

	var bible_col: VBoxContainer = VBoxContainer.new()
	bible_col.add_theme_constant_override("separation", 2)
	bible_card.add_child(bible_col)

	var nick_head: Label = Label.new()
	nick_head.text = "IN-STORY NICKNAME: \"KEY\"   (WEST DAYTON, OH)"
	nick_head.add_theme_font_size_override("font_size", 13)
	nick_head.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	bible_col.add_child(nick_head)

	var nick_sub: Label = Label.new()
	nick_sub.text = "All spoken dialogue, PA calls & social posts use \"Key\". Your Last Name prints on your jersey."
	nick_sub.add_theme_font_size_override("font_size", 11)
	nick_sub.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	bible_col.add_child(nick_sub)

	# First Name & Last Name + Randomize
	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	vbox.add_child(name_row)

	var first_col: VBoxContainer = VBoxContainer.new()
	first_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first_col.add_theme_constant_override("separation", 4)
	name_row.add_child(first_col)
	first_col.add_child(_make_section_label("FIRST NAME"))

	_first_name_edit = LineEdit.new()
	_first_name_edit.name = "FirstNameEdit"
	_first_name_edit.text = _first_name
	_first_name_edit.placeholder_text = DEFAULT_FIRST_NAME
	_first_name_edit.max_length = MAX_NAME_CHARS
	_first_name_edit.custom_minimum_size = Vector2(0.0, 46.0)
	_first_name_edit.focus_mode = Control.FOCUS_ALL
	_first_name_edit.text_changed.connect(_on_first_name_changed)
	first_col.add_child(_first_name_edit)

	var last_col: VBoxContainer = VBoxContainer.new()
	last_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last_col.add_theme_constant_override("separation", 4)
	name_row.add_child(last_col)
	last_col.add_child(_make_section_label("LAST NAME (JERSEY BACK)"))

	_last_name_edit = LineEdit.new()
	_last_name_edit.name = "LastNameEdit"
	_last_name_edit.text = _last_name
	_last_name_edit.placeholder_text = DEFAULT_LAST_NAME
	_last_name_edit.max_length = MAX_NAME_CHARS
	_last_name_edit.custom_minimum_size = Vector2(0.0, 46.0)
	_last_name_edit.focus_mode = Control.FOCUS_ALL
	_last_name_edit.text_changed.connect(_on_last_name_changed)
	last_col.add_child(_last_name_edit)

	var rand_col: VBoxContainer = VBoxContainer.new()
	rand_col.add_theme_constant_override("separation", 4)
	name_row.add_child(rand_col)
	rand_col.add_child(_make_section_label("QUICK NAME"))

	_randomize_btn = _make_touch_button("RandomizeNameBtn", "RANDOMIZE", 118.0, 46.0, 12)
	_randomize_btn.pressed.connect(_on_randomize_name_pressed)
	rand_col.add_child(_randomize_btn)

	# Handedness
	var hand_sec: VBoxContainer = VBoxContainer.new()
	hand_sec.add_theme_constant_override("separation", 5)
	vbox.add_child(hand_sec)
	hand_sec.add_child(_make_section_label("SHOOTING HAND"))

	var hand_row: HBoxContainer = HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 10)
	hand_sec.add_child(hand_row)

	_hand_buttons.clear()
	var hand_labels: PackedStringArray = ["RIGHT HAND", "LEFT HAND"]
	for h_idx: int in range(2):
		var hbtn: Button = _make_touch_button("HandBtn_%d" % h_idx, hand_labels[h_idx], 160.0, 46.0, 13)
		hbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbtn.pressed.connect(_on_handedness_selected.bind(h_idx))
		hand_row.add_child(hbtn)
		_hand_buttons.append(hbtn)

	# Preferred Jersey Number (00 - 99) + Quick Picks
	var jersey_sec: VBoxContainer = VBoxContainer.new()
	jersey_sec.add_theme_constant_override("separation", 6)
	vbox.add_child(jersey_sec)
	jersey_sec.add_child(_make_section_label("PREFERRED JERSEY NUMBER (00 - 99)"))

	var j_step_row: HBoxContainer = HBoxContainer.new()
	j_step_row.add_theme_constant_override("separation", 8)
	jersey_sec.add_child(j_step_row)

	_jersey_minus10_btn = _make_touch_button("JerseyMinus10", "-10", 64.0, 46.0, 13)
	_jersey_minus10_btn.pressed.connect(_on_jersey_stepped.bind(-10))
	j_step_row.add_child(_jersey_minus10_btn)

	_jersey_minus1_btn = _make_touch_button("JerseyMinus1", "-1", 64.0, 46.0, 13)
	_jersey_minus1_btn.pressed.connect(_on_jersey_stepped.bind(-1))
	j_step_row.add_child(_jersey_minus1_btn)

	var j_val_panel: PanelContainer = PanelContainer.new()
	j_val_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	j_val_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_inset_chalk())
	j_step_row.add_child(j_val_panel)

	_jersey_value_label = Label.new()
	_jersey_value_label.name = "JerseyValueLabel"
	_jersey_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jersey_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_jersey_value_label.add_theme_font_size_override("font_size", 20)
	_jersey_value_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	j_val_panel.add_child(_jersey_value_label)

	_jersey_plus1_btn = _make_touch_button("JerseyPlus1", "+1", 64.0, 46.0, 13)
	_jersey_plus1_btn.pressed.connect(_on_jersey_stepped.bind(1))
	j_step_row.add_child(_jersey_plus1_btn)

	_jersey_plus10_btn = _make_touch_button("JerseyPlus10", "+10", 64.0, 46.0, 13)
	_jersey_plus10_btn.pressed.connect(_on_jersey_stepped.bind(10))
	j_step_row.add_child(_jersey_plus10_btn)

	var quick_row: HBoxContainer = HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 6)
	jersey_sec.add_child(quick_row)

	_quick_jersey_buttons.clear()
	for q_str: String in QUICK_JERSEY_NUMBERS:
		var qbtn: Button = _make_touch_button("QuickJersey_%s" % q_str, "#%s" % q_str, 56.0, 44.0, 12)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.pressed.connect(_on_quick_jersey_pressed.bind(q_str))
		quick_row.add_child(qbtn)
		_quick_jersey_buttons.append(qbtn)

	_step_focus_rows[STEP_IDENTITY] = [
		[_first_name_edit, _last_name_edit, _randomize_btn],
		_hand_buttons.duplicate(),
		[_jersey_minus10_btn, _jersey_minus1_btn, _jersey_plus1_btn, _jersey_plus10_btn],
		_quick_jersey_buttons.duplicate(),
	]
	return vbox


func _build_step2_vitals(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step2Vitals"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 9)
	parent.add_child(vbox)

	# Position Row
	var pos_sec: VBoxContainer = VBoxContainer.new()
	pos_sec.add_theme_constant_override("separation", 4)
	vbox.add_child(pos_sec)
	pos_sec.add_child(_make_section_label("POSITION"))

	var pos_row: HBoxContainer = HBoxContainer.new()
	pos_row.add_theme_constant_override("separation", 6)
	pos_sec.add_child(pos_row)

	_pos_buttons.clear()
	for p_i: int in range(MyPlayerBuildCalc.POSITION_CODES.size()):
		var pbtn: Button = _make_touch_button("PosBtn_%s" % MyPlayerBuildCalc.POSITION_CODES[p_i], MyPlayerBuildCalc.POSITION_CODES[p_i], 70.0, 46.0, 14)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_position_selected.bind(p_i))
		pos_row.add_child(pbtn)
		_pos_buttons.append(pbtn)

	# Height Stepper Row
	var h_row: HBoxContainer = HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 8)
	vbox.add_child(h_row)
	var h_lbl: Label = _make_row_key_label("HEIGHT", 96.0)
	h_row.add_child(h_lbl)
	_height_minus_btn = _make_touch_button("HeightMinusBtn", "-1\"", 64.0, 44.0, 13)
	_height_minus_btn.pressed.connect(_on_height_stepped.bind(-1))
	h_row.add_child(_height_minus_btn)
	_height_value_label = _make_value_readout_panel(h_row, 165.0)
	_height_plus_btn = _make_touch_button("HeightPlusBtn", "+1\"", 64.0, 44.0, 13)
	_height_plus_btn.pressed.connect(_on_height_stepped.bind(1))
	h_row.add_child(_height_plus_btn)
	_height_range_label = _make_range_hint_label()
	h_row.add_child(_height_range_label)

	# Weight Stepper Row
	var w_row: HBoxContainer = HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 6)
	vbox.add_child(w_row)
	w_row.add_child(_make_row_key_label("WEIGHT", 96.0))
	_weight_minus5_btn = _make_touch_button("WeightMinus5Btn", "-5", 50.0, 44.0, 12)
	_weight_minus5_btn.pressed.connect(_on_weight_stepped.bind(-5))
	w_row.add_child(_weight_minus5_btn)
	_weight_minus1_btn = _make_touch_button("WeightMinus1Btn", "-1", 50.0, 44.0, 12)
	_weight_minus1_btn.pressed.connect(_on_weight_stepped.bind(-1))
	w_row.add_child(_weight_minus1_btn)
	_weight_value_label = _make_value_readout_panel(w_row, 110.0)
	_weight_plus1_btn = _make_touch_button("WeightPlus1Btn", "+1", 50.0, 44.0, 12)
	_weight_plus1_btn.pressed.connect(_on_weight_stepped.bind(1))
	w_row.add_child(_weight_plus1_btn)
	_weight_plus5_btn = _make_touch_button("WeightPlus5Btn", "+5", 50.0, 44.0, 12)
	_weight_plus5_btn.pressed.connect(_on_weight_stepped.bind(5))
	w_row.add_child(_weight_plus5_btn)
	_weight_range_label = _make_range_hint_label()
	w_row.add_child(_weight_range_label)

	# Wingspan Stepper Row
	var ws_row: HBoxContainer = HBoxContainer.new()
	ws_row.add_theme_constant_override("separation", 8)
	vbox.add_child(ws_row)
	ws_row.add_child(_make_row_key_label("WINGSPAN", 96.0))
	_wingspan_minus_btn = _make_touch_button("WingspanMinusBtn", "-1\"", 64.0, 44.0, 13)
	_wingspan_minus_btn.pressed.connect(_on_wingspan_stepped.bind(-1))
	ws_row.add_child(_wingspan_minus_btn)
	_wingspan_value_label = _make_value_readout_panel(ws_row, 165.0)
	_wingspan_plus_btn = _make_touch_button("WingspanPlusBtn", "+1\"", 64.0, 44.0, 13)
	_wingspan_plus_btn.pressed.connect(_on_wingspan_stepped.bind(1))
	ws_row.add_child(_wingspan_plus_btn)
	var ws_hint: Label = _make_range_hint_label()
	ws_hint.text = "-6\" to +6\" vs height"
	ws_row.add_child(ws_hint)

	# Body Type Row
	var bt_row: HBoxContainer = HBoxContainer.new()
	bt_row.add_theme_constant_override("separation", 8)
	vbox.add_child(bt_row)
	bt_row.add_child(_make_row_key_label("BODY TYPE", 96.0))

	_body_buttons.clear()
	var body_labels: PackedStringArray = ["SLIM", "AVG", "HEAVY"]
	for b_i: int in range(3):
		var bbtn: Button = _make_touch_button("BodyBtn_%s" % body_labels[b_i], body_labels[b_i], 96.0, 44.0, 13)
		bbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bbtn.pressed.connect(_on_body_type_selected.bind(b_i))
		bt_row.add_child(bbtn)
		_body_buttons.append(bbtn)

	# Live Potential Cap Preview Inset Panel
	var cap_panel: PanelContainer = PanelContainer.new()
	cap_panel.name = "VitalsCapPreviewPanel"
	cap_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cap_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_inset_chalk())
	vbox.add_child(cap_panel)

	var cap_col: VBoxContainer = VBoxContainer.new()
	cap_col.add_theme_constant_override("separation", 5)
	cap_panel.add_child(cap_col)
	cap_col.add_child(_make_section_label("LIVE MAX POTENTIAL CAPS (SHIFTED BY HEIGHT / WEIGHT / WINGSPAN)"))

	var cap_grid: GridContainer = GridContainer.new()
	cap_grid.columns = 4
	cap_grid.add_theme_constant_override("h_separation", 8)
	cap_grid.add_theme_constant_override("v_separation", 6)
	cap_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cap_col.add_child(cap_grid)

	_vitals_cap_labels.clear()
	for key: String in PlayerData.RATING_KEYS:
		var cell: Label = Label.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_font_size_override("font_size", 12)
		cell.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
		cap_grid.add_child(cell)
		_vitals_cap_labels[key] = cell

	_step_focus_rows[STEP_VITALS] = [
		_pos_buttons.duplicate(),
		[_height_minus_btn, _height_plus_btn],
		[_weight_minus5_btn, _weight_minus1_btn, _weight_plus1_btn, _weight_plus5_btn],
		[_wingspan_minus_btn, _wingspan_plus_btn],
		_body_buttons.duplicate(),
	]
	return vbox


func _build_step3_build(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step3Build"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 6)
	parent.add_child(vbox)

	# 5 Quick Archetype Templates + Reset
	var arch_row: HBoxContainer = HBoxContainer.new()
	arch_row.add_theme_constant_override("separation", 5)
	vbox.add_child(arch_row)

	_archetype_buttons.clear()
	var short_arch: PackedStringArray = ["SHARPSHOOTER", "SLASHER", "PLAYMAKER", "3&D WING", "RIM PROTECTOR"]
	for a_i: int in range(MyPlayerBuildCalc.ARCHETYPE_IDS.size()):
		var arch_id: StringName = MyPlayerBuildCalc.ARCHETYPE_IDS[a_i]
		var abtn: Button = _make_touch_button("ArchBtn_%s" % String(arch_id), short_arch[a_i], 76.0, 44.0, 10)
		abtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		abtn.pressed.connect(_on_archetype_pressed.bind(arch_id))
		arch_row.add_child(abtn)
		_archetype_buttons.append(abtn)

	_step_size_btn = _make_touch_button("StepSizeToggleBtn", "STEP: ±1", 72.0, 44.0, 10)
	_step_size_btn.pressed.connect(_on_stat_step_size_toggled)
	arch_row.add_child(_step_size_btn)

	_reset_build_btn = _make_touch_button("ResetBuildBtn", "RESET", 60.0, 44.0, 10)
	_reset_build_btn.pressed.connect(_on_reset_build_pressed)
	arch_row.add_child(_reset_build_btn)

	# Dark Broadcast Build Summary Bar
	_build_summary_panel = PanelContainer.new()
	_build_summary_panel.name = "BuildSummaryBar"
	_build_summary_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))
	vbox.add_child(_build_summary_panel)

	var sum_row: HBoxContainer = HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 10)
	_build_summary_panel.add_child(sum_row)

	_build_name_label = Label.new()
	_build_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_name_label.add_theme_font_size_override("font_size", 13)
	_build_name_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_build_name_label.clip_text = true
	sum_row.add_child(_build_name_label)

	_build_tag_label = Label.new()
	_build_tag_label.add_theme_font_size_override("font_size", 11)
	_build_tag_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	sum_row.add_child(_build_tag_label)

	_build_ovr_pts_label = Label.new()
	_build_ovr_pts_label.add_theme_font_size_override("font_size", 13)
	_build_ovr_pts_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	sum_row.add_child(_build_ovr_pts_label)

	# 8 Attribute Rows (44px touch targets each, lean 2-button stepper with +/-1 & +/-5 step toggle -> <=135 dc!)
	var stats_box: VBoxContainer = VBoxContainer.new()
	stats_box.name = "RatingsRowsBox"
	stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_box.add_theme_constant_override("separation", 3)
	vbox.add_child(stats_box)

	var step3_rows: Array = []
	var top_arch_row: Array = []
	for ab: Button in _archetype_buttons:
		top_arch_row.append(ab)
	top_arch_row.append(_step_size_btn)
	top_arch_row.append(_reset_build_btn)
	step3_rows.append(top_arch_row)

	_stat_bars.clear()
	_stat_value_labels.clear()
	_stat_minus_btns.clear()
	_stat_plus_btns.clear()

	for key: String in PlayerData.RATING_KEYS:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "StatRow_%s" % key
		row.add_theme_constant_override("separation", 6)
		stats_box.add_child(row)

		var k_lbl: Label = _make_row_key_label(MyPlayerBuildCalc.RATING_LABELS[key], 88.0)
		k_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(k_lbl)

		var m_btn: Button = _make_touch_button("Stat_%s_Minus" % key, "-1", 52.0, 44.0, 13)
		m_btn.pressed.connect(_on_stat_stepper_pressed.bind(key, -1))
		row.add_child(m_btn)

		var bar: AttributeCapBar = AttributeCapBar.new()
		bar.name = "CapBar_%s" % key
		bar.custom_minimum_size = Vector2(200.0, 24.0)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)

		var val_lbl: Label = Label.new()
		val_lbl.name = "StatVal_%s" % key
		val_lbl.custom_minimum_size = Vector2(62.0, 0.0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val_lbl.add_theme_font_size_override("font_size", 13)
		val_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
		row.add_child(val_lbl)

		var p_btn: Button = _make_touch_button("Stat_%s_Plus" % key, "+1", 52.0, 44.0, 13)
		p_btn.pressed.connect(_on_stat_stepper_pressed.bind(key, 1))
		row.add_child(p_btn)

		_stat_bars[key] = bar
		_stat_value_labels[key] = val_lbl
		_stat_minus_btns[key] = m_btn
		_stat_plus_btns[key] = p_btn
		step3_rows.append([m_btn, p_btn])

	_step_focus_rows[STEP_BUILD] = step3_rows
	return vbox


func _build_step4_appearance(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step4Appearance"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 9)
	parent.add_child(vbox)

	# 10-Swatch Skin Tone Picker (S1..S10)
	var skin_sec: VBoxContainer = VBoxContainer.new()
	skin_sec.add_theme_constant_override("separation", 4)
	vbox.add_child(skin_sec)
	skin_sec.add_child(_make_section_label("SKIN TONE (S1 - S10)"))

	var skin_row: HBoxContainer = HBoxContainer.new()
	skin_row.add_theme_constant_override("separation", 4)
	skin_sec.add_child(skin_row)

	_skin_buttons.clear()
	for s_i: int in range(BodyTypeData.SKIN_SWATCHES.size()):
		var sbtn: Button = _make_touch_button("SkinSwatch_%d" % s_i, "S%d" % (s_i + 1), 44.0, 44.0, 11)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(_on_skin_selected.bind(s_i))
		skin_row.add_child(sbtn)
		_skin_buttons.append(sbtn)

	# 12 Canonical Procedural Hair/Headwear Styles (2 x 6 Grid)
	var hair_sec: VBoxContainer = VBoxContainer.new()
	hair_sec.add_theme_constant_override("separation", 4)
	vbox.add_child(hair_sec)
	hair_sec.add_child(_make_section_label("HAIR & HEADWEAR (12 PROCEDURAL STYLES)"))

	var hair_row1: HBoxContainer = HBoxContainer.new()
	hair_row1.add_theme_constant_override("separation", 5)
	hair_sec.add_child(hair_row1)

	var hair_row2: HBoxContainer = HBoxContainer.new()
	hair_row2.add_theme_constant_override("separation", 5)
	hair_sec.add_child(hair_row2)

	_hair_buttons.clear()
	var hair_focus_r1: Array = []
	var hair_focus_r2: Array = []
	for h_i: int in range(PlayerData.VALID_HAIR_STYLES.size()):
		var hbtn: Button = _make_touch_button("HairStyle_%d" % h_i, HAIR_SHORT_LABELS[h_i], 80.0, 44.0, 10)
		hbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbtn.pressed.connect(_on_hair_selected.bind(h_i))
		if h_i < 6:
			hair_row1.add_child(hbtn)
			hair_focus_r1.append(hbtn)
		else:
			hair_row2.add_child(hbtn)
			hair_focus_r2.append(hbtn)
		_hair_buttons.append(hbtn)

	# Accessories & Gear Toggles
	var gear_sec: VBoxContainer = VBoxContainer.new()
	gear_sec.add_theme_constant_override("separation", 6)
	vbox.add_child(gear_sec)
	gear_sec.add_child(_make_section_label("ACCESSORIES & ON-COURT GEAR"))

	var toggle_row: HBoxContainer = HBoxContainer.new()
	toggle_row.add_theme_constant_override("separation", 8)
	gear_sec.add_child(toggle_row)

	_headband_btn = _make_touch_button("HeadbandToggleBtn", "HEADBAND: OFF", 160.0, 44.0, 12)
	_headband_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_headband_btn.pressed.connect(_on_headband_toggled)
	toggle_row.add_child(_headband_btn)

	_socks_btn = _make_touch_button("SocksToggleBtn", "MISMATCH SOCKS: OFF", 180.0, 44.0, 12)
	_socks_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_socks_btn.pressed.connect(_on_socks_toggled)
	toggle_row.add_child(_socks_btn)

	var sleeve_row: HBoxContainer = HBoxContainer.new()
	sleeve_row.add_theme_constant_override("separation", 5)
	gear_sec.add_child(sleeve_row)
	sleeve_row.add_child(_make_row_key_label("ARM SLEEVE", 94.0))

	_sleeve_buttons.clear()
	for sl_i: int in range(SLEEVE_LABELS.size()):
		var slbtn: Button = _make_touch_button("SleeveBtn_%d" % sl_i, SLEEVE_LABELS[sl_i], 70.0, 44.0, 11)
		slbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slbtn.pressed.connect(_on_sleeve_selected.bind(sl_i))
		sleeve_row.add_child(slbtn)
		_sleeve_buttons.append(slbtn)

	var leg_row: HBoxContainer = HBoxContainer.new()
	leg_row.add_theme_constant_override("separation", 5)
	gear_sec.add_child(leg_row)
	leg_row.add_child(_make_row_key_label("LEG GEAR", 94.0))

	_leg_gear_buttons.clear()
	for lg_i: int in range(LEG_GEAR_LABELS.size()):
		var lgbtn: Button = _make_touch_button("LegGearBtn_%d" % lg_i, LEG_GEAR_LABELS[lg_i], 84.0, 44.0, 11)
		lgbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lgbtn.pressed.connect(_on_leg_gear_selected.bind(lg_i))
		leg_row.add_child(lgbtn)
		_leg_gear_buttons.append(lgbtn)

	# Procedural Shoe Colorways
	var shoe_sec: VBoxContainer = VBoxContainer.new()
	shoe_sec.add_theme_constant_override("separation", 4)
	vbox.add_child(shoe_sec)
	shoe_sec.add_child(_make_section_label("PROCEDURAL SHOE COLORWAY"))

	var shoe_row: HBoxContainer = HBoxContainer.new()
	shoe_row.add_theme_constant_override("separation", 5)
	shoe_sec.add_child(shoe_row)

	_shoe_buttons.clear()
	for sh_i: int in range(SHOE_LABELS.size()):
		var shbtn: Button = _make_touch_button("ShoeBtn_%d" % sh_i, SHOE_LABELS[sh_i], 76.0, 44.0, 10)
		shbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shbtn.pressed.connect(_on_shoe_selected.bind(sh_i))
		shoe_row.add_child(shbtn)
		_shoe_buttons.append(shbtn)

	_step_focus_rows[STEP_APPEARANCE] = [
		_skin_buttons.duplicate(),
		hair_focus_r1,
		hair_focus_r2,
		[_headband_btn, _socks_btn],
		_sleeve_buttons.duplicate(),
		_leg_gear_buttons.duplicate(),
		_shoe_buttons.duplicate(),
	]
	return vbox


func _build_confirmation_card(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "ConfirmCard"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 10)
	vbox.visible = false
	parent.add_child(vbox)

	_confirm_header_panel = PanelContainer.new()
	_confirm_header_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))
	vbox.add_child(_confirm_header_panel)

	var hcol: VBoxContainer = VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 3)
	_confirm_header_panel.add_child(hcol)

	var status_lbl: Label = Label.new()
	status_lbl.text = "MYPLAYER LOCKED IN  //  SALEM AVE PRELUDE READY"
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TELEMETRY_OK_TINT)
	hcol.add_child(status_lbl)

	_confirm_name_label = Label.new()
	_confirm_name_label.add_theme_font_size_override("font_size", 18)
	_confirm_name_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_confirm_name_label.clip_text = true
	hcol.add_child(_confirm_name_label)

	_confirm_build_label = Label.new()
	_confirm_build_label.add_theme_font_size_override("font_size", 14)
	_confirm_build_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_confirm_build_label.clip_text = true
	hcol.add_child(_confirm_build_label)

	_confirm_vitals_label = Label.new()
	_confirm_vitals_label.add_theme_font_size_override("font_size", 11)
	_confirm_vitals_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	_confirm_vitals_label.clip_text = true
	hcol.add_child(_confirm_vitals_label)

	# Narrative Bible Token Compatibility Strip (strictly bounded so ConfirmCard never overflows 1280px width!)
	var tok_panel: PanelContainer = PanelContainer.new()
	tok_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tok_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_inset_chalk())
	vbox.add_child(tok_panel)

	_confirm_tokens_label = Label.new()
	_confirm_tokens_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_tokens_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_tokens_label.add_theme_font_size_override("font_size", 11)
	_confirm_tokens_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	tok_panel.add_child(_confirm_tokens_label)

	# Compact 2-Column 8-Stat Summary
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(grid)

	_confirm_stat_bars.clear()
	_confirm_stat_labels.clear()
	for key: String in PlayerData.RATING_KEYS:
		var cell_row: HBoxContainer = HBoxContainer.new()
		cell_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell_row.add_theme_constant_override("separation", 6)
		grid.add_child(cell_row)

		var k_lbl: Label = _make_row_key_label(MyPlayerBuildCalc.RATING_LABELS[key], 70.0)
		k_lbl.add_theme_font_size_override("font_size", 11)
		cell_row.add_child(k_lbl)

		var bar: AttributeCapBar = AttributeCapBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(72.0, 20.0)
		cell_row.add_child(bar)

		var v_lbl: Label = Label.new()
		v_lbl.custom_minimum_size = Vector2(46.0, 0.0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.add_theme_font_size_override("font_size", 11)
		v_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
		cell_row.add_child(v_lbl)

		_confirm_stat_bars[key] = bar
		_confirm_stat_labels[key] = v_lbl

	_confirm_save_label = Label.new()
	_confirm_save_label.add_theme_font_size_override("font_size", 11)
	_confirm_save_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_OK)
	vbox.add_child(_confirm_save_label)

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 12)
	vbox.add_child(act_row)

	_confirm_edit_btn = _make_touch_button("ConfirmEditBtn", "EDIT MYPLAYER", 180.0, 48.0, 14)
	_confirm_edit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_edit_btn.pressed.connect(_on_confirm_edit_again_pressed)
	act_row.add_child(_confirm_edit_btn)

	_confirm_sandbox_btn = _make_touch_button("ConfirmSandboxBtn", "PREVIEW ON COURT (SANDBOX)", 220.0, 48.0, 14)
	_confirm_sandbox_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	act_row.add_child(_confirm_sandbox_btn)

	_confirm_focus_rows = [
		[_confirm_edit_btn, _confirm_sandbox_btn],
	]
	return vbox


func _wire_all_focus_chains() -> void:
	# Header step tabs + Dev Sandbox horizontal ring
	var header_ctrls: Array = []
	for sb: Button in _step_buttons:
		header_ctrls.append(sb)
	header_ctrls.append(_sandbox_btn)

	for step_i: int in range(STEP_COUNT):
		var rows: Array = _step_focus_rows[step_i]
		var full_grid: Array = [header_ctrls]
		for r_var: Variant in rows:
			full_grid.append(r_var)
		full_grid.append([_back_btn, _next_btn])
		_wire_focus_grid(full_grid)

	# Confirm card focus wiring
	_wire_focus_grid([header_ctrls, _confirm_focus_rows[0]])


func _wire_focus_grid(grid: Array) -> void:
	var row_count: int = grid.size()
	if row_count <= 0:
		return
	for r: int in range(row_count):
		var row: Array = grid[r] as Array
		var cols: int = row.size()
		if cols <= 0:
			continue
		var prev_row: Array = grid[(r - 1 + row_count) % row_count] as Array
		var next_row: Array = grid[(r + 1) % row_count] as Array
		for c: int in range(cols):
			var ctrl: Control = row[c] as Control
			if ctrl == null:
				continue
			var left_ctrl: Control = row[(c - 1 + cols) % cols] as Control
			var right_ctrl: Control = row[(c + 1) % cols] as Control
			var norm_t: float = float(c) / float(maxi(1, cols - 1)) if cols > 1 else 0.0
			var up_idx: int = clampi(int(round(norm_t * float(maxi(0, prev_row.size() - 1)))), 0, maxi(0, prev_row.size() - 1))
			var down_idx: int = clampi(int(round(norm_t * float(maxi(0, next_row.size() - 1)))), 0, maxi(0, next_row.size() - 1))
			var up_ctrl: Control = prev_row[up_idx] as Control
			var down_ctrl: Control = next_row[down_idx] as Control

			ctrl.focus_neighbor_left = ctrl.get_path_to(left_ctrl)
			ctrl.focus_neighbor_right = ctrl.get_path_to(right_ctrl)
			ctrl.focus_neighbor_top = ctrl.get_path_to(up_ctrl)
			ctrl.focus_neighbor_bottom = ctrl.get_path_to(down_ctrl)


func _set_step_internal(step_idx: int, grab_focus_now: bool) -> void:
	_current_step = clampi(step_idx, 0, STEP_COUNT - 1)
	_showing_confirm_card = false
	_update_step_visibility()
	_refresh_all_ui()
	# Re-wire top/bottom links between header/footer and active step rows
	_rewire_active_step_bridges()
	if grab_focus_now:
		focus_default_control()


func _rewire_active_step_bridges() -> void:
	var header_ctrls: Array = []
	for sb: Button in _step_buttons:
		header_ctrls.append(sb)
	header_ctrls.append(_sandbox_btn)

	if _showing_confirm_card:
		_wire_focus_grid([header_ctrls, _confirm_focus_rows[0]])
		return

	var rows: Array = _step_focus_rows[_current_step]
	var full_grid: Array = [header_ctrls]
	for r_var: Variant in rows:
		full_grid.append(r_var)
	full_grid.append([_back_btn, _next_btn])
	_wire_focus_grid(full_grid)


func _update_step_visibility() -> void:
	for i: int in range(_step_containers.size()):
		_step_containers[i].visible = (not _showing_confirm_card) and (i == _current_step)
	if _confirm_container != null:
		_confirm_container.visible = _showing_confirm_card
	if _footer_bar != null:
		_footer_bar.visible = not _showing_confirm_card


func _apply_broadcast_styles() -> void:
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)
	if _header_panel != null:
		_header_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_header_bar(_accent_color))
	if _hero_pill_panel != null:
		_hero_pill_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))
	if _hero_ovr_panel != null:
		var ovr_box: StyleBoxFlat = BroadcastTheme.make_box(_accent_color, BroadcastTheme.COLOR_BORDER_INK, 2, 0, 6, 4)
		_hero_ovr_panel.add_theme_stylebox_override("panel", ovr_box)
	if _hero_ovr_label != null:
		_hero_ovr_label.add_theme_color_override("font_color", BroadcastTheme.contrast_text_for(_accent_color))
	if _right_card != null:
		_right_card.add_theme_stylebox_override("panel", BroadcastTheme.make_card_chalk(ui_accent))
	if _card_accent_strip != null:
		_card_accent_strip.color = _accent_color
	if _build_summary_panel != null:
		_build_summary_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))
	if _confirm_header_panel != null:
		_confirm_header_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_accent_color, true))
	if _first_name_edit != null:
		BroadcastTheme.style_line_edit(_first_name_edit, ui_accent)
	if _last_name_edit != null:
		BroadcastTheme.style_line_edit(_last_name_edit, ui_accent)
	if _sandbox_btn != null:
		BroadcastTheme.style_button_dark(_sandbox_btn, false, _accent_color, 10)
	if _flip_btn != null:
		BroadcastTheme.style_button_dark(_flip_btn, _facing_back, _accent_color, 10)
	if _spin_btn != null:
		BroadcastTheme.style_button_dark(_spin_btn, _spin_enabled, _accent_color, 10)
	if _back_btn != null:
		BroadcastTheme.style_button_chalk(_back_btn, false, ui_accent, 12)
	if _next_btn != null:
		BroadcastTheme.style_button_cta(_next_btn, _accent_color, 16)
	if _confirm_edit_btn != null:
		BroadcastTheme.style_button_chalk(_confirm_edit_btn, false, ui_accent, 14)
	if _confirm_sandbox_btn != null:
		BroadcastTheme.style_button_cta(_confirm_sandbox_btn, _accent_color, 14)


func _refresh_all_ui() -> void:
	if not _ui_built:
		return
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)
	var remaining_pts: int = MyPlayerBuildCalc.compute_points_remaining(
		_ratings,
		_rating_floors,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)

	# Header step buttons
	for i: int in range(_step_buttons.size()):
		BroadcastTheme.style_button_dark(_step_buttons[i], (not _showing_confirm_card) and (i == _current_step), _accent_color, 8)

	# Left stage Hero Build Pill
	if _hero_build_label != null and _build_identity != null:
		_hero_build_label.text = _build_identity.build_name.to_upper()
	if _hero_vitals_label != null:
		var sign_ws: String = "+" if _wingspan_delta_in >= 0 else ""
		_hero_vitals_label.text = "%s  ·  %s  ·  %d LB  ·  %s%d\" SPAN  ·  #%s" % [
			MyPlayerBuildCalc.get_position_code(_position),
			MyPlayerBuildCalc.format_height_full(_height_in),
			_weight_lbs,
			sign_ws,
			_wingspan_delta_in,
			_get_jersey_string(),
		]
	if _hero_ovr_label != null:
		_hero_ovr_label.text = "%d\nOVR" % _overall_rating

	# Card header & footer
	if _showing_confirm_card:
		_step_heading_label.text = "MYPLAYER PROFILE CONFIRMED"
		_step_subtitle_label.text = "Saved locally and dispatched to EventBus.myplayer_created."
		_step_badge_label.text = "%d OVR" % _overall_rating
	else:
		_step_heading_label.text = STEP_HEADINGS[_current_step]
		_step_subtitle_label.text = STEP_SUBTITLES[_current_step]
		if _current_step == STEP_BUILD:
			_step_badge_label.text = "PTS LEFT: %d" % remaining_pts
			_step_badge_label.add_theme_color_override("font_color", ui_accent if remaining_pts > 0 else BroadcastTheme.COLOR_OK)
		else:
			_step_badge_label.text = "%s  #%s" % [MyPlayerBuildCalc.get_position_code(_position), _get_jersey_string()]
			_step_badge_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)

	if _back_btn != null:
		_back_btn.disabled = (_current_step == STEP_IDENTITY)
	if _next_btn != null:
		_next_btn.text = "LOCK IN MYPLAYER" if _current_step == STEP_APPEARANCE else "NEXT STEP  >"
	if _footer_hint_label != null:
		_footer_hint_label.text = "STEP %d OF %d   ·   LB / RB STEP   ·   Y FLIP" % [_current_step + 1, STEP_COUNT]

	# Step 1 refresh
	for h_i: int in range(_hand_buttons.size()):
		BroadcastTheme.style_button_chalk(_hand_buttons[h_i], int(_handedness) == h_i, ui_accent, 8)
	if _randomize_btn != null:
		BroadcastTheme.style_button_chalk(_randomize_btn, false, ui_accent, 8)
	for jbtn: Button in [_jersey_minus10_btn, _jersey_minus1_btn, _jersey_plus1_btn, _jersey_plus10_btn]:
		if jbtn != null:
			BroadcastTheme.style_button_chalk(jbtn, false, ui_accent, 6)
	var cur_jersey: String = _get_jersey_string()
	if _jersey_value_label != null:
		_jersey_value_label.text = "#%s" % cur_jersey
	for q_i: int in range(_quick_jersey_buttons.size()):
		var is_match: bool = QUICK_JERSEY_NUMBERS[q_i] == cur_jersey
		BroadcastTheme.style_button_chalk(_quick_jersey_buttons[q_i], is_match, ui_accent, 4)

	# Step 2 refresh
	for p_i: int in range(_pos_buttons.size()):
		BroadcastTheme.style_button_chalk(_pos_buttons[p_i], int(_position) == p_i, ui_accent, 6)
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(_position)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(_position, _height_in)
	if _height_value_label != null:
		_height_value_label.text = MyPlayerBuildCalc.format_height_full(_height_in)
	if _height_range_label != null:
		_height_range_label.text = "%s - %s" % [MyPlayerBuildCalc.format_height_imperial(h_bounds.x), MyPlayerBuildCalc.format_height_imperial(h_bounds.y)]
	if _weight_value_label != null:
		_weight_value_label.text = "%d LB" % _weight_lbs
	if _weight_range_label != null:
		_weight_range_label.text = "%d-%d LB" % [w_bounds.x, w_bounds.y]
	if _wingspan_value_label != null:
		_wingspan_value_label.text = MyPlayerBuildCalc.format_wingspan(_height_in, _wingspan_delta_in)
	for sbtn: Button in [_height_minus_btn, _height_plus_btn, _weight_minus5_btn, _weight_minus1_btn, _weight_plus1_btn, _weight_plus5_btn, _wingspan_minus_btn, _wingspan_plus_btn]:
		if sbtn != null:
			BroadcastTheme.style_button_chalk(sbtn, false, ui_accent, 6)
	for b_i: int in range(_body_buttons.size()):
		BroadcastTheme.style_button_chalk(_body_buttons[b_i], int(_body_type) == b_i, ui_accent, 8)

	# Live potential cap delta preview in Step 2 (compared against position default neutral physicals)
	var neutral_h: int = MyPlayerBuildCalc.get_default_height_in(_position)
	var neutral_w: int = MyPlayerBuildCalc.get_default_weight_lbs(_position, neutral_h)
	var neutral_caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(_position, neutral_h, neutral_w, 0)
	for key: String in PlayerData.RATING_KEYS:
		var lbl: Label = _vitals_cap_labels.get(key, null)
		if lbl != null:
			var cap_val: int = _rating_caps[key]
			var diff: int = cap_val - neutral_caps[key]
			var diff_str: String = ""
			if diff > 0:
				diff_str = " (+%d)" % diff
				lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_OK)
			elif diff < 0:
				diff_str = " (%d)" % diff
				lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_WARN)
			else:
				lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
			lbl.text = "%s: %d%s" % [VITALS_CAP_SHORT_LABELS[key], cap_val, diff_str]

	# Step 3 refresh
	for a_i: int in range(_archetype_buttons.size()):
		var is_sel: bool = _build_identity != null and _build_identity.archetype_id == MyPlayerBuildCalc.ARCHETYPE_IDS[a_i]
		BroadcastTheme.style_button_chalk(_archetype_buttons[a_i], is_sel, ui_accent, 4)
	if _step_size_btn != null:
		_step_size_btn.text = "STEP: ±%d" % _stat_step_size
		BroadcastTheme.style_button_chalk(_step_size_btn, _stat_step_size == 5, ui_accent, 4)
	if _reset_build_btn != null:
		BroadcastTheme.style_button_chalk(_reset_build_btn, false, ui_accent, 6)
	if _build_name_label != null and _build_identity != null:
		_build_name_label.text = "BUILD: %s" % _build_identity.build_name.to_upper()
	if _build_tag_label != null and _build_identity != null:
		_build_tag_label.text = "{%s / %s}" % [_build_identity.role_noun.to_upper(), _build_identity.signature_tag.to_upper()]
	if _build_ovr_pts_label != null:
		_build_ovr_pts_label.text = "OVR %d  |  PTS: %d" % [_overall_rating, remaining_pts]

	for key: String in PlayerData.RATING_KEYS:
		var val: int = _ratings[key]
		var cap: int = _rating_caps[key]
		var fl: int = _rating_floors[key]
		var bar: AttributeCapBar = _stat_bars.get(key, null)
		if bar != null:
			bar.set_values(val, cap, fl, _accent_color)
		var v_lbl: Label = _stat_value_labels.get(key, null)
		if v_lbl != null:
			v_lbl.text = "%d / %d" % [val, cap]
		var can_sub: bool = val > fl
		var can_add: bool = val < cap and remaining_pts > 0
		var m_btn: Button = _stat_minus_btns[key]
		var p_btn: Button = _stat_plus_btns[key]
		m_btn.text = "-%d" % _stat_step_size
		p_btn.text = "+%d" % _stat_step_size
		m_btn.disabled = not can_sub
		p_btn.disabled = not can_add
		BroadcastTheme.style_button_chalk(m_btn, false, ui_accent, 4)
		BroadcastTheme.style_button_chalk(p_btn, false, ui_accent, 4)

	# Step 4 refresh
	for s_i: int in range(_skin_buttons.size()):
		var sw_btn: Button = _skin_buttons[s_i]
		var is_sel_sw: bool = s_i == _skin_swatch_idx
		sw_btn.text = "[S%d]" % (s_i + 1) if is_sel_sw else "S%d" % (s_i + 1)
		BroadcastTheme.style_swatch_button(sw_btn, BodyTypeData.SKIN_SWATCHES[s_i], is_sel_sw, ui_accent)

	for h_i: int in range(_hair_buttons.size()):
		BroadcastTheme.style_button_chalk(_hair_buttons[h_i], h_i == _hair_idx, ui_accent, 4)

	if _headband_btn != null:
		_headband_btn.text = "HEADBAND: ON" if _headband_on else "HEADBAND: OFF"
		BroadcastTheme.style_button_chalk(_headband_btn, _headband_on, ui_accent, 8)
	if _socks_btn != null:
		_socks_btn.text = "MISMATCH SOCKS: ON" if _mismatched_socks_on else "MISMATCH SOCKS: OFF"
		BroadcastTheme.style_button_chalk(_socks_btn, _mismatched_socks_on, ui_accent, 8)
	for sl_i: int in range(_sleeve_buttons.size()):
		BroadcastTheme.style_button_chalk(_sleeve_buttons[sl_i], sl_i == _sleeve_mode, ui_accent, 4)
	for lg_i: int in range(_leg_gear_buttons.size()):
		BroadcastTheme.style_button_chalk(_leg_gear_buttons[lg_i], lg_i == _leg_gear_mode, ui_accent, 4)
	for sh_i: int in range(_shoe_buttons.size()):
		var sh_btn: Button = _shoe_buttons[sh_i]
		var is_sel_sh: bool = sh_i == _shoe_preset_idx
		var swatch_accent: Color = _accent_color if sh_i == 0 else SHOE_SWATCH_COLORS[sh_i]
		BroadcastTheme.style_button_chalk(sh_btn, is_sel_sh, swatch_accent, 4)


func _refresh_confirmation_card(player: PlayerData) -> void:
	if _confirm_name_label != null:
		var hand_str: String = "RIGHT" if player.handedness == PlayerData.Handedness.RIGHT else "LEFT"
		_confirm_name_label.text = "%s  \"%s\"   #%s  (%s)" % [
			player.display_name.to_upper(),
			player.nickname.to_upper(),
			player.jersey_number,
			hand_str,
		]
	if _confirm_build_label != null:
		_confirm_build_label.text = "%s   |   %d OVR" % [player.build_name.to_upper(), _overall_rating]
	if _confirm_vitals_label != null:
		var body_str: String = "SLIM" if player.body_type == PlayerData.BodyBuild.SLIM else ("HEAVY" if player.body_type == PlayerData.BodyBuild.HEAVY else "AVG")
		_confirm_vitals_label.text = "%s  ·  %s  ·  %d LB  ·  WINGSPAN %s  ·  %s  ·  %s" % [
			MyPlayerBuildCalc.get_position_name(player.position).to_upper(),
			MyPlayerBuildCalc.format_height_full(_height_in),
			player.weight_lbs,
			MyPlayerBuildCalc.format_wingspan(_height_in, player.wingspan_delta_in),
			body_str,
			String(player.hair_style_id).to_upper(),
		]
	if _confirm_tokens_label != null:
		_confirm_tokens_label.text = "NARRATIVE TOKENS   |   HANDLE: \"%s\"   ·   {ROLE_NOUN}: \"%s\"   ·   {SIGNATURE_TAG}: \"%s\"   ·   [LAST_NAME]: \"%s\"" % [
			player.nickname,
			player.get_role_noun(),
			player.get_signature_tag(),
			player.get_last_name(),
		]
	for key: String in PlayerData.RATING_KEYS:
		var bar: AttributeCapBar = _confirm_stat_bars.get(key, null)
		var lbl: Label = _confirm_stat_labels.get(key, null)
		var val: int = player.get_rating(key)
		var cap: int = player.get_rating_cap(key)
		if bar != null:
			bar.set_values(val, cap, _rating_floors.get(key, 40), _accent_color)
		if lbl != null:
			lbl.text = "%d/%d" % [val, cap]
	if _confirm_save_label != null:
		_confirm_save_label.text = (
			"LOCAL DRAFT SAVED: %s" % SAVE_DRAFT_PATH
			if _last_saved_ok
			else "LOCAL DRAFT READY IN MEMORY"
		)


# --- Control Factory Helpers ---

func _make_touch_button(
	btn_name: String,
	label_text: String,
	min_w: float,
	min_h: float,
	font_sz: int
) -> Button:
	var btn: Button = Button.new()
	btn.name = btn_name
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, maxf(min_h, BroadcastTheme.MIN_TOUCH_HEIGHT))
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_text = true
	btn.add_theme_font_size_override("font_size", font_sz)
	return btn


func _make_section_label(text: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	return lbl


func _make_row_key_label(text: String, min_w: float) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.custom_minimum_size = Vector2(min_w, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	return lbl


func _make_value_readout_panel(parent_row: HBoxContainer, min_w: float) -> Label:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_w, 44.0)
	panel.add_theme_stylebox_override("panel", BroadcastTheme.make_inset_chalk())
	parent_row.add_child(panel)

	var lbl: Label = Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	panel.add_child(lbl)
	return lbl


func _make_range_hint_label() -> Label:
	var lbl: Label = Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	return lbl


# --- Signal Handlers ---

func _on_step_tab_pressed(step_idx: int) -> void:
	set_step(step_idx)


func _on_sandbox_pressed() -> void:
	dev_sandbox_requested.emit()


func _on_flip_pressed() -> void:
	flip_view_requested.emit()


func _on_spin_pressed() -> void:
	spin_toggle_requested.emit()


func _on_stage_drag_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_stage = mb.pressed
	elif event is InputEventMouseMotion and _dragging_stage:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		orbit_drag_delta.emit(mm.relative.x * DRAG_ORBIT_SENSITIVITY)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		orbit_drag_delta.emit(sd.relative.x * DRAG_ORBIT_SENSITIVITY)


func _on_back_action() -> void:
	if _showing_confirm_card:
		_showing_confirm_card = false
		_set_step_internal(STEP_APPEARANCE, true)
		return
	if _is_line_edit_focused():
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.gui_release_focus()
		return
	if _current_step > STEP_IDENTITY:
		set_step(_current_step - 1)


func _on_next_or_lock_in_pressed() -> void:
	if _current_step < STEP_APPEARANCE:
		set_step(_current_step + 1)
	else:
		lock_in_myplayer()


func _on_confirm_edit_again_pressed() -> void:
	_showing_confirm_card = false
	_set_step_internal(STEP_IDENTITY, true)


func _on_first_name_changed(new_text: String) -> void:
	_first_name = new_text.substr(0, MAX_NAME_CHARS)
	_emit_preview_update()


func _on_last_name_changed(new_text: String) -> void:
	_last_name = new_text.substr(0, MAX_NAME_CHARS)
	_emit_preview_update()


func _on_randomize_name_pressed() -> void:
	_random_name_cursor = (_random_name_cursor + 1) % RANDOM_FIRST_NAMES.size()
	var last_idx: int = (_random_name_cursor * 3 + 2) % RANDOM_LAST_NAMES.size()
	_first_name = RANDOM_FIRST_NAMES[_random_name_cursor]
	_last_name = RANDOM_LAST_NAMES[last_idx]
	if _first_name_edit != null:
		_first_name_edit.text = _first_name
	if _last_name_edit != null:
		_last_name_edit.text = _last_name
	_emit_preview_update()
	reaction_requested.emit(&"gesture_nod")


func _on_handedness_selected(hand_idx: int) -> void:
	_handedness = PlayerData.Handedness.LEFT if hand_idx == 1 else PlayerData.Handedness.RIGHT
	_refresh_all_ui()
	_emit_preview_update()


func _on_jersey_stepped(delta: int) -> void:
	_jersey_index = posmod(_jersey_index + delta, 101)
	_refresh_all_ui()
	_emit_preview_update()


func _on_quick_jersey_pressed(jersey_str: String) -> void:
	_jersey_index = _jersey_string_to_index(jersey_str)
	_refresh_all_ui()
	_emit_preview_update()


func _on_position_selected(pos_idx: int) -> void:
	var new_pos: PlayerData.Position = clampi(pos_idx, 0, 4) as PlayerData.Position
	_position = new_pos
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(new_pos)
	if _height_in < h_bounds.x or _height_in > h_bounds.y:
		_height_in = MyPlayerBuildCalc.get_default_height_in(new_pos)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(new_pos, _height_in)
	_weight_lbs = clampi(_weight_lbs, w_bounds.x, w_bounds.y)
	_recompute_caps_and_clamp()
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"gesture_nod")


func _on_height_stepped(delta_in: int) -> void:
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(_position)
	_height_in = clampi(_height_in + delta_in, h_bounds.x, h_bounds.y)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(_position, _height_in)
	_weight_lbs = clampi(_weight_lbs, w_bounds.x, w_bounds.y)
	_recompute_caps_and_clamp()
	_refresh_all_ui()
	_emit_preview_update()


func _on_weight_stepped(delta_lbs: int) -> void:
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(_position, _height_in)
	_weight_lbs = clampi(_weight_lbs + delta_lbs, w_bounds.x, w_bounds.y)
	_recompute_caps_and_clamp()
	_refresh_all_ui()
	_emit_preview_update()


func _on_wingspan_stepped(delta_in: int) -> void:
	_wingspan_delta_in = clampi(
		_wingspan_delta_in + delta_in,
		PlayerData.MIN_WINGSPAN_DELTA_IN,
		PlayerData.MAX_WINGSPAN_DELTA_IN
	)
	_recompute_caps_and_clamp()
	_refresh_all_ui()
	_emit_preview_update()


func _on_body_type_selected(body_idx: int) -> void:
	_body_type = clampi(body_idx, 0, 2) as PlayerData.BodyBuild
	_refresh_all_ui()
	_emit_preview_update()


func _on_archetype_pressed(archetype_id: StringName) -> void:
	select_archetype(archetype_id)


func _on_reset_build_pressed() -> void:
	_ratings = MyPlayerBuildCalc.create_baseline_ratings(_rating_floors)
	_recompute_identity_and_ovr()
	_refresh_all_ui()
	_emit_preview_update()


func _on_stat_step_size_toggled() -> void:
	_stat_step_size = 5 if _stat_step_size == 1 else 1
	_refresh_all_ui()


func _on_stat_stepper_pressed(stat_key: String, dir_sign: int) -> void:
	adjust_stat(stat_key, dir_sign * _stat_step_size)


func _on_skin_selected(skin_idx: int) -> void:
	_skin_swatch_idx = clampi(skin_idx, PlayerData.MIN_SKIN_SWATCH_IDX, PlayerData.MAX_SKIN_SWATCH_IDX)
	_refresh_all_ui()
	_emit_preview_update()


func _on_hair_selected(hair_idx: int) -> void:
	_hair_idx = clampi(hair_idx, 0, PlayerData.VALID_HAIR_STYLES.size() - 1)
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"gesture_nod")


func _on_headband_toggled() -> void:
	_headband_on = not _headband_on
	_refresh_all_ui()
	_emit_preview_update()


func _on_socks_toggled() -> void:
	_mismatched_socks_on = not _mismatched_socks_on
	_refresh_all_ui()
	_emit_preview_update()


func _on_sleeve_selected(mode_idx: int) -> void:
	_sleeve_mode = clampi(mode_idx, 0, SLEEVE_LABELS.size() - 1)
	_refresh_all_ui()
	_emit_preview_update()


func _on_leg_gear_selected(mode_idx: int) -> void:
	_leg_gear_mode = clampi(mode_idx, 0, LEG_GEAR_LABELS.size() - 1)
	_refresh_all_ui()
	_emit_preview_update()


func _on_shoe_selected(shoe_idx: int) -> void:
	_shoe_preset_idx = clampi(shoe_idx, 0, SHOE_LABELS.size() - 1)
	_refresh_all_ui()
	_emit_preview_update()
