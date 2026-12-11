class_name ProceduralAnimator
extends Node
## Procedural + Hybrid Mocap athletic animation engine for PlayerRig (17 named Node3D joints).
## Phase 2C.6 Fluidity & Biomechanics Architecture:
## - Strictly locks all 16 joint & Skeleton3D bone scales to Vector3.ONE (zero rubber stretching!).
## - Responsive second-order spring-damper dynamics (SpringSolver f/zeta/r) + trimmed distal
##   kinematic lag (hips/legs lead -> spine -> shoulders -> elbows -> wrists) so fast swings keep
##   full punch and wrist snaps fire ON bounce push and exact 0.550s jump-shot apex release.
## - Smooth grounded-to-airborne foot-floor outsole clamping (eliminates sprint pogo-stick pops
##   while keeping grounded sneakers locked cleanly to Y = 0.0).
## - Layered incommensurate multi-frequency groove & breathing so idle and dribble cycles feel
##   alive and organic rather than rigid single-sine loops.

const DEFAULT_BLEND_SEC: float = 0.16
const MIN_SMOOTH_BLEND_SEC: float = 0.12
const MAX_SMOOTH_BLEND_SEC: float = 0.22
const MAX_DELTA_SEC: float = 0.05
const JUMP_SHOT_APEX_SEC: float = 0.55
const GRAVITY_MPS2: float = 9.81
const LANDING_ABSORB_DURATION_SEC: float = 0.16
const DEG_TO_RAD: float = PI / 180.0
const RAD_TO_DEG: float = 180.0 / PI
const MOCAP_DIR_RES: String = "res://resources/animations/mocap"

const MOCAP_CLIP_IDS: Array[StringName] = [
	&"idle",
	&"jog",
	&"sprint",
	&"dribble_r",
	&"dribble_l",
	&"crossover",
	&"step_back",
	&"jump_shot",
	&"jump_shot_3pt",
	&"layup",
	&"dunk",
	&"block",
	&"steal",
	&"pass",
	&"celebrate",
	&"dejected",
	&"cutscene_gesture",
	&"gesture_nod",
	&"gesture_shrug",
	&"gesture_point",
	&"def_slide_l",
	&"def_slide_r",
	&"builder_idle",
	&"react_hair_nod",
	&"react_dribble_pop",
	&"react_kick_check",
]

const LEG_BONE_INDICES: PackedInt32Array = [
	CharacterMeshBuilder.BONE_HIP_L,
	CharacterMeshBuilder.BONE_KNEE_L,
	CharacterMeshBuilder.BONE_ANKLE_L,
	CharacterMeshBuilder.BONE_HIP_R,
	CharacterMeshBuilder.BONE_KNEE_R,
	CharacterMeshBuilder.BONE_ANKLE_R,
]

const LOCO_IDLE_THRESHOLD_MPS: float = 0.18
const LOCO_JOG_FULL_MPS: float = 1.90
const LOCO_JOG_REF_MPS: float = 3.20
const LOCO_SPRINT_START_MPS: float = 3.60
const LOCO_SPRINT_FULL_MPS: float = 5.60
const LOCO_SPRINT_REF_MPS: float = 5.80
const LOCO_DEF_SLIDE_REF_MPS: float = 2.60
const LOCO_MAX_BANK_ROLL_DEG: float = 10.0
const LOCO_MAX_BANK_PITCH_DEG: float = 8.5

## Canonical 17-joint lower-body mask (1 = Lower-Body: hips + legs, 0 = Upper-Body: spine + chest + head + arms).
const LOWER_BODY_MASK: PackedByteArray = [
	1, # 0: hips
	0, # 1: spine
	0, # 2: chest
	0, # 3: neck
	0, # 4: head
	0, # 5: shoulder_l
	0, # 6: elbow_l
	0, # 7: wrist_l
	0, # 8: shoulder_r
	0, # 9: elbow_r
	0, # 10: wrist_r
	1, # 11: hip_l
	1, # 12: knee_l
	1, # 13: ankle_l
	1, # 14: hip_r
	1, # 15: knee_r
	1, # 16: ankle_r
]

## Trimmed distal kinematic chain phase lag (seconds) per joint:
## Ground-force initiators (hips + legs) fire first (0ms), propagating crisply up through
## spine (12ms), chest (20ms), neck/head (26-30ms), shoulders (28ms), elbows (36ms), and wrists (44ms).
const KINEMATIC_LAG_SEC: PackedFloat32Array = [
	0.000, # 0: hips
	0.012, # 1: spine
	0.020, # 2: chest
	0.026, # 3: neck
	0.030, # 4: head
	0.028, # 5: shoulder_l
	0.036, # 6: elbow_l
	0.044, # 7: wrist_l
	0.028, # 8: shoulder_r
	0.036, # 9: elbow_r
	0.044, # 10: wrist_r
	0.000, # 11: hip_l
	0.000, # 12: knee_l
	0.000, # 13: ankle_l
	0.000, # 14: hip_r
	0.000, # 15: knee_r
	0.000, # 16: ankle_r
]

const CANONICAL_CLIP_IDS: Array[StringName] = [
	&"idle",
	&"jog",
	&"sprint",
	&"dribble_l",
	&"dribble_r",
	&"crossover",
	&"step_back",
	&"jump_shot",
	&"layup",
	&"dunk",
	&"block",
	&"steal",
	&"pass",
	&"celebrate",
	&"dejected",
	&"cutscene_gesture",
]

const GESTURE_VARIANT_IDS: Array[StringName] = [
	&"gesture_nod",
	&"gesture_shrug",
	&"gesture_point",
]

const EXTENDED_CLIP_IDS: Array[StringName] = [
	&"def_slide_l",
	&"def_slide_r",
	&"builder_idle",
	&"react_hair_nod",
	&"react_dribble_pop",
	&"react_kick_check",
]

static var _clip_library: Dictionary[StringName, AnimClipData] = {}

var _rig: PlayerRig = null
var _ball_rig: BallRig = null
var _current_clip: AnimClipData = null
var _current_time_sec: float = 0.0
var _playing: bool = true
var _time_scale: float = 1.0
var _force_loop: bool = false
var _breath_time_sec: float = 0.0
var _springs_enabled: bool = true

# Head Gaze Stabilization (soft additive bias preserving authored scans/fakes)
var _gaze_enabled: bool = false
var _gaze_target_world: Vector3 = Vector3.ZERO

# Independent Upper-Body Layer (spine, neck, head, shoulder/elbow/wrist L/R)
var _upper_clip: AnimClipData = null
var _upper_time_sec: float = 0.0
var _upper_looping: bool = true
var _upper_weight_current: float = 0.0
var _upper_weight_target: float = 0.0
var _upper_fade_rate: float = 7.0
var _upper_blend_elapsed_sec: float = 1.0
var _upper_blend_duration_sec: float = DEFAULT_BLEND_SEC

# Velocity-Driven Locomotion Driver (Phase-3-Ready)
var _locomotion_active: bool = false
var _loco_vel_xz: Vector2 = Vector2.ZERO
var _loco_prev_vel_xz: Vector2 = Vector2.ZERO
var _loco_facing_xz: Vector2 = Vector2(0.0, -1.0)
var _loco_defensive: bool = false
var _loco_speed_mps: float = 0.0
var _loco_phase: float = 0.0
var _loco_stride_hz: float = 0.0
var _loco_active_clip_id: StringName = &"idle"
var _loco_bank_roll_deg: float = 0.0
var _loco_bank_pitch_deg: float = 0.0
var _loco_accel_smooth: Vector2 = Vector2.ZERO
var _loco_jog_blend: float = 0.0
var _loco_sprint_blend: float = 0.0
var _loco_slide_blend: float = 0.0
var _loco_slide_dir: int = 0 # -1 = left, +1 = right

# Second-order spring-damper channels (allocated ONCE in _ensure_buffers -> zero per-frame heap alloc!)
var _spring_hips_pos: SpringSolver = null
var _spring_hips_rot: SpringSolver = null
var _spring_spine_rot: SpringSolver = null
var _spring_chest_rot: SpringSolver = null
var _spring_sh_l: SpringSolver = null
var _spring_sh_r: SpringSolver = null
var _spring_el_l: SpringSolver = null
var _spring_el_r: SpringSolver = null
var _spring_wr_l: SpringSolver = null
var _spring_wr_r: SpringSolver = null
var _spring_gaze: SpringSolver = null

# Pre-allocated scratch & cross-fade snapshot buffers (zero per-frame heap allocations)
var _blend_elapsed_sec: float = 1.0
var _blend_duration_sec: float = DEFAULT_BLEND_SEC
var _prev_eulers: PackedVector3Array = PackedVector3Array()
var _prev_hips_offset: Vector3 = Vector3.ZERO
var _base_eulers: PackedVector3Array = PackedVector3Array()
var _loco_eulers_a: PackedVector3Array = PackedVector3Array()
var _loco_eulers_b: PackedVector3Array = PackedVector3Array()
var _upper_prev_eulers: PackedVector3Array = PackedVector3Array()
var _upper_eulers: PackedVector3Array = PackedVector3Array()
var _curr_eulers: PackedVector3Array = PackedVector3Array()
var _prev_quats: Array[Quaternion] = []
var _base_quats: Array[Quaternion] = []
var _loco_quats_a: Array[Quaternion] = []
var _loco_quats_b: Array[Quaternion] = []
var _upper_prev_quats: Array[Quaternion] = []
var _upper_quats: Array[Quaternion] = []
var _curr_rotations: Array[Quaternion] = []
var _scratch_plants_a: PackedFloat32Array = PackedFloat32Array()
var _scratch_plants_b: PackedFloat32Array = PackedFloat32Array()
var _scratch_plants_upper: PackedFloat32Array = PackedFloat32Array()
var _prev_foot_plants: PackedFloat32Array = PackedFloat32Array()
var _curr_foot_plants: PackedFloat32Array = PackedFloat32Array()
var _scratch_scales_a: PackedVector3Array = PackedVector3Array() # [hips_off, ONE, ONE, ONE]
var _scratch_scales_b: PackedVector3Array = PackedVector3Array()
var _scratch_scales_upper: PackedVector3Array = PackedVector3Array()
var _buffers_ready: bool = false


func _ready() -> void:
	_ensure_buffers()


func bind_rig(rig: PlayerRig, ball_rig: BallRig = null) -> void:
	_ensure_buffers()
	_rig = rig
	_ball_rig = ball_rig
	if _current_clip == null:
		play(&"idle", 0.0)


func set_ball_rig(ball_rig: BallRig) -> void:
	_ball_rig = ball_rig


func set_springs_enabled(enabled: bool) -> void:
	_springs_enabled = enabled


func is_springs_enabled() -> bool:
	return _springs_enabled


func set_playing(enabled: bool) -> void:
	_playing = enabled


func is_playing() -> bool:
	return _playing


func set_time_scale(scale_val: float) -> void:
	_time_scale = clampf(scale_val, 0.05, 2.0)


func get_time_scale() -> float:
	return _time_scale


func step_scrub_frames(frame_delta: int, fps: float = 60.0) -> void:
	## Deterministic frame-by-frame scrub for Animation Lab inspection (supports +1F and -1F).
	if _current_clip == null or _rig == null:
		return
	var step_sec: float = float(frame_delta) / maxf(fps, 1.0)
	var dur: float = maxf(_current_clip.duration_sec, 0.01)
	if frame_delta > 0:
		for _i: int in range(frame_delta):
			step(1.0 / maxf(fps, 1.0))
	elif frame_delta < 0:
		var next_t: float = _current_time_sec + step_sec
		if _current_clip.looping or _force_loop:
			next_t = fposmod(next_t, dur)
		else:
			next_t = clampf(next_t, 0.0, dur)
		_current_time_sec = next_t
		_breath_time_sec = maxf(0.0, _breath_time_sec + step_sec)
		_blend_elapsed_sec = _blend_duration_sec
		_evaluate_and_apply(0.0, false)


func set_look_target_world(target_world: Vector3) -> void:
	if target_world.is_finite():
		_gaze_target_world = target_world
		_gaze_enabled = true


func clear_look_target() -> void:
	_gaze_enabled = false


func is_gaze_enabled() -> bool:
	return _gaze_enabled


func play(clip_id: StringName, blend_sec: float = DEFAULT_BLEND_SEC) -> void:
	_ensure_buffers()
	var clip: AnimClipData = get_clip(clip_id)
	assert(clip != null, "Unknown procedural animation clip: %s" % String(clip_id))

	_locomotion_active = false
	_upper_clip = null
	_upper_weight_current = 0.0
	_upper_weight_target = 0.0
	_upper_blend_elapsed_sec = 1.0

	var instant_cut: bool = true
	if _rig != null and blend_sec > 0.001 and _current_clip != null:
		_capture_current_pose()
		_blend_duration_sec = clampf(blend_sec, 0.02, 0.40)
		_blend_elapsed_sec = 0.0
		instant_cut = false
	else:
		_blend_elapsed_sec = 1.0
		_blend_duration_sec = 0.001

	_current_clip = clip
	_current_time_sec = 0.0
	_evaluate_and_apply(0.0, not instant_cut)


func play_lower_body(clip_id: StringName, blend_sec: float = DEFAULT_BLEND_SEC) -> void:
	_ensure_buffers()
	var clip: AnimClipData = get_clip(clip_id)
	assert(clip != null, "Unknown lower-body animation clip: %s" % String(clip_id))

	_locomotion_active = false
	var instant_cut: bool = true
	if _rig != null and blend_sec > 0.001 and _current_clip != null:
		_capture_current_pose()
		_blend_duration_sec = clampf(blend_sec, 0.02, 0.40)
		_blend_elapsed_sec = 0.0
		instant_cut = false
	else:
		_blend_elapsed_sec = 1.0
		_blend_duration_sec = 0.001

	_current_clip = clip
	_current_time_sec = 0.0
	_evaluate_and_apply(0.0, not instant_cut)


func play_upper_body(
	clip_id: StringName,
	blend_sec: float = DEFAULT_BLEND_SEC,
	weight: float = 1.0,
	looping_override: int = -1
) -> void:
	_ensure_buffers()
	var clip: AnimClipData = get_clip(clip_id)
	assert(clip != null, "Unknown upper-body animation clip: %s" % String(clip_id))

	var safe_blend: float = clampf(blend_sec, 0.0, 0.40)
	if _rig != null and safe_blend > 0.001:
		_capture_current_upper_pose()
		_upper_blend_duration_sec = safe_blend
		_upper_blend_elapsed_sec = 0.0
		_upper_fade_rate = 1.0 / maxf(safe_blend, 0.05)
	else:
		_upper_blend_duration_sec = 0.001
		_upper_blend_elapsed_sec = 1.0
		_upper_weight_current = clampf(weight, 0.0, 1.0)

	_upper_clip = clip
	_upper_time_sec = 0.0
	_upper_looping = clip.looping if looping_override < 0 else (looping_override != 0)
	_upper_weight_target = clampf(weight, 0.0, 1.0)
	_evaluate_and_apply(0.0, false)


func clear_upper_body(blend_sec: float = DEFAULT_BLEND_SEC) -> void:
	_ensure_buffers()
	if _upper_clip == null:
		return
	if blend_sec <= 0.001:
		_upper_clip = null
		_upper_weight_current = 0.0
		_upper_weight_target = 0.0
		_evaluate_and_apply(0.0, false)
	else:
		_upper_weight_target = 0.0
		_upper_fade_rate = 1.0 / clampf(blend_sec, 0.05, 0.40)


func set_locomotion_velocity(
	vel_xz: Vector2,
	facing_dir: Vector2,
	defensive_stance: bool = false
) -> void:
	_ensure_buffers()
	var safe_vel: Vector2 = vel_xz if vel_xz.is_finite() else Vector2.ZERO
	var safe_face: Vector2 = facing_dir if (facing_dir.is_finite() and facing_dir.length_squared() > 1e-6) else Vector2(0.0, -1.0)
	safe_face = safe_face.normalized()

	if not _locomotion_active and _rig != null:
		_capture_current_pose()
		_blend_duration_sec = DEFAULT_BLEND_SEC
		_blend_elapsed_sec = 0.0
		_loco_prev_vel_xz = safe_vel
		_loco_accel_smooth = Vector2.ZERO

	_locomotion_active = true
	_loco_vel_xz = safe_vel
	_loco_facing_xz = safe_face
	_loco_defensive = defensive_stance
	_loco_speed_mps = safe_vel.length()
	_playing = true
	_update_locomotion_state(0.0)


func clear_locomotion(blend_sec: float = DEFAULT_BLEND_SEC) -> void:
	if not _locomotion_active:
		return
	_locomotion_active = false
	_loco_speed_mps = 0.0
	_loco_stride_hz = 0.0
	_loco_bank_roll_deg = 0.0
	_loco_bank_pitch_deg = 0.0
	play_lower_body(&"idle", blend_sec)


func is_locomotion_active() -> bool:
	return _locomotion_active


func get_locomotion_speed_mps() -> float:
	return _loco_speed_mps


func get_locomotion_stride_hz() -> float:
	return _loco_stride_hz


func get_locomotion_active_clip_id() -> StringName:
	return _loco_active_clip_id


func get_locomotion_bank_deg() -> Vector2:
	return Vector2(_loco_bank_roll_deg, _loco_bank_pitch_deg)


func seek(time_sec: float) -> void:
	if _current_clip == null:
		return
	_blend_elapsed_sec = _blend_duration_sec
	_current_time_sec = clampf(time_sec, 0.0, _current_clip.duration_sec)
	_evaluate_and_apply(0.0, false)


func seek_upper(time_sec: float) -> void:
	if _upper_clip == null:
		return
	_upper_blend_elapsed_sec = _upper_blend_duration_sec
	_upper_weight_current = _upper_weight_target
	_upper_time_sec = clampf(time_sec, 0.0, _upper_clip.duration_sec)
	_evaluate_and_apply(0.0, false)


func get_current_clip_id() -> StringName:
	if _locomotion_active:
		return _loco_active_clip_id
	return _current_clip.clip_id if _current_clip != null else &""


func get_lower_clip_id() -> StringName:
	return get_current_clip_id()


func get_upper_clip_id() -> StringName:
	return _upper_clip.clip_id if _upper_clip != null else &""


func get_upper_blend_weight() -> float:
	return _upper_weight_current


func is_upper_layer_active() -> bool:
	return _upper_clip != null and _upper_weight_current > 0.005


func get_current_time_sec() -> float:
	return _current_time_sec


func get_current_duration_sec() -> float:
	return _current_clip.duration_sec if _current_clip != null else 0.0


func set_force_loop(enabled: bool) -> void:
	_force_loop = enabled


func is_force_loop() -> bool:
	return _force_loop


func is_ball_ik_enabled() -> bool:
	if _upper_clip != null and _upper_weight_current > 0.05 and BallRig.is_ik_active_for_mode(_upper_clip.ball_mode):
		return true
	return _current_clip != null and BallRig.is_ik_active_for_mode(_current_clip.ball_mode)


static func clip_uses_ball_ik(clip_id: StringName) -> bool:
	var clip: AnimClipData = get_clip(clip_id)
	return clip != null and BallRig.is_ik_active_for_mode(clip.ball_mode)


func _process(delta: float) -> void:
	if not _playing or _rig == null:
		return
	if _current_clip == null and not _locomotion_active:
		return
	step(minf(delta, MAX_DELTA_SEC) * _time_scale)


func step(dt: float) -> void:
	if _rig == null:
		return
	if _current_clip == null and not _locomotion_active:
		return
	var clamped_dt: float = clampf(dt, 0.0, MAX_DELTA_SEC)
	_breath_time_sec += clamped_dt

	if _locomotion_active:
		_update_locomotion_state(clamped_dt)
	elif _current_clip != null:
		_current_time_sec += clamped_dt
		if _current_clip.looping or _force_loop:
			_current_time_sec = fposmod(_current_time_sec, maxf(_current_clip.duration_sec, 0.01))
		else:
			_current_time_sec = minf(_current_time_sec, _current_clip.duration_sec)

	if _blend_elapsed_sec < _blend_duration_sec:
		_blend_elapsed_sec = minf(_blend_duration_sec, _blend_elapsed_sec + clamped_dt)

	if _upper_clip != null:
		_upper_time_sec += clamped_dt
		if _upper_looping:
			_upper_time_sec = fposmod(_upper_time_sec, maxf(_upper_clip.duration_sec, 0.01))
		else:
			_upper_time_sec = minf(_upper_time_sec, _upper_clip.duration_sec)
		if _upper_blend_elapsed_sec < _upper_blend_duration_sec:
			_upper_blend_elapsed_sec = minf(_upper_blend_duration_sec, _upper_blend_elapsed_sec + clamped_dt)
		var delta_w: float = _upper_fade_rate * clamped_dt
		if _upper_weight_current < _upper_weight_target:
			_upper_weight_current = minf(_upper_weight_target, _upper_weight_current + delta_w)
		elif _upper_weight_current > _upper_weight_target:
			_upper_weight_current = maxf(_upper_weight_target, _upper_weight_current - delta_w)
		if _upper_weight_target <= 0.001 and _upper_weight_current <= 0.001:
			_upper_clip = null
			_upper_weight_current = 0.0

	_evaluate_and_apply(clamped_dt, clamped_dt > 0.00001)


func _ensure_buffers() -> void:
	if _buffers_ready:
		return
	_buffers_ready = true
	_prev_eulers.resize(PlayerRig.JOINT_COUNT)
	_base_eulers.resize(PlayerRig.JOINT_COUNT)
	_loco_eulers_a.resize(PlayerRig.JOINT_COUNT)
	_loco_eulers_b.resize(PlayerRig.JOINT_COUNT)
	_upper_prev_eulers.resize(PlayerRig.JOINT_COUNT)
	_upper_eulers.resize(PlayerRig.JOINT_COUNT)
	_curr_eulers.resize(PlayerRig.JOINT_COUNT)
	_prev_quats.resize(PlayerRig.JOINT_COUNT)
	_base_quats.resize(PlayerRig.JOINT_COUNT)
	_loco_quats_a.resize(PlayerRig.JOINT_COUNT)
	_loco_quats_b.resize(PlayerRig.JOINT_COUNT)
	_upper_prev_quats.resize(PlayerRig.JOINT_COUNT)
	_upper_quats.resize(PlayerRig.JOINT_COUNT)
	_curr_rotations.resize(PlayerRig.JOINT_COUNT)
	for i: int in range(PlayerRig.JOINT_COUNT):
		_prev_eulers[i] = Vector3.ZERO
		_base_eulers[i] = Vector3.ZERO
		_loco_eulers_a[i] = Vector3.ZERO
		_loco_eulers_b[i] = Vector3.ZERO
		_upper_prev_eulers[i] = Vector3.ZERO
		_upper_eulers[i] = Vector3.ZERO
		_curr_eulers[i] = Vector3.ZERO
		_prev_quats[i] = Quaternion.IDENTITY
		_base_quats[i] = Quaternion.IDENTITY
		_loco_quats_a[i] = Quaternion.IDENTITY
		_loco_quats_b[i] = Quaternion.IDENTITY
		_upper_prev_quats[i] = Quaternion.IDENTITY
		_upper_quats[i] = Quaternion.IDENTITY
		_curr_rotations[i] = Quaternion.IDENTITY
	_scratch_plants_a.resize(2)
	_scratch_plants_b.resize(2)
	_scratch_plants_upper.resize(2)
	_prev_foot_plants.resize(2)
	_curr_foot_plants.resize(2)
	for k: int in range(2):
		_scratch_plants_a[k] = 1.0
		_scratch_plants_b[k] = 1.0
		_scratch_plants_upper[k] = 1.0
		_prev_foot_plants[k] = 1.0
		_curr_foot_plants[k] = 1.0
	_scratch_scales_a.resize(4)
	_scratch_scales_b.resize(4)
	_scratch_scales_upper.resize(4)

	# Punchy, responsive athletic second-order springs (zero low-pass damping of fast swings!)
	_spring_hips_pos = SpringSolver.new(7.2, 0.68, 1.35)
	_spring_hips_rot = SpringSolver.new(7.4, 0.72, 0.90)
	_spring_spine_rot = SpringSolver.new(6.8, 0.68, 0.85)
	_spring_chest_rot = SpringSolver.new(6.4, 0.64, 0.90)
	_spring_sh_l = SpringSolver.new(7.4, 0.65, 0.90)
	_spring_sh_r = SpringSolver.new(7.4, 0.65, 0.90)
	_spring_el_l = SpringSolver.new(8.5, 0.60, 1.05)
	_spring_el_r = SpringSolver.new(8.5, 0.60, 1.05)
	_spring_wr_l = SpringSolver.new(10.5, 0.52, 1.25)
	_spring_wr_r = SpringSolver.new(10.5, 0.52, 1.25)
	_spring_gaze = SpringSolver.new(4.8, 0.88, 0.35)

	assert(LOWER_BODY_MASK.size() == PlayerRig.JOINT_COUNT, "LOWER_BODY_MASK must cover all 17 joints")
	assert(KINEMATIC_LAG_SEC.size() == PlayerRig.JOINT_COUNT, "KINEMATIC_LAG_SEC must cover all 17 joints")


func _reset_springs_to_current(hips_off: Vector3, reset_gaze: bool = true) -> void:
	_spring_hips_pos.reset_vec3(hips_off)
	_spring_hips_rot.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_HIPS])
	_spring_spine_rot.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SPINE])
	_spring_chest_rot.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_CHEST])
	_spring_sh_l.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L])
	_spring_sh_r.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R])
	_spring_el_l.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L])
	_spring_el_r.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R])
	_spring_wr_l.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_L])
	_spring_wr_r.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_R])
	if reset_gaze:
		_spring_gaze.reset_vec3(Vector3.ZERO)


func _capture_current_pose() -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	for i: int in range(PlayerRig.JOINT_COUNT):
		_prev_eulers[i] = _curr_eulers[i]
		_prev_quats[i] = _curr_rotations[i]
	_prev_foot_plants[0] = _curr_foot_plants[0]
	_prev_foot_plants[1] = _curr_foot_plants[1]
	var hips: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	_prev_hips_offset = hips.position - _rig.get_joint_rest_position(CharacterMeshBuilder.BONE_HIPS)


func _capture_current_upper_pose() -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	for i: int in range(PlayerRig.JOINT_COUNT):
		_upper_prev_eulers[i] = _curr_eulers[i]
		_upper_prev_quats[i] = _curr_rotations[i]


func _update_locomotion_state(dt: float) -> void:
	var speed: float = _loco_vel_xz.length()
	_loco_speed_mps = speed

	var fwd: Vector2 = _loco_facing_xz
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var fwd_v: float = _loco_vel_xz.dot(fwd)
	var lat_v: float = _loco_vel_xz.dot(right)

	var use_slide: bool = _loco_defensive or (absf(lat_v) > absf(fwd_v) * 1.35 and absf(lat_v) > 0.65 and speed <= 4.2)
	var target_jog: float = 0.0
	var target_sprint: float = 0.0
	var target_slide: float = 0.0

	if use_slide and speed >= LOCO_IDLE_THRESHOLD_MPS:
		target_slide = _smoothstep(LOCO_IDLE_THRESHOLD_MPS, 1.25, speed)
		_loco_slide_dir = -1 if lat_v < 0.0 else 1
	elif speed >= LOCO_IDLE_THRESHOLD_MPS:
		target_jog = _smoothstep(LOCO_IDLE_THRESHOLD_MPS, LOCO_JOG_FULL_MPS, speed)
		target_sprint = _smoothstep(LOCO_SPRINT_START_MPS, LOCO_SPRINT_FULL_MPS, speed)

	var damp: float = 1.0 - exp(-12.0 * dt) if dt > 0.0 else 1.0
	_loco_jog_blend = lerpf(_loco_jog_blend, target_jog, damp)
	_loco_sprint_blend = lerpf(_loco_sprint_blend, target_sprint, damp)
	_loco_slide_blend = lerpf(_loco_slide_blend, target_slide, damp)

	var cycle_hz: float = 0.0
	if speed >= LOCO_IDLE_THRESHOLD_MPS:
		if _loco_slide_blend > 0.45:
			var slide_clip: AnimClipData = get_clip(&"def_slide_r")
			var slide_dur: float = slide_clip.duration_sec if slide_clip != null else 0.58
			var slide_scale: float = clampf(speed / LOCO_DEF_SLIDE_REF_MPS, 0.45, 1.85)
			cycle_hz = slide_scale / maxf(slide_dur, 0.1)
			_loco_active_clip_id = &"def_slide_l" if _loco_slide_dir < 0 else &"def_slide_r"
		else:
			var jog_clip: AnimClipData = get_clip(&"jog")
			var spr_clip: AnimClipData = get_clip(&"sprint")
			var jog_dur: float = jog_clip.duration_sec if jog_clip != null else 0.72
			var spr_dur: float = spr_clip.duration_sec if spr_clip != null else 0.50
			var eff_dur: float = lerpf(jog_dur, spr_dur, _loco_sprint_blend)
			var ref_mps: float = lerpf(LOCO_JOG_REF_MPS, LOCO_SPRINT_REF_MPS, _loco_sprint_blend)
			var rate_mult: float = clampf(speed / maxf(ref_mps, 0.1), 0.35, 1.80)
			cycle_hz = rate_mult / maxf(eff_dur, 0.1)
			_loco_active_clip_id = &"sprint" if _loco_sprint_blend >= 0.50 else &"jog"
		_loco_stride_hz = cycle_hz * 2.0
		if dt > 0.0:
			_loco_phase = fposmod(_loco_phase + cycle_hz * dt, 1.0)
	else:
		_loco_stride_hz = 0.0
		_loco_active_clip_id = &"idle"
		if dt > 0.0:
			var idle_clip: AnimClipData = get_clip(&"idle")
			var idle_dur: float = idle_clip.duration_sec if idle_clip != null else 3.80
			_current_time_sec = fposmod(_current_time_sec + dt, maxf(idle_dur, 0.1))

	if dt > 0.0001:
		var raw_accel: Vector2 = (_loco_vel_xz - _loco_prev_vel_xz) / dt
		raw_accel = raw_accel.limit_length(18.0)
		var acc_damp: float = 1.0 - exp(-9.0 * dt)
		_loco_accel_smooth = _loco_accel_smooth.lerp(raw_accel, acc_damp)
		_loco_prev_vel_xz = _loco_vel_xz
	var fwd_accel: float = _loco_accel_smooth.dot(fwd)
	var lat_accel: float = _loco_accel_smooth.dot(right)
	var lat_turn_ratio: float = clampf(lat_v / maxf(speed, 1.0), -1.0, 1.0) if speed > 0.4 else 0.0
	var target_roll: float = clampf(lat_accel * 1.15 + lat_turn_ratio * 5.2, -LOCO_MAX_BANK_ROLL_DEG, LOCO_MAX_BANK_ROLL_DEG)
	var target_pitch: float = clampf(-fwd_accel * 0.95 - clampf(speed / 6.0, 0.0, 1.0) * 3.0, -LOCO_MAX_BANK_PITCH_DEG, LOCO_MAX_BANK_PITCH_DEG)
	var bank_damp: float = 1.0 - exp(-10.0 * dt) if dt > 0.0 else 1.0
	_loco_bank_roll_deg = lerpf(_loco_bank_roll_deg, target_roll, bank_damp)
	_loco_bank_pitch_deg = lerpf(_loco_bank_pitch_deg, target_pitch, bank_damp)


func _sample_joint_euler_at_time(
	kfs: Array[AnimKeyframeData],
	kf_count: int,
	j_name: StringName,
	sample_t: float
) -> Vector3:
	var kf_a: AnimKeyframeData = kfs[0]
	var kf_b: AnimKeyframeData = kfs[1]
	if sample_t >= kfs[kf_count - 1].time_sec:
		kf_a = kfs[kf_count - 2]
		kf_b = kfs[kf_count - 1]
	else:
		for idx: int in range(kf_count - 1):
			if sample_t >= kfs[idx].time_sec and sample_t <= kfs[idx + 1].time_sec:
				kf_a = kfs[idx]
				kf_b = kfs[idx + 1]
				break
	var span: float = maxf(kf_b.time_sec - kf_a.time_sec, 0.0001)
	var raw_u: float = clampf((sample_t - kf_a.time_sec) / span, 0.0, 1.0)
	var curve_u: float = AnimKeyframeData.evaluate_ease(kf_b.ease_profile, raw_u)
	var deg_a: Vector3 = _get_kf_joint_deg(kf_a, j_name)
	var deg_b: Vector3 = _get_kf_joint_deg(kf_b, j_name)
	return deg_a + (deg_b - deg_a) * curve_u


static func _get_kf_joint_deg(kf: AnimKeyframeData, j_name: StringName) -> Vector3:
	# Distribute legacy single-spine procedural poses naturally across spine (50%) + chest (50%)
	if j_name == &"spine":
		if kf.joint_rotations_deg.has(&"chest"):
			return kf.joint_rotations_deg.get(&"spine", Vector3.ZERO)
		return kf.joint_rotations_deg.get(&"spine", Vector3.ZERO) * 0.50
	if j_name == &"chest":
		if kf.joint_rotations_deg.has(&"chest"):
			return kf.joint_rotations_deg[&"chest"]
		return kf.joint_rotations_deg.get(&"spine", Vector3.ZERO) * 0.50
	return kf.joint_rotations_deg.get(j_name, Vector3.ZERO)


func _sample_clip_eulers_into(
	clip: AnimClipData,
	time_sec: float,
	h_scale_factor: float,
	out_eulers: PackedVector3Array,
	out_scales: PackedVector3Array
) -> void:
	var kfs: Array[AnimKeyframeData] = clip.keyframes
	var kf_count: int = kfs.size()
	if kf_count < 2:
		for i: int in range(PlayerRig.JOINT_COUNT):
			out_eulers[i] = Vector3.ZERO
		out_scales[0] = Vector3.ZERO
		out_scales[1] = Vector3.ONE
		out_scales[2] = Vector3.ONE
		out_scales[3] = Vector3.ONE
		return

	var kf_a: AnimKeyframeData = kfs[0]
	var kf_b: AnimKeyframeData = kfs[1]
	if time_sec >= kfs[kf_count - 1].time_sec:
		kf_a = kfs[kf_count - 2]
		kf_b = kfs[kf_count - 1]
	else:
		for idx: int in range(kf_count - 1):
			if time_sec >= kfs[idx].time_sec and time_sec <= kfs[idx + 1].time_sec:
				kf_a = kfs[idx]
				kf_b = kfs[idx + 1]
				break

	var span: float = maxf(kf_b.time_sec - kf_a.time_sec, 0.0001)
	var raw_u: float = clampf((time_sec - kf_a.time_sec) / span, 0.0, 1.0)
	var curve_u: float = AnimKeyframeData.evaluate_ease(kf_b.ease_profile, raw_u)

	out_scales[0] = (kf_a.hips_offset + (kf_b.hips_offset - kf_a.hips_offset) * curve_u) * h_scale_factor
	# Strict scale lock: never squash/stretch bones (eliminates parent-to-child limb shear!)
	out_scales[1] = Vector3.ONE
	out_scales[2] = Vector3.ONE
	out_scales[3] = Vector3.ONE

	var dur: float = maxf(clip.duration_sec, 0.01)
	var lag_scale: float = clip.kinematic_lag_scale
	var wraps: bool = clip.looping

	for i: int in range(PlayerRig.JOINT_COUNT):
		var j_name: StringName = StringName(BodyTypeData.JOINT_NAMES[i])
		var lag_sec: float = KINEMATIC_LAG_SEC[i] * lag_scale
		if lag_sec <= 0.0001:
			var deg_a: Vector3 = _get_kf_joint_deg(kf_a, j_name)
			var deg_b: Vector3 = _get_kf_joint_deg(kf_b, j_name)
			out_eulers[i] = deg_a + (deg_b - deg_a) * curve_u
		else:
			var j_time: float = fposmod(time_sec - lag_sec, dur) if wraps else clampf(time_sec - lag_sec, 0.0, dur)
			out_eulers[i] = _sample_joint_euler_at_time(kfs, kf_count, j_name, j_time)


static func evaluate_ballistic_jump_y(
	time_sec: float,
	takeoff_sec: float,
	landing_sec: float
) -> float:
	## True Newtonian ballistic flight arc y(t) = v0*t - 0.5*9.81*t^2 anchored to takeoff & landing.
	## Eliminates mid-air hover: exact apex fires at midpoint (takeoff + landing) * 0.5.
	var flight_t: float = landing_sec - takeoff_sec
	if flight_t <= 0.01 or time_sec < takeoff_sec or time_sec > landing_sec:
		return 0.0
	var tau: float = time_sec - takeoff_sec
	var v0: float = 0.5 * GRAVITY_MPS2 * flight_t
	return maxf(0.0, v0 * tau - 0.5 * GRAVITY_MPS2 * tau * tau)


static func evaluate_landing_absorption_y(
	time_sec: float,
	landing_sec: float,
	h_scale: float = 1.0
) -> float:
	## Cushioned touchdown hip dip absorbed into knee flexion via 2-bone leg IK.
	if time_sec < landing_sec or time_sec > landing_sec + LANDING_ABSORB_DURATION_SEC:
		return 0.0
	var u: float = clampf((time_sec - landing_sec) / LANDING_ABSORB_DURATION_SEC, 0.0, 1.0)
	return -0.055 * h_scale * sin(u * PI) * exp(-1.6 * u)


static func _slerp_shortest(qa: Quaternion, qb: Quaternion, weight: float) -> Quaternion:
	var target_q: Quaternion = -qb if qa.dot(qb) < 0.0 else qb
	return qa.slerp(target_q, weight).normalized()


func _sample_clip_quats_into(
	clip: AnimClipData,
	time_sec: float,
	h_scale_factor: float,
	out_quats: Array[Quaternion],
	out_plants: PackedFloat32Array,
	out_eulers_scratch: PackedVector3Array,
	out_scales_scratch: PackedVector3Array
) -> Vector3:
	var dur: float = maxf(clip.duration_sec, 0.01)
	var t_eval: float = fposmod(time_sec, dur) if clip.looping else clampf(time_sec, 0.0, dur)
	var hips_off: Vector3 = Vector3.ZERO

	if clip.is_mocap_backed():
		hips_off = clip.mocap_data.sample_into(t_eval, h_scale_factor, out_quats, out_plants)
	else:
		_sample_clip_eulers_into(clip, t_eval, h_scale_factor, out_eulers_scratch, out_scales_scratch)
		hips_off = out_scales_scratch[0]
		for i: int in range(PlayerRig.JOINT_COUNT):
			out_quats[i] = Quaternion.from_euler(out_eulers_scratch[i] * DEG_TO_RAD).normalized()
		var gw: float = 1.0 - _smoothstep(0.015 * h_scale_factor, 0.085 * h_scale_factor, hips_off.y)
		out_plants[0] = gw
		out_plants[1] = gw

	# Layer exact ballistic gravity (g = 9.81 m/s^2) + knee-flex landing absorption on airborne clips
	if clip.is_airborne and clip.takeoff_time_sec >= 0.0 and clip.landing_time_sec > clip.takeoff_time_sec:
		var t_off: float = clip.takeoff_time_sec
		var t_land: float = clip.landing_time_sec
		if t_eval >= t_off and t_eval <= t_land:
			var flight_t: float = t_land - t_off
			var tau: float = t_eval - t_off
			var y_parab: float = evaluate_ballistic_jump_y(t_eval, t_off, t_land)
			# C0-smooth 0.055s takeoff/landing edge blend leaving core flight & apex 100% pure parabola!
			var edge_w: float = maxf(
				1.0 - _smoothstep(0.0, 0.055, tau),
				_smoothstep(maxf(0.0, flight_t - 0.055), flight_t, tau)
			)
			hips_off.y = hips_off.y * edge_w + y_parab
			out_plants[0] = 0.0
			out_plants[1] = 0.0
		elif t_eval > t_land and t_eval <= t_land + LANDING_ABSORB_DURATION_SEC:
			var absorb_y: float = evaluate_landing_absorption_y(t_eval, t_land, h_scale_factor)
			hips_off.y += absorb_y
			var land_u: float = clampf((t_eval - t_land) / LANDING_ABSORB_DURATION_SEC, 0.0, 1.0)
			var plant_boost: float = 1.0 - land_u * 0.25
			out_plants[0] = maxf(out_plants[0], plant_boost)
			out_plants[1] = maxf(out_plants[1], plant_boost)

	return hips_off


func _evaluate_locomotion_base(h_scale_factor: float) -> Vector3:
	var idle_clip: AnimClipData = get_clip(&"idle")
	var idle_t: float = fposmod(_current_time_sec, maxf(idle_clip.duration_sec, 0.1))
	var hips_off: Vector3 = _sample_clip_quats_into(
		idle_clip, idle_t, h_scale_factor, _base_quats, _scratch_plants_a, _base_eulers, _scratch_scales_a
	)

	if _loco_slide_blend > 0.005:
		var slide_id: StringName = &"def_slide_l" if _loco_slide_dir < 0 else &"def_slide_r"
		var slide_clip: AnimClipData = get_clip(slide_id)
		var slide_hips: Vector3 = _sample_clip_quats_into(
			slide_clip, _loco_phase * slide_clip.duration_sec, h_scale_factor,
			_loco_quats_a, _scratch_plants_b, _loco_eulers_a, _scratch_scales_b
		)
		for i: int in range(PlayerRig.JOINT_COUNT):
			_base_quats[i] = _slerp_shortest(_base_quats[i], _loco_quats_a[i], _loco_slide_blend)
		hips_off = hips_off.lerp(slide_hips, _loco_slide_blend)
		_scratch_plants_a[0] = lerpf(_scratch_plants_a[0], _scratch_plants_b[0], _loco_slide_blend)
		_scratch_plants_a[1] = lerpf(_scratch_plants_a[1], _scratch_plants_b[1], _loco_slide_blend)
	elif _loco_jog_blend > 0.005:
		var jog_clip: AnimClipData = get_clip(&"jog")
		var loco_hips: Vector3 = _sample_clip_quats_into(
			jog_clip, _loco_phase * jog_clip.duration_sec, h_scale_factor,
			_loco_quats_a, _scratch_plants_b, _loco_eulers_a, _scratch_scales_b
		)
		if _loco_sprint_blend > 0.005:
			var spr_clip: AnimClipData = get_clip(&"sprint")
			var p_jog_l: float = _scratch_plants_b[0]
			var p_jog_r: float = _scratch_plants_b[1]
			var spr_hips: Vector3 = _sample_clip_quats_into(
				spr_clip, _loco_phase * spr_clip.duration_sec, h_scale_factor,
				_loco_quats_b, _scratch_plants_b, _loco_eulers_b, _scratch_scales_b
			)
			for i: int in range(PlayerRig.JOINT_COUNT):
				_loco_quats_a[i] = _slerp_shortest(_loco_quats_a[i], _loco_quats_b[i], _loco_sprint_blend)
			loco_hips = loco_hips.lerp(spr_hips, _loco_sprint_blend)
			_scratch_plants_b[0] = lerpf(p_jog_l, _scratch_plants_b[0], _loco_sprint_blend)
			_scratch_plants_b[1] = lerpf(p_jog_r, _scratch_plants_b[1], _loco_sprint_blend)
		for i: int in range(PlayerRig.JOINT_COUNT):
			_base_quats[i] = _slerp_shortest(_base_quats[i], _loco_quats_a[i], _loco_jog_blend)
		hips_off = hips_off.lerp(loco_hips, _loco_jog_blend)
		_scratch_plants_a[0] = lerpf(_scratch_plants_a[0], _scratch_plants_b[0], _loco_jog_blend)
		_scratch_plants_a[1] = lerpf(_scratch_plants_a[1], _scratch_plants_b[1], _loco_jog_blend)

	if absf(_loco_bank_roll_deg) > 0.05 or absf(_loco_bank_pitch_deg) > 0.05:
		var q_h_bank: Quaternion = Quaternion.from_euler(Vector3(0.0, 0.0, _loco_bank_roll_deg * 0.55) * DEG_TO_RAD)
		var q_s_bank: Quaternion = Quaternion.from_euler(Vector3(_loco_bank_pitch_deg * 0.45, 0.0, _loco_bank_roll_deg * 0.35) * DEG_TO_RAD)
		var q_c_bank: Quaternion = Quaternion.from_euler(Vector3(_loco_bank_pitch_deg * 0.55, 0.0, _loco_bank_roll_deg * 0.35) * DEG_TO_RAD)
		_base_quats[CharacterMeshBuilder.BONE_HIPS] = (_base_quats[CharacterMeshBuilder.BONE_HIPS] * q_h_bank).normalized()
		_base_quats[CharacterMeshBuilder.BONE_SPINE] = (_base_quats[CharacterMeshBuilder.BONE_SPINE] * q_s_bank).normalized()
		_base_quats[CharacterMeshBuilder.BONE_CHEST] = (_base_quats[CharacterMeshBuilder.BONE_CHEST] * q_c_bank).normalized()

	return hips_off


func _evaluate_and_apply(dt: float, run_dynamics: bool) -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	if not _locomotion_active and _current_clip == null:
		return

	var m: CharacterMeshBuilder.RigMetrics = _rig.get_metrics()
	var h_scale_factor: float = m.h_scale

	# 1) Evaluate Base / Lower-Body Pose in Quaternion Space (supports mocap + procedural seamlessly)
	var target_hips_off: Vector3 = Vector3.ZERO
	var base_is_mocap: bool = false
	var base_in_flight: bool = false
	var active_base_clip: AnimClipData = _current_clip
	if _locomotion_active:
		target_hips_off = _evaluate_locomotion_base(h_scale_factor)
		active_base_clip = get_clip(_loco_active_clip_id)
		base_is_mocap = (
			(active_base_clip != null and active_base_clip.is_mocap_backed())
			or (_loco_slide_blend > 0.05)
			or (_loco_jog_blend < 0.95)
		)
	else:
		target_hips_off = _sample_clip_quats_into(
			_current_clip, _current_time_sec, h_scale_factor,
			_base_quats, _scratch_plants_a, _base_eulers, _scratch_scales_a
		)
		base_is_mocap = _current_clip.is_mocap_backed()
		if _current_clip.is_airborne and _current_clip.takeoff_time_sec >= 0.0 and _current_clip.landing_time_sec > _current_clip.takeoff_time_sec:
			var d_c: float = maxf(_current_clip.duration_sec, 0.01)
			var t_c: float = fposmod(_current_time_sec, d_c) if _current_clip.looping else clampf(_current_time_sec, 0.0, d_c)
			base_in_flight = t_c >= _current_clip.takeoff_time_sec and t_c <= _current_clip.landing_time_sec

	var blend_w: float = clampf(_blend_elapsed_sec / maxf(_blend_duration_sec, 0.0001), 0.0, 1.0)
	var smooth_blend: float = blend_w * blend_w * (3.0 - 2.0 * blend_w)

	for i: int in range(PlayerRig.JOINT_COUNT):
		var q_eval: Quaternion = _base_quats[i]
		if smooth_blend < 0.999:
			q_eval = _slerp_shortest(_prev_quats[i], q_eval, smooth_blend)
		_curr_rotations[i] = q_eval

	var final_hips_off: Vector3 = _prev_hips_offset.lerp(target_hips_off, smooth_blend) if smooth_blend < 0.999 else target_hips_off
	_curr_foot_plants[0] = lerpf(_prev_foot_plants[0], _scratch_plants_a[0], smooth_blend) if smooth_blend < 0.999 else _scratch_plants_a[0]
	_curr_foot_plants[1] = lerpf(_prev_foot_plants[1], _scratch_plants_a[1], smooth_blend) if smooth_blend < 0.999 else _scratch_plants_a[1]

	# 2) Composite Independent Upper-Body Layer onto upper 10 joints (spine, chest, neck, head, arms)
	var upper_is_mocap: bool = false
	if _upper_clip != null and _upper_weight_current > 0.001:
		upper_is_mocap = _upper_clip.is_mocap_backed()
		_sample_clip_quats_into(
			_upper_clip, _upper_time_sec, h_scale_factor,
			_upper_quats, _scratch_plants_upper, _upper_eulers, _scratch_scales_upper
		)
		var u_blend: float = clampf(_upper_blend_elapsed_sec / maxf(_upper_blend_duration_sec, 0.0001), 0.0, 1.0)
		var u_smooth: float = u_blend * u_blend * (3.0 - 2.0 * u_blend)
		var layer_w: float = clampf(_upper_weight_current, 0.0, 1.0)
		for i: int in range(PlayerRig.JOINT_COUNT):
			if LOWER_BODY_MASK[i] == 0:
				var q_up: Quaternion = _upper_quats[i]
				if u_smooth < 0.999:
					q_up = _slerp_shortest(_upper_prev_quats[i], q_up, u_smooth)
				_curr_rotations[i] = _slerp_shortest(_curr_rotations[i], q_up, layer_w)

	# 3) Organic Breathing & Second-Order Spring-Damper Dynamics
	# Full spring-damper + layered groove runs on procedural clips; mocap clips preserve native
	# human micro-motion & crisp release timing without spring lag!
	var any_mocap: bool = base_is_mocap or upper_is_mocap
	if not any_mocap:
		for i: int in range(PlayerRig.JOINT_COUNT):
			_curr_eulers[i] = _curr_rotations[i].get_euler() * RAD_TO_DEG

		if run_dynamics and dt > 0.00001:
			var t_b: float = _breath_time_sec
			var wave_slow: float = sin(t_b * 0.73)
			var wave_mid: float = sin(t_b * 1.83 + 0.8)
			var wave_fast: float = sin(t_b * 2.67 + 1.9)
			var wave_scan: float = cos(t_b * 1.19 + 0.5)
			var active_clip_id: StringName = get_current_clip_id()
			var is_idle_like: bool = (active_clip_id == &"idle" or active_clip_id == &"builder_idle" or active_clip_id == &"dejected")
			var is_dribble_like: bool = (active_clip_id == &"dribble_r" or active_clip_id == &"dribble_l")
			var rest_amp: float = 1.0 if is_idle_like else (0.72 if is_dribble_like else 0.35)

			_curr_eulers[CharacterMeshBuilder.BONE_SPINE] += Vector3(
				(wave_mid * 0.9 + wave_slow * 0.5) * rest_amp,
				(wave_scan * 1.0 + wave_slow * 0.8) * rest_amp,
				(wave_slow * 0.9 + wave_fast * 0.4) * rest_amp
			)
			_curr_eulers[CharacterMeshBuilder.BONE_CHEST] += Vector3(
				(wave_mid * 1.2 + wave_slow * 0.7) * rest_amp,
				(wave_scan * 1.4 + wave_slow * 1.0) * rest_amp,
				(wave_slow * 1.0 + wave_fast * 0.5) * rest_amp
			)
			_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L] += Vector3(
				(wave_fast * 2.4 + wave_slow * 1.6) * rest_amp,
				0.0,
				(-wave_mid * 2.6 - wave_slow * 1.4) * rest_amp
			)
			_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R] += Vector3(
				(-wave_fast * 2.0 + wave_slow * 1.4) * rest_amp,
				0.0,
				(wave_mid * 2.2 + wave_slow * 1.2) * rest_amp
			)
			_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L] += Vector3(wave_mid * 2.8 * rest_amp, 0.0, 0.0)
			_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R] += Vector3(-wave_mid * 2.2 * rest_amp, 0.0, 0.0)
			_curr_eulers[CharacterMeshBuilder.BONE_HEAD] += Vector3(
				(wave_mid * 1.6) * rest_amp,
				(wave_scan * 3.8 + wave_slow * 2.4) * rest_amp,
				(wave_fast * 1.6) * rest_amp
			)
			if is_idle_like or is_dribble_like:
				final_hips_off.x += wave_slow * 0.016 * h_scale_factor

		if _springs_enabled and run_dynamics and dt > 0.00001:
			final_hips_off = _spring_hips_pos.step_vec3(final_hips_off, dt)
			_curr_eulers[CharacterMeshBuilder.BONE_HIPS] = _spring_hips_rot.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_HIPS], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_SPINE] = _spring_spine_rot.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SPINE], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_CHEST] = _spring_chest_rot.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_CHEST], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L] = _spring_sh_l.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R] = _spring_sh_r.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L] = _spring_el_l.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R] = _spring_el_r.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_WRIST_L] = _spring_wr_l.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_L], dt)
			_curr_eulers[CharacterMeshBuilder.BONE_WRIST_R] = _spring_wr_r.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_R], dt)
		else:
			_reset_springs_to_current(final_hips_off)

		for i: int in range(PlayerRig.JOINT_COUNT):
			_curr_rotations[i] = Quaternion.from_euler(_curr_eulers[i] * DEG_TO_RAD).normalized()
	else:
		# All clips in Phase 2E are mocap-backed; avoid 17x per-frame Euler decompositions in hot loop.
		if not run_dynamics:
			_spring_gaze.reset_vec3(Vector3.ZERO)

	# 4) Soft Head Gaze Stabilization (Quaternion-space, works on BOTH mocap and procedural!)
	if _gaze_enabled and run_dynamics and dt > 0.00001:
		var gaze_w: float = active_base_clip.gaze_weight if active_base_clip != null else 0.45
		if _upper_clip != null and _upper_weight_current > 0.05:
			gaze_w = lerpf(gaze_w, _upper_clip.gaze_weight, _upper_weight_current)
		var target_gaze_deg: Vector3 = _compute_gaze_counter_rotation_deg(m, final_hips_off, gaze_w)
		var smooth_gaze_deg: Vector3 = _spring_gaze.step_vec3(target_gaze_deg, dt)
		var q_neck_gaze: Quaternion = Quaternion.from_euler(smooth_gaze_deg * 0.35 * DEG_TO_RAD)
		var q_head_gaze: Quaternion = Quaternion.from_euler(smooth_gaze_deg * 0.65 * DEG_TO_RAD)
		_curr_rotations[CharacterMeshBuilder.BONE_NECK] = (_curr_rotations[CharacterMeshBuilder.BONE_NECK] * q_neck_gaze).normalized()
		_curr_rotations[CharacterMeshBuilder.BONE_HEAD] = (_curr_rotations[CharacterMeshBuilder.BONE_HEAD] * q_head_gaze).normalized()

	# 5) Apply normalized Quaternions to all 17 Node3D joints & strictly lock scale = Vector3.ONE
	for i: int in range(PlayerRig.JOINT_COUNT):
		var joint: Node3D = _rig.get_joint_by_index(i)
		joint.position = _rig.get_joint_rest_position(i)
		joint.quaternion = _curr_rotations[i]
		joint.scale = Vector3.ONE

	var hips_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	hips_node.position = _rig.get_joint_rest_position(CharacterMeshBuilder.BONE_HIPS) + final_hips_off

	# 6) Planted-Foot 2-Bone Leg IK & Hardwood Outsole Grounding (locks stance feet to Y = 0.0!)
	var active_lower_id: StringName = get_current_clip_id()
	var is_sprint_or_jog: bool = (active_lower_id == &"jog" or active_lower_id == &"sprint")
	var ik_strength: float = 0.0 if base_in_flight else (0.35 if is_sprint_or_jog else 1.0)
	var level_strength: float = 0.0 if base_in_flight else (0.20 if is_sprint_or_jog else 0.62)
	_apply_foot_floor_grounding(
		m, hips_node, _curr_foot_plants[0], _curr_foot_plants[1], base_in_flight, ik_strength, level_strength
	)

	# 7) Drive BallRig Newtonian Bounce + Wrist-Anchored 2-Bone Arm IK-lite
	if _ball_rig != null:
		var ball_clip: AnimClipData = _current_clip
		var ball_t: float = _current_time_sec
		if _upper_clip != null and _upper_weight_current > 0.05 and BallRig.is_ik_active_for_mode(_upper_clip.ball_mode):
			ball_clip = _upper_clip
			ball_t = _upper_time_sec
		var active_ball_mode: StringName = ball_clip.ball_mode if ball_clip != null else BallRig.MODE_NONE
		var active_dur: float = ball_clip.duration_sec if ball_clip != null else 1.0
		var active_apex: float = ball_clip.apex_time_sec if (ball_clip != null and ball_clip.apex_time_sec > 0.0) else JUMP_SHOT_APEX_SEC
		var use_mocap_anchor: bool = ball_clip != null and ball_clip.is_mocap_backed()
		_ball_rig.update_for_player(
			_rig,
			active_ball_mode,
			ball_t,
			active_dur,
			active_apex,
			false,
			use_mocap_anchor
		)

	# Unconditionally lock all 17 Skeleton3D bone poses (strict Vector3.ONE scale) & chest jersey glyphs!
	_rig.sync_skeleton_from_joints()


func _compute_gaze_counter_rotation_deg(
	m: CharacterMeshBuilder.RigMetrics,
	hips_off: Vector3,
	clip_gaze_w: float
) -> Vector3:
	if clip_gaze_w <= 0.01:
		return Vector3.ZERO
	var rig_xf: Transform3D = _rig.global_transform if _rig.is_inside_tree() else _rig.transform
	var xf_hips: Transform3D = Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIPS]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIPS] + hips_off)
	var xf_spine: Transform3D = xf_hips * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_SPINE]), m.joint_rest_locals[CharacterMeshBuilder.BONE_SPINE])
	var xf_chest: Transform3D = xf_spine * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_CHEST]), m.joint_rest_locals[CharacterMeshBuilder.BONE_CHEST])
	var chest_world: Transform3D = rig_xf * xf_chest

	var head_local_center: Vector3 = (
		m.joint_rest_locals[CharacterMeshBuilder.BONE_NECK]
		+ m.joint_rest_locals[CharacterMeshBuilder.BONE_HEAD]
		+ Vector3(0.0, m.head_h * 0.55, 0.0)
	)
	var head_world: Vector3 = chest_world * head_local_center
	var to_target: Vector3 = _gaze_target_world - head_world
	if to_target.length_squared() < 0.04:
		return Vector3.ZERO

	var local_dir: Vector3 = (chest_world.basis.orthonormalized().inverse() * to_target).normalized()
	var yaw_deg: float = atan2(-local_dir.x, -local_dir.z) * RAD_TO_DEG
	var pitch_deg: float = asin(clampf(local_dir.y, -0.85, 0.85)) * RAD_TO_DEG

	var hemi_w: float = 1.0 - _smoothstep(62.0, 96.0, absf(yaw_deg))
	var eff_w: float = clip_gaze_w * hemi_w
	if eff_w <= 0.005:
		return Vector3.ZERO

	# Preserve >80% of authored head fakes/scans while gently biasing eyes toward camera/hoop
	var cur_nh: Vector3 = (_curr_rotations[CharacterMeshBuilder.BONE_NECK] * _curr_rotations[CharacterMeshBuilder.BONE_HEAD]).get_euler() * RAD_TO_DEG
	var desired_yaw: float = clampf(yaw_deg, -34.0, 34.0) - cur_nh.y * 0.45
	var desired_pitch: float = clampf(pitch_deg, -18.0, 20.0) - cur_nh.x * 0.45
	return Vector3(
		clampf(desired_pitch, -22.0, 22.0) * eff_w,
		clampf(desired_yaw, -36.0, 36.0) * eff_w,
		0.0
	)


func _apply_foot_floor_grounding(
	m: CharacterMeshBuilder.RigMetrics,
	hips_node: Node3D,
	plant_l: float,
	plant_r: float,
	is_airborne_flight: bool,
	ik_strength: float,
	level_strength: float
) -> void:
	## Computes exact sneaker outsole lowest Y for both feet, seats hips cleanly without floor sink,
	## runs 2-bone leg IK on planted feet to lock stance shoes onto Y = 0.0 while preserving mocap
	## hip sway & torso lean, and finishes with an unconditional hardwood penetration clamp.
	var hs: float = m.h_scale
	var rest_ankle_y: float = m.joint_rest_globals[CharacterMeshBuilder.BONE_ANKLE_L].y
	var sole_y: float = -rest_ankle_y
	var foot_w: float = 0.132 * hs * 1.07 * 0.5
	var foot_l: float = 0.308 * hs * 1.05 * 0.5
	var foot_z: float = -0.058 * hs
	var hw_in: float = foot_w * 0.74
	var hl_in: float = foot_l * 0.74
	var toe_z: float = foot_z - foot_l
	var heel_z: float = foot_z + foot_l
	var mid_f_z: float = foot_z - hl_in
	var mid_b_z: float = foot_z + hl_in

	var xf_hips: Transform3D = Transform3D(Basis(hips_node.quaternion), hips_node.position)
	var xf_hip_l: Transform3D = xf_hips * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIP_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIP_L])
	var xf_knee_l: Transform3D = xf_hip_l * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_KNEE_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_L])
	var xf_ankle_l: Transform3D = xf_knee_l * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_ANKLE_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_L])

	var xf_hip_r: Transform3D = xf_hips * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIP_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIP_R])
	var xf_knee_r: Transform3D = xf_hip_r * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_KNEE_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_R])
	var xf_ankle_r: Transform3D = xf_knee_r * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_ANKLE_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_R])

	var sole_l: float = _min_sole_y_for_ankle(xf_ankle_l, sole_y, hw_in, foot_w, toe_z, heel_z, mid_f_z, mid_b_z)
	var sole_r: float = _min_sole_y_for_ankle(xf_ankle_r, sole_y, hw_in, foot_w, toe_z, heel_z, mid_f_z, mid_b_z)
	var min_sole: float = minf(sole_l, sole_r)

	# 1) Hips vertical floor seat / anti-penetration
	# When full 2-bone Leg IK is active (ik_strength -> 1.0), keep hips at their athletic/absorption
	# height so 2-bone Leg IK flexes the knees to plant the feet rather than erasing the crouch!
	var max_plant: float = maxf(plant_l, plant_r)
	var pre_seat_w: float = 1.0 if is_airborne_flight else clampf(1.0 - ik_strength, 0.0, 1.0)
	var hips_dy: float = 0.0
	if min_sole < 0.0:
		if is_airborne_flight:
			hips_dy = minf(-min_sole, 0.28 * hs)
		else:
			hips_dy = minf(-min_sole, 0.28 * hs) * pre_seat_w
	elif not is_airborne_flight and max_plant > 0.001:
		hips_dy = clampf(-min_sole, -0.22 * hs, 0.0) * clampf(max_plant, 0.0, 1.0) * pre_seat_w
	hips_node.position.y += hips_dy

	# 2) Planted-foot 2-bone Leg IK (locks BOTH planted feet flush to Y = 0.0!)
	if not is_airborne_flight and ik_strength > 0.01:
		var leg_len_max: float = (
			m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_L].length()
			+ m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_L].length()
		) * 0.985
		var eff_pl: float = clampf(plant_l * ik_strength, 0.0, 1.0)
		var eff_pr: float = clampf(plant_r * ik_strength, 0.0, 1.0)

		var tgt_l: Vector3 = Vector3(
			xf_ankle_l.origin.x,
			lerpf(xf_ankle_l.origin.y - sole_l, rest_ankle_y, level_strength),
			xf_ankle_l.origin.z
		)
		var tgt_r: Vector3 = Vector3(
			xf_ankle_r.origin.x,
			lerpf(xf_ankle_r.origin.y - sole_r, rest_ankle_y, level_strength),
			xf_ankle_r.origin.z
		)

		# Guard against hips dropping below minimum folded-leg reach & pull down if out of reach
		var min_hips_y: float = m.hip_y * 0.62
		if hips_node.position.y < min_hips_y:
			hips_dy += (min_hips_y - hips_node.position.y)
			hips_node.position.y = min_hips_y

		var extra_drop: float = 0.0
		if eff_pl > 0.40:
			var hip_l_cur: Vector3 = Vector3(xf_hip_l.origin.x, xf_hip_l.origin.y + hips_dy, xf_hip_l.origin.z)
			var d_l: float = hip_l_cur.distance_to(tgt_l)
			if d_l > leg_len_max:
				extra_drop = maxf(extra_drop, (d_l - leg_len_max) * eff_pl)
		if eff_pr > 0.40:
			var hip_r_cur: Vector3 = Vector3(xf_hip_r.origin.x, xf_hip_r.origin.y + hips_dy, xf_hip_r.origin.z)
			var d_r: float = hip_r_cur.distance_to(tgt_r)
			if d_r > leg_len_max:
				extra_drop = maxf(extra_drop, (d_r - leg_len_max) * eff_pr)
		if extra_drop > 0.001:
			hips_node.position.y -= minf(extra_drop, 0.16 * hs)

		if eff_pl > 0.05:
			_rig.solve_leg_ik_2bone(true, tgt_l, eff_pl, level_strength)
		if eff_pr > 0.05:
			_rig.solve_leg_ik_2bone(false, tgt_r, eff_pr, level_strength)

		# Sync solved leg rotations back into _curr_rotations & verify final hardwood floor clearance
		for lb: int in LEG_BONE_INDICES:
			_curr_rotations[lb] = _rig.get_joint_by_index(lb).quaternion

		var xf_h2: Transform3D = Transform3D(Basis(hips_node.quaternion), hips_node.position)
		var xf_al2: Transform3D = (
			xf_h2
			* Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIP_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIP_L])
			* Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_KNEE_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_L])
			* Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_ANKLE_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_L])
		)
		var xf_ar2: Transform3D = (
			xf_h2
			* Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIP_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIP_R])
			* Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_KNEE_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_R])
			* Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_ANKLE_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_R])
		)
		var final_min: float = minf(
			_min_sole_y_for_ankle(xf_al2, sole_y, hw_in, foot_w, toe_z, heel_z, mid_f_z, mid_b_z),
			_min_sole_y_for_ankle(xf_ar2, sole_y, hw_in, foot_w, toe_z, heel_z, mid_f_z, mid_b_z)
		)
		if final_min < 0.0:
			hips_node.position.y += minf(-final_min, 0.16 * hs)
		elif max_plant > 0.85 and final_min > 0.003:
			hips_node.position.y -= minf(final_min, 0.03 * hs)


static func _min_sole_y_for_ankle(
	xf: Transform3D,
	sy: float,
	hw_in: float,
	hw_out: float,
	toe_z: float,
	heel_z: float,
	mid_f_z: float,
	mid_b_z: float
) -> float:
	var m_y: float = (xf * Vector3(-hw_in, sy, toe_z)).y
	m_y = minf(m_y, (xf * Vector3(hw_in, sy, toe_z)).y)
	m_y = minf(m_y, (xf * Vector3(-hw_in, sy, heel_z)).y)
	m_y = minf(m_y, (xf * Vector3(hw_in, sy, heel_z)).y)
	m_y = minf(m_y, (xf * Vector3(-hw_out, sy, mid_f_z)).y)
	m_y = minf(m_y, (xf * Vector3(hw_out, sy, mid_f_z)).y)
	m_y = minf(m_y, (xf * Vector3(-hw_out, sy, mid_b_z)).y)
	m_y = minf(m_y, (xf * Vector3(hw_out, sy, mid_b_z)).y)
	return m_y


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func get_clip(clip_id: StringName) -> AnimClipData:
	_ensure_library()
	if _clip_library.has(clip_id):
		return _clip_library[clip_id]
	return null


static func get_all_canonical_clip_ids() -> Array[StringName]:
	return CANONICAL_CLIP_IDS


static func get_all_clip_ids() -> Array[StringName]:
	_ensure_library()
	var ids: Array[StringName] = []
	for id: StringName in CANONICAL_CLIP_IDS:
		ids.append(id)
	for g_id: StringName in GESTURE_VARIANT_IDS:
		ids.append(g_id)
	return ids


static func get_extended_clip_ids() -> Array[StringName]:
	_ensure_library()
	var ids: Array[StringName] = []
	for id: StringName in EXTENDED_CLIP_IDS:
		ids.append(id)
	return ids


static func get_mocap_clip_ids() -> Array[StringName]:
	return MOCAP_CLIP_IDS


static func _ensure_library() -> void:
	if not _clip_library.is_empty():
		return

	_register(_build_idle())
	_register(_build_jog())
	_register(_build_sprint())
	_register(_build_dribble(true))
	_register(_build_dribble(false))
	_register(_build_crossover())
	_register(_build_step_back())
	_register(_build_jump_shot())
	_register(_build_layup())
	_register(_build_dunk())
	_register(_build_block())
	_register(_build_steal())
	_register(_build_pass())
	_register(_build_celebrate())
	_register(_build_dejected())
	_register(_build_cutscene_gesture(&"cutscene_gesture"))
	_register(_build_gesture_nod())
	_register(_build_gesture_shrug())
	_register(_build_gesture_point())
	_register(_build_def_slide(true))
	_register(_build_def_slide(false))
	_register(_build_builder_idle())
	_register(_build_react_hair_nod())
	_register(_build_react_dribble_pop())
	_register(_build_react_kick_check())
	_load_baked_mocap_library()


static func _load_baked_mocap_library() -> void:
	for cid: StringName in MOCAP_CLIP_IDS:
		var res_path: String = "%s/%s.tres" % [MOCAP_DIR_RES, String(cid)]
		if not ResourceLoader.exists(res_path):
			continue
		var mocap: MocapClipData = ResourceLoader.load(res_path) as MocapClipData
		if mocap == null:
			push_warning("ProceduralAnimator: failed to load mocap resource %s" % res_path)
			continue
		var errs: PackedStringArray = mocap.validate()
		if not errs.is_empty():
			push_warning("ProceduralAnimator: invalid mocap '%s': %s" % [String(cid), ", ".join(errs)])
			continue
		var clip: AnimClipData = _clip_library.get(cid, null)
		if clip == null:
			clip = AnimClipData.new()
			clip.clip_id = cid
		clip.mocap_data = mocap
		clip.duration_sec = mocap.duration_sec
		clip.looping = mocap.looping
		clip.apex_time_sec = mocap.apex_time_sec
		clip.ball_mode = mocap.ball_mode
		clip.is_airborne = mocap.is_airborne
		clip.takeoff_time_sec = mocap.takeoff_time_sec
		clip.landing_time_sec = mocap.landing_time_sec
		clip.dribble_push_phase = mocap.dribble_push_phase
		clip.reference_speed_mps = mocap.reference_speed_mps
		clip.gaze_weight = mocap.gaze_weight
		_register(clip)


static func _register(clip: AnimClipData) -> void:
	var errs: PackedStringArray = clip.validate()
	assert(errs.is_empty(), "Invalid AnimClipData '%s': %s" % [String(clip.clip_id), ", ".join(errs)])
	_clip_library[clip.clip_id] = clip


static func _kf(
	t: float,
	offset: Vector3,
	rotations: Dictionary[StringName, Vector3],
	ease: int = AnimKeyframeData.EaseProfile.EASE_IN_COIL
) -> AnimKeyframeData:
	return AnimKeyframeData.create(t, offset, rotations, Vector3.ONE, Vector3.ONE, Vector3.ONE, ease)


static func _build_idle() -> AnimClipData:
	# Living 3.80s asymmetric athletic ready stance (NO 2-beat metronome!):
	# Visibly bent knees (-34..-50 deg), forward torso lean, clear lateral weight shift + pelvis tilt
	# between left & right planted legs every ~2-3s, readable chest/shoulder breathing & subtle head scan.
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"idle"
	c.duration_sec = 3.80
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.50

	var weight_left: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -15.0, -6.5),
		&"spine": Vector3(-13.0, 14.0, 7.0),
		&"neck": Vector3(5.0, 4.0, -1.5),
		&"head": Vector3(8.0, 8.0, -3.0),
		&"hip_l": Vector3(34.0, 4.0, -9.0),
		&"knee_l": Vector3(-48.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 5.0),
		&"hip_r": Vector3(18.0, -5.0, 10.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -5.0),
		&"shoulder_l": Vector3(22.0, 0.0, -18.0),
		&"elbow_l": Vector3(54.0, 0.0, 14.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(14.0, 0.0, 22.0),
		&"elbow_r": Vector3(64.0, 0.0, -14.0),
		&"wrist_r": Vector3(-10.0, 0.0, 0.0),
	}
	var knee_bounce: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -10.0, -2.5),
		&"spine": Vector3(-18.0, 10.0, 2.5),
		&"neck": Vector3(7.0, 1.0, 0.0),
		&"head": Vector3(11.0, -3.0, 2.0),
		&"hip_l": Vector3(40.0, 4.0, -10.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 5.0),
		&"hip_r": Vector3(28.0, -5.0, 11.0),
		&"knee_r": Vector3(-48.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -5.0),
		&"shoulder_l": Vector3(28.0, 0.0, -24.0),
		&"elbow_l": Vector3(66.0, 0.0, 16.0),
		&"wrist_l": Vector3(12.0, 0.0, 0.0),
		&"shoulder_r": Vector3(22.0, 0.0, 20.0),
		&"elbow_r": Vector3(58.0, 0.0, -14.0),
		&"wrist_r": Vector3(-14.0, 0.0, 0.0),
	}
	var weight_right: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 10.0, 7.0),
		&"spine": Vector3(-14.0, -11.0, -7.5),
		&"neck": Vector3(5.0, -4.0, 2.0),
		&"head": Vector3(9.0, -11.0, 4.0),
		&"hip_l": Vector3(24.0, 4.0, -10.0),
		&"knee_l": Vector3(-38.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 5.0),
		&"hip_r": Vector3(36.0, -5.0, 11.0),
		&"knee_r": Vector3(-52.0, 0.0, 0.0),
		&"ankle_r": Vector3(16.0, 0.0, -5.0),
		&"shoulder_l": Vector3(16.0, 0.0, -22.0),
		&"elbow_l": Vector3(66.0, 0.0, 14.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(26.0, 0.0, 18.0),
		&"elbow_r": Vector3(52.0, 0.0, -14.0),
		&"wrist_r": Vector3(-6.0, 0.0, 0.0),
	}
	var shoulder_roll: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -4.0, 3.0),
		&"spine": Vector3(-11.0, 6.0, -3.0),
		&"neck": Vector3(4.0, 3.0, 0.0),
		&"head": Vector3(6.0, 6.0, -2.5),
		&"hip_l": Vector3(30.0, 4.0, -9.0),
		&"knee_l": Vector3(-44.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 5.0),
		&"hip_r": Vector3(22.0, -5.0, 10.0),
		&"knee_r": Vector3(-40.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -5.0),
		&"shoulder_l": Vector3(18.0, 0.0, -14.0),
		&"elbow_l": Vector3(48.0, 0.0, 12.0),
		&"wrist_l": Vector3(4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(20.0, 0.0, 26.0),
		&"elbow_r": Vector3(70.0, 0.0, -16.0),
		&"wrist_r": Vector3(-14.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(-0.070, -0.085, 0.00), weight_left, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(1.05, Vector3(-0.025, -0.120, -0.015), knee_bounce, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(2.15, Vector3(0.075, -0.095, -0.010), weight_right, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(3.05, Vector3(0.015, -0.075, 0.005), shoulder_roll, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(3.80, Vector3(-0.070, -0.085, 0.00), weight_left, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_jog() -> AnimClipData:
	# Fluid 4-phase basketball jog (contact -> push-off -> contact -> push-off):
	# Dynamic elbow bend (58..100 deg, never rigid 90-deg sticks), clear contra-body torsion,
	# heel-to-toe ankle roll, and geometrically matched stance heights (zero grounding pop!).
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"jog"
	c.duration_sec = 0.72
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.reference_speed_mps = LOCO_JOG_REF_MPS
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.42

	var contact_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -12.0, -4.5),
		&"spine": Vector3(-13.0, 17.0, 5.0),
		&"neck": Vector3(4.0, -4.0, 0.0),
		&"head": Vector3(7.0, -5.0, -2.0),
		&"hip_l": Vector3(26.0, 0.0, -4.0),   # Planted front stance leg directly beneath COM
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 2.0),  # Heel-strike dorsiflexion
		&"hip_r": Vector3(-16.0, 0.0, 4.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),  # Swing leg folding cleanly underneath
		&"ankle_r": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-32.0, 0.0, -10.0), # Back-swing elbow opens cleanly!
		&"elbow_l": Vector3(60.0, 0.0, 8.0),
		&"wrist_l": Vector3(14.0, 0.0, 0.0),
		&"shoulder_r": Vector3(40.0, 0.0, 10.0),   # Forward-drive elbow bends tighter!
		&"elbow_r": Vector3(98.0, 0.0, -10.0),
		&"wrist_r": Vector3(-12.0, 0.0, 0.0),
	}
	var push_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, -4.0, 3.0),
		&"spine": Vector3(-10.0, 6.0, -3.0),
		&"neck": Vector3(3.0, -1.0, 0.0),
		&"head": Vector3(5.0, -2.0, 0.0),
		&"hip_l": Vector3(-24.0, 0.0, -3.0),  # Rear push-off extension
		&"knee_l": Vector3(-20.0, 0.0, 0.0),
		&"ankle_l": Vector3(-26.0, 0.0, 0.0), # Crisp toe-off plantarflexion!
		&"hip_r": Vector3(44.0, 0.0, 3.0),    # Lead knee driving up & forward
		&"knee_r": Vector3(-66.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, 0.0),
		&"shoulder_l": Vector3(10.0, 0.0, -9.0),
		&"elbow_l": Vector3(82.0, 0.0, 8.0),
		&"wrist_l": Vector3(-4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-4.0, 0.0, 9.0),
		&"elbow_r": Vector3(74.0, 0.0, -8.0),
		&"wrist_r": Vector3(6.0, 0.0, 0.0),
	}
	var contact_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, 12.0, 4.5),
		&"spine": Vector3(-13.0, -17.0, -5.0),
		&"neck": Vector3(4.0, 4.0, 0.0),
		&"head": Vector3(7.0, 5.0, 2.0),
		&"hip_r": Vector3(26.0, 0.0, 4.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -2.0),
		&"hip_l": Vector3(-16.0, 0.0, -4.0),
		&"knee_l": Vector3(-62.0, 0.0, 0.0),
		&"ankle_l": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-32.0, 0.0, 10.0),
		&"elbow_r": Vector3(60.0, 0.0, -8.0),
		&"wrist_r": Vector3(14.0, 0.0, 0.0),
		&"shoulder_l": Vector3(40.0, 0.0, -10.0),
		&"elbow_l": Vector3(98.0, 0.0, 10.0),
		&"wrist_l": Vector3(-12.0, 0.0, 0.0),
	}
	var push_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, 4.0, -3.0),
		&"spine": Vector3(-10.0, -6.0, 3.0),
		&"neck": Vector3(3.0, 1.0, 0.0),
		&"head": Vector3(5.0, 2.0, 0.0),
		&"hip_r": Vector3(-24.0, 0.0, 3.0),
		&"knee_r": Vector3(-20.0, 0.0, 0.0),
		&"ankle_r": Vector3(-26.0, 0.0, 0.0),
		&"hip_l": Vector3(44.0, 0.0, -3.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 0.0),
		&"shoulder_r": Vector3(10.0, 0.0, 9.0),
		&"elbow_r": Vector3(82.0, 0.0, -8.0),
		&"wrist_r": Vector3(-4.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-4.0, 0.0, -9.0),
		&"elbow_l": Vector3(74.0, 0.0, 8.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(-0.025, -0.048, 0.0), contact_l, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.19, Vector3(0.005, 0.026, 0.0), push_l, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.36, Vector3(0.025, -0.048, 0.0), contact_r, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.55, Vector3(-0.005, 0.026, 0.0), push_r, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.72, Vector3(-0.025, -0.048, 0.0), contact_l, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_sprint() -> AnimClipData:
	# Explosive NBA full-court sprint (0.50s cycle):
	# - Contact stance leg sits cleanly under COM -> ZERO 34cm pogo-stick grounding pop (~8-9cm athletic bob!)
	# - Dynamic elbow articulation (54 deg backswing -> 112 deg forward drive, never frozen 90-deg sticks!)
	# - Pulsing forward torso lean (-22..-31 deg), heavy contra-body torsion (hips +-16 / spine -+26 deg),
	#   head drive, and explosive heel-to-toe ankle roll (+18 -> -34 deg = 52 deg!).
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"sprint"
	c.duration_sec = 0.50
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.reference_speed_mps = LOCO_SPRINT_REF_MPS
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.36

	var contact_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -16.0, -6.5),
		&"spine": Vector3(-29.0, 26.0, 7.5),
		&"neck": Vector3(10.0, -7.0, -2.0),
		&"head": Vector3(19.0, -8.0, -3.0),
		&"hip_l": Vector3(28.0, 0.0, -4.0),   # Ground contact beneath hips (leg height ~0.84m -> zero squat drop!)
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"ankle_l": Vector3(18.0, 0.0, 2.0),  # Dorsiflexed midfoot/heel strike
		&"hip_r": Vector3(-24.0, 0.0, 4.0),   # Trailing swing leg folding tight behind glute
		&"knee_r": Vector3(-86.0, 0.0, 0.0),
		&"ankle_r": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-52.0, 0.0, -14.0), # Back-swing arm opens elbow to 54 deg!
		&"elbow_l": Vector3(54.0, 0.0, 8.0),
		&"wrist_l": Vector3(18.0, 0.0, 0.0),
		&"shoulder_r": Vector3(62.0, 0.0, 14.0),   # Forward drive arm pumps elbow tight to 112 deg!
		&"elbow_r": Vector3(112.0, 0.0, -12.0),
		&"wrist_r": Vector3(-16.0, 0.0, 0.0),
	}
	var push_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -8.0, 4.0),
		&"spine": Vector3(-22.0, 12.0, -4.5),
		&"neck": Vector3(7.0, -3.0, 1.0),
		&"head": Vector3(13.0, -3.0, 1.5),
		&"hip_l": Vector3(-34.0, 0.0, -3.0),  # Explosive rear push-off extension!
		&"knee_l": Vector3(-18.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0), # Full toe-off plantarflexion snap!
		&"hip_r": Vector3(66.0, 0.0, 3.0),    # High athletic lead knee drive!
		&"knee_r": Vector3(-76.0, 0.0, 0.0),
		&"ankle_r": Vector3(16.0, 0.0, 0.0),
		&"shoulder_l": Vector3(14.0, 0.0, -11.0),
		&"elbow_l": Vector3(88.0, 0.0, 10.0),
		&"wrist_l": Vector3(-6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-12.0, 0.0, 11.0),
		&"elbow_r": Vector3(72.0, 0.0, -9.0),
		&"wrist_r": Vector3(10.0, 0.0, 0.0),
	}
	var contact_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, 16.0, 6.5),
		&"spine": Vector3(-29.0, -26.0, -7.5),
		&"neck": Vector3(10.0, 7.0, 2.0),
		&"head": Vector3(19.0, 8.0, 3.0),
		&"hip_r": Vector3(28.0, 0.0, 4.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -2.0),
		&"hip_l": Vector3(-24.0, 0.0, -4.0),
		&"knee_l": Vector3(-86.0, 0.0, 0.0),
		&"ankle_l": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-52.0, 0.0, 14.0),
		&"elbow_r": Vector3(54.0, 0.0, -8.0),
		&"wrist_r": Vector3(18.0, 0.0, 0.0),
		&"shoulder_l": Vector3(62.0, 0.0, -14.0),
		&"elbow_l": Vector3(112.0, 0.0, 12.0),
		&"wrist_l": Vector3(-16.0, 0.0, 0.0),
	}
	var push_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, 8.0, -4.0),
		&"spine": Vector3(-22.0, -12.0, 4.5),
		&"neck": Vector3(7.0, 3.0, -1.0),
		&"head": Vector3(13.0, 3.0, -1.5),
		&"hip_r": Vector3(-34.0, 0.0, 3.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(-34.0, 0.0, 0.0),
		&"hip_l": Vector3(66.0, 0.0, -3.0),
		&"knee_l": Vector3(-76.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 0.0),
		&"shoulder_r": Vector3(14.0, 0.0, 11.0),
		&"elbow_r": Vector3(88.0, 0.0, -10.0),
		&"wrist_r": Vector3(-6.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-12.0, 0.0, -11.0),
		&"elbow_l": Vector3(72.0, 0.0, 9.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(-0.032, -0.055, 0.0), contact_l, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.13, Vector3(0.006, 0.038, 0.0), push_l, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.25, Vector3(0.032, -0.055, 0.0), contact_r, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.38, Vector3(-0.006, 0.038, 0.0), push_r, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.50, Vector3(-0.032, -0.055, 0.0), contact_l, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_dribble(is_left: bool) -> AnimClipData:
	# Curved 3D arcade-athletic dribble rhythm (0.62s cycle, synced 1:1 with BallRig floor impact at 0.31s):
	# - Deep coupled knee/hip pump (~13cm real grounded vertical bob + 11cm lateral weight sway!)
	# - Readable pelvis tilt & shoulder counter-drop, lively head rhythm, active off-arm shield pump!
	# - Clear elbow extension (78 -> 24 deg) + crisp wrist snap (+24 -> -48 deg) right ON floor push!
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dribble_l" if is_left else &"dribble_r"
	c.duration_sec = 0.62
	c.looping = true
	c.ball_mode = BallRig.MODE_DRIBBLE_L if is_left else BallRig.MODE_DRIBBLE_R
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.34
	var s: float = -1.0 if is_left else 1.0

	var pocket_catch: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, s * -16.0, s * -7.0),
		&"spine": Vector3(-12.0, s * 20.0, s * 8.0),
		&"neck": Vector3(5.0, s * -4.0, s * -1.5),
		&"head": Vector3(8.0, s * -5.0, s * -3.0),
		&"hip_l": Vector3(28.0 if not is_left else 18.0, 4.0, -11.0),
		&"knee_l": Vector3(-40.0 if not is_left else -32.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0 if not is_left else 14.0, 0.0, 5.0),
		&"hip_r": Vector3(18.0 if not is_left else 28.0, -4.0, 11.0),
		&"knee_r": Vector3(-32.0 if not is_left else -40.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0 if not is_left else 12.0, 0.0, -5.0),
		&"shoulder_l": Vector3(24.0 if is_left else 18.0, 0.0, -22.0 if is_left else -24.0),
		&"elbow_l": Vector3(78.0 if is_left else 66.0, 0.0, 14.0),
		&"wrist_l": Vector3(22.0 if is_left else 4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(24.0 if not is_left else 18.0, 0.0, 22.0 if not is_left else 24.0),
		&"elbow_r": Vector3(78.0 if not is_left else 66.0, 0.0, -14.0),
		&"wrist_r": Vector3(22.0 if not is_left else 4.0, 0.0, 0.0),
	}
	var pocket_float: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, s * -11.0, s * -10.0),
		&"spine": Vector3(-7.0, s * 15.0, s * 4.5),
		&"neck": Vector3(3.0, s * -2.0, s * -1.0),
		&"head": Vector3(4.0, s * 2.0, s * -2.0),
		&"hip_l": Vector3(20.0 if not is_left else 14.0, 4.0, -10.0),
		&"knee_l": Vector3(-28.0 if not is_left else -24.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0 if not is_left else 10.0, 0.0, 5.0),
		&"hip_r": Vector3(14.0 if not is_left else 20.0, -4.0, 10.0),
		&"knee_r": Vector3(-24.0 if not is_left else -28.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0 if not is_left else 8.0, 0.0, -5.0),
		&"shoulder_l": Vector3(16.0 if is_left else 28.0, 0.0, -28.0 if is_left else -36.0),
		&"elbow_l": Vector3(86.0 if is_left else 82.0, 0.0, 14.0),
		&"wrist_l": Vector3(28.0 if is_left else 10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(16.0 if not is_left else 28.0, 0.0, 28.0 if not is_left else 36.0),
		&"elbow_r": Vector3(86.0 if not is_left else 82.0, 0.0, -14.0),
		&"wrist_r": Vector3(28.0 if not is_left else 10.0, 0.0, 0.0),
	}
	var pound_drive: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-7.0, s * -22.0, s * 6.0),
		&"spine": Vector3(-27.0, s * 26.0, s * 13.0),
		&"neck": Vector3(10.0, s * -7.0, s * -2.5),
		&"head": Vector3(16.0, s * -10.0, s * -4.5),
		&"hip_l": Vector3(54.0 if not is_left else 44.0, 4.0, -13.0),
		&"knee_l": Vector3(-76.0 if not is_left else -68.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0 if not is_left else 22.0, 0.0, 6.0),
		&"hip_r": Vector3(44.0 if not is_left else 54.0, -4.0, 13.0),
		&"knee_r": Vector3(-68.0 if not is_left else -76.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0 if not is_left else 24.0, 0.0, -6.0),
		&"shoulder_l": Vector3(48.0 if is_left else 42.0, 0.0, -14.0 if is_left else -44.0),
		&"elbow_l": Vector3(24.0 if is_left else 94.0, 0.0, 16.0),
		&"wrist_l": Vector3(-48.0 if is_left else 10.0, 0.0, 0.0), # Crisp push-down wrist flex ON impact!
		&"shoulder_r": Vector3(48.0 if not is_left else 42.0, 0.0, 14.0 if not is_left else 44.0),
		&"elbow_r": Vector3(24.0 if not is_left else 94.0, 0.0, -16.0),
		&"wrist_r": Vector3(-48.0 if not is_left else 10.0, 0.0, 0.0),
	}
	var rebound_rise: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, s * -18.0, s * -4.0),
		&"spine": Vector3(-16.0, s * 22.0, s * 9.5),
		&"neck": Vector3(6.0, s * -5.0, s * -1.5),
		&"head": Vector3(10.0, s * -6.0, s * -3.0),
		&"hip_l": Vector3(34.0 if not is_left else 24.0, 4.0, -12.0),
		&"knee_l": Vector3(-48.0 if not is_left else -40.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0 if not is_left else 16.0, 0.0, 5.0),
		&"hip_r": Vector3(24.0 if not is_left else 34.0, -4.0, 12.0),
		&"knee_r": Vector3(-40.0 if not is_left else -48.0, 0.0, 0.0),
		&"ankle_r": Vector3(16.0 if not is_left else 14.0, 0.0, -5.0),
		&"shoulder_l": Vector3(32.0 if is_left else 24.0, 0.0, -18.0 if is_left else -30.0),
		&"elbow_l": Vector3(70.0 if is_left else 74.0, 0.0, 14.0),
		&"wrist_l": Vector3(14.0 if is_left else 6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(32.0 if not is_left else 24.0, 0.0, 18.0 if not is_left else 30.0),
		&"elbow_r": Vector3(70.0 if not is_left else 74.0, 0.0, -14.0),
		&"wrist_r": Vector3(14.0 if not is_left else 6.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(s * 0.075, -0.055, 0.02), pocket_catch, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.14, Vector3(s * 0.090, -0.045, 0.03), pocket_float, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.29, Vector3(s * -0.025, -0.175, -0.04), pound_drive, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.46, Vector3(s * 0.055, -0.080, 0.00), rebound_rise, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.62, Vector3(s * 0.075, -0.055, 0.02), pocket_catch, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_crossover() -> AnimClipData:
	# Asymmetric NBA Street / BallSZN hesitation crossover (0.90s cycle):
	# - Right->Left snappy low cross (0.00..0.42s, impact at 0.21s)
	# - Slight hesitation hang on left -> explosive Left->Right whip back (0.42..0.90s, impact at 0.66s)
	# - Unmistakable shoulder drop + head fake, deep knee compression (-82 deg), full lateral weight
	#   transfer over planted foot, and flat grounded sneakers (no hovering toe-tilt!).
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"crossover"
	c.duration_sec = 0.90
	c.looping = true
	c.ball_mode = BallRig.MODE_CROSSOVER
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.18

	var fake_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -18.0, 10.5),
		&"spine": Vector3(-20.0, 16.0, 18.0), # Hard shoulder drop fake right!
		&"neck": Vector3(6.0, -10.0, -4.0),
		&"head": Vector3(12.0, -22.0, -8.0),  # Eyes & chin sell the jab right!
		&"hip_l": Vector3(24.0, 4.0, -18.0),
		&"knee_l": Vector3(-40.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 12.0), # Cleanly planted flat (24 - 40 + 16 = 0!)
		&"hip_r": Vector3(46.0, -6.0, 20.0),  # Heavy weight loaded over planted right leg
		&"knee_r": Vector3(-70.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -12.0),
		&"shoulder_r": Vector3(28.0, 0.0, 28.0),
		&"elbow_r": Vector3(78.0, 0.0, -14.0),
		&"wrist_r": Vector3(22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(32.0, 0.0, -34.0),
		&"elbow_l": Vector3(84.0, 0.0, 18.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
	}
	var snap_cross_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-8.0, 10.0, -5.0),
		&"spine": Vector3(-34.0, -14.0, -8.0), # Low explosive drive across knees!
		&"neck": Vector3(12.0, 7.0, 2.0),
		&"head": Vector3(20.0, 10.0, 4.0),
		&"hip_l": Vector3(54.0, 2.0, -16.0),
		&"knee_l": Vector3(-84.0, 0.0, 0.0),   # Deep low crossover compression!
		&"ankle_l": Vector3(30.0, 0.0, 9.0),
		&"hip_r": Vector3(46.0, -2.0, 18.0),
		&"knee_r": Vector3(-76.0, 0.0, 0.0),
		&"ankle_r": Vector3(26.0, 0.0, -10.0),
		&"shoulder_r": Vector3(56.0, 0.0, -12.0),
		&"elbow_r": Vector3(30.0, 0.0, -22.0),
		&"wrist_r": Vector3(-52.0, 0.0, -18.0), # Violent cross-body wrist whip!
		&"shoulder_l": Vector3(46.0, 0.0, -16.0),
		&"elbow_l": Vector3(64.0, 0.0, 20.0),
		&"wrist_l": Vector3(24.0, 0.0, 0.0),
	}
	var fake_l_hesi: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, 19.0, -11.0),
		&"spine": Vector3(-18.0, -17.0, -19.0), # High-contrast hesitation shoulder fake left!
		&"neck": Vector3(6.0, 11.0, 4.5),
		&"head": Vector3(10.0, 24.0, 9.0),
		&"hip_l": Vector3(44.0, 6.0, -20.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 12.0),
		&"hip_r": Vector3(22.0, -4.0, 18.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -12.0),
		&"shoulder_l": Vector3(24.0, 0.0, -30.0),
		&"elbow_l": Vector3(82.0, 0.0, 16.0),
		&"wrist_l": Vector3(24.0, 0.0, 0.0),
		&"shoulder_r": Vector3(34.0, 0.0, 34.0),
		&"elbow_r": Vector3(84.0, 0.0, -18.0),
		&"wrist_r": Vector3(10.0, 0.0, 0.0),
	}
	var snap_cross_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-8.0, -10.0, 5.0),
		&"spine": Vector3(-34.0, 14.0, 8.0),
		&"neck": Vector3(12.0, -7.0, -2.0),
		&"head": Vector3(20.0, -10.0, -4.0),
		&"hip_l": Vector3(46.0, 2.0, -18.0),
		&"knee_l": Vector3(-76.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 10.0),
		&"hip_r": Vector3(54.0, -2.0, 16.0),
		&"knee_r": Vector3(-84.0, 0.0, 0.0),
		&"ankle_r": Vector3(30.0, 0.0, -9.0),
		&"shoulder_l": Vector3(56.0, 0.0, 12.0),
		&"elbow_l": Vector3(30.0, 0.0, 22.0),
		&"wrist_l": Vector3(-52.0, 0.0, 18.0),
		&"shoulder_r": Vector3(46.0, 0.0, 16.0),
		&"elbow_r": Vector3(64.0, 0.0, -20.0),
		&"wrist_r": Vector3(24.0, 0.0, 0.0),
	}
	var fake_l_rise: Dictionary[StringName, Vector3] = fake_l_hesi.duplicate()
	fake_l_rise[&"hips"] = Vector3(-1.0, 22.0, -13.0)
	fake_l_rise[&"spine"] = Vector3(-11.0, -21.0, -22.0) # Expressive hesitation chest rise & shoulder sell!
	fake_l_rise[&"head"] = Vector3(6.0, 28.0, 11.0)
	fake_l_rise[&"hip_l"] = Vector3(34.0, 6.0, -19.0)
	fake_l_rise[&"knee_l"] = Vector3(-50.0, 0.0, 0.0)
	fake_l_rise[&"ankle_l"] = Vector3(16.0, 0.0, 12.0)
	fake_l_rise[&"shoulder_r"] = Vector3(22.0, 0.0, 42.0)
	fake_l_rise[&"elbow_r"] = Vector3(70.0, 0.0, -20.0)
	c.keyframes = [
		_kf(0.00, Vector3(0.20, -0.10, 0.02), fake_r, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.21, Vector3(-0.03, -0.23, -0.06), snap_cross_l, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.40, Vector3(-0.19, -0.11, 0.01), fake_l_hesi, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.51, Vector3(-0.24, -0.06, 0.03), fake_l_rise, AnimKeyframeData.EaseProfile.HANG_APEX), # Rising hesitation sell!
		_kf(0.67, Vector3(0.03, -0.23, -0.06), snap_cross_r, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.90, Vector3(0.20, -0.10, 0.02), fake_r, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_step_back() -> AnimClipData:
	# Hard downhill jab-drive -> explosive push-off separation hop -> balanced gather -> step-back jumper (zero stretch!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"step_back"
	c.duration_sec = 0.96
	c.looping = true
	c.apex_time_sec = 0.64
	c.ball_mode = BallRig.MODE_SHOT
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.45

	var jab_drive: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -14.0, 4.0),
		&"spine": Vector3(-26.0, 12.0, 5.0),
		&"head": Vector3(18.0, 4.0, -2.0),
		&"hip_l": Vector3(56.0, 4.0, -9.0),
		&"knee_l": Vector3(-72.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 4.0),
		&"hip_r": Vector3(-22.0, 0.0, 9.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(-26.0, 0.0, -4.0),
		&"shoulder_l": Vector3(38.0, 0.0, -14.0),
		&"elbow_l": Vector3(76.0, 0.0, 14.0),
		&"shoulder_r": Vector3(44.0, 0.0, 12.0),
		&"elbow_r": Vector3(84.0, 0.0, -12.0),
	}
	var sep_hop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(2.0, -10.0, -3.0),
		&"spine": Vector3(4.0, 6.0, 2.0),
		&"head": Vector3(-2.0, 4.0, 0.0),
		&"hip_l": Vector3(30.0, 0.0, -12.0),
		&"knee_l": Vector3(-44.0, 0.0, 0.0),
		&"ankle_l": Vector3(-24.0, 0.0, 4.0),
		&"hip_r": Vector3(16.0, 0.0, 12.0),
		&"knee_r": Vector3(-30.0, 0.0, 0.0),
		&"ankle_r": Vector3(-18.0, 0.0, -4.0),
		&"shoulder_l": Vector3(82.0, 0.0, -10.0),
		&"elbow_l": Vector3(68.0, 0.0, 16.0),
		&"shoulder_r": Vector3(96.0, 0.0, 6.0),
		&"elbow_r": Vector3(76.0, 0.0, -8.0),
	}
	var brake_plant: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -12.0, 0.0),
		&"spine": Vector3(-14.0, 8.0, 0.0),
		&"head": Vector3(10.0, 4.0, 0.0),
		&"hip_l": Vector3(44.0, 0.0, -11.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 4.0),
		&"hip_r": Vector3(36.0, 0.0, 11.0),
		&"knee_r": Vector3(-60.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -4.0),
		&"shoulder_l": Vector3(94.0, 0.0, -10.0),
		&"elbow_l": Vector3(66.0, 0.0, 14.0),
		&"shoulder_r": Vector3(114.0, 0.0, 5.0),
		&"elbow_r": Vector3(70.0, 0.0, -6.0),
		&"wrist_r": Vector3(32.0, 0.0, 0.0),
	}
	var release_fade: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(5.0, -13.0, 0.0),
		&"spine": Vector3(9.0, 6.0, 0.0),
		&"head": Vector3(-6.0, 6.0, 0.0),
		&"hip_l": Vector3(14.0, 0.0, -8.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"ankle_l": Vector3(-30.0, 0.0, 0.0),
		&"hip_r": Vector3(26.0, 0.0, 7.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(-32.0, 0.0, 0.0),
		&"shoulder_l": Vector3(88.0, 0.0, -26.0), # Guide hand peels cleanly away!
		&"elbow_l": Vector3(50.0, 0.0, 14.0),
		&"shoulder_r": Vector3(148.0, 0.0, 4.0),
		&"elbow_r": Vector3(16.0, 0.0, 0.0),
		&"wrist_r": Vector3(-72.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.16, -0.22), jab_drive, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.26, Vector3(0.0, 0.14, 0.10), sep_hop, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.44, Vector3(0.0, -0.14, 0.28), brake_plant, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.64, Vector3(0.0, 0.38, 0.34), release_fade, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.96, Vector3(0.0, -0.14, -0.16), jab_drive, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_jump_shot() -> AnimClipData:
	# Full-body NBA arcade-athletic jump shot (~0.96s total, EXACT 0.550s release apex locked!):
	# - Deep knee/hip load dip (ball drops into low shooting-side pocket)
	# - Tucked-elbow gather up shooting side -> explosive triple-extension toe-off (-34 deg ankles)
	# - Seamless IK fade-out before 0.550s -> crisp apex release with HELD -74 deg gooseneck wrist snap
	#   and guide hand peeling cleanly aside (ZERO twin vertical goalpost sticks, ZERO 1-frame snap!)
	# - Gravity-true descent -> cushioned knee-absorbing landing (-68 deg) -> athletic settle.
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"jump_shot"
	c.duration_sec = 0.96
	c.looping = true
	c.apex_time_sec = JUMP_SHOT_APEX_SEC
	c.ball_mode = BallRig.MODE_SHOT
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.40

	var catch_ready: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -12.0, 0.0),
		&"spine": Vector3(-11.0, 7.0, 0.0),
		&"neck": Vector3(4.0, 3.0, 0.0),
		&"head": Vector3(7.0, 4.0, 0.0),
		&"hip_l": Vector3(24.0, 3.0, -8.0),
		&"knee_l": Vector3(-38.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 4.0),
		&"hip_r": Vector3(30.0, -4.0, 8.0),
		&"knee_r": Vector3(-44.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -4.0),
		&"shoulder_l": Vector3(34.0, 0.0, -14.0),
		&"elbow_l": Vector3(76.0, 0.0, 14.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(36.0, 0.0, 10.0),
		&"elbow_r": Vector3(84.0, 0.0, -10.0),
		&"wrist_r": Vector3(16.0, 0.0, 0.0),
	}
	var load_dip: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -15.0, -2.0),
		&"spine": Vector3(-22.0, 9.0, 2.0),
		&"neck": Vector3(8.0, 3.0, 0.0),
		&"head": Vector3(13.0, 5.0, 0.0),
		&"hip_l": Vector3(52.0, 3.0, -9.0),
		&"knee_l": Vector3(-78.0, 0.0, 0.0),  # Unmistakable deep knee load!
		&"ankle_l": Vector3(26.0, 0.0, 4.0),
		&"hip_r": Vector3(56.0, -4.0, 9.0),
		&"knee_r": Vector3(-82.0, 0.0, 0.0),
		&"ankle_r": Vector3(26.0, 0.0, -4.0),
		&"shoulder_l": Vector3(44.0, 0.0, -12.0),
		&"elbow_l": Vector3(88.0, 0.0, 16.0),
		&"wrist_l": Vector3(12.0, 0.0, 0.0),
		&"shoulder_r": Vector3(48.0, 0.0, 6.0), # Ball dipped low into shooting-side hip/rib pocket!
		&"elbow_r": Vector3(96.0, 0.0, -8.0),
		&"wrist_r": Vector3(34.0, 0.0, 0.0),
	}
	var gather_launch: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(2.0, -13.0, 0.0),
		&"spine": Vector3(2.0, 6.0, 0.0),
		&"neck": Vector3(-1.0, 3.0, 0.0),
		&"head": Vector3(-3.0, 4.0, 0.0),
		&"hip_l": Vector3(6.0, 0.0, -5.0),
		&"knee_l": Vector3(-12.0, 0.0, 0.0),
		&"ankle_l": Vector3(-32.0, 0.0, 0.0), # Explosive triple-extension toe-off!
		&"hip_r": Vector3(14.0, 0.0, 5.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(-32.0, 0.0, 0.0),
		&"shoulder_l": Vector3(106.0, 0.0, -12.0),
		&"elbow_l": Vector3(66.0, 0.0, 16.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(126.0, 0.0, 4.0), # Tucked shooting elbow driving straight up!
		&"elbow_r": Vector3(76.0, 0.0, -4.0),
		&"wrist_r": Vector3(36.0, 0.0, 0.0),     # Wrist cocked back ready to snap!
	}
	var high_gather: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(4.0, -14.0, 0.0),
		&"spine": Vector3(5.0, 6.0, 0.0),
		&"neck": Vector3(-2.0, 3.0, 0.0),
		&"head": Vector3(-5.0, 5.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -5.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0),
		&"hip_r": Vector3(20.0, 0.0, 6.0),   # Natural athletic shooting-side forward sway!
		&"knee_r": Vector3(-20.0, 0.0, 0.0),
		&"ankle_r": Vector3(-34.0, 0.0, 0.0),
		&"shoulder_l": Vector3(96.0, 0.0, -22.0), # Guide hand starting to peel off side!
		&"elbow_l": Vector3(56.0, 0.0, 14.0),
		&"wrist_l": Vector3(4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(138.0, 0.0, 4.0),
		&"elbow_r": Vector3(50.0, 0.0, -2.0),
		&"wrist_r": Vector3(28.0, 0.0, 0.0),
	}
	var apex_release: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(5.0, -14.0, 0.0),
		&"spine": Vector3(7.0, 6.0, 0.0),
		&"neck": Vector3(-3.0, 3.0, 0.0),
		&"head": Vector3(-6.0, 5.0, 0.0),
		&"hip_l": Vector3(12.0, 0.0, -6.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0),
		&"hip_r": Vector3(24.0, 0.0, 6.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(-34.0, 0.0, 0.0),
		&"shoulder_l": Vector3(72.0, 0.0, -34.0), # Guide hand peeled cleanly aside at shoulder/cheek level!
		&"elbow_l": Vector3(58.0, 0.0, 16.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(152.0, 0.0, 5.0),  # Smooth high extension aligned with release_local!
		&"elbow_r": Vector3(14.0, 0.0, 0.0),
		&"wrist_r": Vector3(-76.0, 0.0, 0.0),     # Crisp gooseneck wrist snap & hold!
	}
	var descent_hold: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(2.0, -12.0, 0.0),
		&"spine": Vector3(3.0, 6.0, 0.0),
		&"neck": Vector3(-1.0, 3.0, 0.0),
		&"head": Vector3(-3.0, 4.0, 0.0),
		&"hip_l": Vector3(18.0, 0.0, -7.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(-10.0, 0.0, 0.0),
		&"hip_r": Vector3(24.0, 0.0, 7.0),
		&"knee_r": Vector3(-28.0, 0.0, 0.0),
		&"ankle_r": Vector3(-10.0, 0.0, 0.0),
		&"shoulder_l": Vector3(48.0, 0.0, -28.0), # Guide arm lowers cleanly to side
		&"elbow_l": Vector3(58.0, 0.0, 14.0),
		&"wrist_l": Vector3(4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(142.0, 0.0, 6.0),  # Holding high gooseneck through descent!
		&"elbow_r": Vector3(16.0, 0.0, 0.0),
		&"wrist_r": Vector3(-76.0, 0.0, 0.0),
	}
	var land_absorb: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -11.0, 0.0),
		&"spine": Vector3(-18.0, 7.0, 0.0),
		&"neck": Vector3(6.0, 2.0, 0.0),
		&"head": Vector3(11.0, 4.0, 0.0),
		&"hip_l": Vector3(44.0, 3.0, -9.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),  # Cushioned knee-absorbing landing!
		&"ankle_l": Vector3(24.0, 0.0, 4.0),
		&"hip_r": Vector3(48.0, -3.0, 9.0),
		&"knee_r": Vector3(-70.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -4.0),
		&"shoulder_l": Vector3(34.0, 0.0, -20.0),
		&"elbow_l": Vector3(64.0, 0.0, 14.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(72.0, 0.0, 16.0), # Lowers cleanly outside torso (never across face!)
		&"elbow_r": Vector3(42.0, 0.0, -6.0),
		&"wrist_r": Vector3(-34.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.07, 0.0), catch_ready, AnimKeyframeData.EaseProfile.LINEAR),
		_kf(0.15, Vector3(0.0, -0.19, 0.02), load_dip, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.33, Vector3(0.0, 0.28, -0.02), gather_launch, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.45, Vector3(0.0, 0.47, -0.03), high_gather, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.55, Vector3(0.0, 0.55, -0.04), apex_release, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.73, Vector3(0.0, 0.20, -0.03), descent_hold, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.84, Vector3(0.0, -0.15, 0.0), land_absorb, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.96, Vector3(0.0, -0.07, 0.0), catch_ready, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_layup() -> AnimClipData:
	# Penultimate gather stride -> explosive left-foot launch + driving right knee -> high finger-roll -> cushioned land (zero stretch!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"layup"
	c.duration_sec = 1.08
	c.looping = true
	c.apex_time_sec = 0.54
	c.ball_mode = BallRig.MODE_LAYUP
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.45

	var gather: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -14.0, 3.0),
		&"spine": Vector3(-20.0, 18.0, -3.0),
		&"head": Vector3(14.0, -4.0, 0.0),
		&"hip_l": Vector3(48.0, 0.0, -6.0),
		&"knee_l": Vector3(-70.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 2.0),
		&"hip_r": Vector3(-18.0, 0.0, 6.0),
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"ankle_r": Vector3(-24.0, 0.0, 0.0),
		&"shoulder_r": Vector3(56.0, 0.0, 12.0),
		&"elbow_r": Vector3(92.0, 0.0, -10.0),
		&"shoulder_l": Vector3(40.0, 0.0, -14.0),
		&"elbow_l": Vector3(76.0, 0.0, 10.0),
	}
	var takeoff: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 8.0, -4.0),
		&"spine": Vector3(2.0, -10.0, -4.0),
		&"head": Vector3(-6.0, 6.0, 0.0),
		&"hip_r": Vector3(68.0, 0.0, 6.0),
		&"knee_r": Vector3(-94.0, 0.0, 0.0),
		&"ankle_r": Vector3(-14.0, 0.0, 0.0),
		&"hip_l": Vector3(-16.0, 0.0, -4.0),
		&"knee_l": Vector3(-12.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0),
		&"shoulder_r": Vector3(132.0, 0.0, 10.0),
		&"elbow_r": Vector3(48.0, 0.0, -6.0),
		&"shoulder_l": Vector3(32.0, 0.0, -28.0),
		&"elbow_l": Vector3(60.0, 0.0, 12.0),
	}
	var finger_roll: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(4.0, 14.0, -5.0),
		&"spine": Vector3(9.0, -20.0, -6.0),
		&"head": Vector3(-14.0, 12.0, 0.0),
		&"hip_r": Vector3(78.0, 0.0, 6.0),
		&"knee_r": Vector3(-96.0, 0.0, 0.0),
		&"ankle_r": Vector3(-20.0, 0.0, 0.0),
		&"hip_l": Vector3(-14.0, 0.0, -4.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0),
		&"shoulder_r": Vector3(168.0, 0.0, 8.0),
		&"elbow_r": Vector3(10.0, 0.0, 0.0),
		&"wrist_r": Vector3(38.0, 0.0, 0.0),
		&"shoulder_l": Vector3(22.0, 0.0, -36.0),
		&"elbow_l": Vector3(52.0, 0.0, 12.0),
	}
	var land_cushion: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 6.0, 2.0),
		&"spine": Vector3(-18.0, -8.0, 2.0),
		&"head": Vector3(12.0, 4.0, 0.0),
		&"hip_l": Vector3(42.0, 0.0, -8.0),
		&"knee_l": Vector3(-68.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 4.0),
		&"hip_r": Vector3(34.0, 0.0, 8.0),
		&"knee_r": Vector3(-58.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -4.0),
		&"shoulder_r": Vector3(68.0, 0.0, 18.0),
		&"elbow_r": Vector3(54.0, 0.0, -10.0),
		&"shoulder_l": Vector3(26.0, 0.0, -24.0),
		&"elbow_l": Vector3(56.0, 0.0, 10.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.14, 0.14), gather, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.24, Vector3(0.0, 0.22, 0.0), takeoff, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.54, Vector3(0.0, 0.60, -0.14), finger_roll, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.84, Vector3(0.0, -0.14, -0.12), land_cushion, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(1.08, Vector3(0.0, -0.14, 0.14), gather, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_dunk() -> AnimClipData:
	# Explosive vertical launch + tomahawk cock-back -> violent flush -> heavy cushion landing (zero stretch!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dunk"
	c.duration_sec = 1.20
	c.looping = true
	c.apex_time_sec = 0.60
	c.ball_mode = BallRig.MODE_DUNK
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.40

	var crouch: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -10.0, 0.0),
		&"spine": Vector3(-26.0, 12.0, 0.0),
		&"head": Vector3(18.0, -4.0, 0.0),
		&"hip_l": Vector3(60.0, 0.0, -10.0),
		&"knee_l": Vector3(-90.0, 0.0, 0.0),
		&"ankle_l": Vector3(28.0, 0.0, 4.0),
		&"hip_r": Vector3(50.0, 0.0, 10.0),
		&"knee_r": Vector3(-82.0, 0.0, 0.0),
		&"ankle_r": Vector3(26.0, 0.0, -4.0),
		&"shoulder_r": Vector3(34.0, 0.0, 20.0),
		&"elbow_r": Vector3(76.0, 0.0, -10.0),
		&"shoulder_l": Vector3(22.0, 0.0, -26.0),
		&"elbow_l": Vector3(64.0, 0.0, 10.0),
	}
	var cock_back: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(6.0, 14.0, -6.0),
		&"spine": Vector3(20.0, -26.0, -8.0),
		&"head": Vector3(-16.0, 18.0, 0.0),
		&"hip_l": Vector3(-18.0, 0.0, -8.0),
		&"knee_l": Vector3(-58.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0),
		&"hip_r": Vector3(44.0, 0.0, 8.0),
		&"knee_r": Vector3(-84.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_r": Vector3(204.0, 0.0, 22.0),
		&"elbow_r": Vector3(48.0, 0.0, -10.0),
		&"wrist_r": Vector3(26.0, 0.0, 0.0),
		&"shoulder_l": Vector3(52.0, 0.0, -50.0),
		&"elbow_l": Vector3(44.0, 0.0, 14.0),
	}
	var slam_flush: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -10.0, 4.0),
		&"spine": Vector3(-22.0, 18.0, 6.0),
		&"head": Vector3(12.0, -10.0, 0.0),
		&"hip_l": Vector3(30.0, 0.0, -8.0),
		&"knee_l": Vector3(-44.0, 0.0, 0.0),
		&"ankle_l": Vector3(-24.0, 0.0, 0.0),
		&"hip_r": Vector3(36.0, 0.0, 8.0),
		&"knee_r": Vector3(-48.0, 0.0, 0.0),
		&"ankle_r": Vector3(-24.0, 0.0, 0.0),
		&"shoulder_r": Vector3(134.0, 0.0, 8.0),
		&"elbow_r": Vector3(14.0, 0.0, 0.0),
		&"wrist_r": Vector3(-72.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-32.0, 0.0, -38.0),
		&"elbow_l": Vector3(48.0, 0.0, 8.0),
	}
	var heavy_land: Dictionary[StringName, Vector3] = crouch.duplicate()
	heavy_land[&"hip_l"] = Vector3(54.0, 0.0, -12.0)
	heavy_land[&"knee_l"] = Vector3(-86.0, 0.0, 0.0)
	heavy_land[&"hip_r"] = Vector3(58.0, 0.0, 12.0)
	heavy_land[&"knee_r"] = Vector3(-88.0, 0.0, 0.0)
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.22, 0.16), crouch, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.36, Vector3(0.0, 0.70, 0.0), cock_back, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.60, Vector3(0.0, 0.76, -0.14), slam_flush, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.92, Vector3(0.0, -0.20, -0.10), heavy_land, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(1.20, Vector3(0.0, -0.22, 0.16), crouch, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_block() -> AnimClipData:
	# Crisp rim-protector vertical block (100% Vector3.ONE bone scale — ZERO stretching!):
	# - Deep two-foot load dip with arms swung back to load vertical jump
	# - Explosive +0.54m vertical leap: high swatting right arm reaching skyward while off-arm
	#   balances out-and-bent at chest/shoulder height (clean asymmetric NBA silhouette!)
	# - Hard downward swat chop + wrist flick -> cushioned knee-absorbing landing -> ready stance.
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"block"
	c.duration_sec = 1.04
	c.looping = true
	c.apex_time_sec = 0.42
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.38

	var ready_def: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -12.0, -2.0),
		&"spine": Vector3(-17.0, 12.0, 2.0),
		&"neck": Vector3(5.0, -2.0, 0.0),
		&"head": Vector3(11.0, 0.0, 0.0),
		&"hip_l": Vector3(38.0, 3.0, -12.0),
		&"knee_l": Vector3(-58.0, 0.0, 0.0),
		&"ankle_l": Vector3(20.0, 0.0, 5.0),
		&"hip_r": Vector3(28.0, -4.0, 12.0),
		&"knee_r": Vector3(-50.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -5.0),
		&"shoulder_l": Vector3(28.0, 0.0, -32.0),
		&"elbow_l": Vector3(68.0, 0.0, 14.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(34.0, 0.0, 28.0),
		&"elbow_r": Vector3(72.0, 0.0, -14.0),
		&"wrist_r": Vector3(8.0, 0.0, 0.0),
	}
	var coil_dip: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-7.0, 10.0, 2.0),
		&"spine": Vector3(-28.0, -12.0, -2.0),
		&"neck": Vector3(8.0, 3.0, 0.0),
		&"head": Vector3(18.0, 4.0, 0.0),
		&"hip_l": Vector3(58.0, 2.0, -12.0),
		&"knee_l": Vector3(-88.0, 0.0, 0.0),  # Deep athletic coil replaces cartoon squash!
		&"ankle_l": Vector3(30.0, 0.0, 5.0),
		&"hip_r": Vector3(52.0, -2.0, 12.0),
		&"knee_r": Vector3(-84.0, 0.0, 0.0),
		&"ankle_r": Vector3(30.0, 0.0, -5.0),
		&"shoulder_l": Vector3(-32.0, 0.0, -24.0), # Counter-movement arm swing back
		&"elbow_l": Vector3(76.0, 0.0, 10.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-36.0, 0.0, 24.0),
		&"elbow_r": Vector3(80.0, 0.0, -10.0),
		&"wrist_r": Vector3(10.0, 0.0, 0.0),
	}
	var swat_peak: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(4.0, -14.0, -4.0),
		&"spine": Vector3(10.0, 18.0, -7.0),  # Shoulder reaches tall into block without any mesh stretch!
		&"neck": Vector3(-4.0, -4.0, 2.0),
		&"head": Vector3(-14.0, -6.0, 3.0),
		&"hip_l": Vector3(8.0, 0.0, -6.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0), # Full explosive toe-off!
		&"hip_r": Vector3(28.0, 0.0, 7.0),    # Asymmetric knee tuck in mid-air
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_r": Vector3(172.0, 0.0, 10.0), # High sky-reaching swat arm!
		&"elbow_r": Vector3(12.0, 0.0, 0.0),
		&"wrist_r": Vector3(12.0, 0.0, 0.0),
		&"shoulder_l": Vector3(48.0, 0.0, -46.0), # Off-arm balanced out-and-bent at chest height!
		&"elbow_l": Vector3(64.0, 0.0, 14.0),
		&"wrist_l": Vector3(-8.0, 0.0, 0.0),
	}
	var swat_chop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, 12.0, 4.0),
		&"spine": Vector3(-10.0, -16.0, 6.0),
		&"neck": Vector3(3.0, 4.0, -2.0),
		&"head": Vector3(6.0, 6.0, -2.0),
		&"hip_l": Vector3(18.0, 0.0, -7.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(-16.0, 0.0, 0.0),
		&"hip_r": Vector3(22.0, 0.0, 7.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_r": Vector3(118.0, 0.0, -16.0), # Crisp downward block chop across!
		&"elbow_r": Vector3(24.0, 0.0, -6.0),
		&"wrist_r": Vector3(-64.0, 0.0, 0.0),
		&"shoulder_l": Vector3(24.0, 0.0, -42.0),
		&"elbow_l": Vector3(72.0, 0.0, 12.0),
		&"wrist_l": Vector3(-10.0, 0.0, 0.0),
	}
	var land_absorb: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -6.0, 0.0),
		&"spine": Vector3(-22.0, 8.0, 0.0),
		&"neck": Vector3(6.0, -2.0, 0.0),
		&"head": Vector3(15.0, -2.0, 0.0),
		&"hip_l": Vector3(50.0, 2.0, -12.0),
		&"knee_l": Vector3(-78.0, 0.0, 0.0),
		&"ankle_l": Vector3(28.0, 0.0, 5.0),
		&"hip_r": Vector3(44.0, -2.0, 12.0),
		&"knee_r": Vector3(-74.0, 0.0, 0.0),
		&"ankle_r": Vector3(28.0, 0.0, -5.0),
		&"shoulder_l": Vector3(32.0, 0.0, -34.0),
		&"elbow_l": Vector3(64.0, 0.0, 14.0),
		&"shoulder_r": Vector3(62.0, 0.0, 24.0),
		&"elbow_r": Vector3(52.0, 0.0, -10.0),
		&"wrist_r": Vector3(-18.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.10, 0.0), ready_def, AnimKeyframeData.EaseProfile.LINEAR),
		_kf(0.18, Vector3(0.0, -0.22, 0.04), coil_dip, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.42, Vector3(0.0, 0.54, -0.06), swat_peak, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.58, Vector3(0.0, 0.36, -0.08), swat_chop, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.84, Vector3(0.0, -0.20, -0.02), land_absorb, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(1.04, Vector3(0.0, -0.10, 0.0), ready_def, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_steal() -> AnimClipData:
	# Low wide defensive crouch -> explosive directional lunge & clean poke-swipe -> whip recoil -> recover
	# (100% Vector3.ONE bone scale — ZERO stretching or arm/torso shear!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"steal"
	c.duration_sec = 0.84
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.38

	var def_stance: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -12.0, 2.0),
		&"spine": Vector3(-22.0, 12.0, -2.0),
		&"neck": Vector3(6.0, 0.0, 0.0),
		&"head": Vector3(16.0, 0.0, 0.0),
		&"hip_l": Vector3(46.0, 4.0, -18.0),
		&"knee_l": Vector3(-70.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 9.0),
		&"hip_r": Vector3(36.0, -6.0, 20.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -10.0),
		&"shoulder_l": Vector3(34.0, 0.0, -44.0),
		&"elbow_l": Vector3(62.0, 0.0, 14.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(26.0, 0.0, 42.0),
		&"elbow_r": Vector3(68.0, 0.0, -14.0),
		&"wrist_r": Vector3(10.0, 0.0, 0.0),
	}
	var lunge_reach: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, 22.0, -8.0),
		&"spine": Vector3(-32.0, 28.0, -9.0), # Clean athletic rotational reach — zero mesh distortion!
		&"neck": Vector3(10.0, -14.0, 3.0),
		&"head": Vector3(22.0, -22.0, 5.0),
		&"hip_l": Vector3(60.0, 4.0, -16.0),  # Deep front-foot lunge plant
		&"knee_l": Vector3(-84.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 8.0),
		&"hip_r": Vector3(-18.0, 0.0, 26.0),  # Trail leg drives hard off ball of foot
		&"knee_r": Vector3(-26.0, 0.0, 0.0),
		&"ankle_r": Vector3(-24.0, 0.0, -12.0),
		&"shoulder_r": Vector3(98.0, 0.0, -20.0), # Crisp directional poke-swipe reach (natural bent elbow!)
		&"elbow_r": Vector3(18.0, 0.0, -6.0),
		&"wrist_r": Vector3(-48.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-28.0, 0.0, -48.0), # Off-arm counter-balances behind hip
		&"elbow_l": Vector3(58.0, 0.0, 14.0),
		&"wrist_l": Vector3(12.0, 0.0, 0.0),
	}
	var swipe_follow: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 6.0, -3.0),
		&"spine": Vector3(-25.0, -16.0, 4.0),
		&"neck": Vector3(8.0, 6.0, 0.0),
		&"head": Vector3(18.0, 10.0, 0.0),
		&"hip_l": Vector3(50.0, 2.0, -18.0),
		&"knee_l": Vector3(-74.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 8.0),
		&"hip_r": Vector3(16.0, -2.0, 22.0),
		&"knee_r": Vector3(-44.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -10.0),
		&"shoulder_r": Vector3(58.0, 0.0, 32.0),
		&"elbow_r": Vector3(52.0, 0.0, -18.0),
		&"wrist_r": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(16.0, 0.0, -46.0),
		&"elbow_l": Vector3(64.0, 0.0, 14.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
	}
	var reset_coil: Dictionary[StringName, Vector3] = def_stance.duplicate()
	reset_coil[&"hips"] = Vector3(-6.0, -16.0, 5.0)
	reset_coil[&"spine"] = Vector3(-25.0, 16.0, -4.0)
	reset_coil[&"shoulder_l"] = Vector3(38.0, 0.0, -50.0)
	reset_coil[&"shoulder_r"] = Vector3(30.0, 0.0, 48.0)
	c.duration_sec = 0.76
	c.keyframes = [
		_kf(0.00, Vector3(0.04, -0.17, 0.02), def_stance, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.20, Vector3(-0.20, -0.22, -0.22), lunge_reach, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.40, Vector3(-0.12, -0.19, -0.14), swipe_follow, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.58, Vector3(0.07, -0.19, 0.03), reset_coil, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.76, Vector3(0.04, -0.17, 0.02), def_stance, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_pass() -> AnimClipData:
	# Staggered triple-threat chest/push pass: load -> explosive lead step-in + whippy thumbs-down snap -> recover
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"pass"
	c.duration_sec = 0.76
	c.looping = true
	c.ball_mode = BallRig.MODE_PASS
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.45

	var load_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -10.0, 0.0),
		&"spine": Vector3(-10.0, 10.0, 0.0),
		&"head": Vector3(6.0, 0.0, 0.0),
		&"hip_l": Vector3(26.0, 2.0, -8.0),
		&"knee_l": Vector3(-46.0, 0.0, 0.0),
		&"ankle_l": Vector3(18.0, 0.0, 3.0),
		&"hip_r": Vector3(16.0, -3.0, 8.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -3.0),
		&"shoulder_l": Vector3(44.0, 0.0, -14.0),
		&"elbow_l": Vector3(88.0, 0.0, 18.0),
		&"wrist_l": Vector3(24.0, 0.0, 0.0),
		&"shoulder_r": Vector3(44.0, 0.0, 14.0),
		&"elbow_r": Vector3(88.0, 0.0, -18.0),
		&"wrist_r": Vector3(24.0, 0.0, 0.0),
	}
	var push_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 12.0, 0.0),
		&"spine": Vector3(-19.0, -10.0, 0.0),
		&"head": Vector3(13.0, 0.0, 0.0),
		&"hip_l": Vector3(48.0, 0.0, -8.0),
		&"knee_l": Vector3(-60.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 3.0),
		&"hip_r": Vector3(-18.0, 0.0, 8.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(-24.0, 0.0, -3.0),
		&"shoulder_l": Vector3(96.0, 0.0, -6.0),
		&"elbow_l": Vector3(14.0, 0.0, 0.0),
		&"wrist_l": Vector3(-56.0, 0.0, -28.0),
		&"shoulder_r": Vector3(96.0, 0.0, 6.0),
		&"elbow_r": Vector3(14.0, 0.0, 0.0),
		&"wrist_r": Vector3(-56.0, 0.0, 28.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.09, 0.04), load_p, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.30, Vector3(0.0, -0.11, -0.18), push_p, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.48, Vector3(0.0, -0.10, -0.14), push_p, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.76, Vector3(0.0, -0.09, 0.04), load_p, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_celebrate() -> AnimClipData:
	# Energetic swagger victory hop + fist-pump downbeat + hype punch (zero bone stretching!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"celebrate"
	c.duration_sec = 1.24
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.35

	var coil_bounce: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -12.0, -2.0),
		&"spine": Vector3(-11.0, 10.0, 2.0),
		&"head": Vector3(6.0, 8.0, -6.0),
		&"hip_l": Vector3(40.0, 2.0, -10.0),
		&"knee_l": Vector3(-64.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 4.0),
		&"hip_r": Vector3(32.0, -4.0, 10.0),
		&"knee_r": Vector3(-56.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -4.0),
		&"shoulder_l": Vector3(32.0, 0.0, -30.0),
		&"elbow_l": Vector3(110.0, 0.0, 12.0),
		&"shoulder_r": Vector3(36.0, 0.0, 30.0),
		&"elbow_r": Vector3(110.0, 0.0, -12.0),
	}
	var victory_v_hop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(3.0, 10.0, 0.0),
		&"spine": Vector3(13.0, -8.0, 0.0),
		&"head": Vector3(-16.0, -4.0, 8.0),
		&"hip_l": Vector3(16.0, 0.0, -12.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(-28.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 12.0),
		&"knee_r": Vector3(-20.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(156.0, 0.0, -32.0),
		&"elbow_l": Vector3(22.0, 0.0, 6.0),
		&"shoulder_r": Vector3(162.0, 0.0, 32.0),
		&"elbow_r": Vector3(18.0, 0.0, -6.0),
	}
	var fist_pump_down: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -12.0, -4.0),
		&"spine": Vector3(-14.0, 10.0, 4.0),
		&"head": Vector3(6.0, 10.0, -8.0),
		&"hip_l": Vector3(44.0, 0.0, -12.0),
		&"knee_l": Vector3(-70.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 4.0),
		&"hip_r": Vector3(36.0, 0.0, 12.0),
		&"knee_r": Vector3(-60.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -4.0),
		&"shoulder_l": Vector3(54.0, 0.0, -46.0),
		&"elbow_l": Vector3(114.0, 0.0, 18.0),
		&"shoulder_r": Vector3(58.0, 0.0, 46.0),
		&"elbow_r": Vector3(114.0, 0.0, -18.0),
	}
	var hype_punch_hop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(2.0, 12.0, 4.0),
		&"spine": Vector3(10.0, -12.0, -4.0),
		&"head": Vector3(-14.0, 8.0, -8.0),
		&"hip_l": Vector3(24.0, 0.0, -10.0),
		&"knee_l": Vector3(-40.0, 0.0, 0.0),
		&"ankle_l": Vector3(-24.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 12.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(-26.0, 0.0, 0.0),
		&"shoulder_r": Vector3(168.0, 0.0, 22.0),
		&"elbow_r": Vector3(14.0, 0.0, 0.0),
		&"shoulder_l": Vector3(136.0, 0.0, -38.0),
		&"elbow_l": Vector3(44.0, 0.0, 12.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.12, 0.0), coil_bounce, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.28, Vector3(0.0, 0.32, 0.0), victory_v_hop, AnimKeyframeData.EaseProfile.HANG_APEX),
		_kf(0.56, Vector3(-0.04, -0.14, 0.0), fist_pump_down, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.88, Vector3(0.04, 0.26, 0.0), hype_punch_hop, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(1.24, Vector3(0.0, -0.12, 0.0), coil_bounce, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_dejected() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dejected"
	c.duration_sec = 1.80
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.80
	c.gaze_weight = 0.0

	var slump_left: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -9.0, -4.0),
		&"spine": Vector3(-22.0, 5.0, -4.0),
		&"neck": Vector3(-10.0, 0.0, 0.0),
		&"head": Vector3(-18.0, -14.0, 6.0),
		&"hip_l": Vector3(32.0, 3.0, -8.0),
		&"knee_l": Vector3(-52.0, 0.0, 0.0),
		&"ankle_l": Vector3(20.0, 0.0, 3.0),
		&"hip_r": Vector3(18.0, -4.0, 9.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -3.0),
		&"shoulder_l": Vector3(16.0, 0.0, -24.0),
		&"elbow_l": Vector3(64.0, 0.0, 32.0),
		&"shoulder_r": Vector3(24.0, 0.0, 18.0),
		&"elbow_r": Vector3(34.0, 0.0, -14.0),
	}
	var sigh_drop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -3.0, 0.0),
		&"spine": Vector3(-28.0, 3.0, 0.0),
		&"neck": Vector3(-14.0, 0.0, 0.0),
		&"head": Vector3(-22.0, 0.0, 0.0),
		&"hip_l": Vector3(38.0, 3.0, -9.0),
		&"knee_l": Vector3(-62.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 3.0),
		&"hip_r": Vector3(30.0, -4.0, 9.0),
		&"knee_r": Vector3(-52.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -3.0),
		&"shoulder_l": Vector3(28.0, 0.0, -20.0),
		&"elbow_l": Vector3(44.0, 0.0, 22.0),
		&"shoulder_r": Vector3(28.0, 0.0, 20.0),
		&"elbow_r": Vector3(44.0, 0.0, -22.0),
	}
	var slump_right: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, 8.0, 4.0),
		&"spine": Vector3(-23.0, -5.0, 4.0),
		&"neck": Vector3(-10.0, 0.0, 0.0),
		&"head": Vector3(-18.0, 14.0, -6.0),
		&"hip_l": Vector3(20.0, 3.0, -8.0),
		&"knee_l": Vector3(-36.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 3.0),
		&"hip_r": Vector3(30.0, -4.0, 9.0),
		&"knee_r": Vector3(-50.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -3.0),
		&"shoulder_l": Vector3(24.0, 0.0, -18.0),
		&"elbow_l": Vector3(34.0, 0.0, 14.0),
		&"shoulder_r": Vector3(16.0, 0.0, 24.0),
		&"elbow_r": Vector3(64.0, 0.0, -32.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(-0.03, -0.11, 0.02), slump_left, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.60, Vector3(0.0, -0.16, 0.03), sigh_drop, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(1.20, Vector3(0.03, -0.12, 0.02), slump_right, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(1.80, Vector3(-0.03, -0.11, 0.02), slump_left, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_cutscene_gesture(clip_id: StringName) -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = clip_id
	c.duration_sec = 2.00
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.35

	var talk_idle: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -12.0, -3.0),
		&"spine": Vector3(-4.0, 10.0, 3.0),
		&"head": Vector3(2.0, 4.0, -4.0),
		&"hip_l": Vector3(18.0, 3.0, -6.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 3.0),
		&"hip_r": Vector3(6.0, -4.0, 7.0),
		&"knee_r": Vector3(-12.0, 0.0, 0.0),
		&"ankle_r": Vector3(4.0, 0.0, -3.0),
		&"shoulder_l": Vector3(8.0, 0.0, -10.0),
		&"elbow_l": Vector3(26.0, 0.0, 8.0),
		&"shoulder_r": Vector3(26.0, 0.0, 22.0),
		&"elbow_r": Vector3(86.0, 0.0, -16.0),
	}
	var beat_right: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 6.0, 2.0),
		&"spine": Vector3(-7.0, 8.0, -2.0),
		&"head": Vector3(-12.0, -6.0, 3.0),
		&"hip_l": Vector3(20.0, 3.0, -6.0),
		&"knee_l": Vector3(-30.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 3.0),
		&"hip_r": Vector3(10.0, -4.0, 7.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0, 0.0, -3.0),
		&"shoulder_r": Vector3(50.0, 0.0, 32.0),
		&"elbow_r": Vector3(54.0, 0.0, -26.0),
		&"wrist_r": Vector3(28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(18.0, 0.0, -18.0),
		&"elbow_l": Vector3(58.0, 0.0, 12.0),
	}
	var open_palms: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 10.0, 3.0),
		&"spine": Vector3(3.0, -10.0, 3.0),
		&"head": Vector3(6.0, 8.0, -8.0),
		&"hip_l": Vector3(10.0, 2.0, -7.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"ankle_l": Vector3(6.0, 0.0, 3.0),
		&"hip_r": Vector3(18.0, -3.0, 7.0),
		&"knee_r": Vector3(-28.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, -3.0),
		&"shoulder_l": Vector3(30.0, 0.0, -38.0),
		&"elbow_l": Vector3(78.0, 0.0, -20.0),
		&"shoulder_r": Vector3(32.0, 0.0, 38.0),
		&"elbow_r": Vector3(76.0, 0.0, 20.0),
	}
	var beat_left: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -10.0, -2.0),
		&"spine": Vector3(-6.0, -8.0, 2.0),
		&"head": Vector3(-10.0, 10.0, 0.0),
		&"hip_l": Vector3(18.0, 3.0, -6.0),
		&"knee_l": Vector3(-26.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 3.0),
		&"hip_r": Vector3(10.0, -4.0, 7.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0, 0.0, -3.0),
		&"shoulder_l": Vector3(46.0, 0.0, -28.0),
		&"elbow_l": Vector3(60.0, 0.0, 22.0),
		&"wrist_l": Vector3(24.0, 0.0, 0.0),
		&"shoulder_r": Vector3(10.0, 0.0, 12.0),
		&"elbow_r": Vector3(34.0, 0.0, -8.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(-0.04, -0.03, 0.0), talk_idle, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.45, Vector3(0.02, -0.05, -0.02), beat_right, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.95, Vector3(0.05, -0.02, 0.0), open_palms, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(1.48, Vector3(-0.02, -0.04, -0.01), beat_left, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(2.00, Vector3(-0.04, -0.03, 0.0), talk_idle, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_gesture_nod() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_nod"
	c.duration_sec = 0.90
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.70
	c.gaze_weight = 0.25
	var up: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -10.0, -2.0),
		&"spine": Vector3(-3.0, 8.0, 2.0),
		&"head": Vector3(8.0, 2.0, 0.0),
		&"hip_l": Vector3(14.0, 2.0, -6.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 3.0),
		&"hip_r": Vector3(6.0, -4.0, 6.0),
		&"knee_r": Vector3(-12.0, 0.0, 0.0),
		&"ankle_r": Vector3(4.0, 0.0, -3.0),
		&"shoulder_l": Vector3(10.0, 0.0, -10.0),
		&"elbow_l": Vector3(36.0, 0.0, 10.0),
		&"shoulder_r": Vector3(12.0, 0.0, 10.0),
		&"elbow_r": Vector3(40.0, 0.0, -10.0),
	}
	var down: Dictionary[StringName, Vector3] = up.duplicate()
	down[&"neck"] = Vector3(-6.0, 0.0, 0.0)
	down[&"head"] = Vector3(-20.0, 0.0, 0.0)
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.02, 0.0), up, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.32, Vector3(0.0, -0.03, 0.0), down, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.90, Vector3(0.0, -0.02, 0.0), up, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_gesture_shrug() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_shrug"
	c.duration_sec = 1.10
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.75
	c.gaze_weight = 0.30
	var rest: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -10.0, -2.0),
		&"spine": Vector3(-2.0, 8.0, 2.0),
		&"hip_l": Vector3(14.0, 2.0, -6.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 3.0),
		&"hip_r": Vector3(6.0, -4.0, 6.0),
		&"knee_r": Vector3(-12.0, 0.0, 0.0),
		&"ankle_r": Vector3(4.0, 0.0, -3.0),
		&"shoulder_l": Vector3(12.0, 0.0, -12.0),
		&"elbow_l": Vector3(40.0, 0.0, 8.0),
		&"shoulder_r": Vector3(12.0, 0.0, 12.0),
		&"elbow_r": Vector3(40.0, 0.0, -8.0),
	}
	var shrug: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 6.0, 2.0),
		&"spine": Vector3(2.0, -6.0, -2.0),
		&"head": Vector3(4.0, 0.0, 14.0),
		&"hip_l": Vector3(12.0, 2.0, -6.0),
		&"knee_l": Vector3(-18.0, 0.0, 0.0),
		&"ankle_l": Vector3(6.0, 0.0, 3.0),
		&"hip_r": Vector3(14.0, -3.0, 6.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(8.0, 0.0, -3.0),
		&"shoulder_l": Vector3(42.0, 0.0, -46.0),
		&"elbow_l": Vector3(84.0, 0.0, -18.0),
		&"wrist_l": Vector3(18.0, 0.0, 0.0),
		&"shoulder_r": Vector3(42.0, 0.0, 46.0),
		&"elbow_r": Vector3(84.0, 0.0, 18.0),
		&"wrist_r": Vector3(18.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.02, 0.0), rest, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.42, Vector3(0.0, -0.04, 0.0), shrug, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(1.10, Vector3(0.0, -0.02, 0.0), rest, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_gesture_point() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_point"
	c.duration_sec = 1.00
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.35
	var rest: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -10.0, 0.0),
		&"spine": Vector3(-4.0, 6.0, 0.0),
		&"hip_l": Vector3(14.0, 2.0, -6.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 3.0),
		&"hip_r": Vector3(6.0, -4.0, 6.0),
		&"knee_r": Vector3(-12.0, 0.0, 0.0),
		&"ankle_r": Vector3(4.0, 0.0, -3.0),
		&"shoulder_r": Vector3(18.0, 0.0, 10.0),
		&"elbow_r": Vector3(46.0, 0.0, -8.0),
	}
	var point: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -14.0, 0.0),
		&"spine": Vector3(-8.0, 18.0, 0.0),
		&"head": Vector3(4.0, -8.0, 0.0),
		&"hip_l": Vector3(20.0, 2.0, -6.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 3.0),
		&"hip_r": Vector3(6.0, -4.0, 6.0),
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"ankle_r": Vector3(-6.0, 0.0, -3.0),
		&"shoulder_r": Vector3(94.0, 0.0, 6.0),
		&"elbow_r": Vector3(12.0, 0.0, 0.0),
		&"wrist_r": Vector3(-8.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.02, 0.0), rest, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.38, Vector3(0.0, -0.02, -0.04), point, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(1.00, Vector3(0.0, -0.02, 0.0), rest, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_def_slide(is_left: bool) -> AnimClipData:
	# Low wide staggered defensive shuffle with clear weight drive, bent elbows & outside-foot push
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"def_slide_l" if is_left else &"def_slide_r"
	c.duration_sec = 0.58
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.reference_speed_mps = LOCO_DEF_SLIDE_REF_MPS
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.42
	var s: float = -1.0 if is_left else 1.0

	var wide_push: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, s * -13.0, s * 7.5),
		&"spine": Vector3(-23.0, s * 16.0, s * 5.0),
		&"head": Vector3(18.0, s * -7.0, s * -4.0),
		&"hip_l": Vector3(50.0 if is_left else 38.0, 4.0, -30.0 if is_left else -16.0),
		&"knee_l": Vector3(-78.0 if is_left else -60.0, 0.0, 0.0),
		&"ankle_l": Vector3(28.0 if is_left else 18.0, 0.0, 12.0),
		&"hip_r": Vector3(38.0 if is_left else 50.0, -4.0, 16.0 if is_left else 30.0),
		&"knee_r": Vector3(-60.0 if is_left else -78.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0 if is_left else 28.0, 0.0, -12.0),
		&"shoulder_l": Vector3(40.0 if is_left else 24.0, 0.0, -52.0),
		&"elbow_l": Vector3(48.0 if is_left else 68.0, 0.0, 14.0),
		&"shoulder_r": Vector3(24.0 if is_left else 40.0, 0.0, 52.0),
		&"elbow_r": Vector3(68.0 if is_left else 48.0, 0.0, -14.0),
	}
	var gather_step: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, s * -7.0, s * 2.0),
		&"spine": Vector3(-18.0, s * 9.0, s * 2.0),
		&"head": Vector3(14.0, s * -3.0, 0.0),
		&"hip_l": Vector3(40.0, 2.0, -12.0),
		&"knee_l": Vector3(-62.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 6.0),
		&"hip_r": Vector3(36.0, -2.0, 12.0),
		&"knee_r": Vector3(-58.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -6.0),
		&"shoulder_l": Vector3(28.0, 0.0, -38.0),
		&"elbow_l": Vector3(74.0, 0.0, 14.0),
		&"shoulder_r": Vector3(28.0, 0.0, 38.0),
		&"elbow_r": Vector3(74.0, 0.0, -14.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(s * 0.09, -0.18, 0.0), wide_push, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.30, Vector3(0.0, -0.12, 0.0), gather_step, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.58, Vector3(s * 0.09, -0.18, 0.0), wide_push, AnimKeyframeData.EaseProfile.SNAP_OUT),
	]
	return c


static func _build_builder_idle() -> AnimClipData:
	# Immediately alive 7.20s Salem Ave driveway rhythm (synced 1:1 with BallRig.BUILDER_T_* checkpoints!):
	# - 0.00..1.45s: Bent-knee athletic hip-cradle stance, clear lateral weight shift + pelvis tilt + head scan!
	# - 1.45..2.80s: Drop off hip into 2 curved pocket dribbles (floor impacts at exact 1.99s & 2.53s!)
	# - 2.80..4.44s: Curved front cross-tap right->left (3.21s) and left->right (4.03s) with smooth hand-off!
	# - 4.44..7.20s: Spin-tuck back to hip + trail-leg swagger shift + confident shoulder roll & scan.
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"builder_idle"
	c.duration_sec = BallRig.BUILDER_CYCLE_SEC
	c.looping = true
	c.ball_mode = BallRig.MODE_BUILDER_IDLE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.24

	var swagger_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -15.0, -6.0),
		&"spine": Vector3(-8.0, 14.0, 6.5),
		&"neck": Vector3(3.0, 4.0, -2.0),
		&"head": Vector3(5.0, 10.0, -4.0),
		&"hip_l": Vector3(24.0, 4.0, -9.0),   # Visibly bent athletic knees from frame 1!
		&"knee_l": Vector3(-36.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 4.0),
		&"hip_r": Vector3(12.0, -5.0, 10.0),
		&"knee_r": Vector3(-26.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -5.0),
		&"shoulder_l": Vector3(14.0, 0.0, -16.0),
		&"elbow_l": Vector3(44.0, 0.0, 12.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(16.0, 0.0, 18.0),
		&"elbow_r": Vector3(54.0, 0.0, -12.0),
		&"wrist_r": Vector3(-8.0, 0.0, 0.0),
	}
	var swagger_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, 11.0, 6.5),
		&"spine": Vector3(-6.0, -12.0, -6.5),
		&"neck": Vector3(3.0, -4.0, 2.0),
		&"head": Vector3(4.0, -12.0, 4.5),
		&"hip_l": Vector3(16.0, 4.0, -10.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 5.0),
		&"hip_r": Vector3(26.0, -5.0, 9.0),
		&"knee_r": Vector3(-38.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -4.0),
		&"shoulder_l": Vector3(22.0, 0.0, -22.0),
		&"elbow_l": Vector3(54.0, 0.0, 14.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(18.0, 0.0, 16.0),
		&"elbow_r": Vector3(50.0, 0.0, -12.0),
		&"wrist_r": Vector3(-10.0, 0.0, 0.0),
	}
	var pocket_ready: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -15.0, -6.5),
		&"spine": Vector3(-13.0, 18.0, 7.5),
		&"neck": Vector3(5.0, -3.0, -1.5),
		&"head": Vector3(8.0, -4.0, -2.5),
		&"hip_l": Vector3(28.0, 4.0, -10.0),
		&"knee_l": Vector3(-42.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 5.0),
		&"hip_r": Vector3(20.0, -5.0, 10.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -5.0),
		&"shoulder_l": Vector3(20.0, 0.0, -24.0),
		&"elbow_l": Vector3(64.0, 0.0, 14.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(24.0, 0.0, 22.0),
		&"elbow_r": Vector3(76.0, 0.0, -14.0),
		&"wrist_r": Vector3(20.0, 0.0, 0.0),
	}
	var bounce_dip: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -20.0, 5.5),
		&"spine": Vector3(-24.0, 23.0, 11.0),
		&"neck": Vector3(9.0, -6.0, -2.0),
		&"head": Vector3(14.0, -8.0, -3.5),
		&"hip_l": Vector3(48.0, 4.0, -12.0),
		&"knee_l": Vector3(-68.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 6.0),
		&"hip_r": Vector3(40.0, -5.0, 12.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -6.0),
		&"shoulder_l": Vector3(36.0, 0.0, -38.0),
		&"elbow_l": Vector3(88.0, 0.0, 16.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(46.0, 0.0, 14.0),
		&"elbow_r": Vector3(26.0, 0.0, -10.0),
		&"wrist_r": Vector3(-44.0, 0.0, 0.0),
	}
	var cross_to_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, 11.0, -6.5),
		&"spine": Vector3(-25.0, -14.0, -9.0),
		&"neck": Vector3(8.0, 6.0, 2.5),
		&"head": Vector3(15.0, 10.0, 4.0),
		&"hip_l": Vector3(46.0, 3.0, -14.0),
		&"knee_l": Vector3(-70.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 7.0),
		&"hip_r": Vector3(40.0, -4.0, 14.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -7.0),
		&"shoulder_l": Vector3(40.0, 0.0, -16.0),
		&"elbow_l": Vector3(62.0, 0.0, 18.0),
		&"wrist_l": Vector3(20.0, 0.0, 0.0),
		&"shoulder_r": Vector3(44.0, 0.0, -6.0),
		&"elbow_r": Vector3(34.0, 0.0, -16.0),
		&"wrist_r": Vector3(-40.0, 0.0, -12.0),
	}
	var hold_left_pocket: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, 16.0, -8.0),
		&"spine": Vector3(-14.0, -17.0, -10.0),
		&"neck": Vector3(5.0, 7.0, 2.5),
		&"head": Vector3(9.0, 13.0, 4.5),
		&"hip_l": Vector3(34.0, 4.0, -12.0),
		&"knee_l": Vector3(-50.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 6.0),
		&"hip_r": Vector3(22.0, -4.0, 12.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -6.0),
		&"shoulder_l": Vector3(26.0, 0.0, -24.0),
		&"elbow_l": Vector3(76.0, 0.0, 14.0),
		&"wrist_l": Vector3(20.0, 0.0, 0.0),
		&"shoulder_r": Vector3(24.0, 0.0, 28.0),
		&"elbow_r": Vector3(72.0, 0.0, -14.0),
		&"wrist_r": Vector3(8.0, 0.0, 0.0),
	}
	var cross_to_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -12.0, 6.5),
		&"spine": Vector3(-24.0, 15.0, 9.0),
		&"neck": Vector3(8.0, -6.0, -2.5),
		&"head": Vector3(14.0, -10.0, -4.0),
		&"hip_l": Vector3(40.0, 4.0, -14.0),
		&"knee_l": Vector3(-62.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 7.0),
		&"hip_r": Vector3(46.0, -3.0, 14.0),
		&"knee_r": Vector3(-70.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -7.0),
		&"shoulder_l": Vector3(44.0, 0.0, 6.0),
		&"elbow_l": Vector3(34.0, 0.0, 16.0),
		&"wrist_l": Vector3(-40.0, 0.0, 12.0),
		&"shoulder_r": Vector3(40.0, 0.0, 16.0),
		&"elbow_r": Vector3(62.0, 0.0, -18.0),
		&"wrist_r": Vector3(20.0, 0.0, 0.0),
	}
	var spin_tuck: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, 8.0, -4.0),
		&"spine": Vector3(-2.0, -10.0, 5.0),
		&"neck": Vector3(2.0, 5.0, -2.0),
		&"head": Vector3(4.0, 10.0, -4.5),
		&"hip_l": Vector3(22.0, 4.0, -9.0),
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 4.0),
		&"hip_r": Vector3(14.0, -5.0, 9.0),
		&"knee_r": Vector3(-24.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, -4.0),
		&"shoulder_l": Vector3(18.0, 0.0, -20.0),
		&"elbow_l": Vector3(48.0, 0.0, 12.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(24.0, 0.0, 24.0),
		&"elbow_r": Vector3(72.0, 0.0, -16.0),
		&"wrist_r": Vector3(18.0, 0.0, 0.0),
	}

	c.keyframes = [
		_kf(0.00, Vector3(-0.070, -0.052, 0.00), swagger_l, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(0.85, Vector3(0.075, -0.056, -0.01), swagger_r, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(1.45, Vector3(0.025, -0.062, -0.01), pocket_ready, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(1.98, Vector3(-0.020, -0.145, -0.03), bounce_dip, AnimKeyframeData.EaseProfile.SNAP_OUT),       # Synced to Bounce #1 (1.99s!)
		_kf(2.26, Vector3(0.070, -0.060, 0.01), pocket_ready, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(2.52, Vector3(-0.025, -0.160, -0.04), bounce_dip, AnimKeyframeData.EaseProfile.SNAP_OUT),       # Synced to Bounce #2 (2.53s!)
		_kf(2.80, Vector3(0.080, -0.065, 0.01), pocket_ready, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(3.20, Vector3(-0.050, -0.155, -0.04), cross_to_l, AnimKeyframeData.EaseProfile.SNAP_OUT),       # Synced to Cross R->L (3.21s!)
		_kf(3.62, Vector3(-0.115, -0.075, 0.01), hold_left_pocket, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(4.02, Vector3(0.040, -0.155, -0.04), cross_to_r, AnimKeyframeData.EaseProfile.SNAP_OUT),        # Synced to Cross L->R (4.03s!)
		_kf(4.44, Vector3(0.075, -0.065, 0.01), pocket_ready, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(5.10, Vector3(0.055, -0.045, 0.00), spin_tuck, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(6.15, Vector3(0.070, -0.056, -0.01), swagger_r, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		_kf(7.20, Vector3(-0.070, -0.052, 0.00), swagger_l, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_react_hair_nod() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"react_hair_nod"
	c.duration_sec = 0.78
	c.looping = false
	c.ball_mode = BallRig.MODE_HIP_HOLD
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.15

	var base_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -11.0, -3.0),
		&"spine": Vector3(-5.0, 10.0, 3.0),
		&"head": Vector3(3.0, 4.0, 0.0),
		&"hip_l": Vector3(22.0, 3.0, -8.0),
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 4.0),
		&"hip_r": Vector3(12.0, -4.0, 8.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, -4.0),
		&"shoulder_l": Vector3(12.0, 0.0, -14.0),
		&"elbow_l": Vector3(36.0, 0.0, 10.0),
		&"shoulder_r": Vector3(16.0, 0.0, 18.0),
		&"elbow_r": Vector3(50.0, 0.0, -12.0),
	}
	var chin_up: Dictionary[StringName, Vector3] = base_p.duplicate()
	chin_up[&"spine"] = Vector3(4.0, -8.0, 3.0)
	chin_up[&"neck"] = Vector3(5.0, 4.0, 0.0)
	chin_up[&"head"] = Vector3(16.0, 14.0, -5.0)
	var nod_down: Dictionary[StringName, Vector3] = base_p.duplicate()
	nod_down[&"spine"] = Vector3(-7.0, 8.0, -2.0)
	nod_down[&"neck"] = Vector3(-6.0, -3.0, 0.0)
	nod_down[&"head"] = Vector3(-16.0, -8.0, 3.0)

	c.keyframes = [
		_kf(0.00, Vector3(-0.02, -0.045, 0.0), base_p, AnimKeyframeData.EaseProfile.LINEAR),
		_kf(0.20, Vector3(0.025, -0.032, 0.0), chin_up, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.46, Vector3(-0.02, -0.060, 0.0), nod_down, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.78, Vector3(-0.02, -0.045, 0.0), base_p, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_react_dribble_pop() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"react_dribble_pop"
	c.duration_sec = 0.86
	c.looping = false
	c.ball_mode = BallRig.MODE_DRIBBLE_POP
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.30

	var ready_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -14.0, -3.0),
		&"spine": Vector3(-8.0, 12.0, 3.0),
		&"head": Vector3(6.0, -4.0, 0.0),
		&"hip_l": Vector3(24.0, 3.0, -8.0),
		&"knee_l": Vector3(-36.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 4.0),
		&"hip_r": Vector3(14.0, -4.0, 8.0),
		&"knee_r": Vector3(-26.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -4.0),
		&"shoulder_l": Vector3(16.0, 0.0, -18.0),
		&"elbow_l": Vector3(48.0, 0.0, 12.0),
		&"shoulder_r": Vector3(22.0, 0.0, 18.0),
		&"elbow_r": Vector3(58.0, 0.0, -12.0),
	}
	var pound_low: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -20.0, 5.0),
		&"spine": Vector3(-24.0, 22.0, 8.0),
		&"head": Vector3(16.0, -8.0, -2.0),
		&"hip_l": Vector3(48.0, 3.0, -12.0),
		&"knee_l": Vector3(-72.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 5.0),
		&"hip_r": Vector3(40.0, -4.0, 12.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -5.0),
		&"shoulder_l": Vector3(32.0, 0.0, -34.0),
		&"elbow_l": Vector3(82.0, 0.0, 16.0),
		&"shoulder_r": Vector3(48.0, 0.0, 14.0),
		&"elbow_r": Vector3(26.0, 0.0, -10.0),
		&"wrist_r": Vector3(-46.0, 0.0, 0.0),
	}
	var pop_catch: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, 8.0, -4.0),
		&"spine": Vector3(-2.0, -9.0, -3.0),
		&"head": Vector3(2.0, 6.0, 2.0),
		&"hip_l": Vector3(22.0, 3.0, -8.0),
		&"knee_l": Vector3(-32.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 4.0),
		&"hip_r": Vector3(14.0, -4.0, 8.0),
		&"knee_r": Vector3(-24.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, -4.0),
		&"shoulder_l": Vector3(18.0, 0.0, -20.0),
		&"elbow_l": Vector3(50.0, 0.0, 12.0),
		&"shoulder_r": Vector3(22.0, 0.0, 22.0),
		&"elbow_r": Vector3(68.0, 0.0, -14.0),
		&"wrist_r": Vector3(18.0, 0.0, 0.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.05, 0.0), ready_p, AnimKeyframeData.EaseProfile.LINEAR),
		_kf(0.31, Vector3(-0.02, -0.16, -0.04), pound_low, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.60, Vector3(0.04, -0.04, 0.0), pop_catch, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.86, Vector3(0.0, -0.05, 0.0), ready_p, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_react_kick_check() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"react_kick_check"
	c.duration_sec = 0.86
	c.looping = false
	c.ball_mode = BallRig.MODE_HIP_HOLD
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.0

	var ready_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -10.0, -2.0),
		&"spine": Vector3(-5.0, 8.0, 2.0),
		&"head": Vector3(2.0, 2.0, 0.0),
		&"hip_l": Vector3(20.0, 3.0, -8.0),
		&"knee_l": Vector3(-30.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 4.0),
		&"hip_r": Vector3(12.0, -4.0, 8.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, -4.0),
		&"shoulder_l": Vector3(12.0, 0.0, -12.0),
		&"elbow_l": Vector3(34.0, 0.0, 10.0),
		&"shoulder_r": Vector3(16.0, 0.0, 18.0),
		&"elbow_r": Vector3(48.0, 0.0, -12.0),
	}
	var kick_out: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 12.0, -5.0),
		&"spine": Vector3(-14.0, -12.0, 4.0),
		&"neck": Vector3(-8.0, -4.0, 0.0),
		&"head": Vector3(-22.0, -12.0, 4.0),
		&"hip_l": Vector3(44.0, 14.0, -8.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(-20.0, 18.0, 10.0),
		&"hip_r": Vector3(18.0, 0.0, 7.0),
		&"knee_r": Vector3(-30.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -4.0),
		&"shoulder_l": Vector3(14.0, 0.0, -24.0),
		&"elbow_l": Vector3(44.0, 0.0, 12.0),
		&"shoulder_r": Vector3(16.0, 0.0, 18.0),
		&"elbow_r": Vector3(52.0, 0.0, -14.0),
	}
	var plant_tap: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -6.0, 2.0),
		&"spine": Vector3(-7.0, 6.0, -1.0),
		&"head": Vector3(-12.0, 4.0, 0.0),
		&"hip_l": Vector3(24.0, 2.0, -8.0),
		&"knee_l": Vector3(-36.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 4.0),
		&"hip_r": Vector3(14.0, -3.0, 8.0),
		&"knee_r": Vector3(-24.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, -4.0),
		&"shoulder_l": Vector3(12.0, 0.0, -16.0),
		&"elbow_l": Vector3(36.0, 0.0, 10.0),
		&"shoulder_r": Vector3(16.0, 0.0, 18.0),
		&"elbow_r": Vector3(48.0, 0.0, -12.0),
	}
	c.keyframes = [
		_kf(0.00, Vector3(0.0, -0.04, 0.0), ready_p, AnimKeyframeData.EaseProfile.LINEAR),
		_kf(0.30, Vector3(0.035, -0.055, 0.02), kick_out, AnimKeyframeData.EaseProfile.SNAP_OUT),
		_kf(0.60, Vector3(-0.015, -0.058, -0.01), plant_tap, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		_kf(0.86, Vector3(0.0, -0.04, 0.0), ready_p, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c
