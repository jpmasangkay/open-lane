class_name BodyTypeData
extends Resource
## Procedural 17-joint character rig proportions & 10-swatch skin palette.

const BASE_PLAYER_HEIGHT_M: float = 1.90
const DEFAULT_HEAD_SCALE: float = 1.16
const WINGSPAN_ARM_SCALE_PER_IN: float = 0.018
const JOINT_COUNT: int = 17

const JOINT_NAMES: PackedStringArray = [
	"hips",
	"spine",
	"chest",
	"neck",
	"head",
	"shoulder_l",
	"elbow_l",
	"wrist_l",
	"shoulder_r",
	"elbow_r",
	"wrist_r",
	"hip_l",
	"knee_l",
	"ankle_l",
	"hip_r",
	"knee_r",
	"ankle_r",
]

## 10-swatch procedural skin palette (indices 0..9 map to Narrative Bible S1..S10).
const SKIN_SWATCHES: PackedColorArray = [
	Color("#f2d2bd"), # S1
	Color("#e5b89b"), # S2
	Color("#d8a484"), # S3
	Color("#c68b66"), # S4
	Color("#b27450"), # S5
	Color("#9c6241"), # S6
	Color("#844e32"), # S7
	Color("#6c3e26"), # S8
	Color("#542f1d"), # S9
	Color("#3d2114"), # S10
]

@export_group("Build Identity")
@export var build_type: PlayerData.BodyBuild = PlayerData.BodyBuild.AVG
@export_range(1.60, 2.25, 0.01) var base_height_m: float = BASE_PLAYER_HEIGHT_M
@export_range(1.0, 1.6, 0.02) var head_scale: float = DEFAULT_HEAD_SCALE

@export_group("Silhouette Proportions")
@export_range(0.30, 0.65, 0.01) var shoulder_width_m: float = 0.465
@export_range(0.70, 1.40, 0.01) var torso_width_scale: float = 1.00
@export_range(0.70, 1.40, 0.01) var torso_depth_scale: float = 1.00
@export_range(0.75, 1.35, 0.01) var limb_thickness_scale: float = 1.00

@export_group("Segment Length Ratios (of Total Height)")
@export_range(0.45, 0.56, 0.005) var hip_height_ratio: float = 0.525
@export_range(0.24, 0.34, 0.005) var torso_length_ratio: float = 0.275
@export_range(0.14, 0.22, 0.005) var upper_arm_length_ratio: float = 0.175
@export_range(0.13, 0.20, 0.005) var forearm_length_ratio: float = 0.160
@export_range(0.22, 0.29, 0.005) var thigh_length_ratio: float = 0.268
@export_range(0.21, 0.28, 0.005) var shin_length_ratio: float = 0.257


static func create_preset(build: PlayerData.BodyBuild) -> BodyTypeData:
	var data: BodyTypeData = BodyTypeData.new()
	data.build_type = build
	data.base_height_m = BASE_PLAYER_HEIGHT_M
	data.head_scale = DEFAULT_HEAD_SCALE

	match build:
		PlayerData.BodyBuild.SLIM:
			data.shoulder_width_m = 0.425
			data.torso_width_scale = 0.88
			data.torso_depth_scale = 0.86
			data.limb_thickness_scale = 0.85
		PlayerData.BodyBuild.AVG:
			data.shoulder_width_m = 0.465
			data.torso_width_scale = 1.00
			data.torso_depth_scale = 1.00
			data.limb_thickness_scale = 1.00
		PlayerData.BodyBuild.HEAVY:
			data.shoulder_width_m = 0.525
			data.torso_width_scale = 1.18
			data.torso_depth_scale = 1.18
			data.limb_thickness_scale = 1.16

	assert(JOINT_NAMES.size() == JOINT_COUNT, "Canonical rig must define exactly 17 named joints")
	assert(SKIN_SWATCHES.size() == 10, "Skin palette must contain exactly 10 swatches")
	return data


static func get_skin_color(swatch_idx: int) -> Color:
	var clamped_idx: int = clampi(swatch_idx, 0, SKIN_SWATCHES.size() - 1)
	return SKIN_SWATCHES[clamped_idx]


func compute_height_scale(target_height_m: float) -> float:
	assert(base_height_m > 0.0, "base_height_m must be positive")
	return target_height_m / base_height_m


func compute_arm_length_scale(wingspan_delta_in: int) -> float:
	var clamped_delta: int = clampi(
		wingspan_delta_in,
		PlayerData.MIN_WINGSPAN_DELTA_IN,
		PlayerData.MAX_WINGSPAN_DELTA_IN
	)
	var scale_factor: float = 1.0 + float(clamped_delta) * WINGSPAN_ARM_SCALE_PER_IN
	assert(scale_factor > 0.5 and scale_factor < 1.5, "Arm length scale out of safe bounds")
	return scale_factor


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if base_height_m <= 0.0:
		errors.append("base_height_m must be positive")
	if head_scale < 1.0 or head_scale > 1.6:
		errors.append("head_scale %.2f out of bounds [1.0, 1.6]" % head_scale)
	if shoulder_width_m <= 0.0:
		errors.append("shoulder_width_m must be positive")
	if torso_width_scale <= 0.0 or torso_depth_scale <= 0.0 or limb_thickness_scale <= 0.0:
		errors.append("body proportion scales must be positive")
	if JOINT_NAMES.size() != JOINT_COUNT:
		errors.append("JOINT_NAMES must contain exactly %d joints" % JOINT_COUNT)
	if SKIN_SWATCHES.size() != 10:
		errors.append("SKIN_SWATCHES must contain exactly 10 colors")
	return errors
