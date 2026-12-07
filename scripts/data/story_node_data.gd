class_name StoryNodeData
extends Resource
## Canonical 1:1 StoryNode Resource schema from Narrative Bible Section 14.4.

const MAX_LINE_WORDS: int = 18
const MAX_CHOICES: int = 4

@export var node_id: StringName = &""
@export var cutscene_shot_id: StringName = &""
@export var speaker_id: StringName = &""
@export_multiline var line_text: String = ""
@export var gesture_anim: StringName = &""
@export var next_node_id: StringName = &""
@export var choice_ids: Array[StringName] = []
@export var post_feed_id: StringName = &""


static func count_words(text: String) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return 0
	var tokens: PackedStringArray = trimmed.split(" ", false)
	return tokens.size()


func resolve_line(role_noun: String = "guard", signature_tag: String = "sniper", last_name: String = "") -> String:
	var resolved: String = line_text.replace("{ROLE_NOUN}", role_noun)
	resolved = resolved.replace("{SIGNATURE_TAG}", signature_tag)
	resolved = resolved.replace("[LAST_NAME]", last_name)
	return resolved


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if node_id.is_empty():
		errors.append("node_id must not be empty")
	if speaker_id.is_empty():
		errors.append("speaker_id must not be empty")

	var word_count: int = count_words(line_text)
	if word_count <= 0:
		errors.append("line_text must not be empty")
	elif word_count > MAX_LINE_WORDS:
		errors.append("line_text has %d words; exceeds strict %d-word cap" % [word_count, MAX_LINE_WORDS])

	if choice_ids.size() > MAX_CHOICES:
		errors.append("choice_ids count %d exceeds cap %d" % [choice_ids.size(), MAX_CHOICES])

	if not choice_ids.is_empty() and not next_node_id.is_empty():
		errors.append("next_node_id must be empty when choice_ids are present")

	return errors
