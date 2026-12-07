class_name VenuePaletteData
extends Resource
## Exact 6-slot procedural venue palette and lighting budget contract.
## Slot indices: [0] fog/bg, [1] ambient, [2] key, [3] fill, [4] accent, [5] warn.

const PALETTE_SLOT_COUNT: int = 6
const SLOT_FOG_BG: int = 0
const SLOT_AMBIENT: int = 1
const SLOT_KEY: int = 2
const SLOT_FILL: int = 3
const SLOT_ACCENT: int = 4
const SLOT_WARN: int = 5

const MAX_LIGHTS_PER_SURFACE: int = 6
const BASE_DIRECTIONAL_LIGHTS: int = 2 # 1 key + 1 fill
const MAX_FIXTURE_LIGHTS: int = 4
const DEFAULT_KEY_ENERGY: float = 1.6
const DEFAULT_FILL_ENERGY: float = 0.5

const PRESET_DRIVEWAY: StringName = &"DRIVEWAY"
const PRESET_PARK: StringName = &"PARK"
const PRESET_SCHOOL_GYM: StringName = &"SCHOOL_GYM"
const PRESET_COLLEGE_ARENA: StringName = &"COLLEGE_ARENA"
const PRESET_PRO_ARENA: StringName = &"PRO_ARENA"

const VALID_PRESETS: Array[StringName] = [
	PRESET_DRIVEWAY,
	PRESET_PARK,
	PRESET_SCHOOL_GYM,
	PRESET_COLLEGE_ARENA,
	PRESET_PRO_ARENA,
]

const FLICKER_ALLOWED_PRESETS: Array[StringName] = [
	PRESET_DRIVEWAY,
	PRESET_PARK,
]

@export_group("Preset Identity")
@export var preset_id: StringName = PRESET_DRIVEWAY

@export_group("Six-Slot Venue Palette")
@export var fog_bg_color: Color = Color("#d8a86a")
@export var ambient_color: Color = Color("#8f7f70")
@export var key_light_color: Color = Color("#ffcf8a")
@export var fill_light_color: Color = Color("#7c97ab")
@export var accent_color: Color = Color("#e4572e")
@export var warn_color: Color = Color("#c0392b")

@export_group("Lighting Budget")
@export_range(0.0, 4.0, 0.05) var key_light_energy: float = DEFAULT_KEY_ENERGY
@export_range(0.0, 2.0, 0.05) var fill_light_energy: float = DEFAULT_FILL_ENERGY
@export_range(0, 4, 1) var fixture_light_count: int = 1
@export var allow_fixture_flicker: bool = true


static func create_preset(id: StringName) -> VenuePaletteData:
	assert(VALID_PRESETS.has(id), "Unknown VenuePaletteData preset: %s" % String(id))
	var palette: VenuePaletteData = VenuePaletteData.new()
	palette.preset_id = id
	palette.key_light_energy = DEFAULT_KEY_ENERGY
	palette.fill_light_energy = DEFAULT_FILL_ENERGY

	match id:
		PRESET_DRIVEWAY:
			palette.fog_bg_color = Color("#d8a86a")
			palette.ambient_color = Color("#8f7f70")
			palette.key_light_color = Color("#ffcf8a")
			palette.fill_light_color = Color("#7c97ab")
			palette.accent_color = Color("#e4572e")
			palette.warn_color = Color("#c0392b")
			palette.fixture_light_count = 1
			palette.allow_fixture_flicker = true
		PRESET_PARK:
			palette.fog_bg_color = Color("#b9cfb4")
			palette.ambient_color = Color("#8a9a80")
			palette.key_light_color = Color("#fff1cc")
			palette.fill_light_color = Color("#7b9bb8")
			palette.accent_color = Color("#f0b429")
			palette.warn_color = Color("#c0392b")
			palette.fixture_light_count = 2
			palette.allow_fixture_flicker = true
		PRESET_SCHOOL_GYM:
			palette.fog_bg_color = Color("#cdb88f")
			palette.ambient_color = Color("#8c7e66")
			palette.key_light_color = Color("#fff3d1")
			palette.fill_light_color = Color("#7f93aa")
			palette.accent_color = Color("#a3302b")
			palette.warn_color = Color("#c0392b")
			palette.fixture_light_count = 4
			palette.allow_fixture_flicker = false
		PRESET_COLLEGE_ARENA:
			palette.fog_bg_color = Color("#5e6068")
			palette.ambient_color = Color("#8a8792")
			palette.key_light_color = Color("#fff5de")
			palette.fill_light_color = Color("#6a86ab")
			palette.accent_color = Color("#f2a900")
			palette.warn_color = Color("#d6342c")
			palette.fixture_light_count = 4
			palette.allow_fixture_flicker = false
		PRESET_PRO_ARENA:
			palette.fog_bg_color = Color("#2a2b31")
			palette.ambient_color = Color("#5a5a64")
			palette.key_light_color = Color("#fff7e6")
			palette.fill_light_color = Color("#6a88b0")
			palette.accent_color = Color("#f2a900")
			palette.warn_color = Color("#d6342c")
			palette.fixture_light_count = 4
			palette.allow_fixture_flicker = false

	assert(palette.to_palette_array().size() == PALETTE_SLOT_COUNT, "Venue palette must contain exactly 6 slots")
	return palette


func to_palette_array() -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray([
		fog_bg_color,
		ambient_color,
		key_light_color,
		fill_light_color,
		accent_color,
		warn_color,
	])
	assert(colors.size() == PALETTE_SLOT_COUNT, "Palette array must contain 6 colors")
	return colors


func with_team_accent(team_accent: Color) -> VenuePaletteData:
	var overridden: VenuePaletteData = duplicate() as VenuePaletteData
	assert(overridden != null, "Failed to duplicate VenuePaletteData")
	overridden.accent_color = team_accent
	return overridden


func get_total_light_count() -> int:
	return BASE_DIRECTIONAL_LIGHTS + fixture_light_count


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if not VALID_PRESETS.has(preset_id):
		errors.append("preset_id '%s' is not one of the 5 venue presets" % String(preset_id))
	if fixture_light_count < 0 or fixture_light_count > MAX_FIXTURE_LIGHTS:
		errors.append("fixture_light_count %d out of bounds [0, %d]" % [fixture_light_count, MAX_FIXTURE_LIGHTS])
	if get_total_light_count() > MAX_LIGHTS_PER_SURFACE:
		errors.append("total lights %d exceeds hard limit %d" % [get_total_light_count(), MAX_LIGHTS_PER_SURFACE])
	if allow_fixture_flicker and not FLICKER_ALLOWED_PRESETS.has(preset_id):
		errors.append("fixture flicker is only permitted on DRIVEWAY and PARK venues")
	if key_light_energy <= 0.0:
		errors.append("key_light_energy must be positive so the court stays brightest")
	return errors
