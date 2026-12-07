class_name VenueBuilder
extends RefCounted
## Modular runtime SurfaceTool/ArrayMesh builder for all 5 Open Lane venue tiers.
## Enforces exact basketball scale (3.05m rim, 15m x 14m half-court, 6.75m 3pt arc),
## multi-part seeded props, baked vertex-color wear/AO, and <= 4 fixture lights.

const COURT_WIDTH_M: float = 15.0
const COURT_DEPTH_M: float = 14.0
const COURT_HALF_W: float = 7.5
const COURT_HALF_D: float = 7.0
const BASELINE_Z: float = -7.0
const HALFCOURT_Z: float = 7.0

const BACKBOARD_Z: float = -5.80
const RIM_CENTER_Z: float = -5.42
const RIM_TOP_HEIGHT_M: float = 3.05
const RIM_MAJOR_RADIUS_M: float = 0.2286
const RIM_TUBE_RADIUS_M: float = 0.016

const THREE_POINT_RADIUS_M: float = 6.75
const CORNER_THREE_X: float = 6.60
const KEY_HALF_WIDTH_M: float = 2.45
const FREE_THROW_Z: float = -1.20
const FREE_THROW_RADIUS_M: float = 1.80
const RESTRICTED_RADIUS_M: float = 1.25
const LINE_WIDTH_M: float = 0.065
const LINE_Y_OFFSET_M: float = 0.005

const MAX_CROWD_SEATS: int = 440


static func get_default_primary_color(preset_id: StringName) -> Color:
	match preset_id:
		VenuePaletteData.PRESET_DRIVEWAY:
			return Color("#5c564f")
		VenuePaletteData.PRESET_PARK:
			return Color("#495950")
		VenuePaletteData.PRESET_SCHOOL_GYM:
			return Color("#6e3b34")
		VenuePaletteData.PRESET_COLLEGE_ARENA:
			return Color("#3a404d")
		VenuePaletteData.PRESET_PRO_ARENA:
			return Color("#252832")
	return Color("#3a404d")


static func _ground_structural_primary(team_primary: Color) -> Color:
	# Keeps vivid team primaries rich and architectural on large arena aprons/walls without neon clip.
	return team_primary.lerp(Color("#1f232c"), 0.18)


static func _display_lit_color(color: Color) -> Color:
	# Alpha = 0.0 tags HeroPropsZone scoreboard/clock display blocks for flat self-lit readability (no bloom).
	return Color(color.r, color.g, color.b, 0.0)


static func build_venue(
	preset_id: StringName,
	team_primary: Color = Color(-1.0, -1.0, -1.0, 1.0),
	team_accent: Color = Color(-1.0, -1.0, -1.0, 1.0),
	venue_seed: int = 1996
) -> VenueBuildResult:
	assert(VenuePaletteData.VALID_PRESETS.has(preset_id), "Unknown venue preset: %s" % String(preset_id))

	var base_palette: VenuePaletteData = VenuePaletteData.create_preset(preset_id)
	var resolved_primary: Color = get_default_primary_color(preset_id) if team_primary.r < 0.0 else _ground_structural_primary(team_primary)
	var resolved_accent: Color = base_palette.accent_color if team_accent.r < 0.0 else team_accent
	var palette: VenuePaletteData = base_palette.with_team_accent(resolved_accent)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = venue_seed

	var court_mb: MeshBuilder = MeshBuilder.new()
	var framing_mb: MeshBuilder = MeshBuilder.new()
	var hero_mb: MeshBuilder = MeshBuilder.new()
	var accent_mb: MeshBuilder = MeshBuilder.new()
	var net_mb: MeshBuilder = MeshBuilder.new()

	court_mb.begin()
	framing_mb.begin()
	hero_mb.begin()
	accent_mb.begin()
	net_mb.begin()

	var result: VenueBuildResult = VenueBuildResult.new()
	result.preset_id = preset_id
	result.seed_used = venue_seed
	result.court_size = Vector2(COURT_WIDTH_M, COURT_DEPTH_M)
	result.three_point_radius = THREE_POINT_RADIUS_M
	result.rim_center = Vector3(0.0, RIM_TOP_HEIGHT_M, RIM_CENTER_Z)
	result.uses_chain_net = (
		preset_id == VenuePaletteData.PRESET_DRIVEWAY
		or preset_id == VenuePaletteData.PRESET_PARK
	)
	result.fixture_flicker_enabled = result.uses_chain_net

	# 1) Court surface, apron, paint, lines, scuff wear, and perimeter AO
	_build_court_zone(court_mb, accent_mb, preset_id, resolved_primary, resolved_accent, rng)

	# 2) Multi-part Hoop Assembly (stanchion, padded base, arm, brackets, backboard, 3.05m rim, chain/nylon net)
	result.rim_top_y = _build_hoop_assembly(hero_mb, accent_mb, net_mb, preset_id, resolved_primary, rng)

	# 3) Venue-specific architecture, framing, multi-part props, fixture lights, and crowd seats
	match preset_id:
		VenuePaletteData.PRESET_DRIVEWAY:
			_build_driveway_environment(court_mb, framing_mb, hero_mb, accent_mb, result, palette, rng)
		VenuePaletteData.PRESET_PARK:
			_build_park_environment(framing_mb, hero_mb, accent_mb, result, palette, rng)
		VenuePaletteData.PRESET_SCHOOL_GYM:
			_build_school_gym_environment(framing_mb, hero_mb, accent_mb, result, palette, resolved_primary, rng)
		VenuePaletteData.PRESET_COLLEGE_ARENA:
			_build_college_arena_environment(framing_mb, hero_mb, accent_mb, result, palette, resolved_primary, rng)
		VenuePaletteData.PRESET_PRO_ARENA:
			_build_pro_arena_environment(framing_mb, hero_mb, accent_mb, result, palette, resolved_primary, rng)

	assert(
		result.fixture_positions.size() <= VenuePaletteData.MAX_FIXTURE_LIGHTS,
		"VenueBuilder exceeded 4 fixture lights (%d)" % result.fixture_positions.size()
	)
	assert(
		result.crowd_seat_positions.size() <= MAX_CROWD_SEATS,
		"VenueBuilder exceeded MAX_CROWD_SEATS (%d)" % result.crowd_seat_positions.size()
	)
	assert(
		absf(result.rim_top_y - RIM_TOP_HEIGHT_M) <= 0.01,
		"Rim top height %.4f deviates from 3.05m" % result.rim_top_y
	)

	result.court_mesh = court_mb.commit()
	result.framing_mesh = framing_mb.commit()
	result.hero_props_mesh = hero_mb.commit()
	result.accent_mesh = accent_mb.commit()
	result.net_mesh = net_mb.commit()

	var court_tris: int = court_mb.get_triangle_count()
	var framing_tris: int = framing_mb.get_triangle_count()
	var hero_tris: int = hero_mb.get_triangle_count()
	var accent_tris: int = accent_mb.get_triangle_count()
	var net_tris: int = net_mb.get_triangle_count()

	result.base_triangle_count = court_tris + framing_tris + hero_tris + accent_tris + net_tris
	# Outline next_pass draws hero_props_mesh a second time with inverted hull
	result.outline_triangle_count = hero_tris
	result.total_rendered_triangles = result.base_triangle_count + result.outline_triangle_count

	var draw_calls: int = 0
	if court_tris > 0:
		draw_calls += 1
	if framing_tris > 0:
		draw_calls += 1
	if hero_tris > 0:
		draw_calls += 2 # Main toon pass + 2px inverted-hull outline next_pass
	if accent_tris > 0:
		draw_calls += 1
	if net_tris > 0:
		draw_calls += 1
	result.venue_draw_calls = draw_calls

	return result


static func _build_court_zone(
	court_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	preset_id: StringName,
	team_primary: Color,
	_team_accent: Color,
	rng: RandomNumberGenerator
) -> void:
	var is_outdoor: bool = (
		preset_id == VenuePaletteData.PRESET_DRIVEWAY
		or preset_id == VenuePaletteData.PRESET_PARK
	)
	var line_wear: float = 0.24 if preset_id == VenuePaletteData.PRESET_DRIVEWAY else (
		0.18 if preset_id == VenuePaletteData.PRESET_PARK else 0.05
	)

	# Apron / outer border around the 15m x 14m playing rectangle
	var apron_pad_x: float = 2.4 if is_outdoor else 2.8
	var apron_pad_z: float = 2.4 if is_outdoor else 2.8
	var apron_color: Color = Color("#a89d8e")
	match preset_id:
		VenuePaletteData.PRESET_DRIVEWAY:
			apron_color = Color("#9b9183")
		VenuePaletteData.PRESET_PARK:
			apron_color = Color("#636966")
		VenuePaletteData.PRESET_SCHOOL_GYM:
			apron_color = Color("#9f7c4c")
		VenuePaletteData.PRESET_COLLEGE_ARENA:
			apron_color = team_primary.lerp(Color("#1f222a"), 0.20)
		VenuePaletteData.PRESET_PRO_ARENA:
			apron_color = team_primary.lerp(Color("#181920"), 0.24)

	# Base apron slab at Y = -0.02 so court surface sits crisp at exact Y = 0.0
	_add_ao_floor_grid(
		court_mb,
		Vector2(-COURT_HALF_W - apron_pad_x, BASELINE_Z - apron_pad_z),
		Vector2(COURT_HALF_W + apron_pad_x, HALFCOURT_Z + apron_pad_z),
		8,
		8,
		-0.012,
		apron_color,
		0.22,
		rng,
		0.05
	)

	# Playing floor (exact 15.0m x 14.0m) tuned to ~0.70-0.84 lit luminance so painted white lines pop cleanly
	var floor_color: Color = Color("#c89f63")
	var cols: int = 10
	var rows: int = 10
	var plank_jitter: float = 0.055
	match preset_id:
		VenuePaletteData.PRESET_DRIVEWAY:
			floor_color = Color("#c2b7a6") # Warm weathered Dayton concrete slabs
			cols = 6
			rows = 6
			plank_jitter = 0.065
		VenuePaletteData.PRESET_PARK:
			floor_color = Color("#919a95") # Sun-weathered bright asphalt
			cols = 8
			rows = 8
			plank_jitter = 0.075
		VenuePaletteData.PRESET_SCHOOL_GYM:
			floor_color = Color("#d2a45e") # Varnished narrow oak planks
			cols = 18
			rows = 6
			plank_jitter = 0.095
		VenuePaletteData.PRESET_COLLEGE_ARENA:
			floor_color = Color("#d6ad6d") # Polished college maple
			cols = 14
			rows = 6
			plank_jitter = 0.065
		VenuePaletteData.PRESET_PRO_ARENA:
			floor_color = Color("#dbb678") # Bright championship parquet hardwood
			cols = 14
			rows = 8
			plank_jitter = 0.055

	_add_ao_floor_grid(
		court_mb,
		Vector2(-COURT_HALF_W, BASELINE_Z),
		Vector2(COURT_HALF_W, HALFCOURT_Z),
		cols,
		rows,
		0.0,
		floor_color,
		0.14 if is_outdoor else 0.12,
		rng,
		plank_jitter
	)

	# Key / paint fill & team accent apron blocks
	if preset_id == VenuePaletteData.PRESET_DRIVEWAY:
		# Subtle concrete slab expansion joints + gentle weathered oil stain near right wing
		for sx: float in [-2.5, 2.5]:
			court_mb.add_floor_strip(Vector2(sx, BASELINE_Z), Vector2(sx, HALFCOURT_Z), 0.030, 0.002, Color("#8e8579"), rng, 0.12, 6)
		for sz: float in [-3.5, 0.0, 3.5]:
			court_mb.add_floor_strip(Vector2(-COURT_HALF_W, sz), Vector2(COURT_HALF_W, sz), 0.030, 0.002, Color("#8e8579"), rng, 0.12, 6)
		# Subtle weathered oil stain patch on right wing (lower contrast, not a black hole)
		court_mb.add_cylinder(Vector3(4.1, 0.001, -0.6), 0.72, 0.72, 0.002, 7, Color("#837b71"), 0.94)
		# Subtle diagonal concrete hairline cracks
		court_mb.add_floor_strip(Vector2(-4.2, -2.1), Vector2(-2.7, -0.8), 0.022, 0.002, Color("#898075"), rng, 0.1, 3)
		court_mb.add_floor_strip(Vector2(-2.7, -0.8), Vector2(-1.9, 0.4), 0.018, 0.002, Color("#898075"), rng, 0.1, 3)
	else:
		# Painted Key (4.90m x 5.80m) tinted by team accent slot [4] (+Y CW winding)
		var paint_ao: float = 0.86 if preset_id == VenuePaletteData.PRESET_PARK else 0.94
		var key_color: Color = MeshBuilder.accent_masked(paint_ao)
		accent_mb.add_quad(
			Vector3(-KEY_HALF_WIDTH_M, 0.003, BASELINE_Z),
			Vector3(KEY_HALF_WIDTH_M, 0.003, BASELINE_Z),
			Vector3(KEY_HALF_WIDTH_M, 0.003, FREE_THROW_Z),
			Vector3(-KEY_HALF_WIDTH_M, 0.003, FREE_THROW_Z),
			MeshBuilder.accent_masked(paint_ao * 0.82), # Slight AO near baseline/stanchion
			MeshBuilder.accent_masked(paint_ao * 0.82),
			key_color,
			key_color,
			Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
		)

		# Team-colored baseline & sideline court apron strips on indoor venues (+Y CW winding)
		if not is_outdoor:
			var apron_strip_y: float = 0.002
			var strip_w: float = 1.15
			# Baseline team accent strip
			accent_mb.add_quad(
				Vector3(-COURT_HALF_W - strip_w, apron_strip_y, BASELINE_Z - strip_w),
				Vector3(COURT_HALF_W + strip_w, apron_strip_y, BASELINE_Z - strip_w),
				Vector3(COURT_HALF_W + strip_w, apron_strip_y, BASELINE_Z),
				Vector3(-COURT_HALF_W - strip_w, apron_strip_y, BASELINE_Z),
				MeshBuilder.accent_masked(0.75),
				MeshBuilder.accent_masked(0.75),
				MeshBuilder.accent_masked(0.95),
				MeshBuilder.accent_masked(0.95),
				Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
			)
			# Left & right sideline accent blocks (team primary contrast)
			var side_c: Color = team_primary.lerp(Color.WHITE, 0.08)
			court_mb.add_quad(
				Vector3(-COURT_HALF_W - strip_w, apron_strip_y, BASELINE_Z),
				Vector3(-COURT_HALF_W, apron_strip_y, BASELINE_Z),
				Vector3(-COURT_HALF_W, apron_strip_y, HALFCOURT_Z),
				Vector3(-COURT_HALF_W - strip_w, apron_strip_y, HALFCOURT_Z),
				MeshBuilder.tint_ao(side_c, 0.78),
				side_c,
				side_c,
				MeshBuilder.tint_ao(side_c, 0.78),
				Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
			)
			court_mb.add_quad(
				Vector3(COURT_HALF_W, apron_strip_y, BASELINE_Z),
				Vector3(COURT_HALF_W + strip_w, apron_strip_y, BASELINE_Z),
				Vector3(COURT_HALF_W + strip_w, apron_strip_y, HALFCOURT_Z),
				Vector3(COURT_HALF_W, apron_strip_y, HALFCOURT_Z),
				side_c,
				MeshBuilder.tint_ao(side_c, 0.78),
				MeshBuilder.tint_ao(side_c, 0.78),
				side_c,
				Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
			)

	# Regulation Court Lines (15m x 14m, 6.75m 3pt arc, key, FT circle, restricted arc, check-ball)
	var line_color: Color = Color("#ffffff")
	var line_w: float = LINE_WIDTH_M * (1.20 if preset_id == VenuePaletteData.PRESET_DRIVEWAY else 1.05)

	# Outer boundaries: baseline, half-court line, left/right sidelines
	court_mb.add_floor_strip(Vector2(-COURT_HALF_W, BASELINE_Z), Vector2(COURT_HALF_W, BASELINE_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 8)
	court_mb.add_floor_strip(Vector2(-COURT_HALF_W, HALFCOURT_Z), Vector2(COURT_HALF_W, HALFCOURT_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 8)
	court_mb.add_floor_strip(Vector2(-COURT_HALF_W, BASELINE_Z), Vector2(-COURT_HALF_W, HALFCOURT_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 8)
	court_mb.add_floor_strip(Vector2(COURT_HALF_W, BASELINE_Z), Vector2(COURT_HALF_W, HALFCOURT_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 8)

	# Key / Lane lines
	court_mb.add_floor_strip(Vector2(-KEY_HALF_WIDTH_M, BASELINE_Z), Vector2(-KEY_HALF_WIDTH_M, FREE_THROW_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 5)
	court_mb.add_floor_strip(Vector2(KEY_HALF_WIDTH_M, BASELINE_Z), Vector2(KEY_HALF_WIDTH_M, FREE_THROW_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 5)
	court_mb.add_floor_strip(Vector2(-KEY_HALF_WIDTH_M, FREE_THROW_Z), Vector2(KEY_HALF_WIDTH_M, FREE_THROW_Z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 5)

	# Free-throw circle (1.80m radius)
	court_mb.add_floor_arc(Vector2(0.0, FREE_THROW_Z), FREE_THROW_RADIUS_M, 0.0, TAU, line_w * 0.9, 24, LINE_Y_OFFSET_M, line_color, rng, line_wear)

	# Restricted area arc (1.25m radius under rim)
	court_mb.add_floor_arc(Vector2(0.0, RIM_CENTER_Z), RESTRICTED_RADIUS_M, 0.0, PI, line_w * 0.85, 14, LINE_Y_OFFSET_M, line_color, rng, line_wear)

	# Exact 6.75m 3-Point Arc centered at (0.0, RIM_CENTER_Z) + corner straightaways at X = +/- 6.60m
	var corner_dy: float = sqrt(maxf(0.01, THREE_POINT_RADIUS_M * THREE_POINT_RADIUS_M - CORNER_THREE_X * CORNER_THREE_X))
	var corner_join_z: float = RIM_CENTER_Z + corner_dy
	var start_ang: float = atan2(corner_dy, CORNER_THREE_X)
	var end_ang: float = PI - start_ang
	court_mb.add_floor_strip(Vector2(-CORNER_THREE_X, BASELINE_Z), Vector2(-CORNER_THREE_X, corner_join_z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 3)
	court_mb.add_floor_strip(Vector2(CORNER_THREE_X, BASELINE_Z), Vector2(CORNER_THREE_X, corner_join_z), line_w, LINE_Y_OFFSET_M, line_color, rng, line_wear, 3)
	court_mb.add_floor_arc(Vector2(0.0, RIM_CENTER_Z), THREE_POINT_RADIUS_M, start_ang, end_ang, line_w, 34, LINE_Y_OFFSET_M, line_color, rng, line_wear)

	# Half-court check-ball arc at Z = +7.0m
	court_mb.add_floor_arc(Vector2(0.0, HALFCOURT_Z), 1.80, PI, TAU, line_w, 18, LINE_Y_OFFSET_M, line_color, rng, line_wear)


static func _add_ao_floor_grid(
	mb: MeshBuilder,
	min_xz: Vector2,
	max_xz: Vector2,
	cols: int,
	rows: int,
	y_level: float,
	base_color: Color,
	edge_ao_strength: float,
	rng: RandomNumberGenerator,
	tile_variation: float
) -> void:
	var dx: float = (max_xz.x - min_xz.x) / float(cols)
	var dz: float = (max_xz.y - min_xz.y) / float(rows)

	for ix: int in range(cols):
		var x0: float = min_xz.x + dx * float(ix)
		var x1: float = x0 + dx
		var plank_var: float = 1.0 + rng.randf_range(-tile_variation, tile_variation)
		for iz: int in range(rows):
			var z0: float = min_xz.y + dz * float(iz)
			var z1: float = z0 + dz
			var cell_var: float = plank_var * (1.0 + rng.randf_range(-tile_variation * 0.4, tile_variation * 0.4))
			var tile_c: Color = MeshBuilder.tint_ao(base_color, cell_var)

			var c00: Color = MeshBuilder.tint_ao(tile_c, _sample_floor_ao(Vector2(x0, z0), min_xz, max_xz, edge_ao_strength))
			var c01: Color = MeshBuilder.tint_ao(tile_c, _sample_floor_ao(Vector2(x0, z1), min_xz, max_xz, edge_ao_strength))
			var c11: Color = MeshBuilder.tint_ao(tile_c, _sample_floor_ao(Vector2(x1, z1), min_xz, max_xz, edge_ao_strength))
			var c10: Color = MeshBuilder.tint_ao(tile_c, _sample_floor_ao(Vector2(x1, z0), min_xz, max_xz, edge_ao_strength))

			mb.add_quad(
				Vector3(x0, y_level, z0),
				Vector3(x1, y_level, z0),
				Vector3(x1, y_level, z1),
				Vector3(x0, y_level, z1),
				c00, c10, c11, c01,
				Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP
			)


static func _sample_floor_ao(pt: Vector2, min_xz: Vector2, max_xz: Vector2, edge_strength: float) -> float:
	# Bake fake ambient occlusion along walls/bleachers perimeter AND around stanchion base behind hoop
	var dist_left: float = absf(pt.x - min_xz.x)
	var dist_right: float = absf(max_xz.x - pt.x)
	var dist_back: float = absf(pt.y - min_xz.y)
	var nearest_edge: float = minf(minf(dist_left, dist_right), dist_back)
	var edge_t: float = clampf(nearest_edge / 2.2, 0.0, 1.0)
	var edge_ao: float = lerpf(1.0 - edge_strength, 1.0, edge_t)

	# Contact AO pool around hoop stanchion footing behind baseline
	var stanchion_dist: float = pt.distance_to(Vector2(0.0, -7.85))
	var stanchion_t: float = clampf(stanchion_dist / 1.9, 0.0, 1.0)
	var stanchion_ao: float = lerpf(0.76, 1.0, stanchion_t)
	return edge_ao * stanchion_ao


static func _build_hoop_assembly(
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	net_mb: MeshBuilder,
	preset_id: StringName,
	team_primary: Color,
	rng: RandomNumberGenerator
) -> float:
	var is_outdoor: bool = (
		preset_id == VenuePaletteData.PRESET_DRIVEWAY
		or preset_id == VenuePaletteData.PRESET_PARK
	)
	var is_glass_arena: bool = (
		preset_id == VenuePaletteData.PRESET_COLLEGE_ARENA
		or preset_id == VenuePaletteData.PRESET_PRO_ARENA
	)
	var steel_color: Color = Color("#4d5560") if is_outdoor else Color("#353b46")
	var rim_orange: Color = Color("#e85d22")
	var board_face_color: Color = Color("#f4f6f9") if not is_glass_arena else Color("#d2e3f5")
	var board_frame_color: Color = Color("#363d48") if is_outdoor else Color("#d8e0ea")

	# 1) Stanchion / Padded Base + Extension Arm + Support Brackets
	if is_outdoor:
		var pole_z: float = -7.35 if preset_id == VenuePaletteData.PRESET_DRIVEWAY else -7.45
		# Concrete footing plinth + bolted steel flange
		hero_mb.add_box(Vector3(0.0, 0.12, pole_z), Vector3(0.68, 0.24, 0.68), Color("#7d7870"), Vector3.ZERO, 0.62)
		hero_mb.add_box(Vector3(0.0, 0.27, pole_z), Vector3(0.36, 0.08, 0.36), steel_color, Vector3.ZERO, 0.75)
		# Vertical steel mast
		hero_mb.add_cylinder(Vector3(0.0, 1.85, pole_z), 0.095, 0.085, 3.20, 8, steel_color, 0.72)
		# Accent pole pad sleeve (lower safety wrap)
		accent_mb.add_box(Vector3(0.0, 1.15, pole_z + 0.02), Vector3(0.24, 1.65, 0.24), MeshBuilder.accent_masked(0.92), Vector3.ZERO, 0.72)
		# Angled gooseneck extension arm + twin diagonal brace struts
		var mast_top: Vector3 = Vector3(0.0, 3.40, pole_z)
		var board_mount: Vector3 = Vector3(0.0, 3.42, BACKBOARD_Z - 0.08)
		hero_mb.add_strut(mast_top, board_mount, 0.13, steel_color)
		hero_mb.add_strut(Vector3(-0.08, 2.75, pole_z + 0.04), Vector3(-0.32, 3.22, BACKBOARD_Z - 0.08), 0.06, steel_color)
		hero_mb.add_strut(Vector3(0.08, 2.75, pole_z + 0.04), Vector3(0.32, 3.22, BACKBOARD_Z - 0.08), 0.06, steel_color)
	else:
		# Portable / Pro hydraulic padded stanchion assembly
		var base_z: float = -8.15
		# Heavy padded lower wedge + counterweight box (team accent wrapped)
		accent_mb.add_box(Vector3(0.0, 0.62, base_z), Vector3(1.16, 1.24, 1.75), MeshBuilder.accent_masked(0.95), Vector3.ZERO, 0.65)
		hero_mb.add_box(Vector3(0.0, 0.14, base_z - 0.10), Vector3(1.24, 0.28, 1.92), Color("#23262e"), Vector3.ZERO, 0.58)
		# Angled upright boom padded in front (accent) + steel spine
		var boom_start: Vector3 = Vector3(0.0, 1.15, base_z + 0.25)
		var boom_elbow: Vector3 = Vector3(0.0, 3.55, base_z + 0.55)
		var board_mount: Vector3 = Vector3(0.0, 3.44, BACKBOARD_Z - 0.10)
		hero_mb.add_strut(boom_start, boom_elbow, 0.24, steel_color)
		hero_mb.add_strut(boom_elbow, board_mount, 0.20, steel_color)
		# Padded upright sleeve & horizontal boom collar
		accent_mb.add_strut(Vector3(0.0, 1.22, base_z + 0.36), Vector3(0.0, 2.85, base_z + 0.55), 0.28, MeshBuilder.accent_masked(0.92), 0.78)
		# Twin hydraulic diagonal support struts + backboard H-frame mount
		hero_mb.add_strut(Vector3(-0.22, 1.20, base_z - 0.20), Vector3(-0.22, 3.45, base_z + 0.48), 0.08, Color("#575f6d"))
		hero_mb.add_strut(Vector3(0.22, 1.20, base_z - 0.20), Vector3(0.22, 3.45, base_z + 0.48), 0.08, Color("#575f6d"))
		hero_mb.add_strut(Vector3(-0.36, 3.22, BACKBOARD_Z - 0.42), Vector3(-0.46, 3.16, BACKBOARD_Z - 0.07), 0.065, steel_color)
		hero_mb.add_strut(Vector3(0.36, 3.22, BACKBOARD_Z - 0.42), Vector3(0.46, 3.16, BACKBOARD_Z - 0.07), 0.065, steel_color)
		# Mounted 12s shot-clock unit atop backboard on College & Pro arenas
		if is_glass_arena:
			hero_mb.add_strut(Vector3(0.0, 3.96, BACKBOARD_Z - 0.06), Vector3(0.0, 4.22, BACKBOARD_Z - 0.06), 0.07, steel_color)
			hero_mb.add_box(Vector3(0.0, 4.44, BACKBOARD_Z - 0.04), Vector3(0.74, 0.48, 0.34), Color("#1e222b"), Vector3.ZERO, 0.85)
			# Crisp glowing-look digital shot clock face (no bloom)
			hero_mb.add_box(Vector3(0.0, 4.44, BACKBOARD_Z + 0.14), Vector3(0.56, 0.30, 0.03), _display_lit_color(Color("#ff5238")))

	# 2) Backboard (1.83m wide x 1.07m tall, bottom at 2.90m, top at 3.97m) + Shooter's Square
	var board_center_y: float = 3.435
	var board_w: float = 1.83
	var board_h: float = 1.07
	hero_mb.add_box(Vector3(0.0, board_center_y, BACKBOARD_Z - 0.04), Vector3(board_w, board_h, 0.07), board_face_color, Vector3.ZERO, 0.92)

	# Perimeter frame bars (4 separate border rails)
	var trim: float = 0.055
	var trim_z: float = BACKBOARD_Z + 0.004
	hero_mb.add_box(Vector3(0.0, board_center_y + board_h * 0.5 - trim * 0.5, trim_z), Vector3(board_w, trim, 0.025), board_frame_color)
	hero_mb.add_box(Vector3(0.0, board_center_y - board_h * 0.5 + trim * 0.5, trim_z), Vector3(board_w, trim, 0.025), board_frame_color)
	hero_mb.add_box(Vector3(-board_w * 0.5 + trim * 0.5, board_center_y, trim_z), Vector3(trim, board_h, 0.025), board_frame_color)
	hero_mb.add_box(Vector3(board_w * 0.5 - trim * 0.5, board_center_y, trim_z), Vector3(trim, board_h, 0.025), board_frame_color)

	# Padded lower backboard edge on indoor arenas
	if not is_outdoor:
		accent_mb.add_box(Vector3(0.0, board_center_y - board_h * 0.5 - 0.02, BACKBOARD_Z - 0.03), Vector3(board_w + 0.04, 0.075, 0.10), MeshBuilder.accent_masked(0.95))

	# Shooter's square (0.61m wide x 0.46m tall directly above rim — high contrast orange/red!)
	var sq_w: float = 0.61
	var sq_h: float = 0.46
	var sq_cy: float = RIM_TOP_HEIGHT_M + 0.23
	var sq_bar: float = 0.042
	var sq_color: Color = rim_orange if not is_glass_arena else Color("#ef4444")
	hero_mb.add_box(Vector3(0.0, sq_cy + sq_h * 0.5, trim_z + 0.008), Vector3(sq_w, sq_bar, 0.018), sq_color)
	hero_mb.add_box(Vector3(0.0, sq_cy - sq_h * 0.5, trim_z + 0.008), Vector3(sq_w, sq_bar, 0.018), sq_color)
	hero_mb.add_box(Vector3(-sq_w * 0.5, sq_cy, trim_z + 0.008), Vector3(sq_bar, sq_h, 0.018), sq_color)
	hero_mb.add_box(Vector3(sq_w * 0.5, sq_cy, trim_z + 0.008), Vector3(sq_bar, sq_h, 0.018), sq_color)

	# 3) Rim Bracket + Exact 3.05m Rim Ring
	hero_mb.add_box(Vector3(0.0, RIM_TOP_HEIGHT_M - 0.04, BACKBOARD_Z + 0.075), Vector3(0.16, 0.13, 0.16), rim_orange, Vector3.ZERO, 0.85)
	var torus_center_y: float = RIM_TOP_HEIGHT_M - RIM_TUBE_RADIUS_M
	var actual_rim_top: float = hero_mb.add_ring_torus(
		Vector3(0.0, torus_center_y, RIM_CENTER_Z),
		RIM_MAJOR_RADIUS_M,
		RIM_TUBE_RADIUS_M,
		16,
		8,
		rim_orange
	)

	# 4) Procedural Net Geometry (Chain Net on Driveway & Park; Nylon Net on HS/College/Pro)
	_build_net_geometry(net_mb, is_outdoor, rng)
	return actual_rim_top


static func _build_net_geometry(net_mb: MeshBuilder, use_chain: bool, rng: RandomNumberGenerator) -> void:
	var hooks: int = 12
	var top_y: float = RIM_TOP_HEIGHT_M - RIM_TUBE_RADIUS_M * 1.4
	var mid_y: float = top_y - 0.18
	var bot_y: float = top_y - 0.40
	var top_r: float = RIM_MAJOR_RADIUS_M - 0.01
	var mid_r: float = 0.165
	var bot_r: float = 0.125

	var cord_color: Color = Color("#b8c0c8") if use_chain else Color("#f4f6f8")
	var cord_thickness: float = 0.014 if use_chain else 0.011

	for i: int in range(hooks):
		var a0: float = TAU * float(i) / float(hooks)
		var a_half: float = TAU * (float(i) + 0.5) / float(hooks)
		var a_prev_half: float = TAU * (float(i) - 0.5) / float(hooks)
		var sway: float = rng.randf_range(-0.005, 0.005)

		var p_top: Vector3 = Vector3(cos(a0) * top_r, top_y, RIM_CENTER_Z + sin(a0) * top_r)
		var p_mid_r: Vector3 = Vector3(cos(a_half) * mid_r + sway, mid_y, RIM_CENTER_Z + sin(a_half) * mid_r)
		var p_mid_l: Vector3 = Vector3(cos(a_prev_half) * mid_r + sway, mid_y, RIM_CENTER_Z + sin(a_prev_half) * mid_r)
		var p_bot: Vector3 = Vector3(cos(a0) * bot_r + sway, bot_y, RIM_CENTER_Z + sin(a0) * bot_r)

		var link_c: Color = MeshBuilder.tint_ao(cord_color, 1.0 - rng.randf_range(0.0, 0.12))
		net_mb.add_strut(p_top, p_mid_r, cord_thickness, link_c)
		net_mb.add_strut(p_top, p_mid_l, cord_thickness, link_c)
		net_mb.add_strut(p_mid_r, p_bot, cord_thickness * 0.92, MeshBuilder.tint_ao(link_c, 0.92))
		net_mb.add_strut(p_mid_l, p_bot, cord_thickness * 0.92, MeshBuilder.tint_ao(link_c, 0.92))

		# Extra metallic diamond collar ring on chain nets so chains read unmistakably metallic
		if use_chain:
			var a_next: float = TAU * float((i + 1) % hooks) / float(hooks)
			var p_bot_next: Vector3 = Vector3(cos(a_next) * bot_r, bot_y, RIM_CENTER_Z + sin(a_next) * bot_r)
			net_mb.add_strut(p_bot, p_bot_next, 0.013, Color("#9ba3ad"))


static func _build_driveway_environment(
	_court_mb: MeshBuilder,
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	rng: RandomNumberGenerator
) -> void:
	# Salem Ave Duplex Garage Wall + Paneled Garage Door + Roof Eave behind baseline (Z = -9.4m)
	var wall_z: float = -9.35
	var siding_color: Color = Color("#b8aa96")
	var trim_color: Color = Color("#dfd7c8")
	var roof_color: Color = Color("#4d433c")
	var door_color: Color = Color("#d8d1c2")

	# Main duplex garage facade wall + baseboard curb with floor-seam AO
	framing_mb.add_box(Vector3(0.0, 2.35, wall_z - 0.35), Vector3(14.0, 4.70, 0.70), siding_color, Vector3.ZERO, 0.65)
	framing_mb.add_box(Vector3(0.0, 0.16, wall_z + 0.05), Vector3(14.2, 0.32, 0.18), Color("#7f786d"), Vector3.ZERO, 0.55)
	# Roof eave overhang + fascia + gutter + downspout
	framing_mb.add_box(Vector3(0.0, 4.82, wall_z + 0.15), Vector3(14.8, 0.28, 1.35), roof_color, Vector3(0.14, 0.0, 0.0), 0.75)
	framing_mb.add_box(Vector3(0.0, 4.65, wall_z + 0.78), Vector3(14.8, 0.14, 0.10), trim_color)
	hero_mb.add_box(Vector3(-6.75, 2.32, wall_z + 0.08), Vector3(0.12, 4.50, 0.12), Color("#8c929a"), Vector3.ZERO, 0.65)

	# Multi-part Paneled Double Garage Door (light cream door, recessed panels, 4 top windows, trim & handle)
	var door_w: float = 5.4
	var door_h: float = 2.65
	var door_cream: Color = Color("#e8e1d3")
	var panel_cream: Color = Color("#d7cebd")
	var window_glass: Color = Color("#7da2bc")
	hero_mb.add_box(Vector3(0.0, door_h * 0.5 + 0.04, wall_z + 0.04), Vector3(door_w + 0.26, door_h + 0.16, 0.14), Color("#f2ece0"), Vector3.ZERO, 0.80)
	hero_mb.add_box(Vector3(0.0, door_h * 0.5 + 0.02, wall_z + 0.09), Vector3(door_w, door_h, 0.08), door_cream, Vector3.ZERO, 0.82)
	for row: int in range(4):
		var py: float = 0.42 + float(row) * 0.62
		for col: int in range(4):
			var px: float = -1.95 + float(col) * 1.30
			if row == 3:
				# Top row glass garage window panes with white trim
				hero_mb.add_box(Vector3(px, py, wall_z + 0.145), Vector3(1.06, 0.40, 0.03), window_glass)
				hero_mb.add_box(Vector3(px, py, wall_z + 0.165), Vector3(0.05, 0.40, 0.02), Color("#f2ece0"))
			else:
				var panel_tint: Color = MeshBuilder.tint_ao(panel_cream, 1.0 - rng.randf_range(0.0, 0.05))
				hero_mb.add_box(Vector3(px, py, wall_z + 0.145), Vector3(1.06, 0.42, 0.03), panel_tint)
	# Garage door handle & lock plate
	hero_mb.add_box(Vector3(0.0, 0.92, wall_z + 0.18), Vector3(0.28, 0.07, 0.06), Color("#464d57"))

	# Porch / Garage Gooseneck Lamp Housing (warm self-lit bulb + flickering fixture light)
	var lamp_pos: Vector3 = Vector3(3.65, 3.15, wall_z + 0.48)
	hero_mb.add_box(Vector3(3.65, 3.22, wall_z + 0.08), Vector3(0.22, 0.28, 0.10), Color("#383f4a"))
	hero_mb.add_strut(Vector3(3.65, 3.28, wall_z + 0.10), Vector3(3.65, 3.30, wall_z + 0.46), 0.05, Color("#383f4a"))
	hero_mb.add_cylinder(Vector3(3.65, 3.20, wall_z + 0.46), 0.24, 0.08, 0.16, 8, Color("#49525e"))
	hero_mb.add_box(lamp_pos + Vector3(0.0, -0.05, 0.0), Vector3(0.14, 0.14, 0.14), _display_lit_color(Color("#ffe2a8")))

	# Wooden Yard Fence along left (X = -9.7m) and right (X = +9.7m) driveway edges
	for side: int in [-1, 1]:
		var fx: float = float(side) * 9.75
		# Concrete curb / driveway border
		framing_mb.add_box(Vector3(fx - float(side) * 0.22, 0.09, -0.8), Vector3(0.32, 0.18, 17.6), Color("#8f887d"), Vector3.ZERO, 0.62)
		# Horizontal fence rails
		framing_mb.add_box(Vector3(fx, 0.48, -0.8), Vector3(0.08, 0.10, 17.4), Color("#7d6246"))
		framing_mb.add_box(Vector3(fx, 1.38, -0.8), Vector3(0.08, 0.10, 17.4), Color("#7d6246"))
		# Fence posts + weathered slats with seeded jitter
		for p_idx: int in range(8):
			var pz: float = -9.0 + float(p_idx) * 2.35
			framing_mb.add_box(Vector3(fx, 0.95, pz), Vector3(0.16, 1.90, 0.16), Color("#6a523b"), Vector3.ZERO, 0.56)
		for slat_idx: int in range(34):
			var sz: float = -8.85 + float(slat_idx) * 0.49
			var sh: float = 1.68 + rng.randf_range(-0.07, 0.07)
			var syaw: float = rng.randf_range(-0.04, 0.04)
			var sc: Color = MeshBuilder.tint_ao(Color("#8c6d4d"), 1.0 - rng.randf_range(0.0, 0.16))
			framing_mb.add_box(Vector3(fx - float(side) * 0.06, sh * 0.5, sz), Vector3(0.04, sh, 0.42), sc, Vector3(0.0, syaw, 0.0), 0.58)

	# Multi-part Wheeled Trash Bin near right garage corner (body, lid, handle, axle, 2 wheels)
	var bin_pos: Vector3 = Vector3(5.45 + rng.randf_range(-0.2, 0.2), 0.0, -8.35 + rng.randf_range(-0.15, 0.15))
	var bin_yaw: float = rng.randf_range(-0.35, 0.35)
	_add_wheeled_bin(hero_mb, bin_pos, bin_yaw, Color("#2f4f3c"))

	# Multi-part Folding Lawn Chair (Darryl's sideline chair on left edge)
	var chair_pos: Vector3 = Vector3(-8.45, 0.0, -2.1 + rng.randf_range(-0.3, 0.3))
	_add_folding_chair(hero_mb, accent_mb, chair_pos, 1.28 + rng.randf_range(-0.12, 0.12))

	# 1 subtle flickering porch fixture light (total lights = 2 dir + 1 fixture = 3 <= 6)
	_append_fixture_light(result, lamp_pos + Vector3(0.0, -0.15, 0.35), palette.key_light_color, 0.55, 13.0)


static func _build_park_environment(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	rng: RandomNumberGenerator
) -> void:
	# Outer grass/park turf border + concrete perimeter walkway curb
	framing_mb.add_box(Vector3(0.0, -0.06, -0.2), Vector3(28.0, 0.08, 25.0), Color("#6d825b"))
	# Curbs framing asphalt pad
	framing_mb.add_box(Vector3(0.0, 0.06, -9.55), Vector3(20.0, 0.14, 0.34), Color("#8e928d"), Vector3.ZERO, 0.62)
	framing_mb.add_box(Vector3(-9.95, 0.06, -0.2), Vector3(0.34, 0.14, 19.0), Color("#8e928d"), Vector3.ZERO, 0.62)
	framing_mb.add_box(Vector3(9.95, 0.06, -0.2), Vector3(0.34, 0.14, 19.0), Color("#8e928d"), Vector3.ZERO, 0.62)

	# Chain-Link Fence Frames on Back (Z = -9.55) and Left/Right Sides (X = +/- 9.95)
	var fence_h: float = 3.10
	var pole_c: Color = Color("#5b646b")
	var wire_c: Color = Color("#7d878f")
	# Back fence spans
	_add_chainlink_run(framing_mb, Vector3(-9.95, 0.0, -9.55), Vector3(9.95, 0.0, -9.55), fence_h, 7, pole_c, wire_c)
	# Left & right fence spans
	_add_chainlink_run(framing_mb, Vector3(-9.95, 0.0, -9.55), Vector3(-9.95, 0.0, 7.6), fence_h, 6, pole_c, wire_c)
	_add_chainlink_run(framing_mb, Vector3(9.95, 0.0, -9.55), Vector3(9.95, 0.0, 7.6), fence_h, 6, pole_c, wire_c)

	# 3 Multi-part Park Benches along sidelines (seeded jitter)
	_add_park_bench(hero_mb, accent_mb, Vector3(-8.85, 0.0, -3.2 + rng.randf_range(-0.2, 0.2)), PI * 0.5 + rng.randf_range(-0.06, 0.06))
	_add_park_bench(hero_mb, accent_mb, Vector3(-8.85, 0.0, 2.2 + rng.randf_range(-0.2, 0.2)), PI * 0.5 + rng.randf_range(-0.06, 0.06))
	_add_park_bench(hero_mb, accent_mb, Vector3(8.85, 0.0, -0.4 + rng.randf_range(-0.25, 0.25)), -PI * 0.5 + rng.randf_range(-0.06, 0.06))

	# 2 Multi-part Park Trash Bins
	_add_park_trash_bin(hero_mb, Vector3(-8.75, 0.0, -6.5 + rng.randf_range(-0.2, 0.2)), rng.randf_range(-0.3, 0.3))
	_add_park_trash_bin(hero_mb, Vector3(8.75, 0.0, 4.3 + rng.randf_range(-0.2, 0.2)), rng.randf_range(-0.3, 0.3))

	# 2 Tall Park Light Poles (multi-part plinth, mast, cross-arm, dual lamp hoods) -> 2 flickering fixtures
	for side: int in [-1, 1]:
		var px: float = float(side) * 9.55
		var pz: float = -4.6
		hero_mb.add_cylinder(Vector3(px, 0.30, pz), 0.32, 0.26, 0.60, 6, Color("#969b96"), 0.65)
		hero_mb.add_cylinder(Vector3(px, 3.60, pz), 0.12, 0.08, 6.20, 6, Color("#5f6b75"), 0.75)
		hero_mb.add_box(Vector3(px - float(side) * 0.45, 6.65, pz), Vector3(1.15, 0.12, 0.14), Color("#5f6b75"))
		hero_mb.add_box(Vector3(px - float(side) * 0.82, 6.50, pz - 0.26), Vector3(0.42, 0.18, 0.28), Color("#3c434d"))
		hero_mb.add_box(Vector3(px - float(side) * 0.82, 6.50, pz + 0.26), Vector3(0.42, 0.18, 0.28), Color("#3c434d"))
		hero_mb.add_box(Vector3(px - float(side) * 0.82, 6.39, pz), Vector3(0.32, 0.05, 0.72), _display_lit_color(Color("#fff2cc")))
		_append_fixture_light(result, Vector3(px - float(side) * 1.15, 6.1, pz), palette.key_light_color, 0.60, 18.0)

	# Sideline Park Crowd Seats (~28 spectators around benches and fence)
	for side: int in [-1, 1]:
		var sx: float = float(side) * 8.45
		var yaw: float = PI * 0.5 if side < 0 else -PI * 0.5
		for i: int in range(10):
			var sz: float = -5.6 + float(i) * 1.28 + rng.randf_range(-0.18, 0.18)
			_append_crowd_seat(result, Vector3(sx + rng.randf_range(-0.22, 0.22), 0.0, sz), yaw + rng.randf_range(-0.22, 0.22))
	for j: int in range(8):
		var bx: float = -6.2 + float(j) * 1.75 + rng.randf_range(-0.22, 0.22)
		if absf(bx) < 1.35:
			continue
		_append_crowd_seat(result, Vector3(bx, 0.0, -8.85 + rng.randf_range(-0.15, 0.15)), rng.randf_range(-0.22, 0.22))


static func _build_school_gym_environment(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	team_primary: Color,
	rng: RandomNumberGenerator
) -> void:
	var brick_wall: Color = Color("#9b785f")
	var upper_wall: Color = Color("#c8bea8")
	var beam_color: Color = Color("#544b42")
	var wood_bleacher: Color = Color("#b88a50")
	var riser_wood: Color = Color("#7e5b32")

	# End-wall & Side Walls + Baseboard Trim (with floor-seam AO)
	var back_z: float = -10.2
	framing_mb.add_box(Vector3(0.0, 4.4, back_z - 0.25), Vector3(26.8, 8.8, 0.50), brick_wall, Vector3.ZERO, 0.58)
	framing_mb.add_box(Vector3(0.0, 0.18, back_z + 0.06), Vector3(26.4, 0.36, 0.14), Color("#463f38"), Vector3.ZERO, 0.55)
	for side: int in [-1, 1]:
		var wx: float = float(side) * 13.3
		framing_mb.add_box(Vector3(wx, 4.4, -0.6), Vector3(0.50, 8.8, 19.6), upper_wall, Vector3.ZERO, 0.62)
		framing_mb.add_box(Vector3(wx - float(side) * 0.28, 0.18, -0.6), Vector3(0.14, 0.36, 19.2), Color("#463f38"), Vector3.ZERO, 0.55)

	# Padded Baseline Wall Panels (team primary & accent alternating blocks behind hoop)
	for p_idx: int in range(9):
		var px: float = -7.2 + float(p_idx) * 1.80
		if p_idx % 2 == 0:
			accent_mb.add_box(Vector3(px, 1.35, back_z + 0.12), Vector3(1.66, 2.30, 0.16), MeshBuilder.accent_masked(0.92), Vector3.ZERO, 0.66)
		else:
			hero_mb.add_box(Vector3(px, 1.35, back_z + 0.12), Vector3(1.66, 2.30, 0.16), team_primary, Vector3.ZERO, 0.66)

	# Folding Wooden Bleachers on Left & Right Sidelines (5 stepped tiers + deep under-bleacher AO)
	var tiers: int = 5
	for side: int in [-1, 1]:
		var base_x: float = float(side) * 9.35
		var yaw: float = PI * 0.5 if side < 0 else -PI * 0.5
		# Dark recessed under-bleacher skirt (baked AO shadow block)
		framing_mb.add_box(Vector3(base_x + float(side) * 1.45, 0.32, -0.4), Vector3(3.2, 0.64, 15.2), Color("#3b2f24"), Vector3.ZERO, 0.45)
		for t: int in range(tiers):
			var tx: float = base_x + float(side) * (float(t) * 0.68 + 0.34)
			var ty: float = 0.46 + float(t) * 0.44
			# Step riser + bench plank
			framing_mb.add_box(Vector3(tx - float(side) * 0.26, ty - 0.22, -0.4), Vector3(0.12, 0.40, 15.2), riser_wood, Vector3.ZERO, 0.55)
			framing_mb.add_box(Vector3(tx, ty, -0.4), Vector3(0.58, 0.10, 15.2), MeshBuilder.tint_ao(wood_bleacher, 0.90 + float(t) * 0.025))
			# Crowd seats along each tier (12 seats x 5 tiers x 2 sides = 120 spectators)
			for s_idx: int in range(12):
				var sz: float = -7.0 + float(s_idx) * 1.20 + rng.randf_range(-0.14, 0.14)
				_append_crowd_seat(
					result,
					Vector3(tx + rng.randf_range(-0.08, 0.08), ty + 0.05, sz),
					yaw + rng.randf_range(-0.18, 0.18)
				)
		# End safety rails on bleachers
		for end_z: float in [-8.0, 7.2]:
			hero_mb.add_strut(Vector3(base_x, 0.95, end_z), Vector3(base_x + float(side) * 3.1, 2.75, end_z), 0.07, Color("#494f59"))

	# 6 Hanging State Championship Banners on Baseline Wall (rod + cloth body + accent trim)
	for b_idx: int in range(6):
		var bx: float = -7.8 + float(b_idx) * 3.12
		if absf(bx) < 2.2:
			bx += 1.2 if bx >= 0.0 else -1.2
		var byaw: float = rng.randf_range(-0.04, 0.04)
		hero_mb.add_box(Vector3(bx, 7.55, back_z + 0.24), Vector3(1.55, 0.07, 0.07), Color("#58606b"))
		accent_mb.add_box(Vector3(bx, 6.25, back_z + 0.22), Vector3(1.32, 2.40, 0.06), MeshBuilder.accent_masked(0.95), Vector3(0.0, byaw, 0.0), 0.80)
		hero_mb.add_box(Vector3(bx, 6.25, back_z + 0.26), Vector3(0.84, 0.44, 0.04), team_primary, Vector3(0.0, byaw, 0.0))

	# Wall-Mounted Multi-Part Gym Scoreboard centered high on baseline wall (crisp bezel + glowing-look panels)
	var sb_pos: Vector3 = Vector3(0.0, 6.15, back_z + 0.26)
	hero_mb.add_box(sb_pos, Vector3(4.30, 1.90, 0.34), Color("#232833"), Vector3.ZERO, 0.84)
	accent_mb.add_box(sb_pos + Vector3(0.0, 0.85, 0.18), Vector3(4.14, 0.16, 0.06), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(sb_pos + Vector3(0.0, -0.85, 0.18), Vector3(4.14, 0.16, 0.06), MeshBuilder.accent_masked(1.0))
	# Recessed display frames + bright flat-lit amber/red/green score & clock panels (no bloom)
	hero_mb.add_box(sb_pos + Vector3(-1.32, -0.05, 0.18), Vector3(1.10, 0.88, 0.05), Color("#13161d"))
	hero_mb.add_box(sb_pos + Vector3(-1.32, -0.05, 0.215), Vector3(0.84, 0.56, 0.03), _display_lit_color(Color("#ff5940")))
	hero_mb.add_box(sb_pos + Vector3(1.32, -0.05, 0.18), Vector3(1.10, 0.88, 0.05), Color("#13161d"))
	hero_mb.add_box(sb_pos + Vector3(1.32, -0.05, 0.215), Vector3(0.84, 0.56, 0.03), _display_lit_color(Color("#ff5940")))
	hero_mb.add_box(sb_pos + Vector3(0.0, 0.24, 0.18), Vector3(1.22, 0.62, 0.05), Color("#13161d"))
	hero_mb.add_box(sb_pos + Vector3(0.0, 0.24, 0.215), Vector3(0.98, 0.38, 0.03), _display_lit_color(Color("#ffc83d")))
	hero_mb.add_box(sb_pos + Vector3(0.0, -0.36, 0.20), Vector3(0.56, 0.24, 0.03), _display_lit_color(Color("#4ade80")))

	# Overhead Gym Roof Beams + 4 Caged Fixture Lights (NO flicker)
	for bz: float in [-6.5, -1.5, 3.5]:
		framing_mb.add_box(Vector3(0.0, 8.65, bz), Vector3(26.4, 0.42, 0.38), beam_color)
	var fixture_coords: Array[Vector3] = [
		Vector3(-4.2, 8.15, -4.0),
		Vector3(4.2, 8.15, -4.0),
		Vector3(-4.2, 8.15, 2.2),
		Vector3(4.2, 8.15, 2.2),
	]
	for fp: Vector3 in fixture_coords:
		hero_mb.add_box(fp + Vector3(0.0, 0.22, 0.0), Vector3(0.76, 0.22, 0.76), Color("#464d56"))
		hero_mb.add_box(fp, Vector3(0.56, 0.08, 0.56), _display_lit_color(Color("#fff3d1")))
		_append_fixture_light(result, fp + Vector3(0.0, -0.45, 0.0), palette.key_light_color, 0.48, 18.0)


static func _build_college_arena_environment(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	team_primary: Color,
	rng: RandomNumberGenerator
) -> void:
	var concrete_tier: Color = Color("#6a6c75")
	var dark_riser: Color = Color("#3f4149")
	var truss_steel: Color = Color("#373b44")

	# Multi-tier Seating Bowl (Left, Right, and Baseline — 6 lower tiers + fascia + 3 upper tiers)
	_build_bowl_wing(framing_mb, accent_mb, result, -1, 10.1, 6, 3, 18, concrete_tier, dark_riser, team_primary, rng)
	_build_bowl_wing(framing_mb, accent_mb, result, 1, 10.1, 6, 3, 18, concrete_tier, dark_riser, team_primary, rng)
	_build_baseline_bowl(framing_mb, accent_mb, result, -10.3, 5, 16, concrete_tier, dark_riser, team_primary, rng)

	# Sideline Team Benches & Compact Press Table
	for side: int in [-1, 1]:
		var bx: float = float(side) * 9.35
		hero_mb.add_box(Vector3(bx, 0.42, 1.5), Vector3(0.62, 0.84, 5.4), Color("#252831"), Vector3.ZERO, 0.65)
		accent_mb.add_box(Vector3(bx - float(side) * 0.33, 0.46, 1.5), Vector3(0.06, 0.54, 5.2), MeshBuilder.accent_masked(0.95))

	# Hanging Center Scoreboard + Overhead Lighting Trusses
	var truss_y: float = 11.2
	framing_mb.add_box(Vector3(0.0, truss_y, -3.5), Vector3(26.0, 0.45, 0.45), truss_steel)
	framing_mb.add_box(Vector3(0.0, truss_y, 2.0), Vector3(26.0, 0.45, 0.45), truss_steel)
	framing_mb.add_box(Vector3(-8.5, truss_y, -0.75), Vector3(0.45, 0.45, 14.0), truss_steel)
	framing_mb.add_box(Vector3(8.5, truss_y, -0.75), Vector3(0.45, 0.45, 14.0), truss_steel)

	var sb_center: Vector3 = Vector3(0.0, 7.65, -0.75)
	hero_mb.add_box(sb_center, Vector3(3.80, 2.20, 3.80), Color("#1d2029"), Vector3.ZERO, 0.78)
	accent_mb.add_box(sb_center + Vector3(0.0, 1.18, 0.0), Vector3(4.00, 0.24, 4.00), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(sb_center + Vector3(0.0, -1.18, 0.0), Vector3(4.00, 0.24, 4.00), MeshBuilder.accent_masked(1.0))
	# Recessed display faces with flat-lit score/clock panels + hoist struts
	hero_mb.add_box(sb_center + Vector3(0.0, 0.0, 1.94), Vector3(3.26, 1.58, 0.08), Color("#13161e"))
	hero_mb.add_box(sb_center + Vector3(-0.92, 0.0, 2.00), Vector3(1.08, 0.88, 0.04), _display_lit_color(Color("#ff5b42")))
	hero_mb.add_box(sb_center + Vector3(0.92, 0.0, 2.00), Vector3(1.08, 0.88, 0.04), _display_lit_color(Color("#ff5b42")))
	hero_mb.add_box(sb_center + Vector3(0.0, 0.36, 2.00), Vector3(0.76, 0.44, 0.04), _display_lit_color(Color("#ffd147")))
	hero_mb.add_box(sb_center + Vector3(0.0, 0.0, -1.94), Vector3(3.26, 1.58, 0.08), Color("#13161e"))
	hero_mb.add_box(sb_center + Vector3(1.94, 0.0, 0.0), Vector3(0.08, 1.58, 3.26), Color("#13161e"))
	hero_mb.add_box(sb_center + Vector3(2.00, 0.0, 0.0), Vector3(0.04, 0.82, 2.20), _display_lit_color(Color("#ffd147")))
	hero_mb.add_box(sb_center + Vector3(-1.94, 0.0, 0.0), Vector3(0.08, 1.58, 3.26), Color("#13161e"))
	hero_mb.add_box(sb_center + Vector3(-2.00, 0.0, 0.0), Vector3(0.04, 0.82, 2.20), _display_lit_color(Color("#ffd147")))
	for cx: float in [-1.5, 1.5]:
		for cz: float in [-1.5, 1.5]:
			hero_mb.add_strut(sb_center + Vector3(cx, 1.25, cz), Vector3(cx * 1.4, truss_y, -0.75 + cz * 1.4), 0.09, truss_steel)

	# 8 College Rafter Banners
	for i: int in range(8):
		var bx: float = -10.5 + float(i) * 3.0
		accent_mb.add_box(Vector3(bx, 9.5, -10.4), Vector3(1.35, 2.35, 0.08), MeshBuilder.accent_masked(0.95), Vector3.ZERO, 0.80)
		hero_mb.add_box(Vector3(bx, 9.6, -10.34), Vector3(0.92, 0.45, 0.05), team_primary)

	# 4 Overhead Arena Fixture Lights (NO flicker)
	var fixture_coords: Array[Vector3] = [
		Vector3(-5.0, 10.6, -4.5),
		Vector3(5.0, 10.6, -4.5),
		Vector3(-5.0, 10.6, 2.8),
		Vector3(5.0, 10.6, 2.8),
	]
	for fp: Vector3 in fixture_coords:
		hero_mb.add_box(fp + Vector3(0.0, 0.28, 0.0), Vector3(0.90, 0.26, 0.90), truss_steel)
		_append_fixture_light(result, fp, palette.key_light_color, 0.52, 22.0)


static func _build_pro_arena_environment(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	team_primary: Color,
	rng: RandomNumberGenerator
) -> void:
	var bowl_step: Color = Color("#3a3c46")
	var bowl_riser: Color = Color("#24262e")
	var steel_rafter: Color = Color("#2b2e38")

	# Large Multi-Deck Pro Arena Bowl (Left, Right, and Baseline — 7 lower + suite ribbon + 4 upper)
	_build_bowl_wing(framing_mb, accent_mb, result, -1, 10.6, 7, 4, 21, bowl_step, bowl_riser, team_primary, rng)
	_build_bowl_wing(framing_mb, accent_mb, result, 1, 10.6, 7, 4, 21, bowl_step, bowl_riser, team_primary, rng)
	_build_baseline_bowl(framing_mb, accent_mb, result, -10.9, 6, 20, bowl_step, bowl_riser, team_primary, rng)

	# Courtside Scorer's Table & Team Accent Ribbon (right sideline) + Broadcast Chairs
	var table_x: float = 9.55
	hero_mb.add_box(Vector3(table_x, 0.46, 0.2), Vector3(0.86, 0.92, 9.6), Color("#1c1f26"), Vector3.ZERO, 0.65)
	accent_mb.add_box(Vector3(table_x - 0.45, 0.48, 0.2), Vector3(0.06, 0.64, 9.2), MeshBuilder.accent_masked(1.0))
	# Monitor hoods atop scorer's table
	for mz: float in [-3.0, -1.0, 1.0, 3.0]:
		hero_mb.add_box(Vector3(table_x - 0.12, 1.04, mz), Vector3(0.24, 0.22, 0.44), Color("#2d323d"))
	# Courtside bench row on left sideline
	hero_mb.add_box(Vector3(-9.55, 0.40, 0.2), Vector3(0.75, 0.80, 8.8), Color("#1c1f26"), Vector3.ZERO, 0.65)
	accent_mb.add_box(Vector3(-9.15, 0.42, 0.2), Vector3(0.06, 0.56, 8.4), MeshBuilder.accent_masked(0.95))

	# Center-Hung Multi-Face NBA Jumbotron (4 angled screens, dual accent LED rings, corner pods, hoist rig)
	var truss_y: float = 12.6
	framing_mb.add_box(Vector3(0.0, truss_y, -3.5), Vector3(32.0, 0.55, 0.55), steel_rafter)
	framing_mb.add_box(Vector3(0.0, truss_y, 2.2), Vector3(32.0, 0.55, 0.55), steel_rafter)
	framing_mb.add_box(Vector3(-10.5, truss_y, -0.65), Vector3(0.55, 0.55, 16.0), steel_rafter)
	framing_mb.add_box(Vector3(10.5, truss_y, -0.65), Vector3(0.55, 0.55, 16.0), steel_rafter)

	var jt_c: Vector3 = Vector3(0.0, 8.15, -0.65)
	hero_mb.add_box(jt_c, Vector3(4.90, 2.75, 4.90), Color("#181a22"), Vector3.ZERO, 0.78)
	# Upper & lower glowing accent LED rings
	accent_mb.add_box(jt_c + Vector3(0.0, 1.54, 0.0), Vector3(5.35, 0.34, 5.35), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(jt_c + Vector3(0.0, -1.54, 0.0), Vector3(5.20, 0.30, 5.20), MeshBuilder.accent_masked(1.0))
	# Underbelly stat collar
	hero_mb.add_cylinder(jt_c + Vector3(0.0, -1.90, 0.0), 1.95, 2.15, 0.42, 12, Color("#242833"))
	# 4 main beveled HD screen faces with bright flat-lit scoreboard graphic blocks + 4 corner pods
	hero_mb.add_box(jt_c + Vector3(0.0, 0.0, 2.52), Vector3(4.20, 2.08, 0.12), Color("#121620"))
	hero_mb.add_box(jt_c + Vector3(-1.18, 0.12, 2.60), Vector3(1.32, 1.05, 0.05), _display_lit_color(Color("#38bdf8")))
	hero_mb.add_box(jt_c + Vector3(1.18, 0.12, 2.60), Vector3(1.32, 1.05, 0.05), _display_lit_color(Color("#ff5b42")))
	hero_mb.add_box(jt_c + Vector3(0.0, 0.45, 2.60), Vector3(0.84, 0.48, 0.05), _display_lit_color(Color("#ffd147")))
	hero_mb.add_box(jt_c + Vector3(0.0, -0.68, 2.60), Vector3(3.60, 0.28, 0.05), _display_lit_color(Color("#e2e8f0")))
	hero_mb.add_box(jt_c + Vector3(0.0, 0.0, -2.52), Vector3(4.20, 2.08, 0.12), Color("#121620"))
	hero_mb.add_box(jt_c + Vector3(2.52, 0.0, 0.0), Vector3(0.12, 2.08, 4.20), Color("#121620"))
	hero_mb.add_box(jt_c + Vector3(2.60, 0.08, 0.0), Vector3(0.05, 1.15, 3.20), _display_lit_color(Color("#ffd147")))
	hero_mb.add_box(jt_c + Vector3(-2.52, 0.0, 0.0), Vector3(0.12, 2.08, 4.20), Color("#121620"))
	hero_mb.add_box(jt_c + Vector3(-2.60, 0.08, 0.0), Vector3(0.05, 1.15, 3.20), _display_lit_color(Color("#ffd147")))
	for sx: float in [-2.35, 2.35]:
		for sz: float in [-2.35, 2.35]:
			hero_mb.add_box(jt_c + Vector3(sx, 0.0, sz), Vector3(0.58, 2.45, 0.58), team_primary)
			hero_mb.add_strut(jt_c + Vector3(sx * 0.78, 1.65, sz * 0.78), Vector3(sx * 1.15, truss_y, -0.65 + sz * 1.15), 0.11, steel_rafter)

	# 12 Hanging NBA Rafters & Championship Banners
	for i: int in range(12):
		var bx: float = -13.2 + float(i) * 2.4
		accent_mb.add_box(Vector3(bx, 10.6, -12.6), Vector3(1.38, 2.55, 0.08), MeshBuilder.accent_masked(0.95), Vector3.ZERO, 0.78)
		hero_mb.add_box(Vector3(bx, 10.8, -12.52), Vector3(0.94, 0.52, 0.05), team_primary)

	# 4 Focused Pro Court Spotlights (court brightest, NO flicker)
	var fixture_coords: Array[Vector3] = [
		Vector3(-5.2, 11.8, -4.6),
		Vector3(5.2, 11.8, -4.6),
		Vector3(-5.2, 11.8, 3.0),
		Vector3(5.2, 11.8, 3.0),
	]
	for fp: Vector3 in fixture_coords:
		hero_mb.add_box(fp + Vector3(0.0, 0.30, 0.0), Vector3(1.05, 0.30, 1.05), steel_rafter)
		_append_fixture_light(result, fp, palette.key_light_color, 0.58, 24.0)


static func _build_bowl_wing(
	framing_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	side: int,
	start_x: float,
	lower_tiers: int,
	upper_tiers: int,
	span_length: float,
	step_color: Color,
	riser_color: Color,
	team_primary: Color,
	rng: RandomNumberGenerator
) -> void:
	var yaw: float = PI * 0.5 if side < 0 else -PI * 0.5
	var center_z: float = -0.5

	# Lower apron dasher wall + contact AO at court floor
	framing_mb.add_box(Vector3(float(side) * start_x, 0.55, center_z), Vector3(0.45, 1.10, span_length), team_primary, Vector3.ZERO, 0.52)

	var max_lower_y: float = 0.0
	var max_lower_x: float = start_x
	for t: int in range(lower_tiers):
		var tx: float = float(side) * (start_x + 0.55 + float(t) * 0.85)
		var ty: float = 0.92 + float(t) * 0.52
		max_lower_y = ty
		max_lower_x = absf(tx)
		framing_mb.add_box(Vector3(tx - float(side) * 0.36, ty - 0.26, center_z), Vector3(0.16, 0.52, span_length), riser_color, Vector3.ZERO, 0.55)
		framing_mb.add_box(Vector3(tx, ty, center_z), Vector3(0.84, 0.14, span_length), MeshBuilder.tint_ao(step_color, 0.88 + float(t) * 0.02))

		# Populate crowd seats across lower bowl
		var seats_in_row: int = 12 if lower_tiers <= 6 else 14
		var z_start: float = center_z - span_length * 0.46
		var z_step: float = (span_length * 0.92) / float(maxi(1, seats_in_row - 1))
		for s: int in range(seats_in_row):
			if result.crowd_seat_positions.size() >= MAX_CROWD_SEATS:
				break
			var sz: float = z_start + float(s) * z_step + rng.randf_range(-0.14, 0.14)
			_append_crowd_seat(result, Vector3(tx + rng.randf_range(-0.10, 0.10), ty + 0.07, sz), yaw + rng.randf_range(-0.20, 0.20))

	# Concourse Suite Fascia Ribbon (team accent glow strip)
	var fascia_x: float = float(side) * (max_lower_x + 0.65)
	var fascia_y: float = max_lower_y + 1.15
	framing_mb.add_box(Vector3(fascia_x, fascia_y, center_z), Vector3(0.45, 1.35, span_length + 0.8), riser_color, Vector3.ZERO, 0.62)
	accent_mb.add_box(Vector3(fascia_x - float(side) * 0.25, fascia_y, center_z), Vector3(0.08, 0.52, span_length + 0.4), MeshBuilder.accent_masked(1.0))

	# Upper Deck Tiers
	for u: int in range(upper_tiers):
		var ux: float = float(side) * (max_lower_x + 1.25 + float(u) * 0.90)
		var uy: float = fascia_y + 0.85 + float(u) * 0.64
		framing_mb.add_box(Vector3(ux - float(side) * 0.40, uy - 0.30, center_z), Vector3(0.18, 0.62, span_length + 1.0), riser_color, Vector3.ZERO, 0.55)
		framing_mb.add_box(Vector3(ux, uy, center_z), Vector3(0.90, 0.15, span_length + 1.0), MeshBuilder.tint_ao(step_color, 0.82))

		# Populate sparser upper deck crowd seats (keeps total count crisp and within triangle budget)
		if u < 2:
			var upper_seats: int = 9 if lower_tiers <= 6 else 11
			var uz_start: float = center_z - span_length * 0.44
			var uz_step: float = (span_length * 0.88) / float(maxi(1, upper_seats - 1))
			for s: int in range(upper_seats):
				if result.crowd_seat_positions.size() >= MAX_CROWD_SEATS:
					break
				var sz: float = uz_start + float(s) * uz_step + rng.randf_range(-0.18, 0.18)
				_append_crowd_seat(result, Vector3(ux + rng.randf_range(-0.10, 0.10), uy + 0.08, sz), yaw + rng.randf_range(-0.20, 0.20))


static func _build_baseline_bowl(
	framing_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	result: VenueBuildResult,
	start_z: float,
	tiers: int,
	width: float,
	step_color: Color,
	riser_color: Color,
	team_primary: Color,
	rng: RandomNumberGenerator
) -> void:
	# Baseline dasher wall + accent ribbon
	framing_mb.add_box(Vector3(0.0, 0.58, start_z), Vector3(width, 1.16, 0.48), team_primary, Vector3.ZERO, 0.52)
	accent_mb.add_box(Vector3(0.0, 0.96, start_z + 0.26), Vector3(width - 0.8, 0.24, 0.08), MeshBuilder.accent_masked(1.0))

	for t: int in range(tiers):
		var tz: float = start_z - 0.55 - float(t) * 0.85
		var ty: float = 0.98 + float(t) * 0.54
		framing_mb.add_box(Vector3(0.0, ty - 0.26, tz + 0.36), Vector3(width, 0.54, 0.16), riser_color, Vector3.ZERO, 0.55)
		framing_mb.add_box(Vector3(0.0, ty, tz), Vector3(width, 0.14, 0.84), MeshBuilder.tint_ao(step_color, 0.88 + float(t) * 0.02))

		var seats_in_row: int = 12 if tiers <= 5 else 14
		var x_start: float = -width * 0.44
		var x_step: float = (width * 0.88) / float(maxi(1, seats_in_row - 1))
		for s: int in range(seats_in_row):
			if result.crowd_seat_positions.size() >= MAX_CROWD_SEATS:
				break
			var sx: float = x_start + float(s) * x_step + rng.randf_range(-0.16, 0.16)
			_append_crowd_seat(result, Vector3(sx, ty + 0.07, tz + rng.randf_range(-0.10, 0.10)), rng.randf_range(-0.22, 0.22))

	# Upper arena back backdrop wall
	var back_wall_z: float = start_z - 0.7 - float(tiers) * 0.88
	framing_mb.add_box(Vector3(0.0, 6.2, back_wall_z), Vector3(width + 8.0, 12.4, 0.65), riser_color, Vector3.ZERO, 0.60)


static func _add_chainlink_run(
	mb: MeshBuilder,
	start_pos: Vector3,
	end_pos: Vector3,
	height: float,
	bays: int,
	pole_color: Color,
	wire_color: Color
) -> void:
	var bay_count: int = clampi(bays, 1, 16)
	# Top & bottom horizontal fence rails
	mb.add_strut(start_pos + Vector3(0.0, height, 0.0), end_pos + Vector3(0.0, height, 0.0), 0.065, pole_color)
	mb.add_strut(start_pos + Vector3(0.0, height * 0.5, 0.0), end_pos + Vector3(0.0, height * 0.5, 0.0), 0.045, pole_color)
	mb.add_strut(start_pos + Vector3(0.0, 0.12, 0.0), end_pos + Vector3(0.0, 0.12, 0.0), 0.055, pole_color)

	for i: int in range(bay_count + 1):
		var t: float = float(i) / float(bay_count)
		var p: Vector3 = start_pos.lerp(end_pos, t)
		mb.add_cylinder(p + Vector3(0.0, height * 0.5, 0.0), 0.055, 0.055, height, 6, pole_color, 0.62)
		if i < bay_count:
			var p_next: Vector3 = start_pos.lerp(end_pos, float(i + 1) / float(bay_count))
			# X-pattern diamond chain-link braces per bay
			mb.add_strut(p + Vector3(0.0, 0.16, 0.0), p_next + Vector3(0.0, height - 0.08, 0.0), 0.025, wire_color)
			mb.add_strut(p + Vector3(0.0, height - 0.08, 0.0), p_next + Vector3(0.0, 0.16, 0.0), 0.025, wire_color)


static func _add_park_bench(
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	pos: Vector3,
	yaw: float
) -> void:
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	var wood_c: Color = Color("#9b6e45")
	var frame_c: Color = Color("#343a42")
	# Two cast-iron frame leg assemblies
	for lx: float in [-0.72, 0.72]:
		hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.22, 0.0)), Vector3(0.10, 0.44, 0.48), frame_c, 0.62)
		hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.64, -0.22)), Vector3(0.09, 0.48, 0.09), frame_c)
	# 2 Seat slats + 2 Backrest slats
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.11)), Vector3(1.86, 0.07, 0.18), wood_c)
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, -0.10)), Vector3(1.86, 0.07, 0.18), wood_c)
	accent_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.74, -0.22)), Vector3(1.86, 0.14, 0.06), MeshBuilder.accent_masked(0.92))
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.56, -0.22)), Vector3(1.86, 0.12, 0.06), wood_c)


static func _add_park_trash_bin(hero_mb: MeshBuilder, pos: Vector3, yaw: float) -> void:
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	var body_c: Color = Color("#415246")
	var rim_c: Color = Color("#2a3138")
	hero_mb.add_cylinder(pos + Vector3(0.0, 0.42, 0.0), 0.24, 0.27, 0.84, 8, body_c, 0.58)
	hero_mb.add_cylinder(pos + Vector3(0.0, 0.86, 0.0), 0.29, 0.26, 0.10, 8, rim_c)
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.02, 0.0)), Vector3(0.42, 0.24, 0.42), rim_c)


static func _add_wheeled_bin(hero_mb: MeshBuilder, pos: Vector3, yaw: float, body_color: Color) -> void:
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	var dark_c: Color = Color("#24282e")
	# Tapered bin body + hinged lid + rear handle + axle + 2 wheels
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.52, 0.0)), Vector3(0.56, 0.94, 0.62), body_color, 0.62)
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.02, 0.02)), Vector3(0.62, 0.10, 0.68), dark_c)
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.98, -0.36)), Vector3(0.52, 0.07, 0.10), dark_c)
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.14, -0.26)), Vector3(0.66, 0.06, 0.06), Color("#636a72"))
	for wx: float in [-0.34, 0.34]:
		hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(wx, 0.14, -0.26)), Vector3(0.08, 0.26, 0.26), dark_c)


static func _add_folding_chair(hero_mb: MeshBuilder, accent_mb: MeshBuilder, pos: Vector3, yaw: float) -> void:
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	var tube_c: Color = Color("#9aa2aa")
	# Crossed metal frame + seat + angled backrest + armrests
	for lx: float in [-0.26, 0.26]:
		hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.22, 0.18)), Vector3(0.04, 0.44, 0.04), tube_c, 0.68)
		hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.22, -0.18)), Vector3(0.04, 0.44, 0.04), tube_c, 0.68)
		hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(lx, 0.56, 0.0)), Vector3(0.06, 0.05, 0.44), tube_c)
	accent_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.02)), Vector3(0.52, 0.05, 0.42), MeshBuilder.accent_masked(0.92))
	accent_mb.add_box_transformed(xf * Transform3D(Basis.from_euler(Vector3(-0.22, 0.0, 0.0)), Vector3(0.0, 0.72, -0.22)), Vector3(0.52, 0.48, 0.05), MeshBuilder.accent_masked(0.88))


static func _append_fixture_light(
	result: VenueBuildResult,
	pos: Vector3,
	color: Color,
	energy: float,
	light_range: float
) -> void:
	if result.fixture_positions.size() >= VenuePaletteData.MAX_FIXTURE_LIGHTS:
		return
	result.fixture_positions.append(pos)
	result.fixture_colors.append(color)
	result.fixture_energies.append(energy)
	result.fixture_ranges.append(light_range)


static func _append_crowd_seat(result: VenueBuildResult, pos: Vector3, yaw: float) -> void:
	if result.crowd_seat_positions.size() >= MAX_CROWD_SEATS:
		return
	result.crowd_seat_positions.append(pos)
	result.crowd_seat_yaws.append(yaw)
