class_name MainShell
extends Node
## Dual-resolution boot shell: locks 3D world rendering to a 960x540 SubViewport
## with nearest-neighbor integer-ish scaling while rendering HUD/UI at native resolution.
## Phase 1 mounts VenueStage, optional 32-step posterize display pass, broadcast intro
## fade-up (<= 1.5s), and the touch/gamepad Phase 1 Showcase HUD.

const WORLD_WIDTH: int = 960
const WORLD_HEIGHT: int = 540
const WORLD_RESOLUTION: Vector2i = Vector2i(WORLD_WIDTH, WORLD_HEIGHT)
const INTEGER_SNAP_TOLERANCE: float = 1.12
const BROADCAST_CAMERA_FOV: float = 55.0
const MAX_INTRO_FADE_SEC: float = 1.5
const DEFAULT_INTRO_FADE_SEC: float = 1.2
const MODE_BUILDER: StringName = &"BUILDER"
const MODE_DEV_SHOWCASE: StringName = &"DEV_SHOWCASE"

@onready var _world_viewport: SubViewport = %WorldSubViewport
@onready var _world_environment: WorldEnvironment = %BootWorldEnvironment
@onready var _key_light: DirectionalLight3D = %BootKeyLight
@onready var _fill_light: DirectionalLight3D = %BootFillLight
@onready var _boot_camera: Camera3D = %BootCamera
@onready var _venue_stage: VenueStage = %VenueStage
@onready var _rig_showcase: RigShowcaseController = %RigShowcase
@onready var _world_display: TextureRect = %WorldDisplay
@onready var _intro_fade_rect: ColorRect = %IntroFadeRect
@onready var _boot_badge_panel: PanelContainer = %BootBadgePanel
@onready var _boot_badge_label: Label = %BootBadgeLabel
@onready var _perf_debug_hud: PerfDebugHud = %PerfDebugHud
@onready var _showcase_hud: Phase1ShowcaseHud = %Phase1ShowcaseHud
@onready var _builder_ui: MyPlayerBuilderUi = %MyPlayerBuilderUi

var _shell_mode: StringName = MODE_BUILDER

var _active_palette: VenuePaletteData = null
var _active_preset_id: StringName = VenuePaletteData.PRESET_DRIVEWAY
var _active_team_label: String = "Venue Default"
var _active_team_primary: Color = Color(-1.0, -1.0, -1.0, 1.0)
var _active_team_accent: Color = Color(-1.0, -1.0, -1.0, 1.0)
var _posterize_mat: ShaderMaterial = null
var _posterize_enabled: bool = false

var _intro_fade_remaining_sec: float = 0.0
var _intro_fade_duration_sec: float = DEFAULT_INTRO_FADE_SEC


func _ready() -> void:
	_configure_world_viewport()
	_bind_world_display()
	_setup_posterize_material()
	_configure_intro_fade_overlay()
	_connect_signals()

	if _venue_stage != null:
		_venue_stage.bind_scene_nodes(_world_environment, _key_light, _fill_light, _boot_camera)
		apply_venue(_active_preset_id, _active_team_primary, _active_team_accent)
		if _builder_ui != null:
			set_shell_mode(MODE_BUILDER)
		elif _rig_showcase != null:
			_venue_stage.set_hero_camera_mode(_rig_showcase.get_view_mode() == RigShowcaseController.VIEW_MODE_1P, true)
	else:
		_active_palette = VenuePaletteData.create_preset(VenuePaletteData.PRESET_DRIVEWAY)
		_configure_boot_hud()

	var root_vp: Viewport = get_viewport()
	if root_vp != null:
		root_vp.size_changed.connect(_on_root_viewport_resized)
	_on_root_viewport_resized()


func _exit_tree() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null:
		var posterize_cb: Callable = Callable(self, "set_posterize_enabled")
		if bus.has_signal("posterize_toggled") and bus.is_connected("posterize_toggled", posterize_cb):
			bus.disconnect("posterize_toggled", posterize_cb)
		var fade_cb: Callable = Callable(self, "play_broadcast_intro_fade")
		if bus.has_signal("intro_fade_requested") and bus.is_connected("intro_fade_requested", fade_cb):
			bus.disconnect("intro_fade_requested", fade_cb)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: InputEventKey = event as InputEventKey
		if _shell_mode == MODE_DEV_SHOWCASE:
			if key.keycode == KEY_F4:
				set_shell_mode(MODE_BUILDER)
				get_viewport().set_input_as_handled()
			elif _rig_showcase != null and _rig_showcase.get_view_mode() == RigShowcaseController.VIEW_MODE_1P:
				if key.keycode == KEY_BRACKETLEFT:
					_on_anim_lab_clip_stepped(-1)
					get_viewport().set_input_as_handled()
				elif key.keycode == KEY_BRACKETRIGHT:
					_on_anim_lab_clip_stepped(1)
					get_viewport().set_input_as_handled()
				elif key.keycode == KEY_SPACE:
					_on_anim_lab_pause_toggled()
					get_viewport().set_input_as_handled()
				elif key.keycode == KEY_COMMA:
					_on_anim_lab_scrub_frames(-1)
					get_viewport().set_input_as_handled()
				elif key.keycode == KEY_PERIOD:
					_on_anim_lab_scrub_frames(1)
					get_viewport().set_input_as_handled()
				elif key.keycode == KEY_T:
					_on_anim_lab_speed_toggled()
					get_viewport().set_input_as_handled()
				elif key.keycode == KEY_V:
					_on_anim_lab_angle_cycled()
					get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _intro_fade_remaining_sec <= 0.0:
		return
	var dt: float = minf(delta, 0.05)
	_intro_fade_remaining_sec = maxf(0.0, _intro_fade_remaining_sec - dt)
	var ratio: float = _intro_fade_remaining_sec / maxf(_intro_fade_duration_sec, 0.01)
	if _intro_fade_rect != null:
		_intro_fade_rect.color = Color(0.03, 0.035, 0.045, ratio * ratio)
		_intro_fade_rect.visible = _intro_fade_remaining_sec > 0.001


func apply_venue(
	preset_id: StringName,
	team_primary: Color = Color(-1.0, -1.0, -1.0, 1.0),
	team_accent: Color = Color(-1.0, -1.0, -1.0, 1.0),
	venue_seed: int = 1996,
	team_label: String = ""
) -> VenueBuildResult:
	_active_preset_id = preset_id
	_active_team_primary = team_primary
	_active_team_accent = team_accent
	if not team_label.is_empty():
		_active_team_label = team_label
	elif team_primary.r < 0.0 and team_accent.r < 0.0:
		_active_team_label = "Venue Default"

	assert(_venue_stage != null, "MainShell requires %VenueStage")
	var build_result: VenueBuildResult = _venue_stage.apply_venue(
		preset_id,
		team_primary,
		team_accent,
		venue_seed,
		_active_team_label
	)
	_active_palette = _venue_stage.get_active_palette()
	if _rig_showcase != null:
		_rig_showcase.set_team_colors(_venue_stage.get_active_team_primary(), _active_palette.accent_color)
	_sync_posterize_colors()
	_configure_boot_hud()
	return build_result


func set_posterize_enabled(enabled: bool) -> void:
	_posterize_enabled = enabled
	if _posterize_mat != null:
		_posterize_mat.set_shader_parameter("enabled", enabled)
	if _showcase_hud != null and _venue_stage != null:
		_showcase_hud.sync_state(
			_active_preset_id,
			_venue_stage.get_crowd_system().get_reaction_state(),
			_posterize_enabled,
			_venue_stage.is_orbit_enabled()
		)


func is_posterize_enabled() -> bool:
	return _posterize_enabled


func play_broadcast_intro_fade(duration_sec: float = DEFAULT_INTRO_FADE_SEC) -> void:
	# Broadcast intro fade-up strictly capped at <= 1.5s; zero permanent dark overlays.
	_intro_fade_duration_sec = clampf(duration_sec, 0.1, MAX_INTRO_FADE_SEC)
	_intro_fade_remaining_sec = _intro_fade_duration_sec
	if _intro_fade_rect != null:
		_intro_fade_rect.color = Color(0.03, 0.035, 0.045, 1.0)
		_intro_fade_rect.visible = true


func is_intro_fade_active() -> bool:
	return _intro_fade_remaining_sec > 0.001


func get_world_viewport() -> SubViewport:
	return _world_viewport


func get_perf_debug_hud() -> PerfDebugHud:
	return _perf_debug_hud


func get_venue_stage() -> VenueStage:
	return _venue_stage


func get_rig_showcase() -> RigShowcaseController:
	return _rig_showcase


func get_showcase_hud() -> Phase1ShowcaseHud:
	return _showcase_hud


func get_builder_ui() -> MyPlayerBuilderUi:
	return _builder_ui


func get_shell_mode() -> StringName:
	return _shell_mode


func set_shell_mode(mode: StringName) -> void:
	if mode != MODE_BUILDER and mode != MODE_DEV_SHOWCASE:
		return
	_shell_mode = mode
	var in_builder: bool = (_shell_mode == MODE_BUILDER)

	if _builder_ui != null:
		_builder_ui.visible = in_builder
	if _showcase_hud != null:
		_showcase_hud.visible = not in_builder
	if _boot_badge_panel != null:
		_boot_badge_panel.visible = not in_builder
	if _perf_debug_hud != null:
		_perf_debug_hud.set_corner_dock(in_builder)

	if in_builder:
		if _active_preset_id != VenuePaletteData.PRESET_DRIVEWAY:
			apply_venue(VenuePaletteData.PRESET_DRIVEWAY)
		if _rig_showcase != null:
			_rig_showcase.set_builder_mode(true)
			if _builder_ui != null:
				_rig_showcase.apply_builder_player(_builder_ui.build_player_data())
				_builder_ui.set_stage_state(_rig_showcase.is_hero_facing_back(), _rig_showcase.is_turntable_enabled())
		if _venue_stage != null:
			_venue_stage.set_builder_camera_mode(true, true)
		if _builder_ui != null:
			_builder_ui.focus_default_control()
	else:
		if _rig_showcase != null:
			_rig_showcase.set_builder_mode(false)
			if _venue_stage != null:
				_venue_stage.set_hero_camera_mode(_rig_showcase.get_view_mode() == RigShowcaseController.VIEW_MODE_1P, true)
			if _showcase_hud != null:
				_showcase_hud.sync_rig_state(_rig_showcase)


func get_active_palette() -> VenuePaletteData:
	return _active_palette


static func compute_display_rect(window_size: Vector2) -> Rect2:
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return Rect2(Vector2.ZERO, Vector2(float(WORLD_WIDTH), float(WORLD_HEIGHT)))

	var raw_scale: float = minf(
		window_size.x / float(WORLD_WIDTH),
		window_size.y / float(WORLD_HEIGHT)
	)
	var applied_scale: float = raw_scale
	if raw_scale >= 1.0:
		var floored_scale: float = floorf(raw_scale)
		if floored_scale >= 1.0 and (raw_scale / floored_scale) <= INTEGER_SNAP_TOLERANCE:
			applied_scale = floored_scale

	var display_size: Vector2 = Vector2(
		roundf(float(WORLD_WIDTH) * applied_scale),
		roundf(float(WORLD_HEIGHT) * applied_scale)
	)
	var origin: Vector2 = ((window_size - display_size) * 0.5).floor()
	assert(display_size.x > 0.0 and display_size.y > 0.0, "Computed display rect must have positive size")
	return Rect2(origin, display_size)


func _configure_world_viewport() -> void:
	assert(_world_viewport != null, "MainShell requires %WorldSubViewport")
	_world_viewport.size = WORLD_RESOLUTION
	_world_viewport.own_world_3d = true
	_world_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_world_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_world_viewport.use_taa = false
	_world_viewport.scaling_3d_scale = 1.0
	_world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	if _boot_camera != null:
		_boot_camera.fov = BROADCAST_CAMERA_FOV


func _bind_world_display() -> void:
	assert(_world_display != null, "MainShell requires %WorldDisplay")
	_world_display.texture = _world_viewport.get_texture()
	_world_display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_world_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_world_display.stretch_mode = TextureRect.STRETCH_SCALE


func _setup_posterize_material() -> void:
	var shader: Shader = ResourceLoader.load("res://shaders/posterize_display.gdshader") as Shader
	assert(shader != null, "MainShell failed to load res://shaders/posterize_display.gdshader")
	_posterize_mat = ShaderMaterial.new()
	_posterize_mat.shader = shader
	_posterize_mat.set_shader_parameter("enabled", _posterize_enabled)
	_posterize_mat.set_shader_parameter("steps_per_channel", 32.0)
	_world_display.material = _posterize_mat


func _sync_posterize_colors() -> void:
	if _posterize_mat == null or _active_palette == null:
		return
	var resolved_primary: Color = (
		_venue_stage.get_active_team_primary()
		if _venue_stage != null
		else VenueBuilder.get_default_primary_color(_active_preset_id)
	)
	_posterize_mat.set_shader_parameter("team_accent_color", _active_palette.accent_color)
	_posterize_mat.set_shader_parameter("team_primary_color", resolved_primary)


func _configure_intro_fade_overlay() -> void:
	if _intro_fade_rect == null:
		return
	_intro_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_fade_rect.color = Color(0.03, 0.035, 0.045, 0.0)
	_intro_fade_rect.visible = false


func _connect_signals() -> void:
	if _showcase_hud != null:
		_showcase_hud.venue_cycle_requested.connect(_on_showcase_venue_cycled)
		_showcase_hud.team_cycle_requested.connect(_on_showcase_team_cycled)
		_showcase_hud.posterize_toggle_requested.connect(_on_showcase_posterize_toggled)
		_showcase_hud.intro_fade_button_pressed.connect(_on_showcase_intro_fade)
		_showcase_hud.camera_orbit_toggled.connect(_on_showcase_orbit_toggled)
		_showcase_hud.rig_view_mode_toggled.connect(_on_rig_view_mode_toggled)
		_showcase_hud.rig_preset_cycled.connect(_on_rig_preset_cycled)
		_showcase_hud.rig_wingspan_cycled.connect(_on_rig_wingspan_cycled)
		_showcase_hud.rig_hair_cycled.connect(_on_rig_hair_cycled)
		_showcase_hud.rig_accessories_cycled.connect(_on_rig_accessories_cycled)
		_showcase_hud.rig_clip_cycled.connect(_on_rig_clip_cycled)
		_showcase_hud.rig_flip_pressed.connect(_on_rig_flip_pressed)
		_showcase_hud.rig_turntable_toggled.connect(_on_rig_turntable_toggled)
		_showcase_hud.builder_mode_requested.connect(_on_builder_mode_requested)
		_showcase_hud.anim_lab_clip_stepped.connect(_on_anim_lab_clip_stepped)
		_showcase_hud.anim_lab_speed_toggled.connect(_on_anim_lab_speed_toggled)
		_showcase_hud.anim_lab_pause_toggled.connect(_on_anim_lab_pause_toggled)
		_showcase_hud.anim_lab_scrub_frames.connect(_on_anim_lab_scrub_frames)
		_showcase_hud.anim_lab_angle_cycled.connect(_on_anim_lab_angle_cycled)

	if _builder_ui != null:
		_builder_ui.player_preview_updated.connect(_on_builder_player_updated)
		_builder_ui.orbit_drag_delta.connect(_on_builder_orbit_drag)
		_builder_ui.flip_view_requested.connect(_on_builder_flip_view)
		_builder_ui.spin_toggle_requested.connect(_on_builder_spin_toggled)
		_builder_ui.reaction_requested.connect(_on_builder_reaction_requested)
		_builder_ui.dev_sandbox_requested.connect(_on_builder_dev_sandbox_requested)
		_builder_ui.myplayer_locked_in.connect(_on_builder_myplayer_locked_in)

	if _rig_showcase != null:
		_rig_showcase.view_mode_changed.connect(_on_rig_view_mode_changed)

	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null:
		var posterize_cb: Callable = Callable(self, "set_posterize_enabled")
		if bus.has_signal("posterize_toggled") and not bus.is_connected("posterize_toggled", posterize_cb):
			bus.connect("posterize_toggled", posterize_cb)
		var fade_cb: Callable = Callable(self, "play_broadcast_intro_fade")
		if bus.has_signal("intro_fade_requested") and not bus.is_connected("intro_fade_requested", fade_cb):
			bus.connect("intro_fade_requested", fade_cb)


func _configure_boot_hud() -> void:
	assert(_active_palette != null, "Palette must be applied before configuring HUD")
	if _boot_badge_panel != null:
		_boot_badge_panel.add_theme_stylebox_override("panel", BroadcastTheme.make_card_ink(_active_palette.accent_color, true))

	var light_count: int = _venue_stage.get_active_light_count() if _venue_stage != null else 2
	var crowd_count: int = _venue_stage.get_crowd_system().get_active_spectator_count() if _venue_stage != null else 0
	if _boot_badge_label != null:
		_boot_badge_label.add_theme_color_override("font_color", BroadcastTheme.COLOR_TEXT_LIGHT)
		_boot_badge_label.text = (
			"OPEN LANE  |  %s  |  %s\n"
			+ "3D: %dx%d NEAREST  |  LIGHTS: %d/6  |  CROWD: %d"
		) % [
			String(_active_preset_id),
			_active_team_label,
			WORLD_WIDTH,
			WORLD_HEIGHT,
			light_count,
			crowd_count,
		]

	if _perf_debug_hud != null:
		_perf_debug_hud.configure(_world_viewport, _active_palette)

	if _builder_ui != null:
		_builder_ui.set_accent_color(_active_palette.accent_color)

	if _showcase_hud != null:
		_showcase_hud.set_accent_color(_active_palette.accent_color)
		if _venue_stage != null:
			_showcase_hud.sync_state(
				_active_preset_id,
				_venue_stage.get_crowd_system().get_reaction_state(),
				_posterize_enabled,
				_venue_stage.is_orbit_enabled()
			)
		if _rig_showcase != null:
			_showcase_hud.sync_rig_state(_rig_showcase)


func _on_showcase_venue_cycled(preset_id: StringName) -> void:
	apply_venue(preset_id, _active_team_primary, _active_team_accent)


func _on_showcase_team_cycled(
	team_label: String,
	primary: Color,
	accent: Color,
	use_venue_default: bool
) -> void:
	_active_team_label = team_label
	var resolved_primary: Color = Color(-1.0, -1.0, -1.0, 1.0) if use_venue_default else primary
	var resolved_accent: Color = Color(-1.0, -1.0, -1.0, 1.0) if use_venue_default else accent
	apply_venue(_active_preset_id, resolved_primary, resolved_accent)


func _on_showcase_posterize_toggled(enabled: bool) -> void:
	set_posterize_enabled(enabled)
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal("posterize_toggled"):
		bus.emit_signal("posterize_toggled", enabled)


func _on_showcase_intro_fade() -> void:
	play_broadcast_intro_fade(DEFAULT_INTRO_FADE_SEC)


func _on_showcase_orbit_toggled(enabled: bool) -> void:
	if _venue_stage != null:
		_venue_stage.set_orbit_enabled(enabled)


func _on_rig_view_mode_toggled() -> void:
	if _rig_showcase == null:
		return
	var new_mode: StringName = _rig_showcase.toggle_view_mode()
	if _venue_stage != null:
		_venue_stage.set_hero_camera_mode(new_mode == RigShowcaseController.VIEW_MODE_1P, false)
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_preset_cycled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.cycle_hero_preset()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_wingspan_cycled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.cycle_wingspan_compare()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_hair_cycled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.cycle_hair_style()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_accessories_cycled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.cycle_accessories()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_clip_cycled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.cycle_animation_clip()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_flip_pressed() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.flip_hero_front_back()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_rig_turntable_toggled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.toggle_turntable()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_anim_lab_clip_stepped(delta_idx: int) -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.step_animation_clip(delta_idx)
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_anim_lab_speed_toggled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.toggle_anim_speed()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_anim_lab_pause_toggled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.toggle_anim_paused()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_anim_lab_scrub_frames(frame_delta: int) -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.scrub_anim_frames(frame_delta)
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_anim_lab_angle_cycled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.cycle_camera_angle()
	if _showcase_hud != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_builder_mode_requested() -> void:
	set_shell_mode(MODE_BUILDER)


func _on_builder_dev_sandbox_requested() -> void:
	set_shell_mode(MODE_DEV_SHOWCASE)


func _on_builder_player_updated(player: PlayerData) -> void:
	if _rig_showcase != null:
		_rig_showcase.apply_builder_player(player)


func _on_builder_orbit_drag(delta_rad: float) -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.orbit_hero_yaw(delta_rad)
	if _builder_ui != null:
		_builder_ui.set_stage_state(_rig_showcase.is_hero_facing_back(), _rig_showcase.is_turntable_enabled())


func _on_builder_flip_view() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.flip_hero_front_back()
	if _builder_ui != null:
		_builder_ui.set_stage_state(_rig_showcase.is_hero_facing_back(), _rig_showcase.is_turntable_enabled())


func _on_builder_spin_toggled() -> void:
	if _rig_showcase == null:
		return
	_rig_showcase.toggle_turntable()
	if _builder_ui != null:
		_builder_ui.set_stage_state(_rig_showcase.is_hero_facing_back(), _rig_showcase.is_turntable_enabled())


func _on_builder_reaction_requested(clip_id: StringName) -> void:
	if _rig_showcase != null:
		_rig_showcase.trigger_builder_reaction(clip_id)


func _on_builder_myplayer_locked_in(player: PlayerData) -> void:
	if _rig_showcase != null:
		_rig_showcase.apply_builder_player(player)


func _on_rig_view_mode_changed(new_mode: StringName) -> void:
	# Entering 6P 3v3 broadcast view exits Builder mode cleanly so Builder UI never overlays 3v3 courts
	if new_mode == RigShowcaseController.VIEW_MODE_6P and _shell_mode == MODE_BUILDER:
		_shell_mode = MODE_DEV_SHOWCASE
		if _builder_ui != null:
			_builder_ui.visible = false
		if _showcase_hud != null:
			_showcase_hud.visible = true
		if _boot_badge_panel != null:
			_boot_badge_panel.visible = true
		if _perf_debug_hud != null:
			_perf_debug_hud.set_corner_dock(false)
	if _showcase_hud != null and _rig_showcase != null:
		_showcase_hud.sync_rig_state(_rig_showcase)


func _on_root_viewport_resized() -> void:
	if _world_display == null:
		return
	var root_vp: Viewport = get_viewport()
	if root_vp == null:
		return
	var visible_size: Vector2 = root_vp.get_visible_rect().size
	var target_rect: Rect2 = compute_display_rect(visible_size)
	_world_display.position = target_rect.position
	_world_display.size = target_rect.size
