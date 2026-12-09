class_name CapPreviewGrid
extends Control
## Single-pass custom _draw() 2-column visual attribute cap preview grid for Step 2 (Vitals).
## Renders all 8 potential cap bars (0-99) + live emerald/crimson delta badges in just 2 draw calls
## (1 untextured triangle batch for tracks/fills/frames + 1 font-atlas text batch for labels).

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
var _accent_color: Color = Color("#e4572e")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(400.0, 148.0)


func set_caps(
	caps: Dictionary[String, int],
	neutral_caps: Dictionary[String, int],
	accent_color: Color
) -> void:
	_caps = caps.duplicate()
	_neutral_caps = neutral_caps.duplicate()
	_accent_color = BroadcastTheme.ensure_visible_accent(accent_color)
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 24.0 or h <= 40.0 or _caps.is_empty():
		return

	var pad_x: float = 14.0
	var pad_y: float = 10.0
	var header_h: float = 20.0
	var footer_h: float = 18.0
	var col_gap: float = 20.0
	var col_w: float = (w - pad_x * 2.0 - col_gap) * 0.5
	var grid_top: float = pad_y + header_h + 8.0
	var grid_h: float = maxf(64.0, h - grid_top - pad_y - footer_h - 4.0)
	var row_h: float = grid_h / 4.0

	var label_w: float = 56.0
	var readout_w: float = 70.0
	var bar_h: float = minf(16.0, maxf(11.0, row_h * 0.42))
	var bar_w: float = maxf(48.0, col_w - label_w - readout_w - 10.0)

	# --- PASS 1: Single untextured GL_TRIANGLES batch (panel + all 8 bars + ticks + borders) ---
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color("#EFECE4"), true)
	_draw_frame(Rect2(Vector2.ZERO, Vector2(w, h)), 1.0, BroadcastTheme.COLOR_CHALK_BORDER)
	draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(4.0, h)), _accent_color, true)
	draw_rect(Rect2(Vector2(pad_x, pad_y + header_h), Vector2(w - pad_x * 2.0, 1.0)), BroadcastTheme.COLOR_CHALK_BORDER, true)
	draw_rect(Rect2(Vector2(pad_x, h - pad_y - footer_h), Vector2(w - pad_x * 2.0, 1.0)), BroadcastTheme.COLOR_CHALK_BORDER, true)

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

		# Track
		draw_rect(bar_rect, BroadcastTheme.COLOR_CAP_TRACK, true)

		# Neutral baseline ghost marker (shows where neutral cap sat before physical adjustments)
		var neu_w: float = (bar_w - 2.0) * (float(neu_val) / MAX_RATING_FLOAT)
		var cap_w: float = (bar_w - 2.0) * (float(cap_val) / MAX_RATING_FLOAT)
		if neu_w > cap_w:
			draw_rect(Rect2(Vector2(bx + 1.0, by + 1.0), Vector2(neu_w, bar_h - 2.0)), Color("#DFC5C2"), true)

		# Current computed cap bar
		var fill_c: Color = BroadcastTheme.COLOR_INK
		if diff > 0:
			fill_c = BroadcastTheme.COLOR_OK
		elif diff < 0:
			fill_c = BroadcastTheme.COLOR_WARN
		if cap_w > 0.5:
			draw_rect(Rect2(Vector2(bx + 1.0, by + 1.0), Vector2(cap_w, bar_h - 2.0)), fill_c, true)

		# Subtle 25 / 50 / 75 ticks
		for tick_pct: float in [0.25, 0.50, 0.75]:
			var tx: float = floorf(bx + 1.0 + (bar_w - 2.0) * tick_pct)
			draw_rect(Rect2(Vector2(tx, by + 1.0), Vector2(1.0, bar_h - 2.0)), Color(1.0, 1.0, 1.0, 0.25), true)

		_draw_frame(bar_rect, 1.0, Color("#40485A"))

	# --- PASS 2: Single font-atlas text batch (header + all 8 stat names, cap values & deltas) ---
	var font: Font = get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	if font == null:
		return

	var hdr_baseline: float = pad_y + 13.0
	draw_string(
		font,
		Vector2(pad_x, hdr_baseline),
		"LIVE MAX POTENTIAL CAPS   ·   SHIFTED BY HEIGHT / WEIGHT / WINGSPAN",
		HORIZONTAL_ALIGNMENT_LEFT,
		w - pad_x * 2.0,
		11,
		BroadcastTheme.COLOR_TEXT_MUTED_DARK
	)

	var font_sz: int = 12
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
			label_w - 4.0,
			font_sz,
			BroadcastTheme.COLOR_TEXT_DARK
		)

		var readout_x: float = cx + label_w + bar_w + 6.0
		var num_str: String = "%d" % cap_val
		var delta_str: String = ""
		var readout_col: Color = BroadcastTheme.COLOR_TEXT_DARK
		if diff > 0:
			delta_str = " +%d" % diff
			readout_col = BroadcastTheme.COLOR_OK
		elif diff < 0:
			delta_str = " %d" % diff
			readout_col = BroadcastTheme.COLOR_WARN

		draw_string(
			font,
			Vector2(readout_x, baseline_y),
			num_str + delta_str,
			HORIZONTAL_ALIGNMENT_RIGHT,
			readout_w,
			font_sz,
			readout_col
		)

	var foot_y: float = h - pad_y - 3.0
	draw_string(
		font,
		Vector2(pad_x, foot_y),
		"GREEN = GAIN VS POS AVG   ·   RED = TRADE-OFF   ·   CAPS SCALE 0-99",
		HORIZONTAL_ALIGNMENT_LEFT,
		w - pad_x * 2.0,
		10,
		BroadcastTheme.COLOR_TEXT_MUTED_DARK
	)


func _draw_frame(r: Rect2, bw: float, col: Color) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, bw)), col, true)
	draw_rect(Rect2(Vector2(r.position.x, r.end.y - bw), Vector2(r.size.x, bw)), col, true)
	draw_rect(Rect2(Vector2(r.position.x, r.position.y + bw), Vector2(bw, maxf(0.0, r.size.y - bw * 2.0))), col, true)
	draw_rect(Rect2(Vector2(r.end.x - bw, r.position.y + bw), Vector2(bw, maxf(0.0, r.size.y - bw * 2.0))), col, true)
