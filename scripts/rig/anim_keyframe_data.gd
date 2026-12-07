class_name AnimKeyframeData
extends Resource
## Strict-typed keyframe pose for the 16-joint procedural character rig.
## Stores hips translation offset, squash/stretch scales, and sparse joint Euler rotations (deg).

@export var time_sec: float = 0.0
@export var hips_offset: Vector3 = Vector3.ZERO
@export var hips_scale: Vector3 = Vector3.ONE
@export var spine_scale: Vector3 = Vector3.ONE
@export var head_scale: Vector3 = Vector3.ONE
@export var joint_rotations_deg: Dictionary[StringName, Vector3] = {}


static func create(
	t: float,
	offset: Vector3 = Vector3.ZERO,
	rotations: Dictionary[StringName, Vector3] = {},
	h_scale: Vector3 = Vector3.ONE,
	s_scale: Vector3 = Vector3.ONE,
	hd_scale: Vector3 = Vector3.ONE
) -> AnimKeyframeData:
	var kf: AnimKeyframeData = AnimKeyframeData.new()
	kf.time_sec = t
	kf.hips_offset = offset
	kf.hips_scale = h_scale
	kf.spine_scale = s_scale
	kf.head_scale = hd_scale
	for key: StringName in rotations.keys():
		kf.joint_rotations_deg[key] = rotations[key]
	return kf
