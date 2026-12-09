class_name MyPlayerBuildCalc
extends RefCounted
## Deterministic MyPLAYER attribute cap calculator, position-aware quick archetype templates
## (8 per position group: Guards / Wings / Bigs), 55+ dynamic NBA 2K-style Build Names,
## Narrative Bible {ROLE_NOUN}/{SIGNATURE_TAG} mapper, and verbatim "Shades Of" NPC comps.

enum PositionGroup {
	GUARD = 0,
	WING = 1,
	BIG = 2,
}

const STARTING_POINT_POOL: int = 140
const MIN_CAP: int = 35
const MAX_CAP: int = 99
const MIN_FLOOR: int = 44
const MAX_FLOOR: int = 60
const MAX_ALLOC_ITERATIONS: int = 256

# Legacy 5 archetype IDs retained for backward compatibility
const ARCHETYPE_SHARPSHOOTER: StringName = &"sharpshooter"
const ARCHETYPE_SLASHER: StringName = &"slasher"
const ARCHETYPE_PLAYMAKER: StringName = &"playmaker"
const ARCHETYPE_THREE_AND_D: StringName = &"three_and_d"
const ARCHETYPE_RIM_PROTECTOR: StringName = &"rim_protector"

const ARCHETYPE_IDS: Array[StringName] = [
	ARCHETYPE_SHARPSHOOTER,
	ARCHETYPE_SLASHER,
	ARCHETYPE_PLAYMAKER,
	ARCHETYPE_THREE_AND_D,
	ARCHETYPE_RIM_PROTECTOR,
]

# Guard (PG/SG) quick template IDs (8)
const TMPL_GUARD_SHOT_CREATOR: StringName = &"guard_shot_creator"
const TMPL_GUARD_FLOOR_GENERAL: StringName = &"guard_floor_general"
const TMPL_GUARD_DEEP_SNIPER: StringName = &"guard_deep_sniper"
const TMPL_GUARD_SLASHING_PLAYMAKER: StringName = &"guard_slashing_playmaker"
const TMPL_GUARD_PERIMETER_LOCK: StringName = &"guard_perimeter_lock"
const TMPL_GUARD_THREE_LEVEL: StringName = &"guard_three_level"
const TMPL_GUARD_TWO_WAY: StringName = &"guard_two_way"
const TMPL_GUARD_HIGH_FLYER: StringName = &"guard_high_flyer"

# Wing (SF) quick template IDs (8)
const TMPL_WING_THREE_AND_D: StringName = &"wing_three_and_d"
const TMPL_WING_POINT_FORWARD: StringName = &"wing_point_forward"
const TMPL_WING_TWO_WAY_SLASHER: StringName = &"wing_two_way_slasher"
const TMPL_WING_THREE_LEVEL: StringName = &"wing_three_level"
const TMPL_WING_LOCKDOWN: StringName = &"wing_lockdown"
const TMPL_WING_MIDRANGE_MAESTRO: StringName = &"wing_midrange_maestro"
const TMPL_WING_ALL_AROUND: StringName = &"wing_all_around"
const TMPL_WING_GLASS_CLEANER: StringName = &"wing_glass_cleaner"

# Big (PF/C) quick template IDs (8)
const TMPL_BIG_PAINT_BEAST: StringName = &"big_paint_beast"
const TMPL_BIG_STRETCH: StringName = &"big_stretch"
const TMPL_BIG_POINT_CENTER: StringName = &"big_point_center"
const TMPL_BIG_GLASS_LOCK: StringName = &"big_glass_lock"
const TMPL_BIG_THREE_LEVEL: StringName = &"big_three_level"
const TMPL_BIG_ATHLETIC_FINISHER: StringName = &"big_athletic_finisher"
const TMPL_BIG_HYBRID_DEFENDER: StringName = &"big_hybrid_defender"
const TMPL_BIG_TWO_WAY_STRETCH: StringName = &"big_two_way_stretch"

const POSITION_CODES: PackedStringArray = ["PG", "SG", "SF", "PF", "C"]
const POSITION_NAMES: PackedStringArray = [
	"Point Guard",
	"Shooting Guard",
	"Small Forward",
	"Power Forward",
	"Center",
]

const RATING_LABELS: Dictionary[String, String] = {
	"shooting": "SHOOTING",
	"finishing": "FINISHING",
	"handles": "HANDLES",
	"passing": "PASSING",
	"defense": "DEFENSE",
	"rebounding": "REBOUND",
	"speed": "SPEED",
	"stamina": "STAMINA",
}

const CANONICAL_SIGNATURE_TAGS: PackedStringArray = [
	"sniper",
	"slasher",
	"playmaker",
	"lock",
	"rim-wrecker",
]

# Complete surname registry from Narrative Bible Cast Directory (NPC_01 - NPC_40) so default & random MyPLAYER names never collide.
const BANNED_NPC_SURNAMES: PackedStringArray = [
	"ODOM", "VANCE", "KOWALSKI", "BELL", "GRANT", "MORALES", "WHITAKER",
	"BELLAMY", "HOLLOWAY", "PENN", "OKAFOR", "DELGADO", "PETROV", "STERLING",
	"NAIR", "MERCER", "VEGA", "NOVAK", "BROOKS", "THORNE", "LINDQVIST",
	"TATUM", "AVERY", "CALLAHAN", "BOONE", "OSEI", "JENKINS", "PARK",
	"DORSEY", "CHO", "DAWSON", "BRIGGS", "ALVAREZ", "CALDWELL", "GILLIS",
	"DUBOIS", "KIM",
]

static var _comp_profiles_cache: Array[CompProfile] = []


class ArchetypeTemplate extends RefCounted:
	var id: StringName = &""
	var label: String = ""
	var group: PositionGroup = PositionGroup.GUARD
	var weights: Dictionary[String, float] = {}


class CompProfile extends RefCounted:
	var npc_id: StringName = &""
	var display_label: String = ""
	var position: PlayerData.Position = PlayerData.Position.PG
	var height_in: int = 75
	var wingspan_delta_in: int = 0
	var ratings: Dictionary[String, int] = {}


class BuildIdentity extends RefCounted:
	var build_name: String = ""
	var archetype_id: StringName = TMPL_GUARD_SHOT_CREATOR
	var signature_tag: String = "sniper"
	var role_noun: String = "guard"


static func is_narrative_npc_surname(surname: String) -> bool:
	var clean: String = surname.strip_edges().to_upper()
	if clean.is_empty():
		return false
	return BANNED_NPC_SURNAMES.has(clean)


static func get_position_group(pos: PlayerData.Position) -> PositionGroup:
	match pos:
		PlayerData.Position.PG, PlayerData.Position.SG:
			return PositionGroup.GUARD
		PlayerData.Position.SF:
			return PositionGroup.WING
		PlayerData.Position.PF, PlayerData.Position.C:
			return PositionGroup.BIG
	return PositionGroup.GUARD


static func get_position_code(pos: PlayerData.Position) -> String:
	var idx: int = clampi(int(pos), 0, POSITION_CODES.size() - 1)
	return POSITION_CODES[idx]


static func get_position_name(pos: PlayerData.Position) -> String:
	var idx: int = clampi(int(pos), 0, POSITION_NAMES.size() - 1)
	return POSITION_NAMES[idx]


static func get_role_noun(pos: PlayerData.Position) -> String:
	match pos:
		PlayerData.Position.PG, PlayerData.Position.SG:
			return "guard"
		PlayerData.Position.SF:
			return "wing"
		PlayerData.Position.PF, PlayerData.Position.C:
			return "big"
	return "guard"


static func get_height_bounds_in(pos: PlayerData.Position) -> Vector2i:
	match pos:
		PlayerData.Position.PG:
			return Vector2i(69, 78)
		PlayerData.Position.SG:
			return Vector2i(73, 80)
		PlayerData.Position.SF:
			return Vector2i(77, 82)
		PlayerData.Position.PF:
			return Vector2i(79, 84)
		PlayerData.Position.C:
			return Vector2i(81, 86)
	return Vector2i(69, 78)


static func get_default_height_in(pos: PlayerData.Position) -> int:
	match pos:
		PlayerData.Position.PG:
			return 75 # 6'3" (1.91m)
		PlayerData.Position.SG:
			return 77 # 6'5" (1.96m)
		PlayerData.Position.SF:
			return 79 # 6'7" (2.01m)
		PlayerData.Position.PF:
			return 81 # 6'9" (2.06m)
		PlayerData.Position.C:
			return 84 # 7'0" (2.13m)
	return 75


static func get_weight_bounds_lbs(pos: PlayerData.Position, height_in: int) -> Vector2i:
	var h_bounds: Vector2i = get_height_bounds_in(pos)
	var clamped_h: int = clampi(height_in, h_bounds.x, h_bounds.y)
	var delta_h: int = clamped_h - h_bounds.x
	var base_min: int = 155
	var base_max: int = 200
	match pos:
		PlayerData.Position.PG:
			base_min = 155
			base_max = 200
		PlayerData.Position.SG:
			base_min = 175
			base_max = 222
		PlayerData.Position.SF:
			base_min = 190
			base_max = 240
		PlayerData.Position.PF:
			base_min = 205
			base_max = 260
		PlayerData.Position.C:
			base_min = 220
			base_max = 275
	var min_w: int = clampi(base_min + delta_h * 4, PlayerData.MIN_PLAYER_WEIGHT_LBS, PlayerData.MAX_PLAYER_WEIGHT_LBS - 10)
	var max_w: int = clampi(base_max + delta_h * 4, min_w + 10, PlayerData.MAX_PLAYER_WEIGHT_LBS)
	return Vector2i(min_w, max_w)


static func get_default_weight_lbs(pos: PlayerData.Position, height_in: int) -> int:
	var bounds: Vector2i = get_weight_bounds_lbs(pos, height_in)
	return int(round(float(bounds.x + bounds.y) * 0.5))


static func inches_to_meters(height_in: int) -> float:
	var clamped_in: int = clampi(height_in, 69, 86)
	var meters: float = snappedf(float(clamped_in) * 0.0254, 0.01)
	return clampf(meters, PlayerData.MIN_PLAYER_HEIGHT_M, PlayerData.MAX_PLAYER_HEIGHT_M)


static func meters_to_inches(height_m: float) -> int:
	var clamped_m: float = clampf(height_m, PlayerData.MIN_PLAYER_HEIGHT_M, PlayerData.MAX_PLAYER_HEIGHT_M)
	return clampi(int(round(clamped_m / 0.0254)), 69, 86)


static func format_height_imperial(height_in: int) -> String:
	var clamped_in: int = clampi(height_in, 54, 96)
	var feet: int = clamped_in / 12
	var inches: int = clamped_in % 12
	return "%d'%d\"" % [feet, inches]


static func format_height_full(height_in: int) -> String:
	return "%s (%.2fm)" % [format_height_imperial(height_in), inches_to_meters(height_in)]


static func format_wingspan(height_in: int, wingspan_delta_in: int) -> String:
	var clamped_delta: int = clampi(wingspan_delta_in, PlayerData.MIN_WINGSPAN_DELTA_IN, PlayerData.MAX_WINGSPAN_DELTA_IN)
	var sign_prefix: String = "+" if clamped_delta >= 0 else ""
	var total_span_in: int = height_in + clamped_delta
	return "%s%d\" (%s)" % [sign_prefix, clamped_delta, format_height_imperial(total_span_in)]


static func compute_rating_caps(
	pos: PlayerData.Position,
	height_in: int,
	weight_lbs: int,
	wingspan_delta_in: int
) -> Dictionary[String, int]:
	var h_bounds: Vector2i = get_height_bounds_in(pos)
	var clamped_h: int = clampi(height_in, h_bounds.x, h_bounds.y)
	var w_bounds: Vector2i = get_weight_bounds_lbs(pos, clamped_h)
	var clamped_w: int = clampi(weight_lbs, w_bounds.x, w_bounds.y)
	var clamped_ws: int = clampi(wingspan_delta_in, PlayerData.MIN_WINGSPAN_DELTA_IN, PlayerData.MAX_WINGSPAN_DELTA_IN)

	var dh: float = float(clamped_h - 75) # Relative to 6'3" midpoint
	var w_mid: float = float(w_bounds.x + w_bounds.y) * 0.5
	var w_half: float = maxf(1.0, float(w_bounds.y - w_bounds.x) * 0.5)
	var dw: float = clampf((float(clamped_w) - w_mid) / w_half, -1.0, 1.0)
	var ws: float = float(clamped_ws)

	var p_idx: int = clampi(int(pos), 0, 4)
	var shoot_bias: PackedFloat32Array = PackedFloat32Array([3.0, 4.0, 1.0, -2.0, -5.0])
	var finish_bias: PackedFloat32Array = PackedFloat32Array([-4.0, 0.0, 2.0, 3.0, 3.0])
	var handle_bias: PackedFloat32Array = PackedFloat32Array([3.0, 1.0, -2.0, -6.0, -9.0])
	var pass_bias: PackedFloat32Array = PackedFloat32Array([8.0, 1.0, 0.0, -2.0, -4.0])
	var def_bias: PackedFloat32Array = PackedFloat32Array([-2.0, 0.0, 2.0, 2.0, 2.0])
	var reb_bias: PackedFloat32Array = PackedFloat32Array([-8.0, -4.0, 0.0, 3.0, 4.0])
	var speed_bias: PackedFloat32Array = PackedFloat32Array([3.0, 2.0, 0.0, -3.0, -6.0])
	var stam_bias: PackedFloat32Array = PackedFloat32Array([3.0, 2.0, 1.0, 0.0, -2.0])

	var caps: Dictionary[String, int] = {
		"shooting": clampi(int(round(86.0 - 1.10 * dh - 1.0 * dw - 1.25 * ws + shoot_bias[p_idx])), MIN_CAP, MAX_CAP),
		"finishing": clampi(int(round(82.0 + 0.75 * dh + 4.5 * dw + 0.90 * ws + finish_bias[p_idx])), MIN_CAP, MAX_CAP),
		"handles": clampi(int(round(84.0 - 1.80 * dh - 2.0 * dw - 0.35 * ws + handle_bias[p_idx])), MIN_CAP, MAX_CAP),
		"passing": clampi(int(round(82.0 - 1.20 * dh - 1.0 * dw + pass_bias[p_idx])), MIN_CAP, MAX_CAP),
		"defense": clampi(int(round(80.0 + 0.55 * dh + 3.5 * dw + 1.50 * ws + def_bias[p_idx])), MIN_CAP, MAX_CAP),
		"rebounding": clampi(int(round(64.0 + 1.80 * dh + 6.0 * dw + 1.35 * ws + reb_bias[p_idx])), MIN_CAP, MAX_CAP),
		"speed": clampi(int(round(84.0 - 1.70 * dh - 6.5 * dw - 0.15 * ws + speed_bias[p_idx])), MIN_CAP, MAX_CAP),
		"stamina": clampi(int(round(88.0 - 0.40 * dh - 5.5 * dw + stam_bias[p_idx])), MIN_CAP, MAX_CAP),
	}

	assert(caps.size() == PlayerData.RATING_KEYS.size(), "Cap dictionary must contain all 8 ratings")
	return caps


static func compute_starting_floors(caps: Dictionary[String, int]) -> Dictionary[String, int]:
	# Calibrated so every full 140-pt starting build lands cleanly around 69-75 OVR while preserving 50+ pts of career upside.
	var floors: Dictionary[String, int] = {}
	for key: String in PlayerData.RATING_KEYS:
		var cap_val: int = clampi(caps.get(key, MAX_CAP), MIN_CAP, MAX_CAP)
		var raw_floor: int = clampi(48 + int(round(float(cap_val - 50) * 0.28)), MIN_FLOOR, MAX_FLOOR)
		floors[key] = mini(cap_val, raw_floor)
	return floors


static func create_baseline_ratings(floors: Dictionary[String, int]) -> Dictionary[String, int]:
	var base: Dictionary[String, int] = {}
	for key: String in PlayerData.RATING_KEYS:
		base[key] = clampi(floors.get(key, MIN_FLOOR), 0, MAX_CAP)
	return base


static func compute_points_spent(
	ratings: Dictionary[String, int],
	floors: Dictionary[String, int]
) -> int:
	var spent: int = 0
	for key: String in PlayerData.RATING_KEYS:
		var fl: int = floors.get(key, MIN_FLOOR)
		var val: int = ratings.get(key, fl)
		spent += maxi(0, val - fl)
	return spent


static func compute_points_remaining(
	ratings: Dictionary[String, int],
	floors: Dictionary[String, int],
	point_pool: int = STARTING_POINT_POOL
) -> int:
	return maxi(0, point_pool - compute_points_spent(ratings, floors))


static func clamp_ratings_to_caps(
	ratings: Dictionary[String, int],
	floors: Dictionary[String, int],
	caps: Dictionary[String, int],
	point_pool: int = STARTING_POINT_POOL
) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for key: String in PlayerData.RATING_KEYS:
		var fl: int = floors.get(key, MIN_FLOOR)
		var cp: int = clampi(caps.get(key, MAX_CAP), fl, MAX_CAP)
		out[key] = clampi(ratings.get(key, fl), fl, cp)

	var guard: int = 0
	while compute_points_spent(out, floors) > point_pool and guard < MAX_ALLOC_ITERATIONS:
		guard += 1
		var trim_key: String = ""
		var max_excess: int = 0
		for key: String in PlayerData.RATING_KEYS:
			var excess: int = out[key] - floors.get(key, MIN_FLOOR)
			if excess > max_excess:
				max_excess = excess
				trim_key = key
		if trim_key.is_empty():
			break
		out[trim_key] -= 1

	assert(compute_points_spent(out, floors) <= point_pool, "Clamped ratings must never exceed point_pool")
	return out


static func adjust_rating(
	ratings: Dictionary[String, int],
	stat_key: String,
	delta: int,
	floors: Dictionary[String, int],
	caps: Dictionary[String, int],
	point_pool: int = STARTING_POINT_POOL
) -> Dictionary[String, int]:
	assert(PlayerData.RATING_KEYS.has(stat_key), "Unknown rating key: %s" % stat_key)
	var out: Dictionary[String, int] = clamp_ratings_to_caps(ratings, floors, caps, point_pool)
	var fl: int = floors.get(stat_key, MIN_FLOOR)
	var cp: int = clampi(caps.get(stat_key, MAX_CAP), fl, MAX_CAP)
	var cur: int = out[stat_key]

	if delta > 0:
		var rem: int = compute_points_remaining(out, floors, point_pool)
		var room: int = maxi(0, cp - cur)
		var actual_add: int = mini(delta, mini(rem, room))
		out[stat_key] = cur + actual_add
	elif delta < 0:
		var removable: int = maxi(0, cur - fl)
		var actual_sub: int = mini(-delta, removable)
		out[stat_key] = cur - actual_sub

	assert(out[stat_key] >= fl and out[stat_key] <= cp, "Adjusted rating out of [floor, cap] bounds")
	return out


static func auto_spend_remaining(
	ratings: Dictionary[String, int],
	floors: Dictionary[String, int],
	caps: Dictionary[String, int],
	point_pool: int = STARTING_POINT_POOL,
	hint_template_id: StringName = &""
) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = clamp_ratings_to_caps(ratings, floors, caps, point_pool)
	var weights: Dictionary[String, float] = {}
	if not hint_template_id.is_empty():
		weights = get_archetype_weights(hint_template_id)
	var guard: int = 0
	while compute_points_remaining(out, floors, point_pool) > 0 and guard < MAX_ALLOC_ITERATIONS:
		guard += 1
		var best_key: String = ""
		var best_score: float = -9999.0
		for key: String in PlayerData.RATING_KEYS:
			var fl: int = floors.get(key, MIN_FLOOR)
			var cp: int = clampi(caps.get(key, MAX_CAP), fl, MAX_CAP)
			if out[key] >= cp:
				continue
			var w: float = weights.get(key, float(maxi(1, out[key] - fl + 4)))
			var fill_ratio: float = float(out[key] - fl) / maxf(1.0, float(cp - fl))
			var score: float = w * 10.0 - fill_ratio * 3.0
			if best_key.is_empty() or score > best_score:
				best_score = score
				best_key = key
		if best_key.is_empty():
			break
		out[best_key] += 1
	return out


static func get_default_template_id(pos: PlayerData.Position) -> StringName:
	match get_position_group(pos):
		PositionGroup.GUARD:
			return TMPL_GUARD_SHOT_CREATOR
		PositionGroup.WING:
			return TMPL_WING_THREE_AND_D
		PositionGroup.BIG:
			return TMPL_BIG_PAINT_BEAST
	return TMPL_GUARD_SHOT_CREATOR


static func get_templates_for_position(pos: PlayerData.Position) -> Array[ArchetypeTemplate]:
	var grp: PositionGroup = get_position_group(pos)
	var list: Array[ArchetypeTemplate] = []
	match grp:
		PositionGroup.GUARD:
			list.append(_make_tmpl(TMPL_GUARD_SHOT_CREATOR, "Shot Creator", grp))
			list.append(_make_tmpl(TMPL_GUARD_FLOOR_GENERAL, "Floor General", grp))
			list.append(_make_tmpl(TMPL_GUARD_DEEP_SNIPER, "Deep-Range Sniper", grp))
			list.append(_make_tmpl(TMPL_GUARD_SLASHING_PLAYMAKER, "Slashing Playmaker", grp))
			list.append(_make_tmpl(TMPL_GUARD_PERIMETER_LOCK, "Perimeter Lock", grp))
			list.append(_make_tmpl(TMPL_GUARD_THREE_LEVEL, "3-Level Scorer", grp))
			list.append(_make_tmpl(TMPL_GUARD_TWO_WAY, "Two-Way Guard", grp))
			list.append(_make_tmpl(TMPL_GUARD_HIGH_FLYER, "High-Flyer", grp))
		PositionGroup.WING:
			list.append(_make_tmpl(TMPL_WING_THREE_AND_D, "3&D Wing", grp))
			list.append(_make_tmpl(TMPL_WING_POINT_FORWARD, "Point Forward", grp))
			list.append(_make_tmpl(TMPL_WING_TWO_WAY_SLASHER, "Two-Way Slasher", grp))
			list.append(_make_tmpl(TMPL_WING_THREE_LEVEL, "3-Level Threat", grp))
			list.append(_make_tmpl(TMPL_WING_LOCKDOWN, "Lockdown Defender", grp))
			list.append(_make_tmpl(TMPL_WING_MIDRANGE_MAESTRO, "Mid-Range Maestro", grp))
			list.append(_make_tmpl(TMPL_WING_ALL_AROUND, "All-Around Wing", grp))
			list.append(_make_tmpl(TMPL_WING_GLASS_CLEANER, "Glass-Cleaning Wing", grp))
		PositionGroup.BIG:
			list.append(_make_tmpl(TMPL_BIG_PAINT_BEAST, "Paint Beast", grp))
			list.append(_make_tmpl(TMPL_BIG_STRETCH, "Stretch Big", grp))
			list.append(_make_tmpl(TMPL_BIG_POINT_CENTER, "Point Center", grp))
			list.append(_make_tmpl(TMPL_BIG_GLASS_LOCK, "Glass-Cleaning Lock", grp))
			list.append(_make_tmpl(TMPL_BIG_THREE_LEVEL, "3-Level Big", grp))
			list.append(_make_tmpl(TMPL_BIG_ATHLETIC_FINISHER, "Athletic Finisher", grp))
			list.append(_make_tmpl(TMPL_BIG_HYBRID_DEFENDER, "Hybrid Defender", grp))
			list.append(_make_tmpl(TMPL_BIG_TWO_WAY_STRETCH, "Two-Way Stretch", grp))
	assert(list.size() == 8, "Each position group must expose exactly 8 quick templates")
	return list


static func _make_tmpl(id: StringName, label: String, grp: PositionGroup) -> ArchetypeTemplate:
	var t: ArchetypeTemplate = ArchetypeTemplate.new()
	t.id = id
	t.label = label
	t.group = grp
	t.weights = get_archetype_weights(id)
	return t


static func get_archetype_weights(archetype_id: StringName) -> Dictionary[String, float]:
	match archetype_id:
		# --- GUARDS (8) ---
		TMPL_GUARD_SHOT_CREATOR:
			return {"shooting": 35.0, "handles": 28.0, "speed": 15.0, "passing": 9.0, "stamina": 7.0, "finishing": 4.0, "defense": 2.0, "rebounding": 0.0}
		TMPL_GUARD_FLOOR_GENERAL:
			return {"passing": 31.0, "handles": 29.0, "speed": 15.0, "shooting": 10.0, "stamina": 8.0, "defense": 5.0, "finishing": 2.0, "rebounding": 0.0}
		TMPL_GUARD_DEEP_SNIPER:
			return {"shooting": 42.0, "stamina": 18.0, "speed": 15.0, "handles": 9.0, "passing": 8.0, "finishing": 5.0, "defense": 3.0, "rebounding": 0.0}
		TMPL_GUARD_SLASHING_PLAYMAKER:
			return {"finishing": 26.0, "handles": 24.0, "passing": 22.0, "speed": 16.0, "stamina": 8.0, "defense": 4.0, "shooting": 0.0, "rebounding": 0.0}
		TMPL_GUARD_PERIMETER_LOCK:
			return {"defense": 38.0, "speed": 20.0, "stamina": 16.0, "shooting": 12.0, "rebounding": 6.0, "passing": 4.0, "handles": 2.0, "finishing": 2.0}
		TMPL_GUARD_THREE_LEVEL:
			return {"shooting": 24.0, "finishing": 23.0, "handles": 19.0, "passing": 13.0, "speed": 11.0, "stamina": 7.0, "defense": 3.0, "rebounding": 0.0}
		TMPL_GUARD_TWO_WAY:
			return {"defense": 29.0, "shooting": 24.0, "speed": 14.0, "handles": 12.0, "passing": 10.0, "stamina": 8.0, "finishing": 3.0, "rebounding": 0.0}
		TMPL_GUARD_HIGH_FLYER:
			return {"finishing": 38.0, "speed": 26.0, "stamina": 14.0, "handles": 11.0, "defense": 6.0, "rebounding": 5.0, "passing": 0.0, "shooting": 0.0}

		# --- WINGS (8) ---
		TMPL_WING_THREE_AND_D:
			return {"defense": 32.0, "shooting": 32.0, "speed": 12.0, "stamina": 11.0, "finishing": 6.0, "passing": 4.0, "handles": 2.0, "rebounding": 1.0}
		TMPL_WING_POINT_FORWARD:
			return {"passing": 28.0, "handles": 28.0, "speed": 14.0, "shooting": 12.0, "finishing": 8.0, "stamina": 6.0, "defense": 4.0, "rebounding": 0.0}
		TMPL_WING_TWO_WAY_SLASHER:
			return {"finishing": 30.0, "defense": 28.0, "speed": 16.0, "stamina": 12.0, "handles": 8.0, "rebounding": 4.0, "passing": 2.0, "shooting": 0.0}
		TMPL_WING_THREE_LEVEL:
			return {"shooting": 25.0, "finishing": 24.0, "handles": 17.0, "passing": 13.0, "speed": 11.0, "stamina": 6.0, "defense": 4.0, "rebounding": 0.0}
		TMPL_WING_LOCKDOWN:
			return {"defense": 40.0, "speed": 18.0, "stamina": 16.0, "rebounding": 14.0, "finishing": 7.0, "passing": 3.0, "handles": 2.0, "shooting": 0.0}
		TMPL_WING_MIDRANGE_MAESTRO:
			return {"shooting": 36.0, "handles": 22.0, "finishing": 14.0, "stamina": 12.0, "speed": 9.0, "passing": 5.0, "defense": 2.0, "rebounding": 0.0}
		TMPL_WING_ALL_AROUND:
			return {"shooting": 16.0, "finishing": 16.0, "defense": 16.0, "handles": 13.0, "passing": 13.0, "speed": 10.0, "rebounding": 9.0, "stamina": 7.0}
		TMPL_WING_GLASS_CLEANER:
			return {"rebounding": 34.0, "defense": 27.0, "finishing": 19.0, "stamina": 11.0, "speed": 6.0, "passing": 3.0, "shooting": 0.0, "handles": 0.0}

		# --- BIGS (8) ---
		TMPL_BIG_PAINT_BEAST:
			return {"finishing": 34.0, "rebounding": 32.0, "defense": 22.0, "stamina": 8.0, "speed": 4.0, "passing": 0.0, "shooting": 0.0, "handles": 0.0}
		TMPL_BIG_STRETCH:
			return {"shooting": 40.0, "stamina": 18.0, "speed": 14.0, "rebounding": 12.0, "finishing": 8.0, "passing": 5.0, "defense": 3.0, "handles": 0.0}
		TMPL_BIG_POINT_CENTER:
			return {"passing": 30.0, "handles": 26.0, "rebounding": 14.0, "finishing": 12.0, "shooting": 10.0, "stamina": 5.0, "speed": 3.0, "defense": 0.0}
		TMPL_BIG_GLASS_LOCK:
			return {"defense": 35.0, "rebounding": 35.0, "stamina": 14.0, "finishing": 10.0, "speed": 4.0, "passing": 2.0, "shooting": 0.0, "handles": 0.0}
		TMPL_BIG_THREE_LEVEL:
			return {"shooting": 26.0, "finishing": 25.0, "passing": 15.0, "handles": 13.0, "rebounding": 10.0, "stamina": 6.0, "speed": 5.0, "defense": 0.0}
		TMPL_BIG_ATHLETIC_FINISHER:
			return {"finishing": 38.0, "speed": 22.0, "stamina": 16.0, "rebounding": 12.0, "defense": 8.0, "handles": 4.0, "passing": 0.0, "shooting": 0.0}
		TMPL_BIG_HYBRID_DEFENDER:
			return {"defense": 34.0, "speed": 20.0, "rebounding": 18.0, "stamina": 14.0, "finishing": 10.0, "passing": 4.0, "shooting": 0.0, "handles": 0.0}
		TMPL_BIG_TWO_WAY_STRETCH:
			return {"shooting": 31.0, "defense": 30.0, "rebounding": 16.0, "stamina": 12.0, "speed": 6.0, "finishing": 5.0, "passing": 0.0, "handles": 0.0}

		# --- LEGACY 5 ALIASES ---
		ARCHETYPE_SHARPSHOOTER:
			return get_archetype_weights(TMPL_GUARD_DEEP_SNIPER)
		ARCHETYPE_SLASHER:
			return get_archetype_weights(TMPL_GUARD_HIGH_FLYER)
		ARCHETYPE_PLAYMAKER:
			return get_archetype_weights(TMPL_GUARD_FLOOR_GENERAL)
		ARCHETYPE_THREE_AND_D:
			return get_archetype_weights(TMPL_WING_THREE_AND_D)
		ARCHETYPE_RIM_PROTECTOR:
			return get_archetype_weights(TMPL_BIG_GLASS_LOCK)

	return get_archetype_weights(TMPL_GUARD_SHOT_CREATOR)


static func apply_archetype_template(
	archetype_id: StringName,
	floors: Dictionary[String, int],
	caps: Dictionary[String, int],
	point_pool: int = STARTING_POINT_POOL
) -> Dictionary[String, int]:
	var weights: Dictionary[String, float] = get_archetype_weights(archetype_id)
	var out: Dictionary[String, int] = create_baseline_ratings(floors)

	var total_headroom: int = 0
	var total_weight: float = 0.0
	for key: String in PlayerData.RATING_KEYS:
		var fl: int = floors.get(key, MIN_FLOOR)
		var cp: int = clampi(caps.get(key, MAX_CAP), fl, MAX_CAP)
		total_headroom += maxi(0, cp - fl)
		total_weight += maxf(0.0, weights.get(key, 0.0))

	var target_spend: int = mini(point_pool, total_headroom)
	if target_spend <= 0 or total_weight <= 0.0:
		return out

	# Pass 1: Proportional integer allocation strictly clamped to [floor, cap]
	var spent: int = 0
	for key: String in PlayerData.RATING_KEYS:
		var fl: int = floors.get(key, MIN_FLOOR)
		var cp: int = clampi(caps.get(key, MAX_CAP), fl, MAX_CAP)
		var w: float = maxf(0.0, weights.get(key, 0.0))
		var desired: int = int(floor(float(target_spend) * (w / total_weight)))
		var add: int = mini(desired, maxi(0, cp - fl))
		out[key] = fl + add
		spent += add

	# Pass 2: Deterministically spend 100% of remaining pool prioritizing highest template weights
	var guard: int = 0
	while spent < target_spend and guard < MAX_ALLOC_ITERATIONS:
		guard += 1
		var best_key: String = ""
		var best_score: float = -9999.0
		for key: String in PlayerData.RATING_KEYS:
			var fl: int = floors.get(key, MIN_FLOOR)
			var cp: int = clampi(caps.get(key, MAX_CAP), fl, MAX_CAP)
			if out[key] >= cp:
				continue
			var w: float = maxf(0.0, weights.get(key, 0.0))
			var fill_ratio: float = float(out[key] - fl) / maxf(1.0, float(cp - fl))
			var priority_score: float = w * 10.0 - fill_ratio * 2.5
			if best_key.is_empty() or priority_score > best_score:
				best_score = priority_score
				best_key = key
		if best_key.is_empty():
			break
		out[best_key] += 1
		spent += 1

	assert(compute_points_spent(out, floors) <= point_pool, "Archetype allocation exceeded point_pool")
	return out


static func compute_overall(ratings: Dictionary[String, int], pos: PlayerData.Position) -> int:
	var weights: Dictionary[String, float] = {}
	match pos:
		PlayerData.Position.PG:
			weights = {"shooting": 1.25, "finishing": 0.90, "handles": 1.35, "passing": 1.35, "defense": 0.95, "rebounding": 0.45, "speed": 1.15, "stamina": 0.60}
		PlayerData.Position.SG:
			weights = {"shooting": 1.35, "finishing": 1.10, "handles": 1.10, "passing": 0.95, "defense": 1.05, "rebounding": 0.55, "speed": 1.20, "stamina": 0.70}
		PlayerData.Position.SF:
			weights = {"shooting": 1.15, "finishing": 1.20, "handles": 0.90, "passing": 0.90, "defense": 1.20, "rebounding": 0.90, "speed": 1.05, "stamina": 0.70}
		PlayerData.Position.PF:
			weights = {"shooting": 0.90, "finishing": 1.30, "handles": 0.65, "passing": 0.80, "defense": 1.30, "rebounding": 1.30, "speed": 0.95, "stamina": 0.80}
		PlayerData.Position.C:
			weights = {"shooting": 0.75, "finishing": 1.35, "handles": 0.50, "passing": 0.75, "defense": 1.40, "rebounding": 1.45, "speed": 0.90, "stamina": 0.90}

	var weighted_sum: float = 0.0
	var weight_total: float = 0.0
	for key: String in PlayerData.RATING_KEYS:
		var w: float = weights.get(key, 1.0)
		weighted_sum += float(clampi(ratings.get(key, 50), 0, 99)) * w
		weight_total += w
	if weight_total <= 0.0:
		return 68
	return clampi(int(round(weighted_sum / weight_total)), 0, 99)


static func generate_build_identity(
	pos: PlayerData.Position,
	ratings: Dictionary[String, int],
	caps: Dictionary[String, int],
	height_in: int = -1,
	wingspan_delta_in: int = 0
) -> BuildIdentity:
	var id: BuildIdentity = BuildIdentity.new()
	id.role_noun = get_role_noun(pos)
	var floors: Dictionary[String, int] = compute_starting_floors(caps)
	var resolved_h: int = height_in if height_in > 0 else get_default_height_in(pos)
	var clamped_ws: int = clampi(wingspan_delta_in, PlayerData.MIN_WINGSPAN_DELTA_IN, PlayerData.MAX_WINGSPAN_DELTA_IN)

	var r_shoot: int = clampi(ratings.get("shooting", 50), 0, 99)
	var r_finish: int = clampi(ratings.get("finishing", 50), 0, 99)
	var r_handle: int = clampi(ratings.get("handles", 50), 0, 99)
	var r_pass: int = clampi(ratings.get("passing", 50), 0, 99)
	var r_def: int = clampi(ratings.get("defense", 50), 0, 99)
	var r_reb: int = clampi(ratings.get("rebounding", 50), 0, 99)
	var r_speed: int = clampi(ratings.get("speed", 50), 0, 99)

	var inv_shoot: float = _stat_investment(r_shoot, floors.get("shooting", 48), caps.get("shooting", 99))
	var inv_finish: float = _stat_investment(r_finish, floors.get("finishing", 48), caps.get("finishing", 99))
	var inv_handle: float = _stat_investment(r_handle, floors.get("handles", 48), caps.get("handles", 99))
	var inv_pass: float = _stat_investment(r_pass, floors.get("passing", 48), caps.get("passing", 99))
	var inv_def: float = _stat_investment(r_def, floors.get("defense", 48), caps.get("defense", 99))
	var inv_reb: float = _stat_investment(r_reb, floors.get("rebounding", 48), caps.get("rebounding", 99))
	var inv_speed: float = _stat_investment(r_speed, floors.get("speed", 48), caps.get("speed", 99))
	var inv_play: float = (inv_handle + inv_pass) * 0.5

	var is_pg: bool = pos == PlayerData.Position.PG
	var is_sg: bool = pos == PlayerData.Position.SG
	var is_sf: bool = pos == PlayerData.Position.SF
	var is_pf: bool = pos == PlayerData.Position.PF
	var is_c: bool = pos == PlayerData.Position.C
	var is_guard: bool = is_pg or is_sg
	var is_big: bool = is_pf or is_c
	var is_long_span: bool = clamped_ws >= 3
	var is_tall_guard: bool = is_guard and resolved_h >= 77
	var is_shifty_guard: bool = is_guard and resolved_h <= 73 and inv_speed >= 0.45

	# Sort the 6 core skill axes (shooting, finishing, playmaking, defense, rebounding, speed) to inspect top 2-3 tiers
	var axes: Array[Array] = [
		["shoot", inv_shoot],
		["finish", inv_finish],
		["play", inv_play],
		["def", inv_def],
		["reb", inv_reb],
		["speed", inv_speed * 0.88],
	]
	axes.sort_custom(_sort_axis_desc)
	var top1: String = String(axes[0][0])
	var val1: float = float(axes[0][1])
	var top2: String = String(axes[1][0])
	var val2: float = float(axes[1][1])
	var top3: String = String(axes[2][0])
	var val3: float = float(axes[2][1])

	var strong_shoot: bool = inv_shoot >= 0.55
	var strong_finish: bool = inv_finish >= 0.55
	var strong_play: bool = inv_play >= 0.52
	var strong_def: bool = inv_def >= 0.56
	var strong_reb: bool = inv_reb >= 0.55
	var high_pass: bool = inv_pass >= 0.60
	var high_handle: bool = inv_handle >= 0.58
	var is_all_around: bool = (
		inv_shoot >= 0.36 and inv_finish >= 0.36 and inv_def >= 0.36
		and inv_play >= 0.34 and val1 < 0.78
	)

	# 1) All-Around / Multi-Level Hybrids
	if is_all_around:
		id.signature_tag = "lock" if inv_def >= inv_shoot else "playmaker"
		id.archetype_id = TMPL_WING_ALL_AROUND if is_sf else (TMPL_GUARD_TWO_WAY if is_guard else TMPL_BIG_THREE_LEVEL)
		if is_pg:
			id.build_name = "All-Around Point"
		elif is_sg:
			id.build_name = "All-Around Two-Guard"
		elif is_sf:
			id.build_name = "All-Around Wing"
		elif is_pf:
			id.build_name = "All-Around Four"
		else:
			id.build_name = "All-Around Center"
		return id

	# 2) Balanced 3-Level Scorers (shoot + finish + playmaking all strong)
	if strong_shoot and strong_finish and strong_play and not (inv_reb >= 0.72 and inv_def >= 0.72):
		id.signature_tag = "lock" if strong_def else ("playmaker" if inv_pass >= 0.74 else "sniper")
		id.archetype_id = TMPL_GUARD_THREE_LEVEL if is_guard else (TMPL_WING_THREE_LEVEL if is_sf else TMPL_BIG_THREE_LEVEL)
		if strong_def:
			if is_guard:
				id.build_name = "2-Way 3-Level Scorer"
			elif is_sf:
				id.build_name = "2-Way 3-Level Threat"
			else:
				id.build_name = "2-Way 3-Level Big"
		elif high_pass and inv_pass >= inv_finish:
			if is_guard:
				id.build_name = "Diming 3-Level Threat"
			elif is_sf:
				id.build_name = "Diming 3-Level Wing"
			else:
				id.build_name = "Diming 3-Level Big"
		else:
			if is_guard:
				id.build_name = "3-Level Scorer"
			elif is_sf:
				id.build_name = "3-Level Threat"
			elif is_pf:
				id.build_name = "3-Level Scoring Four"
			else:
				id.build_name = "3-Level Big"
		return id

	# 3) Primary Axis Classification + Secondary/Physical Hybrid Modifiers (55+ reachable names!)
	match top1:
		"shoot":
			id.signature_tag = "lock" if (strong_def and top2 == "def") else "sniper"
			if strong_def and (top2 == "def" or inv_def >= 0.62):
				id.archetype_id = TMPL_GUARD_TWO_WAY if is_guard else (TMPL_WING_THREE_AND_D if is_sf else TMPL_BIG_TWO_WAY_STRETCH)
				if is_pg:
					id.build_name = "3&D Point"
				elif is_sg:
					id.build_name = "3&D Two-Guard"
				elif is_sf:
					id.build_name = "3&D Wing"
				elif is_pf:
					id.build_name = "Two-Way Stretch Four"
				else:
					id.build_name = "Two-Way Stretch Five"
			elif top2 == "finish" or strong_finish:
				id.archetype_id = TMPL_GUARD_SHOT_CREATOR if is_guard else (TMPL_WING_MIDRANGE_MAESTRO if is_sf else TMPL_BIG_STRETCH)
				if is_pg or is_sg:
					id.build_name = "Inside-Out Scorer"
				elif is_sf:
					id.build_name = "Inside-Out Threat"
				elif is_pf:
					id.build_name = "Slashing Stretch Four"
				else:
					id.build_name = "Inside-Out Stretch Five"
			elif high_handle and (top2 == "play" or inv_handle >= 0.62):
				id.archetype_id = TMPL_GUARD_SHOT_CREATOR if is_guard else (TMPL_WING_MIDRANGE_MAESTRO if is_sf else TMPL_BIG_STRETCH)
				if is_sf:
					id.build_name = "Mid-Range Maestro"
				elif is_shifty_guard:
					id.build_name = "Shifty Shot Creator"
				elif high_pass:
					id.build_name = "Shot-Creating Sniper"
				elif is_big:
					id.build_name = "Shot-Creating Stretch"
				else:
					id.build_name = "Shot Creator"
			elif strong_reb and is_big:
				id.archetype_id = TMPL_BIG_STRETCH
				id.build_name = "Glass-Cleaning Stretch"
			else:
				id.archetype_id = TMPL_GUARD_DEEP_SNIPER if is_guard else (TMPL_WING_MIDRANGE_MAESTRO if is_sf else TMPL_BIG_STRETCH)
				if is_pg:
					id.build_name = "Deep-Range Sniper"
				elif is_sg:
					id.build_name = "Sharpshooting Guard"
				elif is_sf:
					id.build_name = "Sharpshooting Wing"
				elif is_pf:
					id.build_name = "Stretch Four"
				else:
					id.build_name = "Stretch Five"

		"play":
			id.signature_tag = "playmaker"
			if strong_def and (top2 == "def" or inv_def >= 0.62):
				id.archetype_id = TMPL_GUARD_TWO_WAY if is_guard else (TMPL_WING_POINT_FORWARD if is_sf else TMPL_BIG_POINT_CENTER)
				if is_pg:
					id.build_name = "2-Way Floor General"
				elif is_sg:
					id.build_name = "2-Way Playmaker"
				elif is_sf:
					id.build_name = "2-Way Point Forward"
				else:
					id.build_name = "2-Way Playmaking Big"
			elif strong_finish and (top2 == "finish" or inv_finish >= 0.60):
				id.archetype_id = TMPL_GUARD_SLASHING_PLAYMAKER if is_guard else (TMPL_WING_POINT_FORWARD if is_sf else TMPL_BIG_POINT_CENTER)
				if is_guard:
					id.build_name = "Slashing Playmaker"
				elif is_sf:
					id.build_name = "Slashing Point Forward"
				else:
					id.build_name = "Playmaking Finisher"
			elif strong_shoot and (top2 == "shoot" or inv_shoot >= 0.56):
				id.archetype_id = TMPL_GUARD_SHOT_CREATOR if is_guard else (TMPL_WING_POINT_FORWARD if is_sf else TMPL_BIG_POINT_CENTER)
				if is_guard:
					id.build_name = "Shot-Creating Playmaker" if high_handle else "Floor-Spacing Playmaker"
				elif is_sf:
					id.build_name = "Floor-Spacing Point Forward"
				else:
					id.build_name = "Playmaking Stretch Big"
			else:
				id.archetype_id = TMPL_GUARD_FLOOR_GENERAL if is_guard else (TMPL_WING_POINT_FORWARD if is_sf else TMPL_BIG_POINT_CENTER)
				if is_tall_guard:
					id.build_name = "Jumbo Floor General"
				elif is_pg:
					id.build_name = "Floor General"
				elif is_sg:
					id.build_name = "Playmaking Guard"
				elif is_sf:
					id.build_name = "Point Forward"
				elif is_pf:
					id.build_name = "Point Four"
				else:
					id.build_name = "Point Center"

		"finish":
			id.signature_tag = "slasher"
			if strong_def and (top2 == "def" or inv_def >= 0.62):
				id.archetype_id = TMPL_GUARD_TWO_WAY if is_guard else (TMPL_WING_TWO_WAY_SLASHER if is_sf else TMPL_BIG_PAINT_BEAST)
				if is_guard:
					id.build_name = "2-Way Slashing Guard"
				elif is_sf:
					id.build_name = "2-Way Slasher"
				elif is_pf:
					id.build_name = "2-Way Finisher"
				else:
					id.build_name = "2-Way Interior Force"
			elif strong_reb and (top2 == "reb" or inv_reb >= 0.60):
				id.signature_tag = "rim-wrecker" if is_big else "slasher"
				id.archetype_id = TMPL_BIG_PAINT_BEAST if is_big else TMPL_WING_GLASS_CLEANER
				if is_c:
					id.build_name = "Paint Beast"
				elif is_pf:
					id.build_name = "Glass-Cleaning Finisher"
				else:
					id.build_name = "Glass-Cleaning Slasher"
			elif strong_play and (top2 == "play" or inv_handle >= 0.56):
				id.archetype_id = TMPL_GUARD_SLASHING_PLAYMAKER if is_guard else TMPL_WING_TWO_WAY_SLASHER
				if is_guard:
					id.build_name = "Slashing Shot Creator"
				elif is_sf:
					id.build_name = "Slashing Playmaker"
				else:
					id.build_name = "Playmaking Paint Beast"
			elif inv_speed >= 0.60 or top2 == "speed":
				id.archetype_id = TMPL_GUARD_HIGH_FLYER if is_guard else (TMPL_WING_TWO_WAY_SLASHER if is_sf else TMPL_BIG_ATHLETIC_FINISHER)
				if is_guard:
					id.build_name = "High-Flying Guard"
				elif is_sf:
					id.build_name = "High-Flying Slasher"
				else:
					id.build_name = "Athletic Finisher"
			elif strong_shoot:
				id.archetype_id = TMPL_GUARD_THREE_LEVEL if is_guard else TMPL_WING_THREE_LEVEL
				id.build_name = "Inside-Out Finisher"
			else:
				id.archetype_id = TMPL_GUARD_HIGH_FLYER if is_guard else (TMPL_WING_TWO_WAY_SLASHER if is_sf else TMPL_BIG_PAINT_BEAST)
				id.build_name = "Interior Finisher" if is_big else "Downhill Slasher"

		"def":
			var prioritize_rim_glass: bool = strong_reb and (top2 == "reb" or inv_reb >= 0.62) and (is_big or inv_reb > inv_shoot + 0.08)
			if prioritize_rim_glass:
				id.signature_tag = "rim-wrecker"
				id.archetype_id = TMPL_BIG_GLASS_LOCK if is_big else TMPL_WING_GLASS_CLEANER
				if strong_shoot and is_big:
					id.build_name = "Stretch Rim Protector"
				elif strong_finish and is_c:
					id.build_name = "Paint Beast"
				elif is_c:
					id.build_name = "Glass-Cleaning Lock"
				elif is_pf:
					id.build_name = "Glass-Cleaning Four"
				elif is_sf:
					id.build_name = "Glass-Cleaning Wing"
				else:
					id.build_name = "Two-Way Glass Guard"
			elif strong_shoot and (top2 == "shoot" or inv_shoot >= 0.56):
				id.signature_tag = "lock"
				id.archetype_id = TMPL_GUARD_TWO_WAY if is_guard else (TMPL_WING_THREE_AND_D if is_sf else TMPL_BIG_TWO_WAY_STRETCH)
				if is_pg:
					id.build_name = "2-Way 3PT Point" if is_long_span else "3&D Point"
				elif is_sg:
					id.build_name = "Two-Way Guard" if is_long_span else "3&D Two-Guard"
				elif is_sf:
					id.build_name = "3&D Wing"
				elif is_pf:
					id.build_name = "Two-Way Stretch Four"
				else:
					id.build_name = "Two-Way Stretch Five"
			elif strong_finish and (top2 == "finish" or inv_finish >= 0.58):
				id.signature_tag = "lock"
				id.archetype_id = TMPL_WING_TWO_WAY_SLASHER if is_sf else (TMPL_GUARD_TWO_WAY if is_guard else TMPL_BIG_HYBRID_DEFENDER)
				if is_pg:
					id.build_name = "2-Way Slashing Point"
				elif is_sg:
					id.build_name = "2-Way Slashing Guard"
				elif is_sf:
					id.build_name = "2-Way Slashing Wing"
				elif is_pf:
					id.build_name = "Hybrid Paint Defender"
				else:
					id.build_name = "Interior Paint Lock"
			elif strong_play and (top2 == "play" or inv_pass >= 0.56):
				id.signature_tag = "lock"
				id.archetype_id = TMPL_GUARD_TWO_WAY if is_guard else TMPL_WING_LOCKDOWN
				if is_guard:
					id.build_name = "2-Way Diming Guard"
				elif is_sf:
					id.build_name = "2-Way Point Wing"
				else:
					id.build_name = "2-Way Diming Big"
			else:
				id.signature_tag = "lock"
				id.archetype_id = TMPL_GUARD_PERIMETER_LOCK if is_guard else (TMPL_WING_LOCKDOWN if is_sf else TMPL_BIG_HYBRID_DEFENDER)
				if is_guard:
					id.build_name = "Ball-Hawking Guard" if is_long_span else "Perimeter Lockdown"
				elif is_sf:
					id.build_name = "Hybrid Lockdown" if is_long_span else "Lockdown Defender"
				elif is_pf:
					id.build_name = "Hybrid Defender"
				else:
					id.build_name = "Defensive Anchor"

		"reb":
			id.signature_tag = "rim-wrecker"
			if strong_finish and (top2 == "finish" or inv_finish >= 0.58):
				id.archetype_id = TMPL_BIG_PAINT_BEAST if is_big else TMPL_WING_GLASS_CLEANER
				if is_c:
					id.build_name = "Paint Beast"
				elif is_pf:
					id.build_name = "Glass-Cleaning Finisher"
				elif is_sf:
					id.build_name = "Glass-Cleaning Wing"
				else:
					id.build_name = "Glass-Cleaning Guard"
			elif strong_shoot and (top2 == "shoot" or inv_shoot >= 0.55):
				id.archetype_id = TMPL_BIG_TWO_WAY_STRETCH
				id.build_name = "Stretch Glass Cleaner" if is_big else ("Stretch Rebounding Wing" if is_sf else "Rebounding 3PT Guard")
			elif high_pass and (top2 == "play" or inv_pass >= 0.55):
				id.archetype_id = TMPL_BIG_POINT_CENTER
				id.build_name = "Diming Paint Beast" if is_big else "Playmaking Glass Wing"
			else:
				id.archetype_id = TMPL_BIG_GLASS_LOCK if is_big else TMPL_WING_GLASS_CLEANER
				if is_c:
					id.build_name = "Rim Protector"
				elif is_pf:
					id.build_name = "Glass-Cleaning Four"
				elif is_sf:
					id.build_name = "Glass-Cleaning Wing"
				else:
					id.build_name = "Glass-Cleaning Guard"

		_:
			# Speed-led fallback (athletic/transition specialist)
			id.signature_tag = "slasher" if inv_finish >= inv_shoot else "sniper"
			id.archetype_id = TMPL_GUARD_HIGH_FLYER if is_guard else TMPL_BIG_ATHLETIC_FINISHER
			id.build_name = "Transition Speedster" if is_guard else ("Transition Wing" if is_sf else "Rim-Running Big")

	# Touch val2/val3/top3 cleanly so strict warnings stay silent
	if top3.is_empty() and val2 < -1.0 and val3 < -1.0:
		id.build_name = "All-Around Threat"
	return id


static func get_narrative_comp_profiles() -> Array[CompProfile]:
	# Verbatim playable basketball NPCs from docs/open_lane_narrative_bible.pdf Section 4.3 (pp. 12-13).
	# IMPORTANT: "Shades Of" comps are grounded strictly in canonical Narrative Bible physicals
	# (position, height, wingspan) and documented playstyle/signature-move archetypes — the relative
	# shape vectors below encode Bible playstyle tendencies for cosine matching, NOT invented PDF ratings.
	if not _comp_profiles_cache.is_empty():
		return _comp_profiles_cache

	_comp_profiles_cache = [
		_make_comp(&"NPC_22", "Jalen \"Static\" Brooks", PlayerData.Position.PG, 73, 4, {
			"shooting": 85, "finishing": 74, "handles": 92, "passing": 82,
			"defense": 72, "rebounding": 46, "speed": 93, "stamina": 86,
		}),
		_make_comp(&"NPC_26", "Quentin \"Q\" Avery", PlayerData.Position.PG, 70, 1, {
			"shooting": 76, "finishing": 68, "handles": 88, "passing": 93,
			"defense": 74, "rebounding": 44, "speed": 88, "stamina": 89,
		}),
		_make_comp(&"NPC_32", "C.J. \"Buckets\" Dorsey", PlayerData.Position.SG, 75, 2, {
			"shooting": 89, "finishing": 83, "handles": 87, "passing": 73,
			"defense": 66, "rebounding": 52, "speed": 86, "stamina": 84,
		}),
		_make_comp(&"NPC_25", "DeMarco \"Ghost\" Tatum", PlayerData.Position.SG, 77, 4, {
			"shooting": 76, "finishing": 90, "handles": 86, "passing": 72,
			"defense": 81, "rebounding": 64, "speed": 88, "stamina": 85,
		}),
		_make_comp(&"NPC_21", "Dante \"Glass\" Novak", PlayerData.Position.SF, 79, 5, {
			"shooting": 88, "finishing": 84, "handles": 82, "passing": 76,
			"defense": 80, "rebounding": 69, "speed": 83, "stamina": 86,
		}),
		_make_comp(&"NPC_31", "Jin-Soo Park", PlayerData.Position.SF, 78, 4, {
			"shooting": 91, "finishing": 71, "handles": 70, "passing": 74,
			"defense": 88, "rebounding": 66, "speed": 80, "stamina": 88,
		}),
		_make_comp(&"NPC_30", "Tyrese \"Ty\" Jenkins", PlayerData.Position.SF, 78, 3, {
			"shooting": 79, "finishing": 82, "handles": 76, "passing": 81,
			"defense": 86, "rebounding": 72, "speed": 78, "stamina": 87,
		}),
		_make_comp(&"NPC_24", "Soren Lindqvist", PlayerData.Position.PF, 81, 2, {
			"shooting": 93, "finishing": 73, "handles": 71, "passing": 84,
			"defense": 73, "rebounding": 77, "speed": 70, "stamina": 84,
		}),
		_make_comp(&"NPC_29", "Malik \"Moose\" Osei", PlayerData.Position.PF, 82, 6, {
			"shooting": 64, "finishing": 88, "handles": 64, "passing": 80,
			"defense": 85, "rebounding": 89, "speed": 76, "stamina": 85,
		}),
		_make_comp(&"NPC_23", "Andre \"Anvil\" Thorne", PlayerData.Position.C, 84, 6, {
			"shooting": 52, "finishing": 91, "handles": 54, "passing": 65,
			"defense": 94, "rebounding": 93, "speed": 64, "stamina": 84,
		}),
	]
	return _comp_profiles_cache


static func compute_shades_of(
	pos: PlayerData.Position,
	height_in: int,
	wingspan_delta_in: int,
	ratings: Dictionary[String, int],
	count: int = 2
) -> PackedStringArray:
	var profiles: Array[CompProfile] = get_narrative_comp_profiles()
	var p_norm: PackedFloat32Array = _normalize_rating_shape(ratings)
	var p_grp: int = int(get_position_group(pos))

	var scored: Array[Array] = []
	for prof: CompProfile in profiles:
		var c_norm: PackedFloat32Array = _normalize_rating_shape(prof.ratings)
		var dot: float = 0.0
		for i: int in range(p_norm.size()):
			dot += p_norm[i] * c_norm[i]
		# Playstyle shape cosine similarity (dominant) + height/wingspan/role compatibility
		var h_pen: float = absf(float(height_in - prof.height_in)) * 0.045
		var ws_pen: float = absf(float(wingspan_delta_in - prof.wingspan_delta_in)) * 0.015
		var grp_diff: int = absi(p_grp - int(get_position_group(prof.position)))
		var grp_pen: float = float(grp_diff) * 0.24
		var score: float = dot - h_pen - ws_pen - grp_pen
		scored.append([prof.display_label, score])

	scored.sort_custom(_sort_axis_desc)
	var out: PackedStringArray = PackedStringArray()
	var take_n: int = clampi(count, 1, scored.size())
	for i: int in range(take_n):
		out.append(String(scored[i][0]))
	return out


static func apply_build_to_player(
	player: PlayerData,
	pos: PlayerData.Position,
	height_in: int,
	weight_lbs: int,
	wingspan_delta_in: int,
	ratings: Dictionary[String, int]
) -> BuildIdentity:
	assert(player != null, "MyPlayerBuildCalc.apply_build_to_player requires non-null PlayerData")
	var h_bounds: Vector2i = get_height_bounds_in(pos)
	var clamped_h: int = clampi(height_in, h_bounds.x, h_bounds.y)
	var w_bounds: Vector2i = get_weight_bounds_lbs(pos, clamped_h)
	var clamped_w: int = clampi(weight_lbs, w_bounds.x, w_bounds.y)
	var clamped_ws: int = clampi(wingspan_delta_in, PlayerData.MIN_WINGSPAN_DELTA_IN, PlayerData.MAX_WINGSPAN_DELTA_IN)

	var caps: Dictionary[String, int] = compute_rating_caps(pos, clamped_h, clamped_w, clamped_ws)
	var floors: Dictionary[String, int] = compute_starting_floors(caps)
	var clamped_ratings: Dictionary[String, int] = clamp_ratings_to_caps(ratings, floors, caps, STARTING_POINT_POOL)
	var identity: BuildIdentity = generate_build_identity(pos, clamped_ratings, caps, clamped_h, clamped_ws)

	player.position = pos
	player.height_m = inches_to_meters(clamped_h)
	player.weight_lbs = clamped_w
	player.wingspan_delta_in = clamped_ws
	player.rating_caps = caps
	player.ratings = clamped_ratings
	player.archetype_id = identity.archetype_id
	player.build_name = identity.build_name
	player.signature_tag = identity.signature_tag
	return identity


static func _make_comp(
	npc_id: StringName,
	label: String,
	pos: PlayerData.Position,
	h_in: int,
	ws_in: int,
	stats: Dictionary[String, int]
) -> CompProfile:
	var c: CompProfile = CompProfile.new()
	c.npc_id = npc_id
	c.display_label = label
	c.position = pos
	c.height_in = h_in
	c.wingspan_delta_in = ws_in
	c.ratings = stats
	return c


static func _normalize_rating_shape(ratings: Dictionary[String, int]) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(PlayerData.RATING_KEYS.size())
	var mean_v: float = 0.0
	for i: int in range(PlayerData.RATING_KEYS.size()):
		var v: float = float(clampi(ratings.get(PlayerData.RATING_KEYS[i], 50), 0, 99))
		raw[i] = v
		mean_v += v
	mean_v /= float(PlayerData.RATING_KEYS.size())

	var mag_sq: float = 0.0
	for i: int in range(raw.size()):
		raw[i] -= mean_v
		mag_sq += raw[i] * raw[i]
	var mag: float = sqrt(maxf(mag_sq, 0.0001))
	for i: int in range(raw.size()):
		raw[i] /= mag
	return raw


static func _stat_investment(val: int, floor_val: int, cap_val: int) -> float:
	var headroom: float = maxf(1.0, float(cap_val - floor_val))
	var added: float = maxf(0.0, float(val - floor_val))
	var fill_frac: float = clampf(added / headroom, 0.0, 1.0)
	var raw_frac: float = clampf(added / 36.0, 0.0, 1.0)
	return fill_frac * 0.72 + raw_frac * 0.28


static func _sort_axis_desc(a: Array, b: Array) -> bool:
	return float(a[1]) > float(b[1])
