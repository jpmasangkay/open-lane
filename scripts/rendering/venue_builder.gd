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
const PRO_BASELINE_START_Z: float = -10.9
const BASELINE_LED_BACKING_FRONT_OFFSET: float = 0.28
const BASELINE_LED_GLYPH_CLEARANCE_M: float = 0.042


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
	venue_seed: int = 1996,
	team_label: String = ""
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
	var signage_mb: MeshBuilder = MeshBuilder.new()
	var backdrop_mb: MeshBuilder = MeshBuilder.new()
	var horizon_mb: MeshBuilder = MeshBuilder.new()

	court_mb.begin()
	framing_mb.begin()
	hero_mb.begin()
	accent_mb.begin()
	net_mb.begin()
	signage_mb.begin()
	backdrop_mb.begin()
	horizon_mb.begin()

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
	result.team_ribbon_text = _resolve_team_ribbon_text(preset_id, team_label)
	var team_initials: String = _resolve_team_initials(preset_id, team_label)

	# 1) Court surface, apron, paint, lines, scuff wear, and perimeter AO
	_build_court_zone(court_mb, accent_mb, preset_id, resolved_primary, resolved_accent, rng)

	# 2) Multi-part Hoop Assembly (stanchion, padded base, arm, brackets, backboard, 3.05m rim, chain/nylon net, 12s clock)
	result.rim_top_y = _build_hoop_assembly(hero_mb, accent_mb, net_mb, signage_mb, result, preset_id, resolved_primary, rng)

	# 3) Venue-specific architecture, framing, 5x7 signage, outdoor horizons, multi-part props, lights & crowd seats
	match preset_id:
		VenuePaletteData.PRESET_DRIVEWAY:
			_build_driveway_environment(court_mb, framing_mb, hero_mb, accent_mb, backdrop_mb, horizon_mb, result, palette, rng)
		VenuePaletteData.PRESET_PARK:
			_build_park_environment(framing_mb, hero_mb, accent_mb, backdrop_mb, horizon_mb, result, palette, rng)
		VenuePaletteData.PRESET_SCHOOL_GYM:
			_build_school_gym_environment(framing_mb, hero_mb, accent_mb, signage_mb, result, palette, resolved_primary, resolved_accent, team_initials, rng)
		VenuePaletteData.PRESET_COLLEGE_ARENA:
			_build_college_arena_environment(framing_mb, hero_mb, accent_mb, signage_mb, result, palette, resolved_primary, resolved_accent, team_initials, rng)
		VenuePaletteData.PRESET_PRO_ARENA:
			_build_pro_arena_environment(framing_mb, hero_mb, accent_mb, signage_mb, result, palette, resolved_primary, resolved_accent, team_initials, rng)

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
	result.signage_mesh = signage_mb.commit()
	result.backdrop_mesh = backdrop_mb.commit()
	result.horizon_mesh = horizon_mb.commit()

	var court_tris: int = court_mb.get_triangle_count()
	var framing_tris: int = framing_mb.get_triangle_count()
	var hero_tris: int = hero_mb.get_triangle_count()
	var accent_tris: int = accent_mb.get_triangle_count()
	var net_tris: int = net_mb.get_triangle_count()
	var signage_tris: int = signage_mb.get_triangle_count()
	var backdrop_tris: int = backdrop_mb.get_triangle_count()
	var horizon_tris: int = horizon_mb.get_triangle_count()

	result.signage_triangle_count = signage_tris
	result.backdrop_triangle_count = backdrop_tris
	result.horizon_triangle_count = horizon_tris
	result.base_triangle_count = (
		court_tris + framing_tris + hero_tris + accent_tris + net_tris
		+ signage_tris + backdrop_tris + horizon_tris
	)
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
	if signage_tris > 0:
		draw_calls += 1
	if backdrop_tris > 0:
		draw_calls += 1
	if horizon_tris > 0:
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
	signage_mb: MeshBuilder,
	result: VenueBuildResult,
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
		# Mounted 12s shot-clock unit atop backboard on College & Pro arenas (dark LED face + crisp 5x7 '12')
		if is_glass_arena:
			hero_mb.add_strut(Vector3(0.0, 3.96, BACKBOARD_Z - 0.06), Vector3(0.0, 4.22, BACKBOARD_Z - 0.06), 0.07, steel_color)
			hero_mb.add_box(Vector3(0.0, 4.44, BACKBOARD_Z - 0.04), Vector3(0.76, 0.50, 0.34), Color("#1b1f28"), Vector3.ZERO, 0.85)
			hero_mb.add_box(Vector3(0.0, 4.44, BACKBOARD_Z + 0.135), Vector3(0.62, 0.36, 0.03), Color("#0d1017"))
			result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
				signage_mb,
				"12",
				Transform3D(Basis.IDENTITY, Vector3(0.0, 4.44, BACKBOARD_Z + 0.155)),
				0.26,
				_display_lit_color(Color("#ff5238")),
				true,
				0.012,
				0.50
			)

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
	backdrop_mb: MeshBuilder,
	horizon_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	rng: RandomNumberGenerator
) -> void:
	# Salem Ave Duplex Garage Wall + Pitched Gable Roof with Crisp White Fascia/Eaves (Z = -9.35m)
	var wall_z: float = -9.35
	var siding_color: Color = Color("#b8aa96")
	var trim_color: Color = Color("#f0ebe1")
	var roof_color: Color = Color("#4a413b")

	# Main duplex garage body + baseboard curb with floor-seam AO (solid 3D box so CAM: ORBIT stays clean)
	framing_mb.add_box(Vector3(0.0, 2.35, wall_z - 1.85), Vector3(14.0, 4.70, 3.70), siding_color, Vector3.ZERO, 0.65)
	framing_mb.add_box(Vector3(0.0, 0.16, wall_z + 0.05), Vector3(14.2, 0.32, 0.18), Color("#7f786d"), Vector3.ZERO, 0.55)

	# Pitched Gable Roof (front triangular pediment + dual sloped shingle roof planes + clean white fascia & eaves)
	_add_pitched_gable_roof(framing_mb, hero_mb, wall_z, 14.0, 4.70, 6.65, 3.85, siding_color, roof_color, trim_color)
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

	# Naturally asymmetric props:
	# Right garage corner: wheeled green trash bin + milk crate / spare-ball corner rack
	var bin_pos: Vector3 = Vector3(5.60 + rng.randf_range(-0.15, 0.15), 0.0, -8.35 + rng.randf_range(-0.12, 0.12))
	var bin_yaw: float = rng.randf_range(-0.32, 0.32)
	_add_wheeled_bin(hero_mb, bin_pos, bin_yaw, Color("#2f4f3c"))
	_add_milk_crate_and_ball_rack(hero_mb, accent_mb, Vector3(4.52, 0.0, -8.58), 0.18)

	# Left sideline: Darryl's folding lawn chair
	var chair_pos: Vector3 = Vector3(-8.45, 0.0, -2.1 + rng.randf_range(-0.3, 0.3))
	_add_folding_chair(hero_mb, accent_mb, chair_pos, 1.28 + rng.randf_range(-0.12, 0.12))

	# Clean 2-band warm golden-hour sky backdrop + Dayton neighborhood tree/rooftop horizon ring (<= 2 merged draw calls)
	_build_two_band_sky_backdrop(backdrop_mb, Color("#e4b77a"), Color("#7896ae"), 44.0, 10.2)
	_build_driveway_neighborhood_horizon(horizon_mb, rng)

	# 1 subtle flickering porch fixture light (total lights = 2 dir + 1 fixture = 3 <= 6)
	_append_fixture_light(result, lamp_pos + Vector3(0.0, -0.15, 0.35), palette.key_light_color, 0.55, 13.0)


static func _build_park_environment(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	backdrop_mb: MeshBuilder,
	horizon_mb: MeshBuilder,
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
	_add_chainlink_run(framing_mb, Vector3(-9.95, 0.0, -9.55), Vector3(9.95, 0.0, -9.55), fence_h, 7, pole_c, wire_c)
	_add_chainlink_run(framing_mb, Vector3(-9.95, 0.0, -9.55), Vector3(-9.95, 0.0, 7.6), fence_h, 6, pole_c, wire_c)
	_add_chainlink_run(framing_mb, Vector3(9.95, 0.0, -9.55), Vector3(9.95, 0.0, 7.6), fence_h, 6, pole_c, wire_c)

	# 4 Wooden Multi-Part Park Benches along sidelines (merged into hero/accent zones)
	_add_park_bench(hero_mb, accent_mb, Vector3(-8.85, 0.0, -3.2 + rng.randf_range(-0.2, 0.2)), PI * 0.5 + rng.randf_range(-0.06, 0.06))
	_add_park_bench(hero_mb, accent_mb, Vector3(-8.85, 0.0, 2.2 + rng.randf_range(-0.2, 0.2)), PI * 0.5 + rng.randf_range(-0.06, 0.06))
	_add_park_bench(hero_mb, accent_mb, Vector3(8.85, 0.0, -2.6 + rng.randf_range(-0.2, 0.2)), -PI * 0.5 + rng.randf_range(-0.06, 0.06))
	_add_park_bench(hero_mb, accent_mb, Vector3(8.85, 0.0, 2.4 + rng.randf_range(-0.2, 0.2)), -PI * 0.5 + rng.randf_range(-0.06, 0.06))

	# 2 Multi-part Park Trash Bins
	_add_park_trash_bin(hero_mb, Vector3(-8.75, 0.0, -6.5 + rng.randf_range(-0.2, 0.2)), rng.randf_range(-0.3, 0.3))
	_add_park_trash_bin(hero_mb, Vector3(8.75, 0.0, 4.6 + rng.randf_range(-0.2, 0.2)), rng.randf_range(-0.3, 0.3))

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

	# Clean 2-band summer daylight sky backdrop + Island Park tree clusters & distant Dayton skyline silhouettes
	_build_two_band_sky_backdrop(backdrop_mb, Color("#c8ded2"), Color("#72a6ce"), 44.0, 10.6)
	_build_park_horizon(horizon_mb, rng)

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
	signage_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	team_primary: Color,
	resolved_accent: Color,
	team_initials: String,
	rng: RandomNumberGenerator
) -> void:
	var brick_wall: Color = Color("#9b785f")
	var upper_wall: Color = Color("#c8bea8")
	var beam_color: Color = Color("#544b42")
	var wood_bleacher: Color = Color("#b88a50")
	var riser_wood: Color = Color("#7e5b32")

	# End-wall & Side Walls + Baseboard Trim (textured with crisp cinderblock/brick mortar courses)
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
		framing_mb.add_box(Vector3(base_x + float(side) * 1.45, 0.32, -0.4), Vector3(3.2, 0.64, 15.2), Color("#3b2f24"), Vector3.ZERO, 0.45)
		for t: int in range(tiers):
			var tx: float = base_x + float(side) * (float(t) * 0.68 + 0.34)
			var ty: float = 0.46 + float(t) * 0.44
			framing_mb.add_box(Vector3(tx - float(side) * 0.26, ty - 0.22, -0.4), Vector3(0.12, 0.40, 15.2), riser_wood, Vector3.ZERO, 0.55)
			framing_mb.add_box(Vector3(tx, ty, -0.4), Vector3(0.58, 0.10, 15.2), MeshBuilder.tint_ao(wood_bleacher, 0.90 + float(t) * 0.025))
			for s_idx: int in range(12):
				var sz: float = -7.0 + float(s_idx) * 1.20 + rng.randf_range(-0.14, 0.14)
				_append_crowd_seat(
					result,
					Vector3(tx + rng.randf_range(-0.08, 0.08), ty + 0.05, sz),
					yaw + rng.randf_range(-0.18, 0.18)
				)
		for end_z: float in [-8.0, 7.2]:
			hero_mb.add_strut(Vector3(base_x, 0.95, end_z), Vector3(base_x + float(side) * 3.1, 2.75, end_z), 0.07, Color("#494f59"))

	# 6 Hanging State Championship Banners with crisp 5x7 glyphs ('STATE', years 98/06/07/10/12/19, team initials)
	var banner_years: PackedStringArray = PackedStringArray(["98", "06", "07", "10", "12", "19"])
	var banner_text_c: Color = Color("#181c26") if resolved_accent.get_luminance() > 0.56 else Color("#f8fafc")
	for b_idx: int in range(6):
		var bx: float = -8.6 + float(b_idx) * 3.44
		if absf(bx) < 2.9:
			bx += 1.45 if bx >= 0.0 else -1.45
		var byaw: float = rng.randf_range(-0.025, 0.025)
		var b_basis: Basis = Basis(Vector3.UP, byaw)
		var b_center: Vector3 = Vector3(bx, 6.22, back_z + 0.22)
		hero_mb.add_box(Vector3(bx, 7.58, back_z + 0.24), Vector3(1.62, 0.07, 0.07), Color("#58606b"))
		accent_mb.add_box(b_center, Vector3(1.42, 2.48, 0.06), MeshBuilder.accent_masked(0.95), Vector3(0.0, byaw, 0.0), 0.82)
		# Stamp 5x7 'STATE' + bold year + team initials directly onto banner face
		var b_xf_top: Transform3D = Transform3D(b_basis, b_center + b_basis * Vector3(0.0, 0.72, 0.04))
		var b_xf_yr: Transform3D = Transform3D(b_basis, b_center + b_basis * Vector3(0.0, 0.05, 0.04))
		var b_xf_bot: Transform3D = Transform3D(b_basis, b_center + b_basis * Vector3(0.0, -0.68, 0.04))
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "STATE", b_xf_top, 0.28, banner_text_c, true, 0.015, 1.18)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, banner_years[b_idx], b_xf_yr, 0.62, banner_text_c, true, 0.015, 1.10)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, team_initials, b_xf_bot, 0.25, banner_text_c, true, 0.015, 1.06)

	# Wall-Mounted Multi-Part Gym Scoreboard with crisp 5x7 glyphs (HOME, GUEST, scores, clock, 12 shot clock)
	var sb_pos: Vector3 = Vector3(0.0, 6.22, back_z + 0.26)
	hero_mb.add_box(sb_pos, Vector3(4.90, 2.15, 0.34), Color("#1f242e"), Vector3.ZERO, 0.84)
	accent_mb.add_box(sb_pos + Vector3(0.0, 0.98, 0.18), Vector3(4.74, 0.16, 0.06), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(sb_pos + Vector3(0.0, -0.98, 0.18), Vector3(4.74, 0.16, 0.06), MeshBuilder.accent_masked(1.0))
	# Recessed dark LED display panels (replaced blank solid color rectangles with real 5x7 glyphs!)
	var sb_face_z: float = sb_pos.z + 0.21
	hero_mb.add_box(sb_pos + Vector3(-1.55, -0.18, 0.18), Vector3(1.24, 0.90, 0.05), Color("#0e1118"))
	hero_mb.add_box(sb_pos + Vector3(1.55, -0.18, 0.18), Vector3(1.24, 0.90, 0.05), Color("#0e1118"))
	hero_mb.add_box(sb_pos + Vector3(0.0, 0.28, 0.18), Vector3(1.42, 0.66, 0.05), Color("#0e1118"))
	hero_mb.add_box(sb_pos + Vector3(0.0, -0.44, 0.18), Vector3(0.92, 0.48, 0.05), Color("#0e1118"))

	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		signage_mb, "HOME", Transform3D(Basis.IDENTITY, Vector3(-1.55, sb_pos.y + 0.52, sb_face_z)), 0.26, _display_lit_color(Color("#f1f5f9")), true, 0.016, 1.18
	)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		signage_mb, "72", Transform3D(Basis.IDENTITY, Vector3(-1.55, sb_pos.y - 0.18, sb_face_z)), 0.62, _display_lit_color(Color("#ff5940")), true, 0.016, 1.06
	)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		signage_mb, "GUEST", Transform3D(Basis.IDENTITY, Vector3(1.55, sb_pos.y + 0.52, sb_face_z)), 0.26, _display_lit_color(Color("#f1f5f9")), true, 0.016, 1.24
	)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		signage_mb, "68", Transform3D(Basis.IDENTITY, Vector3(1.55, sb_pos.y - 0.18, sb_face_z)), 0.62, _display_lit_color(Color("#ff5940")), true, 0.016, 1.06
	)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		signage_mb, "4:18", Transform3D(Basis.IDENTITY, Vector3(0.0, sb_pos.y + 0.28, sb_face_z)), 0.46, _display_lit_color(Color("#ffd147")), true, 0.016, 1.28
	)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		signage_mb, "12", Transform3D(Basis.IDENTITY, Vector3(0.0, sb_pos.y - 0.44, sb_face_z)), 0.36, _display_lit_color(Color("#4ade80")), true, 0.016, 0.72
	)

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
	signage_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	team_primary: Color,
	resolved_accent: Color,
	team_initials: String,
	rng: RandomNumberGenerator
) -> void:
	# Brighter, steeper student-section college fieldhouse with exposed steel roof trusses & classic 4-sided box scoreboard
	var concrete_tier: Color = Color("#7a7f8b")
	var dark_riser: Color = Color("#4d515d")
	var truss_steel: Color = Color("#454b57")
	var ribbon_text: String = result.team_ribbon_text

	# Steeper multi-tier college student-section bowl (tighter depth 0.74m, steeper rise 0.62m!)
	_build_bowl_wing(framing_mb, accent_mb, result, -1, 10.0, 6, 3, 18.0, concrete_tier, dark_riser, team_primary, rng, 0.74, 0.62)
	_build_bowl_wing(framing_mb, accent_mb, result, 1, 10.0, 6, 3, 18.0, concrete_tier, dark_riser, team_primary, rng, 0.74, 0.62)
	_build_baseline_bowl(framing_mb, accent_mb, result, -10.2, 6, 17.2, concrete_tier, dark_riser, team_primary, rng, 0.76, 0.60, ribbon_text)

	# Sideline Team Benches & Dark LED-Backing Press/Scorer's Tables with crisp 5x7 team-accent glyphs!
	for side: int in [-1, 1]:
		var bx: float = float(side) * 9.28
		var face_x: float = bx - float(side) * 0.34
		var face_basis: Basis = Basis(Vector3.UP, PI * 0.5 if side < 0 else -PI * 0.5)
		hero_mb.add_box(Vector3(bx, 0.44, 1.4), Vector3(0.64, 0.88, 6.2), Color("#181c24"), Vector3.ZERO, 0.68)
		hero_mb.add_box(Vector3(face_x, 0.46, 1.4), Vector3(0.05, 0.62, 5.9), Color("#0d1017"))
		accent_mb.add_box(Vector3(face_x - float(side) * 0.02, 0.78, 1.4), Vector3(0.04, 0.05, 5.9), MeshBuilder.accent_masked(0.95))
		accent_mb.add_box(Vector3(face_x - float(side) * 0.02, 0.14, 1.4), Vector3(0.04, 0.05, 5.9), MeshBuilder.accent_masked(0.95))
		var table_label: String = ribbon_text if side > 0 else (team_initials + "  SHOT CLOCK 12")
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
			accent_mb,
			table_label,
			Transform3D(face_basis, Vector3(face_x - float(side) * 0.03, 0.46, 1.4)),
			0.34,
			MeshBuilder.accent_masked(1.0),
			true,
			0.015,
			5.40
		)

	# Exposed Overhead Lattice Steel Roof Trusses (clearly visible across upper Broadcast FOV 55!)
	var truss_bot_y: float = 8.95
	var truss_top_y: float = 9.85
	for tz: float in [-11.4, -7.8, -4.2, 0.4]:
		framing_mb.add_box(Vector3(0.0, truss_bot_y, tz), Vector3(26.4, 0.22, 0.22), truss_steel)
		framing_mb.add_box(Vector3(0.0, truss_top_y, tz), Vector3(26.4, 0.24, 0.24), truss_steel)
		for seg: int in range(10):
			var sx0: float = -12.0 + float(seg) * 2.4
			var sx1: float = sx0 + 2.4
			framing_mb.add_strut(Vector3(sx0, truss_bot_y, tz), Vector3(sx1, truss_top_y, tz), 0.11, truss_steel)
			framing_mb.add_strut(Vector3(sx1, truss_bot_y, tz), Vector3(sx0, truss_top_y, tz), 0.11, truss_steel)
	framing_mb.add_box(Vector3(-8.5, truss_top_y, -4.5), Vector3(0.34, 0.34, 16.0), truss_steel)
	framing_mb.add_box(Vector3(8.5, truss_top_y, -4.5), Vector3(0.34, 0.34, 16.0), truss_steel)

	# Classic 4-Sided Hanging College Box Scoreboard with crisp 5x7 glyphs (framed cleanly in Broadcast FOV 55)
	var sb_center: Vector3 = Vector3(0.0, 7.25, -3.40)
	hero_mb.add_box(sb_center, Vector3(3.90, 2.15, 3.90), Color("#1d212b"), Vector3.ZERO, 0.78)
	accent_mb.add_box(sb_center + Vector3(0.0, 1.14, 0.0), Vector3(4.10, 0.20, 4.10), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(sb_center + Vector3(0.0, -1.14, 0.0), Vector3(4.10, 0.20, 4.10), MeshBuilder.accent_masked(1.0))
	# Recessed dark LED screens on all 4 sides + real 5x7 scoreboard text
	hero_mb.add_box(sb_center + Vector3(0.0, 0.0, 1.98), Vector3(3.40, 1.62, 0.08), Color("#0e1118"))
	hero_mb.add_box(sb_center + Vector3(0.0, 0.0, -1.98), Vector3(3.40, 1.62, 0.08), Color("#0e1118"))
	hero_mb.add_box(sb_center + Vector3(1.98, 0.0, 0.0), Vector3(0.08, 1.62, 3.40), Color("#0e1118"))
	hero_mb.add_box(sb_center + Vector3(-1.98, 0.0, 0.0), Vector3(0.08, 1.62, 3.40), Color("#0e1118"))

	var fz: float = sb_center.z + 2.04
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "HOME", Transform3D(Basis.IDENTITY, Vector3(-1.05, sb_center.y + 0.50, fz)), 0.24, _display_lit_color(Color("#f1f5f9")), true, 0.015, 0.98)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "64", Transform3D(Basis.IDENTITY, Vector3(-1.05, sb_center.y - 0.14, fz)), 0.56, _display_lit_color(Color("#ff5b42")), true, 0.015, 0.96)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "GUEST", Transform3D(Basis.IDENTITY, Vector3(1.05, sb_center.y + 0.50, fz)), 0.24, _display_lit_color(Color("#f1f5f9")), true, 0.015, 1.05)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "61", Transform3D(Basis.IDENTITY, Vector3(1.05, sb_center.y - 0.14, fz)), 0.56, _display_lit_color(Color("#ff5b42")), true, 0.015, 0.96)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "6:14", Transform3D(Basis.IDENTITY, Vector3(0.0, sb_center.y + 0.34, fz)), 0.34, _display_lit_color(Color("#ffd147")), true, 0.015, 1.00)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "2H", Transform3D(Basis.IDENTITY, Vector3(0.0, sb_center.y - 0.30, fz)), 0.28, _display_lit_color(Color("#4ade80")), true, 0.015, 0.65)
	# Side scoreboard faces for CAM: ORBIT
	for s_dir: int in [-1, 1]:
		var s_basis: Basis = Basis(Vector3.UP, PI * 0.5 if s_dir > 0 else -PI * 0.5)
		var sx: float = sb_center.x + float(s_dir) * 2.04
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "64 - 61", Transform3D(s_basis, Vector3(sx, sb_center.y + 0.18, sb_center.z)), 0.44, _display_lit_color(Color("#ffd147")), true, 0.015, 2.80)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, ribbon_text, Transform3D(s_basis, Vector3(sx, sb_center.y - 0.44, sb_center.z)), 0.24, _display_lit_color(Color("#f1f5f9")), true, 0.015, 2.90)

	for cx: float in [-1.5, 1.5]:
		for cz: float in [-1.5, 1.5]:
			hero_mb.add_strut(sb_center + Vector3(cx, 1.20, cz), Vector3(cx * 1.35, truss_bot_y, sb_center.z + cz * 1.35), 0.09, truss_steel)

	# 8 College Rafter Banners with 5x7 NCAA year markings (tucked cleanly beneath the exposed trusses)
	var college_years: PackedStringArray = PackedStringArray(["95", "02", "08", "14", "18", "21", "23", "25"])
	var banner_text_c: Color = Color("#181c26") if resolved_accent.get_luminance() > 0.56 else Color("#f8fafc")
	for i: int in range(8):
		var bx: float = -10.5 + float(i) * 3.0
		accent_mb.add_box(Vector3(bx, 7.65, -10.8), Vector3(1.38, 2.25, 0.08), MeshBuilder.accent_masked(0.95), Vector3.ZERO, 0.80)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "NCAA", Transform3D(Basis.IDENTITY, Vector3(bx, 8.22, -10.74)), 0.25, banner_text_c, true, 0.015, 1.12)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, college_years[i], Transform3D(Basis.IDENTITY, Vector3(bx, 7.45, -10.74)), 0.54, banner_text_c, true, 0.015, 1.05)

	# 4 Overhead Arena Fixture Lights (NO flicker)
	var fixture_coords: Array[Vector3] = [
		Vector3(-5.0, 10.1, -4.5),
		Vector3(5.0, 10.1, -4.5),
		Vector3(-5.0, 10.1, 2.8),
		Vector3(5.0, 10.1, 2.8),
	]
	for fp: Vector3 in fixture_coords:
		hero_mb.add_box(fp + Vector3(0.0, 0.28, 0.0), Vector3(0.90, 0.26, 0.90), truss_steel)
		_append_fixture_light(result, fp, palette.key_light_color, 0.52, 22.0)


static func _build_pro_arena_environment(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	signage_mb: MeshBuilder,
	result: VenueBuildResult,
	palette: VenuePaletteData,
	team_primary: Color,
	resolved_accent: Color,
	_team_initials: String,
	rng: RandomNumberGenerator
) -> void:
	# Sleek NBA Broadcast Theater: gleaming hardwood stage + softly dimmed still-readable upper bowl,
	# courtside VIP seats, dark LED scorer's/baseline ribbons with 5x7 team text, elevated center-hung Jumbotron
	var bowl_step: Color = Color("#343742")
	var bowl_riser: Color = Color("#1e2029")
	var steel_rafter: Color = Color("#262933")
	var ribbon_text: String = result.team_ribbon_text

	# Multi-Deck Pro Arena Bowl (Left, Right, and Baseline — 7 lower + LED suite ribbon + 4 upper)
	_build_bowl_wing(framing_mb, accent_mb, result, -1, 10.7, 7, 4, 21.0, bowl_step, bowl_riser, team_primary, rng, 0.86, 0.50)
	_build_bowl_wing(framing_mb, accent_mb, result, 1, 10.7, 7, 4, 21.0, bowl_step, bowl_riser, team_primary, rng, 0.86, 0.50)
	_build_baseline_bowl(framing_mb, accent_mb, result, PRO_BASELINE_START_Z, 6, 20.4, bowl_step, bowl_riser, team_primary, rng, 0.86, 0.52, ribbon_text)

	# Low-profile Courtside VIP Seating Rows along baseline wings (kept strictly below baseline LED ribbon sightline)
	for side_x: int in [-1, 1]:
		for seat_i: int in range(5):
			var cx: float = float(side_x) * (2.35 + float(seat_i) * 0.96)
			var cz: float = -8.70
			hero_mb.add_box(Vector3(cx, 0.20, cz), Vector3(0.68, 0.36, 0.58), Color("#1b1e27"), Vector3.ZERO, 0.65)
			hero_mb.add_box(Vector3(cx, 0.50, cz - 0.24), Vector3(0.66, 0.38, 0.12), team_primary.lerp(Color("#1a1d26"), 0.20), Vector3.ZERO, 0.72)
			hero_mb.add_box(Vector3(cx - 0.34, 0.36, cz), Vector3(0.06, 0.14, 0.48), Color("#464c58"))
			hero_mb.add_box(Vector3(cx + 0.34, 0.36, cz), Vector3(0.06, 0.14, 0.48), Color("#464c58"))

	# Courtside Dark LED Scorer's Table Ribbon (right sideline) with crisp 5x7 team-accent glyphs + monitor hoods
	var table_x: float = 9.55
	var table_face_x: float = table_x - 0.44
	hero_mb.add_box(Vector3(table_x, 0.46, 0.2), Vector3(0.86, 0.92, 9.8), Color("#171a22"), Vector3.ZERO, 0.65)
	hero_mb.add_box(Vector3(table_face_x, 0.48, 0.2), Vector3(0.06, 0.66, 9.4), Color("#0c0f16"))
	accent_mb.add_box(Vector3(table_face_x - 0.02, 0.82, 0.2), Vector3(0.04, 0.06, 9.4), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(Vector3(table_face_x - 0.02, 0.14, 0.2), Vector3(0.04, 0.06, 9.4), MeshBuilder.accent_masked(1.0))
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		accent_mb,
		ribbon_text + "  -  " + ribbon_text,
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(table_face_x - 0.03, 0.48, 0.2)),
		0.40,
		MeshBuilder.accent_masked(1.0),
		true,
		BASELINE_LED_GLYPH_CLEARANCE_M,
		8.80
	)
	for mz: float in [-3.0, -1.0, 1.0, 3.0]:
		hero_mb.add_box(Vector3(table_x - 0.12, 1.04, mz), Vector3(0.24, 0.22, 0.44), Color("#2d323d"))

	# Left Sideline Courtside Bench + Dark LED Dasher Ribbon with 5x7 team-accent glyphs
	var left_x: float = -9.55
	var left_face_x: float = left_x + 0.39
	hero_mb.add_box(Vector3(left_x, 0.42, 0.2), Vector3(0.76, 0.84, 9.0), Color("#171a22"), Vector3.ZERO, 0.65)
	hero_mb.add_box(Vector3(left_face_x, 0.44, 0.2), Vector3(0.06, 0.58, 8.6), Color("#0c0f16"))
	accent_mb.add_box(Vector3(left_face_x + 0.02, 0.74, 0.2), Vector3(0.04, 0.05, 8.6), MeshBuilder.accent_masked(0.95))
	accent_mb.add_box(Vector3(left_face_x + 0.02, 0.14, 0.2), Vector3(0.04, 0.05, 8.6), MeshBuilder.accent_masked(0.95))
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
		accent_mb,
		ribbon_text + "  -  SHOT CLOCK 12",
		Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(left_face_x + 0.03, 0.44, 0.2)),
		0.36,
		MeshBuilder.accent_masked(1.0),
		true,
		BASELINE_LED_GLYPH_CLEARANCE_M,
		8.10
	)

	# Elevated Center-Hung Multi-Face NBA Jumbotron (dark HD screens + crisp 5x7 scoreboard & ticker glyphs)
	var truss_y: float = 12.8
	framing_mb.add_box(Vector3(0.0, truss_y, -3.5), Vector3(32.0, 0.52, 0.52), steel_rafter)
	framing_mb.add_box(Vector3(0.0, truss_y, 2.2), Vector3(32.0, 0.52, 0.52), steel_rafter)
	framing_mb.add_box(Vector3(-10.5, truss_y, -0.65), Vector3(0.52, 0.52, 16.0), steel_rafter)
	framing_mb.add_box(Vector3(10.5, truss_y, -0.65), Vector3(0.52, 0.52, 16.0), steel_rafter)

	var jt_c: Vector3 = Vector3(0.0, 8.25, -3.15)
	hero_mb.add_box(jt_c, Vector3(5.30, 2.75, 5.10), Color("#151820"), Vector3.ZERO, 0.78)
	# Upper & lower glowing accent LED rings
	accent_mb.add_box(jt_c + Vector3(0.0, 1.54, 0.0), Vector3(5.75, 0.30, 5.55), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(jt_c + Vector3(0.0, -1.54, 0.0), Vector3(5.58, 0.28, 5.38), MeshBuilder.accent_masked(1.0))
	hero_mb.add_cylinder(jt_c + Vector3(0.0, -1.90, 0.0), 2.02, 2.22, 0.38, 12, Color("#20242e"))

	# 4 dark beveled HD screen panels stamped with crisp 5x7 broadcast scoreboard glyphs
	hero_mb.add_box(jt_c + Vector3(0.0, 0.0, 2.60), Vector3(4.40, 2.16, 0.12), Color("#0c1018"))
	hero_mb.add_box(jt_c + Vector3(0.0, 0.0, -2.60), Vector3(4.40, 2.16, 0.12), Color("#0c1018"))
	hero_mb.add_box(jt_c + Vector3(2.60, 0.0, 0.0), Vector3(0.12, 2.16, 4.40), Color("#0c1018"))
	hero_mb.add_box(jt_c + Vector3(-2.60, 0.0, 0.0), Vector3(0.12, 2.16, 4.40), Color("#0c1018"))

	var jfz: float = jt_c.z + 2.68
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "HOME", Transform3D(Basis.IDENTITY, Vector3(-1.35, jt_c.y + 0.66, jfz)), 0.26, _display_lit_color(Color("#e2e8f0")), true, 0.016, 1.15)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "98", Transform3D(Basis.IDENTITY, Vector3(-1.35, jt_c.y + 0.06, jfz)), 0.66, _display_lit_color(Color("#38bdf8")), true, 0.016, 1.15)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "AWAY", Transform3D(Basis.IDENTITY, Vector3(1.35, jt_c.y + 0.66, jfz)), 0.26, _display_lit_color(Color("#e2e8f0")), true, 0.016, 1.15)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "95", Transform3D(Basis.IDENTITY, Vector3(1.35, jt_c.y + 0.06, jfz)), 0.66, _display_lit_color(Color("#ff5b42")), true, 0.016, 1.15)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "1:42", Transform3D(Basis.IDENTITY, Vector3(0.0, jt_c.y + 0.44, jfz)), 0.38, _display_lit_color(Color("#ffd147")), true, 0.016, 1.18)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "Q4", Transform3D(Basis.IDENTITY, Vector3(0.0, jt_c.y - 0.14, jfz)), 0.32, _display_lit_color(Color("#4ade80")), true, 0.016, 0.72)
	result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, ribbon_text, Transform3D(Basis.IDENTITY, Vector3(0.0, jt_c.y - 0.72, jfz)), 0.26, _display_lit_color(Color("#f8fafc")), true, 0.016, 3.85)
	for s_dir: int in [-1, 1]:
		var s_basis: Basis = Basis(Vector3.UP, PI * 0.5 if s_dir > 0 else -PI * 0.5)
		var sx: float = jt_c.x + float(s_dir) * 2.68
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, "98 - 95", Transform3D(s_basis, Vector3(sx, jt_c.y + 0.22, jt_c.z)), 0.52, _display_lit_color(Color("#ffd147")), true, 0.016, 3.60)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, ribbon_text, Transform3D(s_basis, Vector3(sx, jt_c.y - 0.54, jt_c.z)), 0.26, _display_lit_color(Color("#f8fafc")), true, 0.016, 3.80)

	for sx: float in [-2.55, 2.55]:
		for sz: float in [-2.45, 2.45]:
			hero_mb.add_box(jt_c + Vector3(sx, 0.0, sz), Vector3(0.58, 2.50, 0.58), team_primary)
			hero_mb.add_strut(jt_c + Vector3(sx * 0.78, 1.65, sz * 0.78), Vector3(sx * 1.15, truss_y, jt_c.z + sz * 1.15), 0.11, steel_rafter)

	# 12 Hanging NBA Championship Rafter Banners with 5x7 years
	var pro_years: PackedStringArray = PackedStringArray(["76", "82", "89", "94", "01", "05", "09", "13", "16", "19", "22", "24"])
	var banner_text_c: Color = Color("#181c26") if resolved_accent.get_luminance() > 0.56 else Color("#f8fafc")
	for i: int in range(12):
		var bx: float = -13.2 + float(i) * 2.4
		accent_mb.add_box(Vector3(bx, 10.7, -12.6), Vector3(1.38, 2.55, 0.08), MeshBuilder.accent_masked(0.95), Vector3.ZERO, 0.78)
		result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(signage_mb, pro_years[i], Transform3D(Basis.IDENTITY, Vector3(bx, 10.65, -12.52)), 0.56, banner_text_c, true, 0.015, 1.05)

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
	rng: RandomNumberGenerator,
	tier_depth: float = 0.85,
	tier_rise: float = 0.52
) -> void:
	var yaw: float = PI * 0.5 if side < 0 else -PI * 0.5
	var center_z: float = -0.5

	# Lower apron dasher wall + contact AO at court floor
	framing_mb.add_box(Vector3(float(side) * start_x, 0.55, center_z), Vector3(0.45, 1.10, span_length), team_primary, Vector3.ZERO, 0.52)

	var max_lower_y: float = 0.0
	var max_lower_x: float = start_x
	for t: int in range(lower_tiers):
		var tx: float = float(side) * (start_x + 0.55 + float(t) * tier_depth)
		var ty: float = 0.92 + float(t) * tier_rise
		max_lower_y = ty
		max_lower_x = absf(tx)
		framing_mb.add_box(Vector3(tx - float(side) * (tier_depth * 0.42), ty - tier_rise * 0.5, center_z), Vector3(0.16, tier_rise, span_length), riser_color, Vector3.ZERO, 0.55)
		framing_mb.add_box(Vector3(tx, ty, center_z), Vector3(tier_depth, 0.14, span_length), MeshBuilder.tint_ao(step_color, 0.88 + float(t) * 0.02))

		var seats_in_row: int = 12 if lower_tiers <= 6 else 14
		var z_start: float = center_z - span_length * 0.46
		var z_step: float = (span_length * 0.92) / float(maxi(1, seats_in_row - 1))
		for s: int in range(seats_in_row):
			if result.crowd_seat_positions.size() >= MAX_CROWD_SEATS:
				break
			var sz: float = z_start + float(s) * z_step + rng.randf_range(-0.14, 0.14)
			_append_crowd_seat(result, Vector3(tx + rng.randf_range(-0.10, 0.10), ty + 0.07, sz), yaw + rng.randf_range(-0.20, 0.20))

	# Concourse Suite Fascia Ribbon (dark LED backing + team accent glow strip)
	var fascia_x: float = float(side) * (max_lower_x + 0.65)
	var fascia_y: float = max_lower_y + 1.15
	framing_mb.add_box(Vector3(fascia_x, fascia_y, center_z), Vector3(0.45, 1.35, span_length + 0.8), Color("#10131b"), Vector3.ZERO, 0.62)
	accent_mb.add_box(Vector3(fascia_x - float(side) * 0.25, fascia_y, center_z), Vector3(0.08, 0.52, span_length + 0.4), MeshBuilder.accent_masked(1.0))

	# Upper Deck Tiers
	for u: int in range(upper_tiers):
		var ux: float = float(side) * (max_lower_x + 1.25 + float(u) * (tier_depth + 0.04))
		var uy: float = fascia_y + 0.85 + float(u) * (tier_rise + 0.10)
		framing_mb.add_box(Vector3(ux - float(side) * 0.40, uy - 0.30, center_z), Vector3(0.18, tier_rise + 0.10, span_length + 1.0), riser_color, Vector3.ZERO, 0.55)
		framing_mb.add_box(Vector3(ux, uy, center_z), Vector3(tier_depth + 0.04, 0.15, span_length + 1.0), MeshBuilder.tint_ao(step_color, 0.82))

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
	rng: RandomNumberGenerator,
	tier_depth: float = 0.85,
	tier_rise: float = 0.54,
	ribbon_text: String = ""
) -> void:
	# Baseline dasher wall + dark LED-backing panel with crisp 5x7 team-accent LED ribbon text!
	# Dark backing front sits at start_z + BASELINE_LED_BACKING_FRONT_OFFSET (0.28m); glyphs sit +0.042m proud to eliminate Z-fighting.
	var backing_front_z: float = start_z + BASELINE_LED_BACKING_FRONT_OFFSET
	framing_mb.add_box(Vector3(0.0, 0.64, start_z), Vector3(width, 1.28, 0.48), team_primary, Vector3.ZERO, 0.52)
	framing_mb.add_box(Vector3(0.0, 0.76, backing_front_z - 0.03), Vector3(width - 0.6, 0.76, 0.06), Color("#0d1017"))
	accent_mb.add_box(Vector3(0.0, 1.15, backing_front_z - 0.01), Vector3(width - 0.6, 0.06, 0.05), MeshBuilder.accent_masked(1.0))
	accent_mb.add_box(Vector3(0.0, 0.37, backing_front_z - 0.01), Vector3(width - 0.6, 0.06, 0.05), MeshBuilder.accent_masked(1.0))
	if not ribbon_text.is_empty():
		# Stamp twin crisp 5x7 team banners flanking the hoop stanchion on the baseline LED wall
		for side_s: float in [-1.0, 1.0]:
			result.signage_glyph_quad_count += GlyphMeshBuilder.append_text_to_builder(
				accent_mb,
				ribbon_text,
				Transform3D(Basis.IDENTITY, Vector3(side_s * (width * 0.27), 0.76, backing_front_z)),
				0.50,
				MeshBuilder.accent_masked(1.0),
				true,
				BASELINE_LED_GLYPH_CLEARANCE_M,
				width * 0.41
			)

	for t: int in range(tiers):
		var tz: float = start_z - 0.55 - float(t) * tier_depth
		var ty: float = 0.98 + float(t) * tier_rise
		framing_mb.add_box(Vector3(0.0, ty - tier_rise * 0.5, tz + tier_depth * 0.42), Vector3(width, tier_rise, 0.16), riser_color, Vector3.ZERO, 0.55)
		framing_mb.add_box(Vector3(0.0, ty, tz), Vector3(width, 0.14, tier_depth), MeshBuilder.tint_ao(step_color, 0.88 + float(t) * 0.02))

		var seats_in_row: int = 12 if tiers <= 5 else 14
		var x_start: float = -width * 0.44
		var x_step: float = (width * 0.88) / float(maxi(1, seats_in_row - 1))
		for s: int in range(seats_in_row):
			if result.crowd_seat_positions.size() >= MAX_CROWD_SEATS:
				break
			var sx: float = x_start + float(s) * x_step + rng.randf_range(-0.16, 0.16)
			_append_crowd_seat(result, Vector3(sx, ty + 0.07, tz + rng.randf_range(-0.10, 0.10)), rng.randf_range(-0.22, 0.22))

	# Upper arena back backdrop wall
	var back_wall_z: float = start_z - 0.7 - float(tiers) * (tier_depth + 0.03)
	framing_mb.add_box(Vector3(0.0, 6.4, back_wall_z), Vector3(width + 8.0, 12.8, 0.65), riser_color, Vector3.ZERO, 0.60)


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


static func _sanitize_signage_text(raw: String) -> String:
	var up: String = raw.strip_edges().to_upper()
	var out: String = ""
	var prev_space: bool = false
	for i: int in range(up.length()):
		var ch: String = up.substr(i, 1)
		if GlyphMeshBuilder.has_glyph(ch):
			if ch == " ":
				if not prev_space and not out.is_empty():
					out += ch
					prev_space = true
			else:
				out += ch
				prev_space = false
		elif not prev_space and not out.is_empty():
			out += " "
			prev_space = true
	return out.strip_edges()


static func _resolve_team_ribbon_text(preset_id: StringName, team_label: String) -> String:
	var cleaned: String = _sanitize_signage_text(team_label)
	if cleaned.is_empty() or cleaned == "VENUE DEFAULT":
		match preset_id:
			VenuePaletteData.PRESET_SCHOOL_GYM:
				return "DUNBAR HS"
			VenuePaletteData.PRESET_COLLEGE_ARENA:
				return "OPEN LANE NCAA"
			VenuePaletteData.PRESET_PRO_ARENA:
				return "OPEN LANE PRO"
			_:
				return "OPEN LANE"
	return cleaned


static func _resolve_team_initials(preset_id: StringName, team_label: String) -> String:
	var cleaned: String = _sanitize_signage_text(team_label)
	if cleaned.is_empty() or cleaned == "VENUE DEFAULT":
		match preset_id:
			VenuePaletteData.PRESET_SCHOOL_GYM:
				return "DHS"
			VenuePaletteData.PRESET_COLLEGE_ARENA:
				return "NCAA"
			VenuePaletteData.PRESET_PRO_ARENA:
				return "PRO"
			_:
				return "OL"
	if cleaned.contains("DUNBAR"):
		return "DHS"
	if cleaned.contains("VINCENT"):
		return "STVM"
	if cleaned.contains("DAYTON"):
		return "UD"
	if cleaned.contains("UCLA"):
		return "UCLA"
	if cleaned.contains("CAVALIERS") or cleaned.contains("CLEVELAND"):
		return "CLE"
	if cleaned.contains("CELTICS") or cleaned.contains("BOSTON"):
		return "BOS"
	if cleaned.contains("LAKERS") or cleaned.contains("ANGELES"):
		return "LAL"
	return cleaned.substr(0, mini(4, cleaned.length()))


static func _add_pitched_gable_roof(
	framing_mb: MeshBuilder,
	hero_mb: MeshBuilder,
	wall_z: float,
	width: float,
	eave_y: float,
	peak_y: float,
	depth: float,
	siding_color: Color,
	roof_color: Color,
	trim_color: Color
) -> void:
	var half_w: float = width * 0.5
	var rise: float = peak_y - eave_y
	var front_z: float = wall_z
	var back_z: float = wall_z - depth
	var roof_overhang_z: float = 0.62
	var roof_overhang_x: float = 0.55

	# Front & back triangular gable pediment walls (+Z front, -Z back)
	var p_fl: Vector3 = Vector3(-half_w, eave_y, front_z)
	var p_fr: Vector3 = Vector3(half_w, eave_y, front_z)
	var p_fp: Vector3 = Vector3(0.0, peak_y, front_z)
	var p_bl: Vector3 = Vector3(-half_w, eave_y, back_z)
	var p_br: Vector3 = Vector3(half_w, eave_y, back_z)
	var p_bp: Vector3 = Vector3(0.0, peak_y, back_z)
	var gable_top_c: Color = siding_color.lerp(Color.WHITE, 0.04)
	var gable_bot_c: Color = MeshBuilder.tint_ao(siding_color, 0.88)
	framing_mb.add_triangle(p_fl, p_fp, p_fr, gable_bot_c, gable_top_c, gable_bot_c, Vector3.BACK, Vector3.BACK, Vector3.BACK)
	framing_mb.add_triangle(p_br, p_bp, p_bl, gable_bot_c, gable_top_c, gable_bot_c, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD)

	# Horizontal clean white eave trim across front garage wall
	framing_mb.add_box(Vector3(0.0, eave_y - 0.04, front_z + 0.09), Vector3(width + 0.36, 0.16, 0.14), trim_color)

	# Dual pitched roof slopes (left & right rafters) + angled white front rake fascia boards
	var span_x: float = half_w + roof_overhang_x
	var slope_len: float = sqrt(span_x * span_x + rise * rise)
	var slope_angle: float = atan2(rise, span_x)
	var roof_len_z: float = depth + roof_overhang_z + 0.35
	var roof_mid_z: float = (front_z + roof_overhang_z + back_z - 0.35) * 0.5
	var mid_y: float = (eave_y + peak_y) * 0.5 + 0.12

	for side: int in [-1, 1]:
		var s: float = float(side)
		var tilt_z: float = -s * slope_angle
		var cx: float = s * (span_x * 0.5)
		framing_mb.add_box(Vector3(cx, mid_y, roof_mid_z), Vector3(slope_len + 0.12, 0.22, roof_len_z), roof_color, Vector3(0.0, 0.0, tilt_z), 0.78)
		# Crisp white front rake fascia framing the gable triangle cleanly
		framing_mb.add_box(Vector3(cx, mid_y - 0.06, front_z + roof_overhang_z + 0.02), Vector3(slope_len + 0.16, 0.16, 0.12), trim_color, Vector3(0.0, 0.0, tilt_z))
		# Clean white side eave fascia rail
		framing_mb.add_box(Vector3(s * (span_x + 0.02), eave_y - 0.06, roof_mid_z), Vector3(0.10, 0.16, roof_len_z), trim_color)

	# Ridge cap trim + subtle Dayton gable attic vent grille
	framing_mb.add_box(Vector3(0.0, peak_y + 0.22, roof_mid_z), Vector3(0.28, 0.12, roof_len_z + 0.04), roof_color.lerp(Color.BLACK, 0.12))
	hero_mb.add_box(Vector3(0.0, eave_y + rise * 0.44, front_z + 0.05), Vector3(0.76, 0.52, 0.08), trim_color)
	hero_mb.add_box(Vector3(0.0, eave_y + rise * 0.44, front_z + 0.095), Vector3(0.58, 0.36, 0.04), Color("#464d56"))


static func _add_milk_crate_and_ball_rack(
	hero_mb: MeshBuilder,
	accent_mb: MeshBuilder,
	pos: Vector3,
	yaw: float
) -> void:
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	var crate_c: Color = Color("#28466e")
	var rim_c: Color = Color("#34598a")
	# Sturdy plastic milk crate tucked near garage corner
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.17, 0.0)), Vector3(0.42, 0.34, 0.42), crate_c, 0.68)
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.33, 0.0)), Vector3(0.46, 0.05, 0.46), rim_c)
	# Spare basketball resting neatly atop milk crate
	hero_mb.add_cylinder(xf * Vector3(0.0, 0.44, 0.0), 0.11, 0.11, 0.21, 8, Color("#e86a17"), 0.85)
	# Compact side water-bottle caddy beside crate
	hero_mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(-0.36, 0.11, 0.06)), Vector3(0.22, 0.22, 0.22), Color("#363d47"), 0.72)
	accent_mb.add_cylinder(xf * Vector3(-0.36, 0.26, 0.06), 0.045, 0.045, 0.18, 6, MeshBuilder.accent_masked(0.95))


static func _build_two_band_sky_backdrop(
	backdrop_mb: MeshBuilder,
	horizon_color: Color,
	upper_sky_color: Color,
	radius: float,
	split_y: float
) -> void:
	# Clean 360-deg 16-segment 2-band unshaded sky cylinder + zenith cap (1 draw call, zero seams on CAM: ORBIT)
	var segs: int = 16
	var bot_y: float = -4.0
	var top_y: float = 42.0
	var zenith: Vector3 = Vector3(0.0, top_y, 0.0)

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float((i + 1) % segs) / float(segs)
		var x0: float = cos(a0) * radius
		var z0: float = sin(a0) * radius
		var x1: float = cos(a1) * radius
		var z1: float = sin(a1) * radius
		var n0: Vector3 = Vector3(-cos(a0), 0.0, -sin(a0))
		var n1: Vector3 = Vector3(-cos(a1), 0.0, -sin(a1))

		# Lower horizon band (inward-facing CW winding)
		backdrop_mb.add_quad(
			Vector3(x0, bot_y, z0),
			Vector3(x0, split_y, z0),
			Vector3(x1, split_y, z1),
			Vector3(x1, bot_y, z1),
			horizon_color, horizon_color, horizon_color, horizon_color,
			n0, n0, n1, n1
		)
		# Upper sky band (clean crisp horizon-to-sky color split)
		backdrop_mb.add_quad(
			Vector3(x0, split_y, z0),
			Vector3(x0, top_y, z0),
			Vector3(x1, top_y, z1),
			Vector3(x1, split_y, z1),
			upper_sky_color, upper_sky_color, upper_sky_color, upper_sky_color,
			n0, n0, n1, n1
		)
		# Zenith cap (facing -Y inward)
		backdrop_mb.add_triangle(
			zenith,
			Vector3(x1, top_y, z1),
			Vector3(x0, top_y, z0),
			upper_sky_color, upper_sky_color, upper_sky_color,
			Vector3.DOWN, Vector3.DOWN, Vector3.DOWN
		)


static func _build_driveway_neighborhood_horizon(
	horizon_mb: MeshBuilder,
	rng: RandomNumberGenerator
) -> void:
	# Ground yard lawn skirt surrounding Salem Ave driveway (eliminates empty lower void behind fences)
	horizon_mb.add_box(Vector3(0.0, -0.14, -2.0), Vector3(84.0, 0.14, 84.0), Color("#6c7a56"))

	# Neighboring West Dayton pitched-roof duplex house silhouettes behind fences & garage
	var house_specs: Array[Array] = [
		[Vector3(-17.5, 0.0, -14.5), Vector3(8.5, 4.8, 7.0), 0.12, Color("#968574"), Color("#544942")],
		[Vector3(18.0, 0.0, -14.0), Vector3(8.8, 5.0, 7.2), -0.14, Color("#8a7d6f"), Color("#4d453f")],
		[Vector3(-19.5, 0.0, -2.5), Vector3(7.6, 4.5, 8.2), 0.04, Color("#9f8e7c"), Color("#574c44")],
		[Vector3(19.5, 0.0, -1.5), Vector3(7.8, 4.6, 8.0), -0.06, Color("#8e7f70"), Color("#4c433d")],
		[Vector3(-9.5, 0.0, -21.5), Vector3(9.4, 5.2, 6.8), 0.06, Color("#8c7f73"), Color("#4f4640")],
		[Vector3(10.2, 0.0, -22.0), Vector3(9.0, 5.0, 6.8), -0.08, Color("#988878"), Color("#564c45")],
	]
	for hs: Array in house_specs:
		_add_horizon_house(
			horizon_mb,
			hs[0] as Vector3,
			hs[1] as Vector3,
			float(hs[2]),
			hs[3] as Color,
			hs[4] as Color
		)

	# Low-poly Dayton neighborhood tree canopy ring (warm golden-hour sage/olive/forest greens)
	var tree_greens: PackedColorArray = PackedColorArray([
		Color("#546d45"),
		Color("#617a4d"),
		Color("#465d3c"),
		Color("#6d804f"),
	])
	var tree_spots: Array[Vector3] = [
		Vector3(-13.8, 0.0, -11.5),
		Vector3(-12.2, 0.0, -5.8),
		Vector3(-13.5, 0.0, 2.5),
		Vector3(-14.0, 0.0, 8.8),
		Vector3(13.6, 0.0, -11.8),
		Vector3(12.4, 0.0, -5.2),
		Vector3(13.4, 0.0, 2.8),
		Vector3(14.2, 0.0, 9.0),
		Vector3(-5.8, 0.0, -16.8),
		Vector3(0.4, 0.0, -18.2),
		Vector3(6.2, 0.0, -16.5),
		Vector3(-15.5, 0.0, -19.0),
		Vector3(15.5, 0.0, -19.2),
		Vector3(-4.5, 0.0, 17.5),
		Vector3(5.2, 0.0, 17.8),
	]
	for t_i: int in range(tree_spots.size()):
		var t_pos: Vector3 = tree_spots[t_i]
		var t_h: float = rng.randf_range(5.6, 8.8)
		var t_r: float = rng.randf_range(1.9, 2.9)
		var leaf_c: Color = tree_greens[t_i % tree_greens.size()]
		_add_horizon_tree(horizon_mb, t_pos, t_h, t_r, leaf_c, rng)


static func _build_park_horizon(
	horizon_mb: MeshBuilder,
	rng: RandomNumberGenerator
) -> void:
	# Extended Island Park lawn skirt outside perimeter pad
	horizon_mb.add_box(Vector3(0.0, -0.14, -2.0), Vector3(84.0, 0.14, 84.0), Color("#657c54"))

	# Lush low-poly Island Park tree clusters ringing behind the chain-link fence
	var park_greens: PackedColorArray = PackedColorArray([
		Color("#4a7544"),
		Color("#5b8851"),
		Color("#3e643a"),
		Color("#689458"),
	])
	var park_trees: Array[Vector3] = [
		Vector3(-13.8, 0.0, -11.6),
		Vector3(-16.2, 0.0, -7.2),
		Vector3(-13.4, 0.0, -2.0),
		Vector3(-14.6, 0.0, 4.4),
		Vector3(13.6, 0.0, -11.4),
		Vector3(16.0, 0.0, -6.4),
		Vector3(13.5, 0.0, -0.8),
		Vector3(14.8, 0.0, 5.2),
		Vector3(-8.8, 0.0, -13.8),
		Vector3(-3.8, 0.0, -15.4),
		Vector3(2.8, 0.0, -14.8),
		Vector3(8.6, 0.0, -13.6),
		Vector3(-12.5, 0.0, -18.5),
		Vector3(12.8, 0.0, -18.2),
		Vector3(-6.0, 0.0, 18.0),
		Vector3(6.4, 0.0, 18.2),
	]
	for i: int in range(park_trees.size()):
		var p: Vector3 = park_trees[i]
		var th: float = rng.randf_range(5.4, 9.2)
		var tr: float = rng.randf_range(2.1, 3.2)
		_add_horizon_tree(horizon_mb, p, th, tr, park_greens[i % park_greens.size()], rng)

	# Distant flat-shaded Dayton neighborhood silhouettes beyond the park treeline
	var distant_houses: Array[Array] = [
		[Vector3(-18.0, 0.0, -24.5), Vector3(9.5, 5.6, 7.0), 0.08, Color("#7d8e8a"), Color("#5c6b6b")],
		[Vector3(-6.5, 0.0, -27.5), Vector3(11.0, 6.4, 7.5), -0.05, Color("#768887"), Color("#566668")],
		[Vector3(6.8, 0.0, -27.0), Vector3(10.2, 6.0, 7.2), 0.04, Color("#82928d"), Color("#5d6d6d")],
		[Vector3(19.0, 0.0, -24.0), Vector3(9.2, 5.4, 7.0), -0.10, Color("#798a88"), Color("#576667")],
	]
	for dh: Array in distant_houses:
		_add_horizon_house(horizon_mb, dh[0] as Vector3, dh[1] as Vector3, float(dh[2]), dh[3] as Color, dh[4] as Color)


static func _add_horizon_house(
	mb: MeshBuilder,
	pos: Vector3,
	size: Vector3,
	yaw: float,
	wall_color: Color,
	roof_color: Color
) -> void:
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, yaw), pos)
	# Clean flat-shaded house mass + pitched roof prism (low-poly silhouette)
	mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), size, wall_color, 0.72)
	var roof_rise: float = size.y * 0.36
	var half_w: float = size.x * 0.54
	var slope_len: float = sqrt(half_w * half_w + roof_rise * roof_rise)
	var slope_ang: float = atan2(roof_rise, half_w)
	for side: int in [-1, 1]:
		var s: float = float(side)
		var r_xf: Transform3D = xf * Transform3D(Basis(Vector3.BACK, -s * slope_ang), Vector3(s * half_w * 0.5, size.y + roof_rise * 0.5, 0.0))
		mb.add_box_transformed(r_xf, Vector3(slope_len + 0.1, 0.24, size.z * 1.06), roof_color, 0.80)
	# Subtle chimney silhouette
	mb.add_box_transformed(xf * Transform3D(Basis.IDENTITY, Vector3(size.x * 0.24, size.y + roof_rise * 0.85, 0.0)), Vector3(0.65, 1.35, 0.65), wall_color.lerp(Color("#4c3f39"), 0.45), 0.75)


static func _add_horizon_tree(
	mb: MeshBuilder,
	pos: Vector3,
	height: float,
	canopy_radius: float,
	leaf_color: Color,
	rng: RandomNumberGenerator
) -> void:
	var trunk_h: float = height * 0.42
	mb.add_cylinder(pos + Vector3(0.0, trunk_h * 0.5, 0.0), canopy_radius * 0.14, canopy_radius * 0.10, trunk_h, 5, Color("#5a4738"), 0.65)
	# 2 layered faceted hexagonal canopy crowns (clean low-poly silhouette, tiny triangle count!)
	var lower_y: float = trunk_h + canopy_radius * 0.55
	var upper_y: float = lower_y + canopy_radius * 0.72
	var c1: Color = MeshBuilder.tint_ao(leaf_color, 0.92)
	var c2: Color = leaf_color.lerp(Color.WHITE, 0.06)
	mb.add_cylinder(pos + Vector3(0.0, lower_y, 0.0), canopy_radius * 1.05, canopy_radius * 0.82, canopy_radius * 1.15, 6, c1, 0.76)
	mb.add_cylinder(pos + Vector3(rng.randf_range(-0.35, 0.35), upper_y, rng.randf_range(-0.35, 0.35)), canopy_radius * 0.76, canopy_radius * 0.32, canopy_radius * 0.95, 6, c2, 0.84)
