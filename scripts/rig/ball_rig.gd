class_name BallRig
extends Node3D
## Procedural low-poly basketball (safety orange with black seam channels + 2px outline)
## and analytic 2-bone IK-lite solver coupling a PlayerRig's shoulder/elbow/wrist Node3D
## chain onto curved 3D dribble pockets, crossovers, shots, layups, passes, and dunks.

const BALL_RADIUS_M: float = 0.120
const GRAVITY_MPS2: float = 9.81
const BALL_RESTITUTION: float = 0.82
const DEFAULT_DRIBBLE_CYCLE_SEC: float = 0.66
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

# Shared timing checkpoints for builder_idle so BallRig and ProceduralAnimator stay locked 1:1
const BUILDER_CYCLE_SEC: float = 7.20
const BUILDER_T_DROP_START: float = 1.45
const BUILDER_T_BOUNCE1_START: float = 1.72
const BUILDER_T_BOUNCE2_START: float = 2.26
const BUILDER_T_CROSS_OUT_START: float = 2.80
const BUILDER_T_CROSS_BACK_START: float = 3.62
const BUILDER_T_TUCK_START: float = 4.44
const BUILDER_T_SETTLE_START: float = 5.10

# Shared crossover split ratio (asymmetric NBA arcade hesitation cadence)
const CROSSOVER_FIRST_HALF_FRAC: float = 0.4667 # 0.42s / 0.90s

var _ball_mesh_instance: MeshInstance3D = null
var _shadow_instance: MeshInstance3D = null
var _ball_mat: ShaderMaterial = null
var _shadow_mat: ShaderMaterial = null
var _triangle_count: int = 0
var _spin_angle: float = 0.0
var _spin_yaw: float = 0.35
var _last_ik_applied: bool = false
var _initialized: bool = false
var _cached_release_mode: StringName = MODE_NONE
var _cached_release_local: Vector3 = Vector3.ZERO
var _has_cached_release: bool = false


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
	sync_skeleton: bool = true,
	use_mocap_wrist_anchor: bool = false
) -> void:
	_ensure_initialized()
	_last_ik_applied = false
	if rig == null or rig.get_metrics() == null:
		visible = false
		return

	if not is_ik_active_for_mode(ball_mode):
		visible = false
		_has_cached_release = false
		_cached_release_mode = MODE_NONE
		if sync_skeleton:
			rig.sync_skeleton_from_joints()
		return

	if ball_mode != _cached_release_mode:
		_has_cached_release = false
		_cached_release_mode = ball_mode

	visible = true
	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
	var dur: float = maxf(clip_duration_sec, 0.05)
	var t_loop: float = fposmod(clip_time_sec, dur)
	var t_norm: float = t_loop / dur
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
			var side_offset: Vector3 = rig_rot * Vector3(dom_sign * (m.chest_width * 0.56), 0.04 * m.h_scale, -0.17 * m.h_scale)
			ball_world = hips_world + side_offset
			var hip_hand_pt: Vector3 = ball_world + rig_rot * Vector3(dom_sign * 0.095, 0.038, 0.025)
			var hip_pole: Vector3 = Vector3(dom_sign * 0.72, -0.18, 0.67).normalized()
			if dominant_left:
				snap_left = true
				target_l = hip_hand_pt
				ik_blend_l = 0.84
				pole_l = hip_pole
			else:
				snap_right = true
				target_r = hip_hand_pt
				ik_blend_r = 0.84
				pole_r = hip_pole
			_spin_angle = fmod(_spin_angle + 0.025, TAU)

		MODE_BUILDER_IDLE:
			# 7.20s alive-from-frame-1 Salem Ave driveway rhythm:
			# 0.00..1.45s: Hip-cradle swagger + athletic sway & subtle hip-ball roll
			# 1.45..1.72s: Smooth arc off hip into dominant dribble pocket
			# 1.72..2.26s: Curved pocket bounce #1 (floor impact at 1.99s)
			# 2.26..2.80s: Deeper curved pocket pound #2 (floor impact at 2.53s)
			# 2.80..3.62s: Curved front cross-tap dominant -> off-hand (floor at 3.21s, smooth overlap hand-off)
			# 3.62..4.44s: Curved front cross-tap off-hand -> dominant (floor at 4.03s, smooth overlap hand-off)
			# 4.44..5.10s: Casual spin-tuck arc back up onto hip
			# 5.10..7.20s: Relaxed weight-shift hip cradle settling cleanly back into loop start
			var hip_ball_pos: Vector3 = hips_world + rig_rot * Vector3(
				dom_sign * (m.chest_width * 0.56),
				0.03 * m.h_scale,
				-0.17 * m.h_scale
			)
			var pocket_ready: Vector3 = _compute_curved_dribble_ball_pos(hips_world, rig_rot, m, dom_sign, 0.0, 1.0)
			var hip_pole_dom: Vector3 = Vector3(dom_sign * 0.72, -0.18, 0.67).normalized()
			var drb_pole_dom: Vector3 = Vector3(dom_sign * 0.62, 0.05, 0.78).normalized()
			var drb_pole_off: Vector3 = Vector3(-dom_sign * 0.62, 0.05, 0.78).normalized()

			var dom_target: Vector3 = Vector3.ZERO
			var dom_blend: float = 0.0
			var off_target: Vector3 = Vector3.ZERO
			var off_blend: float = 0.0

			if t_loop < BUILDER_T_DROP_START:
				var u_sway: float = t_loop / BUILDER_T_DROP_START
				# Lively casual hip-cradle pop & roll across the opening weight shift
				var roll_y: float = sin(u_sway * PI) * 0.085 * m.h_scale + sin(u_sway * TAU * 1.5) * 0.020 * m.h_scale
				var roll_z: float = -sin(u_sway * PI) * 0.085 * m.h_scale
				var roll_x: float = dom_sign * sin(u_sway * TAU) * 0.045 * m.h_scale
				ball_world = hip_ball_pos + rig_rot * Vector3(roll_x, roll_y, roll_z)
				dom_target = ball_world + rig_rot * Vector3(dom_sign * 0.095, 0.038, 0.025)
				dom_blend = 0.84
				_spin_angle = fmod(_spin_angle + 0.06, TAU)

			elif t_loop < BUILDER_T_BOUNCE1_START:
				var u_drop: float = (t_loop - BUILDER_T_DROP_START) / (BUILDER_T_BOUNCE1_START - BUILDER_T_DROP_START)
				var s_drop: float = _smooth01(u_drop)
				var drop_arc_z: float = -sin(s_drop * PI) * 0.06 * m.h_scale
				ball_world = hip_ball_pos.lerp(pocket_ready, s_drop) + rig_rot * Vector3(0.0, sin(s_drop * PI) * 0.03 * m.h_scale, drop_arc_z)
				dom_target = ball_world + rig_rot * Vector3(
					dom_sign * lerpf(0.095, 0.042, s_drop),
					lerpf(0.038, BALL_RADIUS_M * 0.96, s_drop),
					lerpf(0.025, 0.035, s_drop)
				)
				dom_blend = 0.88
				drb_pole_dom = hip_pole_dom.lerp(drb_pole_dom, s_drop).normalized()
				_spin_angle = fmod(_spin_angle + 0.10, TAU)

			elif t_loop < BUILDER_T_BOUNCE2_START:
				var p1: float = (t_loop - BUILDER_T_BOUNCE1_START) / (BUILDER_T_BOUNCE2_START - BUILDER_T_BOUNCE1_START)
				ball_world = _compute_curved_dribble_ball_pos(hips_world, rig_rot, m, dom_sign, p1, 0.96)
				dom_target = _compute_curved_dribble_hand_pos(ball_world, hips_world, rig_rot, m, dom_sign, p1)
				dom_blend = _evaluate_dribble_ik_envelope(p1)
				_spin_angle = fmod(_spin_angle + 0.24, TAU)

			elif t_loop < BUILDER_T_CROSS_OUT_START:
				var p2: float = (t_loop - BUILDER_T_BOUNCE2_START) / (BUILDER_T_CROSS_OUT_START - BUILDER_T_BOUNCE2_START)
				ball_world = _compute_curved_dribble_ball_pos(hips_world, rig_rot, m, dom_sign, p2, 1.08)
				dom_target = _compute_curved_dribble_hand_pos(ball_world, hips_world, rig_rot, m, dom_sign, p2)
				dom_blend = _evaluate_dribble_ik_envelope(p2)
				_spin_angle = fmod(_spin_angle + 0.30, TAU)

			elif t_loop < BUILDER_T_CROSS_BACK_START:
				# Smooth curved cross-pocket tap: dominant side -> off-hand side (ZERO 1-frame snap!)
				var cx1: float = (t_loop - BUILDER_T_CROSS_OUT_START) / (BUILDER_T_CROSS_BACK_START - BUILDER_T_CROSS_OUT_START)
				var cross_out: Dictionary = _evaluate_curved_cross_transfer(hips_world, rig_rot, m, dom_sign, -dom_sign, cx1, 0.88)
				ball_world = cross_out["ball"] as Vector3
				dom_target = cross_out["src_hand"] as Vector3
				dom_blend = float(cross_out["src_blend"])
				off_target = cross_out["dst_hand"] as Vector3
				off_blend = float(cross_out["dst_blend"])
				_spin_angle = fmod(_spin_angle + 0.28, TAU)

			elif t_loop < BUILDER_T_TUCK_START:
				# Smooth curved cross-pocket return: off-hand side -> dominant side (ZERO 1-frame snap!)
				var cx2: float = (t_loop - BUILDER_T_CROSS_BACK_START) / (BUILDER_T_TUCK_START - BUILDER_T_CROSS_BACK_START)
				var cross_back: Dictionary = _evaluate_curved_cross_transfer(hips_world, rig_rot, m, -dom_sign, dom_sign, cx2, 0.90)
				ball_world = cross_back["ball"] as Vector3
				off_target = cross_back["src_hand"] as Vector3
				off_blend = float(cross_back["src_blend"])
				dom_target = cross_back["dst_hand"] as Vector3
				dom_blend = float(cross_back["dst_blend"])
				_spin_angle = fmod(_spin_angle + 0.28, TAU)

			elif t_loop < BUILDER_T_SETTLE_START:
				var u_tuck: float = (t_loop - BUILDER_T_TUCK_START) / (BUILDER_T_SETTLE_START - BUILDER_T_TUCK_START)
				var s_tuck: float = _smooth01(u_tuck)
				var spin_lift: float = sin(s_tuck * PI) * 0.13 * m.h_scale
				var sweep_out: float = dom_sign * sin(s_tuck * PI) * 0.07 * m.h_scale
				ball_world = pocket_ready.lerp(hip_ball_pos, s_tuck) + rig_rot * Vector3(sweep_out, spin_lift, 0.0)
				dom_target = ball_world + rig_rot * Vector3(
					dom_sign * lerpf(0.042, 0.095, s_tuck),
					lerpf(BALL_RADIUS_M * 0.88, 0.038, s_tuck),
					lerpf(0.035, 0.025, s_tuck)
				)
				dom_blend = 0.86
				drb_pole_dom = drb_pole_dom.lerp(hip_pole_dom, s_tuck).normalized()
				_spin_angle = fmod(_spin_angle + 0.34, TAU)

			else:
				var u_set: float = (t_loop - BUILDER_T_SETTLE_START) / maxf(BUILDER_CYCLE_SEC - BUILDER_T_SETTLE_START, 0.01)
				var settle_y: float = sin(u_set * TAU * 1.5) * 0.020 * m.h_scale
				var settle_z: float = -sin(u_set * PI) * 0.032 * m.h_scale
				ball_world = hip_ball_pos + rig_rot * Vector3(0.0, settle_y, settle_z)
				dom_target = ball_world + rig_rot * Vector3(dom_sign * 0.095, 0.038, 0.025)
				dom_blend = 0.84
				drb_pole_dom = hip_pole_dom
				_spin_angle = fmod(_spin_angle + 0.035, TAU)

			if dominant_left:
				if dom_blend > 0.01:
					snap_left = true
					target_l = dom_target
					ik_blend_l = dom_blend
					pole_l = drb_pole_dom
				if off_blend > 0.01:
					snap_right = true
					target_r = off_target
					ik_blend_r = off_blend
					pole_r = drb_pole_off
			else:
				if dom_blend > 0.01:
					snap_right = true
					target_r = dom_target
					ik_blend_r = dom_blend
					pole_r = drb_pole_dom
				if off_blend > 0.01:
					snap_left = true
					target_l = off_target
					ik_blend_l = off_blend
					pole_l = drb_pole_off

		MODE_DRIBBLE_POP:
			# Snappy curved single hard driveway pound dribble (curved sweep forward -> rebound -> hip catch)
			var hip_pos_p: Vector3 = hips_world + rig_rot * Vector3(dom_sign * (m.chest_width * 0.56), 0.03 * m.h_scale, -0.17 * m.h_scale)
			var pop_pole: Vector3 = Vector3(dom_sign * 0.62, 0.05, 0.78).normalized()
			var pop_hand: Vector3 = Vector3.ZERO
			var pop_blend: float = 0.86
			if t_norm < 0.74:
				var pu: float = t_norm / 0.74
				var curved_p: Vector3 = _compute_curved_dribble_ball_pos(hips_world, rig_rot, m, dom_sign, pu, 1.12)
				var enter_w: float = _smooth01(clampf(pu / 0.16, 0.0, 1.0))
				ball_world = hip_pos_p.lerp(curved_p, enter_w)
				ball_world.y = curved_p.y if pu > 0.12 else lerpf(hip_pos_p.y, curved_p.y, enter_w)
				pop_hand = _compute_curved_dribble_hand_pos(ball_world, hips_world, rig_rot, m, dom_sign, pu)
				pop_blend = _evaluate_dribble_ik_envelope(pu)
				_spin_angle = fmod(_spin_angle + 0.34, TAU)
			else:
				var rec_u: float = (t_norm - 0.74) / 0.26
				var sr: float = _smooth01(rec_u)
				var pop_end: Vector3 = _compute_curved_dribble_ball_pos(hips_world, rig_rot, m, dom_sign, 1.0, 1.0)
				ball_world = pop_end.lerp(hip_pos_p, sr) + Vector3(0.0, sin(sr * PI) * 0.08 * m.h_scale, 0.0)
				pop_hand = ball_world + rig_rot * Vector3(dom_sign * 0.095, 0.038, 0.025)
				pop_blend = 0.86
				_spin_angle = fmod(_spin_angle + 0.16, TAU)
			if dominant_left:
				snap_left = true
				target_l = pop_hand
				ik_blend_l = pop_blend
				pole_l = pop_pole
			else:
				snap_right = true
				target_r = pop_hand
				ik_blend_r = pop_blend
				pole_r = pop_pole

		MODE_DRIBBLE_R, MODE_DRIBBLE_L:
			# Newtonian gravity + restitution (e=0.82) curved 3D dribble pocket synced to push-down cycle:
			# Ball sweeps forward/outward on push-down -> rebounds elastically under g=9.81 m/s^2
			# into rising palm; 2-bone arm IK-lite snaps wrist cleanly onto ball without elbow flips!
			var is_left: bool = ball_mode == MODE_DRIBBLE_L
			var side_s: float = -1.0 if is_left else 1.0
			ball_world = _compute_curved_dribble_ball_pos(hips_world, rig_rot, m, side_s, t_norm, 1.0, dur)
			var hand_pt: Vector3 = _compute_curved_dribble_hand_pos(ball_world, hips_world, rig_rot, m, side_s, t_norm, dur)
			var dribble_ik: float = _evaluate_dribble_ik_envelope(t_norm)
			var dribble_pole: Vector3 = Vector3(side_s * 0.62, 0.06, 0.78).normalized()
			if is_left:
				snap_left = true
				target_l = hand_pt
				ik_blend_l = dribble_ik
				pole_l = dribble_pole
			else:
				snap_right = true
				target_r = hand_pt
				ik_blend_r = dribble_ik
				pole_r = dribble_pole
			_spin_angle = fmod(_spin_angle + (0.36 if t_norm > 0.25 and t_norm < 0.72 else 0.16), TAU)

		MODE_CROSSOVER:
			# Asymmetric NBA Street / BallSZN crossover:
			# Right->Left explosive low whip (0.00..0.467) -> hesitation pocket hang -> Left->Right whip back (0.467..1.00)
			# Overlapping smooth hand-off blends guarantee ZERO 1-frame arm pops!
			var going_left: bool = t_norm < CROSSOVER_FIRST_HALF_FRAC
			var half_phase: float = (
				t_norm / CROSSOVER_FIRST_HALF_FRAC
				if going_left
				else (t_norm - CROSSOVER_FIRST_HALF_FRAC) / maxf(1.0 - CROSSOVER_FIRST_HALF_FRAC, 0.01)
			)
			var src_s: float = 1.0 if going_left else -1.0
			var dst_s: float = -src_s
			var cx_data: Dictionary = _evaluate_curved_cross_transfer(hips_world, rig_rot, m, src_s, dst_s, half_phase, 1.0)
			ball_world = cx_data["ball"] as Vector3
			var src_hand: Vector3 = cx_data["src_hand"] as Vector3
			var src_blend: float = float(cx_data["src_blend"])
			var dst_hand: Vector3 = cx_data["dst_hand"] as Vector3
			var dst_blend: float = float(cx_data["dst_blend"])
			if going_left:
				if src_blend > 0.01:
					snap_right = true
					target_r = src_hand
					ik_blend_r = src_blend
					pole_r = Vector3(0.58, 0.04, 0.81).normalized()
				if dst_blend > 0.01:
					snap_left = true
					target_l = dst_hand
					ik_blend_l = dst_blend
					pole_l = Vector3(-0.58, 0.04, 0.81).normalized()
			else:
				if src_blend > 0.01:
					snap_left = true
					target_l = src_hand
					ik_blend_l = src_blend
					pole_l = Vector3(-0.58, 0.04, 0.81).normalized()
				if dst_blend > 0.01:
					snap_right = true
					target_r = dst_hand
					ik_blend_r = dst_blend
					pole_r = Vector3(0.58, 0.04, 0.81).normalized()
			_spin_angle = fmod(_spin_angle + 0.36, TAU)

		MODE_SHOT:
			# Jump shot locked strictly to apex_time_sec (0.550s):
			# On mocap clips, ball tracks the authentic Rokoko shooting wrist up through gather ->
			# set-point -> exact 0.550s release, then launches on true g=9.81 m/s^2 ballistic arc!
			var release_t: float = clampf(apex_time_sec, 0.35, dur * 0.85)
			var catch_local: Vector3 = Vector3(0.08 * m.h_scale, 0.14 * m.h_scale, -0.34 * m.h_scale)
			var dip_local: Vector3 = Vector3(0.11 * m.h_scale, 0.01 * m.h_scale, -0.35 * m.h_scale)
			var set_local: Vector3 = Vector3(0.11 * m.h_scale, m.torso_h + m.head_h * 0.72, -0.26 * m.h_scale)
			var release_local: Vector3 = Vector3(0.10 * m.h_scale, m.torso_h + m.head_h + m.upper_arm_len * 0.92, -0.27 * m.h_scale)

			var wr_r_shot: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_R)
			var wr_l_shot: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_L)
			var wr_r_world: Vector3 = wr_r_shot.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_R])
			var wr_l_world: Vector3 = wr_l_shot.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_L])

			if clip_time_sec <= release_t:
				if use_mocap_wrist_anchor:
					# Anchor directly to mocap shooting palm (blended with guide hand during lower gather)
					var guide_mix: float = 0.35 * (1.0 - _smoothstep(release_t * 0.55, release_t * 0.80, clip_time_sec))
					var palm_cup: Vector3 = wr_r_world.lerp(wr_l_world, guide_mix) + rig_rot * Vector3(0.0, BALL_RADIUS_M * 0.92, -0.065)
					ball_world = palm_cup
					if clip_time_sec >= release_t - 0.16:
						_cached_release_local = rig_xf.affine_inverse() * ball_world
						_has_cached_release = true
					var r_fade_m: float = 1.0 - _smoothstep(release_t * 0.82, release_t * 0.98, clip_time_sec)
					if r_fade_m > 0.01:
						snap_right = true
						target_r = ball_world + rig_rot * Vector3(0.02, -BALL_RADIUS_M * 0.86, 0.04)
						ik_blend_r = 0.55 * r_fade_m
						pole_r = Vector3(0.24, -0.68, -0.69).normalized()
					var l_fade_m: float = 1.0 - _smoothstep(release_t * 0.66, release_t * 0.84, clip_time_sec)
					if l_fade_m > 0.01:
						snap_left = true
						target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.94, -0.02, 0.02)
						ik_blend_l = 0.55 * l_fade_m
						pole_l = Vector3(-0.68, -0.50, 0.54).normalized()
				else:
					var dip_end: float = release_t * 0.28 # ~0.154s
					var set_end: float = release_t * 0.64 # ~0.352s
					var local_ball: Vector3 = catch_local
					if clip_time_sec <= dip_end:
						var u0: float = _smooth01(clip_time_sec / maxf(dip_end, 0.01))
						local_ball = catch_local.lerp(dip_local, u0)
					elif clip_time_sec <= set_end:
						var u1: float = _smooth01((clip_time_sec - dip_end) / maxf(set_end - dip_end, 0.01))
						var arc_z: float = -sin(u1 * PI) * 0.04 * m.h_scale
						local_ball = dip_local.lerp(set_local, u1) + Vector3(0.0, 0.0, arc_z)
					else:
						var u2: float = (clip_time_sec - set_end) / maxf(release_t - set_end, 0.01)
						var fast_up: float = 1.0 - pow(1.0 - clampf(u2, 0.0, 1.0), 1.85)
						local_ball = set_local.lerp(release_local, fast_up)

					ball_world = spine_world + rig_rot * local_ball

					var r_fade: float = 1.0 - _smoothstep(release_t * 0.80, release_t * 0.96, clip_time_sec)
					if r_fade > 0.01:
						snap_right = true
						target_r = ball_world + rig_rot * Vector3(0.025, -BALL_RADIUS_M * 0.88, 0.045)
						ik_blend_r = 0.86 * r_fade
						pole_r = Vector3(0.22, -0.68, -0.70).normalized()

					var l_fade: float = 1.0 - _smoothstep(release_t * 0.64, release_t * 0.82, clip_time_sec)
					if l_fade > 0.01:
						snap_left = true
						target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.96, -0.02, 0.02)
						ik_blend_l = 0.84 * l_fade
						pole_l = Vector3(-0.68, -0.50, 0.54).normalized()
			else:
				# Crisp high-arc ballistic shot launch (g = 9.81 m/s^2) from release fingertips with backspin
				var air_t: float = clip_time_sec - release_t
				var release_origin: Vector3 = spine_world + rig_rot * release_local
				if use_mocap_wrist_anchor:
					if _has_cached_release:
						release_origin = rig_xf * _cached_release_local
					else:
						var fallback_y: float = m.hip_y + 0.44 * m.h_scale + m.torso_h + m.head_h * 0.85 + m.upper_arm_len * 0.72
						release_origin = rig_xf * Vector3(0.10 * m.h_scale, fallback_y, -0.28 * m.h_scale)
				var launch_vel: Vector3 = rig_rot * Vector3(0.0, 4.15, -2.95)
				ball_world = release_origin + launch_vel * air_t + Vector3(0.0, -0.5 * GRAVITY_MPS2 * air_t * air_t, 0.0)
				ball_world.y = maxf(BALL_RADIUS_M, ball_world.y)
				_spin_angle = fmod(_spin_angle - 0.48, TAU)

		MODE_LAYUP:
			var wr_r: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_R)
			var hand_world: Vector3 = wr_r.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_R])
			var layup_rel: float = clampf(apex_time_sec, 0.35, dur * 0.78)
			if use_mocap_wrist_anchor and clip_time_sec > layup_rel:
				var air_l: float = clip_time_sec - layup_rel
				var rel_l: Vector3 = (
					rig_xf * _cached_release_local
					if _has_cached_release
					else hand_world + rig_rot * Vector3(0.0, BALL_RADIUS_M * 0.90, -0.06)
				)
				ball_world = rel_l + (rig_rot * Vector3(0.0, 2.4, -1.5)) * air_l + Vector3(0.0, -0.5 * GRAVITY_MPS2 * air_l * air_l, 0.0)
				ball_world.y = maxf(BALL_RADIUS_M, ball_world.y)
				_spin_angle = fmod(_spin_angle - 0.42, TAU)
			else:
				ball_world = hand_world + rig_rot * Vector3(0.0, BALL_RADIUS_M * 0.85, -0.06)
				if use_mocap_wrist_anchor and clip_time_sec >= layup_rel - 0.18:
					_cached_release_local = rig_xf.affine_inverse() * ball_world
					_has_cached_release = true
				snap_right = true
				target_r = ball_world + rig_rot * Vector3(0.0, -BALL_RADIUS_M * 0.90, 0.03)
				ik_blend_r = 0.50 if use_mocap_wrist_anchor else 0.78
				pole_r = Vector3(0.28, -0.66, -0.70).normalized()

		MODE_DUNK:
			var wr_r: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_R)
			var wr_l: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_L)
			var hand_r_w: Vector3 = wr_r.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_R])
			var hand_l_w: Vector3 = wr_l.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_L])
			var dunk_flush_t: float = clampf(apex_time_sec + 0.02, 0.40, dur * 0.72)
			if use_mocap_wrist_anchor and clip_time_sec > dunk_flush_t:
				# Ball slammed decisively through the rim under gravity -> hits hardwood & bounces cleanly away
				var air_d: float = clip_time_sec - dunk_flush_t
				var fallback_rim_w: Vector3 = rig_xf * Vector3(0.05 * m.h_scale, m.hip_y + 1.48 * m.h_scale, -0.34 * m.h_scale)
				var rel_d: Vector3 = (rig_xf * _cached_release_local) if _has_cached_release else fallback_rim_w
				var v_flush_y: float = -6.2
				var drop_h: float = maxf(0.10, rel_d.y - BALL_RADIUS_M)
				var disc: float = v_flush_y * v_flush_y + 2.0 * GRAVITY_MPS2 * drop_h
				var t_hit: float = maxf(0.05, (v_flush_y + sqrt(disc)) / GRAVITY_MPS2)
				var fwd_v: Vector3 = rig_rot * Vector3(0.08, 0.0, -0.82)
				if air_d <= t_hit:
					ball_world = rel_d + fwd_v * air_d + Vector3(0.0, v_flush_y * air_d - 0.5 * GRAVITY_MPS2 * air_d * air_d, 0.0)
				else:
					var b_t: float = air_d - t_hit
					var v_imp: float = absf(v_flush_y) + GRAVITY_MPS2 * t_hit
					var v_reb: float = minf(v_imp * 0.52, 4.4)
					var bounce_y: float = BALL_RADIUS_M + v_reb * b_t - 0.5 * GRAVITY_MPS2 * b_t * b_t
					ball_world = Vector3(rel_d.x, 0.0, rel_d.z) + fwd_v * air_d
					ball_world.y = maxf(BALL_RADIUS_M, bounce_y)
				ball_world.y = maxf(BALL_RADIUS_M, ball_world.y)
				_spin_angle = fmod(_spin_angle + 0.42, TAU)
			elif use_mocap_wrist_anchor:
				# Two-hand dunk grip centered between both mocap palms
				ball_world = hand_r_w.lerp(hand_l_w, 0.45) + rig_rot * Vector3(0.0, BALL_RADIUS_M * 0.55, -0.07)
				if clip_time_sec >= dunk_flush_t - 0.18:
					_cached_release_local = rig_xf.affine_inverse() * ball_world
					_has_cached_release = true
				snap_right = true
				snap_left = true
				target_r = ball_world + rig_rot * Vector3(BALL_RADIUS_M * 0.88, -0.04, 0.04)
				target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.88, -0.04, 0.04)
				ik_blend_r = 0.52
				ik_blend_l = 0.48
				pole_r = Vector3(0.50, -0.54, 0.68).normalized()
				pole_l = Vector3(-0.50, -0.54, 0.68).normalized()
			else:
				ball_world = hand_r_w + rig_rot * Vector3(0.02, BALL_RADIUS_M * 0.75, -0.09)
				snap_right = true
				target_r = ball_world + rig_rot * Vector3(0.0, -BALL_RADIUS_M * 0.80, 0.05)
				ik_blend_r = 0.82
				pole_r = Vector3(0.45, -0.58, 0.68).normalized()

		MODE_PASS:
			if use_mocap_wrist_anchor:
				var wr_lp: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_L)
				var wr_rp: Node3D = rig.get_joint_by_index(CharacterMeshBuilder.BONE_WRIST_R)
				var lp_w: Vector3 = wr_lp.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_L])
				var rp_w: Vector3 = wr_rp.global_position if rig.is_inside_tree() else (rig_xf * m.joint_rest_globals[CharacterMeshBuilder.BONE_WRIST_R])
				var mid_hands: Vector3 = (lp_w + rp_w) * 0.5 + rig_rot * Vector3(0.0, 0.02, -0.07)
				if t_norm <= 0.42:
					ball_world = mid_hands
					if t_norm >= 0.26:
						_cached_release_local = rig_xf.affine_inverse() * ball_world
						_has_cached_release = true
					var p_ik: float = 0.62 * (1.0 - _smoothstep(0.32, 0.42, t_norm))
					snap_left = true
					snap_right = true
					target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.94, 0.0, 0.03)
					target_r = ball_world + rig_rot * Vector3(BALL_RADIUS_M * 0.94, 0.0, 0.03)
					ik_blend_l = p_ik
					ik_blend_r = p_ik
					pole_l = Vector3(-0.74, -0.34, 0.58).normalized()
					pole_r = Vector3(0.74, -0.34, 0.58).normalized()
				else:
					# Crisp chest-pass release flying forward along -Z with gentle gravity drop
					var flight_t: float = (t_norm - 0.42) * dur
					var pass_origin: Vector3 = rig_xf * _cached_release_local if _has_cached_release else mid_hands
					ball_world = pass_origin + (rig_rot * Vector3(0.0, 0.45, -4.6)) * flight_t + Vector3(0.0, -0.5 * GRAVITY_MPS2 * flight_t * flight_t, 0.0)
					ball_world.y = maxf(BALL_RADIUS_M, ball_world.y)
					_spin_angle = fmod(_spin_angle - 0.44, TAU)
			else:
				var push_u: float = AnimKeyframeData.evaluate_ease(AnimKeyframeData.EaseProfile.SNAP_OUT, clampf(t_norm / 0.40, 0.0, 1.0)) if t_norm < 0.40 else (1.0 - clampf((t_norm - 0.55) / 0.45, 0.0, 1.0))
				var local_p: Vector3 = Vector3(0.0, m.torso_h * 0.56, lerpf(-0.30, -0.76, push_u) * m.h_scale)
				ball_world = spine_world + rig_rot * local_p
				var pass_blend: float = 0.86 * (1.0 - _smoothstep(0.34, 0.46, t_norm) * 0.45)
				snap_left = true
				snap_right = true
				target_l = ball_world + rig_rot * Vector3(-BALL_RADIUS_M * 0.95, 0.0, 0.04)
				target_r = ball_world + rig_rot * Vector3(BALL_RADIUS_M * 0.95, 0.0, 0.04)
				ik_blend_l = pass_blend
				ik_blend_r = pass_blend
				pole_l = Vector3(-0.74, -0.34, 0.58).normalized()
				pole_r = Vector3(0.74, -0.34, 0.58).normalized()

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
		_ball_mesh_instance.rotation = Vector3(_spin_angle, _spin_yaw, 0.0)
	if _shadow_instance != null:
		var floor_drop: float = maxf(0.0, ball_world.y - BALL_RADIUS_M)
		var sh_s: float = clampf(1.0 - floor_drop * 0.25, 0.35, 1.0)
		_shadow_instance.position = Vector3(0.0, 0.009 - ball_world.y, 0.0)
		_shadow_instance.scale = Vector3(sh_s, 1.0, sh_s)
		if _shadow_mat != null:
			_shadow_mat.set_shader_parameter("opacity", clampf(1.0 - floor_drop * 0.45, 0.18, 1.0))


static func evaluate_newtonian_bounce_y(
	raw_phase: float,
	cycle_dur_sec: float = DEFAULT_DRIBBLE_CYCLE_SEC,
	low_y: float = BALL_RADIUS_M,
	high_y: float = 0.94,
	restitution: float = BALL_RESTITUTION
) -> float:
	## Newtonian basketball bounce vertical height (meters) driven by earth gravity (g = 9.81 m/s^2)
	## and exact floor restitution (v_up = -e * v_impact) at floor impact phase p = 0.50:
	## - p in [0.00, 0.24): palm-cradled pocket float arc peaking at p = 0.14
	## - p in [0.24, 0.50): accelerated wrist push + gravity arriving at hardwood with v_impact = -v_up / e
	## - p in [0.50, 0.76): pure ballistic gravity rebound y(tau) = low_y + v_up * tau - 0.5 * g * tau^2
	## - p in [0.76, 1.00): palm catch deceleration curving back into hip pocket
	var p: float = fposmod(raw_phase, 1.0)
	var span_h: float = maxf(0.10, high_y - low_y)
	var dur: float = clampf(cycle_dur_sec, 0.25, 1.50)
	var e: float = clampf(restitution, 0.55, 0.95)
	var t_down: float = 0.26 * dur
	var t_up: float = 0.26 * dur

	# Exact rebound launch velocity under g=9.81 m/s^2 to reach 97.5% pocket height at p = 0.76
	var h_catch: float = 0.975 * span_h
	var v_up: float = (h_catch + 0.5 * GRAVITY_MPS2 * t_up * t_up) / t_up
	var v_impact_mag: float = v_up / e # Exact Newtonian restitution: v_up = -e * v_impact

	if p < 0.24:
		var u_hang: float = p / 0.24
		var s: float = sin(u_hang * PI * 0.86)
		return low_y + (0.87 + 0.13 * s) * span_h
	if p < 0.50:
		# Downward hand push + gravity reaching exact v_impact at floor contact p = 0.50
		var tau: float = (p - 0.24) * dur
		var rem: float = maxf(0.0, t_down - tau)
		var h0: float = (0.87 + 0.13 * sin(PI * 0.86)) * span_h
		var a_down: float = 2.0 * (v_impact_mag * t_down - h0) / (t_down * t_down)
		var y_rel: float = v_impact_mag * rem - 0.5 * a_down * rem * rem
		return maxf(low_y, low_y + y_rel)
	if p < 0.76:
		# Pure Newtonian free-flight rebound: y(tau) = low_y + v_up * tau - 0.5 * g * tau^2
		var tau_up: float = (p - 0.50) * dur
		var y_up: float = low_y + v_up * tau_up - 0.5 * GRAVITY_MPS2 * tau_up * tau_up
		return maxf(low_y, y_up)
	var u_ride: float = (p - 0.76) / 0.24
	var s_ride: float = _smooth01(u_ride)
	return low_y + lerpf(0.975, 0.87, s_ride) * span_h


static func evaluate_pocket_dribble_height(
	raw_phase: float,
	cycle_dur_sec: float = DEFAULT_DRIBBLE_CYCLE_SEC
) -> float:
	## Normalized [0..1] Newtonian pocket-dribble curve synced to floor impact at p = 0.50.
	var low_y: float = BALL_RADIUS_M
	var high_y: float = low_y + 0.80
	var y_m: float = evaluate_newtonian_bounce_y(raw_phase, cycle_dur_sec, low_y, high_y, BALL_RESTITUTION)
	return clampf((y_m - low_y) / (high_y - low_y), 0.0, 1.0)


static func _compute_curved_dribble_ball_pos(
	hips_world: Vector3,
	rig_rot: Basis,
	m: CharacterMeshBuilder.RigMetrics,
	side_s: float,
	phase: float,
	intensity: float = 1.0,
	cycle_dur_sec: float = DEFAULT_DRIBBLE_CYCLE_SEC
) -> Vector3:
	## True 3D curved dribble pocket trajectory combining Newtonian gravity bounce Y
	## with an open crescent loop in XY/YZ planes synced to the mocap push-down cycle.
	var p: float = fposmod(phase, 1.0)
	var low_y: float = BALL_RADIUS_M
	var high_y: float = m.hip_y * (0.94 if intensity >= 1.0 else 0.91)
	var ball_y: float = evaluate_newtonian_bounce_y(p, cycle_dur_sec, low_y, high_y, BALL_RESTITUTION)

	# Forward-back crescent sweep: pocket back (-0.25) -> forward push impact (-0.45) -> curved return
	var push_fwd: float = 0.5 - 0.5 * cos(p * TAU)
	var arc_skew: float = sin(p * TAU)
	var pocket_x: float = m.shoulder_x + (0.145 + 0.085 * arc_skew * intensity - 0.045 * push_fwd * intensity) * m.h_scale
	var pocket_z: float = (-0.255 - 0.195 * push_fwd * intensity - 0.045 * arc_skew * intensity) * m.h_scale
	var xz_offset: Vector3 = rig_rot * Vector3(side_s * pocket_x, 0.0, pocket_z)
	return Vector3(hips_world.x + xz_offset.x, ball_y, hips_world.z + xz_offset.z)


static func _compute_curved_dribble_hand_pos(
	ball_world: Vector3,
	hips_world: Vector3,
	rig_rot: Basis,
	m: CharacterMeshBuilder.RigMetrics,
	side_s: float,
	phase: float,
	cycle_dur_sec: float = DEFAULT_DRIBBLE_CYCLE_SEC
) -> Vector3:
	## Hand rides outside-top of ball through pocket cushion, then drives deeply along a curved
	## follow-through arc down to ~0.62*hip_y synced with the Newtonian bounce push.
	var p: float = fposmod(phase, 1.0)
	var h_norm: float = evaluate_pocket_dribble_height(p, cycle_dur_sec)
	var follow_depth_y: float = lerpf(m.hip_y * 0.62, m.hip_y * 0.99, clampf(h_norm * 1.12, 0.0, 1.0))
	var hand_y: float = maxf(ball_world.y + BALL_RADIUS_M * 0.92, follow_depth_y)
	var palm_side: float = side_s * lerpf(0.015, 0.068, h_norm)
	var palm_z: float = lerpf(-0.025, 0.032, h_norm)
	return Vector3(ball_world.x, hand_y, ball_world.z) + rig_rot * Vector3(palm_side, 0.0, palm_z)


static func _evaluate_dribble_ik_envelope(phase: float) -> float:
	## Smoothly couples hand onto ball during pocket ride & push initiation (0.90),
	## then eases smoothly down to 0.42 right at floor bounce so elbow extension + wrist snap read cleanly!
	var p: float = fposmod(phase, 1.0)
	var dist_impact: float = absf(p - 0.50)
	var impact_release: float = 1.0 - _smoothstep(0.03, 0.14, dist_impact)
	return lerpf(0.90, 0.42, impact_release)


static func _evaluate_curved_cross_transfer(
	hips_world: Vector3,
	rig_rot: Basis,
	m: CharacterMeshBuilder.RigMetrics,
	src_side: float,
	dst_side: float,
	phase: float,
	width_scale: float = 1.0
) -> Dictionary:
	## Continuous curved cross-body bounce from src_side (-1/+1) to dst_side (+1/-1) with
	## overlapping smooth hand-off IK blends (ZERO 1-frame hand teleports!).
	var p: float = clampf(phase, 0.0, 1.0)
	var h_norm: float = evaluate_pocket_dribble_height(p)
	var ball_y: float = lerpf(BALL_RADIUS_M, m.hip_y * 0.89, h_norm)

	# Hesitate wide in src pocket (0.00..0.24), whip rapidly across midline (0.24..0.72), settle wide in dst pocket
	var sweep_u: float = _smoothstep(0.16, 0.78, p)
	var side_pos: float = lerpf(src_side, dst_side, sweep_u)
	var max_w: float = (m.shoulder_x + 0.19 * m.h_scale) * width_scale
	var lat_x: float = side_pos * max_w
	# Deep forward-arcing V in front of knees so ball sweeps forward as it crosses center!
	var center_cross: float = 1.0 - absf(side_pos)
	var fwd_z: float = (-0.28 - 0.22 * center_cross) * m.h_scale
	var off: Vector3 = rig_rot * Vector3(lat_x, 0.0, fwd_z)
	var ball_world: Vector3 = Vector3(hips_world.x + off.x, ball_y, hips_world.z + off.z)

	# Source hand stays coupled through push & follows through cleanly to midline, then fades smoothly out (0.34..0.54)
	var src_blend: float = 0.88 * (1.0 - _smoothstep(0.32, 0.54, p))
	var src_hand_y: float = maxf(ball_y + BALL_RADIUS_M * 0.90, lerpf(m.hip_y * 0.60, m.hip_y * 0.95, h_norm))
	var src_hand: Vector3 = Vector3(ball_world.x, src_hand_y, ball_world.z) + rig_rot * Vector3(src_side * 0.045, 0.0, 0.02)

	# Destination hand fades smoothly in (0.48..0.68) as ball rebounds up into catching pocket
	var dst_blend: float = 0.88 * _smoothstep(0.48, 0.68, p)
	var dst_hand_y: float = maxf(ball_y + BALL_RADIUS_M * 0.90, lerpf(m.hip_y * 0.62, m.hip_y * 0.95, h_norm))
	var dst_hand: Vector3 = Vector3(ball_world.x, dst_hand_y, ball_world.z) + rig_rot * Vector3(dst_side * 0.045, 0.0, 0.02)

	return {
		"ball": ball_world,
		"src_hand": src_hand,
		"src_blend": src_blend,
		"dst_hand": dst_hand,
		"dst_blend": dst_blend,
	}


static func solve_arm_ik_lite(
	rig: PlayerRig,
	is_left: bool,
	world_target: Vector3,
	blend: float = 1.0,
	pole_override: Vector3 = Vector3.ZERO
) -> void:
	## Analytic 2-bone IK solver adjusting shoulder & elbow Node3D joints with strict
	## anatomical +X hinge orientation (hinge_x = bend_out.cross(dir)), guaranteeing
	## ZERO 180-degree forearm twist and preserving procedural wrist flexion direction.
	if rig == null or not rig.is_inside_tree():
		return
	var w: float = clampf(blend, 0.0, 1.0)
	if w <= 0.001:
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

	# Convert target into spine local space for precision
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

	# Project outward-athletic elbow pole strictly perpendicular to dir -> anatomical bend_out
	var pole_hint: Vector3 = pole_override.normalized() if pole_override.length_squared() > 0.01 else Vector3(-0.62 if is_left else 0.62, -0.10, 0.78).normalized()
	var bend_out: Vector3 = pole_hint - dir * pole_hint.dot(dir)
	if bend_out.length_squared() < 1e-5:
		var fb: Vector3 = Vector3.BACK if absf(dir.z) < 0.85 else Vector3.DOWN
		bend_out = fb - dir * fb.dot(dir)
	bend_out = bend_out.normalized()

	# CRITICAL: bend_out x dir yields anatomical +X hinge axis (zero 180-deg forearm inversion!)
	var hinge_x: Vector3 = bend_out.cross(dir).normalized()

	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var upper_dir: Vector3 = (dir * cos_a + bend_out * sin_a).normalized()
	var elbow_local: Vector3 = sh_local + upper_dir * l1
	var clamped_tgt: Vector3 = sh_local + dir * dist
	var lower_dir: Vector3 = (clamped_tgt - elbow_local).normalized()

	# Shortest-arc slerp on shoulder & elbow preserving clean anatomical +X hinge alignment
	var sh_basis_target: Basis = _basis_from_neg_y(upper_dir, hinge_x)
	var sh_q_target: Quaternion = sh_basis_target.get_rotation_quaternion().normalized()
	if sh.quaternion.dot(sh_q_target) < 0.0:
		sh_q_target = -sh_q_target
	sh.quaternion = sh.quaternion.slerp(sh_q_target, w).normalized()

	var lower_in_sh: Vector3 = (sh.quaternion.inverse() * lower_dir).normalized()
	var hinge_in_sh: Vector3 = (sh.quaternion.inverse() * hinge_x).normalized()
	var el_basis_target: Basis = _basis_from_neg_y(lower_in_sh, hinge_in_sh)
	var el_q_target: Quaternion = el_basis_target.get_rotation_quaternion().normalized()
	if el.quaternion.dot(el_q_target) < 0.0:
		el_q_target = -el_q_target
	el.quaternion = el.quaternion.slerp(el_q_target, w).normalized()


static func _basis_from_neg_y(neg_y_dir: Vector3, x_hint: Vector3) -> Basis:
	var y_axis: Vector3 = (-neg_y_dir).normalized()
	var x_axis: Vector3 = x_hint - y_axis * x_hint.dot(y_axis)
	if x_axis.length_squared() < 1e-5:
		var fallback: Vector3 = Vector3.RIGHT if absf(y_axis.x) < 0.85 else Vector3.FORWARD
		x_axis = fallback - y_axis * fallback.dot(y_axis)
	x_axis = x_axis.normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	x_axis = y_axis.cross(z_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


static func _smooth01(u: float) -> float:
	var c: float = clampf(u, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	var shadow_shader: Shader = ResourceLoader.load("res://shaders/contact_shadow.gdshader") as Shader
	assert(toon_shader != null and shadow_shader != null, "BallRig failed to load shaders")

	_ball_mat = ShaderMaterial.new()
	_ball_mat.shader = toon_shader
	_ball_mat.set_shader_parameter("derive_flat_normals", 0.0)
	_ball_mat.set_shader_parameter("cel_softness", 0.08)
	_ball_mat.set_shader_parameter("rim_strength", 0.22)
	_ball_mat.set_shader_parameter("rim_color", Color(1.0, 0.90, 0.72, 1.0))
	_ball_mat.set_shader_parameter("rim_power", 2.6)
	_ball_mat.set_shader_parameter("diffuse_gain", 0.44)
	_ball_mat.set_shader_parameter("max_diffuse_factor", 0.92)
	_ball_mat.set_shader_parameter("ambient_lift", 0.16)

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

	var rings: int = 10
	var segs: int = 16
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

	# Sleek fine equatorial & meridian seam channels for native HD readability
	var band_r: float = r_m * 1.008
	var band_w: float = 0.0048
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
