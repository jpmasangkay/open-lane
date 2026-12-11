class_name RigShowcaseController
extends Node3D
## Phase 2A Interactive Character Showcase controller:
## - 1-Player 2K-Style Showcase Mode: close-up turntable + front/back jersey flip,
##   preset switcher, -6"/+6" wingspan comparison toggle, all 12 hair styles, accessories,
##   and all 16 procedural animation clips + IK-lite basketball.
## - 6-Player 3v3 Broadcast Mode: all 6 canonical Narrative Bible characters live on court.

signal view_mode_changed(new_mode: StringName)

const VIEW_MODE_1P: StringName = &"SHOWCASE_1P"
const VIEW_MODE_6P: StringName = &"BROADCAST_6P"
const ANGLE_LABELS: PackedStringArray = ["FRONT", "3/4", "SIDE"]
const ANGLE_YAWS_RAD: PackedFloat32Array = [PI, PI - 0.58, PI * 0.5]

static func _get_accessory_preset(idx: int) -> PackedStringArray:
	match idx:
		0:
			return PackedStringArray([])
		1:
			return PackedStringArray(["white_headband", "double_sleeve"])
		2:
			return PackedStringArray(["black_knee_pads", "mismatched_socks"])
		3:
			return PackedStringArray(["white_calf_sleeves", "wristbands", "yellow_kicks"])
		4:
			return PackedStringArray(["left_sleeve", "mismatched_neon_kicks"])
	return PackedStringArray([])

const ACCESSORY_PRESET_LABELS: PackedStringArray = [
	"Default",
	"None",
	"Headband+Sleeves",
	"Pads+MismatchSocks",
	"CalfSlv+YellowKicks",
	"LeftSlv+NeonKicks",
]

var _canonical_presets: Array[PlayerData] = []
var _rigs: Array[PlayerRig] = []
var _animators: Array[ProceduralAnimator] = []
var _ball_rig: BallRig = null

var _view_mode: StringName = VIEW_MODE_1P
var _hero_preset_idx: int = 0
var _hair_idx: int = 0
var _accessory_mode_idx: int = 0 # 0 = preset canonical accessories, 1..5 = ACCESSORY_PRESETS[idx-1]
var _wingspan_override_mode: int = 0 # 0 = preset default, 1 = -6", 2 = +6"
var _clip_idx: int = 0
var _angle_preset_idx: int = 0 # 0=FRONT, 1=3/4, 2=SIDE
var _anim_slow_mo: bool = false
var _anim_paused: bool = false
var _hero_facing_back: bool = false
var _turntable_enabled: bool = false
var _hero_target_yaw: float = PI
var _hero_current_yaw: float = PI

var _home_team: TeamData = null
var _away_team: TeamData = null
var _builder_mode: bool = false
var _builder_player: PlayerData = null
var _builder_team: TeamData = null
var _reaction_return_timer: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	_ensure_initialized()


func _process(delta: float) -> void:
	if not _initialized or _rigs.is_empty():
		return
	var dt: float = minf(delta, 0.05)
	if _view_mode == VIEW_MODE_1P:
		var hero: PlayerRig = _rigs[0]
		if _turntable_enabled:
			_hero_target_yaw = fmod(_hero_target_yaw + 0.65 * dt, TAU)
		_hero_current_yaw = lerp_angle(_hero_current_yaw, _hero_target_yaw, 1.0 - exp(-9.0 * dt))
		hero.rotation.y = _hero_current_yaw
		if not _animators.is_empty():
			# Feed active camera world position for natural Builder/Showcase head gaze stabilization
			var vp: Viewport = get_viewport()
			var cam: Camera3D = vp.get_camera_3d() if vp != null else null
			if cam != null:
				_animators[0].set_look_target_world(cam.global_position)
		if _builder_mode and _reaction_return_timer > 0.0:
			_reaction_return_timer = maxf(0.0, _reaction_return_timer - dt)
			if _reaction_return_timer <= 0.0 and not _animators.is_empty():
				_animators[0].set_ball_rig(_ball_rig)
				_animators[0].set_force_loop(true)
				_animators[0].play(&"builder_idle", 0.16)
	elif _rigs.size() >= 6 and _animators.size() >= 6:
		# 6P Showcase: offense tracks rim/ball while defense locks eyes on matchup!
		var rim_target: Vector3 = Vector3(0.0, 3.05, -5.6)
		var key_eye_target: Vector3 = _rigs[0].global_position + Vector3(0.0, 1.65, 0.0)
		_animators[0].set_look_target_world(rim_target)
		_animators[1].set_look_target_world(key_eye_target)
		_animators[2].set_look_target_world(key_eye_target)
		_animators[3].set_look_target_world(key_eye_target)
		_animators[4].set_look_target_world(key_eye_target)
		_animators[5].set_look_target_world(_rigs[1].global_position + Vector3(0.0, 1.65, 0.0))


func set_team_colors(primary: Color, accent: Color) -> void:
	_ensure_initialized()
	_home_team.primary_color = primary
	_home_team.accent_color = accent
	# Crisp away contrast jersey (light pearl base + opponent dark/accent trim) so 3v3 teams read cleanly
	var dark_base: bool = primary.get_luminance() < 0.48
	_away_team.primary_color = Color("#eef2f6") if dark_base else Color("#1e2433")
	_away_team.accent_color = accent if dark_base else Color("#f59e0b")
	if _away_team.primary_color.get_luminance() > 0.7 and _away_team.accent_color.get_luminance() > 0.65:
		_away_team.accent_color = primary
	_rebuild_active_players()


func set_view_mode(mode: StringName) -> void:
	_ensure_initialized()
	if mode != VIEW_MODE_1P and mode != VIEW_MODE_6P:
		return
	if mode == VIEW_MODE_6P and _builder_mode:
		_builder_mode = false
		_reaction_return_timer = 0.0
	_view_mode = mode
	_layout_players_for_mode()
	view_mode_changed.emit(_view_mode)


func set_builder_mode(enabled: bool) -> void:
	_ensure_initialized()
	_builder_mode = enabled
	_reaction_return_timer = 0.0
	if _builder_mode:
		_view_mode = VIEW_MODE_1P
		_turntable_enabled = false
		_hero_facing_back = false
		_angle_preset_idx = 0
		_anim_slow_mo = false
		_anim_paused = false
		if not _animators.is_empty():
			_animators[0].set_time_scale(1.0)
			_animators[0].set_playing(true)
		_hero_target_yaw = PI
		_hero_current_yaw = PI
		_layout_players_for_mode()
		_rebuild_hero()
	else:
		_rebuild_active_players()
		_layout_players_for_mode()


func is_builder_mode() -> bool:
	return _builder_mode


func apply_builder_player(player: PlayerData, team: TeamData = null) -> void:
	_ensure_initialized()
	assert(player != null, "RigShowcaseController.apply_builder_player requires non-null PlayerData")
	_builder_player = player.duplicate(true) as PlayerData
	if not _canonical_presets.is_empty():
		_canonical_presets[0] = _builder_player.duplicate(true) as PlayerData
	var resolved_team: TeamData = team if team != null else _builder_team
	if _builder_mode:
		_rigs[0].apply_player_data(_builder_player, resolved_team)
		_animators[0].set_ball_rig(_ball_rig)
		var cur_clip: StringName = _animators[0].get_current_clip_id()
		if cur_clip.is_empty() or cur_clip == &"idle":
			_animators[0].set_force_loop(true)
			_animators[0].play(&"builder_idle", 0.0)
		else:
			# Preserve living idle phase or ongoing reaction across live mesh rebuilds!
			_animators[0].step(0.0)
	else:
		_rebuild_active_players()


func orbit_hero_yaw(delta_rad: float) -> void:
	_ensure_initialized()
	_turntable_enabled = false
	_hero_target_yaw = wrapf(_hero_target_yaw + delta_rad, -PI, PI)
	_hero_facing_back = absf(angle_difference(_hero_target_yaw, 0.0)) < absf(angle_difference(_hero_target_yaw, PI))


func trigger_builder_reaction(clip_id: StringName = &"react_hair_nod") -> void:
	_ensure_initialized()
	if not _builder_mode or _animators.is_empty():
		return
	var clip: AnimClipData = ProceduralAnimator.get_clip(clip_id)
	if clip == null:
		return
	_animators[0].set_ball_rig(_ball_rig)
	_animators[0].set_force_loop(false)
	_animators[0].play(clip_id, 0.12)
	_reaction_return_timer = maxf(0.45, clip.duration_sec)


func get_view_mode() -> StringName:
	return _view_mode


func toggle_view_mode() -> StringName:
	set_view_mode(VIEW_MODE_6P if _view_mode == VIEW_MODE_1P else VIEW_MODE_1P)
	return _view_mode


func select_hero_preset(idx: int) -> void:
	_ensure_initialized()
	_hero_preset_idx = posmod(idx, _canonical_presets.size())
	var preset: PlayerData = _canonical_presets[_hero_preset_idx]
	var hair_found: int = PlayerData.VALID_HAIR_STYLES.find(String(preset.hair_style_id))
	_hair_idx = maxi(0, hair_found)
	_accessory_mode_idx = 0
	_wingspan_override_mode = 0
	_rebuild_hero()


func cycle_hero_preset() -> String:
	select_hero_preset(_hero_preset_idx + 1)
	return get_hero_label()


func cycle_hair_style() -> StringName:
	_ensure_initialized()
	_hair_idx = (_hair_idx + 1) % PlayerData.VALID_HAIR_STYLES.size()
	_rebuild_hero()
	return StringName(PlayerData.VALID_HAIR_STYLES[_hair_idx])


func cycle_accessories() -> String:
	_ensure_initialized()
	_accessory_mode_idx = (_accessory_mode_idx + 1) % ACCESSORY_PRESET_LABELS.size()
	_rebuild_hero()
	return ACCESSORY_PRESET_LABELS[_accessory_mode_idx]


func cycle_wingspan_compare() -> String:
	_ensure_initialized()
	_wingspan_override_mode = (_wingspan_override_mode + 1) % 3
	_rebuild_hero()
	return get_wingspan_label()


func get_lab_clip_ids() -> Array[StringName]:
	var clips: Array[StringName] = ProceduralAnimator.get_all_clip_ids()
	for ext_id: StringName in [&"jump_shot_3pt", &"builder_idle", &"def_slide_l", &"def_slide_r"]:
		if not clips.has(ext_id):
			clips.append(ext_id)
	return clips


func cycle_animation_clip() -> StringName:
	return step_animation_clip(1)


func step_animation_clip(delta_idx: int) -> StringName:
	_ensure_initialized()
	var clips: Array[StringName] = get_lab_clip_ids()
	_clip_idx = posmod(_clip_idx + delta_idx, clips.size())
	var next_clip: StringName = clips[_clip_idx]
	play_clip(next_clip)
	return next_clip


func play_clip(clip_id: StringName) -> void:
	_ensure_initialized()
	var clips: Array[StringName] = get_lab_clip_ids()
	var found: int = clips.find(clip_id)
	if found >= 0:
		_clip_idx = found
	if not _animators.is_empty():
		_animators[0].set_force_loop(true)
		_animators[0].play(clip_id, 0.14)
		_animators[0].set_time_scale(0.25 if _anim_slow_mo else 1.0)
		_animators[0].set_playing(not _anim_paused)


func toggle_anim_speed() -> float:
	_ensure_initialized()
	_anim_slow_mo = not _anim_slow_mo
	var scale_val: float = 0.25 if _anim_slow_mo else 1.0
	if not _animators.is_empty():
		_animators[0].set_time_scale(scale_val)
	return scale_val


func is_anim_slow_mo() -> bool:
	return _anim_slow_mo


func toggle_anim_paused() -> bool:
	_ensure_initialized()
	_anim_paused = not _anim_paused
	if not _animators.is_empty():
		_animators[0].set_playing(not _anim_paused)
	return _anim_paused


func is_anim_paused() -> bool:
	return _anim_paused


func scrub_anim_frames(frame_delta: int) -> float:
	_ensure_initialized()
	if _animators.is_empty():
		return 0.0
	_anim_paused = true
	_animators[0].set_playing(false)
	_animators[0].step_scrub_frames(frame_delta, 60.0)
	return _animators[0].get_current_time_sec()


func cycle_camera_angle(snap: bool = false) -> String:
	_ensure_initialized()
	_turntable_enabled = false
	_hero_facing_back = false
	_angle_preset_idx = (_angle_preset_idx + 1) % ANGLE_LABELS.size()
	_hero_target_yaw = ANGLE_YAWS_RAD[_angle_preset_idx]
	if snap:
		_hero_current_yaw = _hero_target_yaw
		if not _rigs.is_empty():
			_rigs[0].rotation.y = _hero_current_yaw
	return ANGLE_LABELS[_angle_preset_idx]


func get_camera_angle_label() -> String:
	return ANGLE_LABELS[_angle_preset_idx]


func get_current_clip_time_label() -> String:
	if _animators.is_empty():
		return "0.00s"
	return "%.2f/%.2fs" % [_animators[0].get_current_time_sec(), _animators[0].get_current_duration_sec()]


func flip_hero_front_back(snap: bool = false) -> bool:
	_ensure_initialized()
	_turntable_enabled = false
	_hero_facing_back = not _hero_facing_back
	# Rig faces -Z: yaw PI faces camera (+Z), yaw 0 shows back jersey name/number to camera!
	_hero_target_yaw = 0.0 if _hero_facing_back else PI
	if snap:
		_hero_current_yaw = _hero_target_yaw
		if not _rigs.is_empty():
			_rigs[0].rotation.y = _hero_current_yaw
	return _hero_facing_back


func toggle_turntable() -> bool:
	_ensure_initialized()
	_turntable_enabled = not _turntable_enabled
	return _turntable_enabled


func is_turntable_enabled() -> bool:
	return _turntable_enabled


func is_hero_facing_back() -> bool:
	return _hero_facing_back


func get_hero_rig() -> PlayerRig:
	_ensure_initialized()
	return _rigs[0]


func get_all_rigs() -> Array[PlayerRig]:
	_ensure_initialized()
	return _rigs


func get_hero_animator() -> ProceduralAnimator:
	_ensure_initialized()
	return _animators[0]


func get_all_animators() -> Array[ProceduralAnimator]:
	_ensure_initialized()
	return _animators


func get_ball_rig() -> BallRig:
	_ensure_initialized()
	return _ball_rig


func get_hero_label() -> String:
	_ensure_initialized()
	var p: PlayerData = _canonical_presets[_hero_preset_idx]
	return "%s #%s" % [p.nickname if not p.nickname.is_empty() else p.display_name, p.jersey_number]


func get_current_hair_id() -> StringName:
	return StringName(PlayerData.VALID_HAIR_STYLES[_hair_idx])


func get_current_accessory_label() -> String:
	return ACCESSORY_PRESET_LABELS[_accessory_mode_idx]


func get_wingspan_label() -> String:
	var p: PlayerData = _build_effective_hero_data()
	var sign_str: String = "+" if p.wingspan_delta_in >= 0 else ""
	var suffix: String = ""
	if _wingspan_override_mode == 1:
		suffix = " [MIN]"
	elif _wingspan_override_mode == 2:
		suffix = " [MAX]"
	return "SPAN: %s%d\"%s" % [sign_str, p.wingspan_delta_in, suffix]


func get_current_clip_id() -> StringName:
	var clips: Array[StringName] = get_lab_clip_ids()
	return clips[posmod(_clip_idx, clips.size())]


func get_canonical_presets() -> Array[PlayerData]:
	_ensure_initialized()
	return _canonical_presets


static func build_canonical_showcase_roster() -> Array[PlayerData]:
	# Verbatim 6 characters from docs/open_lane_narrative_bible.pdf (Section 3 & Section 4.3)
	var roster: Array[PlayerData] = []

	# 0) Key (Protagonist MYPLAYER)
	var key_p: PlayerData = PlayerData.new()
	key_p.player_id = &"MYPLAYER"
	key_p.display_name = "Jordan Carter"
	key_p.nickname = "Key"
	key_p.position = PlayerData.Position.PG
	key_p.jersey_number = "7"
	key_p.height_m = 1.90
	key_p.weight_lbs = 195
	key_p.wingspan_delta_in = 0
	key_p.body_type = PlayerData.BodyBuild.AVG
	key_p.skin_swatch_idx = 6 # S7
	key_p.hair_style_id = &"short_fade"
	key_p.accessories = PackedStringArray([])
	key_p.verbal_tic = "Lane's open."
	key_p.blip_pitch_hz = 240.0
	roster.append(key_p)

	# 1) Jalen "Static" Brooks (NPC_22)
	var jalen: PlayerData = PlayerData.new()
	jalen.player_id = &"NPC_22"
	jalen.display_name = "Jalen Brooks"
	jalen.nickname = "Static"
	jalen.position = PlayerData.Position.PG
	jalen.jersey_number = "0"
	jalen.height_m = 1.86
	jalen.weight_lbs = 182
	jalen.wingspan_delta_in = 4
	jalen.body_type = PlayerData.BodyBuild.SLIM
	jalen.skin_swatch_idx = 7 # S8
	jalen.hair_style_id = &"cornrows"
	jalen.accessories = PackedStringArray(["mismatched_neon_kicks"])
	jalen.verbal_tic = "You're on skates."
	jalen.blip_pitch_hz = 295.0
	roster.append(jalen)

	# 2) Dante "Glass" Novak (NPC_21)
	var dante: PlayerData = PlayerData.new()
	dante.player_id = &"NPC_21"
	dante.display_name = "Dante Novak"
	dante.nickname = "Glass"
	dante.position = PlayerData.Position.SF
	dante.jersey_number = "1"
	dante.height_m = 2.01
	dante.weight_lbs = 212
	dante.wingspan_delta_in = 5
	dante.body_type = PlayerData.BodyBuild.SLIM
	dante.skin_swatch_idx = 2 # S3
	dante.hair_style_id = &"shaggy_mop"
	dante.accessories = PackedStringArray(["double_sleeve", "white_headband"])
	dante.verbal_tic = "Too small, Dayton."
	dante.blip_pitch_hz = 245.0
	roster.append(dante)

	# 3) Andre "Anvil" Thorne (NPC_23)
	var andre: PlayerData = PlayerData.new()
	andre.player_id = &"NPC_23"
	andre.display_name = "Andre Thorne"
	andre.nickname = "Anvil"
	andre.position = PlayerData.Position.C
	andre.jersey_number = "34"
	andre.height_m = 2.13
	andre.weight_lbs = 262
	andre.wingspan_delta_in = 6
	andre.body_type = PlayerData.BodyBuild.HEAVY
	andre.skin_swatch_idx = 9 # S10
	andre.hair_style_id = &"buzz_cut"
	andre.accessories = PackedStringArray(["black_knee_pads"])
	andre.verbal_tic = "Wrong zip code."
	andre.blip_pitch_hz = 140.0
	roster.append(andre)

	# 4) Soren Lindqvist (NPC_24)
	var soren: PlayerData = PlayerData.new()
	soren.player_id = &"NPC_24"
	soren.display_name = "Soren Lindqvist"
	soren.nickname = "Soren"
	soren.position = PlayerData.Position.PF
	soren.jersey_number = "14"
	soren.height_m = 2.06
	soren.weight_lbs = 218
	soren.wingspan_delta_in = 2
	soren.body_type = PlayerData.BodyBuild.SLIM
	soren.skin_swatch_idx = 0 # S1
	soren.hair_style_id = &"slick_back"
	soren.accessories = PackedStringArray(["white_calf_sleeves"])
	soren.verbal_tic = "Simple geometry."
	soren.blip_pitch_hz = 210.0
	roster.append(soren)

	# 5) Malik "Moose" Osei (NPC_29)
	var moose: PlayerData = PlayerData.new()
	moose.player_id = &"NPC_29"
	moose.display_name = "Malik Osei"
	moose.nickname = "Moose"
	moose.position = PlayerData.Position.PF
	moose.jersey_number = "23"
	moose.height_m = 2.08
	moose.weight_lbs = 240
	moose.wingspan_delta_in = 6
	moose.body_type = PlayerData.BodyBuild.AVG
	moose.skin_swatch_idx = 9 # S10
	moose.hair_style_id = &"afro_pick"
	moose.accessories = PackedStringArray(["yellow_kicks"])
	moose.verbal_tic = "Wait—we get per diem?"
	moose.blip_pitch_hz = 215.0
	roster.append(moose)

	return roster


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	_canonical_presets = build_canonical_showcase_roster()

	_home_team = TeamData.new()
	_home_team.team_id = &"HS_DUNBAR"
	_home_team.team_name = "Dunbar High School"
	_home_team.city = "Dayton, OH"
	_home_team.primary_color = Color("#1D4ED8")
	_home_team.accent_color = Color("#F8FAFC")

	_builder_team = _home_team.duplicate(true) as TeamData

	_away_team = TeamData.new()
	_away_team.team_id = &"HS_STVM"
	_away_team.team_name = "St. Vincent-St. Mary HS"
	_away_team.city = "Akron, OH"
	_away_team.primary_color = Color("#eef2f6")
	_away_team.accent_color = Color("#166534")

	_ball_rig = BallRig.new()
	_ball_rig.name = "ShowcaseBasketball"
	add_child(_ball_rig)

	_rigs.resize(6)
	_animators.resize(6)
	for i: int in range(6):
		var rig: PlayerRig = PlayerRig.new()
		rig.name = "PlayerRig_%d" % i
		add_child(rig)
		_rigs[i] = rig

		var anim: ProceduralAnimator = ProceduralAnimator.new()
		anim.name = "Animator_%d" % i
		anim.set_force_loop(true)
		add_child(anim)
		anim.bind_rig(rig, _ball_rig if i == 0 else null)
		_animators[i] = anim

	_rebuild_active_players()
	_layout_players_for_mode()


func _build_effective_hero_data() -> PlayerData:
	var base: PlayerData = _canonical_presets[_hero_preset_idx]
	var copy: PlayerData = base.duplicate(true) as PlayerData
	copy.hair_style_id = StringName(PlayerData.VALID_HAIR_STYLES[_hair_idx])
	if _wingspan_override_mode == 1:
		copy.wingspan_delta_in = -6
	elif _wingspan_override_mode == 2:
		copy.wingspan_delta_in = 6
	if _accessory_mode_idx > 0:
		copy.accessories = _get_accessory_preset(_accessory_mode_idx - 1)
	return copy


func _rebuild_hero() -> void:
	if _builder_mode and _builder_player != null:
		_rigs[0].apply_player_data(_builder_player, _builder_team)
		_animators[0].set_ball_rig(_ball_rig)
		_animators[0].set_force_loop(true)
		_animators[0].play(&"builder_idle", 0.0)
		return
	var hero_data: PlayerData = _build_effective_hero_data()
	_rigs[0].apply_player_data(hero_data, _home_team)
	var clip_id: StringName = get_current_clip_id()
	_animators[0].play(clip_id, 0.0)


func _rebuild_active_players() -> void:
	_rebuild_hero()
	# Slots 1..5 are the remaining 5 canonical characters in 6P 3v3 mode:
	# Home: 0 (Key), 1 (Jalen), 5 (Moose) | Away: 2 (Dante), 3 (Andre), 4 (Soren)
	var order: PackedInt32Array = PackedInt32Array([0, 1, 5, 2, 3, 4])
	for slot: int in range(1, 6):
		var preset: PlayerData = _canonical_presets[order[slot]]
		var team: TeamData = _home_team if slot < 3 else _away_team
		_rigs[slot].apply_player_data(preset, team)


func _layout_players_for_mode() -> void:
	if _view_mode == VIEW_MODE_1P:
		var hero: PlayerRig = _rigs[0]
		hero.visible = true
		hero.position = Vector3(0.0, 0.0, 0.8)
		_hero_current_yaw = _hero_target_yaw
		hero.rotation = Vector3(0.0, _hero_current_yaw, 0.0)
		if _builder_mode:
			_animators[0].set_ball_rig(_ball_rig)
			_animators[0].set_force_loop(true)
			_animators[0].play(&"builder_idle", 0.0)
		else:
			_animators[0].set_ball_rig(_ball_rig)
			_animators[0].set_force_loop(true)
			_animators[0].play(get_current_clip_id(), 0.0)
		for i: int in range(1, 6):
			_rigs[i].visible = false
	else:
		# 6-Player 3v3 Half-Court Formation facing rim/matchups cleanly in Broadcast FOV 55!
		# Home Offense (0=Key ball-handler at top of key, 1=Jalen left wing, 2=Moose right elbow/block)
		# Away Defense (3=Dante on-ball vs Key, 4=Andre rim protector in paint, 5=Soren left-wing defender)
		var positions: Array[Vector3] = [
			Vector3(0.0, 0.0, 1.55),   # 0: Key (ball handler, top of 3pt arc)
			Vector3(-4.15, 0.0, -0.35), # 1: Jalen "Static" Brooks (left wing)
			Vector3(3.45, 0.0, -2.25),  # 2: Malik "Moose" Osei (right mid-post)
			Vector3(0.0, 0.0, -0.35),  # 3: Dante "Glass" Novak (defending Key)
			Vector3(0.75, 0.0, -3.70), # 4: Andre "Anvil" Thorne (protecting paint)
			Vector3(-3.05, 0.0, -1.75), # 5: Soren Lindqvist (defending wing)
		]
		var yaws: PackedFloat32Array = PackedFloat32Array([
			0.0,    # 0: Key facing rim (-Z)
			-0.48,  # 1: Jalen facing basket/ball
			0.62,   # 2: Moose facing ball/basket
			PI,     # 3: Dante facing Key (+Z)
			PI - 0.18, # 4: Andre facing offense
			PI + 0.42, # 5: Soren facing Jalen
		])
		var hero_6p_clip: StringName = get_current_clip_id()
		if hero_6p_clip == &"idle":
			hero_6p_clip = &"dribble_r"
		var clips: Array[StringName] = [
			hero_6p_clip,
			&"idle",
			&"idle",
			&"def_slide_l",
			&"block",
			&"def_slide_r",
		]
		for i: int in range(6):
			var rig: PlayerRig = _rigs[i]
			rig.visible = true
			rig.position = positions[i]
			rig.rotation = Vector3(0.0, yaws[i], 0.0)
			_animators[i].set_ball_rig(_ball_rig if i == 0 else null)
			_animators[i].play(clips[i], 0.0)
			_animators[i].seek(float(i) * 0.18)
