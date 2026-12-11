class_name AnimClipData
extends Resource
## Strict-typed procedural animation clip Resource driven by AnimKeyframeData entries.

const MAX_KEYFRAMES: int = 32
const BODY_MASK_FULL: int = 0
const BODY_MASK_LOWER: int = 1
const BODY_MASK_UPPER: int = 2

@export var clip_id: StringName = &"idle"
@export var duration_sec: float = 1.0
@export var looping: bool = true
@export var apex_time_sec: float = -1.0
@export var ball_mode: StringName = BallRig.MODE_NONE
@export var body_mask: int = BODY_MASK_FULL
@export var reference_speed_mps: float = 0.0
@export var kinematic_lag_scale: float = 1.0
@export var gaze_weight: float = 0.75
@export var is_airborne: bool = false
@export var takeoff_time_sec: float = -1.0
@export var landing_time_sec: float = -1.0
@export var dribble_push_phase: float = 0.50
@export var mocap_data: MocapClipData = null
@export var keyframes: Array[AnimKeyframeData] = []


func is_mocap_backed() -> bool:
	return mocap_data != null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if clip_id.is_empty():
		errors.append("clip_id must not be empty")
	if duration_sec <= 0.0:
		errors.append("duration_sec must be positive")
	if body_mask < BODY_MASK_FULL or body_mask > BODY_MASK_UPPER:
		errors.append("body_mask %d out of bounds [0, 2]" % body_mask)
	if reference_speed_mps < 0.0:
		errors.append("reference_speed_mps must be non-negative")
	if kinematic_lag_scale < 0.0 or kinematic_lag_scale > 2.0:
		errors.append("kinematic_lag_scale %.2f out of bounds [0, 2]" % kinematic_lag_scale)
	if gaze_weight < 0.0 or gaze_weight > 1.0:
		errors.append("gaze_weight %.2f out of bounds [0, 1]" % gaze_weight)
	if mocap_data != null:
		var m_errs: PackedStringArray = mocap_data.validate()
		for me: String in m_errs:
			errors.append("mocap_data: %s" % me)
		return errors
	if keyframes.size() < 2 or keyframes.size() > MAX_KEYFRAMES:
		errors.append("keyframes count %d out of bounds [2, %d]" % [keyframes.size(), MAX_KEYFRAMES])
	for i: int in range(1, keyframes.size()):
		if keyframes[i].time_sec < keyframes[i - 1].time_sec:
			errors.append("keyframes must be sorted by non-decreasing time_sec at index %d" % i)
	return errors
