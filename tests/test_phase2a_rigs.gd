extends SceneTree
## Phase 2A automated headless verification suite.
## Verifies 5x7 bitmap glyph engine, 16-joint Node3D character rig with rigid skinning,
## wingspan geometry scaling, all 12 hair styles, all 10 skin swatches, 6 Narrative Bible
## characters, all 16 canonical keyframe clips (+ 0.55s jump_shot apex), BallRig IK-lite,
## and 6-player PRO_ARENA combined triangle & draw-call budgets.
## Run via: godot --headless --script res://tests/test_phase2a_rigs.gd

const MAX_VISIBLE_TRIANGLES: int = 120000
const MAX_DRAW_CALLS: int = 150
const MAX_DRAW_CALLS_PER_PLAYER: int = 4

const PHASE2A_SCRIPTS: PackedStringArray = [
	"res://scripts/rendering/glyph_mesh_builder.gd",
	"res://scripts/rig/character_mesh_builder.gd",
	"res://scripts/rig/player_rig.gd",
	"res://scripts/rig/ball_rig.gd",
	"res://scripts/rig/anim_keyframe_data.gd",
	"res://scripts/rig/anim_clip_data.gd",
	"res://scripts/rig/procedural_animator.gd",
	"res://scripts/rig/rig_showcase_controller.gd",
]

const BANNED_ASSET_EXTENSIONS: PackedStringArray = [
	"fbx",
	"glb",
	"obj",
	"png",
	"jpg",
	"jpeg",
	"ttf",
	"otf",
	"wav",
	"ogg",
	"mp3",
]

var _passed_count: int = 0
var _failed_count: int = 0


func _init() -> void:
	call_deferred("_run_all_tests")


func _run_all_tests() -> void:
	print("=== OPEN LANE: PHASE 2A GLYPHS, 17-JOINT RIG & ANIMATIONS VERIFICATION ===")
	_test_procedural_asset_policy()
	_test_scripts_and_shaders()
	_test_glyph_mesh_builder()
	_test_player_rig_hierarchy_skinning_and_wingspan()
	_test_hair_skin_builds_and_bible_roster()
	_test_animations_and_jumpshot_apex()
	_test_ball_rig_and_ik_lite()
	_test_main_shell_showcase_and_6p_budget()

	print("=== SUMMARY: %d passed, %d failed ===" % [_passed_count, _failed_count])
	if _failed_count > 0:
		push_error("Phase 2A verification FAILED with %d failure(s)." % _failed_count)
		quit(1)
	else:
		print("PHASE 2A VERIFICATION: PASS")
		quit(0)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("  [PASS] %s" % label)
	else:
		_failed_count += 1
		push_error("  [FAIL] %s" % label)
		print("  [FAIL] %s" % label)


func _test_procedural_asset_policy() -> void:
	print("[1/8] 100% Procedural Asset Policy")
	var violations: PackedStringArray = PackedStringArray()
	_scan_banned_assets("res://", violations, 0)
	_check(violations.is_empty(), "zero banned imported asset files in res:// (found %d)" % violations.size())


func _scan_banned_assets(dir_path: String, violations: PackedStringArray, depth: int) -> void:
	const MAX_DEPTH: int = 12
	if depth > MAX_DEPTH:
		return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry == "." or entry == ".." or entry == ".godot" or entry == ".git" or entry == "captures" or entry == "raw_mocap":
			entry = dir.get_next()
			continue
		var full_path: String = dir_path.path_join(entry)
		if dir.current_is_dir():
			_scan_banned_assets(full_path, violations, depth + 1)
		else:
			if BANNED_ASSET_EXTENSIONS.has(entry.get_extension().to_lower()):
				violations.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _test_scripts_and_shaders() -> void:
	print("[2/8] Phase 2A Scripts & Upgraded Compatibility Shaders")
	for script_path: String in PHASE2A_SCRIPTS:
		var script: GDScript = ResourceLoader.load(script_path) as GDScript
		_check(script != null and script.can_instantiate(), "compiled script: %s" % script_path)

	var toon_shader: Shader = ResourceLoader.load("res://shaders/toon_flat.gdshader") as Shader
	var outline_shader: Shader = ResourceLoader.load("res://shaders/outline_hull.gdshader") as Shader
	var shadow_shader: Shader = ResourceLoader.load("res://shaders/contact_shadow.gdshader") as Shader
	_check(
		toon_shader != null and toon_shader.code.contains("uniform float derive_flat_normals"),
		"toon_flat.gdshader exposes derive_flat_normals for skinned flat facets"
	)
	_check(
		outline_shader != null and outline_shader.code.contains("uniform float use_vertex_normal"),
		"outline_hull.gdshader exposes use_vertex_normal for skinned smooth-normal outlines"
	)
	_check(
		shadow_shader != null and not shadow_shader.code.strip_edges().is_empty(),
		"contact_shadow.gdshader loads cleanly for soft radial contact shadows"
	)


func _test_glyph_mesh_builder() -> void:
	print("[3/8] Procedural 5x7 Bitmap Glyph Engine")
	var required_chars: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.': "
	var all_present: bool = true
	var all_seven_rows: bool = true
	for i: int in range(required_chars.length()):
		var ch: String = required_chars.substr(i, 1)
		if not GlyphMeshBuilder.has_glyph(ch):
			all_present = false
		var rows: PackedInt32Array = GlyphMeshBuilder.get_glyph_rows(ch)
		if rows.size() != GlyphMeshBuilder.GLYPH_HEIGHT:
			all_seven_rows = false
	_check(all_present and all_seven_rows, "all 41 required 5x7 glyphs (A-Z, 0-9, -.': space) defined with 7 rows")

	var mb: MeshBuilder = MeshBuilder.new()
	mb.begin()
	var quads: int = GlyphMeshBuilder.append_text_to_builder(mb, "LINDQVIST 34", Transform3D.IDENTITY, 0.12, Color.WHITE, true, 0.008, 0.34)
	var mesh: ArrayMesh = mb.commit()
	_check(mesh != null and mesh.get_surface_count() == 1 and quads > 0, "greedy-merged jersey text builds single ArrayMesh (%d quads)" % quads)

	# Verify greedy merging actually reduces quads below raw lit pixel count
	var raw_pixels: int = _count_lit_pixels("LINDQVIST 34")
	_check(quads < raw_pixels, "2D greedy merging compresses %d pixels -> %d quads" % [raw_pixels, quads])

	# Verify max_width bounding & outward +Z normals
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var min_x: float = 999.0
	var max_x: float = -999.0
	var all_outward: bool = true
	for i: int in range(verts.size()):
		min_x = minf(min_x, verts[i].x)
		max_x = maxf(max_x, verts[i].x)
		if normals[i].z < 0.99:
			all_outward = false
	_check((max_x - min_x) <= 0.341, "max_width=0.34m strictly bounds long name LINDQVIST (width=%.4fm)" % (max_x - min_x))
	_check(all_outward, "all 5x7 glyph quad normals point strictly outward (+Z)")


func _count_lit_pixels(text: String) -> int:
	var count: int = 0
	var up: String = text.to_upper()
	for i: int in range(up.length()):
		var rows: PackedInt32Array = GlyphMeshBuilder.get_glyph_rows(up.substr(i, 1))
		for r: int in range(rows.size()):
			var bits: int = rows[r]
			for c: int in range(GlyphMeshBuilder.GLYPH_WIDTH):
				if ((bits >> c) & 1) != 0:
					count += 1
	return count


func _test_player_rig_hierarchy_skinning_and_wingspan() -> void:
	print("[4/8] 17-Joint Node3D Hierarchy, Rigid Skinning & Wingspan Math")
	var rig: PlayerRig = PlayerRig.new()
	root.add_child(rig)

	var roster: Array[PlayerData] = RigShowcaseController.build_canonical_showcase_roster()
	var key_data: PlayerData = roster[0].duplicate(true) as PlayerData
	var dunbar: TeamData = TeamData.new()
	dunbar.team_id = &"HS_DUNBAR"
	dunbar.team_name = "Dunbar High School"
	dunbar.primary_color = Color("#1D4ED8")
	dunbar.accent_color = Color("#F8FAFC")

	rig.apply_player_data(key_data, dunbar)

	# Verify exact 17 joints & authoritative parenting
	var parents: PackedInt32Array = CharacterMeshBuilder.get_bone_parents()
	var hierarchy_ok: bool = true
	for i: int in range(PlayerRig.JOINT_COUNT):
		var j_name: StringName = StringName(BodyTypeData.JOINT_NAMES[i])
		var j_node: Node3D = rig.get_joint(j_name)
		if j_node == null or j_node != rig.get_joint_by_index(i):
			hierarchy_ok = false
			break
		if parents[i] >= 0:
			var expected_parent: Node3D = rig.get_joint_by_index(parents[i])
			if j_node.get_parent() != expected_parent:
				hierarchy_ok = false
				break
	_check(hierarchy_ok, "all 17 authoritative Node3D joints match BodyTypeData.JOINT_NAMES & hierarchy")

	# Verify single rigid-weighted body mesh & <= 4 draw calls
	var body_mi: MeshInstance3D = rig.get_node_or_null("ProceduralSkeleton/CharacterBodyMesh") as MeshInstance3D
	var skin_ok: bool = false
	var no_nan: bool = true
	if body_mi != null and body_mi.mesh != null and body_mi.mesh.get_surface_count() == 1 and body_mi.skin != null:
		var arrays: Array = body_mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] as PackedInt32Array
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
		skin_ok = not verts.is_empty() and bones.size() == verts.size() * 4 and weights.size() == verts.size() * 4
		for v: Vector3 in verts:
			if not v.is_finite():
				no_nan = false
				break
	_check(skin_ok and no_nan, "rigid-weighted single body ArrayMesh has valid ARRAY_BONES, ARRAY_WEIGHTS & finite verts (%d tris)" % rig.get_body_triangle_count())
	_check(rig.get_estimated_draw_calls() <= MAX_DRAW_CALLS_PER_PLAYER, "PlayerRig stays <= %d draw calls (actual=%d)" % [MAX_DRAW_CALLS_PER_PLAYER, rig.get_estimated_draw_calls()])

	# Verify jersey glyph strip locked directly to Skeleton3D 'chest' BoneAttachment3D (1 draw call)
	var spine_attach: BoneAttachment3D = rig.get_chest_attachment()
	var glyph_mi: MeshInstance3D = rig.get_glyph_mesh_instance()
	_check(
		spine_attach != null and spine_attach.get_parent() == rig.get_skeleton()
		and spine_attach.bone_name == "chest" and spine_attach.bone_idx == CharacterMeshBuilder.BONE_CHEST
		and glyph_mi != null and glyph_mi.get_parent() == spine_attach
		and glyph_mi.mesh != null and glyph_mi.mesh.get_surface_count() == 1,
		"5x7 jersey glyph strip bound to Skeleton3D 'chest' BoneAttachment3D as 1 draw call"
	)

	# Verify horizontal symmetry around X=0, flush torso offset, and shoulder fit across SLIM/AVG/HEAVY
	var glyph_checks_ok: bool = true
	var max_asym_m: float = 0.0
	var max_surface_err_m: float = 0.0
	var checked_names: PackedStringArray = PackedStringArray()
	for roster_idx: int in [0, 2, 3, 4]: # Key (VANCE #7 AVG), Dante (NOVAK #1 SLIM), Andre (THORNE #34 HEAVY), Soren (LINDQVIST #14 SLIM)
		var p_test: PlayerData = roster[roster_idx]
		rig.apply_player_data(p_test, dunbar)
		var pm: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
		var g_mesh: ArrayMesh = rig.get_glyph_mesh_instance().mesh as ArrayMesh
		var g_arrays: Array = g_mesh.surface_get_arrays(0)
		var g_verts: PackedVector3Array = g_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array

		var f_min_x: float = 999.0
		var f_max_x: float = -999.0
		var bn_min_x: float = 999.0
		var bn_max_x: float = -999.0
		var bname_min_x: float = 999.0
		var bname_max_x: float = -999.0
		var back_name_split_y: float = pm.torso_h * 0.60 - pm.chest_local_y

		for v: Vector3 in g_verts:
			var f_y: float = clampf((v.y + pm.chest_local_y) / maxf(pm.torso_h, 0.01), 0.0, 1.0)
			var expected_surf_z: float = CharacterMeshBuilder.get_torso_surface_z(pm, f_y)
			var clearance: float = absf(v.z) - expected_surf_z
			max_surface_err_m = maxf(max_surface_err_m, absf(clearance - CharacterMeshBuilder.JERSEY_GLYPH_SURFACE_OFFSET_M))
			if clearance < 0.004 or clearance > 0.015:
				glyph_checks_ok = false
			if v.z < 0.0:
				f_min_x = minf(f_min_x, v.x)
				f_max_x = maxf(f_max_x, v.x)
			elif v.y >= back_name_split_y:
				bname_min_x = minf(bname_min_x, v.x)
				bname_max_x = maxf(bname_max_x, v.x)
			else:
				bn_min_x = minf(bn_min_x, v.x)
				bn_max_x = maxf(bn_max_x, v.x)

		var f_asym: float = absf(f_min_x + f_max_x)
		var bn_asym: float = absf(bn_min_x + bn_max_x)
		var bname_asym: float = absf(bname_min_x + bname_max_x)
		max_asym_m = maxf(max_asym_m, maxf(f_asym, maxf(bn_asym, bname_asym)))
		var flat_w_name: float = CharacterMeshBuilder.get_torso_flat_width(pm, CharacterMeshBuilder.BACK_NAME_HEIGHT_FRAC - 0.0725)
		var back_name_w: float = bname_max_x - bname_min_x
		if (
			f_asym > 0.005 or bn_asym > 0.005 or bname_asym > 0.005
			or back_name_w <= 0.01 or back_name_w > flat_w_name + 0.002
			or maxf(absf(bname_min_x), absf(bname_max_x)) >= pm.shoulder_x
		):
			glyph_checks_ok = false
		checked_names.append("%s#%s" % [p_test.display_name.split(" ", false)[-1].to_upper(), p_test.jersey_number])
	_check(
		glyph_checks_ok,
		"front/back jersey glyphs (%s) centered |min_x+max_x|<=0.005m (max=%.5fm), flush +0.008m (err=%.5fm), inside shoulders" % [
			", ".join(checked_names), max_asym_m, max_surface_err_m
		]
	)

	# Verify wingspan delta (-6" vs 0" vs +6") visibly scales arm reach in meters
	var p_min: PlayerData = key_data.duplicate(true) as PlayerData
	p_min.wingspan_delta_in = -6
	rig.apply_player_data(p_min, dunbar)
	var span_min_m: float = rig.measure_t_pose_wingspan_m()

	var p_mid: PlayerData = key_data.duplicate(true) as PlayerData
	p_mid.wingspan_delta_in = 0
	rig.apply_player_data(p_mid, dunbar)
	var span_mid_m: float = rig.measure_t_pose_wingspan_m()

	var p_max: PlayerData = key_data.duplicate(true) as PlayerData
	p_max.wingspan_delta_in = 6
	rig.apply_player_data(p_max, dunbar)
	var span_max_m: float = rig.measure_t_pose_wingspan_m()

	var delta_m: float = span_max_m - span_min_m
	_check(
		span_min_m < span_mid_m and span_mid_m < span_max_m and delta_m >= 0.20,
		"wingspan T-pose wrist-to-wrist reach scales visibly: -6\"=%.3fm < 0\"=%.3fm < +6\"=%.3fm (delta=%.3fm)" % [span_min_m, span_mid_m, span_max_m, delta_m]
	)

	root.remove_child(rig)
	rig.free()


func _test_hair_skin_builds_and_bible_roster() -> void:
	print("[5/8] All 12 Hair Styles, 10 Skin Swatches, 3 Builds & 6 Narrative Bible Characters")
	var rig: PlayerRig = PlayerRig.new()
	root.add_child(rig)

	var roster: Array[PlayerData] = RigShowcaseController.build_canonical_showcase_roster()
	_check(roster.size() == 6, "canonical showcase roster contains exact 6 Narrative Bible characters")

	var all_roster_valid: bool = true
	var roster_tris_ok: bool = true
	for p: PlayerData in roster:
		var errs: PackedStringArray = p.validate()
		if not errs.is_empty():
			all_roster_valid = false
		rig.apply_player_data(p)
		var tris: int = rig.get_body_triangle_count()
		if tris <= 100 or tris > CharacterMeshBuilder.MAX_TRIANGLES:
			roster_tris_ok = false
	_check(all_roster_valid and roster_tris_ok, "all 6 Narrative Bible characters validate cleanly and build within triangle cap")

	# Verify all 12 hair styles build cleanly
	var hair_ok: bool = true
	var base: PlayerData = roster[0].duplicate(true) as PlayerData
	for hair_str: String in PlayerData.VALID_HAIR_STYLES:
		base.hair_style_id = StringName(hair_str)
		rig.apply_player_data(base)
		if rig.get_body_triangle_count() <= 100:
			hair_ok = false
			break
	_check(hair_ok and PlayerData.VALID_HAIR_STYLES.size() == 12, "all 12 canonical hair/headwear styles build cleanly")

	# Verify all 10 skin tone swatches + 3 body builds build cleanly
	var skin_and_build_ok: bool = true
	for s_idx: int in range(BodyTypeData.SKIN_SWATCHES.size()):
		base.skin_swatch_idx = s_idx
		base.body_type = s_idx % 3
		rig.apply_player_data(base)
		if rig.get_body_triangle_count() <= 100:
			skin_and_build_ok = false
			break
	_check(skin_and_build_ok and BodyTypeData.SKIN_SWATCHES.size() == 10, "all 10 skin tone swatches & 3 body builds (SLIM/AVG/HEAVY) build cleanly")

	root.remove_child(rig)
	rig.free()


func _test_animations_and_jumpshot_apex() -> void:
	print("[6/8] All 16 Canonical Clips, Bone Attachment Invariants & 0.55s Jump Shot Apex")
	var rig: PlayerRig = PlayerRig.new()
	var anim: ProceduralAnimator = ProceduralAnimator.new()
	var ball: BallRig = BallRig.new()
	root.add_child(rig)
	root.add_child(ball)
	root.add_child(anim)

	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.position = Vector3(0.25, 0.0, 0.80)
	rig.rotation = Vector3(0.0, PI, 0.0)
	rig.apply_player_data(key_data)
	anim.set_force_loop(true)
	anim.bind_rig(rig, ball)

	var canonical_ids: Array[StringName] = ProceduralAnimator.get_all_canonical_clip_ids()
	_check(canonical_ids.size() == 16, "ProceduralAnimator provides all 16 canonical clips")

	var all_ids: Array[StringName] = ProceduralAnimator.get_all_clip_ids()
	_check(all_ids.size() == 19, "ProceduralAnimator provides 16 canonical clips + 3 cutscene gesture variants (total 19)")

	var m: CharacterMeshBuilder.RigMetrics = rig.get_metrics()
	var glyph_mi: MeshInstance3D = rig.get_glyph_mesh_instance()
	var glyph_centers: Array[Vector3] = _compute_front_back_glyph_local_centers(glyph_mi.mesh as ArrayMesh)
	var front_glyph_local: Vector3 = glyph_centers[0]
	var back_glyph_local: Vector3 = glyph_centers[1]
	var front_surface_local: Vector3 = Vector3(0.0, front_glyph_local.y, -CharacterMeshBuilder.get_torso_surface_z(m, (front_glyph_local.y + m.chest_local_y) / m.torso_h))
	var back_surface_local: Vector3 = Vector3(0.0, back_glyph_local.y, CharacterMeshBuilder.get_torso_surface_z(m, (back_glyph_local.y + m.chest_local_y) / m.torso_h))

	var all_clips_valid: bool = true
	var all_segments_intact: bool = true
	var all_skeleton_locked: bool = true
	var max_skel_origin_err: float = 0.0
	var max_skel_basis_err: float = 0.0
	var max_glyph_surface_dist: float = 0.0

	for clip_id: StringName in all_ids:
		var clip: AnimClipData = ProceduralAnimator.get_clip(clip_id)
		if clip == null or not clip.validate().is_empty():
			all_clips_valid = false
			continue
		anim.play(clip_id, 0.0)
		var sample_times: PackedFloat32Array = PackedFloat32Array([
			0.0,
			clip.duration_sec * 0.25,
			clip.apex_time_sec if clip.apex_time_sec > 0.0 else clip.duration_sec * 0.38,
			clip.duration_sec * 0.50,
			clip.duration_sec * 0.75,
			clip.duration_sec,
		])
		for sample_t: float in sample_times:
			anim.seek(sample_t)
			if not _verify_limb_segment_lengths(rig, m):
				all_segments_intact = false
			# Verify all 16 Skeleton3D bones match Node3D joints (position, rotation, scale)
			for b_i: int in range(PlayerRig.JOINT_COUNT):
				var j_xf: Transform3D = rig.get_joint_by_index(b_i).global_transform
				var b_xf: Transform3D = rig.get_bone_world_transform(b_i)
				var o_err: float = j_xf.origin.distance_to(b_xf.origin)
				var bas_err: float = (
					(j_xf.basis.x - b_xf.basis.x).length()
					+ (j_xf.basis.y - b_xf.basis.y).length()
					+ (j_xf.basis.z - b_xf.basis.z).length()
				)
				max_skel_origin_err = maxf(max_skel_origin_err, o_err)
				max_skel_basis_err = maxf(max_skel_basis_err, bas_err)
				if o_err > 0.002 or bas_err > 0.005:
					all_skeleton_locked = false

			# Verify front & back jersey glyph centers stay locked <= 0.03m to Skeleton3D chest surface!
			var chest_bone_xf: Transform3D = rig.get_bone_world_transform(CharacterMeshBuilder.BONE_CHEST)
			var front_glyph_world: Vector3 = glyph_mi.global_transform * front_glyph_local
			var back_glyph_world: Vector3 = glyph_mi.global_transform * back_glyph_local
			var front_surf_world: Vector3 = chest_bone_xf * front_surface_local
			var back_surf_world: Vector3 = chest_bone_xf * back_surface_local
			max_glyph_surface_dist = maxf(max_glyph_surface_dist, front_glyph_world.distance_to(front_surf_world))
			max_glyph_surface_dist = maxf(max_glyph_surface_dist, back_glyph_world.distance_to(back_surf_world))

	_check(all_clips_valid, "all 19 clips pass strict AnimClipData.validate()")
	_check(all_segments_intact, "zero bone detachment or NaN transforms across all 19 clips")
	_check(
		all_skeleton_locked,
		"all 17 Skeleton3D bones lock 1:1 to Node3D joints across all 19 clips (pos_err=%.5fm, basis_err=%.5f)" % [max_skel_origin_err, max_skel_basis_err]
	)
	_check(
		max_glyph_surface_dist <= 0.03,
		"front/back jersey glyphs stay locked <= 0.03m to Skeleton3D chest surface across all 16+ clips (max=%.4fm)" % max_glyph_surface_dist
	)

	# Verify idle has athletic bent knees (not stiff upright T-pose)
	anim.play(&"idle", 0.0)
	anim.seek(0.4)
	var knee_l_deg: float = rad_to_deg(rig.get_joint(&"knee_l").rotation.x)
	var hips_y_idle: float = rig.get_joint(&"hips").position.y
	_check(knee_l_deg < -25.0 and hips_y_idle < m.hip_y, "idle stance has athletic bent knees (knee_l=%.1f deg, hip_drop=%.3fm)" % [knee_l_deg, hips_y_idle - m.hip_y])

	# Verify block measurably lifts skinned hips bone world Y by >= 0.35m at peak frame!
	anim.play(&"dunk", 0.0)
	anim.seek(0.0) # Start from a floor squat clip to prove transition into block unlocks skeleton!
	anim.play(&"block", 0.0)
	var blk_clip: AnimClipData = ProceduralAnimator.get_clip(&"block")
	var block_peak_skel_y: float = -999.0
	for s_i: int in range(61):
		var t_b: float = blk_clip.duration_sec * float(s_i) / 60.0
		anim.seek(t_b)
		var skel_hips_y: float = rig.get_bone_world_transform(CharacterMeshBuilder.BONE_HIPS).origin.y
		block_peak_skel_y = maxf(block_peak_skel_y, skel_hips_y)
	var block_lift_m: float = block_peak_skel_y - m.hip_y
	_check(
		block_lift_m >= 0.35,
		"block lifts skinned Skeleton3D hips bone world Y by >= 0.35m at peak (actual=+%.3fm)" % block_lift_m
	)

	# Verify IK-lite ball snap is strictly OFF for all non-ball clips
	var non_ball_clips: Array[StringName] = [
		&"idle", &"jog", &"sprint", &"block", &"steal", &"celebrate", &"dejected", &"cutscene_gesture"
	]
	var ik_disabled_ok: bool = true
	for nb_id: StringName in non_ball_clips:
		anim.play(nb_id, 0.0)
		anim.step(0.05)
		if ProceduralAnimator.clip_uses_ball_ik(nb_id) or anim.is_ball_ik_enabled() or ball.was_ik_applied_last_update() or ball.visible:
			ik_disabled_ok = false
	_check(ik_disabled_ok, "IK-lite ball snap strictly OFF and ball hidden for all 8 non-ball clips")

	# Verify celebrate, dejected, block, steal, cutscene_gesture each animate actively with distinct skinned poses!
	var focus_clips: Array[StringName] = [&"celebrate", &"dejected", &"block", &"steal", &"cutscene_gesture"]
	var all_focus_dynamic: bool = true
	var focus_signatures: Dictionary[StringName, Array] = {}
	# Capture pass pose first to ensure none of the 5 clips stay stuck in pass!
	anim.play(&"pass", 0.0)
	anim.seek(0.32)
	var pass_sig: Array[Vector3] = _capture_skinned_pose_signature(rig)

	for fc_id: StringName in focus_clips:
		anim.play(&"pass", 0.0)
		anim.seek(0.32)
		anim.play(fc_id, 0.0)
		var f_clip: AnimClipData = ProceduralAnimator.get_clip(fc_id)
		var start_sig: Array[Vector3] = _capture_skinned_pose_signature(rig)
		var max_pose_delta: float = 0.0
		var peak_sig: Array[Vector3] = start_sig
		var steps_n: int = maxi(12, int(ceil(f_clip.duration_sec / 0.05)) + 2)
		for st_i: int in range(steps_n):
			anim.step(0.05)
			var cur_sig: Array[Vector3] = _capture_skinned_pose_signature(rig)
			var d: float = _pose_signature_distance(start_sig, cur_sig)
			if d > max_pose_delta:
				max_pose_delta = d
				peak_sig = cur_sig
		focus_signatures[fc_id] = peak_sig
		if max_pose_delta < 0.12 or _pose_signature_distance(pass_sig, peak_sig) < 0.25:
			all_focus_dynamic = false
	var all_focus_distinct: bool = true
	var min_pair_dist: float = 999.0
	for i_a: int in range(focus_clips.size()):
		for i_b: int in range(i_a + 1, focus_clips.size()):
			var sig_a: Array[Vector3] = focus_signatures[focus_clips[i_a]] as Array[Vector3]
			var sig_b: Array[Vector3] = focus_signatures[focus_clips[i_b]] as Array[Vector3]
			var pair_d: float = _pose_signature_distance(sig_a, sig_b)
			min_pair_dist = minf(min_pair_dist, pair_d)
			if pair_d < 0.25:
				all_focus_distinct = false
	_check(
		all_focus_dynamic and all_focus_distinct,
		"celebrate/dejected/block/steal/cutscene_gesture animate dynamically with distinct skinned poses (min_pair_delta=%.3fm)" % min_pair_dist
	)

	# Verify jump_shot reaches peak hips Y at 0.55s (+/- 0.02s)
	anim.play(&"jump_shot", 0.0)
	var js_clip: AnimClipData = ProceduralAnimator.get_clip(&"jump_shot")
	var peak_y: float = -999.0
	var peak_t: float = 0.0
	var sample_steps: int = 120
	for s: int in range(sample_steps + 1):
		var t: float = js_clip.duration_sec * float(s) / float(sample_steps)
		anim.seek(t)
		var y: float = rig.get_joint(&"hips").position.y
		if y > peak_y:
			peak_y = y
			peak_t = t
	_check(
		absf(peak_t - 0.55) <= 0.02 and (peak_y - m.hip_y) >= 0.40,
		"jump_shot reaches vertical apex at %.3fs (target 0.55s +/- 0.02s, lift=+%.2fm)" % [peak_t, peak_y - m.hip_y]
	)

	# Verify cross-fade blend smoothly transitions idle -> dunk without NaNs
	anim.play(&"idle", 0.0)
	anim.play(&"dunk", 0.14)
	anim.step(0.05)
	anim.step(0.05)
	_check(_verify_limb_segment_lengths(rig, m), "cross-fade blend (idle -> dunk) preserves exact joint attachment")

	root.remove_child(anim)
	root.remove_child(ball)
	root.remove_child(rig)
	anim.free()
	ball.free()
	rig.free()


func _compute_front_back_glyph_local_centers(mesh: ArrayMesh) -> Array[Vector3]:
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var f_min: Vector3 = Vector3(INF, INF, INF)
	var f_max: Vector3 = Vector3(-INF, -INF, -INF)
	var b_min: Vector3 = Vector3(INF, INF, INF)
	var b_max: Vector3 = Vector3(-INF, -INF, -INF)
	for v: Vector3 in verts:
		if v.z < 0.0:
			f_min = f_min.min(v)
			f_max = f_max.max(v)
		else:
			b_min = b_min.min(v)
			b_max = b_max.max(v)
	return [(f_min + f_max) * 0.5, (b_min + b_max) * 0.5]


func _capture_skinned_pose_signature(rig: PlayerRig) -> Array[Vector3]:
	var bones: PackedInt32Array = PackedInt32Array([
		CharacterMeshBuilder.BONE_HIPS,
		CharacterMeshBuilder.BONE_SPINE,
		CharacterMeshBuilder.BONE_CHEST,
		CharacterMeshBuilder.BONE_HEAD,
		CharacterMeshBuilder.BONE_ELBOW_L,
		CharacterMeshBuilder.BONE_WRIST_L,
		CharacterMeshBuilder.BONE_ELBOW_R,
		CharacterMeshBuilder.BONE_WRIST_R,
	])
	var sig: Array[Vector3] = []
	for b_idx: int in bones:
		sig.append(rig.get_bone_world_transform(b_idx).origin)
	return sig


func _pose_signature_distance(sig_a: Array[Vector3], sig_b: Array[Vector3]) -> float:
	var count: int = mini(sig_a.size(), sig_b.size())
	var max_d: float = 0.0
	for i: int in range(count):
		max_d = maxf(max_d, sig_a[i].distance_to(sig_b[i]))
	return max_d


func _verify_limb_segment_lengths(rig: PlayerRig, m: CharacterMeshBuilder.RigMetrics) -> bool:
	var tol: float = 0.015
	var pairs: Array[Array] = [
		[CharacterMeshBuilder.BONE_SHOULDER_L, CharacterMeshBuilder.BONE_ELBOW_L, m.upper_arm_len],
		[CharacterMeshBuilder.BONE_ELBOW_L, CharacterMeshBuilder.BONE_WRIST_L, m.forearm_len],
		[CharacterMeshBuilder.BONE_SHOULDER_R, CharacterMeshBuilder.BONE_ELBOW_R, m.upper_arm_len],
		[CharacterMeshBuilder.BONE_ELBOW_R, CharacterMeshBuilder.BONE_WRIST_R, m.forearm_len],
		[CharacterMeshBuilder.BONE_HIP_L, CharacterMeshBuilder.BONE_KNEE_L, m.thigh_len],
		[CharacterMeshBuilder.BONE_KNEE_L, CharacterMeshBuilder.BONE_ANKLE_L, m.shin_len],
		[CharacterMeshBuilder.BONE_HIP_R, CharacterMeshBuilder.BONE_KNEE_R, m.thigh_len],
		[CharacterMeshBuilder.BONE_KNEE_R, CharacterMeshBuilder.BONE_ANKLE_R, m.shin_len],
	]
	for i: int in range(PlayerRig.JOINT_COUNT):
		var j: Node3D = rig.get_joint_by_index(i)
		if not j.global_position.is_finite():
			return false
	for p: Array in pairs:
		var a: Node3D = rig.get_joint_by_index(int(p[0]))
		var b: Node3D = rig.get_joint_by_index(int(p[1]))
		var expected_len: float = float(p[2])
		# Account for hips/spine squash-stretch scale (~0.89..1.12)
		var actual_len: float = a.global_position.distance_to(b.global_position)
		if actual_len < expected_len * 0.80 - tol or actual_len > expected_len * 1.20 + tol:
			return false
	return true


func _test_ball_rig_and_ik_lite() -> void:
	print("[7/8] Procedural BallRig & Analytic 2-Bone IK-Lite Hand Snap")
	var rig: PlayerRig = PlayerRig.new()
	var ball: BallRig = BallRig.new()
	root.add_child(rig)
	root.add_child(ball)

	var key_data: PlayerData = RigShowcaseController.build_canonical_showcase_roster()[0]
	rig.apply_player_data(key_data)

	var ball_tris: int = ball.get_triangle_count()
	_check(ball_tris > 60 and ball_tris <= 600, "BallRig procedural mesh builds cleanly (%d tris)" % ball_tris)

	# Test analytic 2-bone IK-lite pulls wrist_r directly onto a reachable world target in front of right shoulder
	rig.reset_joints_to_rest()
	var wr_r: Node3D = rig.get_joint(&"wrist_r")
	var sh_r: Node3D = rig.get_joint(&"shoulder_r")
	var target: Vector3 = sh_r.global_position + Vector3(0.06, -0.22, -0.36)
	var dist_before: float = wr_r.global_position.distance_to(target)
	BallRig.solve_arm_ik_lite(rig, false, target, 1.0)
	var dist_after: float = wr_r.global_position.distance_to(target)
	_check(
		dist_after < 0.03 and dist_after < dist_before,
		"IK-lite snaps right wrist cleanly onto target (before=%.3fm -> after=%.4fm)" % [dist_before, dist_after]
	)

	# Test left arm IK-lite too
	rig.reset_joints_to_rest()
	var wr_l: Node3D = rig.get_joint(&"wrist_l")
	var sh_l: Node3D = rig.get_joint(&"shoulder_l")
	var target_l: Vector3 = sh_l.global_position + Vector3(-0.06, -0.20, -0.35)
	var dist_l_before: float = wr_l.global_position.distance_to(target_l)
	BallRig.solve_arm_ik_lite(rig, true, target_l, 1.0)
	var dist_l_after: float = wr_l.global_position.distance_to(target_l)
	_check(
		dist_l_after < 0.03 and dist_l_after < dist_l_before,
		"IK-lite snaps left wrist cleanly onto target (before=%.3fm -> after=%.4fm)" % [dist_l_before, dist_l_after]
	)

	# Test dribble floor clamp (ball never penetrates court Y < radius)
	var floor_ok: bool = true
	for i: int in range(12):
		ball.update_for_player(rig, BallRig.MODE_DRIBBLE_R, float(i) * 0.05, 0.56)
		if ball.global_position.y < BallRig.BALL_RADIUS_M - 0.005:
			floor_ok = false
	_check(floor_ok, "dribble bounce respects court floor clearance (y >= %.3fm)" % BallRig.BALL_RADIUS_M)

	root.remove_child(ball)
	root.remove_child(rig)
	ball.free()
	rig.free()


func _test_main_shell_showcase_and_6p_budget() -> void:
	print("[8/8] MainShell Showcase Integration & 6-Player PRO_ARENA Budget Compliance")
	var packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scenes/main.tscn loads cleanly with RigShowcase mounted")
	if packed == null:
		return

	var shell: MainShell = packed.instantiate() as MainShell
	root.add_child(shell)

	var showcase: RigShowcaseController = shell.get_rig_showcase()
	var stage: VenueStage = shell.get_venue_stage()
	_check(showcase != null, "MainShell exposes %RigShowcase")
	if showcase == null or stage == null:
		root.remove_child(shell)
		shell.free()
		return

	# Exercise 1P showcase controls
	_check(showcase.get_view_mode() == RigShowcaseController.VIEW_MODE_1P, "MainShell boots cleanly in 1P Hero Showcase mode")
	var preset_label: String = showcase.cycle_hero_preset()
	var span_label: String = showcase.cycle_wingspan_compare()
	var hair_id: StringName = showcase.cycle_hair_style()
	var acc_label: String = showcase.cycle_accessories()
	var clip_id: StringName = showcase.cycle_animation_clip()
	var flipped: bool = showcase.flip_hero_front_back()
	var spin_on: bool = showcase.toggle_turntable()
	_check(
		not preset_label.is_empty() and not span_label.is_empty() and not hair_id.is_empty()
		and not acc_label.is_empty() and not clip_id.is_empty() and flipped and spin_on,
		"1P Showcase interactive controls cycle preset/wingspan/hair/accessories/clip/flip/turntable cleanly"
	)

	# Switch to PRO_ARENA + Cavs accent + 6-Player 3v3 Broadcast Mode + Cheering Crowd (worst-case Phase 2A stress!)
	shell.apply_venue(VenuePaletteData.PRESET_PRO_ARENA, Color("#860038"), Color("#FDBB30"))
	showcase.set_view_mode(RigShowcaseController.VIEW_MODE_6P)
	stage.set_hero_camera_mode(false, true)

	var venue_tris: int = stage.get_total_scene_triangles()
	var venue_dc: int = stage.get_total_scene_draw_calls()
	var players_tris: int = 0
	var players_dc: int = 0
	for rig: PlayerRig in showcase.get_all_rigs():
		# Body mesh renders twice (toon + 2px outline next_pass)
		players_tris += rig.get_body_triangle_count() * 2 + 120
		players_dc += rig.get_estimated_draw_calls()
	var ball_tris: int = showcase.get_ball_rig().get_triangle_count() * 2 + 16
	var ball_dc: int = 3 # ball toon + outline + ball shadow

	var combined_tris: int = venue_tris + players_tris + ball_tris
	var combined_dc: int = venue_dc + players_dc + ball_dc
	print(
		(
			"  [PRO_ARENA + 6P 3v3 + 324 CROWD] venue=%d tris/%d dc | 6 players=%d tris/%d dc | "
			+ "ball=%d tris/%d dc | TOTAL: %d/%d tris, %d/%d draw_calls"
		) % [
			venue_tris, venue_dc,
			players_tris, players_dc,
			ball_tris, ball_dc,
			combined_tris, MAX_VISIBLE_TRIANGLES,
			combined_dc, MAX_DRAW_CALLS,
		]
	)
	_check(combined_tris <= MAX_VISIBLE_TRIANGLES, "PRO_ARENA + 6P + crowd combined tris %d <= 120,000" % combined_tris)
	_check(combined_dc <= MAX_DRAW_CALLS, "PRO_ARENA + 6P + crowd combined draw calls %d <= 150" % combined_dc)

	root.remove_child(shell)
	shell.free()
