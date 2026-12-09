class_name AttributeCapBar
extends Control
## Procedural dual-layer sports-broadcast attribute bar (0-99).
## Renders current allocated rating, potential cap ceiling, 10-point broadcast segment ticks,
## and hard cap wall purely via Control._draw() (zero textures, 1 canvas item).

const MAX_RATING_FLOAT: float = 99.0

var _current_value: int = 50
var _max_cap: int = 85
var _floor_value: int = 45
var _accent_color: Color = Color("#e4572e")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(120.0, 22.0)


func set_values(current_value: int, max_cap: int, floor_value: int, accent_color: Color) -> void:
	var clamped_cap: int = clampi(max_cap, 0, 99)
	var clamped_floor: int = clampi(floor_value, 0, clamped_cap)
	var clamped_cur: int = clampi(current_value, 0, clamped_cap)
	var resolved_accent: Color = BroadcastTheme.ensure_visible_accent(accent_color)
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
	var w: float = size.x
	var h: float = size.y
	if w <= 4.0 or h <= 4.0:
		return

	var pad: float = 2.0
	var inner_w: float = maxf(1.0, w - pad * 2.0)
	var inner_h: float = maxf(1.0, h - pad * 2.0)

	# 1) Recessed 0-99 full track
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), BroadcastTheme.COLOR_CAP_TRACK, true)

	# 2) Potential cap ceiling fill (0 .. max_cap / 99)
	var cap_ratio: float = clampf(float(_max_cap) / MAX_RATING_FLOAT, 0.0, 1.0)
	var cap_w: float = inner_w * cap_ratio
	if cap_w > 0.5:
		draw_rect(
			Rect2(Vector2(pad, pad), Vector2(cap_w, inner_h)),
			BroadcastTheme.COLOR_CAP_CEILING,
			true
		)

	# 3) Current allocated fill (0 .. current_value / 99)
	var cur_ratio: float = clampf(float(_current_value) / MAX_RATING_FLOAT, 0.0, 1.0)
	var cur_w: float = inner_w * cur_ratio
	if cur_w > 0.5:
		# Base floor zone in deep broadcast ink, player-added points in bold team accent!
		var floor_ratio: float = clampf(float(_floor_value) / MAX_RATING_FLOAT, 0.0, cur_ratio)
		var floor_w: float = inner_w * floor_ratio
		if floor_w > 0.5:
			draw_rect(
				Rect2(Vector2(pad, pad), Vector2(floor_w, inner_h)),
				BroadcastTheme.COLOR_INK,
				true
			)
		var added_w: float = cur_w - floor_w
		if added_w > 0.5:
			draw_rect(
				Rect2(Vector2(pad + floor_w, pad), Vector2(added_w, inner_h)),
				_accent_color,
				true
			)

	# 4) Broadcast 10-point vertical segment ticks using filled rects (stays in single GL_TRIANGLES batch!)
	for tick_idx: int in range(1, 10):
		var tx: float = floorf(pad + inner_w * (float(tick_idx * 10) / MAX_RATING_FLOAT))
		var tick_col: Color = Color(0.96, 0.95, 0.92, 0.42) if (tick_idx * 10) <= _current_value else Color(0.12, 0.15, 0.22, 0.20)
		draw_rect(Rect2(Vector2(tx, pad), Vector2(1.0, inner_h)), tick_col, true)

	# 5) Crisp 2px dark-ink potential ceiling marker (filled rect -> zero GL_LINES batch break)
	if _max_cap > 0 and _max_cap < 99:
		var cap_x: float = floorf(pad + cap_w)
		draw_rect(Rect2(Vector2(cap_x - 1.0, pad), Vector2(2.0, inner_h)), BroadcastTheme.COLOR_BORDER_INK, true)

	# 6) Crisp 2px outer ink border (4 filled strips -> 100% single triangle batch per bar!)
	var b: float = 2.0
	draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(w, b)), BroadcastTheme.COLOR_BORDER_INK, true)
	draw_rect(Rect2(Vector2(0.0, h - b), Vector2(w, b)), BroadcastTheme.COLOR_BORDER_INK, true)
	draw_rect(Rect2(Vector2(0.0, b), Vector2(b, h - b * 2.0)), BroadcastTheme.COLOR_BORDER_INK, true)
	draw_rect(Rect2(Vector2(w - b, b), Vector2(b, h - b * 2.0)), BroadcastTheme.COLOR_BORDER_INK, true)
