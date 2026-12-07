class_name TeamData
extends Resource
## Canonical 1:1 Team Resource schema from Narrative Bible Section 14.2.

enum LeagueTier {
	HS = 0,
	NCAA = 1,
	NBA_EAST = 2,
	NBA_WEST = 3,
}

const MAX_ROSTER_SIZE: int = 12

const VALID_PREFIXES: PackedStringArray = [
	"HS_",
	"NCAA_",
	"NBA_",
]

const VALID_VENUE_PRESETS: PackedStringArray = [
	"DRIVEWAY",
	"PARK",
	"SCHOOL_GYM",
	"COLLEGE_ARENA",
	"PRO_ARENA",
]

@export_group("Identity")
@export var team_id: StringName = &""
@export var team_name: String = ""
@export var city: String = ""
@export var league_tier: LeagueTier = LeagueTier.HS

@export_group("Venue & Branding")
@export var venue_preset: StringName = &"SCHOOL_GYM"
@export var primary_color: Color = Color("#1D4ED8")
@export var accent_color: Color = Color("#F8FAFC")
@export var mascot: String = ""

@export_group("Gameplay & Narrative")
@export var playstyle_tag: StringName = &""
@export var roster_ids: Array[StringName] = []
@export var rivalry_hook: String = ""


func has_valid_prefix() -> bool:
	var id_str: String = String(team_id)
	for prefix: String in VALID_PREFIXES:
		if id_str.begins_with(prefix):
			return true
	return false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if team_id.is_empty():
		errors.append("team_id must not be empty")
	elif not has_valid_prefix():
		errors.append("team_id '%s' must begin with HS_, NCAA_, or NBA_" % String(team_id))

	if team_name.strip_edges().is_empty():
		errors.append("team_name must not be empty")
	if city.strip_edges().is_empty():
		errors.append("city must not be empty")

	if not VALID_VENUE_PRESETS.has(String(venue_preset)):
		errors.append("venue_preset '%s' is not a recognized preset" % String(venue_preset))

	if roster_ids.size() > MAX_ROSTER_SIZE:
		errors.append("roster_ids count %d exceeds cap %d" % [roster_ids.size(), MAX_ROSTER_SIZE])

	for roster_id: StringName in roster_ids:
		if roster_id.is_empty():
			errors.append("roster_ids must not contain empty StringName entries")
			break

	return errors
