class_name LedGlyphLabel
extends Control
## Procedural 5x7 dot-matrix LED / arena scoreboard display type Control (zero imported fonts).
## Reads the canonical 5x7 bitmap table directly from GlyphMeshBuilder and renders crisp
## integer-scaled LED matrix pixels in a SINGLE _draw() call (1 untextured GL_TRIANGLES batch).

const MAX_DISPLAY_CHARS: int = 48

@export var text: String = "":
	set(value):
		if text == value:
			return
		text = value
		update_minimum_size()
		queue_redraw()

@export_range(1, 10, 1) var pixel_size: int = 3:
	set(value):
		var clamped: int = clampi(value, 1, 10)
		if pixel_size == clamped:
			return
		pixel_size = clamped
		update_minimum_size()
		queue_redraw()

@export_range(0, 3, 1) var dot_gap: int = 1:
	set(value):
		var clamped: int = clampi(value, 0, 3)
		if dot_gap == clamped:
			return
		dot_gap = clamped
		queue_redraw()

@export_range(1, 3, 1) var char_spacing_cells: int = 1:
	set(value):
		var clamped: int = clampi(value, 1, 3)
		if char_spacing_cells == clamped:
			return
		char_spacing_cells = clamped
		update_minimum_size()
		queue_redraw()

@export var glyph_color: Color = Color("#F2EFE9"):
	set(value):
		if glyph_color.is_equal_approx(value):
			return
		glyph_color = value
		queue_redraw()

@export var unlit_dot_color: Color = Color(0.95, 0.94, 0.91, 0.07):
	set(value):
		if unlit_dot_color.is_equal_approx(value):
			return
		unlit_dot_color = value
		queue_redraw()

@export var show_unlit_matrix: bool = false:
	set(value):
		if show_unlit_matrix == value:
			return
		show_unlit_matrix = value
		queue_redraw()

@export var horizontal_alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT:
	set(value):
		if horizontal_alignment == value:
			return
		horizontal_alignment = value
		queue_redraw()

@export var vertical_center: bool = true:
	set(value):
		if vertical_center == value:
			return
		vertical_center = value
		queue_redraw()

var _last_drawn_quads: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _get_minimum_size() -> Vector2:
	return measure_text_pixels(text, pixel_size, char_spacing_cells)


func get_last_drawn_quad_count() -> int:
	return _last_drawn_quads


static func measure_text_pixels(
	raw_text: String,
	px_size: int = 3,
	spacing_cells: int = 1
) -> Vector2:
	var step_px: int = maxi(1, px_size)
	var sp: int = maxi(1, spacing_cells)
	var char_len: int = mini(raw_text.length(), MAX_DISPLAY_CHARS)
	var h_px: float = float(GlyphMeshBuilder.GLYPH_HEIGHT * step_px)
	if char_len <= 0:
		return Vector2(0.0, h_px)
	var total_cols: int = char_len * GlyphMeshBuilder.GLYPH_WIDTH + (char_len - 1) * sp
	return Vector2(float(total_cols * step_px), h_px)


static func count_drawn_quads(raw_text: String, include_unlit: bool = false) -> int:
	var clean: String = raw_text.substr(0, MAX_DISPLAY_CHARS).to_upper()
	var char_count: int = clean.length()
	if char_count <= 0:
		return 0
	if include_unlit:
		return char_count * GlyphMeshBuilder.GLYPH_WIDTH * GlyphMeshBuilder.GLYPH_HEIGHT
	var count: int = 0
	for char_i: int in range(char_count):
		var rows: PackedInt32Array = GlyphMeshBuilder.get_glyph_rows(clean.substr(char_i, 1))
		for r: int in range(GlyphMeshBuilder.GLYPH_HEIGHT):
			var row_bits: int = rows[r]
			if row_bits == 0:
				continue
			for c: int in range(GlyphMeshBuilder.GLYPH_WIDTH):
				if ((row_bits >> ((GlyphMeshBuilder.GLYPH_WIDTH - 1) - c)) & 1) != 0:
					count += 1
	return count


func _draw() -> void:
	var unlit: Color = unlit_dot_color if show_unlit_matrix else Color.TRANSPARENT
	_last_drawn_quads = draw_led_text_into(
		self,
		Rect2(Vector2.ZERO, size),
		text,
		pixel_size,
		dot_gap,
		glyph_color,
		horizontal_alignment,
		vertical_center,
		char_spacing_cells,
		unlit
	)


static func draw_led_text_into(
	canvas: CanvasItem,
	rect: Rect2,
	raw_text: String,
	px_size: int,
	gap_px: int,
	color: Color,
	h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	v_center: bool = true,
	spacing_cells: int = 1,
	unlit_color: Color = Color.TRANSPARENT
) -> int:
	assert(canvas != null, "LedGlyphLabel.draw_led_text_into requires a non-null CanvasItem")
	var clean: String = raw_text.substr(0, MAX_DISPLAY_CHARS).to_upper()
	var char_count: int = clean.length()
	if char_count <= 0:
		return 0

	var step_px: int = maxi(1, px_size)
	var safe_gap: int = clampi(gap_px, 0, maxi(0, step_px - 1))
	var dot_px: float = float(step_px - safe_gap)
	var sp: int = maxi(1, spacing_cells)
	var stride_cols: int = GlyphMeshBuilder.GLYPH_WIDTH + sp
	var total_cols: int = char_count * GlyphMeshBuilder.GLYPH_WIDTH + (char_count - 1) * sp
	var text_w: float = float(total_cols * step_px - safe_gap)
	var text_h: float = float(GlyphMeshBuilder.GLYPH_HEIGHT * step_px - safe_gap)

	var origin_x: float = rect.position.x
	if h_align == HORIZONTAL_ALIGNMENT_CENTER:
		origin_x = floorf(rect.position.x + (rect.size.x - text_w) * 0.5)
	elif h_align == HORIZONTAL_ALIGNMENT_RIGHT:
		origin_x = floorf(rect.position.x + rect.size.x - text_w)
	else:
		origin_x = floorf(rect.position.x)

	var origin_y: float = floorf(rect.position.y + (rect.size.y - text_h) * 0.5) if v_center else floorf(rect.position.y)
	var draw_unlit: bool = unlit_color.a > 0.001
	var dot_size_vec: Vector2 = Vector2(dot_px, dot_px)
	var quad_count: int = 0

	for char_i: int in range(char_count):
		var ch: String = clean.substr(char_i, 1)
		var rows: PackedInt32Array = GlyphMeshBuilder.get_glyph_rows(ch)
		var gx: float = origin_x + float(char_i * stride_cols * step_px)
		for r: int in range(GlyphMeshBuilder.GLYPH_HEIGHT):
			var row_bits: int = rows[r]
			var py: float = origin_y + float(r * step_px)
			if not draw_unlit and row_bits == 0:
				continue
			for c: int in range(GlyphMeshBuilder.GLYPH_WIDTH):
				var shift: int = (GlyphMeshBuilder.GLYPH_WIDTH - 1) - c
				var is_lit: bool = ((row_bits >> shift) & 1) != 0
				if is_lit:
					canvas.draw_rect(Rect2(Vector2(gx + float(c * step_px), py), dot_size_vec), color, true)
					quad_count += 1
				elif draw_unlit:
					canvas.draw_rect(Rect2(Vector2(gx + float(c * step_px), py), dot_size_vec), unlit_color, true)
					quad_count += 1

	return quad_count
