class_name ProceduralAnimator
extends Node
## Procedural NBA 2K-style biomechanical animation engine for PlayerRig (16 named Node3D joints).
## Phase 2C.5 Fluidity & Biomechanics Architecture:
## - Deterministic second-order spring-damper dynamics (SpringSolver f/zeta/r) layered over
##   hips weight/landing compression, torso/shoulder lag (~40-70ms), loose elbow/wrist whip,
##   and critically-damped head gaze stabilization toward camera/hoop.
## - Non-linear sports timing curves (LINEAR, EASE_IN_COIL, SNAP_OUT, OVERSHOOT_SETTLE, HANG_APEX)
##   plus kinematic chain distal phase lag (legs/hips lead -> spine -> shoulders -> elbows -> wrists).
## - Asymmetric 2K basketball stances, contra-body hips-vs-spine yaw torsion, full ankle toe-off &
##   dorsiflexion articulation, analytical foot-floor outsole grounding clamp (y = 0.0), continuous
##   micro-breathing, split-body upper/lower layers, and velocity-driven locomotion.

const DEFAULT_BLEND_SEC: float = 0.14
const MIN_SMOOTH_BLEND_SEC: float = 0.10
const MAX_SMOOTH_BLEND_SEC: float = 0.18
const MAX_DELTA_SEC: float = 0.05
const JUMP_SHOT_APEX_SEC: float = 0.55
const DEG_TO_RAD: float = PI / 180.0
const RAD_TO_DEG: float = 180.0 / PI

const LOCO_IDLE_THRESHOLD_MPS: float = 0.18
const LOCO_JOG_FULL_MPS: float = 1.90
const LOCO_JOG_REF_MPS: float = 3.20
const LOCO_SPRINT_START_MPS: float = 3.60
const LOCO_SPRINT_FULL_MPS: float = 5.60
const LOCO_SPRINT_REF_MPS: float = 5.80
const LOCO_DEF_SLIDE_REF_MPS: float = 2.60
const LOCO_MAX_BANK_ROLL_DEG: float = 10.0
const LOCO_MAX_BANK_PITCH_DEG: float = 8.5

## Canonical 16-joint lower-body mask (1 = Lower-Body: hips + legs, 0 = Upper-Body: spine + head + arms).
const LOWER_BODY_MASK: PackedByteArray = [
	1, # 0: hips
	0, # 1: spine
	0, # 2: neck
	0, # 3: head
	0, # 4: shoulder_l
	0, # 5: elbow_l
	0, # 6: wrist_l
	0, # 7: shoulder_r
	0, # 8: elbow_r
	0, # 9: wrist_r
	1, # 10: hip_l
	1, # 11: knee_l
	1, # 12: ankle_l
	1, # 13: hip_r
	1, # 14: knee_r
	1, # 15: ankle_r
]

## Distal kinematic chain phase lag (seconds) per joint:
## Ground-force initiators (hips + legs) fire first (0ms), propagating up through spine (26ms),
## neck/head (38ms), shoulders (44ms), elbows (58ms), and snapping wrists last (72ms).
const KINEMATIC_LAG_SEC: PackedFloat32Array = [
	0.000, # 0: hips
	0.026, # 1: spine
	0.036, # 2: neck
	0.040, # 3: head
	0.044, # 4: shoulder_l
	0.058, # 5: elbow_l
	0.072, # 6: wrist_l
	0.044, # 7: shoulder_r
	0.058, # 8: elbow_r
	0.072, # 9: wrist_r
	0.000, # 10: hip_l
	0.000, # 11: knee_l
	0.000, # 12: ankle_l
	0.000, # 13: hip_r
	0.000, # 14: knee_r
	0.000, # 15: ankle_r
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
var _force_loop: bool = false
var _breath_time_sec: float = 0.0
var _springs_enabled: bool = true

# Head Gaze Stabilization (locks eyes smoothly toward camera in Builder / hoop in gameplay)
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
var _upper_prev_spine_scale: Vector3 = Vector3.ONE
var _upper_prev_head_scale: Vector3 = Vector3.ONE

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
var _prev_hips_scale: Vector3 = Vector3.ONE
var _prev_spine_scale: Vector3 = Vector3.ONE
var _prev_head_scale: Vector3 = Vector3.ONE
var _base_eulers: PackedVector3Array = PackedVector3Array()
var _loco_eulers_a: PackedVector3Array = PackedVector3Array()
var _loco_eulers_b: PackedVector3Array = PackedVector3Array()
var _upper_prev_eulers: PackedVector3Array = PackedVector3Array()
var _upper_eulers: PackedVector3Array = PackedVector3Array()
var _curr_eulers: PackedVector3Array = PackedVector3Array()
var _curr_rotations: Array[Quaternion] = []
var _scratch_scales_a: PackedVector3Array = PackedVector3Array() # [hips_off, hips_sc, spine_sc, head_sc]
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
	_playing = true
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
	_playing = true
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
	_playing = true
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
	step(minf(delta, MAX_DELTA_SEC))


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
	_curr_rotations.resize(PlayerRig.JOINT_COUNT)
	for i: int in range(PlayerRig.JOINT_COUNT):
		_prev_eulers[i] = Vector3.ZERO
		_base_eulers[i] = Vector3.ZERO
		_loco_eulers_a[i] = Vector3.ZERO
		_loco_eulers_b[i] = Vector3.ZERO
		_upper_prev_eulers[i] = Vector3.ZERO
		_upper_eulers[i] = Vector3.ZERO
		_curr_eulers[i] = Vector3.ZERO
		_curr_rotations[i] = Quaternion.IDENTITY
	_scratch_scales_a.resize(4)
	_scratch_scales_b.resize(4)
	_scratch_scales_upper.resize(4)

	# Configure biomechanically tuned second-order springs (zero per-frame allocations!)
	# - Hips weight: responsive vertical launch + subtle elastic landing compression overshoot
	# - Spine & shoulders: ~40-65ms rotational lag behind hips + soft settle
	# - Elbows & wrists: whippy athletic release & gooseneck follow-through snap
	# - Head gaze: critically-damped eye-lock stabilization
	_spring_hips_pos = SpringSolver.new(6.2, 0.70, 1.45)
	_spring_hips_rot = SpringSolver.new(6.2, 0.72, 0.65)
	_spring_spine_rot = SpringSolver.new(4.8, 0.68, 0.20)
	_spring_sh_l = SpringSolver.new(5.4, 0.66, 0.30)
	_spring_sh_r = SpringSolver.new(5.4, 0.66, 0.30)
	_spring_el_l = SpringSolver.new(7.0, 0.58, 0.85)
	_spring_el_r = SpringSolver.new(7.0, 0.58, 0.85)
	_spring_wr_l = SpringSolver.new(9.2, 0.50, 1.15)
	_spring_wr_r = SpringSolver.new(9.2, 0.50, 1.15)
	_spring_gaze = SpringSolver.new(4.2, 0.88, 0.35)

	assert(LOWER_BODY_MASK.size() == PlayerRig.JOINT_COUNT, "LOWER_BODY_MASK must cover all 16 joints")
	assert(KINEMATIC_LAG_SEC.size() == PlayerRig.JOINT_COUNT, "KINEMATIC_LAG_SEC must cover all 16 joints")


func _reset_springs_to_current(hips_off: Vector3) -> void:
	_spring_hips_pos.reset_vec3(hips_off)
	_spring_hips_rot.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_HIPS])
	_spring_spine_rot.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SPINE])
	_spring_sh_l.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L])
	_spring_sh_r.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R])
	_spring_el_l.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L])
	_spring_el_r.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R])
	_spring_wr_l.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_L])
	_spring_wr_r.reset_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_R])
	_spring_gaze.reset_vec3(Vector3.ZERO)


func _capture_current_pose() -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	for i: int in range(PlayerRig.JOINT_COUNT):
		_prev_eulers[i] = _curr_eulers[i]
	var hips: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	var spine: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_SPINE)
	var head: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HEAD)
	_prev_hips_offset = hips.position - _rig.get_joint_rest_position(CharacterMeshBuilder.BONE_HIPS)
	_prev_hips_scale = hips.scale
	_prev_spine_scale = spine.scale
	_prev_head_scale = head.scale


func _capture_current_upper_pose() -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	for i: int in range(PlayerRig.JOINT_COUNT):
		_upper_prev_eulers[i] = _curr_eulers[i]
	_upper_prev_spine_scale = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_SPINE).scale
	_upper_prev_head_scale = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HEAD).scale


func _update_locomotion_state(dt: float) -> void:
	var speed: float = _loco_vel_xz.length()
	_loco_speed_mps = speed

	# Facing forward & right basis in Godot XZ plane (+X = right when facing -Z)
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

	# Compute ground-speed-matched gait phase rate (eliminates foot sliding!)
	var cycle_hz: float = 0.0
	if speed >= LOCO_IDLE_THRESHOLD_MPS:
		if _loco_slide_blend > 0.45:
			var slide_clip: AnimClipData = get_clip(&"def_slide_r")
			var slide_dur: float = slide_clip.duration_sec if slide_clip != null else 0.56
			var slide_scale: float = clampf(speed / LOCO_DEF_SLIDE_REF_MPS, 0.45, 1.85)
			cycle_hz = slide_scale / maxf(slide_dur, 0.1)
			_loco_active_clip_id = &"def_slide_l" if _loco_slide_dir < 0 else &"def_slide_r"
		else:
			var jog_clip: AnimClipData = get_clip(&"jog")
			var spr_clip: AnimClipData = get_clip(&"sprint")
			var jog_dur: float = jog_clip.duration_sec if jog_clip != null else 0.72
			var spr_dur: float = spr_clip.duration_sec if spr_clip != null else 0.48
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
			var idle_dur: float = idle_clip.duration_sec if idle_clip != null else 1.60
			_current_time_sec = fposmod(_current_time_sec + dt, maxf(idle_dur, 0.1))

	# Compute damped hip/torso banking into acceleration and sharp turns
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
	var deg_a: Vector3 = kf_a.joint_rotations_deg.get(j_name, Vector3.ZERO)
	var deg_b: Vector3 = kf_b.joint_rotations_deg.get(j_name, Vector3.ZERO)
	return deg_a + (deg_b - deg_a) * curve_u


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

	# Root hips offset & squash/stretch sampled at zero lag (ground-force initiator!)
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
	var clamped_scale_u: float = clampf(curve_u, 0.0, 1.08)

	out_scales[0] = (kf_a.hips_offset + (kf_b.hips_offset - kf_a.hips_offset) * curve_u) * h_scale_factor
	out_scales[1] = kf_a.hips_scale + (kf_b.hips_scale - kf_a.hips_scale) * clamped_scale_u
	out_scales[2] = kf_a.spine_scale + (kf_b.spine_scale - kf_a.spine_scale) * clamped_scale_u
	out_scales[3] = kf_a.head_scale + (kf_b.head_scale - kf_a.head_scale) * clamped_scale_u

	var dur: float = maxf(clip.duration_sec, 0.01)
	var lag_scale: float = clip.kinematic_lag_scale
	var wraps: bool = clip.looping

	for i: int in range(PlayerRig.JOINT_COUNT):
		var j_name: StringName = StringName(BodyTypeData.JOINT_NAMES[i])
		var lag_sec: float = KINEMATIC_LAG_SEC[i] * lag_scale
		if lag_sec <= 0.0001:
			var deg_a: Vector3 = kf_a.joint_rotations_deg.get(j_name, Vector3.ZERO)
			var deg_b: Vector3 = kf_b.joint_rotations_deg.get(j_name, Vector3.ZERO)
			out_eulers[i] = deg_a + (deg_b - deg_a) * curve_u
		else:
			var j_time: float = fposmod(time_sec - lag_sec, dur) if wraps else clampf(time_sec - lag_sec, 0.0, dur)
			out_eulers[i] = _sample_joint_euler_at_time(kfs, kf_count, j_name, j_time)


func _evaluate_locomotion_base(h_scale_factor: float) -> void:
	var idle_clip: AnimClipData = get_clip(&"idle")
	var idle_t: float = fposmod(_current_time_sec, maxf(idle_clip.duration_sec, 0.1))
	_sample_clip_eulers_into(idle_clip, idle_t, h_scale_factor, _base_eulers, _scratch_scales_a)

	if _loco_slide_blend > 0.005:
		var slide_id: StringName = &"def_slide_l" if _loco_slide_dir < 0 else &"def_slide_r"
		var slide_clip: AnimClipData = get_clip(slide_id)
		_sample_clip_eulers_into(slide_clip, _loco_phase * slide_clip.duration_sec, h_scale_factor, _loco_eulers_a, _scratch_scales_b)
		for i: int in range(PlayerRig.JOINT_COUNT):
			_base_eulers[i] = _base_eulers[i].lerp(_loco_eulers_a[i], _loco_slide_blend)
		for s_i: int in range(4):
			_scratch_scales_a[s_i] = _scratch_scales_a[s_i].lerp(_scratch_scales_b[s_i], _loco_slide_blend)
	elif _loco_jog_blend > 0.005:
		var jog_clip: AnimClipData = get_clip(&"jog")
		_sample_clip_eulers_into(jog_clip, _loco_phase * jog_clip.duration_sec, h_scale_factor, _loco_eulers_a, _scratch_scales_b)
		if _loco_sprint_blend > 0.005:
			var spr_clip: AnimClipData = get_clip(&"sprint")
			var tmp_hips_off: Vector3 = _scratch_scales_b[0]
			var tmp_hips_sc: Vector3 = _scratch_scales_b[1]
			var tmp_spine_sc: Vector3 = _scratch_scales_b[2]
			var tmp_head_sc: Vector3 = _scratch_scales_b[3]
			_sample_clip_eulers_into(spr_clip, _loco_phase * spr_clip.duration_sec, h_scale_factor, _loco_eulers_b, _scratch_scales_b)
			for i: int in range(PlayerRig.JOINT_COUNT):
				_loco_eulers_a[i] = _loco_eulers_a[i].lerp(_loco_eulers_b[i], _loco_sprint_blend)
			_scratch_scales_b[0] = tmp_hips_off.lerp(_scratch_scales_b[0], _loco_sprint_blend)
			_scratch_scales_b[1] = tmp_hips_sc.lerp(_scratch_scales_b[1], _loco_sprint_blend)
			_scratch_scales_b[2] = tmp_spine_sc.lerp(_scratch_scales_b[2], _loco_sprint_blend)
			_scratch_scales_b[3] = tmp_head_sc.lerp(_scratch_scales_b[3], _loco_sprint_blend)
		for i: int in range(PlayerRig.JOINT_COUNT):
			_base_eulers[i] = _base_eulers[i].lerp(_loco_eulers_a[i], _loco_jog_blend)
		for s_i: int in range(4):
			_scratch_scales_a[s_i] = _scratch_scales_a[s_i].lerp(_scratch_scales_b[s_i], _loco_jog_blend)

	# Apply damped hip/torso banking into acceleration and turns
	if absf(_loco_bank_roll_deg) > 0.05 or absf(_loco_bank_pitch_deg) > 0.05:
		_base_eulers[CharacterMeshBuilder.BONE_HIPS] += Vector3(0.0, 0.0, _loco_bank_roll_deg * 0.55)
		_base_eulers[CharacterMeshBuilder.BONE_SPINE] += Vector3(_loco_bank_pitch_deg, 0.0, _loco_bank_roll_deg * 0.70)


func _evaluate_and_apply(dt: float, run_dynamics: bool) -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	if not _locomotion_active and _current_clip == null:
		return

	var m: CharacterMeshBuilder.RigMetrics = _rig.get_metrics()
	var h_scale_factor: float = m.h_scale

	# 1) Evaluate Base / Lower-Body Pose (either velocity-driven locomotion or active clip)
	if _locomotion_active:
		_evaluate_locomotion_base(h_scale_factor)
	else:
		_sample_clip_eulers_into(_current_clip, _current_time_sec, h_scale_factor, _base_eulers, _scratch_scales_a)

	var target_hips_off: Vector3 = _scratch_scales_a[0]
	var target_hips_scale: Vector3 = _scratch_scales_a[1]
	var target_spine_scale: Vector3 = _scratch_scales_a[2]
	var target_head_scale: Vector3 = _scratch_scales_a[3]

	var blend_w: float = clampf(_blend_elapsed_sec / maxf(_blend_duration_sec, 0.0001), 0.0, 1.0)
	var smooth_blend: float = blend_w * blend_w * (3.0 - 2.0 * blend_w)

	for i: int in range(PlayerRig.JOINT_COUNT):
		var e_eval: Vector3 = _base_eulers[i]
		if smooth_blend < 0.999:
			e_eval = _prev_eulers[i].lerp(e_eval, smooth_blend)
		_curr_eulers[i] = e_eval

	var final_hips_off: Vector3 = _prev_hips_offset.lerp(target_hips_off, smooth_blend) if smooth_blend < 0.999 else target_hips_off
	var final_hips_scale: Vector3 = _prev_hips_scale.lerp(target_hips_scale, smooth_blend) if smooth_blend < 0.999 else target_hips_scale
	var final_spine_scale: Vector3 = _prev_spine_scale.lerp(target_spine_scale, smooth_blend) if smooth_blend < 0.999 else target_spine_scale
	var final_head_scale: Vector3 = _prev_head_scale.lerp(target_head_scale, smooth_blend) if smooth_blend < 0.999 else target_head_scale

	# 2) Composite Independent Upper-Body Layer onto upper 9 joints (spine, neck, head, arms)
	if _upper_clip != null and _upper_weight_current > 0.001:
		_sample_clip_eulers_into(_upper_clip, _upper_time_sec, h_scale_factor, _upper_eulers, _scratch_scales_upper)
		var u_blend: float = clampf(_upper_blend_elapsed_sec / maxf(_upper_blend_duration_sec, 0.0001), 0.0, 1.0)
		var u_smooth: float = u_blend * u_blend * (3.0 - 2.0 * u_blend)
		var layer_w: float = clampf(_upper_weight_current, 0.0, 1.0)

		for i: int in range(PlayerRig.JOINT_COUNT):
			if LOWER_BODY_MASK[i] == 0:
				var e_up: Vector3 = _upper_eulers[i]
				if u_smooth < 0.999:
					e_up = _upper_prev_eulers[i].lerp(e_up, u_smooth)
				_curr_eulers[i] = _curr_eulers[i].lerp(e_up, layer_w)

		var u_spine_sc: Vector3 = _upper_prev_spine_scale.lerp(_scratch_scales_upper[2], u_smooth) if u_smooth < 0.999 else _scratch_scales_upper[2]
		var u_head_sc: Vector3 = _upper_prev_head_scale.lerp(_scratch_scales_upper[3], u_smooth) if u_smooth < 0.999 else _scratch_scales_upper[3]
		final_spine_scale = final_spine_scale.lerp(u_spine_sc, layer_w)
		final_head_scale = final_head_scale.lerp(u_head_sc, layer_w)

	# 3) Continuous subtle micro-breathing & organic shoulder/head sway (only when stepping live)
	var is_grounded_pose: bool = final_hips_off.y <= 0.025 * h_scale_factor
	if run_dynamics and dt > 0.00001:
		var breath_a: float = sin(_breath_time_sec * 1.85)
		var breath_b: float = sin(_breath_time_sec * 2.95 + 1.1)
		var breath_c: float = cos(_breath_time_sec * 1.25 + 0.4)
		var active_clip_id: StringName = get_current_clip_id()
		var rest_amp: float = 1.0 if (active_clip_id == &"idle" or active_clip_id == &"builder_idle" or active_clip_id == &"dejected") else 0.45
		_curr_eulers[CharacterMeshBuilder.BONE_SPINE] += Vector3(breath_a * 1.1 * rest_amp, breath_c * 0.9 * rest_amp, breath_b * 0.7 * rest_amp)
		_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L] += Vector3(breath_b * 1.2 * rest_amp, 0.0, -breath_a * 1.3 * rest_amp)
		_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R] += Vector3(-breath_b * 1.1 * rest_amp, 0.0, breath_a * 1.2 * rest_amp)
		_curr_eulers[CharacterMeshBuilder.BONE_HEAD] += Vector3(breath_a * 0.8 * rest_amp, breath_c * 1.4 * rest_amp, breath_b * 0.9 * rest_amp)
		var chest_expand: float = 1.0 + breath_a * 0.007 * rest_amp
		final_spine_scale = Vector3(final_spine_scale.x * chest_expand, final_spine_scale.y * (1.0 + breath_a * 0.004 * rest_amp), final_spine_scale.z * chest_expand)

	# 4) Second-order spring-damper dynamics (real athletic weight, torso lag & whippy wrists!)
	if _springs_enabled and run_dynamics and dt > 0.00001:
		final_hips_off = _spring_hips_pos.step_vec3(final_hips_off, dt)
		_curr_eulers[CharacterMeshBuilder.BONE_HIPS] = _spring_hips_rot.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_HIPS], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_SPINE] = _spring_spine_rot.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SPINE], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L] = _spring_sh_l.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_L], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R] = _spring_sh_r.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_SHOULDER_R], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L] = _spring_el_l.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_L], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R] = _spring_el_r.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_ELBOW_R], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_WRIST_L] = _spring_wr_l.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_L], dt)
		_curr_eulers[CharacterMeshBuilder.BONE_WRIST_R] = _spring_wr_r.step_vec3(_curr_eulers[CharacterMeshBuilder.BONE_WRIST_R], dt)
	else:
		_reset_springs_to_current(final_hips_off)

	# 5) Head Gaze Stabilization (counter-rotates neck & head smoothly toward camera / hoop!)
	if _gaze_enabled and run_dynamics and dt > 0.00001:
		var gaze_w: float = _current_clip.gaze_weight if _current_clip != null else 0.75
		if _upper_clip != null and _upper_weight_current > 0.05:
			gaze_w = lerpf(gaze_w, _upper_clip.gaze_weight, _upper_weight_current)
		var target_gaze_deg: Vector3 = _compute_gaze_counter_rotation_deg(m, final_hips_off, gaze_w)
		var smooth_gaze_deg: Vector3 = _spring_gaze.step_vec3(target_gaze_deg, dt)
		_curr_eulers[CharacterMeshBuilder.BONE_NECK] += smooth_gaze_deg * 0.35
		_curr_eulers[CharacterMeshBuilder.BONE_HEAD] += smooth_gaze_deg * 0.65

	# 6) Convert final continuous Eulers to normalized Quaternions & apply to all 16 joints
	for i: int in range(PlayerRig.JOINT_COUNT):
		var q_final: Quaternion = Quaternion.from_euler(_curr_eulers[i] * DEG_TO_RAD).normalized()
		_curr_rotations[i] = q_final
		var joint: Node3D = _rig.get_joint_by_index(i)
		joint.position = _rig.get_joint_rest_position(i)
		joint.quaternion = q_final
		joint.scale = Vector3.ONE

	var hips_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	var spine_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_SPINE)
	var head_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HEAD)
	hips_node.position = _rig.get_joint_rest_position(CharacterMeshBuilder.BONE_HIPS) + final_hips_off
	hips_node.scale = final_hips_scale
	spine_node.scale = final_spine_scale
	head_node.scale = final_head_scale

	# 7) Analytical Foot-Floor Outsole Grounding Clamp (plants grounded sneakers cleanly at Y = 0.0!)
	_apply_foot_floor_grounding(m, hips_node, is_grounded_pose)

	# 8) Drive BallRig IK-lite from Upper-Body clip if active with ball, else from Base clip
	if _ball_rig != null:
		var ball_clip: AnimClipData = _current_clip
		var ball_t: float = _current_time_sec
		if _upper_clip != null and _upper_weight_current > 0.05 and BallRig.is_ik_active_for_mode(_upper_clip.ball_mode):
			ball_clip = _upper_clip
			ball_t = _upper_time_sec
		var active_ball_mode: StringName = ball_clip.ball_mode if ball_clip != null else BallRig.MODE_NONE
		var active_dur: float = ball_clip.duration_sec if ball_clip != null else 1.0
		var active_apex: float = ball_clip.apex_time_sec if (ball_clip != null and ball_clip.apex_time_sec > 0.0) else JUMP_SHOT_APEX_SEC
		_ball_rig.update_for_player(
			_rig,
			active_ball_mode,
			ball_t,
			active_dur,
			active_apex,
			false
		)

	# Unconditionally lock all 16 Skeleton3D bone poses & spine glyph attachment to Node3D joints!
	_rig.sync_skeleton_from_joints()


func _compute_gaze_counter_rotation_deg(
	m: CharacterMeshBuilder.RigMetrics,
	hips_off: Vector3,
	clip_gaze_w: float
) -> Vector3:
	if clip_gaze_w <= 0.01:
		return Vector3.ZERO
	var rig_xf: Transform3D = _rig.global_transform if _rig.is_inside_tree() else _rig.transform
	var q_hips: Quaternion = Quaternion.from_euler(_curr_eulers[CharacterMeshBuilder.BONE_HIPS] * DEG_TO_RAD)
	var q_spine: Quaternion = Quaternion.from_euler(_curr_eulers[CharacterMeshBuilder.BONE_SPINE] * DEG_TO_RAD)
	var xf_hips: Transform3D = Transform3D(Basis(q_hips), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIPS] + hips_off)
	var xf_spine: Transform3D = xf_hips * Transform3D(Basis(q_spine), m.joint_rest_locals[CharacterMeshBuilder.BONE_SPINE])
	var spine_world: Transform3D = rig_xf * xf_spine

	var head_local_center: Vector3 = (
		m.joint_rest_locals[CharacterMeshBuilder.BONE_NECK]
		+ m.joint_rest_locals[CharacterMeshBuilder.BONE_HEAD]
		+ Vector3(0.0, m.head_h * 0.55, 0.0)
	)
	var head_world: Vector3 = spine_world * head_local_center
	var to_target: Vector3 = _gaze_target_world - head_world
	if to_target.length_squared() < 0.04:
		return Vector3.ZERO

	var local_dir: Vector3 = (spine_world.basis.orthonormalized().inverse() * to_target).normalized()
	# Rig forward is -Z, left is -X, up is +Y:
	var yaw_deg: float = atan2(-local_dir.x, -local_dir.z) * RAD_TO_DEG
	var pitch_deg: float = asin(clampf(local_dir.y, -0.85, 0.85)) * RAD_TO_DEG

	# Smoothly attenuate gaze when target falls behind player (e.g., flipped to back jersey view)
	var hemi_w: float = 1.0 - _smoothstep(62.0, 96.0, absf(yaw_deg))
	var eff_w: float = clip_gaze_w * hemi_w
	if eff_w <= 0.005:
		return Vector3.ZERO

	# Subtract existing animated neck+head angles so eyes lock smoothly onto target without double-rotating
	var cur_nh: Vector3 = _curr_eulers[CharacterMeshBuilder.BONE_NECK] + _curr_eulers[CharacterMeshBuilder.BONE_HEAD]
	var desired_yaw: float = clampf(yaw_deg, -38.0, 38.0) - cur_nh.y
	var desired_pitch: float = clampf(pitch_deg, -20.0, 24.0) - cur_nh.x
	return Vector3(
		clampf(desired_pitch, -26.0, 26.0) * eff_w,
		clampf(desired_yaw, -40.0, 40.0) * eff_w,
		0.0
	)


func _apply_foot_floor_grounding(
	m: CharacterMeshBuilder.RigMetrics,
	hips_node: Node3D,
	is_grounded_pose: bool
) -> void:
	## Computes exact minimum sneaker outsole vertex Y across both ankles in rig-local space
	## (matching CharacterMeshBuilder._build_high_top_sneaker) and clamps grounded frames to Y = 0.0.
	var xf_hips: Transform3D = Transform3D(Basis(hips_node.quaternion).scaled(hips_node.scale), hips_node.position)

	var xf_hip_l: Transform3D = xf_hips * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIP_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIP_L])
	var xf_knee_l: Transform3D = xf_hip_l * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_KNEE_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_L])
	var xf_ankle_l: Transform3D = xf_knee_l * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_ANKLE_L]), m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_L])

	var xf_hip_r: Transform3D = xf_hips * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_HIP_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_HIP_R])
	var xf_knee_r: Transform3D = xf_hip_r * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_KNEE_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_KNEE_R])
	var xf_ankle_r: Transform3D = xf_knee_r * Transform3D(Basis(_curr_rotations[CharacterMeshBuilder.BONE_ANKLE_R]), m.joint_rest_locals[CharacterMeshBuilder.BONE_ANKLE_R])

	var hs: float = m.h_scale
	var sole_y: float = -m.joint_rest_globals[CharacterMeshBuilder.BONE_ANKLE_L].y
	var foot_w: float = 0.132 * hs * 1.07 * 0.5
	var foot_l: float = 0.308 * hs * 1.05 * 0.5
	var foot_z: float = -0.058 * hs
	var hw_in: float = foot_w * 0.74
	var hl_in: float = foot_l * 0.74
	var toe_z: float = foot_z - foot_l
	var heel_z: float = foot_z + foot_l
	var mid_f_z: float = foot_z - hl_in
	var mid_b_z: float = foot_z + hl_in

	var min_y: float = minf(
		_min_sole_y_for_ankle(xf_ankle_l, sole_y, hw_in, foot_w, toe_z, heel_z, mid_f_z, mid_b_z),
		_min_sole_y_for_ankle(xf_ankle_r, sole_y, hw_in, foot_w, toe_z, heel_z, mid_f_z, mid_b_z)
	)

	if is_grounded_pose:
		# Snap lowest shoe contact cleanly to court plane Y = 0.0 (zero hovering, zero floor sinking!)
		var shift_y: float = clampf(-min_y, -0.22 * hs, 0.26 * hs)
		hips_node.position.y += shift_y
	elif min_y < 0.0:
		# Airborne frames: never let shoes dip below hardwood plane
		hips_node.position.y += minf(-min_y, 0.26 * hs)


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


static func _register(clip: AnimClipData) -> void:
	var errs: PackedStringArray = clip.validate()
	assert(errs.is_empty(), "Invalid AnimClipData '%s': %s" % [String(clip.clip_id), ", ".join(errs)])
	_clip_library[clip.clip_id] = clip


static func _build_idle() -> AnimClipData:
	# Asymmetric NBA 2K triple-threat ready stance (staggered lead/trail feet, contra-body hips/spine,
	# trail heel light on ball of foot, live knees — IK-lite strictly OFF!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"idle"
	c.duration_sec = 1.60
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.75
	c.gaze_weight = 0.80

	var pose_a: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -14.0, -2.0),
		&"spine": Vector3(-11.0, 12.0, 2.0),
		&"neck": Vector3(4.0, 2.0, 0.0),
		&"head": Vector3(6.0, 2.0, -1.5),
		&"hip_l": Vector3(34.0, 4.0, -8.0),   # Lead foot stepped forward & planted flat (shin -14 + ankle +14 = 0)
		&"knee_l": Vector3(-48.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 4.0),
		&"hip_r": Vector3(18.0, -5.0, 9.0),   # Trail foot back & poised on ball of foot (shin -26 + ankle +18 = -8)
		&"knee_r": Vector3(-44.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -4.0),
		&"shoulder_l": Vector3(20.0, 0.0, -16.0),
		&"elbow_l": Vector3(48.0, 0.0, 14.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(14.0, 0.0, 18.0),
		&"elbow_r": Vector3(60.0, 0.0, -14.0),
		&"wrist_r": Vector3(-8.0, 0.0, 0.0),
	}
	var pose_b: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -9.0, 2.0),
		&"spine": Vector3(-13.0, 9.0, -2.0),
		&"neck": Vector3(5.0, 0.0, 0.0),
		&"head": Vector3(7.0, -2.0, 2.0),
		&"hip_l": Vector3(38.0, 4.0, -9.0),
		&"knee_l": Vector3(-54.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 4.0),
		&"hip_r": Vector3(24.0, -5.0, 10.0),
		&"knee_r": Vector3(-50.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -5.0),
		&"shoulder_l": Vector3(24.0, 0.0, -20.0),
		&"elbow_l": Vector3(56.0, 0.0, 16.0),
		&"wrist_l": Vector3(10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(18.0, 0.0, 15.0),
		&"elbow_r": Vector3(54.0, 0.0, -12.0),
		&"wrist_r": Vector3(-12.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(-0.015, -0.075, 0.0), pose_a, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.80, Vector3(0.018, -0.102, -0.01), pose_b, Vector3(1.02, 0.97, 1.02), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.60, Vector3(-0.015, -0.075, 0.0), pose_a, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_jog() -> AnimClipData:
	# Fluid 4-phase basketball jog with clear contra-body hips/spine yaw & full ankle heel-strike -> toe-off
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"jog"
	c.duration_sec = 0.72
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.reference_speed_mps = LOCO_JOG_REF_MPS
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85

	var strike_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -11.0, -3.5),  # Left leg drives forward -> hips yaw -11
		&"spine": Vector3(-11.0, 16.0, 4.0),  # Right shoulder drives forward -> spine counter-yaw +16!
		&"neck": Vector3(4.0, -4.0, 0.0),
		&"head": Vector3(6.0, -4.0, -1.5),
		&"hip_l": Vector3(42.0, 0.0, -4.0),
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 2.0),  # Heel-strike dorsiflexion
		&"hip_r": Vector3(-26.0, 0.0, 4.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"ankle_r": Vector3(-24.0, 0.0, 0.0), # Rear toe-off plantarflexion push!
		&"shoulder_l": Vector3(-30.0, 0.0, -10.0),
		&"elbow_l": Vector3(82.0, 0.0, 8.0),
		&"wrist_l": Vector3(14.0, 0.0, 0.0),
		&"shoulder_r": Vector3(36.0, 0.0, 10.0),
		&"elbow_r": Vector3(88.0, 0.0, -8.0),
		&"wrist_r": Vector3(-12.0, 0.0, 0.0),
	}
	var flight_a: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, -3.0, 2.0),
		&"spine": Vector3(-9.0, 4.0, -2.0),
		&"head": Vector3(6.0, -1.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -3.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(-12.0, 0.0, 0.0),
		&"hip_r": Vector3(16.0, 0.0, 3.0),
		&"knee_r": Vector3(-66.0, 0.0, 0.0),
		&"ankle_r": Vector3(8.0, 0.0, 0.0),
		&"shoulder_l": Vector3(6.0, 0.0, -8.0),
		&"elbow_l": Vector3(76.0, 0.0, 6.0),
		&"wrist_l": Vector3(-4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(4.0, 0.0, 8.0),
		&"elbow_r": Vector3(76.0, 0.0, -6.0),
		&"wrist_r": Vector3(4.0, 0.0, 0.0),
	}
	var strike_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, 11.0, 3.5),   # Right leg drives forward -> hips yaw +11
		&"spine": Vector3(-11.0, -16.0, -4.0), # Left shoulder drives forward -> spine counter-yaw -16!
		&"neck": Vector3(4.0, 4.0, 0.0),
		&"head": Vector3(6.0, 4.0, 1.5),
		&"hip_r": Vector3(42.0, 0.0, 4.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(16.0, 0.0, -2.0),
		&"hip_l": Vector3(-26.0, 0.0, -4.0),
		&"knee_l": Vector3(-36.0, 0.0, 0.0),
		&"ankle_l": Vector3(-24.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-30.0, 0.0, 10.0),
		&"elbow_r": Vector3(82.0, 0.0, -8.0),
		&"wrist_r": Vector3(14.0, 0.0, 0.0),
		&"shoulder_l": Vector3(36.0, 0.0, -10.0),
		&"elbow_l": Vector3(88.0, 0.0, 8.0),
		&"wrist_l": Vector3(-12.0, 0.0, 0.0),
	}
	var flight_b: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, 3.0, -2.0),
		&"spine": Vector3(-9.0, -4.0, 2.0),
		&"head": Vector3(6.0, 1.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 3.0),
		&"knee_r": Vector3(-28.0, 0.0, 0.0),
		&"ankle_r": Vector3(-12.0, 0.0, 0.0),
		&"hip_l": Vector3(16.0, 0.0, -3.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_l": Vector3(4.0, 0.0, -8.0),
		&"elbow_l": Vector3(76.0, 0.0, 6.0),
		&"wrist_l": Vector3(4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(6.0, 0.0, 8.0),
		&"elbow_r": Vector3(76.0, 0.0, -6.0),
		&"wrist_r": Vector3(-4.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(-0.02, -0.045, 0.0), strike_l, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.18, Vector3(0.0, 0.045, 0.0), flight_a, Vector3(0.98, 1.03, 0.98), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.36, Vector3(0.02, -0.045, 0.0), strike_r, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.54, Vector3(0.0, 0.045, 0.0), flight_b, Vector3(0.98, 1.03, 0.98), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.72, Vector3(-0.02, -0.045, 0.0), strike_l, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_sprint() -> AnimClipData:
	# Explosive full-court NBA sprint: heavy contra-body torsion (hips +-15 deg vs spine -+24 deg),
	# aggressive ankle toe-off (-30 deg -> +18 deg = 48 deg articulation!), and driving arms
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"sprint"
	c.duration_sec = 0.48
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.reference_speed_mps = LOCO_SPRINT_REF_MPS
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85

	var drive_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -15.0, -5.0),
		&"spine": Vector3(-23.0, 24.0, 5.5),
		&"neck": Vector3(8.0, -6.0, 0.0),
		&"head": Vector3(14.0, -6.0, -2.0),
		&"hip_l": Vector3(66.0, 0.0, -4.0),
		&"knee_l": Vector3(-48.0, 0.0, 0.0),
		&"ankle_l": Vector3(18.0, 0.0, 2.0),  # Lead dorsiflexion ready to attack ground
		&"hip_r": Vector3(-46.0, 0.0, 4.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(-30.0, 0.0, 0.0), # Explosive rear toe-off!
		&"shoulder_l": Vector3(-54.0, 0.0, -12.0),
		&"elbow_l": Vector3(98.0, 0.0, 10.0),
		&"wrist_l": Vector3(18.0, 0.0, 0.0),
		&"shoulder_r": Vector3(60.0, 0.0, 12.0),
		&"elbow_r": Vector3(104.0, 0.0, -10.0),
		&"wrist_r": Vector3(-16.0, 0.0, 0.0),
	}
	var float_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -9.0, -2.0),
		&"spine": Vector3(-21.0, 15.0, 2.0),
		&"head": Vector3(14.0, -4.0, 0.0),
		&"hip_l": Vector3(38.0, 0.0, -3.0),
		&"knee_l": Vector3(-26.0, 0.0, 0.0),
		&"ankle_l": Vector3(-14.0, 0.0, 0.0),
		&"hip_r": Vector3(-12.0, 0.0, 3.0),
		&"knee_r": Vector3(-78.0, 0.0, 0.0), # Tight rear heel recovery fold!
		&"ankle_r": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-22.0, 0.0, -10.0),
		&"elbow_l": Vector3(92.0, 0.0, 8.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(34.0, 0.0, 10.0),
		&"elbow_r": Vector3(96.0, 0.0, -8.0),
		&"wrist_r": Vector3(-8.0, 0.0, 0.0),
	}
	var drive_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, 15.0, 5.0),
		&"spine": Vector3(-23.0, -24.0, -5.5),
		&"neck": Vector3(8.0, 6.0, 0.0),
		&"head": Vector3(14.0, 6.0, 2.0),
		&"hip_r": Vector3(66.0, 0.0, 4.0),
		&"knee_r": Vector3(-48.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -2.0),
		&"hip_l": Vector3(-46.0, 0.0, -4.0),
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"ankle_l": Vector3(-30.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-54.0, 0.0, 12.0),
		&"elbow_r": Vector3(98.0, 0.0, -10.0),
		&"wrist_r": Vector3(18.0, 0.0, 0.0),
		&"shoulder_l": Vector3(60.0, 0.0, -12.0),
		&"elbow_l": Vector3(104.0, 0.0, 10.0),
		&"wrist_l": Vector3(-16.0, 0.0, 0.0),
	}
	var float_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 9.0, 2.0),
		&"spine": Vector3(-21.0, -15.0, -2.0),
		&"head": Vector3(14.0, 4.0, 0.0),
		&"hip_r": Vector3(38.0, 0.0, 3.0),
		&"knee_r": Vector3(-26.0, 0.0, 0.0),
		&"ankle_r": Vector3(-14.0, 0.0, 0.0),
		&"hip_l": Vector3(-12.0, 0.0, -3.0),
		&"knee_l": Vector3(-78.0, 0.0, 0.0),
		&"ankle_l": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-22.0, 0.0, 10.0),
		&"elbow_r": Vector3(92.0, 0.0, -8.0),
		&"wrist_r": Vector3(8.0, 0.0, 0.0),
		&"shoulder_l": Vector3(34.0, 0.0, -10.0),
		&"elbow_l": Vector3(96.0, 0.0, 8.0),
		&"wrist_l": Vector3(-8.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(-0.025, -0.065, 0.0), drive_l, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.12, Vector3(0.0, 0.075, 0.0), float_l, Vector3(0.96, 1.05, 0.96), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.24, Vector3(0.025, -0.065, 0.0), drive_r, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.36, Vector3(0.0, 0.075, 0.0), float_r, Vector3(0.96, 1.05, 0.96), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.48, Vector3(-0.025, -0.065, 0.0), drive_l, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_dribble(is_left: bool) -> AnimClipData:
	# Authentic 2K pocket-dribble rhythm:
	# 0.00..0.17: waist-high float/hang pocket (hips ride ball laterally, chest poised!)
	# 0.17..0.30: fast downward wrist pound (SNAP_OUT drop into floor impact)
	# 0.30..0.44: crisp elastic rebound rise back up into pocket
	# 0.44..0.60: cushion & ride into next hang
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dribble_l" if is_left else &"dribble_r"
	c.duration_sec = 0.60
	c.looping = true
	c.ball_mode = BallRig.MODE_DRIBBLE_L if is_left else BallRig.MODE_DRIBBLE_R
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85
	var s: float = -1.0 if is_left else 1.0

	var pocket_hang: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, s * -16.0, s * -3.5), # Shielding hips angled opposite to spine -> contra-body torsion!
		&"spine": Vector3(-15.0, s * 19.0, s * 5.0),
		&"neck": Vector3(6.0, s * -4.0, 0.0),
		&"head": Vector3(10.0, s * -4.0, s * -2.0),
		&"hip_l": Vector3(38.0 if not is_left else 22.0, 4.0, -11.0),
		&"knee_l": Vector3(-56.0 if not is_left else -50.0, 0.0, 0.0),
		&"ankle_l": Vector3(18.0 if not is_left else 18.0, 0.0, 6.0),
		&"hip_r": Vector3(22.0 if not is_left else 38.0, -4.0, 11.0),
		&"knee_r": Vector3(-50.0 if not is_left else -56.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0 if not is_left else 18.0, 0.0, -6.0),
		&"shoulder_l": Vector3(28.0 if is_left else 24.0, 0.0, -16.0 if is_left else -30.0),
		&"elbow_l": Vector3(72.0 if is_left else 84.0, 0.0, 14.0),
		&"wrist_l": Vector3(16.0 if is_left else 4.0, 0.0, 0.0),
		&"shoulder_r": Vector3(28.0 if not is_left else 24.0, 0.0, 16.0 if not is_left else 30.0),
		&"elbow_r": Vector3(72.0 if not is_left else 84.0, 0.0, -14.0),
		&"wrist_r": Vector3(16.0 if not is_left else 4.0, 0.0, 0.0),
	}
	var pound_push: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, s * -19.0, s * 2.5),
		&"spine": Vector3(-24.0, s * 22.0, s * 7.5),
		&"neck": Vector3(9.0, s * -5.0, 0.0),
		&"head": Vector3(14.0, s * -6.0, s * -3.0),
		&"hip_l": Vector3(46.0 if not is_left else 24.0, 4.0, -12.0),
		&"knee_l": Vector3(-68.0 if not is_left else -58.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0 if not is_left else 8.0, 0.0, 6.0),
		&"hip_r": Vector3(24.0 if not is_left else 46.0, -4.0, 12.0),
		&"knee_r": Vector3(-58.0 if not is_left else -68.0, 0.0, 0.0),
		&"ankle_r": Vector3(8.0 if not is_left else 24.0, 0.0, -6.0),
		&"shoulder_l": Vector3(50.0 if is_left else 28.0, 0.0, -14.0 if is_left else -34.0),
		&"elbow_l": Vector3(26.0 if is_left else 88.0, 0.0, 14.0),
		&"wrist_l": Vector3(-42.0 if is_left else 4.0, 0.0, 0.0), # Crisp wrist snap into hardwood!
		&"shoulder_r": Vector3(50.0 if not is_left else 28.0, 0.0, 14.0 if not is_left else 34.0),
		&"elbow_r": Vector3(26.0 if not is_left else 88.0, 0.0, -14.0),
		&"wrist_r": Vector3(-42.0 if not is_left else 4.0, 0.0, 0.0),
	}
	var ride_catch: Dictionary[StringName, Vector3] = pocket_hang.duplicate()
	ride_catch[&"hips"] = Vector3(-2.0, s * -13.0, s * -5.0)
	ride_catch[&"spine"] = Vector3(-13.0, s * 16.0, s * 3.5)
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(s * 0.03, -0.11, 0.0), pocket_hang, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.17, Vector3(s * 0.045, -0.10, -0.01), ride_catch, Vector3(1.00, 1.00, 1.00), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.30, Vector3(s * -0.01, -0.16, -0.03), pound_push, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.45, Vector3(s * 0.035, -0.105, 0.0), pocket_hang, Vector3(1.00, 1.00, 1.00), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.60, Vector3(s * 0.03, -0.11, 0.0), pocket_hang, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
	]
	return c


static func _build_crossover() -> AnimClipData:
	# Genuine shoulder-drop head-fake -> violent low hip drop & plant -> snappy whip across knees
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"crossover"
	c.duration_sec = 0.84
	c.looping = true
	c.ball_mode = BallRig.MODE_CROSSOVER
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.65

	var fake_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -16.0, 8.0),
		&"spine": Vector3(-22.0, 14.0, 14.0), # Hard shoulder drop fake right!
		&"neck": Vector3(6.0, -10.0, -4.0),
		&"head": Vector3(12.0, -16.0, -6.0),  # Eyes sell the fake right!
		&"hip_l": Vector3(32.0, 4.0, -18.0),
		&"knee_l": Vector3(-54.0, 0.0, 0.0),
		&"ankle_l": Vector3(20.0, 0.0, 12.0),
		&"hip_r": Vector3(48.0, -6.0, 22.0),  # Hard right plant foot loading up!
		&"knee_r": Vector3(-72.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -14.0),
		&"shoulder_r": Vector3(34.0, 0.0, 24.0),
		&"elbow_r": Vector3(70.0, 0.0, -16.0),
		&"wrist_r": Vector3(18.0, 0.0, 0.0),
		&"shoulder_l": Vector3(28.0, 0.0, -28.0),
		&"elbow_l": Vector3(78.0, 0.0, 18.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
	}
	var snap_cross_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, 8.0, -4.0),
		&"spine": Vector3(-30.0, -12.0, -6.0),
		&"neck": Vector3(10.0, 6.0, 2.0),
		&"head": Vector3(18.0, 8.0, 3.0),
		&"hip_l": Vector3(52.0, 0.0, -16.0),
		&"knee_l": Vector3(-80.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 8.0),
		&"hip_r": Vector3(42.0, 0.0, 18.0),
		&"knee_r": Vector3(-70.0, 0.0, 0.0),
		&"ankle_r": Vector3(-16.0, 0.0, -10.0), # Pushing hard off right ball of foot!
		&"shoulder_r": Vector3(54.0, 0.0, -10.0),
		&"elbow_r": Vector3(36.0, 0.0, -24.0),
		&"wrist_r": Vector3(-48.0, 0.0, -18.0), # Violent cross-body wrist whip!
		&"shoulder_l": Vector3(44.0, 0.0, -12.0),
		&"elbow_l": Vector3(58.0, 0.0, 24.0),
		&"wrist_l": Vector3(22.0, 0.0, 0.0),
	}
	var fake_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 16.0, -8.0),
		&"spine": Vector3(-22.0, -14.0, -14.0),
		&"neck": Vector3(6.0, 10.0, 4.0),
		&"head": Vector3(12.0, 16.0, 6.0),
		&"hip_l": Vector3(48.0, 6.0, -22.0),
		&"knee_l": Vector3(-72.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 14.0),
		&"hip_r": Vector3(32.0, -4.0, 18.0),
		&"knee_r": Vector3(-54.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -12.0),
		&"shoulder_l": Vector3(34.0, 0.0, -24.0),
		&"elbow_l": Vector3(70.0, 0.0, 16.0),
		&"wrist_l": Vector3(18.0, 0.0, 0.0),
		&"shoulder_r": Vector3(28.0, 0.0, 28.0),
		&"elbow_r": Vector3(78.0, 0.0, -18.0),
		&"wrist_r": Vector3(8.0, 0.0, 0.0),
	}
	var snap_cross_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, -8.0, 4.0),
		&"spine": Vector3(-30.0, 12.0, 6.0),
		&"neck": Vector3(10.0, -6.0, -2.0),
		&"head": Vector3(18.0, -8.0, -3.0),
		&"hip_l": Vector3(42.0, 0.0, -18.0),
		&"knee_l": Vector3(-70.0, 0.0, 0.0),
		&"ankle_l": Vector3(-16.0, 0.0, 10.0),
		&"hip_r": Vector3(52.0, 0.0, 16.0),
		&"knee_r": Vector3(-80.0, 0.0, 0.0),
		&"ankle_r": Vector3(26.0, 0.0, -8.0),
		&"shoulder_l": Vector3(54.0, 0.0, 10.0),
		&"elbow_l": Vector3(36.0, 0.0, 24.0),
		&"wrist_l": Vector3(-48.0, 0.0, 18.0),
		&"shoulder_r": Vector3(44.0, 0.0, 12.0),
		&"elbow_r": Vector3(58.0, 0.0, -24.0),
		&"wrist_r": Vector3(22.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.16, -0.14, 0.0), fake_r, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.20, Vector3(-0.02, -0.21, -0.06), snap_cross_l, Vector3(1.06, 0.92, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.42, Vector3(-0.16, -0.14, 0.0), fake_l, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.62, Vector3(0.02, -0.21, -0.06), snap_cross_r, Vector3(1.06, 0.92, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.84, Vector3(0.16, -0.14, 0.0), fake_r, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_step_back() -> AnimClipData:
	# Hard downhill jab-drive -> violent push-off separation hop -> cushioned gather -> balanced step-back jumper
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"step_back"
	c.duration_sec = 0.96
	c.looping = true
	c.apex_time_sec = 0.64
	c.ball_mode = BallRig.MODE_SHOT
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85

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
		&"spine": Vector3(-12.0, 8.0, 0.0),
		&"head": Vector3(10.0, 4.0, 0.0),
		&"hip_l": Vector3(42.0, 0.0, -11.0),
		&"knee_l": Vector3(-64.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 4.0),
		&"hip_r": Vector3(34.0, 0.0, 11.0),
		&"knee_r": Vector3(-58.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -4.0),
		&"shoulder_l": Vector3(98.0, 0.0, -8.0),
		&"elbow_l": Vector3(62.0, 0.0, 14.0),
		&"shoulder_r": Vector3(114.0, 0.0, 4.0),
		&"elbow_r": Vector3(70.0, 0.0, -6.0),
	}
	var release_fade: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(4.0, -10.0, 0.0),
		&"spine": Vector3(9.0, 4.0, 0.0),
		&"head": Vector3(-6.0, 6.0, 0.0),
		&"hip_l": Vector3(14.0, 0.0, -8.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"ankle_l": Vector3(-28.0, 0.0, 0.0),
		&"hip_r": Vector3(22.0, 0.0, 7.0), # Subtle shooting-leg forward sway!
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(128.0, 0.0, -12.0),
		&"elbow_l": Vector3(22.0, 0.0, 10.0),
		&"shoulder_r": Vector3(162.0, 0.0, 4.0),
		&"elbow_r": Vector3(8.0, 0.0, 0.0),
		&"wrist_r": Vector3(-64.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.16, -0.22), jab_drive, Vector3(1.05, 0.93, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.26, Vector3(0.0, 0.14, 0.10), sep_hop, Vector3(0.95, 1.06, 0.95), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.44, Vector3(0.0, -0.13, 0.28), brake_plant, Vector3(1.05, 0.93, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.64, Vector3(0.0, 0.36, 0.34), release_fade, Vector3(0.94, 1.08, 0.94), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.96, Vector3(0.0, -0.14, -0.16), jab_drive, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_jump_shot() -> AnimClipData:
	# Textbook NBA 2K one-motion jumper locked strictly to 0.55s vertical apex!
	# Staggered catch -> coiled dip -> explosive triple-extension (ankle -30 deg) -> exact 0.55s apex
	# with tucked shooting elbow & crisp gooseneck wrist flick -> subtle kick-out -> cushioned landing
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"jump_shot"
	c.duration_sec = 1.24
	c.looping = true
	c.apex_time_sec = JUMP_SHOT_APEX_SEC
	c.ball_mode = BallRig.MODE_SHOT
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85

	var catch_pose: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -10.0, 0.0),  # Slight shooting-side hip angle (natural NBA alignment!)
		&"spine": Vector3(-8.0, 6.0, 0.0),
		&"head": Vector3(6.0, 4.0, 0.0),
		&"hip_l": Vector3(18.0, 2.0, -7.0),
		&"knee_l": Vector3(-36.0, 0.0, 0.0),
		&"ankle_l": Vector3(16.0, 0.0, 3.0),
		&"hip_r": Vector3(26.0, -3.0, 7.0),  # Shooting-side right foot slightly forward!
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -3.0),
		&"shoulder_l": Vector3(36.0, 0.0, -10.0),
		&"elbow_l": Vector3(74.0, 0.0, 14.0),
		&"shoulder_r": Vector3(40.0, 0.0, 8.0),
		&"elbow_r": Vector3(82.0, 0.0, -10.0),
		&"wrist_r": Vector3(14.0, 0.0, 0.0),
	}
	var dip_pose: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -12.0, 0.0),
		&"spine": Vector3(-16.0, 7.0, 0.0),
		&"neck": Vector3(6.0, 2.0, 0.0),
		&"head": Vector3(10.0, 4.0, 0.0),
		&"hip_l": Vector3(46.0, 2.0, -8.0),
		&"knee_l": Vector3(-74.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 3.0), # Loaded ankle dorsiflexion!
		&"hip_r": Vector3(52.0, -3.0, 8.0),
		&"knee_r": Vector3(-78.0, 0.0, 0.0),
		&"ankle_r": Vector3(26.0, 0.0, -3.0),
		&"shoulder_l": Vector3(54.0, 0.0, -8.0),
		&"elbow_l": Vector3(86.0, 0.0, 14.0),
		&"shoulder_r": Vector3(62.0, 0.0, 4.0), # Shooting elbow tucked vertically under ball!
		&"elbow_r": Vector3(96.0, 0.0, -6.0),
		&"wrist_r": Vector3(34.0, 0.0, 0.0),   # Cocked shooting wrist loaded back!
	}
	var rise_pose: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(2.0, -10.0, 0.0),
		&"spine": Vector3(3.0, 4.0, 0.0),
		&"neck": Vector3(-2.0, 2.0, 0.0),
		&"head": Vector3(-4.0, 4.0, 0.0),
		&"hip_l": Vector3(8.0, 0.0, -5.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"ankle_l": Vector3(-28.0, 0.0, 0.0), # Explosive triple-extension toe-off!
		&"hip_r": Vector3(14.0, 0.0, 5.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(118.0, 0.0, -8.0),
		&"elbow_l": Vector3(54.0, 0.0, 14.0),
		&"shoulder_r": Vector3(130.0, 0.0, 3.0),
		&"elbow_r": Vector3(64.0, 0.0, -4.0),
		&"wrist_r": Vector3(24.0, 0.0, 0.0),
	}
	var apex_release: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(4.0, -11.0, 0.0),
		&"spine": Vector3(7.0, 4.0, 0.0),
		&"neck": Vector3(-4.0, 3.0, 0.0),
		&"head": Vector3(-6.0, 5.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -5.0),
		&"knee_l": Vector3(-10.0, 0.0, 0.0),
		&"ankle_l": Vector3(-32.0, 0.0, 0.0),
		&"hip_r": Vector3(18.0, 0.0, 5.0),  # Subtle athletic forward sway/kick-out!
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"ankle_r": Vector3(-30.0, 0.0, 0.0),
		&"shoulder_l": Vector3(132.0, 0.0, -16.0), # Guide hand peeling off cleanly
		&"elbow_l": Vector3(20.0, 0.0, 12.0),
		&"shoulder_r": Vector3(164.0, 0.0, 3.0),
		&"elbow_r": Vector3(6.0, 0.0, 0.0),
		&"wrist_r": Vector3(-70.0, 0.0, 0.0), # Crisp gooseneck wrist flick & hold!
	}
	var hold_descent: Dictionary[StringName, Vector3] = apex_release.duplicate()
	hold_descent[&"hip_l"] = Vector3(14.0, 0.0, -6.0)
	hold_descent[&"knee_l"] = Vector3(-18.0, 0.0, 0.0)
	hold_descent[&"ankle_l"] = Vector3(-12.0, 0.0, 0.0)
	hold_descent[&"hip_r"] = Vector3(18.0, 0.0, 6.0)
	hold_descent[&"knee_r"] = Vector3(-20.0, 0.0, 0.0)
	hold_descent[&"ankle_r"] = Vector3(-12.0, 0.0, 0.0)
	var land_pose: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -9.0, 0.0),
		&"spine": Vector3(-14.0, 6.0, 0.0),
		&"head": Vector3(10.0, 4.0, 0.0),
		&"hip_l": Vector3(36.0, 2.0, -8.0),
		&"knee_l": Vector3(-60.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 3.0),
		&"hip_r": Vector3(40.0, -2.0, 8.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -3.0),
		&"shoulder_l": Vector3(42.0, 0.0, -16.0),
		&"elbow_l": Vector3(40.0, 0.0, 10.0),
		&"shoulder_r": Vector3(116.0, 0.0, 6.0),
		&"elbow_r": Vector3(18.0, 0.0, 0.0),
		&"wrist_r": Vector3(-56.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.06, 0.0), catch_pose, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
		AnimKeyframeData.create(0.16, Vector3(0.0, -0.18, 0.0), dip_pose, Vector3(1.06, 0.92, 1.06), Vector3(1.04, 0.95, 1.04), Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.36, Vector3(0.0, 0.29, -0.02), rise_pose, Vector3(0.94, 1.08, 0.94), Vector3(0.96, 1.06, 0.96), Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.55, Vector3(0.0, 0.56, -0.04), apex_release, Vector3(0.94, 1.09, 0.94), Vector3(0.96, 1.06, 0.96), Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.76, Vector3(0.0, 0.28, -0.03), hold_descent, Vector3(0.98, 1.02, 0.98), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.98, Vector3(0.0, -0.13, 0.0), land_pose, Vector3(1.06, 0.93, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.24, Vector3(0.0, -0.06, 0.0), catch_pose, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_layup() -> AnimClipData:
	# Penultimate gather stride -> explosive left-foot launch + driving right knee -> high finger-roll -> cushioned land
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"layup"
	c.duration_sec = 1.12
	c.looping = true
	c.apex_time_sec = 0.56
	c.ball_mode = BallRig.MODE_LAYUP
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.80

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
		&"hip_r": Vector3(68.0, 0.0, 6.0),  # Lead right knee driving upward!
		&"knee_r": Vector3(-94.0, 0.0, 0.0),
		&"ankle_r": Vector3(-14.0, 0.0, 0.0),
		&"hip_l": Vector3(-16.0, 0.0, -4.0),
		&"knee_l": Vector3(-12.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0), # Explosive left takeoff toe-off!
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
		&"shoulder_r": Vector3(174.0, 0.0, 8.0),
		&"elbow_r": Vector3(6.0, 0.0, 0.0),
		&"wrist_r": Vector3(38.0, 0.0, 0.0), # Soft upward finger-roll flick!
		&"shoulder_l": Vector3(22.0, 0.0, -36.0),
		&"elbow_l": Vector3(48.0, 0.0, 12.0),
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
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.14, 0.14), gather, Vector3(1.05, 0.93, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.24, Vector3(0.0, 0.22, 0.0), takeoff, Vector3(0.95, 1.07, 0.95), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.56, Vector3(0.0, 0.62, -0.14), finger_roll, Vector3(0.93, 1.10, 0.93), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.86, Vector3(0.0, -0.14, -0.12), land_cushion, Vector3(1.06, 0.92, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.12, Vector3(0.0, -0.14, 0.14), gather, Vector3(1.05, 0.93, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_dunk() -> AnimClipData:
	# Gathered penultimate punch -> explosive vertical launch + tomahawk cock-back -> violent flush -> heavy cushion landing
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dunk"
	c.duration_sec = 1.26
	c.looping = true
	c.apex_time_sec = 0.62
	c.ball_mode = BallRig.MODE_DUNK
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.75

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
		&"spine": Vector3(20.0, -26.0, -8.0), # Big athletic chest arch & contra-body coil!
		&"head": Vector3(-16.0, 18.0, 0.0),
		&"hip_l": Vector3(-18.0, 0.0, -8.0),
		&"knee_l": Vector3(-58.0, 0.0, 0.0),
		&"ankle_l": Vector3(-34.0, 0.0, 0.0),
		&"hip_r": Vector3(44.0, 0.0, 8.0),   # Lead knee driving high!
		&"knee_r": Vector3(-84.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_r": Vector3(208.0, 0.0, 22.0), # Tomahawk cock-back!
		&"elbow_r": Vector3(46.0, 0.0, -10.0),
		&"wrist_r": Vector3(26.0, 0.0, 0.0),
		&"shoulder_l": Vector3(52.0, 0.0, -50.0),
		&"elbow_l": Vector3(40.0, 0.0, 14.0),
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
		&"shoulder_r": Vector3(134.0, 0.0, 8.0), # Violent downward flush!
		&"elbow_r": Vector3(10.0, 0.0, 0.0),
		&"wrist_r": Vector3(-72.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-32.0, 0.0, -38.0),
		&"elbow_l": Vector3(44.0, 0.0, 8.0),
	}
	var heavy_land: Dictionary[StringName, Vector3] = crouch.duplicate()
	heavy_land[&"hip_l"] = Vector3(54.0, 0.0, -12.0)
	heavy_land[&"knee_l"] = Vector3(-86.0, 0.0, 0.0)
	heavy_land[&"hip_r"] = Vector3(58.0, 0.0, 12.0)
	heavy_land[&"knee_r"] = Vector3(-88.0, 0.0, 0.0)
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.22, 0.16), crouch, Vector3(1.08, 0.89, 1.08), Vector3(1.05, 0.94, 1.05), Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.38, Vector3(0.0, 0.72, 0.0), cock_back, Vector3(0.91, 1.12, 0.91), Vector3(0.94, 1.08, 0.94), Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.62, Vector3(0.0, 0.78, -0.14), slam_flush, Vector3(0.93, 1.10, 0.93), Vector3(0.96, 1.06, 0.96), Vector3(1.06, 1.06, 1.06), AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.96, Vector3(0.0, -0.20, -0.10), heavy_land, Vector3(1.09, 0.88, 1.09), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.26, Vector3(0.0, -0.22, 0.16), crouch, Vector3(1.08, 0.89, 1.08), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_block() -> AnimClipData:
	# Asymmetric help-defense stance -> deep coil -> explosive +0.54m vertical swat -> crisp chop -> cushioned land
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"block"
	c.duration_sec = 1.06
	c.looping = true
	c.apex_time_sec = 0.42
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.80

	var ready_def: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -10.0, 0.0),
		&"spine": Vector3(-15.0, 10.0, 0.0),
		&"head": Vector3(11.0, 0.0, 0.0),
		&"hip_l": Vector3(36.0, 2.0, -11.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 4.0),
		&"hip_r": Vector3(24.0, -4.0, 11.0),
		&"knee_r": Vector3(-48.0, 0.0, 0.0),
		&"ankle_r": Vector3(16.0, 0.0, -4.0),
		&"shoulder_l": Vector3(26.0, 0.0, -28.0),
		&"elbow_l": Vector3(64.0, 0.0, 10.0),
		&"shoulder_r": Vector3(32.0, 0.0, 24.0),
		&"elbow_r": Vector3(68.0, 0.0, -10.0),
	}
	var coil_dip: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-6.0, 8.0, 0.0),
		&"spine": Vector3(-24.0, -10.0, 0.0),
		&"head": Vector3(16.0, 4.0, 0.0),
		&"hip_l": Vector3(56.0, 0.0, -12.0),
		&"knee_l": Vector3(-86.0, 0.0, 0.0),
		&"ankle_l": Vector3(30.0, 0.0, 4.0),
		&"hip_r": Vector3(50.0, 0.0, 12.0),
		&"knee_r": Vector3(-82.0, 0.0, 0.0),
		&"ankle_r": Vector3(28.0, 0.0, -4.0),
		&"shoulder_l": Vector3(-24.0, 0.0, -22.0),
		&"elbow_l": Vector3(74.0, 0.0, 8.0),
		&"shoulder_r": Vector3(-28.0, 0.0, 22.0),
		&"elbow_r": Vector3(78.0, 0.0, -8.0),
	}
	var swat_peak: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(3.0, -12.0, -3.0),
		&"spine": Vector3(9.0, 16.0, -5.0),
		&"head": Vector3(-14.0, -6.0, 0.0),
		&"hip_l": Vector3(8.0, 0.0, -6.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"ankle_l": Vector3(-32.0, 0.0, 0.0),
		&"hip_r": Vector3(24.0, 0.0, 6.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_r": Vector3(178.0, 0.0, 10.0),
		&"elbow_r": Vector3(6.0, 0.0, 0.0),
		&"wrist_r": Vector3(-14.0, 0.0, 0.0),
		&"shoulder_l": Vector3(144.0, 0.0, -28.0),
		&"elbow_l": Vector3(26.0, 0.0, 8.0),
	}
	var swat_chop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, 8.0, 2.0),
		&"spine": Vector3(-7.0, -12.0, 4.0),
		&"head": Vector3(4.0, 4.0, 0.0),
		&"hip_l": Vector3(16.0, 0.0, -6.0),
		&"knee_l": Vector3(-26.0, 0.0, 0.0),
		&"ankle_l": Vector3(-18.0, 0.0, 0.0),
		&"hip_r": Vector3(20.0, 0.0, 6.0),
		&"knee_r": Vector3(-30.0, 0.0, 0.0),
		&"ankle_r": Vector3(-18.0, 0.0, 0.0),
		&"shoulder_r": Vector3(136.0, 0.0, -14.0),
		&"elbow_r": Vector3(14.0, 0.0, 0.0),
		&"wrist_r": Vector3(-60.0, 0.0, 0.0),
		&"shoulder_l": Vector3(110.0, 0.0, -34.0),
		&"elbow_l": Vector3(40.0, 0.0, 10.0),
	}
	var land_absorb: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -6.0, 0.0),
		&"spine": Vector3(-20.0, 8.0, 0.0),
		&"head": Vector3(14.0, -2.0, 0.0),
		&"hip_l": Vector3(48.0, 0.0, -12.0),
		&"knee_l": Vector3(-78.0, 0.0, 0.0),
		&"ankle_l": Vector3(30.0, 0.0, 4.0),
		&"hip_r": Vector3(42.0, 0.0, 12.0),
		&"knee_r": Vector3(-72.0, 0.0, 0.0),
		&"ankle_r": Vector3(28.0, 0.0, -4.0),
		&"shoulder_l": Vector3(34.0, 0.0, -32.0),
		&"elbow_l": Vector3(58.0, 0.0, 12.0),
		&"shoulder_r": Vector3(68.0, 0.0, 22.0),
		&"elbow_r": Vector3(44.0, 0.0, -8.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.10, 0.0), ready_def, Vector3(1.02, 0.97, 1.02), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
		AnimKeyframeData.create(0.16, Vector3(0.0, -0.22, 0.04), coil_dip, Vector3(1.06, 0.91, 1.06), Vector3(1.03, 0.96, 1.03), Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.42, Vector3(0.0, 0.54, -0.06), swat_peak, Vector3(0.93, 1.10, 0.93), Vector3(0.96, 1.06, 0.96), Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.58, Vector3(0.0, 0.40, -0.08), swat_chop, Vector3(0.96, 1.05, 0.96), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.84, Vector3(0.0, -0.18, -0.02), land_absorb, Vector3(1.06, 0.92, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.06, Vector3(0.0, -0.10, 0.0), ready_def, Vector3(1.02, 0.97, 1.02), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_steal() -> AnimClipData:
	# Asymmetric active-hands defense -> explosive lunge poke-swipe -> cross-body recoil -> recovery
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"steal"
	c.duration_sec = 0.86
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.80

	var def_stance: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -12.0, 0.0),
		&"spine": Vector3(-20.0, 12.0, 0.0),
		&"head": Vector3(16.0, 0.0, 0.0),
		&"hip_l": Vector3(46.0, 4.0, -18.0),
		&"knee_l": Vector3(-72.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 8.0),
		&"hip_r": Vector3(34.0, -6.0, 22.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -10.0),
		&"shoulder_l": Vector3(32.0, 0.0, -44.0),
		&"elbow_l": Vector3(56.0, 0.0, 12.0),
		&"shoulder_r": Vector3(24.0, 0.0, 42.0),
		&"elbow_r": Vector3(64.0, 0.0, -12.0),
	}
	var lunge_reach: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, 22.0, -7.0),
		&"spine": Vector3(-30.0, 30.0, -8.0),
		&"head": Vector3(22.0, -28.0, 4.0),
		&"hip_l": Vector3(62.0, 4.0, -16.0),
		&"knee_l": Vector3(-84.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 6.0),
		&"hip_r": Vector3(-16.0, 0.0, 28.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(-24.0, 0.0, -12.0), # Explosive trail toe-push!
		&"shoulder_r": Vector3(106.0, 0.0, -28.0),
		&"elbow_r": Vector3(6.0, 0.0, 0.0),
		&"wrist_r": Vector3(-46.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-28.0, 0.0, -52.0),
		&"elbow_l": Vector3(44.0, 0.0, 12.0),
	}
	var swipe_follow: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, 8.0, -3.0),
		&"spine": Vector3(-24.0, -16.0, 4.0),
		&"head": Vector3(18.0, 10.0, 0.0),
		&"hip_l": Vector3(50.0, 0.0, -18.0),
		&"knee_l": Vector3(-74.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 6.0),
		&"hip_r": Vector3(14.0, 0.0, 24.0),
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"ankle_r": Vector3(14.0, 0.0, -8.0),
		&"shoulder_r": Vector3(62.0, 0.0, 28.0),
		&"elbow_r": Vector3(42.0, 0.0, -18.0),
		&"wrist_r": Vector3(-24.0, 0.0, 0.0),
		&"shoulder_l": Vector3(12.0, 0.0, -48.0),
		&"elbow_l": Vector3(58.0, 0.0, 12.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.04, -0.17, 0.02), def_stance, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.22, Vector3(-0.22, -0.21, -0.24), lunge_reach, Vector3(1.06, 0.93, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.42, Vector3(-0.14, -0.19, -0.15), swipe_follow, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.66, Vector3(0.02, -0.15, 0.0), def_stance, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.86, Vector3(0.04, -0.17, 0.02), def_stance, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
	]
	return c


static func _build_pass() -> AnimClipData:
	# Staggered triple-threat chest/push pass: load -> explosive lead step-in + loose whippy wrist snap -> recover
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"pass"
	c.duration_sec = 0.76
	c.looping = true
	c.ball_mode = BallRig.MODE_PASS
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85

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
		&"ankle_r": Vector3(-24.0, 0.0, -3.0), # Trail toe-off push into pass!
		&"shoulder_l": Vector3(98.0, 0.0, -4.0),
		&"elbow_l": Vector3(8.0, 0.0, 0.0),
		&"wrist_l": Vector3(-56.0, 0.0, -28.0), # Crisp thumbs-down pass snap!
		&"shoulder_r": Vector3(98.0, 0.0, 4.0),
		&"elbow_r": Vector3(8.0, 0.0, 0.0),
		&"wrist_r": Vector3(-56.0, 0.0, 28.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.09, 0.04), load_p, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.30, Vector3(0.0, -0.11, -0.18), push_p, Vector3(0.97, 1.03, 0.97), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.48, Vector3(0.0, -0.10, -0.14), push_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.76, Vector3(0.0, -0.09, 0.04), load_p, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_celebrate() -> AnimClipData:
	# Energetic swagger victory hop + double arms sky-high + hard fist-pump downbeat + cushioned landing
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"celebrate"
	c.duration_sec = 1.24
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.65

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
		&"shoulder_l": Vector3(162.0, 0.0, -32.0),
		&"elbow_l": Vector3(18.0, 0.0, 6.0),
		&"shoulder_r": Vector3(168.0, 0.0, 32.0),
		&"elbow_r": Vector3(14.0, 0.0, -6.0),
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
		&"shoulder_r": Vector3(174.0, 0.0, 22.0),
		&"elbow_r": Vector3(10.0, 0.0, 0.0),
		&"shoulder_l": Vector3(144.0, 0.0, -38.0),
		&"elbow_l": Vector3(42.0, 0.0, 12.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.12, 0.0), coil_bounce, Vector3(1.05, 0.94, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.28, Vector3(0.0, 0.32, 0.0), victory_v_hop, Vector3(0.94, 1.09, 0.94), Vector3(0.96, 1.06, 0.96), Vector3(1.08, 1.08, 1.08), AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(0.56, Vector3(-0.04, -0.14, 0.0), fist_pump_down, Vector3(1.06, 0.93, 1.06), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.88, Vector3(0.04, 0.26, 0.0), hype_punch_hop, Vector3(0.95, 1.07, 0.95), Vector3(0.97, 1.04, 0.97), Vector3(1.06, 1.06, 1.06), AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(1.24, Vector3(0.0, -0.12, 0.0), coil_bounce, Vector3(1.05, 0.94, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_dejected() -> AnimClipData:
	# Asymmetric slumped exhaustion, staggered heavy stance, shaking head, hands resting heavy on hips/thighs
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
		AnimKeyframeData.create(0.00, Vector3(-0.03, -0.11, 0.02), slump_left, Vector3(1.03, 0.95, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.60, Vector3(0.0, -0.16, 0.03), sigh_drop, Vector3(1.05, 0.93, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(1.20, Vector3(0.03, -0.12, 0.02), slump_right, Vector3(1.03, 0.95, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.80, Vector3(-0.03, -0.11, 0.02), slump_left, Vector3(1.03, 0.95, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_cutscene_gesture(clip_id: StringName) -> AnimClipData:
	# Expressive conversational posture with asymmetric weight shift, talking hand beats & crisp wrist articulation
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = clip_id
	c.duration_sec = 2.00
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.70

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
		AnimKeyframeData.create(0.00, Vector3(-0.04, -0.03, 0.0), talk_idle, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.45, Vector3(0.02, -0.05, -0.02), beat_right, Vector3(1.02, 0.98, 1.02), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.95, Vector3(0.05, -0.02, 0.0), open_palms, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.48, Vector3(-0.02, -0.04, -0.01), beat_left, Vector3(1.02, 0.98, 1.02), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(2.00, Vector3(-0.04, -0.03, 0.0), talk_idle, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_gesture_nod() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_nod"
	c.duration_sec = 0.90
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.70
	c.gaze_weight = 0.40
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
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.02, 0.0), up, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.32, Vector3(0.0, -0.03, 0.0), down, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.90, Vector3(0.0, -0.02, 0.0), up, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_gesture_shrug() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_shrug"
	c.duration_sec = 1.10
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.75
	c.gaze_weight = 0.50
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
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.02, 0.0), rest, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.42, Vector3(0.0, -0.04, 0.0), shrug, Vector3(1.03, 0.97, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(1.10, Vector3(0.0, -0.02, 0.0), rest, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_gesture_point() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_point"
	c.duration_sec = 1.00
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.70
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
		&"elbow_r": Vector3(6.0, 0.0, 0.0),
		&"wrist_r": Vector3(-8.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.02, 0.0), rest, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.38, Vector3(0.0, -0.02, -0.04), point, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(1.00, Vector3(0.0, -0.02, 0.0), rest, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_def_slide(is_left: bool) -> AnimClipData:
	# Low staggered defensive shuffle with outside-foot push-off ankle articulation & contra-body chest lock
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"def_slide_l" if is_left else &"def_slide_r"
	c.duration_sec = 0.56
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	c.reference_speed_mps = LOCO_DEF_SLIDE_REF_MPS
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.85
	var s: float = -1.0 if is_left else 1.0

	var wide_push: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, s * -12.0, s * 6.0),
		&"spine": Vector3(-21.0, s * 14.0, s * 4.0),
		&"head": Vector3(17.0, s * -6.0, s * -3.0),
		&"hip_l": Vector3(48.0 if is_left else 36.0, 4.0, -30.0 if is_left else -16.0),
		&"knee_l": Vector3(-76.0 if is_left else -58.0, 0.0, 0.0),
		&"ankle_l": Vector3(28.0 if is_left else 6.0, 0.0, 12.0), # Inside catches flat, outside pushes off ball of foot!
		&"hip_r": Vector3(36.0 if is_left else 48.0, -4.0, 16.0 if is_left else 30.0),
		&"knee_r": Vector3(-58.0 if is_left else -76.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0 if is_left else 28.0, 0.0, -12.0),
		&"shoulder_l": Vector3(36.0 if is_left else 24.0, 0.0, -48.0),
		&"elbow_l": Vector3(50.0, 0.0, 14.0),
		&"shoulder_r": Vector3(24.0 if is_left else 36.0, 0.0, 48.0),
		&"elbow_r": Vector3(50.0, 0.0, -14.0),
	}
	var gather_step: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, s * -7.0, s * 2.0),
		&"spine": Vector3(-18.0, s * 9.0, s * 2.0),
		&"head": Vector3(14.0, s * -3.0, 0.0),
		&"hip_l": Vector3(40.0, 2.0, -11.0),
		&"knee_l": Vector3(-64.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 5.0),
		&"hip_r": Vector3(36.0, -2.0, 11.0),
		&"knee_r": Vector3(-60.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -5.0),
		&"shoulder_l": Vector3(28.0, 0.0, -40.0),
		&"elbow_l": Vector3(62.0, 0.0, 14.0),
		&"shoulder_r": Vector3(28.0, 0.0, 40.0),
		&"elbow_r": Vector3(62.0, 0.0, -14.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(s * 0.07, -0.17, 0.0), wide_push, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.28, Vector3(0.0, -0.12, 0.0), gather_step, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(0.56, Vector3(s * 0.07, -0.17, 0.0), wide_push, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
	]
	return c


static func _build_builder_idle() -> AnimClipData:
	# Loose, confident street-2K Salem Ave driveway rhythm (6.40s):
	# 0.00..1.75s: Staggered hip-cradle swagger, subtle knee bounce, relaxed shoulder roll
	# 1.75..2.50s: Smooth drop off hip into a quick low cross-pocket pound & shoulder drop
	# 2.50..4.35s: Pocket-rhythm driveway dribbles (fast push-down -> crisp bounce -> waist float!)
	# 4.35..5.25s: Casual flick spin-tuck back onto hip with confident swagger settle
	# 5.25..6.40s: Easy weight-shift back to loop start
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"builder_idle"
	c.duration_sec = 6.40
	c.looping = true
	c.ball_mode = BallRig.MODE_BUILDER_IDLE
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.78

	var swagger_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-1.0, -13.0, -3.5),
		&"spine": Vector3(-3.0, 11.0, 3.5),
		&"neck": Vector3(2.0, 2.0, -1.0),
		&"head": Vector3(2.0, 4.0, -2.5),
		&"hip_l": Vector3(16.0, 4.0, -7.0),   # Staggered forward-left casual stance!
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 3.0),
		&"hip_r": Vector3(8.0, -5.0, 8.0),    # Trail foot relaxed & gently poised on ball of foot
		&"knee_r": Vector3(-20.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0, 0.0, -4.0),
		&"shoulder_l": Vector3(5.0, 0.0, -9.0),
		&"elbow_l": Vector3(20.0, 0.0, 6.0),
		&"wrist_l": Vector3(6.0, 0.0, 0.0),
		&"shoulder_r": Vector3(14.0, 0.0, 16.0),
		&"elbow_r": Vector3(46.0, 0.0, -12.0),
		&"wrist_r": Vector3(-6.0, 0.0, 0.0),
	}
	var swagger_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, 7.0, 3.5),
		&"spine": Vector3(-1.5, -8.0, -3.5),
		&"neck": Vector3(2.0, -2.0, 1.0),
		&"head": Vector3(3.0, -5.0, 2.5),
		&"hip_l": Vector3(20.0, 4.0, -8.0),
		&"knee_l": Vector3(-30.0, 0.0, 0.0),
		&"ankle_l": Vector3(11.0, 0.0, 4.0),
		&"hip_r": Vector3(10.0, -5.0, 7.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0, 0.0, -3.0),
		&"shoulder_l": Vector3(10.0, 0.0, -12.0),
		&"elbow_l": Vector3(26.0, 0.0, 8.0),
		&"wrist_l": Vector3(8.0, 0.0, 0.0),
		&"shoulder_r": Vector3(16.0, 0.0, 15.0),
		&"elbow_r": Vector3(44.0, 0.0, -10.0),
		&"wrist_r": Vector3(-8.0, 0.0, 0.0),
	}
	var pocket_float: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -14.0, -2.5),
		&"spine": Vector3(-10.0, 14.0, 3.0),
		&"head": Vector3(7.0, -2.0, 0.0),
		&"hip_l": Vector3(26.0, 4.0, -9.0),
		&"knee_l": Vector3(-40.0, 0.0, 0.0),
		&"ankle_l": Vector3(14.0, 0.0, 4.0),
		&"hip_r": Vector3(16.0, -5.0, 9.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -4.0),
		&"shoulder_l": Vector3(16.0, 0.0, -16.0),
		&"elbow_l": Vector3(44.0, 0.0, 12.0),
		&"shoulder_r": Vector3(26.0, 0.0, 18.0),
		&"elbow_r": Vector3(62.0, 0.0, -12.0),
		&"wrist_r": Vector3(14.0, 0.0, 0.0),
	}
	var pound_dip: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -17.0, 3.0),
		&"spine": Vector3(-18.0, 18.0, 5.5),
		&"head": Vector3(12.0, -4.0, -2.0),
		&"hip_l": Vector3(36.0, 4.0, -11.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 5.0),
		&"hip_r": Vector3(22.0, -5.0, 11.0),
		&"knee_r": Vector3(-44.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -5.0),
		&"shoulder_l": Vector3(22.0, 0.0, -24.0),
		&"elbow_l": Vector3(58.0, 0.0, 14.0),
		&"shoulder_r": Vector3(42.0, 0.0, 14.0),
		&"elbow_r": Vector3(30.0, 0.0, -10.0),
		&"wrist_r": Vector3(-38.0, 0.0, 0.0),
	}
	var cross_dip: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, 12.0, -4.5),
		&"spine": Vector3(-17.0, -15.0, -6.0),
		&"head": Vector3(11.0, 6.0, 2.5),
		&"hip_l": Vector3(30.0, 4.0, -13.0),
		&"knee_l": Vector3(-50.0, 0.0, 0.0),
		&"ankle_l": Vector3(20.0, 0.0, 6.0),
		&"hip_r": Vector3(34.0, -4.0, 12.0),
		&"knee_r": Vector3(-54.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -6.0),
		&"shoulder_l": Vector3(32.0, 0.0, -16.0),
		&"elbow_l": Vector3(56.0, 0.0, 18.0),
		&"shoulder_r": Vector3(36.0, 0.0, 10.0),
		&"elbow_r": Vector3(44.0, 0.0, -18.0),
		&"wrist_r": Vector3(-32.0, 0.0, -12.0),
	}
	var spin_tuck: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 6.0, -2.0),
		&"spine": Vector3(2.5, -8.0, 2.5),
		&"head": Vector3(4.0, 6.0, -3.5),
		&"hip_l": Vector3(16.0, 4.0, -7.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(9.0, 0.0, 3.0),
		&"hip_r": Vector3(10.0, -4.0, 8.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(5.0, 0.0, -3.0),
		&"shoulder_l": Vector3(12.0, 0.0, -14.0),
		&"elbow_l": Vector3(32.0, 0.0, 8.0),
		&"shoulder_r": Vector3(22.0, 0.0, 22.0),
		&"elbow_r": Vector3(66.0, 0.0, -16.0),
		&"wrist_r": Vector3(16.0, 0.0, 0.0),
	}

	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(-0.025, -0.028, 0.0), swagger_l, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(1.05, Vector3(0.028, -0.024, 0.0), swagger_r, Vector3.ONE, Vector3(1.016, 1.012, 1.016), Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(1.90, Vector3(-0.015, -0.032, 0.0), swagger_l, Vector3.ONE, Vector3(1.00, 0.996, 1.00), Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(2.45, Vector3(0.015, -0.062, -0.01), pocket_float, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(2.90, Vector3(-0.025, -0.105, -0.03), pound_dip, Vector3(1.03, 0.96, 1.03), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(3.38, Vector3(0.025, -0.060, -0.01), pocket_float, Vector3(1.00, 1.00, 1.00), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.HANG_APEX),
		AnimKeyframeData.create(3.84, Vector3(-0.045, -0.112, -0.03), cross_dip, Vector3(1.04, 0.95, 1.04), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(4.35, Vector3(0.020, -0.056, -0.01), pocket_float, Vector3(1.00, 1.00, 1.00), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(5.05, Vector3(0.022, -0.026, 0.0), spin_tuck, Vector3(0.99, 1.015, 0.99), Vector3(1.015, 1.01, 1.015), Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(5.75, Vector3(0.014, -0.024, 0.0), swagger_r, Vector3.ONE, Vector3(1.01, 1.006, 1.01), Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
		AnimKeyframeData.create(6.40, Vector3(-0.025, -0.028, 0.0), swagger_l, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_react_hair_nod() -> AnimClipData:
	# Snappy upward glance + confident chin nod + shoulder check on hair/identity change
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"react_hair_nod"
	c.duration_sec = 0.78
	c.looping = false
	c.ball_mode = BallRig.MODE_HIP_HOLD
	c.kinematic_lag_scale = 0.85
	c.gaze_weight = 0.25

	var base_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -11.0, -2.0),
		&"spine": Vector3(-2.0, 9.0, 2.0),
		&"head": Vector3(2.0, 4.0, 0.0),
		&"hip_l": Vector3(16.0, 3.0, -7.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(9.0, 0.0, 3.0),
		&"hip_r": Vector3(8.0, -4.0, 7.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(4.0, 0.0, -3.0),
		&"shoulder_l": Vector3(8.0, 0.0, -10.0),
		&"elbow_l": Vector3(22.0, 0.0, 8.0),
		&"shoulder_r": Vector3(15.0, 0.0, 16.0),
		&"elbow_r": Vector3(44.0, 0.0, -12.0),
	}
	var chin_up: Dictionary[StringName, Vector3] = base_p.duplicate()
	chin_up[&"spine"] = Vector3(5.0, -8.0, 3.0)
	chin_up[&"neck"] = Vector3(5.0, 4.0, 0.0)
	chin_up[&"head"] = Vector3(16.0, 14.0, -5.0)
	var nod_down: Dictionary[StringName, Vector3] = base_p.duplicate()
	nod_down[&"spine"] = Vector3(-4.0, 8.0, -1.0)
	nod_down[&"neck"] = Vector3(-6.0, -3.0, 0.0)
	nod_down[&"head"] = Vector3(-16.0, -8.0, 3.0)

	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.025, 0.0), base_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
		AnimKeyframeData.create(0.20, Vector3(0.015, -0.015, 0.0), chin_up, Vector3(0.99, 1.015, 0.99), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.46, Vector3(-0.01, -0.036, 0.0), nod_down, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.78, Vector3(0.0, -0.025, 0.0), base_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
	]
	return c


static func _build_react_dribble_pop() -> AnimClipData:
	# Snappy low athletic drop + hard driveway pound dribble pop on build/archetype change
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"react_dribble_pop"
	c.duration_sec = 0.86
	c.looping = false
	c.ball_mode = BallRig.MODE_DRIBBLE_POP
	c.kinematic_lag_scale = 1.0
	c.gaze_weight = 0.80

	var ready_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, -12.0, 0.0),
		&"spine": Vector3(-6.0, 11.0, 0.0),
		&"head": Vector3(4.0, -4.0, 0.0),
		&"hip_l": Vector3(18.0, 3.0, -7.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 3.0),
		&"hip_r": Vector3(10.0, -4.0, 7.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0, 0.0, -3.0),
		&"shoulder_l": Vector3(12.0, 0.0, -14.0),
		&"elbow_l": Vector3(34.0, 0.0, 10.0),
		&"shoulder_r": Vector3(22.0, 0.0, 16.0),
		&"elbow_r": Vector3(52.0, 0.0, -12.0),
	}
	var pound_low: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-5.0, -18.0, 3.5),
		&"spine": Vector3(-21.0, 18.0, 4.5),
		&"head": Vector3(15.0, -6.0, 0.0),
		&"hip_l": Vector3(40.0, 3.0, -12.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 5.0),
		&"hip_r": Vector3(28.0, -4.0, 12.0),
		&"knee_r": Vector3(-52.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -5.0),
		&"shoulder_l": Vector3(26.0, 0.0, -28.0),
		&"elbow_l": Vector3(68.0, 0.0, 14.0),
		&"shoulder_r": Vector3(46.0, 0.0, 16.0),
		&"elbow_r": Vector3(26.0, 0.0, -10.0),
		&"wrist_r": Vector3(-44.0, 0.0, 0.0),
	}
	var pop_catch: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 6.0, -2.5),
		&"spine": Vector3(4.0, -8.0, -2.0),
		&"head": Vector3(-3.0, 6.0, 2.0),
		&"hip_l": Vector3(16.0, 3.0, -7.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"ankle_l": Vector3(7.0, 0.0, 3.0),
		&"hip_r": Vector3(10.0, -4.0, 7.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(5.0, 0.0, -3.0),
		&"shoulder_l": Vector3(14.0, 0.0, -16.0),
		&"elbow_l": Vector3(40.0, 0.0, 10.0),
		&"shoulder_r": Vector3(20.0, 0.0, 20.0),
		&"elbow_r": Vector3(62.0, 0.0, -14.0),
		&"wrist_r": Vector3(16.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.03, 0.0), ready_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
		AnimKeyframeData.create(0.30, Vector3(0.02, -0.14, -0.04), pound_low, Vector3(1.05, 0.94, 1.05), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.60, Vector3(-0.01, -0.01, 0.0), pop_catch, Vector3(0.98, 1.03, 0.98), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.86, Vector3(0.0, -0.03, 0.0), ready_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c


static func _build_react_kick_check() -> AnimClipData:
	# Quick athletic forward kick-check step + glance down at sneakers/leg gear
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"react_kick_check"
	c.duration_sec = 0.86
	c.looping = false
	c.ball_mode = BallRig.MODE_HIP_HOLD
	c.kinematic_lag_scale = 0.90
	c.gaze_weight = 0.0

	var ready_p: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -10.0, -2.0),
		&"spine": Vector3(-3.0, 8.0, 2.0),
		&"head": Vector3(2.0, 2.0, 0.0),
		&"hip_l": Vector3(14.0, 3.0, -7.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"ankle_l": Vector3(8.0, 0.0, 3.0),
		&"hip_r": Vector3(8.0, -4.0, 7.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(6.0, 0.0, -3.0),
		&"shoulder_l": Vector3(8.0, 0.0, -10.0),
		&"elbow_l": Vector3(24.0, 0.0, 8.0),
		&"shoulder_r": Vector3(15.0, 0.0, 16.0),
		&"elbow_r": Vector3(44.0, 0.0, -12.0),
	}
	var kick_out: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 12.0, -4.5),
		&"spine": Vector3(-12.0, -12.0, 3.5),
		&"neck": Vector3(-8.0, -4.0, 0.0),
		&"head": Vector3(-22.0, -12.0, 4.0), # Glance down at sneakers!
		&"hip_l": Vector3(44.0, 14.0, -8.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(-20.0, 18.0, 10.0),
		&"hip_r": Vector3(16.0, 0.0, 7.0),
		&"knee_r": Vector3(-28.0, 0.0, 0.0),
		&"ankle_r": Vector3(12.0, 0.0, -4.0),
		&"shoulder_l": Vector3(12.0, 0.0, -22.0),
		&"elbow_l": Vector3(38.0, 0.0, 12.0),
		&"shoulder_r": Vector3(14.0, 0.0, 16.0),
		&"elbow_r": Vector3(48.0, 0.0, -14.0),
	}
	var plant_tap: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -6.0, 2.0),
		&"spine": Vector3(-6.0, 6.0, -1.0),
		&"head": Vector3(-12.0, 4.0, 0.0),
		&"hip_l": Vector3(20.0, 2.0, -7.0),
		&"knee_l": Vector3(-32.0, 0.0, 0.0),
		&"ankle_l": Vector3(12.0, 0.0, 4.0),
		&"hip_r": Vector3(12.0, -3.0, 7.0),
		&"knee_r": Vector3(-20.0, 0.0, 0.0),
		&"ankle_r": Vector3(8.0, 0.0, -4.0),
		&"shoulder_l": Vector3(10.0, 0.0, -14.0),
		&"elbow_l": Vector3(28.0, 0.0, 8.0),
		&"shoulder_r": Vector3(16.0, 0.0, 16.0),
		&"elbow_r": Vector3(46.0, 0.0, -12.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.025, 0.0), ready_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.LINEAR),
		AnimKeyframeData.create(0.30, Vector3(0.03, -0.042, 0.02), kick_out, Vector3(1.01, 0.99, 1.01), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.SNAP_OUT),
		AnimKeyframeData.create(0.60, Vector3(-0.01, -0.045, -0.01), plant_tap, Vector3(1.02, 0.98, 1.02), Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.OVERSHOOT_SETTLE),
		AnimKeyframeData.create(0.86, Vector3(0.0, -0.025, 0.0), ready_p, Vector3.ONE, Vector3.ONE, Vector3.ONE, AnimKeyframeData.EaseProfile.EASE_IN_COIL),
	]
	return c
