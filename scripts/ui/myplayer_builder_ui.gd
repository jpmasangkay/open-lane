class_name MyPlayerBuilderUi
extends Control
## 4-Step Chalk-and-Scoreboard 60/40 Rail MyPLAYER Builder UI (1280x720 landscape native CanvasLayer).
## Left ~60%: unobstructed live 3D Salem Ave driveway + living MyPLAYER stage with drag-to-orbit,
## double-tap / [Y] front-back flip, compact scoreboard OVR badge, and unobtrusive [F4] sandbox keycap.
## Right ~39%: translucent dark concrete/arena-slate rail (#12161E @ 91%) with crisp chalk-white type,
## procedural 5x7 LED scoreboard display lettering (LedGlyphLabel), seeded chalk-stroke accents,
## look-first visual swatches & live < Option > steppers, single-pass BroadcastButtonLayer batching
## (<= 80 live GPU draw calls across Steps 1-4), and complete touch + gamepad navigation.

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
const DOUBLE_TAP_WINDOW_MS: int = 320
const DOUBLE_TAP_MAX_DRIFT_PX: float = 28.0

const STEP_TAB_LABELS: PackedStringArray = [
	"1 ID",
	"2 VITALS",
	"3 BUILD",
	"4 LOOK",
]
const STEP_LED_TITLES: PackedStringArray = [
	"IDENTITY",
	"VITALS",
	"BUILD",
	"APPEARANCE",
]
# Single clean in-world header line per step (strictly faithful to Narrative Bible; zero dev jargon or invented dialogue)
const STEP_TAGLINES: PackedStringArray = [
	"WEST DAYTON, OH  ·  \"KEY\"",
	"POSITION & MEASUREMENTS",
	"ARCHETYPE & ATTRIBUTES",
	"STYLE & ON-COURT GEAR",
]

const QUICK_JERSEY_NUMBERS: PackedStringArray = ["00", "0", "1", "3", "7", "11", "23", "34"]

const RANDOM_FIRST_NAMES: PackedStringArray = [
	"Jordan", "Marcus", "Devon", "Isaiah", "Miles", "Caleb", "Xavier", "Noah", "Eli", "Cam",
]
# Grounded everyday surnames strictly audited against Narrative Bible Cast Directory (NPC_01-NPC_40)
const RANDOM_LAST_NAMES: PackedStringArray = [
	"Carter", "Hayes", "Walker", "Cole", "Reed", "Porter", "Cross", "Miller", "Foster", "Bennett", "Ellis", "Price",
]

const BODY_LABELS: PackedStringArray = ["SLIM", "AVERAGE", "HEAVY"]

const HAIR_SHORT_LABELS: PackedStringArray = [
	"SHORT FADE",
	"HIGH TOP",
	"CORNROWS",
	"TIED DREADS",
	"BUZZ CUT",
	"AFRO PICK",
	"SHAGGY MOP",
	"SLICK BACK",
	"HEADBAND FRO",
	"KNIT BEANIE",
	"SNAPBACK CAP",
	"CLEAN SHAVEN",
]

const SLEEVE_LABELS: PackedStringArray = ["NONE", "LEFT ARM", "RIGHT ARM", "BOTH ARMS"]
const SLEEVE_TOKENS: PackedStringArray = ["", "left_sleeve", "right_sleeve", "double_sleeve"]

const LEG_GEAR_LABELS: PackedStringArray = ["NONE", "KNEE PADS", "CALF SLEEVES"]
const LEG_GEAR_TOKENS: PackedStringArray = ["", "black_knee_pads", "white_calf_sleeves"]

const SHOE_LABELS: PackedStringArray = ["TEAM", "CHALK & INK", "CRIMSON", "VOLT GOLD", "NEON", "MIDNIGHT"]
const SHOE_TOKENS: PackedStringArray = [
	"",
	"kicks_chalk_ink",
	"kicks_crimson",
	"yellow_kicks",
	"mismatched_neon_kicks",
	"kicks_midnight_volt",
]
const SHOE_UPPER_COLORS: PackedColorArray = [
	Color("#1D4ED8"),
	Color("#F2EFE9"),
	Color("#CE1141"),
	Color("#FACC15"),
	Color("#22D3EE"),
	Color("#1C2230"),
]
const SHOE_ACCENT_COLORS: PackedColorArray = [
	Color("#F2EFE9"),
	Color("#131720"),
	Color("#F2EFE9"),
	Color("#1E2029"),
	Color("#F43F5E"),
	Color("#A3E635"),
]

# Builder state
var _accent_color: Color = Color("#e4572e")
var _current_step: int = STEP_IDENTITY
var _showing_confirm_card: bool = false
var _showing_unspent_warning: bool = false
var _facing_back: bool = false
var _spin_enabled: bool = false
var _dragging_stage: bool = false
var _drag_moved_px: float = 0.0
var _last_stage_tap_ms: int = 0
var _last_stage_tap_pos: Vector2 = Vector2.ZERO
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
var _template_cursor: int = 0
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

# Single-pass untextured 2D batcher covering all panels, chalk strokes, buttons, swatches & bars
var _ui_layer: BroadcastButtonLayer = null

# Left 60% Stage Overlay references
var _stage_drag_area: Control = null
var _hero_pill_host: MarginContainer = null
var _hero_brand_led: LedGlyphLabel = null
var _hero_build_label: Label = null
var _hero_vitals_label: Label = null
var _hero_ovr_host: MarginContainer = null
var _hero_ovr_led: LedGlyphLabel = null
var _flip_btn: Button = null
var _spin_btn: Button = null
var _sandbox_btn: Button = null

# Right 40% Concrete/Arena-Slate Rail references
var _right_rail: MarginContainer = null
var _step_buttons: Array[Button] = []
var _header_chalk_rule: Control = null
var _footer_chalk_rule: Control = null
var _step_title_led: LedGlyphLabel = null
var _step_tagline_label: Label = null
var _step_badge_led: LedGlyphLabel = null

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

# Step 1 controls (Identity)
var _first_name_edit: LineEdit = null
var _last_name_edit: LineEdit = null
var _randomize_btn: Button = null
var _hand_buttons: Array[Button] = []
var _jersey_prev_btn: Button = null
var _jersey_value_led: LedGlyphLabel = null
var _jersey_next_btn: Button = null
var _quick_jersey_buttons: Array[Button] = []
var _identity_tag_host: MarginContainer = null
var _identity_tag_label: Label = null

# Step 2 controls (Vitals)
var _pos_buttons: Array[Button] = []
var _height_minus_btn: Button = null
var _height_value_label: Label = null
var _height_plus_btn: Button = null
var _weight_minus5_btn: Button = null
var _weight_minus1_btn: Button = null
var _weight_value_label: Label = null
var _weight_plus1_btn: Button = null
var _weight_plus5_btn: Button = null
var _wingspan_minus_btn: Button = null
var _wingspan_value_label: Label = null
var _wingspan_plus_btn: Button = null
var _body_minus_btn: Button = null
var _body_value_label: Label = null
var _body_plus_btn: Button = null
var _cap_preview_grid: CapPreviewGrid = null

# Step 3 controls (Build)
var _arch_prev_btn: Button = null
var _arch_value_label: Label = null
var _arch_next_btn: Button = null
var _arch_pips_slot: Control = null
var _build_summary_host: MarginContainer = null
var _build_ovr_led: LedGlyphLabel = null
var _build_name_label: Label = null
var _build_meta_label: Label = null
var _shades_of_label: Label = null
var _step_size_btn: Button = null
var _reset_build_btn: Button = null
var _stat_bar_slots: Dictionary[String, Control] = {}
var _stat_value_slots: Dictionary[String, Control] = {}
var _stat_minus_btns: Dictionary[String, Button] = {}
var _stat_plus_btns: Dictionary[String, Button] = {}

# Step 4 controls (Appearance — Look-First visual swatches & live < Option > steppers)
var _skin_buttons: Array[Button] = []
var _hair_prev_btn: Button = null
var _hair_value_label: Label = null
var _hair_next_btn: Button = null
var _headband_prev_btn: Button = null
var _headband_value_label: Label = null
var _headband_next_btn: Button = null
var _sleeve_prev_btn: Button = null
var _sleeve_value_label: Label = null
var _sleeve_next_btn: Button = null
var _leg_prev_btn: Button = null
var _leg_value_label: Label = null
var _leg_next_btn: Button = null
var _socks_prev_btn: Button = null
var _socks_value_label: Label = null
var _socks_next_btn: Button = null
var _shoe_prev_btn: Button = null
var _shoe_preview_slot: Control = null
var _shoe_value_label: Label = null
var _shoe_next_btn: Button = null

# Confirm card controls
var _confirm_header_host: MarginContainer = null
var _confirm_ovr_led: LedGlyphLabel = null
var _confirm_name_label: Label = null
var _confirm_build_label: Label = null
var _confirm_vitals_label: Label = null
var _confirm_shades_label: Label = null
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
		if key.keycode == KEY_F4:
			_on_sandbox_pressed()
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_ESCAPE:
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
			elif key.keycode == KEY_F or key.keycode == KEY_Y:
				_on_flip_pressed()
				get_viewport().set_input_as_handled()


func set_accent_color(accent: Color) -> void:
	_accent_color = accent
	if _ui_built:
		_apply_rail_styles()
		_refresh_all_ui()


func set_stage_state(facing_back: bool, spin_enabled: bool) -> void:
	_facing_back = facing_back
	_spin_enabled = spin_enabled
	if _flip_btn != null:
		_flip_btn.text = "[Y] BACK" if _facing_back else "[Y] FRONT"
		if _ui_layer != null:
			_ui_layer.update_button_state(_flip_btn, _facing_back)
	if _spin_btn != null:
		_spin_btn.text = "SPIN ON" if _spin_enabled else "SPIN"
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
		_template_cursor = 0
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
	for i: int in range(_active_templates.size()):
		if _active_templates[i].id == archetype_id:
			_template_cursor = i
			break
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
	reaction_requested.emit(&"react_dribble_pop")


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


func collect_player_facing_texts() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	_collect_texts_recursive(self, out, 0)
	if _ui_layer != null:
		for t: String in _ui_layer.get_all_batched_texts():
			out.append(t)
	return out


func _collect_texts_recursive(node: Node, out: PackedStringArray, depth: int) -> void:
	const MAX_DEPTH: int = 16
	if depth > MAX_DEPTH or node == null:
		return
	if node is Label:
		var lbl: Label = node as Label
		if not lbl.text.is_empty():
			out.append(lbl.text)
	elif node is Button:
		var btn: Button = node as Button
		if not btn.text.is_empty():
			out.append(btn.text)
	elif node is LedGlyphLabel:
		var led: LedGlyphLabel = node as LedGlyphLabel
		if not led.text.is_empty():
			out.append(led.text)
	for child: Node in node.get_children():
		_collect_texts_recursive(child, out, depth + 1)


func get_stage_width_fraction() -> float:
	if _stage_drag_area == null:
		return 0.0
	return _stage_drag_area.anchor_right - _stage_drag_area.anchor_left


func get_rail_width_fraction() -> float:
	if _right_rail == null:
		return 0.0
	return _right_rail.anchor_right - _right_rail.anchor_left


func _init_default_build() -> void:
	_position = PlayerData.Position.PG
	_height_in = MyPlayerBuildCalc.get_default_height_in(_position)
	_weight_lbs = MyPlayerBuildCalc.get_default_weight_lbs(_position, _height_in)
	_wingspan_delta_in = 0
	_body_type = PlayerData.BodyBuild.AVG
	_selected_archetype = MyPlayerBuildCalc.get_default_template_id(_position)
	_template_cursor = 0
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
	# NOTE: "Shades Of" comps strictly match canonical Narrative Bible Section 4.3
	# physical profiles & documented playstyle/signature-move archetypes (not invented PDF ratings).
	_shades_of = MyPlayerBuildCalc.compute_shades_of(
		_position,
		_height_in,
		_wingspan_delta_in,
		_ratings,
		2
	)


func _sync_position_templates() -> void:
	_active_templates = MyPlayerBuildCalc.get_templates_for_position(_position)
	_template_cursor = clampi(_template_cursor, 0, maxi(0, _active_templates.size() - 1))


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
	theme = BroadcastTheme.build_dark_rail_theme(_accent_color)

	# Single full-screen untextured batcher behind all controls (1 GL_TRIANGLES draw call!)
	_ui_layer = BroadcastButtonLayer.new()
	_ui_layer.name = "ChalkScoreboardBatchLayer"
	add_child(_ui_layer)

	_build_left_stage_overlay()
	_build_right_concrete_rail()
	_apply_rail_styles()


func _build_left_stage_overlay() -> void:
	# Open 60.5% left 3D Salem Ave driveway + MyPLAYER stage (drag to orbit, double-tap to flip!)
	_stage_drag_area = Control.new()
	_stage_drag_area.name = "StageDragArea"
	_stage_drag_area.anchor_left = 0.0
	_stage_drag_area.anchor_right = 0.605
	_stage_drag_area.anchor_top = 0.0
	_stage_drag_area.anchor_bottom = 1.0
	_stage_drag_area.mouse_filter = Control.MOUSE_FILTER_PASS
	_stage_drag_area.gui_input.connect(_on_stage_drag_gui_input)
	add_child(_stage_drag_area)

	# Compact top-left floating scoreboard badge (leaves 92%+ of the 60% stage completely open sky & driveway!)
	_hero_pill_host = _make_padded_box("HeroScoreboardPill", 12, 8, 8, 8)
	_hero_pill_host.anchor_left = 0.0
	_hero_pill_host.anchor_right = 0.0
	_hero_pill_host.anchor_top = 0.0
	_hero_pill_host.anchor_bottom = 0.0
	_hero_pill_host.offset_left = 14.0
	_hero_pill_host.offset_right = 342.0
	_hero_pill_host.offset_top = 12.0
	_hero_pill_host.offset_bottom = 82.0
	_hero_pill_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_drag_area.add_child(_hero_pill_host)

	var pill_row: HBoxContainer = HBoxContainer.new()
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_theme_constant_override("separation", 10)
	_hero_pill_host.add_child(pill_row)

	var pill_col: VBoxContainer = VBoxContainer.new()
	pill_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_col.add_theme_constant_override("separation", 3)
	pill_row.add_child(pill_col)

	_hero_brand_led = LedGlyphLabel.new()
	_hero_brand_led.name = "HeroBrandLed"
	_hero_brand_led.text = "OPEN LANE"
	_hero_brand_led.pixel_size = 2
	_hero_brand_led.dot_gap = 0
	_hero_brand_led.glyph_color = BroadcastTheme.resolve_rail_accent(_accent_color)
	pill_col.add_child(_hero_brand_led)

	_hero_build_label = Label.new()
	_hero_build_label.name = "HeroBuildNameLabel"
	_hero_build_label.text = "SHOT CREATOR"
	_hero_build_label.add_theme_font_size_override("font_size", 14)
	_hero_build_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_hero_build_label.clip_text = true
	pill_col.add_child(_hero_build_label)

	_hero_vitals_label = Label.new()
	_hero_vitals_label.name = "HeroVitalsSummaryLabel"
	_hero_vitals_label.text = "PG  ·  6'3\"  ·  195 LB  ·  #7"
	_hero_vitals_label.add_theme_font_size_override("font_size", 11)
	_hero_vitals_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	_hero_vitals_label.clip_text = true
	pill_col.add_child(_hero_vitals_label)

	_hero_ovr_host = _make_padded_box("HeroOvrSlab", 6, 6, 4, 4)
	_hero_ovr_host.custom_minimum_size = Vector2(56.0, 52.0)
	_hero_ovr_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(_hero_ovr_host)

	var ovr_col: VBoxContainer = VBoxContainer.new()
	ovr_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ovr_col.alignment = BoxContainer.ALIGNMENT_CENTER
	ovr_col.add_theme_constant_override("separation", 2)
	_hero_ovr_host.add_child(ovr_col)

	_hero_ovr_led = LedGlyphLabel.new()
	_hero_ovr_led.name = "HeroOvrLed"
	_hero_ovr_led.text = "74"
	_hero_ovr_led.pixel_size = 3
	_hero_ovr_led.dot_gap = 0
	_hero_ovr_led.show_unlit_matrix = true
	_hero_ovr_led.unlit_dot_color = Color(0.95, 0.94, 0.91, 0.04)
	_hero_ovr_led.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_ovr_led.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ovr_col.add_child(_hero_ovr_led)

	var ovr_sub: Label = Label.new()
	ovr_sub.text = "OVR"
	ovr_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ovr_sub.add_theme_font_size_override("font_size", 9)
	ovr_sub.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	ovr_col.add_child(ovr_sub)

	# Bottom-left unobtrusive stage controls + corner [F4] sandbox keycap (above PerfDebugHud strip)
	var cam_row: HBoxContainer = HBoxContainer.new()
	cam_row.name = "StageControlsRow"
	cam_row.anchor_left = 0.0
	cam_row.anchor_right = 1.0
	cam_row.anchor_top = 1.0
	cam_row.anchor_bottom = 1.0
	cam_row.offset_left = 14.0
	cam_row.offset_right = -14.0
	cam_row.offset_top = -86.0
	cam_row.offset_bottom = -42.0
	cam_row.add_theme_constant_override("separation", 6)
	cam_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_drag_area.add_child(cam_row)

	_flip_btn = _make_touch_button("FlipViewBtn", "[Y] FRONT", 96.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_flip_btn.focus_mode = Control.FOCUS_NONE
	_flip_btn.pressed.connect(_on_flip_pressed)
	cam_row.add_child(_flip_btn)
	_ui_layer.register_button(_flip_btn, BroadcastButtonLayer.Kind.CORNER_KEYCAP, false)

	_spin_btn = _make_touch_button("SpinToggleBtn", "SPIN", 64.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_spin_btn.focus_mode = Control.FOCUS_NONE
	_spin_btn.pressed.connect(_on_spin_pressed)
	cam_row.add_child(_spin_btn)
	_ui_layer.register_button(_spin_btn, BroadcastButtonLayer.Kind.CORNER_KEYCAP, false)

	_sandbox_btn = _make_touch_button("DevSandboxBtn", "[F4]", 52.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_sandbox_btn.tooltip_text = "Court Showcase (F4)"
	_sandbox_btn.focus_mode = Control.FOCUS_NONE
	_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	cam_row.add_child(_sandbox_btn)
	_ui_layer.register_button(_sandbox_btn, BroadcastButtonLayer.Kind.CORNER_KEYCAP, false)


func _build_right_concrete_rail() -> void:
	# Sleek ~39% translucent dark concrete/arena-slate rail (#12161E @ 91%)
	_right_rail = _make_padded_box("ConcreteScoreboardRail", 14, 14, 10, 10)
	_right_rail.anchor_left = 0.605
	_right_rail.anchor_right = 1.0
	_right_rail.anchor_top = 0.0
	_right_rail.anchor_bottom = 1.0
	_right_rail.offset_left = 0.0
	_right_rail.offset_right = -10.0
	_right_rail.offset_top = 10.0
	_right_rail.offset_bottom = -10.0
	_right_rail.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_right_rail)

	var rail_accent: Color = BroadcastTheme.resolve_rail_accent(_accent_color)
	_ui_layer.register_panel(
		_right_rail,
		BroadcastTheme.COLOR_RAIL_BG,
		BroadcastTheme.COLOR_RAIL_BORDER,
		1.0,
		3.0,
		rail_accent
	)

	var body_vbox: VBoxContainer = VBoxContainer.new()
	body_vbox.name = "RailBodyVBox"
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 6)
	_right_rail.add_child(body_vbox)

	# 1) Compact 4-Step Scoreboard Rail Tabs ([LB] 1 ID | 2 VITALS | 3 BUILD | 4 LOOK [RB])
	var tabs_row: HBoxContainer = HBoxContainer.new()
	tabs_row.name = "StepTabsRow"
	tabs_row.add_theme_constant_override("separation", 4)
	body_vbox.add_child(tabs_row)

	var lb_hint: Label = Label.new()
	lb_hint.text = "LB"
	lb_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb_hint.add_theme_font_size_override("font_size", 10)
	lb_hint.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_DIM)
	tabs_row.add_child(lb_hint)

	_step_buttons.clear()
	for i: int in range(STEP_COUNT):
		var sbtn: Button = _make_touch_button("StepTab_%d" % i, STEP_TAB_LABELS[i], 88.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(_on_step_tab_pressed.bind(i))
		tabs_row.add_child(sbtn)
		_ui_layer.register_button(sbtn, BroadcastButtonLayer.Kind.RAIL_TAB, i == 0)
		_step_buttons.append(sbtn)

	var rb_hint: Label = Label.new()
	rb_hint.text = "RB"
	rb_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rb_hint.add_theme_font_size_override("font_size", 10)
	rb_hint.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_DIM)
	tabs_row.add_child(rb_hint)

	# 2) Single Clean In-World LED Step Header + Right Scoreboard Badge
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.name = "RailHeaderRow"
	title_row.add_theme_constant_override("separation", 8)
	body_vbox.add_child(title_row)

	var title_col: VBoxContainer = VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	title_row.add_child(title_col)

	_step_title_led = LedGlyphLabel.new()
	_step_title_led.name = "StepTitleLed"
	_step_title_led.text = STEP_LED_TITLES[0]
	_step_title_led.pixel_size = 3
	_step_title_led.dot_gap = 1
	_step_title_led.glyph_color = BroadcastTheme.COLOR_CHALK_WHITE
	title_col.add_child(_step_title_led)

	_step_tagline_label = Label.new()
	_step_tagline_label.name = "StepTaglineLabel"
	_step_tagline_label.text = STEP_TAGLINES[0]
	_step_tagline_label.add_theme_font_size_override("font_size", 11)
	_step_tagline_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	title_col.add_child(_step_tagline_label)

	_step_badge_led = LedGlyphLabel.new()
	_step_badge_led.name = "StepBadgeLed"
	_step_badge_led.text = "#7"
	_step_badge_led.pixel_size = 2
	_step_badge_led.dot_gap = 0
	_step_badge_led.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_step_badge_led.glyph_color = rail_accent
	_step_badge_led.custom_minimum_size = Vector2(96.0, 22.0)
	title_row.add_child(_step_badge_led)

	# Seeded chalk-stroke rule under rail header
	_header_chalk_rule = Control.new()
	_header_chalk_rule.name = "HeaderChalkRule"
	_header_chalk_rule.custom_minimum_size = Vector2(0.0, 4.0)
	_header_chalk_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(_header_chalk_rule)
	_ui_layer.register_chalk_rule(_header_chalk_rule, Color(0.95, 0.94, 0.91, 0.34), 2.0, 107)

	# 3) Step Content Stack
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

	# 4) Inline Unspent Points Lock-In Guard Banner
	_unspent_warning_host = _make_padded_box("UnspentPointsWarningBanner", 10, 8, 5, 5)
	_unspent_warning_host.visible = false
	body_vbox.add_child(_unspent_warning_host)
	_ui_layer.register_panel(
		_unspent_warning_host,
		Color("#2A1318"),
		Color("#8E2A36"),
		1.0,
		4.0,
		BroadcastTheme.COLOR_SCORE_WARN
	)

	var warn_row: HBoxContainer = HBoxContainer.new()
	warn_row.add_theme_constant_override("separation", 6)
	_unspent_warning_host.add_child(warn_row)

	_unspent_warning_label = Label.new()
	_unspent_warning_label.name = "UnspentWarningLabel"
	_unspent_warning_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unspent_warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unspent_warning_label.add_theme_font_size_override("font_size", 11)
	_unspent_warning_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_unspent_warning_label.clip_text = true
	warn_row.add_child(_unspent_warning_label)

	_auto_spend_btn = _make_touch_button("AutoSpendBtn", "AUTO-SPEND", 106.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_auto_spend_btn.pressed.connect(_on_auto_spend_pressed)
	warn_row.add_child(_auto_spend_btn)
	_ui_layer.register_button(_auto_spend_btn, BroadcastButtonLayer.Kind.RAIL_CTA, false)

	_goto_step3_btn = _make_touch_button("GotoStep3Btn", "TO BUILD", 78.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_goto_step3_btn.pressed.connect(_on_goto_step3_pressed)
	warn_row.add_child(_goto_step3_btn)
	_ui_layer.register_button(_goto_step3_btn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)

	# 5) Bottom Navigation Footer
	_footer_chalk_rule = Control.new()
	_footer_chalk_rule.name = "FooterChalkRule"
	_footer_chalk_rule.custom_minimum_size = Vector2(0.0, 4.0)
	_footer_chalk_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(_footer_chalk_rule)
	_ui_layer.register_chalk_rule(_footer_chalk_rule, Color(0.95, 0.94, 0.91, 0.24), 1.5, 313)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.name = "BuilderFooter"
	footer.add_theme_constant_override("separation", 8)
	body_vbox.add_child(footer)
	_footer_bar = footer

	_back_btn = _make_touch_button("BackStepBtn", "BACK", 88.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
	_back_btn.pressed.connect(_on_back_action)
	footer.add_child(_back_btn)
	_ui_layer.register_button(_back_btn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)

	_footer_hint_label = Label.new()
	_footer_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_hint_label.add_theme_font_size_override("font_size", 10)
	_footer_hint_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_DIM)
	footer.add_child(_footer_hint_label)

	_next_btn = _make_touch_button("NextStepBtn", "NEXT  >", 152.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 13)
	_next_btn.pressed.connect(_on_next_or_lock_in_pressed)
	footer.add_child(_next_btn)
	_ui_layer.register_button(_next_btn, BroadcastButtonLayer.Kind.RAIL_CTA, false)


func _build_step1_identity(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step1Identity"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 14)
	parent.add_child(vbox)

	# First Name & Last Name + NPC-collision-free RANDOMIZE
	var name_sec: VBoxContainer = VBoxContainer.new()
	name_sec.add_theme_constant_override("separation", 6)
	vbox.add_child(name_sec)
	name_sec.add_child(_make_section_label("PLAYER NAME"))

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	name_sec.add_child(name_row)

	_first_name_edit = LineEdit.new()
	_first_name_edit.name = "FirstNameEdit"
	_first_name_edit.text = _first_name
	_first_name_edit.placeholder_text = DEFAULT_FIRST_NAME
	_first_name_edit.max_length = MAX_NAME_CHARS
	_first_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_first_name_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_first_name_edit.focus_mode = Control.FOCUS_ALL
	_first_name_edit.text_changed.connect(_on_first_name_changed)
	name_row.add_child(_first_name_edit)

	_last_name_edit = LineEdit.new()
	_last_name_edit.name = "LastNameEdit"
	_last_name_edit.text = _last_name
	_last_name_edit.placeholder_text = DEFAULT_LAST_NAME
	_last_name_edit.max_length = MAX_NAME_CHARS
	_last_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_last_name_edit.custom_minimum_size = Vector2(0.0, 44.0)
	_last_name_edit.focus_mode = Control.FOCUS_ALL
	_last_name_edit.text_changed.connect(_on_last_name_changed)
	name_row.add_child(_last_name_edit)

	_randomize_btn = _make_touch_button("RandomizeNameBtn", "RANDOMIZE", 96.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_randomize_btn.pressed.connect(_on_randomize_name_pressed)
	name_row.add_child(_randomize_btn)
	_ui_layer.register_button(_randomize_btn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)

	# Compact L/R Shooting Hand Toggle
	var hand_sec: VBoxContainer = VBoxContainer.new()
	hand_sec.add_theme_constant_override("separation", 6)
	vbox.add_child(hand_sec)
	hand_sec.add_child(_make_section_label("SHOOTING HAND"))

	var hand_row: HBoxContainer = HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 8)
	hand_sec.add_child(hand_row)

	_hand_buttons.clear()
	var hand_labels: PackedStringArray = ["RIGHT", "LEFT"]
	for h_idx: int in range(2):
		var hbtn: Button = _make_touch_button("HandBtn_%d" % h_idx, hand_labels[h_idx], 110.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 12)
		hbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbtn.pressed.connect(_on_handedness_selected.bind(h_idx))
		hand_row.add_child(hbtn)
		_ui_layer.register_button(hbtn, BroadcastButtonLayer.Kind.RAIL_CHIP, h_idx == 0)
		_hand_buttons.append(hbtn)

	# Clean < #7 > Jersey Number Scoreboard Stepper + Quick Favorite Numbers
	var jersey_sec: VBoxContainer = VBoxContainer.new()
	jersey_sec.add_theme_constant_override("separation", 8)
	vbox.add_child(jersey_sec)
	jersey_sec.add_child(_make_section_label("JERSEY NUMBER"))

	var j_step_row: HBoxContainer = HBoxContainer.new()
	j_step_row.add_theme_constant_override("separation", 8)
	jersey_sec.add_child(j_step_row)

	_jersey_prev_btn = _make_touch_button("JerseyPrevBtn", "<", 62.0, 52.0, 16)
	_jersey_prev_btn.pressed.connect(_on_jersey_stepped.bind(-1))
	j_step_row.add_child(_jersey_prev_btn)
	_ui_layer.register_button(_jersey_prev_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	var j_val_host: MarginContainer = _make_padded_box("JerseyLedSlab", 10, 10, 8, 8)
	j_val_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	j_val_host.custom_minimum_size = Vector2(120.0, 52.0)
	j_step_row.add_child(j_val_host)
	_ui_layer.register_panel(j_val_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0)

	_jersey_value_led = LedGlyphLabel.new()
	_jersey_value_led.name = "JerseyValueLed"
	_jersey_value_led.text = "#7"
	_jersey_value_led.pixel_size = 4
	_jersey_value_led.dot_gap = 1
	_jersey_value_led.show_unlit_matrix = true
	_jersey_value_led.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jersey_value_led.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_jersey_value_led.size_flags_vertical = Control.SIZE_EXPAND_FILL
	j_val_host.add_child(_jersey_value_led)

	_jersey_next_btn = _make_touch_button("JerseyNextBtn", ">", 62.0, 52.0, 16)
	_jersey_next_btn.pressed.connect(_on_jersey_stepped.bind(1))
	j_step_row.add_child(_jersey_next_btn)
	_ui_layer.register_button(_jersey_next_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	var quick_row: HBoxContainer = HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 4)
	jersey_sec.add_child(quick_row)

	_quick_jersey_buttons.clear()
	for q_str: String in QUICK_JERSEY_NUMBERS:
		var qbtn: Button = _make_touch_button("QuickJersey_%s" % q_str, "#%s" % q_str, 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.pressed.connect(_on_quick_jersey_pressed.bind(q_str))
		quick_row.add_child(qbtn)
		_ui_layer.register_button(qbtn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)
		_quick_jersey_buttons.append(qbtn)

	# Subtle clean nameplate slab anchoring lower Step 1 without verbose explainer clutter
	_identity_tag_host = _make_padded_box("IdentityTagSlab", 12, 12, 10, 10)
	vbox.add_child(_identity_tag_host)

	_identity_tag_label = Label.new()
	_identity_tag_label.name = "IdentityTagLabel"
	_identity_tag_label.add_theme_font_size_override("font_size", 12)
	_identity_tag_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	_identity_tag_label.clip_text = true
	_identity_tag_host.add_child(_identity_tag_label)

	_step_focus_rows[STEP_IDENTITY] = [
		[_first_name_edit, _last_name_edit, _randomize_btn],
		_hand_buttons.duplicate(),
		[_jersey_prev_btn, _jersey_next_btn],
		_quick_jersey_buttons.duplicate(),
	]
	return vbox


func _build_step2_vitals(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step2Vitals"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 8)
	parent.add_child(vbox)

	# Position Strip (PG - C)
	var pos_row: HBoxContainer = HBoxContainer.new()
	pos_row.add_theme_constant_override("separation", 5)
	vbox.add_child(pos_row)

	_pos_buttons.clear()
	for p_i: int in range(MyPlayerBuildCalc.POSITION_CODES.size()):
		var pbtn: Button = _make_touch_button("PosBtn_%s" % MyPlayerBuildCalc.POSITION_CODES[p_i], MyPlayerBuildCalc.POSITION_CODES[p_i], 58.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 13)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_position_selected.bind(p_i))
		pos_row.add_child(pbtn)
		_ui_layer.register_button(pbtn, BroadcastButtonLayer.Kind.RAIL_CHIP, p_i == 0)
		_pos_buttons.append(pbtn)

	# Height < - / + > Stepper
	var h_row: HBoxContainer = HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 6)
	vbox.add_child(h_row)
	h_row.add_child(_make_row_key_label("HEIGHT", 84.0))
	_height_minus_btn = _make_touch_button("HeightMinusBtn", "<", 48.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_height_minus_btn.pressed.connect(_on_height_stepped.bind(-1))
	h_row.add_child(_height_minus_btn)
	_ui_layer.register_button(_height_minus_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)
	_height_value_label = _make_value_readout_box(h_row, "HeightValHost")
	_height_plus_btn = _make_touch_button("HeightPlusBtn", ">", 48.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_height_plus_btn.pressed.connect(_on_height_stepped.bind(1))
	h_row.add_child(_height_plus_btn)
	_ui_layer.register_button(_height_plus_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	# Weight < -5 / -1 / +1 / +5 > Stepper
	var w_row: HBoxContainer = HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 4)
	vbox.add_child(w_row)
	w_row.add_child(_make_row_key_label("WEIGHT", 84.0))
	_weight_minus5_btn = _make_touch_button("WeightMinus5Btn", "-5", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_weight_minus5_btn.pressed.connect(_on_weight_stepped.bind(-5))
	w_row.add_child(_weight_minus5_btn)
	_ui_layer.register_button(_weight_minus5_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)
	_weight_minus1_btn = _make_touch_button("WeightMinus1Btn", "-", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_weight_minus1_btn.pressed.connect(_on_weight_stepped.bind(-1))
	w_row.add_child(_weight_minus1_btn)
	_ui_layer.register_button(_weight_minus1_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)
	_weight_value_label = _make_value_readout_box(w_row, "WeightValHost")
	_weight_plus1_btn = _make_touch_button("WeightPlus1Btn", "+", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_weight_plus1_btn.pressed.connect(_on_weight_stepped.bind(1))
	w_row.add_child(_weight_plus1_btn)
	_ui_layer.register_button(_weight_plus1_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)
	_weight_plus5_btn = _make_touch_button("WeightPlus5Btn", "+5", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_weight_plus5_btn.pressed.connect(_on_weight_stepped.bind(5))
	w_row.add_child(_weight_plus5_btn)
	_ui_layer.register_button(_weight_plus5_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	# Wingspan < - / + > Stepper
	var ws_row: HBoxContainer = HBoxContainer.new()
	ws_row.add_theme_constant_override("separation", 6)
	vbox.add_child(ws_row)
	ws_row.add_child(_make_row_key_label("WINGSPAN", 84.0))
	_wingspan_minus_btn = _make_touch_button("WingspanMinusBtn", "<", 48.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_wingspan_minus_btn.pressed.connect(_on_wingspan_stepped.bind(-1))
	ws_row.add_child(_wingspan_minus_btn)
	_ui_layer.register_button(_wingspan_minus_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)
	_wingspan_value_label = _make_value_readout_box(ws_row, "WingspanValHost")
	_wingspan_plus_btn = _make_touch_button("WingspanPlusBtn", ">", 48.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_wingspan_plus_btn.pressed.connect(_on_wingspan_stepped.bind(1))
	ws_row.add_child(_wingspan_plus_btn)
	_ui_layer.register_button(_wingspan_plus_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	# Body Type < - / + > Stepper
	var bt_row: HBoxContainer = HBoxContainer.new()
	bt_row.add_theme_constant_override("separation", 6)
	vbox.add_child(bt_row)
	bt_row.add_child(_make_row_key_label("BODY TYPE", 84.0))
	_body_minus_btn = _make_touch_button("BodyMinusBtn", "<", 48.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_body_minus_btn.pressed.connect(_on_body_stepped.bind(-1))
	bt_row.add_child(_body_minus_btn)
	_ui_layer.register_button(_body_minus_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)
	_body_value_label = _make_value_readout_box(bt_row, "BodyValHost")
	_body_plus_btn = _make_touch_button("BodyPlusBtn", ">", 48.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_body_plus_btn.pressed.connect(_on_body_stepped.bind(1))
	bt_row.add_child(_body_plus_btn)
	_ui_layer.register_button(_body_plus_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	# Single-_draw() 2-column live cap preview grid with emerald/red deltas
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
		[_body_minus_btn, _body_plus_btn],
	]
	return vbox


func _build_step3_build(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step3Build"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 5)
	parent.add_child(vbox)

	# 1) Compact Position-Aware Archetype Selector (< Template Name > + 8 indicator pips + ±1/±5 & RESET)
	var arch_row: HBoxContainer = HBoxContainer.new()
	arch_row.name = "ArchetypeStepperRow"
	arch_row.add_theme_constant_override("separation", 4)
	vbox.add_child(arch_row)

	_arch_prev_btn = _make_touch_button("ArchPrevBtn", "<", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_arch_prev_btn.pressed.connect(_on_template_stepped.bind(-1))
	arch_row.add_child(_arch_prev_btn)
	_ui_layer.register_button(_arch_prev_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	var arch_val_host: MarginContainer = _make_padded_box("ArchValHost", 8, 8, 4, 4)
	arch_val_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_val_host.custom_minimum_size = Vector2(140.0, BroadcastTheme.MIN_TOUCH_HEIGHT)
	arch_row.add_child(arch_val_host)
	_ui_layer.register_panel(arch_val_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0)

	var arch_val_col: VBoxContainer = VBoxContainer.new()
	arch_val_col.alignment = BoxContainer.ALIGNMENT_CENTER
	arch_val_col.add_theme_constant_override("separation", 4)
	arch_val_host.add_child(arch_val_col)

	_arch_value_label = Label.new()
	_arch_value_label.name = "ArchValueLabel"
	_arch_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arch_value_label.add_theme_font_size_override("font_size", 12)
	_arch_value_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_arch_value_label.clip_text = true
	arch_val_col.add_child(_arch_value_label)

	_arch_pips_slot = Control.new()
	_arch_pips_slot.name = "ArchPipsSlot"
	_arch_pips_slot.custom_minimum_size = Vector2(88.0, 5.0)
	_arch_pips_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arch_val_col.add_child(_arch_pips_slot)
	_ui_layer.register_pips_slot(_arch_pips_slot, 8, 0)

	_arch_next_btn = _make_touch_button("ArchNextBtn", ">", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_arch_next_btn.pressed.connect(_on_template_stepped.bind(1))
	arch_row.add_child(_arch_next_btn)
	_ui_layer.register_button(_arch_next_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	_step_size_btn = _make_touch_button("StepSizeToggleBtn", "±1", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_step_size_btn.pressed.connect(_on_stat_step_size_toggled)
	arch_row.add_child(_step_size_btn)
	_ui_layer.register_button(_step_size_btn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)

	_reset_build_btn = _make_touch_button("ResetBuildBtn", "RST", 46.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
	_reset_build_btn.pressed.connect(_on_reset_build_pressed)
	arch_row.add_child(_reset_build_btn)
	_ui_layer.register_button(_reset_build_btn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)

	# 2) Bold Scoreboard OVR & Build Name + SHADES OF Slab
	_build_summary_host = _make_padded_box("BuildSummarySlab", 10, 10, 7, 7)
	vbox.add_child(_build_summary_host)

	var sum_row: HBoxContainer = HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 12)
	_build_summary_host.add_child(sum_row)

	var ovr_col: VBoxContainer = VBoxContainer.new()
	ovr_col.alignment = BoxContainer.ALIGNMENT_CENTER
	ovr_col.custom_minimum_size = Vector2(54.0, 0.0)
	ovr_col.add_theme_constant_override("separation", 2)
	sum_row.add_child(ovr_col)

	_build_ovr_led = LedGlyphLabel.new()
	_build_ovr_led.name = "BuildOvrLed"
	_build_ovr_led.text = "74"
	_build_ovr_led.pixel_size = 4
	_build_ovr_led.dot_gap = 1
	_build_ovr_led.show_unlit_matrix = true
	_build_ovr_led.unlit_dot_color = Color(0.95, 0.94, 0.91, 0.045)
	_build_ovr_led.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_ovr_led.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ovr_col.add_child(_build_ovr_led)

	var ovr_cap: Label = Label.new()
	ovr_cap.text = "OVR"
	ovr_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ovr_cap.add_theme_font_size_override("font_size", 9)
	ovr_cap.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	ovr_col.add_child(ovr_cap)

	var info_col: VBoxContainer = VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", 2)
	sum_row.add_child(info_col)

	_build_name_label = Label.new()
	_build_name_label.name = "BuildNameLabel"
	_build_name_label.add_theme_font_size_override("font_size", 14)
	_build_name_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_build_name_label.clip_text = true
	info_col.add_child(_build_name_label)

	_build_meta_label = Label.new()
	_build_meta_label.name = "BuildMetaLabel"
	_build_meta_label.add_theme_font_size_override("font_size", 10)
	_build_meta_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	_build_meta_label.clip_text = true
	info_col.add_child(_build_meta_label)

	_shades_of_label = Label.new()
	_shades_of_label.name = "ShadesOfLabel"
	_shades_of_label.add_theme_font_size_override("font_size", 11)
	_shades_of_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_shades_of_label.clip_text = true
	info_col.add_child(_shades_of_label)

	# 3) Clean Single-Pass 8 Attribute Rows (44px touch targets, bars batched in _ui_layer)
	var stats_box: VBoxContainer = VBoxContainer.new()
	stats_box.name = "RatingsRowsBox"
	stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_box.add_theme_constant_override("separation", 2)
	vbox.add_child(stats_box)

	var step3_rows: Array = [
		[_arch_prev_btn, _arch_next_btn, _step_size_btn, _reset_build_btn],
	]

	_stat_bar_slots.clear()
	_stat_value_slots.clear()
	_stat_minus_btns.clear()
	_stat_plus_btns.clear()

	for key: String in PlayerData.RATING_KEYS:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "StatRow_%s" % key
		row.add_theme_constant_override("separation", 5)
		stats_box.add_child(row)

		# Batched inside _ui_layer's single font-atlas text pass (saves 15 GL draw calls on Step 3!)
		var k_slot: Control = Control.new()
		k_slot.name = "StatKeySlot_%s" % key
		k_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k_slot.custom_minimum_size = Vector2(74.0, 20.0)
		k_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(k_slot)
		_ui_layer.register_text_slot(
			k_slot,
			MyPlayerBuildCalc.RATING_LABELS[key],
			11,
			BroadcastTheme.COLOR_CHALK_MUTED,
			HORIZONTAL_ALIGNMENT_LEFT
		)

		var m_btn: Button = _make_touch_button("Stat_%s_Minus" % key, "-1", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		m_btn.pressed.connect(_on_stat_stepper_pressed.bind(key, -1))
		row.add_child(m_btn)
		_ui_layer.register_button(m_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

		var bar_slot: Control = Control.new()
		bar_slot.name = "CapBarSlot_%s" % key
		bar_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_slot.custom_minimum_size = Vector2(90.0, 20.0)
		bar_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar_slot)
		_ui_layer.register_bar_slot(bar_slot, 50, 85, 48)

		var val_slot: Control = Control.new()
		val_slot.name = "StatValSlot_%s" % key
		val_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_slot.custom_minimum_size = Vector2(46.0, 20.0)
		val_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(val_slot)
		_ui_layer.register_text_slot(
			val_slot,
			"50/85",
			11,
			BroadcastTheme.COLOR_CHALK_WHITE,
			HORIZONTAL_ALIGNMENT_RIGHT
		)

		var p_btn: Button = _make_touch_button("Stat_%s_Plus" % key, "+1", 44.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 11)
		p_btn.pressed.connect(_on_stat_stepper_pressed.bind(key, 1))
		row.add_child(p_btn)
		_ui_layer.register_button(p_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

		_stat_bar_slots[key] = bar_slot
		_stat_value_slots[key] = val_slot
		_stat_minus_btns[key] = m_btn
		_stat_plus_btns[key] = p_btn
		step3_rows.append([m_btn, p_btn])

	_step_focus_rows[STEP_BUILD] = step3_rows
	return vbox


func _build_step4_appearance(parent: Control) -> Control:
	# Look-first Appearance panel: pure visual skin swatches (zero S1-S10 text stamped on boxes!)
	# + 6 clean live < Option > steppers so you judge every change directly on the 60% 3D model!
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "Step4Appearance"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 10)
	parent.add_child(vbox)

	# 1) Pure Visual 10-Tone Skin Swatch Strip (ZERO S1-S10 text!)
	var skin_sec: VBoxContainer = VBoxContainer.new()
	skin_sec.add_theme_constant_override("separation", 5)
	vbox.add_child(skin_sec)
	skin_sec.add_child(_make_section_label("SKIN TONE"))

	var skin_row: HBoxContainer = HBoxContainer.new()
	skin_row.add_theme_constant_override("separation", 4)
	skin_sec.add_child(skin_row)

	_skin_buttons.clear()
	for s_i: int in range(BodyTypeData.SKIN_SWATCHES.size()):
		var sbtn: Button = _make_touch_button("SkinSwatch_%d" % s_i, "", 36.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 10)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(_on_skin_selected.bind(s_i))
		skin_row.add_child(sbtn)
		_ui_layer.register_button(sbtn, BroadcastButtonLayer.Kind.RAIL_SWATCH, s_i == _skin_swatch_idx, BodyTypeData.SKIN_SWATCHES[s_i])
		_skin_buttons.append(sbtn)

	# 2) Clean Live < Option > Steppers (Hair, Headband, Arm Sleeve, Leg Gear, Socks, Kicks)
	var hair_pair: Array = _make_option_stepper_row(vbox, "HAIR", "Hair", _on_hair_stepped)
	_hair_prev_btn = hair_pair[0] as Button
	_hair_value_label = hair_pair[1] as Label
	_hair_next_btn = hair_pair[2] as Button

	var hb_pair: Array = _make_option_stepper_row(vbox, "HEADBAND", "Headband", _on_headband_stepped)
	_headband_prev_btn = hb_pair[0] as Button
	_headband_value_label = hb_pair[1] as Label
	_headband_next_btn = hb_pair[2] as Button

	var sl_pair: Array = _make_option_stepper_row(vbox, "ARM SLEEVE", "Sleeve", _on_sleeve_stepped)
	_sleeve_prev_btn = sl_pair[0] as Button
	_sleeve_value_label = sl_pair[1] as Label
	_sleeve_next_btn = sl_pair[2] as Button

	var lg_pair: Array = _make_option_stepper_row(vbox, "LEG GEAR", "LegGear", _on_leg_gear_stepped)
	_leg_prev_btn = lg_pair[0] as Button
	_leg_value_label = lg_pair[1] as Label
	_leg_next_btn = lg_pair[2] as Button

	var sk_pair: Array = _make_option_stepper_row(vbox, "SOCKS", "Socks", _on_socks_stepped)
	_socks_prev_btn = sk_pair[0] as Button
	_socks_value_label = sk_pair[1] as Label
	_socks_next_btn = sk_pair[2] as Button

	# Kicks Stepper Row with live two-tone colorway preview swatch inside the readout box
	var kick_row: HBoxContainer = HBoxContainer.new()
	kick_row.add_theme_constant_override("separation", 6)
	vbox.add_child(kick_row)
	kick_row.add_child(_make_row_key_label("KICKS", 90.0))

	_shoe_prev_btn = _make_touch_button("ShoePrevBtn", "<", 46.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_shoe_prev_btn.pressed.connect(_on_shoe_stepped.bind(-1))
	kick_row.add_child(_shoe_prev_btn)
	_ui_layer.register_button(_shoe_prev_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	var shoe_val_host: MarginContainer = _make_padded_box("ShoeValHost", 10, 10, 4, 4)
	shoe_val_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shoe_val_host.custom_minimum_size = Vector2(120.0, BroadcastTheme.MIN_TOUCH_HEIGHT)
	kick_row.add_child(shoe_val_host)
	_ui_layer.register_panel(shoe_val_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0)

	var shoe_inner: HBoxContainer = HBoxContainer.new()
	shoe_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	shoe_inner.add_theme_constant_override("separation", 8)
	shoe_val_host.add_child(shoe_inner)

	_shoe_preview_slot = Control.new()
	_shoe_preview_slot.name = "ShoeColorPreview"
	_shoe_preview_slot.custom_minimum_size = Vector2(22.0, 20.0)
	_shoe_preview_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shoe_preview_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shoe_inner.add_child(_shoe_preview_slot)
	_ui_layer.register_shoe_preview(_shoe_preview_slot, SHOE_UPPER_COLORS[0], SHOE_ACCENT_COLORS[0])

	_shoe_value_label = Label.new()
	_shoe_value_label.name = "ShoeValueLabel"
	_shoe_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shoe_value_label.add_theme_font_size_override("font_size", 12)
	_shoe_value_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	shoe_inner.add_child(_shoe_value_label)

	_shoe_next_btn = _make_touch_button("ShoeNextBtn", ">", 46.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	_shoe_next_btn.pressed.connect(_on_shoe_stepped.bind(1))
	kick_row.add_child(_shoe_next_btn)
	_ui_layer.register_button(_shoe_next_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	_step_focus_rows[STEP_APPEARANCE] = [
		_skin_buttons.duplicate(),
		[_hair_prev_btn, _hair_next_btn],
		[_headband_prev_btn, _headband_next_btn],
		[_sleeve_prev_btn, _sleeve_next_btn],
		[_leg_prev_btn, _leg_next_btn],
		[_socks_prev_btn, _socks_next_btn],
		[_shoe_prev_btn, _shoe_next_btn],
	]
	return vbox


func _build_confirmation_card(parent: Control) -> Control:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "ConfirmCard"
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 10)
	vbox.visible = false
	parent.add_child(vbox)

	_confirm_header_host = _make_padded_box("ConfirmHeaderHost", 12, 12, 10, 10)
	vbox.add_child(_confirm_header_host)

	var hrow: HBoxContainer = HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 12)
	_confirm_header_host.add_child(hrow)

	var covr_col: VBoxContainer = VBoxContainer.new()
	covr_col.alignment = BoxContainer.ALIGNMENT_CENTER
	covr_col.custom_minimum_size = Vector2(56.0, 0.0)
	covr_col.add_theme_constant_override("separation", 2)
	hrow.add_child(covr_col)

	_confirm_ovr_led = LedGlyphLabel.new()
	_confirm_ovr_led.name = "ConfirmOvrLed"
	_confirm_ovr_led.text = "74"
	_confirm_ovr_led.pixel_size = 4
	_confirm_ovr_led.dot_gap = 1
	_confirm_ovr_led.show_unlit_matrix = true
	_confirm_ovr_led.unlit_dot_color = Color(0.95, 0.94, 0.91, 0.045)
	_confirm_ovr_led.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_ovr_led.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	covr_col.add_child(_confirm_ovr_led)

	var covr_sub: Label = Label.new()
	covr_sub.text = "OVR"
	covr_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	covr_sub.add_theme_font_size_override("font_size", 9)
	covr_sub.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	covr_col.add_child(covr_sub)

	var hcol: VBoxContainer = VBoxContainer.new()
	hcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_theme_constant_override("separation", 3)
	hrow.add_child(hcol)

	_confirm_name_label = Label.new()
	_confirm_name_label.add_theme_font_size_override("font_size", 15)
	_confirm_name_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_confirm_name_label.clip_text = true
	hcol.add_child(_confirm_name_label)

	_confirm_build_label = Label.new()
	_confirm_build_label.add_theme_font_size_override("font_size", 13)
	_confirm_build_label.add_theme_color_override("font_color", BroadcastTheme.resolve_rail_accent(_accent_color))
	_confirm_build_label.clip_text = true
	hcol.add_child(_confirm_build_label)

	_confirm_vitals_label = Label.new()
	_confirm_vitals_label.add_theme_font_size_override("font_size", 11)
	_confirm_vitals_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	_confirm_vitals_label.clip_text = true
	hcol.add_child(_confirm_vitals_label)

	_confirm_shades_label = Label.new()
	_confirm_shades_label.name = "ConfirmShadesOfLabel"
	_confirm_shades_label.add_theme_font_size_override("font_size", 11)
	_confirm_shades_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	_confirm_shades_label.clip_text = true
	hcol.add_child(_confirm_shades_label)

	# Compact 2-Column 8-Stat Summary (batched inside _ui_layer)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	vbox.add_child(grid)

	_confirm_stat_bar_slots.clear()
	_confirm_stat_labels.clear()
	for key: String in PlayerData.RATING_KEYS:
		var cell_row: HBoxContainer = HBoxContainer.new()
		cell_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell_row.add_theme_constant_override("separation", 5)
		grid.add_child(cell_row)

		var k_lbl: Label = _make_row_key_label(CapPreviewGrid.SHORT_LABELS[key], 46.0)
		k_lbl.add_theme_font_size_override("font_size", 11)
		cell_row.add_child(k_lbl)

		var bar_slot: Control = Control.new()
		bar_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar_slot.custom_minimum_size = Vector2(54.0, 20.0)
		cell_row.add_child(bar_slot)
		_ui_layer.register_bar_slot(bar_slot, 50, 85, 48)

		var v_lbl: Label = Label.new()
		v_lbl.custom_minimum_size = Vector2(40.0, 0.0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v_lbl.add_theme_font_size_override("font_size", 11)
		v_lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
		cell_row.add_child(v_lbl)

		_confirm_stat_bar_slots[key] = bar_slot
		_confirm_stat_labels[key] = v_lbl

	_confirm_gear_host = _make_padded_box("ConfirmGearHost", 10, 10, 8, 8)
	_confirm_gear_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_confirm_gear_host)
	_ui_layer.register_panel(_confirm_gear_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0)

	_confirm_gear_label = Label.new()
	_confirm_gear_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_gear_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_gear_label.add_theme_font_size_override("font_size", 11)
	_confirm_gear_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	_confirm_gear_host.add_child(_confirm_gear_label)

	_confirm_save_label = Label.new()
	_confirm_save_label.add_theme_font_size_override("font_size", 11)
	_confirm_save_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_SCORE_OK)
	vbox.add_child(_confirm_save_label)

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	vbox.add_child(act_row)

	_confirm_edit_btn = _make_touch_button("ConfirmEditBtn", "EDIT PLAYER", 120.0, 46.0, 12)
	_confirm_edit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_edit_btn.pressed.connect(_on_confirm_edit_again_pressed)
	act_row.add_child(_confirm_edit_btn)
	_ui_layer.register_button(_confirm_edit_btn, BroadcastButtonLayer.Kind.RAIL_CHIP, false)

	_confirm_sandbox_btn = _make_touch_button("ConfirmSandboxBtn", "COURT PREVIEW", 140.0, 46.0, 12)
	_confirm_sandbox_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	act_row.add_child(_confirm_sandbox_btn)
	_ui_layer.register_button(_confirm_sandbox_btn, BroadcastButtonLayer.Kind.RAIL_CTA, false)

	_confirm_focus_rows = [
		[_confirm_edit_btn, _confirm_sandbox_btn],
	]
	return vbox


func _wire_all_focus_chains() -> void:
	var header_ctrls: Array = []
	for sb: Button in _step_buttons:
		header_ctrls.append(sb)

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
	if _unspent_warning_host != null:
		_unspent_warning_host.visible = (not _showing_confirm_card) and _showing_unspent_warning and (get_points_remaining() > 0)
	if _footer_bar != null:
		_footer_bar.visible = not _showing_confirm_card
	if _footer_chalk_rule != null:
		_footer_chalk_rule.visible = not _showing_confirm_card
	_queue_layer_redraw()


func _apply_rail_styles() -> void:
	var rail_accent: Color = BroadcastTheme.resolve_rail_accent(_accent_color)
	if _ui_layer != null:
		_ui_layer.set_accent_color(_accent_color)
		if _hero_pill_host != null:
			_ui_layer.register_panel(_hero_pill_host, Color(0.071, 0.086, 0.118, 0.86), BroadcastTheme.COLOR_RAIL_BORDER, 1.0, 4.0, rail_accent)
		if _hero_ovr_host != null:
			_ui_layer.register_panel(_hero_ovr_host, BroadcastTheme.COLOR_SLATE_WELL, Color(rail_accent.r, rail_accent.g, rail_accent.b, 0.70), 1.0)
		if _right_rail != null:
			_ui_layer.register_panel(_right_rail, BroadcastTheme.COLOR_RAIL_BG, BroadcastTheme.COLOR_RAIL_BORDER, 1.0, 3.0, rail_accent)
		if _identity_tag_host != null:
			_ui_layer.register_panel(_identity_tag_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0, 3.0, rail_accent)
		if _build_summary_host != null:
			_ui_layer.register_panel(_build_summary_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0, 3.0, rail_accent)
		if _confirm_header_host != null:
			_ui_layer.register_panel(_confirm_header_host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0, 3.0, rail_accent)

	if _hero_brand_led != null:
		_hero_brand_led.glyph_color = rail_accent
	if _hero_ovr_led != null:
		_hero_ovr_led.glyph_color = rail_accent.lightened(0.08)
	if _build_ovr_led != null:
		_build_ovr_led.glyph_color = rail_accent.lightened(0.06)
	if _confirm_ovr_led != null:
		_confirm_ovr_led.glyph_color = rail_accent.lightened(0.06)
	if _confirm_build_label != null:
		_confirm_build_label.add_theme_color_override("font_color", rail_accent)
	if _jersey_value_led != null:
		_jersey_value_led.glyph_color = rail_accent
	if _first_name_edit != null:
		BroadcastTheme.style_line_edit_dark(_first_name_edit, _accent_color)
	if _last_name_edit != null:
		BroadcastTheme.style_line_edit_dark(_last_name_edit, _accent_color)
	_queue_layer_redraw()


func _refresh_all_ui() -> void:
	if not _ui_built:
		return
	var rail_accent: Color = BroadcastTheme.resolve_rail_accent(_accent_color)
	var remaining_pts: int = get_points_remaining()
	var cur_jersey: String = _get_jersey_string()

	# Rail step tabs
	for i: int in range(_step_buttons.size()):
		_ui_layer.update_button_state(_step_buttons[i], (not _showing_confirm_card) and (i == _current_step))

	# Left 60% Stage Scoreboard Pill
	if _hero_build_label != null and _build_identity != null:
		_hero_build_label.text = _build_identity.build_name.to_upper()
	if _hero_vitals_label != null:
		var sign_ws: String = "+" if _wingspan_delta_in >= 0 else ""
		_hero_vitals_label.text = "%s  ·  %s  ·  %d LB  ·  %s%d\"  ·  #%s" % [
			MyPlayerBuildCalc.get_position_code(_position),
			MyPlayerBuildCalc.format_height_imperial(_height_in),
			_weight_lbs,
			sign_ws,
			_wingspan_delta_in,
			cur_jersey,
		]
	if _hero_ovr_led != null:
		_hero_ovr_led.text = "%d" % _overall_rating

	# Rail Header & Footer
	if _showing_confirm_card:
		_step_title_led.text = "LOCKED IN"
		_step_tagline_label.text = "SALEM AVE  ·  READY TO TIP"
		_step_badge_led.text = "%d OVR" % _overall_rating
		_step_badge_led.glyph_color = BroadcastTheme.COLOR_SCORE_OK
	else:
		_step_title_led.text = STEP_LED_TITLES[_current_step]
		_step_tagline_label.text = STEP_TAGLINES[_current_step]
		if _current_step == STEP_BUILD:
			_step_badge_led.text = "PTS %d" % remaining_pts
			_step_badge_led.glyph_color = rail_accent if remaining_pts > 0 else BroadcastTheme.COLOR_SCORE_OK
		else:
			_step_badge_led.text = "%s #%s" % [MyPlayerBuildCalc.get_position_code(_position), cur_jersey]
			_step_badge_led.glyph_color = rail_accent

	if _unspent_warning_label != null:
		_unspent_warning_label.text = "%d UNSPENT PTS — SPEND BEFORE LOCK-IN" % remaining_pts

	if _back_btn != null:
		_back_btn.disabled = (_current_step == STEP_IDENTITY)
	if _next_btn != null:
		_next_btn.text = "LOCK IN" if _current_step == STEP_APPEARANCE else "NEXT  >"
	if _footer_hint_label != null:
		_footer_hint_label.text = "DRAG ORBIT  ·  2X TAP FLIP"

	# Step 1 refresh
	for h_i: int in range(_hand_buttons.size()):
		_ui_layer.update_button_state(_hand_buttons[h_i], int(_handedness) == h_i)
	if _jersey_value_led != null:
		_jersey_value_led.text = "#%s" % cur_jersey
	for q_i: int in range(_quick_jersey_buttons.size()):
		_ui_layer.update_button_state(_quick_jersey_buttons[q_i], QUICK_JERSEY_NUMBERS[q_i] == cur_jersey)
	if _identity_tag_label != null:
		var clean_first: String = _first_name.strip_edges() if not _first_name.strip_edges().is_empty() else DEFAULT_FIRST_NAME
		var clean_last: String = _last_name.strip_edges() if not _last_name.strip_edges().is_empty() else DEFAULT_LAST_NAME
		var hand_str: String = "LEFT" if _handedness == PlayerData.Handedness.LEFT else "RIGHT"
		_identity_tag_label.text = "%s \"%s\" %s  ·  #%s  ·  %s HAND" % [
			clean_first.to_upper(),
			PlayerData.PROTAGONIST_NICKNAME.to_upper(),
			clean_last.to_upper(),
			cur_jersey,
			hand_str,
		]

	# Step 2 refresh
	for p_i: int in range(_pos_buttons.size()):
		_ui_layer.update_button_state(_pos_buttons[p_i], int(_position) == p_i)
	if _height_value_label != null:
		_height_value_label.text = MyPlayerBuildCalc.format_height_full(_height_in)
	if _weight_value_label != null:
		_weight_value_label.text = "%d LB" % _weight_lbs
	if _wingspan_value_label != null:
		_wingspan_value_label.text = MyPlayerBuildCalc.format_wingspan(_height_in, _wingspan_delta_in)
	if _body_value_label != null:
		_body_value_label.text = BODY_LABELS[clampi(int(_body_type), 0, BODY_LABELS.size() - 1)]
	if _cap_preview_grid != null:
		var neutral_h: int = MyPlayerBuildCalc.get_default_height_in(_position)
		var neutral_w: int = MyPlayerBuildCalc.get_default_weight_lbs(_position, neutral_h)
		var neutral_caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(_position, neutral_h, neutral_w, 0)
		_cap_preview_grid.set_caps(_rating_caps, neutral_caps, _accent_color)

	# Step 3 refresh
	if _arch_value_label != null:
		if _selected_archetype.is_empty():
			_arch_value_label.text = "CUSTOM BUILD"
		elif not _active_templates.is_empty():
			var tmpl: MyPlayerBuildCalc.ArchetypeTemplate = _active_templates[clampi(_template_cursor, 0, _active_templates.size() - 1)]
			_arch_value_label.text = tmpl.label.to_upper()
	if _arch_pips_slot != null:
		var pip_idx: int = -1 if _selected_archetype.is_empty() else _template_cursor
		_ui_layer.update_pips_slot(_arch_pips_slot, maxi(1, _active_templates.size()), pip_idx)
	if _step_size_btn != null:
		_step_size_btn.text = "±%d" % _stat_step_size
		_ui_layer.update_button_state(_step_size_btn, _stat_step_size == 5)
	if _build_ovr_led != null:
		_build_ovr_led.text = "%d" % _overall_rating
	if _build_name_label != null and _build_identity != null:
		_build_name_label.text = _build_identity.build_name.to_upper()
	if _build_meta_label != null and _build_identity != null:
		_build_meta_label.text = "%s  ·  %s  ·  %d PTS LEFT" % [
			_build_identity.role_noun.to_upper(),
			_build_identity.signature_tag.to_upper(),
			remaining_pts,
		]
	if _shades_of_label != null:
		_shades_of_label.text = "SHADES OF: %s" % " · ".join(_shades_of)

	for key: String in PlayerData.RATING_KEYS:
		var val: int = _ratings[key]
		var cap: int = _rating_caps[key]
		var fl: int = _rating_floors[key]
		var bar_slot: Control = _stat_bar_slots.get(key, null)
		if bar_slot != null:
			_ui_layer.update_bar_slot(bar_slot, val, cap, fl)
		var v_slot: Control = _stat_value_slots.get(key, null)
		if v_slot != null:
			_ui_layer.update_text_slot(v_slot, "%d/%d" % [val, cap])
		var can_sub: bool = val > fl
		var can_add: bool = val < cap and remaining_pts > 0
		var m_btn: Button = _stat_minus_btns[key]
		var p_btn: Button = _stat_plus_btns[key]
		m_btn.text = "-%d" % _stat_step_size
		p_btn.text = "+%d" % _stat_step_size
		m_btn.disabled = not can_sub
		p_btn.disabled = not can_add

	# Step 4 refresh (pure visual swatches + live steppers)
	for s_i: int in range(_skin_buttons.size()):
		_ui_layer.update_button_state(_skin_buttons[s_i], s_i == _skin_swatch_idx, BodyTypeData.SKIN_SWATCHES[s_i])
	if _hair_value_label != null:
		_hair_value_label.text = HAIR_SHORT_LABELS[_hair_idx]
	if _headband_value_label != null:
		_headband_value_label.text = "ON" if _headband_on else "OFF"
	if _sleeve_value_label != null:
		_sleeve_value_label.text = SLEEVE_LABELS[_sleeve_mode]
	if _leg_value_label != null:
		_leg_value_label.text = LEG_GEAR_LABELS[_leg_gear_mode]
	if _socks_value_label != null:
		_socks_value_label.text = "MISMATCHED" if _mismatched_socks_on else "MATCHING"
	if _shoe_value_label != null:
		_shoe_value_label.text = SHOE_LABELS[_shoe_preset_idx]
	if _shoe_preview_slot != null:
		var sh_up: Color = rail_accent if _shoe_preset_idx == 0 else SHOE_UPPER_COLORS[_shoe_preset_idx]
		var sh_ac: Color = BroadcastTheme.COLOR_CHALK_WHITE if _shoe_preset_idx == 0 else SHOE_ACCENT_COLORS[_shoe_preset_idx]
		_ui_layer.update_shoe_preview(_shoe_preview_slot, sh_up, sh_ac)

	_queue_layer_redraw()


func _refresh_confirmation_card(player: PlayerData) -> void:
	if _confirm_ovr_led != null:
		_confirm_ovr_led.text = "%d" % _overall_rating
	if _confirm_name_label != null:
		var hand_str: String = "R" if player.handedness == PlayerData.Handedness.RIGHT else "L"
		_confirm_name_label.text = "%s \"%s\"  #%s  (%s)" % [
			player.display_name.to_upper(),
			player.nickname.to_upper(),
			player.jersey_number,
			hand_str,
		]
	if _confirm_build_label != null:
		_confirm_build_label.text = player.build_name.to_upper()
	if _confirm_vitals_label != null:
		var body_str: String = BODY_LABELS[clampi(int(player.body_type), 0, BODY_LABELS.size() - 1)]
		_confirm_vitals_label.text = "%s  ·  %s  ·  %d LB  ·  %s  ·  %s" % [
			MyPlayerBuildCalc.get_position_code(player.position),
			MyPlayerBuildCalc.format_height_imperial(_height_in),
			player.weight_lbs,
			MyPlayerBuildCalc.format_wingspan(_height_in, player.wingspan_delta_in),
			body_str,
		]
	if _confirm_shades_label != null:
		_confirm_shades_label.text = "SHADES OF: %s" % " · ".join(_shades_of)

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
		var gear_parts: PackedStringArray = PackedStringArray([HAIR_SHORT_LABELS[_hair_idx]])
		if _headband_on:
			gear_parts.append("HEADBAND")
		if _sleeve_mode > 0:
			gear_parts.append(SLEEVE_LABELS[_sleeve_mode])
		if _leg_gear_mode > 0:
			gear_parts.append(LEG_GEAR_LABELS[_leg_gear_mode])
		if _mismatched_socks_on:
			gear_parts.append("MISMATCH SOCKS")
		gear_parts.append("%s KICKS" % SHOE_LABELS[_shoe_preset_idx])
		_confirm_gear_label.text = "GEAR: %s" % " · ".join(gear_parts)

	if _confirm_save_label != null:
		_confirm_save_label.text = "PROFILE SAVED" if _last_saved_ok else "PROFILE READY"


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


func _make_section_label(text_str: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_str
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	return lbl


func _make_row_key_label(text_str: String, min_w: float) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_str
	lbl.custom_minimum_size = Vector2(min_w, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
	return lbl


func _make_value_readout_box(parent_row: HBoxContainer, host_name: String) -> Label:
	var host: MarginContainer = _make_padded_box(host_name, 8, 8, 4, 4)
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.custom_minimum_size = Vector2(96.0, BroadcastTheme.MIN_TOUCH_HEIGHT)
	parent_row.add_child(host)
	_ui_layer.register_panel(host, BroadcastTheme.COLOR_SLATE_WELL, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER, 1.0)

	var lbl: Label = Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_WHITE)
	lbl.clip_text = true
	host.add_child(lbl)
	return lbl


func _make_option_stepper_row(
	parent_vbox: VBoxContainer,
	row_label: String,
	prefix: String,
	step_cb: Callable
) -> Array:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "%sRow" % prefix
	row.add_theme_constant_override("separation", 6)
	parent_vbox.add_child(row)
	row.add_child(_make_row_key_label(row_label, 90.0))

	var prev_btn: Button = _make_touch_button("%sPrevBtn" % prefix, "<", 46.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	prev_btn.pressed.connect(step_cb.bind(-1))
	row.add_child(prev_btn)
	_ui_layer.register_button(prev_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	var val_lbl: Label = _make_value_readout_box(row, "%sValHost" % prefix)

	var next_btn: Button = _make_touch_button("%sNextBtn" % prefix, ">", 46.0, BroadcastTheme.MIN_TOUCH_HEIGHT, 14)
	next_btn.pressed.connect(step_cb.bind(1))
	row.add_child(next_btn)
	_ui_layer.register_button(next_btn, BroadcastButtonLayer.Kind.RAIL_STEPPER, false)

	return [prev_btn, val_lbl, next_btn]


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
			if mb.pressed:
				_dragging_stage = true
				_drag_moved_px = 0.0
				if mb.double_click:
					flip_view_requested.emit()
					_dragging_stage = false
			else:
				_dragging_stage = false
				if _drag_moved_px < DOUBLE_TAP_MAX_DRIFT_PX:
					var now_ms: int = Time.get_ticks_msec()
					if (now_ms - _last_stage_tap_ms) <= DOUBLE_TAP_WINDOW_MS and mb.position.distance_to(_last_stage_tap_pos) <= DOUBLE_TAP_MAX_DRIFT_PX:
						flip_view_requested.emit()
						_last_stage_tap_ms = 0
					else:
						_last_stage_tap_ms = now_ms
						_last_stage_tap_pos = mb.position
	elif event is InputEventMouseMotion and _dragging_stage:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_drag_moved_px += mm.relative.length()
		orbit_drag_delta.emit(mm.relative.x * DRAG_ORBIT_SENSITIVITY)
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_drag_moved_px = 0.0
		elif _drag_moved_px < DOUBLE_TAP_MAX_DRIFT_PX:
			var now_ms_t: int = Time.get_ticks_msec()
			if (now_ms_t - _last_stage_tap_ms) <= DOUBLE_TAP_WINDOW_MS and st.position.distance_to(_last_stage_tap_pos) <= DOUBLE_TAP_MAX_DRIFT_PX:
				flip_view_requested.emit()
				_last_stage_tap_ms = 0
			else:
				_last_stage_tap_ms = now_ms_t
				_last_stage_tap_pos = st.position
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_drag_moved_px += sd.relative.length()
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
	reaction_requested.emit(&"react_hair_nod")


func _on_handedness_selected(hand_idx: int) -> void:
	_handedness = PlayerData.Handedness.LEFT if hand_idx == 1 else PlayerData.Handedness.RIGHT
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_dribble_pop")


func _on_jersey_stepped(delta: int) -> void:
	_jersey_index = posmod(_jersey_index + delta, 101)
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_hair_nod")


func _on_quick_jersey_pressed(jersey_str: String) -> void:
	_jersey_index = _jersey_string_to_index(jersey_str)
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_hair_nod")


func _on_position_selected(pos_idx: int) -> void:
	var new_pos: PlayerData.Position = clampi(pos_idx, 0, 4) as PlayerData.Position
	var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(new_pos)
	var next_h: int = _height_in
	if next_h < h_bounds.x or next_h > h_bounds.y:
		next_h = MyPlayerBuildCalc.get_default_height_in(new_pos)
	var w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(new_pos, next_h)
	var next_w: int = clampi(_weight_lbs, w_bounds.x, w_bounds.y)
	set_vitals_values(new_pos, next_h, next_w, _wingspan_delta_in, _body_type)
	reaction_requested.emit(&"react_dribble_pop")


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


func _on_body_stepped(delta: int) -> void:
	var next_idx: int = posmod(int(_body_type) + delta, 3)
	_body_type = next_idx as PlayerData.BodyBuild
	_refresh_all_ui()
	_emit_preview_update()


func _on_template_stepped(delta: int) -> void:
	if _active_templates.is_empty():
		return
	_template_cursor = posmod(_template_cursor + delta, _active_templates.size())
	select_archetype(_active_templates[_template_cursor].id)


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


func _on_hair_stepped(delta: int) -> void:
	_hair_idx = posmod(_hair_idx + delta, PlayerData.VALID_HAIR_STYLES.size())
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_hair_nod")


func _on_headband_stepped(_delta: int) -> void:
	_headband_on = not _headband_on
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_hair_nod")


func _on_sleeve_stepped(delta: int) -> void:
	_sleeve_mode = posmod(_sleeve_mode + delta, SLEEVE_LABELS.size())
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_dribble_pop")


func _on_leg_gear_stepped(delta: int) -> void:
	_leg_gear_mode = posmod(_leg_gear_mode + delta, LEG_GEAR_LABELS.size())
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_kick_check")


func _on_socks_stepped(_delta: int) -> void:
	_mismatched_socks_on = not _mismatched_socks_on
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_kick_check")


func _on_shoe_stepped(delta: int) -> void:
	_shoe_preset_idx = posmod(_shoe_preset_idx + delta, SHOE_LABELS.size())
	_refresh_all_ui()
	_emit_preview_update()
	reaction_requested.emit(&"react_kick_check")
