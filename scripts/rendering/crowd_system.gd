class_name CrowdSystem
extends Node3D
## Batched MultiMeshInstance3D crowd renderer: 8 procedural blocky spectator variants x
## 12 palette picks, seeded per-seat jitter, and 3 zero-allocation reaction states
## (IDLE, CHEER, GROAN) synced via EventBus.crowd_reaction_requested.

const STATE_IDLE: StringName = &"IDLE"
const STATE_CHEER: StringName = &"CHEER"
const STATE_GROAN: StringName = &"GROAN"

const VARIANT_COUNT: int = 8
const PALETTE_PICK_COUNT: int = 12
const MAX_TOTAL_SPECTATORS: int = 480
const MAX_DELTA_SEC: float = 0.05

var _toon_shader: Shader = null
var _crowd_material: ShaderMaterial = null
var _variant_meshes: Array[ArrayMesh] = []
var _variant_tri_counts: PackedInt32Array = PackedInt32Array()
var _multi_meshes: Array[MultiMeshInstance3D] = []

# Pre-allocated Structure-of-Arrays (SoA) per variant batch for zero-allocation _process updates
var _batch_positions: Array[PackedVector3Array] = []
var _batch_yaws: Array[PackedFloat32Array] = []
var _batch_scales: Array[PackedVector3Array] = []
var _batch_phases: Array[PackedFloat32Array] = []
var _batch_palette_indices: Array[PackedInt32Array] = []

var _palette_picks: PackedColorArray = PackedColorArray()
var _reaction_state: StringName = STATE_IDLE
var _anim_time_sec: float = 0.0
var _active_spectator_count: int = 0
var _last_first_transform: Transform3D = Transform3D.IDENTITY
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("crowd_reaction_requested"):
		var cb: Callable = Callable(self, "set_reaction_state")
		if not bus.is_connected("crowd_reaction_requested", cb):
			bus.connect("crowd_reaction_requested", cb)


func _exit_tree() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("crowd_reaction_requested"):
		var cb: Callable = Callable(self, "set_reaction_state")
		if bus.is_connected("crowd_reaction_requested", cb):
			bus.disconnect("crowd_reaction_requested", cb)


func _process(delta: float) -> void:
	if _active_spectator_count <= 0:
		return
	step_animation(minf(delta, MAX_DELTA_SEC))


func populate_seats(
	seat_positions: PackedVector3Array,
	seat_yaws: PackedFloat32Array,
	team_primary: Color,
	team_accent: Color,
	crowd_seed: int = 777
) -> void:
	_ensure_initialized()
	assert(
		seat_positions.size() == seat_yaws.size(),
		"seat_positions and seat_yaws lengths must match"
	)

	_rebuild_palette_picks(team_primary, team_accent)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = crowd_seed

	for v: int in range(VARIANT_COUNT):
		_batch_positions[v] = PackedVector3Array()
		_batch_yaws[v] = PackedFloat32Array()
		_batch_scales[v] = PackedVector3Array()
		_batch_phases[v] = PackedFloat32Array()
		_batch_palette_indices[v] = PackedInt32Array()

	var total_seats: int = mini(seat_positions.size(), MAX_TOTAL_SPECTATORS)
	_active_spectator_count = total_seats

	for idx: int in range(total_seats):
		var variant_idx: int = rng.randi_range(0, VARIANT_COUNT - 1)
		var pos_jitter: Vector3 = Vector3(
			rng.randf_range(-0.07, 0.07),
			0.0,
			rng.randf_range(-0.07, 0.07)
		)
		var yaw_jitter: float = rng.randf_range(-0.16, 0.16)
		var height_scale: float = rng.randf_range(0.88, 1.12)
		var width_scale: float = rng.randf_range(0.90, 1.10)
		var phase: float = rng.randf_range(0.0, TAU)
		var pal_idx: int = rng.randi_range(0, PALETTE_PICK_COUNT - 1)

		_batch_positions[variant_idx].append(seat_positions[idx] + pos_jitter)
		_batch_yaws[variant_idx].append(seat_yaws[idx] + yaw_jitter)
		_batch_scales[variant_idx].append(Vector3(width_scale, height_scale, width_scale))
		_batch_phases[variant_idx].append(phase)
		_batch_palette_indices[variant_idx].append(pal_idx)

	for v: int in range(VARIANT_COUNT):
		var mmi: MultiMeshInstance3D = _multi_meshes[v]
		var mm: MultiMesh = mmi.multimesh
		var count: int = _batch_positions[v].size()
		mm.instance_count = count
		mmi.visible = count > 0
		var pal_ids: PackedInt32Array = _batch_palette_indices[v]
		for i: int in range(count):
			var swatch: Color = _palette_picks[pal_ids[i]]
			var linear_swatch: Color = swatch.srgb_to_linear()
			# GL Compatibility multiplies vertex COLOR by instance_color on MultiMesh; keep WHITE so skin/hair/pants stay true!
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(linear_swatch.r, linear_swatch.g, linear_swatch.b, 1.0))

	_anim_time_sec = 0.0
	_update_transforms()


func update_team_palette(team_primary: Color, team_accent: Color) -> void:
	_ensure_initialized()
	_rebuild_palette_picks(team_primary, team_accent)
	for v: int in range(VARIANT_COUNT):
		var mm: MultiMesh = _multi_meshes[v].multimesh
		var count: int = mm.instance_count
		var pal_ids: PackedInt32Array = _batch_palette_indices[v]
		for i: int in range(count):
			var swatch: Color = _palette_picks[pal_ids[i]]
			var linear_swatch: Color = swatch.srgb_to_linear()
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(linear_swatch.r, linear_swatch.g, linear_swatch.b, 1.0))


func get_palette_picks() -> PackedColorArray:
	return _palette_picks


func set_reaction_state(state: StringName) -> void:
	if state != STATE_IDLE and state != STATE_CHEER and state != STATE_GROAN:
		return
	_reaction_state = state
	_update_transforms()


func get_reaction_state() -> StringName:
	return _reaction_state


func step_animation(delta: float) -> void:
	if _active_spectator_count <= 0:
		return
	_anim_time_sec += clampf(delta, 0.0, MAX_DELTA_SEC)
	_update_transforms()


func get_variant_count() -> int:
	return VARIANT_COUNT


func get_palette_pick_count() -> int:
	return PALETTE_PICK_COUNT


func get_active_spectator_count() -> int:
	return _active_spectator_count


func get_active_draw_call_count() -> int:
	var calls: int = 0
	for mmi: MultiMeshInstance3D in _multi_meshes:
		if mmi.visible and mmi.multimesh != null and mmi.multimesh.instance_count > 0:
			calls += 1
	return calls


func get_active_triangle_count() -> int:
	var total_tris: int = 0
	for v: int in range(_multi_meshes.size()):
		var mm: MultiMesh = _multi_meshes[v].multimesh
		if mm != null and mm.instance_count > 0:
			total_tris += _variant_tri_counts[v] * mm.instance_count
	return total_tris


func get_first_active_transform() -> Transform3D:
	return _last_first_transform


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	_toon_shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	assert(_toon_shader != null, "CrowdSystem failed to load res://shaders/toon_flat.gdshader")

	_crowd_material = ShaderMaterial.new()
	_crowd_material.shader = _toon_shader
	_crowd_material.set_shader_parameter("use_instance_custom_tint", 1.0)
	_crowd_material.set_shader_parameter("diffuse_gain", 0.36)
	_crowd_material.set_shader_parameter("max_diffuse_factor", 0.74)
	_crowd_material.set_shader_parameter("ambient_lift", 0.14)
	_crowd_material.set_shader_parameter("cel_softness", 0.04)
	_crowd_material.set_shader_parameter("rim_strength", 0.08)
	_crowd_material.set_shader_parameter("rim_color", Color(1.0, 0.90, 0.74, 1.0))

	_variant_meshes.resize(VARIANT_COUNT)
	_variant_tri_counts.resize(VARIANT_COUNT)
	_multi_meshes.resize(VARIANT_COUNT)
	_batch_positions.resize(VARIANT_COUNT)
	_batch_yaws.resize(VARIANT_COUNT)
	_batch_scales.resize(VARIANT_COUNT)
	_batch_phases.resize(VARIANT_COUNT)
	_batch_palette_indices.resize(VARIANT_COUNT)

	for v: int in range(VARIANT_COUNT):
		var mb: MeshBuilder = _build_spectator_variant_mesh(v)
		var mesh: ArrayMesh = mb.commit()
		_variant_meshes[v] = mesh
		_variant_tri_counts[v] = mb.get_triangle_count()

		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = 0

		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "CrowdVariant_%d" % v
		mmi.multimesh = mm
		mmi.material_override = _crowd_material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visible = false
		add_child(mmi)
		_multi_meshes[v] = mmi

		_batch_positions[v] = PackedVector3Array()
		_batch_yaws[v] = PackedFloat32Array()
		_batch_scales[v] = PackedVector3Array()
		_batch_phases[v] = PackedFloat32Array()
		_batch_palette_indices[v] = PackedInt32Array()


func _rebuild_palette_picks(team_primary: Color, team_accent: Color) -> void:
	# 12 lively crowd palette picks mixing home team colors with crisp arena streetwear
	var bright_primary: Color = team_primary.lerp(Color.WHITE, 0.14)
	_palette_picks = PackedColorArray([
		bright_primary,
		team_accent,
		team_primary.lerp(Color.WHITE, 0.38),
		team_accent.lerp(Color("#2a2d36"), 0.18),
		Color("#eef2f6"), # Crisp white tee
		Color("#3b82f6"), # Bright denim / sky pullover
		Color("#d9483b"), # Varsity crimson hoodie
		Color("#2e8b57"), # Emerald crewneck
		Color("#e5a93c"), # Mustard sweatshirt
		Color("#c49a6c"), # Warm tan flannel
		Color("#7c5cbf"), # Retro violet jacket
		Color("#4b5563"), # Slate heather hoodie
	])
	assert(_palette_picks.size() == PALETTE_PICK_COUNT, "CrowdSystem must define exactly 12 palette picks")


func _update_transforms() -> void:
	if not _initialized:
		return

	var t: float = _anim_time_sec
	var state_id: int = 0
	if _reaction_state == STATE_CHEER:
		state_id = 1
	elif _reaction_state == STATE_GROAN:
		state_id = 2

	var captured_first: bool = false
	for v: int in range(VARIANT_COUNT):
		var mm: MultiMesh = _multi_meshes[v].multimesh
		var count: int = mm.instance_count
		if count <= 0:
			continue
		var positions: PackedVector3Array = _batch_positions[v]
		var yaws: PackedFloat32Array = _batch_yaws[v]
		var scales: PackedVector3Array = _batch_scales[v]
		var phases: PackedFloat32Array = _batch_phases[v]

		for i: int in range(count):
			var base_pos: Vector3 = positions[i]
			var base_yaw: float = yaws[i]
			var base_scale: Vector3 = scales[i]
			var ph: float = phases[i]

			var xform: Transform3D
			if state_id == 0:
				var sway: float = sin(t * 2.1 + ph)
				var yaw_ang: float = base_yaw + sway * 0.055
				var cy: float = cos(yaw_ang)
				var sy: float = sin(yaw_ang)
				var sx: float = base_scale.x
				var sy_sc: float = base_scale.y
				var sz: float = base_scale.z
				var b_idle: Basis = Basis(
					Vector3(cy * sx, 0.0, -sy * sx),
					Vector3(0.0, sy_sc, 0.0),
					Vector3(sy * sz, 0.0, cy * sz)
				)
				xform = Transform3D(b_idle, Vector3(base_pos.x, base_pos.y + absf(sway) * 0.025, base_pos.z))
			elif state_id == 1:
				var hop: float = absf(sin(t * 7.8 + ph))
				var pitch: float = -0.10 - hop * 0.12
				var roll: float = sin(t * 6.2 + ph) * 0.10
				var rot_basis: Basis = Basis.from_euler(Vector3(pitch, base_yaw, roll))
				var w_sc: float = 1.0 - hop * 0.06
				var h_sc: float = 1.04 + hop * 0.14
				xform = Transform3D(
					rot_basis.scaled(Vector3(base_scale.x * w_sc, base_scale.y * h_sc, base_scale.z * w_sc)),
					Vector3(base_pos.x, base_pos.y + 0.06 + hop * 0.26, base_pos.z)
				)
			else:
				var shake: float = sin(t * 3.4 + ph)
				var pitch_g: float = 0.28 + absf(shake) * 0.05
				var rot_g: Basis = Basis.from_euler(Vector3(pitch_g, base_yaw + shake * 0.15, 0.0))
				xform = Transform3D(
					rot_g.scaled(Vector3(base_scale.x * 1.06, base_scale.y * 0.85, base_scale.z * 1.06)),
					Vector3(base_pos.x, base_pos.y - 0.11, base_pos.z)
				)

			mm.set_instance_transform(i, xform)
			if not captured_first:
				_last_first_transform = xform
				captured_first = true
	if not captured_first:
		_last_first_transform = Transform3D.IDENTITY


static func _build_spectator_variant_mesh(variant_idx: int) -> MeshBuilder:
	var mb: MeshBuilder = MeshBuilder.new()
	mb.begin()

	# Distinct skin swatch per variant from canonical BodyTypeData 10-swatch palette
	var skin_idx: int = (variant_idx * 3 + 1) % BodyTypeData.SKIN_SWATCHES.size()
	var skin_c: Color = BodyTypeData.get_skin_color(skin_idx)
	var pants_c: Color = Color("#242934") if variant_idx % 2 == 0 else Color("#3b3a36")
	var hair_c: Color = Color("#1e1b18") if variant_idx % 3 != 0 else Color("#523a28")
	# Shirt/torso/arms tagged with alpha=0.0 so INSTANCE_CUSTOM paints 1 of 12 palette picks!
	var shirt_c: Color = MeshBuilder.accent_masked(0.95)
	var shirt_shade: Color = MeshBuilder.accent_masked(0.80)

	# Slight body silhouette variation across the 8 variants
	var torso_w: float = 0.42
	var torso_d: float = 0.24
	var torso_h: float = 0.56
	if variant_idx == 4: # Tall lean fan
		torso_w = 0.38
		torso_h = 0.62
	elif variant_idx == 7: # Broad fan
		torso_w = 0.49
		torso_d = 0.28

	# Lower body / legs block (seated/standing silhouette grounded at Y=0)
	mb.add_box(Vector3(0.0, 0.26, 0.04), Vector3(torso_w * 0.90, 0.52, 0.30), pants_c, Vector3.ZERO, 0.58)
	# Torso (tinted by per-instance palette swatch)
	var torso_y: float = 0.52 + torso_h * 0.5
	mb.add_box(Vector3(0.0, torso_y, 0.0), Vector3(torso_w, torso_h, torso_d), shirt_c, Vector3.ZERO, 0.78)

	# Stylized 1.3x blocky head
	var head_y: float = 0.52 + torso_h + 0.18
	mb.add_box(Vector3(0.0, head_y, 0.0), Vector3(0.27, 0.30, 0.27), skin_c, Vector3.ZERO, 0.88)

	# Arms + variant-specific hats, hair, hoods, and cheering props (8 distinct silhouettes!)
	var arm_x: float = torso_w * 0.5 + 0.075
	var arm_y: float = torso_y + 0.02
	match variant_idx:
		0: # Classic Tee + Short Hair
			mb.add_box(Vector3(-arm_x, arm_y, 0.04), Vector3(0.12, 0.42, 0.12), shirt_shade)
			mb.add_box(Vector3(arm_x, arm_y, 0.04), Vector3(0.12, 0.42, 0.12), shirt_shade)
			mb.add_box(Vector3(0.0, head_y + 0.16, -0.01), Vector3(0.28, 0.09, 0.28), hair_c)
		1: # Hoodie + Snapback Cap (billed forward)
			mb.add_box(Vector3(-arm_x, arm_y, 0.04), Vector3(0.14, 0.44, 0.14), shirt_shade)
			mb.add_box(Vector3(arm_x, arm_y, 0.04), Vector3(0.14, 0.44, 0.14), shirt_shade)
			mb.add_box(Vector3(0.0, head_y - 0.14, -0.10), Vector3(0.32, 0.12, 0.16), shirt_shade) # Hood bunched behind neck
			mb.add_box(Vector3(0.0, head_y + 0.16, 0.0), Vector3(0.29, 0.10, 0.29), Color("#1f2430"))
			mb.add_box(Vector3(0.0, head_y + 0.12, 0.18), Vector3(0.26, 0.04, 0.14), Color("#1f2430"))
		2: # Jersey + Headband + Raised Left Arm
			mb.add_box(Vector3(-arm_x, arm_y + 0.24, 0.05), Vector3(0.12, 0.44, 0.12), skin_c, Vector3(-0.35, 0.0, 0.18))
			mb.add_box(Vector3(arm_x, arm_y, 0.04), Vector3(0.12, 0.42, 0.12), skin_c)
			mb.add_box(Vector3(0.0, head_y + 0.09, 0.0), Vector3(0.29, 0.06, 0.29), shirt_c)
			mb.add_box(Vector3(0.0, head_y + 0.18, 0.0), Vector3(0.28, 0.10, 0.28), hair_c)
		3: # Knit Beanie + Crossed/Tucked Arms
			mb.add_box(Vector3(-arm_x + 0.02, arm_y - 0.02, 0.09), Vector3(0.13, 0.36, 0.14), shirt_shade)
			mb.add_box(Vector3(arm_x - 0.02, arm_y - 0.02, 0.09), Vector3(0.13, 0.36, 0.14), shirt_shade)
			mb.add_box(Vector3(0.0, head_y + 0.17, 0.0), Vector3(0.29, 0.15, 0.29), Color("#a83c32"))
			mb.add_box(Vector3(0.0, head_y + 0.26, 0.0), Vector3(0.12, 0.09, 0.12), Color("#e5e7eb"))
		4: # Tall Fan + High-Top Afro
			mb.add_box(Vector3(-arm_x, arm_y, 0.03), Vector3(0.11, 0.46, 0.11), shirt_shade)
			mb.add_box(Vector3(arm_x, arm_y, 0.03), Vector3(0.11, 0.46, 0.11), shirt_shade)
			mb.add_box(Vector3(0.0, head_y + 0.21, 0.0), Vector3(0.32, 0.20, 0.30), hair_c)
		5: # Foam-Finger / Rally-Towel Fan (raised cheering arm)
			mb.add_box(Vector3(-arm_x, arm_y, 0.04), Vector3(0.12, 0.42, 0.12), shirt_shade)
			mb.add_box(Vector3(arm_x, arm_y + 0.28, 0.06), Vector3(0.12, 0.44, 0.12), shirt_shade, Vector3(-0.25, 0.0, -0.15))
			mb.add_box(Vector3(arm_x + 0.04, arm_y + 0.62, 0.12), Vector3(0.16, 0.28, 0.07), shirt_c) # Foam finger / towel
			mb.add_box(Vector3(0.0, head_y + 0.15, 0.0), Vector3(0.28, 0.08, 0.28), hair_c)
		6: # Jacket + Visor + Both Arms Clapping Forward
			mb.add_box(Vector3(-arm_x + 0.05, arm_y - 0.02, 0.16), Vector3(0.12, 0.30, 0.24), shirt_shade)
			mb.add_box(Vector3(arm_x - 0.05, arm_y - 0.02, 0.16), Vector3(0.12, 0.30, 0.24), shirt_shade)
			mb.add_box(Vector3(0.0, head_y + 0.12, 0.16), Vector3(0.28, 0.05, 0.14), shirt_c)
			mb.add_box(Vector3(0.0, head_y + 0.17, -0.02), Vector3(0.26, 0.10, 0.25), hair_c)
		7: # Broad Fan + Bucket Hat + Both Arms Up
			mb.add_box(Vector3(-arm_x, arm_y + 0.22, 0.02), Vector3(0.14, 0.42, 0.14), shirt_shade, Vector3(0.0, 0.0, 0.22))
			mb.add_box(Vector3(arm_x, arm_y + 0.22, 0.02), Vector3(0.14, 0.42, 0.14), shirt_shade, Vector3(0.0, 0.0, -0.22))
			mb.add_box(Vector3(0.0, head_y + 0.15, 0.0), Vector3(0.36, 0.05, 0.36), Color("#d6c7a9"))
			mb.add_box(Vector3(0.0, head_y + 0.22, 0.0), Vector3(0.26, 0.12, 0.26), Color("#d6c7a9"))

	return mb
