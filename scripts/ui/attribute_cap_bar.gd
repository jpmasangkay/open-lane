class_name AttributeCapBar
extends Control
## Procedural dual-layer scoreboard attribute bar (0-99) for dark concrete/arena-slate rails.
## Renders current allocated rating, potential cap ceiling, 10-point scoreboard ticks,
## and crisp chalk ceiling marker purely via filled draw_rect() calls (1 GL_TRIANGLES batch).

const MAX_RATING_FLOAT: float = 99.0

var _current_value: int = 50
var _max_cap: int = 85
var _floor_value: int = 45
var _accent_color: Color = Color("#EE8B26")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(110.0, 20.0)


func set_values(current_value: int, max_cap: int, floor_value: int, accent_color: Color) -> void:
	var clamped_cap: int = clampi(max_cap, 0, 99)
	var clamped_floor: int = clampi(floor_value, 0, clamped_cap)
	var clamped_cur: int = clampi(current_value, 0, clamped_cap)
	var resolved_accent: Color = BroadcastTheme.resolve_rail_accent(accent_color)
	if (
		_current_value == clamped_cur
		and _max_cap == clamped_cap
		and _floor_value == clamped_floor
		and _accent_color.is_equal_approx(resolved_accent)
	):
		return
	_current_value = clamped_cur
	_max_cap = clamped_cap
	_floor_value = clamped_floor
	_accent_color = resolved_accent
	queue_redraw()


func get_current_value() -> int:
	return _current_value


func get_max_cap() -> int:
	return _max_cap


func _draw() -> void:
	draw_bar_into(self, Rect2(Vector2.ZERO, size), _current_value, _max_cap, _floor_value, _accent_color)


static func draw_bar_into(
	canvas: CanvasItem,
	rect: Rect2,
	current_value: int,
	max_cap: int,
	floor_value: int,
	accent_color: Color
) -> void:
	var w: float = rect.size.x
	var h: float = rect.size.y
	if w <= 4.0 or h <= 4.0:
		return

	var ox: float = rect.position.x
	var oy: float = rect.position.y
	var pad: float = 1.0
	var inner_w: float = maxf(1.0, w - pad * 2.0)
	var inner_h: float = maxf(1.0, h - pad * 2.0)
	var clamped_cap: int = clampi(max_cap, 0, 99)
	var clamped_floor: int = clampi(floor_value, 0, clamped_cap)
	var clamped_cur: int = clampi(current_value, 0, clamped_cap)
	var ui_accent: Color = BroadcastTheme.resolve_rail_accent(accent_color)

	# 1) Recessed dark scoreboard track
	canvas.draw_rect(Rect2(Vector2(ox, oy), Vector2(w, h)), BroadcastTheme.COLOR_SCORE_TRACK, true)

	# 2) Potential cap ceiling range (0 .. max_cap / 99)
	var cap_ratio: float = clampf(float(clamped_cap) / MAX_RATING_FLOAT, 0.0, 1.0)
	var cap_w: float = inner_w * cap_ratio
	if cap_w > 0.5:
		canvas.draw_rect(
			Rect2(Vector2(ox + pad, oy + pad), Vector2(cap_w, inner_h)),
			BroadcastTheme.COLOR_SCORE_CEILING,
			true
		)

	# 3) Allocated rating: baseline floor in cool slate, invested points in luminous focused accent
	var cur_ratio: float = clampf(float(clamped_cur) / MAX_RATING_FLOAT, 0.0, 1.0)
	var cur_w: float = inner_w * cur_ratio
	if cur_w > 0.5:
		var floor_ratio: float = clampf(float(clamped_floor) / MAX_RATING_FLOAT, 0.0, cur_ratio)
		var floor_w: float = inner_w * floor_ratio
		if floor_w > 0.5:
			canvas.draw_rect(
				Rect2(Vector2(ox + pad, oy + pad), Vector2(floor_w, inner_h)),
				BroadcastTheme.COLOR_SCORE_FLOOR,
				true
			)
		var added_w: float = cur_w - floor_w
		if added_w > 0.5:
			canvas.draw_rect(
				Rect2(Vector2(ox + pad + floor_w, oy + pad), Vector2(added_w, inner_h)),
				ui_accent,
				true
			)

	# 4) Scoreboard 10-point LED dividers
	for tick_idx: int in range(1, 10):
		var tx: float = floorf(ox + pad + inner_w * (float(tick_idx * 10) / MAX_RATING_FLOAT))
		var tick_col: Color = Color(0.05, 0.07, 0.10, 0.55) if (tick_idx * 10) <= clamped_cur else Color(0.95, 0.94, 0.91, 0.10)
		canvas.draw_rect(Rect2(Vector2(tx, oy + pad), Vector2(1.0, inner_h)), tick_col, true)

	# 5) Crisp chalk potential ceiling marker
	if clamped_cap > 0 and clamped_cap < 99:
		var cap_x: float = floorf(ox + pad + cap_w)
		canvas.draw_rect(Rect2(Vector2(cap_x - 1.0, oy + pad), Vector2(2.0, inner_h)), BroadcastTheme.COLOR_CHALK_WHITE, true)

	# 6) Subtle 1px slate frame
	var b: float = 1.0
	var edge_c: Color = Color(0.24, 0.30, 0.40, 0.85)
	canvas.draw_rect(Rect2(Vector2(ox, oy), Vector2(w, b)), edge_c, true)
	canvas.draw_rect(Rect2(Vector2(ox, oy + h - b), Vector2(w, b)), edge_c, true)
	canvas.draw_rect(Rect2(Vector2(ox, oy + b), Vector2(b, h - b * 2.0)), edge_c, true)
	canvas.draw_rect(Rect2(Vector2(ox + w - b, oy + b), Vector2(b, h - b * 2.0)), edge_c, true)
