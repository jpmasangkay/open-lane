class_name PerfDebugHud
extends Control
## Native-resolution FPS, draw-call, and visible-triangle budget telemetry strip.
## Restyled in Phase 2B as an unobtrusive translucent dark corner strip (no yellow borders)
## so it never competes with player-facing broadcast UI.
## Toggled via F3, Gamepad Back/Select, or the corner touch button.

const ACTION_TOGGLE_DEBUG: StringName = &"toggle_debug_hud"
const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_DRAW_CALLS: int = 150
const TARGET_FPS: float = 60.0
const TARGET_FRAME_MS: float = 16.67
const REFRESH_INTERVAL_SEC: float = 0.25

@export var start_expanded: bool = true

var _world_viewport: SubViewport = null
var _expanded: bool = true
var _bottom_left_dock: bool = false
var _refresh_accum: float = 0.0
var _ema_delta_sec: float = 1.0 / 60.0
var _ema_frames: int = 0

var _last_fps: float = 0.0
var _last_draw_calls: int = 0
var _last_triangles: int = 0

var _anchor_row: HBoxContainer = null
var _toggle_button: Button = null
var _metrics_panel: PanelContainer = null
var _metrics_label: Label = null


func _ready() -> void:
	_ensure_input_action()
	_expanded = start_expanded
	_build_ui()
	_apply_dock_layout()
	_apply_visibility()
	sample_metrics()


func configure(world_viewport: SubViewport, palette: VenuePaletteData) -> void:
	assert(world_viewport != null, "PerfDebugHud requires a non-null WorldSubViewport")
	assert(palette != null, "PerfDebugHud requires a non-null VenuePaletteData")
	_world_viewport = world_viewport
	_apply_panel_theme()
	sample_metrics()


func set_corner_dock(bottom_left: bool) -> void:
	if _bottom_left_dock == bottom_left:
		return
	_bottom_left_dock = bottom_left
	_apply_dock_layout()
	_update_label_text()


func set_expanded(is_expanded: bool) -> void:
	_expanded = is_expanded
	_apply_visibility()
	if _expanded:
		sample_metrics()
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("debug_hud_toggled"):
		bus.emit_signal("debug_hud_toggled", _expanded)


func is_expanded() -> bool:
	return _expanded


func toggle_expanded() -> void:
	set_expanded(not _expanded)


func get_last_fps() -> float:
	return _last_fps


func get_last_draw_calls() -> int:
	return _last_draw_calls


func get_last_triangles() -> int:
	return _last_triangles


func is_within_budget() -> bool:
	return _last_draw_calls <= MAX_DRAW_CALLS and _last_triangles <= MAX_VISIBLE_TRIANGLES


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_TOGGLE_DEBUG):
		toggle_expanded()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if delta > 0.0001 and delta < 0.25:
		_ema_delta_sec = delta if _ema_frames == 0 else lerpf(_ema_delta_sec, delta, 0.18)
		_ema_frames += 1
	if not _expanded:
		return
	var clamped_delta: float = minf(delta, 0.25)
	_refresh_accum += clamped_delta
	if _refresh_accum >= REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		sample_metrics()


func sample_metrics() -> void:
	var engine_fps: float = Engine.get_frames_per_second()
	var ema_fps: float = (1.0 / maxf(_ema_delta_sec, 0.0005)) if _ema_frames >= 8 else engine_fps
	_last_fps = ema_fps if _ema_frames >= 8 else engine_fps
	_last_draw_calls = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	_last_triangles = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	_update_label_text()


func _ensure_input_action() -> void:
	if not InputMap.has_action(ACTION_TOGGLE_DEBUG):
		InputMap.add_action(ACTION_TOGGLE_DEBUG)

		var key_f3: InputEventKey = InputEventKey.new()
		key_f3.physical_keycode = KEY_F3
		InputMap.action_add_event(ACTION_TOGGLE_DEBUG, key_f3)

		var joy_back: InputEventJoypadButton = InputEventJoypadButton.new()
		joy_back.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event(ACTION_TOGGLE_DEBUG, joy_back)


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_anchor_row = HBoxContainer.new()
	_anchor_row.name = "DebugAnchorRow"
	_anchor_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_row.add_theme_constant_override("separation", 6)
	add_child(_anchor_row)

	_toggle_button = Button.new()
	_toggle_button.name = "DebugToggleButton"
	_toggle_button.text = "F3"
	_toggle_button.custom_minimum_size = Vector2(46.0, 26.0)
	_toggle_button.focus_mode = Control.FOCUS_NONE
	_toggle_button.add_theme_font_size_override("font_size", 11)
	_toggle_button.pressed.connect(toggle_expanded)
	_anchor_row.add_child(_toggle_button)

	_metrics_panel = PanelContainer.new()
	_metrics_panel.name = "MetricsPanel"
	_metrics_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor_row.add_child(_metrics_panel)

	_metrics_label = Label.new()
	_metrics_label.name = "MetricsLabel"
	_metrics_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metrics_label.add_theme_font_size_override("font_size", 11)
	_metrics_panel.add_child(_metrics_label)

	_apply_panel_theme()


func _apply_dock_layout() -> void:
	if _anchor_row == null:
		return
	if _bottom_left_dock:
		_anchor_row.anchor_left = 0.0
		_anchor_row.anchor_right = 0.0
		_anchor_row.anchor_top = 1.0
		_anchor_row.anchor_bottom = 1.0
		_anchor_row.offset_left = 14.0
		_anchor_row.offset_right = 520.0
		_anchor_row.offset_top = -38.0
		_anchor_row.offset_bottom = -10.0
		_anchor_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		if _toggle_button != null and _metrics_panel != null:
			_anchor_row.move_child(_toggle_button, 0)
	else:
		_anchor_row.anchor_left = 1.0
		_anchor_row.anchor_right = 1.0
		_anchor_row.anchor_top = 0.0
		_anchor_row.anchor_bottom = 0.0
		_anchor_row.offset_left = -520.0
		_anchor_row.offset_right = -14.0
		_anchor_row.offset_top = 14.0
		_anchor_row.offset_bottom = 44.0
		_anchor_row.alignment = BoxContainer.ALIGNMENT_END
		if _toggle_button != null and _metrics_panel != null:
			_anchor_row.move_child(_metrics_panel, 0)


func _apply_panel_theme() -> void:
	if _metrics_panel != null:
		BroadcastTheme.style_telemetry_panel(_metrics_panel)
	if _toggle_button != null:
		BroadcastTheme.style_telemetry_toggle(_toggle_button)


func _apply_visibility() -> void:
	if _metrics_panel != null:
		_metrics_panel.visible = _expanded
	if _toggle_button != null:
		_toggle_button.text = "DBG" if _expanded else "DBG+"


func _update_label_text() -> void:
	if _metrics_label == null:
		return

	var world_size: Vector2i = _world_viewport.size if _world_viewport != null else Vector2i(1280, 720)
	var within_budget: bool = is_within_budget()
	var status_tag: String = "OK" if within_budget else "OVER"

	_metrics_label.text = (
		"FPS %.0f  |  DC %d/%d  |  TRI %.1fK/120K  |  %dx%d  [%s]"
	) % [
		_last_fps,
		_last_draw_calls,
		MAX_DRAW_CALLS,
		float(_last_triangles) / 1000.0,
		world_size.x,
		world_size.y,
		status_tag,
	]
	_metrics_label.add_theme_color_override(
		"font_color",
		BroadcastTheme.COLOR_TELEMETRY_TEXT if within_budget else BroadcastTheme.COLOR_TELEMETRY_WARN_TINT
	)
