extends SceneTree
## Phase 2B / 2B.5 automated verification suite (supports BOTH --headless and live gl_compatibility GPU runs).
## Verifies:
## - Zero banned imported assets in res:// (100% procedural policy)
## - PRO_ARENA baseline LED ribbon glyph Z-clearance (>= 0.035m ahead of dark backing plane, zero coplanar overlap)
## - MyPlayerBuildCalc monotonic cap trade-offs (wingspan, height, weight, C 7'2" vs PG 5'10", 0-99 bounds)
## - Position-aware 8 quick archetype templates per group (Guards / Wings / Bigs): all spend 140/140 pts within caps & OVR >= 68
## - >= 35 distinct dynamic NBA 2K-style Build Names reachable across positions/allocations (prints 15+ sample table
##   with canonical Narrative Bible {SIGNATURE_TAG} & verbatim "Shades Of" NPC comps)
## - Default & all randomized surnames never collide with any Narrative Bible NPC surname (NPC_01-NPC_40)
## - Unspent build points Lock-In guard blocks lock-in when pts_left > 0 & recovers cleanly via auto_spend_remaining_points()
## - Live 4-step Builder UI sync to 3D PlayerRig, >=44px touch targets, gamepad focus chains, EventBus.myplayer_created,
##   and live gl_compatibility GPU budgets (<= 125 draw calls across all 4 Builder steps, <= 150 hard cap, <= 120,000 tris).
## Run headless: godot --headless --script res://tests/test_phase2b_builder.gd
## Run live GPU: godot --rendering-method gl_compatibility --script res://tests/test_phase2b_builder.gd

const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_DRAW_CALLS: int = 150
const MAX_BUILDER_DRAW_CALLS: int = 125
const MIN_LED_Z_CLEARANCE_M: float = 0.035
const MIN_DISTINCT_BUILD_NAMES: int = 35
const MIN_TEMPLATE_OVR: int = 68

const PHASE2B_SCRIPTS: PackedStringArray = [
	"res://scripts/ui/broadcast_theme.gd",
	"res://scripts/ui/broadcast_button_layer.gd",
	"res://scripts/ui/cap_preview_grid.gd",
	"res://scripts/ui/attribute_cap_bar.gd",
	"res://scripts/ui/perf_debug_hud.gd",
	"res://scripts/career/myplayer_build_calc.gd",
	"res://scripts/ui/myplayer_builder_ui.gd",
	"res://scripts/core/main_shell.gd",
	"res://scripts/rendering/venue_builder.gd",
	"res://scripts/rendering/venue_stage.gd",
	"res://scripts/rig/rig_showcase_controller.gd",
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
var _bus_received_player: PlayerData = null


func _init() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	var is_live_gpu: bool = DisplayServer.get_name() != "headless"
	print("=== OPEN LANE: PHASE 2B.5 BUILD DEPTH, SHADES OF & BROADCAST UI POLISH VERIFICATION ===")
	print("  Mode: %s" % ("LIVE gl_compatibility GPU" if is_live_gpu else "HEADLESS"))

	_test_procedural_asset_policy()
	_test_scripts_and_scenes()
	_test_pro_arena_led_ribbon_z_clearance()
	_test_build_calc_monotonic_caps()
	_test_position_templates_build_names_and_shades_of()
	_test_surname_npc_collision_guard()
	await _test_live_builder_ui_rig_sync_and_gpu(is_live_gpu)

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 2B.5 verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 2B.5 VERIFICATION: PASS")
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


func _on_bus_myplayer_created(player: PlayerData) -> void:
	_bus_received_player = player


func _test_procedural_asset_policy() -> void:
	print("[1/7] 100% Procedural Asset Policy")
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


func _test_scripts_and_scenes() -> void:
	print("[2/7] Phase 2B.5 Scripts, BroadcastTheme, BroadcastButtonLayer, CapPreviewGrid & Scenes")
	for script_path: String in PHASE2B_SCRIPTS:
		var script: GDScript = ResourceLoader.load(script_path) as GDScript
		_check(script != null and script.can_instantiate(), "compiled script: %s" % script_path)

	var builder_scene: PackedScene = ResourceLoader.load("res://scenes/myplayer_builder.tscn") as PackedScene
	var main_scene: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(builder_scene != null, "scenes/myplayer_builder.tscn loads cleanly")
	_check(main_scene != null, "scenes/main.tscn loads cleanly")

	var theme_res: Theme = BroadcastTheme.build_theme(Color("#e4572e"))
	_check(theme_res != null, "BroadcastTheme builds procedural Theme cleanly")

	var bus: Node = root.get_node_or_null("EventBus")
	_check(bus != null and bus.has_signal("myplayer_created"), "EventBus declares typed myplayer_created signal")


func _test_pro_arena_led_ribbon_z_clearance() -> void:
	print("[3/7] PRO_ARENA Baseline LED Ribbon Glyph Z-Clearance & Concise Label")
	var pro_res: VenueBuildResult = VenueBuilder.build_venue(VenuePaletteData.PRESET_PRO_ARENA)
	_check(
		pro_res.team_ribbon_text == "OPEN LANE PRO",
		"PRO_ARENA default LED ribbon label is concise ('%s')" % pro_res.team_ribbon_text
	)

	var expected_backing_z: float = VenueBuilder.PRO_BASELINE_START_Z + VenueBuilder.BASELINE_LED_BACKING_FRONT_OFFSET
	var f_arrays: Array = pro_res.framing_mesh.surface_get_arrays(0)
	var f_verts: PackedVector3Array = f_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var max_backing_z: float = -999.0
	for v: Vector3 in f_verts:
		if absf(v.x) <= 10.0 and v.y >= 0.35 and v.y <= 1.20 and v.z >= -11.0 and v.z <= -10.45:
			max_backing_z = maxf(max_backing_z, v.z)

	var a_arrays: Array = pro_res.accent_mesh.surface_get_arrays(0)
	var a_verts: PackedVector3Array = a_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var min_glyph_z: float = 999.0
	var max_glyph_z: float = -999.0
	var glyph_vert_count: int = 0
	for v: Vector3 in a_verts:
		if absf(v.x) >= 1.5 and absf(v.x) <= 9.6 and v.y >= 0.44 and v.y <= 1.08 and v.z >= -10.80 and v.z <= -10.40:
			min_glyph_z = minf(min_glyph_z, v.z)
			max_glyph_z = maxf(max_glyph_z, v.z)
			glyph_vert_count += 1

	var z_clearance: float = min_glyph_z - max_backing_z
	_check(
		glyph_vert_count >= 100 and is_equal_approx(max_backing_z, expected_backing_z)
		and z_clearance >= MIN_LED_Z_CLEARANCE_M and absf(max_glyph_z - min_glyph_z) < 0.002,
		"PRO_ARENA baseline LED glyphs (%d verts) clear dark backing by +%.4fm >= %.3fm (zero coplanar overlap)" % [
			glyph_vert_count, z_clearance, MIN_LED_Z_CLEARANCE_M
		]
	)


func _test_build_calc_monotonic_caps() -> void:
	print("[4/7] MyPlayerBuildCalc Monotonic Cap Trade-Offs & Physical Bounds")

	var wingspan_monotonic_ok: bool = true
	for p_i: int in range(5):
		var pos: PlayerData.Position = p_i as PlayerData.Position
		var h_in: int = MyPlayerBuildCalc.get_default_height_in(pos)
		var w_lbs: int = MyPlayerBuildCalc.get_default_weight_lbs(pos, h_in)
		var caps_min: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(pos, h_in, w_lbs, -6)
		var caps_max: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(pos, h_in, w_lbs, 6)
		if not (
			caps_max["defense"] > caps_min["defense"]
			and caps_max["rebounding"] > caps_min["rebounding"]
			and caps_max["finishing"] > caps_min["finishing"]
			and caps_max["shooting"] < caps_min["shooting"]
			and caps_max["handles"] < caps_min["handles"]
		):
			wingspan_monotonic_ok = false
			break
		for k: String in PlayerData.RATING_KEYS:
			if caps_min[k] < 0 or caps_min[k] > 99 or caps_max[k] < 0 or caps_max[k] > 99:
				wingspan_monotonic_ok = false
	_check(
		wingspan_monotonic_ok,
		"+6\" wingspan strictly raises defense/rebounding/finishing & lowers shooting/handles across all 5 positions"
	)

	var sf_h: int = MyPlayerBuildCalc.get_default_height_in(PlayerData.Position.SF)
	var sf_w_bounds: Vector2i = MyPlayerBuildCalc.get_weight_bounds_lbs(PlayerData.Position.SF, sf_h)
	var caps_light: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(PlayerData.Position.SF, sf_h, sf_w_bounds.x, 0)
	var caps_heavy: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(PlayerData.Position.SF, sf_h, sf_w_bounds.y, 0)
	_check(
		caps_heavy["rebounding"] > caps_light["rebounding"]
		and caps_heavy["finishing"] > caps_light["finishing"]
		and caps_heavy["defense"] > caps_light["defense"]
		and caps_heavy["speed"] < caps_light["speed"]
		and caps_heavy["stamina"] < caps_light["stamina"],
		"heavier weight strictly raises rebounding/finishing/defense & lowers speed/stamina caps"
	)

	var pg_caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(
		PlayerData.Position.PG, 70, MyPlayerBuildCalc.get_default_weight_lbs(PlayerData.Position.PG, 70), 0
	)
	var c_caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(
		PlayerData.Position.C, 86, MyPlayerBuildCalc.get_default_weight_lbs(PlayerData.Position.C, 86), 0
	)
	_check(
		c_caps["rebounding"] > pg_caps["rebounding"] + 25
		and c_caps["finishing"] > pg_caps["finishing"] + 10
		and c_caps["defense"] > pg_caps["defense"] + 8
		and pg_caps["speed"] > c_caps["speed"] + 25
		and pg_caps["handles"] > c_caps["handles"] + 30
		and pg_caps["passing"] > c_caps["passing"] + 20
		and pg_caps["shooting"] > c_caps["shooting"] + 15,
		"C (7'2\") vs PG (5'10\") caps diverge realistically (C reb=%d/fin=%d/def=%d vs PG spd=%d/han=%d/sht=%d)" % [
			c_caps["rebounding"], c_caps["finishing"], c_caps["defense"],
			pg_caps["speed"], pg_caps["handles"], pg_caps["shooting"],
		]
	)

	_check(
		is_equal_approx(MyPlayerBuildCalc.inches_to_meters(69), 1.75)
		and is_equal_approx(MyPlayerBuildCalc.inches_to_meters(75), 1.91)
		and is_equal_approx(MyPlayerBuildCalc.inches_to_meters(86), 2.18),
		"imperial heights map cleanly to metric bounds (5'9\"=1.75m, 6'3\"=1.91m, 7'2\"=2.18m)"
	)

	var pg_caps_short: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(PlayerData.Position.PG, 75, 195, -6)
	var pg_floors_short: Dictionary[String, int] = MyPlayerBuildCalc.compute_starting_floors(pg_caps_short)
	var ratings_short: Dictionary[String, int] = MyPlayerBuildCalc.apply_archetype_template(
		MyPlayerBuildCalc.TMPL_GUARD_DEEP_SNIPER, pg_floors_short, pg_caps_short
	)
	var pg_caps_long: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(PlayerData.Position.PG, 75, 195, 6)
	var pg_floors_long: Dictionary[String, int] = MyPlayerBuildCalc.compute_starting_floors(pg_caps_long)
	var clamped: Dictionary[String, int] = MyPlayerBuildCalc.clamp_ratings_to_caps(ratings_short, pg_floors_long, pg_caps_long)
	var all_clamped_ok: bool = MyPlayerBuildCalc.compute_points_spent(clamped, pg_floors_long) <= MyPlayerBuildCalc.STARTING_POINT_POOL
	for k: String in PlayerData.RATING_KEYS:
		if clamped[k] < pg_floors_long[k] or clamped[k] > pg_caps_long[k] or clamped[k] < 0 or clamped[k] > 99:
			all_clamped_ok = false
	_check(all_clamped_ok, "shifting wingspan -6\" -> +6\" clamps every rating strictly inside [floor, cap] and 0..99")


func _test_position_templates_build_names_and_shades_of() -> void:
	print("[5/7] Position-Aware Templates (8/Group), 35+ Build Names, Canonical Tags & Shades Of Comps")

	# 1) Verify ALL 8 templates across ALL 5 positions (40 checks) spend full 140/140 pool cleanly with OVR >= 68
	var all_templates_ok: bool = true
	var min_seen_ovr: int = 99
	var max_seen_ovr: int = 0
	var all_tags_covered: Dictionary[String, bool] = {}
	var distinct_builds: Dictionary[String, Dictionary] = {}

	var canonical_comp_labels: Dictionary[String, bool] = {}
	for prof: MyPlayerBuildCalc.CompProfile in MyPlayerBuildCalc.get_narrative_comp_profiles():
		canonical_comp_labels[prof.display_label] = true

	var shades_valid: bool = true
	for p_i: int in range(5):
		var pos: PlayerData.Position = p_i as PlayerData.Position
		var templates: Array[MyPlayerBuildCalc.ArchetypeTemplate] = MyPlayerBuildCalc.get_templates_for_position(pos)
		if templates.size() != 8:
			all_templates_ok = false
		var h_in: int = MyPlayerBuildCalc.get_default_height_in(pos)
		var w_lbs: int = MyPlayerBuildCalc.get_default_weight_lbs(pos, h_in)
		var caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(pos, h_in, w_lbs, 0)
		var floors: Dictionary[String, int] = MyPlayerBuildCalc.compute_starting_floors(caps)

		for tmpl: MyPlayerBuildCalc.ArchetypeTemplate in templates:
			var alloc: Dictionary[String, int] = MyPlayerBuildCalc.apply_archetype_template(tmpl.id, floors, caps)
			var pts_left: int = MyPlayerBuildCalc.compute_points_remaining(alloc, floors)
			var ovr: int = MyPlayerBuildCalc.compute_overall(alloc, pos)
			min_seen_ovr = mini(min_seen_ovr, ovr)
			max_seen_ovr = maxi(max_seen_ovr, ovr)
			if pts_left != 0 or ovr < MIN_TEMPLATE_OVR:
				all_templates_ok = false
				push_error("Template %s at %s failed: pts_left=%d ovr=%d" % [String(tmpl.id), MyPlayerBuildCalc.get_position_code(pos), pts_left, ovr])
			for k: String in PlayerData.RATING_KEYS:
				if alloc[k] < floors[k] or alloc[k] > caps[k] or alloc[k] < 0 or alloc[k] > 99:
					all_templates_ok = false
			var id: MyPlayerBuildCalc.BuildIdentity = MyPlayerBuildCalc.generate_build_identity(pos, alloc, caps, h_in, 0)
			if id.build_name.is_empty() or not MyPlayerBuildCalc.CANONICAL_SIGNATURE_TAGS.has(id.signature_tag):
				all_templates_ok = false
			all_tags_covered[id.signature_tag] = true
			var comps: PackedStringArray = MyPlayerBuildCalc.compute_shades_of(pos, h_in, 0, alloc, 2)
			if comps.size() != 2 or comps[0] == comps[1] or not canonical_comp_labels.has(comps[0]) or not canonical_comp_labels.has(comps[1]):
				shades_valid = false
			if not distinct_builds.has(id.build_name):
				distinct_builds[id.build_name] = {
					"pos": MyPlayerBuildCalc.get_position_code(pos),
					"tag": id.signature_tag,
					"role": id.role_noun,
					"ovr": ovr,
					"shades": " · ".join(comps),
				}

	_check(
		all_templates_ok,
		"all 8 templates across PG/SG/SF/PF/C (40 checks) spend 140/140 pts cleanly within caps (OVR %d..%d >= %d)" % [
			min_seen_ovr, max_seen_ovr, MIN_TEMPLATE_OVR
		]
	)
	_check(
		shades_valid and canonical_comp_labels.size() >= 8,
		"Shades Of returns 2 distinct verbatim Narrative Bible Section 4.3 NPC comps (%d profiles loaded)" % canonical_comp_labels.size()
	)

	# 2) Probe custom hybrid allocations + height/wingspan combinations across all 5 positions to count reachable Build Names
	var hybrid_probes: Array[Dictionary] = [
		{"shooting": 16.0, "finishing": 16.0, "defense": 16.0, "handles": 14.0, "passing": 14.0, "speed": 10.0, "rebounding": 8.0, "stamina": 6.0},
		{"shooting": 23.0, "finishing": 23.0, "handles": 18.0, "passing": 18.0, "defense": 18.0, "speed": 0.0, "rebounding": 0.0, "stamina": 0.0},
		{"shooting": 24.0, "finishing": 22.0, "handles": 16.0, "passing": 26.0, "speed": 6.0, "stamina": 6.0, "defense": 0.0, "rebounding": 0.0},
		{"shooting": 36.0, "finishing": 30.0, "stamina": 14.0, "speed": 12.0, "defense": 8.0, "handles": 0.0, "passing": 0.0, "rebounding": 0.0},
		{"shooting": 36.0, "handles": 26.0, "passing": 22.0, "speed": 10.0, "stamina": 6.0, "finishing": 0.0, "defense": 0.0, "rebounding": 0.0},
		{"shooting": 36.0, "rebounding": 32.0, "stamina": 16.0, "speed": 10.0, "finishing": 6.0, "defense": 0.0, "handles": 0.0, "passing": 0.0},
		{"passing": 28.0, "handles": 26.0, "defense": 30.0, "speed": 10.0, "stamina": 6.0, "shooting": 0.0, "finishing": 0.0, "rebounding": 0.0},
		{"passing": 28.0, "handles": 26.0, "finishing": 30.0, "speed": 10.0, "stamina": 6.0, "shooting": 0.0, "defense": 0.0, "rebounding": 0.0},
		{"passing": 32.0, "handles": 20.0, "shooting": 28.0, "speed": 12.0, "stamina": 8.0, "finishing": 0.0, "defense": 0.0, "rebounding": 0.0},
		{"passing": 26.0, "handles": 28.0, "shooting": 28.0, "speed": 10.0, "stamina": 8.0, "finishing": 0.0, "defense": 0.0, "rebounding": 0.0},
		{"finishing": 34.0, "defense": 30.0, "speed": 18.0, "stamina": 12.0, "rebounding": 6.0, "shooting": 0.0, "handles": 0.0, "passing": 0.0},
		{"finishing": 34.0, "rebounding": 32.0, "stamina": 16.0, "speed": 10.0, "defense": 8.0, "shooting": 0.0, "handles": 0.0, "passing": 0.0},
		{"finishing": 34.0, "handles": 26.0, "passing": 22.0, "speed": 12.0, "stamina": 6.0, "shooting": 0.0, "defense": 0.0, "rebounding": 0.0},
		{"finishing": 34.0, "shooting": 28.0, "speed": 16.0, "stamina": 14.0, "defense": 8.0, "handles": 0.0, "passing": 0.0, "rebounding": 0.0},
		{"defense": 34.0, "rebounding": 30.0, "shooting": 24.0, "stamina": 8.0, "speed": 4.0, "finishing": 0.0, "handles": 0.0, "passing": 0.0},
		{"defense": 36.0, "passing": 26.0, "handles": 20.0, "speed": 10.0, "stamina": 8.0, "shooting": 0.0, "finishing": 0.0, "rebounding": 0.0},
		{"defense": 40.0, "speed": 20.0, "stamina": 20.0, "finishing": 10.0, "rebounding": 10.0, "shooting": 0.0, "handles": 0.0, "passing": 0.0},
		{"rebounding": 36.0, "shooting": 28.0, "stamina": 18.0, "speed": 12.0, "defense": 6.0, "finishing": 0.0, "handles": 0.0, "passing": 0.0},
		{"rebounding": 36.0, "passing": 28.0, "handles": 14.0, "stamina": 12.0, "finishing": 10.0, "shooting": 0.0, "defense": 0.0, "speed": 0.0},
		{"rebounding": 40.0, "defense": 22.0, "stamina": 20.0, "speed": 12.0, "passing": 6.0, "shooting": 0.0, "finishing": 0.0, "handles": 0.0},
		{"speed": 40.0, "stamina": 28.0, "finishing": 18.0, "defense": 8.0, "handles": 6.0, "shooting": 0.0, "passing": 0.0, "rebounding": 0.0},
	]

	for p_i: int in range(5):
		var pos: PlayerData.Position = p_i as PlayerData.Position
		var h_bounds: Vector2i = MyPlayerBuildCalc.get_height_bounds_in(pos)
		var heights: Array[int] = [h_bounds.x, MyPlayerBuildCalc.get_default_height_in(pos), h_bounds.y]
		var spans: Array[int] = [-2, 5]
		for h_in: int in heights:
			var w_lbs: int = MyPlayerBuildCalc.get_default_weight_lbs(pos, h_in)
			for ws_in: int in spans:
				var caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(pos, h_in, w_lbs, ws_in)
				var floors: Dictionary[String, int] = MyPlayerBuildCalc.compute_starting_floors(caps)
				for probe: Dictionary in hybrid_probes:
					var alloc: Dictionary[String, int] = _allocate_custom_weights(probe, floors, caps)
					var id: MyPlayerBuildCalc.BuildIdentity = MyPlayerBuildCalc.generate_build_identity(pos, alloc, caps, h_in, ws_in)
					all_tags_covered[id.signature_tag] = true
					if not distinct_builds.has(id.build_name):
						var comps: PackedStringArray = MyPlayerBuildCalc.compute_shades_of(pos, h_in, ws_in, alloc, 2)
						distinct_builds[id.build_name] = {
							"pos": MyPlayerBuildCalc.get_position_code(pos),
							"tag": id.signature_tag,
							"role": id.role_noun,
							"ovr": MyPlayerBuildCalc.compute_overall(alloc, pos),
							"shades": " · ".join(comps),
						}

	var total_distinct: int = distinct_builds.size()
	_check(
		total_distinct >= MIN_DISTINCT_BUILD_NAMES,
		"%d distinct dynamic Build Names reachable (>= %d target)" % [total_distinct, MIN_DISTINCT_BUILD_NAMES]
	)

	# Print sample table of 18 unique Build Names with {SIGNATURE_TAG} and SHADES OF comps
	print("  --- SAMPLE DYNAMIC BUILD NAMES (%d total reachable) ---" % total_distinct)
	var keys_sorted: Array = distinct_builds.keys()
	keys_sorted.sort()
	var sample_limit: int = mini(18, keys_sorted.size())
	var stride: int = maxi(1, keys_sorted.size() / sample_limit)
	var printed_n: int = 0
	for idx: int in range(0, keys_sorted.size(), stride):
		if printed_n >= sample_limit:
			break
		var bname: String = String(keys_sorted[idx])
		var row: Dictionary = distinct_builds[bname] as Dictionary
		print("    %-28s | %-2s | tag=%-11s | SHADES OF: %s" % [
			bname, String(row["pos"]), String(row["tag"]), String(row["shades"])
		])
		printed_n += 1

	var tags_ok: bool = true
	for t: String in MyPlayerBuildCalc.CANONICAL_SIGNATURE_TAGS:
		if not all_tags_covered.get(t, false):
			tags_ok = false
	_check(tags_ok, "dynamic Build Identity covers all 5 canonical Narrative Bible {SIGNATURE_TAG} values")

	# Verify StoryNodeData token resolution directly from a MyPLAYER PlayerData record
	var sample_p: PlayerData = PlayerData.new()
	sample_p.player_id = PlayerData.PROTAGONIST_ID
	sample_p.display_name = "Devon Carter"
	sample_p.nickname = PlayerData.PROTAGONIST_NICKNAME
	sample_p.jersey_number = "23"
	var sf_caps: Dictionary[String, int] = MyPlayerBuildCalc.compute_rating_caps(PlayerData.Position.SF, 79, 218, 2)
	var sf_floors: Dictionary[String, int] = MyPlayerBuildCalc.compute_starting_floors(sf_caps)
	var sf_alloc: Dictionary[String, int] = MyPlayerBuildCalc.apply_archetype_template(MyPlayerBuildCalc.TMPL_WING_THREE_AND_D, sf_floors, sf_caps)
	MyPlayerBuildCalc.apply_build_to_player(sample_p, PlayerData.Position.SF, 79, 218, 2, sf_alloc)

	var story_node: StoryNodeData = StoryNodeData.new()
	story_node.node_id = &"SN_BUILDER_CHECK"
	story_node.speaker_id = &"NPC_11"
	story_node.line_text = "Watch that {ROLE_NOUN} with the {SIGNATURE_TAG} edge, [LAST_NAME]."
	var resolved: String = story_node.resolve_line(sample_p.get_role_noun(), sample_p.get_signature_tag(), sample_p.get_last_name())
	_check(
		resolved == "Watch that wing with the lock edge, Carter." and sample_p.validate(true).is_empty(),
		"MyPLAYER populates valid PlayerData & resolves StoryNodeData tokens cleanly ('%s')" % resolved
	)


func _allocate_custom_weights(
	weights: Dictionary,
	floors: Dictionary[String, int],
	caps: Dictionary[String, int]
) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = MyPlayerBuildCalc.create_baseline_ratings(floors)
	var total_w: float = 0.0
	for key: String in PlayerData.RATING_KEYS:
		total_w += maxf(0.0, float(weights.get(key, 0.0)))
	if total_w <= 0.0:
		return out
	var spent: int = 0
	for key: String in PlayerData.RATING_KEYS:
		var fl: int = floors[key]
		var cp: int = caps[key]
		var desired: int = int(floor(float(MyPlayerBuildCalc.STARTING_POINT_POOL) * (float(weights.get(key, 0.0)) / total_w)))
		var add: int = mini(desired, maxi(0, cp - fl))
		out[key] = fl + add
		spent += add
	var guard: int = 0
	while spent < MyPlayerBuildCalc.STARTING_POINT_POOL and guard < 256:
		guard += 1
		var best_k: String = ""
		var best_s: float = -9999.0
		for key: String in PlayerData.RATING_KEYS:
			if out[key] >= caps[key]:
				continue
			var w: float = float(weights.get(key, 0.0))
			var fill_r: float = float(out[key] - floors[key]) / maxf(1.0, float(caps[key] - floors[key]))
			var sc: float = w * 10.0 - fill_r * 2.5
			if best_k.is_empty() or sc > best_s:
				best_s = sc
				best_k = key
		if best_k.is_empty():
			break
		out[best_k] += 1
		spent += 1
	return out


func _test_surname_npc_collision_guard() -> void:
	print("[6/7] Default & Randomized Surname Narrative Bible NPC Collision Guard")
	_check(
		MyPlayerBuilderUi.DEFAULT_LAST_NAME == "Carter"
		and not MyPlayerBuildCalc.is_narrative_npc_surname(MyPlayerBuilderUi.DEFAULT_LAST_NAME),
		"default MyPLAYER surname is 'Carter' and does not collide with any Narrative Bible NPC"
	)

	var known_npc_surnames: PackedStringArray = ["Vance", "Novak", "Brooks", "Thorne", "Lindqvist", "Tatum", "Mercer", "Osei", "Dorsey", "Park"]
	var guard_catches_all: bool = true
	for npc_s: String in known_npc_surnames:
		if not MyPlayerBuildCalc.is_narrative_npc_surname(npc_s):
			guard_catches_all = false
	_check(guard_catches_all, "NPC surname registry flags Vance/Novak/Brooks/Thorne/Lindqvist/Tatum/Mercer/Osei/Dorsey/Park")

	var pool_clean: bool = not MyPlayerBuilderUi.RANDOM_LAST_NAMES.is_empty()
	for s: String in MyPlayerBuilderUi.RANDOM_LAST_NAMES:
		if MyPlayerBuildCalc.is_narrative_npc_surname(s):
			pool_clean = false
	_check(
		pool_clean,
		"all %d RANDOM_LAST_NAMES are 100%% free of Narrative Bible NPC surname collisions" % MyPlayerBuilderUi.RANDOM_LAST_NAMES.size()
	)


func _test_live_builder_ui_rig_sync_and_gpu(is_live_gpu: bool) -> void:
	print("[7/7] Live 4-Step Builder UI, Position Templates, Unspent Guard, PlayerRig Sync & Live GPU (<=125 dc)")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return

	var bus: Node = root.get_node_or_null("EventBus")
	var bus_cb: Callable = Callable(self, "_on_bus_myplayer_created")
	_bus_received_player = null
	if bus != null and bus.has_signal("myplayer_created"):
		bus.connect("myplayer_created", bus_cb)

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	var builder_ui: MyPlayerBuilderUi = shell.get_builder_ui()
	var showcase: RigShowcaseController = shell.get_rig_showcase()
	var stage: VenueStage = shell.get_venue_stage()
	var hero_rig: PlayerRig = showcase.get_hero_rig()

	_check(
		builder_ui != null and shell.get_shell_mode() == MainShell.MODE_BUILDER
		and builder_ui.visible and stage.is_builder_camera_mode() and showcase.is_builder_mode(),
		"MainShell boots directly into MyPLAYER Builder mode on DRIVEWAY with left-framed 3D camera"
	)

	_check(
		builder_ui.verify_focus_chains(),
		"gamepad focus chains & >=44px touch targets verified across all 4 Builder steps + unspent warning"
	)

	# Verify 20 randomized names never collide with any Narrative Bible NPC surname
	var rand_clean: bool = true
	for _r: int in range(20):
		var full_name: String = builder_ui.randomize_name()
		var parts: PackedStringArray = full_name.split(" ")
		if parts.size() < 2 or MyPlayerBuildCalc.is_narrative_npc_surname(parts[parts.size() - 1]):
			rand_clean = false
	_check(rand_clean, "20 consecutive randomize_name() rolls never produce a Narrative Bible NPC surname")

	# Verify Position-Aware Step 3 templates switch cleanly on PG / SF / C
	builder_ui.set_vitals_values(PlayerData.Position.PG, 75, 195, 0, PlayerData.BodyBuild.AVG)
	var pg_labels: PackedStringArray = builder_ui.get_active_template_labels()
	builder_ui.set_vitals_values(PlayerData.Position.SF, 79, 218, 2, PlayerData.BodyBuild.AVG)
	var sf_labels: PackedStringArray = builder_ui.get_active_template_labels()
	builder_ui.set_vitals_values(PlayerData.Position.C, 84, 250, 4, PlayerData.BodyBuild.HEAVY)
	var c_labels: PackedStringArray = builder_ui.get_active_template_labels()
	_check(
		pg_labels.size() == 8 and pg_labels.has("Shot Creator") and not pg_labels.has("Rim Protector") and not pg_labels.has("Paint Beast")
		and sf_labels.size() == 8 and sf_labels.has("3&D Wing") and sf_labels.has("Point Forward")
		and c_labels.size() == 8 and c_labels.has("Paint Beast") and c_labels.has("Stretch Big") and not c_labels.has("3&D Wing"),
		"position switching dynamically swaps Step 3's 8 archetype templates (Guards / Wings / Bigs)"
	)

	var capture_dir: String = OS.get_environment("OPEN_LANE_CAPTURE_DIR")

	# Step 1: Identity -> updates 5x7 jersey name & number on live PlayerRig + Dayton Prelude Card
	builder_ui.set_step(MyPlayerBuilderUi.STEP_IDENTITY)
	builder_ui.set_vitals_values(PlayerData.Position.PG, 75, 195, 0, PlayerData.BodyBuild.AVG)
	builder_ui.set_identity_values("Jordan", "Carter", "7", PlayerData.Handedness.RIGHT)
	var glyph_mesh_1: ArrayMesh = hero_rig.get_glyph_mesh_instance().mesh as ArrayMesh
	_check(
		hero_rig.get_player_data().display_name == "Jordan Carter"
		and hero_rig.get_player_data().jersey_number == "7"
		and hero_rig.get_player_data().nickname == "Key"
		and glyph_mesh_1 != null and glyph_mesh_1.get_surface_count() == 1,
		"Step 1 live-updates 3D PlayerRig identity ('Jordan Carter', #7, fixed handle 'Key') & 5x7 glyphs"
	)
	if is_live_gpu:
		await _wait_frames(5)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var s1_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var s1_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE GPU BUILDER STEP 1] draw_calls=%d/125 (hard 150) | primitives=%d/120000" % [s1_dc, s1_tris])
		_check(s1_dc <= MAX_BUILDER_DRAW_CALLS and s1_tris <= MAX_VISIBLE_TRIANGLES, "LIVE GPU Step 1 <=125 dc (%d dc, %d tris)" % [s1_dc, s1_tris])
		_maybe_capture_window(capture_dir, "builder_step1_identity.png")

	# Step 2: Vitals -> verify live wingspan (-6" -> +6") & height visibly update PlayerRig geometry + CapPreviewGrid
	builder_ui.set_step(MyPlayerBuilderUi.STEP_VITALS)
	builder_ui.set_vitals_values(PlayerData.Position.SF, 80, 224, -6, PlayerData.BodyBuild.SLIM)
	var span_short_m: float = hero_rig.measure_t_pose_wingspan_m()
	builder_ui.set_vitals_values(PlayerData.Position.SF, 80, 224, 6, PlayerData.BodyBuild.HEAVY)
	var span_long_m: float = hero_rig.measure_t_pose_wingspan_m()
	_check(
		(span_long_m - span_short_m) >= 0.20 and is_equal_approx(hero_rig.get_player_data().height_m, 2.03),
		"Step 2 live-updates 3D PlayerRig height (2.03m) & wingspan (-6\"=%.3fm -> +6\"=%.3fm)" % [span_short_m, span_long_m]
	)
	if is_live_gpu:
		await _wait_frames(5)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var s2_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var s2_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE GPU BUILDER STEP 2] draw_calls=%d/125 (hard 150) | primitives=%d/120000" % [s2_dc, s2_tris])
		_check(s2_dc <= MAX_BUILDER_DRAW_CALLS and s2_tris <= MAX_VISIBLE_TRIANGLES, "LIVE GPU Step 2 <=125 dc (%d dc, %d tris)" % [s2_dc, s2_tris])
		_maybe_capture_window(capture_dir, "builder_step2_vitals.png")

	# Step 3: Build & Attribute Caps -> Wing 3&D template + manual tweaks + SHADES OF
	builder_ui.set_step(MyPlayerBuilderUi.STEP_BUILD)
	builder_ui.select_archetype(MyPlayerBuildCalc.TMPL_WING_THREE_AND_D)
	builder_ui.adjust_stat("defense", -5)
	builder_ui.adjust_stat("passing", 5)
	var step3_p: PlayerData = builder_ui.build_player_data()
	var step3_shades: PackedStringArray = builder_ui.get_shades_of_comps()
	_check(
		not step3_p.build_name.is_empty() and step3_p.validate(true).is_empty()
		and builder_ui.get_points_remaining() == 0 and step3_shades.size() == 2,
		"Step 3 position template + tweaks produce valid capped PlayerData ('%s' | Shades Of: %s)" % [
			step3_p.build_name, " · ".join(step3_shades)
		]
	)
	if is_live_gpu:
		await _wait_frames(5)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var s3_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var s3_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE GPU BUILDER STEP 3] draw_calls=%d/125 (hard 150) | primitives=%d/120000" % [s3_dc, s3_tris])
		_check(s3_dc <= MAX_BUILDER_DRAW_CALLS and s3_tris <= MAX_VISIBLE_TRIANGLES, "LIVE GPU Step 3 <=125 dc (%d dc, %d tris)" % [s3_dc, s3_tris])
		_maybe_capture_window(capture_dir, "builder_step3_build.png")

	# Step 4: Appearance -> skin, hair, headband, sleeves, leg gear, socks, kicks + live 3D rig sync
	builder_ui.set_step(MyPlayerBuilderUi.STEP_APPEARANCE)
	builder_ui.set_identity_values("Devon", "Carter", "23", PlayerData.Handedness.LEFT)
	builder_ui.set_appearance_values(7, &"high_top", true, 3, 1, true, 2)
	var step4_p: PlayerData = hero_rig.get_player_data()
	_check(
		step4_p.skin_swatch_idx == 7 and step4_p.hair_style_id == &"high_top"
		and step4_p.accessories.has("white_headband") and step4_p.accessories.has("double_sleeve")
		and step4_p.accessories.has("black_knee_pads") and step4_p.accessories.has("mismatched_socks")
		and step4_p.accessories.has("kicks_crimson") and hero_rig.get_body_triangle_count() > 100,
		"Step 4 live-updates 3D PlayerRig skin/hair/headband/sleeves/knee pads/socks/crimson kicks"
	)
	if is_live_gpu:
		await _wait_frames(5)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var s4_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var s4_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE GPU BUILDER STEP 4] draw_calls=%d/125 (hard 150) | primitives=%d/120000" % [s4_dc, s4_tris])
		_check(s4_dc <= MAX_BUILDER_DRAW_CALLS and s4_tris <= MAX_VISIBLE_TRIANGLES, "LIVE GPU Step 4 <=125 dc (%d dc, %d tris)" % [s4_dc, s4_tris])
		_maybe_capture_window(capture_dir, "builder_step4_appearance.png")

	# Unspent Build Points Lock-In Guard verification
	builder_ui.adjust_stat("stamina", -10)
	var pts_before_guard: int = builder_ui.get_points_remaining()
	var blocked_lock: PlayerData = builder_ui.lock_in_myplayer()
	_check(
		pts_before_guard == 10 and blocked_lock == null and _bus_received_player == null
		and builder_ui.is_unspent_warning_visible() and not builder_ui.is_showing_confirmation(),
		"unspent points Lock-In guard blocks lock-in cleanly when pts_left=%d > 0 & shows inline warning" % pts_before_guard
	)
	if is_live_gpu:
		await _wait_frames(4)
		_maybe_capture_window(capture_dir, "builder_step4_unspent_warning.png")

	var rem_after_auto: int = builder_ui.auto_spend_remaining_points()
	_check(
		rem_after_auto == 0 and not builder_ui.is_unspent_warning_visible(),
		"AUTO-SPEND REMAINING spends all remaining points cleanly (pts_left=%d) & dismisses warning" % rem_after_auto
	)

	# Final Confirm ("LOCK IN MYPLAYER"): emits EventBus.myplayer_created, saves local draft, validates cleanly
	var locked_player: PlayerData = builder_ui.lock_in_myplayer()
	var loaded_draft: PlayerData = ResourceLoader.load(MyPlayerBuilderUi.SAVE_DRAFT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PlayerData
	_check(
		locked_player != null and _bus_received_player != null and _bus_received_player.display_name == "Devon Carter"
		and locked_player.validate(true).is_empty() and builder_ui.is_showing_confirmation()
		and loaded_draft != null and loaded_draft.validate(true).is_empty() and loaded_draft.build_name == locked_player.build_name,
		"LOCK IN MYPLAYER emits EventBus.myplayer_created, validates cleanly & saves draft (%s)" % MyPlayerBuilderUi.SAVE_DRAFT_PATH
	)

	if is_live_gpu:
		await _wait_frames(6)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var b_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var b_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE GPU BUILDER CONFIRM] draw_calls=%d/125 (hard 150) | primitives=%d/120000" % [b_dc, b_tris])
		_check(b_dc <= MAX_BUILDER_DRAW_CALLS, "LIVE gl_compatibility Builder Confirm draw calls %d <= 125" % b_dc)
		_check(b_tris <= MAX_VISIBLE_TRIANGLES, "LIVE gl_compatibility Builder Confirm primitives %d <= 120,000" % b_tris)
		_maybe_capture_window(capture_dir, "builder_confirm.png")

	# Verify Dev Sandbox round-trip + PRO_ARENA 6P live check
	shell.set_shell_mode(MainShell.MODE_DEV_SHOWCASE)
	_check(
		shell.get_shell_mode() == MainShell.MODE_DEV_SHOWCASE and not builder_ui.visible and shell.get_showcase_hud().visible,
		"DEV SANDBOX mode toggles cleanly from Builder UI"
	)

	if is_live_gpu:
		shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA)
		showcase.set_view_mode(RigShowcaseController.VIEW_MODE_6P)
		stage.set_hero_camera_mode(false, true)
		await _wait_frames(8)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var pro_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pro_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE gl_compatibility PRO_ARENA 6P] draw_calls=%d/150 | primitives=%d/120000" % [pro_dc, pro_tris])
		_check(pro_dc <= MAX_DRAW_CALLS, "LIVE gl_compatibility PRO_ARENA 6P draw calls %d <= 150" % pro_dc)
		_check(pro_tris <= MAX_VISIBLE_TRIANGLES, "LIVE gl_compatibility PRO_ARENA 6P primitives %d <= 120,000" % pro_tris)
		_maybe_capture_window(capture_dir, "pro_arena_6p.png")

	shell.set_shell_mode(MainShell.MODE_BUILDER)
	_check(
		shell.get_shell_mode() == MainShell.MODE_BUILDER and builder_ui.visible,
		"switching back from DEV SANDBOX restores MyPLAYER Builder cleanly"
	)

	if bus != null and bus.is_connected("myplayer_created", bus_cb):
		bus.disconnect("myplayer_created", bus_cb)

	root.remove_child(shell)
	shell.free()


func _maybe_capture_window(capture_dir: String, filename: String) -> void:
	if capture_dir.is_empty():
		return
	var img: Image = root.get_texture().get_image()
	if img == null or img.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	var out_path: String = capture_dir.path_join(filename)
	var err: Error = img.save_png(out_path)
	if err == OK:
		print("  [CAPTURE] saved %s (%dx%d)" % [out_path, img.get_width(), img.get_height()])
