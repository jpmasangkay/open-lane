class_name MyPlayerBuildCalc
extends RefCounted
## Deterministic MyPLAYER attribute cap calculator, archetype template allocator,
## and NBA 2K-style dynamic Build Name + Narrative Bible {ROLE_NOUN}/{SIGNATURE_TAG} generator.

const STARTING_POINT_POOL: int = 140
const MIN_CAP: int = 35
const MAX_CAP: int = 99
const MIN_FLOOR: int = 35
const MAX_FLOOR: int = 56
const MAX_ALLOC_ITERATIONS: int = 256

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

const ARCHETYPE_LABELS: PackedStringArray = [
	"Sharpshooter",
	"Slasher",
	"Playmaker",
	"3&D Wing",
	"Rim Protector",
]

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


class BuildIdentity extends RefCounted:
	var build_name: String = ""
	var archetype_id: StringName = ARCHETYPE_SHARPSHOOTER
	var signature_tag: String = "sniper"
	var role_noun: String = "guard"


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
	# Canonical position-bounded imperial height ranges mapping cleanly to 1.75m - 2.18m:
	# PG: 5'9"-6'6" (69-78), SG: 6'1"-6'8" (73-80), SF: 6'5"-6'10" (77-82),
	# PF: 6'7"-7'0" (79-84), C: 6'9"-7'2" (81-86).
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
	var floors: Dictionary[String, int] = {}
	for key: String in PlayerData.RATING_KEYS:
		var cap_val: int = clampi(caps.get(key, MAX_CAP), MIN_CAP, MAX_CAP)
		var raw_floor: int = clampi(42 + int(round(float(cap_val - 50) * 0.25)), MIN_FLOOR, MAX_FLOOR)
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

	# If physical changes shifted floors upward so total spent exceeds pool, trim deterministically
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


static func get_archetype_weights(archetype_id: StringName) -> Dictionary[String, float]:
	match archetype_id:
		ARCHETYPE_SHARPSHOOTER:
			return {
				"shooting": 38.0,
				"stamina": 20.0,
				"speed": 18.0,
				"finishing": 12.0,
				"handles": 5.0,
				"passing": 4.0,
				"defense": 3.0,
				"rebounding": 0.0,
			}
		ARCHETYPE_SLASHER:
			return {
				"finishing": 35.0,
				"speed": 21.0,
				"handles": 14.0,
				"stamina": 12.0,
				"defense": 8.0,
				"rebounding": 5.0,
				"passing": 3.0,
				"shooting": 2.0,
			}
		ARCHETYPE_PLAYMAKER:
			return {
				"passing": 29.0,
				"handles": 29.0,
				"speed": 16.0,
				"shooting": 11.0,
				"stamina": 8.0,
				"finishing": 4.0,
				"defense": 3.0,
				"rebounding": 0.0,
			}
		ARCHETYPE_THREE_AND_D:
			return {
				"defense": 31.0,
				"shooting": 29.0,
				"stamina": 14.0,
				"speed": 12.0,
				"rebounding": 8.0,
				"finishing": 3.0,
				"passing": 2.0,
				"handles": 1.0,
			}
		ARCHETYPE_RIM_PROTECTOR:
			return {
				"defense": 31.0,
				"rebounding": 31.0,
				"finishing": 22.0,
				"stamina": 10.0,
				"passing": 3.0,
				"speed": 3.0,
				"shooting": 0.0,
				"handles": 0.0,
			}
	return get_archetype_weights(ARCHETYPE_SHARPSHOOTER)


static func apply_archetype_template(
	archetype_id: StringName,
	floors: Dictionary[String, int],
	caps: Dictionary[String, int],
	point_pool: int = STARTING_POINT_POOL
) -> Dictionary[String, int]:
	var weights: Dictionary[String, float] = get_archetype_weights(archetype_id)
	var out: Dictionary[String, int] = create_baseline_ratings(floors)

	# Compute total usable headroom across all 8 ratings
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

	# Pass 2: Deterministically assign remaining points by archetype priority weight (avoids spilling into off-identity stats)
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
			# Primary sort: highest archetype weight; secondary: lower current cap fill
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
	# Position-weighted NBA 2K-style Overall (strictly 0-99)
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
		return 60
	return clampi(int(round(weighted_sum / weight_total)), 0, 99)


static func generate_build_identity(
	pos: PlayerData.Position,
	ratings: Dictionary[String, int],
	caps: Dictionary[String, int]
) -> BuildIdentity:
	var id: BuildIdentity = BuildIdentity.new()
	id.role_noun = get_role_noun(pos)
	var floors: Dictionary[String, int] = compute_starting_floors(caps)

	var r_shoot: int = clampi(ratings.get("shooting", 50), 0, 99)
	var r_finish: int = clampi(ratings.get("finishing", 50), 0, 99)
	var r_handle: int = clampi(ratings.get("handles", 50), 0, 99)
	var r_pass: int = clampi(ratings.get("passing", 50), 0, 99)
	var r_def: int = clampi(ratings.get("defense", 50), 0, 99)
	var r_reb: int = clampi(ratings.get("rebounding", 50), 0, 99)
	var r_play: int = int(round(float(r_handle + r_pass) * 0.5))

	var d_shoot: int = maxi(0, r_shoot - floors.get("shooting", 45))
	var d_finish: int = maxi(0, r_finish - floors.get("finishing", 45))
	var d_handle: int = maxi(0, r_handle - floors.get("handles", 45))
	var d_pass: int = maxi(0, r_pass - floors.get("passing", 45))
	var d_def: int = maxi(0, r_def - floors.get("defense", 45))
	var d_reb: int = maxi(0, r_reb - floors.get("rebounding", 45))

	# Cap-normalized investment (0..1) so position-capped stats (e.g., C shooting/playmaking or PG rebounding)
	# still express the player's true intended specialization cleanly across PG..C.
	var inv_shoot: float = _stat_investment(r_shoot, floors.get("shooting", 45), caps.get("shooting", 99))
	var inv_finish: float = _stat_investment(r_finish, floors.get("finishing", 45), caps.get("finishing", 99))
	var inv_handle: float = _stat_investment(r_handle, floors.get("handles", 45), caps.get("handles", 99))
	var inv_pass: float = _stat_investment(r_pass, floors.get("passing", 45), caps.get("passing", 99))
	var inv_def: float = _stat_investment(r_def, floors.get("defense", 45), caps.get("defense", 99))
	var inv_reb: float = _stat_investment(r_reb, floors.get("rebounding", 45), caps.get("rebounding", 99))
	var inv_speed: float = _stat_investment(clampi(ratings.get("speed", 50), 0, 99), floors.get("speed", 45), caps.get("speed", 99))
	var inv_play: float = (inv_handle + inv_pass) * 0.5

	var is_big: bool = (pos == PlayerData.Position.PF or pos == PlayerData.Position.C)
	var is_guard: bool = (pos == PlayerData.Position.PG or pos == PlayerData.Position.SG)
	var is_two_way: bool = inv_def >= 0.62 and d_def >= 16

	# Check balanced 3-level scorer before single-pillar classification (unless clearly a maxed-out Playmaker)
	var play_invested_dominant: bool = (d_handle + d_pass) >= int(float(d_shoot) * 1.15)
	var maxed_playmaker: bool = play_invested_dominant and (
		(inv_handle >= 0.80 and inv_pass >= 0.80)
		or (r_handle >= caps.get("handles", 99) - 2 and r_pass >= caps.get("passing", 99) - 2)
	)
	if inv_shoot >= 0.62 and inv_finish >= 0.62 and inv_play >= 0.58 and inv_reb < 0.55 and not maxed_playmaker:
		id.build_name = "2-Way 3-Level Scorer" if is_two_way else "3-Level Threat"
		id.archetype_id = ARCHETYPE_THREE_AND_D if is_two_way else ARCHETYPE_SHARPSHOOTER
		id.signature_tag = "lock" if is_two_way else "sniper"
		return id

	# Pillar specialization scores using cap-normalized investment
	var s_sniper: float = inv_shoot * 1.05 + float(r_shoot) * 0.002
	var s_slasher: float = inv_finish * 0.88 + inv_speed * 0.24 + float(r_finish) * 0.002
	var s_playmaker: float = (inv_handle + inv_pass) * (0.63 if maxed_playmaker else 0.54) + inv_speed * 0.06 + float(r_play) * 0.0015
	var s_lock: float = -10.0
	if inv_def >= 0.58 and inv_shoot >= 0.58 and not maxed_playmaker:
		s_lock = (inv_def + inv_shoot) * 0.64
	var s_rim: float = -10.0
	if inv_def >= 0.58 and inv_reb >= 0.58:
		s_rim = (inv_def + inv_reb) * 0.66 + inv_finish * 0.14

	# Select highest scoring pillar deterministically
	var winner: StringName = ARCHETYPE_SHARPSHOOTER
	var best_val: float = s_sniper
	if s_slasher > best_val:
		best_val = s_slasher
		winner = ARCHETYPE_SLASHER
	if s_playmaker > best_val:
		best_val = s_playmaker
		winner = ARCHETYPE_PLAYMAKER
	if s_lock > best_val:
		best_val = s_lock
		winner = ARCHETYPE_THREE_AND_D
	if s_rim > best_val:
		best_val = s_rim
		winner = ARCHETYPE_RIM_PROTECTOR

	id.archetype_id = winner
	match winner:
		ARCHETYPE_SHARPSHOOTER:
			id.signature_tag = "sniper"
			if is_big:
				id.build_name = "Stretch Floor-Spacer"
			elif is_two_way:
				id.build_name = "2-Way Sharpshooter"
			elif r_play >= 64 or inv_play >= 0.45:
				id.build_name = "Sharpshooting Shot Creator"
			else:
				id.build_name = "Floor-Spacing Sniper"
		ARCHETYPE_SLASHER:
			id.signature_tag = "slasher"
			if is_two_way:
				id.build_name = "2-Way Slashing Threat"
			elif is_big:
				id.build_name = "Athletic Rim Finisher"
			elif r_play >= 60 or d_handle >= 12:
				id.build_name = "Slashing Shot Creator"
			else:
				id.build_name = "Downhill Slasher"
		ARCHETYPE_PLAYMAKER:
			id.signature_tag = "playmaker"
			if is_big:
				id.build_name = "Playmaking Point Big"
			elif is_two_way:
				id.build_name = "2-Way Floor General"
			elif r_shoot >= 62 or d_shoot >= 10:
				id.build_name = "Floor-Spacing Playmaker"
			else:
				id.build_name = "Diming Floor General"
		ARCHETYPE_THREE_AND_D:
			id.signature_tag = "lock"
			if pos == PlayerData.Position.PG:
				id.build_name = "3&D Point"
			elif is_big:
				id.build_name = "3&D Stretch Big"
			else:
				id.build_name = "3&D Wing"
		ARCHETYPE_RIM_PROTECTOR:
			id.signature_tag = "rim-wrecker"
			if is_big and (r_finish >= 68 or d_finish >= 14):
				id.build_name = "Paint Beast"
			elif is_big:
				id.build_name = "Rim Protector"
			elif is_guard:
				id.build_name = "Two-Way Glass Guard"
			else:
				id.build_name = "Glass-Cleaning Lockdown"

	return id


static func _stat_investment(val: int, floor_val: int, cap_val: int) -> float:
	var headroom: float = maxf(1.0, float(cap_val - floor_val))
	var added: float = maxf(0.0, float(val - floor_val))
	var fill_frac: float = clampf(added / headroom, 0.0, 1.0)
	var raw_frac: float = clampf(added / 36.0, 0.0, 1.0)
	return fill_frac * 0.72 + raw_frac * 0.28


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
	var identity: BuildIdentity = generate_build_identity(pos, clamped_ratings, caps)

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
