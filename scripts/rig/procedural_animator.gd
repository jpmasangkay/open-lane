class_name ProceduralAnimator
extends Node
## Procedural keyframe animation player for PlayerRig (16 named Node3D joints).
## Supports smoothstep keyframe interpolation, cross-fade blending, anticipation,
## squash/stretch, follow-through, and BallRig IK-lite hand snap.

const DEFAULT_BLEND_SEC: float = 0.14
const MAX_DELTA_SEC: float = 0.05
const JUMP_SHOT_APEX_SEC: float = 0.55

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

static var _clip_library: Dictionary[StringName, AnimClipData] = {}

var _rig: PlayerRig = null
var _ball_rig: BallRig = null
var _current_clip: AnimClipData = null
var _current_time_sec: float = 0.0
var _playing: bool = true
var _force_loop: bool = false

# Pre-allocated cross-fade snapshot buffers (zero per-frame heap allocations)
var _blend_elapsed_sec: float = 1.0
var _blend_duration_sec: float = DEFAULT_BLEND_SEC
var _prev_rotations: Array[Quaternion] = []
var _prev_hips_offset: Vector3 = Vector3.ZERO
var _prev_hips_scale: Vector3 = Vector3.ONE
var _prev_spine_scale: Vector3 = Vector3.ONE
var _prev_head_scale: Vector3 = Vector3.ONE
var _curr_rotations: Array[Quaternion] = []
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


func play(clip_id: StringName, blend_sec: float = DEFAULT_BLEND_SEC) -> void:
	_ensure_buffers()
	var clip: AnimClipData = get_clip(clip_id)
	assert(clip != null, "Unknown procedural animation clip: %s" % String(clip_id))

	if _rig != null and blend_sec > 0.001 and _current_clip != null:
		_capture_current_pose()
		_blend_duration_sec = blend_sec
		_blend_elapsed_sec = 0.0
	else:
		_blend_elapsed_sec = 1.0
		_blend_duration_sec = 0.001

	_current_clip = clip
	_current_time_sec = 0.0
	_playing = true
	_evaluate_and_apply()


func seek(time_sec: float) -> void:
	if _current_clip == null:
		return
	_blend_elapsed_sec = _blend_duration_sec
	_current_time_sec = clampf(time_sec, 0.0, _current_clip.duration_sec)
	_evaluate_and_apply()


func get_current_clip_id() -> StringName:
	return _current_clip.clip_id if _current_clip != null else &""


func get_current_time_sec() -> float:
	return _current_time_sec


func set_force_loop(enabled: bool) -> void:
	_force_loop = enabled


func is_force_loop() -> bool:
	return _force_loop


func is_ball_ik_enabled() -> bool:
	return _current_clip != null and BallRig.is_ik_active_for_mode(_current_clip.ball_mode)


static func clip_uses_ball_ik(clip_id: StringName) -> bool:
	var clip: AnimClipData = get_clip(clip_id)
	return clip != null and BallRig.is_ik_active_for_mode(clip.ball_mode)


func _process(delta: float) -> void:
	if not _playing or _rig == null or _current_clip == null:
		return
	step(minf(delta, MAX_DELTA_SEC))


func step(dt: float) -> void:
	if _rig == null or _current_clip == null:
		return
	var clamped_dt: float = clampf(dt, 0.0, MAX_DELTA_SEC)
	_current_time_sec += clamped_dt
	if _current_clip.looping or _force_loop:
		_current_time_sec = fposmod(_current_time_sec, maxf(_current_clip.duration_sec, 0.01))
	else:
		_current_time_sec = minf(_current_time_sec, _current_clip.duration_sec)
	if _blend_elapsed_sec < _blend_duration_sec:
		_blend_elapsed_sec = minf(_blend_duration_sec, _blend_elapsed_sec + clamped_dt)
	_evaluate_and_apply()


func _ensure_buffers() -> void:
	if _buffers_ready:
		return
	_buffers_ready = true
	_prev_rotations.resize(PlayerRig.JOINT_COUNT)
	_curr_rotations.resize(PlayerRig.JOINT_COUNT)
	for i: int in range(PlayerRig.JOINT_COUNT):
		_prev_rotations[i] = Quaternion.IDENTITY
		_curr_rotations[i] = Quaternion.IDENTITY


func _capture_current_pose() -> void:
	if _rig == null or _rig.get_metrics() == null:
		return
	for i: int in range(PlayerRig.JOINT_COUNT):
		_prev_rotations[i] = _rig.get_joint_by_index(i).quaternion
	var hips: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	var spine: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_SPINE)
	var head: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HEAD)
	_prev_hips_offset = hips.position - _rig.get_joint_rest_position(CharacterMeshBuilder.BONE_HIPS)
	_prev_hips_scale = hips.scale
	_prev_spine_scale = spine.scale
	_prev_head_scale = head.scale


func _evaluate_and_apply() -> void:
	if _rig == null or _current_clip == null or _rig.get_metrics() == null:
		return
	var kfs: Array[AnimKeyframeData] = _current_clip.keyframes
	var kf_count: int = kfs.size()
	if kf_count < 2:
		return

	# Locate surrounding keyframe pair [kf_a, kf_b] safely for all timestamps
	var kf_a: AnimKeyframeData = kfs[0]
	var kf_b: AnimKeyframeData = kfs[1]
	if _current_time_sec >= kfs[kf_count - 1].time_sec:
		kf_a = kfs[kf_count - 2]
		kf_b = kfs[kf_count - 1]
	else:
		for idx: int in range(kf_count - 1):
			if _current_time_sec >= kfs[idx].time_sec and _current_time_sec <= kfs[idx + 1].time_sec:
				kf_a = kfs[idx]
				kf_b = kfs[idx + 1]
				break

	var span: float = maxf(kf_b.time_sec - kf_a.time_sec, 0.0001)
	var u: float = clampf((_current_time_sec - kf_a.time_sec) / span, 0.0, 1.0)
	var ease_u: float = u * u * (3.0 - 2.0 * u)

	var h_scale_factor: float = _rig.get_metrics().h_scale
	var target_hips_off: Vector3 = kf_a.hips_offset.lerp(kf_b.hips_offset, ease_u) * h_scale_factor
	var target_hips_scale: Vector3 = kf_a.hips_scale.lerp(kf_b.hips_scale, ease_u)
	var target_spine_scale: Vector3 = kf_a.spine_scale.lerp(kf_b.spine_scale, ease_u)
	var target_head_scale: Vector3 = kf_a.head_scale.lerp(kf_b.head_scale, ease_u)

	var blend_w: float = clampf(_blend_elapsed_sec / maxf(_blend_duration_sec, 0.0001), 0.0, 1.0)
	var smooth_blend: float = blend_w * blend_w * (3.0 - 2.0 * blend_w)

	for i: int in range(PlayerRig.JOINT_COUNT):
		var j_name: StringName = StringName(BodyTypeData.JOINT_NAMES[i])
		var deg_a: Vector3 = kf_a.joint_rotations_deg.get(j_name, Vector3.ZERO)
		var deg_b: Vector3 = kf_b.joint_rotations_deg.get(j_name, Vector3.ZERO)
		var q_a: Quaternion = Quaternion.from_euler(deg_a * (PI / 180.0))
		var q_b: Quaternion = Quaternion.from_euler(deg_b * (PI / 180.0))
		var q_eval: Quaternion = q_a.slerp(q_b, ease_u)
		if smooth_blend < 0.999:
			q_eval = _prev_rotations[i].slerp(q_eval, smooth_blend)
		_curr_rotations[i] = q_eval

		var joint: Node3D = _rig.get_joint_by_index(i)
		joint.position = _rig.get_joint_rest_position(i)
		joint.quaternion = q_eval
		joint.scale = Vector3.ONE

	var final_hips_off: Vector3 = _prev_hips_offset.lerp(target_hips_off, smooth_blend) if smooth_blend < 0.999 else target_hips_off
	var final_hips_scale: Vector3 = _prev_hips_scale.lerp(target_hips_scale, smooth_blend) if smooth_blend < 0.999 else target_hips_scale
	var final_spine_scale: Vector3 = _prev_spine_scale.lerp(target_spine_scale, smooth_blend) if smooth_blend < 0.999 else target_spine_scale
	var final_head_scale: Vector3 = _prev_head_scale.lerp(target_head_scale, smooth_blend) if smooth_blend < 0.999 else target_head_scale

	var hips_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	var spine_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_SPINE)
	var head_node: Node3D = _rig.get_joint_by_index(CharacterMeshBuilder.BONE_HEAD)
	hips_node.position = _rig.get_joint_rest_position(CharacterMeshBuilder.BONE_HIPS) + final_hips_off
	hips_node.scale = final_hips_scale
	spine_node.scale = final_spine_scale
	head_node.scale = final_head_scale

	if _ball_rig != null:
		_ball_rig.update_for_player(
			_rig,
			_current_clip.ball_mode,
			_current_time_sec,
			_current_clip.duration_sec,
			_current_clip.apex_time_sec if _current_clip.apex_time_sec > 0.0 else JUMP_SHOT_APEX_SEC,
			false
		)
	# Unconditionally lock all 16 Skeleton3D bone poses & spine glyph attachment to Node3D joints!
	_rig.sync_skeleton_from_joints()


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


static func _register(clip: AnimClipData) -> void:
	var errs: PackedStringArray = clip.validate()
	assert(errs.is_empty(), "Invalid AnimClipData '%s': %s" % [String(clip.clip_id), ", ".join(errs)])
	_clip_library[clip.clip_id] = clip


static func _build_idle() -> AnimClipData:
	# Athletic bent-knee poised basketball stance (live, ready on hardwood — IK-lite strictly OFF!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"idle"
	c.duration_sec = 1.60
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var pose_a: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-3.0, -5.0, 0.0),
		&"spine": Vector3(-9.0, 4.0, 0.0),
		&"head": Vector3(6.0, 2.0, 0.0),
		&"hip_l": Vector3(24.0, 0.0, -7.0),
		&"knee_l": Vector3(-42.0, 0.0, 0.0),
		&"ankle_l": Vector3(18.0, 0.0, 4.0),
		&"hip_r": Vector3(16.0, 0.0, 7.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, -4.0),
		&"shoulder_l": Vector3(16.0, 0.0, -14.0),
		&"elbow_l": Vector3(44.0, 0.0, 12.0),
		&"shoulder_r": Vector3(18.0, 0.0, 14.0),
		&"elbow_r": Vector3(52.0, 0.0, -12.0),
	}
	var pose_b: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-4.0, -2.0, 0.0),
		&"spine": Vector3(-11.0, 1.0, 0.0),
		&"head": Vector3(7.0, -3.0, 0.0),
		&"hip_l": Vector3(28.0, 0.0, -8.0),
		&"knee_l": Vector3(-48.0, 0.0, 0.0),
		&"ankle_l": Vector3(20.0, 0.0, 4.0),
		&"hip_r": Vector3(20.0, 0.0, 8.0),
		&"knee_r": Vector3(-40.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, -4.0),
		&"shoulder_l": Vector3(20.0, 0.0, -18.0),
		&"elbow_l": Vector3(50.0, 0.0, 14.0),
		&"shoulder_r": Vector3(20.0, 0.0, 16.0),
		&"elbow_r": Vector3(56.0, 0.0, -14.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.065, 0.0), pose_a, Vector3(1.01, 0.99, 1.01)),
		AnimKeyframeData.create(0.80, Vector3(0.0, -0.092, 0.0), pose_b, Vector3(1.02, 0.97, 1.02)),
		AnimKeyframeData.create(1.60, Vector3(0.0, -0.065, 0.0), pose_a, Vector3(1.01, 0.99, 1.01)),
	]
	return c


static func _build_jog() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"jog"
	c.duration_sec = 0.72
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var step_l: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-10.0, -8.0, 0.0),
		&"head": Vector3(6.0, 6.0, 0.0),
		&"hip_l": Vector3(38.0, 0.0, -3.0),
		&"knee_l": Vector3(-42.0, 0.0, 0.0),
		&"ankle_l": Vector3(10.0, 0.0, 0.0),
		&"hip_r": Vector3(-24.0, 0.0, 3.0),
		&"knee_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-26.0, 0.0, -8.0),
		&"elbow_l": Vector3(76.0, 0.0, 6.0),
		&"shoulder_r": Vector3(32.0, 0.0, 8.0),
		&"elbow_r": Vector3(84.0, 0.0, -6.0),
	}
	var mid_a: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-8.0, 0.0, 0.0),
		&"hip_l": Vector3(14.0, 0.0, -3.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 3.0),
		&"knee_r": Vector3(-56.0, 0.0, 0.0),
		&"shoulder_l": Vector3(4.0, 0.0, -8.0),
		&"elbow_l": Vector3(72.0, 0.0, 5.0),
		&"shoulder_r": Vector3(4.0, 0.0, 8.0),
		&"elbow_r": Vector3(72.0, 0.0, -5.0),
	}
	var step_r: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-10.0, 8.0, 0.0),
		&"head": Vector3(6.0, -6.0, 0.0),
		&"hip_r": Vector3(38.0, 0.0, 3.0),
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"ankle_r": Vector3(10.0, 0.0, 0.0),
		&"hip_l": Vector3(-24.0, 0.0, -3.0),
		&"knee_l": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-26.0, 0.0, 8.0),
		&"elbow_r": Vector3(76.0, 0.0, -6.0),
		&"shoulder_l": Vector3(32.0, 0.0, -8.0),
		&"elbow_l": Vector3(84.0, 0.0, 6.0),
	}
	var mid_b: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-8.0, 0.0, 0.0),
		&"hip_r": Vector3(14.0, 0.0, 3.0),
		&"knee_r": Vector3(-24.0, 0.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -3.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"shoulder_l": Vector3(4.0, 0.0, -8.0),
		&"elbow_l": Vector3(72.0, 0.0, 5.0),
		&"shoulder_r": Vector3(4.0, 0.0, 8.0),
		&"elbow_r": Vector3(72.0, 0.0, -5.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.04, 0.0), step_l, Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.18, Vector3(0.0, 0.05, 0.0), mid_a, Vector3(0.98, 1.03, 0.98)),
		AnimKeyframeData.create(0.36, Vector3(0.0, -0.04, 0.0), step_r, Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.54, Vector3(0.0, 0.05, 0.0), mid_b, Vector3(0.98, 1.03, 0.98)),
		AnimKeyframeData.create(0.72, Vector3(0.0, -0.04, 0.0), step_l, Vector3(1.03, 0.96, 1.03)),
	]
	return c


static func _build_sprint() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"sprint"
	c.duration_sec = 0.48
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var stride_l: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-22.0, -14.0, 0.0),
		&"head": Vector3(16.0, 10.0, 0.0),
		&"hip_l": Vector3(64.0, 0.0, -3.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"hip_r": Vector3(-42.0, 0.0, 3.0),
		&"knee_r": Vector3(-38.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-48.0, 0.0, -10.0),
		&"elbow_l": Vector3(96.0, 0.0, 8.0),
		&"shoulder_r": Vector3(54.0, 0.0, 10.0),
		&"elbow_r": Vector3(98.0, 0.0, -8.0),
	}
	var stride_r: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-22.0, 14.0, 0.0),
		&"head": Vector3(16.0, -10.0, 0.0),
		&"hip_r": Vector3(64.0, 0.0, 3.0),
		&"knee_r": Vector3(-56.0, 0.0, 0.0),
		&"hip_l": Vector3(-42.0, 0.0, -3.0),
		&"knee_l": Vector3(-38.0, 0.0, 0.0),
		&"shoulder_r": Vector3(-48.0, 0.0, 10.0),
		&"elbow_r": Vector3(96.0, 0.0, -8.0),
		&"shoulder_l": Vector3(54.0, 0.0, -10.0),
		&"elbow_l": Vector3(98.0, 0.0, 8.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.06, 0.0), stride_l, Vector3(1.04, 0.95, 1.04)),
		AnimKeyframeData.create(0.12, Vector3(0.0, 0.08, 0.0), stride_l, Vector3(0.96, 1.05, 0.96)),
		AnimKeyframeData.create(0.24, Vector3(0.0, -0.06, 0.0), stride_r, Vector3(1.04, 0.95, 1.04)),
		AnimKeyframeData.create(0.36, Vector3(0.0, 0.08, 0.0), stride_r, Vector3(0.96, 1.05, 0.96)),
		AnimKeyframeData.create(0.48, Vector3(0.0, -0.06, 0.0), stride_l, Vector3(1.04, 0.95, 1.04)),
	]
	return c


static func _build_dribble(is_left: bool) -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dribble_l" if is_left else &"dribble_r"
	c.duration_sec = 0.56
	c.looping = true
	c.ball_mode = BallRig.MODE_DRIBBLE_L if is_left else BallRig.MODE_DRIBBLE_R
	var s: float = -1.0 if is_left else 1.0

	var high_pose: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, s * -10.0, 0.0),
		&"spine": Vector3(-16.0, s * 8.0, s * 4.0),
		&"head": Vector3(12.0, s * -4.0, 0.0),
		&"hip_l": Vector3(34.0, 0.0, -10.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 6.0),
		&"hip_r": Vector3(28.0, 0.0, 10.0),
		&"knee_r": Vector3(-50.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, -6.0),
		&"shoulder_l": Vector3(32.0 if is_left else 22.0, 0.0, -24.0 if not is_left else -16.0),
		&"elbow_l": Vector3(68.0 if is_left else 78.0, 0.0, 10.0),
		&"shoulder_r": Vector3(32.0 if not is_left else 22.0, 0.0, 24.0 if is_left else 16.0),
		&"elbow_r": Vector3(68.0 if not is_left else 78.0, 0.0, -10.0),
	}
	var push_pose: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, s * -14.0, 0.0),
		&"spine": Vector3(-22.0, s * 10.0, s * 6.0),
		&"head": Vector3(16.0, s * -6.0, 0.0),
		&"hip_l": Vector3(40.0, 0.0, -11.0),
		&"knee_l": Vector3(-64.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 6.0),
		&"hip_r": Vector3(34.0, 0.0, 11.0),
		&"knee_r": Vector3(-58.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, -6.0),
		&"shoulder_l": Vector3(46.0 if is_left else 24.0, 0.0, -28.0 if not is_left else -14.0),
		&"elbow_l": Vector3(32.0 if is_left else 82.0, 0.0, 10.0),
		&"shoulder_r": Vector3(46.0 if not is_left else 24.0, 0.0, 28.0 if is_left else 14.0),
		&"elbow_r": Vector3(32.0 if not is_left else 82.0, 0.0, -10.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.11, 0.0), high_pose, Vector3(1.02, 0.98, 1.02)),
		AnimKeyframeData.create(0.28, Vector3(0.0, -0.15, 0.0), push_pose, Vector3(1.04, 0.95, 1.04)),
		AnimKeyframeData.create(0.56, Vector3(0.0, -0.11, 0.0), high_pose, Vector3(1.02, 0.98, 1.02)),
	]
	return c


static func _build_crossover() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"crossover"
	c.duration_sec = 0.84
	c.looping = true
	c.ball_mode = BallRig.MODE_CROSSOVER

	var jab_r: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -12.0, 6.0),
		&"spine": Vector3(-20.0, -10.0, 10.0),
		&"head": Vector3(14.0, 14.0, -4.0),
		&"hip_l": Vector3(36.0, 0.0, -16.0),
		&"knee_l": Vector3(-58.0, 0.0, 0.0),
		&"hip_r": Vector3(42.0, 0.0, 18.0),
		&"knee_r": Vector3(-66.0, 0.0, 0.0),
		&"shoulder_r": Vector3(38.0, 0.0, 18.0),
		&"elbow_r": Vector3(64.0, 0.0, -14.0),
		&"shoulder_l": Vector3(26.0, 0.0, -24.0),
		&"elbow_l": Vector3(72.0, 0.0, 16.0),
	}
	var cross_low: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 0.0, 0.0),
		&"spine": Vector3(-28.0, 0.0, 0.0),
		&"head": Vector3(20.0, 0.0, 0.0),
		&"hip_l": Vector3(48.0, 0.0, -14.0),
		&"knee_l": Vector3(-78.0, 0.0, 0.0),
		&"hip_r": Vector3(48.0, 0.0, 14.0),
		&"knee_r": Vector3(-78.0, 0.0, 0.0),
		&"shoulder_l": Vector3(44.0, 0.0, -12.0),
		&"elbow_l": Vector3(52.0, 0.0, 22.0),
		&"shoulder_r": Vector3(44.0, 0.0, 12.0),
		&"elbow_r": Vector3(52.0, 0.0, -22.0),
	}
	var burst_l: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 12.0, -6.0),
		&"spine": Vector3(-20.0, 10.0, -10.0),
		&"head": Vector3(14.0, -14.0, 4.0),
		&"hip_l": Vector3(42.0, 0.0, -18.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"hip_r": Vector3(36.0, 0.0, 16.0),
		&"knee_r": Vector3(-58.0, 0.0, 0.0),
		&"shoulder_l": Vector3(38.0, 0.0, -18.0),
		&"elbow_l": Vector3(64.0, 0.0, 14.0),
		&"shoulder_r": Vector3(26.0, 0.0, 24.0),
		&"elbow_r": Vector3(72.0, 0.0, -16.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.14, -0.14, 0.0), jab_r, Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.21, Vector3(0.0, -0.20, -0.06), cross_low, Vector3(1.06, 0.92, 1.06)),
		AnimKeyframeData.create(0.42, Vector3(-0.14, -0.14, 0.0), burst_l, Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.63, Vector3(0.0, -0.20, -0.06), cross_low, Vector3(1.06, 0.92, 1.06)),
		AnimKeyframeData.create(0.84, Vector3(0.14, -0.14, 0.0), jab_r, Vector3(1.03, 0.96, 1.03)),
	]
	return c


static func _build_step_back() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"step_back"
	c.duration_sec = 0.92
	c.looping = true
	c.apex_time_sec = 0.62
	c.ball_mode = BallRig.MODE_SHOT

	var jab_fwd: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-24.0, -8.0, 0.0),
		&"head": Vector3(16.0, 6.0, 0.0),
		&"hip_l": Vector3(52.0, 0.0, -8.0),
		&"knee_l": Vector3(-68.0, 0.0, 0.0),
		&"hip_r": Vector3(-16.0, 0.0, 8.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"shoulder_l": Vector3(36.0, 0.0, -10.0),
		&"elbow_l": Vector3(72.0, 0.0, 12.0),
		&"shoulder_r": Vector3(40.0, 0.0, 10.0),
		&"elbow_r": Vector3(78.0, 0.0, -12.0),
	}
	var hop_back: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(6.0, 4.0, 0.0),
		&"head": Vector3(-4.0, 0.0, 0.0),
		&"hip_l": Vector3(24.0, 0.0, -12.0),
		&"knee_l": Vector3(-38.0, 0.0, 0.0),
		&"hip_r": Vector3(18.0, 0.0, 12.0),
		&"knee_r": Vector3(-34.0, 0.0, 0.0),
		&"shoulder_l": Vector3(88.0, 0.0, -12.0),
		&"elbow_l": Vector3(62.0, 0.0, 14.0),
		&"shoulder_r": Vector3(106.0, 0.0, 8.0),
		&"elbow_r": Vector3(68.0, 0.0, -8.0),
	}
	var set_shoot: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(8.0, -4.0, 0.0),
		&"head": Vector3(-4.0, 4.0, 0.0),
		&"hip_l": Vector3(12.0, 0.0, -8.0),
		&"knee_l": Vector3(-14.0, 0.0, 0.0),
		&"hip_r": Vector3(8.0, 0.0, 8.0),
		&"knee_r": Vector3(-12.0, 0.0, 0.0),
		&"shoulder_l": Vector3(126.0, 0.0, -8.0),
		&"elbow_l": Vector3(24.0, 0.0, 8.0),
		&"shoulder_r": Vector3(158.0, 0.0, 4.0),
		&"elbow_r": Vector3(10.0, 0.0, 0.0),
		&"wrist_r": Vector3(-56.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.16, -0.22), jab_fwd, Vector3(1.05, 0.93, 1.05)),
		AnimKeyframeData.create(0.28, Vector3(0.0, 0.14, 0.10), hop_back, Vector3(0.95, 1.06, 0.95)),
		AnimKeyframeData.create(0.45, Vector3(0.0, -0.10, 0.28), hop_back, Vector3(1.04, 0.94, 1.04)),
		AnimKeyframeData.create(0.62, Vector3(0.0, 0.34, 0.34), set_shoot, Vector3(0.94, 1.08, 0.94)),
		AnimKeyframeData.create(0.92, Vector3(0.0, -0.12, -0.16), jab_fwd, Vector3(1.04, 0.95, 1.04)),
	]
	return c


static func _build_jump_shot() -> AnimClipData:
	# Timed strictly so jump apex hits at exact 0.55s (Phase 3 shot-meter apex contract!)
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"jump_shot"
	c.duration_sec = 1.20
	c.looping = true
	c.apex_time_sec = JUMP_SHOT_APEX_SEC
	c.ball_mode = BallRig.MODE_SHOT

	var catch_pose: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-8.0, 0.0, 0.0),
		&"hip_l": Vector3(22.0, 0.0, -7.0),
		&"knee_l": Vector3(-40.0, 0.0, 0.0),
		&"hip_r": Vector3(18.0, 0.0, 7.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"shoulder_l": Vector3(36.0, 0.0, -10.0),
		&"elbow_l": Vector3(72.0, 0.0, 14.0),
		&"shoulder_r": Vector3(38.0, 0.0, 10.0),
		&"elbow_r": Vector3(76.0, 0.0, -14.0),
	}
	var dip_pose: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-16.0, -4.0, 0.0),
		&"head": Vector3(12.0, 4.0, 0.0),
		&"hip_l": Vector3(48.0, 0.0, -8.0),
		&"knee_l": Vector3(-76.0, 0.0, 0.0),
		&"ankle_l": Vector3(28.0, 0.0, 0.0),
		&"hip_r": Vector3(44.0, 0.0, 8.0),
		&"knee_r": Vector3(-72.0, 0.0, 0.0),
		&"ankle_r": Vector3(28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(54.0, 0.0, -8.0),
		&"elbow_l": Vector3(84.0, 0.0, 12.0),
		&"shoulder_r": Vector3(58.0, 0.0, 8.0),
		&"elbow_r": Vector3(92.0, 0.0, -10.0),
	}
	var rise_pose: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(2.0, -4.0, 0.0),
		&"head": Vector3(-2.0, 4.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -5.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"ankle_l": Vector3(-22.0, 0.0, 0.0),
		&"hip_r": Vector3(8.0, 0.0, 5.0),
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"ankle_r": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(118.0, 0.0, -8.0),
		&"elbow_l": Vector3(56.0, 0.0, 14.0),
		&"shoulder_r": Vector3(126.0, 0.0, 6.0),
		&"elbow_r": Vector3(68.0, 0.0, -8.0),
	}
	var apex_release: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(6.0, -5.0, 0.0),
		&"head": Vector3(-6.0, 5.0, 0.0),
		&"hip_l": Vector3(8.0, 0.0, -5.0),
		&"knee_l": Vector3(-10.0, 0.0, 0.0),
		&"ankle_l": Vector3(-28.0, 0.0, 0.0),
		&"hip_r": Vector3(12.0, 0.0, 5.0),
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_l": Vector3(132.0, 0.0, -14.0),
		&"elbow_l": Vector3(22.0, 0.0, 10.0),
		&"shoulder_r": Vector3(162.0, 0.0, 4.0),
		&"elbow_r": Vector3(8.0, 0.0, 0.0),
		&"wrist_r": Vector3(-64.0, 0.0, 0.0), # Crisp goose-neck follow-through snap!
	}
	var land_pose: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-12.0, 0.0, 0.0),
		&"hip_l": Vector3(34.0, 0.0, -8.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 0.0),
		&"hip_r": Vector3(30.0, 0.0, 8.0),
		&"knee_r": Vector3(-52.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(44.0, 0.0, -16.0),
		&"elbow_l": Vector3(36.0, 0.0, 8.0),
		&"shoulder_r": Vector3(115.0, 0.0, 6.0),
		&"elbow_r": Vector3(16.0, 0.0, 0.0),
		&"wrist_r": Vector3(-54.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.06, 0.0), catch_pose, Vector3.ONE),
		AnimKeyframeData.create(0.16, Vector3(0.0, -0.18, 0.0), dip_pose, Vector3(1.06, 0.92, 1.06), Vector3(1.04, 0.95, 1.04)),
		AnimKeyframeData.create(0.36, Vector3(0.0, 0.28, 0.0), rise_pose, Vector3(0.94, 1.08, 0.94), Vector3(0.96, 1.06, 0.96)),
		AnimKeyframeData.create(0.55, Vector3(0.0, 0.56, 0.0), apex_release, Vector3(0.94, 1.09, 0.94), Vector3(0.96, 1.06, 0.96)),
		AnimKeyframeData.create(0.76, Vector3(0.0, 0.30, 0.0), apex_release, Vector3(0.98, 1.02, 0.98)),
		AnimKeyframeData.create(0.98, Vector3(0.0, -0.11, 0.0), land_pose, Vector3(1.05, 0.94, 1.05)),
		AnimKeyframeData.create(1.20, Vector3(0.0, -0.06, 0.0), catch_pose, Vector3.ONE),
	]
	return c


static func _build_layup() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"layup"
	c.duration_sec = 1.10
	c.looping = true
	c.apex_time_sec = 0.56
	c.ball_mode = BallRig.MODE_LAYUP

	var gather: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-18.0, 10.0, 0.0),
		&"hip_l": Vector3(44.0, 0.0, -6.0),
		&"knee_l": Vector3(-68.0, 0.0, 0.0),
		&"hip_r": Vector3(-12.0, 0.0, 6.0),
		&"knee_r": Vector3(-36.0, 0.0, 0.0),
		&"shoulder_r": Vector3(54.0, 0.0, 12.0),
		&"elbow_r": Vector3(88.0, 0.0, -10.0),
		&"shoulder_l": Vector3(38.0, 0.0, -14.0),
		&"elbow_l": Vector3(74.0, 0.0, 10.0),
	}
	var finger_roll: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(8.0, -14.0, -6.0),
		&"head": Vector3(-12.0, 10.0, 0.0),
		&"hip_r": Vector3(76.0, 0.0, 6.0), # Classic driving right-knee lift on left-foot takeoff!
		&"knee_r": Vector3(-92.0, 0.0, 0.0),
		&"hip_l": Vector3(-14.0, 0.0, -4.0),
		&"knee_l": Vector3(-12.0, 0.0, 0.0),
		&"ankle_l": Vector3(-32.0, 0.0, 0.0),
		&"shoulder_r": Vector3(172.0, 0.0, 8.0),
		&"elbow_r": Vector3(8.0, 0.0, 0.0),
		&"wrist_r": Vector3(32.0, 0.0, 0.0),
		&"shoulder_l": Vector3(24.0, 0.0, -34.0),
		&"elbow_l": Vector3(48.0, 0.0, 12.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.14, 0.14), gather, Vector3(1.05, 0.93, 1.05)),
		AnimKeyframeData.create(0.24, Vector3(0.0, 0.18, 0.0), gather, Vector3(0.95, 1.06, 0.95)),
		AnimKeyframeData.create(0.56, Vector3(0.0, 0.62, -0.14), finger_roll, Vector3(0.93, 1.10, 0.93)),
		AnimKeyframeData.create(0.86, Vector3(0.0, -0.10, -0.12), gather, Vector3(1.05, 0.94, 1.05)),
		AnimKeyframeData.create(1.10, Vector3(0.0, -0.14, 0.14), gather, Vector3(1.05, 0.93, 1.05)),
	]
	return c


static func _build_dunk() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dunk"
	c.duration_sec = 1.25
	c.looping = true
	c.apex_time_sec = 0.62
	c.ball_mode = BallRig.MODE_DUNK

	var crouch: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-24.0, 0.0, 0.0),
		&"head": Vector3(16.0, 0.0, 0.0),
		&"hip_l": Vector3(56.0, 0.0, -10.0),
		&"knee_l": Vector3(-88.0, 0.0, 0.0),
		&"hip_r": Vector3(56.0, 0.0, 10.0),
		&"knee_r": Vector3(-88.0, 0.0, 0.0),
		&"shoulder_r": Vector3(36.0, 0.0, 18.0),
		&"elbow_r": Vector3(72.0, 0.0, -10.0),
		&"shoulder_l": Vector3(24.0, 0.0, -24.0),
		&"elbow_l": Vector3(62.0, 0.0, 10.0),
	}
	var cock_back: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(18.0, -18.0, -8.0),
		&"head": Vector3(-14.0, 16.0, 0.0),
		&"hip_l": Vector3(-16.0, 0.0, -8.0),
		&"knee_l": Vector3(-52.0, 0.0, 0.0),
		&"hip_r": Vector3(26.0, 0.0, 8.0),
		&"knee_r": Vector3(-68.0, 0.0, 0.0),
		&"shoulder_r": Vector3(205.0, 0.0, 22.0), # Tomahawk cock-back!
		&"elbow_r": Vector3(44.0, 0.0, -10.0),
		&"shoulder_l": Vector3(52.0, 0.0, -48.0),
		&"elbow_l": Vector3(38.0, 0.0, 14.0),
	}
	var slam_flush: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-20.0, 12.0, 6.0),
		&"head": Vector3(10.0, -8.0, 0.0),
		&"hip_l": Vector3(28.0, 0.0, -8.0),
		&"knee_l": Vector3(-42.0, 0.0, 0.0),
		&"hip_r": Vector3(34.0, 0.0, 8.0),
		&"knee_r": Vector3(-46.0, 0.0, 0.0),
		&"shoulder_r": Vector3(136.0, 0.0, 8.0), # Powerful downward slam!
		&"elbow_r": Vector3(12.0, 0.0, 0.0),
		&"wrist_r": Vector3(-68.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-28.0, 0.0, -36.0),
		&"elbow_l": Vector3(42.0, 0.0, 8.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.22, 0.16), crouch, Vector3(1.08, 0.89, 1.08), Vector3(1.05, 0.94, 1.05)),
		AnimKeyframeData.create(0.38, Vector3(0.0, 0.72, 0.0), cock_back, Vector3(0.91, 1.12, 0.91), Vector3(0.94, 1.08, 0.94)),
		AnimKeyframeData.create(0.62, Vector3(0.0, 0.78, -0.14), slam_flush, Vector3(0.93, 1.10, 0.93), Vector3(0.96, 1.06, 0.96), Vector3(1.06, 1.06, 1.06)),
		AnimKeyframeData.create(0.96, Vector3(0.0, -0.18, -0.10), crouch, Vector3(1.08, 0.90, 1.08)),
		AnimKeyframeData.create(1.25, Vector3(0.0, -0.22, 0.16), crouch, Vector3(1.08, 0.89, 1.08)),
	]
	return c


static func _build_block() -> AnimClipData:
	# Quick anticipation dip -> real vertical leap (+0.54m hips lift) -> high swatting reach -> follow-through -> landing
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"block"
	c.duration_sec = 1.05
	c.looping = true
	c.apex_time_sec = 0.42
	c.ball_mode = BallRig.MODE_NONE

	var ready_def: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-14.0, 0.0, 0.0),
		&"head": Vector3(10.0, 0.0, 0.0),
		&"hip_l": Vector3(32.0, 0.0, -10.0),
		&"knee_l": Vector3(-54.0, 0.0, 0.0),
		&"ankle_l": Vector3(22.0, 0.0, 0.0),
		&"hip_r": Vector3(32.0, 0.0, 10.0),
		&"knee_r": Vector3(-54.0, 0.0, 0.0),
		&"ankle_r": Vector3(22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(26.0, 0.0, -26.0),
		&"elbow_l": Vector3(64.0, 0.0, 10.0),
		&"shoulder_r": Vector3(28.0, 0.0, 26.0),
		&"elbow_r": Vector3(64.0, 0.0, -10.0),
	}
	var coil_dip: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-24.0, 6.0, 0.0),
		&"head": Vector3(16.0, -4.0, 0.0),
		&"hip_l": Vector3(54.0, 0.0, -12.0),
		&"knee_l": Vector3(-86.0, 0.0, 0.0),
		&"ankle_l": Vector3(32.0, 0.0, 0.0),
		&"hip_r": Vector3(54.0, 0.0, 12.0),
		&"knee_r": Vector3(-86.0, 0.0, 0.0),
		&"ankle_r": Vector3(32.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-22.0, 0.0, -20.0),
		&"elbow_l": Vector3(72.0, 0.0, 8.0),
		&"shoulder_r": Vector3(-26.0, 0.0, 20.0),
		&"elbow_r": Vector3(76.0, 0.0, -8.0),
	}
	var swat_peak: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(2.0, -8.0, 0.0),
		&"spine": Vector3(8.0, -12.0, -4.0),
		&"head": Vector3(-14.0, 12.0, 0.0),
		&"hip_l": Vector3(6.0, 0.0, -6.0),
		&"knee_l": Vector3(-12.0, 0.0, 0.0),
		&"ankle_l": Vector3(-28.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 6.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"ankle_r": Vector3(-28.0, 0.0, 0.0),
		&"shoulder_r": Vector3(176.0, 0.0, 12.0),
		&"elbow_r": Vector3(6.0, 0.0, 0.0),
		&"wrist_r": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_l": Vector3(148.0, 0.0, -26.0),
		&"elbow_l": Vector3(24.0, 0.0, 8.0),
	}
	var swat_chop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(-2.0, 6.0, 0.0),
		&"spine": Vector3(-6.0, 10.0, 4.0),
		&"head": Vector3(4.0, -8.0, 0.0),
		&"hip_l": Vector3(14.0, 0.0, -6.0),
		&"knee_l": Vector3(-24.0, 0.0, 0.0),
		&"ankle_l": Vector3(-16.0, 0.0, 0.0),
		&"hip_r": Vector3(18.0, 0.0, 6.0),
		&"knee_r": Vector3(-28.0, 0.0, 0.0),
		&"ankle_r": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_r": Vector3(138.0, 0.0, -12.0),
		&"elbow_r": Vector3(14.0, 0.0, 0.0),
		&"wrist_r": Vector3(-56.0, 0.0, 0.0),
		&"shoulder_l": Vector3(112.0, 0.0, -34.0),
		&"elbow_l": Vector3(38.0, 0.0, 10.0),
	}
	var land_absorb: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-20.0, 4.0, 0.0),
		&"head": Vector3(14.0, -4.0, 0.0),
		&"hip_l": Vector3(46.0, 0.0, -12.0),
		&"knee_l": Vector3(-76.0, 0.0, 0.0),
		&"ankle_l": Vector3(30.0, 0.0, 0.0),
		&"hip_r": Vector3(46.0, 0.0, 12.0),
		&"knee_r": Vector3(-76.0, 0.0, 0.0),
		&"ankle_r": Vector3(30.0, 0.0, 0.0),
		&"shoulder_l": Vector3(34.0, 0.0, -32.0),
		&"elbow_l": Vector3(58.0, 0.0, 12.0),
		&"shoulder_r": Vector3(68.0, 0.0, 22.0),
		&"elbow_r": Vector3(44.0, 0.0, -8.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.10, 0.0), ready_def, Vector3(1.02, 0.97, 1.02)),
		AnimKeyframeData.create(0.16, Vector3(0.0, -0.22, 0.04), coil_dip, Vector3(1.06, 0.91, 1.06), Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.42, Vector3(0.0, 0.54, -0.06), swat_peak, Vector3(0.93, 1.10, 0.93), Vector3(0.96, 1.06, 0.96)),
		AnimKeyframeData.create(0.58, Vector3(0.0, 0.40, -0.08), swat_chop, Vector3(0.96, 1.05, 0.96)),
		AnimKeyframeData.create(0.84, Vector3(0.0, -0.18, -0.02), land_absorb, Vector3(1.06, 0.92, 1.06)),
		AnimKeyframeData.create(1.05, Vector3(0.0, -0.10, 0.0), ready_def, Vector3(1.02, 0.97, 1.02)),
	]
	return c


static func _build_steal() -> AnimClipData:
	# Low wide defensive stance -> quick lateral lunge + aggressive reach/swipe -> cross-body slap -> recovery
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"steal"
	c.duration_sec = 0.85
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var def_stance: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-20.0, 0.0, 0.0),
		&"head": Vector3(16.0, 0.0, 0.0),
		&"hip_l": Vector3(42.0, 0.0, -20.0),
		&"knee_l": Vector3(-70.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 8.0),
		&"hip_r": Vector3(42.0, 0.0, 20.0),
		&"knee_r": Vector3(-70.0, 0.0, 0.0),
		&"ankle_r": Vector3(26.0, 0.0, -8.0),
		&"shoulder_l": Vector3(28.0, 0.0, -44.0),
		&"elbow_l": Vector3(54.0, 0.0, 12.0),
		&"shoulder_r": Vector3(28.0, 0.0, 44.0),
		&"elbow_r": Vector3(54.0, 0.0, -12.0),
	}
	var lunge_reach: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 22.0, -6.0),
		&"spine": Vector3(-30.0, 32.0, -8.0),
		&"head": Vector3(22.0, -28.0, 4.0),
		&"hip_l": Vector3(60.0, 0.0, -16.0),
		&"knee_l": Vector3(-84.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 6.0),
		&"hip_r": Vector3(-14.0, 0.0, 28.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(16.0, 0.0, -12.0),
		&"shoulder_r": Vector3(104.0, 0.0, -28.0),
		&"elbow_r": Vector3(8.0, 0.0, 0.0),
		&"wrist_r": Vector3(-36.0, 0.0, 0.0),
		&"shoulder_l": Vector3(-28.0, 0.0, -52.0),
		&"elbow_l": Vector3(42.0, 0.0, 12.0),
	}
	var swipe_follow: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 8.0, -3.0),
		&"spine": Vector3(-24.0, -12.0, 4.0),
		&"head": Vector3(18.0, 10.0, 0.0),
		&"hip_l": Vector3(50.0, 0.0, -18.0),
		&"knee_l": Vector3(-74.0, 0.0, 0.0),
		&"hip_r": Vector3(12.0, 0.0, 24.0),
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"shoulder_r": Vector3(64.0, 0.0, 26.0),
		&"elbow_r": Vector3(38.0, 0.0, -18.0),
		&"wrist_r": Vector3(-20.0, 0.0, 0.0),
		&"shoulder_l": Vector3(10.0, 0.0, -48.0),
		&"elbow_l": Vector3(58.0, 0.0, 12.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.04, -0.17, 0.02), def_stance, Vector3(1.04, 0.95, 1.04)),
		AnimKeyframeData.create(0.22, Vector3(-0.22, -0.21, -0.24), lunge_reach, Vector3(1.06, 0.93, 1.06)),
		AnimKeyframeData.create(0.42, Vector3(-0.14, -0.19, -0.15), swipe_follow, Vector3(1.04, 0.95, 1.04)),
		AnimKeyframeData.create(0.66, Vector3(0.02, -0.15, 0.0), def_stance, Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.85, Vector3(0.04, -0.17, 0.02), def_stance, Vector3(1.04, 0.95, 1.04)),
	]
	return c


static func _build_pass() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"pass"
	c.duration_sec = 0.75
	c.looping = true
	c.ball_mode = BallRig.MODE_PASS

	var load_p: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-10.0, 0.0, 0.0),
		&"hip_l": Vector3(24.0, 0.0, -8.0),
		&"knee_l": Vector3(-44.0, 0.0, 0.0),
		&"hip_r": Vector3(20.0, 0.0, 8.0),
		&"knee_r": Vector3(-40.0, 0.0, 0.0),
		&"shoulder_l": Vector3(42.0, 0.0, -14.0),
		&"elbow_l": Vector3(84.0, 0.0, 16.0),
		&"shoulder_r": Vector3(42.0, 0.0, 14.0),
		&"elbow_r": Vector3(84.0, 0.0, -16.0),
	}
	var push_p: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-18.0, 0.0, 0.0),
		&"head": Vector3(12.0, 0.0, 0.0),
		&"hip_l": Vector3(44.0, 0.0, -8.0),
		&"knee_l": Vector3(-56.0, 0.0, 0.0),
		&"hip_r": Vector3(-14.0, 0.0, 8.0),
		&"knee_r": Vector3(-24.0, 0.0, 0.0),
		&"shoulder_l": Vector3(96.0, 0.0, -6.0),
		&"elbow_l": Vector3(10.0, 0.0, 0.0),
		&"shoulder_r": Vector3(96.0, 0.0, 6.0),
		&"elbow_r": Vector3(10.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.09, 0.04), load_p, Vector3(1.03, 0.96, 1.03)),
		AnimKeyframeData.create(0.32, Vector3(0.0, -0.11, -0.18), push_p, Vector3(0.97, 1.03, 0.97)),
		AnimKeyframeData.create(0.50, Vector3(0.0, -0.10, -0.14), push_p, Vector3.ONE),
		AnimKeyframeData.create(0.75, Vector3(0.0, -0.09, 0.04), load_p, Vector3(1.03, 0.96, 1.03)),
	]
	return c


static func _build_celebrate() -> AnimClipData:
	# Energetic victory hop + double arms raised sky-high + hard fist-pump downbeat + upbeat bounce & head tilt
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"celebrate"
	c.duration_sec = 1.24
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var coil_bounce: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -8.0, 0.0),
		&"spine": Vector3(-10.0, -8.0, 0.0),
		&"head": Vector3(6.0, 8.0, -6.0),
		&"hip_l": Vector3(36.0, 0.0, -10.0),
		&"knee_l": Vector3(-60.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 0.0),
		&"hip_r": Vector3(36.0, 0.0, 10.0),
		&"knee_r": Vector3(-60.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, 0.0),
		&"shoulder_l": Vector3(32.0, 0.0, -30.0),
		&"elbow_l": Vector3(108.0, 0.0, 12.0),
		&"shoulder_r": Vector3(32.0, 0.0, 30.0),
		&"elbow_r": Vector3(108.0, 0.0, -12.0),
	}
	var victory_v_hop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 6.0, 0.0),
		&"spine": Vector3(12.0, 8.0, 0.0),
		&"head": Vector3(-16.0, -4.0, 8.0),
		&"hip_l": Vector3(12.0, 0.0, -12.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"ankle_l": Vector3(-22.0, 0.0, 0.0),
		&"hip_r": Vector3(12.0, 0.0, 12.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"ankle_r": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(162.0, 0.0, -32.0),
		&"elbow_l": Vector3(18.0, 0.0, 6.0),
		&"shoulder_r": Vector3(166.0, 0.0, 32.0),
		&"elbow_r": Vector3(16.0, 0.0, -6.0),
	}
	var fist_pump_down: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -10.0, -4.0),
		&"spine": Vector3(-12.0, -12.0, 4.0),
		&"head": Vector3(6.0, 10.0, -8.0),
		&"hip_l": Vector3(40.0, 0.0, -12.0),
		&"knee_l": Vector3(-66.0, 0.0, 0.0),
		&"ankle_l": Vector3(26.0, 0.0, 0.0),
		&"hip_r": Vector3(38.0, 0.0, 12.0),
		&"knee_r": Vector3(-62.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, 0.0),
		&"shoulder_l": Vector3(54.0, 0.0, -46.0),
		&"elbow_l": Vector3(114.0, 0.0, 18.0),
		&"shoulder_r": Vector3(58.0, 0.0, 46.0),
		&"elbow_r": Vector3(114.0, 0.0, -18.0),
	}
	var hype_punch_hop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 10.0, 4.0),
		&"spine": Vector3(10.0, -10.0, -4.0),
		&"head": Vector3(-14.0, 8.0, -8.0),
		&"hip_l": Vector3(20.0, 0.0, -10.0),
		&"knee_l": Vector3(-34.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 12.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"shoulder_r": Vector3(172.0, 0.0, 22.0),
		&"elbow_r": Vector3(10.0, 0.0, 0.0),
		&"shoulder_l": Vector3(144.0, 0.0, -38.0),
		&"elbow_l": Vector3(42.0, 0.0, 12.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.12, 0.0), coil_bounce, Vector3(1.05, 0.94, 1.05)),
		AnimKeyframeData.create(0.28, Vector3(0.0, 0.32, 0.0), victory_v_hop, Vector3(0.94, 1.09, 0.94), Vector3(0.96, 1.06, 0.96), Vector3(1.08, 1.08, 1.08)),
		AnimKeyframeData.create(0.56, Vector3(-0.04, -0.14, 0.0), fist_pump_down, Vector3(1.06, 0.93, 1.06)),
		AnimKeyframeData.create(0.88, Vector3(0.04, 0.26, 0.0), hype_punch_hop, Vector3(0.95, 1.07, 0.95), Vector3(0.97, 1.04, 0.97), Vector3(1.06, 1.06, 1.06)),
		AnimKeyframeData.create(1.24, Vector3(0.0, -0.12, 0.0), coil_bounce, Vector3(1.05, 0.94, 1.05)),
	]
	return c


static func _build_dejected() -> AnimClipData:
	# Visibly slumped spine & shoulders, downcast head shaking slowly, hands resting heavy on knees/hips
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"dejected"
	c.duration_sec = 1.80
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var slump_left: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -5.0, -3.0),
		&"spine": Vector3(-22.0, -5.0, -4.0),
		&"neck": Vector3(-10.0, 0.0, 0.0),
		&"head": Vector3(-18.0, -14.0, 6.0),
		&"hip_l": Vector3(28.0, 0.0, -8.0),
		&"knee_l": Vector3(-48.0, 0.0, 0.0),
		&"ankle_l": Vector3(20.0, 0.0, 0.0),
		&"hip_r": Vector3(24.0, 0.0, 8.0),
		&"knee_r": Vector3(-42.0, 0.0, 0.0),
		&"ankle_r": Vector3(18.0, 0.0, 0.0),
		&"shoulder_l": Vector3(16.0, 0.0, -24.0),
		&"elbow_l": Vector3(64.0, 0.0, 32.0),
		&"shoulder_r": Vector3(24.0, 0.0, 18.0),
		&"elbow_r": Vector3(34.0, 0.0, -14.0),
	}
	var sigh_drop: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 0.0, 0.0),
		&"spine": Vector3(-28.0, 0.0, 0.0),
		&"neck": Vector3(-14.0, 0.0, 0.0),
		&"head": Vector3(-22.0, 0.0, 0.0),
		&"hip_l": Vector3(36.0, 0.0, -9.0),
		&"knee_l": Vector3(-60.0, 0.0, 0.0),
		&"ankle_l": Vector3(24.0, 0.0, 0.0),
		&"hip_r": Vector3(36.0, 0.0, 9.0),
		&"knee_r": Vector3(-60.0, 0.0, 0.0),
		&"ankle_r": Vector3(24.0, 0.0, 0.0),
		&"shoulder_l": Vector3(28.0, 0.0, -20.0),
		&"elbow_l": Vector3(44.0, 0.0, 22.0),
		&"shoulder_r": Vector3(28.0, 0.0, 20.0),
		&"elbow_r": Vector3(44.0, 0.0, -22.0),
	}
	var slump_right: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 5.0, 3.0),
		&"spine": Vector3(-23.0, 5.0, 4.0),
		&"neck": Vector3(-10.0, 0.0, 0.0),
		&"head": Vector3(-18.0, 14.0, -6.0),
		&"hip_l": Vector3(24.0, 0.0, -8.0),
		&"knee_l": Vector3(-42.0, 0.0, 0.0),
		&"ankle_l": Vector3(18.0, 0.0, 0.0),
		&"hip_r": Vector3(28.0, 0.0, 8.0),
		&"knee_r": Vector3(-48.0, 0.0, 0.0),
		&"ankle_r": Vector3(20.0, 0.0, 0.0),
		&"shoulder_l": Vector3(24.0, 0.0, -18.0),
		&"elbow_l": Vector3(34.0, 0.0, 14.0),
		&"shoulder_r": Vector3(16.0, 0.0, 24.0),
		&"elbow_r": Vector3(64.0, 0.0, -32.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(-0.03, -0.11, 0.02), slump_left, Vector3(1.03, 0.95, 1.03)),
		AnimKeyframeData.create(0.60, Vector3(0.0, -0.16, 0.03), sigh_drop, Vector3(1.05, 0.93, 1.05)),
		AnimKeyframeData.create(1.20, Vector3(0.03, -0.12, 0.02), slump_right, Vector3(1.03, 0.95, 1.03)),
		AnimKeyframeData.create(1.80, Vector3(-0.03, -0.11, 0.02), slump_left, Vector3(1.03, 0.95, 1.03)),
	]
	return c


static func _build_cutscene_gesture(clip_id: StringName) -> AnimClipData:
	# Expressive conversational posture: forearm/hand talking beats, head nods, open palms, weight shift
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = clip_id
	c.duration_sec = 2.00
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE

	var talk_idle: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -8.0, -2.0),
		&"spine": Vector3(-4.0, 4.0, 2.0),
		&"head": Vector3(2.0, 6.0, -4.0),
		&"hip_l": Vector3(14.0, 0.0, -6.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"hip_r": Vector3(8.0, 0.0, 6.0),
		&"knee_r": Vector3(-12.0, 0.0, 0.0),
		&"shoulder_l": Vector3(8.0, 0.0, -10.0),
		&"elbow_l": Vector3(26.0, 0.0, 8.0),
		&"shoulder_r": Vector3(26.0, 0.0, 22.0),
		&"elbow_r": Vector3(86.0, 0.0, -16.0),
	}
	var beat_right: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 4.0, 2.0),
		&"spine": Vector3(-7.0, 10.0, -2.0),
		&"head": Vector3(-12.0, -6.0, 3.0),
		&"hip_l": Vector3(16.0, 0.0, -6.0),
		&"knee_l": Vector3(-26.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 6.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_r": Vector3(48.0, 0.0, 32.0),
		&"elbow_r": Vector3(56.0, 0.0, -26.0),
		&"wrist_r": Vector3(24.0, 0.0, 0.0),
		&"shoulder_l": Vector3(18.0, 0.0, -18.0),
		&"elbow_l": Vector3(58.0, 0.0, 12.0),
	}
	var open_palms: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, 6.0, 3.0),
		&"spine": Vector3(3.0, -6.0, 3.0),
		&"head": Vector3(6.0, 8.0, -8.0),
		&"hip_l": Vector3(10.0, 0.0, -7.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"hip_r": Vector3(14.0, 0.0, 7.0),
		&"knee_r": Vector3(-22.0, 0.0, 0.0),
		&"shoulder_l": Vector3(30.0, 0.0, -38.0),
		&"elbow_l": Vector3(78.0, 0.0, -20.0),
		&"shoulder_r": Vector3(32.0, 0.0, 38.0),
		&"elbow_r": Vector3(76.0, 0.0, 20.0),
	}
	var beat_left: Dictionary[StringName, Vector3] = {
		&"hips": Vector3(0.0, -6.0, -2.0),
		&"spine": Vector3(-6.0, -10.0, 2.0),
		&"head": Vector3(-10.0, 10.0, 0.0),
		&"hip_l": Vector3(14.0, 0.0, -6.0),
		&"knee_l": Vector3(-22.0, 0.0, 0.0),
		&"hip_r": Vector3(12.0, 0.0, 6.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"shoulder_l": Vector3(44.0, 0.0, -28.0),
		&"elbow_l": Vector3(62.0, 0.0, 22.0),
		&"wrist_l": Vector3(20.0, 0.0, 0.0),
		&"shoulder_r": Vector3(10.0, 0.0, 12.0),
		&"elbow_r": Vector3(34.0, 0.0, -8.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(-0.04, -0.03, 0.0), talk_idle),
		AnimKeyframeData.create(0.45, Vector3(0.02, -0.05, -0.02), beat_right, Vector3(1.02, 0.98, 1.02)),
		AnimKeyframeData.create(0.95, Vector3(0.05, -0.02, 0.0), open_palms),
		AnimKeyframeData.create(1.48, Vector3(-0.02, -0.04, -0.01), beat_left, Vector3(1.02, 0.98, 1.02)),
		AnimKeyframeData.create(2.00, Vector3(-0.04, -0.03, 0.0), talk_idle),
	]
	return c


static func _build_gesture_nod() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_nod"
	c.duration_sec = 0.90
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	var up: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-3.0, 0.0, 0.0),
		&"head": Vector3(8.0, 0.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -5.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"hip_r": Vector3(8.0, 0.0, 5.0),
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"shoulder_l": Vector3(10.0, 0.0, -10.0),
		&"elbow_l": Vector3(36.0, 0.0, 10.0),
		&"shoulder_r": Vector3(10.0, 0.0, 10.0),
		&"elbow_r": Vector3(36.0, 0.0, -10.0),
	}
	var down: Dictionary[StringName, Vector3] = up.duplicate()
	down[&"head"] = Vector3(-20.0, 0.0, 0.0)
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.02, 0.0), up),
		AnimKeyframeData.create(0.35, Vector3(0.0, -0.03, 0.0), down),
		AnimKeyframeData.create(0.90, Vector3(0.0, -0.02, 0.0), up),
	]
	return c


static func _build_gesture_shrug() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_shrug"
	c.duration_sec = 1.10
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	var rest: Dictionary[StringName, Vector3] = {
		&"hip_l": Vector3(10.0, 0.0, -5.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"hip_r": Vector3(10.0, 0.0, 5.0),
		&"knee_r": Vector3(-16.0, 0.0, 0.0),
		&"shoulder_l": Vector3(12.0, 0.0, -12.0),
		&"elbow_l": Vector3(40.0, 0.0, 8.0),
		&"shoulder_r": Vector3(12.0, 0.0, 12.0),
		&"elbow_r": Vector3(40.0, 0.0, -8.0),
	}
	var shrug: Dictionary[StringName, Vector3] = {
		&"head": Vector3(4.0, 0.0, 12.0),
		&"hip_l": Vector3(12.0, 0.0, -6.0),
		&"knee_l": Vector3(-18.0, 0.0, 0.0),
		&"hip_r": Vector3(12.0, 0.0, 6.0),
		&"knee_r": Vector3(-18.0, 0.0, 0.0),
		&"shoulder_l": Vector3(42.0, 0.0, -46.0),
		&"elbow_l": Vector3(84.0, 0.0, -18.0),
		&"shoulder_r": Vector3(42.0, 0.0, 46.0),
		&"elbow_r": Vector3(84.0, 0.0, 18.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.02, 0.0), rest),
		AnimKeyframeData.create(0.45, Vector3(0.0, -0.04, 0.0), shrug, Vector3(1.03, 0.97, 1.03)),
		AnimKeyframeData.create(1.10, Vector3(0.0, -0.02, 0.0), rest),
	]
	return c


static func _build_gesture_point() -> AnimClipData:
	var c: AnimClipData = AnimClipData.new()
	c.clip_id = &"gesture_point"
	c.duration_sec = 1.00
	c.looping = true
	c.ball_mode = BallRig.MODE_NONE
	var rest: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-4.0, -6.0, 0.0),
		&"hip_l": Vector3(10.0, 0.0, -5.0),
		&"knee_l": Vector3(-16.0, 0.0, 0.0),
		&"hip_r": Vector3(8.0, 0.0, 5.0),
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"shoulder_r": Vector3(18.0, 0.0, 10.0),
		&"elbow_r": Vector3(46.0, 0.0, -8.0),
	}
	var point: Dictionary[StringName, Vector3] = {
		&"spine": Vector3(-8.0, 12.0, 0.0),
		&"head": Vector3(4.0, -10.0, 0.0),
		&"hip_l": Vector3(14.0, 0.0, -5.0),
		&"knee_l": Vector3(-20.0, 0.0, 0.0),
		&"hip_r": Vector3(8.0, 0.0, 5.0),
		&"knee_r": Vector3(-14.0, 0.0, 0.0),
		&"shoulder_r": Vector3(92.0, 0.0, 6.0),
		&"elbow_r": Vector3(8.0, 0.0, 0.0),
	}
	c.keyframes = [
		AnimKeyframeData.create(0.00, Vector3(0.0, -0.02, 0.0), rest),
		AnimKeyframeData.create(0.40, Vector3(0.0, -0.02, -0.04), point),
		AnimKeyframeData.create(1.00, Vector3(0.0, -0.02, 0.0), rest),
	]
	return c
