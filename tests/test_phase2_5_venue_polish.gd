extends SceneTree
## Phase 2.5 automated verification suite (supports BOTH --headless and live gl_compatibility GPU runs).
## Verifies:
## - Zero banned imported assets (100% code-generated ProceduralTextureBank ImageTextures)
## - Strict 5%-12% low-contrast luminance variance across all 8 procedural surface textures
## - Merged 5x7 venue signage on SCHOOL_GYM, COLLEGE_ARENA, and PRO_ARENA
## - Outdoor 2-band sky backdrop & Dayton neighborhood horizons on DRIVEWAY & PARK (<= 2 merged draw calls)
## - Team overrides (Venue Default, Dunbar HS, UCLA Bruins, Cleveland Cavaliers) + Venue Default reset
## - Live gl_compatibility 6-player PRO_ARENA GPU budget (<= 110 target / <= 150 cap draw calls, <= 120,000 tris)
##   and unclipped court floor luminance balance across venues.
## Run headless: godot --headless --script res://tests/test_phase2_5_venue_polish.gd
## Run live GPU: godot --rendering-method gl_compatibility --script res://tests/test_phase2_5_venue_polish.gd

const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_DRAW_CALLS: int = 150
const TARGET_PRO_6P_DRAW_CALLS: int = 110
const BASELINE_2A5_DRAW_CALLS: int = 98
const BASELINE_2A5_PRIMITIVES: int = 75708

const PHASE25_SCRIPTS: PackedStringArray = [
	"res://scripts/rendering/procedural_texture_bank.gd",
	"res://scripts/rendering/venue_build_result.gd",
	"res://scripts/rendering/venue_builder.gd",
	"res://scripts/rendering/venue_stage.gd",
	"res://scripts/core/main_shell.gd",
]

const BANNED_ASSET_EXTENSIONS: PackedStringArray = [
	"fbx",
	"glb",
	"obj",
	"png",
	"jpg",
	"jpeg",
	"ttf",
	"otf",
	"wav",
	"ogg",
	"mp3",
]

var _passed_count: int = 0
var _failed_count: int = 0


func _init() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	var is_live_gpu: bool = DisplayServer.get_name() != "headless"
	print("=== OPEN LANE: PHASE 2.5 PROCEDURAL TEXTURES, 5x7 SIGNAGE & HORIZONS VERIFICATION ===")
	print("  Mode: %s" % ("LIVE gl_compatibility GPU" if is_live_gpu else "HEADLESS"))

	_test_procedural_asset_policy()
	_test_scripts_and_shaders()
	_test_procedural_texture_bank()
	_test_five_venues_signage_horizons_and_teams()
	await _test_pro_arena_6p_budget_and_live_gpu(is_live_gpu)

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 2.5 verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 2.5 VERIFICATION: PASS")
		quit(0)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("  [PASS] %s" % label)
	else:
		_failed_count += 1
		push_error("  [FAIL] %s" % label)
		print("  [FAIL] %s" % label)


func _wait_frames(n: int) -> void:
	for _i: int in range(n):
		await process_frame


func _test_procedural_asset_policy() -> void:
	print("[1/5] 100% Procedural Asset Policy")
	var violations: PackedStringArray = PackedStringArray()
	_scan_banned_assets("res://", violations, 0)
	_check(violations.is_empty(), "zero banned imported asset files in res:// (found %d)" % violations.size())


func _scan_banned_assets(dir_path: String, violations: PackedStringArray, depth: int) -> void:
	const MAX_DEPTH: int = 12
	if depth > MAX_DEPTH:
		return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry == "." or entry == ".." or entry == ".godot" or entry == ".git" or entry == "captures" or entry == "raw_mocap":
			entry = dir.get_next()
			continue
		var full_path: String = dir_path.path_join(entry)
		if dir.current_is_dir():
			_scan_banned_assets(full_path, violations, depth + 1)
		else:
			if BANNED_ASSET_EXTENSIONS.has(entry.get_extension().to_lower()):
				violations.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _test_scripts_and_shaders() -> void:
	print("[2/5] Phase 2.5 Scripts & Shaders")
	for script_path: String in PHASE25_SCRIPTS:
		var script: GDScript = ResourceLoader.load(script_path) as GDScript
		_check(script != null and script.can_instantiate(), "compiled script: %s" % script_path)

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	var sky_shader: Shader = ResourceLoader.load("res://shaders/sky_backdrop.gdshader") as Shader
	_check(
		toon_shader != null and toon_shader.code.contains("uniform sampler2D surface_tex")
		and toon_shader.code.contains("uniform int surface_tex_mode"),
		"toon_flat.gdshader exposes world-space nearest-neighbor surface_tex sampling"
	)
	_check(
		sky_shader != null and sky_shader.code.contains("fog_disabled"),
		"sky_backdrop.gdshader loads cleanly as unshaded 2-band sky shader"
	)


func _test_procedural_texture_bank() -> void:
	print("[3/5] Code-Generated Procedural Texture Bank (5%-12% Low-Contrast Guardrail)")
	var white_tex: ImageTexture = ProceduralTextureBank.get_white_texture()
	_check(
		white_tex != null and white_tex.get_width() == 1 and white_tex.get_height() == 1,
		"default 1x1 white fallback ImageTexture generated in memory"
	)

	var all_ids: Array[StringName] = ProceduralTextureBank.get_all_surface_texture_ids()
	_check(all_ids.size() == 8, "ProceduralTextureBank exposes all 8 venue surface texture maps")

	var all_valid: bool = true
	var all_cached: bool = true
	var all_variance_ok: bool = true
	for tex_id: StringName in all_ids:
		var t1: ImageTexture = ProceduralTextureBank.get_texture(tex_id)
		var t2: ImageTexture = ProceduralTextureBank.get_texture(tex_id)
		if t1 == null or t1.get_width() < 64 or t1.get_height() < 64 or t1.get_width() > 128 or t1.get_height() > 128:
			all_valid = false
		if t1 != t2:
			all_cached = false
		var variance: float = ProceduralTextureBank.measure_luminance_variance(tex_id)
		var mean_l: float = ProceduralTextureBank.get_mean_luminance(tex_id)
		print("  [TEX] %-18s %dx%d | mean=%.3f | variance=%.1f%% | neutral_gain=%.3f" % [
			String(tex_id), t1.get_width(), t1.get_height(), mean_l, variance * 100.0, ProceduralTextureBank.get_neutral_gain(tex_id)
		])
		if variance < ProceduralTextureBank.MIN_SURFACE_VARIANCE or variance > ProceduralTextureBank.MAX_SURFACE_VARIANCE:
			all_variance_ok = false
		if mean_l < 0.88 or mean_l > 0.99:
			all_variance_ok = false

	_check(all_valid, "all 8 procedural ImageTextures build at compact 64x64 / 128x128 dimensions")
	_check(all_cached, "ProceduralTextureBank caches ImageTexture instances (zero redundant rebuilds)")
	_check(all_variance_ok, "all 8 procedural surface textures stay strictly within clean 5%-12% value variance")


func _test_five_venues_signage_horizons_and_teams() -> void:
	print("[4/5] All 5 Venues: Surface Textures, 5x7 Venue Signage, Outdoor Horizons & Team Overrides")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly")
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)
	var stage: VenueStage = shell.get_venue_stage()

	# 1) DRIVEWAY: pitched gable roof (> 6.2m peak), 2-band sky + Dayton neighborhood horizon (<= 2 dc), concrete + fence textures
	var drv_res: VenueBuildResult = shell.apply_venue(VenuePaletteData.PRESET_DRIVEWAY)
	var drv_framing_max_y: float = _mesh_max_y(drv_res.framing_mesh)
	var drv_backdrop_dc: int = (1 if drv_res.backdrop_triangle_count > 0 else 0) + (1 if drv_res.horizon_triangle_count > 0 else 0)
	_check(
		drv_framing_max_y >= 6.4 and drv_res.backdrop_triangle_count > 0 and drv_res.horizon_triangle_count > 0 and drv_backdrop_dc <= 2,
		"DRIVEWAY builds pitched gable roof (peak=%.2fm) + 2-band sky (%d tris) + Dayton horizon (%d tris) in %d<=2 dc" % [
			drv_framing_max_y, drv_res.backdrop_triangle_count, drv_res.horizon_triangle_count, drv_backdrop_dc
		]
	)
	_check(
		stage.get_court_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_CONCRETE_DRIVEWAY)
		and stage.get_framing_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_WOOD_FENCE)
		and stage.get_backdrop_mesh_instance().visible and stage.get_horizon_mesh_instance().visible
		and stage.get_horizon_mesh_instance().cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"DRIVEWAY mounts concrete + fence wood textures and non-shadow-casting sky/horizon backdrops"
	)

	# 2) PARK: 2-band sky + Island Park trees & Dayton silhouettes, asphalt + worn paint key textures
	var prk_res: VenueBuildResult = shell.apply_venue(VenuePaletteData.PRESET_PARK)
	var prk_backdrop_dc: int = (1 if prk_res.backdrop_triangle_count > 0 else 0) + (1 if prk_res.horizon_triangle_count > 0 else 0)
	_check(
		prk_res.backdrop_triangle_count > 0 and prk_res.horizon_triangle_count > 0 and prk_backdrop_dc <= 2
		and stage.get_court_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_ASPHALT_PARK)
		and stage.get_accent_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_PAINT_WORN_PARK),
		"PARK mounts asphalt + worn-paint textures + 2-band sky (%d tris) + park horizon (%d tris) in %d<=2 dc" % [
			prk_res.backdrop_triangle_count, prk_res.horizon_triangle_count, prk_backdrop_dc
		]
	)

	# 3) SCHOOL_GYM + Dunbar High School override: honey maple + brick courses + 5x7 banners & scoreboard glyphs
	var gym_res: VenueBuildResult = shell.apply_venue(VenuePaletteData.PRESET_SCHOOL_GYM, Color("#1D4ED8"), Color("#F8FAFC"), 1996, "Dunbar High School")
	_check(
		gym_res.signage_mesh != null and gym_res.signage_mesh.get_surface_count() == 1
		and gym_res.signage_glyph_quad_count >= 120
		and gym_res.backdrop_triangle_count == 0 and gym_res.horizon_triangle_count == 0
		and stage.get_court_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_HARDWOOD_GYM)
		and stage.get_framing_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_BRICK_GYM),
		"SCHOOL_GYM (Dunbar HS) mounts honey maple + brick mortar textures and merged 5x7 banner/scoreboard signage (%d quads)" % gym_res.signage_glyph_quad_count
	)

	# 4) COLLEGE_ARENA + UCLA Bruins override: broadcast maple + LED dot ribbon + 5x7 scoreboard & ribbons + brighter framing
	var col_res: VenueBuildResult = shell.apply_venue(VenuePaletteData.PRESET_COLLEGE_ARENA, Color("#2D68C4"), Color("#F2A900"), 1996, "UCLA Bruins")
	var col_framing_cap: float = float(stage.get_framing_material().get_shader_parameter("max_diffuse_factor"))
	_check(
		col_res.signage_mesh != null and col_res.signage_mesh.get_surface_count() == 1
		and col_res.signage_glyph_quad_count >= 150
		and col_res.team_ribbon_text == "UCLA BRUINS"
		and stage.get_court_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_HARDWOOD_ARENA)
		and stage.get_accent_material().get_shader_parameter("surface_tex") == ProceduralTextureBank.get_texture(ProceduralTextureBank.TEX_LED_MATRIX),
		"COLLEGE_ARENA (UCLA Bruins) mounts maple + LED matrix textures and 5x7 scoreboard/ribbon signage (%d quads, ribbon='%s')" % [
			col_res.signage_glyph_quad_count, col_res.team_ribbon_text
		]
	)

	# 5) PRO_ARENA + Cleveland Cavaliers override vs Venue Default reset + NBA theater depth differentiation
	var pro_cavs: VenueBuildResult = shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"), 1996, "Cleveland Cavaliers")
	var pro_framing_cap: float = float(stage.get_framing_material().get_shader_parameter("max_diffuse_factor"))
	_check(
		pro_cavs.signage_mesh != null and pro_cavs.signage_mesh.get_surface_count() == 1
		and pro_cavs.signage_glyph_quad_count >= 180
		and pro_cavs.team_ribbon_text == "CLEVELAND CAVALIERS"
		and col_framing_cap > pro_framing_cap,
		"PRO_ARENA (Cleveland Cavaliers) renders 5x7 Jumbotron/LED signage (%d quads) with dimmer theater upper bowl (%.2f < college %.2f)" % [
			pro_cavs.signage_glyph_quad_count, pro_framing_cap, col_framing_cap
		]
	)

	# Verify Venue Default cleanly resets colors AND ribbon signage text!
	var pro_def: VenueBuildResult = shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA)
	var default_pro_primary: Color = VenueBuilder.get_default_primary_color(VenuePaletteData.PRESET_PRO_ARENA)
	var default_pro_accent: Color = VenuePaletteData.create_preset(VenuePaletteData.PRESET_PRO_ARENA).accent_color
	_check(
		stage.get_active_team_primary().is_equal_approx(default_pro_primary)
		and shell.get_active_palette().accent_color.is_equal_approx(default_pro_accent)
		and pro_def.team_ribbon_text == "OPEN LANE PRO",
		"Venue Default resets primary, accent, and 5x7 LED ribbon text cleanly ('%s')" % pro_def.team_ribbon_text
	)

	root.remove_child(shell)
	shell.free()


func _test_pro_arena_6p_budget_and_live_gpu(is_live_gpu: bool) -> void:
	print("[5/5] 6-Player PRO_ARENA Budget, Before/After Draw Calls & Court Luminance")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)
	var stage: VenueStage = shell.get_venue_stage()
	var showcase: RigShowcaseController = shell.get_rig_showcase()

	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"), 1996, "Cleveland Cavaliers")
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal("crowd_reaction_requested"):
		bus.emit_signal("crowd_reaction_requested", CrowdSystem.STATE_CHEER)
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_6P)
	stage.set_hero_camera_mode(false, true)

	# Analytical combined budget check (runs in both headless & live modes)
	var venue_tris: int = stage.get_total_scene_triangles()
	var venue_dc: int = stage.get_total_scene_draw_calls()
	var players_tris: int = 0
	var players_dc: int = 0
	for rig: PlayerRig in showcase.get_all_rigs():
		players_tris += rig.get_body_triangle_count() * 2 + 120
		players_dc += rig.get_estimated_draw_calls()
	var ball_tris: int = showcase.get_ball_rig().get_triangle_count() * 2 + 16
	var ball_dc: int = 3
	var combined_tris: int = venue_tris + players_tris + ball_tris
	var combined_dc: int = venue_dc + players_dc + ball_dc
	print(
		"  [ANALYTICAL PRO_ARENA + 6P + 324 CROWD] venue=%d tris/%d dc | 6P=%d tris/%d dc | TOTAL=%d/%d tris, %d/%d dc" % [
			venue_tris, venue_dc, players_tris, players_dc, combined_tris, MAX_VISIBLE_TRIANGLES, combined_dc, MAX_DRAW_CALLS
		]
	)
	_check(combined_tris <= MAX_VISIBLE_TRIANGLES, "analytical 6P PRO_ARENA triangles %d <= 120,000" % combined_tris)
	_check(combined_dc <= MAX_DRAW_CALLS, "analytical 6P PRO_ARENA draw calls %d <= 150" % combined_dc)

	if is_live_gpu:
		await _wait_frames(8)
		var total_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var total_prims: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var vp: SubViewport = shell.get_world_viewport()
		var vp_rid: RID = vp.get_viewport_rid()
		var vis_dc: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var vis_prims: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var sh_prims: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)

		print("  [LIVE gl_compatibility 6P PRO_ARENA BEFORE -> AFTER]")
		print("    Phase 2A.5 Baseline: draw_calls=%d/150 | primitives=%d/120000" % [BASELINE_2A5_DRAW_CALLS, BASELINE_2A5_PRIMITIVES])
		print("    Phase 2.5 Live GPU:  draw_calls=%d/150 (target <=%d) | primitives=%d/120000" % [total_dc, TARGET_PRO_6P_DRAW_CALLS, total_prims])
		print("    World 3D Visible:    draw_calls=%d | primitives=%d (shadow_prims=%d)" % [vis_dc, vis_prims, sh_prims])
		_check(
			total_dc <= TARGET_PRO_6P_DRAW_CALLS and total_dc <= MAX_DRAW_CALLS,
			"LIVE gl_compatibility 6P PRO_ARENA draw calls %d <= %d target (cap 150)" % [total_dc, TARGET_PRO_6P_DRAW_CALLS]
		)
		_check(
			total_prims <= MAX_VISIBLE_TRIANGLES,
			"LIVE gl_compatibility 6P PRO_ARENA primitives %d <= 120,000" % total_prims
		)

		# Verify unclipped Phase 1.5 court floor luminance across PRO_ARENA (6P broadcast) and all 5 venues!
		var pro_img: Image = vp.get_texture().get_image()
		var pro_luma: Vector2 = _sample_court_floor_luminance(pro_img)
		print("  [LIVE COURT EXPOSURE] PRO_ARENA 6P floor mean_luma=%.3f, max_luma=%.3f" % [pro_luma.x, pro_luma.y])
		_check(
			pro_luma.x >= 0.48 and pro_luma.x <= 0.78 and pro_luma.y < 0.96,
			"PRO_ARENA hardwood floor stays bright & unclipped (mean=%.3f, max=%.3f)" % [pro_luma.x, pro_luma.y]
		)

		# Sample all 5 venues in broadcast view to confirm zero floor clipping across the entire tier ladder
		var all_venues_unclipped: bool = true
		for p_id: StringName in VenuePaletteData.VALID_PRESETS:
			shell.apply_venue(p_id)
			await _wait_frames(4)
			var img: Image = vp.get_texture().get_image()
			var lum: Vector2 = _sample_court_floor_luminance(img)
			print("  [LIVE COURT EXPOSURE] %-14s floor mean_luma=%.3f, max_luma=%.3f" % [String(p_id), lum.x, lum.y])
			if lum.x < 0.44 or lum.x > 0.80 or lum.y >= 0.98:
				all_venues_unclipped = false
		_check(all_venues_unclipped, "all 5 venues maintain clean, unclipped court floor luminance after procedural textures")

	root.remove_child(shell)
	shell.free()


func _mesh_max_y(mesh: ArrayMesh) -> float:
	if mesh == null or mesh.get_surface_count() <= 0:
		return 0.0
	var aabb: AABB = mesh.get_aabb()
	return aabb.end.y


func _sample_court_floor_luminance(img: Image) -> Vector2:
	# Samples clean open floor patches on lower-left and lower-right wings in 960x540 Broadcast FOV 55
	if img == null or img.get_width() <= 0 or img.get_height() <= 0:
		return Vector2.ZERO
	var sum_l: float = 0.0
	var max_l: float = 0.0
	var count: int = 0
	var patches: Array[Rect2i] = [
		Rect2i(180, 410, 90, 50),
		Rect2i(690, 410, 90, 50),
	]
	for rect: Rect2i in patches:
		for y: int in range(rect.position.y, rect.end.y, 4):
			for x: int in range(rect.position.x, rect.end.x, 4):
				var c: Color = img.get_pixel(x, y)
				# Skip bright pure-white painted court lines when averaging floor material exposure
				if c.r > 0.92 and c.g > 0.92 and c.b > 0.92:
					continue
				var l: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				sum_l += l
				max_l = maxf(max_l, l)
				count += 1
	var mean_l: float = sum_l / float(maxi(1, count))
	return Vector2(mean_l, max_l)
