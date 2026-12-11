class_name PlayerRig
extends Node3D
## Authoritative 17-joint Node3D basketball character rig with draw-call-safe internal
## rigid-weighted Skeleton3D skinning (<= 4 draw calls per player: body toon + 2px outline
## next_pass + 5x7 jersey glyph strip + grounded contact shadow disc).

const JOINT_COUNT: int = BodyTypeData.JOINT_COUNT
const MAX_DRAW_CALLS_PER_PLAYER: int = 4

var _skeleton: Skeleton3D = null
var _body_mesh_instance: MeshInstance3D = null
var _spine_attachment: BoneAttachment3D = null
var _glyph_mesh_instance: MeshInstance3D = null
var _contact_shadow_instance: MeshInstance3D = null
var _joints_root: Node3D = null

# Flat 17-element arrays for zero-allocation per-frame joint -> Skeleton3D sync
var _joint_nodes: Array[Node3D] = []
var _joint_by_name: Dictionary[StringName, Node3D] = {}
var _joint_rest_positions: PackedVector3Array = PackedVector3Array()

var _body_mat: ShaderMaterial = null
var _outline_mat: ShaderMaterial = null
var _glyph_mat: ShaderMaterial = null
var _shadow_mat: ShaderMaterial = null

var _player_data: PlayerData = null
var _team_data: TeamData = null
var _metrics: CharacterMeshBuilder.RigMetrics = null
var _body_triangle_count: int = 0
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()


func apply_player_data(player: PlayerData, team: TeamData = null) -> void:
	_ensure_initialized()
	assert(player != null, "PlayerRig.apply_player_data requires a non-null PlayerData")
	_player_data = player
	_team_data = team
	_metrics = CharacterMeshBuilder.compute_metrics(player)

	# 1) Apply rest local transforms to all 17 authoritative Node3D joints
	_joint_rest_positions.resize(JOINT_COUNT)
	for i: int in range(JOINT_COUNT):
		var local_pos: Vector3 = _metrics.joint_rest_locals[i]
		_joint_rest_positions[i] = local_pos
		var joint: Node3D = _joint_nodes[i]
		joint.position = local_pos
		joint.rotation = Vector3.ZERO
		joint.scale = Vector3.ONE

	# 2) Rebuild internal 17-bone Skeleton3D rest poses & Skin inverse bind poses (zero imported skeletons!)
	_rebuild_skeleton_and_skin(_metrics)

	# 3) Build single rigid-weighted procedural character body mesh
	var builder: CharacterMeshBuilder = CharacterMeshBuilder.new()
	var body_mesh: ArrayMesh = builder.build_body_mesh(player, team, _metrics)
	_body_triangle_count = builder.get_triangle_count()
	_body_mesh_instance.mesh = body_mesh
	_body_mesh_instance.skin = _build_skin(_metrics)

	# 4) Build single greedy-merged 5x7 jersey glyph strip (front # + back # + back NAME) parented to chest
	_glyph_mesh_instance.mesh = CharacterMeshBuilder.build_jersey_glyph_mesh(player, team, _metrics)

	# 5) Size grounded contact shadow proportionally to build
	var shadow_scale: float = _metrics.h_scale * lerpf(1.0, _metrics.girth, 0.45)
	_contact_shadow_instance.scale = Vector3(shadow_scale, 1.0, shadow_scale)

	sync_skeleton_from_joints()


func sync_skeleton_from_joints() -> void:
	if not _initialized or _skeleton == null:
		return
	assert(_joint_nodes.size() == JOINT_COUNT, "PlayerRig must maintain exactly %d joints" % JOINT_COUNT)
	if _skeleton.get_bone_count() != JOINT_COUNT:
		return

	for i: int in range(JOINT_COUNT):
		var joint: Node3D = _joint_nodes[i]
		# Strictly lock all 17 bone scales to Vector3.ONE so parent squash/stretch never shears child limbs
		joint.scale = Vector3.ONE
		_skeleton.set_bone_pose_position(i, joint.position)
		_skeleton.set_bone_pose_rotation(i, joint.quaternion)
		_skeleton.set_bone_pose_scale(i, Vector3.ONE)

	_skeleton.force_update_all_bone_transforms()
	if _spine_attachment != null:
		_spine_attachment.on_skeleton_update()

	# Keep grounded contact shadow right beneath hips XZ on court surface Y = 0.008
	if _contact_shadow_instance != null and _metrics != null:
		var hips: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_HIPS]
		var jump_height: float = maxf(0.0, hips.position.y - _metrics.hip_y)
		var air_shrink: float = clampf(1.0 - jump_height * 0.42, 0.48, 1.0)
		var base_s: float = _metrics.h_scale * lerpf(1.0, _metrics.girth, 0.45) * air_shrink
		_contact_shadow_instance.position = Vector3(hips.position.x, 0.008, hips.position.z)
		_contact_shadow_instance.scale = Vector3(base_s, 1.0, base_s)
		if _shadow_mat != null:
			_shadow_mat.set_shader_parameter("opacity", clampf(1.0 - jump_height * 0.72, 0.25, 1.0))


func reset_joints_to_rest() -> void:
	if not _initialized:
		return
	for i: int in range(JOINT_COUNT):
		var joint: Node3D = _joint_nodes[i]
		joint.position = _joint_rest_positions[i]
		joint.rotation = Vector3.ZERO
		joint.scale = Vector3.ONE
	sync_skeleton_from_joints()


func get_joint(joint_name: StringName) -> Node3D:
	_ensure_initialized()
	if _joint_by_name.has(joint_name):
		return _joint_by_name[joint_name]
	return null


func get_joint_by_index(idx: int) -> Node3D:
	_ensure_initialized()
	assert(idx >= 0 and idx < JOINT_COUNT, "Joint index out of bounds: %d" % idx)
	return _joint_nodes[idx]


func get_joint_rest_position(idx: int) -> Vector3:
	assert(idx >= 0 and idx < JOINT_COUNT, "Joint index out of bounds: %d" % idx)
	return _joint_rest_positions[idx]


func get_metrics() -> CharacterMeshBuilder.RigMetrics:
	return _metrics


func get_player_data() -> PlayerData:
	return _player_data


func get_team_data() -> TeamData:
	return _team_data


func get_body_triangle_count() -> int:
	return _body_triangle_count


func get_skeleton() -> Skeleton3D:
	_ensure_initialized()
	return _skeleton


func get_spine_attachment() -> BoneAttachment3D:
	_ensure_initialized()
	return _spine_attachment


func get_chest_attachment() -> BoneAttachment3D:
	_ensure_initialized()
	return _spine_attachment


func get_glyph_mesh_instance() -> MeshInstance3D:
	_ensure_initialized()
	return _glyph_mesh_instance


func get_bone_world_transform(bone_idx: int) -> Transform3D:
	_ensure_initialized()
	assert(bone_idx >= 0 and bone_idx < JOINT_COUNT, "Bone index out of bounds: %d" % bone_idx)
	var base_xf: Transform3D = _skeleton.global_transform if is_inside_tree() else _skeleton.transform
	return base_xf * _skeleton.get_bone_global_pose(bone_idx)


func solve_leg_ik_2bone(
	is_left: bool,
	target_ankle_rig_local: Vector3,
	blend: float = 1.0,
	level_foot_weight: float = 0.0
) -> void:
	## Analytic 2-bone leg IK in rig-local space (hip -> knee -> ankle) guaranteeing
	## anatomical forward knee bend (-X hinge, ZERO backward knee inversion) and strict
	## segment-length preservation (Vector3.ONE scale).
	_ensure_initialized()
	var w: float = clampf(blend, 0.0, 1.0)
	if w <= 0.001 or _metrics == null:
		return

	var b_hips: int = CharacterMeshBuilder.BONE_HIPS
	var b_hip: int = CharacterMeshBuilder.BONE_HIP_L if is_left else CharacterMeshBuilder.BONE_HIP_R
	var b_knee: int = CharacterMeshBuilder.BONE_KNEE_L if is_left else CharacterMeshBuilder.BONE_KNEE_R
	var b_ankle: int = CharacterMeshBuilder.BONE_ANKLE_L if is_left else CharacterMeshBuilder.BONE_ANKLE_R

	var hips_n: Node3D = _joint_nodes[b_hips]
	var hip_n: Node3D = _joint_nodes[b_hip]
	var knee_n: Node3D = _joint_nodes[b_knee]
	var ankle_n: Node3D = _joint_nodes[b_ankle]

	var l1: float = knee_n.position.length()
	var l2: float = ankle_n.position.length()
	if l1 <= 0.01 or l2 <= 0.01:
		return

	# Convert target ankle from rig-local space into hips-local space
	var xf_hips: Transform3D = Transform3D(Basis(hips_n.quaternion), hips_n.position)
	var inv_hips: Transform3D = xf_hips.affine_inverse()
	var hip_local: Vector3 = hip_n.position
	var tgt_local: Vector3 = inv_hips * target_ankle_rig_local
	var to_tgt: Vector3 = tgt_local - hip_local
	var raw_dist: float = to_tgt.length()
	if raw_dist < 0.001:
		return

	# Keep knee slightly bent (never hyperextended/snapped straight)
	var min_reach: float = absf(l1 - l2) + 0.04
	var max_reach: float = (l1 + l2) * 0.992
	var dist: float = clampf(raw_dist, min_reach, max_reach)
	var dir: Vector3 = to_tgt / raw_dist

	# Forward knee pole (-Z in hips space, gently following current knee heading so stance angle stays natural)
	var cur_knee_local: Vector3 = hip_local + hip_n.quaternion * knee_n.position
	var cur_ankle_local: Vector3 = cur_knee_local + (hip_n.quaternion * knee_n.quaternion) * ankle_n.position
	var mid_leg: Vector3 = (hip_local + cur_ankle_local) * 0.5
	var cur_pole: Vector3 = cur_knee_local - mid_leg
	var fwd_bias: Vector3 = Vector3(-0.14 if is_left else 0.14, 0.0, -1.0).normalized()
	var pole_hint: Vector3 = (fwd_bias * 0.72 + cur_pole.normalized() * 0.28) if cur_pole.length_squared() > 1e-4 else fwd_bias
	if pole_hint.z > -0.15:
		pole_hint = fwd_bias
	pole_hint = pole_hint.normalized()

	var bend_out: Vector3 = pole_hint - dir * pole_hint.dot(dir)
	if bend_out.length_squared() < 1e-5:
		bend_out = Vector3.FORWARD - dir * Vector3.FORWARD.dot(dir)
	bend_out = bend_out.normalized()

	# CRITICAL: dir x bend_out yields anatomical +X hinge axis for forward-bending knee (-X rotation)!
	var hinge_x: Vector3 = dir.cross(bend_out).normalized()

	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var upper_dir: Vector3 = (dir * cos_a + bend_out * sin_a).normalized()
	var knee_solved: Vector3 = hip_local + upper_dir * l1
	var clamped_tgt: Vector3 = hip_local + dir * dist
	var lower_dir: Vector3 = (clamped_tgt - knee_solved).normalized()

	var hip_basis: Basis = _basis_from_neg_y(upper_dir, hinge_x)
	var hip_q_tgt: Quaternion = hip_basis.get_rotation_quaternion().normalized()
	if hip_n.quaternion.dot(hip_q_tgt) < 0.0:
		hip_q_tgt = -hip_q_tgt
	hip_n.quaternion = hip_n.quaternion.slerp(hip_q_tgt, w).normalized()

	var lower_in_hip: Vector3 = (hip_n.quaternion.inverse() * lower_dir).normalized()
	var hinge_in_hip: Vector3 = (hip_n.quaternion.inverse() * hinge_x).normalized()
	var knee_basis: Basis = _basis_from_neg_y(lower_in_hip, hinge_in_hip)
	var knee_q_tgt: Quaternion = knee_basis.get_rotation_quaternion().normalized()
	if knee_n.quaternion.dot(knee_q_tgt) < 0.0:
		knee_q_tgt = -knee_q_tgt
	knee_n.quaternion = knee_n.quaternion.slerp(knee_q_tgt, w).normalized()

	# Optional ankle outsole leveling against Y=0 floor while preserving toe yaw
	var lvl_w: float = clampf(level_foot_weight * w, 0.0, 1.0)
	if lvl_w > 0.005:
		var shin_global_q: Quaternion = (hips_n.quaternion * hip_n.quaternion * knee_n.quaternion).normalized()
		var ankle_global_b: Basis = Basis(shin_global_q * ankle_n.quaternion)
		var toe_fwd: Vector3 = -ankle_global_b.z
		var flat_fwd: Vector3 = Vector3(toe_fwd.x, 0.0, toe_fwd.z)
		if flat_fwd.length_squared() > 1e-4:
			flat_fwd = flat_fwd.normalized()
			var flat_right: Vector3 = flat_fwd.cross(Vector3.UP).normalized()
			var flat_basis: Basis = Basis(flat_right, Vector3.UP, -flat_fwd).orthonormalized()
			var target_ankle_local_q: Quaternion = (shin_global_q.inverse() * flat_basis.get_rotation_quaternion()).normalized()
			if ankle_n.quaternion.dot(target_ankle_local_q) < 0.0:
				target_ankle_local_q = -target_ankle_local_q
			ankle_n.quaternion = ankle_n.quaternion.slerp(target_ankle_local_q, lvl_w).normalized()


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


func get_estimated_draw_calls() -> int:
	# Body toon (1) + Body outline next_pass (1) + Jersey 5x7 glyphs (1) + Contact shadow (1) = 4
	var calls: int = 0
	if _body_mesh_instance != null and _body_mesh_instance.mesh != null and _body_mesh_instance.mesh.get_surface_count() > 0:
		calls += 2
	if _glyph_mesh_instance != null and _glyph_mesh_instance.mesh != null and _glyph_mesh_instance.mesh.get_surface_count() > 0:
		calls += 1
	if _contact_shadow_instance != null and _contact_shadow_instance.visible:
		calls += 1
	return calls


func measure_t_pose_wingspan_m() -> float:
	# Computes exact wrist-to-wrist reach in meters when both arms extend horizontally outward!
	_ensure_initialized()
	var sh_l: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_SHOULDER_L]
	var sh_r: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_SHOULDER_R]
	var el_l: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_ELBOW_L]
	var el_r: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_ELBOW_R]
	var wr_l: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_WRIST_L]
	var wr_r: Node3D = _joint_nodes[CharacterMeshBuilder.BONE_WRIST_R]

	var saved_rot_l: Vector3 = sh_l.rotation
	var saved_rot_r: Vector3 = sh_r.rotation
	var saved_el_l: Vector3 = el_l.rotation
	var saved_el_r: Vector3 = el_r.rotation

	# Left arm (-Y) rotated -90 deg Z points along -X; right arm rotated +90 deg Z points along +X
	sh_l.rotation = Vector3(0.0, 0.0, -PI * 0.5)
	sh_r.rotation = Vector3(0.0, 0.0, PI * 0.5)
	el_l.rotation = Vector3.ZERO
	el_r.rotation = Vector3.ZERO

	var reach_m: float = 0.0
	if is_inside_tree():
		reach_m = wr_l.global_position.distance_to(wr_r.global_position)
	else:
		# Pure local hierarchy evaluation when measuring before tree insertion
		var pos_l: Vector3 = _compute_local_to_rig(wr_l)
		var pos_r: Vector3 = _compute_local_to_rig(wr_r)
		reach_m = pos_l.distance_to(pos_r)

	sh_l.rotation = saved_rot_l
	sh_r.rotation = saved_rot_r
	el_l.rotation = saved_el_l
	el_r.rotation = saved_el_r
	return reach_m


func _compute_local_to_rig(node: Node3D) -> Vector3:
	var xf: Transform3D = node.transform
	var cur: Node = node.get_parent()
	var hops: int = 0
	while cur != null and cur != self and hops < 20:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
		hops += 1
	return xf.origin


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	var outline_shader: Shader = ResourceLoader.load("res://shaders/outline_hull.gdshader") as Shader
	var shadow_shader: Shader = ResourceLoader.load("res://shaders/contact_shadow.gdshader") as Shader
	assert(toon_shader != null, "PlayerRig failed to load toon_flat.gdshader")
	assert(outline_shader != null, "PlayerRig failed to load outline_hull.gdshader")
	assert(shadow_shader != null, "PlayerRig failed to load contact_shadow.gdshader")

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = outline_shader
	_outline_mat.set_shader_parameter("outline_color", Color(0.045, 0.045, 0.06, 1.0))
	_outline_mat.set_shader_parameter("outline_width_px", 2.0)
	_outline_mat.set_shader_parameter("viewport_resolution", Vector2(960.0, 540.0))
	_outline_mat.set_shader_parameter("max_world_extrusion", 0.018)
	_outline_mat.set_shader_parameter("use_vertex_normal", 1.0)

	_body_mat = ShaderMaterial.new()
	_body_mat.shader = toon_shader
	_body_mat.set_shader_parameter("derive_flat_normals", 1.0)
	_body_mat.set_shader_parameter("diffuse_gain", 0.46)
	_body_mat.set_shader_parameter("max_diffuse_factor", 0.90)
	_body_mat.set_shader_parameter("ambient_lift", 0.17)
	_body_mat.next_pass = _outline_mat

	_glyph_mat = ShaderMaterial.new()
	_glyph_mat.shader = toon_shader
	_glyph_mat.set_shader_parameter("diffuse_gain", 0.44)
	_glyph_mat.set_shader_parameter("max_diffuse_factor", 0.92)
	_glyph_mat.set_shader_parameter("ambient_lift", 0.22)

	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = shadow_shader
	_shadow_mat.set_shader_parameter("opacity", 1.0)

	# 1) Internal code-built Skeleton3D + single rigid-weighted BodyMesh
	_skeleton = Skeleton3D.new()
	_skeleton.name = "ProceduralSkeleton"
	add_child(_skeleton)

	_body_mesh_instance = MeshInstance3D.new()
	_body_mesh_instance.name = "CharacterBodyMesh"
	_body_mesh_instance.material_override = _body_mat
	_body_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body_mesh_instance.extra_cull_margin = 1.25
	_skeleton.add_child(_body_mesh_instance)
	_body_mesh_instance.skeleton = NodePath("..")

	# 1b) Single BoneAttachment3D locked directly to Skeleton3D 'chest' bone for jersey glyphs
	_spine_attachment = BoneAttachment3D.new()
	_spine_attachment.name = "ChestGlyphAttachment"
	_skeleton.add_child(_spine_attachment)

	_glyph_mesh_instance = MeshInstance3D.new()
	_glyph_mesh_instance.name = "JerseyGlyphsMesh"
	_glyph_mesh_instance.material_override = _glyph_mat
	_glyph_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spine_attachment.add_child(_glyph_mesh_instance)

	# 2) Grounded subtle contact shadow disc under feet
	_contact_shadow_instance = MeshInstance3D.new()
	_contact_shadow_instance.name = "ContactShadow"
	_contact_shadow_instance.mesh = CharacterMeshBuilder.build_contact_shadow_mesh()
	_contact_shadow_instance.material_override = _shadow_mat
	_contact_shadow_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow_instance.position = Vector3(0.0, 0.008, 0.0)
	add_child(_contact_shadow_instance)

	# 3) Authoritative 17-joint named Node3D hierarchy matching BodyTypeData.JOINT_NAMES
	_joints_root = Node3D.new()
	_joints_root.name = "JointsRoot"
	add_child(_joints_root)

	_joint_nodes.resize(JOINT_COUNT)
	_joint_rest_positions.resize(JOINT_COUNT)
	var parents: PackedInt32Array = CharacterMeshBuilder.get_bone_parents()

	for i: int in range(JOINT_COUNT):
		var j_name: String = BodyTypeData.JOINT_NAMES[i]
		var j_node: Node3D = Node3D.new()
		j_node.name = j_name
		var p_idx: int = parents[i]
		if p_idx < 0:
			_joints_root.add_child(j_node)
		else:
			_joint_nodes[p_idx].add_child(j_node)
		_joint_nodes[i] = j_node
		_joint_by_name[StringName(j_name)] = j_node
		_joint_rest_positions[i] = Vector3.ZERO


func _rebuild_skeleton_and_skin(m: CharacterMeshBuilder.RigMetrics) -> void:
	_skeleton.clear_bones()
	var parents: PackedInt32Array = CharacterMeshBuilder.get_bone_parents()
	for i: int in range(JOINT_COUNT):
		_skeleton.add_bone(BodyTypeData.JOINT_NAMES[i])
		if parents[i] >= 0:
			_skeleton.set_bone_parent(i, parents[i])
		_skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, m.joint_rest_locals[i]))
	_skeleton.reset_bone_poses()
	_skeleton.force_update_all_bone_transforms()
	if _spine_attachment != null:
		_spine_attachment.bone_name = BodyTypeData.JOINT_NAMES[CharacterMeshBuilder.BONE_CHEST]
		_spine_attachment.bone_idx = CharacterMeshBuilder.BONE_CHEST
		_spine_attachment.on_skeleton_update()


func _build_skin(m: CharacterMeshBuilder.RigMetrics) -> Skin:
	var skin: Skin = Skin.new()
	for i: int in range(JOINT_COUNT):
		var bind_global: Transform3D = Transform3D(Basis.IDENTITY, m.joint_rest_globals[i])
		skin.add_bind(i, bind_global.affine_inverse())
	return skin
