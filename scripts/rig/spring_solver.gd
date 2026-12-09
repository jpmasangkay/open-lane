class_name SpringSolver
extends RefCounted
## Deterministic, frame-rate-independent second-order spring-damper solver
## (f = natural frequency Hz, zeta = damping ratio, r = initial response).
## Uses fixed upper-bounded substepping (<= 1/120s, MAX_SUBSTEPS = 8) + pole-matched
## k2 stabilization so trajectories converge identically across 30/60/120 Hz with
## zero NaN, zero explosion, zero infinite jitter, and zero per-frame heap allocations.

const MIN_FREQ_HZ: float = 0.25
const MAX_FREQ_HZ: float = 24.0
const MIN_ZETA: float = 0.08
const MAX_ZETA: float = 3.0
const MIN_R: float = -2.0
const MAX_R: float = 2.0
const MAX_DT_SEC: float = 0.05
const TARGET_SUBSTEP_SEC: float = 1.0 / 120.0
const MAX_SUBSTEPS: int = 8
const SETTLE_POS_EPS: float = 0.0002
const SETTLE_VEL_EPS: float = 0.0005

var _k1: float = 0.0
var _k2: float = 0.0
var _k3: float = 0.0
var _t_crit: float = 0.008

var _xp: Vector3 = Vector3.ZERO
var _y: Vector3 = Vector3.ZERO
var _yd: Vector3 = Vector3.ZERO
var _initialized: bool = false


func _init(f_hz: float = 5.0, zeta: float = 0.72, r: float = 0.5) -> void:
	configure(f_hz, zeta, r)


func configure(f_hz: float, zeta: float, r: float = 0.0) -> void:
	var safe_f: float = clampf(f_hz, MIN_FREQ_HZ, MAX_FREQ_HZ)
	var safe_z: float = clampf(zeta, MIN_ZETA, MAX_ZETA)
	var safe_r: float = clampf(r, MIN_R, MAX_R)

	_k1 = safe_z / (PI * safe_f)
	_k2 = 1.0 / ((TAU * safe_f) * (TAU * safe_f))
	_k3 = (safe_r * safe_z) / (TAU * safe_f)
	_t_crit = 0.8 * (sqrt(4.0 * _k2 + _k1 * _k1) - _k1)


func reset_vec3(initial_val: Vector3) -> void:
	var safe: Vector3 = initial_val if initial_val.is_finite() else Vector3.ZERO
	_xp = safe
	_y = safe
	_yd = Vector3.ZERO
	_initialized = true


func reset_scalar(initial_val: float) -> void:
	var safe: float = initial_val if is_finite(initial_val) else 0.0
	reset_vec3(Vector3(safe, 0.0, 0.0))


func is_initialized() -> bool:
	return _initialized


func get_value_vec3() -> Vector3:
	return _y


func get_velocity_vec3() -> Vector3:
	return _yd


func get_value_scalar() -> float:
	return _y.x


func get_velocity_scalar() -> float:
	return _yd.x


func step_vec3(target: Vector3, dt: float) -> Vector3:
	var safe_target: Vector3 = target if target.is_finite() else _xp
	if not _initialized:
		reset_vec3(safe_target)
		return _y

	var clamped_dt: float = clampf(dt, 0.0, MAX_DT_SEC)
	if clamped_dt <= 1e-6:
		return _y

	var max_step: float = minf(TARGET_SUBSTEP_SEC, maxf(_t_crit, 0.002))
	var iterations: int = clampi(int(ceil(clamped_dt / max_step)), 1, MAX_SUBSTEPS)
	var sub_dt: float = clamped_dt / float(iterations)
	var xd: Vector3 = (safe_target - _xp) / clamped_dt
	var k2_stable: float = maxf(_k2, maxf(sub_dt * sub_dt * 0.5 + sub_dt * _k1 * 0.5, sub_dt * _k1))

	var prev_x: Vector3 = _xp
	for step_i: int in range(iterations):
		var frac: float = float(step_i + 1) / float(iterations)
		var x_sub: Vector3 = prev_x.lerp(safe_target, frac)
		_y += sub_dt * _yd
		_yd += sub_dt * (x_sub + _k3 * xd - _y - _k1 * _yd) / k2_stable

	_xp = safe_target

	# Snap deadband once fully converged so floating-point noise never causes infinite micro-jitter
	if _y.distance_squared_to(safe_target) <= SETTLE_POS_EPS * SETTLE_POS_EPS and _yd.length_squared() <= SETTLE_VEL_EPS * SETTLE_VEL_EPS:
		_y = safe_target
		_yd = Vector3.ZERO

	assert(_y.is_finite() and _yd.is_finite(), "SpringSolver produced non-finite state")
	return _y


func step_scalar(target: float, dt: float) -> float:
	var safe_t: float = target if is_finite(target) else _xp.x
	return step_vec3(Vector3(safe_t, 0.0, 0.0), dt).x


func step_euler_deg(target_deg: Vector3, dt: float) -> Vector3:
	## Continuous unwrapped Euler-degree stepping avoiding +-180 deg discontinuity whips.
	var safe_target: Vector3 = target_deg if target_deg.is_finite() else _xp
	if not _initialized:
		reset_vec3(safe_target)
		return _y

	var unwrapped: Vector3 = Vector3(
		_xp.x + _shortest_deg_delta(_xp.x, safe_target.x),
		_xp.y + _shortest_deg_delta(_xp.y, safe_target.y),
		_xp.z + _shortest_deg_delta(_xp.z, safe_target.z)
	)
	var out: Vector3 = step_vec3(unwrapped, dt)
	# Keep internal angle representation bounded near [-360, 360] when steady to avoid float drift
	if absf(out.x) > 360.0 and absf(_xp.x) > 360.0:
		var shift_x: float = floorf((out.x + 180.0) / 360.0) * 360.0
		_y.x -= shift_x
		_xp.x -= shift_x
		out.x -= shift_x
	if absf(out.y) > 360.0 and absf(_xp.y) > 360.0:
		var shift_y: float = floorf((out.y + 180.0) / 360.0) * 360.0
		_y.y -= shift_y
		_xp.y -= shift_y
		out.y -= shift_y
	if absf(out.z) > 360.0 and absf(_xp.z) > 360.0:
		var shift_z: float = floorf((out.z + 180.0) / 360.0) * 360.0
		_y.z -= shift_z
		_xp.z -= shift_z
		out.z -= shift_z
	return out


static func _shortest_deg_delta(from_deg: float, to_deg: float) -> float:
	var diff: float = fmod(to_deg - from_deg + 180.0, 360.0)
	if diff < 0.0:
		diff += 360.0
	return diff - 180.0
