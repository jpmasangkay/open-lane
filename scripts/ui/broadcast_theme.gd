class_name BroadcastTheme
extends RefCounted
## Reusable procedural NBA 2K / BallSZN sports-broadcast UI theme module (Phases 2B-7).
## Pure StyleBoxFlat + Theme code: sharp 0-2px corners, deep broadcast ink (#131720),
## crisp chalk white (#F4F1EA), thick 2px ink borders, solid team-accent bars,
## and high-contrast inversion/accent focus states for touch + gamepad ergonomics.

const COLOR_INK: Color = Color("#131720")
const COLOR_INK_ELEVATED: Color = Color("#1C2331")
const COLOR_INK_MUTED: Color = Color("#2C3548")
const COLOR_CHALK: Color = Color("#F2EFE9")
const COLOR_CHALK_ALT: Color = Color("#E8E3D8")
const COLOR_CHALK_HOVER: Color = Color("#DFD9CC")
const COLOR_CHALK_BORDER: Color = Color("#C9C2B4")
const COLOR_CHALK_DISABLED: Color = Color("#EFECE4")
const COLOR_CHALK_FOCUS_LIFT: Color = Color("#F8F5EE")
const COLOR_CHALK_RULE: Color = Color("#C4BCB0")
const COLOR_INPUT_BG: Color = Color("#FCFBF8")
const COLOR_BORDER_INK: Color = Color("#0B0E14")

# Chalk-and-Scoreboard Rail palette (Dayton concrete + arena slate, scales to NBA Finals arenas)
const COLOR_RAIL_BG: Color = Color(0.071, 0.086, 0.118, 0.91) # #12161E @ 91%
const COLOR_RAIL_BORDER: Color = Color(0.20, 0.25, 0.34, 0.90)
const COLOR_SLATE_WELL: Color = Color(0.051, 0.064, 0.090, 0.94)
const COLOR_SLATE_CONTROL: Color = Color(0.114, 0.141, 0.196, 0.94)
const COLOR_SLATE_CONTROL_HOVER: Color = Color(0.165, 0.204, 0.278, 0.96)
const COLOR_SLATE_CONTROL_ACTIVE: Color = Color(0.145, 0.180, 0.248, 0.98)
const COLOR_SLATE_CONTROL_BORDER: Color = Color(0.24, 0.29, 0.39, 0.80)
const COLOR_SLATE_DISABLED: Color = Color(0.082, 0.098, 0.133, 0.72)
const COLOR_CHALK_WHITE: Color = Color("#F2EFE9")
const COLOR_CHALK_MUTED: Color = Color("#94A0B4")
const COLOR_CHALK_DIM: Color = Color("#59647A")
const COLOR_DAYTON_ACCENT: Color = Color("#EE8B26")
const COLOR_SCORE_OK: Color = Color("#34D399")
const COLOR_SCORE_WARN: Color = Color("#F87171")
const COLOR_SCORE_TRACK: Color = Color("#0A0D13")
const COLOR_SCORE_CEILING: Color = Color("#283246")
const COLOR_SCORE_FLOOR: Color = Color("#5C6982")

const COLOR_TEXT_DARK: Color = Color("#131720")
const COLOR_TEXT_MUTED_DARK: Color = Color("#4B5468")
const COLOR_TEXT_DISABLED_DARK: Color = Color("#9A9489")
const COLOR_TEXT_LIGHT: Color = Color("#F2EFE9")
const COLOR_TEXT_MUTED_LIGHT: Color = Color("#94A0B4")

const COLOR_OK: Color = Color("#218854")
const COLOR_WARN: Color = Color("#C0392B")
const COLOR_CAP_TRACK: Color = Color("#D8D2C5")
const COLOR_CAP_CEILING: Color = Color("#ADB6C8")

const COLOR_TELEMETRY_BG: Color = Color(0.065, 0.080, 0.112, 0.74)
const COLOR_TELEMETRY_BORDER: Color = Color(0.94, 0.95, 0.97, 0.14)
const COLOR_TELEMETRY_TEXT: Color = Color(0.92, 0.94, 0.96, 0.92)
const COLOR_TELEMETRY_OK_TINT: Color = Color(0.68, 0.94, 0.78, 0.95)
const COLOR_TELEMETRY_WARN_TINT: Color = Color(0.98, 0.56, 0.52, 0.98)

const BORDER_THICK: int = 2
const FOCUS_BORDER: int = 4
const CORNER_SHARP: int = 0
const CORNER_TIGHT: int = 2
const MIN_TOUCH_HEIGHT: float = 44.0


static func contrast_text_for(bg: Color) -> Color:
	# sRGB luminance threshold ensuring crisp readability on any team accent color.
	return COLOR_TEXT_DARK if bg.get_luminance() > 0.46 else COLOR_TEXT_LIGHT


static func ensure_visible_accent(accent: Color) -> Color:
	# Keeps very pale team accents (e.g. Dunbar White #F8FAFC) legible on chalk panels.
	if accent.get_luminance() > 0.76:
		return Color("#1D4ED8")
	return accent


static func resolve_rail_accent(venue_accent: Color) -> Color:
	# Keeps the focused scoreboard accent luminous on dark concrete/arena-slate (#12161E).
	# Warms Salem Ave Driveway's terracotta-orange into vivid Dayton orange-gold while
	# faithfully preserving team accents across HS, NCAA, and NBA Finals arenas.
	if venue_accent.is_equal_approx(Color("#e4572e")):
		return COLOR_DAYTON_ACCENT
	if venue_accent.get_luminance() < 0.16:
		return venue_accent.lerp(COLOR_DAYTON_ACCENT, 0.55)
	return venue_accent


static func draw_chalk_stroke(
	canvas: CanvasItem,
	p_from: Vector2,
	p_to: Vector2,
	thickness: float,
	color: Color,
	seed_val: int = 101
) -> void:
	## Deterministic seeded chalk-stroke underline/selection bar rendered purely via draw_rect()
	## so it batches inside a single untextured GL_TRIANGLES call with zero imported textures.
	var dx: float = p_to.x - p_from.x
	var length: float = absf(dx)
	if length < 4.0 or thickness <= 0.0:
		return
	var x0: float = minf(p_from.x, p_to.x)
	var base_y: float = floorf(p_from.y)
	var seg_count: int = clampi(int(length / 34.0), 4, 12)
	var seg_w: float = length / float(seg_count)
	var state: int = absi(seed_val * 73856093 + 19349663)

	for i: int in range(seg_count):
		state = (state * 1103515245 + 12345) & 0x7FFFFFFF
		var r0: float = float(state & 0xFF) / 255.0
		state = (state * 1103515245 + 12345) & 0x7FFFFFFF
		var r1: float = float(state & 0xFF) / 255.0
		var edge_taper: float = 0.72 if (i == 0 or i == seg_count - 1) else 1.0
		var seg_h: float = maxf(1.0, thickness * edge_taper * (0.86 + r0 * 0.24))
		var y_jitter: float = (r1 - 0.5) * 0.9
		var alpha_mod: float = (0.78 + r0 * 0.22) * (0.82 if (i == 0 or i == seg_count - 1) else 1.0)
		var seg_col: Color = Color(color.r, color.g, color.b, color.a * alpha_mod)
		var sx: float = floorf(x0 + float(i) * seg_w)
		var sw: float = ceilf(seg_w) + 0.5
		canvas.draw_rect(Rect2(Vector2(sx, base_y + y_jitter), Vector2(sw, seg_h)), seg_col, true)
		# Sparse subtle chalk-dust grain fleck along upper/lower edge (restraint!)
		if r1 > 0.72:
			var speck_col: Color = Color(color.r, color.g, color.b, color.a * 0.32)
			canvas.draw_rect(Rect2(Vector2(sx + seg_w * r0, base_y - 1.0), Vector2(2.0, 1.0)), speck_col, true)


static func build_dark_rail_theme(accent: Color) -> Theme:
	var theme: Theme = Theme.new()
	var ui_accent: Color = resolve_rail_accent(accent)

	theme.set_color("font_color", "Label", COLOR_CHALK_WHITE)
	theme.set_font_size("font_size", "Label", 13)
	theme.set_color("font_color", "Button", COLOR_CHALK_WHITE)
	theme.set_color("font_hover_color", "Button", COLOR_CHALK_WHITE)
	theme.set_color("font_focus_color", "Button", COLOR_CHALK_WHITE)
	theme.set_color("font_pressed_color", "Button", COLOR_CHALK_WHITE)
	theme.set_color("font_disabled_color", "Button", COLOR_CHALK_DIM)
	theme.set_font_size("font_size", "Button", 12)

	var edit_normal: StyleBoxFlat = make_box(COLOR_SLATE_WELL, COLOR_SLATE_CONTROL_BORDER, 1, CORNER_SHARP, 10, 6)
	var edit_focus: StyleBoxFlat = make_box(COLOR_SLATE_WELL, ui_accent, 1, CORNER_SHARP, 10, 6)
	edit_focus.border_width_left = 4
	theme.set_stylebox("normal", "LineEdit", edit_normal)
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	theme.set_color("font_color", "LineEdit", COLOR_CHALK_WHITE)
	theme.set_color("font_placeholder_color", "LineEdit", COLOR_CHALK_DIM)
	theme.set_color("caret_color", "LineEdit", ui_accent)
	theme.set_color("selection_color", "LineEdit", Color(ui_accent.r, ui_accent.g, ui_accent.b, 0.35))
	theme.set_font_size("font_size", "LineEdit", 14)

	return theme


static func style_line_edit_dark(edit: LineEdit, accent: Color) -> void:
	assert(edit != null, "BroadcastTheme.style_line_edit_dark requires non-null LineEdit")
	var ui_accent: Color = resolve_rail_accent(accent)
	var normal: StyleBoxFlat = make_box(COLOR_SLATE_WELL, COLOR_SLATE_CONTROL_BORDER, 1, CORNER_SHARP, 10, 6)
	var focus: StyleBoxFlat = make_box(Color("#151C28"), ui_accent, 1, CORNER_SHARP, 10, 6)
	focus.border_width_left = 4
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", COLOR_CHALK_WHITE)
	edit.add_theme_color_override("font_placeholder_color", COLOR_CHALK_DIM)
	edit.add_theme_color_override("caret_color", ui_accent)
	edit.add_theme_color_override("selection_color", Color(ui_accent.r, ui_accent.g, ui_accent.b, 0.35))


static func make_box(
	bg: Color,
	border: Color,
	border_w: int = BORDER_THICK,
	corner_r: int = CORNER_TIGHT,
	pad_h: int = 10,
	pad_v: int = 6
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(corner_r)
	box.content_margin_left = float(pad_h)
	box.content_margin_right = float(pad_h)
	box.content_margin_top = float(pad_v)
	box.content_margin_bottom = float(pad_v)
	box.anti_aliasing = false
	return box


static func make_card_chalk(accent: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = make_box(COLOR_CHALK, COLOR_BORDER_INK, BORDER_THICK, CORNER_SHARP, 0, 0)
	box.border_width_top = 4
	box.border_color = COLOR_BORDER_INK
	# Subtle crisp drop shadow so the chalk card separates cleanly from the 3D driveway court
	box.shadow_color = Color(0.04, 0.05, 0.08, 0.28)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0.0, 3.0)
	if accent.a > 0.0:
		# Accent bar is rendered as an explicit solid header strip; keep card frame pure ink.
		pass
	return box


static func make_card_ink(accent: Color, left_accent_bar: bool = true) -> StyleBoxFlat:
	var box: StyleBoxFlat = make_box(COLOR_INK, COLOR_BORDER_INK, BORDER_THICK, CORNER_SHARP, 12, 8)
	if left_accent_bar:
		box.border_width_left = 6
		box.border_color = accent
	return box


static func make_inset_chalk() -> StyleBoxFlat:
	return make_box(COLOR_CHALK_DISABLED, COLOR_CHALK_BORDER, 1, CORNER_SHARP, 10, 8)


static func make_header_bar(accent: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = make_box(COLOR_INK, COLOR_BORDER_INK, 0, CORNER_SHARP, 12, 4)
	box.border_width_top = 4
	box.border_width_bottom = 2
	box.border_color = accent
	return box


static func build_theme(accent: Color) -> Theme:
	var theme: Theme = Theme.new()
	var panel_accent: Color = ensure_visible_accent(accent)

	theme.set_stylebox("panel", "PanelContainer", make_card_chalk(panel_accent))
	theme.set_color("font_color", "Label", COLOR_TEXT_DARK)
	theme.set_font_size("font_size", "Label", 14)

	var btn_normal: StyleBoxFlat = make_box(COLOR_CHALK_ALT, COLOR_CHALK_BORDER, 1, CORNER_SHARP, 10, 6)
	var btn_hover: StyleBoxFlat = make_box(COLOR_CHALK_HOVER, Color("#AEA799"), 1, CORNER_SHARP, 10, 6)
	var btn_focus: StyleBoxFlat = make_box(COLOR_CHALK_FOCUS_LIFT, COLOR_CHALK_BORDER, 1, CORNER_SHARP, 10, 6)
	btn_focus.border_width_bottom = 3
	btn_focus.border_color = panel_accent
	var btn_pressed: StyleBoxFlat = make_box(COLOR_INK, panel_accent, 1, CORNER_SHARP, 10, 6)
	btn_pressed.border_width_left = 5
	var btn_disabled: StyleBoxFlat = make_box(COLOR_CHALK_DISABLED, Color("#DCD6C9"), 1, CORNER_SHARP, 10, 6)

	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("focus", "Button", btn_focus)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("disabled", "Button", btn_disabled)
	theme.set_color("font_color", "Button", COLOR_TEXT_DARK)
	theme.set_color("font_hover_color", "Button", COLOR_TEXT_DARK)
	theme.set_color("font_focus_color", "Button", COLOR_TEXT_DARK)
	theme.set_color("font_pressed_color", "Button", COLOR_TEXT_LIGHT)
	theme.set_color("font_disabled_color", "Button", COLOR_TEXT_DISABLED_DARK)
	theme.set_font_size("font_size", "Button", 13)

	var edit_normal: StyleBoxFlat = make_box(COLOR_INPUT_BG, Color("#AEA799"), 1, CORNER_SHARP, 10, 6)
	var edit_focus: StyleBoxFlat = make_box(COLOR_INPUT_BG, panel_accent, BORDER_THICK, CORNER_SHARP, 10, 6)
	edit_focus.border_width_left = 4
	theme.set_stylebox("normal", "LineEdit", edit_normal)
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	theme.set_color("font_color", "LineEdit", COLOR_TEXT_DARK)
	theme.set_color("font_placeholder_color", "LineEdit", COLOR_TEXT_MUTED_DARK)
	theme.set_color("caret_color", "LineEdit", COLOR_TEXT_DARK)
	theme.set_color("selection_color", "LineEdit", panel_accent)
	theme.set_font_size("font_size", "LineEdit", 15)

	var sep: StyleBoxFlat = StyleBoxFlat.new()
	sep.bg_color = COLOR_CHALK_RULE
	sep.content_margin_top = 1.0
	sep.content_margin_bottom = 1.0
	theme.set_stylebox("separator", "HSeparator", sep)

	return theme


static func style_button_chalk(btn: Button, selected: bool, accent: Color, pad_h: int = 8) -> void:
	assert(btn != null, "BroadcastTheme.style_button_chalk requires non-null Button")
	var ui_accent: Color = ensure_visible_accent(accent)

	# Selected = deep broadcast ink fill + crisp 5px left accent bar.
	# Unselected = flat warm-stone (#E8E3D8) + subtle 1px muted border (#C9C2B4).
	# Focused = subtle bottom accent underline only (never reads as a second active selection).
	var normal: StyleBoxFlat = make_box(
		COLOR_INK if selected else COLOR_CHALK_ALT,
		ui_accent if selected else COLOR_CHALK_BORDER,
		0 if selected else 1,
		CORNER_SHARP,
		pad_h,
		4
	)
	if selected:
		normal.border_width_left = 5

	var hover: StyleBoxFlat = make_box(
		COLOR_INK_ELEVATED if selected else COLOR_CHALK_HOVER,
		ui_accent if selected else Color("#AEA799"),
		0 if selected else 1,
		CORNER_SHARP,
		pad_h,
		4
	)
	if selected:
		hover.border_width_left = 5

	var focus: StyleBoxFlat = make_box(
		COLOR_INK if selected else COLOR_CHALK_FOCUS_LIFT,
		COLOR_CHALK if selected else ui_accent,
		0 if selected else 1,
		CORNER_SHARP,
		pad_h,
		4
	)
	if selected:
		focus.border_width_left = 5
		focus.border_width_bottom = 3
		focus.border_color = COLOR_CHALK
	else:
		focus.border_width_bottom = 3
		focus.border_color = ui_accent

	var pressed: StyleBoxFlat = make_box(COLOR_INK, ui_accent, 0, CORNER_SHARP, pad_h, 4)
	pressed.border_width_left = 5
	var disabled: StyleBoxFlat = make_box(COLOR_CHALK_DISABLED, Color("#DCD6C9"), 1, CORNER_SHARP, pad_h, 4)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)

	var normal_txt: Color = COLOR_TEXT_LIGHT if selected else COLOR_TEXT_DARK
	btn.add_theme_color_override("font_color", normal_txt)
	btn.add_theme_color_override("font_hover_color", normal_txt)
	btn.add_theme_color_override("font_focus_color", normal_txt)
	btn.add_theme_color_override("font_pressed_color", COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_disabled_color", COLOR_TEXT_DISABLED_DARK)


static func style_button_cta(btn: Button, accent: Color, pad_h: int = 14) -> void:
	assert(btn != null, "BroadcastTheme.style_button_cta requires non-null Button")
	var ui_accent: Color = ensure_visible_accent(accent)
	var fg: Color = contrast_text_for(ui_accent)

	var normal: StyleBoxFlat = make_box(ui_accent, COLOR_BORDER_INK, BORDER_THICK, CORNER_SHARP, pad_h, 6)
	var hover: StyleBoxFlat = make_box(ui_accent.lerp(COLOR_INK, 0.18), COLOR_BORDER_INK, BORDER_THICK, CORNER_SHARP, pad_h, 6)
	var focus: StyleBoxFlat = make_box(COLOR_INK, ui_accent, FOCUS_BORDER, CORNER_SHARP, pad_h, 6)
	var pressed: StyleBoxFlat = make_box(COLOR_BORDER_INK, ui_accent, BORDER_THICK, CORNER_SHARP, pad_h, 6)
	var disabled: StyleBoxFlat = make_box(COLOR_CHALK_RULE, COLOR_TEXT_MUTED_DARK, BORDER_THICK, CORNER_SHARP, pad_h, 6)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)

	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_focus_color", COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_pressed_color", COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_disabled_color", COLOR_TEXT_MUTED_DARK)


static func style_button_dark(btn: Button, selected: bool, accent: Color, pad_h: int = 10) -> void:
	assert(btn != null, "BroadcastTheme.style_button_dark requires non-null Button")
	var ui_accent: Color = accent if accent.get_luminance() > 0.15 else COLOR_CHALK
	var fg_sel: Color = contrast_text_for(ui_accent)

	var normal: StyleBoxFlat = make_box(
		ui_accent if selected else COLOR_INK_ELEVATED,
		COLOR_BORDER_INK if selected else COLOR_INK_MUTED,
		BORDER_THICK,
		CORNER_SHARP,
		pad_h,
		4
	)
	var hover: StyleBoxFlat = make_box(
		ui_accent if selected else COLOR_INK_MUTED,
		ui_accent,
		BORDER_THICK,
		CORNER_SHARP,
		pad_h,
		4
	)
	var focus: StyleBoxFlat = make_box(
		COLOR_CHALK,
		ui_accent,
		FOCUS_BORDER,
		CORNER_SHARP,
		pad_h,
		4
	)
	var pressed: StyleBoxFlat = make_box(ui_accent, COLOR_CHALK, BORDER_THICK, CORNER_SHARP, pad_h, 4)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("pressed", pressed)

	btn.add_theme_color_override("font_color", fg_sel if selected else COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_hover_color", fg_sel if selected else COLOR_TEXT_LIGHT)
	btn.add_theme_color_override("font_focus_color", COLOR_TEXT_DARK)
	btn.add_theme_color_override("font_pressed_color", fg_sel)


static func style_line_edit(edit: LineEdit, accent: Color) -> void:
	assert(edit != null, "BroadcastTheme.style_line_edit requires non-null LineEdit")
	var ui_accent: Color = ensure_visible_accent(accent)
	var normal: StyleBoxFlat = make_box(COLOR_INPUT_BG, Color("#AEA799"), 1, CORNER_SHARP, 10, 6)
	var focus: StyleBoxFlat = make_box(COLOR_INPUT_BG, ui_accent, BORDER_THICK, CORNER_SHARP, 10, 6)
	focus.border_width_left = 4
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", COLOR_TEXT_DARK)
	edit.add_theme_color_override("font_placeholder_color", COLOR_TEXT_MUTED_DARK)
	edit.add_theme_color_override("caret_color", COLOR_TEXT_DARK)
	edit.add_theme_color_override("selection_color", ui_accent)


static func style_swatch_button(
	btn: Button,
	swatch_color: Color,
	selected: bool,
	accent: Color
) -> void:
	assert(btn != null, "BroadcastTheme.style_swatch_button requires non-null Button")
	var ui_accent: Color = ensure_visible_accent(accent)
	var fg: Color = contrast_text_for(swatch_color)

	var normal: StyleBoxFlat = make_box(
		swatch_color,
		COLOR_BORDER_INK,
		BORDER_THICK,
		CORNER_SHARP,
		2,
		2
	)
	if selected:
		normal.border_width_left = 3
		normal.border_width_right = 3
		normal.border_width_top = 3
		normal.border_width_bottom = 5
		normal.border_color = COLOR_BORDER_INK

	var hover: StyleBoxFlat = make_box(swatch_color, ui_accent, 3, CORNER_SHARP, 2, 2)
	var focus: StyleBoxFlat = make_box(swatch_color, ui_accent, FOCUS_BORDER, CORNER_SHARP, 2, 2)
	var pressed: StyleBoxFlat = make_box(swatch_color.darkened(0.12), COLOR_BORDER_INK, 3, CORNER_SHARP, 2, 2)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("pressed", pressed)

	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_focus_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)


static func style_telemetry_panel(panel: PanelContainer) -> void:
	assert(panel != null, "BroadcastTheme.style_telemetry_panel requires non-null PanelContainer")
	var box: StyleBoxFlat = make_box(COLOR_TELEMETRY_BG, COLOR_TELEMETRY_BORDER, 1, CORNER_SHARP, 8, 4)
	panel.add_theme_stylebox_override("panel", box)


static func style_telemetry_toggle(btn: Button) -> void:
	assert(btn != null, "BroadcastTheme.style_telemetry_toggle requires non-null Button")
	var normal: StyleBoxFlat = make_box(COLOR_TELEMETRY_BG, COLOR_TELEMETRY_BORDER, 1, CORNER_SHARP, 8, 3)
	var hover: StyleBoxFlat = make_box(Color(0.12, 0.14, 0.20, 0.86), Color(1.0, 1.0, 1.0, 0.28), 1, CORNER_SHARP, 8, 3)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_color_override("font_color", COLOR_TELEMETRY_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
