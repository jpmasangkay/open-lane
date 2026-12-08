class_name ProceduralTextureBank
extends RefCounted
## Deterministic 100% code-generated procedural surface texture bank (zero imported images).
## Generates and caches compact 64x64 / 128x128 nearest-neighbor ImageTextures in memory
## with strict low-contrast (5%-12% value variance around ~0.95 neutral mean) so surfaces
## enrich the 3-step toon aesthetic without pixel shimmer or court exposure drift.

const TEX_WHITE: StringName = &"WHITE"
const TEX_HARDWOOD_GYM: StringName = &"HARDWOOD_GYM"
const TEX_HARDWOOD_ARENA: StringName = &"HARDWOOD_ARENA"
const TEX_CONCRETE_DRIVEWAY: StringName = &"CONCRETE_DRIVEWAY"
const TEX_WOOD_FENCE: StringName = &"WOOD_FENCE"
const TEX_ASPHALT_PARK: StringName = &"ASPHALT_PARK"
const TEX_PAINT_WORN_PARK: StringName = &"PAINT_WORN_PARK"
const TEX_BRICK_GYM: StringName = &"BRICK_GYM"
const TEX_LED_MATRIX: StringName = &"LED_MATRIX"

const ALL_SURFACE_TEXTURES: Array[StringName] = [
	TEX_HARDWOOD_GYM,
	TEX_HARDWOOD_ARENA,
	TEX_CONCRETE_DRIVEWAY,
	TEX_WOOD_FENCE,
	TEX_ASPHALT_PARK,
	TEX_PAINT_WORN_PARK,
	TEX_BRICK_GYM,
	TEX_LED_MATRIX,
]

const MIN_SURFACE_VARIANCE: float = 0.05
const MAX_SURFACE_VARIANCE: float = 0.12

static var _texture_cache: Dictionary[StringName, ImageTexture] = {}
static var _image_cache: Dictionary[StringName, Image] = {}
static var _mean_luma_cache: Dictionary[StringName, float] = {}


static func get_white_texture() -> ImageTexture:
	return get_texture(TEX_WHITE)


static func get_texture(tex_id: StringName) -> ImageTexture:
	_ensure_generated(tex_id)
	return _texture_cache[tex_id]


static func get_image(tex_id: StringName) -> Image:
	_ensure_generated(tex_id)
	return _image_cache[tex_id]


static func get_mean_luminance(tex_id: StringName) -> float:
	_ensure_generated(tex_id)
	return _mean_luma_cache[tex_id]


static func get_neutral_gain(tex_id: StringName) -> float:
	# Multiplies sampled texture in toon_flat.gdshader so mean albedo multiplier stays exact 1.000
	var mean_l: float = get_mean_luminance(tex_id)
	return 1.0 / maxf(mean_l, 0.5)


static func get_all_surface_texture_ids() -> Array[StringName]:
	return ALL_SURFACE_TEXTURES


static func measure_luminance_variance(tex_id: StringName) -> float:
	var img: Image = get_image(tex_id)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var min_v: float = 1.0
	var max_v: float = 0.0
	for y: int in range(h):
		for x: int in range(w):
			var c: Color = img.get_pixel(x, y)
			var l: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			min_v = minf(min_v, l)
			max_v = maxf(max_v, l)
	return max_v - min_v


static func _ensure_generated(tex_id: StringName) -> void:
	if _texture_cache.has(tex_id):
		return

	var img: Image = null
	match tex_id:
		TEX_WHITE:
			img = _build_white_1x1()
		TEX_HARDWOOD_GYM:
			img = _build_hardwood_gym(1987)
		TEX_HARDWOOD_ARENA:
			img = _build_hardwood_arena(1996)
		TEX_CONCRETE_DRIVEWAY:
			img = _build_concrete_driveway(1993)
		TEX_WOOD_FENCE:
			img = _build_wood_fence(1994)
		TEX_ASPHALT_PARK:
			img = _build_asphalt_park(1995)
		TEX_PAINT_WORN_PARK:
			img = _build_paint_worn_park(1997)
		TEX_BRICK_GYM:
			img = _build_brick_gym(1998)
		TEX_LED_MATRIX:
			img = _build_led_matrix()
		_:
			assert(false, "Unknown ProceduralTextureBank ID: %s" % String(tex_id))
			img = _build_white_1x1()

	assert(img != null and img.get_width() > 0 and img.get_height() > 0, "Failed to build procedural Image: %s" % String(tex_id))
	var mean_sum: float = 0.0
	var px_count: int = img.get_width() * img.get_height()
	for y: int in range(img.get_height()):
		for x: int in range(img.get_width()):
			var c: Color = img.get_pixel(x, y)
			mean_sum += c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var mean_l: float = mean_sum / float(maxi(1, px_count))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_image_cache[tex_id] = img
	_texture_cache[tex_id] = tex
	_mean_luma_cache[tex_id] = mean_l


static func _build_white_1x1() -> Image:
	var img: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color.WHITE)
	return img


static func _build_hardwood_gym(seed_val: int) -> Image:
	# Clean warm honey narrow maple planks (128x128, 16 planks x 8px wide, staggered butt joints)
	const W: int = 128
	const H: int = 128
	const PLANK_W: int = 8
	const PLANK_COUNT: int = 16
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var board_tones: PackedFloat32Array = PackedFloat32Array()
	var board_joints: PackedInt32Array = PackedInt32Array()
	board_tones.resize(PLANK_COUNT * 4)
	board_joints.resize(PLANK_COUNT * 4)
	for i: int in range(PLANK_COUNT * 4):
		board_tones[i] = rng.randf_range(0.935, 0.985)
		board_joints[i] = rng.randi_range(26, 44)

	for p: int in range(PLANK_COUNT):
		var seg_y0: int = (p * 19) % H
		var seg_y1: int = (seg_y0 + board_joints[p * 4]) % H
		var seg_y2: int = (seg_y1 + board_joints[p * 4 + 1]) % H
		for ly: int in range(H):
			var seg_idx: int = 0
			if _in_cyclic_span(ly, seg_y0, seg_y1, H):
				seg_idx = 0
			elif _in_cyclic_span(ly, seg_y1, seg_y2, H):
				seg_idx = 1
			else:
				seg_idx = 2
			var base_v: float = board_tones[p * 4 + seg_idx]
			var is_butt_seam: bool = (ly == seg_y0 or ly == seg_y1 or ly == seg_y2)
			for lx: int in range(PLANK_W):
				var px: int = p * PLANK_W + lx
				var v: float = base_v
				# Subtle lengthwise wood grain modulation
				var grain: float = sin(float(ly) * 0.24 + float(lx) * 1.15 + float(p) * 2.1) * 0.008
				v += grain
				if lx == 0:
					v = 0.896
				elif is_butt_seam:
					v = 0.902
				v = clampf(v, 0.894, 0.992)
				# Tiny warm honey tint preserved symmetrically
				img.set_pixel(px, ly, Color(minf(v * 1.006, 0.996), v, v * 0.990, 1.0))
	return img


static func _build_hardwood_arena(seed_val: int) -> Image:
	# Clean broadcast NBA/NCAA maple planks with subtle lengthwise satin varnish sheen bands
	const W: int = 128
	const H: int = 128
	const PLANK_W: int = 8
	const PLANK_COUNT: int = 16
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var seg_tones: PackedFloat32Array = PackedFloat32Array()
	seg_tones.resize(PLANK_COUNT * 4)
	for i: int in range(PLANK_COUNT * 4):
		seg_tones[i] = rng.randf_range(0.938, 0.978)

	for p: int in range(PLANK_COUNT):
		var offset_y: int = (p * 23) % 42
		for ly: int in range(H):
			var seg_idx: int = ((ly + offset_y) / 42) % 3
			var is_butt: bool = ((ly + offset_y) % 42) == 0
			var base_v: float = seg_tones[p * 4 + seg_idx]
			for lx: int in range(PLANK_W):
				var px: int = p * PLANK_W + lx
				# Broad clean lengthwise varnish sheen band (no noisy high-frequency clutter)
				var sheen: float = sin(float(px) * TAU / float(W) * 2.0 + float(ly) * TAU / float(H)) * 0.015
				var fine_grain: float = sin(float(ly) * 0.19 + float(lx) * 0.9 + float(p) * 1.3) * 0.005
				var v: float = base_v + sheen + fine_grain
				if lx == 0:
					v = 0.906
				elif is_butt:
					v = 0.912
				v = clampf(v, 0.904, 0.994)
				img.set_pixel(px, ly, Color(minf(v * 1.004, 0.996), v, v * 0.994, 1.0))
	return img


static func _build_concrete_driveway(seed_val: int) -> Image:
	# Clean weathered Dayton concrete: fine low-contrast aggregate speckle + clean slab seam
	const W: int = 128
	const H: int = 128
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	for y: int in range(H):
		var broom_wave: float = sin(float(y) * TAU / float(H) * 4.0) * 0.008
		for x: int in range(W):
			var broad: float = sin(float(x) * TAU / float(W) * 2.0 + float(y) * TAU / float(H)) * 0.009
			var speck: float = rng.randf_range(-0.022, 0.022)
			var v: float = 0.954 + broom_wave + broad + speck
			# Clean narrow slab expansion joint along tile edges
			if x == 0 or y == 0:
				v = 0.892
			elif x == 1 or y == 1:
				v = minf(v, 0.978)
			v = clampf(v, 0.890, 0.990)
			img.set_pixel(x, y, Color(v, v * 0.998, v * 0.992, 1.0))
	return img


static func _build_wood_fence(seed_val: int) -> Image:
	# Subtle weathered vertical wood grain for Dayton privacy fence slats (64x64)
	const W: int = 64
	const H: int = 64
	const SLAT_W: int = 16
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var col_bias: PackedFloat32Array = PackedFloat32Array()
	col_bias.resize(W)
	for x: int in range(W):
		col_bias[x] = rng.randf_range(-0.018, 0.018)

	for y: int in range(H):
		for x: int in range(W):
			var slat_idx: int = x / SLAT_W
			var local_x: int = x % SLAT_W
			var slat_base: float = 0.946 + float((slat_idx * 7) % 3 - 1) * 0.014
			var fiber: float = sin(float(x) * 1.45 + sin(float(y) * 0.18 + float(slat_idx)) * 1.8) * 0.012
			var v: float = slat_base + col_bias[x] * 0.65 + fiber + rng.randf_range(-0.006, 0.006)
			if local_x == 0:
				v = 0.896
			v = clampf(v, 0.894, 0.990)
			img.set_pixel(x, y, Color(minf(v * 1.005, 0.994), v, v * 0.990, 1.0))
	return img


static func _build_asphalt_park(seed_val: int) -> Image:
	# Clean fine slate-grey asphalt grain (128x128) — athletic, readable, zero noisy mud
	const W: int = 128
	const H: int = 128
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	for y: int in range(H):
		for x: int in range(W):
			var macro: float = (
				sin(float(x) * TAU / float(W) * 2.0) * 0.007
				+ cos(float(y) * TAU / float(H) * 2.0) * 0.007
			)
			var grit: float = rng.randf_range(-0.032, 0.032)
			# Subtle mineral aggregate highlight flecks
			var fleck: float = 0.012 if rng.randf() > 0.94 else 0.0
			var v: float = clampf(0.950 + macro + grit + fleck, 0.902, 0.992)
			img.set_pixel(x, y, Color(v * 0.995, v, minf(v * 1.004, 0.996), 1.0))
	return img


static func _build_paint_worn_park(seed_val: int) -> Image:
	# Lightly worn outdoor painted key surface (64x64) with gentle scuff variation
	const W: int = 64
	const H: int = 64
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	for y: int in range(H):
		for x: int in range(W):
			var wear_wave: float = (
				sin(float(x) * TAU / float(W) * 2.0 + float(y) * TAU / float(H))
				* cos(float(y) * TAU / float(H) * 2.0)
			)
			var scuff: float = -0.028 if wear_wave > 0.55 else 0.0
			var grain: float = rng.randf_range(-0.022, 0.022)
			var v: float = clampf(0.958 + scuff + grain, 0.896, 0.990)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img


static func _build_brick_gym(seed_val: int) -> Image:
	# Crisp running-bond cinderblock/brick horizontal mortar courses (128x64)
	const W: int = 128
	const H: int = 64
	const COURSE_H: int = 16
	const BLOCK_W: int = 32
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val

	var block_tones: PackedFloat32Array = PackedFloat32Array()
	block_tones.resize(16)
	for i: int in range(16):
		block_tones[i] = rng.randf_range(0.946, 0.988)

	for y: int in range(H):
		var course: int = y / COURSE_H
		var local_y: int = y % COURSE_H
		var stagger: int = (BLOCK_W / 2) if (course % 2 == 1) else 0
		for x: int in range(W):
			var sx: int = (x + stagger) % W
			var col: int = sx / BLOCK_W
			var local_x: int = sx % BLOCK_W
			var base_v: float = block_tones[course * 4 + col]
			var v: float = base_v + rng.randf_range(-0.008, 0.008)
			if local_y == 0 or local_x == 0:
				v = 0.894
			elif local_y == 1:
				v = minf(v + 0.008, 0.992)
			v = clampf(v, 0.892, 0.992)
			img.set_pixel(x, y, Color(v, v * 0.998, v * 0.994, 1.0))
	return img


static func _build_led_matrix() -> Image:
	# Crisp broadcast pixel-matrix LED dot grid (64x64, 4x4 diode pitch)
	const W: int = 64
	const H: int = 64
	var img: Image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	for y: int in range(H):
		var ly: int = y % 4
		for x: int in range(W):
			var lx: int = x % 4
			var v: float = 0.988
			if lx == 0 or ly == 0:
				v = 0.894
			elif lx == 3 or ly == 3:
				v = 0.952
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img


static func _in_cyclic_span(val: int, start_v: int, end_v: int, mod_n: int) -> bool:
	var s: int = posmod(start_v, mod_n)
	var e: int = posmod(end_v, mod_n)
	if s <= e:
		return val >= s and val < e
	return val >= s or val < e
