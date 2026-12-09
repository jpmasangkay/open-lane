class_name GlyphMeshBuilder
extends RefCounted
## Procedural 5x7 bitmap glyph quad engine (zero imported fonts/textures).
## Covers A-Z, 0-9, '-', '.', "'", ':', and space. Uses 2D greedy rectangle merging
## so an entire text string compiles into a single minimal-triangle ArrayMesh draw call.

const GLYPH_WIDTH: int = 5
const GLYPH_HEIGHT: int = 7
const CHAR_SPACING_CELLS: int = 1
const MAX_TEXT_LENGTH: int = 48

# 5-bit row bitmasks (bit 4 = leftmost pixel, bit 0 = rightmost pixel), top row -> bottom row.
# Lazily populated into genuine PackedInt32Array instances to avoid typed-const nested-array coercion quirks.
static var _glyph_table: Dictionary[String, PackedInt32Array] = {}


static func _ensure_glyph_table() -> void:
	if not _glyph_table.is_empty():
		return
	_glyph_table[" "] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	_glyph_table["-"] = PackedInt32Array([0, 0, 0, 14, 0, 0, 0])
	_glyph_table["."] = PackedInt32Array([0, 0, 0, 0, 0, 12, 12])
	_glyph_table["'"] = PackedInt32Array([4, 4, 8, 0, 0, 0, 0])
	_glyph_table[":"] = PackedInt32Array([0, 12, 12, 0, 12, 12, 0])
	_glyph_table["#"] = PackedInt32Array([10, 10, 31, 10, 31, 10, 10])
	_glyph_table["+"] = PackedInt32Array([0, 4, 4, 31, 4, 4, 0])
	_glyph_table["/"] = PackedInt32Array([1, 2, 2, 4, 8, 8, 16])
	_glyph_table["\""] = PackedInt32Array([10, 10, 10, 0, 0, 0, 0])
	_glyph_table["&"] = PackedInt32Array([12, 18, 20, 8, 21, 18, 13])
	_glyph_table["!"] = PackedInt32Array([4, 4, 4, 4, 4, 0, 4])
	_glyph_table["("] = PackedInt32Array([2, 4, 8, 8, 8, 4, 2])
	_glyph_table[")"] = PackedInt32Array([8, 4, 2, 2, 2, 4, 8])
	_glyph_table["%"] = PackedInt32Array([25, 26, 2, 4, 8, 11, 19])
	_glyph_table["0"] = PackedInt32Array([14, 17, 19, 21, 25, 17, 14])
	_glyph_table["1"] = PackedInt32Array([4, 12, 4, 4, 4, 4, 14])
	_glyph_table["2"] = PackedInt32Array([14, 17, 1, 6, 8, 16, 31])
	_glyph_table["3"] = PackedInt32Array([30, 1, 1, 14, 1, 1, 30])
	_glyph_table["4"] = PackedInt32Array([2, 6, 10, 18, 31, 2, 2])
	_glyph_table["5"] = PackedInt32Array([31, 16, 30, 1, 1, 17, 14])
	_glyph_table["6"] = PackedInt32Array([14, 16, 30, 17, 17, 17, 14])
	_glyph_table["7"] = PackedInt32Array([31, 1, 2, 4, 8, 8, 8])
	_glyph_table["8"] = PackedInt32Array([14, 17, 17, 14, 17, 17, 14])
	_glyph_table["9"] = PackedInt32Array([14, 17, 17, 15, 1, 1, 14])
	_glyph_table["A"] = PackedInt32Array([14, 17, 17, 31, 17, 17, 17])
	_glyph_table["B"] = PackedInt32Array([30, 17, 17, 30, 17, 17, 30])
	_glyph_table["C"] = PackedInt32Array([14, 17, 16, 16, 16, 17, 14])
	_glyph_table["D"] = PackedInt32Array([28, 18, 17, 17, 17, 18, 28])
	_glyph_table["E"] = PackedInt32Array([31, 16, 16, 30, 16, 16, 31])
	_glyph_table["F"] = PackedInt32Array([31, 16, 16, 30, 16, 16, 16])
	_glyph_table["G"] = PackedInt32Array([14, 17, 16, 23, 17, 17, 15])
	_glyph_table["H"] = PackedInt32Array([17, 17, 17, 31, 17, 17, 17])
	_glyph_table["I"] = PackedInt32Array([14, 4, 4, 4, 4, 4, 14])
	_glyph_table["J"] = PackedInt32Array([7, 2, 2, 2, 18, 18, 12])
	_glyph_table["K"] = PackedInt32Array([17, 18, 20, 24, 20, 18, 17])
	_glyph_table["L"] = PackedInt32Array([16, 16, 16, 16, 16, 16, 31])
	_glyph_table["M"] = PackedInt32Array([17, 27, 21, 21, 17, 17, 17])
	_glyph_table["N"] = PackedInt32Array([17, 25, 21, 19, 17, 17, 17])
	_glyph_table["O"] = PackedInt32Array([14, 17, 17, 17, 17, 17, 14])
	_glyph_table["P"] = PackedInt32Array([30, 17, 17, 30, 16, 16, 16])
	_glyph_table["Q"] = PackedInt32Array([14, 17, 17, 17, 21, 18, 13])
	_glyph_table["R"] = PackedInt32Array([30, 17, 17, 30, 20, 18, 17])
	_glyph_table["S"] = PackedInt32Array([15, 16, 16, 14, 1, 1, 30])
	_glyph_table["T"] = PackedInt32Array([31, 4, 4, 4, 4, 4, 4])
	_glyph_table["U"] = PackedInt32Array([17, 17, 17, 17, 17, 17, 14])
	_glyph_table["V"] = PackedInt32Array([17, 17, 17, 17, 17, 10, 4])
	_glyph_table["W"] = PackedInt32Array([17, 17, 17, 21, 21, 27, 17])
	_glyph_table["X"] = PackedInt32Array([17, 17, 10, 4, 10, 17, 17])
	_glyph_table["Y"] = PackedInt32Array([17, 17, 10, 4, 4, 4, 4])
	_glyph_table["Z"] = PackedInt32Array([31, 1, 2, 4, 8, 16, 31])


static func has_glyph(ch: String) -> bool:
	_ensure_glyph_table()
	return _glyph_table.has(ch.to_upper())


static func get_glyph_rows(ch: String) -> PackedInt32Array:
	_ensure_glyph_table()
	var key: String = ch.to_upper()
	if _glyph_table.has(key):
		return _glyph_table[key]
	return _glyph_table[" "]


static func measure_text_width(text: String, char_height: float) -> float:
	var clamped_len: int = mini(text.length(), MAX_TEXT_LENGTH)
	if clamped_len <= 0 or char_height <= 0.0:
		return 0.0
	var cell: float = char_height / float(GLYPH_HEIGHT)
	var total_cells: int = clamped_len * GLYPH_WIDTH + (clamped_len - 1) * CHAR_SPACING_CELLS
	return float(total_cells) * cell


static func build_text_mesh(
	text: String,
	char_height: float,
	color: Color,
	align_center: bool = true,
	z_offset: float = 0.008,
	max_width: float = 0.0
) -> ArrayMesh:
	var mb: MeshBuilder = MeshBuilder.new()
	mb.begin()
	append_text_to_builder(mb, text, Transform3D.IDENTITY, char_height, color, align_center, z_offset, max_width)
	return mb.commit()


static func append_text_to_builder(
	mb: MeshBuilder,
	text: String,
	xform: Transform3D,
	char_height: float,
	color: Color,
	align_center: bool = true,
	z_offset: float = 0.008,
	max_width: float = 0.0
) -> int:
	assert(mb != null, "GlyphMeshBuilder requires a non-null MeshBuilder")
	if text.is_empty() or char_height <= 0.0:
		return 0

	var sanitized: String = text.substr(0, MAX_TEXT_LENGTH).to_upper()
	var char_count: int = sanitized.length()
	var cell_h: float = char_height / float(GLYPH_HEIGHT)
	var cell_w: float = cell_h
	var total_cells: int = char_count * GLYPH_WIDTH + (char_count - 1) * CHAR_SPACING_CELLS

	# Measure exact lit pixel horizontal bounds so centered text is mathematically symmetric around X = 0.0
	var min_lit_cell: int = total_cells
	var max_lit_cell_excl: int = 0
	for char_idx: int in range(char_count):
		var ch_measure: String = sanitized.substr(char_idx, 1)
		var rows_measure: PackedInt32Array = get_glyph_rows(ch_measure)
		var base_cell: int = char_idx * (GLYPH_WIDTH + CHAR_SPACING_CELLS)
		for r_m: int in range(GLYPH_HEIGHT):
			var row_bits_m: int = rows_measure[r_m]
			if row_bits_m == 0:
				continue
			for c_m: int in range(GLYPH_WIDTH):
				if _is_bit_set(row_bits_m, c_m):
					min_lit_cell = mini(min_lit_cell, base_cell + c_m)
					max_lit_cell_excl = maxi(max_lit_cell_excl, base_cell + c_m + 1)

	var has_lit_pixels: bool = max_lit_cell_excl > min_lit_cell
	var active_cells: int = (max_lit_cell_excl - min_lit_cell) if has_lit_pixels else total_cells
	var total_w: float = float(active_cells) * cell_w
	if max_width > 0.0 and total_w > max_width:
		cell_w = max_width / float(active_cells)
		total_w = max_width

	var start_x: float = 0.0
	if align_center:
		if has_lit_pixels:
			start_x = -0.5 * float(min_lit_cell + max_lit_cell_excl) * cell_w
		else:
			start_x = -0.5 * float(total_cells) * cell_w
	var top_y: float = char_height * 0.5
	var outward_n: Vector3 = (xform.basis.orthonormalized() * Vector3.BACK).normalized()
	var quad_count: int = 0

	# Greedy 2D rectangle merging per glyph (reduces triangles by ~65% vs per-pixel quads)
	var visited: PackedByteArray = PackedByteArray()
	visited.resize(GLYPH_WIDTH * GLYPH_HEIGHT)

	for char_idx: int in range(char_count):
		var ch: String = sanitized.substr(char_idx, 1)
		var rows: PackedInt32Array = get_glyph_rows(ch)
		var glyph_origin_x: float = start_x + float(char_idx * (GLYPH_WIDTH + CHAR_SPACING_CELLS)) * cell_w
		visited.fill(0)

		for r: int in range(GLYPH_HEIGHT):
			var row_bits: int = rows[r]
			if row_bits == 0:
				continue
			for c: int in range(GLYPH_WIDTH):
				if visited[r * GLYPH_WIDTH + c] != 0:
					continue
				if not _is_bit_set(row_bits, c):
					continue

				# Expand horizontally across contiguous set pixels
				var span_w: int = 1
				while c + span_w < GLYPH_WIDTH:
					if visited[r * GLYPH_WIDTH + (c + span_w)] != 0:
						break
					if not _is_bit_set(row_bits, c + span_w):
						break
					span_w += 1

				# Expand vertically while the exact horizontal span is set & unvisited
				var span_h: int = 1
				while r + span_h < GLYPH_HEIGHT:
					var next_bits: int = rows[r + span_h]
					var row_matches: bool = true
					for k: int in range(span_w):
						var col_idx: int = c + k
						if visited[(r + span_h) * GLYPH_WIDTH + col_idx] != 0 or not _is_bit_set(next_bits, col_idx):
							row_matches = false
							break
					if not row_matches:
						break
					span_h += 1

				for dr: int in range(span_h):
					for dc: int in range(span_w):
						visited[(r + dr) * GLYPH_WIDTH + (c + dc)] = 1

				var x0: float = glyph_origin_x + float(c) * cell_w
				var x1: float = x0 + float(span_w) * cell_w
				var y_top: float = top_y - float(r) * cell_h
				var y_bot: float = y_top - float(span_h) * cell_h

				# CW outward winding facing +Z in glyph local space (matches MeshBuilder.add_quad)
				var p0: Vector3 = xform * Vector3(x0, y_bot, z_offset)
				var p1: Vector3 = xform * Vector3(x0, y_top, z_offset)
				var p2: Vector3 = xform * Vector3(x1, y_top, z_offset)
				var p3: Vector3 = xform * Vector3(x1, y_bot, z_offset)
				mb.add_quad(p0, p1, p2, p3, color, color, color, color, outward_n, outward_n, outward_n, outward_n)
				quad_count += 1

	return quad_count


static func _is_bit_set(row_mask: int, col: int) -> bool:
	var shift: int = (GLYPH_WIDTH - 1) - col
	return ((row_mask >> shift) & 1) != 0
