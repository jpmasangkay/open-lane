class_name PerfDebugHud
extends Control
## Native-resolution FPS, draw-call, and visible-triangle budget monitor.
## Toggled via F3, Gamepad Back/Select, or the corner touch button.

const ACTION_TOGGLE_DEBUG: StringName = &"toggle_debug_hud"
const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_DRAW_CALLS: int = 150
const TARGET_FPS: float = 60.0
const TARGET_FRAME_MS: float = 16.67
const REFRESH_INTERVAL_SEC: float = 0.25

@export var start_expanded: bool = true

var _world_viewport: SubViewport = null
var _accent_color: Color = Color("#e4572e")
var _warn_color: Color = Color("#c0392b")
var _ok_color: Color = Color("#58d68d")
var _expanded: bool = true
var _refresh_accum: float = 0.0

var _last_fps: float = 0.0
var _last_draw_calls: int = 0
var _last_triangles: int = 0

var _toggle_button: Button = null
var _metrics_panel: PanelContainer = null
var _metrics_label: Label = null


func _ready() -> void:
	_ensure_input_action()
	_expanded = start_expanded
	_build_ui()
	_apply_visibility()
	sample_metrics()


func configure(world_viewport: SubViewport, palette: VenuePaletteData) -> void:
	assert(world_viewport != null, "PerfDebugHud requires a non-null WorldSubViewport")
	assert(palette != null, "PerfDebugHud requires a non-null VenuePaletteData")
	_world_viewport = world_viewport
	_accent_color = palette.accent_color
	_warn_color = palette.warn_color
	_apply_panel_theme()
	sample_metrics()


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
	if not _expanded:
		return
	var clamped_delta: float = minf(delta, 0.25)
	_refresh_accum += clamped_delta
	if _refresh_accum >= REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		sample_metrics()


func sample_metrics() -> void:
	_last_fps = Engine.get_frames_per_second()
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

	var anchor_box: VBoxContainer = VBoxContainer.new()
	anchor_box.name = "DebugAnchorBox"
	anchor_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_box.anchor_left = 1.0
	anchor_box.anchor_right = 1.0
	anchor_box.anchor_top = 0.0
	anchor_box.anchor_bottom = 0.0
	anchor_box.offset_left = -316.0
	anchor_box.offset_right = -16.0
	anchor_box.offset_top = 16.0
	anchor_box.offset_bottom = 240.0
	anchor_box.add_theme_constant_override("separation", 6)
	add_child(anchor_box)

	var button_row: HBoxContainer = HBoxContainer.new()
	button_row.name = "ToggleRow"
	button_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button_row.alignment = BoxContainer.ALIGNMENT_END
	anchor_box.add_child(button_row)

	_toggle_button = Button.new()
	_toggle_button.name = "DebugToggleButton"
	_toggle_button.text = "DBG [F3]"
	_toggle_button.custom_minimum_size = Vector2(96.0, 34.0)
	_toggle_button.focus_mode = Control.FOCUS_ALL
	_toggle_button.pressed.connect(toggle_expanded)
	button_row.add_child(_toggle_button)

	_metrics_panel = PanelContainer.new()
	_metrics_panel.name = "MetricsPanel"
	_metrics_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_box.add_child(_metrics_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "MetricsMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_metrics_panel.add_child(margin)

	_metrics_label = Label.new()
	_metrics_label.name = "MetricsLabel"
	_metrics_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metrics_label.add_theme_font_size_override("font_size", 13)
	margin.add_child(_metrics_label)

	_apply_panel_theme()


func _apply_panel_theme() -> void:
	if _metrics_panel != null:
		var panel_style: StyleBoxFlat = StyleBoxFlat.new()
		panel_style.bg_color = Color(0.08, 0.09, 0.11, 0.88)
		panel_style.border_color = _accent_color if is_within_budget() else _warn_color
		panel_style.set_border_width_all(2)
		panel_style.set_corner_radius_all(3)
		_metrics_panel.add_theme_stylebox_override("panel", panel_style)

	if _toggle_button != null:
		var btn_style: StyleBoxFlat = StyleBoxFlat.new()
		btn_style.bg_color = Color(0.11, 0.12, 0.16, 0.92)
		btn_style.border_color = _accent_color
		btn_style.set_border_width_all(2)
		btn_style.set_corner_radius_all(3)
		_toggle_button.add_theme_stylebox_override("normal", btn_style)

		var hover_style: StyleBoxFlat = btn_style.duplicate() as StyleBoxFlat
		hover_style.bg_color = Color(0.18, 0.19, 0.25, 0.96)
		_toggle_button.add_theme_stylebox_override("hover", hover_style)
		_toggle_button.add_theme_stylebox_override("focus", hover_style)


func _apply_visibility() -> void:
	if _metrics_panel != null:
		_metrics_panel.visible = _expanded
	if _toggle_button != null:
		_toggle_button.text = "DBG [F3] ON" if _expanded else "DBG [F3]"


func _update_label_text() -> void:
	if _metrics_label == null:
		return

	var frame_ms: float = 0.0
	if _last_fps > 0.0:
		frame_ms = 1000.0 / _last_fps

	var world_size: Vector2i = Vector2i.ZERO
	if _world_viewport != null:
		world_size = _world_viewport.size

	var ui_size: Vector2i = Vector2i.ZERO
	var root_vp: Viewport = get_viewport()
	if root_vp != null:
		ui_size = Vector2i(root_vp.get_visible_rect().size)

	var within_budget: bool = is_within_budget()
	var budget_tag: String = "OK" if within_budget else "OVER BUDGET"

	_metrics_label.text = (
		"PERF MONITOR  [%s]\n"
		+ "FPS:        %.1f (%.2f ms / %.2f ms)\n"
		+ "DRAW CALLS: %d / %d\n"
		+ "TRIANGLES:  %d / %d\n"
		+ "3D SUBVP:   %dx%d (NEAREST)\n"
		+ "UI CANVAS:  %dx%d (NATIVE)"
	) % [
		budget_tag,
		_last_fps,
		frame_ms,
		TARGET_FRAME_MS,
		_last_draw_calls,
		MAX_DRAW_CALLS,
		_last_triangles,
		MAX_VISIBLE_TRIANGLES,
		world_size.x,
		world_size.y,
		ui_size.x,
		ui_size.y,
	]
	_metrics_label.add_theme_color_override("font_color", _ok_color if within_budget else _warn_color)
	_apply_panel_theme()
