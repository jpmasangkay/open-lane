class_name TeammateGradeConfig
extends Resource
## Configurable Teammate Grade weights, A+-to-F bands, Skill Points, and Coach Trust tiers.

enum RoleTier {
	BENCH_END = 0,
	ROTATION = 1,
	STARTER = 2,
	FRANCHISE = 3,
}

const MAX_GRADE_BANDS: int = 16
const TRUST_MIN: int = 0
const TRUST_MAX: int = 100
const TRUST_ROTATION_MIN: int = 20
const TRUST_STARTER_MIN: int = 50
const TRUST_FRANCHISE_MIN: int = 80

@export_group("Formula Weights")
@export var weight_fgm: float = 2.0
@export var weight_three_pm: float = 1.0
@export var weight_extra_pass_ast: float = 1.5
@export var weight_steal: float = 1.0
@export var weight_block: float = 1.0
@export var weight_rebound: float = 0.7
@export var weight_turnover: float = -1.5
@export var weight_contested_miss: float = -0.5

@export_group("Minute Normalization")
@export_range(1.0, 10.0, 0.5) var reference_minutes: float = 4.0
@export_range(0.1, 2.0, 0.05) var min_minutes_floor: float = 0.5

@export_group("Grade Bands (Ordered Highest to Lowest)")
@export var grade_labels: PackedStringArray = [
	"A+",
	"A",
	"A-",
	"B+",
	"B",
	"B-",
	"C+",
	"C",
	"C-",
	"D",
	"F",
]
@export var grade_min_scores: PackedFloat32Array = [
	14.0,
	11.5,
	9.5,
	7.5,
	5.5,
	4.0,
	2.5,
	1.0,
	0.0,
	-2.0,
	-1000.0,
]
@export var grade_skill_points: PackedInt32Array = [
	3,
	2,
	2,
	2,
	1,
	1,
	1,
	1,
	0,
	0,
	0,
]


func compute_raw_score(
	fgm: int,
	three_pm: int,
	extra_pass_ast: int,
	steals: int,
	blocks: int,
	rebounds: int,
	turnovers: int,
	contested_misses: int
) -> float:
	return (
		weight_fgm * float(fgm)
		+ weight_three_pm * float(three_pm)
		+ weight_extra_pass_ast * float(extra_pass_ast)
		+ weight_steal * float(steals)
		+ weight_block * float(blocks)
		+ weight_rebound * float(rebounds)
		+ weight_turnover * float(turnovers)
		+ weight_contested_miss * float(contested_misses)
	)


func compute_normalized_score(
	fgm: int,
	three_pm: int,
	extra_pass_ast: int,
	steals: int,
	blocks: int,
	rebounds: int,
	turnovers: int,
	contested_misses: int,
	minutes_played: float
) -> float:
	assert(min_minutes_floor > 0.0, "min_minutes_floor must be strictly positive")
	assert(reference_minutes > 0.0, "reference_minutes must be strictly positive")
	var raw_score: float = compute_raw_score(
		fgm,
		three_pm,
		extra_pass_ast,
		steals,
		blocks,
		rebounds,
		turnovers,
		contested_misses
	)
	var effective_minutes: float = maxf(minutes_played, min_minutes_floor)
	return raw_score * (reference_minutes / effective_minutes)


func resolve_grade_index(normalized_score: float) -> int:
	var band_count: int = mini(grade_labels.size(), grade_min_scores.size())
	assert(band_count > 0 and band_count <= MAX_GRADE_BANDS, "Grade bands must be non-empty and bounded")
	for idx: int in range(band_count):
		if normalized_score >= grade_min_scores[idx]:
			return idx
	return band_count - 1


func get_grade_label(normalized_score: float) -> String:
	var idx: int = resolve_grade_index(normalized_score)
	return grade_labels[idx]


func get_skill_points(normalized_score: float) -> int:
	var idx: int = resolve_grade_index(normalized_score)
	assert(idx >= 0 and idx < grade_skill_points.size(), "Grade index out of skill point bounds")
	return grade_skill_points[idx]


static func get_role_tier(coach_trust: int) -> RoleTier:
	var clamped_trust: int = clampi(coach_trust, TRUST_MIN, TRUST_MAX)
	if clamped_trust >= TRUST_FRANCHISE_MIN:
		return RoleTier.FRANCHISE
	if clamped_trust >= TRUST_STARTER_MIN:
		return RoleTier.STARTER
	if clamped_trust >= TRUST_ROTATION_MIN:
		return RoleTier.ROTATION
	return RoleTier.BENCH_END


static func get_role_tier_name(tier: RoleTier) -> String:
	match tier:
		RoleTier.BENCH_END:
			return "Bench End"
		RoleTier.ROTATION:
			return "Rotation"
		RoleTier.STARTER:
			return "Starter"
		RoleTier.FRANCHISE:
			return "Franchise"
	return "Bench End"


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if reference_minutes <= 0.0:
		errors.append("reference_minutes must be positive")
	if min_minutes_floor <= 0.0:
		errors.append("min_minutes_floor must be positive")

	var count: int = grade_labels.size()
	if count == 0 or count > MAX_GRADE_BANDS:
		errors.append("grade_labels count %d out of bounds [1, %d]" % [count, MAX_GRADE_BANDS])
	if grade_min_scores.size() != count or grade_skill_points.size() != count:
		errors.append("grade_labels, grade_min_scores, and grade_skill_points must have identical lengths")
	else:
		if grade_labels[0] != "A+" or grade_labels[count - 1] != "F":
			errors.append("grade bands must start at 'A+' and end at 'F'")
		if grade_skill_points[0] != 3 or grade_skill_points[count - 1] != 0:
			errors.append("skill points must start at 3 (A+) and end at 0 (F)")
		for idx: int in range(1, count):
			if grade_min_scores[idx] >= grade_min_scores[idx - 1]:
				errors.append("grade_min_scores must be strictly descending at index %d" % idx)
			if grade_skill_points[idx] > grade_skill_points[idx - 1]:
				errors.append("grade_skill_points must be non-increasing at index %d" % idx)

	return errors
