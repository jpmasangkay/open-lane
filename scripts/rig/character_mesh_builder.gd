class_name CharacterMeshBuilder
extends RefCounted
## Style A Smooth-Skinned 1.0x Realistic Athletic Basketball Character Mesh Generator.
## Builds a SINGLE continuous smooth-weighted ArrayMesh driven by a 17-bone internal Skeleton3D:
## - Continuous 10-12 sided lofted athletic anatomy with smooth vertex normals (zero boxy seams).
## - Smooth 2-bone vertex weight blending across ALL anatomical bend zones:
##     hips <-> spine <-> chest <-> neck <-> head
##     chest <-> shoulder <-> elbow <-> wrist
##     hips <-> hip <-> knee <-> ankle
## - Realistic 1.0x athletic proportions (height 1.75m-2.18m, weight 155-285 lb, SLIM/AVG/HEAVY,
##   -6"..+6" wingspan, all 10 skin swatches, all 12 canonical hair styles, accessories, 6 kicks,
##   and flush chest-mounted 5x7 jersey numbers/names) in <= 3 draw calls per player (zero outlines).

const BONE_HIPS: int = 0
const BONE_SPINE: int = 1
const BONE_CHEST: int = 2
const BONE_NECK: int = 3
const BONE_HEAD: int = 4
const BONE_SHOULDER_L: int = 5
const BONE_ELBOW_L: int = 6
const BONE_WRIST_L: int = 7
const BONE_SHOULDER_R: int = 8
const BONE_ELBOW_R: int = 9
const BONE_WRIST_R: int = 10
const BONE_HIP_L: int = 11
const BONE_KNEE_L: int = 12
const BONE_ANKLE_L: int = 13
const BONE_HIP_R: int = 14
const BONE_KNEE_R: int = 15
const BONE_ANKLE_R: int = 16

const MAX_TRIANGLES: int = 8000
const TORSO_BEVEL_RATIO: float = 0.22
const TORSO_WAIST_DEPTH_RATIO: float = 0.85
const CHEST_SPLIT_FRAC: float = 0.28
const JERSEY_GLYPH_SURFACE_OFFSET_M: float = 0.008
const FRONT_NUMBER_HEIGHT_FRAC: float = 0.50
const BACK_NUMBER_HEIGHT_FRAC: float = 0.43
const BACK_NAME_HEIGHT_FRAC: float = 0.74

var _st: SurfaceTool = SurfaceTool.new()
var _triangle_count: int = 0


class RigMetrics extends RefCounted:
	var h_scale: float = 1.0
	var girth: float = 1.0
	var arm_scale: float = 1.0
	var hip_y: float = 1.00
	var spine_y: float = 1.08
	var chest_y: float = 1.23
	var chest_local_y: float = 0.15
	var shoulder_y: float = 1.54
	var neck_y: float = 1.61
	var head_y: float = 1.69
	var ankle_y: float = 0.092
	var thigh_len: float = 0.46
	var shin_len: float = 0.44
	var torso_h: float = 0.52
	var shoulder_x: float = 0.24
	var hip_x: float = 0.12
	var upper_arm_len: float = 0.33
	var forearm_len: float = 0.30
	var chest_width: float = 0.43
	var waist_width: float = 0.30
	var torso_depth: float = 0.224
	var head_w: float = 0.168
	var head_h: float = 0.228
	var head_d: float = 0.204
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

	# Realistic athletic basketball legs relative to a taut V-tapered torso
	m.ankle_y = 0.092 * m.h_scale
	m.hip_y = body.hip_height_ratio * h
	var leg_span: float = maxf(0.45, m.hip_y - m.ankle_y)
	m.thigh_len = leg_span * 0.515
	m.shin_len = leg_span * 0.485

	m.spine_y = m.hip_y + 0.044 * h
	m.torso_h = body.torso_length_ratio * h
	m.chest_local_y = m.torso_h * CHEST_SPLIT_FRAC
	m.chest_y = m.spine_y + m.chest_local_y
	m.shoulder_y = m.spine_y + m.torso_h * 0.86
	m.neck_y = m.spine_y + m.torso_h
	var neck_h: float = 0.046 * h
	m.head_y = m.neck_y + neck_h

	# Athletic V-taper: sculpted shoulders tapering smoothly into a trim waist
	var span_shoulder_boost: float = 1.0 + float(player.wingspan_delta_in) * 0.008
	m.chest_width = body.shoulder_width_m * 0.94 * m.h_scale * body.torso_width_scale * m.girth
	m.waist_width = m.chest_width * 0.68
	m.torso_depth = 0.224 * m.h_scale * body.torso_depth_scale * m.girth
	m.shoulder_x = (m.chest_width * 0.47 + 0.032 * m.h_scale * m.limb_scale) * span_shoulder_boost
	m.hip_x = m.waist_width * 0.41

	m.upper_arm_len = body.upper_arm_length_ratio * h * m.arm_scale
	m.forearm_len = body.forearm_length_ratio * h * m.arm_scale

	# Realistic 1.0x athletic basketball head proportions (~1/8.3 of 1.90m stature, anatomical oval skull)
	var head_factor: float = clampf(player.head_scale / BodyTypeData.DEFAULT_HEAD_SCALE, 0.85, 1.45)
	var head_base_scale: float = lerpf(1.0, m.h_scale, 0.55) * head_factor
	m.head_w = 0.168 * head_base_scale
	m.head_h = 0.228 * head_base_scale
	m.head_d = 0.204 * head_base_scale

	# Exact 17-joint local & global rest positions matching BodyTypeData.JOINT_NAMES order
	m.joint_rest_locals = [
		Vector3(0.0, m.hip_y, 0.0),                            # 0: hips
		Vector3(0.0, m.spine_y - m.hip_y, 0.0),                # 1: spine (waist / lower torso)
		Vector3(0.0, m.chest_y - m.spine_y, 0.0),              # 2: chest (upper ribcage / shoulders)
		Vector3(0.0, m.neck_y - m.chest_y, 0.0),               # 3: neck
		Vector3(0.0, neck_h, 0.0),                             # 4: head
		Vector3(-m.shoulder_x, m.shoulder_y - m.chest_y, 0.0), # 5: shoulder_l
		Vector3(0.0, -m.upper_arm_len, 0.0),                   # 6: elbow_l
		Vector3(0.0, -m.forearm_len, 0.0),                     # 7: wrist_l
		Vector3(m.shoulder_x, m.shoulder_y - m.chest_y, 0.0),  # 8: shoulder_r
		Vector3(0.0, -m.upper_arm_len, 0.0),                   # 9: elbow_r
		Vector3(0.0, -m.forearm_len, 0.0),                     # 10: wrist_r
		Vector3(-m.hip_x, -0.018 * m.h_scale, 0.0),            # 11: hip_l
		Vector3(0.0, -m.thigh_len, 0.0),                       # 12: knee_l
		Vector3(0.0, -m.shin_len, 0.0),                        # 13: ankle_l
		Vector3(m.hip_x, -0.018 * m.h_scale, 0.0),             # 14: hip_r
		Vector3(0.0, -m.thigh_len, 0.0),                       # 15: knee_r
		Vector3(0.0, -m.shin_len, 0.0),                        # 16: ankle_r
	]

	var parents: PackedInt32Array = get_bone_parents()
	m.joint_rest_globals.resize(BodyTypeData.JOINT_COUNT)
	for i: int in range(BodyTypeData.JOINT_COUNT):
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
		1,  # 2: chest
		2,  # 3: neck
		3,  # 4: head
		2,  # 5: shoulder_l
		5,  # 6: elbow_l
		6,  # 7: wrist_l
		2,  # 8: shoulder_r
		8,  # 9: elbow_r
		9,  # 10: wrist_r
		0,  # 11: hip_l
		11, # 12: knee_l
		12, # 13: ankle_l
		0,  # 14: hip_r
		14, # 15: knee_r
		15, # 16: ankle_r
	])


func build_body_mesh(
	player: PlayerData,
	team: TeamData,
	m: RigMetrics
) -> ArrayMesh:
	_st.clear()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle_count = 0

	var raw_skin_c: Color = BodyTypeData.get_skin_color(player.skin_swatch_idx)
	var skin_c: Color = _stylize_skin_for_cel(raw_skin_c)
	var jersey_primary: Color = team.primary_color if team != null else Color("#1D4ED8")
	var jersey_accent: Color = team.accent_color if team != null else Color("#F8FAFC")
	var trim_color: Color = jersey_accent
	if absf(jersey_primary.get_luminance() - jersey_accent.get_luminance()) < 0.14:
		trim_color = Color("#F8FAFC") if jersey_primary.get_luminance() < 0.5 else Color("#18181B")
	var shorts_primary: Color = jersey_primary.lerp(Color("#10131A"), 0.08)
	var hair_c: Color = _pick_hair_color(player)

	var acc_flags: Dictionary[String, bool] = _parse_accessories(player.accessories)

	_build_continuous_pelvis_torso_neck(m, skin_c, jersey_primary, shorts_primary, trim_color)
	_build_sculpted_head_and_hair(m, skin_c, hair_c, trim_color, player.hair_style_id, acc_flags)
	_build_continuous_arms_and_hands(m, skin_c, jersey_primary, trim_color, acc_flags)
	_build_continuous_shorts_legs_and_sneakers(m, skin_c, jersey_primary, shorts_primary, trim_color, acc_flags)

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
	if absf(jersey_primary.get_luminance() - glyph_color.get_luminance()) < 0.28:
		glyph_color = Color("#F8FAFC") if jersey_primary.get_luminance() < 0.45 else Color("#14161D")

	var number_text: String = player.jersey_number.strip_edges()
	if number_text.is_empty():
		number_text = "0"

	var back_name: String = _extract_jersey_last_name(player)

	var slope_rad: float = get_torso_slope_rad(m)
	var back_basis: Basis = Basis(Vector3.RIGHT, slope_rad)
	var front_basis: Basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, slope_rad)

	var front_char_h: float = m.torso_h * 0.30
	var front_y: float = m.torso_h * FRONT_NUMBER_HEIGHT_FRAC - m.chest_local_y
	var front_surf_z: float = get_torso_surface_z(m, FRONT_NUMBER_HEIGHT_FRAC)
	var front_max_w: float = get_torso_flat_width(m, FRONT_NUMBER_HEIGHT_FRAC - 0.15) * 0.78

	var back_num_char_h: float = m.torso_h * 0.31
	var back_num_y: float = m.torso_h * BACK_NUMBER_HEIGHT_FRAC - m.chest_local_y
	var back_num_surf_z: float = get_torso_surface_z(m, BACK_NUMBER_HEIGHT_FRAC)
	var back_num_max_w: float = get_torso_flat_width(m, BACK_NUMBER_HEIGHT_FRAC - 0.155) * 0.80

	var back_name_char_h: float = m.torso_h * 0.145
	var back_name_y: float = m.torso_h * BACK_NAME_HEIGHT_FRAC - m.chest_local_y
	var back_name_surf_z: float = get_torso_surface_z(m, BACK_NAME_HEIGHT_FRAC)
	var back_name_max_w: float = get_torso_flat_width(m, BACK_NAME_HEIGHT_FRAC - 0.0725) * 0.88

	var front_xf: Transform3D = Transform3D(front_basis, Vector3(0.0, front_y, -front_surf_z))
	GlyphMeshBuilder.append_text_to_builder(
		mb, number_text, front_xf, front_char_h, glyph_color, true, JERSEY_GLYPH_SURFACE_OFFSET_M, front_max_w
	)

	var back_num_xf: Transform3D = Transform3D(back_basis, Vector3(0.0, back_num_y, back_num_surf_z))
	GlyphMeshBuilder.append_text_to_builder(
		mb, number_text, back_num_xf, back_num_char_h, glyph_color, true, JERSEY_GLYPH_SURFACE_OFFSET_M, back_num_max_w
	)

	var back_name_xf: Transform3D = Transform3D(back_basis, Vector3(0.0, back_name_y, back_name_surf_z))
	GlyphMeshBuilder.append_text_to_builder(
		mb, back_name, back_name_xf, back_name_char_h, glyph_color, true, JERSEY_GLYPH_SURFACE_OFFSET_M, back_name_max_w
	)

	return mb.commit()


static func build_contact_shadow_mesh(radius_x: float = 0.34, radius_z: float = 0.28) -> ArrayMesh:
	var mb: MeshBuilder = MeshBuilder.new()
	mb.begin()
	var segs: int = 16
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


func _build_continuous_pelvis_torso_neck(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	shorts_c: Color,
	trim: Color
) -> void:
	## Continuous 12-sided smooth-skinned core running pelvis -> waistband -> jersey waist ->
	## athletic V-tapered chest -> trapezius yoke -> sculpted neck with smooth 2-bone weights!
	var hips_pos: Vector3 = m.joint_rest_globals[BONE_HIPS]
	var spine_pos: Vector3 = m.joint_rest_globals[BONE_SPINE]
	var neck_pos: Vector3 = m.joint_rest_globals[BONE_NECK]
	var head_pos: Vector3 = m.joint_rest_globals[BONE_HEAD]
	var hs: float = m.h_scale

	# 1) Continuous 12-sided pelvis + crisp waistband + jersey torso loft (hips <-> spine <-> chest)
	# Twin rings at cloth color boundaries eliminate blurry vertex-color bleed!
	var band_c: Color = shorts_c.lerp(trim, 0.50)
	var hem_c: Color = primary.lerp(Color("#0f1218"), 0.08)
	var core_centers: PackedVector3Array = PackedVector3Array([
		hips_pos + Vector3(0.0, -0.074 * hs, 0.004 * hs),          # 0: lower pelvis / crotch bridge
		hips_pos + Vector3(0.0, -0.010 * hs, 0.006 * hs),          # 1: hip crest
		hips_pos + Vector3(0.0, 0.048 * hs, 0.002 * hs),           # 2: upper shorts (sharp break!)
		hips_pos + Vector3(0.0, 0.052 * hs, 0.002 * hs),           # 3: waistband bottom
		spine_pos + Vector3(0.0, -0.002 * hs, 0.001 * hs),         # 4: waistband top
		spine_pos + Vector3(0.0, 0.002 * hs, 0.0),                 # 5: jersey lower hem (sharp break!)
		spine_pos + Vector3(0.0, m.torso_h * 0.16, 0.0),           # 6: lower waist (spine->chest)
		spine_pos + Vector3(0.0, m.torso_h * 0.30, 0.0),           # 7: oblique / chest split
		spine_pos + Vector3(0.0, m.torso_h * 0.46, 0.0),           # 8: lower ribcage / front # base
		spine_pos + Vector3(0.0, m.torso_h * 0.66, 0.0),           # 9: mid chest / lats swell
		spine_pos + Vector3(0.0, m.torso_h * 0.86, 0.0),           # 10: upper pectorals / shoulder line
		spine_pos + Vector3(0.0, m.torso_h * 0.99, 0.0),           # 11: jersey shoulder crest
	])

	var core_radii: PackedVector2Array = PackedVector2Array([
		Vector2(m.waist_width * 0.54, m.torso_depth * 0.48),
		Vector2(m.waist_width * 0.58, m.torso_depth * 0.51),
		Vector2(m.waist_width * 0.54, m.torso_depth * 0.47),
		Vector2(m.waist_width * 0.545, m.torso_depth * 0.475),
		Vector2(m.waist_width * 0.535, m.torso_depth * 0.465),
		Vector2(m.waist_width * 0.515, get_torso_surface_z(m, 0.01)),
		Vector2(lerpf(m.waist_width, m.chest_width, 0.16) * 0.50, get_torso_surface_z(m, 0.16)),
		Vector2(lerpf(m.waist_width, m.chest_width, 0.30) * 0.50, get_torso_surface_z(m, 0.30)),
		Vector2(lerpf(m.waist_width, m.chest_width, 0.46) * 0.50, get_torso_surface_z(m, 0.46)),
		Vector2(lerpf(m.waist_width, m.chest_width, 0.66) * 0.50, get_torso_surface_z(m, 0.66)),
		Vector2(lerpf(m.waist_width, m.chest_width, 0.86) * 0.50, get_torso_surface_z(m, 0.86)),
		Vector2(m.chest_width * 0.46, get_torso_surface_z(m, 0.99) * 0.92),
	])

	var core_cols: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(shorts_c, 0.78),
		MeshBuilder.tint_ao(shorts_c, 0.92),
		shorts_c,
		band_c,
		band_c,
		hem_c,
		MeshBuilder.tint_ao(primary, 0.90),
		MeshBuilder.tint_ao(primary, 0.95),
		primary,
		primary,
		primary.lerp(Color.WHITE, 0.03),
		primary.lerp(Color.WHITE, 0.02),
	])

	var core_ba: PackedInt32Array = PackedInt32Array([
		BONE_HIPS,  BONE_HIPS,  BONE_HIPS,  BONE_HIPS,  BONE_HIPS,  BONE_SPINE,
		BONE_SPINE, BONE_SPINE, BONE_CHEST, BONE_CHEST, BONE_CHEST, BONE_CHEST,
	])
	var core_bb: PackedInt32Array = PackedInt32Array([
		BONE_HIPS,  BONE_SPINE, BONE_SPINE, BONE_SPINE, BONE_SPINE, BONE_HIPS,
		BONE_CHEST, BONE_CHEST, BONE_SPINE, BONE_CHEST, BONE_CHEST, BONE_CHEST,
	])
	var core_wa: PackedFloat32Array = PackedFloat32Array([
		1.00, 0.88, 0.70, 0.65, 0.50, 0.74,
		0.76, 0.44, 0.92, 1.00, 1.00, 1.00,
	])
	_add_smooth_loft(12, core_centers, core_radii, core_cols, core_ba, core_bb, core_wa, 2.55, true, true)

	# 2) Continuous muscular trapezius yoke -> sculpted athletic neck -> cranium base (chest <-> neck <-> head)
	var neck_r: float = 0.072 * hs * lerpf(1.0, m.limb_scale, 0.65)
	var trap_skin: Color = skin_c.lerp(Color("#1a1410"), 0.04)
	var neck_centers: PackedVector3Array = PackedVector3Array([
		spine_pos + Vector3(0.0, m.torso_h * 0.91, 0.004 * hs),
		neck_pos + Vector3(0.0, 0.004 * hs, 0.006 * hs),
		neck_pos.lerp(head_pos, 0.45) + Vector3(0.0, 0.0, 0.004 * hs),
		head_pos + Vector3(0.0, 0.020 * hs, 0.002 * hs),
	])
	var neck_radii: PackedVector2Array = PackedVector2Array([
		Vector2(m.chest_width * 0.38, m.torso_depth * 0.36),
		Vector2(neck_r * 1.56, neck_r * 1.36),
		Vector2(neck_r * 1.02, neck_r * 1.04),
		Vector2(neck_r * 0.96, neck_r * 1.00),
	])
	var neck_cols: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(trap_skin, 0.90),
		trap_skin,
		MeshBuilder.tint_ao(skin_c, 0.90),
		MeshBuilder.tint_ao(skin_c, 0.84),
	])
	var neck_ba: PackedInt32Array = PackedInt32Array([BONE_CHEST, BONE_CHEST, BONE_NECK, BONE_NECK])
	var neck_bb: PackedInt32Array = PackedInt32Array([BONE_NECK,  BONE_NECK,  BONE_HEAD, BONE_HEAD])
	var neck_wa: PackedFloat32Array = PackedFloat32Array([0.82, 0.40, 0.78, 0.30])
	_add_smooth_loft(10, neck_centers, neck_radii, neck_cols, neck_ba, neck_bb, neck_wa, 2.0, false, true)

	# 3) Tailored athletic basketball jersey trim (clean scoop neckline & subtle flush side piping)
	var front_top_z: float = -get_torso_surface_z(m, 0.92)
	var back_top_z: float = get_torso_surface_z(m, 0.92)
	var collar_y: float = spine_pos.y + m.torso_h - 0.016 * hs

	# Smooth curved scoop-neck chest skin inset & trim collar loop
	_add_smooth_ellipsoid(
		BONE_CHEST, BONE_NECK, 0.90,
		Vector3(0.0, collar_y + 0.010 * hs, front_top_z + 0.014 * hs),
		Vector3(m.chest_width * 0.16, 0.044 * hs, 0.032 * hs),
		skin_c, 2, 10
	)
	var collar_segs: int = 8
	for s: int in range(collar_segs):
		var u0: float = float(s) / float(collar_segs)
		var u1: float = float(s + 1) / float(collar_segs)
		var a0: float = lerpf(-0.88, 0.88, u0) * PI * 0.5
		var a1: float = lerpf(-0.88, 0.88, u1) * PI * 0.5
		var p0: Vector3 = Vector3(sin(a0) * m.chest_width * 0.175, collar_y + 0.018 * hs - cos(a0) * 0.046 * hs, front_top_z - cos(a0) * 0.004 * hs)
		var p1: Vector3 = Vector3(sin(a1) * m.chest_width * 0.175, collar_y + 0.018 * hs - cos(a1) * 0.046 * hs, front_top_z - cos(a1) * 0.004 * hs)
		_add_smooth_capsule(BONE_CHEST, BONE_CHEST, 1.0, p0, p1, 0.0085 * hs, trim, 6)

	for s: int in range(6):
		var a0: float = lerpf(-0.82, 0.82, float(s) / 6.0) * PI * 0.5
		var a1: float = lerpf(-0.82, 0.82, float(s + 1) / 6.0) * PI * 0.5
		var p0: Vector3 = Vector3(sin(a0) * m.chest_width * 0.17, spine_pos.y + m.torso_h - 0.008 * hs - cos(a0) * 0.012 * hs, back_top_z + cos(a0) * 0.003 * hs)
		var p1: Vector3 = Vector3(sin(a1) * m.chest_width * 0.17, spine_pos.y + m.torso_h - 0.008 * hs - cos(a1) * 0.012 * hs, back_top_z + cos(a1) * 0.003 * hs)
		_add_smooth_capsule(BONE_CHEST, BONE_CHEST, 1.0, p0, p1, 0.008 * hs, trim, 6)

	# Sleek flush torso side-panel stripe hugging the exact superellipse contour (zero shoulder horns!)
	for side: int in [-1, 1]:
		var sf: float = float(side)
		var side_bot: Vector3 = spine_pos + Vector3(sf * m.waist_width * 0.488, m.torso_h * 0.04, 0.0)
		var side_mid: Vector3 = spine_pos + Vector3(sf * lerpf(m.waist_width, m.chest_width, 0.34) * 0.488, m.torso_h * 0.34, 0.0)
		var side_top: Vector3 = spine_pos + Vector3(sf * lerpf(m.waist_width, m.chest_width, 0.68) * 0.488, m.torso_h * 0.68, 0.0)
		_add_smooth_capsule(BONE_SPINE, BONE_CHEST, 0.72, side_bot, side_mid, 0.012 * hs, trim, 6)
		_add_smooth_capsule(BONE_CHEST, BONE_SPINE, 0.88, side_mid, side_top, 0.013 * hs, trim, 6)

		# Sleek tailored armhole piping nestled flush along the deltoid crease
		var ah_top: Vector3 = spine_pos + Vector3(sf * m.chest_width * 0.42, m.torso_h * 0.94, 0.0)
		var ah_f: Vector3 = spine_pos + Vector3(sf * m.chest_width * 0.46, m.torso_h * 0.80, -m.torso_depth * 0.22)
		var ah_b: Vector3 = spine_pos + Vector3(sf * m.chest_width * 0.46, m.torso_h * 0.80, m.torso_depth * 0.22)
		var ah_low: Vector3 = spine_pos + Vector3(sf * m.chest_width * 0.46, m.torso_h * 0.68, 0.0)
		_add_smooth_capsule(BONE_CHEST, BONE_CHEST, 1.0, ah_top, ah_f, 0.0085 * hs, trim, 6)
		_add_smooth_capsule(BONE_CHEST, BONE_CHEST, 1.0, ah_f, ah_low, 0.0085 * hs, trim, 6)
		_add_smooth_capsule(BONE_CHEST, BONE_CHEST, 1.0, ah_low, ah_b, 0.0085 * hs, trim, 6)
		_add_smooth_capsule(BONE_CHEST, BONE_CHEST, 1.0, ah_b, ah_top, 0.0085 * hs, trim, 6)


func _build_sculpted_head_and_hair(
	m: RigMetrics,
	skin_c: Color,
	hair_c: Color,
	trim_c: Color,
	hair_style: StringName,
	acc_flags: Dictionary[String, bool]
) -> void:
	## Realistic 1.0x sculpted stylized head: 12-sided x 8-ring anatomical cranium, jaw, chin,
	## cheekbones, brow ridge, nose bridge, expressive eyes/brows, sculpted ears & natural hairline.
	var head_pos: Vector3 = m.joint_rest_globals[BONE_HEAD]
	var hw: float = m.head_w
	var hh: float = m.head_h
	var hd: float = m.head_d

	var skull_c: PackedVector3Array = PackedVector3Array([
		head_pos + Vector3(0.0, hh * 0.02, -hd * 0.14),   # 0: rounded athletic chin tip
		head_pos + Vector3(0.0, hh * 0.14, -hd * 0.08),   # 1: jawline / lower lip
		head_pos + Vector3(0.0, hh * 0.30, -hd * 0.03),   # 2: mouth / jaw angle
		head_pos + Vector3(0.0, hh * 0.48, -hd * 0.01),   # 3: cheekbones / nose level
		head_pos + Vector3(0.0, hh * 0.64, -hd * 0.015),  # 4: brow ridge / temples
		head_pos + Vector3(0.0, hh * 0.80, 0.004),        # 5: forehead / upper cranium
		head_pos + Vector3(0.0, hh * 0.94, hd * 0.025),   # 6: parietal dome
		head_pos + Vector3(0.0, hh * 1.02, hd * 0.030),   # 7: crown apex
	])
	var skull_r: PackedVector2Array = PackedVector2Array([
		Vector2(hw * 0.18, hd * 0.22),
		Vector2(hw * 0.34, hd * 0.38),
		Vector2(hw * 0.44, hd * 0.46),
		Vector2(hw * 0.50, hd * 0.49),
		Vector2(hw * 0.49, hd * 0.51),
		Vector2(hw * 0.47, hd * 0.50),
		Vector2(hw * 0.36, hd * 0.40),
		Vector2(hw * 0.14, hd * 0.18),
	])
	var skull_col: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(skin_c, 0.84),
		MeshBuilder.tint_ao(skin_c, 0.90),
		MeshBuilder.tint_ao(skin_c, 0.95),
		skin_c,
		skin_c.lerp(Color.WHITE, 0.03),
		skin_c.lerp(Color.WHITE, 0.04),
		skin_c.lerp(Color.WHITE, 0.03),
		skin_c,
	])
	var skull_ba: PackedInt32Array = PackedInt32Array([
		BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD,
	])
	var skull_bb: PackedInt32Array = PackedInt32Array([
		BONE_NECK, BONE_NECK, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD,
	])
	var skull_wa: PackedFloat32Array = PackedFloat32Array([0.85, 0.94, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
	_add_smooth_loft(12, skull_c, skull_r, skull_col, skull_ba, skull_bb, skull_wa, 2.05, true, true)

	var eye_y: float = head_pos.y + hh * 0.54
	var eye_x: float = hw * 0.215
	var face_z: float = -hd * 0.492
	var brow_c: Color = Color("#141211") if skin_c.get_luminance() < 0.14 else hair_c
	var brow_hi_c: Color = skin_c.lerp(Color.WHITE, 0.06)
	var lip_c: Color = skin_c.lerp(Color("#2a1410"), 0.38)

	# Smoothly sculpted brow ridge & orbital arch
	_add_smooth_capsule(
		BONE_HEAD, BONE_HEAD, 1.0,
		Vector3(-hw * 0.26, eye_y + hh * 0.095, face_z + 0.008),
		Vector3(hw * 0.26, eye_y + hh * 0.095, face_z + 0.008),
		hh * 0.032, brow_hi_c, 6
	)

	# Sculpted nose bridge + rounded tip
	var nose_c: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, eye_y - hh * 0.135, face_z - 0.016),
		Vector3(0.0, eye_y - hh * 0.085, face_z - 0.022),
		Vector3(0.0, eye_y + hh * 0.035, face_z - 0.006),
	])
	var nose_r: PackedVector2Array = PackedVector2Array([
		Vector2(hw * 0.072, 0.014),
		Vector2(hw * 0.068, 0.018),
		Vector2(hw * 0.044, 0.012),
	])
	var nose_col: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(skin_c, 0.86),
		skin_c.lerp(Color.WHITE, 0.06),
		skin_c.lerp(Color.WHITE, 0.04),
	])
	_add_smooth_loft(
		6, nose_c, nose_r, nose_col,
		PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD]),
		PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD]),
		PackedFloat32Array([1.0, 1.0, 1.0]), 2.0, true, true
	)

	# Clean stylized athletic eyes, expressive eyebrows, upper lash arch & ears
	for side: int in [-1, 1]:
		var sf: float = float(side)
		# Expressive curved eyebrow
		_add_smooth_capsule(
			BONE_HEAD, BONE_HEAD, 1.0,
			Vector3(sf * (eye_x - hw * 0.095), eye_y + hh * 0.090, face_z - 0.009),
			Vector3(sf * (eye_x + hw * 0.105), eye_y + hh * 0.105, face_z + 0.002),
			hh * 0.016, brow_c, 6
		)
		# Sclera almond cushion
		_add_smooth_ellipsoid(
			BONE_HEAD, BONE_HEAD, 1.0,
			Vector3(sf * eye_x, eye_y, face_z + 0.001),
			Vector3(hw * 0.086, hh * 0.032, 0.014),
			Color("#f4f6fa"), 2, 8
		)
		# Dark iris / pupil
		_add_smooth_ellipsoid(
			BONE_HEAD, BONE_HEAD, 1.0,
			Vector3(sf * (eye_x - hw * 0.008), eye_y, face_z - 0.010),
			Vector3(hw * 0.044, hh * 0.028, 0.008),
			Color("#15171f"), 2, 8
		)
		# Upper eyelid crease bar
		_add_smooth_capsule(
			BONE_HEAD, BONE_HEAD, 1.0,
			Vector3(sf * (eye_x - hw * 0.080), eye_y + hh * 0.024, face_z - 0.007),
			Vector3(sf * (eye_x + hw * 0.084), eye_y + hh * 0.020, face_z + 0.002),
			hh * 0.010, Color("#14151c"), 5
		)
		# Sculpted smooth ear contoured along temple/cheek
		_add_smooth_ellipsoid(
			BONE_HEAD, BONE_HEAD, 1.0,
			Vector3(sf * hw * 0.495, eye_y - hh * 0.045, hd * 0.035),
			Vector3(0.016, hh * 0.115, hd * 0.082),
			skin_c.lerp(Color("#1a1410"), 0.07), 2, 8
		)

	# Defined sculpted upper/lower lips
	_add_smooth_capsule(
		BONE_HEAD, BONE_HEAD, 1.0,
		Vector3(-hw * 0.125, head_pos.y + hh * 0.255, -hd * 0.454),
		Vector3(hw * 0.125, head_pos.y + hh * 0.255, -hd * 0.454),
		hh * 0.016, lip_c, 6
	)
	_add_smooth_capsule(
		BONE_HEAD, BONE_HEAD, 1.0,
		Vector3(-hw * 0.095, head_pos.y + hh * 0.228, -hd * 0.448),
		Vector3(hw * 0.095, head_pos.y + hh * 0.228, -hd * 0.448),
		hh * 0.013, lip_c.lerp(skin_c, 0.25), 6
	)

	# Optional athletic headband
	var has_headband: bool = acc_flags.get("headband", false) or hair_style == &"headband_fro"
	if has_headband:
		var hb_color: Color = Color("#f8fafc") if acc_flags.get("white_headband", false) else trim_c
		var hb_c: PackedVector3Array = PackedVector3Array([
			head_pos + Vector3(0.0, hh * 0.69, 0.002),
			head_pos + Vector3(0.0, hh * 0.81, 0.008),
		])
		var hb_r: PackedVector2Array = PackedVector2Array([
			Vector2(hw * 0.515, hd * 0.530),
			Vector2(hw * 0.502, hd * 0.520),
		])
		_add_smooth_loft(
			12, hb_c, hb_r, PackedColorArray([MeshBuilder.tint_ao(hb_color, 0.92), hb_color]),
			PackedInt32Array([BONE_HEAD, BONE_HEAD]),
			PackedInt32Array([BONE_HEAD, BONE_HEAD]),
			PackedFloat32Array([1.0, 1.0]), 2.05, false, false
		)

	_build_hair_style(m, head_pos, hair_style, hair_c, trim_c)


func _build_hair_style(
	m: RigMetrics,
	head_pos: Vector3,
	style: StringName,
	hair_c: Color,
	trim_c: Color
) -> void:
	var hw: float = m.head_w
	var hh: float = m.head_h
	var hd: float = m.head_d
	var top_y: float = head_pos.y + hh * 0.82
	var fade_c: Color = hair_c.lerp(Color("#3a342f"), 0.20)

	# Natural sculpted hairline sideburns on all non-bald/non-hat styles
	if style != &"bald_clean" and style != &"beanie_knit" and style != &"snapback_cap":
		for side: int in [-1, 1]:
			var sf: float = float(side)
			_add_smooth_capsule(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(sf * hw * 0.470, head_pos.y + hh * 0.54, -hd * 0.04),
				Vector3(sf * hw * 0.468, head_pos.y + hh * 0.78, -hd * 0.06),
				0.013, fade_c, 6
			)

	match style:
		&"bald_clean":
			return
		&"buzz_cut":
			_add_smooth_cap_loft(head_pos, hw, hh, hd, 0.72, 1.045, 1.025, hair_c, fade_c)
		&"short_fade":
			_add_smooth_cap_loft(head_pos, hw, hh, hd, 0.70, 1.05, 1.03, fade_c, fade_c)
			var crown_c: PackedVector3Array = PackedVector3Array([
				head_pos + Vector3(0.0, hh * 0.84, 0.008),
				head_pos + Vector3(0.0, hh * 1.00, 0.004),
				head_pos + Vector3(0.0, hh * 1.09, 0.008),
			])
			var crown_r: PackedVector2Array = PackedVector2Array([
				Vector2(hw * 0.495, hd * 0.515),
				Vector2(hw * 0.465, hd * 0.485),
				Vector2(hw * 0.34, hd * 0.36),
			])
			_add_smooth_loft(
				12, crown_c, crown_r,
				PackedColorArray([MeshBuilder.tint_ao(hair_c, 0.90), hair_c, hair_c.lerp(Color.WHITE, 0.04)]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD]),
				PackedFloat32Array([1.0, 1.0, 1.0]), 2.15, false, true
			)
		&"high_top":
			_add_smooth_cap_loft(head_pos, hw, hh, hd, 0.72, 1.04, 1.02, fade_c, fade_c)
			var ht_c: PackedVector3Array = PackedVector3Array([
				head_pos + Vector3(0.0, hh * 0.88, 0.005),
				head_pos + Vector3(0.0, hh * 1.14, 0.000),
				head_pos + Vector3(0.0, hh * 1.36, 0.002),
			])
			var ht_r: PackedVector2Array = PackedVector2Array([
				Vector2(hw * 0.47, hd * 0.49),
				Vector2(hw * 0.51, hd * 0.52),
				Vector2(hw * 0.52, hd * 0.52),
			])
			_add_smooth_loft(
				12, ht_c, ht_r,
				PackedColorArray([MeshBuilder.tint_ao(hair_c, 0.86), hair_c, hair_c.lerp(Color.WHITE, 0.04)]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD]),
				PackedFloat32Array([1.0, 1.0, 1.0]), 2.35, false, true
			)
		&"cornrows":
			_add_smooth_cap_loft(head_pos, hw, hh, hd, 0.72, 1.03, 1.02, fade_c, fade_c)
			for row_i: int in range(5):
				var rx: float = (-0.32 + float(row_i) * 0.16) * hw
				var arch_y: float = (1.0 - absf(float(row_i) - 2.0) * 0.22) * hh * 0.09
				var p_f: Vector3 = Vector3(rx, head_pos.y + hh * 0.90 + arch_y, -hd * 0.40)
				var p_m: Vector3 = Vector3(rx, head_pos.y + hh * 1.02 + arch_y, 0.02)
				var p_b: Vector3 = Vector3(rx, head_pos.y + hh * 0.86 + arch_y * 0.5, hd * 0.48)
				var p_tail: Vector3 = Vector3(rx * 1.04, head_pos.y + hh * 0.34, hd * 0.56)
				_add_smooth_capsule(BONE_HEAD, BONE_HEAD, 1.0, p_f, p_m, hw * 0.068, hair_c, 6)
				_add_smooth_capsule(BONE_HEAD, BONE_HEAD, 1.0, p_m, p_b, hw * 0.068, hair_c, 6)
				_add_smooth_capsule(BONE_HEAD, BONE_NECK, 0.85, p_b, p_tail, hw * 0.056, hair_c, 6)
		&"dreads_tied":
			_add_smooth_cap_loft(head_pos, hw, hh, hd, 0.72, 1.06, 1.04, hair_c, hair_c)
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.14, hd * 0.48),
				Vector3(hw * 0.24, hh * 0.09, 0.052),
				trim_c, 2, 8
			)
			for lock_i: int in range(6):
				var lx: float = (-0.25 + float(lock_i) * 0.10) * hw
				var lz: float = 0.028 if lock_i % 2 == 0 else -0.015
				var p0: Vector3 = Vector3(lx * 0.7, top_y + hh * 0.16, hd * 0.48)
				var p1: Vector3 = Vector3(lx * 1.25, head_pos.y + hh * 0.32, hd * 0.62 + lz)
				_add_smooth_capsule(BONE_HEAD, BONE_NECK, 0.80, p0, p1, hw * 0.062, hair_c, 6)
		&"afro_pick":
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.18, 0.018),
				Vector3(hw * 0.80, hh * 0.52, hd * 0.78),
				hair_c, 4, 12
			)
			var pick_c: Color = Color("#f7d674")
			_add_smooth_capsule(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(hw * 0.48, top_y + hh * 0.46, 0.02),
				Vector3(hw * 0.82, top_y + hh * 0.74, 0.02),
				0.022, pick_c, 6
			)
		&"shaggy_mop":
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.12, 0.016),
				Vector3(hw * 0.62, hh * 0.34, hd * 0.60),
				hair_c, 3, 12
			)
			# Swept athletic bangs + side/back volume
			_add_smooth_capsule(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(-hw * 0.38, top_y + hh * 0.04, -hd * 0.36),
				Vector3(hw * 0.32, top_y - hh * 0.05, -hd * 0.44),
				hh * 0.095, hair_c.lerp(Color.WHITE, 0.04), 8
			)
			for side: int in [-1, 1]:
				var sf: float = float(side)
				_add_smooth_ellipsoid(
					BONE_HEAD, BONE_HEAD, 1.0,
					Vector3(sf * hw * 0.49, head_pos.y + hh * 0.64, 0.05),
					Vector3(hw * 0.18, hh * 0.26, hd * 0.36),
					hair_c, 2, 8
				)
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, head_pos.y + hh * 0.58, hd * 0.44),
				Vector3(hw * 0.48, hh * 0.28, hd * 0.18),
				hair_c, 2, 10
			)
		&"slick_back":
			_add_smooth_cap_loft(head_pos, hw, hh, hd, 0.72, 1.06, 1.05, hair_c, hair_c)
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.16, 0.045),
				Vector3(hw * 0.48, hh * 0.19, hd * 0.54),
				hair_c.lerp(Color.WHITE, 0.05), 3, 10
			)
		&"headband_fro":
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.20, 0.015),
				Vector3(hw * 0.74, hh * 0.46, hd * 0.72),
				hair_c, 4, 12
			)
		&"beanie_knit":
			var beanie_c: Color = trim_c.lerp(Color("#2a2d36"), 0.25)
			var cuff_c: Color = beanie_c.lerp(Color("#15161c"), 0.22)
			var cuff_p: PackedVector3Array = PackedVector3Array([
				head_pos + Vector3(0.0, hh * 0.66, 0.008),
				head_pos + Vector3(0.0, hh * 0.84, 0.010),
			])
			var cuff_r: PackedVector2Array = PackedVector2Array([
				Vector2(hw * 0.55, hd * 0.56),
				Vector2(hw * 0.54, hd * 0.55),
			])
			_add_smooth_loft(
				12, cuff_p, cuff_r, PackedColorArray([MeshBuilder.tint_ao(cuff_c, 0.88), cuff_c]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD]),
				PackedFloat32Array([1.0, 1.0]), 2.05, false, false
			)
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.14, 0.020),
				Vector3(hw * 0.54, hh * 0.36, hd * 0.55),
				beanie_c, 3, 12
			)
		&"snapback_cap":
			var cap_c: Color = Color("#242934")
			_add_smooth_ellipsoid(
				BONE_HEAD, BONE_HEAD, 1.0,
				Vector3(0.0, top_y + hh * 0.08, 0.008),
				Vector3(hw * 0.55, hh * 0.30, hd * 0.56),
				cap_c, 3, 12
			)
			# Curved snapback brim
			var brim_c: PackedVector3Array = PackedVector3Array([
				head_pos + Vector3(0.0, hh * 0.72, -hd * 0.54),
				head_pos + Vector3(0.0, hh * 0.75, -hd * 0.54),
			])
			var brim_r: PackedVector2Array = PackedVector2Array([
				Vector2(hw * 0.53, hd * 0.34),
				Vector2(hw * 0.51, hd * 0.32),
			])
			_add_smooth_loft(
				10, brim_c, brim_r, PackedColorArray([MeshBuilder.tint_ao(trim_c, 0.88), trim_c]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD]),
				PackedInt32Array([BONE_HEAD, BONE_HEAD]),
				PackedFloat32Array([1.0, 1.0]), 2.2, true, true
			)
		_:
			_build_hair_style(m, head_pos, &"short_fade", hair_c, trim_c)


func _add_smooth_cap_loft(
	head_pos: Vector3,
	hw: float,
	hh: float,
	hd: float,
	start_frac: float,
	r_scale: float,
	top_scale: float,
	top_c: Color,
	side_c: Color
) -> void:
	var c_arr: PackedVector3Array = PackedVector3Array([
		head_pos + Vector3(0.0, hh * start_frac, 0.012),
		head_pos + Vector3(0.0, hh * 0.86, 0.014),
		head_pos + Vector3(0.0, hh * 0.98, 0.022),
		head_pos + Vector3(0.0, hh * 1.045 * top_scale, 0.025),
	])
	var r_arr: PackedVector2Array = PackedVector2Array([
		Vector2(hw * 0.49 * r_scale, hd * 0.51 * r_scale),
		Vector2(hw * 0.47 * r_scale, hd * 0.49 * r_scale),
		Vector2(hw * 0.36 * r_scale, hd * 0.39 * r_scale),
		Vector2(hw * 0.14 * r_scale, hd * 0.16 * r_scale),
	])
	_add_smooth_loft(
		12, c_arr, r_arr,
		PackedColorArray([side_c, top_c, top_c, top_c.lerp(Color.WHITE, 0.03)]),
		PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD]),
		PackedInt32Array([BONE_HEAD, BONE_HEAD, BONE_HEAD, BONE_HEAD]),
		PackedFloat32Array([1.0, 1.0, 1.0, 1.0]), 2.05, false, true
	)


func _build_continuous_arms_and_hands(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	trim_c: Color,
	acc_flags: Dictionary[String, bool]
) -> void:
	## Continuous 10-sided lofted arms running smoothly from deltoid cap -> bicep/tricep ->
	## 3-ring blended elbow -> tapered forearm -> sculpted athletic hand (cupped palm, curved fingers, thumb)!
	var hs: float = m.h_scale
	var arm_r: float = 0.055 * hs * m.limb_scale
	var fore_r: float = 0.046 * hs * m.limb_scale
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
		var inward_s: float = 1.0 if is_left else -1.0

		# Rounded sculpted deltoid cap seamlessly bridging chest into shoulder joint (chest <-> shoulder)
		_add_smooth_ellipsoid(
			sh_bone, BONE_CHEST, 0.62,
			sh_pos + Vector3(inward_s * arm_r * 0.42, 0.008 * hs, 0.0),
			Vector3(arm_r * 1.48, arm_r * 1.38, arm_r * 1.32),
			skin_c.lerp(Color.WHITE, 0.03), 3, 10
		)

		# Continuous 10-sided arm loft from upper deltoid all the way to wrist heel!
		var sl_c: Color = sleeve_c if has_sleeve else skin_c
		var arm_centers: PackedVector3Array = PackedVector3Array([
			wr_pos + Vector3(0.0, -0.008 * hs, 0.0),                     # 0: wrist joint / hand heel
			el_pos.lerp(wr_pos, 0.72),                                   # 1: lean lower forearm
			el_pos.lerp(wr_pos, 0.34) + Vector3(0.0, 0.0, -0.003 * hs),  # 2: muscular brachioradialis bell
			el_pos + Vector3(0.0, -0.022 * hs, 0.002 * hs),              # 3: lower elbow blend
			el_pos + Vector3(0.0, 0.000, 0.003 * hs),                    # 4: elbow hinge center
			el_pos + Vector3(0.0, 0.026 * hs, 0.0),                      # 5: upper elbow blend
			sh_pos.lerp(el_pos, 0.56) + Vector3(0.0, 0.0, -0.004 * hs),  # 6: mid bicep/tricep swell
			sh_pos.lerp(el_pos, 0.30),                                   # 7: sleeve cuff / lower deltoid
			sh_pos.lerp(el_pos, 0.24),                                   # 8: upper deltoid transition
			sh_pos + Vector3(inward_s * 0.012 * hs, 0.014 * hs, 0.0),    # 9: shoulder cap top
		])
		var arm_radii: PackedVector2Array = PackedVector2Array([
			Vector2(fore_r * 0.64, fore_r * 0.74),
			Vector2(fore_r * 0.78, fore_r * 0.84),
			Vector2(fore_r * 1.04, fore_r * 1.02),
			Vector2(fore_r * 0.94, fore_r * 0.96),
			Vector2(arm_r * 0.84, arm_r * 0.88),
			Vector2(arm_r * 0.90, arm_r * 0.94),
			Vector2(arm_r * 1.06, arm_r * 1.12),
			Vector2(arm_r * 1.04, arm_r * 1.06),
			Vector2(arm_r * 1.12, arm_r * 1.10),
			Vector2(arm_r * 0.96, arm_r * 0.94),
		])
		var arm_cols: PackedColorArray = PackedColorArray([
			MeshBuilder.tint_ao(sl_c, 0.86),
			MeshBuilder.tint_ao(sl_c, 0.92),
			sl_c,
			MeshBuilder.tint_ao(sl_c, 0.94),
			MeshBuilder.tint_ao(sl_c, 0.90),
			MeshBuilder.tint_ao(sl_c, 0.94),
			sl_c,
			sl_c.lerp(Color.WHITE, 0.04) if has_sleeve else skin_c,
			skin_c,
			skin_c.lerp(Color.WHITE, 0.03),
		])
		var arm_ba: PackedInt32Array = PackedInt32Array([
			wr_bone, el_bone, el_bone, el_bone, el_bone,
			sh_bone, sh_bone, sh_bone, sh_bone, sh_bone,
		])
		var arm_bb: PackedInt32Array = PackedInt32Array([
			el_bone, wr_bone, el_bone, sh_bone, sh_bone,
			el_bone, sh_bone, sh_bone, BONE_CHEST, BONE_CHEST,
		])
		var arm_wa: PackedFloat32Array = PackedFloat32Array([
			0.62, 0.90, 1.00, 0.80, 0.50,
			0.78, 1.00, 1.00, 0.88, 0.62,
		])
		_add_smooth_loft(10, arm_centers, arm_radii, arm_cols, arm_ba, arm_bb, arm_wa, 2.0, true, true)

		# Optional athletic wristband
		if acc_flags.get("wristbands", false):
			var wb_c: PackedVector3Array = PackedVector3Array([
				wr_pos + Vector3(0.0, 0.012 * hs, 0.0),
				wr_pos + Vector3(0.0, 0.064 * hs, 0.0),
			])
			var wb_r: PackedVector2Array = PackedVector2Array([
				Vector2(fore_r * 0.78, fore_r * 0.86),
				Vector2(fore_r * 0.84, fore_r * 0.90),
			])
			_add_smooth_loft(
				10, wb_c, wb_r, PackedColorArray([MeshBuilder.tint_ao(trim_c, 0.92), trim_c]),
				PackedInt32Array([el_bone, el_bone]),
				PackedInt32Array([wr_bone, el_bone]),
				PackedFloat32Array([0.82, 1.0]), 2.0, true, true
			)

		# Sculpted athletic hand (contoured metacarpal palm + tapered curved finger block + articulated thumb)
		var palm_len: float = 0.076 * hs
		var fing_len: float = 0.070 * hs
		var hand_c: PackedVector3Array = PackedVector3Array([
			wr_pos + Vector3(inward_s * 0.022 * hs, -palm_len - fing_len, -0.014 * hs), # 0: fingertips
			wr_pos + Vector3(inward_s * 0.016 * hs, -palm_len - fing_len * 0.45, -0.010 * hs), # 1: mid-fingers curl
			wr_pos + Vector3(inward_s * 0.008 * hs, -palm_len, -0.004 * hs),           # 2: knuckles
			wr_pos + Vector3(inward_s * 0.003 * hs, -palm_len * 0.45, -0.002 * hs),    # 3: mid palm
			wr_pos + Vector3(0.0, -0.004 * hs, 0.0),                                   # 4: wrist base
		])
		var hand_r: PackedVector2Array = PackedVector2Array([
			Vector2(0.010 * hs, 0.026 * hs),
			Vector2(0.014 * hs, 0.036 * hs),
			Vector2(0.018 * hs, 0.042 * hs),
			Vector2(0.020 * hs, 0.040 * hs),
			Vector2(fore_r * 0.62, fore_r * 0.72),
		])
		var hand_col: PackedColorArray = PackedColorArray([
			MeshBuilder.tint_ao(skin_c, 0.84),
			MeshBuilder.tint_ao(skin_c, 0.88),
			skin_c,
			skin_c,
			MeshBuilder.tint_ao(skin_c, 0.90),
		])
		_add_smooth_loft(
			8, hand_c, hand_r, hand_col,
			PackedInt32Array([wr_bone, wr_bone, wr_bone, wr_bone, wr_bone]),
			PackedInt32Array([wr_bone, wr_bone, wr_bone, wr_bone, el_bone]),
			PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 0.72]), 2.15, true, true
		)
		# Articulated opposing thumb angled forward-inward
		var th_base: Vector3 = wr_pos + Vector3(inward_s * 0.008 * hs, -palm_len * 0.30, -0.030 * hs)
		var th_mid: Vector3 = wr_pos + Vector3(inward_s * 0.018 * hs, -palm_len * 0.68, -0.046 * hs)
		var th_tip: Vector3 = wr_pos + Vector3(inward_s * 0.024 * hs, -palm_len * 0.98, -0.054 * hs)
		_add_smooth_capsule(wr_bone, wr_bone, 1.0, th_base, th_mid, 0.013 * hs, skin_c, 6)
		_add_smooth_capsule(wr_bone, wr_bone, 1.0, th_mid, th_tip, 0.010 * hs, MeshBuilder.tint_ao(skin_c, 0.90), 6)


func _build_continuous_shorts_legs_and_sneakers(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	shorts_c: Color,
	trim_c: Color,
	acc_flags: Dictionary[String, bool]
) -> void:
	## Organically draped basketball shorts (hips <-> hip) flowing into continuous 10-sided
	## sculpted legs (hip <-> knee <-> ankle) and sleek contoured basketball sneakers grounded at Y = 0.0!
	var hs: float = m.h_scale
	var thigh_r: float = 0.078 * hs * m.limb_scale
	var calf_r: float = 0.059 * hs * m.limb_scale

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
		var side_s: float = -1.0 if is_left else 1.0

		# 1) Draped 12-sided athletic basketball shorts leg smoothly blended out of pelvis (hips <-> hip)
		var shorts_len: float = m.thigh_len * 0.80
		var sh_centers: PackedVector3Array = PackedVector3Array([
			hip_pos + Vector3(side_s * 0.008 * hs, -shorts_len, 0.0),               # 0: hem trim bottom
			hip_pos + Vector3(side_s * 0.008 * hs, -shorts_len + 0.018 * hs, 0.0),  # 1: hem trim top
			hip_pos + Vector3(side_s * 0.007 * hs, -shorts_len + 0.022 * hs, 0.0),  # 2: sharp cloth break!
			hip_pos + Vector3(side_s * 0.004 * hs, -shorts_len * 0.54, 0.002 * hs), # 3: mid-thigh drape
			hip_pos + Vector3(side_s * 0.002 * hs, -shorts_len * 0.22, 0.004 * hs), # 4: upper thigh
			hip_pos + Vector3(0.0, 0.032 * hs, 0.004 * hs),                         # 5: hip socket blend into pelvis
		])
		var sh_radii: PackedVector2Array = PackedVector2Array([
			Vector2(thigh_r * 1.28, thigh_r * 1.24),
			Vector2(thigh_r * 1.28, thigh_r * 1.24),
			Vector2(thigh_r * 1.26, thigh_r * 1.22),
			Vector2(thigh_r * 1.20, thigh_r * 1.20),
			Vector2(thigh_r * 1.16, thigh_r * 1.18),
			Vector2(thigh_r * 1.14, thigh_r * 1.16),
		])
		var sh_cols: PackedColorArray = PackedColorArray([
			trim_c,
			trim_c,
			MeshBuilder.tint_ao(shorts_c, 0.84),
			MeshBuilder.tint_ao(shorts_c, 0.92),
			shorts_c,
			shorts_c,
		])
		var sh_ba: PackedInt32Array = PackedInt32Array([hip_bone, hip_bone, hip_bone, hip_bone, hip_bone, BONE_HIPS])
		var sh_bb: PackedInt32Array = PackedInt32Array([hip_bone, hip_bone, hip_bone, hip_bone, BONE_HIPS, hip_bone])
		var sh_wa: PackedFloat32Array = PackedFloat32Array([1.00, 1.00, 1.00, 0.95, 0.72, 0.68])
		_add_smooth_loft(12, sh_centers, sh_radii, sh_cols, sh_ba, sh_bb, sh_wa, 2.15, true, true)

		# Sleek angled side stripe down outer shorts leg
		_add_smooth_capsule(
			hip_bone, BONE_HIPS, 0.88,
			hip_pos + Vector3(side_s * thigh_r * 1.24, -shorts_len + 0.025 * hs, 0.0),
			hip_pos + Vector3(side_s * thigh_r * 1.16, -0.015 * hs, 0.0),
			0.015 * hs, trim_c, 6
		)

		# 2) Continuous 10-sided sculpted athletic leg: inner thigh -> quad -> 3-ring blended knee ->
		#    gastrocnemius calf swell -> crew sock -> ankle joint!
		var calf_c: Color = Color("#f4f6f8") if has_calf_sleeves else skin_c
		var sock_h: float = m.shin_len * (0.44 if (mismatched_socks and is_left) else 0.32)
		var sock_c: Color = trim_c if (mismatched_socks and not is_left) else Color("#f1f5f9")
		var stripe_c: Color = primary if (mismatched_socks and not is_left) else trim_c

		var leg_centers: PackedVector3Array = PackedVector3Array([
			ankle_pos + Vector3(0.0, 0.008 * hs, 0.0),                                # 0: ankle socket (inside collar)
			ankle_pos + Vector3(0.0, sock_h * 0.80, 0.002 * hs),                      # 1: sock body
			ankle_pos + Vector3(0.0, sock_h * 0.84, 0.002 * hs),                      # 2: stripe bottom (sharp!)
			ankle_pos + Vector3(0.0, sock_h * 0.96, 0.003 * hs),                      # 3: sock stripe top
			ankle_pos + Vector3(0.0, sock_h + 0.004 * hs, 0.004 * hs),                # 4: lower calf above sock (sharp!)
			ankle_pos.lerp(knee_pos, 0.66) + Vector3(0.0, 0.0, 0.014 * hs),           # 5: gastrocnemius calf bell!
			knee_pos + Vector3(0.0, -0.032 * hs, 0.002 * hs),                         # 6: below knee blend
			knee_pos + Vector3(0.0, 0.000, -0.006 * hs),                              # 7: kneecap / hinge center
			knee_pos + Vector3(0.0, 0.042 * hs, -0.002 * hs),                         # 8: lower quad above knee
			hip_pos.lerp(knee_pos, 0.56),                                             # 9: upper quad inside shorts
		])
		var leg_radii: PackedVector2Array = PackedVector2Array([
			Vector2(calf_r * 0.78, calf_r * 0.84),
			Vector2(calf_r * 0.90, calf_r * 0.95),
			Vector2(calf_r * 0.92, calf_r * 0.97),
			Vector2(calf_r * 0.95, calf_r * 0.99),
			Vector2(calf_r * 0.93, calf_r * 0.97),
			Vector2(calf_r * 1.12, calf_r * 1.18),
			Vector2(calf_r * 0.98, calf_r * 1.02),
			Vector2(calf_r * 1.02, calf_r * 1.06),
			Vector2(calf_r * 1.10, calf_r * 1.14),
			Vector2(thigh_r * 0.96, thigh_r * 0.98),
		])
		var leg_cols: PackedColorArray = PackedColorArray([
			MeshBuilder.tint_ao(sock_c, 0.88),
			sock_c,
			stripe_c,
			stripe_c,
			MeshBuilder.tint_ao(calf_c, 0.90),
			calf_c,
			MeshBuilder.tint_ao(calf_c, 0.94),
			skin_c if not has_calf_sleeves else calf_c,
			skin_c,
			MeshBuilder.tint_ao(skin_c, 0.86),
		])
		var leg_ba: PackedInt32Array = PackedInt32Array([
			ankle_bone, knee_bone, knee_bone, knee_bone, knee_bone,
			knee_bone,  knee_bone, knee_bone, hip_bone,  hip_bone,
		])
		var leg_bb: PackedInt32Array = PackedInt32Array([
			knee_bone, ankle_bone, knee_bone, knee_bone, knee_bone,
			knee_bone, hip_bone,   hip_bone,  knee_bone, hip_bone,
		])
		var leg_wa: PackedFloat32Array = PackedFloat32Array([
			0.55, 0.88, 0.96, 1.00, 1.00,
			1.00, 0.82, 0.50, 0.80, 1.00,
		])
		_add_smooth_loft(10, leg_centers, leg_radii, leg_cols, leg_ba, leg_bb, leg_wa, 2.0, true, true)

		# Optional sculpted athletic knee pad (smoothly blended across knee joint!)
		if has_knee_pads:
			var kp_c: PackedVector3Array = PackedVector3Array([
				knee_pos + Vector3(0.0, -0.068 * hs, -0.004 * hs),
				knee_pos + Vector3(0.0, 0.000, -0.012 * hs),
				knee_pos + Vector3(0.0, 0.062 * hs, -0.006 * hs),
			])
			var kp_r: PackedVector2Array = PackedVector2Array([
				Vector2(calf_r * 1.10, calf_r * 1.16),
				Vector2(calf_r * 1.18, calf_r * 1.24),
				Vector2(calf_r * 1.14, calf_r * 1.20),
			])
			var pad_c: Color = Color("#1c1f28")
			_add_smooth_loft(
				10, kp_c, kp_r, PackedColorArray([MeshBuilder.tint_ao(pad_c, 0.88), pad_c, pad_c]),
				PackedInt32Array([knee_bone, knee_bone, hip_bone]),
				PackedInt32Array([hip_bone,  hip_bone,  knee_bone]),
				PackedFloat32Array([0.85, 0.50, 0.82]), 2.05, true, true
			)

		# 3) Sleek contoured modern basketball sneaker grounded flush at Y = 0.0
		var shoe_upper: Color = primary.lerp(Color("#f8fafc"), 0.14)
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
		_build_contoured_basketball_sneaker(ankle_bone, ankle_pos, hs, shoe_upper, shoe_accent)


func _build_contoured_basketball_sneaker(
	ankle_bone: int,
	ankle_pos: Vector3,
	hs: float,
	upper_c: Color,
	accent_c: Color
) -> void:
	## Sleek 10-sided contoured modern basketball sneaker with sculpted sole curve, midsole,
	## rounded vamp/toe box, heel counter, padded ankle collar, and angled tongue (flush at Y = 0.0).
	var foot_w: float = 0.128 * hs
	var foot_l: float = 0.304 * hs
	var foot_z_off: float = -0.056 * hs
	var base_xz: Vector3 = Vector3(ankle_pos.x, 0.0, ankle_pos.z)
	var outsole_c: Color = Color("#1b1f29").lerp(accent_c, 0.12)
	var midsole_c: Color = Color("#f4f5f7")

	# Continuous 10-sided sole -> crisp midsole -> upper vamp -> collar base
	var shoe_c: PackedVector3Array = PackedVector3Array([
		base_xz + Vector3(0.0, 0.000, foot_z_off),                      # 0: flat traction outsole bottom (EXACT Y=0!)
		base_xz + Vector3(0.0, 0.013 * hs, foot_z_off),                 # 1: outsole top
		base_xz + Vector3(0.0, 0.016 * hs, foot_z_off + 0.002 * hs),    # 2: midsole bottom (sharp break!)
		base_xz + Vector3(0.0, 0.036 * hs, foot_z_off + 0.006 * hs),    # 3: midsole top
		base_xz + Vector3(0.0, 0.040 * hs, foot_z_off + 0.010 * hs),    # 4: upper vamp base (sharp break!)
		base_xz + Vector3(0.0, 0.068 * hs, foot_z_off + 0.024 * hs),    # 5: sleek vamp mid-rise
		base_xz + Vector3(0.0, 0.094 * hs, foot_z_off + 0.044 * hs),    # 6: upper arch / instep
		base_xz + Vector3(0.0, 0.132 * hs, 0.012 * hs),                 # 7: padded ankle collar
		base_xz + Vector3(0.0, 0.136 * hs, 0.014 * hs),                 # 8: collar rim base (sharp!)
		base_xz + Vector3(0.0, 0.150 * hs, 0.016 * hs),                 # 9: collar rim top
	])
	var shoe_r: PackedVector2Array = PackedVector2Array([
		Vector2(foot_w * 0.52, foot_l * 0.51),
		Vector2(foot_w * 0.53, foot_l * 0.52),
		Vector2(foot_w * 0.52, foot_l * 0.50),
		Vector2(foot_w * 0.51, foot_l * 0.49),
		Vector2(foot_w * 0.50, foot_l * 0.47),
		Vector2(foot_w * 0.47, foot_l * 0.42),
		Vector2(foot_w * 0.43, foot_l * 0.31),
		Vector2(foot_w * 0.44, foot_l * 0.21),
		Vector2(foot_w * 0.43, foot_l * 0.20),
		Vector2(foot_w * 0.41, foot_l * 0.19),
	])
	var shoe_col: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(outsole_c, 0.80),
		outsole_c,
		midsole_c,
		midsole_c,
		MeshBuilder.tint_ao(upper_c, 0.90),
		upper_c,
		upper_c.lerp(Color.WHITE, 0.05),
		upper_c.lerp(Color.WHITE, 0.07),
		accent_c,
		accent_c,
	])
	var b_a: PackedInt32Array = PackedInt32Array([ankle_bone, ankle_bone, ankle_bone, ankle_bone, ankle_bone, ankle_bone, ankle_bone, ankle_bone, ankle_bone, ankle_bone])
	var w_a: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
	_add_smooth_loft(10, shoe_c, shoe_r, shoe_col, b_a, b_a, w_a, 2.25, true, true)

	# Sleek rounded toe-box cap accent & structured heel counter
	_add_smooth_ellipsoid(
		ankle_bone, ankle_bone, 1.0,
		base_xz + Vector3(0.0, 0.044 * hs, foot_z_off - foot_l * 0.30),
		Vector3(foot_w * 0.47, 0.028 * hs, foot_l * 0.20),
		accent_c, 2, 10
	)
	_add_smooth_ellipsoid(
		ankle_bone, ankle_bone, 1.0,
		base_xz + Vector3(0.0, 0.072 * hs, foot_z_off + foot_l * 0.41),
		Vector3(foot_w * 0.48, 0.044 * hs, 0.042 * hs),
		accent_c.lerp(Color("#14171f"), 0.12), 2, 10
	)
	# Dynamic side quarter accent ribbon & sculpted tongue
	for side: int in [-1, 1]:
		var sf: float = float(side)
		_add_smooth_capsule(
			ankle_bone, ankle_bone, 1.0,
			base_xz + Vector3(sf * foot_w * 0.46, 0.056 * hs, foot_z_off - foot_l * 0.14),
			base_xz + Vector3(sf * foot_w * 0.45, 0.074 * hs, foot_z_off + foot_l * 0.24),
			0.012 * hs, accent_c, 5
		)
	_add_smooth_capsule(
		ankle_bone, ankle_bone, 1.0,
		base_xz + Vector3(0.0, 0.088 * hs, foot_z_off - 0.016 * hs),
		base_xz + Vector3(0.0, 0.152 * hs, foot_z_off + 0.022 * hs),
		foot_w * 0.24, accent_c, 6
	)


func _add_smooth_loft(
	segs: int,
	ring_centers: PackedVector3Array,
	ring_radii: PackedVector2Array,
	ring_colors: PackedColorArray,
	ring_bone_a: PackedInt32Array,
	ring_bone_b: PackedInt32Array,
	ring_weight_a: PackedFloat32Array,
	superellipse_p: float = 2.0,
	cap_bottom: bool = true,
	cap_top: bool = true
) -> void:
	## Continuous N-sided superellipse loft with true averaged smooth surface normals & 2-bone weights.
	var ring_count: int = ring_centers.size()
	var n_segs: int = clampi(segs, 6, 16)
	assert(ring_count >= 2 and ring_radii.size() == ring_count and ring_colors.size() == ring_count, "Smooth loft ring count mismatch")

	var ring_pts: Array[PackedVector3Array] = []
	var ring_nrms: Array[PackedVector3Array] = []
	ring_pts.resize(ring_count)
	ring_nrms.resize(ring_count)

	var exp_p: float = 2.0 / clampf(superellipse_p, 1.5, 4.0)
	var cos_lut: PackedFloat32Array = PackedFloat32Array()
	var sin_lut: PackedFloat32Array = PackedFloat32Array()
	cos_lut.resize(n_segs)
	sin_lut.resize(n_segs)
	for s: int in range(n_segs):
		var ang: float = TAU * float(s) / float(n_segs)
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		cos_lut[s] = signf(ca) * pow(absf(ca), exp_p)
		sin_lut[s] = signf(sa) * pow(absf(sa), exp_p)

	for r: int in range(ring_count):
		var pts: PackedVector3Array = PackedVector3Array()
		pts.resize(n_segs)
		var c_pos: Vector3 = ring_centers[r]
		var rx: float = maxf(0.001, ring_radii[r].x)
		var rz: float = maxf(0.001, ring_radii[r].y)
		for s: int in range(n_segs):
			pts[s] = c_pos + Vector3(cos_lut[s] * rx, 0.0, sin_lut[s] * rz)
		ring_pts[r] = pts

	# Compute smooth analytical normals from ring tangents & longitudinal profile slopes!
	for r: int in range(ring_count):
		var nrms: PackedVector3Array = PackedVector3Array()
		nrms.resize(n_segs)
		var r_prev: int = maxi(0, r - 1)
		var r_next: int = mini(ring_count - 1, r + 1)
		var pts_cur: PackedVector3Array = ring_pts[r]
		var pts_p: PackedVector3Array = ring_pts[r_prev]
		var pts_n: PackedVector3Array = ring_pts[r_next]
		for s: int in range(n_segs):
			var s_prev: int = (s - 1 + n_segs) % n_segs
			var s_next: int = (s + 1) % n_segs
			var t_ring: Vector3 = pts_cur[s_next] - pts_cur[s_prev]
			var t_long: Vector3 = pts_n[s] - pts_p[s]
			var n_vec: Vector3 = t_long.cross(t_ring)
			if n_vec.length_squared() < 1e-8:
				n_vec = pts_cur[s] - ring_centers[r]
			n_vec = n_vec.normalized()
			# Ensure outward radial orientation
			var rad: Vector3 = pts_cur[s] - ring_centers[r]
			if n_vec.dot(rad) < 0.0:
				n_vec = -n_vec
			nrms[s] = n_vec
		ring_nrms[r] = nrms

	for r: int in range(ring_count - 1):
		var b_pts: PackedVector3Array = ring_pts[r]
		var t_pts: PackedVector3Array = ring_pts[r + 1]
		var b_nrms: PackedVector3Array = ring_nrms[r]
		var t_nrms: PackedVector3Array = ring_nrms[r + 1]
		var bc: Color = ring_colors[r]
		var tc: Color = ring_colors[r + 1]
		var b_bones: PackedInt32Array = PackedInt32Array([ring_bone_a[r], ring_bone_b[r], 0, 0])
		var b_wts: PackedFloat32Array = PackedFloat32Array([ring_weight_a[r], 1.0 - ring_weight_a[r], 0.0, 0.0])
		var t_bones: PackedInt32Array = PackedInt32Array([ring_bone_a[r + 1], ring_bone_b[r + 1], 0, 0])
		var t_wts: PackedFloat32Array = PackedFloat32Array([ring_weight_a[r + 1], 1.0 - ring_weight_a[r + 1], 0.0, 0.0])

		for s: int in range(n_segs):
			var ns: int = (s + 1) % n_segs
			_emit_blend_tri(
				b_pts[ns], t_pts[ns], t_pts[s],
				bc, tc, tc,
				b_nrms[ns], t_nrms[ns], t_nrms[s],
				b_bones, b_wts, t_bones, t_wts, t_bones, t_wts
			)
			_emit_blend_tri(
				b_pts[ns], t_pts[s], b_pts[s],
				bc, tc, bc,
				b_nrms[ns], t_nrms[s], b_nrms[s],
				b_bones, b_wts, t_bones, t_wts, b_bones, b_wts
			)

	if cap_bottom:
		var bc0: Color = ring_colors[0]
		var b0: PackedInt32Array = PackedInt32Array([ring_bone_a[0], ring_bone_b[0], 0, 0])
		var w0: PackedFloat32Array = PackedFloat32Array([ring_weight_a[0], 1.0 - ring_weight_a[0], 0.0, 0.0])
		var ctr: Vector3 = ring_centers[0]
		var pts0: PackedVector3Array = ring_pts[0]
		for s: int in range(n_segs):
			var ns: int = (s + 1) % n_segs
			_emit_blend_tri(ctr, pts0[ns], pts0[s], bc0, bc0, bc0, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, b0, w0, b0, w0, b0, w0)

	if cap_top:
		var ti: int = ring_count - 1
		var tcn: Color = ring_colors[ti]
		var bn: PackedInt32Array = PackedInt32Array([ring_bone_a[ti], ring_bone_b[ti], 0, 0])
		var wn: PackedFloat32Array = PackedFloat32Array([ring_weight_a[ti], 1.0 - ring_weight_a[ti], 0.0, 0.0])
		var ctr_t: Vector3 = ring_centers[ti]
		var pts_t: PackedVector3Array = ring_pts[ti]
		for s: int in range(n_segs):
			var ns: int = (s + 1) % n_segs
			_emit_blend_tri(ctr_t, pts_t[s], pts_t[ns], tcn, tcn, tcn, Vector3.UP, Vector3.UP, Vector3.UP, bn, wn, bn, wn, bn, wn)


func _add_smooth_ellipsoid(
	bone_a: int,
	bone_b: int,
	weight_a: float,
	center: Vector3,
	radii: Vector3,
	color: Color,
	rings: int = 3,
	segs: int = 10
) -> void:
	var r_cnt: int = clampi(rings, 2, 6)
	var s_cnt: int = clampi(segs, 6, 14)
	var bones: PackedInt32Array = PackedInt32Array([bone_a, bone_b, 0, 0])
	var wts: PackedFloat32Array = PackedFloat32Array([weight_a, 1.0 - weight_a, 0.0, 0.0])

	for r: int in range(r_cnt):
		var phi0: float = -PI * 0.5 + PI * float(r) / float(r_cnt)
		var phi1: float = -PI * 0.5 + PI * float(r + 1) / float(r_cnt)
		var c0: Color = MeshBuilder.tint_ao(color, lerpf(0.84, 1.0, float(r) / float(r_cnt)))
		var c1: Color = MeshBuilder.tint_ao(color, lerpf(0.84, 1.0, float(r + 1) / float(r_cnt)))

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
				_emit_blend_tri(p00, p11, p10, c0, c1, c1, n00, n11, n10, bones, wts, bones, wts, bones, wts)
			elif r == r_cnt - 1:
				_emit_blend_tri(p10, p00, p01, c1, c0, c0, n10, n00, n01, bones, wts, bones, wts, bones, wts)
			else:
				_emit_blend_tri(p01, p11, p10, c0, c1, c1, n01, n11, n10, bones, wts, bones, wts, bones, wts)
				_emit_blend_tri(p01, p10, p00, c0, c1, c0, n01, n10, n00, bones, wts, bones, wts, bones, wts)


func _add_smooth_capsule(
	bone_a: int,
	bone_b: int,
	weight_a: float,
	p_start: Vector3,
	p_end: Vector3,
	radius: float,
	color: Color,
	segs: int = 6
) -> void:
	var axis: Vector3 = p_end - p_start
	var length: float = axis.length()
	if length < 0.0005 or radius <= 0.0005:
		return
	var dir: Vector3 = axis / length
	var ref_up: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.9 else Vector3.UP
	var tan_u: Vector3 = dir.cross(ref_up).normalized()
	var tan_v: Vector3 = dir.cross(tan_u).normalized()

	var n_segs: int = clampi(segs, 5, 10)
	var bones: PackedInt32Array = PackedInt32Array([bone_a, bone_b, 0, 0])
	var wts: PackedFloat32Array = PackedFloat32Array([weight_a, 1.0 - weight_a, 0.0, 0.0])
	var c_low: Color = MeshBuilder.tint_ao(color, 0.90)

	var ring_a: PackedVector3Array = PackedVector3Array()
	var ring_b: PackedVector3Array = PackedVector3Array()
	var ring_n: PackedVector3Array = PackedVector3Array()
	ring_a.resize(n_segs)
	ring_b.resize(n_segs)
	ring_n.resize(n_segs)
	for s: int in range(n_segs):
		var ang: float = TAU * float(s) / float(n_segs)
		var radial: Vector3 = (tan_u * cos(ang) + tan_v * sin(ang)).normalized()
		ring_n[s] = radial
		ring_a[s] = p_start + radial * radius
		ring_b[s] = p_end + radial * radius

	var cap_a: Vector3 = p_start - dir * (radius * 0.65)
	var cap_b: Vector3 = p_end + dir * (radius * 0.65)
	for s: int in range(n_segs):
		var ns: int = (s + 1) % n_segs
		_emit_blend_tri(ring_a[s], ring_b[s], ring_b[ns], c_low, color, color, ring_n[s], ring_n[s], ring_n[ns], bones, wts, bones, wts, bones, wts)
		_emit_blend_tri(ring_a[s], ring_b[ns], ring_a[ns], c_low, color, c_low, ring_n[s], ring_n[ns], ring_n[ns], bones, wts, bones, wts, bones, wts)
		_emit_blend_tri(cap_a, ring_a[s], ring_a[ns], c_low, c_low, c_low, -dir, ring_n[s], ring_n[ns], bones, wts, bones, wts, bones, wts)
		_emit_blend_tri(cap_b, ring_b[ns], ring_b[s], color, color, color, dir, ring_n[ns], ring_n[s], bones, wts, bones, wts, bones, wts)


func _emit_blend_tri(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	b0: PackedInt32Array,
	w0: PackedFloat32Array,
	b1: PackedInt32Array,
	w1: PackedFloat32Array,
	b2: PackedInt32Array,
	w2: PackedFloat32Array
) -> void:
	if _triangle_count >= MAX_TRIANGLES:
		return
	var e1: Vector3 = p1 - p0
	var e2: Vector3 = p2 - p0
	if e2.cross(e1).length_squared() <= 1e-11:
		return
	_emit_skinned_vert(p0, n0, c0, b0, w0)
	_emit_skinned_vert(p1, n1, c1, b1, w1)
	_emit_skinned_vert(p2, n2, c2, b2, w2)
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
	_st.set_uv(Vector2.ZERO)
	_st.set_color(color)
	_st.set_bones(bones)
	_st.set_weights(weights)
	_st.add_vertex(pos)


static func _stylize_skin_for_cel(raw_skin: Color) -> Color:
	var luma: float = raw_skin.get_luminance()
	if luma < 0.24:
		var lift_t: float = clampf((0.24 - luma) / 0.14, 0.0, 1.0) * 0.42
		return raw_skin.lerp(Color("#8c5c42"), lift_t)
	return raw_skin


static func _pick_hair_color(player: PlayerData) -> Color:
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
