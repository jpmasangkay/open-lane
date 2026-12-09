class_name AnimKeyframeData
extends Resource
## Strict-typed keyframe pose for the 16-joint procedural character rig.
## Stores hips translation offset, squash/stretch scales, sparse joint Euler rotations (deg),
## and per-keyframe sports timing curve profile governing arrival into this keyframe.

enum EaseProfile {
	LINEAR = 0,
	EASE_IN_COIL = 1,
	SNAP_OUT = 2,
	OVERSHOOT_SETTLE = 3,
	HANG_APEX = 4,
}

@export var time_sec: float = 0.0
@export var hips_offset: Vector3 = Vector3.ZERO
@export var hips_scale: Vector3 = Vector3.ONE
@export var spine_scale: Vector3 = Vector3.ONE
@export var head_scale: Vector3 = Vector3.ONE
@export var ease_profile: int = EaseProfile.EASE_IN_COIL
@export var joint_rotations_deg: Dictionary[StringName, Vector3] = {}


static func create(
	t: float,
	offset: Vector3 = Vector3.ZERO,
	rotations: Dictionary[StringName, Vector3] = {},
	h_scale: Vector3 = Vector3.ONE,
	s_scale: Vector3 = Vector3.ONE,
	hd_scale: Vector3 = Vector3.ONE,
	ease: int = EaseProfile.EASE_IN_COIL
) -> AnimKeyframeData:
	var kf: AnimKeyframeData = AnimKeyframeData.new()
	kf.time_sec = t
	kf.hips_offset = offset
	kf.hips_scale = h_scale
	kf.spine_scale = s_scale
	kf.head_scale = hd_scale
	kf.ease_profile = clampi(ease, EaseProfile.LINEAR, EaseProfile.HANG_APEX)
	for key: StringName in rotations.keys():
		kf.joint_rotations_deg[key] = rotations[key]
	return kf


static func evaluate_ease(profile: int, raw_u: float) -> float:
	## Evaluates non-linear athletic sports timing curves on u in [0, 1].
	## OVERSHOOT_SETTLE intentionally peaks ~1.06 before settling cleanly at 1.0.
	var u: float = clampf(raw_u, 0.0, 1.0)
	match profile:
		EaseProfile.LINEAR:
			return u
		EaseProfile.EASE_IN_COIL:
			# Athletic load-in: gathers weight deliberately then coils firmly into target pose
			var smooth: float = u * u * (3.0 - 2.0 * u)
			var cubic_in: float = u * u * u
			return lerpf(cubic_in, smooth, 0.42)
		EaseProfile.SNAP_OUT:
			# Explosive burst off plant/floor: rapid initial launch decaying crisply into peak
			var inv: float = 1.0 - u
			return 1.0 - inv * inv * inv
		EaseProfile.OVERSHOOT_SETTLE:
			# Elastic athletic settle (subtle ~6.5% back-out overshoot -> zero robotic dead-stop)
			var c1: float = 0.92
			var c3: float = c1 + 1.0
			var tm: float = u - 1.0
			return 1.0 + c3 * tm * tm * tm + c1 * tm * tm
		EaseProfile.HANG_APEX:
			# Ballistic rise decelerating into sustained hang-time plateau at jump apex
			var inv_h: float = 1.0 - u
			var fast_up: float = 1.0 - pow(inv_h, 2.35)
			var plateau: float = sin(u * PI * 0.5)
			return lerpf(fast_up, plateau, 0.45)
	return u * u * (3.0 - 2.0 * u)
