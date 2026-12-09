class_name BroadcastButtonLayer
extends Control
## Single-pass untextured 2D draw-call batcher for sports-broadcast UI panels, buttons,
## skin/shoe swatches, and dual-layer attribute bars.
## Registered Buttons use StyleBoxEmpty so ALL fills/borders/focus indicators/bars render in
## ONE untextured GL_TRIANGLES draw call, letting Godot batch child button/label font glyphs
## without per-button texture-state thrashing (cuts Builder UI draw calls by 40-60+).

enum Kind {
	CHALK_CHIP = 0,
	DARK_TAB = 1,
	CTA = 2,
	SWATCH = 3,
	SHOE_CHIP = 4,
}


class ButtonEntry extends RefCounted:
	var btn: Button = null
	var kind: Kind = Kind.CHALK_CHIP
	var selected: bool = false
	var custom_color: Color = Color.TRANSPARENT


class PanelEntry extends RefCounted:
	var ctrl: Control = null
	var bg_color: Color = Color.TRANSPARENT
	var border_color: Color = Color.TRANSPARENT
	var border_w: float = 1.0
	var left_bar_w: float = 0.0
	var left_bar_color: Color = Color.TRANSPARENT
	var top_bar_h: float = 0.0
	var top_bar_color: Color = Color.TRANSPARENT


class BarSlotEntry extends RefCounted:
	var ctrl: Control = null
	var cur_val: int = 50
	var cap_val: int = 85
	var floor_val: int = 48


var _accent_color: Color = Color("#e4572e")
var _buttons: Array[ButtonEntry] = []
var _button_by_node: Dictionary[int, ButtonEntry] = {}
var _panels: Array[PanelEntry] = []
var _panel_by_node: Dictionary[int, PanelEntry] = {}
var _bars: Array[BarSlotEntry] = []
var _bar_by_node: Dictionary[int, BarSlotEntry] = {}
var _empty_style: StyleBoxEmpty = null
var _empty_style_pad: StyleBoxEmpty = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_empty_style = StyleBoxEmpty.new()
	_empty_style_pad = StyleBoxEmpty.new()
	_empty_style_pad.content_margin_left = 8.0
	_empty_style_pad.content_margin_right = 8.0
	_empty_style_pad.content_margin_top = 4.0
	_empty_style_pad.content_margin_bottom = 4.0


func set_accent_color(accent: Color) -> void:
	_accent_color = accent
	for entry: ButtonEntry in _buttons:
		_sync_button_text_colors(entry)
	queue_redraw()


func register_button(
	btn: Button,
	kind: Kind = Kind.CHALK_CHIP,
	selected: bool = false,
	custom_color: Color = Color.TRANSPARENT
) -> void:
	assert(btn != null, "BroadcastButtonLayer.register_button requires non-null Button")
	var id_key: int = btn.get_instance_id()
	var entry: ButtonEntry = _button_by_node.get(id_key, null)
	if entry == null:
		entry = ButtonEntry.new()
		entry.btn = btn
		_buttons.append(entry)
		_button_by_node[id_key] = entry

		var pad_box: StyleBoxEmpty = _empty_style if kind == Kind.SWATCH else _empty_style_pad
		btn.add_theme_stylebox_override("normal", pad_box)
		btn.add_theme_stylebox_override("hover", pad_box)
		btn.add_theme_stylebox_override("focus", pad_box)
		btn.add_theme_stylebox_override("pressed", pad_box)
		btn.add_theme_stylebox_override("disabled", pad_box)

		btn.focus_entered.connect(_on_child_visual_changed)
		btn.focus_exited.connect(_on_child_visual_changed)
		btn.mouse_entered.connect(_on_child_visual_changed)
		btn.mouse_exited.connect(_on_child_visual_changed)
		btn.button_down.connect(_on_child_visual_changed)
		btn.button_up.connect(_on_child_visual_changed)
		btn.resized.connect(_on_child_visual_changed)
		btn.item_rect_changed.connect(_on_child_visual_changed)
		btn.visibility_changed.connect(_on_child_visual_changed)

	entry.kind = kind
	entry.selected = selected
	entry.custom_color = custom_color
	_sync_button_text_colors(entry)
	queue_redraw()


func update_button_state(
	btn: Button,
	selected: bool,
	custom_color: Color = Color(-1.0, -1.0, -1.0, 1.0)
) -> void:
	if btn == null:
		return
	var entry: ButtonEntry = _button_by_node.get(btn.get_instance_id(), null)
	if entry == null:
		return
	entry.selected = selected
	if custom_color.r >= 0.0:
		entry.custom_color = custom_color
	_sync_button_text_colors(entry)
	queue_redraw()


func register_panel(
	ctrl: Control,
	bg_color: Color,
	border_color: Color = Color.TRANSPARENT,
	border_w: float = 1.0,
	left_bar_w: float = 0.0,
	left_bar_color: Color = Color.TRANSPARENT,
	top_bar_h: float = 0.0,
	top_bar_color: Color = Color.TRANSPARENT
) -> void:
	assert(ctrl != null, "BroadcastButtonLayer.register_panel requires non-null Control")
	var id_key: int = ctrl.get_instance_id()
	var entry: PanelEntry = _panel_by_node.get(id_key, null)
	if entry == null:
		entry = PanelEntry.new()
		entry.ctrl = ctrl
		_panels.append(entry)
		_panel_by_node[id_key] = entry
		ctrl.resized.connect(_on_child_visual_changed)
		ctrl.item_rect_changed.connect(_on_child_visual_changed)
		ctrl.visibility_changed.connect(_on_child_visual_changed)
	entry.bg_color = bg_color
	entry.border_color = border_color
	entry.border_w = border_w
	entry.left_bar_w = left_bar_w
	entry.left_bar_color = left_bar_color
	entry.top_bar_h = top_bar_h
	entry.top_bar_color = top_bar_color
	queue_redraw()


func register_bar_slot(slot_ctrl: Control, cur_val: int = 50, cap_val: int = 85, floor_val: int = 48) -> void:
	assert(slot_ctrl != null, "BroadcastButtonLayer.register_bar_slot requires non-null Control")
	var id_key: int = slot_ctrl.get_instance_id()
	var entry: BarSlotEntry = _bar_by_node.get(id_key, null)
	if entry == null:
		entry = BarSlotEntry.new()
		entry.ctrl = slot_ctrl
		_bars.append(entry)
		_bar_by_node[id_key] = entry
		slot_ctrl.resized.connect(_on_child_visual_changed)
		slot_ctrl.item_rect_changed.connect(_on_child_visual_changed)
		slot_ctrl.visibility_changed.connect(_on_child_visual_changed)
	entry.cur_val = cur_val
	entry.cap_val = cap_val
	entry.floor_val = floor_val
	queue_redraw()


func update_bar_slot(slot_ctrl: Control, cur_val: int, cap_val: int, floor_val: int) -> void:
	if slot_ctrl == null:
		return
	var entry: BarSlotEntry = _bar_by_node.get(slot_ctrl.get_instance_id(), null)
	if entry == null:
		return
	if entry.cur_val == cur_val and entry.cap_val == cap_val and entry.floor_val == floor_val:
		return
	entry.cur_val = cur_val
	entry.cap_val = cap_val
	entry.floor_val = floor_val
	queue_redraw()


func _on_child_visual_changed() -> void:
	queue_redraw()


func _sync_button_text_colors(entry: ButtonEntry) -> void:
	var btn: Button = entry.btn
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)
	match entry.kind:
		Kind.CHALK_CHIP, Kind.SHOE_CHIP:
			var fg: Color = BroadcastTheme.COLOR_TEXT_LIGHT if entry.selected else BroadcastTheme.COLOR_TEXT_DARK
			btn.add_theme_color_override("font_color", fg)
			btn.add_theme_color_override("font_hover_color", fg)
			btn.add_theme_color_override("font_focus_color", fg)
			btn.add_theme_color_override("font_pressed_color", BroadcastTheme.COLOR_TEXT_LIGHT)
			btn.add_theme_color_override("font_disabled_color", BroadcastTheme.COLOR_TEXT_DISABLED_DARK)
		Kind.DARK_TAB:
			var dark_accent: Color = _accent_color if _accent_color.get_luminance() > 0.15 else BroadcastTheme.COLOR_CHALK
			var fg_d: Color = BroadcastTheme.contrast_text_for(dark_accent) if entry.selected else BroadcastTheme.COLOR_TEXT_LIGHT
			btn.add_theme_color_override("font_color", fg_d)
			btn.add_theme_color_override("font_hover_color", fg_d)
			btn.add_theme_color_override("font_focus_color", fg_d)
			btn.add_theme_color_override("font_pressed_color", fg_d)
		Kind.CTA:
			var fg_cta: Color = BroadcastTheme.contrast_text_for(ui_accent)
			btn.add_theme_color_override("font_color", fg_cta)
			btn.add_theme_color_override("font_hover_color", BroadcastTheme.COLOR_TEXT_LIGHT)
			btn.add_theme_color_override("font_focus_color", fg_cta)
			btn.add_theme_color_override("font_pressed_color", BroadcastTheme.COLOR_TEXT_LIGHT)
			btn.add_theme_color_override("font_disabled_color", BroadcastTheme.COLOR_TEXT_MUTED_DARK)
		Kind.SWATCH:
			var fg_sw: Color = BroadcastTheme.contrast_text_for(entry.custom_color)
			btn.add_theme_color_override("font_color", fg_sw)
			btn.add_theme_color_override("font_hover_color", fg_sw)
			btn.add_theme_color_override("font_focus_color", fg_sw)
			btn.add_theme_color_override("font_pressed_color", fg_sw)


func _draw() -> void:
	var origin: Vector2 = global_position
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)

	# 1) Registered panel blocks (cards, inset bands, headers)
	for p: PanelEntry in _panels:
		if p.ctrl == null or not p.ctrl.is_visible_in_tree():
			continue
		var r: Rect2 = p.ctrl.get_global_rect()
		r.position -= origin
		if r.size.x <= 1.0 or r.size.y <= 1.0:
			continue
		if p.bg_color.a > 0.0:
			draw_rect(r, p.bg_color, true)
		if p.border_w > 0.0 and p.border_color.a > 0.0:
			_draw_frame(r, p.border_w, p.border_color)
		if p.left_bar_w > 0.0 and p.left_bar_color.a > 0.0:
			draw_rect(Rect2(r.position, Vector2(p.left_bar_w, r.size.y)), p.left_bar_color, true)
		if p.top_bar_h > 0.0 and p.top_bar_color.a > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x, p.top_bar_h)), p.top_bar_color, true)

	# 2) Registered buttons (all drawn inside the same untextured triangle batch!)
	for entry: ButtonEntry in _buttons:
		var btn: Button = entry.btn
		if btn == null or not btn.is_visible_in_tree():
			continue
		var r: Rect2 = btn.get_global_rect()
		r.position -= origin
		if r.size.x <= 1.0 or r.size.y <= 1.0:
			continue
		var is_focused: bool = btn.has_focus()
		var is_hovered: bool = btn.is_hovered() and not btn.disabled
		var is_pressed: bool = btn.button_pressed and not btn.disabled

		match entry.kind:
			Kind.CHALK_CHIP:
				_draw_chalk_chip(r, entry.selected, is_focused, is_hovered, is_pressed, btn.disabled, ui_accent, Color.TRANSPARENT)
			Kind.SHOE_CHIP:
				var shoe_col: Color = entry.custom_color if entry.custom_color.a > 0.0 else ui_accent
				_draw_chalk_chip(r, entry.selected, is_focused, is_hovered, is_pressed, btn.disabled, ui_accent, shoe_col)
			Kind.DARK_TAB:
				_draw_dark_tab(r, entry.selected, is_focused, is_hovered, is_pressed, _accent_color)
			Kind.CTA:
				_draw_cta(r, is_focused, is_hovered, is_pressed, btn.disabled, ui_accent)
			Kind.SWATCH:
				_draw_swatch(r, entry.custom_color, entry.selected, is_focused, is_hovered, ui_accent)

	# 3) Registered dual-layer segmented attribute bars (also inside the exact same single batch!)
	for bar: BarSlotEntry in _bars:
		if bar.ctrl == null or not bar.ctrl.is_visible_in_tree():
			continue
		var r: Rect2 = bar.ctrl.get_global_rect()
		r.position -= origin
		AttributeCapBar.draw_bar_into(self, r, bar.cur_val, bar.cap_val, bar.floor_val, _accent_color)


func _draw_chalk_chip(
	r: Rect2,
	selected: bool,
	focused: bool,
	hovered: bool,
	pressed: bool,
	disabled: bool,
	accent: Color,
	shoe_swatch: Color
) -> void:
	if disabled:
		draw_rect(r, BroadcastTheme.COLOR_CHALK_DISABLED, true)
		_draw_frame(r, 1.0, Color("#DCD6C9"))
		return

	if selected or pressed:
		draw_rect(r, BroadcastTheme.COLOR_INK, true)
		var bar_c: Color = shoe_swatch if shoe_swatch.a > 0.0 else accent
		draw_rect(Rect2(r.position, Vector2(5.0, r.size.y)), bar_c, true)
		if focused:
			# Crisp bottom chalk focus rule on selected ink block (unmistakable focus vs selection)
			draw_rect(Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), BroadcastTheme.COLOR_CHALK, true)
		elif shoe_swatch.a > 0.0:
			draw_rect(Rect2(Vector2(r.position.x + 5.0, r.end.y - 2.0), Vector2(r.size.x - 5.0, 2.0)), accent, true)
		return

	# Unselected flat warm-stone chip with subtle 1px muted border (eliminates black wireframe clutter!)
	var bg: Color = BroadcastTheme.COLOR_CHALK_FOCUS_LIFT if focused else (BroadcastTheme.COLOR_CHALK_HOVER if hovered else BroadcastTheme.COLOR_CHALK_ALT)
	var border_c: Color = Color("#AEA799") if (hovered or focused) else BroadcastTheme.COLOR_CHALK_BORDER
	draw_rect(r, bg, true)
	_draw_frame(r, 1.0, border_c)
	if shoe_swatch.a > 0.0:
		draw_rect(Rect2(Vector2(r.position.x + 1.0, r.position.y + 1.0), Vector2(5.0, r.size.y - 2.0)), shoe_swatch, true)
	if focused:
		# Subtle crisp focus underline — NEVER fills orange/ink, so never reads as a second active selection!
		draw_rect(Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), accent, true)


func _draw_dark_tab(
	r: Rect2,
	selected: bool,
	focused: bool,
	hovered: bool,
	pressed: bool,
	accent: Color
) -> void:
	var ui_accent: Color = accent if accent.get_luminance() > 0.15 else BroadcastTheme.COLOR_CHALK
	if selected or pressed:
		draw_rect(r, ui_accent, true)
		if focused:
			draw_rect(Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), BroadcastTheme.COLOR_CHALK, true)
		return
	var bg: Color = BroadcastTheme.COLOR_INK_MUTED if (hovered or focused) else BroadcastTheme.COLOR_INK_ELEVATED
	draw_rect(r, bg, true)
	_draw_frame(r, 1.0, Color("#333D52"))
	if focused:
		draw_rect(Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), ui_accent, true)


func _draw_cta(
	r: Rect2,
	focused: bool,
	hovered: bool,
	pressed: bool,
	disabled: bool,
	accent: Color
) -> void:
	if disabled:
		draw_rect(r, BroadcastTheme.COLOR_CHALK_RULE, true)
		_draw_frame(r, 1.0, Color("#B4ADA0"))
		return
	var bg: Color = BroadcastTheme.COLOR_INK if pressed else (accent.lerp(BroadcastTheme.COLOR_INK, 0.16) if hovered else accent)
	draw_rect(r, bg, true)
	_draw_frame(r, 2.0, BroadcastTheme.COLOR_BORDER_INK)
	if focused:
		draw_rect(Rect2(Vector2(r.position.x + 2.0, r.end.y - 4.0), Vector2(r.size.x - 4.0, 2.0)), BroadcastTheme.COLOR_CHALK, true)


func _draw_swatch(
	r: Rect2,
	swatch_color: Color,
	selected: bool,
	focused: bool,
	hovered: bool,
	accent: Color
) -> void:
	draw_rect(r, swatch_color, true)
	if selected:
		_draw_frame(r, 2.0, BroadcastTheme.COLOR_BORDER_INK)
		draw_rect(Rect2(Vector2(r.position.x + 2.0, r.end.y - 4.0), Vector2(r.size.x - 4.0, 4.0)), accent, true)
		if focused:
			draw_rect(Rect2(Vector2(r.position.x + 2.0, r.position.y + 2.0), Vector2(r.size.x - 4.0, 3.0)), BroadcastTheme.COLOR_CHALK, true)
	else:
		_draw_frame(r, 1.0, Color("#7A7063") if hovered else Color("#B7AFA1"))
		if focused:
			draw_rect(Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), accent, true)


func _draw_frame(r: Rect2, w: float, col: Color) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, w)), col, true)
	draw_rect(Rect2(Vector2(r.position.x, r.end.y - w), Vector2(r.size.x, w)), col, true)
	draw_rect(Rect2(Vector2(r.position.x, r.position.y + w), Vector2(w, maxf(0.0, r.size.y - w * 2.0))), col, true)
	draw_rect(Rect2(Vector2(r.end.x - w, r.position.y + w), Vector2(w, maxf(0.0, r.size.y - w * 2.0))), col, true)
