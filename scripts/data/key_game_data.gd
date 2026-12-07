class_name KeyGameData
extends Resource
## Canonical 1:1 Key Game Resource schema from Narrative Bible Section 14.3.

const MIN_ACT_INDEX: int = 0
const MAX_ACT_INDEX: int = 6
const MAX_CHOICES_PER_GAME: int = 4

@export_group("Schedule")
@export var key_game_id: StringName = &""
@export_range(0, 6, 1) var act_index: int = 0
@export var title: String = ""

@export_group("Matchup & Rules")
@export var opponent_team_id: StringName = &""
@export var rival_npc_id: StringName = &""
@export var rule_twist_id: StringName = &""
@export var win_condition: String = ""

@export_group("Narrative Links")
@export var pre_node_id: StringName = &""
@export var mid_node_id: StringName = &""
@export var post_node_id: StringName = &""
@export var choice_ids: Array[StringName] = []
@export var loss_branch_node_id: StringName = &""
@export var reward_perk_id: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var id_str: String = String(key_game_id)
	if id_str.is_empty():
		errors.append("key_game_id must not be empty")
	elif not id_str.begins_with("KG_"):
		errors.append("key_game_id '%s' must begin with KG_" % id_str)

	if act_index < MIN_ACT_INDEX or act_index > MAX_ACT_INDEX:
		errors.append("act_index %d out of bounds [0, 6]" % act_index)

	if title.strip_edges().is_empty():
		errors.append("title must not be empty")
	if win_condition.strip_edges().is_empty():
		errors.append("win_condition must not be empty")
	if pre_node_id.is_empty():
		errors.append("pre_node_id must not be empty")
	if mid_node_id.is_empty():
		errors.append("mid_node_id must not be empty")
	if post_node_id.is_empty():
		errors.append("post_node_id must not be empty")

	if choice_ids.size() > MAX_CHOICES_PER_GAME:
		errors.append("choice_ids count %d exceeds cap %d" % [choice_ids.size(), MAX_CHOICES_PER_GAME])

	return errors
