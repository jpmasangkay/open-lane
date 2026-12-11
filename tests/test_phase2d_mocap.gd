extends SceneTree
## Phase 2D automated verification suite (supports BOTH --headless and live gl_compatibility GPU runs).
## Verifies:
## 1. raw_mocap/ is strictly gitignored & zero raw .fbx/.zip/.glb/.png/.wav files tracked in res://
## 2. 17-joint rig upgrade (spine + chest) with zero extra draw calls (<= 4 draw calls/player)
## 3. All 13 baked .tres mocap clips load cleanly, animate all 17 bones with zero NaNs,
##    keep lowest skinned shoe vertex >= -0.03m, avoid inverted elbows/knees, & preserve bone scales
## 4. Ballistic gravity (g = 9.81 m/s^2) on airborne clips (jump_shot, jump_shot_3pt, layup, dunk, block),
##    exact 0.55s (+/- 0.02s) jump_shot release apex, and cushioned touchdown landing absorption
## 5. Newtonian basketball bounce restitution (v_up = -e * v_impact), planted-foot 2-bone leg IK,
##    and upper/lower split-body blending with baked mocap clips
## 6. Live gl_compatibility GPU: multi-frame contact sheets (dribble_r, jump_shot, dunk, pass, block)
##    + PRO_ARENA 6P showcase (6 mocap 17-joint rigs + ball + 324 cheering crowd) <= 120,000 tris & <= 150 dc
##
## Run headless: godot --headless --script res://tests/test_phase2d_mocap.gd
## Run live GPU: godot --rendering-method gl_compatibility --script res://tests/test_phase2d_mocap.gd

const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_HARD_DRAW_CALLS: int = 150
const FLOOR_SINK_LIMIT_M: float = -0.03

const BANNED_ASSET_EXTENSIONS: PackedStringArray = [
	"fbx",
	"zip",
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
	print("=== OPEN LANE: PHASE 2D HYBRID MOCAP RETARGETING & PHYSICS/IK VERIFICATION ===")
	print("  Mode: %s" % ("LIVE gl_compatibility GPU" if is_live_gpu else "HEADLESS"))

	_test_gitignore_and_asset_policy()
	_test_17_joint_rig_upgrade()
	_test_baked_mocap_library_integrity()
	_test_ballistic_gravity_and_jumpshot_apex()
	_test_newtonian_bounce_leg_ik_and_split_body()
	await _test_live_gpu_contact_sheets_and_pro_arena(is_live_gpu)

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 2D verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 2D VERIFICATION: PASS")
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


func _test_gitignore_and_asset_policy() -> void:
	print("[1/6] Gitignore Guard (raw_mocap/) & Narrow Baked-Mocap Asset Policy")

	var out_ign: Array = []
	var rc_ign: int = OS.execute("git", ["check-ignore", "raw_mocap/Mocap_Pack_09_Basketball.zip"], out_ign, true)
	_check(rc_ign == 0, "raw_mocap/ is ignored by Git (git check-ignore exit=%d)" % rc_ign)

	var out_status: Array = []
	var rc_st: int = OS.execute("git", ["status", "--porcelain"], out_status, true)
	var status_bad: PackedStringArray = PackedStringArray()
	if rc_st == 0 and not out_status.is_empty():
		var lines: PackedStringArray = String(out_status[0]).split("\n", false)
		for line: String in lines:
			var low: String = line.to_lower()
			if low.contains(".fbx") or low.contains(".zip") or low.contains("raw_mocap"):
				status_bad.append(line.strip_edges())
	_check(
		rc_st == 0 and status_bad.is_empty(),
		"git status shows zero tracked or untracked .fbx/.zip/raw_mocap files (bad=%d)" % status_bad.size()
	)

	var out_ls: Array = []
	var rc_ls: int = OS.execute("git", ["ls-files"], out_ls, true)
	var tracked_bad: PackedStringArray = PackedStringArray()
	if rc_ls == 0 and not out_ls.is_empty():
		var tracked_lines: PackedStringArray = String(out_ls[0]).split("\n", false)
		for tl: String in tracked_lines:
			var ext: String = tl.strip_edges().get_extension().to_lower()
			if BANNED_ASSET_EXTENSIONS.has(ext):
				tracked_bad.append(tl.strip_edges())
	_check(
		rc_ls == 0 and tracked_bad.is_empty(),
		"git ls-files contains zero banned binary assets (.fbx/.zip/.glb/.png/.wav/etc., found %d)" % tracked_bad.size()
	)

	var fs_violations: PackedStringArray = PackedStringArray()
	_scan_banned_assets("res://", fs_violations, 0)
	_check(
		fs_violations.is_empty(),
		"tracked res:// directories contain zero banned raw assets (found %d)" % fs_violations.size()
	)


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


func _test_17_joint_rig_upgrade() -> void:
	print("[2/6] 17-Joint Rig Upgrade (spine + chest) & Zero Extra Draw Calls")
	var names: PackedStringArray = BodyTypeData.JOINT_NAMES
	_check(
		BodyTypeData.JOINT_COUNT == 17 and names.size() == 17 and names[1] == "spine" and names[2] == "chest",
		"canonical hierarchy upgraded to 17 joints with spine[1] + chest[2]"
	)

	var rig: PlayerRig = PlayerRig.new()
	root.add_child(rig)
	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.apply_player_data(key_data)

	var skel: Skeleton3D = rig.get_skeleton()
	var chest_att: BoneAttachment3D = rig.get_chest_attachment()
	_check(
		skel.get_bone_count() == 17 and chest_att != null and chest_att.bone_name == "chest",
		"Skeleton3D builds 17 bones with jersey 5x7 glyphs anchored to 'chest'"
	)
	_check(
		rig.get_estimated_draw_calls() <= PlayerRig.MAX_DRAW_CALLS_PER_PLAYER,
		"17-joint PlayerRig incurs zero extra draw calls (%d <= %d)" % [
			rig.get_estimated_draw_calls(), PlayerRig.MAX_DRAW_CALLS_PER_PLAYER
		]
	)

	root.remove_child(rig)
	rig.free()


func _test_baked_mocap_library_integrity() -> void:
	print("[3/6] Baked Mocap Library (%d .tres Clips): 17 Bones, Zero NaNs, Grounding & Hinges" % ProceduralAnimator.get_mocap_clip_ids().size())
	var mocap_ids: Array[StringName] = ProceduralAnimator.get_mocap_clip_ids()
	_check(mocap_ids.size() >= 13, "ProceduralAnimator exposes all %d baked mocap clips (>= 13)" % mocap_ids.size())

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
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
	var skel: Skeleton3D = rig.get_skeleton()

	var all_loaded_valid: bool = true
	var all_finite_attached: bool = true
	var all_scales_one: bool = true
	var all_above_floor: bool = true
	var all_hinges_anatomical: bool = true
	var worst_sink_y: float = 999.0
	var worst_sink_clip: StringName = &""
	var min_elbow_deg: float = 999.0
	var max_knee_deg: float = -999.0

	for cid: StringName in mocap_ids:
		var path: String = "%s/%s.tres" % [ProceduralAnimator.MOCAP_DIR_RES, String(cid)]
		var res: MocapClipData = ResourceLoader.load(path) as MocapClipData
		var clip: AnimClipData = ProceduralAnimator.get_clip(cid)
		if res == null or not res.validate().is_empty() or clip == null or not clip.is_mocap_backed():
			all_loaded_valid = false
			continue

		anim.play(cid, 0.0)
		var clip_min_shoe: float = 999.0
		var clip_min_el: float = 999.0
		var clip_max_kn: float = -999.0
		var clip_peak_hy: float = -999.0

		var samples: int = 25
		for s_i: int in range(samples):
			var t: float = clip.duration_sec * float(s_i) / float(samples - 1)
			anim.seek(t)
			for b_i: int in range(PlayerRig.JOINT_COUNT):
				var j_node: Node3D = rig.get_joint_by_index(b_i)
				var b_xf: Transform3D = rig.get_bone_world_transform(b_i)
				if not j_node.global_position.is_finite() or not b_xf.origin.is_finite():
					all_finite_attached = false
				if j_node.global_position.distance_to(b_xf.origin) > 0.003:
					all_finite_attached = false
				if j_node.scale.distance_to(Vector3.ONE) > 0.0001 or skel.get_bone_pose_scale(b_i).distance_to(Vector3.ONE) > 0.0001:
					all_scales_one = false

			var shoe_y: float = _measure_actual_lowest_shoe_vertex_y(rig)
			clip_min_shoe = minf(clip_min_shoe, shoe_y)
			if shoe_y < worst_sink_y:
				worst_sink_y = shoe_y
				worst_sink_clip = cid
			if shoe_y < FLOOR_SINK_LIMIT_M:
				all_above_floor = false

			# Check anatomical elbow (+X flex) & knee (-X flex) bends (use local axis bend, not raw gimbal Euler!)
			var el_l_deg: float = _measure_elbow_bend_deg(rig, true)
			var el_r_deg: float = _measure_elbow_bend_deg(rig, false)
			var kn_l_deg: float = _measure_knee_bend_deg(rig, true)
			var kn_r_deg: float = _measure_knee_bend_deg(rig, false)
			clip_min_el = minf(clip_min_el, minf(el_l_deg, el_r_deg))
			clip_max_kn = maxf(clip_max_kn, maxf(kn_l_deg, kn_r_deg))
			min_elbow_deg = minf(min_elbow_deg, clip_min_el)
			max_knee_deg = maxf(max_knee_deg, clip_max_kn)
			if el_l_deg < -1.5 or el_r_deg < -1.5 or kn_l_deg > 1.5 or kn_r_deg > 1.5:
				all_hinges_anatomical = false

			clip_peak_hy = maxf(clip_peak_hy, rig.get_joint(&"hips").position.y - m.hip_y)

		print("  [MOCAP] %-14s <- %-27s | %2dF %.2fs | min_shoe=%+.4fm | peak_lift=%+.3fm | min_el=%+5.1f | max_kn=%+5.1f" % [
			String(cid), res.source_fbx_name, res.frame_count, res.duration_sec,
			clip_min_shoe, clip_peak_hy, clip_min_el, clip_max_kn
		])

	_check(all_loaded_valid, "all 13 baked .tres mocap clips load cleanly and pass MocapClipData.validate()")
	_check(all_finite_attached and all_scales_one, "all 13 mocap clips animate all 17 bones cleanly with zero NaNs & Vector3.ONE scale")
	_check(
		all_above_floor,
		"every baked mocap clip keeps lowest skinned shoe >= %.3fm (worst=%.4fm on %s)" % [
			FLOOR_SINK_LIMIT_M, worst_sink_y, String(worst_sink_clip)
		]
	)
	_check(
		all_hinges_anatomical,
		"zero inverted elbows or knees across all 13 mocap clips (min_elbow=%.1f deg, max_knee=%.1f deg)" % [
			min_elbow_deg, max_knee_deg
		]
	)

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _test_ballistic_gravity_and_jumpshot_apex() -> void:
	print("[4/6] Ballistic Gravity (g = 9.81 m/s^2), Exact 0.55s Jump-Shot Apex & Landing Absorption")
	var rig: PlayerRig = PlayerRig.new()
	var anim: ProceduralAnimator = ProceduralAnimator.new()
	var ball: BallRig = BallRig.new()
	root.add_child(rig)
	root.add_child(ball)
	root.add_child(anim)

	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.apply_player_data(key_data)
	anim.bind_rig(rig, ball)
	anim.set_force_loop(false)
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()

	# 1) Verify exact 0.55s (+/- 0.02s) jump_shot & jump_shot_3pt release apex
	var dt60: float = 1.0 / 60.0
	for shot_id: StringName in [&"jump_shot", &"jump_shot_3pt"]:
		var sc: AnimClipData = ProceduralAnimator.get_clip(shot_id)
		anim.play(shot_id, 0.0)
		var peak_y: float = -999.0
		var peak_t: float = 0.0
		var steps: int = int(ceil(sc.duration_sec / dt60))
		for i: int in range(steps):
			anim.step(dt60)
			var t_now: float = float(i + 1) * dt60
			var hy: float = rig.get_joint(&"hips").position.y
			if hy > peak_y:
				peak_y = hy
				peak_t = t_now
		var lift: float = peak_y - m.hip_y
		_check(
			absf(peak_t - 0.55) <= 0.02 and lift >= 0.40,
			"%s hits ballistic apex at %.3fs (target 0.55s +/- 0.02s, lift=+%.3fm)" % [String(shot_id), peak_t, lift]
		)

	# 2) Verify exact g = 9.81 m/s^2 second derivative (zero mid-air hover!) on all 5 airborne clips
	var airborne_ids: Array[StringName] = [&"jump_shot", &"jump_shot_3pt", &"layup", &"dunk", &"block"]
	var max_g_err: float = 0.0
	var all_parabolic: bool = true
	var landing_absorb_ok: bool = true
	for aid: StringName in airborne_ids:
		var ac: AnimClipData = ProceduralAnimator.get_clip(aid)
		if not ac.is_airborne:
			all_parabolic = false
			continue
		anim.play(aid, 0.0)
		var t_mid: float = (ac.takeoff_time_sec + ac.landing_time_sec) * 0.5
		var eps: float = 0.04
		anim.seek(t_mid - eps)
		var y_prev: float = rig.get_joint(&"hips").position.y
		anim.seek(t_mid)
		var y_curr: float = rig.get_joint(&"hips").position.y
		anim.seek(t_mid + eps)
		var y_next: float = rig.get_joint(&"hips").position.y
		var accel_y: float = (y_next - 2.0 * y_curr + y_prev) / (eps * eps)
		var g_err: float = absf(accel_y - (-ProceduralAnimator.GRAVITY_MPS2))
		max_g_err = maxf(max_g_err, g_err)
		if g_err > 0.20:
			all_parabolic = false

		# Verify touchdown landing absorption bends knees cleanly while keeping shoes grounded
		anim.seek(minf(ac.duration_sec, ac.landing_time_sec + 0.06))
		var absorb_shoe_y: float = _measure_actual_lowest_shoe_vertex_y(rig)
		var absorb_knee: float = minf(_measure_knee_bend_deg(rig, true), _measure_knee_bend_deg(rig, false))
		if absorb_shoe_y < -0.02 or absorb_knee > -18.0:
			landing_absorb_ok = false

	_check(
		all_parabolic,
		"all 5 airborne clips follow exact g=9.81 m/s^2 parabolic flight (max |a_y + 9.81| = %.4f m/s^2)" % max_g_err
	)
	_check(
		landing_absorb_ok,
		"airborne touchdowns cushion cleanly into knee-flex landing absorption without floor sink"
	)

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _test_newtonian_bounce_leg_ik_and_split_body() -> void:
	print("[5/6] Newtonian Basketball Bounce, 2-Bone Leg IK & Upper/Lower Split-Body Blending")

	# 1) Newtonian basketball bounce: check restitution v_up = -e * v_impact & gravity -9.81 m/s^2 on rebound!
	var dur: float = 0.66
	var eps_p: float = 0.002
	var eps_t: float = eps_p * dur
	var y_pre: float = BallRig.evaluate_newtonian_bounce_y(0.50 - eps_p, dur)
	var y_imp: float = BallRig.evaluate_newtonian_bounce_y(0.50, dur)
	var y_post: float = BallRig.evaluate_newtonian_bounce_y(0.50 + eps_p, dur)
	var v_in: float = (y_imp - y_pre) / eps_t
	var v_out: float = (y_post - y_imp) / eps_t
	var e_measured: float = -v_out / v_in if absf(v_in) > 0.01 else 0.0

	var p_mid: float = 0.63
	var dp: float = 0.02
	var dt_b: float = dp * dur
	var yb0: float = BallRig.evaluate_newtonian_bounce_y(p_mid - dp, dur)
	var yb1: float = BallRig.evaluate_newtonian_bounce_y(p_mid, dur)
	var yb2: float = BallRig.evaluate_newtonian_bounce_y(p_mid + dp, dur)
	var ball_ay: float = (yb2 - 2.0 * yb1 + yb0) / (dt_b * dt_b)
	_check(
		absf(e_measured - BallRig.BALL_RESTITUTION) < 0.04 and absf(ball_ay + BallRig.GRAVITY_MPS2) < 0.15,
		"BallRig Newtonian bounce verified (restitution e=%.3f vs %.2f, rebound a_y=%.2f m/s^2)" % [
			e_measured, BallRig.BALL_RESTITUTION, ball_ay
		]
	)

	# 2) Direct 2-bone Leg IK accuracy & non-inverted knee check
	var rig: PlayerRig = PlayerRig.new()
	var anim: ProceduralAnimator = ProceduralAnimator.new()
	var ball: BallRig = BallRig.new()
	root.add_child(rig)
	root.add_child(ball)
	root.add_child(anim)
	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.apply_player_data(key_data)
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
	var hips: Node3D = rig.get_joint(&"hips")
	hips.position = Vector3(0.0, m.hip_y - 0.14, 0.0)
	var rest_ankle_l: Vector3 = m.joint_rest_globals[CharacterMeshBuilder.BONE_ANKLE_L]
	var target_ankle: Vector3 = Vector3(rest_ankle_l.x - 0.05, rest_ankle_l.y, rest_ankle_l.z - 0.08)
	rig.solve_leg_ik_2bone(true, target_ankle, 1.0, 1.0)
	rig.sync_skeleton_from_joints()
	var solved_ankle_pos: Vector3 = rig.get_bone_world_transform(CharacterMeshBuilder.BONE_ANKLE_L).origin
	var ik_err: float = solved_ankle_pos.distance_to(target_ankle)
	var ik_knee_deg: float = _measure_knee_bend_deg(rig, true)
	_check(
		ik_err <= 0.005 and ik_knee_deg < -10.0,
		"PlayerRig 2-bone Leg IK locks ankle cleanly (err=%.5fm, knee_bend=%.1f deg)" % [ik_err, ik_knee_deg]
	)

	# 3) Upper/lower split-body blending across procedural + mocap clips + living builder_idle
	anim.bind_rig(rig, ball)
	var split_ok: bool = true
	var combos: Array[Array] = [
		[&"jog", &"dribble_r"],
		[&"sprint", &"pass"],
		[&"idle", &"jump_shot"],
		[&"def_slide_l", &"crossover"],
	]
	for pair: Array in combos:
		anim.play_lower_body(pair[0] as StringName, 0.14)
		anim.play_upper_body(pair[1] as StringName, 0.14, 1.0, 1)
		for _s: int in range(12):
			anim.step(0.03)
			for b_i: int in range(PlayerRig.JOINT_COUNT):
				if not rig.get_joint_by_index(b_i).global_position.is_finite():
					split_ok = false
	anim.play(&"builder_idle", 0.14)
	for _s: int in range(12):
		anim.step(0.05)
		if not ball.visible:
			split_ok = false
	_check(
		split_ok,
		"upper/lower split-body blending (jog+dribble_r, sprint+pass, idle+jump_shot, def_slide_l+crossover) + builder_idle verified"
	)

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _test_live_gpu_contact_sheets_and_pro_arena(is_live_gpu: bool) -> void:
	print("[6/6] Live gl_compatibility GPU Contact Sheets & PRO_ARENA 6P Showcase Budget")
	if not is_live_gpu:
		print("  [SKIP-GPU] Headless mode: run with --rendering-method gl_compatibility to capture contact sheets & live GPU telemetry.")
		return

	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly in live gl_compatibility GPU mode")
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)
	await _wait_frames(4)

	var stage: VenueStage = shell.get_venue_stage()
	var showcase: RigShowcaseController = shell.get_rig_showcase()
	var world_vp: SubViewport = shell.find_child("WorldSubViewport", true, false) as SubViewport
	var boot_cam: Camera3D = shell.find_child("BootCamera", true, false) as Camera3D
	var capture_dir: String = OS.get_environment("OPEN_LANE_CAPTURE_DIR")
	if capture_dir.is_empty():
		capture_dir = ProjectSettings.globalize_path("res://captures")

	# 1) Capture 5-frame contact sheets for dribble_r, jump_shot, dunk, pass, block
	shell.set_shell_mode(MainShell.MODE_DEV_SHOWCASE)
	shell.apply_venue(VenuePaletteData.PRESET_SCHOOL_GYM, Color("#1D4ED8"), Color("#F8FAFC"))
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_1P)
	showcase.select_hero_preset(0)
	var hero_rig: PlayerRig = showcase.get_hero_rig()
	var hero_anim: ProceduralAnimator = showcase.get_hero_animator()

	# Clean 3/4 full-body framing showing sneakers on hardwood + overhead apex & ball
	stage.set_hero_camera_mode(false, true)
	stage.set_process(false)
	if boot_cam != null:
		boot_cam.fov = 48.0
		boot_cam.position = Vector3(1.50, 1.52, 4.45)
		boot_cam.look_at(Vector3(0.0, 1.28, 0.72), Vector3.UP)

	var contact_specs: Array[Dictionary] = [
		{"clip": &"dribble_r", "yaw": PI - 0.52, "times": PackedFloat32Array([0.00, 0.14, 0.33, 0.50, 0.60])},
		{"clip": &"jump_shot", "yaw": PI - 0.62, "times": PackedFloat32Array([0.00, 0.16, 0.36, 0.55, 0.88])},
		{"clip": &"dunk",      "yaw": PI - 0.58, "times": PackedFloat32Array([0.00, 0.22, 0.42, 0.59, 0.98])},
		{"clip": &"pass",      "yaw": PI - 0.65, "times": PackedFloat32Array([0.00, 0.18, 0.31, 0.44, 0.68])},
		{"clip": &"block",     "yaw": PI - 0.55, "times": PackedFloat32Array([0.00, 0.20, 0.52, 0.76, 0.90])},
	]

	var sheets_saved: int = 0
	showcase.set_process(false)
	for spec: Dictionary in contact_specs:
		var cid: StringName = spec["clip"] as StringName
		var yaw: float = float(spec["yaw"])
		var times: PackedFloat32Array = spec["times"] as PackedFloat32Array

		hero_anim.set_playing(false)
		hero_anim.play(cid, 0.0)
		hero_rig.rotation = Vector3(0.0, yaw, 0.0)

		var frames: Array[Image] = []
		for t: float in times:
			hero_rig.rotation = Vector3(0.0, yaw, 0.0)
			hero_anim.seek(t)
			await _wait_frames(3)
			var raw_img: Image = world_vp.get_texture().get_image() if world_vp != null else root.get_texture().get_image()
			if raw_img != null and not raw_img.is_empty():
				frames.append(raw_img)

		var out_file: String = "phase2d_contact_%s.png" % String(cid)
		if _save_contact_sheet(capture_dir, out_file, frames):
			sheets_saved += 1
	showcase.set_process(true)
	stage.set_process(true)

	_check(
		sheets_saved == contact_specs.size(),
		"captured all %d multi-frame GPU contact sheets (dribble_r, jump_shot, dunk, pass, block)" % sheets_saved
	)

	# 2) Verify PRO_ARENA 6P Showcase (all 6 17-joint rigs playing baked mocap clips + ball + 324 cheering crowd)
	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"))
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal("crowd_reaction_requested"):
		bus.emit_signal("crowd_reaction_requested", CrowdSystem.STATE_CHEER)
	else:
		stage.get_crowd_system().set_reaction_state(CrowdSystem.STATE_CHEER)
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_6P)
	stage.set_hero_camera_mode(false, true)
	if boot_cam != null:
		boot_cam.fov = MainShell.BROADCAST_CAMERA_FOV

	var six_mocap_clips: Array[StringName] = [
		&"dribble_r", &"idle", &"celebrate", &"def_slide_l", &"block", &"def_slide_r"
	]
	var six_anims: Array[ProceduralAnimator] = showcase.get_all_animators()
	var all_six_mocap: bool = six_anims.size() == 6
	for i: int in range(mini(6, six_anims.size())):
		six_anims[i].set_playing(true)
		six_anims[i].play(six_mocap_clips[i], 0.0)
		six_anims[i].seek(float(i) * 0.14)
		var c: AnimClipData = ProceduralAnimator.get_clip(six_mocap_clips[i])
		if c == null or not c.is_mocap_backed():
			all_six_mocap = false

	await _wait_frames(10)
	shell.get_perf_debug_hud().sample_metrics()
	await _wait_frames(2)

	var pro_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var pro_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("  [LIVE GPU PRO_ARENA 6P MOCAP + 324 CHEERING CROWD] draw_calls=%d/%d | triangles=%d/%d" % [
		pro_dc, MAX_HARD_DRAW_CALLS, pro_tris, MAX_VISIBLE_TRIANGLES
	])
	_check(all_six_mocap, "all 6 PRO_ARENA 17-joint rigs actively play baked mocap clips")
	_check(
		pro_dc <= MAX_HARD_DRAW_CALLS and pro_tris <= MAX_VISIBLE_TRIANGLES,
		"LIVE GPU PRO_ARENA 6P stays strictly within budgets (draw_calls=%d <= %d, triangles=%d <= %d)" % [
			pro_dc, MAX_HARD_DRAW_CALLS, pro_tris, MAX_VISIBLE_TRIANGLES
		]
	)

	var pro_img: Image = root.get_texture().get_image()
	if pro_img != null and not pro_img.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
		var pro_path: String = capture_dir.path_join("phase2d_pro_arena_6p.png")
		if pro_img.save_png(pro_path) == OK:
			print("  [CAPTURE] saved %s (%dx%d)" % [pro_path, pro_img.get_width(), pro_img.get_height()])

	root.remove_child(shell)
	shell.free()


func _save_contact_sheet(capture_dir: String, filename: String, frames: Array[Image]) -> bool:
	if frames.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(capture_dir)
	var src_w: int = frames[0].get_width()
	var src_h: int = frames[0].get_height()
	var crop_w: int = mini(src_w, 400)
	var crop_x: int = maxi(0, (src_w - crop_w) / 2)
	var sep_px: int = 3
	var total_w: int = crop_w * frames.size() + sep_px * maxi(0, frames.size() - 1)
	var sheet: Image = Image.create(total_w, src_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.06, 0.07, 0.09, 1.0))

	for i: int in range(frames.size()):
		var f_img: Image = frames[i]
		if f_img.get_format() != Image.FORMAT_RGBA8:
			f_img.convert(Image.FORMAT_RGBA8)
		var dst_x: int = i * (crop_w + sep_px)
		sheet.blit_rect(f_img, Rect2i(crop_x, 0, crop_w, src_h), Vector2i(dst_x, 0))

	var out_path: String = capture_dir.path_join(filename)
	var err: Error = sheet.save_png(out_path)
	if err == OK:
		print("  [CAPTURE] saved %s (%dx%d, %d frames)" % [out_path, total_w, src_h, frames.size()])
		return true
	return false


func _measure_elbow_bend_deg(rig: PlayerRig, is_left: bool) -> float:
	# Signed sagittal flexion angle of forearm relative to upper arm: +deg = anatomical forward flex, -deg = hyperextension
	var b_el: int = CharacterMeshBuilder.BONE_ELBOW_L if is_left else CharacterMeshBuilder.BONE_ELBOW_R
	var q: Quaternion = rig.get_joint_by_index(b_el).quaternion
	var forearm_dir: Vector3 = (q * Vector3.DOWN).normalized()
	return rad_to_deg(atan2(-forearm_dir.z, -forearm_dir.y))


func _measure_knee_bend_deg(rig: PlayerRig, is_left: bool) -> float:
	# Signed sagittal flexion angle of shin relative to thigh: -deg = anatomical backward flex, +deg = hyperextension
	var b_kn: int = CharacterMeshBuilder.BONE_KNEE_L if is_left else CharacterMeshBuilder.BONE_KNEE_R
	var q: Quaternion = rig.get_joint_by_index(b_kn).quaternion
	var shin_dir: Vector3 = (q * Vector3.DOWN).normalized()
	return rad_to_deg(atan2(-shin_dir.z, -shin_dir.y))


func _measure_actual_lowest_shoe_vertex_y(rig: PlayerRig) -> float:
	var body_mi: MeshInstance3D = rig.get_node_or_null("ProceduralSkeleton/CharacterBodyMesh") as MeshInstance3D
	if body_mi == null or body_mi.mesh == null or body_mi.skin == null:
		return 999.0
	var arrays: Array = body_mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array
	var skel: Skeleton3D = rig.get_skeleton()
	var skin: Skin = body_mi.skin
	var xf_l: Transform3D = skel.get_bone_global_pose(CharacterMeshBuilder.BONE_ANKLE_L) * skin.get_bind_pose(CharacterMeshBuilder.BONE_ANKLE_L)
	var xf_r: Transform3D = skel.get_bone_global_pose(CharacterMeshBuilder.BONE_ANKLE_R) * skin.get_bind_pose(CharacterMeshBuilder.BONE_ANKLE_R)
	var low_y: float = 999.0
	for v_i: int in range(verts.size()):
		var b0: int = bones[v_i * 4]
		if b0 == CharacterMeshBuilder.BONE_ANKLE_L:
			low_y = minf(low_y, (xf_l * verts[v_i]).y)
		elif b0 == CharacterMeshBuilder.BONE_ANKLE_R:
			low_y = minf(low_y, (xf_r * verts[v_i]).y)
	return low_y
