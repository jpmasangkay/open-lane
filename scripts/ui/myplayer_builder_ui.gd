class_name MyPlayerBuilderUi
extends Control
## 4-Step NBA 2K / BallSZN Sports-Broadcast MyPLAYER Builder UI (1280x720 landscape native CanvasLayer).
## Left ~43%: unobstructed live 3D rotating MyPLAYER stage + build pill + touch/RS orbit & Y flip.
## Right ~55%: crisp chalk-white / broadcast-ink 4-step builder card with >=44px touch targets,
## single-pass BroadcastButtonLayer batching (<=125 live GPU draw calls across all 4 steps),
## 8 position-aware archetypes per position group, 55+ dynamic Build Names, "Shades Of" comps,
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
const DEFAULT_LAST_NAME: String = "Carter"
const MAX_NAME_CHARS: int = 14
const RIGHT_STICK_DEADZONE: float = 0.18
const RIGHT_STICK_ORBIT_SPEED: float = 2.6
const DRAG_ORBIT_SENSITIVITY: float = 0.012
const TEMPLATE_SLOT_COUNT: int = 8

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
	"Pick a position template or fine-tune all 8 ratings inside your caps.",
	"Customize skin tone, 12 procedural hair styles, sleeves, leg gear & kicks.",
]

const QUICK_JERSEY_NUMBERS: PackedStringArray = ["00", "0", "1", "3", "7", "11", "23", "34"]

const RANDOM_FIRST_NAMES: PackedStringArray = [
	"Jordan", "Marcus", "Devon", "Isaiah", "Miles", "Caleb", "Xavier", "Noah", "Eli", "Cam",
]
# Grounded everyday surnames strictly audited against Narrative Bible Cast Directory (NPC_01-NPC_40)
const RANDOM_LAST_NAMES: PackedStringArray = [
	"Carter", "Hayes", "Walker", "Cole", "Reed", "Porter", "Cross", "Miller", "Foster", "Bennett", "Ellis", "Price",
]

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
var _showing_unspent_warning: bool = false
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
var _selected_archetype: StringName = MyPlayerBuildCalc.TMPL_GUARD_SHOT_CREATOR
var _active_templates: Array[MyPlayerBuildCalc.ArchetypeTemplate] = []
var _build_identity: MyPlayerBuildCalc.BuildIdentity = null
var _shades_of: PackedStringArray = PackedStringArray()
var _overall_rating: int = 72

var _skin_swatch_idx: int = 6 # S7
var _hair_idx: int = 0 # short_fade
var _headband_on: bool = false
var _sleeve_mode: int = 0 # 0=None, 1=Left, 2=Right, 3=Both
var _leg_gear_mode: int = 0 # 0=None, 1=Knee Pads, 2=Calf Sleeves
var _mismatched_socks_on: bool = false
var _shoe_preset_idx: int = 0
var _stat_step_size: int = 1

var _last_saved_ok: bool = false

# Single-pass untextured 2D batcher covering all panels, rules, buttons, swatches & stat bars
var _ui_layer: BroadcastButtonLayer = null

# Header & Stage references
var _header_host: MarginContainer = null
var _step_buttons: Array[Button] = []
var _sandbox_btn: Button = null

var _stage_drag_area: Control = null
var _hero_pill_host: MarginContainer = null
var _hero_build_label: Label = null
var _hero_vitals_label: Label = null
var _hero_ovr_host: MarginContainer = null
var _hero_ovr_label: Label = null
var _flip_btn: Button = null
var _spin_btn: Button = null
var _orbit_pill_host: MarginContainer = null

# Right Card shell references
var _right_card: MarginContainer = null
var _top_rule: Control = null
var _bot_rule: Control = null
var _step_heading_label: Label = null
var _step_subtitle_label: Label = null
var _step3_title_tools: HBoxContainer = null
var _step_size_btn: Button = null
var _reset_build_btn: Button = null
var _step_badge_label: Label = null

var _step_containers: Array[Control] = []
var _confirm_container: Control = null

var _unspent_warning_host: MarginContainer = null
var _unspent_warning_label: Label = null
var _auto_spend_btn: Button = null
var _goto_step3_btn: Button = null

var _footer_bar: Control = null
var _back_btn: Button = null
var _footer_hint_label: Label = null
var _next_btn: Button = null

# Step 1 controls
var _step1_nick_card: MarginContainer = null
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
var _prelude_card: MarginContainer = null
var _prelude_handle_val: Label = null
var _prelude_jersey_val: Label = null
var _prelude_player_val: Label = null
var _prelude_build_val: Label = null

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
var _cap_preview_grid: CapPreviewGrid = null

# Step 3 controls
var _archetype_buttons: Array[Button] = []
var _build_summary_host: MarginContainer = null
var _build_name_label: Label = null
var _build_tag_label: Label = null
var _build_ovr_pts_label: Label = null
var _shades_of_label: Label = null
var _stat_bar_slots: Dictionary[String, Control] = {}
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
var _confirm_header_host: MarginContainer = null
var _confirm_name_label: Label = null
var _confirm_build_label: Label = null
var _confirm_vitals_label: Label = null
var _confirm_shades_label: Label = null
var _confirm_tokens_host: MarginContainer = null
var _confirm_tokens_label: Label = null
var _confirm_gear_host: MarginContainer = null
var _confirm_gear_label: Label = null
var _confirm_save_label: Label = null
var _confirm_stat_bar_slots: Dictionary[String, Control] = {}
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
	_sync_position_templates()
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
		if _ui_layer != null:
			_ui_layer.update_button_state(_flip_btn, _facing_back)
	if _spin_btn != null:
		_spin_btn.text = "SPIN: ON" if _spin_enabled else "SPIN: OFF"
		if _ui_layer != null:
			_ui_layer.update_button_state(_spin_btn, _spin_enabled)


func set_step(step_idx: int) -> void:
	_set_step_internal(clampi(step_idx, 0, STEP_COUNT - 1), true)


func get_current_step() -> int:
	return _current_step


func is_showing_confirmation() -> bool:
	return _showing_confirm_card


func is_unspent_warning_visible() -> bool:
	return _showing_unspent_warning


func get_points_remaining() -> int:
	return MyPlayerBuildCalc.compute_points_remaining(
		_ratings,
		_rating_floors,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)


func get_active_template_labels() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for t: MyPlayerBuildCalc.ArchetypeTemplate in _active_templates:
		out.append(t.label)
	return out


func get_active_template_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for t: MyPlayerBuildCalc.ArchetypeTemplate in _active_templates:
		out.append(t.id)
	return out


func get_shades_of_comps() -> PackedStringArray:
	return _shades_of.duplicate()


func randomize_name() -> String:
	_on_randomize_name_pressed()
	return "%s %s" % [_first_name, _last_name]


func reset_build_to_floors() -> void:
	_on_reset_build_pressed()


func auto_spend_remaining_points() -> int:
	_ratings = MyPlayerBuildCalc.auto_spend_remaining(
		_ratings,
		_rating_floors,
		_rating_caps,
		MyPlayerBuildCalc.STARTING_POINT_POOL,
		_selected_archetype
	)
	_showing_unspent_warning = false
	_recompute_identity_and_ovr()
	_update_step_visibility()
	_refresh_all_ui()
	_rewire_active_step_bridges()
	_emit_preview_update()
	if _next_btn != null and _next_btn.is_visible_in_tree():
		_next_btn.grab_focus()
	return get_points_remaining()


func focus_default_control() -> void:
	if not _ui_built:
		return
	if _showing_confirm_card:
		if _confirm_edit_btn != null:
			_confirm_edit_btn.grab_focus()
		return
	if _current_step == STEP_BUILD and not _archetype_buttons.is_empty():
		_archetype_buttons[0].grab_focus()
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
	var prev_group: MyPlayerBuildCalc.PositionGroup = MyPlayerBuildCalc.get_position_group(_position)
	_position = pos
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(pos)
	_height_in = clampi(height_in, h_bounds.x, h_bounds.y)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(pos, _height_in)
	_weight_lbs = clampi(weight_lbs, w_bounds.x, w_bounds.y)
	_wingspan_delta_in = clampi(wingspan_delta_in, PlayerData.MIN_WINGSPAN_DELTA_IN, PlayerData.MAX_WINGSPAN_DELTA_IN)
	_body_type = body_type

	var new_group: MyPlayerBuildCalc.PositionGroup = MyPlayerBuildCalc.get_position_group(pos)
	if new_group != prev_group:
		_sync_position_templates()
		if not _selected_archetype.is_empty():
			_selected_archetype = MyPlayerBuildCalc.get_default_template_id(pos)
			_rating_caps = MyPlayerBuildCalc.compute_rating_caps(_position, _height_in, _weight_lbs, _wingspan_delta_in)
			_rating_floors = MyPlayerBuildCalc.compute_starting_floors(_rating_caps)
			_ratings = MyPlayerBuildCalc.apply_archetype_template(
				_selected_archetype,
				_rating_floors,
				_rating_caps,
				MyPlayerBuildCalc.STARTING_POINT_POOL
			)
			_recompute_identity_and_ovr()
		else:
			_recompute_caps_and_clamp()
	else:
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
	_showing_unspent_warning = false
	_recompute_identity_and_ovr()
	_update_step_visibility()
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"gesture_nod")


func adjust_stat(stat_key: String, delta: int) -> void:
	_selected_archetype = &""
	_ratings = MyPlayerBuildCalc.adjust_rating(
		_ratings,
		stat_key,
		delta,
		_rating_floors,
		_rating_caps,
		MyPlayerBuildCalc.STARTING_POINT_POOL
	)
	if get_points_remaining() == 0:
		_showing_unspent_warning = false
	_recompute_identity_and_ovr()
	_update_step_visibility()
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
	var rem_pts: int = get_points_remaining()
	if rem_pts > 0:
		_showing_unspent_warning = true
		_update_step_visibility()
		_refresh_all_ui()
		_rewire_active_step_bridges()
		if _auto_spend_btn != null:
			_auto_spend_btn.grab_focus()
		return null

	_showing_unspent_warning = false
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
	if _auto_spend_btn == null or _goto_step3_btn == null:
		return false
	if _auto_spend_btn.custom_minimum_size.y < BroadcastTheme.MIN_TOUCH_HEIGHT or _goto_step3_btn.custom_minimum_size.y < BroadcastTheme.MIN_TOUCH_HEIGHT:
		return false
	return true


func _init_default_build() -> void:
	_position = PlayerData.Position.PG
	_height_in = MyPlayerBuildCalc.get_default_height_in(_position)
	_weight_lbs = MyPlayerBuildCalc.get_default_weight_lbs(_position, _height_in)
	_wingspan_delta_in = 0
	_body_type = PlayerData.BodyBuild.AVG
	_selected_archetype = MyPlayerBuildCalc.get_default_template_id(_position)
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
	_build_identity = MyPlayerBuildCalc.generate_build_identity(
		_position,
		_ratings,
		_rating_caps,
		_height_in,
		_wingspan_delta_in
	)
	_overall_rating = MyPlayerBuildCalc.compute_overall(_ratings, _position)
	_shades_of = MyPlayerBuildCalc.compute_shades_of(
		_position,
		_height_in,
		_wingspan_delta_in,
		_ratings,
		2
	)


func _sync_position_templates() -> void:
	_active_templates = MyPlayerBuildCalc.get_templates_for_position(_position)
	for i: int in range(mini(_archetype_buttons.size(), _active_templates.size())):
		_archetype_buttons[i].text = _active_templates[i].label.to_upper()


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


func _queue_layer_redraw() -> void:
	if _ui_layer != null:
		_ui_layer.queue_redraw()
		_ui_layer.call_deferred("queue_redraw")


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = BroadcastTheme.build_theme(_accent_color)

	# Single full-screen untextured batcher behind all controls — eliminates ~50-70 per-button draw calls!
	_ui_layer = BroadcastButtonLayer.new()
	_ui_layer.name = "BroadcastBatchLayer"
	add_child(_ui_layer)

	_build_top_header()
	_build_left_stage_overlay()
	_build_right_builder_card()
	_apply_broadcast_styles()


func _build_top_header() -> void:
	_header_host = _make_padded_box("BroadcastHeaderBar", 12, 12, 6, 2)
	_header_host.anchor_left = 0.0
	_header_host.anchor_right = 1.0
	_header_host.anchor_top = 0.0
	_header_host.anchor_bottom = 0.0
	_header_host.offset_top = 0.0
	_header_host.offset_bottom = 52.0
	_header_host.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_header_host)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.name = "HeaderRow"
	hbox.add_theme_constant_override("separation", 8)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_host.add_child(hbox)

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
		_ui_layer.register_button(sbtn, BroadcastButtonLayer.Kind.DARK_TAB, i == 0)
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
	_ui_layer.register_button(_sandbox_btn, BroadcastButtonLayer.Kind.DARK_TAB, false)


func _build_left_stage_overlay() -> void:
	# Transparent drag surface covering the open left ~43% 3D viewport area
	_stage_drag_area = Control.new()
	_stage_drag_area.name = "StageDragArea"
	_stage_drag_area.anchor_left = 0.0
	_stage_drag_area.anchor_right = 0.435
	_stage_drag_area.anchor_top = 0.0
	_stage_drag_area.anchor_bottom = 1.0
	_stage_drag_area.offset_top = 52.0
	_stage_drag_area.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage_drag_area.gui_input.connect(_on_stage_drag_gui_input)
	add_child(_stage_drag_area)

	# Top-left live generated Build Name / Vitals / OVR broadcast pill
	_hero_pill_host = _make_padded_box("HeroBuildPill", 16, 10, 8, 8)
	_hero_pill_host.anchor_left = 0.0
	_hero_pill_host.anchor_right = 1.0
	_hero_pill_host.anchor_top = 0.0
	_hero_pill_host.anchor_bottom = 0.0
	_hero_pill_host.offset_left = 14.0
	_hero_pill_host.offset_right = -14.0
	_hero_pill_host.offset_top = 10.0
	_hero_pill_host.offset_bottom = 78.0
	_hero_pill_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_drag_area.add_child(_hero_pill_host)

	var pill_row: HBoxContainer = HBoxContainer.new()
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_theme_constant_override("separation", 10)
	_hero_pill_host.add_child(pill_row)

	var pill_text_col: VBoxContainer = VBoxContainer.new()
	pill_text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill_text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_text_col.add_theme_constant_override("separation", 2)
	pill_row.add_child(pill_text_col)

	_hero_build_label = Label.new()
	_hero_build_label.name = "HeroBuildNameLabel"
	_hero_build_label.text = "SHOT CREATOR"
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

	_hero_ovr_host = _make_padded_box("HeroOvrBadge", 6, 6, 4, 4)
	_hero_ovr_host.custom_minimum_size = Vector2(68.0, 48.0)
	_hero_ovr_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(_hero_ovr_host)

	_hero_ovr_label = Label.new()
	_hero_ovr_label.name = "HeroOvrLabel"
	_hero_ovr_label.text = "72\nOVR"
	_hero_ovr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_ovr_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hero_ovr_label.add_theme_font_size_override("font_size", 13)
	_hero_ovr_host.add_child(_hero_ovr_label)

	# Bottom-left 3D stage orbit / front-back flip controls (above PerfDebugHud strip)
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
	_ui_layer.register_button(_flip_btn, BroadcastButtonLayer.Kind.DARK_TAB, false)

	_spin_btn = _make_touch_button("SpinToggleBtn", "SPIN: OFF", 96.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_spin_btn.focus_mode = Control.FOCUS_NONE
	_spin_btn.pressed.connect(_on_spin_pressed)
	cam_row.add_child(_spin_btn)
	_ui_layer.register_button(_spin_btn, BroadcastButtonLayer.Kind.DARK_TAB, false)

	_orbit_pill_host = _make_padded_box("OrbitHintPill", 10, 10, 4, 4)
	_orbit_pill_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam_row.add_child(_orbit_pill_host)
	_ui_layer.register_panel(_orbit_pill_host, Color(0.075, 0.09, 0.125, 0.80), BroadcastTheme.COLOR_BORDER_INK, 1.0)

	var orbit_lbl: Label = Label.new()
	orbit_lbl.text = "DRAG / RS TO ORBIT"
	orbit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	orbit_lbl.add_theme_font_size_override("font_size", 11)
	orbit_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_orbit_pill_host.add_child(orbit_lbl)


func _build_right_builder_card() -> void:
	_right_card = _make_padded_box("BuilderCardPanel", 14, 14, 12, 8)
	_right_card.anchor_left = 0.44
	_right_card.anchor_right = 1.0
	_right_card.anchor_top = 0.0
	_right_card.anchor_bottom = 1.0
	_right_card.offset_left = 0.0
	_right_card.offset_right = -14.0
	_right_card.offset_top = 56.0
	_right_card.offset_bottom = -6.0
	_right_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_right_card)

	# Register outer chalk card FIRST so inner panels/buttons paint cleanly on top
	_ui_layer.register_panel(
		_right_card,
		BroadcastTheme.COLOR_CHALK,
		BroadcastTheme.COLOR_BORDER_INK,
		2.0,
		0.0,
		Color.TRANSPARENT,
		5.0,
		_accent_color
	)

	var body_vbox: VBoxContainer = VBoxContainer.new()
	body_vbox.name = "CardBodyVBox"
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 5)
	_right_card.add_child(body_vbox)

	# Step Title Strip (holds STEP: +/-1 & RESET on right when Step 3 is active)
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.name = "StepTitleRow"
	title_row.add_theme_constant_override("separation", 8)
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
	_step_subtitle_label.add_theme_font_size_override("font_size", 12)
	_step_subtitle_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	title_col.add_child(_step_subtitle_label)

	_step3_title_tools = HBoxContainer.new()
	_step3_title_tools.name = "Step3TitleTools"
	_step3_title_tools.add_theme_constant_override("separation", 5)
	_step3_title_tools.visible = false
	title_row.add_child(_step3_title_tools)

	_step_size_btn = _make_touch_button("StepSizeToggleBtn", "STEP: ±1", 76.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_step_size_btn.pressed.connect(_on_stat_step_size_toggled)
	_step3_title_tools.add_child(_step_size_btn)
	_ui_layer.register_button(_step_size_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_reset_build_btn = _make_touch_button("ResetBuildBtn", "RESET", 62.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_reset_build_btn.pressed.connect(_on_reset_build_pressed)
	_step3_title_tools.add_child(_reset_build_btn)
	_ui_layer.register_button(_reset_build_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_step_badge_label = Label.new()
	_step_badge_label.name = "StepRightBadge"
	_step_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_step_badge_label.add_theme_font_size_override("font_size", 13)
	_step_badge_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	title_row.add_child(_step_badge_label)

	_top_rule = Control.new()
	_top_rule.custom_minimum_size = Vector2(0.0, 2.0)
	_top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(_top_rule)
	_ui_layer.register_panel(_top_rule, BroadcastTheme.COLOR_INK, Color.TRANSPARENT, 0.0)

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

	# Inline Unspent Build Points Lock-In Warning Banner (hidden unless player tries to lock in with PTS LEFT > 0)
	_unspent_warning_host = _make_padded_box("UnspentPointsWarningBanner", 12, 8, 5, 5)
	_unspent_warning_host.visible = false
	body_vbox.add_child(_unspent_warning_host)
	_ui_layer.register_panel(
		_unspent_warning_host,
		Color("#2A1318"),
		Color("#8E2A36"),
		1.0,
		5.0,
		Color("#E5484D")
	)

	var warn_row: HBoxContainer = HBoxContainer.new()
	warn_row.add_theme_constant_override("separation", 8)
	_unspent_warning_host.add_child(warn_row)

	_unspent_warning_label = Label.new()
	_unspent_warning_label.name = "UnspentWarningLabel"
	_unspent_warning_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unspent_warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unspent_warning_label.add_theme_font_size_override("font_size", 11)
	_unspent_warning_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_unspent_warning_label.clip_text = true
	warn_row.add_child(_unspent_warning_label)

	_auto_spend_btn = _make_touch_button("AutoSpendBtn", "AUTO-SPEND REMAINING", 168.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_auto_spend_btn.pressed.connect(_on_auto_spend_pressed)
	warn_row.add_child(_auto_spend_btn)
	_ui_layer.register_button(_auto_spend_btn, BroadcastButtonLayer.Kind.CTA, false)

	_goto_step3_btn = _make_touch_button("GotoStep3Btn", "GO TO STEP 3", 110.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_goto_step3_btn.pressed.connect(_on_goto_step3_pressed)
	warn_row.add_child(_goto_step3_btn)
	_ui_layer.register_button(_goto_step3_btn, BroadcastButtonLayer.Kind.DARK_TAB, false)

	# Bottom Navigation Footer
	_bot_rule = Control.new()
	_bot_rule.custom_minimum_size = Vector2(0.0, 2.0)
	_bot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(_bot_rule)
	_ui_layer.register_panel(_bot_rule, BroadcastTheme.COLOR_INK, Color.TRANSPARENT, 0.0)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.name = "BuilderFooter"
	footer.add_theme_constant_override("separation", 10)
	body_vbox.add_child(footer)
	_footer_bar = footer

	_back_btn = _make_touch_button("BackStepBtn", "BACK [B]", 124.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 13)
	_back_btn.pressed.connect(_on_back_action)
	footer.add_child(_back_btn)
	_ui_layer.register_button(_back_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_footer_hint_label = Label.new()
	_footer_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_hint_label.add_theme_font_size_override("font_size", 11)
	_footer_hint_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	footer.add_child(_footer_hint_label)

	_next_btn = _make_touch_button("NextStepBtn", "NEXT STEP  >", 192.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_next_btn.pressed.connect(_on_next_or_lock_in_pressed)
	footer.add_child(_next_btn)
	_ui_layer.register_button(_next_btn, BroadcastButtonLayer.Kind.CTA, false)


func _build_step1_identity(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step1Identity"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 12)
	parent.add_child(vbox)

	# Narrative Bible Callout Badge (read-only)
	_step1_nick_card = _make_padded_box("NicknameCalloutBadge", 14, 12, 8, 8)
	vbox.add_child(_step1_nick_card)

	var bible_col: VBoxContainer = VBoxContainer.new()
	bible_col.add_theme_constant_override("separation", 2)
	_step1_nick_card.add_child(bible_col)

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
	_ui_layer.register_button(_randomize_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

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
		_ui_layer.register_button(hbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, h_idx == 0)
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
	_ui_layer.register_button(_jersey_minus10_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_jersey_minus1_btn = _make_touch_button("JerseyMinus1", "-1", 64.0, 46.0, 13)
	_jersey_minus1_btn.pressed.connect(_on_jersey_stepped.bind(-1))
	j_step_row.add_child(_jersey_minus1_btn)
	_ui_layer.register_button(_jersey_minus1_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	var j_val_host: MarginContainer = _make_padded_box("JerseyValueHost", 8, 8, 4, 4)
	j_val_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	j_step_row.add_child(j_val_host)
	_ui_layer.register_panel(j_val_host, BroadcastTheme.COLOR_CHALK_DISABLED, BroadcastTheme.COLOR_CHALK_BORDER, 1.0)

	_jersey_value_label = Label.new()
	_jersey_value_label.name = "JerseyValueLabel"
	_jersey_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jersey_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_jersey_value_label.add_theme_font_size_override("font_size", 20)
	_jersey_value_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	j_val_host.add_child(_jersey_value_label)

	_jersey_plus1_btn = _make_touch_button("JerseyPlus1", "+1", 64.0, 46.0, 13)
	_jersey_plus1_btn.pressed.connect(_on_jersey_stepped.bind(1))
	j_step_row.add_child(_jersey_plus1_btn)
	_ui_layer.register_button(_jersey_plus1_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_jersey_plus10_btn = _make_touch_button("JerseyPlus10", "+10", 64.0, 46.0, 13)
	_jersey_plus10_btn.pressed.connect(_on_jersey_stepped.bind(10))
	j_step_row.add_child(_jersey_plus10_btn)
	_ui_layer.register_button(_jersey_plus10_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	var quick_row: HBoxContainer = HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 6)
	jersey_sec.add_child(quick_row)

	_quick_jersey_buttons.clear()
	for q_str: String in QUICK_JERSEY_NUMBERS:
		var qbtn: Button = _make_touch_button("QuickJersey_%s" % q_str, "#%s" % q_str, 56.0, 44.0, 12)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.pressed.connect(_on_quick_jersey_pressed.bind(q_str))
		quick_row.add_child(qbtn)
		_ui_layer.register_button(qbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
		_quick_jersey_buttons.append(qbtn)

	# Dayton Prelude Card (structured 2x2 broadcast scouting card filling lower Step 1 cleanly)
	_prelude_card = _make_padded_box("DaytonPreludeCard", 16, 14, 12, 12)
	_prelude_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_prelude_card)

	var prelude_col: VBoxContainer = VBoxContainer.new()
	prelude_col.add_theme_constant_override("separation", 10)
	prelude_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_prelude_card.add_child(prelude_col)

	var pre_kicker: Label = Label.new()
	pre_kicker.text = "DAYTON PRELUDE CARD   ·   ACT I — SALEM AVE DRIVEWAY"
	pre_kicker.add_theme_font_size_override("font_size", 11)
	pre_kicker.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	prelude_col.add_child(pre_kicker)

	var pre_rule: Control = Control.new()
	pre_rule.custom_minimum_size = Vector2(0.0, 1.0)
	pre_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prelude_col.add_child(pre_rule)
	_ui_layer.register_panel(pre_rule, BroadcastTheme.COLOR_CHALK_BORDER, Color.TRANSPARENT, 0.0)

	var pre_grid: GridContainer = GridContainer.new()
	pre_grid.columns = 2
	pre_grid.add_theme_constant_override("h_separation", 20)
	pre_grid.add_theme_constant_override("v_separation", 10)
	prelude_col.add_child(pre_grid)

	_prelude_handle_val = _make_prelude_fact_cell(pre_grid, "IN-STORY HANDLE & HOMETOWN")
	_prelude_jersey_val = _make_prelude_fact_cell(pre_grid, "LIVE 5x7 JERSEY BACK")
	_prelude_player_val = _make_prelude_fact_cell(pre_grid, "PLAYER & SHOOTING HAND")
	_prelude_build_val = _make_prelude_fact_cell(pre_grid, "PROJECTED STARTING PROFILE")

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
	vbox.add_theme_constant_override("separation", 8)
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
		var pbtn: Button = _make_touch_button("PosBtn_%s" % MyPlayerBuildCalc.POSITION_CODES[p_i], MyPlayerBuildCalc.POSITION_CODES[p_i], 70.0, 44.0, 14)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_position_selected.bind(p_i))
		pos_row.add_child(pbtn)
		_ui_layer.register_button(pbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, p_i == 0)
		_pos_buttons.append(pbtn)

	# Height Stepper Row
	var h_row: HBoxContainer = HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 8)
	vbox.add_child(h_row)
	h_row.add_child(_make_row_key_label("HEIGHT", 94.0))
	_height_minus_btn = _make_touch_button("HeightMinusBtn", "-1\"", 64.0, 44.0, 13)
	_height_minus_btn.pressed.connect(_on_height_stepped.bind(-1))
	h_row.add_child(_height_minus_btn)
	_ui_layer.register_button(_height_minus_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_height_value_label = _make_value_readout_box(h_row, "HeightValHost", 164.0)
	_height_plus_btn = _make_touch_button("HeightPlusBtn", "+1\"", 64.0, 44.0, 13)
	_height_plus_btn.pressed.connect(_on_height_stepped.bind(1))
	h_row.add_child(_height_plus_btn)
	_ui_layer.register_button(_height_plus_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_height_range_label = _make_range_hint_label()
	h_row.add_child(_height_range_label)

	# Weight Stepper Row
	var w_row: HBoxContainer = HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 6)
	vbox.add_child(w_row)
	w_row.add_child(_make_row_key_label("WEIGHT", 94.0))
	_weight_minus5_btn = _make_touch_button("WeightMinus5Btn", "-5", 50.0, 44.0, 12)
	_weight_minus5_btn.pressed.connect(_on_weight_stepped.bind(-5))
	w_row.add_child(_weight_minus5_btn)
	_ui_layer.register_button(_weight_minus5_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_weight_minus1_btn = _make_touch_button("WeightMinus1Btn", "-1", 50.0, 44.0, 12)
	_weight_minus1_btn.pressed.connect(_on_weight_stepped.bind(-1))
	w_row.add_child(_weight_minus1_btn)
	_ui_layer.register_button(_weight_minus1_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_weight_value_label = _make_value_readout_box(w_row, "WeightValHost", 110.0)
	_weight_plus1_btn = _make_touch_button("WeightPlus1Btn", "+1", 50.0, 44.0, 12)
	_weight_plus1_btn.pressed.connect(_on_weight_stepped.bind(1))
	w_row.add_child(_weight_plus1_btn)
	_ui_layer.register_button(_weight_plus1_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_weight_plus5_btn = _make_touch_button("WeightPlus5Btn", "+5", 50.0, 44.0, 12)
	_weight_plus5_btn.pressed.connect(_on_weight_stepped.bind(5))
	w_row.add_child(_weight_plus5_btn)
	_ui_layer.register_button(_weight_plus5_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_weight_range_label = _make_range_hint_label()
	w_row.add_child(_weight_range_label)

	# Wingspan Stepper Row
	var ws_row: HBoxContainer = HBoxContainer.new()
	ws_row.add_theme_constant_override("separation", 8)
	vbox.add_child(ws_row)
	ws_row.add_child(_make_row_key_label("WINGSPAN", 94.0))
	_wingspan_minus_btn = _make_touch_button("WingspanMinusBtn", "-1\"", 64.0, 44.0, 13)
	_wingspan_minus_btn.pressed.connect(_on_wingspan_stepped.bind(-1))
	ws_row.add_child(_wingspan_minus_btn)
	_ui_layer.register_button(_wingspan_minus_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	_wingspan_value_label = _make_value_readout_box(ws_row, "WingspanValHost", 164.0)
	_wingspan_plus_btn = _make_touch_button("WingspanPlusBtn", "+1\"", 64.0, 44.0, 13)
	_wingspan_plus_btn.pressed.connect(_on_wingspan_stepped.bind(1))
	ws_row.add_child(_wingspan_plus_btn)
	_ui_layer.register_button(_wingspan_plus_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
	var ws_hint: Label = _make_range_hint_label()
	ws_hint.text = "-6\" to +6\" vs height"
	ws_row.add_child(ws_hint)

	# Body Type Row
	var bt_row: HBoxContainer = HBoxContainer.new()
	bt_row.add_theme_constant_override("separation", 8)
	vbox.add_child(bt_row)
	bt_row.add_child(_make_row_key_label("BODY TYPE", 94.0))

	_body_buttons.clear()
	var body_labels: PackedStringArray = ["SLIM", "AVG", "HEAVY"]
	for b_i: int in range(3):
		var bbtn: Button = _make_touch_button("BodyBtn_%s" % body_labels[b_i], body_labels[b_i], 96.0, 44.0, 13)
		bbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bbtn.pressed.connect(_on_body_type_selected.bind(b_i))
		bt_row.add_child(bbtn)
		_ui_layer.register_button(bbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, b_i == 1)
		_body_buttons.append(bbtn)

	# Single-pass custom _draw() 2-column visual CapPreviewGrid (2 draw calls total, zero dead space!)
	_cap_preview_grid = CapPreviewGrid.new()
	_cap_preview_grid.name = "CapPreviewGrid"
	_cap_preview_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cap_preview_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_cap_preview_grid)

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
	vbox.add_theme_constant_override("separation", 4)
	parent.add_child(vbox)

	# 2 compact rows of 4 Position-Aware Archetype Templates (8 per position group)
	var arch_row1: HBoxContainer = HBoxContainer.new()
	arch_row1.name = "ArchRow1"
	arch_row1.add_theme_constant_override("separation", 4)
	vbox.add_child(arch_row1)

	var arch_row2: HBoxContainer = HBoxContainer.new()
	arch_row2.name = "ArchRow2"
	arch_row2.add_theme_constant_override("separation", 4)
	vbox.add_child(arch_row2)

	_archetype_buttons.clear()
	var arch_focus_r1: Array = []
	var arch_focus_r2: Array = []
	for a_i: int in range(TEMPLATE_SLOT_COUNT):
		var abtn: Button = _make_touch_button("ArchSlot_%d" % a_i, "TEMPLATE %d" % (a_i + 1), 88.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		abtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		abtn.pressed.connect(_on_template_slot_pressed.bind(a_i))
		if a_i < 4:
			arch_row1.add_child(abtn)
			arch_focus_r1.append(abtn)
		else:
			arch_row2.add_child(abtn)
			arch_focus_r2.append(abtn)
		_ui_layer.register_button(abtn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)
		_archetype_buttons.append(abtn)

	# Dark Broadcast Build Summary + SHADES OF Banner (clean player-facing text, ZERO raw {} braces)
	_build_summary_host = _make_padded_box("BuildSummaryBar", 12, 10, 5, 5)
	vbox.add_child(_build_summary_host)

	var sum_vbox: VBoxContainer = VBoxContainer.new()
	sum_vbox.add_theme_constant_override("separation", 2)
	_build_summary_host.add_child(sum_vbox)

	var sum_top_row: HBoxContainer = HBoxContainer.new()
	sum_top_row.add_theme_constant_override("separation", 12)
	sum_vbox.add_child(sum_top_row)

	_build_name_label = Label.new()
	_build_name_label.name = "BuildNameLabel"
	_build_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_name_label.add_theme_font_size_override("font_size", 13)
	_build_name_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_build_name_label.clip_text = true
	sum_top_row.add_child(_build_name_label)

	_build_tag_label = Label.new()
	_build_tag_label.name = "BuildTagLabel"
	_build_tag_label.add_theme_font_size_override("font_size", 11)
	_build_tag_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	sum_top_row.add_child(_build_tag_label)

	_build_ovr_pts_label = Label.new()
	_build_ovr_pts_label.name = "BuildOvrPtsLabel"
	_build_ovr_pts_label.add_theme_font_size_override("font_size", 13)
	_build_ovr_pts_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	sum_top_row.add_child(_build_ovr_pts_label)

	_shades_of_label = Label.new()
	_shades_of_label.name = "ShadesOfLabel"
	_shades_of_label.add_theme_font_size_override("font_size", 11)
	_shades_of_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_LIGHT)
	_shades_of_label.clip_text = true
	sum_vbox.add_child(_shades_of_label)

	# 8 Attribute Rows (44px touch targets each; dual-layer bars batched inside _ui_layer!)
	var stats_box: VBoxContainer = VBoxContainer.new()
	stats_box.name = "RatingsRowsBox"
	stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_box.add_theme_constant_override("separation", 2)
	vbox.add_child(stats_box)

	var step3_rows: Array = [
		[_step_size_btn, _reset_build_btn],
		arch_focus_r1,
		arch_focus_r2,
	]

	_stat_bar_slots.clear()
	_stat_value_labels.clear()
	_stat_minus_btns.clear()
	_stat_plus_btns.clear()

	for key: String in PlayerData.RATING_KEYS:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "StatRow_%s" % key
		row.add_theme_constant_override("separation", 6)
		stats_box.add_child(row)

		var k_lbl: Label = _make_row_key_label(MyPlayerBuildCalc.RATING_LABELS[key], 86.0)
		k_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(k_lbl)

		var m_btn: Button = _make_touch_button("Stat_%s_Minus" % key, "-1", 50.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 13)
		m_btn.pressed.connect(_on_stat_stepper_pressed.bind(key, -1))
		row.add_child(m_btn)
		_ui_layer.register_button(m_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

		var bar_slot: Control = Control.new()
		bar_slot.name = "CapBarSlot_%s" % key
		bar_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_slot.custom_minimum_size = Vector2(180.0, 22.0)
		bar_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar_slot)
		_ui_layer.register_bar_slot(bar_slot, 50, 85, 48)

		var val_lbl: Label = Label.new()
		val_lbl.name = "StatVal_%s" % key
		val_lbl.custom_minimum_size = Vector2(62.0, 0.0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val_lbl.add_theme_font_size_override("font_size", 13)
		val_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
		row.add_child(val_lbl)

		var p_btn: Button = _make_touch_button("Stat_%s_Plus" % key, "+1", 50.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 13)
		p_btn.pressed.connect(_on_stat_stepper_pressed.bind(key, 1))
		row.add_child(p_btn)
		_ui_layer.register_button(p_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

		_stat_bar_slots[key] = bar_slot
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
		var sbtn: Button = _make_touch_button("SkinSwatch_%d" % s_i, "S%d" % (s_i + 1), 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(_on_skin_selected.bind(s_i))
		skin_row.add_child(sbtn)
		_ui_layer.register_button(sbtn, BroadcastButtonLayer.Kind.SWATCH, s_i == _skin_swatch_idx, BodyTypeData.SKIN_SWATCHES[s_i])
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
		var hbtn: Button = _make_touch_button("HairStyle_%d" % h_i, HAIR_SHORT_LABELS[h_i], 80.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 10)
		hbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbtn.pressed.connect(_on_hair_selected.bind(h_i))
		if h_i < 6:
			hair_row1.add_child(hbtn)
			hair_focus_r1.append(hbtn)
		else:
			hair_row2.add_child(hbtn)
			hair_focus_r2.append(hbtn)
		_ui_layer.register_button(hbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, h_i == _hair_idx)
		_hair_buttons.append(hbtn)

	# Accessories & Gear Toggles
	var gear_sec: VBoxContainer = VBoxContainer.new()
	gear_sec.add_theme_constant_override("separation", 6)
	vbox.add_child(gear_sec)
	gear_sec.add_child(_make_section_label("ACCESSORIES & ON-COURT GEAR"))

	var toggle_row: HBoxContainer = HBoxContainer.new()
	toggle_row.add_theme_constant_override("separation", 8)
	gear_sec.add_child(toggle_row)

	_headband_btn = _make_touch_button("HeadbandToggleBtn", "HEADBAND: OFF", 160.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_headband_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_headband_btn.pressed.connect(_on_headband_toggled)
	toggle_row.add_child(_headband_btn)
	_ui_layer.register_button(_headband_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_socks_btn = _make_touch_button("SocksToggleBtn", "MISMATCH SOCKS: OFF", 180.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_socks_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_socks_btn.pressed.connect(_on_socks_toggled)
	toggle_row.add_child(_socks_btn)
	_ui_layer.register_button(_socks_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	var sleeve_row: HBoxContainer = HBoxContainer.new()
	sleeve_row.add_theme_constant_override("separation", 5)
	gear_sec.add_child(sleeve_row)
	sleeve_row.add_child(_make_row_key_label("ARM SLEEVE", 94.0))

	_sleeve_buttons.clear()
	for sl_i: int in range(SLEEVE_LABELS.size()):
		var slbtn: Button = _make_touch_button("SleeveBtn_%d" % sl_i, SLEEVE_LABELS[sl_i], 70.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		slbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slbtn.pressed.connect(_on_sleeve_selected.bind(sl_i))
		sleeve_row.add_child(slbtn)
		_ui_layer.register_button(slbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, sl_i == 0)
		_sleeve_buttons.append(slbtn)

	var leg_row: HBoxContainer = HBoxContainer.new()
	leg_row.add_theme_constant_override("separation", 5)
	gear_sec.add_child(leg_row)
	leg_row.add_child(_make_row_key_label("LEG GEAR", 94.0))

	_leg_gear_buttons.clear()
	for lg_i: int in range(LEG_GEAR_LABELS.size()):
		var lgbtn: Button = _make_touch_button("LegGearBtn_%d" % lg_i, LEG_GEAR_LABELS[lg_i], 84.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		lgbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lgbtn.pressed.connect(_on_leg_gear_selected.bind(lg_i))
		leg_row.add_child(lgbtn)
		_ui_layer.register_button(lgbtn, BroadcastButtonLayer.Kind.CHALK_CHIP, lg_i == 0)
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
		var shbtn: Button = _make_touch_button("ShoeBtn_%d" % sh_i, SHOE_LABELS[sh_i], 76.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 10)
		shbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shbtn.pressed.connect(_on_shoe_selected.bind(sh_i))
		shoe_row.add_child(shbtn)
		var sw_c: Color = _accent_color if sh_i == 0 else SHOE_SWATCH_COLORS[sh_i]
		_ui_layer.register_button(shbtn, BroadcastButtonLayer.Kind.SHOE_CHIP, sh_i == 0, sw_c)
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

	_confirm_header_host = _make_padded_box("ConfirmHeaderHost", 14, 12, 10, 10)
	vbox.add_child(_confirm_header_host)

	var hcol: VBoxContainer = VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 3)
	_confirm_header_host.add_child(hcol)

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

	_confirm_shades_label = Label.new()
	_confirm_shades_label.name = "ConfirmShadesOfLabel"
	_confirm_shades_label.add_theme_font_size_override("font_size", 12)
	_confirm_shades_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
	_confirm_shades_label.clip_text = true
	hcol.add_child(_confirm_shades_label)

	# Clean Broadcast Story Callouts strip (no raw token braces!)
	_confirm_tokens_host = _make_padded_box("ConfirmTokensHost", 12, 10, 8, 8)
	_confirm_tokens_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_confirm_tokens_host)
	_ui_layer.register_panel(_confirm_tokens_host, BroadcastTheme.COLOR_CHALK_DISABLED, BroadcastTheme.COLOR_CHALK_BORDER, 1.0)

	_confirm_tokens_label = Label.new()
	_confirm_tokens_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_tokens_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_tokens_label.add_theme_font_size_override("font_size", 11)
	_confirm_tokens_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	_confirm_tokens_host.add_child(_confirm_tokens_label)

	# Compact 2-Column 8-Stat Summary (batched inside _ui_layer)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(grid)

	_confirm_stat_bar_slots.clear()
	_confirm_stat_labels.clear()
	for key: String in PlayerData.RATING_KEYS:
		var cell_row: HBoxContainer = HBoxContainer.new()
		cell_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell_row.add_theme_constant_override("separation", 6)
		grid.add_child(cell_row)

		var k_lbl: Label = _make_row_key_label(MyPlayerBuildCalc.RATING_LABELS[key], 74.0)
		k_lbl.add_theme_font_size_override("font_size", 12)
		cell_row.add_child(k_lbl)

		var bar_slot: Control = Control.new()
		bar_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar_slot.custom_minimum_size = Vector2(72.0, 24.0)
		cell_row.add_child(bar_slot)
		_ui_layer.register_bar_slot(bar_slot, 50, 85, 48)

		var v_lbl: Label = Label.new()
		v_lbl.custom_minimum_size = Vector2(48.0, 0.0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v_lbl.add_theme_font_size_override("font_size", 12)
		v_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
		cell_row.add_child(v_lbl)

		_confirm_stat_bar_slots[key] = bar_slot
		_confirm_stat_labels[key] = v_lbl

	_confirm_gear_host = _make_padded_box("ConfirmGearHost", 12, 10, 8, 8)
	_confirm_gear_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_confirm_gear_host)
	_ui_layer.register_panel(_confirm_gear_host, BroadcastTheme.COLOR_CHALK_DISABLED, BroadcastTheme.COLOR_CHALK_BORDER, 1.0)

	_confirm_gear_label = Label.new()
	_confirm_gear_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_gear_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_gear_label.add_theme_font_size_override("font_size", 11)
	_confirm_gear_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	_confirm_gear_host.add_child(_confirm_gear_label)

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
	_ui_layer.register_button(_confirm_edit_btn, BroadcastButtonLayer.Kind.CHALK_CHIP, false)

	_confirm_sandbox_btn = _make_touch_button("ConfirmSandboxBtn", "PREVIEW ON COURT (SANDBOX)", 220.0, 48.0, 14)
	_confirm_sandbox_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	act_row.add_child(_confirm_sandbox_btn)
	_ui_layer.register_button(_confirm_sandbox_btn, BroadcastButtonLayer.Kind.CTA, false)

	_confirm_focus_rows = [
		[_confirm_edit_btn, _confirm_sandbox_btn],
	]
	return vbox


func _wire_all_focus_chains() -> void:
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
	if _current_step != STEP_APPEARANCE:
		_showing_unspent_warning = false
	_update_step_visibility()
	_refresh_all_ui()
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
	if _showing_unspent_warning and _unspent_warning_host != null and _unspent_warning_host.visible:
		full_grid.append([_auto_spend_btn, _goto_step3_btn])
	full_grid.append([_back_btn, _next_btn])
	_wire_focus_grid(full_grid)


func _update_step_visibility() -> void:
	for i: int in range(_step_containers.size()):
		_step_containers[i].visible = (not _showing_confirm_card) and (i == _current_step)
	if _confirm_container != null:
		_confirm_container.visible = _showing_confirm_card
	if _step3_title_tools != null:
		_step3_title_tools.visible = (not _showing_confirm_card) and (_current_step == STEP_BUILD)
	if _unspent_warning_host != null:
		_unspent_warning_host.visible = (not _showing_confirm_card) and _showing_unspent_warning and (get_points_remaining() > 0)
	if _footer_bar != null:
		_footer_bar.visible = not _showing_confirm_card
	if _bot_rule != null:
		_bot_rule.visible = not _showing_confirm_card
	_queue_layer_redraw()


func _apply_broadcast_styles() -> void:
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)
	if _ui_layer != null:
		_ui_layer.set_accent_color(_accent_color)
		if _header_host != null:
			_ui_layer.register_panel(_header_host, BroadcastTheme.COLOR_INK, Color.TRANSPARENT, 0.0, 0.0, Color.TRANSPARENT, 4.0, _accent_color)
		if _hero_pill_host != null:
			_ui_layer.register_panel(_hero_pill_host, BroadcastTheme.COLOR_INK, BroadcastTheme.COLOR_BORDER_INK, 1.0, 6.0, _accent_color)
		if _hero_ovr_host != null:
			_ui_layer.register_panel(_hero_ovr_host, _accent_color, BroadcastTheme.COLOR_BORDER_INK, 1.0)
		if _right_card != null:
			_ui_layer.register_panel(_right_card, BroadcastTheme.COLOR_CHALK, BroadcastTheme.COLOR_BORDER_INK, 2.0, 0.0, Color.TRANSPARENT, 5.0, _accent_color)
		if _step1_nick_card != null:
			_ui_layer.register_panel(_step1_nick_card, BroadcastTheme.COLOR_INK, BroadcastTheme.COLOR_BORDER_INK, 1.0, 5.0, _accent_color)
		if _prelude_card != null:
			_ui_layer.register_panel(_prelude_card, BroadcastTheme.COLOR_CHALK_DISABLED, BroadcastTheme.COLOR_CHALK_BORDER, 1.0, 4.0, ui_accent)
		if _build_summary_host != null:
			_ui_layer.register_panel(_build_summary_host, BroadcastTheme.COLOR_INK, BroadcastTheme.COLOR_BORDER_INK, 1.0, 5.0, _accent_color)
		if _confirm_header_host != null:
			_ui_layer.register_panel(_confirm_header_host, BroadcastTheme.COLOR_INK, BroadcastTheme.COLOR_BORDER_INK, 1.0, 5.0, _accent_color)

	if _hero_ovr_label != null:
		_hero_ovr_label.add_theme_color_override("font_color", BroadcastTheme.contrast_text_for(_accent_color))
	if _first_name_edit != null:
		BroadcastTheme.style_line_edit(_first_name_edit, ui_accent)
	if _last_name_edit != null:
		BroadcastTheme.style_line_edit(_last_name_edit, ui_accent)
	_queue_layer_redraw()


func _refresh_all_ui() -> void:
	if not _ui_built:
		return
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)
	var remaining_pts: int = get_points_remaining()

	# Header step buttons
	for i: int in range(_step_buttons.size()):
		_ui_layer.update_button_state(_step_buttons[i], (not _showing_confirm_card) and (i == _current_step))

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
		_step_badge_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	else:
		_step_heading_label.text = STEP_HEADINGS[_current_step]
		_step_subtitle_label.text = STEP_SUBTITLES[_current_step]
		if _current_step == STEP_BUILD:
			_step_badge_label.text = "PTS: %d" % remaining_pts
			_step_badge_label.add_theme_color_override("font_color", ui_accent if remaining_pts > 0 else BroadcastTheme.COLOR_OK)
		else:
			_step_badge_label.text = "%s  #%s" % [MyPlayerBuildCalc.get_position_code(_position), _get_jersey_string()]
			_step_badge_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)

	if _unspent_warning_label != null:
		_unspent_warning_label.text = "UNSPENT BUILD POINTS: %d PTS LEFT — SPEND BEFORE LOCK-IN" % remaining_pts

	if _back_btn != null:
		_back_btn.disabled = (_current_step == STEP_IDENTITY)
	if _next_btn != null:
		_next_btn.text = "LOCK IN MYPLAYER" if _current_step == STEP_APPEARANCE else "NEXT STEP  >"
	if _footer_hint_label != null:
		_footer_hint_label.text = "STEP %d OF %d   ·   LB / RB STEP   ·   Y FLIP" % [_current_step + 1, STEP_COUNT]

	# Step 1 refresh
	for h_i: int in range(_hand_buttons.size()):
		_ui_layer.update_button_state(_hand_buttons[h_i], int(_handedness) == h_i)
	var cur_jersey: String = _get_jersey_string()
	if _jersey_value_label != null:
		_jersey_value_label.text = "#%s" % cur_jersey
	for q_i: int in range(_quick_jersey_buttons.size()):
		_ui_layer.update_button_state(_quick_jersey_buttons[q_i], QUICK_JERSEY_NUMBERS[q_i] == cur_jersey)

	var disp_first: String = _first_name.strip_edges()
	var disp_last: String = _last_name.strip_edges()
	if disp_first.is_empty():
		disp_first = DEFAULT_FIRST_NAME
	if disp_last.is_empty():
		disp_last = DEFAULT_LAST_NAME
	var hand_str: String = "LEFT" if _handedness == PlayerData.Handedness.LEFT else "RIGHT"
	if _prelude_handle_val != null:
		_prelude_handle_val.text = "\"KEY\"  ·  WEST DAYTON, OH"
	if _prelude_jersey_val != null:
		_prelude_jersey_val.text = "#%s  %s" % [cur_jersey, disp_last.to_upper()]
	if _prelude_player_val != null:
		_prelude_player_val.text = "%s %s  (%s HAND)" % [disp_first.to_upper(), disp_last.to_upper(), hand_str]
	if _prelude_build_val != null and _build_identity != null:
		_prelude_build_val.text = "%s  ·  %s  ·  %d OVR" % [
			_build_identity.build_name.to_upper(),
			MyPlayerBuildCalc.get_position_code(_position),
			_overall_rating,
		]

	# Step 2 refresh
	for p_i: int in range(_pos_buttons.size()):
		_ui_layer.update_button_state(_pos_buttons[p_i], int(_position) == p_i)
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
	for b_i: int in range(_body_buttons.size()):
		_ui_layer.update_button_state(_body_buttons[b_i], int(_body_type) == b_i)

	# Single-pass custom _draw() visual cap preview grid in Step 2
	if _cap_preview_grid != null:
		var neutral_h: int = MyPlayerBuildCalc.get_default_height_in(_position)
		var neutral_w: int = MyPlayerBuildCalc.get_default_weight_lbs(_position, neutral_h)
		var neutral_caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(_position, neutral_h, neutral_w, 0)
		_cap_preview_grid.set_caps(_rating_caps, neutral_caps, _accent_color)

	# Step 3 refresh
	for a_i: int in range(mini(_archetype_buttons.size(), _active_templates.size())):
		var is_sel_tmpl: bool = (not _selected_archetype.is_empty()) and (_selected_archetype == _active_templates[a_i].id)
		_ui_layer.update_button_state(_archetype_buttons[a_i], is_sel_tmpl)
	if _step_size_btn != null:
		_step_size_btn.text = "STEP: ±%d" % _stat_step_size
		_ui_layer.update_button_state(_step_size_btn, _stat_step_size == 5)
	if _build_name_label != null and _build_identity != null:
		_build_name_label.text = "BUILD: %s" % _build_identity.build_name.to_upper()
	if _build_tag_label != null and _build_identity != null:
		_build_tag_label.text = "%s · %s" % [_build_identity.role_noun.to_upper(), _build_identity.signature_tag.to_upper()]
	if _build_ovr_pts_label != null:
		_build_ovr_pts_label.text = "OVR %d  |  PTS: %d" % [_overall_rating, remaining_pts]
	if _shades_of_label != null:
		_shades_of_label.text = "SHADES OF: %s" % "  ·  ".join(_shades_of)

	for key: String in PlayerData.RATING_KEYS:
		var val: int = _ratings[key]
		var cap: int = _rating_caps[key]
		var fl: int = _rating_floors[key]
		var bar_slot: Control = _stat_bar_slots.get(key, null)
		if bar_slot != null:
			_ui_layer.update_bar_slot(bar_slot, val, cap, fl)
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

	# Step 4 refresh
	for s_i: int in range(_skin_buttons.size()):
		var sw_btn: Button = _skin_buttons[s_i]
		var is_sel_sw: bool = s_i == _skin_swatch_idx
		sw_btn.text = "[S%d]" % (s_i + 1) if is_sel_sw else "S%d" % (s_i + 1)
		_ui_layer.update_button_state(sw_btn, is_sel_sw, BodyTypeData.SKIN_SWATCHES[s_i])

	for h_i: int in range(_hair_buttons.size()):
		_ui_layer.update_button_state(_hair_buttons[h_i], h_i == _hair_idx)

	if _headband_btn != null:
		_headband_btn.text = "HEADBAND: ON" if _headband_on else "HEADBAND: OFF"
		_ui_layer.update_button_state(_headband_btn, _headband_on)
	if _socks_btn != null:
		_socks_btn.text = "MISMATCH SOCKS: ON" if _mismatched_socks_on else "MISMATCH SOCKS: OFF"
		_ui_layer.update_button_state(_socks_btn, _mismatched_socks_on)
	for sl_i: int in range(_sleeve_buttons.size()):
		_ui_layer.update_button_state(_sleeve_buttons[sl_i], sl_i == _sleeve_mode)
	for lg_i: int in range(_leg_gear_buttons.size()):
		_ui_layer.update_button_state(_leg_gear_buttons[lg_i], lg_i == _leg_gear_mode)
	for sh_i: int in range(_shoe_buttons.size()):
		var sw_accent: Color = _accent_color if sh_i == 0 else SHOE_SWATCH_COLORS[sh_i]
		_ui_layer.update_button_state(_shoe_buttons[sh_i], sh_i == _shoe_preset_idx, sw_accent)

	_queue_layer_redraw()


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
	if _confirm_shades_label != null:
		_confirm_shades_label.text = "SHADES OF: %s" % "  ·  ".join(_shades_of)
	if _confirm_tokens_label != null:
		_confirm_tokens_label.text = "BROADCAST CALLOUTS   |   HANDLE: \"%s\"   ·   ROLE: %s   ·   PLAYSTYLE: %s   ·   JERSEY: %s" % [
			player.nickname.to_upper(),
			player.get_role_noun().to_upper(),
			player.get_signature_tag().to_upper(),
			player.get_last_name().to_upper(),
		]
	for key: String in PlayerData.RATING_KEYS:
		var bar_slot: Control = _confirm_stat_bar_slots.get(key, null)
		var lbl: Label = _confirm_stat_labels.get(key, null)
		var val: int = player.get_rating(key)
		var cap: int = player.get_rating_cap(key)
		if bar_slot != null:
			_ui_layer.update_bar_slot(bar_slot, val, cap, _rating_floors.get(key, 44))
		if lbl != null:
			lbl.text = "%d/%d" % [val, cap]
	if _confirm_gear_label != null:
		var gear_parts: PackedStringArray = PackedStringArray()
		if _headband_on:
			gear_parts.append("HEADBAND")
		if _sleeve_mode > 0:
			gear_parts.append("%s SLEEVE" % SLEEVE_LABELS[_sleeve_mode])
		if _leg_gear_mode > 0:
			gear_parts.append(LEG_GEAR_LABELS[_leg_gear_mode])
		if _mismatched_socks_on:
			gear_parts.append("MISMATCH SOCKS")
		gear_parts.append("%s KICKS" % SHOE_LABELS[_shoe_preset_idx])
		_confirm_gear_label.text = "ON-COURT GEAR   |   SKIN S%d  ·  %s  ·  %s" % [
			_skin_swatch_idx + 1,
			HAIR_SHORT_LABELS[_hair_idx],
			" · ".join(gear_parts),
		]
	if _confirm_save_label != null:
		_confirm_save_label.text = (
			"LOCAL DRAFT SAVED: %s" % SAVE_DRAFT_PATH
			if _last_saved_ok
			else "LOCAL DRAFT READY IN MEMORY"
		)


# --- Control Factory Helpers ---

func _make_padded_box(box_name: String, ml: int, mr: int, mt: int, mb: int) -> MarginContainer:
	var mc: MarginContainer = MarginContainer.new()
	mc.name = box_name
	mc.add_theme_constant_override("margin_left", ml)
	mc.add_theme_constant_override("margin_right", mr)
	mc.add_theme_constant_override("margin_top", mt)
	mc.add_theme_constant_override("margin_bottom", mb)
	return mc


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


func _make_prelude_fact_cell(grid: GridContainer, title: String) -> Label:
	var col: VBoxContainer = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	grid.add_child(col)

	var k_lbl: Label = Label.new()
	k_lbl.text = title
	k_lbl.add_theme_font_size_override("font_size", 10)
	k_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
	col.add_child(k_lbl)

	var v_lbl: Label = Label.new()
	v_lbl.add_theme_font_size_override("font_size", 13)
	v_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	v_lbl.clip_text = true
	col.add_child(v_lbl)
	return v_lbl


func _make_row_key_label(text: String, min_w: float) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.custom_minimum_size = Vector2(min_w, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	return lbl


func _make_value_readout_box(parent_row: HBoxContainer, host_name: String, min_w: float) -> Label:
	var host: MarginContainer = _make_padded_box(host_name, 8, 8, 4, 4)
	host.custom_minimum_size = Vector2(min_w, BroadcastTheme.MIN_TOUCH_HEIGHT)
	parent_row.add_child(host)
	_ui_layer.register_panel(host, BroadcastTheme.COLOR_CHALK_DISABLED, BroadcastTheme.COLOR_CHALK_BORDER, 1.0)

	var lbl: Label = Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_DARK)
	host.add_child(lbl)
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


func _on_auto_spend_pressed() -> void:
	auto_spend_remaining_points()


func _on_goto_step3_pressed() -> void:
	_showing_unspent_warning = false
	set_step(STEP_BUILD)


func _on_confirm_edit_again_pressed() -> void:
	_showing_confirm_card = false
	_set_step_internal(STEP_IDENTITY, true)


func _on_first_name_changed(new_text: String) -> void:
	_first_name = new_text.substr(0, MAX_NAME_CHARS)
	_refresh_all_ui()
	_emit_preview_update()


func _on_last_name_changed(new_text: String) -> void:
	_last_name = new_text.substr(0, MAX_NAME_CHARS)
	_refresh_all_ui()
	_emit_preview_update()


func _on_randomize_name_pressed() -> void:
	_random_name_cursor = (_random_name_cursor + 1) % RANDOM_FIRST_NAMES.size()
	var last_idx: int = (_random_name_cursor * 5 + 1) % RANDOM_LAST_NAMES.size()
	var picked_last: String = DEFAULT_LAST_NAME
	for attempt: int in range(RANDOM_LAST_NAMES.size()):
		var candidate: String = RANDOM_LAST_NAMES[(last_idx + attempt) % RANDOM_LAST_NAMES.size()]
		if not MyPlayerBuildCalc.is_narrative_npc_surname(candidate):
			picked_last = candidate
			break
	_first_name = RANDOM_FIRST_NAMES[_random_name_cursor]
	_last_name = picked_last
	if _first_name_edit != null:
		_first_name_edit.text = _first_name
	if _last_name_edit != null:
		_last_name_edit.text = _last_name
	_refresh_all_ui()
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
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(new_pos)
	var next_h: int = _height_in
	if next_h < h_bounds.x or next_h > h_bounds.y:
		next_h = MyPlayerBuildCalc.get_default_height_in(new_pos)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(new_pos, next_h)
	var next_w: int = clampi(_weight_lbs, w_bounds.x, w_bounds.y)
	set_vitals_values(new_pos, next_h, next_w, _wingspan_delta_in, _body_type)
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


func _on_template_slot_pressed(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _active_templates.size():
		return
	select_archetype(_active_templates[slot_idx].id)


func _on_reset_build_pressed() -> void:
	_selected_archetype = &""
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
