extends SceneTree
## Phase 0 automated headless verification suite.
## Run via: godot --headless --script res://tests/test_phase0_bootstrap.gd

const EXPECTED_SCRIPTS: PackedStringArray = [
	"res://scripts/data/player_data.gd",
	"res://scripts/data/team_data.gd",
	"res://scripts/data/key_game_data.gd",
	"res://scripts/data/story_node_data.gd",
	"res://scripts/data/choice_data.gd",
	"res://scripts/data/body_type_data.gd",
	"res://scripts/data/venue_palette_data.gd",
	"res://scripts/data/teammate_grade_config.gd",
	"res://scripts/core/main_shell.gd",
	"res://scripts/ui/perf_debug_hud.gd",
]

var _passed_count: int = 0
var _failed_count: int = 0


func _init() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== OPEN LANE: PHASE 0 BOOTSTRAP VERIFICATION ===")
	_test_project_settings()
	_test_scripts_compile()
	_test_player_data()
	_test_team_data()
	_test_key_game_data()
	_test_story_node_data()
	_test_choice_data()
	_test_body_type_data()
	_test_venue_palette_data()
	_test_teammate_grade_config()
	_test_main_scene_boot_shell()

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 0 bootstrap verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 0 VERIFICATION: PASS")
		quit(0)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("  [PASS] %s" % label)
	else:
		_failed_count += 1
		push_error("  [FAIL] %s" % label)
		print("  [FAIL] %s" % label)


func _test_project_settings() -> void:
	print("[1/11] Project Settings & Guardrails")
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	var mobile_renderer: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))
	var untyped_warn: int = int(ProjectSettings.get_setting("debug/gdscript/warnings/untyped_declaration", 0))

	_check(main_scene == "res://scenes/main.tscn", "main_scene points to res://scenes/main.tscn")
	_check(renderer == "gl_compatibility", "desktop renderer is gl_compatibility")
	_check(mobile_renderer == "gl_compatibility", "mobile renderer is gl_compatibility")
	_check(untyped_warn == 2, "strict GDScript untyped_declaration=2 enabled")


func _test_scripts_compile() -> void:
	print("[2/11] Script Compilation")
	for script_path: String in EXPECTED_SCRIPTS:
		var loaded: Resource = ResourceLoader.load(script_path)
		var script: GDScript = loaded as GDScript
		_check(script != null and script.can_instantiate(), "compiled & instantiable: %s" % script_path)


func _test_player_data() -> void:
	print("[3/11] PlayerData Schema (Section 14.1)")
	var rival: PlayerData = PlayerData.new()
	rival.player_id = &"NPC_21"
	rival.display_name = "Dante Novak"
	rival.nickname = "Glass"
	rival.position = PlayerData.Position.SF
	rival.jersey_number = "1"
	rival.height_m = 2.01
	rival.weight_lbs = 212
	rival.wingspan_delta_in = 5
	rival.body_type = PlayerData.BodyBuild.SLIM
	rival.skin_swatch_idx = 2
	rival.hair_style_id = &"shaggy_mop"
	rival.accessories = PackedStringArray(["double_sleeve", "white_headband"])
	rival.ratings["shooting"] = 88
	rival.ratings["finishing"] = 84
	rival.verbal_tic = "Too small, Dayton."
	rival.blip_pitch_hz = 245.0
	rival.relationship = -20

	_check(rival.validate(true).is_empty(), "NPC_21 Dante Novak passes playable validation")
	_check(rival.get_role_noun() == "wing", "SF maps to role noun 'wing'")
	_check(rival.get_rating("shooting") == 88, "get_rating('shooting') returns 88")

	# Verify per-instance dictionary isolation
	var other: PlayerData = PlayerData.new()
	_check(other.get_rating("shooting") == 60, "ratings dictionary is isolated per instance")

	# Verify civilian NPC bounds (Evelyn NPC_02: 1.69m, 148 lb)
	var evelyn: PlayerData = PlayerData.new()
	evelyn.player_id = &"NPC_02"
	evelyn.display_name = "Evelyn"
	evelyn.nickname = "Ma"
	evelyn.height_m = 1.69
	evelyn.weight_lbs = 148
	evelyn.skin_swatch_idx = 7
	evelyn.hair_style_id = &"dreads_tied"
	evelyn.verbal_tic = "Eat first, talk later."
	evelyn.blip_pitch_hz = 340.0
	_check(evelyn.validate(false).is_empty(), "NPC_02 Evelyn passes non-playing NPC validation")
	_check(not evelyn.validate(true).is_empty(), "playable validation rejects heights < 1.75m")

	# Negative space: invalid hair style & jersey number
	var bad_player: PlayerData = PlayerData.new()
	bad_player.player_id = &"BAD"
	bad_player.display_name = "Invalid"
	bad_player.jersey_number = "100"
	bad_player.hair_style_id = &"mohawk_unapproved"
	_check(bad_player.validate(true).size() >= 2, "invalid jersey & hair style rejected")


func _test_team_data() -> void:
	print("[4/11] TeamData Schema (Section 14.2)")
	var cavs: TeamData = TeamData.new()
	cavs.team_id = &"NBA_CLE"
	cavs.team_name = "Cleveland Cavaliers"
	cavs.city = "Cleveland, OH"
	cavs.league_tier = TeamData.LeagueTier.NBA_EAST
	cavs.venue_preset = &"PRO_ARENA"
	cavs.primary_color = Color("#860038")
	cavs.accent_color = Color("#FDBB30")
	cavs.playstyle_tag = &"TWIN_TOWER_DRIVE"
	cavs.roster_ids = [&"CLE_1", &"CLE_2", &"CLE_3"]
	cavs.rivalry_hook = "Home-state Ohio anchor."

	_check(cavs.validate().is_empty(), "NBA_CLE sample passes validation")

	var bad_team: TeamData = TeamData.new()
	bad_team.team_id = &"FAKE_TEAM"
	bad_team.team_name = "Fake"
	bad_team.city = "Nowhere"
	bad_team.venue_preset = &"MOON_COURT"
	_check(bad_team.validate().size() >= 2, "invalid team prefix & venue preset rejected")


func _test_key_game_data() -> void:
	print("[5/11] KeyGameData Schema (Section 14.3)")
	var kg: KeyGameData = KeyGameData.new()
	kg.key_game_id = &"KG_06"
	kg.act_index = 3
	kg.title = "The VoltEdge Clause"
	kg.opponent_team_id = &"NCAA_NOVA"
	kg.rival_npc_id = &""
	kg.rule_twist_id = &"DOUBLE_TOV_PENALTY"
	kg.win_condition = "WIN_AND_TOV_LE_1"
	kg.pre_node_id = &"SN_KG06_PRE"
	kg.mid_node_id = &"SN_KG06_MID"
	kg.post_node_id = &"SN_KG06_POST"
	kg.choice_ids = [&"CH_06A", &"CH_06B"]
	kg.loss_branch_node_id = &"SN_KG06_LOSS"
	kg.reward_perk_id = &"PERK_CLEAR_CONSCIENCE"

	_check(kg.validate().is_empty(), "KG_06 sample passes validation")

	var bad_kg: KeyGameData = KeyGameData.new()
	bad_kg.key_game_id = &"MATCH_99"
	bad_kg.act_index = 9
	_check(bad_kg.validate().size() >= 2, "invalid KeyGame prefix & act_index rejected")


func _test_story_node_data() -> void:
	print("[6/11] StoryNodeData Schema (Section 14.4)")
	var node: StoryNodeData = StoryNodeData.new()
	node.node_id = &"SN_KG06_POST"
	node.cutscene_shot_id = &"CS_04"
	node.speaker_id = &"NPC_18"
	node.line_text = "Both paths hurt. Decide who you can face."
	node.gesture_anim = &"gesture_clipboard"
	node.next_node_id = &""
	node.choice_ids = [&"CH_06A", &"CH_06B"]
	node.post_feed_id = &""

	_check(node.validate().is_empty(), "SN_KG06_POST sample passes validation")

	var token_node: StoryNodeData = StoryNodeData.new()
	token_node.node_id = &"SN_TOKEN"
	token_node.speaker_id = &"NPC_11"
	token_node.line_text = "Watch that {ROLE_NOUN} with the {SIGNATURE_TAG} touch, [LAST_NAME]."
	_check(
		token_node.resolve_line("big", "rim-wrecker", "Carter") == "Watch that big with the rim-wrecker touch, Carter.",
		"StoryNodeData resolves {ROLE_NOUN}, {SIGNATURE_TAG}, [LAST_NAME]"
	)

	var long_node: StoryNodeData = StoryNodeData.new()
	long_node.node_id = &"SN_LONG"
	long_node.speaker_id = &"NPC_01"
	long_node.line_text = "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen"
	long_node.next_node_id = &"SN_NEXT"
	long_node.choice_ids = [&"CH_01A"]
	_check(long_node.validate().size() == 2, "19-word dialogue & conflicting next_node/choice_ids rejected")


func _test_choice_data() -> void:
	print("[7/11] ChoiceData Schema (Section 14.5)")
	var choice: ChoiceData = ChoiceData.new()
	choice.choice_id = &"CH_06B"
	choice.label_text = "Rip clause & save Ray's clinic"
	choice.draft_stock_delta = 0
	choice.chemistry_delta = 10
	choice.sponsor_rep_delta = -35
	choice.coach_trust_delta = 5
	choice.npc_rel_deltas = {
		&"NPC_04": 30,
		&"NPC_02": 20,
	}
	choice.set_flags = PackedStringArray(["FLAG_RAY_SAVED", "FLAG_VOLTEDGE_SUIT"])
	choice.target_node_id = &"SN_KG06_SAVE_RAY"
	choice.triggered_post_id = &"POST_23"

	_check(choice.validate().is_empty(), "CH_06B sample passes validation")

	var bad_choice: ChoiceData = ChoiceData.new()
	bad_choice.choice_id = &"CH_BAD"
	bad_choice.label_text = "This button label definitely has way more than eight words"
	bad_choice.chemistry_delta = 150
	_check(bad_choice.validate().size() == 2, ">8-word choice label & out-of-range delta rejected")


func _test_body_type_data() -> void:
	print("[8/11] BodyTypeData & Rig Presets")
	var slim: BodyTypeData = BodyTypeData.create_preset(PlayerData.BodyBuild.SLIM)
	var avg: BodyTypeData = BodyTypeData.create_preset(PlayerData.BodyBuild.AVG)
	var heavy: BodyTypeData = BodyTypeData.create_preset(PlayerData.BodyBuild.HEAVY)

	_check(slim.validate().is_empty(), "SLIM preset validates cleanly")
	_check(avg.validate().is_empty(), "AVG preset validates cleanly")
	_check(heavy.validate().is_empty(), "HEAVY preset validates cleanly")
	_check(BodyTypeData.JOINT_NAMES.size() == 17, "canonical rig has 17 named joints")
	_check(BodyTypeData.SKIN_SWATCHES.size() == 10, "skin palette has 10 swatches (S1..S10)")
	_check(is_equal_approx(avg.head_scale, 1.0), "default realistic athletic head_scale is 1.0")
	_check(
		avg.compute_arm_length_scale(-6) < avg.compute_arm_length_scale(0)
		and avg.compute_arm_length_scale(0) < avg.compute_arm_length_scale(6),
		"wingspan delta (-6..+6 in) monotonically scales arm length"
	)


func _test_venue_palette_data() -> void:
	print("[9/11] VenuePaletteData Exact Hex Palettes & Light Budgets")
	var expected_hex: Dictionary[StringName, PackedStringArray] = {
		VenuePaletteData.PRESET_DRIVEWAY: PackedStringArray(["#d8a86a", "#8f7f70", "#ffcf8a", "#7c97ab", "#e4572e", "#c0392b"]),
		VenuePaletteData.PRESET_PARK: PackedStringArray(["#b9cfb4", "#8a9a80", "#fff1cc", "#7b9bb8", "#f0b429", "#c0392b"]),
		VenuePaletteData.PRESET_SCHOOL_GYM: PackedStringArray(["#cdb88f", "#8c7e66", "#fff3d1", "#7f93aa", "#a3302b", "#c0392b"]),
		VenuePaletteData.PRESET_COLLEGE_ARENA: PackedStringArray(["#5e6068", "#8a8792", "#fff5de", "#6a86ab", "#f2a900", "#d6342c"]),
		VenuePaletteData.PRESET_PRO_ARENA: PackedStringArray(["#2a2b31", "#5a5a64", "#fff7e6", "#6a88b0", "#f2a900", "#d6342c"]),
	}

	for preset_id: StringName in VenuePaletteData.VALID_PRESETS:
		var palette: VenuePaletteData = VenuePaletteData.create_preset(preset_id)
		_check(palette.validate().is_empty(), "%s preset passes budget validation" % String(preset_id))
		_check(palette.get_total_light_count() <= 6, "%s total lights <= 6" % String(preset_id))
		var colors: PackedColorArray = palette.to_palette_array()
		var hex_list: PackedStringArray = expected_hex[preset_id]
		var all_match: bool = colors.size() == 6
		for slot_idx: int in range(6):
			if not colors[slot_idx].is_equal_approx(Color(hex_list[slot_idx])):
				all_match = false
				break
		_check(all_match, "%s matches all 6 exact spec hex colors" % String(preset_id))

	var pro: VenuePaletteData = VenuePaletteData.create_preset(VenuePaletteData.PRESET_PRO_ARENA)
	var cavs_override: VenuePaletteData = pro.with_team_accent(Color("#860038"))
	_check(
		cavs_override.to_palette_array()[VenuePaletteData.SLOT_ACCENT].is_equal_approx(Color("#860038"))
		and pro.to_palette_array()[VenuePaletteData.SLOT_ACCENT].is_equal_approx(Color("#f2a900")),
		"with_team_accent overrides slot [4] immutably"
	)

	var invalid_pro: VenuePaletteData = VenuePaletteData.create_preset(VenuePaletteData.PRESET_PRO_ARENA)
	invalid_pro.allow_fixture_flicker = true
	invalid_pro.fixture_light_count = 5
	_check(invalid_pro.validate().size() >= 2, "flicker on PRO_ARENA & >4 fixtures rejected")


func _test_teammate_grade_config() -> void:
	print("[10/11] TeammateGradeConfig Formula, Skill Points & Coach Trust")
	var cfg: TeammateGradeConfig = TeammateGradeConfig.new()
	_check(cfg.validate().is_empty(), "default TeammateGradeConfig validates cleanly")

	# 4 FGM (8) + 2 3PM (2) + 2 AST (3) + 1 STL (1) + 1 REB (0.7) = 14.7 over 4.0 min -> A+ (3 SP)
	var great_score: float = cfg.compute_normalized_score(4, 2, 2, 1, 0, 1, 0, 0, 4.0)
	_check(is_equal_approx(great_score, 14.7), "exact formula yields 14.7 for A+ statline")
	_check(cfg.get_grade_label(great_score) == "A+", "14.7 maps to grade A+")
	_check(cfg.get_skill_points(great_score) == 3, "A+ awards 3 Skill Points")

	# Bad statline: 0 FGM, 2 TOV (-3.0), 2 contested misses (-1.0) = -4.0 -> F (0 SP)
	var bad_score: float = cfg.compute_normalized_score(0, 0, 0, 0, 0, 0, 2, 2, 4.0)
	_check(is_equal_approx(bad_score, -4.0), "exact formula yields -4.0 for F statline")
	_check(cfg.get_grade_label(bad_score) == "F", "-4.0 maps to grade F")
	_check(cfg.get_skill_points(bad_score) == 0, "F awards 0 Skill Points")

	# Minute floor guard prevents division by zero
	var safe_score: float = cfg.compute_normalized_score(1, 0, 0, 0, 0, 0, 0, 0, 0.0)
	_check(not is_nan(safe_score) and not is_inf(safe_score), "zero minutes guarded by min_minutes_floor")

	# Coach Trust Role Tiers
	_check(TeammateGradeConfig.get_role_tier(19) == TeammateGradeConfig.RoleTier.BENCH_END, "Trust 19 -> Bench End")
	_check(TeammateGradeConfig.get_role_tier(20) == TeammateGradeConfig.RoleTier.ROTATION, "Trust 20 -> Rotation")
	_check(TeammateGradeConfig.get_role_tier(49) == TeammateGradeConfig.RoleTier.ROTATION, "Trust 49 -> Rotation")
	_check(TeammateGradeConfig.get_role_tier(50) == TeammateGradeConfig.RoleTier.STARTER, "Trust 50 -> Starter")
	_check(TeammateGradeConfig.get_role_tier(79) == TeammateGradeConfig.RoleTier.STARTER, "Trust 79 -> Starter")
	_check(TeammateGradeConfig.get_role_tier(80) == TeammateGradeConfig.RoleTier.FRANCHISE, "Trust 80 -> Franchise")


func _test_main_scene_boot_shell() -> void:
	print("[11/11] Dual-Resolution Boot Shell (scenes/main.tscn)")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly as PackedScene")
	if packed == null:
		return

	var main_node: MainShell = packed.instantiate() as MainShell
	_check(main_node != null, "scenes/main.tscn instantiates as MainShell")
	if main_node == null:
		return

	root.add_child(main_node)

	var sub_vp: SubViewport = main_node.get_world_viewport()
	var expected_vp: Vector2i = MainShell.compute_native_viewport_size(
		main_node.get_viewport().get_visible_rect().size,
		main_node.get_render_scale()
	)
	_check(
		sub_vp != null and sub_vp.size == expected_vp and sub_vp.size != Vector2i(960, 540),
		"WorldSubViewport matches native viewport resolution (%s)" % str(sub_vp.size if sub_vp != null else Vector2i.ZERO)
	)

	var world_display: TextureRect = main_node.get_node_or_null("%WorldDisplay") as TextureRect
	_check(
		world_display != null and world_display.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR,
		"WorldDisplay uses TEXTURE_FILTER_LINEAR for crisp native-res presentation"
	)
	_check(
		world_display != null and sub_vp != null and world_display.texture == sub_vp.get_texture(),
		"WorldDisplay bound to WorldSubViewport ViewportTexture"
	)

	var world_env: WorldEnvironment = main_node.get_node_or_null("%BootWorldEnvironment") as WorldEnvironment
	_check(
		world_env != null and world_env.environment != null and not world_env.environment.glow_enabled,
		"WorldEnvironment disables bloom (glow_enabled == false)"
	)

	var key_light: DirectionalLight3D = main_node.get_node_or_null("%BootKeyLight") as DirectionalLight3D
	var fill_light: DirectionalLight3D = main_node.get_node_or_null("%BootFillLight") as DirectionalLight3D
	var cam: Camera3D = main_node.get_node_or_null("%BootCamera") as Camera3D
	_check(key_light != null and is_equal_approx(key_light.light_energy, 1.6), "Key light energy == 1.6")
	_check(fill_light != null and is_equal_approx(fill_light.light_energy, 0.5), "Fill light energy == 0.5")
	_check(cam != null and is_equal_approx(cam.fov, 55.0), "BootCamera FOV == 55.0")

	var world_layer: CanvasLayer = main_node.get_node_or_null("WorldDisplayLayer") as CanvasLayer
	var hud_layer: CanvasLayer = main_node.get_node_or_null("HudLayer") as CanvasLayer
	_check(
		world_layer != null and hud_layer != null and hud_layer.layer > world_layer.layer,
		"Native HudLayer composites above WorldDisplayLayer"
	)

	var perf_hud: PerfDebugHud = main_node.get_perf_debug_hud()
	_check(perf_hud != null and perf_hud.is_expanded(), "PerfDebugHud mounted and expanded at boot")
	if perf_hud != null:
		perf_hud.toggle_expanded()
		_check(not perf_hud.is_expanded(), "PerfDebugHud toggles OFF cleanly")
		perf_hud.toggle_expanded()
		_check(perf_hud.is_expanded(), "PerfDebugHud toggles ON cleanly")
		_check(perf_hud.is_within_budget(), "Boot shell draw calls & triangles within budget")

	# Verify native full-viewport display rect & render-scale helper math
	var rect_1080p: Rect2 = MainShell.compute_display_rect(Vector2(1920.0, 1080.0))
	var rect_20_9: Rect2 = MainShell.compute_display_rect(Vector2(2400.0, 1080.0))
	var rect_720p: Rect2 = MainShell.compute_display_rect(Vector2(1280.0, 720.0))
	_check(rect_1080p == Rect2(Vector2(0.0, 0.0), Vector2(1920.0, 1080.0)), "1080p fills native display rect")
	_check(rect_20_9 == Rect2(Vector2(0.0, 0.0), Vector2(2400.0, 1080.0)), "2400x1080 ultrawide fills native display rect")
	_check(rect_720p == Rect2(Vector2(0.0, 0.0), Vector2(1280.0, 720.0)), "1280x720 fills cleanly at 16:9")

	root.remove_child(main_node)
	main_node.free()
