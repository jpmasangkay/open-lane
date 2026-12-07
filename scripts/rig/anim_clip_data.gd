class_name AnimClipData
extends Resource
## Strict-typed procedural animation clip Resource driven by AnimKeyframeData entries.

const MAX_KEYFRAMES: int = 32

@export var clip_id: StringName = &"idle"
@export var duration_sec: float = 1.0
@export var looping: bool = true
@export var apex_time_sec: float = -1.0
@export var ball_mode: StringName = BallRig.MODE_NONE
@export var keyframes: Array[AnimKeyframeData] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if clip_id.is_empty():
		errors.append("clip_id must not be empty")
	if duration_sec <= 0.0:
		errors.append("duration_sec must be positive")
	if keyframes.size() < 2 or keyframes.size() > MAX_KEYFRAMES:
		errors.append("keyframes count %d out of bounds [2, %d]" % [keyframes.size(), MAX_KEYFRAMES])
	for i: int in range(1, keyframes.size()):
		if keyframes[i].time_sec < keyframes[i - 1].time_sec:
			errors.append("keyframes must be sorted by non-decreasing time_sec at index %d" % i)
	return errors
