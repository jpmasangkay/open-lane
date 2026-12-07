class_name ChoiceData
extends Resource
## Canonical 1:1 Choice Resource schema from Narrative Bible Section 14.5.

const MAX_LABEL_WORDS: int = 8
const MIN_DELTA: int = -100
const MAX_DELTA: int = 100
const MAX_NPC_DELTAS: int = 16
const MAX_FLAGS_PER_CHOICE: int = 8

@export var choice_id: StringName = &""
@export var label_text: String = ""

@export_group("Career State Deltas")
@export_range(-100, 100, 1) var draft_stock_delta: int = 0
@export_range(-100, 100, 1) var chemistry_delta: int = 0
@export_range(-100, 100, 1) var sponsor_rep_delta: int = 0
@export_range(-100, 100, 1) var coach_trust_delta: int = 0
@export var npc_rel_deltas: Dictionary[StringName, int] = {}

@export_group("Consequences & Routing")
@export var set_flags: PackedStringArray = PackedStringArray()
@export var target_node_id: StringName = &""
@export var triggered_post_id: StringName = &""


static func count_words(text: String) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return 0
	var tokens: PackedStringArray = trimmed.split(" ", false)
	return tokens.size()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if choice_id.is_empty():
		errors.append("choice_id must not be empty")

	var word_count: int = count_words(label_text)
	if word_count <= 0:
		errors.append("label_text must not be empty")
	elif word_count > MAX_LABEL_WORDS:
		errors.append("label_text has %d words; exceeds strict %d-word phone-safe cap" % [word_count, MAX_LABEL_WORDS])

	if draft_stock_delta < MIN_DELTA or draft_stock_delta > MAX_DELTA:
		errors.append("draft_stock_delta %d out of bounds [-100, 100]" % draft_stock_delta)
	if chemistry_delta < MIN_DELTA or chemistry_delta > MAX_DELTA:
		errors.append("chemistry_delta %d out of bounds [-100, 100]" % chemistry_delta)
	if sponsor_rep_delta < MIN_DELTA or sponsor_rep_delta > MAX_DELTA:
		errors.append("sponsor_rep_delta %d out of bounds [-100, 100]" % sponsor_rep_delta)
	if coach_trust_delta < MIN_DELTA or coach_trust_delta > MAX_DELTA:
		errors.append("coach_trust_delta %d out of bounds [-100, 100]" % coach_trust_delta)

	if npc_rel_deltas.size() > MAX_NPC_DELTAS:
		errors.append("npc_rel_deltas count %d exceeds cap %d" % [npc_rel_deltas.size(), MAX_NPC_DELTAS])
	for npc_id: StringName in npc_rel_deltas.keys():
		if npc_id.is_empty():
			errors.append("npc_rel_deltas contains an empty NPC StringName key")
		var rel_delta: int = npc_rel_deltas[npc_id]
		if rel_delta < MIN_DELTA or rel_delta > MAX_DELTA:
			errors.append("npc_rel_deltas['%s'] = %d out of bounds [-100, 100]" % [String(npc_id), rel_delta])

	if set_flags.size() > MAX_FLAGS_PER_CHOICE:
		errors.append("set_flags count %d exceeds cap %d" % [set_flags.size(), MAX_FLAGS_PER_CHOICE])

	return errors
