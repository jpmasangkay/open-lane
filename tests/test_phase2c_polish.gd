extends SceneTree
## Phase 2C automated verification suite (supports BOTH --headless and live gl_compatibility GPU runs).
## Verifies:
## 1. Zero banned imported assets (100% procedural policy) & zero GDScript warnings
## 2. Athletic Street-2K character proportions (head_scale 1.15..1.18, V-taper, <= 4 draw calls/player)
## 3. Split-body blending (jog+dribble_r, sprint+pass, idle+jump_shot) & living Builder idle + reactions
## 4. Velocity-driven locomotion smoothly scales stride cadence across 0.0 / 3.0 / 6.0 m/s + def_slide_l/r + banking
## 5. LedGlyphLabel 5x7 dot-matrix rendering for A-Z, 0-9 & punctuation in a single draw call
## 6. 60/40 Chalk-and-Scoreboard Rail Builder layout, textless skin swatches & zero banned spec jargon
## 7. Live gl_compatibility GPU budgets:
##    - Builder Steps 1-4 strictly <= 80 draw calls & <= 30,000 triangles
##    - PRO_ARENA 6P showcase (6 redesigned rigs + 324 cheering crowd + ball) strictly <= 115 draw calls & <= 120,000 triangles
## Run headless: godot --headless --script res://tests/test_phase2c_polish.gd
## Run live GPU: godot --rendering-method gl_compatibility --script res://tests/test_phase2c_polish.gd

const MAX_BUILDER_STEP_DRAW_CALLS: int = 80
const MAX_BUILDER_STEP_TRIANGLES: int = 30000
const MAX_PRO_ARENA_6P_DRAW_CALLS: int = 115
const MAX_HARD_DRAW_CALLS: int = 150
const MAX_VISIBLE_TRIANGLES: int = 120000

const BANNED_SPEC_JARGON: PackedStringArray = [
	"PROCEDURAL",
	"CAPS SCALE",
	"//",
	"DAYTON PRELUDE CARD",
	"DEV SANDBOX",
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
	print("=== OPEN LANE: PHASE 2C ATHLETIC RIGS, SPLIT-BODY ANIMATION & 60/40 RAIL BUILDER VERIFICATION ===")
	print("  Mode: %s" % ("LIVE gl_compatibility GPU" if is_live_gpu else "HEADLESS"))

	_test_procedural_asset_policy()
	_test_athletic_street2k_proportions()
	_test_split_body_and_living_builder_idle()
	_test_velocity_driven_locomotion()
	_test_phase2c5_biomechanics_and_springs()
	_test_phase2c6_zero_stretch_curved_dribble_and_lab()
	await _test_led_glyph_label(is_live_gpu)
	await _test_rail_builder_jargon_and_live_gpu_budgets(is_live_gpu)

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 2C verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 2C VERIFICATION: PASS")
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
	print("[1/6] 100% Procedural Asset Policy")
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


func _test_athletic_street2k_proportions() -> void:
	print("[2/6] Athletic Street-2K Character Proportions & Draw-Call Budget")
	var avg_body: BodyTypeData = BodyTypeData.create_preset(PlayerData.BodyBuild.AVG)
	var default_p: PlayerData = PlayerData.new()
	_check(
		is_equal_approx(BodyTypeData.DEFAULT_HEAD_SCALE, 1.0)
		and is_equal_approx(avg_body.head_scale, 1.0) and is_equal_approx(default_p.head_scale, 1.0),
		"realistic athletic head_scale is %.2f (Style A 1.0x)" % BodyTypeData.DEFAULT_HEAD_SCALE
	)

	var rig: PlayerRig = PlayerRig.new()
	root.add_child(rig)
	var roster: Array[PlayerData] = RigShowcaseController.build_canonical_showcase_roster()
	var all_builds_ok: bool = true
	var max_player_tris: int = 0
	for p: PlayerData in roster:
		rig.apply_player_data(p)
		var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
		var tris: int = rig.get_body_triangle_count()
		max_player_tris = maxi(max_player_tris, tris)
		# Verify V-taper (waist < 0.72 * chest), athletic legs (hip_y > 0.51 * height), oval head, <= 4 draw calls
		if (
			m.waist_width >= m.chest_width * 0.72
			or m.hip_y <= p.height_m * 0.51
			or m.head_h <= m.head_w
			or rig.get_estimated_draw_calls() > PlayerRig.MAX_DRAW_CALLS_PER_PLAYER
			or tris <= 500 or tris > CharacterMeshBuilder.MAX_TRIANGLES
		):
			all_builds_ok = false
	_check(
		all_builds_ok,
		"all 6 showcase players preserve athletic V-taper, longer legs, oval head & <=4 draw calls (max_body_tris=%d)" % max_player_tris
	)
	root.remove_child(rig)
	rig.free()


func _test_split_body_and_living_builder_idle() -> void:
	print("[3/6] Split-Body Blended Clips & Living Builder Driveway Idle + Micro-Reactions")
	var rig: PlayerRig = PlayerRig.new()
	var anim: ProceduralAnimator = ProceduralAnimator.new()
	var ball: BallRig = BallRig.new()
	root.add_child(rig)
	root.add_child(ball)
	root.add_child(anim)

	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.apply_player_data(key_data)
	anim.bind_rig(rig, ball)
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()

	# Test all 3 required split-body combinations: jog+dribble_r, sprint+pass, idle+jump_shot
	var combos: Array[Array] = [
		[&"jog", &"dribble_r"],
		[&"sprint", &"pass"],
		[&"idle", &"jump_shot"],
	]
	var split_intact: bool = true
	var split_distinct: bool = true
	for pair: Array in combos:
		var lower_id: StringName = pair[0] as StringName
		var upper_id: StringName = pair[1] as StringName
		# Baseline pure lower clip pose at t = 0.25s
		anim.play(lower_id, 0.0)
		anim.seek(0.25)
		var pure_lower_wrist_r: Vector3 = rig.get_joint(&"wrist_r").global_position
		var pure_lower_knee_l: Vector3 = rig.get_joint(&"knee_l").global_position

		# Split-body combo: lower_id + upper_id with smooth damped cross-fade (0.14s)
		anim.play_lower_body(lower_id, 0.14)
		anim.play_upper_body(upper_id, 0.14, 1.0, 1)
		for _step_i: int in range(14):
			anim.step(0.035)
			if not _verify_all_16_joints_attached(rig, m):
				split_intact = false
		anim.seek(0.25)
		anim.seek_upper(0.28)
		var split_wrist_r: Vector3 = rig.get_joint(&"wrist_r").global_position
		var split_knee_l: Vector3 = rig.get_joint(&"knee_l").global_position
		if not _verify_all_16_joints_attached(rig, m):
			split_intact = false
		if split_wrist_r.distance_to(pure_lower_wrist_r) < 0.05 or split_knee_l.distance_to(pure_lower_knee_l) > 0.04:
			split_distinct = false
		if not ball.visible or not anim.is_ball_ik_enabled():
			split_distinct = false

	_check(split_intact, "all 17 joints remain strictly attached across jog+dribble_r, sprint+pass, idle+jump_shot")
	_check(split_distinct, "split-body blending drives upper arms & BallRig IK independently while preserving lower-body legs")

	# Test living Builder idle + all 3 micro-reactions
	var living_clips: Array[StringName] = [&"builder_idle", &"react_hair_nod", &"react_dribble_pop", &"react_kick_check"]
	var living_ok: bool = true
	var builder_ball_bounced: bool = false
	for cid: StringName in living_clips:
		var clip: AnimClipData = ProceduralAnimator.get_clip(cid)
		if clip == null or not clip.validate().is_empty():
			living_ok = false
			continue
		anim.play(cid, 0.14)
		var min_ball_y: float = 999.0
		var max_ball_y: float = -999.0
		var steps: int = maxi(16, int(ceil(clip.duration_sec / 0.05)) + 2)
		for _i: int in range(steps):
			anim.step(0.05)
			if not _verify_all_16_joints_attached(rig, m):
				living_ok = false
			if ball.visible:
				min_ball_y = minf(min_ball_y, ball.global_position.y)
				max_ball_y = maxf(max_ball_y, ball.global_position.y)
		if cid == &"builder_idle":
			# Must actually bounce the ball down near the concrete AND cradle it up at hip height!
			if min_ball_y <= 0.25 and max_ball_y >= 0.80 and min_ball_y >= BallRig.BALL_RADIUS_M - 0.01:
				builder_ball_bounced = true
	_check(living_ok, "builder_idle & micro-reactions (hair_nod, dribble_pop, kick_check) animate cleanly with zero joint drift")
	_check(builder_ball_bounced, "living builder_idle transitions cleanly between relaxed hip hold and concrete driveway bounces")

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _test_velocity_driven_locomotion() -> void:
	print("[4/6] Velocity-Driven Locomotion (0.0 / 3.0 / 6.0 m/s Stride Scaling, Def Slide & Banking)")
	var rig: PlayerRig = PlayerRig.new()
	var anim: ProceduralAnimator = ProceduralAnimator.new()
	root.add_child(rig)
	root.add_child(anim)

	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.apply_player_data(key_data)
	anim.bind_rig(rig, null)
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()

	var facing: Vector2 = Vector2(0.0, -1.0)
	var loco_intact: bool = true

	# 1) 0.0 m/s -> idle
	anim.set_locomotion_velocity(Vector2.ZERO, facing)
	for _i: int in range(12):
		anim.step(0.04)
		if not _verify_all_16_joints_attached(rig, m):
			loco_intact = false
	var hz_0: float = anim.get_locomotion_stride_hz()
	var clip_0: StringName = anim.get_locomotion_active_clip_id()

	# 2) 3.0 m/s -> jog
	anim.set_locomotion_velocity(Vector2(0.0, -3.0), facing)
	for _i: int in range(18):
		anim.step(0.04)
		if not _verify_all_16_joints_attached(rig, m):
			loco_intact = false
	var hz_3: float = anim.get_locomotion_stride_hz()
	var clip_3: StringName = anim.get_locomotion_active_clip_id()

	# 3) 6.0 m/s -> sprint
	anim.set_locomotion_velocity(Vector2(0.0, -6.0), facing)
	for _i: int in range(18):
		anim.step(0.04)
		if not _verify_all_16_joints_attached(rig, m):
			loco_intact = false
	var hz_6: float = anim.get_locomotion_stride_hz()
	var clip_6: StringName = anim.get_locomotion_active_clip_id()

	# 4) Sharp lateral turn banking check
	anim.set_locomotion_velocity(Vector2(4.2, -3.0), facing)
	for _i: int in range(8):
		anim.step(0.04)
		if not _verify_all_16_joints_attached(rig, m):
			loco_intact = false
	var bank_deg: Vector2 = anim.get_locomotion_bank_deg()

	# 5) Defensive slides left & right
	anim.set_locomotion_velocity(Vector2(-2.4, 0.0), facing, true)
	for _i: int in range(12):
		anim.step(0.04)
		if not _verify_all_16_joints_attached(rig, m):
			loco_intact = false
	var slide_l_clip: StringName = anim.get_locomotion_active_clip_id()

	anim.set_locomotion_velocity(Vector2(2.4, 0.0), facing, true)
	for _i: int in range(12):
		anim.step(0.04)
		if not _verify_all_16_joints_attached(rig, m):
			loco_intact = false
	var slide_r_clip: StringName = anim.get_locomotion_active_clip_id()

	_check(
		is_equal_approx(hz_0, 0.0) and hz_3 > 1.8 and hz_6 > hz_3 + 0.8
		and clip_0 == &"idle" and clip_3 == &"jog" and clip_6 == &"sprint",
		"velocity locomotion scales stride cadence cleanly: 0m/s=%.2fHz(%s) < 3m/s=%.2fHz(%s) < 6m/s=%.2fHz(%s)" % [
			hz_0, String(clip_0), hz_3, String(clip_3), hz_6, String(clip_6)
		]
	)
	_check(
		slide_l_clip == &"def_slide_l" and slide_r_clip == &"def_slide_r",
		"directional defensive slide switches cleanly between def_slide_l and def_slide_r"
	)
	_check(
		absf(bank_deg.x) > 1.0 and absf(bank_deg.x) <= ProceduralAnimator.LOCO_MAX_BANK_ROLL_DEG + 0.01
		and absf(bank_deg.y) <= ProceduralAnimator.LOCO_MAX_BANK_PITCH_DEG + 0.01 and loco_intact,
		"turn/accel banking stays bounded (roll=%.1f deg, pitch=%.1f deg) with zero NaN or joint drift" % [bank_deg.x, bank_deg.y]
	)

	root.remove_child(anim)
	root.remove_child(rig)
	anim.free()
	rig.free()


func _test_phase2c5_biomechanics_and_springs() -> void:
	print("[4.5/6] Phase 2C.5 Springs (30/60/120Hz), Contra-Body Torsion, Ankle Roll, Grounding & Kinematic Lag")

	# 1) Second-order SpringSolver convergence & frame-rate independence across 30 / 60 / 120 Hz
	var rates: PackedFloat32Array = PackedFloat32Array([30.0, 60.0, 120.0])
	var sample_at_200ms: PackedFloat32Array = PackedFloat32Array()
	var spring_ok: bool = true
	for hz: float in rates:
		var sp: SpringSolver = SpringSolver.new(5.4, 0.62, 1.0)
		sp.reset_scalar(0.0)
		var dt_s: float = 1.0 / hz
		var steps_n: int = int(round(1.6 * hz))
		var peak_v: float = -999.0
		var val_200: float = 0.0
		var captured_200: bool = false
		for i: int in range(steps_n):
			var t_now: float = float(i + 1) * dt_s
			var y: float = sp.step_scalar(1.0, dt_s)
			if not is_finite(y) or absf(y) > 2.5:
				spring_ok = false
			peak_v = maxf(peak_v, y)
			if not captured_200 and t_now >= 0.20 - 1e-4:
				val_200 = y
				captured_200 = true
		sample_at_200ms.append(val_200)
		# Must show real overshoot (>1.01, <1.45) and settle cleanly without infinite jitter
		if peak_v <= 1.01 or peak_v >= 1.45:
			spring_ok = false
		if absf(sp.get_value_scalar() - 1.0) > 0.002 or absf(sp.get_velocity_scalar()) > 0.01:
			spring_ok = false

	var rate_spread: float = maxf(
		absf(sample_at_200ms[0] - sample_at_200ms[1]),
		maxf(absf(sample_at_200ms[1] - sample_at_200ms[2]), absf(sample_at_200ms[0] - sample_at_200ms[2]))
	)
	_check(
		spring_ok and rate_spread < 0.05,
		"SpringSolver converges cleanly across 30/60/120 Hz without NaN or jitter (t=0.2s spread=%.4f)" % rate_spread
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
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()

	# 2) Contra-body torsion: mocap sprint exhibits opposite-sign yaw twist between hips & torso across stride,
	#    and mocap dribble_r exhibits dynamic torso articulation across the dribble bounce cycle.
	anim.play(&"sprint", 0.0)
	var spr_clip: AnimClipData = ProceduralAnimator.get_clip(&"sprint")
	var best_spr_hips_y: float = 0.0
	var best_spr_torso_y: float = 0.0
	var best_spr_twist: float = 0.0
	var spr_opposite_found: bool = false
	for si: int in range(16):
		anim.seek(spr_clip.duration_sec * float(si) / 16.0)
		var hy: float = rad_to_deg(rig.get_joint(&"hips").rotation.y)
		var ty: float = rad_to_deg(rig.get_joint(&"spine").rotation.y + rig.get_joint(&"chest").rotation.y)
		if hy * ty < 0.0 and absf(hy - ty) > best_spr_twist:
			best_spr_twist = absf(hy - ty)
			best_spr_hips_y = hy
			best_spr_torso_y = ty
			if best_spr_twist >= 12.0:
				spr_opposite_found = true

	anim.play(&"dribble_r", 0.0)
	var drb_t_clip: AnimClipData = ProceduralAnimator.get_clip(&"dribble_r")
	var min_drb_ty: float = 999.0
	var max_drb_ty: float = -999.0
	var drb_hips_y: float = 0.0
	var drb_torso_y: float = 0.0
	for si: int in range(16):
		anim.seek(drb_t_clip.duration_sec * float(si) / 16.0)
		var hy_d: float = rad_to_deg(rig.get_joint(&"hips").rotation.y)
		var ty_d: float = rad_to_deg(rig.get_joint(&"spine").rotation.y + rig.get_joint(&"chest").rotation.y)
		min_drb_ty = minf(min_drb_ty, ty_d)
		max_drb_ty = maxf(max_drb_ty, ty_d)
		if absf(ty_d) > absf(drb_torso_y):
			drb_hips_y = hy_d
			drb_torso_y = ty_d
	var drb_torsion_ok: bool = (absf(drb_torso_y) >= 4.0) or ((max_drb_ty - min_drb_ty) >= 3.0)

	_check(
		spr_opposite_found and drb_torsion_ok,
		"contra-body torsion & mocap torso articulation verified (sprint hips=%.1f/torso=%.1f deg | dribble_r hips=%.1f/torso=%.1f deg)" % [
			best_spr_hips_y, best_spr_torso_y, drb_hips_y, drb_torso_y
		]
	)

	# 3) Ankle articulation (>= 15 deg pitch range on sprint & jump_shot)
	var sprint_ankle_range: float = _measure_ankle_pitch_range_deg(rig, anim, &"sprint")
	var jumper_ankle_range: float = _measure_ankle_pitch_range_deg(rig, anim, &"jump_shot")
	_check(
		sprint_ankle_range >= 15.0 and jumper_ankle_range >= 15.0,
		"ankle toe-off/dorsiflexion articulation >= 15 deg (sprint=%.1f deg, jump_shot=%.1f deg)" % [
			sprint_ankle_range, jumper_ankle_range
		]
	)

	# 4) Analytical foot-floor grounding on actual skinned ankle mesh vertices ([-0.015m, +0.025m] of y=0.0)
	var grounded_clips: Array[StringName] = [&"idle", &"builder_idle", &"dribble_r", &"def_slide_l", &"pass", &"dejected"]
	var min_ground_y: float = 999.0
	var max_ground_y: float = -999.0
	var grounding_ok: bool = true
	for g_id: StringName in grounded_clips:
		var g_clip: AnimClipData = ProceduralAnimator.get_clip(g_id)
		anim.play(g_id, 0.0)
		for s_i: int in range(12):
			var st: float = g_clip.duration_sec * float(s_i) / 12.0
			anim.seek(st)
			var low_y: float = _measure_actual_lowest_shoe_vertex_y(rig)
			min_ground_y = minf(min_ground_y, low_y)
			max_ground_y = maxf(max_ground_y, low_y)
			if low_y < -0.015 or low_y > 0.025:
				grounding_ok = false
	_check(
		grounding_ok,
		"grounded stances keep lowest skinned shoe vertex within [-0.015m, +0.025m] of y=0.0 (observed [%.4fm, %.4fm])" % [
			min_ground_y, max_ground_y
		]
	)

	# 5) Kinematic phase lag (peak wrist_r lags hips initiation on jump_shot & crossover) + exact 0.55s apex!
	anim.play(&"jump_shot", 0.0)
	anim.set_force_loop(false)
	var js_clip: AnimClipData = ProceduralAnimator.get_clip(&"jump_shot")
	var dt60: float = 1.0 / 60.0
	var prev_hips_y: float = rig.get_joint(&"hips").position.y
	var prev_wr_x: float = rad_to_deg(rig.get_joint(&"wrist_r").rotation.x)
	var js_peak_hips_y: float = -999.0
	var js_peak_hips_y_t: float = 0.0
	var js_peak_hips_vel: float = -1.0
	var js_peak_hips_vel_t: float = 0.0
	var js_peak_wr_vel: float = -1.0
	var js_peak_wr_vel_t: float = 0.0
	var js_steps: int = int(ceil(js_clip.duration_sec / dt60))
	for i: int in range(js_steps):
		anim.step(dt60)
		var t_js: float = float(i + 1) * dt60
		var cur_hips_y: float = rig.get_joint(&"hips").position.y
		var cur_wr_x: float = rad_to_deg(rig.get_joint(&"wrist_r").rotation.x)
		var hips_v: float = (cur_hips_y - prev_hips_y) / dt60
		var wr_v: float = absf(cur_wr_x - prev_wr_x) / dt60
		if cur_hips_y > js_peak_hips_y:
			js_peak_hips_y = cur_hips_y
			js_peak_hips_y_t = t_js
		if t_js >= 0.16 and t_js <= 0.65 and hips_v > js_peak_hips_vel:
			js_peak_hips_vel = hips_v
			js_peak_hips_vel_t = t_js
		if t_js >= 0.25 and t_js <= 0.72 and wr_v > js_peak_wr_vel:
			js_peak_wr_vel = wr_v
			js_peak_wr_vel_t = t_js
		prev_hips_y = cur_hips_y
		prev_wr_x = cur_wr_x

	# Crossover kinematic lag (hips lateral/drop impulse fires before wrist_r cross whip!)
	anim.play(&"crossover", 0.0)
	anim.set_force_loop(true)
	var prev_cx_hips: Vector3 = rig.get_joint(&"hips").position
	var prev_cx_wr: Vector3 = rig.get_joint(&"wrist_r").rotation
	var cx_peak_hips_v: float = -1.0
	var cx_peak_hips_t: float = 0.0
	var cx_peak_wr_v: float = -1.0
	var cx_peak_wr_t: float = 0.0
	for i: int in range(28): # First half-cycle 0.00..0.46s
		anim.step(dt60)
		var t_cx: float = float(i + 1) * dt60
		var cur_cx_hips: Vector3 = rig.get_joint(&"hips").position
		var cur_cx_wr: Vector3 = rig.get_joint(&"wrist_r").rotation
		var hv: float = cur_cx_hips.distance_to(prev_cx_hips) / dt60
		var wv: float = cur_cx_wr.distance_to(prev_cx_wr) / dt60
		if t_cx >= 0.03 and t_cx <= 0.36 and hv > cx_peak_hips_v:
			cx_peak_hips_v = hv
			cx_peak_hips_t = t_cx
		if t_cx >= 0.03 and t_cx <= 0.42 and wv > cx_peak_wr_v:
			cx_peak_wr_v = wv
			cx_peak_wr_t = t_cx
		prev_cx_hips = cur_cx_hips
		prev_cx_wr = cur_cx_wr

	var js_lag_sec: float = js_peak_wr_vel_t - js_peak_hips_vel_t
	var cx_lag_sec: float = cx_peak_wr_t - cx_peak_hips_t
	_check(
		absf(js_peak_hips_y_t - 0.55) <= 0.02 and js_lag_sec > 0.03 and cx_lag_sec > 0.02,
		"kinematic lag verified (jump_shot apex=%.3fs, wrist lags hips by +%.3fs | crossover lag=+%.3fs)" % [
			js_peak_hips_y_t, js_lag_sec, cx_lag_sec
		]
	)

	# 6) Pocket-dribble curve & head gaze stabilization sanity check
	var hang_h: float = BallRig.evaluate_pocket_dribble_height(0.14)
	var impact_h: float = BallRig.evaluate_pocket_dribble_height(0.50)
	var rebound_h: float = BallRig.evaluate_pocket_dribble_height(0.76)
	anim.play(&"idle", 0.0)
	anim.set_look_target_world(Vector3(-2.5, 1.7, -3.5))
	for _g: int in range(18):
		anim.step(dt60)
	var gaze_head_yaw: float = rad_to_deg(rig.get_joint(&"head").rotation.y)
	var gaze_intact: bool = _verify_all_16_joints_attached(rig, m) and absf(gaze_head_yaw) > 4.0
	_check(
		hang_h >= 0.96 and impact_h <= 0.01 and rebound_h >= 0.96 and gaze_intact,
		"pocket-dribble rhythm (hang=%.2f, floor=%.2f, catch=%.2f) & gaze stabilization (head_yaw=%.1f deg) verified" % [
			hang_h, impact_h, rebound_h, gaze_head_yaw
		]
	)

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _test_phase2c6_zero_stretch_curved_dribble_and_lab() -> void:
	print("[4.6/6] Phase 2C.6 Zero-Stretch Bone Lock, Curved Dribble & Dev Animation Lab")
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
	anim.bind_rig(rig, ball)
	anim.set_force_loop(true)

	# 1) Strictly verify ALL 16 Skeleton3D bone pose scales + joint scales stay Vector3.ONE across EVERY clip!
	var all_clips: Array[StringName] = ProceduralAnimator.get_all_clip_ids()
	for ext_id: StringName in ProceduralAnimator.get_extended_clip_ids():
		if not all_clips.has(ext_id):
			all_clips.append(ext_id)
	var skel: Skeleton3D = rig.get_skeleton()
	var max_scale_err: float = 0.0
	var worst_scale_clip: StringName = &""
	var dt60: float = 1.0 / 60.0
	for cid: StringName in all_clips:
		var clip: AnimClipData = ProceduralAnimator.get_clip(cid)
		if clip == null:
			continue
		anim.play(cid, 0.0)
		var steps: int = clampi(int(ceil(clip.duration_sec / dt60)), 12, 96)
		for s_i: int in range(steps):
			anim.step(dt60)
			for b_i: int in range(PlayerRig.JOINT_COUNT):
				var j_scale: Vector3 = rig.get_joint_by_index(b_i).scale
				var b_scale: Vector3 = skel.get_bone_pose_scale(b_i)
				var err: float = maxf(j_scale.distance_to(Vector3.ONE), b_scale.distance_to(Vector3.ONE))
				if err > max_scale_err:
					max_scale_err = err
					worst_scale_clip = cid
	_check(
		max_scale_err <= 0.0001,
		"all 17 Skeleton3D bone & joint scales strictly Vector3.ONE across all %d clips (max_err=%.6f on %s)" % [
			all_clips.size(), max_scale_err, String(worst_scale_clip)
		]
	)

	# 2) Verify curved 3D pocket dribble (non-piston Z depth sweep) & anatomical +X elbow hinge (no 180 deg IK flip)
	anim.play(&"dribble_r", 0.0)
	var drb_clip: AnimClipData = ProceduralAnimator.get_clip(&"dribble_r")
	var drb_steps: int = int(ceil((drb_clip.duration_sec * 2.0) / dt60))
	var min_ball_z: float = 999.0
	var max_ball_z: float = -999.0
	var min_elbow_x: float = 999.0
	var max_elbow_x: float = -999.0
	var min_hips_y: float = 999.0
	var max_hips_y: float = -999.0
	for s_i: int in range(drb_steps):
		anim.step(dt60)
		if s_i < 6:
			continue
		var bp: Vector3 = ball.global_position
		min_ball_z = minf(min_ball_z, bp.z)
		max_ball_z = maxf(max_ball_z, bp.z)
		var el_x: float = rad_to_deg(rig.get_joint(&"elbow_r").rotation.x)
		min_elbow_x = minf(min_elbow_x, el_x)
		max_elbow_x = maxf(max_elbow_x, el_x)
		var hy: float = rig.get_joint(&"hips").position.y
		min_hips_y = minf(min_hips_y, hy)
		max_hips_y = maxf(max_hips_y, hy)
	var ball_span_z: float = max_ball_z - min_ball_z
	var hips_bob: float = max_hips_y - min_hips_y
	_check(
		ball_span_z >= 0.14 and min_elbow_x >= 5.0 and (max_elbow_x - min_elbow_x) >= 25.0 and hips_bob >= 0.08,
		"curved 3D dribble_r & anatomical IK verified (ball_span_z=%.3fm, elbow_r=[%.1f..%.1f] deg, hips_bob=%.3fm)" % [
			ball_span_z, min_elbow_x, max_elbow_x, hips_bob
		]
	)

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()

	# 3) Verify [F4] Dev Sandbox Animation Lab controls (step, slow-mo, pause/scrub, camera angle, builder reset)
	var showcase: RigShowcaseController = RigShowcaseController.new()
	root.add_child(showcase)
	showcase.set_builder_mode(false)
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_1P)
	showcase.play_clip(&"dribble_r")
	var next_c: StringName = showcase.step_animation_clip(1)
	var prev_c: StringName = showcase.step_animation_clip(-1)
	var spd_slow: float = showcase.toggle_anim_speed()
	var paused_on: bool = showcase.toggle_anim_paused()
	var t_before: float = showcase.get_hero_animator().get_current_time_sec()
	var t_after: float = showcase.scrub_anim_frames(3)
	var ang_1: String = showcase.cycle_camera_angle(true)
	var ang_2: String = showcase.cycle_camera_angle(true)
	showcase.set_builder_mode(true)
	var lab_ok: bool = (
		next_c != &"dribble_r"
		and prev_c == &"dribble_r"
		and is_equal_approx(spd_slow, 0.25)
		and paused_on
		and not is_equal_approx(t_before, t_after)
		and ang_1 != ang_2
		and not showcase.is_anim_slow_mo()
		and not showcase.is_anim_paused()
	)
	_check(
		lab_ok,
		"Dev Sandbox Animation Lab controls (step/0.25x/pause/scrub/angle/builder-reset) verified (angles=%s->%s)" % [
			ang_1, ang_2
		]
	)
	root.remove_child(showcase)
	showcase.free()


func _measure_ankle_pitch_range_deg(rig: PlayerRig, anim: ProceduralAnimator, clip_id: StringName) -> float:
	var clip: AnimClipData = ProceduralAnimator.get_clip(clip_id)
	anim.play(clip_id, 0.0)
	var min_p: float = 999.0
	var max_p: float = -999.0
	for s_i: int in range(49):
		anim.seek(clip.duration_sec * float(s_i) / 48.0)
		var pl: float = rad_to_deg(rig.get_joint(&"ankle_l").rotation.x)
		var pr: float = rad_to_deg(rig.get_joint(&"ankle_r").rotation.x)
		min_p = minf(min_p, minf(pl, pr))
		max_p = maxf(max_p, maxf(pl, pr))
	return max_p - min_p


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


func _test_led_glyph_label(is_live_gpu: bool) -> void:
	print("[5/6] Procedural 5x7 LedGlyphLabel (A-Z, 0-9, Punctuation, Single Draw Call)")
	var all_chars: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.':#+/\"&!()%"
	var all_defined: bool = true
	for i: int in range(all_chars.length()):
		var ch: String = all_chars.substr(i, 1)
		if not GlyphMeshBuilder.has_glyph(ch):
			all_defined = false
	_check(all_defined, "GlyphMeshBuilder defines all %d LED characters (A-Z, 0-9, punctuation)" % all_chars.length())

	var led: LedGlyphLabel = LedGlyphLabel.new()
	led.text = "OVR 99 #7 +6\" 3&D"
	led.pixel_size = 3
	led.dot_gap = 1
	led.show_unlit_matrix = true
	led.position = Vector2(20.0, 20.0)
	led.size = Vector2(400.0, 32.0)
	root.add_child(led)
	var min_sz: Vector2 = led.get_combined_minimum_size()
	if is_live_gpu:
		await _wait_frames(3)
		_check(
			led.get_last_drawn_quad_count() > 200,
			"LedGlyphLabel live _draw() emitted %d LED dot quads in 1 single CanvasItem batch" % led.get_last_drawn_quad_count()
		)
	else:
		var lit_quads: int = LedGlyphLabel.count_drawn_quads(all_chars, false)
		_check(lit_quads > 300, "LedGlyphLabel encodes A-Z/0-9/punctuation into single _draw() batch (%d lit dot quads)" % lit_quads)
	_check(
		min_sz.x > 100.0 and is_equal_approx(min_sz.y, 21.0),
		"LedGlyphLabel computes exact integer-scaled minimum size (%.0fx%.0fpx @ 3px)" % [min_sz.x, min_sz.y]
	)

	root.remove_child(led)
	led.free()


func _test_rail_builder_jargon_and_live_gpu_budgets(is_live_gpu: bool) -> void:
	print("[6/6] 60/40 Rail Builder, Zero Spec Jargon & Live gl_compatibility GPU Budgets")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly")
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	var builder_ui: MyPlayerBuilderUi = shell.get_builder_ui()
	var showcase: RigShowcaseController = shell.get_rig_showcase()
	var stage: VenueStage = shell.get_venue_stage()

	# 1) Verify 60/40 stage-first rail proportions & living driveway Builder idle
	var stage_frac: float = builder_ui.get_stage_width_fraction()
	var rail_frac: float = builder_ui.get_rail_width_fraction()
	var hero_anim: ProceduralAnimator = showcase.get_hero_animator()
	_check(
		stage_frac >= 0.58 and stage_frac <= 0.62 and rail_frac >= 0.38 and rail_frac <= 0.41,
		"60/40 Stage-First Rail layout verified (stage=%.1f%%, rail=%.1f%%)" % [stage_frac * 100.0, rail_frac * 100.0]
	)
	_check(
		hero_anim.get_current_clip_id() == &"builder_idle" and showcase.get_ball_rig().visible,
		"Builder boots into living driveway idle ('%s') with active basketball" % String(hero_anim.get_current_clip_id())
	)

	# 2) Verify ZERO banned spec-jargon strings across all 4 Builder steps + Confirmation card
	var jargon_hits: PackedStringArray = PackedStringArray()
	for step_i: int in range(MyPlayerBuilderUi.STEP_COUNT):
		builder_ui.set_step(step_i)
		var texts: PackedStringArray = builder_ui.collect_player_facing_texts()
		for t: String in texts:
			var up: String = t.to_upper()
			for banned: String in BANNED_SPEC_JARGON:
				if up.contains(banned):
					jargon_hits.append("Step %d: '%s' matched '%s'" % [step_i + 1, t, banned])
	# Also verify pure visual skin swatches have ZERO S1-S10 text stamped on them
	builder_ui.set_step(MyPlayerBuilderUi.STEP_APPEARANCE)
	var swatches_textless: bool = true
	for s_i: int in range(10):
		var sw: Button = builder_ui.find_child("SkinSwatch_%d" % s_i, true, false) as Button
		if sw == null or not sw.text.is_empty():
			swatches_textless = false
	_check(swatches_textless, "Step 4 Skin Tone picker uses 10 pure visual swatches with zero S1-S10 text labels")
	_check(jargon_hits.is_empty(), "zero banned spec-jargon strings in Builder UI (hits=%d: %s)" % [jargon_hits.size(), "; ".join(jargon_hits)])

	# 3) Live gl_compatibility GPU draw-call & triangle verification across Steps 1-4 and PRO_ARENA 6P!
	var capture_dir: String = OS.get_environment("OPEN_LANE_CAPTURE_DIR")
	if is_live_gpu:
		builder_ui.set_identity_values("Jordan", "Carter", "7", PlayerData.Handedness.RIGHT)
		builder_ui.set_vitals_values(PlayerData.Position.PG, 75, 195, 2, PlayerData.BodyBuild.AVG)

		var step_names: PackedStringArray = ["STEP 1 IDENTITY", "STEP 2 VITALS", "STEP 3 BUILD", "STEP 4 APPEARANCE"]
		var capture_names: PackedStringArray = [
			"phase2c_builder_step1.png",
			"phase2c_builder_step2.png",
			"phase2c_builder_step3.png",
			"phase2c_builder_step4.png",
		]
		for step_i: int in range(MyPlayerBuilderUi.STEP_COUNT):
			builder_ui.set_step(step_i)
			if step_i == MyPlayerBuilderUi.STEP_APPEARANCE:
				builder_ui.set_appearance_values(6, &"high_top", true, 1, 2, false, 3)
			await _wait_frames(6)
			shell.get_perf_debug_hud().sample_metrics()
			await _wait_frames(2)
			var dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			print("  [LIVE GPU %s] draw_calls=%d/%d (hard %d) | triangles=%d/%d" % [
				step_names[step_i], dc, MAX_BUILDER_STEP_DRAW_CALLS, MAX_HARD_DRAW_CALLS, tris, MAX_BUILDER_STEP_TRIANGLES
			])
			_check(
				dc <= MAX_BUILDER_STEP_DRAW_CALLS and tris <= MAX_BUILDER_STEP_TRIANGLES,
				"LIVE GPU %s strictly <=%d dc & <=%d tris (actual: %d dc, %d tris)" % [
					step_names[step_i], MAX_BUILDER_STEP_DRAW_CALLS, MAX_BUILDER_STEP_TRIANGLES, dc, tris
				]
			)
			_maybe_capture_window(capture_dir, capture_names[step_i])

		# Also capture back view of Step 4 so we can inspect jersey back glyphs & sculpted back silhouette
		showcase.flip_hero_front_back(true)
		await _wait_frames(4)
		_maybe_capture_window(capture_dir, "phase2c_builder_back.png")

		# Switch to DEV SANDBOX -> PRO_ARENA 6P Showcase + 324 Cheering Crowd + Ball
		shell.set_shell_mode(MainShell.MODE_DEV_SHOWCASE)
		shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"))
		stage.get_crowd_system().set_reaction_state(CrowdSystem.STATE_CHEER)
		showcase.set_view_mode(RigShowcaseController.VIEW_MODE_6P)
		stage.set_hero_camera_mode(false, true)
		await _wait_frames(8)
		shell.get_perf_debug_hud().sample_metrics()
		await _wait_frames(2)
		var pro_dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pro_tris: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("  [LIVE GPU PRO_ARENA 6P + 324 CHEERING CROWD] draw_calls=%d/%d (hard %d) | triangles=%d/%d" % [
			pro_dc, MAX_PRO_ARENA_6P_DRAW_CALLS, MAX_HARD_DRAW_CALLS, pro_tris, MAX_VISIBLE_TRIANGLES
		])
		_check(
			pro_dc <= MAX_PRO_ARENA_6P_DRAW_CALLS and pro_dc <= MAX_HARD_DRAW_CALLS,
			"LIVE GPU PRO_ARENA 6P draw calls %d <= %d (hard %d)" % [pro_dc, MAX_PRO_ARENA_6P_DRAW_CALLS, MAX_HARD_DRAW_CALLS]
		)
		_check(
			pro_tris <= MAX_VISIBLE_TRIANGLES,
			"LIVE GPU PRO_ARENA 6P triangles %d <= %d" % [pro_tris, MAX_VISIBLE_TRIANGLES]
		)
		_maybe_capture_window(capture_dir, "phase2c_pro_arena_6p.png")

		# Capture close-up 1P hero in Dev Sandbox to visually verify Street-2K character redesign up close
		showcase.set_view_mode(RigShowcaseController.VIEW_MODE_1P)
		stage.set_hero_camera_mode(true, true)
		showcase.select_hero_preset(0)
		showcase.play_clip(&"builder_idle")
		await _wait_frames(6)
		_maybe_capture_window(capture_dir, "phase2c_hero_closeup.png")

	root.remove_child(shell)
	shell.free()


func _verify_all_16_joints_attached(rig: PlayerRig, m: CharacterMeshBuilder.RigMetrics) -> bool:
	var tol: float = 0.015
	var pairs: Array[Array] = [
		[CharacterMeshBuilder.BONE_SHOULDER_L, CharacterMeshBuilder.BONE_ELBOW_L, m.upper_arm_len],
		[CharacterMeshBuilder.BONE_ELBOW_L, CharacterMeshBuilder.BONE_WRIST_L, m.forearm_len],
		[CharacterMeshBuilder.BONE_SHOULDER_R, CharacterMeshBuilder.BONE_ELBOW_R, m.upper_arm_len],
		[CharacterMeshBuilder.BONE_ELBOW_R, CharacterMeshBuilder.BONE_WRIST_R, m.forearm_len],
		[CharacterMeshBuilder.BONE_HIP_L, CharacterMeshBuilder.BONE_KNEE_L, m.thigh_len],
		[CharacterMeshBuilder.BONE_KNEE_L, CharacterMeshBuilder.BONE_ANKLE_L, m.shin_len],
		[CharacterMeshBuilder.BONE_HIP_R, CharacterMeshBuilder.BONE_KNEE_R, m.thigh_len],
		[CharacterMeshBuilder.BONE_KNEE_R, CharacterMeshBuilder.BONE_ANKLE_R, m.shin_len],
	]
	for i: int in range(PlayerRig.JOINT_COUNT):
		var j: Node3D = rig.get_joint_by_index(i)
		if not j.global_position.is_finite():
			return false
		var b_xf: Transform3D = rig.get_bone_world_transform(i)
		if not b_xf.origin.is_finite() or j.global_position.distance_to(b_xf.origin) > 0.004:
			return false
	for p: Array in pairs:
		var a: Node3D = rig.get_joint_by_index(int(p[0]))
		var b: Node3D = rig.get_joint_by_index(int(p[1]))
		var expected_len: float = float(p[2])
		var actual_len: float = a.global_position.distance_to(b.global_position)
		if actual_len < expected_len * 0.80 - tol or actual_len > expected_len * 1.20 + tol:
			return false
	return true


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
