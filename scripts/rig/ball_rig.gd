class_name BallRig
extends Node3D
## Procedural low-poly basketball (safety orange with black seam channels + 2px outline)
## and analytic 2-bone IK-lite solver snapping a PlayerRig's shoulder/elbow/wrist Node3D
## chain cleanly onto the basketball during dribbles, crossovers, shots, layups, and dunks.

const BALL_RADIUS_M: float = 0.120
const BALL_ORANGE: Color = Color("#e86a17")
const SEAM_BLACK: Color = Color("#181920")

const MODE_NONE: StringName = &"NONE"
const MODE_HIP_HOLD: StringName = &"HIP_HOLD"
const MODE_BUILDER_IDLE: StringName = &"BUILDER_IDLE"
const MODE_DRIBBLE_POP: StringName = &"DRIBBLE_POP"
const MODE_DRIBBLE_L: StringName = &"DRIBBLE_L"
const MODE_DRIBBLE_R: StringName = &"DRIBBLE_R"
const MODE_CROSSOVER: StringName = &"CROSSOVER"
const MODE_SHOT: StringName = &"SHOT"
const MODE_LAYUP: StringName = &"LAYUP"
const MODE_DUNK: StringName = &"DUNK"
const MODE_PASS: StringName = &"PASS"

var _ball_mesh_instance: MeshInstance3D = null
var _shadow_instance: MeshInstance3D = null
var _ball_mat: ShaderMaterial = null
var _outline_mat: ShaderMaterial = null
var _shadow_mat: ShaderMaterial = null
var _triangle_count: int = 0
var _spin_angle: float = 0.0
var _last_ik_applied: bool = false
var _initialized: bool = false


static func is_ik_active_for_mode(ball_mode: StringName) -> bool:
	return ball_mode != MODE_NONE


func was_ik_applied_last_update() -> bool:
	return _last_ik_applied


func _ready() -> void:
	_ensure_initialized()


func get_triangle_count() -> int:
	_ensure_initialized()
	return _triangle_count


func update_for_player(
	rig: PlayerRig,
	ball_mode: StringName,
	clip_time_sec: float,
	clip_duration_sec: float,
	apex_time_sec: float = 0.55,
	sync_skeleton: bool = true
) -> void:
	_ensure_initialized()
	_last_ik_applied = false
	if rig == null or rig.get_metrics() == null:
		visible = false
		return

	if not is_ik_active_for_mode(ball_mode):
		visible = false
		if sync_skeleton:
			rig.sync_skeleton_from_joints()
		return

	visible = true
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
	var dur: float = maxf(clip_duration_sec, 0.05)
	var t_norm: float = fposmod(clip_time_sec, dur) / dur
	var hips: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_HIPS)
	var spine: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_SPINE)
	var rig_xf: Transform3D = rig.global_transform if rig.is_inside_tree() else rig.transform
	var rig_rot: Basis = rig_xf.basis.orthonormalized()
	var hips_world: Vector3 = hips.global_position if rig.is_inside_tree() else (rig_xf * hips.position)
	var spine_world: Vector3 = spine.global_position if rig.is_inside_tree() else (hips_world + rig_rot * spine.position)

	var ball_world: Vector3 = hips_world
	var snap_left: bool = false
	var snap_right: bool = false
	var target_l: Vector3 = Vector3.ZERO
	var target_r: Vector3 = Vector3.ZERO
	var ik_blend_l: float = 0.0
	var ik_blend_r: float = 0.0
	var pole_l: Vector3 = Vector3.ZERO
	var pole_r: Vector3 = Vector3.ZERO

	var player_data: PlayerData = rig.get_player_data()
	var dominant_left: bool = player_data != null and player_data.handedness == PlayerData.Handedness.LEFT
	var dom_sign: float = -1.0 if dominant_left else 1.0

	match ball_mode:
		MODE_HIP_HOLD:
			var side_offset: Vector3 = rig_rot * Vector3(dom_sign * (m.chest_width * 0.54), 0.03 * m.h_scale, -0.15 * m.h_scale)
			ball_world = hips_world + side_offset
			var hip_hand_pt: Vector3 = ball_world + rig_rot * Vector3(dom_sign * 0.088, 0.052, 0.015)
			if dominant_left:
				snap_left = true
				target_l = hip_hand_pt
				ik_blend_l = 0.86
			else:
				snap_right = true
				target_r = hip_hand_pt
				ik_blend_r = 0.86
			_spin_angle = fmod(_spin_angle + 0.025, TAU)
		MODE_BUILDER_IDLE:
			# 6.4s loose street-2K Salem Ave driveway rhythm:
			# 0.00..0.34 -> swagger hip cradle + gentle breathing bob
			# 0.34..0.40 -> smooth drop off hip into waist pocket
			# 0.40..0.55 -> crisp pocket-rhythm pound bounce on dominant side
			# 0.55..0.72 -> casual front cross-pocket sweep bounce & catch back in dominant pocket
			# 0.72..0.82 -> flick spin-tuck back onto hip
			# 0.82..1.00 -> settled swagger hip cradle
			var hip_ball_pos: Vector3 = hips_world + rig_rot * Vector3(dom_sign * (m.chest_width * 0.54), 0.03 * m.h_scale, -0.15 * m.h_scale)
			var pocket_xz: Vector3 = rig_rot * Vector3(dom_sign * (m.shoulder_x + 0.14 * m.h_scale), 0.0, -0.34 * m.h_scale)
			var pocket_high: Vector3 = Vector3(hips_world.x + pocket_xz.x, m.hip_y * 0.91, hips_world.z + pocket_xz.z)
			var hand_pt_b: Vector3 = Vector3.ZERO
			var hand_blend_b: float = 0.86
			var use_off_hand: bool = false
			if t_norm < 0.34:
				var breathe_bob: float = sin(t_norm * TAU * 3.0) * 0.012 * m.h_scale
				ball_world = hip_ball_pos + Vector3(0.0, breathe_bob, 0.0)
				hand_pt_b = ball_world + rig_rot * Vector3(dom_sign * 0.088, 0.052, 0.015)
				hand_blend_b = 0.86
				_spin_angle = fmod(_spin_angle + 0.02, TAU)
			elif t_norm < 0.40:
				var drop_u: float = (t_norm - 0.34) / 0.06
				var smooth_drop: float = drop_u * drop_u * (3.0 - 2.0 * drop_u)
				ball_world = hip_ball_pos.lerp(pocket_high, smooth_drop)
				hand_pt_b = ball_world + rig_rot * Vector3(dom_sign * lerpf(0.088, 0.015, smooth_drop), lerpf(0.052, BALL_RADIUS_M * 0.95, smooth_drop), lerpf(0.015, 0.01, smooth_drop))
				hand_blend_b = 0.90
				_spin_angle = fmod(_spin_angle + 0.08, TAU)
			elif t_norm < 0.55:
				var pound_u: float = (t_norm - 0.40) / 0.15
				var h_norm: float = evaluate_pocket_dribble_height(pound_u)
				var lat_ride: float = sin(pound_u * TAU) * 0.035 * m.h_scale
				var lateral_off: Vector3 = rig_rot * Vector3(dom_sign * lat_ride, 0.0, 0.0)
				var ball_y_b: float = lerpf(BALL_RADIUS_M, m.hip_y * 0.92, h_norm)
				ball_world = Vector3(pocket_high.x + lateral_off.x, ball_y_b, pocket_high.z + lateral_off.z)
				var hand_y_b: float = maxf(ball_y_b + BALL_RADIUS_M * 0.94, m.hip_y * 0.56)
				hand_pt_b = Vector3(ball_world.x, hand_y_b, ball_world.z)
				hand_blend_b = 0.92 if h_norm > 0.28 else 0.72
				_spin_angle = fmod(_spin_angle + (0.28 if h_norm < 0.35 else 0.12), TAU)
			elif t_norm < 0.72:
				# Quick street-2K cross-pocket sweep across centerline & crisp pull back
				var cx_u: float = (t_norm - 0.55) / 0.17
				var h_cx: float = evaluate_pocket_dribble_height(cx_u)
				var sway: float = cos(cx_u * TAU) # +1 dom -> -1 center-off -> +1 dom
				var lat_x_cx: float = dom_sign * lerpf(-0.10 * m.h_scale, m.shoulder_x + 0.14 * m.h_scale, (sway + 1.0) * 0.5)
				var fwd_z_cx: float = lerpf(-0.42 * m.h_scale, -0.34 * m.h_scale, (sway + 1.0) * 0.5)
				var off_cx: Vector3 = rig_rot * Vector3(lat_x_cx, 0.0, fwd_z_cx)
				var ball_y_cx: float = lerpf(BALL_RADIUS_M, m.hip_y * 0.88, h_cx)
				ball_world = Vector3(hips_world.x + off_cx.x, ball_y_cx, hips_world.z + off_cx.z)
				var hand_y_cx: float = maxf(ball_y_cx + BALL_RADIUS_M * 0.94, m.hip_y * 0.56)
				hand_pt_b = Vector3(ball_world.x, hand_y_cx, ball_world.z)
				use_off_hand = sway < -0.25
				hand_blend_b = 0.90 if h_cx > 0.25 else 0.68
				_spin_angle = fmod(_spin_angle + 0.26, TAU)
			elif t_norm < 0.82:
				var tuck_u: float = (t_norm - 0.72) / 0.10
				var smooth_tuck: float = tuck_u * tuck_u * (3.0 - 2.0 * tuck_u)
				var spin_lift: float = sin(smooth_tuck * PI) * 0.14 * m.h_scale
				ball_world = pocket_high.lerp(hip_ball_pos, smooth_tuck) + Vector3(0.0, spin_lift, 0.0)
				hand_pt_b = ball_world + rig_rot * Vector3(dom_sign * lerpf(0.015, 0.088, smooth_tuck), lerpf(BALL_RADIUS_M * 0.85, 0.052, smooth_tuck), lerpf(0.01, 0.015, smooth_tuck))
				hand_blend_b = 0.88
				_spin_angle = fmod(_spin_angle + 0.36, TAU)
			else:
				var settle_bob: float = sin((t_norm - 0.82) * TAU * 2.5) * 0.010 * m.h_scale
				ball_world = hip_ball_pos + Vector3(0.0, settle_bob, 0.0)
				hand_pt_b = ball_world + rig_rot * Vector3(dom_sign * 0.088, 0.052, 0.015)
				hand_blend_b = 0.86
				_spin_angle = fmod(_spin_angle + 0.025, TAU)
			var snap_to_left: bool = (not dominant_left) if use_off_hand else dominant_left
			if snap_to_left:
				snap_left = true
				target_l = hand_pt_b
				ik_blend_l = hand_blend_b
			else:
				snap_right = true
				target_r = hand_pt_b
				ik_blend_r = hand_blend_b
		MODE_DRIBBLE_POP:
			# Snappy single hard driveway pound dribble (fast push-down -> crisp rebound -> hip catch!)
			var hip_pos_p: Vector3 = hips_world + rig_rot * Vector3(dom_sign * (m.chest_width * 0.54), 0.03 * m.h_scale, -0.15 * m.h_scale)
			var pop_xz: Vector3 = rig_rot * Vector3(dom_sign * (m.shoulder_x + 0.16 * m.h_scale), 0.0, -0.36 * m.h_scale)
			var pop_top: Vector3 = Vector3(hips_world.x + pop_xz.x, m.hip_y * 0.92, hips_world.z + pop_xz.z)
			var pop_hand: Vector3 = Vector3.ZERO
			if t_norm < 0.72:
				var pu: float = t_norm / 0.72
				var p_h: float = evaluate_pocket_dribble_height(pu)
				var by_p: float = lerpf(BALL_RADIUS_M, m.hip_y * 0.94, p_h)
				var xy_mix: float = sin(pu * PI)
				var base_p: Vector3 = hip_pos_p.lerp(pop_top, clampf(xy_mix * 1.4, 0.0, 1.0))
				ball_world = Vector3(base_p.x, by_p, base_p.z)
				pop_hand = Vector3(ball_world.x, maxf(by_p + BALL_RADIUS_M * 0.94, m.hip_y * 0.54), ball_world.z)
				_spin_angle = fmod(_spin_angle + 0.34, TAU)
			else:
				var rec_u: float = (t_norm - 0.72) / 0.28
				var sr: float = rec_u * rec_u * (3.0 - 2.0 * rec_u)
				ball_world = pop_top.lerp(hip_pos_p, sr)
				pop_hand = ball_world + rig_rot * Vector3(dom_sign * 0.088, 0.052, 0.015)
				_spin_angle = fmod(_spin_angle + 0.16, TAU)
			if dominant_left:
				snap_left = true
				target_l = pop_hand
				ik_blend_l = 0.94
			else:
				snap_right = true
				target_r = pop_hand
				ik_blend_r = 0.94
		MODE_DRIBBLE_R, MODE_DRIBBLE_L:
			# Authentic NBA 2K pocket-dribble rhythm:
			# Waist-high float/hang pocket (hand cushions & rides ball laterally with hips) ->
			# fast wrist push-down acceleration -> crisp elastic hardwood rebound -> smooth catch!
			var is_left: bool = ball_mode == MODE_DRIBBLE_L
			var side_s: float = -1.0 if is_left else 1.0
			var h_norm: float = evaluate_pocket_dribble_height(t_norm)
			var low_y: float = BALL_RADIUS_M
			var high_y: float = m.hip_y * 0.95
			var ball_y: float = lerpf(low_y, high_y, h_norm)
			# Subtle lateral pocket ride as hips shift weight during the hang phase
			var pocket_ride_x: float = sin(t_norm * TAU) * 0.048 * m.h_scale
			var pocket_ride_z: float = -cos(t_norm * TAU) * 0.025 * m.h_scale
			var xz_offset: Vector3 = rig_rot * Vector3(side_s * (m.shoulder_x + 0.14 * m.h_scale + pocket_ride_x), 0.0, -0.34 * m.h_scale + pocket_ride_z)
			ball_world = Vector3(hips_world.x + xz_offset.x, ball_y, hips_world.z + xz_offset.z)
			# Hand rides slightly outside-top in pocket hang, then drives straight down on push
			var hand_y: float = maxf(ball_y + BALL_RADIUS_M * 0.94, m.hip_y * 0.55)
			var palm_side: float = side_s * lerpf(0.01, 0.042, h_norm)
			var hand_pt: Vector3 = Vector3(ball_world.x, hand_y, ball_world.z) + rig_rot * Vector3(palm_side, 0.0, 0.015)
			var dribble_ik: float = 0.95 if h_norm > 0.25 else 0.78
			if is_left:
				snap_left = true
				target_l = hand_pt
				ik_blend_l = dribble_ik
			else:
				snap_right = true
				target_r = hand_pt
				ik_blend_r = dribble_ik
			_spin_angle = fmod(_spin_angle + (0.32 if h_norm < 0.35 else 0.14), TAU)
		MODE_CROSSOVER:
			# Authentic 2K pocket crossover: high hang on right -> fast violent cross-floor snap ->
			# crisp rebound into left hang pocket -> mirror snap back!
			var half_phase: float = fposmod(t_norm * 2.0, 1.0)
			var going_left: bool = t_norm < 0.5
			var h_cross: float = evaluate_pocket_dribble_height(half_phase)
			# Non-linear lateral sweep: lingers in outer pocket hang, snaps violently across midline!
			var smooth_sweep: float = half_phase * half_phase * (3.0 - 2.0 * half_phase)
			var snap_sweep: float = clampf((half_phase - 0.20) / 0.56, 0.0, 1.0)
			snap_sweep = snap_sweep * snap_sweep * (3.0 - 2.0 * snap_sweep)
			var sweep_mix: float = lerpf(smooth_sweep, snap_sweep, 0.72)
			var side_pos: float = lerpf(1.0, -1.0, sweep_mix) if going_left else lerpf(-1.0, 1.0, sweep_mix)
			var ball_y: float = lerpf(BALL_RADIUS_M, m.hip_y * 0.91, h_cross)
			var lat_x: float = side_pos * (m.shoulder_x + 0.16 * m.h_scale)
			var fwd_z: float = lerpf(-0.46 * m.h_scale, -0.35 * m.h_scale, absf(side_pos))
			var off: Vector3 = rig_rot * Vector3(lat_x, 0.0, fwd_z)
			ball_world = Vector3(hips_world.x + off.x, ball_y, hips_world.z + off.z)
			if side_pos >= 0.0:
				snap_right = true
				target_r = Vector3(ball_world.x, maxf(ball_y + BALL_RADIUS_M * 0.92, m.hip_y * 0.54), ball_world.z)
				ik_blend_r = clampf(side_pos * 1.45, 0.22, 0.95)
			else:
				snap_left = true
				target_l = Vector3(ball_world.x, maxf(ball_y + BALL_RADIUS_M * 0.92, m.hip_y * 0.54), ball_world.z)
				ik_blend_l = clampf(-side_pos * 1.45, 0.22, 0.95)
			_spin_angle = fmod(_spin_angle + (0.38 if h_cross < 0.35 else 0.18), TAU)
		MODE_SHOT:
			var release_t: float = clampf(apex_time_sec, 0.35, dur * 0.85)
			if clip_time_sec <= release_t:
				var lift_u: float = clampf(clip_time_sec / maxf(release_t, 0.01), 0.0, 1.0)
				# One-motion shot path: coils cleanly at chest pocket -> rises straight up forehead set point!
				var smooth_u: float = lift_u * lift_u * (3.0 - 2.0 * lift_u)
				var gather_local: Vector3 = Vector3(0.06 * m.h_scale, 0.14 * m.h_scale, -0.34 * m.h_scale)
				var pocket_local: Vector3 = Vector3(0.08 * m.h_scale, m.torso_h + m.head_h * 0.96, -0.25 * m.h_scale)
				var release_local: Vector3 = Vector3(0.09 * m.h_scale, m.torso_h + m.head_h + m.upper_arm_len * 0.74, -0.29 * m.h_scale)
				var local_ball: Vector3 = gather_local.lerp(pocket_local, clampf(smooth_u * 1.42, 0.0, 1.0))
				if smooth_u > 0.54:
					local_ball = pocket_local.lerp(release_local, (smooth_u - 0.54) / 0.46)
				ball_world = spine_world + rig_rot * local_ball
				snap_right = true
				target_r = ball_world + rig_rot * Vector3(0.025, -BALL_RADIUS_M * 0.85, 0.045)
				ik_blend_r = 0.92
				# Tuck shooting elbow cleanly under the basketball (no chicken-wing flare!)
				pole_r = Vector3(0.24, -0.82, -0.52).normalized()
				snap_left = true
				target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.95, -0.02, 0.02)
				ik_blend_l = clampf(1.0 - maxf(0.0, (smooth_u - 0.76) / 0.24), 0.0, 0.88)
				pole_l = Vector3(-0.62, -0.58, 0.52).normalized()
			else:
				# Showcase post-release ballistic arc out of fingertips before clip loops
				var air_t: float = clip_time_sec - release_t
				var release_origin: Vector3 = spine_world + rig_rot * Vector3(0.09 * m.h_scale, m.torso_h + m.head_h + m.upper_arm_len * 0.74, -0.29 * m.h_scale)
				var launch_vel: Vector3 = rig_rot * Vector3(0.0, 3.6, -2.8)
				ball_world = release_origin + launch_vel * air_t + Vector3(0.0, -4.9 * air_t * air_t, 0.0)
				ball_world.y = maxf(BALL_RADIUS_M, ball_world.y)
				_spin_angle = fmod(_spin_angle - 0.45, TAU)
		MODE_LAYUP:
			var wr_r: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_R)
			var hand_world: Vector3 = wr_r.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_R])
			ball_world = hand_world + rig_rot * Vector3(0.0, BALL_RADIUS_M * 0.85, -0.06)
			snap_right = true
			target_r = ball_world + rig_rot * Vector3(0.0, -BALL_RADIUS_M * 0.9, 0.03)
			ik_blend_r = 0.85
			pole_r = Vector3(0.32, -0.78, -0.54).normalized()
		MODE_DUNK:
			var wr_r: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_R)
			var hand_world: Vector3 = wr_r.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_R])
			ball_world = hand_world + rig_rot * Vector3(0.02, BALL_RADIUS_M * 0.75, -0.09)
			snap_right = true
			target_r = ball_world + rig_rot * Vector3(0.0, -BALL_RADIUS_M * 0.8, 0.05)
			ik_blend_r = 0.90
			pole_r = Vector3(0.45, -0.62, 0.64).normalized()
		MODE_PASS:
			var push_u: float = AnimKeyframeData.evaluate_ease(AnimKeyframeData.EaseProfile.SNAP_OUT, clampf(t_norm / 0.40, 0.0, 1.0)) if t_norm < 0.40 else (1.0 - clampf((t_norm - 0.55) / 0.45, 0.0, 1.0))
			var local_p: Vector3 = Vector3(0.0, m.torso_h * 0.56, lerpf(-0.30, -0.78, push_u) * m.h_scale)
			ball_world = spine_world + rig_rot * local_p
			snap_left = true
			snap_right = true
			target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.95, 0.0, 0.04)
			target_r = ball_world + rig_rot * Vector3(BALL_RADIUS_M * 0.95, 0.0, 0.04)
			ik_blend_l = 0.90
			ik_blend_r = 0.90
			pole_l = Vector3(-0.74, -0.44, 0.50).normalized()
			pole_r = Vector3(0.74, -0.44, 0.50).normalized()

	if snap_left and ik_blend_l > 0.01:
		solve_arm_ik_lite(rig, true, target_l, ik_blend_l, pole_l)
		_last_ik_applied = true
	if snap_right and ik_blend_r > 0.01:
		solve_arm_ik_lite(rig, false, target_r, ik_blend_r, pole_r)
		_last_ik_applied = true

	if sync_skeleton:
		rig.sync_skeleton_from_joints()

	if is_inside_tree():
		global_position = ball_world
	else:
		position = ball_world
	if _ball_mesh_instance != null:
		_ball_mesh_instance.rotation = Vector3(_spin_angle, 0.35, 0.0)
	if _shadow_instance != null:
		var floor_drop: float = maxf(0.0, ball_world.y - BALL_RADIUS_M)
		var sh_s: float = clampf(1.0 - floor_drop * 0.25, 0.35, 1.0)
		_shadow_instance.position = Vector3(0.0, 0.009 - ball_world.y, 0.0)
		_shadow_instance.scale = Vector3(sh_s, 1.0, sh_s)
		if _shadow_mat != null:
			_shadow_mat.set_shader_parameter("opacity", clampf(1.0 - floor_drop * 0.45, 0.18, 1.0))


static func evaluate_pocket_dribble_height(raw_phase: float) -> float:
	## Authentic NBA 2K basketball pocket-dribble curve on phase in [0, 1]:
	## 0.00..0.28 -> waist-high float/hang pocket (hand cushions & rides ball laterally)
	## 0.28..0.50 -> fast wrist push-down acceleration straight into the hardwood (0.0 at 0.50)
	## 0.50..0.74 -> crisp elastic rebound snap decelerating under gravity up into pocket
	## 0.74..1.00 -> soft pocket cushion catch settling back into hang
	var p: float = fposmod(raw_phase, 1.0)
	if p < 0.28:
		var u_hang: float = p / 0.28
		return 0.96 + 0.04 * sin(u_hang * PI)
	if p < 0.50:
		var u_down: float = (p - 0.28) / 0.22
		return 0.96 * (1.0 - pow(u_down, 1.90))
	if p < 0.74:
		var u_up: float = (p - 0.50) / 0.24
		return 1.0 - pow(1.0 - u_up, 2.35)
	var u_ride: float = (p - 0.74) / 0.26
	var s_ride: float = u_ride * u_ride * (3.0 - 2.0 * u_ride)
	return 1.0 - 0.04 * s_ride


static func solve_arm_ik_lite(
	rig: PlayerRig,
	is_left: bool,
	world_target: Vector3,
	blend: float = 1.0,
	pole_override: Vector3 = Vector3.ZERO
) -> void:
	## Analytic 2-bone IK solver directly adjusting the authoritative shoulder & elbow Node3D joints.
	if rig == null or not rig.is_inside_tree():
		return
	var b_sh: int = CharacterMeshBuilder.BONE_SHOULDER_L if is_left else CharacterMeshBuilder.BONE_SHOULDER_R
	var b_el: int = CharacterMeshBuilder.BONE_ELBOW_L if is_left else CharacterMeshBuilder.BONE_ELBOW_R
	var b_wr: int = CharacterMeshBuilder.BONE_WRIST_L if is_left else CharacterMeshBuilder.BONE_WRIST_R

	var sh: Node3D = rig.get_joint_by_index(b_sh)
	var el: Node3D = rig.get_joint_by_index(b_el)
	var wr: Node3D = rig.get_joint_by_index(b_wr)
	var spine_parent: Node3D = sh.get_parent() as Node3D
	if spine_parent == null:
		return

	var l1: float = el.position.length()
	var l2: float = wr.position.length()
	if l1 <= 0.01 or l2 <= 0.01:
		return

	# Convert target into shoulder parent's (spine) local space for rock-solid numeric precision
	var inv_parent: Transform3D = spine_parent.global_transform.affine_inverse()
	var sh_local: Vector3 = sh.position
	var tgt_local: Vector3 = inv_parent * world_target
	var to_tgt: Vector3 = tgt_local - sh_local
	var raw_dist: float = to_tgt.length()
	if raw_dist < 0.001:
		return

	var min_reach: float = absf(l1 - l2) + 0.03
	var max_reach: float = (l1 + l2) * 0.992
	var dist: float = clampf(raw_dist, min_reach, max_reach)
	var dir: Vector3 = to_tgt / raw_dist

	# Outward-athletic elbow pole (never inverts inward or clips forearm through ribcage!)
	var pole_hint: Vector3 = pole_override.normalized() if pole_override.length_squared() > 0.01 else Vector3(-0.68 if is_left else 0.68, -0.30, 0.66).normalized()
	var bend_plane_n: Vector3 = dir.cross(pole_hint)
	if bend_plane_n.length_squared() < 1e-5:
		bend_plane_n = dir.cross(Vector3.UP)
	bend_plane_n = bend_plane_n.normalized()
	var bend_out: Vector3 = bend_plane_n.cross(dir).normalized()
	if bend_out.dot(pole_hint) < 0.0:
		bend_out = -bend_out

	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var upper_dir: Vector3 = (dir * cos_a + bend_out * sin_a).normalized()
	var elbow_local: Vector3 = sh_local + upper_dir * l1
	var clamped_tgt: Vector3 = sh_local + dir * dist
	var lower_dir: Vector3 = (clamped_tgt - elbow_local).normalized()

	# Align shoulder's -Y axis with upper_dir, and elbow's -Y axis with lower_dir
	var sh_basis_target: Basis = _basis_from_neg_y(upper_dir, bend_plane_n)
	var sh_q_target: Quaternion = sh_basis_target.get_rotation_quaternion()
	sh.quaternion = sh.quaternion.slerp(sh_q_target, clampf(blend, 0.0, 1.0))

	var lower_in_sh: Vector3 = (sh.quaternion.inverse() * lower_dir).normalized()
	var pole_in_sh: Vector3 = (sh.quaternion.inverse() * bend_plane_n).normalized()
	var el_basis_target: Basis = _basis_from_neg_y(lower_in_sh, pole_in_sh)
	var el_q_target: Quaternion = el_basis_target.get_rotation_quaternion()
	el.quaternion = el.quaternion.slerp(el_q_target, clampf(blend, 0.0, 1.0))


static func _basis_from_neg_y(neg_y_dir: Vector3, hint_axis: Vector3) -> Basis:
	var y_axis: Vector3 = (-neg_y_dir).normalized()
	var x_axis: Vector3 = hint_axis - y_axis * hint_axis.dot(y_axis)
	if x_axis.length_squared() < 1e-5:
		var fallback: Vector3 = Vector3.RIGHT if absf(y_axis.x) < 0.85 else Vector3.FORWARD
		x_axis = fallback.cross(y_axis)
	x_axis = x_axis.normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	x_axis = y_axis.cross(z_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	var outline_shader: Shader = ResourceLoader.load("res://shaders/outline_hull.gdshader") as Shader
	var shadow_shader: Shader = ResourceLoader.load("res://shaders/contact_shadow.gdshader") as Shader
	assert(toon_shader != null and outline_shader != null and shadow_shader != null, "BallRig failed to load shaders")

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = outline_shader
	_outline_mat.set_shader_parameter("outline_color", Color(0.045, 0.045, 0.06, 1.0))
	_outline_mat.set_shader_parameter("outline_width_px", 2.0)
	_outline_mat.set_shader_parameter("viewport_resolution", Vector2(960.0, 540.0))
	_outline_mat.set_shader_parameter("max_world_extrusion", 0.016)
	_outline_mat.set_shader_parameter("use_vertex_normal", 1.0)

	_ball_mat = ShaderMaterial.new()
	_ball_mat.shader = toon_shader
	_ball_mat.set_shader_parameter("derive_flat_normals", 1.0)
	_ball_mat.set_shader_parameter("diffuse_gain", 0.44)
	_ball_mat.set_shader_parameter("max_diffuse_factor", 0.92)
	_ball_mat.set_shader_parameter("ambient_lift", 0.16)
	_ball_mat.next_pass = _outline_mat

	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = shadow_shader
	_shadow_mat.set_shader_parameter("opacity", 1.0)

	_ball_mesh_instance = MeshInstance3D.new()
	_ball_mesh_instance.name = "BasketballMesh"
	_ball_mesh_instance.mesh = _build_basketball_mesh()
	_ball_mesh_instance.material_override = _ball_mat
	_ball_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_ball_mesh_instance)

	_shadow_instance = MeshInstance3D.new()
	_shadow_instance.name = "BallContactShadow"
	_shadow_instance.mesh = CharacterMeshBuilder.build_contact_shadow_mesh(0.14, 0.14)
	_shadow_instance.material_override = _shadow_mat
	_shadow_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow_instance)


func _build_basketball_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle_count = 0

	var rings: int = 8
	var segs: int = 12
	var r_m: float = BALL_RADIUS_M

	for r: int in range(rings):
		var phi0: float = -PI * 0.5 + PI * float(r) / float(rings)
		var phi1: float = -PI * 0.5 + PI * float(r + 1) / float(rings)
		for s: int in range(segs):
			var th0: float = TAU * float(s) / float(segs)
			var th1: float = TAU * float((s + 1) % segs) / float(segs)

			var n00: Vector3 = Vector3(cos(phi0) * cos(th0), sin(phi0), cos(phi0) * sin(th0))
			var n01: Vector3 = Vector3(cos(phi0) * cos(th1), sin(phi0), cos(phi0) * sin(th1))
			var n10: Vector3 = Vector3(cos(phi1) * cos(th0), sin(phi1), cos(phi1) * sin(th0))
			var n11: Vector3 = Vector3(cos(phi1) * cos(th1), sin(phi1), cos(phi1) * sin(th1))

			var mid_n: Vector3 = (n00 + n01 + n10 + n11).normalized()
			var face_c: Color = _sample_ball_seam_color(mid_n)
			var p00: Vector3 = n00 * r_m
			var p01: Vector3 = n01 * r_m
			var p10: Vector3 = n10 * r_m
			var p11: Vector3 = n11 * r_m

			if r == 0:
				_emit_tri(st, p00, p11, p10, n00, n11, n10, face_c)
			elif r == rings - 1:
				_emit_tri(st, p10, p00, p01, n10, n00, n01, face_c)
			else:
				_emit_tri(st, p01, p11, p10, n01, n11, n10, face_c)
				_emit_tri(st, p01, p10, p00, n01, n10, n00, face_c)

	# Crisp thin equatorial & meridian seam bands slightly proud of surface so black ribs pop cleanly
	var band_r: float = r_m * 1.018
	var band_w: float = 0.011
	for s: int in range(segs):
		var a0: float = TAU * float(s) / float(segs)
		var a1: float = TAU * float((s + 1) % segs) / float(segs)
		# Horizontal equator seam
		var e0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var e1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		_emit_band_quad(st, e0 * band_r - Vector3(0, band_w, 0), e0 * band_r + Vector3(0, band_w, 0), e1 * band_r + Vector3(0, band_w, 0), e1 * band_r - Vector3(0, band_w, 0), e0, e1, SEAM_BLACK)
		# Vertical meridian seam (XY plane)
		var m0: Vector3 = Vector3(cos(a0), sin(a0), 0.0)
		var m1: Vector3 = Vector3(cos(a1), sin(a1), 0.0)
		_emit_band_quad(st, m0 * band_r - Vector3(0, 0, band_w), m0 * band_r + Vector3(0, 0, band_w), m1 * band_r + Vector3(0, 0, band_w), m1 * band_r - Vector3(0, 0, band_w), m0, m1, SEAM_BLACK)
		# Second perpendicular meridian seam (YZ plane)
		var k0: Vector3 = Vector3(0.0, sin(a0), cos(a0))
		var k1: Vector3 = Vector3(0.0, sin(a1), cos(a1))
		_emit_band_quad(st, k0 * band_r - Vector3(band_w, 0, 0), k0 * band_r + Vector3(band_w, 0, 0), k1 * band_r + Vector3(band_w, 0, 0), k1 * band_r - Vector3(band_w, 0, 0), k0, k1, SEAM_BLACK)

	return st.commit()


static func _sample_ball_seam_color(n: Vector3) -> Color:
	var shade: float = 1.0 - absf(n.y) * 0.08
	return MeshBuilder.tint_ao(BALL_ORANGE, shade)


func _emit_band_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	n0: Vector3,
	n1: Vector3,
	col: Color
) -> void:
	# Orient CW outward matching radial normal n0
	var e1: Vector3 = p1 - p0
	var e2: Vector3 = p2 - p0
	if e2.cross(e1).dot(n0) >= 0.0:
		_emit_tri(st, p0, p1, p2, n0, n0, n1, col)
		_emit_tri(st, p0, p2, p3, n0, n1, n1, col)
	else:
		_emit_tri(st, p0, p2, p1, n0, n1, n0, col)
		_emit_tri(st, p0, p3, p2, n0, n1, n1, col)


func _emit_tri(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	col: Color
) -> void:
	st.set_normal(n0.normalized())
	st.set_color(col)
	st.add_vertex(p0)
	st.set_normal(n1.normalized())
	st.set_color(col)
	st.add_vertex(p1)
	st.set_normal(n2.normalized())
	st.set_color(col)
	st.add_vertex(p2)
	_triangle_count += 1
