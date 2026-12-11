extends SceneTree
## Headless Rokoko Default FBX -> Open Lane 17-Joint MocapClipData (.tres) Retarget Baker.
## Run via: godot --headless --script res://tools/bake_mocap_library.gd
##
## Retargeting pipeline (Godot 4 axis-invariant character-space retargeting):
## 1. Loads Rokoko Default 60 FPS .fbx from gitignored raw_mocap/extracted/ via FBXDocument + FBXState.
## 2. Samples source Skeleton3D global pose vs global rest (delta_src = pose * rest^-1).
## 3. Normalizes studio facing yaw to Open Lane -Z forward (accounting for Rokoko +Z rest facing)
##    and applies target T-pose-to-I-pose rest basis (RotZ(-90 deg) Left arm, RotZ(+90 deg) Right arm).
## 4. Converts to target parent-relative local unit quaternions with strict hemisphere continuity.
## 5. Strips horizontal XZ root drift while preserving hip sway, pelvic tilt, and height-scaled Y.
## 6. Bakes per-frame foot-plant weights & airborne takeoff/landing timestamps for physics/IK runtime.

const SAMPLE_RATE_HZ: float = 30.0
const TARGET_HIPS_HEIGHT_M: float = 1.00 # BodyTypeData AVG 1.90m hip_y = 0.525 * 1.90 = 0.9975m
const OUTPUT_DIR_RES: String = "res://resources/animations/mocap"
const ROKOKO_REL_DIR: String = "raw_mocap/extracted/Mocap_Pack_09_Basketball/mocap/Rokoko_Default"

# Exact 17-joint source bone mapping matching BodyTypeData.JOINT_NAMES order
const SRC_BONE_NAMES: PackedStringArray = [
	"Hips",         # 0: hips
	"Spine2",       # 1: spine (waist / lower torso)
	"Spine4",       # 2: chest (upper ribcage / shoulders)
	"Neck",         # 3: neck
	"Head",         # 4: head
	"LeftArm",      # 5: shoulder_l
	"LeftForeArm",  # 6: elbow_l
	"LeftHand",     # 7: wrist_l
	"RightArm",     # 8: shoulder_r
	"RightForeArm", # 9: elbow_r
	"RightHand",    # 10: wrist_r
	"LeftThigh",    # 11: hip_l
	"LeftShin",     # 12: knee_l
	"LeftFoot",     # 13: ankle_l
	"RightThigh",   # 14: hip_r
	"RightShin",    # 15: knee_r
	"RightFoot",    # 16: ankle_r
]

# Mirror swap index map (L <-> R) for 17 canonical joints
const MIRROR_BONE_MAP: PackedInt32Array = [
	0,  # hips -> hips
	1,  # spine -> spine
	2,  # chest -> chest
	3,  # neck -> neck
	4,  # head -> head
	8,  # shoulder_l <- shoulder_r
	9,  # elbow_l <- elbow_r
	10, # wrist_l <- wrist_r
	5,  # shoulder_r <- shoulder_l
	6,  # elbow_r <- elbow_l
	7,  # wrist_r <- wrist_l
	14, # hip_l <- hip_r
	15, # knee_l <- knee_r
	16, # ankle_l <- ankle_r
	11, # hip_r <- hip_l
	12, # knee_r <- knee_l
	13, # ankle_r <- ankle_l
]


class BakeJob extends RefCounted:
	var clip_id: StringName = &""
	var fbx_file: String = ""
	var knots: Array[Vector2] = [] # (dst_time_sec, src_time_sec) monotone time-warp knots
	var looping: bool = true
	var mirrored: bool = false
	var ball_mode: StringName = BallRig.MODE_NONE
	var apex_time_sec: float = -1.0
	var is_airborne: bool = false
	var takeoff_time_sec: float = -1.0
	var landing_time_sec: float = -1.0
	var dribble_push_phase: float = 0.50
	var reference_speed_mps: float = 0.0
	var gaze_weight: float = 0.35
	var detrend_yaw: bool = false # Smoothly remove studio path heading drift (>35 deg) while preserving twist
	var max_xz_sway_m: float = 0.16
	var vertical_bob_gain: float = 1.0 # Scales natural mocap vertical dip around mean for athletic knee rhythm
	var apply_shot_wrist_snap: bool = false # Adds authentic gooseneck wrist flick (Pack 09 has no hand-glove IMUs)


func _init() -> void:
	call_deferred("_run_baker")


func _run_baker() -> void:
	print("=== OPEN LANE: HEADLESS MOCAP RETARGET & BAKER (17-JOINT) ===")
	var project_root: String = ProjectSettings.globalize_path("res://")
	var rokoko_dir: String = project_root.path_join(ROKOKO_REL_DIR)
	var out_abs_dir: String = ProjectSettings.globalize_path(OUTPUT_DIR_RES)

	if not DirAccess.dir_exists_absolute(rokoko_dir):
		push_error("Rokoko source directory not found: %s" % rokoko_dir)
		quit(1)
		return

	var mk_err: Error = DirAccess.make_dir_recursive_absolute(out_abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		push_error("Failed to create output dir %s (err=%d)" % [out_abs_dir, mk_err])
		quit(1)
		return

	var jobs: Array[BakeJob] = _build_bake_jobs()
	var ok_count: int = 0
	var fail_count: int = 0

	for job: BakeJob in jobs:
		var clip: MocapClipData = _bake_single_job(rokoko_dir, job)
		if clip == null:
			fail_count += 1
			continue
		var errs: PackedStringArray = clip.validate()
		if not errs.is_empty():
			push_error("Baked clip '%s' failed validation: %s" % [String(job.clip_id), ", ".join(errs)])
			fail_count += 1
			continue

		var out_res_path: String = "%s/%s.tres" % [OUTPUT_DIR_RES, String(job.clip_id)]
		var save_err: Error = ResourceSaver.save(clip, out_res_path)
		if save_err != OK:
			push_error("Failed to save %s (err=%d)" % [out_res_path, save_err])
			fail_count += 1
			continue

		ok_count += 1
		_print_clip_diagnostics(clip, out_res_path)

	print("=== BAKER SUMMARY: %d baked, %d failed ===" % [ok_count, fail_count])
	if fail_count > 0:
		quit(1)
	else:
		print("MOCAP LIBRARY BAKE: PASS")
		quit(0)


func _make_job(
	clip_id: StringName,
	fbx_file: String,
	knots: Array[Vector2],
	looping: bool,
	mirrored: bool,
	ball_mode: StringName,
	apex_sec: float = -1.0,
	is_airborne: bool = false,
	takeoff_sec: float = -1.0,
	landing_sec: float = -1.0,
	dribble_push_phase: float = 0.50,
	ref_speed: float = 0.0,
	gaze_w: float = 0.35,
	detrend_yaw: bool = false,
	max_xz_sway: float = 0.16,
	vertical_bob_gain: float = 1.0,
	apply_shot_wrist_snap: bool = false
) -> BakeJob:
	var j: BakeJob = BakeJob.new()
	j.clip_id = clip_id
	j.fbx_file = fbx_file
	j.knots = knots
	j.looping = looping
	j.mirrored = mirrored
	j.ball_mode = ball_mode
	j.apex_time_sec = apex_sec
	j.is_airborne = is_airborne
	j.takeoff_time_sec = takeoff_sec
	j.landing_time_sec = landing_sec
	j.dribble_push_phase = dribble_push_phase
	j.reference_speed_mps = ref_speed
	j.gaze_weight = gaze_w
	j.detrend_yaw = detrend_yaw
	j.max_xz_sway_m = max_xz_sway
	j.vertical_bob_gain = vertical_bob_gain
	j.apply_shot_wrist_snap = apply_shot_wrist_snap
	return j


func _build_bake_jobs() -> Array[BakeJob]:
	var jobs: Array[BakeJob] = []

	# 1. idle: Athletic basketball ready stance from 12_Defensive_Stance.fbx [1.35..3.90]
	jobs.append(_make_job(
		&"idle",
		"12_Defensive_Stance.fbx",
		[Vector2(0.00, 1.35), Vector2(1.25, 2.60), Vector2(2.55, 3.90)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45, false, 0.10
	))

	# 2. dribble_r: Stationary right-hand dribble from 01_Stationary_Dribble.fbx [15.14..16.02]
	# Retimed to 0.66s with lowest push-down aligned to phase 0.50 (t=0.33s) for BallRig bounce sync!
	jobs.append(_make_job(
		&"dribble_r",
		"01_Stationary_Dribble.fbx",
		[
			Vector2(0.00, 15.14),
			Vector2(0.11, 15.22),
			Vector2(0.33, 15.48),
			Vector2(0.50, 15.72),
			Vector2(0.66, 16.02),
		],
		true, false, BallRig.MODE_DRIBBLE_R, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.34, false, 0.025, 1.85, false
	))

	# 3. dribble_l: Exact mirrored left-hand dribble from 01_Stationary_Dribble.fbx
	jobs.append(_make_job(
		&"dribble_l",
		"01_Stationary_Dribble.fbx",
		[
			Vector2(0.00, 15.14),
			Vector2(0.11, 15.22),
			Vector2(0.33, 15.48),
			Vector2(0.50, 15.72),
			Vector2(0.66, 16.02),
		],
		true, true, BallRig.MODE_DRIBBLE_L, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.34, false, 0.025, 1.85, false
	))

	# 4. crossover: Crisp low right->left->right crossover from 06_Dribble_05.fbx [11.20..12.30]
	jobs.append(_make_job(
		&"crossover",
		"06_Dribble_05.fbx",
		[
			Vector2(0.00, 11.20),
			Vector2(0.21, 11.45),
			Vector2(0.42, 11.70),
			Vector2(0.66, 11.95),
			Vector2(0.90, 12.30),
		],
		true, false, BallRig.MODE_CROSSOVER, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.22, false, 0.16
	))

	# 5. pass: Two-hand chest pass with athletic step-in from 08_Chest_Pass_01.fbx [5.22..6.20]
	jobs.append(_make_job(
		&"pass",
		"08_Chest_Pass_01.fbx",
		[
			Vector2(0.00, 5.22),
			Vector2(0.31, 5.62),
			Vector2(0.50, 5.84),
			Vector2(0.78, 6.20),
		],
		true, false, BallRig.MODE_PASS, -1.0, false, -1.0, -1.0, 0.40, 0.0, 0.40, true, 0.14
	))

	# 6. jump_shot: Textbook jump shot from 18_Mid_Range_Jump_Shot.fbx [5.45..6.95]
	# CRITICAL: Retimed so takeoff=0.25s, EXACT hand release & ballistic apex=0.550s, landing=0.85s!
	# Flight T = 0.60s -> g=9.81 m/s^2 gives h = 0.125 * 9.81 * 0.36 = 0.441m natural vertical!
	jobs.append(_make_job(
		&"jump_shot",
		"18_Mid_Range_Jump_Shot.fbx",
		[
			Vector2(0.00, 5.45),
			Vector2(0.16, 5.85),
			Vector2(0.25, 6.06),
			Vector2(0.55, 6.39),
			Vector2(0.85, 6.72),
			Vector2(0.93, 6.80),
			Vector2(1.02, 6.95),
		],
		true, false, BallRig.MODE_SHOT, 0.55, true, 0.25, 0.85, 0.50, 0.0, 0.38, false, 0.10, 1.0, true
	))

	# 7. jump_shot_3pt: Deep 3-point jumper variant from 22_Three_Point_Shot.fbx [4.35..5.75]
	# Also locked strictly to 0.550s apex/release!
	jobs.append(_make_job(
		&"jump_shot_3pt",
		"22_Three_Point_Shot.fbx",
		[
			Vector2(0.00, 4.35),
			Vector2(0.16, 4.68),
			Vector2(0.25, 4.86),
			Vector2(0.55, 5.15),
			Vector2(0.85, 5.46),
			Vector2(0.93, 5.56),
			Vector2(1.02, 5.75),
		],
		true, false, BallRig.MODE_SHOT, 0.55, true, 0.25, 0.85, 0.50, 0.0, 0.38, false, 0.10, 1.0, true
	))

	# 8. layup: Driving finger-roll layup from 16_Layup.fbx [4.62..5.72] (mirrored -> right-hand finish)
	jobs.append(_make_job(
		&"layup",
		"16_Layup.fbx",
		[
			Vector2(0.00, 4.62),
			Vector2(0.24, 4.88),
			Vector2(0.56, 5.25),
			Vector2(0.88, 5.54),
			Vector2(1.08, 5.72),
		],
		true, true, BallRig.MODE_LAYUP, 0.56, true, 0.24, 0.88, 0.50, 0.0, 0.40, true, 0.14
	))

	# 9. dunk: Explosive slam dunk from 19_Slam_Dunk_01.fbx [2.04..3.15]
	jobs.append(_make_job(
		&"dunk",
		"19_Slam_Dunk_01.fbx",
		[
			Vector2(0.00, 2.04),
			Vector2(0.14, 2.15),
			Vector2(0.24, 2.28),
			Vector2(0.59, 2.60),
			Vector2(0.94, 2.94),
			Vector2(1.04, 3.01),
			Vector2(1.18, 3.15),
		],
		true, false, BallRig.MODE_DUNK, 0.59, true, 0.24, 0.94, 0.50, 0.0, 0.36, true, 0.14
	))

	# 10. block: High right-hand rim-protector swat from 15_Shot_Block_02.fbx [0.92..2.06]
	jobs.append(_make_job(
		&"block",
		"15_Shot_Block_02.fbx",
		[
			Vector2(0.00, 0.92),
			Vector2(0.14, 1.04),
			Vector2(0.22, 1.12),
			Vector2(0.52, 1.44),
			Vector2(0.82, 1.77),
			Vector2(0.92, 1.90),
			Vector2(1.06, 2.06),
		],
		true, false, BallRig.MODE_NONE, 0.52, true, 0.22, 0.82, 0.50, 0.0, 0.36, true, 0.12
	))

	# 11. celebrate: Arms-raised victory hops from 23_Game_Winning_Shot.fbx [8.85..11.15]
	jobs.append(_make_job(
		&"celebrate",
		"23_Game_Winning_Shot.fbx",
		[Vector2(0.00, 8.85), Vector2(1.10, 10.00), Vector2(2.20, 11.15)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.30, false, 0.12
	))

	# 12. def_slide_l: Lateral defensive slide left from 12_Defensive_Stance.fbx [6.80..7.70]
	jobs.append(_make_job(
		&"def_slide_l",
		"12_Defensive_Stance.fbx",
		[Vector2(0.00, 6.80), Vector2(0.36, 7.25), Vector2(0.72, 7.70)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 2.60, 0.45, true, 0.14
	))

	# 13. def_slide_r: Exact mirrored lateral defensive slide right
	jobs.append(_make_job(
		&"def_slide_r",
		"12_Defensive_Stance.fbx",
		[Vector2(0.00, 6.80), Vector2(0.36, 7.25), Vector2(0.72, 7.70)],
		true, true, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 2.60, 0.45, true, 0.14
	))

	return jobs


func _bake_single_job(rokoko_dir: String, job: BakeJob) -> MocapClipData:
	var full_path: String = rokoko_dir.path_join(job.fbx_file)
	if not FileAccess.file_exists(full_path):
		push_error("FBX file missing: %s" % full_path)
		return null

	var fbx_doc: FBXDocument = FBXDocument.new()
	var fbx_state: FBXState = FBXState.new()
	var err: Error = fbx_doc.append_from_file(full_path, fbx_state)
	if err != OK:
		push_error("FBXDocument.append_from_file failed for %s (err=%d)" % [job.fbx_file, err])
		return null

	var scene_root: Node = fbx_doc.generate_scene(fbx_state)
	if scene_root == null:
		push_error("FBXDocument.generate_scene returned null for %s" % job.fbx_file)
		return null

	var skel: Skeleton3D = _find_skeleton(scene_root)
	var ap: AnimationPlayer = _find_anim_player(scene_root)
	if skel == null or ap == null or ap.get_animation_list().is_empty():
		push_error("Missing Skeleton3D or AnimationPlayer in %s" % job.fbx_file)
		scene_root.free()
		return null

	var anim_name: String = ap.get_animation_list()[0]
	var anim: Animation = ap.get_animation(anim_name)
	var src_dur: float = anim.length

	# Resolve all 17 source bone indices & global rest inverses
	var src_indices: PackedInt32Array = PackedInt32Array()
	var src_rest_invs: Array[Basis] = []
	src_indices.resize(BodyTypeData.JOINT_COUNT)
	src_rest_invs.resize(BodyTypeData.JOINT_COUNT)
	for j: int in range(BodyTypeData.JOINT_COUNT):
		var b_idx: int = skel.find_bone(SRC_BONE_NAMES[j])
		if b_idx < 0:
			push_error("Missing required source bone '%s' in %s" % [SRC_BONE_NAMES[j], job.fbx_file])
			scene_root.free()
			return null
		src_indices[j] = b_idx
		src_rest_invs[j] = skel.get_bone_global_rest(b_idx).basis.orthonormalized().inverse()

	var src_hips_idx: int = src_indices[CharacterMeshBuilder.BONE_HIPS]
	var src_lfoot_idx: int = src_indices[CharacterMeshBuilder.BONE_ANKLE_L]
	var src_rfoot_idx: int = src_indices[CharacterMeshBuilder.BONE_ANKLE_R]
	var src_hips_rest_y: float = maxf(0.1, skel.get_bone_global_rest(src_hips_idx).origin.y)
	var height_scale: float = TARGET_HIPS_HEIGHT_M / src_hips_rest_y

	# Target T-pose global rest basis for each of Open Lane's 17 bones
	# (Arms in Open Lane rest straight down -Y; Rokoko rest is horizontal T-pose!)
	var t_target: Array[Basis] = _build_target_tpose_bases()
	var parents: PackedInt32Array = CharacterMeshBuilder.get_bone_parents()
	var r_rest_flip: Basis = Basis(Vector3.UP, PI) # Maps Open Lane -Z rest -> Rokoko +Z rest

	var dst_dur: float = job.knots[job.knots.size() - 1].x
	var frame_count: int = maxi(2, int(roundf(dst_dur * SAMPLE_RATE_HZ)) + 1)

	root.add_child(scene_root)
	ap.assigned_animation = anim_name

	# Pass 1: Sample raw yaw & hips positions to determine studio facing alignment & drift line
	var raw_yaws: PackedFloat32Array = PackedFloat32Array()
	var raw_hips_pos: PackedVector3Array = PackedVector3Array()
	var raw_lfoot_y: PackedFloat32Array = PackedFloat32Array()
	var raw_rfoot_y: PackedFloat32Array = PackedFloat32Array()
	raw_yaws.resize(frame_count)
	raw_hips_pos.resize(frame_count)
	raw_lfoot_y.resize(frame_count)
	raw_rfoot_y.resize(frame_count)

	var sin_sum: float = 0.0
	var cos_sum: float = 0.0
	for f: int in range(frame_count):
		var dst_t: float = dst_dur * float(f) / float(frame_count - 1)
		var src_t: float = clampf(_eval_time_warp(job.knots, dst_t), 0.0, src_dur)
		ap.seek(src_t, true)
		skel.force_update_all_bone_transforms()

		var hp_xf: Transform3D = skel.get_bone_global_pose(src_hips_idx)
		raw_hips_pos[f] = hp_xf.origin
		var delta_h: Basis = hp_xf.basis.orthonormalized() * src_rest_invs[CharacterMeshBuilder.BONE_HIPS]
		var fwd: Vector3 = delta_h * Vector3(0.0, 0.0, 1.0) # Rokoko forward is +Z
		var y_ang: float = atan2(fwd.x, fwd.z)
		raw_yaws[f] = y_ang
		sin_sum += sin(y_ang)
		cos_sum += cos(y_ang)

		raw_lfoot_y[f] = skel.get_bone_global_pose(src_lfoot_idx).origin.y
		raw_rfoot_y[f] = skel.get_bone_global_pose(src_rfoot_idx).origin.y

	var mean_yaw: float = atan2(sin_sum, cos_sum)

	# Build per-frame studio heading alignment yaw (constant mean_yaw, OR smooth linear ramp if detrend_yaw)
	var unwrapped_yaws: PackedFloat32Array = PackedFloat32Array()
	unwrapped_yaws.resize(frame_count)
	unwrapped_yaws[0] = raw_yaws[0]
	for f: int in range(1, frame_count):
		unwrapped_yaws[f] = unwrapped_yaws[f - 1] + angle_difference(unwrapped_yaws[f - 1], raw_yaws[f])

	var align_yaws: PackedFloat32Array = PackedFloat32Array()
	align_yaws.resize(frame_count)
	if job.detrend_yaw:
		# Smoothly track large capture-volume heading turns while keeping rapid athletic hip twist intact
		for f: int in range(frame_count):
			var u: float = float(f) / float(frame_count - 1)
			var lin_yaw: float = lerpf(unwrapped_yaws[0], unwrapped_yaws[frame_count - 1], u)
			# Blend 75% toward smoothed local heading if turn exceeds 20 deg
			var local_sum: float = 0.0
			var local_cnt: int = 0
			var win: int = maxi(2, frame_count / 6)
			for k: int in range(maxi(0, f - win), mini(frame_count, f + win + 1)):
				local_sum += unwrapped_yaws[k]
				local_cnt += 1
			var smooth_yaw: float = local_sum / float(maxi(1, local_cnt))
			align_yaws[f] = lerpf(lin_yaw, smooth_yaw, 0.65)
	else:
		for f: int in range(frame_count):
			align_yaws[f] = mean_yaw

	# Pass 2: Retarget all 17 joints frame-by-frame in character space
	var baked_hips: PackedVector3Array = PackedVector3Array()
	var baked_quats: Array[Quaternion] = []
	var plant_l: PackedFloat32Array = PackedFloat32Array()
	var plant_r: PackedFloat32Array = PackedFloat32Array()
	baked_hips.resize(frame_count)
	baked_quats.resize(frame_count * BodyTypeData.JOINT_COUNT)
	plant_l.resize(frame_count)
	plant_r.resize(frame_count)

	var target_globals: Array[Basis] = []
	target_globals.resize(BodyTypeData.JOINT_COUNT)

	var xz_start: Vector3 = Vector3(raw_hips_pos[0].x, 0.0, raw_hips_pos[0].z)
	var xz_end: Vector3 = Vector3(raw_hips_pos[frame_count - 1].x, 0.0, raw_hips_pos[frame_count - 1].z)

	for f: int in range(frame_count):
		var u: float = float(f) / float(frame_count - 1)
		var dst_t: float = dst_dur * u
		var src_t: float = clampf(_eval_time_warp(job.knots, dst_t), 0.0, src_dur)
		ap.seek(src_t, true)
		skel.force_update_all_bone_transforms()

		var r_world_to_ol: Basis = Basis(Vector3.UP, PI - align_yaws[f])

		# Strip linear horizontal XZ drift while keeping natural sway rotated into Open Lane space
		var raw_p: Vector3 = raw_hips_pos[f]
		var drift_xz: Vector3 = xz_start.lerp(xz_end, u)
		var sway_src: Vector3 = Vector3(raw_p.x - drift_xz.x, raw_p.y - src_hips_rest_y, raw_p.z - drift_xz.z)
		var sway_ol: Vector3 = r_world_to_ol * sway_src * height_scale
		sway_ol.x = clampf(sway_ol.x, -job.max_xz_sway_m, job.max_xz_sway_m)
		sway_ol.z = clampf(sway_ol.z, -job.max_xz_sway_m, job.max_xz_sway_m)
		baked_hips[f] = sway_ol

		# Foot-plant weight from Rokoko ankle elevation (rest ankle Y = 0.075m)
		var pl: float = 1.0 - _smoothstep(0.095, 0.155, raw_lfoot_y[f])
		var pr: float = 1.0 - _smoothstep(0.095, 0.155, raw_rfoot_y[f])
		if job.is_airborne and job.takeoff_time_sec >= 0.0 and job.landing_time_sec > job.takeoff_time_sec:
			var air_out: float = _smoothstep(job.takeoff_time_sec - 0.04, job.takeoff_time_sec + 0.02, dst_t)
			var air_in: float = _smoothstep(job.landing_time_sec - 0.02, job.landing_time_sec + 0.04, dst_t)
			var air_mask: float = air_out * (1.0 - air_in)
			pl *= (1.0 - air_mask)
			pr *= (1.0 - air_mask)
		plant_l[f] = clampf(pl, 0.0, 1.0)
		plant_r[f] = clampf(pr, 0.0, 1.0)

		# Character-space delta retargeting onto Open Lane 17-joint hierarchy
		for j: int in range(BodyTypeData.JOINT_COUNT):
			var s_idx: int = src_indices[j]
			var pose_b: Basis = skel.get_bone_global_pose(s_idx).basis.orthonormalized()
			var delta_src: Basis = pose_b * src_rest_invs[j]
			var delta_ol: Basis = (r_world_to_ol * delta_src * r_rest_flip).orthonormalized()
			target_globals[j] = (delta_ol * t_target[j]).orthonormalized()

			var p_idx: int = parents[j]
			var local_b: Basis = (
				target_globals[j]
				if p_idx < 0
				else (target_globals[p_idx].inverse() * target_globals[j]).orthonormalized()
			)
			var q_loc: Quaternion = local_b.get_rotation_quaternion().normalized()
			# Clamp tiny sensor hyperextension (< 0 deg on elbow, > 0 deg on knee) cleanly
			q_loc = _clamp_anatomical_hinge(j, q_loc)
			baked_quats[f * BodyTypeData.JOINT_COUNT + j] = q_loc

	root.remove_child(scene_root)
	scene_root.free()

	# Center horizontal XZ sway mean to (0, 0) & apply optional athletic vertical bounce gain
	var mean_x: float = 0.0
	var mean_y: float = 0.0
	var mean_z: float = 0.0
	for f: int in range(frame_count):
		mean_x += baked_hips[f].x
		mean_y += baked_hips[f].y
		mean_z += baked_hips[f].z
	mean_x /= float(frame_count)
	mean_y /= float(frame_count)
	mean_z /= float(frame_count)
	for f: int in range(frame_count):
		var boosted_y: float = mean_y + (baked_hips[f].y - mean_y) * job.vertical_bob_gain
		if job.vertical_bob_gain > 1.05:
			# Shift stance baseline slightly lower so enhanced dribble dip drives crisp bent-knee bounce
			boosted_y -= 0.045 * (job.vertical_bob_gain - 1.0)
		baked_hips[f] = Vector3(
			clampf(baked_hips[f].x - mean_x, -job.max_xz_sway_m, job.max_xz_sway_m),
			boosted_y,
			clampf(baked_hips[f].z - mean_z, -job.max_xz_sway_m, job.max_xz_sway_m)
		)

	# Authentic gooseneck wrist snap on jump shots (Pack 09 uses body-only Rokoko IMUs without finger gloves)
	if job.apply_shot_wrist_snap and job.apex_time_sec > 0.0:
		var rel_t: float = job.apex_time_sec
		for f: int in range(frame_count):
			var dst_t: float = dst_dur * float(f) / float(maxi(1, frame_count - 1))
			# Cock wrist back cleanly into set point (rel-0.16..rel-0.06), snap sharply through release (rel-0.05..rel+0.04), hold follow-through!
			var cock_w: float = _smoothstep(rel_t - 0.18, rel_t - 0.06, dst_t) * (1.0 - _smoothstep(rel_t - 0.05, rel_t + 0.02, dst_t))
			var hold_end_t: float = minf(dst_dur - 0.04, rel_t + 0.38)
			var snap_w: float = _smoothstep(rel_t - 0.045, rel_t + 0.045, dst_t) * (1.0 - _smoothstep(rel_t + 0.24, maxf(rel_t + 0.28, hold_end_t), dst_t))
			var wrist_pitch_deg: float = cock_w * 28.0 - snap_w * 74.0
			var idx_wr: int = f * BodyTypeData.JOINT_COUNT + CharacterMeshBuilder.BONE_WRIST_R
			var q_flick: Quaternion = Quaternion.from_euler(Vector3(deg_to_rad(wrist_pitch_deg), 0.0, 0.0))
			baked_quats[idx_wr] = (baked_quats[idx_wr] * q_flick).normalized()

	# Optional mirror pass across YZ plane (x -> -x, swap L <-> R joints, flip q.y & q.z)
	if job.mirrored:
		var m_quats: Array[Quaternion] = []
		m_quats.resize(frame_count * BodyTypeData.JOINT_COUNT)
		for f: int in range(frame_count):
			baked_hips[f] = Vector3(-baked_hips[f].x, baked_hips[f].y, baked_hips[f].z)
			var tmp_p: float = plant_l[f]
			plant_l[f] = plant_r[f]
			plant_r[f] = tmp_p
			var base_i: int = f * BodyTypeData.JOINT_COUNT
			for j: int in range(BodyTypeData.JOINT_COUNT):
				var src_q: Quaternion = baked_quats[base_i + MIRROR_BONE_MAP[j]]
				m_quats[base_i + j] = Quaternion(src_q.x, -src_q.y, -src_q.z, src_q.w).normalized()
		baked_quats = m_quats

	# Seamless loop closing over final 14% of frames for looping clips
	if job.looping and frame_count >= 8:
		var seam_frames: int = clampi(int(roundf(float(frame_count) * 0.14)), 3, frame_count / 3)
		var start_i: int = frame_count - seam_frames
		var hips_err: Vector3 = baked_hips[0] - baked_hips[frame_count - 1]
		var pl_err: float = plant_l[0] - plant_l[frame_count - 1]
		var pr_err: float = plant_r[0] - plant_r[frame_count - 1]
		for f: int in range(start_i, frame_count):
			var w: float = _smoothstep(0.0, 1.0, float(f - start_i) / float(maxi(1, frame_count - 1 - start_i)))
			baked_hips[f] += hips_err * w
			plant_l[f] = clampf(plant_l[f] + pl_err * w, 0.0, 1.0)
			plant_r[f] = clampf(plant_r[f] + pr_err * w, 0.0, 1.0)
			var base_f: int = f * BodyTypeData.JOINT_COUNT
			for j: int in range(BodyTypeData.JOINT_COUNT):
				var q0: Quaternion = baked_quats[j]
				var q_end: Quaternion = baked_quats[(frame_count - 1) * BodyTypeData.JOINT_COUNT + j]
				if q_end.dot(q0) < 0.0:
					q0 = -q0
				var q_cur: Quaternion = baked_quats[base_f + j]
				var q_target: Quaternion = (q0 * q_end.inverse() * q_cur).normalized()
				if q_cur.dot(q_target) < 0.0:
					q_target = -q_target
				baked_quats[base_f + j] = q_cur.slerp(q_target, w).normalized()
		# Guarantee exact loop boundary match
		baked_hips[frame_count - 1] = baked_hips[0]
		plant_l[frame_count - 1] = plant_l[0]
		plant_r[frame_count - 1] = plant_r[0]
		for j: int in range(BodyTypeData.JOINT_COUNT):
			baked_quats[(frame_count - 1) * BodyTypeData.JOINT_COUNT + j] = baked_quats[j]

	# Enforce strict quaternion hemisphere continuity across entire track (q.dot(prev_q) < 0 -> -q)
	var packed_quats: PackedVector4Array = PackedVector4Array()
	packed_quats.resize(frame_count * BodyTypeData.JOINT_COUNT)
	for j: int in range(BodyTypeData.JOINT_COUNT):
		var prev_q: Quaternion = baked_quats[j].normalized()
		if prev_q.w < 0.0:
			prev_q = -prev_q
		packed_quats[j] = Vector4(prev_q.x, prev_q.y, prev_q.z, prev_q.w)
		for f: int in range(1, frame_count):
			var idx: int = f * BodyTypeData.JOINT_COUNT + j
			var q: Quaternion = baked_quats[idx].normalized()
			if q.dot(prev_q) < 0.0:
				q = -q
			packed_quats[idx] = Vector4(q.x, q.y, q.z, q.w)
			prev_q = q

	var clip: MocapClipData = MocapClipData.new()
	clip.clip_id = job.clip_id
	clip.source_fbx_name = job.fbx_file
	clip.source_window_sec = Vector2(job.knots[0].y, job.knots[job.knots.size() - 1].y)
	clip.mirrored = job.mirrored
	clip.duration_sec = dst_dur
	clip.sample_rate_hz = SAMPLE_RATE_HZ
	clip.frame_count = frame_count
	clip.joint_count = BodyTypeData.JOINT_COUNT
	clip.looping = job.looping
	clip.apex_time_sec = job.apex_time_sec
	clip.ball_mode = job.ball_mode
	clip.reference_speed_mps = job.reference_speed_mps
	clip.gaze_weight = job.gaze_weight
	clip.is_airborne = job.is_airborne
	clip.takeoff_time_sec = job.takeoff_time_sec
	clip.landing_time_sec = job.landing_time_sec
	clip.dribble_push_phase = job.dribble_push_phase
	clip.hips_offsets = baked_hips
	clip.joint_quats = packed_quats
	clip.foot_plant_l = plant_l
	clip.foot_plant_r = plant_r
	return clip


func _build_target_tpose_bases() -> Array[Basis]:
	var bases: Array[Basis] = []
	bases.resize(BodyTypeData.JOINT_COUNT)
	for i: int in range(BodyTypeData.JOINT_COUNT):
		bases[i] = Basis.IDENTITY
	var t_left: Basis = Basis(Vector3.BACK, -PI * 0.5)
	var t_right: Basis = Basis(Vector3.BACK, PI * 0.5)
	bases[CharacterMeshBuilder.BONE_SHOULDER_L] = t_left
	bases[CharacterMeshBuilder.BONE_ELBOW_L] = t_left
	bases[CharacterMeshBuilder.BONE_WRIST_L] = t_left
	bases[CharacterMeshBuilder.BONE_SHOULDER_R] = t_right
	bases[CharacterMeshBuilder.BONE_ELBOW_R] = t_right
	bases[CharacterMeshBuilder.BONE_WRIST_R] = t_right
	return bases


func _clamp_anatomical_hinge(bone_idx: int, q: Quaternion) -> Quaternion:
	# Prevent Rokoko IMU hyperextension beyond anatomical hinge limits on elbows (+X flex) & knees (-X flex)
	if bone_idx == CharacterMeshBuilder.BONE_ELBOW_L or bone_idx == CharacterMeshBuilder.BONE_ELBOW_R:
		var e: Vector3 = q.get_euler()
		if e.x < deg_to_rad(3.0):
			e.x = deg_to_rad(3.0)
			return Quaternion.from_euler(e).normalized()
	elif bone_idx == CharacterMeshBuilder.BONE_KNEE_L or bone_idx == CharacterMeshBuilder.BONE_KNEE_R:
		var e: Vector3 = q.get_euler()
		if e.x > deg_to_rad(-2.0):
			e.x = deg_to_rad(-2.0)
			return Quaternion.from_euler(e).normalized()
		# Knees are primary sagittal hinges: damp spurious sideways IMU roll/yaw twist
		e.y = clampf(e.y, deg_to_rad(-14.0), deg_to_rad(14.0))
		e.z = clampf(e.z, deg_to_rad(-10.0), deg_to_rad(10.0))
		return Quaternion.from_euler(e).normalized()
	return q


func _eval_time_warp(knots: Array[Vector2], dst_t: float) -> float:
	if knots.is_empty():
		return dst_t
	if dst_t <= knots[0].x:
		return knots[0].y
	var n: int = knots.size()
	if dst_t >= knots[n - 1].x:
		return knots[n - 1].y
	for i: int in range(n - 1):
		if dst_t >= knots[i].x and dst_t <= knots[i + 1].x:
			var span: float = maxf(knots[i + 1].x - knots[i].x, 0.0001)
			var u: float = clampf((dst_t - knots[i].x) / span, 0.0, 1.0)
			return lerpf(knots[i].y, knots[i + 1].y, u)
	return knots[n - 1].y


func _print_clip_diagnostics(clip: MocapClipData, out_path: String) -> void:
	var min_el: float = 999.0
	var max_el: float = -999.0
	var min_kn: float = 999.0
	var max_kn: float = -999.0
	var min_hy: float = 999.0
	var max_hy: float = -999.0
	var peak_hy_t: float = 0.0
	for f: int in range(clip.frame_count):
		var hy: float = clip.hips_offsets[f].y
		if hy > max_hy:
			max_hy = hy
			peak_hy_t = clip.duration_sec * float(f) / float(maxi(1, clip.frame_count - 1))
		min_hy = minf(min_hy, hy)
		var base_i: int = f * BodyTypeData.JOINT_COUNT
		for b: int in [CharacterMeshBuilder.BONE_ELBOW_L, CharacterMeshBuilder.BONE_ELBOW_R]:
			var v: Vector4 = clip.joint_quats[base_i + b]
			var ex: float = rad_to_deg(Quaternion(v.x, v.y, v.z, v.w).get_euler().x)
			min_el = minf(min_el, ex)
			max_el = maxf(max_el, ex)
		for b: int in [CharacterMeshBuilder.BONE_KNEE_L, CharacterMeshBuilder.BONE_KNEE_R]:
			var v: Vector4 = clip.joint_quats[base_i + b]
			var kx: float = rad_to_deg(Quaternion(v.x, v.y, v.z, v.w).get_euler().x)
			min_kn = minf(min_kn, kx)
			max_kn = maxf(max_kn, kx)

	print("  [BAKED] %-14s <- %-27s [%.2f..%.2fs]%s | dur=%.2fs (%2dF) | hipsY=[%+.2f..%+.2f@%.2fs] | elbowX=[%+5.1f..%+5.1f] | kneeX=[%+5.1f..%+5.1f] -> %s" % [
		String(clip.clip_id),
		clip.source_fbx_name,
		clip.source_window_sec.x,
		clip.source_window_sec.y,
		" MIR" if clip.mirrored else "    ",
		clip.duration_sec,
		clip.frame_count,
		min_hy,
		max_hy,
		peak_hy_t,
		min_el,
		max_el,
		min_kn,
		max_kn,
		out_path,
	])


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c: Node in node.get_children():
		var found: Skeleton3D = _find_skeleton(c)
		if found != null:
			return found
	return null


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c: Node in node.get_children():
		var found: AnimationPlayer = _find_anim_player(c)
		if found != null:
			return found
	return null
