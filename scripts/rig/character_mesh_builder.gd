class_name CharacterMeshBuilder
extends RefCounted
## Procedural sculpted low-poly basketball character mesh generator (BallSZN + NBA 2K feel).
## Builds a SINGLE rigid-weighted ArrayMesh driven by a 16-bone internal Skeleton3D (<= 4 draw
## calls per player total including outline next_pass, 5x7 jersey glyph strip, and contact shadow).
## Emits smooth outward corner normals in NORMAL so outline_hull.gdshader extrudes watertight
## 2px silhouettes across animated limbs while toon_flat.gdshader derives crisp flat facets.

const BONE_HIPS: int = 0
const BONE_SPINE: int = 1
const BONE_NECK: int = 2
const BONE_HEAD: int = 3
const BONE_SHOULDER_L: int = 4
const BONE_ELBOW_L: int = 5
const BONE_WRIST_L: int = 6
const BONE_SHOULDER_R: int = 7
const BONE_ELBOW_R: int = 8
const BONE_WRIST_R: int = 9
const BONE_HIP_L: int = 10
const BONE_KNEE_L: int = 11
const BONE_ANKLE_L: int = 12
const BONE_HIP_R: int = 13
const BONE_KNEE_R: int = 14
const BONE_ANKLE_R: int = 15

const MAX_TRIANGLES: int = 8000
const TORSO_BEVEL_RATIO: float = 0.22
const TORSO_WAIST_DEPTH_RATIO: float = 0.88
const JERSEY_GLYPH_SURFACE_OFFSET_M: float = 0.008
const FRONT_NUMBER_HEIGHT_FRAC: float = 0.50
const BACK_NUMBER_HEIGHT_FRAC: float = 0.43
const BACK_NAME_HEIGHT_FRAC: float = 0.74

var _st: SurfaceTool = SurfaceTool.new()
var _triangle_count: int = 0
var _suppress_outline: bool = false


class RigMetrics extends RefCounted:
	var h_scale: float = 1.0
	var girth: float = 1.0
	var arm_scale: float = 1.0
	var hip_y: float = 0.95
	var spine_y: float = 1.05
	var shoulder_y: float = 1.52
	var neck_y: float = 1.60
	var head_y: float = 1.69
	var ankle_y: float = 0.085
	var thigh_len: float = 0.44
	var shin_len: float = 0.42
	var torso_h: float = 0.55
	var shoulder_x: float = 0.23
	var hip_x: float = 0.115
	var upper_arm_len: float = 0.33
	var forearm_len: float = 0.30
	var chest_width: float = 0.40
	var waist_width: float = 0.31
	var torso_depth: float = 0.23
	var head_w: float = 0.24
	var head_h: float = 0.28
	var head_d: float = 0.25
	var limb_scale: float = 1.0
	var joint_rest_locals: Array[Vector3] = []
	var joint_rest_globals: Array[Vector3] = []


static func compute_metrics(player: PlayerData) -> RigMetrics:
	assert(player != null, "CharacterMeshBuilder.compute_metrics requires PlayerData")
	var body: BodyTypeData = BodyTypeData.create_preset(player.body_type)
	var m: RigMetrics = RigMetrics.new()

	var h: float = clampf(player.height_m, PlayerData.MIN_NPC_HEIGHT_M, PlayerData.MAX_NPC_HEIGHT_M)
	m.h_scale = body.compute_height_scale(h)
	var expected_wt: float = 195.0 * m.h_scale * m.h_scale
	var wt_ratio: float = clampf(float(player.weight_lbs) / maxf(expected_wt, 120.0), 0.84, 1.26)
	m.girth = lerpf(1.0, wt_ratio, 0.45)
	m.arm_scale = body.compute_arm_length_scale(player.wingspan_delta_in)
	m.limb_scale = body.limb_thickness_scale * lerpf(1.0, m.girth, 0.65)

	m.ankle_y = 0.088 * m.h_scale
	m.hip_y = body.hip_height_ratio * h
	var leg_span: float = maxf(0.45, m.hip_y - m.ankle_y)
	m.thigh_len = leg_span * 0.51
	m.shin_len = leg_span * 0.49

	m.spine_y = m.hip_y + 0.052 * h
	m.torso_h = body.torso_length_ratio * h
	m.shoulder_y = m.spine_y + m.torso_h * 0.86
	m.neck_y = m.spine_y + m.torso_h
	var neck_h: float = 0.044 * h
	m.head_y = m.neck_y + neck_h

	# Wingspan visibly scales shoulder spread slightly + upper arm & forearm lengths
	var span_shoulder_boost: float = 1.0 + float(player.wingspan_delta_in) * 0.008
	m.chest_width = body.shoulder_width_m * 0.90 * m.h_scale * body.torso_width_scale * m.girth
	m.waist_width = m.chest_width * 0.76
	m.torso_depth = 0.23 * m.h_scale * body.torso_depth_scale * m.girth
	m.shoulder_x = (m.chest_width * 0.46 + 0.032 * m.h_scale * m.limb_scale) * span_shoulder_boost
	m.hip_x = m.waist_width * 0.37

	m.upper_arm_len = body.upper_arm_length_ratio * h * m.arm_scale
	m.forearm_len = body.forearm_length_ratio * h * m.arm_scale

	# Stylized 1.3x head proportions (clean readable sports character silhouette)
	var head_factor: float = clampf(player.head_scale / 1.30, 0.78, 1.25)
	var head_base_scale: float = lerpf(1.0, m.h_scale, 0.65) * head_factor
	m.head_w = 0.245 * head_base_scale
	m.head_h = 0.285 * head_base_scale
	m.head_d = 0.255 * head_base_scale

	# Compute exact 16-joint local & global rest positions matching BodyTypeData.JOINT_NAMES order
	m.joint_rest_locals = [
		Vector3(0.0, m.hip_y, 0.0),                         # 0: hips
		Vector3(0.0, m.spine_y - m.hip_y, 0.0),             # 1: spine
		Vector3(0.0, m.neck_y - m.spine_y, 0.0),            # 2: neck
		Vector3(0.0, neck_h, 0.0),                          # 3: head
		Vector3(-m.shoulder_x, m.shoulder_y - m.spine_y, 0.0), # 4: shoulder_l
		Vector3(0.0, -m.upper_arm_len, 0.0),                # 5: elbow_l
		Vector3(0.0, -m.forearm_len, 0.0),                  # 6: wrist_l
		Vector3(m.shoulder_x, m.shoulder_y - m.spine_y, 0.0),  # 7: shoulder_r
		Vector3(0.0, -m.upper_arm_len, 0.0),                # 8: elbow_r
		Vector3(0.0, -m.forearm_len, 0.0),                  # 9: wrist_r
		Vector3(-m.hip_x, -0.02 * m.h_scale, 0.0),          # 10: hip_l
		Vector3(0.0, -m.thigh_len, 0.0),                    # 11: knee_l
		Vector3(0.0, -m.shin_len, 0.0),                     # 12: ankle_l
		Vector3(m.hip_x, -0.02 * m.h_scale, 0.0),           # 13: hip_r
		Vector3(0.0, -m.thigh_len, 0.0),                    # 14: knee_r
		Vector3(0.0, -m.shin_len, 0.0),                     # 15: ankle_r
	]

	var parents: PackedInt32Array = get_bone_parents()
	m.joint_rest_globals.resize(16)
	for i: int in range(16):
		var p_idx: int = parents[i]
		if p_idx < 0:
			m.joint_rest_globals[i] = m.joint_rest_locals[i]
		else:
			m.joint_rest_globals[i] = m.joint_rest_globals[p_idx] + m.joint_rest_locals[i]

	return m


static func get_bone_parents() -> PackedInt32Array:
	return PackedInt32Array([
		-1, # 0: hips
		0,  # 1: spine
		1,  # 2: neck
		2,  # 3: head
		1,  # 4: shoulder_l
		4,  # 5: elbow_l
		5,  # 6: wrist_l
		1,  # 7: shoulder_r
		7,  # 8: elbow_r
		8,  # 9: wrist_r
		0,  # 10: hip_l
		10, # 11: knee_l
		11, # 12: ankle_l
		0,  # 13: hip_r
		13, # 14: knee_r
		14, # 15: ankle_r
	])


func build_body_mesh(
	player: PlayerData,
	team: TeamData,
	m: RigMetrics
) -> ArrayMesh:
	_st.clear()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle_count = 0
	_suppress_outline = false

	var raw_skin_c: Color = BodyTypeData.get_skin_color(player.skin_swatch_idx)
	var skin_c: Color = _stylize_skin_for_toon(raw_skin_c)
	var jersey_primary: Color = team.primary_color if team != null else Color("#1D4ED8")
	var jersey_accent: Color = team.accent_color if team != null else Color("#F8FAFC")
	# Ensure crisp collar/trim contrast if primary & accent are close in value
	var trim_color: Color = jersey_accent
	if absf(jersey_primary.get_luminance() - jersey_accent.get_luminance()) < 0.14:
		trim_color = Color("#F8FAFC") if jersey_primary.get_luminance() < 0.5 else Color("#18181B")
	var shorts_primary: Color = jersey_primary.lerp(Color("#12141a"), 0.08)
	var hair_c: Color = _pick_hair_color(player)

	var acc_flags: Dictionary[String, bool] = _parse_accessories(player.accessories)

	_build_torso_and_jersey(m, jersey_primary, trim_color)
	_build_hips_and_shorts(m, shorts_primary, trim_color)
	_build_neck_and_head(m, skin_c, hair_c, trim_color, player.hair_style_id, acc_flags)
	_build_arms(m, skin_c, jersey_primary, trim_color, acc_flags)
	_build_legs_and_sneakers(m, skin_c, jersey_primary, trim_color, acc_flags)

	assert(_triangle_count > 0 and _triangle_count <= MAX_TRIANGLES, "CharacterMeshBuilder triangle count out of bounds: %d" % _triangle_count)
	return _st.commit()


func get_triangle_count() -> int:
	return _triangle_count


static func get_torso_surface_z(m: RigMetrics, height_fraction: float) -> float:
	assert(m != null, "CharacterMeshBuilder.get_torso_surface_z requires RigMetrics")
	var f: float = clampf(height_fraction, 0.0, 1.0)
	return m.torso_depth * 0.5 * lerpf(TORSO_WAIST_DEPTH_RATIO, 1.0, f)


static func get_torso_flat_width(m: RigMetrics, height_fraction: float) -> float:
	assert(m != null, "CharacterMeshBuilder.get_torso_flat_width requires RigMetrics")
	var f: float = clampf(height_fraction, 0.0, 1.0)
	var width_at_y: float = lerpf(m.waist_width, m.chest_width, f)
	return width_at_y * (1.0 - TORSO_BEVEL_RATIO)


static func get_torso_slope_rad(m: RigMetrics) -> float:
	assert(m != null, "CharacterMeshBuilder.get_torso_slope_rad requires RigMetrics")
	var half_depth_delta: float = m.torso_depth * 0.5 * (1.0 - TORSO_WAIST_DEPTH_RATIO)
	return atan2(half_depth_delta, maxf(m.torso_h, 0.01))


static func build_jersey_glyph_mesh(
	player: PlayerData,
	team: TeamData,
	m: RigMetrics
) -> ArrayMesh:
	assert(player != null and m != null, "CharacterMeshBuilder.build_jersey_glyph_mesh requires player and metrics")
	var mb: MeshBuilder = MeshBuilder.new()
	mb.begin()

	var jersey_primary: Color = team.primary_color if team != null else Color("#1D4ED8")
	var jersey_accent: Color = team.accent_color if team != null else Color("#F8FAFC")
	var glyph_color: Color = jersey_accent
	# Guarantee high contrast readability for 5x7 jersey numbers & back name
	if absf(jersey_primary.get_luminance() - glyph_color.get_luminance()) < 0.28:
		glyph_color = Color("#F8FAFC") if jersey_primary.get_luminance() < 0.45 else Color("#14161D")

	var number_text: String = player.jersey_number.strip_edges()
	if number_text.is_empty():
		number_text = "0"

	var back_name: String = _extract_jersey_last_name(player)

	# Local to Skeleton3D 'spine' bone! Torso extends from y=0 to y=m.torso_h, facing -Z (front) and +Z (back).
	# Tilt transforms by exact tapered prism slope so every pixel sits flush at torso_surface_z + 0.008m.
	var slope_rad: float = get_torso_slope_rad(m)
	var back_basis: Basis = Basis(Vector3.RIGHT, slope_rad)
	var front_basis: Basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, slope_rad)

	var front_char_h: float = m.torso_h * 0.29
	var front_y: float = m.torso_h * FRONT_NUMBER_HEIGHT_FRAC
	var front_surf_z: float = get_torso_surface_z(m, FRONT_NUMBER_HEIGHT_FRAC)
	var front_max_w: float = get_torso_flat_width(m, FRONT_NUMBER_HEIGHT_FRAC - 0.145) * 0.78

	var back_num_char_h: float = m.torso_h * 0.30
	var back_num_y: float = m.torso_h * BACK_NUMBER_HEIGHT_FRAC
	var back_num_surf_z: float = get_torso_surface_z(m, BACK_NUMBER_HEIGHT_FRAC)
	var back_num_max_w: float = get_torso_flat_width(m, BACK_NUMBER_HEIGHT_FRAC - 0.15) * 0.80

	var back_name_char_h: float = m.torso_h * 0.145
	var back_name_y: float = m.torso_h * BACK_NAME_HEIGHT_FRAC
	var back_name_surf_z: float = get_torso_surface_z(m, BACK_NAME_HEIGHT_FRAC)
	var back_name_max_w: float = get_torso_flat_width(m, BACK_NAME_HEIGHT_FRAC - 0.0725) * 0.88

	# 1) Front jersey number (centered on X=0, rotated 180 deg around Y to face -Z, flush +0.008m)
	var front_xf: Transform3D = Transform3D(
		front_basis,
		Vector3(0.0, front_y, -front_surf_z)
	)
	GlyphMeshBuilder.append_text_to_builder(
		mb,
		number_text,
		front_xf,
		front_char_h,
		glyph_color,
		true,
		JERSEY_GLYPH_SURFACE_OFFSET_M,
		front_max_w
	)

	# 2) Back jersey number (centered on X=0, facing +Z, flush +0.008m)
	var back_num_xf: Transform3D = Transform3D(
		back_basis,
		Vector3(0.0, back_num_y, back_num_surf_z)
	)
	GlyphMeshBuilder.append_text_to_builder(
		mb,
		number_text,
		back_num_xf,
		back_num_char_h,
		glyph_color,
		true,
		JERSEY_GLYPH_SURFACE_OFFSET_M,
		back_num_max_w
	)

	# 3) Back last name (centered on X=0 above back number, strictly inside flat torso shoulder width)
	var back_name_xf: Transform3D = Transform3D(
		back_basis,
		Vector3(0.0, back_name_y, back_name_surf_z)
	)
	GlyphMeshBuilder.append_text_to_builder(
		mb,
		back_name,
		back_name_xf,
		back_name_char_h,
		glyph_color,
		true,
		JERSEY_GLYPH_SURFACE_OFFSET_M,
		back_name_max_w
	)

	return mb.commit()


static func build_contact_shadow_mesh(radius_x: float = 0.36, radius_z: float = 0.30) -> ArrayMesh:
	var mb: MeshBuilder = MeshBuilder.new()
	mb.begin()
	var segs: int = 16
	# Soft translucent radial shadow disc (center alpha 0.36 -> outer edge alpha 0.0)
	var center_c: Color = Color(0.05, 0.06, 0.10, 0.36)
	var edge_c: Color = Color(0.05, 0.06, 0.10, 0.0)
	var center_p: Vector3 = Vector3(0.0, 0.0, 0.0)
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float((i + 1) % segs) / float(segs)
		var p0: Vector3 = Vector3(cos(a0) * radius_x, 0.0, sin(a0) * radius_z)
		var p1: Vector3 = Vector3(cos(a1) * radius_x, 0.0, sin(a1) * radius_z)
		mb.add_triangle(center_p, p0, p1, center_c, edge_c, edge_c, Vector3.UP, Vector3.UP, Vector3.UP)
	return mb.commit()


func _build_torso_and_jersey(m: RigMetrics, primary: Color, trim: Color) -> void:
	var spine_pos: Vector3 = m.joint_rest_globals[BONE_SPINE]
	var torso_center: Vector3 = spine_pos + Vector3(0.0, m.torso_h * 0.50, 0.0)

	# Clean athletic V-tapered jersey torso (chamfered 8-sided prism, wider shoulders -> trimmer waist)
	_add_tapered_prism(
		BONE_SPINE,
		torso_center,
		Vector2(m.waist_width, m.torso_depth * TORSO_WAIST_DEPTH_RATIO),
		Vector2(m.chest_width, m.torso_depth),
		m.torso_h,
		primary,
		0.84,
		TORSO_BEVEL_RATIO
	)

	# Jersey collar V-trim, back collar, side panels & shoulder straps (surface details -> suppress inner outline)
	_suppress_outline = true
	var collar_y: float = spine_pos.y + m.torso_h - 0.014 * m.h_scale
	_add_skinned_box(
		BONE_SPINE,
		Vector3(0.0, collar_y, -m.torso_depth * 0.42),
		Vector3(m.chest_width * 0.40, 0.038 * m.h_scale, 0.042 * m.h_scale),
		trim,
		Vector3(0.16, 0.0, 0.0),
		0.94
	)
	_add_skinned_box(
		BONE_SPINE,
		Vector3(0.0, collar_y, m.torso_depth * 0.39),
		Vector3(m.chest_width * 0.38, 0.034 * m.h_scale, 0.042 * m.h_scale),
		trim
	)

	# Armhole piping & side-panel athletic stripes on both sides
	for side: int in [-1, 1]:
		var sx: float = float(side) * (m.waist_width * 0.44 + m.chest_width * 0.04)
		_add_skinned_box(
			BONE_SPINE,
			spine_pos + Vector3(sx, m.torso_h * 0.38, 0.0),
			Vector3(0.038 * m.h_scale, m.torso_h * 0.68, m.torso_depth * 0.34),
			trim,
			Vector3(0.0, 0.0, float(side) * -0.07),
			0.88
		)
		# Shoulder strap cap trim
		var strap_x: float = float(side) * (m.chest_width * 0.37)
		_add_skinned_box(
			BONE_SPINE,
			spine_pos + Vector3(strap_x, m.torso_h * 0.96, 0.0),
			Vector3(m.chest_width * 0.24, 0.042 * m.h_scale, m.torso_depth * 0.66),
			primary.lerp(trim, 0.32)
		)
	_suppress_outline = false


func _build_hips_and_shorts(m: RigMetrics, shorts_c: Color, trim: Color) -> void:
	var hips_pos: Vector3 = m.joint_rest_globals[BONE_HIPS]
	var pelvis_h: float = 0.145 * m.h_scale
	# Shorts waistband stripe (team accent)
	_add_tapered_prism(
		BONE_HIPS,
		hips_pos + Vector3(0.0, pelvis_h * 0.46, 0.0),
		Vector2(m.waist_width * 1.03, m.torso_depth * 0.94),
		Vector2(m.waist_width * 1.01, m.torso_depth * 0.92),
		0.052 * m.h_scale,
		trim,
		0.92,
		0.24
	)
	# Pelvis shorts body
	_add_tapered_prism(
		BONE_HIPS,
		hips_pos - Vector3(0.0, 0.015 * m.h_scale, 0.0),
		Vector2(m.waist_width * 1.12, m.torso_depth * 1.02),
		Vector2(m.waist_width * 1.02, m.torso_depth * 0.93),
		pelvis_h,
		shorts_c,
		0.78,
		0.24
	)


func _build_neck_and_head(
	m: RigMetrics,
	skin_c: Color,
	hair_c: Color,
	trim_c: Color,
	hair_style: StringName,
	acc_flags: Dictionary[String, bool]
) -> void:
	var neck_pos: Vector3 = m.joint_rest_globals[BONE_NECK]
	var head_pos: Vector3 = m.joint_rest_globals[BONE_HEAD]
	var neck_h: float = maxf(0.07, head_pos.y - neck_pos.y + 0.025 * m.h_scale)
	var neck_r: float = 0.095 * m.h_scale * m.limb_scale

	# Neck cylinder/prism
	_add_tapered_prism(
		BONE_NECK,
		neck_pos + Vector3(0.0, neck_h * 0.45, 0.0),
		Vector2(neck_r * 1.15, neck_r * 1.10),
		Vector2(neck_r, neck_r),
		neck_h,
		skin_c.lerp(Color("#1a1410"), 0.08),
		0.76,
		0.30
	)

	# Stylized 1.3x sculpted head: upper cranium + tapered athletic jawline (facing -Z)
	var cranium_h: float = m.head_h * 0.62
	var jaw_h: float = m.head_h * 0.42
	var jaw_center: Vector3 = head_pos + Vector3(0.0, jaw_h * 0.48, -m.head_d * 0.03)
	var cranium_center: Vector3 = head_pos + Vector3(0.0, jaw_h * 0.85 + cranium_h * 0.50, 0.0)

	# Jawline & chin taper
	_add_tapered_prism(
		BONE_HEAD,
		jaw_center,
		Vector2(m.head_w * 0.72, m.head_d * 0.78),
		Vector2(m.head_w * 0.98, m.head_d * 0.96),
		jaw_h,
		skin_c,
		0.84,
		0.28
	)
	# Upper cranium
	_add_tapered_prism(
		BONE_HEAD,
		cranium_center,
		Vector2(m.head_w, m.head_d),
		Vector2(m.head_w * 0.92, m.head_d * 0.94),
		cranium_h,
		skin_c,
		0.92,
		0.30
	)

	var face_z: float = -m.head_d * 0.49
	var eye_y: float = head_pos.y + m.head_h * 0.54
	var eye_x: float = m.head_w * 0.21

	# Surface-mounted facial details suppress inner outline so zero 1px black speckles clutter the face!
	_suppress_outline = true
	var brow_c: Color = Color("#12100f") if skin_c.get_luminance() < 0.14 else hair_c
	# Brow ridge (adds crisp low-poly sports sculpture)
	_add_skinned_box(
		BONE_HEAD,
		Vector3(0.0, eye_y + m.head_h * 0.095, face_z - 0.006),
		Vector3(m.head_w * 0.72, m.head_h * 0.075, 0.024),
		skin_c.lerp(Color.WHITE, 0.09)
	)
	# Expressive eyebrows & crisp eyes + sclera glint
	for side: int in [-1, 1]:
		_add_skinned_box(
			BONE_HEAD,
			Vector3(float(side) * eye_x, eye_y + m.head_h * 0.098, face_z - 0.015),
			Vector3(m.head_w * 0.22, m.head_h * 0.036, 0.014),
			brow_c,
			Vector3(0.0, 0.0, float(side) * -0.06)
		)
		# Clean sclera eye plate + crisp dark iris/pupil
		_add_skinned_box(
			BONE_HEAD,
			Vector3(float(side) * eye_x, eye_y, face_z - 0.008),
			Vector3(m.head_w * 0.16, m.head_h * 0.072, 0.012),
			Color("#f8fafc")
		)
		_add_skinned_box(
			BONE_HEAD,
			Vector3(float(side) * eye_x - float(side) * 0.004, eye_y - 0.002, face_z - 0.014),
			Vector3(m.head_w * 0.095, m.head_h * 0.064, 0.010),
			Color("#13151b")
		)
	# Sculpted nose bridge + mouth line
	_add_skinned_box(
		BONE_HEAD,
		Vector3(0.0, eye_y - m.head_h * 0.085, face_z - 0.020),
		Vector3(m.head_w * 0.13, m.head_h * 0.15, 0.038),
		skin_c.lerp(Color.WHITE, 0.10),
		Vector3(-0.18, 0.0, 0.0)
	)
	_add_skinned_box(
		BONE_HEAD,
		Vector3(0.0, head_pos.y + m.head_h * 0.24, face_z - 0.005),
		Vector3(m.head_w * 0.27, m.head_h * 0.030, 0.012),
		skin_c.lerp(Color("#1a0e0a"), 0.42)
	)
	_suppress_outline = false

	# Sculpted ears keep clean silhouette outline
	for side: int in [-1, 1]:
		_add_skinned_box(
			BONE_HEAD,
			Vector3(float(side) * (m.head_w * 0.51), eye_y - m.head_h * 0.04, 0.01),
			Vector3(0.036, m.head_h * 0.20, 0.055),
			skin_c.lerp(Color("#1a1410"), 0.08)
		)

	# Optional athletic headband (from accessories OR headband_fro hair style)
	var has_headband: bool = acc_flags.get("headband", false) or hair_style == &"headband_fro"
	if has_headband:
		var hb_color: Color = Color("#f8fafc") if acc_flags.get("white_headband", false) else trim_c
		_add_tapered_prism(
			BONE_HEAD,
			Vector3(0.0, head_pos.y + m.head_h * 0.74, 0.0),
			Vector2(m.head_w * 1.07, m.head_d * 1.07),
			Vector2(m.head_w * 1.06, m.head_d * 1.06),
			m.head_h * 0.14,
			hb_color,
			0.94,
			0.28
		)

	# Build one of the 12 canonical procedural hair/headwear styles
	_build_hair_style(m, head_pos, hair_style, hair_c, trim_c)


func _build_hair_style(
	m: RigMetrics,
	head_pos: Vector3,
	style: StringName,
	hair_c: Color,
	trim_c: Color
) -> void:
	var top_y: float = head_pos.y + m.head_h * 0.94
	var hw: float = m.head_w
	var hh: float = m.head_h
	var hd: float = m.head_d

	match style:
		&"bald_clean":
			# Subtle clean cranium crown bevel — zero hair block
			_add_poly_dome(BONE_HEAD, Vector3(0.0, top_y - hh * 0.06, 0.0), Vector3(hw * 0.45, hh * 0.13, hd * 0.46), Color(1, 1, 1, 0), 2, 8, true)
			return
		&"buzz_cut":
			# Ultra-clean close-cropped hairline cap
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.04, 0.008),
				Vector2(hw * 1.03, hd * 1.03),
				Vector2(hw * 0.92, hd * 0.94),
				hh * 0.24,
				hair_c,
				0.92,
				0.30
			)
		&"short_fade":
			# Tapered fade sides + crisp flat-topped athletic crown
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.02, 0.006),
				Vector2(hw * 1.03, hd * 1.03),
				Vector2(hw * 0.98, hd * 0.99),
				hh * 0.22,
				hair_c.lerp(Color("#44403c"), 0.18),
				0.90,
				0.28
			)
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.13, -0.005),
				Vector2(hw * 0.98, hd * 0.99),
				Vector2(hw * 0.92, hd * 0.92),
				hh * 0.15,
				hair_c,
				0.94,
				0.24
			)
		&"high_top":
			# Iconic tall sculpted 90s box high-top fade
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.22, 0.0),
				Vector2(hw * 0.94, hd * 0.96),
				Vector2(hw * 1.04, hd * 1.02),
				hh * 0.44,
				hair_c,
				0.88,
				0.18
			)
		&"cornrows":
			# 5 distinct sculpted braided rows running front-to-back across crown
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.05, 0.01),
				Vector2(hw * 1.01, hd * 1.01),
				Vector2(hw * 0.94, hd * 0.95),
				hh * 0.14,
				hair_c.lerp(Color("#3a322c"), 0.25),
				0.92,
				0.28
			)
			for row_i: int in range(5):
				var rx: float = (-0.36 + float(row_i) * 0.18) * hw
				var arch_y: float = (1.0 - absf(float(row_i) - 2.0) * 0.16) * hh * 0.08
				_add_skinned_box(
					BONE_HEAD,
					Vector3(rx, top_y + arch_y, 0.02),
					Vector3(hw * 0.11, hh * 0.11, hd * 1.06),
					hair_c
				)
				# Braided back tail hanging behind skull
				_add_skinned_box(
					BONE_HEAD,
					Vector3(rx, head_pos.y + hh * 0.56, hd * 0.52),
					Vector3(hw * 0.09, hh * 0.42, 0.045),
					hair_c,
					Vector3(0.18, 0.0, 0.0),
					0.82
				)
		&"dreads_tied":
			# Textured crown + accent tie band + cascading tied dreadlock bundle
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.04, 0.01),
				Vector2(hw * 1.05, hd * 1.04),
				Vector2(hw * 0.96, hd * 0.96),
				hh * 0.24,
				hair_c,
				0.88,
				0.26
			)
			# Hair tie cuff at back-top
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.06, hd * 0.48),
				Vector3(hw * 0.46, hh * 0.11, 0.08),
				trim_c
			)
			# Cascading layered dread locks behind head
			for lock_i: int in range(5):
				var lx: float = (-0.28 + float(lock_i) * 0.14) * hw
				var lz_off: float = 0.04 if lock_i % 2 == 0 else -0.02
				_add_skinned_box(
					BONE_HEAD,
					Vector3(lx, head_pos.y + hh * 0.62, hd * 0.62 + lz_off),
					Vector3(hw * 0.11, hh * 0.58, 0.065),
					hair_c,
					Vector3(0.28, 0.0, (float(lock_i) - 2.0) * 0.06),
					0.78
				)
		&"afro_pick":
			# Voluminous faceted afro + iconic tilted afro pick comb tucked top-right
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.10, 0.015),
				Vector3(hw * 0.74, hh * 0.46, hd * 0.74),
				hair_c,
				3,
				10
			)
			# Afro pick handle + wide comb head (bold warm gold/ivory handle so Moose's signature pick pops!)
			var pick_c: Color = Color("#f7d674")
			_add_skinned_box(
				BONE_HEAD,
				Vector3(hw * 0.56, top_y + hh * 0.52, 0.02),
				Vector3(0.042, 0.14, 0.022),
				pick_c,
				Vector3(0.0, 0.0, -0.58)
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(hw * 0.72, top_y + hh * 0.64, 0.02),
				Vector3(0.105, 0.085, 0.026),
				pick_c.lerp(Color("#d97706"), 0.22),
				Vector3(0.0, 0.0, -0.58)
			)
		&"shaggy_mop":
			# Layered swooping bangs + shaggy side/back locks (Dante "Glass" Novak look)
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.04, 0.01),
				Vector3(hw * 0.62, hh * 0.30, hd * 0.62),
				hair_c,
				3,
				10
			)
			# Swept front bangs overhanging brow
			_add_skinned_box(
				BONE_HEAD,
				Vector3(-hw * 0.08, top_y - hh * 0.11, -hd * 0.42),
				Vector3(hw * 0.88, hh * 0.22, hd * 0.30),
				hair_c.lerp(Color.WHITE, 0.05),
				Vector3(-0.22, 0.0, 0.14),
				0.88
			)
			# Side & back shaggy fringe locks
			for side: int in [-1, 1]:
				_add_skinned_box(
					BONE_HEAD,
					Vector3(float(side) * hw * 0.50, head_pos.y + hh * 0.64, 0.05),
					Vector3(0.075, hh * 0.42, hd * 0.64),
					hair_c,
					Vector3(0.0, 0.0, float(side) * -0.10),
					0.84
				)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, head_pos.y + hh * 0.56, hd * 0.48),
				Vector3(hw * 0.96, hh * 0.46, 0.095),
				hair_c,
				Vector3(0.14, 0.0, 0.0),
				0.80
			)
		&"slick_back":
			# Sculpted swept-back wave crest + tapered sideburns (Soren Lindqvist look)
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.06, 0.04),
				Vector2(hw * 1.02, hd * 1.08),
				Vector2(hw * 0.88, hd * 0.96),
				hh * 0.26,
				hair_c,
				0.90,
				0.26
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.12, 0.09),
				Vector3(hw * 0.84, hh * 0.18, hd * 0.92),
				hair_c.lerp(Color.WHITE, 0.06),
				Vector3(-0.18, 0.0, 0.0)
			)
			for side: int in [-1, 1]:
				_add_skinned_box(
					BONE_HEAD,
					Vector3(float(side) * hw * 0.49, head_pos.y + hh * 0.68, 0.02),
					Vector3(0.042, hh * 0.34, hd * 0.70),
					hair_c
				)
		&"headband_fro":
			# Voluminous faceted afro puff rising above wide headband
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.14, 0.01),
				Vector3(hw * 0.72, hh * 0.44, hd * 0.70),
				hair_c,
				3,
				10
			)
		&"beanie_knit":
			# Folded ribbed cuff + dome knit crown
			var beanie_c: Color = trim_c.lerp(Color("#2a2d36"), 0.25)
			var cuff_c: Color = beanie_c.lerp(Color("#15161c"), 0.22)
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.10, 0.005),
				Vector2(hw * 1.12, hd * 1.12),
				Vector2(hw * 1.10, hd * 1.10),
				hh * 0.22,
				cuff_c,
				0.88,
				0.28
			)
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.04, 0.015),
				Vector3(hw * 0.56, hh * 0.36, hd * 0.58),
				beanie_c,
				3,
				10
			)
		&"snapback_cap":
			# Structured crown dome + flat forward visor brim + top button
			var cap_c: Color = Color("#242934")
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.02, 0.005),
				Vector2(hw * 1.09, hd * 1.09),
				Vector2(hw * 0.96, hd * 0.98),
				hh * 0.32,
				cap_c,
				0.90,
				0.30
			)
			# Flat snapback brim projecting forward (-Z)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.14, -hd * 0.66),
				Vector3(hw * 1.04, 0.026, hd * 0.56),
				trim_c,
				Vector3(0.06, 0.0, 0.0)
			)
			# Top button
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.16, 0.0),
				Vector3(0.036, 0.022, 0.036),
				trim_c
			)
		_:
			# Fallback to short_fade
			_build_hair_style(m, head_pos, &"short_fade", hair_c, trim_c)


func _build_arms(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	trim_c: Color,
	acc_flags: Dictionary[String, bool]
) -> void:
	var arm_r: float = 0.098 * m.h_scale * m.limb_scale
	var forearm_r: float = 0.084 * m.h_scale * m.limb_scale
	var sleeve_c: Color = Color("#1c1f28") if acc_flags.get("black_sleeve", false) else trim_c.lerp(primary, 0.25)

	for side_idx: int in range(2):
		var is_left: bool = side_idx == 0
		var sh_bone: int = BONE_SHOULDER_L if is_left else BONE_SHOULDER_R
		var el_bone: int = BONE_ELBOW_L if is_left else BONE_ELBOW_R
		var wr_bone: int = BONE_WRIST_L if is_left else BONE_WRIST_R
		var has_sleeve: bool = (
			acc_flags.get("double_sleeve", false)
			or (is_left and acc_flags.get("sleeve_l", false))
			or (not is_left and acc_flags.get("sleeve_r", false))
		)

		var sh_pos: Vector3 = m.joint_rest_globals[sh_bone]
		var el_pos: Vector3 = m.joint_rest_globals[el_bone]
		var wr_pos: Vector3 = m.joint_rest_globals[wr_bone]
		var inward_sign: float = 1.0 if is_left else -1.0

		# Inner shoulder socket bridge on spine + fuller deltoid cap on arm bone -> ZERO gap on any pose/build!
		_add_poly_dome(
			BONE_SPINE,
			sh_pos + Vector3(inward_sign * arm_r * 0.32, -0.005 * m.h_scale, 0.0),
			Vector3(arm_r * 0.80, arm_r * 0.76, arm_r * 0.78),
			skin_c,
			2,
			8
		)
		_add_poly_dome(
			sh_bone,
			sh_pos + Vector3(inward_sign * arm_r * 0.08, -0.008 * m.h_scale, 0.0),
			Vector3(arm_r * 0.84, arm_r * 0.80, arm_r * 0.84),
			skin_c,
			2,
			8
		)

		# Upper arm (shoulder -> elbow)
		var upper_c: Color = sleeve_c if has_sleeve else skin_c
		var upper_mid: Vector3 = (sh_pos + el_pos) * 0.5
		_add_tapered_prism(
			sh_bone,
			upper_mid,
			Vector2(arm_r * 0.88, arm_r * 0.88),
			Vector2(arm_r * 1.06, arm_r * 1.04),
			m.upper_arm_len * 1.04,
			upper_c,
			0.86,
			0.30
		)
		# Exposed upper deltoid skin above sleeve top if sleeved
		if has_sleeve:
			_add_tapered_prism(
				sh_bone,
				sh_pos + Vector3(0.0, -m.upper_arm_len * 0.14, 0.0),
				Vector2(arm_r * 1.02, arm_r * 1.02),
				Vector2(arm_r * 1.08, arm_r * 1.08),
				m.upper_arm_len * 0.28,
				skin_c,
				0.90,
				0.30
			)

		# Forearm (elbow -> wrist)
		var lower_c: Color = sleeve_c if has_sleeve else skin_c
		var lower_mid: Vector3 = (el_pos + wr_pos) * 0.5
		_add_tapered_prism(
			el_bone,
			lower_mid,
			Vector2(forearm_r * 0.74, forearm_r * 0.74),
			Vector2(forearm_r * 1.00, forearm_r * 1.00),
			m.forearm_len * 1.04,
			lower_c,
			0.86,
			0.30
		)

		# Wristband accent (if requested)
		if acc_flags.get("wristbands", false):
			_add_tapered_prism(
				el_bone,
				wr_pos + Vector3(0.0, 0.035 * m.h_scale, 0.0),
				Vector2(forearm_r * 0.88, forearm_r * 0.88),
				Vector2(forearm_r * 0.90, forearm_r * 0.90),
				0.06 * m.h_scale,
				trim_c,
				0.94,
				0.30
			)

		# Sculpted hand palm + thumb mitt on wrist bone
		var hand_h: float = 0.125 * m.h_scale
		_add_tapered_prism(
			wr_bone,
			wr_pos + Vector3(0.0, -hand_h * 0.45, 0.0),
			Vector2(0.072 * m.h_scale, 0.048 * m.h_scale),
			Vector2(0.082 * m.h_scale, 0.058 * m.h_scale),
			hand_h,
			skin_c,
			0.88,
			0.26
		)
		var thumb_dir: float = 1.0 if is_left else -1.0
		_add_skinned_box(
			wr_bone,
			wr_pos + Vector3(thumb_dir * 0.036 * m.h_scale, -hand_h * 0.35, -0.025 * m.h_scale),
			Vector3(0.028 * m.h_scale, 0.056 * m.h_scale, 0.032 * m.h_scale),
			skin_c,
			Vector3(0.25, 0.0, thumb_dir * -0.35)
		)


func _build_legs_and_sneakers(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	trim_c: Color,
	acc_flags: Dictionary[String, bool]
) -> void:
	var shorts_c: Color = primary.lerp(Color("#12141a"), 0.08)
	var thigh_r: float = 0.145 * m.h_scale * m.limb_scale
	var calf_r: float = 0.105 * m.h_scale * m.limb_scale

	var has_knee_pads: bool = acc_flags.get("knee_pads", false)
	var has_calf_sleeves: bool = acc_flags.get("calf_sleeves", false)
	var mismatched_socks: bool = acc_flags.get("mismatched_socks", false)
	var yellow_kicks: bool = acc_flags.get("yellow_kicks", false)
	var neon_kicks: bool = acc_flags.get("neon_kicks", false)
	var chalk_ink_kicks: bool = acc_flags.get("chalk_ink_kicks", false)
	var crimson_kicks: bool = acc_flags.get("crimson_kicks", false)
	var midnight_volt_kicks: bool = acc_flags.get("midnight_volt_kicks", false)

	for side_idx: int in range(2):
		var is_left: bool = side_idx == 0
		var hip_bone: int = BONE_HIP_L if is_left else BONE_HIP_R
		var knee_bone: int = BONE_KNEE_L if is_left else BONE_KNEE_R
		var ankle_bone: int = BONE_ANKLE_L if is_left else BONE_ANKLE_R

		var hip_pos: Vector3 = m.joint_rest_globals[hip_bone]
		var knee_pos: Vector3 = m.joint_rest_globals[knee_bone]
		var ankle_pos: Vector3 = m.joint_rest_globals[ankle_bone]

		# Baggy basketball shorts leg overlapping top of knee (signature hoops silhouette!)
		var shorts_len: float = m.thigh_len * 0.94
		var shorts_mid: Vector3 = hip_pos + Vector3(0.0, -shorts_len * 0.46, 0.0)
		_add_tapered_prism(
			hip_bone,
			shorts_mid,
			Vector2(thigh_r * 1.24, thigh_r * 1.26),
			Vector2(thigh_r * 1.16, thigh_r * 1.18),
			shorts_len,
			shorts_c,
			0.78,
			0.24
		)
		# Shorts hem & outer side stripe accent (surface trim -> suppress inner outline)
		var side_sign: float = -1.0 if is_left else 1.0
		_suppress_outline = true
		_add_skinned_box(
			hip_bone,
			shorts_mid + Vector3(side_sign * thigh_r * 0.61, 0.0, 0.0),
			Vector3(0.025 * m.h_scale, shorts_len * 0.94, thigh_r * 0.36),
			trim_c
		)
		_suppress_outline = false
		_add_tapered_prism(
			hip_bone,
			hip_pos + Vector3(0.0, -shorts_len * 0.92, 0.0),
			Vector2(thigh_r * 1.26, thigh_r * 1.28),
			Vector2(thigh_r * 1.24, thigh_r * 1.26),
			0.036 * m.h_scale,
			trim_c,
			0.92,
			0.24
		)

		# Lower leg (calf + sock + optional knee pad / calf sleeve)
		var calf_mid: Vector3 = (knee_pos + ankle_pos) * 0.5
		var calf_c: Color = Color("#f4f6f8") if has_calf_sleeves else skin_c
		_add_tapered_prism(
			knee_bone,
			calf_mid + Vector3(0.0, 0.02 * m.h_scale, 0.0),
			Vector2(calf_r * 0.80, calf_r * 0.82),
			Vector2(calf_r * 1.12, calf_r * 1.14),
			m.shin_len * 0.96,
			calf_c,
			0.86,
			0.30
		)

		# Knee pad (e.g. Andre "Anvil" Thorne's black knee pads)
		if has_knee_pads:
			_add_tapered_prism(
				knee_bone,
				knee_pos + Vector3(0.0, -0.02 * m.h_scale, -0.01 * m.h_scale),
				Vector2(calf_r * 1.22, calf_r * 1.26),
				Vector2(calf_r * 1.24, calf_r * 1.28),
				0.135 * m.h_scale,
				Color("#1c1f28"),
				0.84,
				0.28
			)

		# Athletic crew socks (mismatched height & color stripe if mismatched_socks enabled!)
		var sock_h: float = m.shin_len * (0.46 if (mismatched_socks and is_left) else 0.34)
		var sock_c: Color = trim_c if (mismatched_socks and not is_left) else Color("#f1f5f9")
		var stripe_c: Color = primary if (mismatched_socks and not is_left) else trim_c
		_add_tapered_prism(
			knee_bone,
			ankle_pos + Vector3(0.0, sock_h * 0.50, 0.0),
			Vector2(calf_r * 0.88, calf_r * 0.90),
			Vector2(calf_r * 0.98, calf_r * 1.00),
			sock_h,
			sock_c,
			0.88,
			0.30
		)
		_add_tapered_prism(
			knee_bone,
			ankle_pos + Vector3(0.0, sock_h * 0.84, 0.0),
			Vector2(calf_r * 1.01, calf_r * 1.03),
			Vector2(calf_r * 1.02, calf_r * 1.04),
			0.028 * m.h_scale,
			stripe_c,
			0.94,
			0.30
		)

		# Sculpted Two-Tone High-Top Sneakers grounded cleanly at Y = 0.0!
		var shoe_upper: Color = primary.lerp(Color("#f8fafc"), 0.15)
		var shoe_accent: Color = trim_c
		if yellow_kicks:
			shoe_upper = Color("#facc15")
			shoe_accent = Color("#1e2029")
		elif neon_kicks:
			shoe_upper = Color("#22d3ee") if is_left else Color("#f43f5e")
			shoe_accent = Color("#fde047")
		elif chalk_ink_kicks:
			shoe_upper = Color("#f4f1ea")
			shoe_accent = Color("#131720")
		elif crimson_kicks:
			shoe_upper = Color("#ce1141")
			shoe_accent = Color("#f4f1ea")
		elif midnight_volt_kicks:
			shoe_upper = Color("#1c2230")
			shoe_accent = Color("#a3e635")
		_build_high_top_sneaker(ankle_bone, ankle_pos, m.h_scale, shoe_upper, shoe_accent)


func _build_high_top_sneaker(
	ankle_bone: int,
	ankle_pos: Vector3,
	h_scale: float,
	upper_c: Color,
	accent_c: Color
) -> void:
	var sole_y: float = 0.019 * h_scale
	var foot_w: float = 0.125 * h_scale
	var foot_l: float = 0.295 * h_scale
	var foot_z_off: float = -0.055 * h_scale # Toes point toward -Z (forward)
	var base_xz: Vector3 = Vector3(ankle_pos.x, 0.0, ankle_pos.z)

	# 1) Crisp white rubber midsole grounded cleanly on floor Y = 0.0
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, sole_y, foot_z_off),
		Vector2(foot_w * 1.04, foot_l * 1.03),
		Vector2(foot_w * 1.00, foot_l * 1.00),
		0.038 * h_scale,
		Color("#f4f6f8"),
		0.72,
		0.24
	)
	# 2) Sculpted upper vamp + rounded toebox
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.062 * h_scale, foot_z_off + 0.008 * h_scale),
		Vector2(foot_w * 0.98, foot_l * 0.96),
		Vector2(foot_w * 0.84, foot_l * 0.74),
		0.056 * h_scale,
		upper_c,
		0.86,
		0.28
	)
	# 3) High-top padded ankle collar
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.112 * h_scale, 0.012 * h_scale),
		Vector2(foot_w * 0.92, foot_l * 0.44),
		Vector2(foot_w * 0.86, foot_l * 0.40),
		0.068 * h_scale,
		upper_c.lerp(Color.WHITE, 0.08),
		0.90,
		0.28
	)
	# 4) Contrasting accent heel counter + tongue + side swoosh stripe
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.068 * h_scale, foot_z_off + foot_l * 0.42),
		Vector3(foot_w * 1.02, 0.065 * h_scale, 0.065 * h_scale),
		accent_c
	)
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.118 * h_scale, foot_z_off - 0.012 * h_scale),
		Vector3(foot_w * 0.64, 0.068 * h_scale, 0.036 * h_scale),
		accent_c,
		Vector3(-0.26, 0.0, 0.0)
	)
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.058 * h_scale, foot_z_off - 0.015 * h_scale),
		Vector3(foot_w * 1.03, 0.024 * h_scale, foot_l * 0.56),
		accent_c
	)


func _add_tapered_prism(
	bone_idx: int,
	center: Vector3,
	bottom_size: Vector2,
	top_size: Vector2,
	height: float,
	color: Color,
	bottom_ao: float = 0.88,
	bevel_ratio: float = 0.25
) -> void:
	# 8-sided chamfered rectangular prism (athletic rounded-low-poly look, not sharp Minecraft cubes!)
	var half_h: float = height * 0.5
	var b: float = clampf(bevel_ratio, 0.05, 0.42)
	var b_pts: PackedVector2Array = _octagon_ring(bottom_size.x * 0.5, bottom_size.y * 0.5, b)
	var t_pts: PackedVector2Array = _octagon_ring(top_size.x * 0.5, top_size.y * 0.5, b)

	var top_c: Color = color
	var bot_c: Color = MeshBuilder.tint_ao(color, bottom_ao)
	var top_center: Vector3 = center + Vector3(0.0, half_h, 0.0)
	var bot_center: Vector3 = center + Vector3(0.0, -half_h, 0.0)

	for i: int in range(8):
		var next_i: int = (i + 1) % 8
		var p_b0: Vector3 = center + Vector3(b_pts[i].x, -half_h, b_pts[i].y)
		var p_b1: Vector3 = center + Vector3(b_pts[next_i].x, -half_h, b_pts[next_i].y)
		var p_t0: Vector3 = center + Vector3(t_pts[i].x, half_h, t_pts[i].y)
		var p_t1: Vector3 = center + Vector3(t_pts[next_i].x, half_h, t_pts[next_i].y)

		var n_b0: Vector3 = (p_b0 - center).normalized()
		var n_b1: Vector3 = (p_b1 - center).normalized()
		var n_t0: Vector3 = (p_t0 - center).normalized()
		var n_t1: Vector3 = (p_t1 - center).normalized()

		# CW outward side quad
		_emit_skinned_quad(bone_idx, p_b1, p_t1, p_t0, p_b0, bot_c, top_c, top_c, bot_c, n_b1, n_t1, n_t0, n_b0)
		# Top cap (+Y)
		_emit_skinned_tri(bone_idx, top_center, p_t0, p_t1, top_c, top_c, top_c, Vector3.UP, n_t0, n_t1)
		# Bottom cap (-Y)
		_emit_skinned_tri(bone_idx, bot_center, p_b1, p_b0, bot_c, bot_c, bot_c, Vector3.DOWN, n_b1, n_b0)


func _add_poly_dome(
	bone_idx: int,
	center: Vector3,
	radii: Vector3,
	color: Color,
	rings: int = 3,
	segs: int = 8,
	skip_emit: bool = false
) -> void:
	if skip_emit:
		return
	var r_cnt: int = clampi(rings, 2, 6)
	var s_cnt: int = clampi(segs, 6, 14)

	for r: int in range(r_cnt):
		var phi0: float = -PI * 0.5 + PI * float(r) / float(r_cnt)
		var phi1: float = -PI * 0.5 + PI * float(r + 1) / float(r_cnt)
		var c0: Color = MeshBuilder.tint_ao(color, lerpf(0.82, 1.0, float(r) / float(r_cnt)))
		var c1: Color = MeshBuilder.tint_ao(color, lerpf(0.82, 1.0, float(r + 1) / float(r_cnt)))

		for s: int in range(s_cnt):
			var th0: float = TAU * float(s) / float(s_cnt)
			var th1: float = TAU * float((s + 1) % s_cnt) / float(s_cnt)

			var n00: Vector3 = Vector3(cos(phi0) * cos(th0), sin(phi0), cos(phi0) * sin(th0))
			var n01: Vector3 = Vector3(cos(phi0) * cos(th1), sin(phi0), cos(phi0) * sin(th1))
			var n10: Vector3 = Vector3(cos(phi1) * cos(th0), sin(phi1), cos(phi1) * sin(th0))
			var n11: Vector3 = Vector3(cos(phi1) * cos(th1), sin(phi1), cos(phi1) * sin(th1))

			var p00: Vector3 = center + n00 * radii
			var p01: Vector3 = center + n01 * radii
			var p10: Vector3 = center + n10 * radii
			var p11: Vector3 = center + n11 * radii

			if r == 0:
				_emit_skinned_tri(bone_idx, p00, p11, p10, c0, c1, c1, n00, n11, n10)
			elif r == r_cnt - 1:
				_emit_skinned_tri(bone_idx, p10, p00, p01, c1, c0, c0, n10, n00, n01)
			else:
				_emit_skinned_quad(bone_idx, p01, p11, p10, p00, c0, c1, c1, c0, n01, n11, n10, n00)


func _add_skinned_box(
	bone_idx: int,
	center: Vector3,
	size: Vector3,
	color: Color,
	rot_euler: Vector3 = Vector3.ZERO,
	bottom_ao: float = 0.92
) -> void:
	var h: Vector3 = size * 0.5
	if h.x <= 0.0 or h.y <= 0.0 or h.z <= 0.0:
		return
	var basis: Basis = Basis.from_euler(rot_euler)
	var xf: Transform3D = Transform3D(basis, center)
	var locals: PackedVector3Array = [
		Vector3(-h.x, -h.y, -h.z),
		Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z),
		Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z),
		Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z),
		Vector3(-h.x, h.y, h.z),
	]
	var pts: PackedVector3Array = PackedVector3Array()
	var nrms: PackedVector3Array = PackedVector3Array()
	var cols: PackedColorArray = PackedColorArray()
	pts.resize(8)
	nrms.resize(8)
	cols.resize(8)
	var bot_c: Color = MeshBuilder.tint_ao(color, bottom_ao)
	for i: int in range(8):
		var lc: Vector3 = locals[i]
		pts[i] = xf * lc
		nrms[i] = (basis * Vector3(signf(lc.x), signf(lc.y), signf(lc.z)).normalized()).normalized()
		cols[i] = color if lc.y > 0.0 else bot_c

	# Outward CW winding matching Godot 4
	_emit_indexed_quad(bone_idx, pts, cols, nrms, 4, 7, 6, 5) # +Z
	_emit_indexed_quad(bone_idx, pts, cols, nrms, 1, 2, 3, 0) # -Z
	_emit_indexed_quad(bone_idx, pts, cols, nrms, 5, 6, 2, 1) # +X
	_emit_indexed_quad(bone_idx, pts, cols, nrms, 0, 3, 7, 4) # -X
	_emit_indexed_quad(bone_idx, pts, cols, nrms, 3, 2, 6, 7) # +Y
	_emit_indexed_quad(bone_idx, pts, cols, nrms, 0, 4, 5, 1) # -Y


func _emit_indexed_quad(
	bone_idx: int,
	pts: PackedVector3Array,
	cols: PackedColorArray,
	nrms: PackedVector3Array,
	i0: int,
	i1: int,
	i2: int,
	i3: int
) -> void:
	_emit_skinned_quad(bone_idx, pts[i0], pts[i1], pts[i2], pts[i3], cols[i0], cols[i1], cols[i2], cols[i3], nrms[i0], nrms[i1], nrms[i2], nrms[i3])


func _emit_skinned_quad(
	bone_idx: int,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	n3: Vector3
) -> void:
	_emit_skinned_tri(bone_idx, p0, p1, p2, c0, c1, c2, n0, n1, n2)
	_emit_skinned_tri(bone_idx, p0, p2, p3, c0, c2, c3, n0, n2, n3)


func _emit_skinned_tri(
	bone_idx: int,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3
) -> void:
	if _triangle_count >= MAX_TRIANGLES:
		return
	var e1: Vector3 = p1 - p0
	var e2: Vector3 = p2 - p0
	if e2.cross(e1).length_squared() <= 1e-10:
		return
	var bones: PackedInt32Array = PackedInt32Array([bone_idx, 0, 0, 0])
	var weights: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 0.0, 0.0])

	_emit_skinned_vert(p0, n0, c0, bones, weights)
	_emit_skinned_vert(p1, n1, c1, bones, weights)
	_emit_skinned_vert(p2, n2, c2, bones, weights)
	_triangle_count += 1


func _emit_skinned_vert(
	pos: Vector3,
	smooth_normal: Vector3,
	color: Color,
	bones: PackedInt32Array,
	weights: PackedFloat32Array
) -> void:
	var n: Vector3 = smooth_normal.normalized() if smooth_normal.length_squared() > 1e-6 else Vector3.UP
	_st.set_normal(n)
	_st.set_uv(Vector2(1.0 if _suppress_outline else 0.0, 0.0))
	_st.set_color(color)
	_st.set_bones(bones)
	_st.set_weights(weights)
	_st.add_vertex(pos)


static func _stylize_skin_for_toon(raw_skin: Color) -> Color:
	# Preserves all 10 skin tones (S1..S10) distinctly while ensuring darkest swatches (S9/S10)
	# keep warm readable low-poly facial & limb facet shading under the 3-step toon ramp.
	# Note: Color.get_luminance() operates on sRGB channels (S10=#3A2116 -> ~0.146).
	var luma: float = raw_skin.get_luminance()
	if luma < 0.24:
		var lift_t: float = clampf((0.24 - luma) / 0.14, 0.0, 1.0) * 0.42
		return raw_skin.lerp(Color("#8c5c42"), lift_t)
	return raw_skin


static func _octagon_ring(hx: float, hz: float, bevel: float) -> PackedVector2Array:
	var bx: float = hx * (1.0 - bevel)
	var bz: float = hz * (1.0 - bevel)
	# Angles sweep CW from +X toward +Z matching cylinder/prism convention
	return PackedVector2Array([
		Vector2(hx, -bz),
		Vector2(hx, bz),
		Vector2(bx, hz),
		Vector2(-bx, hz),
		Vector2(-hx, bz),
		Vector2(-hx, -bz),
		Vector2(-bx, -hz),
		Vector2(bx, -hz),
	])


static func _pick_hair_color(player: PlayerData) -> Color:
	# Narrative Bible character-aware hair tint (e.g. Soren Lindqvist blonde, Dante chestnut, etc.)
	if player.player_id == &"NPC_24":
		return Color("#d9b46c")
	if player.player_id == &"NPC_21":
		return Color("#4e3624")
	if player.skin_swatch_idx <= 1:
		return Color("#5c432d")
	return Color("#1d1a18")


static func _parse_accessories(accessories: PackedStringArray) -> Dictionary[String, bool]:
	var flags: Dictionary[String, bool] = {}
	for raw: String in accessories:
		var token: String = raw.strip_edges().to_lower()
		if token.contains("double_sleeve") or token.contains("double arm sleeve"):
			flags["double_sleeve"] = true
		elif token.contains("left") and token.contains("sleeve"):
			flags["sleeve_l"] = true
		elif token.contains("right") and token.contains("sleeve"):
			flags["sleeve_r"] = true
		elif token.contains("calf"):
			flags["calf_sleeves"] = true
		elif token.contains("sleeve"):
			flags["sleeve_r"] = true
		if token.contains("black") and token.contains("sleeve"):
			flags["black_sleeve"] = true
		if token.contains("headband") or token.contains("sweatband"):
			flags["headband"] = true
			if token.contains("white"):
				flags["white_headband"] = true
		if token.contains("knee"):
			flags["knee_pads"] = true
		if token.contains("wristband"):
			flags["wristbands"] = true
		if token.contains("mismatched") and token.contains("sock"):
			flags["mismatched_socks"] = true
		if token.contains("yellow") and (token.contains("kick") or token.contains("shoe")):
			flags["yellow_kicks"] = true
		if token.contains("neon") and (token.contains("kick") or token.contains("shoe")):
			flags["neon_kicks"] = true
		if token.contains("chalk_ink"):
			flags["chalk_ink_kicks"] = true
		if token.contains("crimson") and (token.contains("kick") or token.contains("shoe")):
			flags["crimson_kicks"] = true
		if token.contains("midnight_volt"):
			flags["midnight_volt_kicks"] = true
	return flags


static func _extract_jersey_last_name(player: PlayerData) -> String:
	var full: String = player.display_name.strip_edges()
	if full.is_empty():
		return player.nickname.to_upper() if not player.nickname.is_empty() else "KEY"
	var parts: PackedStringArray = full.split(" ", false)
	return parts[parts.size() - 1].to_upper()
