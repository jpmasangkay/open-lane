extends SceneTree
## Phase 2E Verification Suite: Style A Visual Pivot, Smooth-Skinned 1.0x Athletic Rig,
## 100% Mocap Clip Coverage (26/26), Steady-State 60+ FPS Benchmark & Live GPU Contact Sheets.
##
## Headless verification:
##   godot --headless --script res://tests/test_phase2e_style_pivot.gd
## Live gl_compatibility GPU verification + benchmark + visual captures:
##   godot --rendering-method gl_compatibility --script res://tests/test_phase2e_style_pivot.gd

const TARGET_JUMP_SHOT_APEX_SEC: float = 0.55
const JUMP_SHOT_APEX_TOL_SEC: float = 0.02
const MAX_ALLOWED_FLOOR_SINK_M: float = -0.030
const MAX_PRO_ARENA_DRAW_CALLS: int = 90
const MAX_PRO_ARENA_TRIANGLES: int = 120000
const MIN_STEADY_STATE_FPS: float = 60.0

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  [PASS] ", label)
	else:
		_failed += 1
		push_error("  [FAIL] " + label)
		print("  [FAIL] ", label)


func _run_all() -> void:
	var is_headless: bool = DisplayServer.get_name() == "headless"
	print("=== OPEN LANE PHASE 2E VERIFICATION SUITE (mode=%s) ===" % ("HEADLESS" if is_headless else "LIVE_GPU"))

	_test_step0_style_a_native_res_and_zero_outlines()
	_test_step1_smooth_skinned_1x_rig_and_weights()
	_test_rule3_asset_policy_and_gitignore()
	_test_step2_full_26_clip_mocap_coverage_and_physics()

	if not is_headless:
		await _test_step3_and_step4_live_gpu_benchmark_and_captures()
	else:
		print("[5/5] Live GPU Benchmark & Contact Sheets skipped in --headless mode (run with --rendering-method gl_compatibility)")

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		push_error("Phase 2E verification FAILED with %d failure(s)." % _failed)
		quit(1)
	else:
		print("PHASE 2E VERIFICATION: PASS")
		quit(0)


func _test_step0_style_a_native_res_and_zero_outlines() -> void:
	print("[1/5] Style A Native-Res Pipeline, Rim-Lit Cel Shader & Zero Outlines")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly")
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	var sub_vp: SubViewport = shell.get_world_viewport()
	var display: TextureRect = shell.get_node_or_null("%WorldDisplay") as TextureRect
	var world_env: WorldEnvironment = shell.get_node_or_null("%BootWorldEnvironment") as WorldEnvironment
	var stage: VenueStage = shell.get_venue_stage()

	var expected_vp: Vector2i = MainShell.compute_native_viewport_size(
		shell.get_viewport().get_visible_rect().size,
		shell.get_render_scale()
	)
	_check(
		sub_vp != null and sub_vp.size == expected_vp and sub_vp.size != Vector2i(960, 540),
		"WorldSubViewport matches native viewport resolution (%s, not 960x540)" % str(sub_vp.size if sub_vp != null else Vector2i.ZERO)
	)
	_check(
		display != null and display.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR and display.material == null,
		"WorldDisplay uses crisp LINEAR filtering with ZERO posterize ShaderMaterial"
	)
	_check(
		world_env != null and world_env.environment != null and not world_env.environment.glow_enabled,
		"WorldEnvironment disables bloom (glow_enabled == false)"
	)
	_check(
		is_equal_approx(BodyTypeData.DEFAULT_HEAD_SCALE, 1.0),
		"BodyTypeData.DEFAULT_HEAD_SCALE == 1.0 (realistic athletic proportions)"
	)

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	_check(
		toon_shader != null
		and toon_shader.code.contains("uniform float cel_softness")
		and toon_shader.code.contains("uniform float rim_strength")
		and toon_shader.code.contains("uniform float hardwood_sheen"),
		"toon_flat.gdshader exposes Style A cel_softness, rim_strength, and hardwood_sheen uniforms"
	)

	# Verify ZERO outline_hull next_pass across all 5 venues & hardwood sheen enabled on indoor courts
	var zero_venue_outlines: bool = true
	var hardwood_sheen_ok: bool = true
	var indoor_hardwood: Array[StringName] = [
		VenuePaletteData.PRESET_SCHOOL_GYM,
		VenuePaletteData.PRESET_COLLEGE_ARENA,
		VenuePaletteData.PRESET_PRO_ARENA,
	]
	for preset_id: StringName in VenuePaletteData.VALID_PRESETS:
		shell.apply_venue(preset_id)
		var court_mat: ShaderMaterial = stage.get_court_material()
		var framing_mat: ShaderMaterial = stage.get_framing_material()
		var accent_mat: ShaderMaterial = stage.get_accent_material()
		if court_mat.next_pass != null or framing_mat.next_pass != null or accent_mat.next_pass != null:
			zero_venue_outlines = false
		var res: VenueBuildResult = stage.get_last_build_result()
		if res == null or res.outline_triangle_count != 0:
			zero_venue_outlines = false
		var sheen: float = float(court_mat.get_shader_parameter("hardwood_sheen"))
		if indoor_hardwood.has(preset_id) and sheen <= 0.05:
			hardwood_sheen_ok = false
		elif not indoor_hardwood.has(preset_id) and sheen > 0.05:
			hardwood_sheen_ok = false

	_check(zero_venue_outlines, "all 5 venues have ZERO outline_hull next_pass and 0 outline triangles")
	_check(hardwood_sheen_ok, "subtle hardwood glossy sheen active ONLY on indoor wood courts (SCHOOL_GYM/COLLEGE_ARENA/PRO_ARENA)")

	var showcase: RigShowcaseController = shell.get_rig_showcase()
	var hero_rig: PlayerRig = showcase.get_hero_rig()
	var ball_rig: BallRig = showcase.get_ball_rig()
	var hero_mat: ShaderMaterial = hero_rig.get_body_mesh_instance().material_override as ShaderMaterial
	var ball_mi: MeshInstance3D = ball_rig.get_node_or_null("BasketballMesh") as MeshInstance3D
	var ball_mat: ShaderMaterial = ball_mi.material_override as ShaderMaterial if ball_mi != null else null
	_check(
		hero_mat != null and hero_mat.next_pass == null
		and float(hero_mat.get_shader_parameter("rim_strength")) >= 0.18
		and float(hero_mat.get_shader_parameter("rim_strength")) <= 0.28,
		"PlayerRig uses single-pass Style A cel+rim shader (next_pass == null, rim_strength=%.2f)" % (
			float(hero_mat.get_shader_parameter("rim_strength")) if hero_mat != null else -1.0
		)
	)
	_check(
		ball_mat != null and ball_mat.next_pass == null,
		"BallRig uses single-pass Style A cel+rim shader (next_pass == null)"
	)

	root.remove_child(shell)
	shell.free()


func _test_step1_smooth_skinned_1x_rig_and_weights() -> void:
	print("[2/5] Continuous Smooth-Skinned 1.0x Athletic Mesh, 2-Bone Weights & <=3 Draw Calls")
	var rig: PlayerRig = PlayerRig.new()
	root.add_child(rig)

	var roster: Array[PlayerData] = RigShowcaseController.build_canonical_showcase_roster()
	var all_under_3dc: bool = true
	var max_tris: int = 0
	var max_dc: int = 0
	for p: PlayerData in roster:
		rig.apply_player_data(p)
		var dc: int = rig.get_estimated_draw_calls()
		var tris: int = rig.get_body_triangle_count()
		max_dc = maxi(max_dc, dc)
		max_tris = maxi(max_tris, tris)
		if dc > 3 or tris < 1200 or tris > CharacterMeshBuilder.MAX_TRIANGLES:
			all_under_3dc = false
	_check(
		all_under_3dc and PlayerRig.MAX_DRAW_CALLS_PER_PLAYER == 3,
		"all 6 canonical players render <= 3 draw calls (max_dc=%d, max_tris=%d)" % [max_dc, max_tris]
	)

	# Inspect vertex skin weights directly on Key's ArrayMesh for smooth 2-bone blending across ALL bend zones!
	rig.apply_player_data(roster[0])
	var body_mesh: ArrayMesh = rig.get_body_mesh_instance().mesh as ArrayMesh
	var arrays: Array = body_mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var v_count: int = normals.size()

	var blended_verts: int = 0
	var pair_counts: Dictionary = {}
	var bad_normals: int = 0
	var bad_weight_sum: int = 0
	for i: int in range(v_count):
		var n: Vector3 = normals[i]
		if not n.is_finite() or absf(n.length() - 1.0) > 0.05:
			bad_normals += 1
		var w0: float = weights[i * 4 + 0]
		var w1: float = weights[i * 4 + 1]
		var w2: float = weights[i * 4 + 2]
		var w3: float = weights[i * 4 + 3]
		var wsum: float = w0 + w1 + w2 + w3
		if absf(wsum - 1.0) > 0.02:
			bad_weight_sum += 1
		if w0 > 0.01 and w1 > 0.01:
			blended_verts += 1
			var b0: int = bones[i * 4 + 0]
			var b1: int = bones[i * 4 + 1]
			var key: String = "%d_%d" % [mini(b0, b1), maxi(b0, b1)]
			pair_counts[key] = int(pair_counts.get(key, 0)) + 1

	var required_seams: Array[Array] = [
		[CharacterMeshBuilder.BONE_HIPS, CharacterMeshBuilder.BONE_SPINE],
		[CharacterMeshBuilder.BONE_SPINE, CharacterMeshBuilder.BONE_CHEST],
		[CharacterMeshBuilder.BONE_CHEST, CharacterMeshBuilder.BONE_NECK],
		[CharacterMeshBuilder.BONE_NECK, CharacterMeshBuilder.BONE_HEAD],
		[CharacterMeshBuilder.BONE_CHEST, CharacterMeshBuilder.BONE_SHOULDER_L],
		[CharacterMeshBuilder.BONE_SHOULDER_L, CharacterMeshBuilder.BONE_ELBOW_L],
		[CharacterMeshBuilder.BONE_ELBOW_L, CharacterMeshBuilder.BONE_WRIST_L],
		[CharacterMeshBuilder.BONE_CHEST, CharacterMeshBuilder.BONE_SHOULDER_R],
		[CharacterMeshBuilder.BONE_SHOULDER_R, CharacterMeshBuilder.BONE_ELBOW_R],
		[CharacterMeshBuilder.BONE_ELBOW_R, CharacterMeshBuilder.BONE_WRIST_R],
		[CharacterMeshBuilder.BONE_HIPS, CharacterMeshBuilder.BONE_HIP_L],
		[CharacterMeshBuilder.BONE_HIP_L, CharacterMeshBuilder.BONE_KNEE_L],
		[CharacterMeshBuilder.BONE_KNEE_L, CharacterMeshBuilder.BONE_ANKLE_L],
		[CharacterMeshBuilder.BONE_HIPS, CharacterMeshBuilder.BONE_HIP_R],
		[CharacterMeshBuilder.BONE_HIP_R, CharacterMeshBuilder.BONE_KNEE_R],
		[CharacterMeshBuilder.BONE_KNEE_R, CharacterMeshBuilder.BONE_ANKLE_R],
	]
	var missing_seams: PackedStringArray = PackedStringArray()
	for seam: Array in required_seams:
		var a: int = int(seam[0])
		var b: int = int(seam[1])
		var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
		if int(pair_counts.get(key, 0)) <= 0:
			missing_seams.append("%s<->%s" % [String(BodyTypeData.JOINT_NAMES[a]), String(BodyTypeData.JOINT_NAMES[b])])

	_check(
		blended_verts >= 1000 and missing_seams.is_empty() and bad_normals == 0 and bad_weight_sum == 0,
		"smooth 2-bone skin weights present across ALL 16 joint bend zones (%d/%d blended verts, missing=%s, bad_n=%d)" % [
			blended_verts, v_count, ", ".join(missing_seams), bad_normals
		]
	)

	# Verify all 12 canonical hair styles fit cleanly on 1.0x head with zero build errors
	var hair_ok: bool = true
	var p_test: PlayerData = roster[0].duplicate(true) as PlayerData
	for hair_id: StringName in PlayerData.VALID_HAIR_STYLES:
		p_test.hair_style_id = hair_id
		rig.apply_player_data(p_test)
		if rig.get_body_triangle_count() <= 1000 or rig.get_estimated_draw_calls() > 3:
			hair_ok = false
	_check(hair_ok, "all 12 canonical hair styles fit cleanly onto 1.0x sculpted head within <=3 draw calls")

	root.remove_child(rig)
	rig.free()


func _test_rule3_asset_policy_and_gitignore() -> void:
	print("[3/5] Rule 3 Asset Hygiene & raw_mocap/ Gitignore Enforcement")
	var out_ign: Array = []
	var ign_code: int = OS.execute("git", PackedStringArray(["check-ignore", "raw_mocap"]), out_ign, true)
	_check(ign_code == 0, "raw_mocap/ is ignored by Git (including raw_mocap/cmu/*.bvh and Pack 09 *.fbx)")

	var out_ls: Array = []
	var ls_code: int = OS.execute("git", PackedStringArray(["ls-files"]), out_ls, true)
	var bad_tracked: PackedStringArray = PackedStringArray()
	var banned_exts: PackedStringArray = [".fbx", ".bvh", ".zip", ".glb", ".gltf", ".obj", ".png", ".jpg", ".ttf", ".otf", ".wav", ".ogg", ".mp3"]
	if ls_code == 0 and not out_ls.is_empty():
		var lines: PackedStringArray = String(out_ls[0]).split("\n", false)
		for ln: String in lines:
			var clean: String = ln.strip_edges().to_lower()
			if clean.begins_with("raw_mocap/") or clean.begins_with("captures/"):
				bad_tracked.append(ln.strip_edges())
				continue
			for ext: String in banned_exts:
				if clean.ends_with(ext):
					bad_tracked.append(ln.strip_edges())
					break
	_check(bad_tracked.is_empty(), "git ls-files contains zero raw_mocap/ or banned binary assets (found=%d)" % bad_tracked.size())


func _test_step2_full_26_clip_mocap_coverage_and_physics() -> void:
	print("[4/5] 100% Mocap Clip Audit (26/26 Clips): Zero NaNs, Hinges, Grounding, Apex & Dunk Drop")
	var all_ids: Array[StringName] = ProceduralAnimator.get_all_clip_ids()
	for ext_id: StringName in ProceduralAnimator.get_extended_clip_ids():
		if not all_ids.has(ext_id):
			all_ids.append(ext_id)
	if not all_ids.has(&"jump_shot_3pt"):
		all_ids.append(&"jump_shot_3pt")

	var mocap_ids: Array[StringName] = ProceduralAnimator.get_mocap_clip_ids()
	_check(
		all_ids.size() == 26 and mocap_ids.size() == 26,
		"ProceduralAnimator exposes 100%% mocap coverage (%d / %d clips)" % [mocap_ids.size(), all_ids.size()]
	)

	var rig: PlayerRig = PlayerRig.new()
	var anim: ProceduralAnimator = ProceduralAnimator.new()
	var ball: BallRig = BallRig.new()
	root.add_child(rig)
	root.add_child(ball)
	root.add_child(anim)

	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.position = Vector3.ZERO
	rig.rotation = Vector3.ZERO
	rig.apply_player_data(key_data)
	anim.set_force_loop(true)
	anim.bind_rig(rig, ball)
	var skel: Skeleton3D = rig.get_skeleton()

	var all_mocap_backed: bool = true
	var all_finite: bool = true
	var all_scales_one: bool = true
	var all_above_floor: bool = true
	var all_hinges_ok: bool = true
	var worst_sink: float = 999.0
	var worst_sink_clip: StringName = &""
	var min_el: float = 999.0
	var max_kn: float = -999.0

	for cid: StringName in all_ids:
		var clip: AnimClipData = ProceduralAnimator.get_clip(cid)
		if clip == null or not clip.is_mocap_backed() or not clip.mocap_data.validate().is_empty():
			all_mocap_backed = false
			continue

		anim.play(cid, 0.0)
		var clip_min_shoe: float = 999.0
		var clip_min_el: float = 999.0
		var clip_max_kn: float = -999.0
		for si: int in range(25):
			var t: float = clip.duration_sec * float(si) / 24.0
			anim.seek(t)
			for bi: int in range(PlayerRig.JOINT_COUNT):
				var jn: Node3D = rig.get_joint_by_index(bi)
				var bxf: Transform3D = rig.get_bone_world_transform(bi)
				if not jn.global_position.is_finite() or not bxf.origin.is_finite():
					all_finite = false
				if jn.scale.distance_to(Vector3.ONE) > 0.0001 or skel.get_bone_pose_scale(bi).distance_to(Vector3.ONE) > 0.0001:
					all_scales_one = false
			var low_y: float = _measure_lowest_shoe_y(rig)
			clip_min_shoe = minf(clip_min_shoe, low_y)
			if low_y < worst_sink:
				worst_sink = low_y
				worst_sink_clip = cid
			if low_y < MAX_ALLOWED_FLOOR_SINK_M:
				all_above_floor = false
			for eb: int in [CharacterMeshBuilder.BONE_ELBOW_L, CharacterMeshBuilder.BONE_ELBOW_R]:
				var ex: float = rad_to_deg(rig.get_joint_by_index(eb).rotation.x)
				clip_min_el = minf(clip_min_el, ex)
				min_el = minf(min_el, ex)
				if ex < -1.5:
					all_hinges_ok = false
			for kb: int in [CharacterMeshBuilder.BONE_KNEE_L, CharacterMeshBuilder.BONE_KNEE_R]:
				var kx: float = rad_to_deg(rig.get_joint_by_index(kb).rotation.x)
				clip_max_kn = maxf(clip_max_kn, kx)
				max_kn = maxf(max_kn, kx)
				if kx > 5.0:
					all_hinges_ok = false

		print("    [26/26] %-18s <- %-24s | %.2fs (%3dF) | min_shoe=%+.4fm | el>=%+5.1f | kn<=%+5.1f" % [
			String(cid), clip.mocap_data.source_fbx_name, clip.duration_sec, clip.mocap_data.frame_count,
			clip_min_shoe, clip_min_el, clip_max_kn
		])

	_check(all_mocap_backed, "all 26 clips load cleanly from baked .tres mocap resources (0 procedural fallbacks)")
	_check(all_finite and all_scales_one, "all 26 mocap clips animate all 17 bones cleanly with zero NaNs & Vector3.ONE scale")
	_check(
		all_above_floor,
		"all 26 mocap clips keep lowest skinned shoe >= %.3fm (worst=%+.4fm on %s)" % [
			MAX_ALLOWED_FLOOR_SINK_M, worst_sink, String(worst_sink_clip)
		]
	)
	_check(
		all_hinges_ok,
		"zero inverted elbows or knees across all 26 clips (min_elbow=%.1f deg, max_knee=%.1f deg)" % [min_el, max_kn]
	)

	# Verify jump_shot and jump_shot_3pt apex locked strictly at 0.550s +/- 0.02s
	for js_id: StringName in [&"jump_shot", &"jump_shot_3pt"]:
		var j_clip: AnimClipData = ProceduralAnimator.get_clip(js_id)
		anim.play(js_id, 0.0)
		var peak_y: float = -999.0
		var peak_t: float = 0.0
		for si: int in range(61):
			var t: float = j_clip.duration_sec * float(si) / 60.0
			anim.seek(t)
			var hy: float = rig.get_joint(&"hips").position.y
			if hy > peak_y:
				peak_y = hy
				peak_t = t
		_check(
			absf(peak_t - TARGET_JUMP_SHOT_APEX_SEC) <= JUMP_SHOT_APEX_TOL_SEC,
			"%s ballistic release apex locked at %.3fs (target 0.550s +/- 0.02s)" % [String(js_id), peak_t]
		)

	# Verify dunk post-apex ball flush drops rapidly onto hardwood (never floating at chest on Frame 5 landing!)
	var dunk_clip: AnimClipData = ProceduralAnimator.get_clip(&"dunk")
	anim.play(&"dunk", 0.0)
	anim.seek(dunk_clip.apex_time_sec)
	var dunk_apex_ball_y: float = ball.global_position.y
	anim.seek(dunk_clip.duration_sec * 0.85) # Frame 5 landing timestamp
	var dunk_land_ball_y: float = ball.global_position.y
	_check(
		dunk_apex_ball_y >= 2.15 and dunk_land_ball_y <= 0.85,
		"dunk ball flushes rapidly through rim onto hardwood (apex_y=%.2fm -> Frame5_y=%.2fm)" % [
			dunk_apex_ball_y, dunk_land_ball_y
		]
	)

	# Verify upright head-up posture on dribble_r (head pitch no longer staring at shoes!)
	var drb_clip: AnimClipData = ProceduralAnimator.get_clip(&"dribble_r")
	anim.play(&"dribble_r", 0.0)
	var min_head_fwd_y: float = 999.0
	for si: int in range(12):
		anim.seek(drb_clip.duration_sec * float(si) / 12.0)
		var hd_xf: Transform3D = rig.get_bone_world_transform(CharacterMeshBuilder.BONE_HEAD)
		var fwd_dir: Vector3 = (-hd_xf.basis.z).normalized()
		min_head_fwd_y = minf(min_head_fwd_y, fwd_dir.y)
	var min_head_pitch_deg: float = rad_to_deg(asin(clampf(min_head_fwd_y, -1.0, 1.0)))
	_check(
		min_head_pitch_deg >= -26.0,
		"dribble_r maintains eyes-up court-scanning posture (min head pitch=%+.1f deg >= -26 deg)" % min_head_pitch_deg
	)

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _test_step3_and_step4_live_gpu_benchmark_and_captures() -> void:
	print("[5/5] Steady-State Live GPU Benchmark (PRO_ARENA 6P) & Native-Res Visual Captures")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)
	await process_frame
	await process_frame

	var cap_dir: String = ProjectSettings.globalize_path("res://").path_join("captures")
	DirAccess.make_dir_recursive_absolute(cap_dir)

	var stage: VenueStage = shell.get_venue_stage()
	var showcase: RigShowcaseController = shell.get_rig_showcase()
	var sub_vp: SubViewport = shell.get_world_viewport()
	var crowd: CrowdSystem = stage.get_crowd_system()
	var perf_hud: PerfDebugHud = shell.get_perf_debug_hud()

	# -------------------------------------------------------------------------
	# A. STEADY-STATE BENCHMARK FIRST (BEFORE ANY get_image() GPU READBACKS!)
	# -------------------------------------------------------------------------
	shell.set_shell_mode(MainShell.MODE_DEV_SHOWCASE)
	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA)
	crowd.set_reaction_state(CrowdSystem.STATE_CHEER)
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_6P)
	for anim: ProceduralAnimator in showcase.get_all_animators():
		anim.set_playing(true)
		anim.set_force_loop(true)

	var prev_vsync: int = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	# 30-frame warmup
	for _w: int in range(30):
		await process_frame

	# 120 consecutive rendered frames measured cleanly via microsecond timer
	var samples_ms: Array[float] = []
	var sum_ms: float = 0.0
	var t_prev: int = Time.get_ticks_usec()
	for _i: int in range(120):
		await process_frame
		var t_now: int = Time.get_ticks_usec()
		var dt_ms: float = float(t_now - t_prev) / 1000.0
		t_prev = t_now
		samples_ms.append(dt_ms)
		sum_ms += dt_ms

	samples_ms.sort()
	var mean_ms: float = sum_ms / float(samples_ms.size())
	var mean_fps: float = 1000.0 / maxf(mean_ms, 0.001)
	var p50_ms: float = samples_ms[60]
	var p95_ms: float = samples_ms[114]

	var vp_rid: RID = sub_vp.get_viewport_rid()
	var subvp_dc: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var subvp_tris: int = RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var total_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var total_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)

	print("  [GPU BENCHMARK] PRO_ARENA 6P + %d CHEER crowd @ %dx%d NATIVE:" % [
		crowd.get_active_spectator_count(), sub_vp.size.x, sub_vp.size.y
	])
	print("    mean_fps=%.1f FPS | mean_ms=%.2f ms | p50=%.2f ms | p95=%.2f ms" % [
		mean_fps, mean_ms, p50_ms, p95_ms
	])
	print("    SubVP Visible: draw_calls=%d | primitives=%d" % [subvp_dc, subvp_tris])
	print("    Total Engine : draw_calls=%d/%d | primitives=%d/%d" % [
		total_dc, MAX_PRO_ARENA_DRAW_CALLS, total_tris, MAX_PRO_ARENA_TRIANGLES
	])

	_check(
		mean_fps >= MIN_STEADY_STATE_FPS,
		"PRO_ARENA 6P steady-state FPS >= %.0f FPS (measured %.1f FPS / %.2f ms mean, %.2f ms p95)" % [
			MIN_STEADY_STATE_FPS, mean_fps, mean_ms, p95_ms
		]
	)
	_check(
		total_dc <= MAX_PRO_ARENA_DRAW_CALLS and total_tris <= MAX_PRO_ARENA_TRIANGLES,
		"PRO_ARENA 6P strictly within <= %d draw calls & <= %d triangles (actual %d dc, %d tris)" % [
			MAX_PRO_ARENA_DRAW_CALLS, MAX_PRO_ARENA_TRIANGLES, total_dc, total_tris
		]
	)

	# Refresh PerfDebugHud with clean steady-state metrics BEFORE capturing PRO_ARENA screenshot!
	if perf_hud != null:
		perf_hud.sample_metrics()
	await process_frame
	var pro_img: Image = root.get_texture().get_image()
	var pro_path: String = cap_dir.path_join("phase2e_pro_arena_6p.png")
	pro_img.save_png(pro_path)
	print("  [CAPTURE] ", pro_path)
	DisplayServer.window_set_vsync_mode(prev_vsync)

	# -------------------------------------------------------------------------
	# B. MYPLAYER BUILDER CLOSE-UP FRONT & 3/4 TURNAROUND (NATIVE RES)
	# -------------------------------------------------------------------------
	shell.set_shell_mode(MainShell.MODE_BUILDER)
	var b_anim: ProceduralAnimator = showcase.get_hero_animator()
	b_anim.set_playing(false)
	b_anim.play(&"builder_idle", 0.0)
	b_anim.seek(0.60)
	for _f: int in range(6):
		await process_frame
	var b_front_path: String = cap_dir.path_join("phase2e_builder_front.png")
	root.get_texture().get_image().save_png(b_front_path)
	print("  [CAPTURE] ", b_front_path)

	showcase.orbit_hero_yaw(deg_to_rad(-38.0))
	b_anim.seek(2.05) # Mid driveway bounce!
	for _f: int in range(10):
		await process_frame
	var b_3q_path: String = cap_dir.path_join("phase2e_builder_3q.png")
	root.get_texture().get_image().save_png(b_3q_path)
	print("  [CAPTURE] ", b_3q_path)

	# -------------------------------------------------------------------------
	# C. 5-FRAME CONTACT SHEETS (FIXED PACK 09 + NEWLY UPGRADED CLIPS)
	# -------------------------------------------------------------------------
	shell.set_shell_mode(MainShell.MODE_DEV_SHOWCASE)
	shell.apply_venue(VenuePaletteData.PRESET_SCHOOL_GYM)
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_1P)
	showcase.cycle_camera_angle(true) # Snap cleanly to 3/4 view showing depth, knees, and arm arcs!
	var hero_anim: ProceduralAnimator = showcase.get_hero_animator()
	hero_anim.set_playing(false)
	hero_anim.set_force_loop(true)

	var sheet_specs: Array[Dictionary] = [
		{"id": &"dribble_r", "fracs": [0.00, 0.25, 0.50, 0.72, 0.92]},
		{"id": &"idle", "fracs": [0.00, 0.25, 0.50, 0.75, 0.95]},
		{"id": &"def_slide_l", "fracs": [0.00, 0.25, 0.50, 0.75, 0.95]},
		{"id": &"dunk", "fracs": [0.05, 0.26, 0.50, 0.70, 0.85]},
		{"id": &"jog", "fracs": [0.00, 0.22, 0.45, 0.68, 0.88]},
		{"id": &"sprint", "fracs": [0.00, 0.22, 0.45, 0.68, 0.88]},
		{"id": &"step_back", "fracs": [0.05, 0.26, 0.57, 0.76, 0.92]},
		{"id": &"steal", "fracs": [0.00, 0.25, 0.48, 0.72, 0.92]},
		{"id": &"builder_idle", "fracs": [0.06, 0.28, 0.44, 0.64, 0.85]},
	]

	var sheets_ok: bool = true
	for spec: Dictionary in sheet_specs:
		var cid: StringName = spec["id"] as StringName
		var fracs: Array = spec["fracs"] as Array
		var clip: AnimClipData = ProceduralAnimator.get_clip(cid)
		if clip == null:
			sheets_ok = false
			continue
		showcase.play_clip(cid)
		hero_anim.set_playing(false)
		var out_path: String = cap_dir.path_join("phase2e_sheet_%s.png" % String(cid))
		var saved: bool = await _capture_5frame_sheet(sub_vp, hero_anim, clip, fracs, out_path)
		if not saved:
			sheets_ok = false
		else:
			print("  [CAPTURE] ", out_path)

	_check(sheets_ok, "captured all 9 native-res 5-frame mocap contact sheets + Builder close-ups + PRO_ARENA 6P")

	root.remove_child(shell)
	shell.free()


func _capture_5frame_sheet(
	sub_vp: SubViewport,
	anim: ProceduralAnimator,
	clip: AnimClipData,
	fracs: Array,
	out_path: String
) -> bool:
	var tile_w: int = 320
	var tile_h: int = 440
	var sheet: Image = Image.create(tile_w * fracs.size(), tile_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.08, 0.09, 0.12, 1.0))

	for idx: int in range(fracs.size()):
		var t: float = clip.duration_sec * float(fracs[idx])
		# Step slightly through apex prior to post-release timestamps so ballistic release origin caches naturally
		if clip.is_airborne and clip.apex_time_sec > 0.0 and t > clip.apex_time_sec:
			anim.seek(clip.apex_time_sec)
		anim.seek(t)
		await process_frame
		await process_frame
		var frame_img: Image = sub_vp.get_texture().get_image()
		if frame_img == null:
			return false
		frame_img.convert(Image.FORMAT_RGBA8)
		# Center-crop around hero character in 1280x720 1P view (square-ish vertical framing)
		var fw: int = frame_img.get_width()
		var fh: int = frame_img.get_height()
		var crop_h: int = int(roundf(float(fh) * 0.90))
		var crop_w: int = int(roundf(float(crop_h) * float(tile_w) / float(tile_h)))
		var cx: int = clampi((fw - crop_w) / 2, 0, maxi(0, fw - crop_w))
		var cy: int = clampi(int(roundf(float(fh) * 0.06)), 0, maxi(0, fh - crop_h))
		var crop: Image = frame_img.get_region(Rect2i(cx, cy, mini(crop_w, fw), mini(crop_h, fh)))
		crop.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(0, 0, tile_w, tile_h), Vector2i(idx * tile_w, 0))

	return sheet.save_png(out_path) == OK


func _measure_lowest_shoe_y(rig: PlayerRig) -> float:
	var lowest_y: float = 999.0
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
	var hs: float = m.h_scale
	var sole_y: float = -m.joint_rest_globals[CharacterMeshBuilder.BONE_ANKLE_L].y
	var foot_w: float = 0.132 * hs * 1.07 * 0.5
	var foot_l: float = 0.308 * hs * 1.05 * 0.5
	var foot_z: float = -0.058 * hs
	for b_idx: int in [CharacterMeshBuilder.BONE_ANKLE_L, CharacterMeshBuilder.BONE_ANKLE_R]:
		var xf: Transform3D = rig.get_bone_world_transform(b_idx)
		for sx: float in [-foot_w * 0.74, foot_w * 0.74]:
			for sz: float in [foot_z - foot_l, foot_z + foot_l]:
				var pt: Vector3 = xf * Vector3(sx, sole_y, sz)
				lowest_y = minf(lowest_y, pt.y)
	return lowest_y
