extends SceneTree
## Headless Rokoko Default FBX + CMU BVH -> Open Lane 17-Joint MocapClipData (.tres) Retarget Baker.
## Run via: godot --headless --script res://tools/bake_mocap_library.gd
##
## Retargeting pipeline (Godot 4 axis-invariant character-space retargeting):
## 1. Loads Rokoko Default 60 FPS .fbx (via FBXDocument + FBXState) OR CMU 120 FPS .bvh
##    from gitignored raw_mocap/ directories.
## 2. Computes source global pose vs source rest pose in character space:
##    - Rokoko FBX: delta_src = pose * rest^-1, aligned via target T-pose-to-I-pose basis.
##    - CMU BVH: per-subject rest limb alignment computed directly from child bone OFFSET vectors
##      (eliminating CMU's ~20 deg A-pose leg splay and 90 deg T-pose arm spread automatically).
## 3. Normalizes capture heading yaw to Open Lane -Z forward and applies optional athletic posture
##    polishing (upright eyes-up dribble posture, coiled defensive stance arms, gooseneck shot flick).
## 4. Converts to target parent-relative local unit quaternions with strict hemisphere continuity.
## 5. Strips horizontal XZ root drift while preserving hip sway, pelvic tilt, and height-scaled Y.
## 6. Bakes per-frame foot-plant weights & airborne takeoff/landing timestamps for physics/IK runtime.

const SAMPLE_RATE_HZ: float = 30.0
const TARGET_HIPS_HEIGHT_M: float = 1.00 # BodyTypeData AVG 1.90m hip_y = 0.525 * 1.90 = 0.9975m
const OUTPUT_DIR_RES: String = "res://resources/animations/mocap"
const ROKOKO_REL_DIR: String = "raw_mocap/extracted/Mocap_Pack_09_Basketball/mocap/Rokoko_Default"
const CMU_REL_DIR: String = "raw_mocap/cmu"

const FORMAT_ROKOKO_FBX: int = 0
const FORMAT_CMU_BVH: int = 1

# Exact 17-joint Rokoko source bone mapping matching BodyTypeData.JOINT_NAMES order
const ROKOKO_BONE_NAMES: PackedStringArray = [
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

# Exact 17-joint CMU BVH source bone mapping matching BodyTypeData.JOINT_NAMES order
const CMU_BONE_NAMES: PackedStringArray = [
	"Hips",         # 0: hips
	"Spine",        # 1: spine
	"Spine1",       # 2: chest
	"Neck1",        # 3: neck
	"Head",         # 4: head
	"LeftArm",      # 5: shoulder_l
	"LeftForeArm",  # 6: elbow_l
	"LeftHand",     # 7: wrist_l
	"RightArm",     # 8: shoulder_r
	"RightForeArm", # 9: elbow_r
	"RightHand",    # 10: wrist_r
	"LeftUpLeg",    # 11: hip_l
	"LeftLeg",      # 12: knee_l
	"LeftFoot",     # 13: ankle_l
	"RightUpLeg",   # 14: hip_r
	"RightLeg",     # 15: knee_r
	"RightFoot",    # 16: ankle_r
]

# Child joint used to measure CMU BVH rest-pose limb vector (eliminates A-pose leg splay & T-pose arms)
const CMU_CHILD_AIM_NAMES: PackedStringArray = [
	"",             # 0: hips
	"",             # 1: spine
	"",             # 2: chest
	"",             # 3: neck
	"",             # 4: head
	"LeftForeArm",  # 5: shoulder_l
	"LeftHand",     # 6: elbow_l
	"LeftHandIndex1", # 7: wrist_l
	"RightForeArm", # 8: shoulder_r
	"RightHand",    # 9: elbow_r
	"RightHandIndex1", # 10: wrist_r
	"LeftLeg",      # 11: hip_l
	"LeftFoot",     # 12: knee_l
	"",             # 13: ankle_l
	"RightLeg",     # 14: hip_r
	"RightFoot",    # 15: knee_r
	"",             # 16: ankle_r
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
	var source_format: int = FORMAT_ROKOKO_FBX
	var source_file: String = ""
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
	var detrend_yaw: bool = false
	var max_xz_sway_m: float = 0.16
	var vertical_bob_gain: float = 1.0
	var apply_shot_wrist_snap: bool = false
	# Phase 2E athletic posture & silhouette polish offsets (applied pre-mirror)
	var spine_upright_deg: float = 0.0 # +X pitch lifts hunched torso upright
	var head_lift_deg: float = 0.0     # +X pitch lifts eyes up toward court/camera
	var arm_adduct_deg: float = 0.0    # Pulls wide scarecrow T-pose arms inward toward ribs
	var elbow_coil_deg: float = 0.0    # Adds athletic +X forearm bend (clamped to anatomical limits)


class BvhJoint extends RefCounted:
	var name: String = ""
	var parent: int = -1
	var offset: Vector3 = Vector3.ZERO
	var channels: PackedStringArray = PackedStringArray()
	var ch_start: int = 0


class BvhData extends RefCounted:
	var joints: Array[BvhJoint] = []
	var frames: Array[PackedFloat32Array] = []
	var frame_time: float = 1.0 / 120.0
	var duration_sec: float = 0.0


var _bvh_cache: Dictionary = {}


func _init() -> void:
	call_deferred("_run_baker")


func _run_baker() -> void:
	print("=== OPEN LANE: HEADLESS MOCAP RETARGET & BAKER (17-JOINT | ROKOKO FBX + CMU BVH) ===")
	var project_root: String = ProjectSettings.globalize_path("res://")
	var rokoko_dir: String = project_root.path_join(ROKOKO_REL_DIR)
	var cmu_dir: String = project_root.path_join(CMU_REL_DIR)
	var out_abs_dir: String = ProjectSettings.globalize_path(OUTPUT_DIR_RES)

	if not DirAccess.dir_exists_absolute(rokoko_dir):
		push_error("Rokoko source directory not found: %s" % rokoko_dir)
		quit(1)
		return
	if not DirAccess.dir_exists_absolute(cmu_dir):
		push_error("CMU BVH source directory not found: %s" % cmu_dir)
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
		var clip: MocapClipData = (
			_bake_rokoko_fbx_job(rokoko_dir, job)
			if job.source_format == FORMAT_ROKOKO_FBX
			else _bake_cmu_bvh_job(cmu_dir, job)
		)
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

	print("=== BAKER SUMMARY: %d / %d baked, %d failed ===" % [ok_count, jobs.size(), fail_count])
	if fail_count > 0:
		quit(1)
	else:
		print("MOCAP LIBRARY BAKE: PASS")
		quit(0)


func _make_job(
	clip_id: StringName,
	source_format: int,
	source_file: String,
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
	apply_shot_wrist_snap: bool = false,
	spine_upright_deg: float = 0.0,
	head_lift_deg: float = 0.0,
	arm_adduct_deg: float = 0.0,
	elbow_coil_deg: float = 0.0
) -> BakeJob:
	var j: BakeJob = BakeJob.new()
	j.clip_id = clip_id
	j.source_format = source_format
	j.source_file = source_file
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
	j.spine_upright_deg = spine_upright_deg
	j.head_lift_deg = head_lift_deg
	j.arm_adduct_deg = arm_adduct_deg
	j.elbow_coil_deg = elbow_coil_deg
	return j


func _build_bake_jobs() -> Array[BakeJob]:
	var jobs: Array[BakeJob] = []

	# =========================================================================
	# A. PACK 09 BASKETBALL (ROKOKO DEFAULT 60 FPS FBX) — 13 FIXED/POLISHED CLIPS
	# All live gameplay clips run at snappy 1.12x-1.15x pace; jump shots locked strictly @ 0.550s!
	# =========================================================================

	# 1. idle: Coiled athletic basketball ready stance from 12_Defensive_Stance.fbx [1.35..3.90]
	# Fixed Phase 2E: adduct hyper-wide scarecrow arms (+28 deg) & coil elbows (+26 deg) into balanced guard frame!
	jobs.append(_make_job(
		&"idle", FORMAT_ROKOKO_FBX, "12_Defensive_Stance.fbx",
		[Vector2(0.00, 1.35), Vector2(1.12, 2.60), Vector2(2.26, 3.90)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45,
		false, 0.10, 1.0, false, 10.0, 14.0, 28.0, 26.0
	))

	# 2. dribble_r: Upright head-up right-hand dribble from 03_Dribble_02.fbx [5.10..5.90] (mirrored L->R)
	# Snappy 0.58s cycle (~1.14x); push-down trough strictly at t=0.29s (phase 0.50) + eyes-up court scan posture!
	jobs.append(_make_job(
		&"dribble_r", FORMAT_ROKOKO_FBX, "03_Dribble_02.fbx",
		[
			Vector2(0.00, 5.10),
			Vector2(0.14, 5.24),
			Vector2(0.29, 5.38),
			Vector2(0.44, 5.65),
			Vector2(0.58, 5.90),
		],
		true, true, BallRig.MODE_DRIBBLE_R, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.36,
		false, 0.03, 2.45, false, 12.0, 32.0, 6.0, 0.0
	))

	# 3. dribble_l: Exact mirrored left-hand upright dribble from 03_Dribble_02.fbx [5.10..5.90]
	jobs.append(_make_job(
		&"dribble_l", FORMAT_ROKOKO_FBX, "03_Dribble_02.fbx",
		[
			Vector2(0.00, 5.10),
			Vector2(0.14, 5.24),
			Vector2(0.29, 5.38),
			Vector2(0.44, 5.65),
			Vector2(0.58, 5.90),
		],
		true, false, BallRig.MODE_DRIBBLE_L, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.36,
		false, 0.03, 2.45, false, 12.0, 32.0, 6.0, 0.0
	))

	# 4. crossover: Crisp low right->left->right crossover from 06_Dribble_05.fbx [11.20..12.30] (~1.13x = 0.80s)
	jobs.append(_make_job(
		&"crossover", FORMAT_ROKOKO_FBX, "06_Dribble_05.fbx",
		[
			Vector2(0.00, 11.20),
			Vector2(0.19, 11.45),
			Vector2(0.37, 11.70),
			Vector2(0.59, 11.95),
			Vector2(0.80, 12.30),
		],
		true, false, BallRig.MODE_CROSSOVER, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.28,
		false, 0.16, 1.0, false, 12.0, 24.0, 0.0, 0.0
	))

	# 5. pass: Two-hand chest pass with athletic step-in from 08_Chest_Pass_01.fbx [5.22..6.20] (~1.12x = 0.70s)
	jobs.append(_make_job(
		&"pass", FORMAT_ROKOKO_FBX, "08_Chest_Pass_01.fbx",
		[
			Vector2(0.00, 5.22),
			Vector2(0.28, 5.62),
			Vector2(0.45, 5.84),
			Vector2(0.70, 6.20),
		],
		true, false, BallRig.MODE_PASS, -1.0, false, -1.0, -1.0, 0.40, 0.0, 0.40,
		true, 0.14, 1.0, false, 4.0, 8.0, 0.0, 0.0
	))

	# 6. jump_shot: Textbook jump shot from 18_Mid_Range_Jump_Shot.fbx [5.45..6.95]
	# CRITICAL: Locked strictly to takeoff=0.25s, hand release & ballistic apex=0.550s, landing=0.85s!
	jobs.append(_make_job(
		&"jump_shot", FORMAT_ROKOKO_FBX, "18_Mid_Range_Jump_Shot.fbx",
		[
			Vector2(0.00, 5.45),
			Vector2(0.16, 5.85),
			Vector2(0.25, 6.06),
			Vector2(0.55, 6.39),
			Vector2(0.85, 6.72),
			Vector2(0.93, 6.80),
			Vector2(1.02, 6.95),
		],
		true, false, BallRig.MODE_SHOT, 0.55, true, 0.25, 0.85, 0.50, 0.0, 0.38,
		false, 0.10, 1.0, true
	))

	# 7. jump_shot_3pt: Deep 3-point jumper from 22_Three_Point_Shot.fbx [4.35..5.75] (strictly @ 0.550s!)
	jobs.append(_make_job(
		&"jump_shot_3pt", FORMAT_ROKOKO_FBX, "22_Three_Point_Shot.fbx",
		[
			Vector2(0.00, 4.35),
			Vector2(0.16, 4.68),
			Vector2(0.25, 4.86),
			Vector2(0.55, 5.15),
			Vector2(0.85, 5.46),
			Vector2(0.93, 5.56),
			Vector2(1.02, 5.75),
		],
		true, false, BallRig.MODE_SHOT, 0.55, true, 0.25, 0.85, 0.50, 0.0, 0.38,
		false, 0.10, 1.0, true
	))

	# 8. layup: Driving finger-roll layup from 16_Layup.fbx [4.62..5.72] (mirrored R finish, ~1.12x = 0.96s)
	jobs.append(_make_job(
		&"layup", FORMAT_ROKOKO_FBX, "16_Layup.fbx",
		[
			Vector2(0.00, 4.62),
			Vector2(0.21, 4.88),
			Vector2(0.50, 5.25),
			Vector2(0.79, 5.54),
			Vector2(0.96, 5.72),
		],
		true, true, BallRig.MODE_LAYUP, 0.50, true, 0.21, 0.79, 0.50, 0.0, 0.40, true, 0.14
	))

	# 9. dunk: Explosive slam dunk from 19_Slam_Dunk_01.fbx [2.04..3.15] (~1.12x = 1.06s)
	jobs.append(_make_job(
		&"dunk", FORMAT_ROKOKO_FBX, "19_Slam_Dunk_01.fbx",
		[
			Vector2(0.00, 2.04),
			Vector2(0.12, 2.15),
			Vector2(0.22, 2.28),
			Vector2(0.53, 2.60),
			Vector2(0.84, 2.94),
			Vector2(0.93, 3.01),
			Vector2(1.06, 3.15),
		],
		true, false, BallRig.MODE_DUNK, 0.53, true, 0.22, 0.84, 0.50, 0.0, 0.36, true, 0.14
	))

	# 10. block: High rim-protector swat from 15_Shot_Block_02.fbx [0.92..2.06] (~1.12x = 0.96s)
	jobs.append(_make_job(
		&"block", FORMAT_ROKOKO_FBX, "15_Shot_Block_02.fbx",
		[
			Vector2(0.00, 0.92),
			Vector2(0.12, 1.04),
			Vector2(0.20, 1.12),
			Vector2(0.47, 1.44),
			Vector2(0.74, 1.77),
			Vector2(0.83, 1.90),
			Vector2(0.96, 2.06),
		],
		true, false, BallRig.MODE_NONE, 0.47, true, 0.20, 0.74, 0.50, 0.0, 0.36, true, 0.12
	))

	# 11. celebrate: Arms-raised victory hops from 23_Game_Winning_Shot.fbx [8.85..11.15] (~1.12x = 1.96s)
	jobs.append(_make_job(
		&"celebrate", FORMAT_ROKOKO_FBX, "23_Game_Winning_Shot.fbx",
		[Vector2(0.00, 8.85), Vector2(0.98, 10.00), Vector2(1.96, 11.15)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.30, false, 0.12
	))

	# 12. def_slide_l: Coiled lateral defensive slide left from 12_Defensive_Stance.fbx [6.80..7.70] (~1.13x = 0.64s)
	# Fixed Phase 2E: adduct hyper-wide arms (+34 deg) & coil elbows (+32 deg) into authentic guard slide!
	jobs.append(_make_job(
		&"def_slide_l", FORMAT_ROKOKO_FBX, "12_Defensive_Stance.fbx",
		[Vector2(0.00, 6.80), Vector2(0.32, 7.25), Vector2(0.64, 7.70)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 2.60, 0.45,
		true, 0.14, 1.0, false, 8.0, 12.0, 34.0, 32.0
	))

	# 13. def_slide_r: Exact mirrored lateral defensive slide right
	jobs.append(_make_job(
		&"def_slide_r", FORMAT_ROKOKO_FBX, "12_Defensive_Stance.fbx",
		[Vector2(0.00, 6.80), Vector2(0.32, 7.25), Vector2(0.64, 7.70)],
		true, true, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 2.60, 0.45,
		true, 0.14, 1.0, false, 8.0, 12.0, 34.0, 32.0
	))

	# =========================================================================
	# B. MINED PACK 09 RESERVE CLIPS (ROKOKO DEFAULT 60 FPS FBX) — 6 NEW MOCAP CLIPS
	# =========================================================================

	# 14. step_back: Gather-retreat & elevation pull-up from 17_Mid_Range_Shot.fbx [4.90..6.80]
	jobs.append(_make_job(
		&"step_back", FORMAT_ROKOKO_FBX, "17_Mid_Range_Shot.fbx",
		[
			Vector2(0.00, 4.90),
			Vector2(0.18, 5.26),
			Vector2(0.30, 5.56),
			Vector2(0.56, 6.00),
			Vector2(0.82, 6.46),
			Vector2(0.98, 6.80),
		],
		true, false, BallRig.MODE_SHOT, 0.56, true, 0.30, 0.82, 0.50, 0.0, 0.38,
		false, 0.16, 1.0, true, 6.0, 6.0, 0.0, 0.0
	))

	# 15. steal: Quick forward lunge & dominant right-hand swipe from 14_Shot_Block_01.fbx [0.82..1.52] (mirrored L->R)
	jobs.append(_make_job(
		&"steal", FORMAT_ROKOKO_FBX, "14_Shot_Block_01.fbx",
		[
			Vector2(0.00, 0.82),
			Vector2(0.28, 1.18),
			Vector2(0.46, 1.36),
			Vector2(0.64, 1.52),
		],
		true, true, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45,
		true, 0.16, 1.0, false, 8.0, 12.0, 0.0, 0.0
	))

	# 16. builder_idle: Relaxed upright standing/holding-ball driveway breather from 21_Free_Throw.fbx [0.45..4.55]
	# Warped to 7.20s so relaxed standing hold, slow bounces, and upright reset align 1:1 with BallRig.MODE_BUILDER_IDLE
	# without entering the upward rim-gaze phase (>4.8s)!
	jobs.append(_make_job(
		&"builder_idle", FORMAT_ROKOKO_FBX, "21_Free_Throw.fbx",
		[
			Vector2(0.00, 0.45),
			Vector2(1.45, 2.00),
			Vector2(2.80, 3.05),
			Vector2(4.44, 4.15),
			Vector2(5.80, 4.45),
			Vector2(7.20, 4.55),
		],
		true, false, BallRig.MODE_BUILDER_IDLE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.50,
		false, 0.07, 1.0, false, 12.0, 16.0, 10.0, 0.0
	))

	# 17. react_hair_nod: Confident head-up nod & posture check from 21_Free_Throw.fbx [1.10..2.05] (0.85s)
	jobs.append(_make_job(
		&"react_hair_nod", FORMAT_ROKOKO_FBX, "21_Free_Throw.fbx",
		[Vector2(0.00, 1.10), Vector2(0.42, 1.60), Vector2(0.85, 2.05)],
		false, false, BallRig.MODE_HIP_HOLD, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45,
		false, 0.06, 1.0, false, 12.0, 18.0, 8.0, 0.0
	))

	# 18. react_dribble_pop: Single energetic driveway pound dribble from 03_Dribble_02.fbx [5.10..5.90] (mirrored R)
	jobs.append(_make_job(
		&"react_dribble_pop", FORMAT_ROKOKO_FBX, "03_Dribble_02.fbx",
		[Vector2(0.00, 5.10), Vector2(0.32, 5.38), Vector2(0.78, 5.90)],
		false, true, BallRig.MODE_DRIBBLE_POP, -1.0, false, -1.0, -1.0, 0.41, 0.0, 0.40,
		false, 0.04, 1.50, false, 12.0, 26.0, 6.0, 0.0
	))

	# 19. react_kick_check: Quick weight shift & sneaker check from 21_Free_Throw.fbx [8.70..9.55] (0.95s)
	jobs.append(_make_job(
		&"react_kick_check", FORMAT_ROKOKO_FBX, "21_Free_Throw.fbx",
		[Vector2(0.00, 8.70), Vector2(0.48, 9.20), Vector2(0.95, 9.55)],
		false, false, BallRig.MODE_HIP_HOLD, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.35,
		false, 0.08, 1.0, false, 10.0, 6.0, 8.0, 0.0
	))

	# =========================================================================
	# C. OPEN-LICENSE CMU MOCAP (120 FPS BVH) — 7 LOCOMOTION & EMOTE CLIPS
	# =========================================================================

	# 20. jog: Athletic 3.24 m/s full stride loop from CMU 35_17.bvh [0.233..1.000s] (~1.13x = 0.68s)
	jobs.append(_make_job(
		&"jog", FORMAT_CMU_BVH, "35_17.bvh",
		[Vector2(0.00, 0.233), Vector2(0.34, 0.616), Vector2(0.68, 1.000)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 3.20, 0.32,
		false, 0.08, 1.0, false, 4.0, 10.0, 0.0, 0.0
	))

	# 21. sprint: Explosive high-knee athletic sprint loop from CMU 09_04.bvh [0.200..0.933s] (~1.35x = 0.54s)
	jobs.append(_make_job(
		&"sprint", FORMAT_CMU_BVH, "09_04.bvh",
		[Vector2(0.00, 0.200), Vector2(0.27, 0.566), Vector2(0.54, 0.933)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 5.80, 0.25,
		false, 0.08, 1.0, false, 0.0, 4.0, 0.0, 0.0
	))

	# 22. dejected: Slumped-shoulder disappointed reaction from CMU 141_27.bvh (Mope) [0.70..2.70s]
	jobs.append(_make_job(
		&"dejected", FORMAT_CMU_BVH, "141_27.bvh",
		[Vector2(0.00, 0.70), Vector2(1.05, 1.70), Vector2(2.10, 2.70)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.15,
		true, 0.12, 1.0, false, -6.0, -6.0, 4.0, 0.0
	))

	# 23. cutscene_gesture: Expressive conversational storytelling from CMU 138_11.bvh (Story) [0.40..2.40s]
	jobs.append(_make_job(
		&"cutscene_gesture", FORMAT_CMU_BVH, "138_11.bvh",
		[Vector2(0.00, 0.40), Vector2(0.92, 1.40), Vector2(1.85, 2.40)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.50,
		true, 0.10, 1.0, false, 4.0, 18.0, 0.0, 0.0
	))

	# 24. gesture_nod: Natural conversational head nod & weight shift from CMU 141_20.bvh [1.05..2.55s]
	jobs.append(_make_job(
		&"gesture_nod", FORMAT_CMU_BVH, "141_20.bvh",
		[Vector2(0.00, 1.05), Vector2(0.60, 1.85), Vector2(1.20, 2.55)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45,
		true, 0.08, 1.0, false, 4.0, 18.0, 4.0, 0.0
	))

	# 25. gesture_shrug: Textbook two-hand shoulder shrug from CMU 141_21.bvh (Shrug) [0.35..1.45s]
	jobs.append(_make_job(
		&"gesture_shrug", FORMAT_CMU_BVH, "141_21.bvh",
		[Vector2(0.00, 0.35), Vector2(0.55, 0.90), Vector2(1.10, 1.45)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45,
		true, 0.08, 1.0, false, 4.0, 20.0, 0.0, 0.0
	))

	# 26. gesture_point: Expressive forward reach / call-out gesture from CMU 141_23.bvh [0.30..1.35s]
	jobs.append(_make_job(
		&"gesture_point", FORMAT_CMU_BVH, "141_23.bvh",
		[Vector2(0.00, 0.30), Vector2(0.55, 0.85), Vector2(1.10, 1.35)],
		true, false, BallRig.MODE_NONE, -1.0, false, -1.0, -1.0, 0.50, 0.0, 0.45,
		true, 0.10, 1.0, false, 4.0, 24.0, 0.0, 0.0
	))

	return jobs


func _bake_rokoko_fbx_job(rokoko_dir: String, job: BakeJob) -> MocapClipData:
	var full_path: String = rokoko_dir.path_join(job.source_file)
	if not FileAccess.file_exists(full_path):
		push_error("FBX file missing: %s" % full_path)
		return null

	var fbx_doc: FBXDocument = FBXDocument.new()
	var fbx_state: FBXState = FBXState.new()
	var err: Error = fbx_doc.append_from_file(full_path, fbx_state)
	if err != OK:
		push_error("FBXDocument.append_from_file failed for %s (err=%d)" % [job.source_file, err])
		return null

	var scene_root: Node = fbx_doc.generate_scene(fbx_state)
	if scene_root == null:
		push_error("FBXDocument.generate_scene returned null for %s" % job.source_file)
		return null

	var skel: Skeleton3D = _find_skeleton(scene_root)
	var ap: AnimationPlayer = _find_anim_player(scene_root)
	if skel == null or ap == null or ap.get_animation_list().is_empty():
		push_error("Missing Skeleton3D or AnimationPlayer in %s" % job.source_file)
		scene_root.free()
		return null

	var anim_name: String = ap.get_animation_list()[0]
	var anim: Animation = ap.get_animation(anim_name)
	var src_dur: float = anim.length

	var src_indices: PackedInt32Array = PackedInt32Array()
	var src_rest_invs: Array[Basis] = []
	src_indices.resize(BodyTypeData.JOINT_COUNT)
	src_rest_invs.resize(BodyTypeData.JOINT_COUNT)
	for j: int in range(BodyTypeData.JOINT_COUNT):
		var b_idx: int = skel.find_bone(ROKOKO_BONE_NAMES[j])
		if b_idx < 0:
			push_error("Missing required source bone '%s' in %s" % [ROKOKO_BONE_NAMES[j], job.source_file])
			scene_root.free()
			return null
		src_indices[j] = b_idx
		src_rest_invs[j] = skel.get_bone_global_rest(b_idx).basis.orthonormalized().inverse()

	var src_hips_idx: int = src_indices[CharacterMeshBuilder.BONE_HIPS]
	var src_lfoot_idx: int = src_indices[CharacterMeshBuilder.BONE_ANKLE_L]
	var src_rfoot_idx: int = src_indices[CharacterMeshBuilder.BONE_ANKLE_R]
	var src_hips_rest_y: float = maxf(0.1, skel.get_bone_global_rest(src_hips_idx).origin.y)
	var height_scale: float = TARGET_HIPS_HEIGHT_M / src_hips_rest_y

	var t_target: Array[Basis] = _build_target_tpose_bases()
	var dst_dur: float = job.knots[job.knots.size() - 1].x
	var frame_count: int = maxi(2, int(roundf(dst_dur * SAMPLE_RATE_HZ)) + 1)

	root.add_child(scene_root)
	ap.assigned_animation = anim_name

	# Sample raw character-space deltas, hips positions, and foot elevations
	var raw_yaws: PackedFloat32Array = PackedFloat32Array()
	var raw_hips_pos: PackedVector3Array = PackedVector3Array()
	var raw_lfoot_y: PackedFloat32Array = PackedFloat32Array()
	var raw_rfoot_y: PackedFloat32Array = PackedFloat32Array()
	var raw_deltas: Array[Basis] = [] # frame_count * JOINT_COUNT (in Rokoko world +Z space)
	raw_yaws.resize(frame_count)
	raw_hips_pos.resize(frame_count)
	raw_lfoot_y.resize(frame_count)
	raw_rfoot_y.resize(frame_count)
	raw_deltas.resize(frame_count * BodyTypeData.JOINT_COUNT)

	for f: int in range(frame_count):
		var dst_t: float = dst_dur * float(f) / float(frame_count - 1)
		var src_t: float = clampf(_eval_time_warp(job.knots, dst_t), 0.0, src_dur)
		ap.seek(src_t, true)
		skel.force_update_all_bone_transforms()

		var hp_xf: Transform3D = skel.get_bone_global_pose(src_hips_idx)
		raw_hips_pos[f] = hp_xf.origin
		var delta_h: Basis = hp_xf.basis.orthonormalized() * src_rest_invs[CharacterMeshBuilder.BONE_HIPS]
		var fwd: Vector3 = delta_h * Vector3(0.0, 0.0, 1.0)
		raw_yaws[f] = atan2(fwd.x, fwd.z)

		raw_lfoot_y[f] = skel.get_bone_global_pose(src_lfoot_idx).origin.y
		raw_rfoot_y[f] = skel.get_bone_global_pose(src_rfoot_idx).origin.y

		var base_f: int = f * BodyTypeData.JOINT_COUNT
		for j: int in range(BodyTypeData.JOINT_COUNT):
			var pose_b: Basis = skel.get_bone_global_pose(src_indices[j]).basis.orthonormalized()
			raw_deltas[base_f + j] = (pose_b * src_rest_invs[j]).orthonormalized()

	root.remove_child(scene_root)
	scene_root.free()

	return _finalize_retargeted_clip(
		job, dst_dur, frame_count, src_hips_rest_y, height_scale,
		raw_yaws, raw_hips_pos, raw_lfoot_y, raw_rfoot_y, raw_deltas, t_target, 0.095, 0.155
	)


func _bake_cmu_bvh_job(cmu_dir: String, job: BakeJob) -> MocapClipData:
	var full_path: String = cmu_dir.path_join(job.source_file)
	if not FileAccess.file_exists(full_path):
		push_error("BVH file missing: %s" % full_path)
		return null

	var bvh: BvhData = _load_bvh_cached(full_path)
	if bvh == null or bvh.frames.size() < 2:
		push_error("Failed to parse BVH: %s" % full_path)
		return null

	var src_indices: PackedInt32Array = PackedInt32Array()
	src_indices.resize(BodyTypeData.JOINT_COUNT)
	for j: int in range(BodyTypeData.JOINT_COUNT):
		var b_idx: int = _find_bvh_joint(bvh, CMU_BONE_NAMES[j])
		if b_idx < 0:
			push_error("Missing required CMU BVH bone '%s' in %s" % [CMU_BONE_NAMES[j], job.source_file])
			return null
		src_indices[j] = b_idx

	# Compute CMU rest-pose heights & per-bone XY-plane rest-vector alignment (removes A-pose leg splay & T-pose arms!)
	var rest_pos: PackedVector3Array = PackedVector3Array()
	rest_pos.resize(bvh.joints.size())
	var min_rest_y: float = 999999.0
	for i: int in range(bvh.joints.size()):
		var p: int = bvh.joints[i].parent
		rest_pos[i] = bvh.joints[i].offset if p < 0 else (rest_pos[p] + bvh.joints[i].offset)
		min_rest_y = minf(min_rest_y, rest_pos[i].y)

	var src_hips_idx: int = src_indices[CharacterMeshBuilder.BONE_HIPS]
	var src_lfoot_idx: int = src_indices[CharacterMeshBuilder.BONE_ANKLE_L]
	var src_rfoot_idx: int = src_indices[CharacterMeshBuilder.BONE_ANKLE_R]
	var rest_ankle_y: float = 0.5 * (rest_pos[src_lfoot_idx].y + rest_pos[src_rfoot_idx].y)
	var rest_hip_h: float = maxf(0.1, rest_pos[src_hips_idx].y - rest_ankle_y)
	var height_scale: float = (TARGET_HIPS_HEIGHT_M - 0.085) / rest_hip_h

	# Compute exact r_bvh_rest[j] mapping canonical straight-down (0, -1, 0) -> actual BVH rest bone direction
	# so standing straight with vertical legs yields exact Basis.IDENTITY in Open Lane!
	var r_bvh_rest: Array[Basis] = []
	r_bvh_rest.resize(BodyTypeData.JOINT_COUNT)
	for j: int in range(BodyTypeData.JOINT_COUNT):
		r_bvh_rest[j] = Basis.IDENTITY
		var child_name: String = CMU_CHILD_AIM_NAMES[j]
		if not child_name.is_empty():
			var c_idx: int = _find_bvh_joint(bvh, child_name)
			if c_idx >= 0:
				var aim_v: Vector3 = rest_pos[c_idx] - rest_pos[src_indices[j]]
				if aim_v.length_squared() > 0.0001:
					# Pure Z rotation in character frontal XY plane aligns (0, -1, 0) to (aim_v.x, aim_v.y, 0)
					# while leaving character forward (+Z) completely undisturbed!
					var roll_z: float = atan2(aim_v.x, -aim_v.y)
					r_bvh_rest[j] = Basis(Vector3.BACK, roll_z)
	# Ensure hands inherit their parent forearm T-pose roll cleanly if finger offset is tiny
	if r_bvh_rest[CharacterMeshBuilder.BONE_WRIST_L] == Basis.IDENTITY:
		r_bvh_rest[CharacterMeshBuilder.BONE_WRIST_L] = r_bvh_rest[CharacterMeshBuilder.BONE_ELBOW_L]
	if r_bvh_rest[CharacterMeshBuilder.BONE_WRIST_R] == Basis.IDENTITY:
		r_bvh_rest[CharacterMeshBuilder.BONE_WRIST_R] = r_bvh_rest[CharacterMeshBuilder.BONE_ELBOW_R]

	var dst_dur: float = job.knots[job.knots.size() - 1].x
	var frame_count: int = maxi(2, int(roundf(dst_dur * SAMPLE_RATE_HZ)) + 1)

	var raw_yaws: PackedFloat32Array = PackedFloat32Array()
	var raw_hips_pos: PackedVector3Array = PackedVector3Array()
	var raw_lfoot_y: PackedFloat32Array = PackedFloat32Array()
	var raw_rfoot_y: PackedFloat32Array = PackedFloat32Array()
	var raw_deltas: Array[Basis] = []
	raw_yaws.resize(frame_count)
	raw_hips_pos.resize(frame_count)
	raw_lfoot_y.resize(frame_count)
	raw_rfoot_y.resize(frame_count)
	raw_deltas.resize(frame_count * BodyTypeData.JOINT_COUNT)

	var min_sampled_foot_y: float = 999999.0
	for f: int in range(frame_count):
		var dst_t: float = dst_dur * float(f) / float(frame_count - 1)
		var src_t: float = clampf(_eval_time_warp(job.knots, dst_t), bvh.frame_time, bvh.duration_sec)
		var ev: Dictionary = _sample_bvh_pose(bvh, src_t)
		var g_pos: PackedVector3Array = ev["pos"]
		var g_rot: Array[Basis] = ev["rot"]

		raw_hips_pos[f] = g_pos[src_hips_idx]
		var fwd: Vector3 = g_rot[src_hips_idx] * Vector3(0.0, 0.0, 1.0)
		raw_yaws[f] = atan2(fwd.x, fwd.z)

		var lfy: float = g_pos[src_lfoot_idx].y
		var rfy: float = g_pos[src_rfoot_idx].y
		raw_lfoot_y[f] = lfy
		raw_rfoot_y[f] = rfy
		min_sampled_foot_y = minf(min_sampled_foot_y, minf(lfy, rfy))

		var base_f: int = f * BodyTypeData.JOINT_COUNT
		for j: int in range(BodyTypeData.JOINT_COUNT):
			# Multiply BVH global rotation by r_bvh_rest[j] so canonical upright I-pose = Basis.IDENTITY!
			raw_deltas[base_f + j] = (g_rot[src_indices[j]] * r_bvh_rest[j]).orthonormalized()

	# Normalize BVH foot Y & hip baseline into meters relative to lowest foot elevation
	var foot_floor_ref: float = min_sampled_foot_y
	var src_hips_baseline_y: float = foot_floor_ref + rest_hip_h
	for f: int in range(frame_count):
		raw_lfoot_y[f] = (raw_lfoot_y[f] - foot_floor_ref) * height_scale
		raw_rfoot_y[f] = (raw_rfoot_y[f] - foot_floor_ref) * height_scale

	# For BVH, r_bvh_rest already aligned all limbs to Open Lane I-pose, so t_target = Identity everywhere!
	var id_targets: Array[Basis] = []
	id_targets.resize(BodyTypeData.JOINT_COUNT)
	for j: int in range(BodyTypeData.JOINT_COUNT):
		id_targets[j] = Basis.IDENTITY

	return _finalize_retargeted_clip(
		job, dst_dur, frame_count, src_hips_baseline_y, height_scale,
		raw_yaws, raw_hips_pos, raw_lfoot_y, raw_rfoot_y, raw_deltas, id_targets, 0.055, 0.135
	)


func _finalize_retargeted_clip(
	job: BakeJob,
	dst_dur: float,
	frame_count: int,
	src_hips_rest_y: float,
	height_scale: float,
	raw_yaws: PackedFloat32Array,
	raw_hips_pos: PackedVector3Array,
	raw_lfoot_y: PackedFloat32Array,
	raw_rfoot_y: PackedFloat32Array,
	raw_deltas: Array[Basis],
	t_target: Array[Basis],
	plant_low_m: float,
	plant_high_m: float
) -> MocapClipData:
	var parents: PackedInt32Array = CharacterMeshBuilder.get_bone_parents()
	var r_rest_flip: Basis = Basis(Vector3.UP, PI) # Maps Open Lane -Z rest -> Rokoko/CMU +Z rest

	var sin_sum: float = 0.0
	var cos_sum: float = 0.0
	for f: int in range(frame_count):
		sin_sum += sin(raw_yaws[f])
		cos_sum += cos(raw_yaws[f])
	var mean_yaw: float = atan2(sin_sum, cos_sum)

	var unwrapped_yaws: PackedFloat32Array = PackedFloat32Array()
	unwrapped_yaws.resize(frame_count)
	unwrapped_yaws[0] = raw_yaws[0]
	for f: int in range(1, frame_count):
		unwrapped_yaws[f] = unwrapped_yaws[f - 1] + angle_difference(unwrapped_yaws[f - 1], raw_yaws[f])

	var align_yaws: PackedFloat32Array = PackedFloat32Array()
	align_yaws.resize(frame_count)
	if job.detrend_yaw:
		for f: int in range(frame_count):
			var u: float = float(f) / float(frame_count - 1)
			var lin_yaw: float = lerpf(unwrapped_yaws[0], unwrapped_yaws[frame_count - 1], u)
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
		var r_world_to_ol: Basis = Basis(Vector3.UP, PI - align_yaws[f])

		var raw_p: Vector3 = raw_hips_pos[f]
		var drift_xz: Vector3 = xz_start.lerp(xz_end, u)
		var sway_src: Vector3 = Vector3(raw_p.x - drift_xz.x, raw_p.y - src_hips_rest_y, raw_p.z - drift_xz.z)
		var sway_ol: Vector3 = r_world_to_ol * sway_src * height_scale
		sway_ol.x = clampf(sway_ol.x, -job.max_xz_sway_m, job.max_xz_sway_m)
		sway_ol.z = clampf(sway_ol.z, -job.max_xz_sway_m, job.max_xz_sway_m)
		baked_hips[f] = sway_ol

		var pl: float = 1.0 - _smoothstep(plant_low_m, plant_high_m, raw_lfoot_y[f])
		var pr: float = 1.0 - _smoothstep(plant_low_m, plant_high_m, raw_rfoot_y[f])
		if job.is_airborne and job.takeoff_time_sec >= 0.0 and job.landing_time_sec > job.takeoff_time_sec:
			var air_out: float = _smoothstep(job.takeoff_time_sec - 0.04, job.takeoff_time_sec + 0.02, dst_t)
			var air_in: float = _smoothstep(job.landing_time_sec - 0.02, job.landing_time_sec + 0.04, dst_t)
			var air_mask: float = air_out * (1.0 - air_in)
			pl *= (1.0 - air_mask)
			pr *= (1.0 - air_mask)
		plant_l[f] = clampf(pl, 0.0, 1.0)
		plant_r[f] = clampf(pr, 0.0, 1.0)

		var base_f: int = f * BodyTypeData.JOINT_COUNT
		for j: int in range(BodyTypeData.JOINT_COUNT):
			var delta_src: Basis = raw_deltas[base_f + j]
			var delta_ol: Basis = (r_world_to_ol * delta_src * r_rest_flip).orthonormalized()
			target_globals[j] = (delta_ol * t_target[j]).orthonormalized()

			var p_idx: int = parents[j]
			var local_b: Basis = (
				target_globals[j]
				if p_idx < 0
				else (target_globals[p_idx].inverse() * target_globals[j]).orthonormalized()
			)
			# Apply Phase 2E athletic posture & stance arm-tuck polishing cleanly in parent-relative local space
			local_b = _apply_posture_polish(j, local_b, job)
			var q_loc: Quaternion = local_b.get_rotation_quaternion().normalized()
			q_loc = _clamp_anatomical_hinge(j, q_loc)
			baked_quats[base_f + j] = q_loc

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
			boosted_y -= 0.045 * (job.vertical_bob_gain - 1.0)
		baked_hips[f] = Vector3(
			clampf(baked_hips[f].x - mean_x, -job.max_xz_sway_m, job.max_xz_sway_m),
			boosted_y,
			clampf(baked_hips[f].z - mean_z, -job.max_xz_sway_m, job.max_xz_sway_m)
		)

	# Authentic gooseneck wrist snap on jump shots
	if job.apply_shot_wrist_snap and job.apex_time_sec > 0.0:
		var rel_t: float = job.apex_time_sec
		for f: int in range(frame_count):
			var dst_t: float = dst_dur * float(f) / float(maxi(1, frame_count - 1))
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
				var q_blended: Quaternion = q_cur.slerp(q_target, w).normalized()
				baked_quats[base_f + j] = _clamp_anatomical_hinge(j, q_blended)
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
	clip.source_fbx_name = ("cmu/" + job.source_file) if job.source_format == FORMAT_CMU_BVH else job.source_file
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


func _apply_posture_polish(bone_idx: int, local_b: Basis, job: BakeJob) -> Basis:
	var out: Basis = local_b
	if absf(job.spine_upright_deg) > 0.01:
		if bone_idx == CharacterMeshBuilder.BONE_SPINE:
			out = (Basis(Vector3.RIGHT, deg_to_rad(job.spine_upright_deg * 0.45)) * out).orthonormalized()
		elif bone_idx == CharacterMeshBuilder.BONE_CHEST:
			out = (Basis(Vector3.RIGHT, deg_to_rad(job.spine_upright_deg * 0.55)) * out).orthonormalized()
	if absf(job.head_lift_deg) > 0.01:
		if bone_idx == CharacterMeshBuilder.BONE_NECK:
			out = (Basis(Vector3.RIGHT, deg_to_rad(job.head_lift_deg * 0.42)) * out).orthonormalized()
		elif bone_idx == CharacterMeshBuilder.BONE_HEAD:
			out = (Basis(Vector3.RIGHT, deg_to_rad(job.head_lift_deg * 0.58)) * out).orthonormalized()
	if absf(job.arm_adduct_deg) > 0.01:
		# Pull wide arms smoothly inward toward the torso in chest-relative space (+Z adducts left arm, -Z adducts right arm)
		if bone_idx == CharacterMeshBuilder.BONE_SHOULDER_L:
			out = (Basis(Vector3.BACK, deg_to_rad(job.arm_adduct_deg)) * out).orthonormalized()
		elif bone_idx == CharacterMeshBuilder.BONE_SHOULDER_R:
			out = (Basis(Vector3.BACK, deg_to_rad(-job.arm_adduct_deg)) * out).orthonormalized()
	if absf(job.elbow_coil_deg) > 0.01:
		if bone_idx == CharacterMeshBuilder.BONE_ELBOW_L or bone_idx == CharacterMeshBuilder.BONE_ELBOW_R:
			out = (out * Basis(Vector3.RIGHT, deg_to_rad(job.elbow_coil_deg))).orthonormalized()
	return out


func _load_bvh_cached(full_path: String) -> BvhData:
	if _bvh_cache.has(full_path):
		return _bvh_cache[full_path] as BvhData
	var txt: String = FileAccess.get_file_as_string(full_path)
	if txt.is_empty():
		return null
	var lines: PackedStringArray = txt.split("\n")
	var data: BvhData = BvhData.new()
	var stack: Array[int] = []
	var in_end_site: bool = false
	var ch_cursor: int = 0
	var idx: int = 0
	var n_lines: int = lines.size()
	while idx < n_lines:
		var ln: String = lines[idx].strip_edges()
		idx += 1
		if ln.is_empty():
			continue
		if ln == "MOTION":
			break
		if ln.begins_with("ROOT ") or ln.begins_with("JOINT "):
			var parts: PackedStringArray = ln.split(" ", false)
			var bj: BvhJoint = BvhJoint.new()
			bj.name = parts[1] if parts.size() >= 2 else "joint"
			bj.parent = stack[stack.size() - 1] if not stack.is_empty() else -1
			bj.ch_start = ch_cursor
			var jidx: int = data.joints.size()
			data.joints.append(bj)
			stack.append(jidx)
			in_end_site = false
		elif ln.begins_with("End Site"):
			in_end_site = true
			stack.append(-2)
		elif ln.begins_with("OFFSET "):
			var parts: PackedStringArray = ln.split(" ", false)
			if not in_end_site and parts.size() >= 4 and not stack.is_empty():
				var cur: int = stack[stack.size() - 1]
				if cur >= 0:
					data.joints[cur].offset = Vector3(float(parts[1]), float(parts[2]), float(parts[3]))
		elif ln.begins_with("CHANNELS "):
			var parts: PackedStringArray = ln.split(" ", false)
			var cnt: int = int(parts[1])
			var chs: PackedStringArray = PackedStringArray()
			for k: int in range(cnt):
				chs.append(parts[2 + k])
			var cur: int = stack[stack.size() - 1]
			if cur >= 0:
				data.joints[cur].channels = chs
				data.joints[cur].ch_start = ch_cursor
			ch_cursor += cnt
		elif ln == "}":
			if not stack.is_empty():
				var popped: int = stack.pop_back()
				if popped == -2:
					in_end_site = false

	while idx < n_lines:
		var ln: String = lines[idx].strip_edges()
		idx += 1
		if ln.is_empty() or ln.begins_with("Frames:"):
			continue
		if ln.begins_with("Frame Time:"):
			data.frame_time = maxf(0.0001, float(ln.substr(11).strip_edges()))
			continue
		var parts: PackedStringArray = ln.split(" ", false)
		if parts.size() < ch_cursor:
			continue
		var vals: PackedFloat32Array = PackedFloat32Array()
		vals.resize(ch_cursor)
		for k: int in range(ch_cursor):
			vals[k] = float(parts[k])
		data.frames.append(vals)

	data.duration_sec = float(maxi(0, data.frames.size() - 1)) * data.frame_time
	_bvh_cache[full_path] = data
	return data


func _find_bvh_joint(bvh: BvhData, jname: String) -> int:
	for i: int in range(bvh.joints.size()):
		if bvh.joints[i].name == jname:
			return i
	return -1


func _sample_bvh_pose(bvh: BvhData, t_sec: float) -> Dictionary:
	var f_float: float = clampf(t_sec / bvh.frame_time, 0.0, float(bvh.frames.size() - 1))
	var f0: int = clampi(int(floorf(f_float)), 0, bvh.frames.size() - 1)
	var f1: int = mini(f0 + 1, bvh.frames.size() - 1)
	var alpha: float = f_float - float(f0)

	var ev0: Dictionary = _eval_bvh_frame(bvh, bvh.frames[f0])
	if f0 == f1 or alpha <= 0.0001:
		return ev0
	var ev1: Dictionary = _eval_bvh_frame(bvh, bvh.frames[f1])

	var n: int = bvh.joints.size()
	var pos0: PackedVector3Array = ev0["pos"]
	var pos1: PackedVector3Array = ev1["pos"]
	var rot0: Array[Basis] = ev0["rot"]
	var rot1: Array[Basis] = ev1["rot"]

	var out_pos: PackedVector3Array = PackedVector3Array()
	var out_rot: Array[Basis] = []
	out_pos.resize(n)
	out_rot.resize(n)
	for i: int in range(n):
		out_pos[i] = pos0[i].lerp(pos1[i], alpha)
		var q0: Quaternion = rot0[i].get_rotation_quaternion().normalized()
		var q1: Quaternion = rot1[i].get_rotation_quaternion().normalized()
		if q0.dot(q1) < 0.0:
			q1 = -q1
		out_rot[i] = Basis(q0.slerp(q1, alpha).normalized())
	return {"pos": out_pos, "rot": out_rot}


func _eval_bvh_frame(bvh: BvhData, vals: PackedFloat32Array) -> Dictionary:
	var n: int = bvh.joints.size()
	var g_pos: PackedVector3Array = PackedVector3Array()
	var g_rot: Array[Basis] = []
	g_pos.resize(n)
	g_rot.resize(n)
	for i: int in range(n):
		var j: BvhJoint = bvh.joints[i]
		var lp: Vector3 = j.offset
		var lr: Basis = Basis.IDENTITY
		for k: int in range(j.channels.size()):
			var ch: String = j.channels[k]
			var v: float = vals[j.ch_start + k]
			if ch == "Xposition":
				lp.x += v
			elif ch == "Yposition":
				lp.y += v
			elif ch == "Zposition":
				lp.z += v
			elif ch == "Xrotation":
				lr = lr * Basis(Vector3.RIGHT, deg_to_rad(v))
			elif ch == "Yrotation":
				lr = lr * Basis(Vector3.UP, deg_to_rad(v))
			elif ch == "Zrotation":
				lr = lr * Basis(Vector3.BACK, deg_to_rad(v))
		if j.parent < 0:
			g_pos[i] = lp
			g_rot[i] = lr.orthonormalized()
		else:
			g_pos[i] = g_pos[j.parent] + g_rot[j.parent] * lp
			g_rot[i] = (g_rot[j.parent] * lr).orthonormalized()
	return {"pos": g_pos, "rot": g_rot}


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
	if bone_idx == CharacterMeshBuilder.BONE_ELBOW_L or bone_idx == CharacterMeshBuilder.BONE_ELBOW_R:
		var e: Vector3 = q.get_euler()
		var clamped_x: float = clampf(e.x, deg_to_rad(3.0), deg_to_rad(145.0))
		if absf(clamped_x - e.x) > 0.0001:
			e.x = clamped_x
			return Quaternion.from_euler(e).normalized()
	elif bone_idx == CharacterMeshBuilder.BONE_KNEE_L or bone_idx == CharacterMeshBuilder.BONE_KNEE_R:
		var e: Vector3 = q.get_euler()
		e.x = clampf(e.x, deg_to_rad(-140.0), deg_to_rad(-2.0))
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

	print("  [BAKED] %-18s <- %-27s [%.2f..%.2fs]%s | dur=%.2fs (%3dF) | hipsY=[%+.2f..%+.2f@%.2fs] | elX=[%+5.1f..%+5.1f] | knX=[%+5.1f..%+5.1f] -> %s" % [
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
