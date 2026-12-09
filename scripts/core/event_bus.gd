extends Node
## Global typed signal bus decoupling rendering, crowd, presentation, and UI systems.
## Registered as autoload `EventBus` in project.godot.

@warning_ignore("unused_signal")
signal venue_changed(preset: StringName, team_accent: Color)

@warning_ignore("unused_signal")
signal crowd_reaction_requested(state: StringName)

@warning_ignore("unused_signal")
signal posterize_toggled(enabled: bool)

@warning_ignore("unused_signal")
signal intro_fade_requested(duration_sec: float)

@warning_ignore("unused_signal")
signal debug_hud_toggled(visible: bool)

@warning_ignore("unused_signal")
signal myplayer_created(player: PlayerData)
