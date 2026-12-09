class_name BroadcastButtonLayer
extends Control
## Single-pass untextured 2D draw-call batcher for the Chalk-and-Scoreboard Rail UI.
## Renders ALL panels, seeded chalk-stroke rules, recessed dark-slate buttons, skin swatches,
## two-tone shoe preview chips, template indicator pips, and dual-layer attribute bars in ONE
## single untextured GL_TRIANGLES draw call (keeping Builder Steps 1-4 strictly <= 80 GPU DC).

enum Kind {
	CHALK_CHIP = 0,
	DARK_TAB = 1,
	CTA = 2,
	SWATCH = 3,
	SHOE_CHIP = 4,
	RAIL_CHIP = 5,
	RAIL_TAB = 6,
	RAIL_CTA = 7,
	RAIL_SWATCH = 8,
	RAIL_STEPPER = 9,
	CORNER_KEYCAP = 10,
}


class ButtonEntry extends RefCounted:
	var btn: Button = null
	var kind: Kind = Kind.RAIL_CHIP
	var selected: bool = false
	var custom_color: Color = Color.TRANSPARENT
	var seed_val: int = 101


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


class ChalkRuleEntry extends RefCounted:
	var ctrl: Control = null
	var color: Color = Color("#F2EFE9")
	var thickness: float = 2.0
	var seed_val: int = 101


class ShoePreviewEntry extends RefCounted:
	var ctrl: Control = null
	var upper_color: Color = Color("#1D4ED8")
	var accent_color: Color = Color("#F2EFE9")


class PipsEntry extends RefCounted:
	var ctrl: Control = null
	var count: int = 8
	var active_idx: int = 0


class TextSlotEntry extends RefCounted:
	var ctrl: Control = null
	var text: String = ""
	var font_size: int = 11
	var color: Color = Color("#F2EFE9")
	var alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT


var _accent_color: Color = Color("#EE8B26")
var _buttons: Array[ButtonEntry] = []
var _button_by_node: Dictionary[int, ButtonEntry] = {}
var _panels: Array[PanelEntry] = []
var _panel_by_node: Dictionary[int, PanelEntry] = {}
var _bars: Array[BarSlotEntry] = []
var _bar_by_node: Dictionary[int, BarSlotEntry] = {}
var _chalk_rules: Array[ChalkRuleEntry] = []
var _chalk_rule_by_node: Dictionary[int, ChalkRuleEntry] = {}
var _shoe_previews: Array[ShoePreviewEntry] = []
var _shoe_preview_by_node: Dictionary[int, ShoePreviewEntry] = {}
var _pips: Array[PipsEntry] = []
var _pips_by_node: Dictionary[int, PipsEntry] = {}
var _text_slots: Array[TextSlotEntry] = []
var _text_slot_by_node: Dictionary[int, TextSlotEntry] = {}

var _empty_style: StyleBoxEmpty = null
var _empty_style_pad: StyleBoxEmpty = null
var _seed_counter: int = 17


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
	kind: Kind = Kind.RAIL_CHIP,
	selected: bool = false,
	custom_color: Color = Color.TRANSPARENT
) -> void:
	assert(btn != null, "BroadcastButtonLayer.register_button requires non-null Button")
	var id_key: int = btn.get_instance_id()
	var entry: ButtonEntry = _button_by_node.get(id_key, null)
	if entry == null:
		entry = ButtonEntry.new()
		entry.btn = btn
		_seed_counter += 29
		entry.seed_val = _seed_counter
		_buttons.append(entry)
		_button_by_node[id_key] = entry

		var pad_box: StyleBoxEmpty = _empty_style if (kind == Kind.SWATCH or kind == Kind.RAIL_SWATCH) else _empty_style_pad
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


func register_chalk_rule(
	ctrl: Control,
	color: Color,
	thickness: float = 2.0,
	seed_val: int = 101
) -> void:
	assert(ctrl != null, "BroadcastButtonLayer.register_chalk_rule requires non-null Control")
	var id_key: int = ctrl.get_instance_id()
	var entry: ChalkRuleEntry = _chalk_rule_by_node.get(id_key, null)
	if entry == null:
		entry = ChalkRuleEntry.new()
		entry.ctrl = ctrl
		_chalk_rules.append(entry)
		_chalk_rule_by_node[id_key] = entry
		ctrl.resized.connect(_on_child_visual_changed)
		ctrl.item_rect_changed.connect(_on_child_visual_changed)
		ctrl.visibility_changed.connect(_on_child_visual_changed)
	entry.color = color
	entry.thickness = thickness
	entry.seed_val = seed_val
	queue_redraw()


func register_shoe_preview(ctrl: Control, upper_color: Color, accent_color: Color) -> void:
	assert(ctrl != null, "BroadcastButtonLayer.register_shoe_preview requires non-null Control")
	var id_key: int = ctrl.get_instance_id()
	var entry: ShoePreviewEntry = _shoe_preview_by_node.get(id_key, null)
	if entry == null:
		entry = ShoePreviewEntry.new()
		entry.ctrl = ctrl
		_shoe_previews.append(entry)
		_shoe_preview_by_node[id_key] = entry
		ctrl.resized.connect(_on_child_visual_changed)
		ctrl.item_rect_changed.connect(_on_child_visual_changed)
		ctrl.visibility_changed.connect(_on_child_visual_changed)
	entry.upper_color = upper_color
	entry.accent_color = accent_color
	queue_redraw()


func update_shoe_preview(ctrl: Control, upper_color: Color, accent_color: Color) -> void:
	if ctrl == null:
		return
	var entry: ShoePreviewEntry = _shoe_preview_by_node.get(ctrl.get_instance_id(), null)
	if entry == null:
		return
	entry.upper_color = upper_color
	entry.accent_color = accent_color
	queue_redraw()


func register_pips_slot(ctrl: Control, count: int, active_idx: int) -> void:
	assert(ctrl != null, "BroadcastButtonLayer.register_pips_slot requires non-null Control")
	var id_key: int = ctrl.get_instance_id()
	var entry: PipsEntry = _pips_by_node.get(id_key, null)
	if entry == null:
		entry = PipsEntry.new()
		entry.ctrl = ctrl
		_pips.append(entry)
		_pips_by_node[id_key] = entry
		ctrl.resized.connect(_on_child_visual_changed)
		ctrl.item_rect_changed.connect(_on_child_visual_changed)
		ctrl.visibility_changed.connect(_on_child_visual_changed)
	entry.count = maxi(1, count)
	entry.active_idx = active_idx
	queue_redraw()


func update_pips_slot(ctrl: Control, count: int, active_idx: int) -> void:
	if ctrl == null:
		return
	var entry: PipsEntry = _pips_by_node.get(ctrl.get_instance_id(), null)
	if entry == null:
		return
	if entry.count == count and entry.active_idx == active_idx:
		return
	entry.count = maxi(1, count)
	entry.active_idx = active_idx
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


func register_text_slot(
	slot_ctrl: Control,
	text: String,
	font_size: int = 11,
	color: Color = BroadcastTheme.COLOR_CHALK_WHITE,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> void:
	assert(slot_ctrl != null, "BroadcastButtonLayer.register_text_slot requires non-null Control")
	var id_key: int = slot_ctrl.get_instance_id()
	var entry: TextSlotEntry = _text_slot_by_node.get(id_key, null)
	if entry == null:
		entry = TextSlotEntry.new()
		entry.ctrl = slot_ctrl
		_text_slots.append(entry)
		_text_slot_by_node[id_key] = entry
		slot_ctrl.resized.connect(_on_child_visual_changed)
		slot_ctrl.item_rect_changed.connect(_on_child_visual_changed)
		slot_ctrl.visibility_changed.connect(_on_child_visual_changed)
	entry.text = text
	entry.font_size = font_size
	entry.color = color
	entry.alignment = alignment
	queue_redraw()


func update_text_slot(slot_ctrl: Control, text: String, color: Color = Color(-1.0, -1.0, -1.0, 1.0)) -> void:
	if slot_ctrl == null:
		return
	var entry: TextSlotEntry = _text_slot_by_node.get(slot_ctrl.get_instance_id(), null)
	if entry == null:
		return
	var col_changed: bool = color.r >= 0.0 and entry.color != color
	if entry.text == text and not col_changed:
		return
	entry.text = text
	if color.r >= 0.0:
		entry.color = color
	queue_redraw()


func get_all_batched_texts() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for ts: TextSlotEntry in _text_slots:
		if not ts.text.is_empty():
			out.append(ts.text)
	return out


func _on_child_visual_changed() -> void:
	queue_redraw()


func _sync_button_text_colors(entry: ButtonEntry) -> void:
	var btn: Button = entry.btn
	var rail_accent: Color = BroadcastTheme.resolve_rail_accent(_accent_color)
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)
	match entry.kind:
		Kind.RAIL_CHIP, Kind.RAIL_STEPPER:
			var fg_r: Color = BroadcastTheme.COLOR_CHALK_WHITE if entry.selected else BroadcastTheme.COLOR_CHALK_MUTED
			if entry.kind == Kind.RAIL_STEPPER:
				fg_r = BroadcastTheme.COLOR_CHALK_WHITE
			btn.add_theme_color_override("font_color", fg_r)
			btn.add_theme_color_override("font_hover_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_focus_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_pressed_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_disabled_color", BroadcastTheme.COLOR_CHALK_DIM)
		Kind.RAIL_TAB:
			var fg_t: Color = BroadcastTheme.COLOR_CHALK_WHITE if entry.selected else BroadcastTheme.COLOR_CHALK_MUTED
			btn.add_theme_color_override("font_color", fg_t)
			btn.add_theme_color_override("font_hover_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_focus_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_pressed_color", BroadcastTheme.COLOR_CHALK_WHITE)
		Kind.RAIL_CTA:
			var fg_c: Color = BroadcastTheme.contrast_text_for(rail_accent)
			btn.add_theme_color_override("font_color", fg_c)
			btn.add_theme_color_override("font_hover_color", fg_c)
			btn.add_theme_color_override("font_focus_color", fg_c)
			btn.add_theme_color_override("font_pressed_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_disabled_color", BroadcastTheme.COLOR_CHALK_DIM)
		Kind.CORNER_KEYCAP:
			btn.add_theme_color_override("font_color", BroadcastTheme.COLOR_CHALK_MUTED)
			btn.add_theme_color_override("font_hover_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_focus_color", BroadcastTheme.COLOR_CHALK_WHITE)
			btn.add_theme_color_override("font_pressed_color", rail_accent)
		Kind.RAIL_SWATCH:
			btn.add_theme_color_override("font_color", Color.TRANSPARENT)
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
	var rail_accent: Color = BroadcastTheme.resolve_rail_accent(_accent_color)
	var ui_accent: Color = BroadcastTheme.ensure_visible_accent(_accent_color)

	# 1) Registered panel blocks (translucent concrete rail, recessed scoreboard slabs, badges)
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

	# 2) Seeded chalk-stroke underlines / section rules (zero extra draw calls!)
	for cr: ChalkRuleEntry in _chalk_rules:
		if cr.ctrl == null or not cr.ctrl.is_visible_in_tree():
			continue
		var r: Rect2 = cr.ctrl.get_global_rect()
		r.position -= origin
		if r.size.x <= 4.0:
			continue
		var cy: float = floorf(r.position.y + r.size.y * 0.5 - cr.thickness * 0.5)
		BroadcastTheme.draw_chalk_stroke(
			self,
			Vector2(r.position.x, cy),
			Vector2(r.end.x, cy),
			cr.thickness,
			cr.color,
			cr.seed_val
		)

	# 3) Registered buttons (all drawn inside the same untextured triangle batch!)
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
			Kind.RAIL_CHIP:
				_draw_rail_chip(r, entry.selected, is_focused, is_hovered, is_pressed, btn.disabled, rail_accent, entry.seed_val)
			Kind.RAIL_TAB:
				_draw_rail_tab(r, entry.selected, is_focused, is_hovered, is_pressed, rail_accent, entry.seed_val)
			Kind.RAIL_CTA:
				_draw_rail_cta(r, is_focused, is_hovered, is_pressed, btn.disabled, rail_accent)
			Kind.RAIL_SWATCH:
				_draw_rail_swatch(r, entry.custom_color, entry.selected, is_focused, is_hovered, rail_accent)
			Kind.RAIL_STEPPER:
				_draw_rail_stepper(r, is_focused, is_hovered, is_pressed, btn.disabled, rail_accent)
			Kind.CORNER_KEYCAP:
				_draw_corner_keycap(r, is_focused, is_hovered, is_pressed, rail_accent)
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

	# 4) Two-tone sneaker colorway preview chips inside Step 4 Kicks stepper
	for sp: ShoePreviewEntry in _shoe_previews:
		if sp.ctrl == null or not sp.ctrl.is_visible_in_tree():
			continue
		var r: Rect2 = sp.ctrl.get_global_rect()
		r.position -= origin
		if r.size.x <= 4.0 or r.size.y <= 4.0:
			continue
		var half_h: float = floorf(r.size.y * 0.62)
		draw_rect(Rect2(r.position, Vector2(r.size.x, half_h)), sp.upper_color, true)
		draw_rect(Rect2(Vector2(r.position.x, r.position.y + half_h), Vector2(r.size.x, r.size.y - half_h)), sp.accent_color, true)
		_draw_frame(r, 1.0, Color(0.95, 0.94, 0.91, 0.65))

	# 5) Compact template indicator pips inside Step 3 archetype stepper
	for pe: PipsEntry in _pips:
		if pe.ctrl == null or not pe.ctrl.is_visible_in_tree():
			continue
		var r: Rect2 = pe.ctrl.get_global_rect()
		r.position -= origin
		if r.size.x <= 8.0 or r.size.y <= 2.0:
			continue
		var gap: float = 4.0
		var pip_w: float = maxf(6.0, (r.size.x - gap * float(pe.count - 1)) / float(pe.count))
		var pip_h: float = minf(4.0, r.size.y)
		var py: float = floorf(r.position.y + (r.size.y - pip_h) * 0.5)
		for idx: int in range(pe.count):
			var px: float = floorf(r.position.x + float(idx) * (pip_w + gap))
			var col: Color = rail_accent if idx == pe.active_idx else Color(0.95, 0.94, 0.91, 0.16)
			draw_rect(Rect2(Vector2(px, py), Vector2(pip_w, pip_h)), col, true)

	# 6) Registered dual-layer segmented attribute bars (also inside the exact same single batch!)
	for bar: BarSlotEntry in _bars:
		if bar.ctrl == null or not bar.ctrl.is_visible_in_tree():
			continue
		var r: Rect2 = bar.ctrl.get_global_rect()
		r.position -= origin
		AttributeCapBar.draw_bar_into(self, r, bar.cur_val, bar.cap_val, bar.floor_val, _accent_color)

	# 7) Registered batched text slots (single font-atlas draw call AFTER all untextured quads!)
	if not _text_slots.is_empty():
		var font: Font = ThemeDB.fallback_font
		if font != null:
			for ts: TextSlotEntry in _text_slots:
				if ts.ctrl == null or not ts.ctrl.is_visible_in_tree() or ts.text.is_empty():
					continue
				var r: Rect2 = ts.ctrl.get_global_rect()
				r.position -= origin
				if r.size.x <= 2.0 or r.size.y <= 2.0:
					continue
				var baseline_y: float = r.position.y + (r.size.y - font.get_height(ts.font_size)) * 0.5 + font.get_ascent(ts.font_size)
				draw_string(font, Vector2(r.position.x, baseline_y), ts.text, ts.alignment, r.size.x, ts.font_size, ts.color)


func _draw_rail_chip(
	r: Rect2,
	selected: bool,
	focused: bool,
	hovered: bool,
	pressed: bool,
	disabled: bool,
	accent: Color,
	seed_val: int
) -> void:
	if disabled:
		draw_rect(r, BroadcastTheme.COLOR_SLATE_DISABLED, true)
		_draw_frame(r, 1.0, Color(0.18, 0.22, 0.30, 0.55))
		return

	if selected or pressed:
		draw_rect(r, BroadcastTheme.COLOR_SLATE_CONTROL_ACTIVE, true)
		_draw_frame(r, 1.0, Color(accent.r, accent.g, accent.b, 0.72))
		# Crisp left accent post + seeded chalk-stroke bottom highlight
		draw_rect(Rect2(r.position, Vector2(4.0, r.size.y)), accent, true)
		BroadcastTheme.draw_chalk_stroke(
			self,
			Vector2(r.position.x + 5.0, r.end.y - 3.0),
			Vector2(r.end.x - 2.0, r.end.y - 3.0),
			2.0,
			accent,
			seed_val
		)
		if focused:
			draw_rect(Rect2(Vector2(r.position.x + 4.0, r.position.y), Vector2(r.size.x - 4.0, 2.0)), BroadcastTheme.COLOR_CHALK_WHITE, true)
		return

	var bg: Color = BroadcastTheme.COLOR_SLATE_CONTROL_HOVER if (hovered or focused) else BroadcastTheme.COLOR_SLATE_CONTROL
	var border_c: Color = Color(0.45, 0.52, 0.65, 0.90) if hovered else BroadcastTheme.COLOR_SLATE_CONTROL_BORDER
	draw_rect(r, bg, true)
	_draw_frame(r, 1.0, border_c)
	if focused:
		draw_rect(Rect2(Vector2(r.position.x, r.end.y - 2.5), Vector2(r.size.x, 2.5)), BroadcastTheme.COLOR_CHALK_WHITE, true)


func _draw_rail_tab(
	r: Rect2,
	selected: bool,
	focused: bool,
	hovered: bool,
	pressed: bool,
	accent: Color,
	seed_val: int
) -> void:
	if selected or pressed:
		draw_rect(r, Color(0.12, 0.15, 0.21, 0.96), true)
		BroadcastTheme.draw_chalk_stroke(
			self,
			Vector2(r.position.x + 2.0, r.end.y - 3.5),
			Vector2(r.end.x - 2.0, r.end.y - 3.5),
			3.0,
			accent,
			seed_val
		)
		if focused:
			_draw_frame(r, 1.0, BroadcastTheme.COLOR_CHALK_WHITE)
		return
	var bg: Color = Color(0.10, 0.13, 0.18, 0.88) if (hovered or focused) else Color(0.06, 0.08, 0.11, 0.72)
	draw_rect(r, bg, true)
	draw_rect(Rect2(Vector2(r.position.x, r.end.y - 1.0), Vector2(r.size.x, 1.0)), Color(0.24, 0.29, 0.39, 0.60), true)
	if focused:
		draw_rect(Rect2(Vector2(r.position.x, r.end.y - 2.0), Vector2(r.size.x, 2.0)), BroadcastTheme.COLOR_CHALK_WHITE, true)


func _draw_rail_stepper(
	r: Rect2,
	focused: bool,
	hovered: bool,
	pressed: bool,
	disabled: bool,
	accent: Color
) -> void:
	if disabled:
		draw_rect(r, BroadcastTheme.COLOR_SLATE_DISABLED, true)
		_draw_frame(r, 1.0, Color(0.18, 0.22, 0.30, 0.50))
		return
	var bg: Color = accent.lerp(BroadcastTheme.COLOR_INK, 0.35) if pressed else (BroadcastTheme.COLOR_SLATE_CONTROL_HOVER if (hovered or focused) else BroadcastTheme.COLOR_SLATE_CONTROL)
	var border_c: Color = accent if (pressed or focused) else (Color(0.45, 0.52, 0.65, 0.88) if hovered else BroadcastTheme.COLOR_SLATE_CONTROL_BORDER)
	draw_rect(r, bg, true)
	_draw_frame(r, 1.5 if focused else 1.0, border_c)


func _draw_rail_cta(
	r: Rect2,
	focused: bool,
	hovered: bool,
	pressed: bool,
	disabled: bool,
	accent: Color
) -> void:
	if disabled:
		draw_rect(r, BroadcastTheme.COLOR_SLATE_DISABLED, true)
		_draw_frame(r, 1.0, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER)
		return
	var bg: Color = BroadcastTheme.COLOR_INK if pressed else (accent.lightened(0.08) if hovered else accent)
	draw_rect(r, bg, true)
	_draw_frame(r, 2.0, BroadcastTheme.COLOR_CHALK_WHITE if focused else Color(0.04, 0.05, 0.08, 0.85))


func _draw_rail_swatch(
	r: Rect2,
	swatch_color: Color,
	selected: bool,
	focused: bool,
	hovered: bool,
	accent: Color
) -> void:
	draw_rect(r, swatch_color, true)
	if selected:
		_draw_frame(r, 2.0, BroadcastTheme.COLOR_CHALK_WHITE)
		draw_rect(Rect2(Vector2(r.position.x + 2.0, r.end.y - 4.0), Vector2(r.size.x - 4.0, 4.0)), accent, true)
		if focused:
			draw_rect(Rect2(Vector2(r.position.x + 2.0, r.position.y + 2.0), Vector2(r.size.x - 4.0, 2.0)), BroadcastTheme.COLOR_CHALK_WHITE, true)
	else:
		# Distinct focus vs selection: unselected focused swatch uses a clean chalk-white frame
		# (no orange bottom bar), leaving the orange bottom bar exclusively for the active swatch.
		if focused:
			_draw_frame(r, 2.0, BroadcastTheme.COLOR_CHALK_WHITE)
		elif hovered:
			_draw_frame(r, 1.5, Color(0.95, 0.94, 0.91, 0.85))
		else:
			_draw_frame(r, 1.0, Color(0.05, 0.06, 0.09, 0.65))


func _draw_corner_keycap(
	r: Rect2,
	focused: bool,
	hovered: bool,
	pressed: bool,
	accent: Color
) -> void:
	var bg: Color = Color(0.11, 0.14, 0.20, 0.88) if (hovered or focused or pressed) else Color(0.065, 0.080, 0.112, 0.74)
	var border_c: Color = accent if (focused or pressed) else Color(0.94, 0.95, 0.97, 0.22 if hovered else 0.14)
	draw_rect(r, bg, true)
	_draw_frame(r, 1.0, border_c)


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
			draw_rect(Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), BroadcastTheme.COLOR_CHALK, true)
		elif shoe_swatch.a > 0.0:
			draw_rect(Rect2(Vector2(r.position.x + 5.0, r.end.y - 2.0), Vector2(r.size.x - 5.0, 2.0)), accent, true)
		return

	var bg: Color = BroadcastTheme.COLOR_CHALK_FOCUS_LIFT if focused else (BroadcastTheme.COLOR_CHALK_HOVER if hovered else BroadcastTheme.COLOR_CHALK_ALT)
	var border_c: Color = Color("#AEA799") if (hovered or focused) else BroadcastTheme.COLOR_CHALK_BORDER
	draw_rect(r, bg, true)
	_draw_frame(r, 1.0, border_c)
	if shoe_swatch.a > 0.0:
		draw_rect(Rect2(Vector2(r.position.x + 1.0, r.position.y + 1.0), Vector2(5.0, r.size.y - 2.0)), shoe_swatch, true)
	if focused:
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
