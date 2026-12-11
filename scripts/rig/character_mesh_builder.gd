class_name CharacterMeshBuilder
extends RefCounted
## Procedural sculpted Athletic Street-2K low-poly basketball character mesh generator.
## Builds a SINGLE rigid-weighted ArrayMesh driven by a 17-bone internal Skeleton3D (<= 4 draw
## calls per player total including outline next_pass, 5x7 jersey glyph strip, and contact shadow).
## Emits smooth outward corner normals in NORMAL so outline_hull.gdshader extrudes watertight
## 2px silhouettes across animated limbs while toon_flat.gdshader derives crisp flat facets.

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
const TORSO_BEVEL_RATIO: float = 0.20
const TORSO_WAIST_DEPTH_RATIO: float = 0.85
const CHEST_SPLIT_FRAC: float = 0.28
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
	var head_w: float = 0.208
	var head_h: float = 0.246
	var head_d: float = 0.224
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

	# Longer athletic basketball legs relative to a taut V-tapered torso
	m.ankle_y = 0.092 * m.h_scale
	m.hip_y = body.hip_height_ratio * h
	var leg_span: float = maxf(0.45, m.hip_y - m.ankle_y)
	m.thigh_len = leg_span * 0.515
	m.shin_len = leg_span * 0.485

	m.spine_y = m.hip_y + 0.044 * h
	m.torso_h = body.torso_length_ratio * h
	m.chest_local_y = m.torso_h * CHEST_SPLIT_FRAC
	m.chest_y = m.spine_y + m.chest_local_y
	m.shoulder_y = m.spine_y + m.torso_h * 0.85
	m.neck_y = m.spine_y + m.torso_h
	var neck_h: float = 0.042 * h
	m.head_y = m.neck_y + neck_h

	# Athletic V-taper: broad sloped shoulders tapering cleanly into a trim waist
	var span_shoulder_boost: float = 1.0 + float(player.wingspan_delta_in) * 0.008
	m.chest_width = body.shoulder_width_m * 0.94 * m.h_scale * body.torso_width_scale * m.girth
	m.waist_width = m.chest_width * 0.68
	m.torso_depth = 0.224 * m.h_scale * body.torso_depth_scale * m.girth
	m.shoulder_x = (m.chest_width * 0.47 + 0.032 * m.h_scale * m.limb_scale) * span_shoulder_boost
	m.hip_x = m.waist_width * 0.41

	m.upper_arm_len = body.upper_arm_length_ratio * h * m.arm_scale
	m.forearm_len = body.forearm_length_ratio * h * m.arm_scale

	# Athletic 1.16x stylized Street-2K head proportions (oval cranium + tapered jawline)
	var head_factor: float = clampf(player.head_scale / BodyTypeData.DEFAULT_HEAD_SCALE, 0.78, 1.35)
	var head_base_scale: float = lerpf(1.0, m.h_scale, 0.62) * head_factor
	m.head_w = 0.208 * head_base_scale
	m.head_h = 0.246 * head_base_scale
	m.head_d = 0.224 * head_base_scale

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
	_suppress_outline = false

	var raw_skin_c: Color = BodyTypeData.get_skin_color(player.skin_swatch_idx)
	var skin_c: Color = _stylize_skin_for_toon(raw_skin_c)
	var jersey_primary: Color = team.primary_color if team != null else Color("#1D4ED8")
	var jersey_accent: Color = team.accent_color if team != null else Color("#F8FAFC")
	# Ensure crisp collar/trim contrast if primary & accent are close in value
	var trim_color: Color = jersey_accent
	if absf(jersey_primary.get_luminance() - jersey_accent.get_luminance()) < 0.14:
		trim_color = Color("#F8FAFC") if jersey_primary.get_luminance() < 0.5 else Color("#18181B")
	var shorts_primary: Color = jersey_primary.lerp(Color("#10131A"), 0.08)
	var hair_c: Color = _pick_hair_color(player)

	var acc_flags: Dictionary[String, bool] = _parse_accessories(player.accessories)

	_build_torso_and_jersey(m, skin_c, jersey_primary, trim_color)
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
	if absf(jersey_primary.get_luminance() - glyph_color.get_luminance()) < 0.28:
		glyph_color = Color("#F8FAFC") if jersey_primary.get_luminance() < 0.45 else Color("#14161D")

	var number_text: String = player.jersey_number.strip_edges()
	if number_text.is_empty():
		number_text = "0"

	var back_name: String = _extract_jersey_last_name(player)

	# Local to Skeleton3D 'chest' bone! Torso spans y=-chest_local_y to y=torso_h-chest_local_y, facing -Z (front) and +Z (back).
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


func _build_torso_and_jersey(m: RigMetrics, skin_c: Color, primary: Color, trim: Color) -> void:
	var spine_pos: Vector3 = m.joint_rest_globals[BONE_SPINE]

	# 1a) Lower torso / waist segment (BONE_SPINE): 0.00 -> CHEST_SPLIT_FRAC + overlap for gap-free twist
	var lower_top_f: float = minf(1.0, CHEST_SPLIT_FRAC + 0.04)
	var lower_h: float = m.torso_h * lower_top_f
	var lower_center: Vector3 = spine_pos + Vector3(0.0, lower_h * 0.50, 0.0)
	var lower_top_w: float = lerpf(m.waist_width, m.chest_width, lower_top_f)
	var lower_top_d: float = m.torso_depth * lerpf(TORSO_WAIST_DEPTH_RATIO, 1.0, lower_top_f)
	_add_tapered_prism(
		BONE_SPINE,
		lower_center,
		Vector2(m.waist_width, m.torso_depth * TORSO_WAIST_DEPTH_RATIO),
		Vector2(lower_top_w * 0.992, lower_top_d * 0.992),
		lower_h,
		primary,
		0.84,
		TORSO_BEVEL_RATIO
	)

	# 1b) Upper ribcage / chest segment (BONE_CHEST): CHEST_SPLIT_FRAC - overlap -> 1.00 (exact linear taper for flush 5x7 glyphs!)
	var upper_bot_f: float = maxf(0.0, CHEST_SPLIT_FRAC - 0.03)
	var upper_h: float = m.torso_h * (1.0 - upper_bot_f)
	var upper_center: Vector3 = spine_pos + Vector3(0.0, m.torso_h * upper_bot_f + upper_h * 0.50, 0.0)
	var upper_bot_w: float = lerpf(m.waist_width, m.chest_width, upper_bot_f)
	var upper_bot_d: float = m.torso_depth * lerpf(TORSO_WAIST_DEPTH_RATIO, 1.0, upper_bot_f)
	_add_tapered_prism(
		BONE_CHEST,
		upper_center,
		Vector2(upper_bot_w, upper_bot_d),
		Vector2(m.chest_width, m.torso_depth),
		upper_h,
		primary,
		0.92,
		TORSO_BEVEL_RATIO
	)

	# 2) Natural sloped trapezius & upper-chest skin yoke bridging chest into neck & deltoids
	_add_tapered_prism(
		BONE_CHEST,
		spine_pos + Vector3(0.0, m.torso_h + 0.012 * m.h_scale, 0.004 * m.h_scale),
		Vector2(m.chest_width * 0.74, m.torso_depth * 0.72),
		Vector2(m.chest_width * 0.34, m.torso_depth * 0.44),
		0.044 * m.h_scale,
		skin_c.lerp(Color("#1a1410"), 0.06),
		0.88,
		0.32
	)

	# 3) Clean draped basketball jersey details (V-collar, back collar, shoulder straps, armhole trim & side panels)
	_suppress_outline = true
	var front_top_z: float = -get_torso_surface_z(m, 0.94)
	var back_top_z: float = get_torso_surface_z(m, 0.94)
	var collar_y: float = spine_pos.y + m.torso_h - 0.022 * m.h_scale

	# Exposed V-neck chest skin triangle nestled inside the collar trim
	_add_skinned_box(
		BONE_CHEST,
		Vector3(0.0, collar_y + 0.006 * m.h_scale, front_top_z - 0.001),
		Vector3(m.chest_width * 0.24, 0.056 * m.h_scale, 0.018 * m.h_scale),
		skin_c,
		Vector3(0.14, 0.0, 0.0),
		0.92
	)

	# Crisp basketball V-neck collar piping (left & right angled legs meeting at sternum)
	for side: int in [-1, 1]:
		var s_f: float = float(side)
		_add_skinned_box(
			BONE_CHEST,
			Vector3(s_f * m.chest_width * 0.095, collar_y - 0.006 * m.h_scale, front_top_z - 0.004),
			Vector3(m.chest_width * 0.22, 0.022 * m.h_scale, 0.018 * m.h_scale),
			trim,
			Vector3(0.14, 0.0, s_f * 0.48),
			0.95
		)
	# Back collar rib
	_add_skinned_box(
		BONE_CHEST,
		Vector3(0.0, spine_pos.y + m.torso_h - 0.008 * m.h_scale, back_top_z - 0.004),
		Vector3(m.chest_width * 0.34, 0.024 * m.h_scale, 0.022 * m.h_scale),
		trim,
		Vector3(-0.08, 0.0, 0.0),
		0.95
	)

	# Contoured athletic side-panel inserts (split across spine/chest), armhole piping & sloped shoulder straps
	var strap_c: Color = primary.lerp(trim, 0.22)
	for side: int in [-1, 1]:
		var s_f: float = float(side)
		var side_low_x: float = s_f * (lerpf(m.waist_width, m.chest_width, 0.17) * 0.485)
		var side_up_x: float = s_f * (lerpf(m.waist_width, m.chest_width, 0.56) * 0.485)
		# Lower waist side-panel insert (BONE_SPINE)
		_add_skinned_box(
			BONE_SPINE,
			spine_pos + Vector3(side_low_x, m.torso_h * 0.17, 0.0),
			Vector3(0.026 * m.h_scale, m.torso_h * 0.22, m.torso_depth * 0.32),
			trim,
			Vector3(0.0, 0.0, s_f * -0.115),
			0.86
		)
		# Upper ribcage side-panel insert (BONE_CHEST)
		_add_skinned_box(
			BONE_CHEST,
			spine_pos + Vector3(side_up_x, m.torso_h * 0.56, 0.0),
			Vector3(0.028 * m.h_scale, m.torso_h * 0.52, m.torso_depth * 0.34),
			trim,
			Vector3(0.0, 0.0, s_f * -0.115),
			0.88
		)
		# Armhole contrast binding loop around upper shoulder cut
		_add_skinned_box(
			BONE_CHEST,
			spine_pos + Vector3(s_f * m.chest_width * 0.475, m.torso_h * 0.80, 0.0),
			Vector3(0.022 * m.h_scale, m.torso_h * 0.26, m.torso_depth * 0.56),
			trim,
			Vector3(0.0, 0.0, s_f * -0.14),
			0.92
		)
		# Sloped basketball jersey shoulder strap hugging trapezius smoothly
		_add_skinned_box(
			BONE_CHEST,
			spine_pos + Vector3(s_f * m.chest_width * 0.33, m.torso_h * 0.995, 0.0),
			Vector3(m.chest_width * 0.25, 0.032 * m.h_scale, m.torso_depth * 0.62),
			strap_c,
			Vector3(0.0, 0.0, s_f * -0.18),
			0.92
		)

	# Subtle draped jersey lower hem slightly tucking into shorts waistband (BONE_SPINE)
	_add_tapered_prism(
		BONE_SPINE,
		spine_pos + Vector3(0.0, 0.016 * m.h_scale, 0.0),
		Vector2(m.waist_width * 1.03, m.torso_depth * TORSO_WAIST_DEPTH_RATIO * 1.03),
		Vector2(m.waist_width * 1.01, m.torso_depth * TORSO_WAIST_DEPTH_RATIO * 1.01),
		0.036 * m.h_scale,
		primary.lerp(Color("#0f1218"), 0.08),
		0.84,
		TORSO_BEVEL_RATIO
	)
	_suppress_outline = false


func _build_hips_and_shorts(m: RigMetrics, shorts_c: Color, trim: Color) -> void:
	var hips_pos: Vector3 = m.joint_rest_globals[BONE_HIPS]
	var pelvis_h: float = 0.135 * m.h_scale

	# Sleek thin elastic athletic waistband (replaces old chunky white belt!)
	var band_y: float = hips_pos.y + pelvis_h * 0.48
	_add_tapered_prism(
		BONE_HIPS,
		Vector3(0.0, band_y, 0.0),
		Vector2(m.waist_width * 1.04, m.torso_depth * 0.90),
		Vector2(m.waist_width * 1.02, m.torso_depth * 0.88),
		0.024 * m.h_scale,
		shorts_c.lerp(trim, 0.55),
		0.90,
		0.24
	)
	# Subtle front waistband center notch
	_suppress_outline = true
	_add_skinned_box(
		BONE_HIPS,
		Vector3(0.0, band_y, -m.torso_depth * 0.445),
		Vector3(0.036 * m.h_scale, 0.022 * m.h_scale, 0.016 * m.h_scale),
		trim
	)
	_suppress_outline = false

	# Contoured athletic upper-shorts pelvis (trim hip silhouette that feeds cleanly into loose shorts legs)
	var rings_c: PackedVector3Array = PackedVector3Array([
		hips_pos + Vector3(0.0, -pelvis_h * 0.52, 0.004 * m.h_scale),
		hips_pos + Vector3(0.0, -pelvis_h * 0.08, 0.006 * m.h_scale),
		hips_pos + Vector3(0.0, pelvis_h * 0.40, 0.0),
	])
	var rings_s: PackedVector2Array = PackedVector2Array([
		Vector2(m.waist_width * 1.08, m.torso_depth * 0.94),
		Vector2(m.waist_width * 1.12, m.torso_depth * 0.98),
		Vector2(m.waist_width * 1.03, m.torso_depth * 0.90),
	])
	var rings_col: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(shorts_c, 0.78),
		MeshBuilder.tint_ao(shorts_c, 0.90),
		shorts_c,
	])
	_add_lofted_tube(BONE_HIPS, rings_c, rings_s, rings_col, 0.26, true, true)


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
	var neck_h: float = maxf(0.068, head_pos.y - neck_pos.y + 0.028 * m.h_scale)
	var neck_r: float = 0.086 * m.h_scale * lerpf(1.0, m.limb_scale, 0.75)

	# Sculpted athletic neck tapering smoothly from collarbones to jaw base
	_add_tapered_prism(
		BONE_NECK,
		neck_pos + Vector3(0.0, neck_h * 0.44, 0.006 * m.h_scale),
		Vector2(neck_r * 1.18, neck_r * 1.14),
		Vector2(neck_r * 0.96, neck_r * 1.00),
		neck_h,
		skin_c.lerp(Color("#1a1410"), 0.09),
		0.76,
		0.32
	)

	# Faceted 5-ring Street-2K athletic low-poly head (tapered chin -> crisp jaw -> cheekbones -> brow -> dome)
	var hw: float = m.head_w
	var hh: float = m.head_h
	var hd: float = m.head_d

	var head_rings_c: PackedVector3Array = PackedVector3Array([
		head_pos + Vector3(0.0, hh * 0.03, -hd * 0.10),  # 0: tapered athletic chin
		head_pos + Vector3(0.0, hh * 0.23, -hd * 0.04),  # 1: sculpted jawline / mouth
		head_pos + Vector3(0.0, hh * 0.50, -hd * 0.015), # 2: cheekbones / eye-socket level
		head_pos + Vector3(0.0, hh * 0.77, 0.002),       # 3: brow / temple
		head_pos + Vector3(0.0, hh * 0.98, hd * 0.025),  # 4: rounded cranium crown
	])
	var head_rings_s: PackedVector2Array = PackedVector2Array([
		Vector2(hw * 0.48, hd * 0.58),
		Vector2(hw * 0.80, hd * 0.86),
		Vector2(hw * 1.00, hd * 0.98),
		Vector2(hw * 0.97, hd * 1.00),
		Vector2(hw * 0.68, hd * 0.76),
	])
	var head_rings_col: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(skin_c, 0.82),
		MeshBuilder.tint_ao(skin_c, 0.90),
		skin_c,
		skin_c.lerp(Color.WHITE, 0.03),
		skin_c.lerp(Color.WHITE, 0.04),
	])
	_add_lofted_tube(BONE_HEAD, head_rings_c, head_rings_s, head_rings_col, 0.30, true, true)

	# Front face plane sits cleanly on Ring 2..3 surface (-Z)
	var eye_y: float = head_pos.y + hh * 0.56
	var eye_x: float = hw * 0.22
	var face_z: float = -hd * 0.502

	# Expressive facial sculpture (outline suppressed -> razor-clean athletic face with zero speckles!)
	_suppress_outline = true
	var brow_c: Color = Color("#12100f") if skin_c.get_luminance() < 0.14 else hair_c
	var brow_shelf_c: Color = skin_c.lerp(Color.WHITE, 0.07)
	var shadow_skin_c: Color = skin_c.lerp(Color("#1a0e0a"), 0.24)

	# Sculpted brow ridge plane & subtle orbital shadow creating real face structure
	_add_skinned_box(
		BONE_HEAD,
		Vector3(0.0, eye_y + hh * 0.105, face_z - 0.004),
		Vector3(hw * 0.66, hh * 0.068, 0.022),
		brow_shelf_c,
		Vector3(0.10, 0.0, 0.0),
		0.92
	)
	# Subtle cheekbone planes beneath each eye
	for side: int in [-1, 1]:
		var s_f: float = float(side)
		_add_skinned_box(
			BONE_HEAD,
			Vector3(s_f * hw * 0.29, eye_y - hh * 0.115, face_z + 0.010),
			Vector3(hw * 0.22, hh * 0.085, 0.022),
			brow_shelf_c,
			Vector3(0.08, s_f * -0.26, s_f * 0.08),
			0.92
		)
		# Angled expressive athletic eyebrow
		_add_skinned_box(
			BONE_HEAD,
			Vector3(s_f * eye_x, eye_y + hh * 0.102, face_z - 0.014),
			Vector3(hw * 0.23, hh * 0.036, 0.014),
			brow_c,
			Vector3(0.0, s_f * -0.10, s_f * -0.11)
		)
		# Upper eyelid lash bar (defines confident stylized Street-2K eye shape!)
		_add_skinned_box(
			BONE_HEAD,
			Vector3(s_f * eye_x, eye_y + hh * 0.032, face_z - 0.012),
			Vector3(hw * 0.185, hh * 0.022, 0.012),
			Color("#14151c"),
			Vector3(0.0, s_f * -0.10, s_f * -0.05)
		)
		# Clean stylized sclera plane
		_add_skinned_box(
			BONE_HEAD,
			Vector3(s_f * eye_x, eye_y - hh * 0.004, face_z - 0.007),
			Vector3(hw * 0.172, hh * 0.058, 0.010),
			Color("#f6f8fb"),
			Vector3(0.0, s_f * -0.10, 0.0)
		)
		# Crisp iris/pupil plane (centered cleanly with subtle inward gaze focus)
		_add_skinned_box(
			BONE_HEAD,
			Vector3(s_f * (eye_x - hw * 0.012), eye_y - hh * 0.004, face_z - 0.013),
			Vector3(hw * 0.088, hh * 0.054, 0.009),
			Color("#15171e"),
			Vector3(0.0, s_f * -0.10, 0.0)
		)

	# Sculpted tapered nose bridge & distinct lower nose tip wedge
	_add_tapered_prism(
		BONE_HEAD,
		Vector3(0.0, eye_y - hh * 0.075, face_z - 0.015),
		Vector2(hw * 0.155, 0.036),
		Vector2(hw * 0.085, 0.022),
		hh * 0.18,
		skin_c.lerp(Color.WHITE, 0.08),
		0.84,
		0.26
	)

	# Defined athletic mouth / lip shadow + subtle chin crease
	_add_skinned_box(
		BONE_HEAD,
		Vector3(0.0, head_pos.y + hh * 0.255, -hd * 0.458),
		Vector3(hw * 0.26, hh * 0.028, 0.014),
		skin_c.lerp(Color("#1a0e0a"), 0.44),
		Vector3(0.08, 0.0, 0.0)
	)
	_add_skinned_box(
		BONE_HEAD,
		Vector3(0.0, head_pos.y + hh * 0.215, -hd * 0.445),
		Vector3(hw * 0.16, hh * 0.018, 0.012),
		shadow_skin_c
	)
	_suppress_outline = false

	# Sculpted ears angled naturally back along the cheekbones (keep silhouette outline)
	for side: int in [-1, 1]:
		var s_f: float = float(side)
		_add_tapered_prism(
			BONE_HEAD,
			Vector3(s_f * (hw * 0.505), eye_y - hh * 0.04, 0.012),
			Vector2(0.024, 0.038),
			Vector2(0.032, 0.056),
			hh * 0.21,
			skin_c.lerp(Color("#1a1410"), 0.08),
			0.82,
			0.28
		)

	# Optional athletic headband (from accessories OR headband_fro hair style)
	var has_headband: bool = acc_flags.get("headband", false) or hair_style == &"headband_fro"
	if has_headband:
		var hb_color: Color = Color("#f8fafc") if acc_flags.get("white_headband", false) else trim_c
		_add_tapered_prism(
			BONE_HEAD,
			Vector3(0.0, head_pos.y + hh * 0.76, 0.002),
			Vector2(hw * 1.04, hd * 1.05),
			Vector2(hw * 1.01, hd * 1.03),
			hh * 0.145,
			hb_color,
			0.94,
			0.28
		)

	# Build one of the 12 canonical procedural hair/headwear styles calibrated to the 1.16x faceted skull
	_build_hair_style(m, head_pos, hair_style, hair_c, trim_c)


func _build_hair_style(
	m: RigMetrics,
	head_pos: Vector3,
	style: StringName,
	hair_c: Color,
	trim_c: Color
) -> void:
	var top_y: float = head_pos.y + m.head_h * 0.90
	var hw: float = m.head_w
	var hh: float = m.head_h
	var hd: float = m.head_d

	# Subtle temple/sideburn hairline taper for natural Street-2K framing (except bald/beanie/cap)
	if style != &"bald_clean" and style != &"beanie_knit" and style != &"snapback_cap":
		_suppress_outline = true
		for side: int in [-1, 1]:
			_add_skinned_box(
				BONE_HEAD,
				Vector3(float(side) * hw * 0.478, head_pos.y + hh * 0.72, -hd * 0.12),
				Vector3(0.018, hh * 0.20, hd * 0.34),
				hair_c.lerp(Color("#3a342f"), 0.18)
			)
		_suppress_outline = false

	match style:
		&"bald_clean":
			_add_poly_dome(BONE_HEAD, Vector3(0.0, top_y - hh * 0.06, 0.0), Vector3(hw * 0.45, hh * 0.13, hd * 0.46), Color(1, 1, 1, 0), 2, 8, true)
			return
		&"buzz_cut":
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.01, 0.008),
				Vector2(hw * 1.01, hd * 1.03),
				Vector2(hw * 0.76, hd * 0.84),
				hh * 0.24,
				hair_c,
				0.92,
				0.30
			)
		&"short_fade":
			# Tapered fade sides + crisp athletic flat-contour crown
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.02, 0.008),
				Vector2(hw * 1.01, hd * 1.03),
				Vector2(hw * 0.94, hd * 0.98),
				hh * 0.22,
				hair_c.lerp(Color("#44403c"), 0.18),
				0.90,
				0.28
			)
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.13, -0.004),
				Vector2(hw * 0.94, hd * 0.98),
				Vector2(hw * 0.86, hd * 0.90),
				hh * 0.15,
				hair_c,
				0.94,
				0.24
			)
		&"high_top":
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.23, 0.0),
				Vector2(hw * 0.92, hd * 0.96),
				Vector2(hw * 1.04, hd * 1.02),
				hh * 0.46,
				hair_c,
				0.88,
				0.18
			)
		&"cornrows":
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.04, 0.01),
				Vector2(hw * 0.99, hd * 1.01),
				Vector2(hw * 0.86, hd * 0.92),
				hh * 0.16,
				hair_c.lerp(Color("#3a322c"), 0.25),
				0.92,
				0.28
			)
			for row_i: int in range(5):
				var rx: float = (-0.34 + float(row_i) * 0.17) * hw
				var arch_y: float = (1.0 - absf(float(row_i) - 2.0) * 0.18) * hh * 0.10
				_add_skinned_box(
					BONE_HEAD,
					Vector3(rx, top_y + arch_y, 0.02),
					Vector3(hw * 0.11, hh * 0.11, hd * 1.04),
					hair_c
				)
				_add_skinned_box(
					BONE_HEAD,
					Vector3(rx, head_pos.y + hh * 0.56, hd * 0.53),
					Vector3(hw * 0.09, hh * 0.44, 0.044),
					hair_c,
					Vector3(0.18, 0.0, 0.0),
					0.82
				)
		&"dreads_tied":
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.04, 0.01),
				Vector2(hw * 1.02, hd * 1.04),
				Vector2(hw * 0.90, hd * 0.94),
				hh * 0.25,
				hair_c,
				0.88,
				0.26
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.06, hd * 0.49),
				Vector3(hw * 0.46, hh * 0.11, 0.075),
				trim_c
			)
			for lock_i: int in range(5):
				var lx: float = (-0.28 + float(lock_i) * 0.14) * hw
				var lz_off: float = 0.036 if lock_i % 2 == 0 else -0.018
				_add_skinned_box(
					BONE_HEAD,
					Vector3(lx, head_pos.y + hh * 0.62, hd * 0.62 + lz_off),
					Vector3(hw * 0.11, hh * 0.60, 0.062),
					hair_c,
					Vector3(0.28, 0.0, (float(lock_i) - 2.0) * 0.06),
					0.78
				)
		&"afro_pick":
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.12, 0.015),
				Vector3(hw * 0.76, hh * 0.48, hd * 0.76),
				hair_c,
				3,
				10
			)
			var pick_c: Color = Color("#f7d674")
			_add_skinned_box(
				BONE_HEAD,
				Vector3(hw * 0.58, top_y + hh * 0.54, 0.02),
				Vector3(0.038, 0.135, 0.020),
				pick_c,
				Vector3(0.0, 0.0, -0.58)
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(hw * 0.74, top_y + hh * 0.66, 0.02),
				Vector3(0.098, 0.080, 0.024),
				pick_c.lerp(Color("#d97706"), 0.22),
				Vector3(0.0, 0.0, -0.58)
			)
		&"shaggy_mop":
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.06, 0.012),
				Vector3(hw * 0.62, hh * 0.30, hd * 0.62),
				hair_c,
				3,
				10
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(-hw * 0.08, top_y - hh * 0.08, -hd * 0.43),
				Vector3(hw * 0.86, hh * 0.22, hd * 0.28),
				hair_c.lerp(Color.WHITE, 0.05),
				Vector3(-0.22, 0.0, 0.14),
				0.88
			)
			for side: int in [-1, 1]:
				_add_skinned_box(
					BONE_HEAD,
					Vector3(float(side) * hw * 0.49, head_pos.y + hh * 0.65, 0.05),
					Vector3(0.068, hh * 0.42, hd * 0.62),
					hair_c,
					Vector3(0.0, 0.0, float(side) * -0.10),
					0.84
				)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, head_pos.y + hh * 0.56, hd * 0.49),
				Vector3(hw * 0.94, hh * 0.46, 0.088),
				hair_c,
				Vector3(0.14, 0.0, 0.0),
				0.80
			)
		&"slick_back":
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.07, 0.036),
				Vector2(hw * 1.00, hd * 1.08),
				Vector2(hw * 0.84, hd * 0.94),
				hh * 0.27,
				hair_c,
				0.90,
				0.26
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.14, 0.082),
				Vector3(hw * 0.82, hh * 0.17, hd * 0.90),
				hair_c.lerp(Color.WHITE, 0.06),
				Vector3(-0.18, 0.0, 0.0)
			)
			for side: int in [-1, 1]:
				_add_skinned_box(
					BONE_HEAD,
					Vector3(float(side) * hw * 0.48, head_pos.y + hh * 0.68, 0.02),
					Vector3(0.038, hh * 0.34, hd * 0.68),
					hair_c
				)
		&"headband_fro":
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.15, 0.01),
				Vector3(hw * 0.72, hh * 0.44, hd * 0.70),
				hair_c,
				3,
				10
			)
		&"beanie_knit":
			var beanie_c: Color = trim_c.lerp(Color("#2a2d36"), 0.25)
			var cuff_c: Color = beanie_c.lerp(Color("#15161c"), 0.22)
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.08, 0.005),
				Vector2(hw * 1.10, hd * 1.12),
				Vector2(hw * 1.06, hd * 1.08),
				hh * 0.22,
				cuff_c,
				0.88,
				0.28
			)
			_add_poly_dome(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.06, 0.015),
				Vector3(hw * 0.56, hh * 0.36, hd * 0.58),
				beanie_c,
				3,
				10
			)
		&"snapback_cap":
			var cap_c: Color = Color("#242934")
			_add_tapered_prism(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.01, 0.005),
				Vector2(hw * 1.07, hd * 1.08),
				Vector2(hw * 0.90, hd * 0.94),
				hh * 0.32,
				cap_c,
				0.90,
				0.30
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y - hh * 0.11, -hd * 0.66),
				Vector3(hw * 1.04, 0.024, hd * 0.56),
				trim_c,
				Vector3(0.06, 0.0, 0.0)
			)
			_add_skinned_box(
				BONE_HEAD,
				Vector3(0.0, top_y + hh * 0.19, 0.0),
				Vector3(0.032, 0.020, 0.032),
				trim_c
			)
		_:
			_build_hair_style(m, head_pos, &"short_fade", hair_c, trim_c)


func _build_arms(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	trim_c: Color,
	acc_flags: Dictionary[String, bool]
) -> void:
	var arm_r: float = 0.094 * m.h_scale * m.limb_scale
	var forearm_r: float = 0.078 * m.h_scale * m.limb_scale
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

		# 1) Natural sloped deltoid-trapezius bridge on chest + athletic sculpted deltoid cap on shoulder bone
		_add_poly_dome(
			BONE_CHEST,
			sh_pos + Vector3(inward_sign * arm_r * 0.34, 0.010 * m.h_scale, 0.0),
			Vector3(arm_r * 0.80, arm_r * 0.72, arm_r * 0.76),
			skin_c,
			2,
			8
		)
		_add_poly_dome(
			sh_bone,
			sh_pos + Vector3(inward_sign * arm_r * 0.06, -0.012 * m.h_scale, 0.0),
			Vector3(arm_r * 0.84, arm_r * 0.92, arm_r * 0.84),
			skin_c,
			2,
			8
		)

		# 2) Sculpted tapered upper arm (clean skin-to-sleeve split when sleeved -> zero overlap/notch!)
		if not has_sleeve:
			var upper_rings_c: PackedVector3Array = PackedVector3Array([
				el_pos + Vector3(0.0, -0.010 * m.h_scale, 0.0),
				sh_pos.lerp(el_pos, 0.45) + Vector3(0.0, 0.0, -0.004 * m.h_scale),
				sh_pos + Vector3(0.0, -0.015 * m.h_scale, 0.0),
			])
			var upper_rings_s: PackedVector2Array = PackedVector2Array([
				Vector2(arm_r * 0.78, arm_r * 0.80),
				Vector2(arm_r * 1.02, arm_r * 1.08),
				Vector2(arm_r * 1.12, arm_r * 1.08),
			])
			var upper_rings_col: PackedColorArray = PackedColorArray([
				MeshBuilder.tint_ao(skin_c, 0.84),
				skin_c,
				skin_c.lerp(Color.WHITE, 0.03),
			])
			_add_lofted_tube(sh_bone, upper_rings_c, upper_rings_s, upper_rings_col, 0.30, true, true)
		else:
			var sleeve_top: Vector3 = sh_pos.lerp(el_pos, 0.30) + Vector3(0.0, 0.0, -0.002 * m.h_scale)
			# Exposed upper deltoid skin flowing seamlessly into the compression sleeve cuff
			var skin_top_c: PackedVector3Array = PackedVector3Array([
				sleeve_top + Vector3(0.0, -0.004 * m.h_scale, 0.0),
				sh_pos + Vector3(0.0, -0.015 * m.h_scale, 0.0),
			])
			var skin_top_s: PackedVector2Array = PackedVector2Array([
				Vector2(arm_r * 1.02, arm_r * 1.04),
				Vector2(arm_r * 1.12, arm_r * 1.08),
			])
			var skin_top_col: PackedColorArray = PackedColorArray([
				MeshBuilder.tint_ao(skin_c, 0.90),
				skin_c.lerp(Color.WHITE, 0.03),
			])
			_add_lofted_tube(sh_bone, skin_top_c, skin_top_s, skin_top_col, 0.30, true, true)

			# Lower bicep shooting sleeve (clean 3-ring compression taper, no shoulder clipping!)
			var sl_rings_c: PackedVector3Array = PackedVector3Array([
				el_pos + Vector3(0.0, -0.010 * m.h_scale, 0.0),
				sh_pos.lerp(el_pos, 0.56) + Vector3(0.0, 0.0, -0.004 * m.h_scale),
				sleeve_top,
			])
			var sl_rings_s: PackedVector2Array = PackedVector2Array([
				Vector2(arm_r * 0.78, arm_r * 0.80),
				Vector2(arm_r * 1.01, arm_r * 1.06),
				Vector2(arm_r * 1.06, arm_r * 1.08),
			])
			var sl_rings_col: PackedColorArray = PackedColorArray([
				MeshBuilder.tint_ao(sleeve_c, 0.84),
				sleeve_c,
				sleeve_c.lerp(Color.WHITE, 0.04),
			])
			_add_lofted_tube(sh_bone, sl_rings_c, sl_rings_s, sl_rings_col, 0.30, true, true)

		# 3) Sculpted tapered forearm (3-ring loft: lean wrist -> muscular upper-forearm bell -> elbow cap)
		var lower_c: Color = sleeve_c if has_sleeve else skin_c
		var fore_rings_c: PackedVector3Array = PackedVector3Array([
			wr_pos + Vector3(0.0, -0.006 * m.h_scale, 0.0),
			el_pos.lerp(wr_pos, 0.36),
			el_pos + Vector3(0.0, 0.012 * m.h_scale, 0.0),
		])
		var fore_rings_s: PackedVector2Array = PackedVector2Array([
			Vector2(forearm_r * 0.66, forearm_r * 0.72),
			Vector2(forearm_r * 1.04, forearm_r * 1.02),
			Vector2(forearm_r * 0.94, forearm_r * 0.94),
		])
		var fore_rings_col: PackedColorArray = PackedColorArray([
			MeshBuilder.tint_ao(lower_c, 0.85),
			lower_c,
			MeshBuilder.tint_ao(lower_c, 0.92),
		])
		_add_lofted_tube(el_bone, fore_rings_c, fore_rings_s, fore_rings_col, 0.30, true, true)

		# Optional athletic wristband
		if acc_flags.get("wristbands", false):
			_add_tapered_prism(
				el_bone,
				wr_pos + Vector3(0.0, 0.036 * m.h_scale, 0.0),
				Vector2(forearm_r * 0.84, forearm_r * 0.86),
				Vector2(forearm_r * 0.88, forearm_r * 0.90),
				0.056 * m.h_scale,
				trim_c,
				0.94,
				0.30
			)

		# 4) Relaxed athletic hand (angled metacarpal palm + gently curved finger cluster + opposing thumb)
		# Naturally hangs open/relaxed & cups a basketball cleanly when IK-lite snaps wrist onto BallRig!
		var palm_h: float = 0.072 * m.h_scale
		var finger_h: float = 0.068 * m.h_scale
		var palm_w: float = 0.034 * m.h_scale
		var palm_d: float = 0.074 * m.h_scale
		var curl_x: float = inward_sign * 0.014 * m.h_scale

		# Palm wedge angled subtly inward toward thigh/ball
		_add_skinned_box(
			wr_bone,
			wr_pos + Vector3(inward_sign * 0.004 * m.h_scale, -palm_h * 0.50, -0.004 * m.h_scale),
			Vector3(palm_w, palm_h, palm_d),
			skin_c,
			Vector3(0.04, 0.0, inward_sign * 0.10),
			0.90
		)
		# Gently curved tapered finger cluster (open athletic cup, not a clenched square fist!)
		_add_skinned_box(
			wr_bone,
			wr_pos + Vector3(curl_x, -palm_h - finger_h * 0.42, -0.010 * m.h_scale),
			Vector3(palm_w * 0.78, finger_h, palm_d * 0.88),
			skin_c.lerp(Color("#1a1410"), 0.05),
			Vector3(0.14, 0.0, inward_sign * 0.34),
			0.84
		)
		# Articulated opposing thumb angled forward-inward ready to grip/cup the basketball
		_add_skinned_box(
			wr_bone,
			wr_pos + Vector3(inward_sign * 0.016 * m.h_scale, -palm_h * 0.52, -palm_d * 0.54),
			Vector3(0.024 * m.h_scale, 0.058 * m.h_scale, 0.026 * m.h_scale),
			skin_c,
			Vector3(-0.36, 0.0, inward_sign * 0.32),
			0.88
		)


func _build_legs_and_sneakers(
	m: RigMetrics,
	skin_c: Color,
	primary: Color,
	trim_c: Color,
	acc_flags: Dictionary[String, bool]
) -> void:
	var shorts_c: Color = primary.lerp(Color("#10131A"), 0.08)
	var thigh_r: float = 0.138 * m.h_scale * m.limb_scale
	var calf_r: float = 0.102 * m.h_scale * m.limb_scale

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
		var side_sign: float = -1.0 if is_left else 1.0

		# 1) Athletic loose-fit basketball shorts leg with natural slight hem flare (3-ring loft)
		var shorts_len: float = m.thigh_len * 0.84
		var sh_rings_c: PackedVector3Array = PackedVector3Array([
			hip_pos + Vector3(side_sign * 0.008 * m.h_scale, -shorts_len, 0.0),
			hip_pos + Vector3(side_sign * 0.004 * m.h_scale, -shorts_len * 0.48, 0.0),
			hip_pos + Vector3(0.0, 0.020 * m.h_scale, 0.0),
		])
		var sh_rings_s: PackedVector2Array = PackedVector2Array([
			Vector2(thigh_r * 1.32, thigh_r * 1.28), # Natural subtle basketball shorts hem flare!
			Vector2(thigh_r * 1.22, thigh_r * 1.22),
			Vector2(thigh_r * 1.16, thigh_r * 1.18),
		])
		var sh_rings_col: PackedColorArray = PackedColorArray([
			MeshBuilder.tint_ao(shorts_c, 0.80),
			MeshBuilder.tint_ao(shorts_c, 0.90),
			shorts_c,
		])
		_add_lofted_tube(hip_bone, sh_rings_c, sh_rings_s, sh_rings_col, 0.26, true, true)

		# Clean angled shorts side-panel stripe & slim athletic hem piping
		_suppress_outline = true
		_add_skinned_box(
			hip_bone,
			hip_pos + Vector3(side_sign * thigh_r * 0.615, -shorts_len * 0.48, 0.0),
			Vector3(0.022 * m.h_scale, shorts_len * 0.92, thigh_r * 0.34),
			trim_c,
			Vector3(0.0, 0.0, side_sign * 0.05)
		)
		_suppress_outline = false
		_add_tapered_prism(
			hip_bone,
			hip_pos + Vector3(side_sign * 0.008 * m.h_scale, -shorts_len + 0.012 * m.h_scale, 0.0),
			Vector2(thigh_r * 1.34, thigh_r * 1.30),
			Vector2(thigh_r * 1.32, thigh_r * 1.28),
			0.022 * m.h_scale,
			trim_c,
			0.92,
			0.26
		)

		# 2) Exposed athletic lower thigh / quad tapering seamlessly into the knee joint
		_add_tapered_prism(
			hip_bone,
			knee_pos + Vector3(0.0, 0.055 * m.h_scale, 0.0),
			Vector2(calf_r * 1.06, calf_r * 1.08),
			Vector2(thigh_r * 0.92, thigh_r * 0.94),
			0.14 * m.h_scale,
			skin_c,
			0.82,
			0.30
		)

		# 3) Sculpted lower leg (4-ring loft: knee cap -> athletic rear-shifted calf bell -> lean Achilles ankle)
		var calf_c: Color = Color("#f4f6f8") if has_calf_sleeves else skin_c
		var calf_rings_c: PackedVector3Array = PackedVector3Array([
			ankle_pos + Vector3(0.0, 0.018 * m.h_scale, 0.0),
			ankle_pos.lerp(knee_pos, 0.35) + Vector3(0.0, 0.0, 0.006 * m.h_scale),
			ankle_pos.lerp(knee_pos, 0.68) + Vector3(0.0, 0.0, 0.014 * m.h_scale), # Natural gastrocnemius swell!
			knee_pos + Vector3(0.0, 0.014 * m.h_scale, -0.004 * m.h_scale),
		])
		var calf_rings_s: PackedVector2Array = PackedVector2Array([
			Vector2(calf_r * 0.72, calf_r * 0.78),
			Vector2(calf_r * 0.94, calf_r * 0.98),
			Vector2(calf_r * 1.12, calf_r * 1.18),
			Vector2(calf_r * 1.04, calf_r * 1.06),
		])
		var calf_rings_col: PackedColorArray = PackedColorArray([
			MeshBuilder.tint_ao(calf_c, 0.84),
			MeshBuilder.tint_ao(calf_c, 0.90),
			calf_c,
			MeshBuilder.tint_ao(calf_c, 0.92),
		])
		_add_lofted_tube(knee_bone, calf_rings_c, calf_rings_s, calf_rings_col, 0.30, true, true)

		# Optional knee pad (e.g. Andre "Anvil" Thorne)
		if has_knee_pads:
			_add_tapered_prism(
				knee_bone,
				knee_pos + Vector3(0.0, -0.018 * m.h_scale, -0.010 * m.h_scale),
				Vector2(calf_r * 1.18, calf_r * 1.24),
				Vector2(calf_r * 1.22, calf_r * 1.26),
				0.13 * m.h_scale,
				Color("#1c1f28"),
				0.84,
				0.28
			)

		# 4) Athletic crew socks (mismatched height & color when enabled)
		var sock_h: float = m.shin_len * (0.44 if (mismatched_socks and is_left) else 0.32)
		var sock_c: Color = trim_c if (mismatched_socks and not is_left) else Color("#f1f5f9")
		var stripe_c: Color = primary if (mismatched_socks and not is_left) else trim_c
		_add_tapered_prism(
			knee_bone,
			ankle_pos + Vector3(0.0, sock_h * 0.50, 0.002 * m.h_scale),
			Vector2(calf_r * 0.80, calf_r * 0.85),
			Vector2(calf_r * 0.94, calf_r * 0.98),
			sock_h,
			sock_c,
			0.88,
			0.30
		)
		_add_tapered_prism(
			knee_bone,
			ankle_pos + Vector3(0.0, sock_h * 0.85, 0.002 * m.h_scale),
			Vector2(calf_r * 0.97, calf_r * 1.01),
			Vector2(calf_r * 0.98, calf_r * 1.02),
			0.024 * m.h_scale,
			stripe_c,
			0.94,
			0.30
		)

		# 5) Chunkier sculpted two-tone high-top basketball sneakers grounded flush at Y = 0.0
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
		_build_high_top_sneaker(ankle_bone, ankle_pos, m.h_scale, shoe_upper, shoe_accent)


func _build_high_top_sneaker(
	ankle_bone: int,
	ankle_pos: Vector3,
	h_scale: float,
	upper_c: Color,
	accent_c: Color
) -> void:
	var foot_w: float = 0.132 * h_scale
	var foot_l: float = 0.308 * h_scale
	var foot_z_off: float = -0.058 * h_scale # Toes point cleanly toward -Z (forward)
	var base_xz: Vector3 = Vector3(ankle_pos.x, 0.0, ankle_pos.z)
	var outsole_c: Color = Color("#1b1f29").lerp(accent_c, 0.12)
	var midsole_c: Color = Color("#f4f5f7")

	# 1) Distinct dark traction rubber outsole grounded flush at Y = 0.0
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.008 * h_scale, foot_z_off),
		Vector2(foot_w * 1.07, foot_l * 1.05),
		Vector2(foot_w * 1.04, foot_l * 1.03),
		0.016 * h_scale,
		outsole_c,
		0.76,
		0.26
	)

	# 2) Chunky sculpted midsole wedge (thicker heel cushion tapering forward into agile toe bevel)
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.028 * h_scale, foot_z_off + 0.004 * h_scale),
		Vector2(foot_w * 1.04, foot_l * 1.02),
		Vector2(foot_w * 0.98, foot_l * 0.96),
		0.028 * h_scale,
		midsole_c,
		0.84,
		0.26
	)
	# Heel wedge midsole riser for authentic basketball Air-sole profile
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.044 * h_scale, foot_z_off + foot_l * 0.22),
		Vector2(foot_w * 0.99, foot_l * 0.52),
		Vector2(foot_w * 0.94, foot_l * 0.46),
		0.022 * h_scale,
		midsole_c.lerp(accent_c, 0.12),
		0.86,
		0.26
	)

	# 3) Sculpted sneaker upper & rounded toe box
	var upper_rings_c: PackedVector3Array = PackedVector3Array([
		base_xz + Vector3(0.0, 0.040 * h_scale, foot_z_off + 0.004 * h_scale),
		base_xz + Vector3(0.0, 0.068 * h_scale, foot_z_off + 0.016 * h_scale),
		base_xz + Vector3(0.0, 0.094 * h_scale, foot_z_off + 0.036 * h_scale),
	])
	var upper_rings_s: PackedVector2Array = PackedVector2Array([
		Vector2(foot_w * 0.98, foot_l * 0.96),
		Vector2(foot_w * 0.92, foot_l * 0.84),
		Vector2(foot_w * 0.82, foot_l * 0.62),
	])
	var upper_rings_col: PackedColorArray = PackedColorArray([
		MeshBuilder.tint_ao(upper_c, 0.85),
		upper_c,
		upper_c.lerp(Color.WHITE, 0.06),
	])
	_add_lofted_tube(ankle_bone, upper_rings_c, upper_rings_s, upper_rings_col, 0.28, false, true)

	# Contrasting two-tone toe-box mudguard cap (distinct Street-2K kicks silhouette!)
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.052 * h_scale, foot_z_off - foot_l * 0.30),
		Vector2(foot_w * 0.96, foot_l * 0.34),
		Vector2(foot_w * 0.82, foot_l * 0.24),
		0.032 * h_scale,
		accent_c,
		0.88,
		0.32
	)

	# 4) Sculpted padded high-top ankle collar cuff
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.120 * h_scale, 0.014 * h_scale),
		Vector2(foot_w * 0.92, foot_l * 0.44),
		Vector2(foot_w * 0.88, foot_l * 0.40),
		0.070 * h_scale,
		upper_c.lerp(Color.WHITE, 0.06),
		0.90,
		0.28
	)
	# Contrasting collar top rim pad
	_add_tapered_prism(
		ankle_bone,
		base_xz + Vector3(0.0, 0.156 * h_scale, 0.018 * h_scale),
		Vector2(foot_w * 0.90, foot_l * 0.40),
		Vector2(foot_w * 0.84, foot_l * 0.36),
		0.018 * h_scale,
		accent_c,
		0.92,
		0.30
	)

	# 5) Structured heel counter, protruding angled high-top tongue & dynamic quarter side panels
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.074 * h_scale, foot_z_off + foot_l * 0.44),
		Vector3(foot_w * 1.00, 0.068 * h_scale, 0.064 * h_scale),
		accent_c,
		Vector3(0.08, 0.0, 0.0),
		0.86
	)
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.132 * h_scale, foot_z_off - 0.008 * h_scale),
		Vector3(foot_w * 0.62, 0.084 * h_scale, 0.032 * h_scale),
		accent_c,
		Vector3(-0.32, 0.0, 0.0),
		0.92
	)
	# Dynamic side quarter stripe & lace panel (outline suppressed so clean graphics stay razor sharp)
	_suppress_outline = true
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.066 * h_scale, foot_z_off - 0.006 * h_scale),
		Vector3(foot_w * 0.98, 0.022 * h_scale, foot_l * 0.48),
		accent_c,
		Vector3(0.10, 0.0, 0.0)
	)
	_add_skinned_box(
		ankle_bone,
		base_xz + Vector3(0.0, 0.092 * h_scale, foot_z_off - 0.035 * h_scale),
		Vector3(foot_w * 0.50, 0.018 * h_scale, foot_l * 0.26),
		midsole_c,
		Vector3(-0.42, 0.0, 0.0)
	)
	_suppress_outline = false


func _add_lofted_tube(
	bone_idx: int,
	ring_centers: PackedVector3Array,
	ring_sizes: PackedVector2Array,
	ring_colors: PackedColorArray,
	bevel_ratio: float = 0.28,
	cap_bottom: bool = true,
	cap_top: bool = true
) -> void:
	# Multi-ring 8-sided chamfered loft with smooth outward corner normals for watertight 2px outlines
	var ring_count: int = ring_centers.size()
	assert(ring_count >= 2 and ring_sizes.size() == ring_count and ring_colors.size() == ring_count, "Lofted tube requires matching ring arrays (>= 2 rings)")
	var b: float = clampf(bevel_ratio, 0.05, 0.42)

	var ring_pts: Array[PackedVector3Array] = []
	var ring_nrms: Array[PackedVector3Array] = []
	ring_pts.resize(ring_count)
	ring_nrms.resize(ring_count)

	for r: int in range(ring_count):
		var oct: PackedVector2Array = _octagon_ring(ring_sizes[r].x * 0.5, ring_sizes[r].y * 0.5, b)
		var pts: PackedVector3Array = PackedVector3Array()
		var nrms: PackedVector3Array = PackedVector3Array()
		pts.resize(8)
		nrms.resize(8)
		var c_pos: Vector3 = ring_centers[r]
		var y_bias: float = 0.0
		if r == 0 and cap_bottom:
			y_bias = -0.32
		elif r == ring_count - 1 and cap_top:
			y_bias = 0.32
		for i: int in range(8):
			var p: Vector3 = c_pos + Vector3(oct[i].x, 0.0, oct[i].y)
			pts[i] = p
			var rad_xz: Vector3 = Vector3(oct[i].x, 0.0, oct[i].y).normalized()
			nrms[i] = Vector3(rad_xz.x, y_bias, rad_xz.z).normalized()
		ring_pts[r] = pts
		ring_nrms[r] = nrms

	for r: int in range(ring_count - 1):
		var b_pts: PackedVector3Array = ring_pts[r]
		var t_pts: PackedVector3Array = ring_pts[r + 1]
		var b_nrms: PackedVector3Array = ring_nrms[r]
		var t_nrms: PackedVector3Array = ring_nrms[r + 1]
		var bot_c: Color = ring_colors[r]
		var top_c: Color = ring_colors[r + 1]
		for i: int in range(8):
			var next_i: int = (i + 1) % 8
			_emit_skinned_quad(
				bone_idx,
				b_pts[next_i], t_pts[next_i], t_pts[i], b_pts[i],
				bot_c, top_c, top_c, bot_c,
				b_nrms[next_i], t_nrms[next_i], t_nrms[i], b_nrms[i]
			)

	if cap_bottom:
		var bot_center: Vector3 = ring_centers[0]
		var b_pts0: PackedVector3Array = ring_pts[0]
		var b_nrms0: PackedVector3Array = ring_nrms[0]
		var bot_col0: Color = ring_colors[0]
		for i: int in range(8):
			var next_i: int = (i + 1) % 8
			_emit_skinned_tri(bone_idx, bot_center, b_pts0[next_i], b_pts0[i], bot_col0, bot_col0, bot_col0, Vector3.DOWN, b_nrms0[next_i], b_nrms0[i])

	if cap_top:
		var top_idx: int = ring_count - 1
		var top_center: Vector3 = ring_centers[top_idx]
		var t_pts_n: PackedVector3Array = ring_pts[top_idx]
		var t_nrms_n: PackedVector3Array = ring_nrms[top_idx]
		var top_col_n: Color = ring_colors[top_idx]
		for i: int in range(8):
			var next_i: int = (i + 1) % 8
			_emit_skinned_tri(bone_idx, top_center, t_pts_n[i], t_pts_n[next_i], top_col_n, top_col_n, top_col_n, Vector3.UP, t_nrms_n[i], t_nrms_n[next_i])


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

		_emit_skinned_quad(bone_idx, p_b1, p_t1, p_t0, p_b0, bot_c, top_c, top_c, bot_c, n_b1, n_t1, n_t0, n_b0)
		_emit_skinned_tri(bone_idx, top_center, p_t0, p_t1, top_c, top_c, top_c, Vector3.UP, n_t0, n_t1)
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
	var luma: float = raw_skin.get_luminance()
	if luma < 0.24:
		var lift_t: float = clampf((0.24 - luma) / 0.14, 0.0, 1.0) * 0.42
		return raw_skin.lerp(Color("#8c5c42"), lift_t)
	return raw_skin


static func _octagon_ring(hx: float, hz: float, bevel: float) -> PackedVector2Array:
	var bx: float = hx * (1.0 - bevel)
	var bz: float = hz * (1.0 - bevel)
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
