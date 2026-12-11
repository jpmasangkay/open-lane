class_name MocapClipData
extends Resource
## Strict-typed baked mocap animation clip Resource for the 17-joint PlayerRig.
## Stores dense quaternion frames (SoA PackedVector4Array) with hemisphere continuity,
## height-normalized hips offsets, per-frame foot plant weights for 2-bone leg IK, and
## ballistic airborne timing metadata (g = 9.81 m/s^2).

const MIN_FRAME_COUNT: int = 2
const MAX_FRAME_COUNT: int = 600
const EXPECTED_JOINT_COUNT: int = BodyTypeData.JOINT_COUNT

@export var clip_id: StringName = &""
@export var source_fbx_name: String = ""
@export var source_window_sec: Vector2 = Vector2.ZERO
@export var mirrored: bool = false
@export var duration_sec: float = 1.0
@export var sample_rate_hz: float = 30.0
@export var frame_count: int = 0
@export var joint_count: int = EXPECTED_JOINT_COUNT
@export var looping: bool = true
@export var apex_time_sec: float = -1.0
@export var ball_mode: StringName = BallRig.MODE_NONE
@export var reference_speed_mps: float = 0.0
@export var gaze_weight: float = 0.35

@export_group("Physics & Grounding Metadata")
@export var is_airborne: bool = false
@export var takeoff_time_sec: float = -1.0
@export var landing_time_sec: float = -1.0
@export var dribble_push_phase: float = 0.50

@export_group("Baked SoA Tracks (17 Joints)")
@export var hips_offsets: PackedVector3Array = PackedVector3Array()
@export var joint_quats: PackedVector4Array = PackedVector4Array()
@export var foot_plant_l: PackedFloat32Array = PackedFloat32Array()
@export var foot_plant_r: PackedFloat32Array = PackedFloat32Array()


func sample_into(
	time_sec: float,
	h_scale: float,
	out_quats: Array[Quaternion],
	out_foot_plants: PackedFloat32Array
) -> Vector3:
	## Zero-allocation frame sampler returning scaled hips offset and writing 17 unit
	## quaternions into out_quats + [plant_l, plant_r] into out_foot_plants.
	assert(out_quats.size() == EXPECTED_JOINT_COUNT, "out_quats must have %d elements" % EXPECTED_JOINT_COUNT)
	if frame_count < MIN_FRAME_COUNT or hips_offsets.size() != frame_count:
		for i: int in range(EXPECTED_JOINT_COUNT):
			out_quats[i] = Quaternion.IDENTITY
		if out_foot_plants.size() >= 2:
			out_foot_plants[0] = 1.0
			out_foot_plants[1] = 1.0
		return Vector3.ZERO

	var dur: float = maxf(duration_sec, 0.001)
	var t_clamped: float = fposmod(time_sec, dur) if looping else clampf(time_sec, 0.0, dur)
	var f_pos: float = (t_clamped / dur) * float(frame_count - 1)
	var idx_a: int = clampi(int(floorf(f_pos)), 0, frame_count - 1)
	var idx_b: int = clampi(idx_a + 1, 0, frame_count - 1)
	var frac: float = clampf(f_pos - float(idx_a), 0.0, 1.0)

	var hips_off: Vector3 = hips_offsets[idx_a].lerp(hips_offsets[idx_b], frac) * h_scale

	var base_a: int = idx_a * EXPECTED_JOINT_COUNT
	var base_b: int = idx_b * EXPECTED_JOINT_COUNT
	for j: int in range(EXPECTED_JOINT_COUNT):
		var va: Vector4 = joint_quats[base_a + j]
		var vb: Vector4 = joint_quats[base_b + j]
		var qa: Quaternion = Quaternion(va.x, va.y, va.z, va.w)
		var qb: Quaternion = Quaternion(vb.x, vb.y, vb.z, vb.w)
		if qa.dot(qb) < 0.0:
			qb = -qb
		out_quats[j] = qa.slerp(qb, frac).normalized()

	if out_foot_plants.size() >= 2:
		if foot_plant_l.size() == frame_count and foot_plant_r.size() == frame_count:
			out_foot_plants[0] = lerpf(foot_plant_l[idx_a], foot_plant_l[idx_b], frac)
			out_foot_plants[1] = lerpf(foot_plant_r[idx_a], foot_plant_r[idx_b], frac)
		else:
			out_foot_plants[0] = 1.0
			out_foot_plants[1] = 1.0

	return hips_off


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if clip_id.is_empty():
		errors.append("clip_id must not be empty")
	if duration_sec <= 0.0 or not is_finite(duration_sec):
		errors.append("duration_sec must be finite and positive")
	if sample_rate_hz <= 0.0 or not is_finite(sample_rate_hz):
		errors.append("sample_rate_hz must be finite and positive")
	if joint_count != EXPECTED_JOINT_COUNT:
		errors.append("joint_count %d != expected %d" % [joint_count, EXPECTED_JOINT_COUNT])
	if frame_count < MIN_FRAME_COUNT or frame_count > MAX_FRAME_COUNT:
		errors.append("frame_count %d out of bounds [%d, %d]" % [frame_count, MIN_FRAME_COUNT, MAX_FRAME_COUNT])
	if hips_offsets.size() != frame_count:
		errors.append("hips_offsets size %d != frame_count %d" % [hips_offsets.size(), frame_count])
	if joint_quats.size() != frame_count * EXPECTED_JOINT_COUNT:
		errors.append("joint_quats size %d != %d" % [joint_quats.size(), frame_count * EXPECTED_JOINT_COUNT])
	if foot_plant_l.size() != frame_count or foot_plant_r.size() != frame_count:
		errors.append("foot_plant arrays must match frame_count %d" % frame_count)
	if is_airborne:
		if takeoff_time_sec < 0.0 or landing_time_sec <= takeoff_time_sec or landing_time_sec > duration_sec + 0.001:
			errors.append("airborne clip has invalid takeoff/landing window [%.3f, %.3f]" % [takeoff_time_sec, landing_time_sec])

	if not errors.is_empty():
		return errors

	for f: int in range(frame_count):
		if not hips_offsets[f].is_finite():
			errors.append("non-finite hips_offset at frame %d" % f)
			break
		if not is_finite(foot_plant_l[f]) or not is_finite(foot_plant_r[f]):
			errors.append("non-finite foot_plant at frame %d" % f)
			break
		var base_idx: int = f * EXPECTED_JOINT_COUNT
		for j: int in range(EXPECTED_JOINT_COUNT):
			var v: Vector4 = joint_quats[base_idx + j]
			if not is_finite(v.x) or not is_finite(v.y) or not is_finite(v.z) or not is_finite(v.w):
				errors.append("non-finite quaternion at frame %d joint %d" % [f, j])
				return errors
			var norm_sq: float = v.x * v.x + v.y * v.y + v.z * v.z + v.w * v.w
			if norm_sq < 0.96 or norm_sq > 1.04:
				errors.append("unnormalized quaternion (len_sq=%.4f) at frame %d joint %d" % [norm_sq, f, j])
				return errors
			if f > 0:
				var pv: Vector4 = joint_quats[(f - 1) * EXPECTED_JOINT_COUNT + j]
				var dot_val: float = v.x * pv.x + v.y * pv.y + v.z * pv.z + v.w * pv.w
				if dot_val < -0.05:
					errors.append("quaternion hemisphere flip (dot=%.3f) at frame %d joint %d" % [dot_val, f, j])
					return errors

	return errors
