extends SceneTree
## Phase 1 automated headless verification suite.
## Run via: godot --headless --script res://tests/test_phase1_venues.gd

const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_DRAW_CALLS: int = 150
const MAX_LIGHTS_PER_SURFACE: int = 6

const PHASE1_SCRIPTS: PackedStringArray = [
	"res://scripts/core/event_bus.gd",
	"res://scripts/rendering/mesh_builder.gd",
	"res://scripts/rendering/venue_build_result.gd",
	"res://scripts/rendering/venue_builder.gd",
	"res://scripts/rendering/crowd_system.gd",
	"res://scripts/rendering/venue_stage.gd",
	"res://scripts/ui/phase1_showcase_hud.gd",
]

const PHASE1_SHADERS: PackedStringArray = [
	"res://shaders/toon_flat.gdshader",
	"res://shaders/outline_hull.gdshader",
	"res://shaders/posterize_display.gdshader",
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
var _last_bus_preset: StringName = &""
var _last_bus_accent: Color = Color.BLACK


func _init() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== OPEN LANE: PHASE 1 VENUES, SHADERS & CROWD VERIFICATION ===")
	_test_procedural_asset_policy()
	_test_event_bus_autoload()
	_test_scripts_and_shaders_compile()
	_test_all_five_venues_and_budgets()
	_test_team_accent_overrides()
	_test_crowd_reactions_and_batching()
	_test_posterize_and_intro_fade()

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 1 verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 1 VERIFICATION: PASS")
		quit(0)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("  [PASS] %s" % label)
	else:
		_failed_count += 1
		push_error("  [FAIL] %s" % label)
		print("  [FAIL] %s" % label)


func _on_bus_venue_changed(preset: StringName, accent: Color) -> void:
	_last_bus_preset = preset
	_last_bus_accent = accent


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


func _test_event_bus_autoload() -> void:
	print("[2/7] EventBus Autoload Registration")
	var bus: Node = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload mounted at /root/EventBus")
	if bus != null:
		_check(bus.has_signal("venue_changed"), "EventBus declares venue_changed")
		_check(bus.has_signal("crowd_reaction_requested"), "EventBus declares crowd_reaction_requested")
		_check(bus.has_signal("posterize_toggled"), "EventBus declares posterize_toggled")
		_check(bus.has_signal("intro_fade_requested"), "EventBus declares intro_fade_requested")
		_check(bus.has_signal("debug_hud_toggled"), "EventBus declares debug_hud_toggled")


func _test_scripts_and_shaders_compile() -> void:
	print("[3/7] Phase 1 Scripts & Compatibility Shaders")
	for script_path: String in PHASE1_SCRIPTS:
		var script: GDScript = ResourceLoader.load(script_path) as GDScript
		_check(script != null and script.can_instantiate(), "compiled script: %s" % script_path)

	for shader_path: String in PHASE1_SHADERS:
		var shader: Shader = ResourceLoader.load(shader_path) as Shader
		var valid: bool = shader != null and not shader.code.strip_edges().is_empty()
		var mat: ShaderMaterial = ShaderMaterial.new()
		if valid:
			mat.shader = shader
		_check(valid and mat.shader == shader, "loaded GL Compatibility shader: %s" % shader_path)


func _test_all_five_venues_and_budgets() -> void:
	print("[4/7] All 5 Procedural Venues, Exact Scale, Normals & Budgets")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly")
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)
	var stage: VenueStage = shell.get_venue_stage()
	_check(stage != null, "VenueStage mounted inside WorldSubViewport/WorldRoot")

	print("  --- PER-VENUE GEOMETRY & BUDGET REPORT ---")
	for preset_id: StringName in VenuePaletteData.VALID_PRESETS:
		var res: VenueBuildResult = shell.apply_venue(preset_id)
		var crowd: CrowdSystem = stage.get_crowd_system()
		var light_count: int = stage.get_active_light_count()
		var total_tris: int = stage.get_total_scene_triangles()
		var total_draw_calls: int = stage.get_total_scene_draw_calls()
		var is_outdoor: bool = (
			preset_id == VenuePaletteData.PRESET_DRIVEWAY
			or preset_id == VenuePaletteData.PRESET_PARK
		)

		print(
			(
				"  [%s] rim_top=%.4fm | court=%.1fx%.1fm | 3pt=%.2fm | net=%s | lights=%d/6 (flicker=%s) | "
				+ "venue_tris=%d (+%d outline) | crowd=%d (%d tris, %d dc) | TOTAL: %d/%d tris, %d/%d draw_calls"
			) % [
				String(preset_id),
				res.rim_top_y,
				res.court_size.x,
				res.court_size.y,
				res.three_point_radius,
				"CHAIN" if res.uses_chain_net else "NYLON",
				light_count,
				"ON" if stage.is_fixture_flicker_active() else "OFF",
				res.base_triangle_count,
				res.outline_triangle_count,
				crowd.get_active_spectator_count(),
				crowd.get_active_triangle_count(),
				crowd.get_active_draw_call_count(),
				total_tris,
				MAX_VISIBLE_TRIANGLES,
				total_draw_calls,
				MAX_DRAW_CALLS,
			]
		)

		_check(absf(res.rim_top_y - 3.05) <= 0.02, "%s rim top within 3.05m +/- 0.02m (%.4fm)" % [String(preset_id), res.rim_top_y])
		_check(
			is_equal_approx(res.court_size.x, 15.0) and is_equal_approx(res.court_size.y, 14.0),
			"%s court size exact 15.0m x 14.0m" % String(preset_id)
		)
		_check(is_equal_approx(res.three_point_radius, 6.75), "%s 3pt arc radius exact 6.75m" % String(preset_id))
		_check(res.uses_chain_net == is_outdoor, "%s net type matches tier (chain=%s)" % [String(preset_id), str(is_outdoor)])
		_check(light_count <= MAX_LIGHTS_PER_SURFACE, "%s light count %d <= 6" % [String(preset_id), light_count])
		_check(
			stage.is_fixture_flicker_active() == is_outdoor,
			"%s fixture flicker restricted to DRIVEWAY/PARK (%s)" % [String(preset_id), str(is_outdoor)]
		)
		_check(total_tris <= MAX_VISIBLE_TRIANGLES, "%s total triangles %d <= 120,000" % [String(preset_id), total_tris])
		_check(total_draw_calls <= MAX_DRAW_CALLS, "%s total draw calls %d <= 150" % [String(preset_id), total_draw_calls])
		_check(_verify_court_normals_upward(res.court_mesh), "%s court surface normals face upward (+Y)" % String(preset_id))
		_check(_verify_hero_prop_colors(res.hero_props_mesh), "%s HeroPropsZone has bright backboard & orange rim vertex colors" % String(preset_id))

		if preset_id == VenuePaletteData.PRESET_DRIVEWAY:
			_check(crowd.get_active_spectator_count() == 0, "DRIVEWAY has 0 crowd spectators")
		else:
			_check(crowd.get_active_spectator_count() > 0, "%s spawns active MultiMesh crowd (%d)" % [String(preset_id), crowd.get_active_spectator_count()])

	root.remove_child(shell)
	shell.free()


func _verify_court_normals_upward(court_mesh: ArrayMesh) -> bool:
	if court_mesh == null or court_mesh.get_surface_count() <= 0:
		return false
	var arrays: Array = court_mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	if normals.is_empty():
		return false
	var upward_count: int = 0
	for n: Vector3 in normals:
		if n.y > 0.9:
			upward_count += 1
	# Virtually all court vertices (floor planks, apron, lines) face +Y (except tiny driveway oil-stain rim sides)
	return float(upward_count) / float(normals.size()) > 0.90


func _verify_hero_prop_colors(hero_mesh: ArrayMesh) -> bool:
	if hero_mesh == null or hero_mesh.get_surface_count() <= 0:
		return false
	var arrays: Array = hero_mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var has_bright_backboard: bool = false
	var has_orange_rim: bool = false
	for c: Color in colors:
		if c.get_luminance() > 0.72 and c.a > 0.5:
			has_bright_backboard = true
		if c.r > 0.75 and c.g > 0.25 and c.b < 0.30 and c.a > 0.5:
			has_orange_rim = true
		if has_bright_backboard and has_orange_rim:
			return true
	return false


func _test_team_accent_overrides() -> void:
	print("[5/7] Team Color Accent Override (Real Narrative Bible Teams)")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	var bus: Node = root.get_node_or_null("EventBus")
	var cb: Callable = Callable(self, "_on_bus_venue_changed")
	if bus != null:
		bus.connect("venue_changed", cb)

	# 1) HS: Dunbar High School (#1D4ED8 / #F8FAFC)
	shell.apply_venue(VenuePaletteData.PRESET_SCHOOL_GYM, Color("#1D4ED8"), Color("#F8FAFC"))
	_check(
		shell.get_active_palette().accent_color.is_equal_approx(Color("#F8FAFC"))
		and _last_bus_preset == VenuePaletteData.PRESET_SCHOOL_GYM
		and _last_bus_accent.is_equal_approx(Color("#F8FAFC")),
		"HS Dunbar accent (#F8FAFC) overrides SCHOOL_GYM slot [4] & emits EventBus"
	)

	# 2) NCAA: University of Dayton (#CE1141 / #004B8D)
	shell.apply_venue(VenuePaletteData.PRESET_COLLEGE_ARENA, Color("#CE1141"), Color("#004B8D"))
	_check(
		shell.get_active_palette().accent_color.is_equal_approx(Color("#004B8D"))
		and _last_bus_preset == VenuePaletteData.PRESET_COLLEGE_ARENA,
		"NCAA Dayton accent (#004B8D) overrides COLLEGE_ARENA slot [4]"
	)

	# 3) NBA: Cleveland Cavaliers (#860038 / #FDBB30)
	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"))
	_check(
		shell.get_active_palette().accent_color.is_equal_approx(Color("#FDBB30"))
		and _last_bus_preset == VenuePaletteData.PRESET_PRO_ARENA,
		"NBA Cleveland Cavaliers accent (#FDBB30) overrides PRO_ARENA slot [4]"
	)

	# 4) Verify switching to UCLA then resetting to Venue Default resets BOTH primary and accent colors
	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#2D68C4"), Color("#F2A900"))
	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA)
	var default_pro_primary: Color = VenueBuilder.get_default_primary_color(VenuePaletteData.PRESET_PRO_ARENA)
	var default_pro_accent: Color = VenuePaletteData.create_preset(VenuePaletteData.PRESET_PRO_ARENA).accent_color
	_check(
		shell.get_venue_stage().get_active_team_primary().is_equal_approx(default_pro_primary)
		and shell.get_active_palette().accent_color.is_equal_approx(default_pro_accent),
		"Venue Default cleanly resets BOTH primary (#252832) and accent (#f2a900) on PRO_ARENA"
	)

	if bus != null and bus.is_connected("venue_changed", cb):
		bus.disconnect("venue_changed", cb)

	root.remove_child(shell)
	shell.free()


func _test_crowd_reactions_and_batching() -> void:
	print("[6/7] MultiMesh Crowd Variants, Palettes & Reaction States")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"))
	var crowd: CrowdSystem = shell.get_venue_stage().get_crowd_system()

	_check(crowd.get_variant_count() >= 8, "CrowdSystem builds >= 8 distinct spectator variants (%d)" % crowd.get_variant_count())
	_check(crowd.get_palette_pick_count() == 12, "CrowdSystem exposes 12 palette picks")
	_check(crowd.get_active_draw_call_count() <= 8, "Crowd batched cleanly into <= 8 MultiMesh draw calls (%d)" % crowd.get_active_draw_call_count())

	# Verify palette saturation/luminance spread & GLES3 use_colors + use_custom_data wiring
	var picks: PackedColorArray = crowd.get_palette_picks()
	var saturated_picks: int = 0
	var min_luma: float = 1.0
	var max_luma: float = 0.0
	for p: Color in picks:
		if p.s > 0.35 and p.v > 0.40:
			saturated_picks += 1
		var l: float = p.get_luminance()
		min_luma = minf(min_luma, l)
		max_luma = maxf(max_luma, l)
	_check(
		saturated_picks >= 6 and (max_luma - min_luma) > 0.45,
		"CrowdSystem 12 palette picks have vibrant saturation (%d/12) & luminance spread (%.2f)" % [saturated_picks, max_luma - min_luma]
	)

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	_check(
		toon_shader != null and toon_shader.code.contains("varying vec4 v_instance_custom") and toon_shader.code.contains("v_instance_custom = INSTANCE_CUSTOM"),
		"toon_flat.gdshader passes INSTANCE_CUSTOM via varying to fragment()"
	)

	# Count MultiMeshInstance3D children directly & verify use_colors + use_custom_data enabled for GLES3
	var mmi_count: int = 0
	var all_mm_wired: bool = true
	for child: Node in crowd.get_children():
		if child is MultiMeshInstance3D:
			mmi_count += 1
			var mm: MultiMesh = (child as MultiMeshInstance3D).multimesh
			if mm == null or not mm.use_colors or not mm.use_custom_data:
				all_mm_wired = false
	_check(mmi_count == 8 and all_mm_wired, "CrowdSystem renders via 8 MultiMeshInstance3D nodes with use_colors & use_custom_data")

	var first_mesh_before: Mesh = (crowd.get_child(0) as MultiMeshInstance3D).multimesh.mesh

	var bus: Node = root.get_node_or_null("EventBus")
	bus.emit_signal("crowd_reaction_requested", CrowdSystem.STATE_IDLE)
	crowd.step_animation(0.20)
	var xf_idle: Transform3D = crowd.get_first_active_transform()
	_check(crowd.get_reaction_state() == CrowdSystem.STATE_IDLE, "EventBus transitions crowd to IDLE")

	bus.emit_signal("crowd_reaction_requested", CrowdSystem.STATE_CHEER)
	crowd.step_animation(0.15)
	var xf_cheer: Transform3D = crowd.get_first_active_transform()
	_check(crowd.get_reaction_state() == CrowdSystem.STATE_CHEER, "EventBus transitions crowd to CHEER")

	bus.emit_signal("crowd_reaction_requested", CrowdSystem.STATE_GROAN)
	crowd.step_animation(0.15)
	var xf_groan: Transform3D = crowd.get_first_active_transform()
	_check(crowd.get_reaction_state() == CrowdSystem.STATE_GROAN, "EventBus transitions crowd to GROAN")

	_check(
		xf_cheer.origin.y > xf_groan.origin.y and not xf_idle.is_equal_approx(xf_cheer),
		"Reaction states procedurally animate spectator transforms (CHEER > GROAN height)"
	)
	var first_mesh_after: Mesh = (crowd.get_child(0) as MultiMeshInstance3D).multimesh.mesh
	_check(first_mesh_before == first_mesh_after, "Reaction animations never recreate MultiMesh geometry")

	root.remove_child(shell)
	shell.free()


func _test_posterize_and_intro_fade() -> void:
	print("[7/7] Posterize Pass Toggle & <=1.5s Broadcast Intro Fade-Up")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	var display: TextureRect = shell.get_node("%WorldDisplay") as TextureRect
	var pmat: ShaderMaterial = display.material as ShaderMaterial
	_check(pmat != null and pmat.shader != null, "WorldDisplay mounts posterize_display.gdshader ShaderMaterial")
	_check(not shell.is_posterize_enabled(), "Posterize pass defaults OFF")

	shell.set_posterize_enabled(true)
	_check(
		shell.is_posterize_enabled() and bool(pmat.get_shader_parameter("enabled")),
		"Posterize pass toggles ON cleanly"
	)
	shell.set_posterize_enabled(false)
	_check(
		not shell.is_posterize_enabled() and not bool(pmat.get_shader_parameter("enabled")),
		"Posterize pass toggles OFF cleanly"
	)

	var fade_rect: ColorRect = shell.get_node("%IntroFadeRect") as ColorRect
	_check(not fade_rect.visible and not shell.is_intro_fade_active(), "Zero dark overlay at rest")

	# Requesting an excessive 5.0s fade must clamp strictly to <= 1.5s
	shell.play_broadcast_intro_fade(5.0)
	_check(fade_rect.visible and shell.is_intro_fade_active(), "Intro fade-up starts cleanly")
	# Step 1.55 seconds (31 x 0.05s) and confirm overlay completes & hides completely
	for _i: int in range(31):
		shell._process(0.05)
	_check(
		not fade_rect.visible and not shell.is_intro_fade_active(),
		"Intro fade-up strictly caps at <= 1.5s and hides overlay on finish"
	)

	root.remove_child(shell)
	shell.free()
