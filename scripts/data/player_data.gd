class_name PlayerData
extends Resource
## Canonical 1:1 Player & NPC Resource schema from Narrative Bible Section 14.1.

enum Position {
	PG = 0,
	SG = 1,
	SF = 2,
	PF = 3,
	C = 4,
}

enum BodyBuild {
	SLIM = 0,
	AVG = 1,
	HEAVY = 2,
}

enum Handedness {
	RIGHT = 0,
	LEFT = 1,
}

const PROTAGONIST_ID: StringName = &"MYPLAYER"
const PROTAGONIST_NICKNAME: String = "Key"

const MIN_PLAYER_HEIGHT_M: float = 1.75
const MAX_PLAYER_HEIGHT_M: float = 2.18
const MIN_NPC_HEIGHT_M: float = 1.60
const MAX_NPC_HEIGHT_M: float = 2.25

const MIN_PLAYER_WEIGHT_LBS: int = 155
const MAX_PLAYER_WEIGHT_LBS: int = 285
const MIN_NPC_WEIGHT_LBS: int = 110
const MAX_NPC_WEIGHT_LBS: int = 320

const MIN_WINGSPAN_DELTA_IN: int = -6
const MAX_WINGSPAN_DELTA_IN: int = 6

const MIN_SKIN_SWATCH_IDX: int = 0
const MAX_SKIN_SWATCH_IDX: int = 9

const MIN_RATING: int = 0
const MAX_RATING: int = 99
const MIN_RELATIONSHIP: int = -100
const MAX_RELATIONSHIP: int = 100
const MAX_VERBAL_TIC_WORDS: int = 18
const MAX_ACCESSORIES: int = 16

const RATING_KEYS: PackedStringArray = [
	"shooting",
	"finishing",
	"handles",
	"passing",
	"defense",
	"rebounding",
	"speed",
	"stamina",
]

const VALID_HAIR_STYLES: PackedStringArray = [
	"short_fade",
	"high_top",
	"cornrows",
	"dreads_tied",
	"buzz_cut",
	"afro_pick",
	"shaggy_mop",
	"slick_back",
	"headband_fro",
	"beanie_knit",
	"snapback_cap",
	"bald_clean",
]

@export_group("Identity")
@export var player_id: StringName = &""
@export var display_name: String = ""
@export var nickname: String = ""
@export var position: Position = Position.PG
@export var jersey_number: String = "0"

@export_group("Physicals & Appearance")
@export_range(1.75, 2.18, 0.01, "or_less") var height_m: float = 1.90
@export_range(155, 285, 1, "or_less") var weight_lbs: int = 195
@export_range(-6, 6, 1) var wingspan_delta_in: int = 0
@export var body_type: BodyBuild = BodyBuild.AVG
@export_range(0, 9, 1) var skin_swatch_idx: int = 0
@export var hair_style_id: StringName = &"short_fade"
@export var accessories: PackedStringArray = PackedStringArray()

@export_group("Ratings & Voice")
@export var ratings: Dictionary[String, int] = {
	"shooting": 60,
	"finishing": 60,
	"handles": 60,
	"passing": 60,
	"defense": 60,
	"rebounding": 60,
	"speed": 60,
	"stamina": 60,
}
@export var verbal_tic: String = ""
@export_range(80.0, 600.0, 1.0) var blip_pitch_hz: float = 240.0
@export_range(-100, 100, 1) var relationship: int = 0

@export_group("MyPLAYER Builder")
@export var handedness: Handedness = Handedness.RIGHT
@export var archetype_id: StringName = &""
@export var build_name: String = ""
@export var signature_tag: String = "sniper"
@export_range(1.0, 1.6, 0.02) var head_scale: float = BodyTypeData.DEFAULT_HEAD_SCALE
@export var rating_caps: Dictionary[String, int] = {
	"shooting": 99,
	"finishing": 99,
	"handles": 99,
	"passing": 99,
	"defense": 99,
	"rebounding": 99,
	"speed": 99,
	"stamina": 99,
}


func get_rating(stat_key: String) -> int:
	assert(RATING_KEYS.has(stat_key), "Unknown rating key: %s" % stat_key)
	if not ratings.has(stat_key):
		return MIN_RATING
	var raw_value: int = ratings[stat_key]
	var cap_value: int = get_rating_cap(stat_key)
	return clampi(raw_value, MIN_RATING, cap_value)


func get_rating_cap(stat_key: String) -> int:
	assert(RATING_KEYS.has(stat_key), "Unknown rating cap key: %s" % stat_key)
	if not rating_caps.has(stat_key):
		return MAX_RATING
	return clampi(rating_caps[stat_key], MIN_RATING, MAX_RATING)


func get_role_noun() -> String:
	match position:
		Position.PG, Position.SG:
			return "guard"
		Position.SF:
			return "wing"
		Position.PF, Position.C:
			return "big"
	return "guard"


func get_signature_tag() -> String:
	if not signature_tag.strip_edges().is_empty():
		return signature_tag.strip_edges()
	match archetype_id:
		&"sharpshooter":
			return "sniper"
		&"slasher":
			return "slasher"
		&"playmaker":
			return "playmaker"
		&"three_and_d":
			return "lock"
		&"rim_protector":
			return "rim-wrecker"
	return "sniper"


func get_last_name() -> String:
	var full: String = display_name.strip_edges()
	if full.is_empty():
		return nickname if not nickname.is_empty() else PROTAGONIST_NICKNAME
	var parts: PackedStringArray = full.split(" ", false)
	return parts[parts.size() - 1]


static func is_valid_jersey_number(value: String) -> bool:
	var length: int = value.length()
	if length < 1 or length > 2:
		return false
	for idx: int in range(length):
		var code: int = value.unicode_at(idx)
		if code < 48 or code > 57:
			return false
	return true


static func count_words(text: String) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return 0
	var tokens: PackedStringArray = trimmed.split(" ", false)
	return tokens.size()


func validate(is_playable: bool = true) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if player_id.is_empty():
		errors.append("player_id must not be empty")
	if display_name.strip_edges().is_empty():
		errors.append("display_name must not be empty")
	if is_playable and not is_valid_jersey_number(jersey_number):
		errors.append("jersey_number '%s' must be '0'-'99' or '00'" % jersey_number)

	var min_h: float = MIN_PLAYER_HEIGHT_M if is_playable else MIN_NPC_HEIGHT_M
	var max_h: float = MAX_PLAYER_HEIGHT_M if is_playable else MAX_NPC_HEIGHT_M
	if height_m < min_h or height_m > max_h:
		errors.append("height_m %.2f out of bounds [%.2f, %.2f]" % [height_m, min_h, max_h])

	var min_w: int = MIN_PLAYER_WEIGHT_LBS if is_playable else MIN_NPC_WEIGHT_LBS
	var max_w: int = MAX_PLAYER_WEIGHT_LBS if is_playable else MAX_NPC_WEIGHT_LBS
	if weight_lbs < min_w or weight_lbs > max_w:
		errors.append("weight_lbs %d out of bounds [%d, %d]" % [weight_lbs, min_w, max_w])

	if wingspan_delta_in < MIN_WINGSPAN_DELTA_IN or wingspan_delta_in > MAX_WINGSPAN_DELTA_IN:
		errors.append("wingspan_delta_in %d out of bounds [-6, 6]" % wingspan_delta_in)

	if skin_swatch_idx < MIN_SKIN_SWATCH_IDX or skin_swatch_idx > MAX_SKIN_SWATCH_IDX:
		errors.append("skin_swatch_idx %d out of bounds [0, 9]" % skin_swatch_idx)

	if not VALID_HAIR_STYLES.has(String(hair_style_id)):
		errors.append("hair_style_id '%s' is not one of the 12 procedural styles" % String(hair_style_id))

	if accessories.size() > MAX_ACCESSORIES:
		errors.append("accessories count %d exceeds cap %d" % [accessories.size(), MAX_ACCESSORIES])

	for key: String in RATING_KEYS:
		if not ratings.has(key):
			errors.append("ratings missing required key '%s'" % key)
		else:
			var rating_val: int = ratings[key]
			if rating_val < MIN_RATING or rating_val > MAX_RATING:
				errors.append("ratings['%s'] = %d out of bounds [0, 99]" % [key, rating_val])
			elif rating_val > get_rating_cap(key):
				errors.append("ratings['%s'] = %d exceeds computed cap %d" % [key, rating_val, get_rating_cap(key)])

	if count_words(verbal_tic) > MAX_VERBAL_TIC_WORDS:
		errors.append("verbal_tic exceeds %d-word Narrative Bible cap" % MAX_VERBAL_TIC_WORDS)

	if blip_pitch_hz <= 0.0:
		errors.append("blip_pitch_hz must be positive")

	if relationship < MIN_RELATIONSHIP or relationship > MAX_RELATIONSHIP:
		errors.append("relationship %d out of bounds [-100, 100]" % relationship)

	return errors
