class_name CapPreviewGrid
extends Control
## Single-pass custom _draw() 2-column visual attribute cap preview grid for Step 2 (Vitals).
## Styled for the Chalk-and-Scoreboard dark concrete/arena-slate rail: renders all 8 potential
## cap bars + vivid green/red deltas in 2 draw calls (1 untextured triangle batch + 1 text batch).

const MAX_RATING_FLOAT: float = 99.0

const SHORT_LABELS: Dictionary[String, String] = {
	"shooting": "SHOOT",
	"finishing": "FINISH",
	"handles": "HANDLE",
	"passing": "PASS",
	"defense": "DEF",
	"rebounding": "REB",
	"speed": "SPEED",
	"stamina": "STAM",
}

var _caps: Dictionary[String, int] = {}
var _neutral_caps: Dictionary[String, int] = {}
var _accent_color: Color = Color("#EE8B26")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(360.0, 152.0)


func set_caps(
	caps: Dictionary[String, int],
	neutral_caps: Dictionary[String, int],
	accent_color: Color
) -> void:
	_caps = caps.duplicate()
	_neutral_caps = neutral_caps.duplicate()
	_accent_color = BroadcastTheme.resolve_rail_accent(accent_color)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 24.0 or h <= 40.0 or _caps.is_empty():
		return

	var pad_x: float = 12.0
	var pad_y: float = 8.0
	var header_h: float = 18.0
	var footer_h: float = 16.0
	var col_gap: float = 14.0
	var col_w: float = (w - pad_x * 2.0 - col_gap) * 0.5
	var grid_top: float = pad_y + header_h + 8.0
	var grid_h: float = maxf(64.0, h - grid_top - pad_y - footer_h - 4.0)
	var row_h: float = grid_h / 4.0

	var label_w: float = 48.0
	var readout_w: float = 52.0
	var bar_h: float = minf(14.0, maxf(10.0, row_h * 0.42))
	var bar_w: float = maxf(36.0, col_w - label_w - readout_w - 8.0)

	# --- PASS 1: Single untextured GL_TRIANGLES batch (dark slab + chalk rule + 8 cap bars) ---
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), BroadcastTheme.COLOR_SLATE_WELL, true)
	_draw_frame(Rect2(Vector2.ZERO, Vector2(w, h)), 1.0, BroadcastTheme.COLOR_SLATE_CONTROL_BORDER)
	draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(3.0, h)), _accent_color, true)
	BroadcastTheme.draw_chalk_stroke(
		self,
		Vector2(pad_x, pad_y + header_h + 1.0),
		Vector2(w - pad_x, pad_y + header_h + 1.0),
		1.5,
		Color(0.95, 0.94, 0.91, 0.28),
		204
	)
	draw_rect(Rect2(Vector2(pad_x, h - pad_y - footer_h), Vector2(w - pad_x * 2.0, 1.0)), Color(0.24, 0.29, 0.39, 0.55), true)

	for i: int in range(PlayerData.RATING_KEYS.size()):
		var key: String = PlayerData.RATING_KEYS[i]
		var col_idx: int = i / 4
		var row_idx: int = i % 4
		var cx: float = pad_x + float(col_idx) * (col_w + col_gap)
		var cy: float = grid_top + float(row_idx) * row_h

		var cap_val: int = clampi(_caps.get(key, 75), 0, 99)
		var neu_val: int = clampi(_neutral_caps.get(key, cap_val), 0, 99)
		var diff: int = cap_val - neu_val

		var bx: float = cx + label_w
		var by: float = floorf(cy + (row_h - bar_h) * 0.5)
		var bar_rect: Rect2 = Rect2(Vector2(bx, by), Vector2(bar_w, bar_h))

		# Dark scoreboard track
		draw_rect(bar_rect, BroadcastTheme.COLOR_SCORE_TRACK, true)

		# Neutral ghost bar if reduced by physical trade-off
		var neu_w: float = (bar_w - 2.0) * (float(neu_val) / MAX_RATING_FLOAT)
		var cap_w: float = (bar_w - 2.0) * (float(cap_val) / MAX_RATING_FLOAT)
		if neu_w > cap_w:
			draw_rect(Rect2(Vector2(bx + 1.0, by + 1.0), Vector2(neu_w, bar_h - 2.0)), Color(0.97, 0.44, 0.44, 0.24), true)

		var fill_c: Color = BroadcastTheme.COLOR_SCORE_FLOOR
		if diff > 0:
			fill_c = BroadcastTheme.COLOR_SCORE_OK
		elif diff < 0:
			fill_c = BroadcastTheme.COLOR_SCORE_WARN
		if cap_w > 0.5:
			draw_rect(Rect2(Vector2(bx + 1.0, by + 1.0), Vector2(cap_w, bar_h - 2.0)), fill_c, true)

		for tick_pct: float in [0.25, 0.50, 0.75]:
			var tx: float = floorf(bx + 1.0 + (bar_w - 2.0) * tick_pct)
			draw_rect(Rect2(Vector2(tx, by + 1.0), Vector2(1.0, bar_h - 2.0)), Color(0.06, 0.08, 0.12, 0.48), true)

		_draw_frame(bar_rect, 1.0, Color(0.24, 0.30, 0.40, 0.80))

	# --- PASS 2: Single font-atlas text batch (header + 8 stat codes + values & deltas) ---
	var font: Font = get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	if font == null:
		return

	var hdr_baseline: float = pad_y + 12.0
	draw_string(
		font,
		Vector2(pad_x, hdr_baseline),
		"LIVE POTENTIAL CAPS",
		HORIZONTAL_ALIGNMENT_LEFT,
		w - pad_x * 2.0,
		11,
		BroadcastTheme.COLOR_CHALK_MUTED
	)

	var font_sz: int = 11
	var ascent: float = font.get_ascent(font_sz)
	var descent: float = font.get_descent(font_sz)
	var text_y_off: float = (ascent - descent) * 0.5

	for i: int in range(PlayerData.RATING_KEYS.size()):
		var key: String = PlayerData.RATING_KEYS[i]
		var col_idx: int = i / 4
		var row_idx: int = i % 4
		var cx: float = pad_x + float(col_idx) * (col_w + col_gap)
		var cy: float = grid_top + float(row_idx) * row_h
		var baseline_y: float = floorf(cy + row_h * 0.5 + text_y_off)

		var cap_val: int = clampi(_caps.get(key, 75), 0, 99)
		var neu_val: int = clampi(_neutral_caps.get(key, cap_val), 0, 99)
		var diff: int = cap_val - neu_val

		draw_string(
			font,
			Vector2(cx, baseline_y),
			SHORT_LABELS[key],
			HORIZONTAL_ALIGNMENT_LEFT,
			label_w - 3.0,
			font_sz,
			BroadcastTheme.COLOR_CHALK_WHITE
		)

		var readout_x: float = cx + label_w + bar_w + 4.0
		var num_str: String = "%d" % cap_val
		var delta_str: String = ""
		var readout_col: Color = BroadcastTheme.COLOR_CHALK_WHITE
		if diff > 0:
			delta_str = "+%d" % diff
			readout_col = BroadcastTheme.COLOR_SCORE_OK
		elif diff < 0:
			delta_str = "%d" % diff
			readout_col = BroadcastTheme.COLOR_SCORE_WARN

		var combined: String = "%s %s" % [num_str, delta_str] if not delta_str.is_empty() else num_str
		draw_string(
			font,
			Vector2(readout_x, baseline_y),
			combined,
			HORIZONTAL_ALIGNMENT_RIGHT,
			readout_w,
			font_sz,
			readout_col
		)

	var foot_y: float = h - pad_y - 2.0
	draw_string(
		font,
		Vector2(pad_x, foot_y),
		"GREEN GAIN  ·  RED TRADE-OFF  ·  VS POS AVG",
		HORIZONTAL_ALIGNMENT_LEFT,
		w - pad_x * 2.0,
		10,
		BroadcastTheme.COLOR_CHALK_DIM
	)


func _draw_frame(r: Rect2, bw: float, col: Color) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, bw)), col, true)
	draw_rect(Rect2(Vector2(r.position.x, r.end.y - bw), Vector2(r.size.x, bw)), col, true)
	draw_rect(Rect2(Vector2(r.position.x, r.position.y + bw), Vector2(bw, maxf(0.0, r.size.y - bw * 2.0))), col, true)
	draw_rect(Rect2(Vector2(r.end.x - bw, r.position.y + bw), Vector2(bw, maxf(0.0, r.size.y - bw * 2.0))), col, true)
